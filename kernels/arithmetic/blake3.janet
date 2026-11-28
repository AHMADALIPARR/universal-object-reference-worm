# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: blake3 is a pure deterministic function of its input, always returning exactly 32 bytes, matching the official BLAKE3 test vectors at every tested length.

# kernels/arithmetic/blake3.janet — pure-Janet BLAKE3 (K88).
#
# Original: native/src/lib.rs + native/crypto-wasm.rs
#   (blake3_hash, identical in both files apart from a
#   #[derive(Debug)] vs #[derive(Debug, Clone)] line).
#   The Rust function itself only calls blake3::Hasher::new /
#   update / finalize (blake3 crate 1.8.5 per audit K88 point
#   2; Cargo.toml pins blake3 1.5, Cargo.lock 1.8.5) — the
#   compression function lives in the external crate, not in
#   the file. The Rust crate was NEVER compiled on this host
#   (no cargo/rustc), so this is translated from the BLAKE3
#   specification the crate implements, and verified against
#   the OFFICIAL BLAKE3 test vectors
#   (BLAKE3-team/BLAKE3 test_vectors/test_vectors.json).
#
# Public API:
#   (blake3 input) -> 32-byte digest string
#   (blake3-hex input) -> 64-char lowercase hex digest
#   (bytes->hex s) / (hex->bytes hex) — byte/hex helpers
#
# Inputs are Janet strings (byte strings); outputs are byte
# strings. All words are int/s64 with an explicit 32-bit mask
# after every addition/rotation: Janet's plain-number bitwise
# ops are 32-bit SIGNED (a value >= 2^31 errors), so plain
# ints cannot hold u32 words.
#
# Algorithm (BLAKE3 spec, Bao tree):
#   IV = SHA-256 constants; 7-round G function over a 16-word
#   state; message permutation [2 6 3 10 7 0 4 13 1 11 12 5 9
#   14 15 8]; chunk = 1024 bytes = 16 blocks of 64 bytes;
#   parent nodes fold chunk chaining values pairwise; the
#   root output is the first 32 bytes of the root node's
#   compress output with the ROOT flag.
#
# Deviations from the original (each documented):
#  D1 — pure Janet, no crate. The original delegates to the
#       blake3 crate; this file IS the compression function,
#       chunk chaining, and tree fold, implemented from the
#       BLAKE3 specification. Verified against the official
#       test vectors (see test-blake3.janet), not against the
#       unbuilt crate.
#  D2 — keyed_hash / derive_key modes are NOT translated.
#       The original only exposes the unkeyed hash
#       (Hasher::new); keyed/derive modes exist only in the
#       test-vectors file, not in either Rust file.
#  D3 — the hash is a single call over the whole input, not
#       a streaming Hasher. The original's update/finalize
#       streaming is equivalent to one call over the
#       concatenation (BLAKE3 is a pure function of the
#       input); chunking/tree-folding here follows the
#       reference chunking exactly (see chunk-output /
#       blake3 for the stack algorithm).
#  D4 — XOF output beyond 32 bytes is not exposed. The
#       original's finalize().as_bytes() returns exactly 32
#       bytes; root-bytes emits exactly those 32.
#  D5 — no empty-input special case is needed: the empty
#       input hashes as one empty chunk (CHUNK_START |
#       CHUNK_END, block_len 0), exactly as the reference
#       does. The original accepts empty input (audit K88
#       point 3).

(def mask32 (int/s64 4294967295))
(def s64-zero (int/s64 0))

(def iv
  [(int/s64 1779033703) (int/s64 3144134277) (int/s64 1013904242)
   (int/s64 2773480762) (int/s64 1359893119) (int/s64 2600822924)
   (int/s64 528734635) (int/s64 1541459225)])

(def msg-perm [2 6 3 10 7 0 4 13 1 11 12 5 9 14 15 8])

(def chunk-start 1)
(def chunk-end 2)
(def parent-flag 4)
(def root-flag 8)

# --- small helpers -------------------------------------------------------

(defn s64->int
  "int/s64 -> plain int (for buffer/push-byte, which rejects int/s64)."
  [x]
  (scan-number (string x)))

(defn bytes->hex
  "Byte string -> lowercase hex string."
  [s]
  (let [parts @[]]
    (each b (string/bytes s)
      (array/push parts (string/format "%02x" b)))
    (string/join parts "")))

(defn hex->bytes
  "Lowercase (or mixed-case) hex string -> byte string."
  [hex]
  (let [buf @""]
    (for i 0 (div (length hex) 2)
      (buffer/push-byte
        buf
        (scan-number
          (string "0x" (string/slice hex (* i 2) (+ (* i 2) 2))))))
    (string buf)))

(defn u32 [x] (band x mask32))

(defn rotr32
  "Rotate right a 32-bit word (x is int/s64, 0 <= x < 2^32)."
  [x n]
  (band (bor (brshift x n) (blshift x (- 32 n))) mask32))

# --- compression function ------------------------------------------------

(defn g
  "One BLAKE3 G step on state array s (16 int/s64 words)."
  [s a b c d x y]
  (put s a (u32 (+ (get s a) (get s b) x)))
  (put s d (rotr32 (bxor (get s d) (get s a)) 16))
  (put s c (u32 (+ (get s c) (get s d))))
  (put s b (rotr32 (bxor (get s b) (get s c)) 12))
  (put s a (u32 (+ (get s a) (get s b) y)))
  (put s d (rotr32 (bxor (get s d) (get s a)) 8))
  (put s c (u32 (+ (get s c) (get s d))))
  (put s b (rotr32 (bxor (get s b) (get s c)) 7)))

(defn blake3-round
  "One full round (columns then diagonals) over message words m."
  [s m]
  (g s 0 4 8 12 (get m 0) (get m 1))
  (g s 1 5 9 13 (get m 2) (get m 3))
  (g s 2 6 10 14 (get m 4) (get m 5))
  (g s 3 7 11 15 (get m 6) (get m 7))
  (g s 0 5 10 15 (get m 8) (get m 9))
  (g s 1 6 11 12 (get m 10) (get m 11))
  (g s 2 7 8 13 (get m 12) (get m 13))
  (g s 3 4 9 14 (get m 14) (get m 15)))

(defn permute
  "Apply the BLAKE3 message permutation to a 16-word array."
  [m]
  (let [nm @[]]
    (each i msg-perm (array/push nm (get m i)))
    nm))

(defn compress
  "BLAKE3 compression: cv (8 words), block-words (16 words),
   counter (int/s64), block-len and flags (plain ints).
   Returns a 16-word array."
  [cv block-words counter block-len flags]
  (let [s @[]]
    (for i 0 8 (array/push s (get cv i)))
    (for i 0 4 (array/push s (get iv i)))
    (array/push s (band counter mask32))
    (array/push s (brshift counter 32))
    (array/push s (int/s64 block-len))
    (array/push s (int/s64 flags))
    (var m block-words)
    (for r 0 7
      (do (blake3-round s m)
          (set m (permute m))))
    (let [out @[]]
      (for i 0 8 (array/push out (bxor (get s i) (get s (+ i 8)))))
      (for i 0 8 (array/push out (bxor (get s (+ i 8)) (get cv i))))
      out)))

# --- chunk / tree ----------------------------------------------------------

(defn words-from-bytes
  "16 little-endian u32 words from bytes[base .. base+nbytes);
   missing bytes (a short final block) read as zero."
  [bytes base nbytes]
  (let [w @[]]
    (for i 0 16
      (var word s64-zero)
      (for j 0 4
        (let [idx (+ base (* i 4) j)]
          (when (< idx (+ base nbytes))
            (set word
                 (bor word (blshift (int/s64 (get bytes idx)) (* j 8)))))))
      (array/push w word))
    w))

(defn chunk-output
  "The Output of one chunk: bytes[off .. off+nbytes), chunk
   counter (plain int). Returns {:cv :words :counter
   :block-len :flags} where :cv is the chaining value of the
   last block, :words the last block's words, :flags the last
   block's flags (CHUNK_START / CHUNK_END as applicable)."
  [bytes off nbytes counter]
  (if (= nbytes 0)
    {:cv iv
     :words (words-from-bytes bytes off 0)
     :counter (int/s64 counter)
     :block-len 0
     :flags (bor chunk-start chunk-end)}
    (let [nblocks (div (+ nbytes 63) 64)
          cv (array ;iv)]
      (var cv-state cv)
      (var last-out nil)
      (for i 0 nblocks
        (let [boff (+ off (* i 64))
              blen (min 64 (- nbytes (* i 64)))
              last? (= (+ i 1) nblocks)
              flags (bor (if (= i 0) chunk-start 0)
                         (if last? chunk-end 0))
              words (words-from-bytes bytes boff blen)]
          (if last?
            (set last-out {:cv cv-state :words words
                           :counter (int/s64 counter)
                           :block-len blen :flags flags})
            (set cv-state
                 (array/slice
                   (compress cv-state words (int/s64 counter) 64 flags)
                   0 8)))))
      last-out)))

(defn chaining-value
  "The 8-word chaining value of an Output."
  [out]
  (array/slice
    (compress (out :cv) (out :words) (out :counter)
              (out :block-len) (out :flags))
    0 8))

(defn parent-output
  "The Output of a parent node over two child chaining values."
  [left-cv right-cv]
  (let [w @[]]
    (each c left-cv (array/push w c))
    (each c right-cv (array/push w c))
    {:cv iv :words w :counter s64-zero
     :block-len 64 :flags parent-flag}))

(defn parent-cv
  "The chaining value of a parent node over two child CVs."
  [left-cv right-cv]
  (chaining-value (parent-output left-cv right-cv)))

(defn root-bytes
  "The first nbytes of an Output's root encoding (flags |
   ROOT, counter = the Output's counter)."
  [out nbytes]
  (let [words (compress (out :cv) (out :words) (out :counter)
                        (out :block-len) (bor (out :flags) root-flag))
        buf @""]
    (var emitted 0)
    (each word words
      (for j 0 4
        (when (< emitted nbytes)
          (buffer/push-byte
            buf
            (s64->int (band (brshift word (* j 8)) (int/s64 255))))
          (++ emitted))))
    (string buf)))

# --- public entry point ----------------------------------------------------

(defn blake3
  "BLAKE3 hash of input (a byte string) -> 32-byte digest string."
  [input]
  (let [bytes (string/bytes input)
        n (length input)]
    (if (= n 0)
      (root-bytes (chunk-output bytes 0 0 0) 32)
      (let [nchunks (div (+ n 1023) 1024)
            stack @[]]
        (var ncompleted 0)
        (var last-out nil)
        (for i 0 nchunks
          (let [off (* i 1024)
                clen (min 1024 (- n off))
                out (chunk-output bytes off clen i)]
            (if (< (+ i 1) nchunks)
              (do (var cv (chaining-value out))
                  (++ ncompleted)
                  # t is a LOCAL copy: the merge loop halves t, but
                  # ncompleted (the count of completed chunks) must
                  # keep growing — halving the shared counter here
                  # merges the wrong subtrees for >= 4 chunks.
                  (var t ncompleted)
                  (while (= (band t 1) 0)
                    (set cv (parent-cv (array/pop stack) cv))
                    (set t (div t 2)))
                  (array/push stack cv))
              (set last-out out))))
        (var out last-out)
        (while (not (empty? stack))
          (set out (parent-output (array/pop stack)
                                  (chaining-value out))))
        (root-bytes out 32)))))

(defn blake3-hex
  "BLAKE3 hash of input -> 64-char lowercase hex digest."
  [input]
  (bytes->hex (blake3 input)))
