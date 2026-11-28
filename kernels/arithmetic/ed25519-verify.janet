# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: ed25519-verify accepts iff [S]B = R + [k]A with k = SHA-512(R || A || M) mod L (RFC 8032), for a 64-byte signature and 32-byte public key (error 0 = valid, 1 = invalid, 2 = invalid input).

# kernels/arithmetic/ed25519-verify.janet — pure-Janet Ed25519
# verification (K92).
#
# Original: native/src/lib.rs + native/crypto-wasm.rs
#   (ed25519_verify_wasm, identical behaviour in both files),
#   which delegates to ed25519-zebra 4.2.0
#   (VerificationKey::verify; curve25519-dalek arithmetic,
#   SHA-512 inside the crate). The Rust crate was NEVER
#   compiled on this host (no cargo/rustc), so this is
#   translated from the Ed25519 specification (RFC 8032) and
#   verified against the RFC 8032 test vectors plus an
#   openssl-generated vector (see test-ed25519-verify.janet).
#
# Public API:
#   (ed25519-verify message signature public-key)
#     -> {:valid bool :error-code int}
#     error 0 = valid, 1 = invalid signature, 2 = invalid input
#   (sha512 message) -> 64-byte digest string
#   (decompress-point bytes) -> point struct or nil
#   (point-encode point) -> 32-byte compressed string
#   base-point / base-point-bytes — the Ed25519 base point
#   (bytes->hex / hex->bytes — byte/hex helpers)
#
# Implementation: field arithmetic mod p = 2^255-19 in
# radix 2^26 (10 int/s64 limbs, explicit carry propagation
# and full canonicalization); SHA-512 in pure Janet with
# 64-bit words as [hi lo] int/s64 pairs (RFC 4634 K table);
# extended twisted-Edwards coordinates (a = -1) for point
# operations; the verification equation [S]B = R + [k]A with
# k = SHA-512(R || A || M) mod L.
#
# Deviations from the original (each documented):
#  D1 — pure Janet, no crates. The original delegates curve
#       arithmetic to ed25519-zebra/curve25519-dalek and
#       hashing to SHA-512 inside the crate; this file
#       implements the field arithmetic, the point operations
#       and SHA-512 directly. Verified against RFC 8032
#       vectors (the original has NO test for this function
#       at all — audit K92 point 12).
#  D2 — S >= L is rejected with error 1 (RFC 8032: the
#       verifier checks S is in [0, L)). Whether
#       ed25519-zebra reduces a non-canonical S instead is
#       not observable from the source (the crate was never
#       compiled here); a non-canonical S is an invalid
#       signature under the RFC either way.
#  D3 — the original's Signature::from parse is infallible
#       (invalid encodings surface as verify failure). The
#       Janet version likewise treats an undecodable R as a
#       verify failure (error 1), and an undecodable A as
#       invalid input (error 2, matching the original's
#       VerificationKeyBytes try_into failure).
#  D4 — small-order / cofactor checks: the original (zebra)
#       performs no small-order rejection in try_into, and
#       this version does not add one. A small-order A that
#       decompresses is verified by the equation alone, as
#       in the original. NOTE: the all-zero public key is a
#       valid encoding of the order-4 point (sqrt(-1), 0),
#       so it passes the parse gate and fails the equation
#       (error 1), not the parse gate (error 2). Whether
#       ed25519-zebra rejects small-order keys in try_into
#       is not observable from the source (the crate was
#       never compiled on this host).
#  D5 — field elements are kept fully canonical (< p) after
#       every operation (the original's dalek field keeps
#       non-unique representatives internally and canonicalizes
#       only on encode). Canonicalization is an internal
#       representation choice; encoded outputs are identical.
#  D6 — no signing. The original only verifies; signing
#       (which needs the secret key and deterministic nonce
#       derivation) is out of scope for this kernel.
#  D7 — empty message rejected (error 2), exactly as the
#       original: lib.rs:86 `if message.is_empty() { return
#       Err }` (identical in crypto-wasm.rs). Consequence:
#       RFC 8032 test 1 — the empty-message vector — is
#       REJECTED by the original and by this implementation,
#       even though the signature is cryptographically valid
#       (the equation holds; verified by direct computation
#       in testing). This is a deviation of the ORIGINAL
#       from RFC 8032, reproduced faithfully here.

# --- byte / hex helpers ----------------------------------------------------

(def mask32 (int/s64 4294967295))
(def s64-zero (int/s64 0))
(def s64-one (int/s64 1))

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
  "Hex string -> byte string."
  [hex]
  (let [buf @""]
    (for i 0 (div (length hex) 2)
      (buffer/push-byte
        buf
        (scan-number
          (string "0x" (string/slice hex (* i 2) (+ (* i 2) 2))))))
    (string buf)))

# --- SHA-512 (FIPS 180-4 / RFC 4634) ---------------------------------------
#
# 64-bit words are [hi lo] pairs of int/s64 (each < 2^32).
# Plain-number bitwise ops are 32-bit signed in this Janet
# build, so every limb is int/s64.

(defn- hex32 [s] (int/s64 (scan-number (string "0x" s))))

(defn- w64 [hex16]
  [(hex32 (string/slice hex16 0 8)) (hex32 (string/slice hex16 8 16))])

(def sha512-k
  (map w64
    ["428a2f98d728ae22" "7137449123ef65cd" "b5c0fbcfec4d3b2f"
     "e9b5dba58189dbbc" "3956c25bf348b538" "59f111f1b605d019"
     "923f82a4af194f9b" "ab1c5ed5da6d8118" "d807aa98a3030242"
     "12835b0145706fbe" "243185be4ee4b28c" "550c7dc3d5ffb4e2"
     "72be5d74f27b896f" "80deb1fe3b1696b1" "9bdc06a725c71235"
     "c19bf174cf692694" "e49b69c19ef14ad2" "efbe4786384f25e3"
     "0fc19dc68b8cd5b5" "240ca1cc77ac9c65" "2de92c6f592b0275"
     "4a7484aa6ea6e483" "5cb0a9dcbd41fbd4" "76f988da831153b5"
     "983e5152ee66dfab" "a831c66d2db43210" "b00327c898fb213f"
     "bf597fc7beef0ee4" "c6e00bf33da88fc2" "d5a79147930aa725"
     "06ca6351e003826f" "142929670a0e6e70" "27b70a8546d22ffc"
     "2e1b21385c26c926" "4d2c6dfc5ac42aed" "53380d139d95b3df"
     "650a73548baf63de" "766a0abb3c77b2a8" "81c2c92e47edaee6"
     "92722c851482353b" "a2bfe8a14cf10364" "a81a664bbc423001"
     "c24b8b70d0f89791" "c76c51a30654be30" "d192e819d6ef5218"
     "d69906245565a910" "f40e35855771202a" "106aa07032bbd1b8"
     "19a4c116b8d2d0c8" "1e376c085141ab53" "2748774cdf8eeb99"
     "34b0bcb5e19b48a8" "391c0cb3c5c95a63" "4ed8aa4ae3418acb"
     "5b9cca4f7763e373" "682e6ff3d6b2b8a3" "748f82ee5defb2fc"
     "78a5636f43172f60" "84c87814a1f0ab72" "8cc702081a6439ec"
     "90befffa23631e28" "a4506cebde82bde9" "bef9a3f7b2c67915"
     "c67178f2e372532b" "ca273eceea26619c" "d186b8c721c0c207"
     "eada7dd6cde0eb1e" "f57d4f7fee6ed178" "06f067aa72176fba"
     "0a637dc5a2c898a6" "113f9804bef90dae" "1b710b35131c471b"
     "28db77f523047d84" "32caab7b40c72493" "3c9ebe0a15c9bebc"
     "431d67c49c100d4c" "4cc5d4becb3e42b6" "597f299cfc657e2a"
     "5fcb6fab3ad6faec" "6c44198c4a475817"]))

(def sha512-h0
  (map w64
    ["6a09e667f3bcc908" "bb67ae8584caa73b" "3c6ef372fe94f82b"
     "a54ff53a5f1d36f1" "510e527fade682d1" "9b05688c2b3e6c1f"
     "1f83d9abfb41bd6b" "5be0cd19137e2179"]))

(defn- w-add
  "Add two 64-bit words mod 2^64."
  [a b]
  (let [lo (+ (get a 1) (get b 1))
        carry (if (>= lo (int/s64 4294967296)) s64-one s64-zero)
        lo (band lo mask32)
        hi (band (+ (get a 0) (get b 0) carry) mask32)]
    [hi lo]))

(defn- w-xor [a b]
  [(bxor (get a 0) (get b 0)) (bxor (get a 1) (get b 1))])

(defn- w-and [a b]
  [(band (get a 0) (get b 0)) (band (get a 1) (get b 1))])

(defn- w-not [a]
  [(bxor (get a 0) mask32) (bxor (get a 1) mask32)])

(defn- w-rotr
  "Rotate a 64-bit word right by n (0 < n < 64)."
  [a n]
  (if (< n 32)
    [(band (bor (brshift (get a 0) n)
                (blshift (get a 1) (- 32 n))) mask32)
     (band (bor (brshift (get a 1) n)
                (blshift (get a 0) (- 32 n))) mask32)]
    (let [m (- n 32)]
      [(band (bor (brshift (get a 1) m)
                  (blshift (get a 0) (- 32 m))) mask32)
       (band (bor (brshift (get a 0) m)
                  (blshift (get a 1) (- 32 m))) mask32)])))

(defn- w-shr
  "Shift a 64-bit word right by n (0 < n < 32)."
  [a n]
  [(brshift (get a 0) n)
   (band (bor (brshift (get a 1) n)
              (blshift (get a 0) (- 32 n))) mask32)])

(defn- w-ch [x y z]
  (w-xor (w-and x y) (w-and (w-not x) z)))

(defn- w-maj [x y z]
  (w-xor (w-xor (w-and x y) (w-and x z)) (w-and y z)))

(defn- w-s0 [x]
  (w-xor (w-xor (w-rotr x 28) (w-rotr x 34)) (w-rotr x 39)))

(defn- w-s1 [x]
  (w-xor (w-xor (w-rotr x 14) (w-rotr x 18)) (w-rotr x 41)))

(defn- w-g0 [x]
  (w-xor (w-xor (w-rotr x 1) (w-rotr x 8)) (w-shr x 7)))

(defn- w-g1 [x]
  (w-xor (w-xor (w-rotr x 19) (w-rotr x 61)) (w-shr x 6)))

(defn- sha512-block
  "Process one 128-byte block, updating the 8-word state array h
   (an array of [hi lo] pairs) in place."
  [h block]
  (let [bytes (string/bytes block)
        w @[]]
    (for t 0 16
      (let [o (* t 8)]
        (array/push w
          [(bor (bor (blshift (int/s64 (get bytes o)) 24)
                     (blshift (int/s64 (get bytes (+ o 1))) 16))
                (bor (blshift (int/s64 (get bytes (+ o 2))) 8)
                     (int/s64 (get bytes (+ o 3)))))
           (bor (bor (blshift (int/s64 (get bytes (+ o 4))) 24)
                     (blshift (int/s64 (get bytes (+ o 5))) 16))
                (bor (blshift (int/s64 (get bytes (+ o 6))) 8)
                     (int/s64 (get bytes (+ o 7)))))])))
    (for t 16 80
      (array/push w
        (w-add (w-add (w-g1 (get w (- t 2))) (get w (- t 7)))
               (w-add (w-g0 (get w (- t 15))) (get w (- t 16))))))
    (var a (get h 0))
    (var b (get h 1))
    (var c (get h 2))
    (var d (get h 3))
    (var e (get h 4))
    (var f (get h 5))
    (var g (get h 6))
    (var hh (get h 7))
    (for t 0 80
      (let [t1 (w-add (w-add (w-add (w-add hh (w-s1 e))
                                    (w-ch e f g))
                             (get sha512-k t))
                       (get w t))
            t2 (w-add (w-s0 a) (w-maj a b c))]
        (set hh g)
        (set g f)
        (set f e)
        (set e (w-add d t1))
        (set d c)
        (set c b)
        (set b a)
        (set a (w-add t1 t2))))
    (put h 0 (w-add (get h 0) a))
    (put h 1 (w-add (get h 1) b))
    (put h 2 (w-add (get h 2) c))
    (put h 3 (w-add (get h 3) d))
    (put h 4 (w-add (get h 4) e))
    (put h 5 (w-add (get h 5) f))
    (put h 6 (w-add (get h 6) g))
    (put h 7 (w-add (get h 7) hh))))

(defn sha512
  "SHA-512 of a byte string -> 64-byte digest string.
   Messages are assumed < 2^61 bytes (the 128-bit length
   field's high word is zero); all inputs here are tiny."
  [msg]
  (let [n (length msg)
        bitlen (* n 8)
        buf (buffer/new (+ n 1 16))]
    (buffer/push buf msg)
    (buffer/push-byte buf 128)
    (while (not= (mod (length buf) 128) 112)
      (buffer/push-byte buf 0))
    (for i 0 8 (buffer/push-byte buf 0))
    (for k 0 8
      (buffer/push-byte
        buf
        (s64->int (band (brshift (int/s64 bitlen) (* (- 7 k) 8))
                        (int/s64 255)))))
    (let [padded (string buf)
          h (array ;sha512-h0)]
      (var off 0)
      (while (< off (length padded))
        (sha512-block h (string/slice padded off (+ off 128)))
        (set off (+ off 128)))
      (let [out @""]
        (each word h
          (for j 0 4
            (buffer/push-byte
              out
              (s64->int (band (brshift (get word 0) (* (- 3 j) 8))
                              (int/s64 255)))))
          (for j 0 4
            (buffer/push-byte
              out
              (s64->int (band (brshift (get word 1) (* (- 3 j) 8))
                              (int/s64 255))))))
        (string out)))))

# --- Field arithmetic mod p = 2^255 - 19 (radix 2^26) --------------------
#
# A field element is an array of 10 int/s64 limbs, limb i
# covering bits [26i, 26i+26). All operations return FRESH,
# fully canonical arrays (< p). Canonicalization: after the
# limb reduction the value is < 2^260; split off bits >= 255
# (hi = limb9 >> 21, value = lo + hi*2^255, 2^255 == 19) and
# subtract p once if needed. The 608-fold below is the same
# identity one limb higher: 2^260 = 32 * 2^255 == 608 (mod p).

(def limb-mask (int/s64 67108863))
(def limb-base (int/s64 67108864))

(def p-limbs
  [(int/s64 67108845) (int/s64 67108863) (int/s64 67108863)
   (int/s64 67108863) (int/s64 67108863) (int/s64 67108863)
   (int/s64 67108863) (int/s64 67108863) (int/s64 67108863)
   (int/s64 2097151)])

(defn fe-zeros []
  @[s64-zero s64-zero s64-zero s64-zero s64-zero
    s64-zero s64-zero s64-zero s64-zero s64-zero])

(defn fe-one []
  (let [a (fe-zeros)]
    (put a 0 s64-one)
    a))

(defn fe-small [n]
  (let [a (fe-zeros)]
    (put a 0 (int/s64 n))
    a))

(defn- fe-propagate-0-8
  "Carry-propagate limbs 0..8 of array a in place."
  [a]
  (for i 0 9
    (let [c (brshift (get a i) 26)]
      (put a i (band (get a i) limb-mask))
      (put a (+ i 1) (+ (get a (+ i 1)) c))))
  a)

(defn- fe-fold-top
  "Fold the excess of limb 9 (bits >= 260, 2^260 == 608) into
   limb 0, then propagate limbs 0..8. Array a in place."
  [a]
  (let [e (brshift (get a 9) 26)]
    (put a 9 (band (get a 9) limb-mask))
    (put a 0 (+ (get a 0) (* (int/s64 608) e)))
    (fe-propagate-0-8 a))
  a)

(defn- fe-canon
  "Canonicalize array a in place (< p). Assumes limbs 0..8
   are < 2^26 and limb 9 is < 2^27."
  [a]
  (let [hi (brshift (get a 9) 21)]
    (put a 9 (band (get a 9) (int/s64 2097151)))
    (put a 0 (+ (get a 0) (* (int/s64 19) hi)))
    (fe-propagate-0-8 a)
    (let [t (fe-zeros)]
      (var borrow s64-zero)
      (for i 0 10
        (let [d (- (get a i) (get p-limbs i) borrow)]
          (if (< d s64-zero)
            (do (put t i (+ d limb-base)) (set borrow s64-one))
            (do (put t i d) (set borrow s64-zero)))))
      (when (= borrow s64-zero)
        (for i 0 10 (put a i (get t i))))))
  a)

(defn fe-add [a b]
  (let [r (fe-zeros)]
    (for i 0 10 (put r i (+ (get a i) (get b i))))
    (fe-propagate-0-8 r)
    (fe-fold-top r)
    (fe-canon r)))

(defn fe-sub [a b]
  (let [r (fe-zeros)]
    (for i 0 10
      (put r i (+ (- (get a i) (get b i))
                  (* (int/s64 2) (get p-limbs i)))))
    (fe-propagate-0-8 r)
    (fe-fold-top r)
    (fe-canon r)))

(defn fe-neg [a]
  (fe-sub (fe-zeros) a))

(defn fe-mul [a b]
  (let [s @[s64-zero s64-zero s64-zero s64-zero s64-zero
            s64-zero s64-zero s64-zero s64-zero s64-zero
            s64-zero s64-zero s64-zero s64-zero s64-zero
            s64-zero s64-zero s64-zero s64-zero]]
    (for i 0 10
      (for j 0 10
        (put s (+ i j)
             (+ (get s (+ i j)) (* (get a i) (get b j))))))
    (for i 0 18
      (let [c (brshift (get s i) 26)]
        (put s i (band (get s i) limb-mask))
        (put s (+ i 1) (+ (get s (+ i 1)) c))))
    (for j 0 9
      (put s j (+ (get s j) (* (int/s64 608) (get s (+ j 10))))))
    (let [r (array/slice s 0 10)]
      (fe-propagate-0-8 r)
      (fe-fold-top r)
      (fe-canon r))))

(defn fe-equal [a b]
  (var eq true)
  (for i 0 10
    (when (not= (get a i) (get b i))
      (set eq false)))
  eq)

(defn fe-is-zero [a]
  (var z true)
  (for i 0 10
    (when (not= (get a i) s64-zero)
      (set z false)))
  z)

(defn fe-is-odd [a]
  (= (band (get a 0) s64-one) s64-one))

(defn limbs-from-bytes
  "32-byte little-endian string -> 10 radix-2^26 limbs
   (exact conversion, no reduction)."
  [s]
  (let [bytes (string/bytes s)
        r (fe-zeros)]
    (for j 0 32
      (let [b (int/s64 (get bytes j))
            idx (div (* j 8) 26)
            shift (mod (* j 8) 26)]
        # Only the low (26 - shift) bits of this byte belong
        # in limb idx; the rest spill into limb idx + 1.
        # (Without the mask the overflowing bits would be
        # double-counted: once here, once by the carry
        # propagation in fe-canon.)
        (put r idx (+ (get r idx) (band (blshift b shift) limb-mask)))
        (when (> (+ shift 8) 26)
          (put r (+ idx 1)
               (+ (get r (+ idx 1))
                  (brshift b (- 26 shift)))))))
    r))

(defn fe-from-bytes
  "32-byte little-endian string (value < p, caller-checked)
   -> canonical field element."
  [s]
  (fe-canon (limbs-from-bytes s)))

(defn fe-to-bytes
  "Canonical field element -> 32-byte little-endian string."
  [a]
  (let [buf @""]
    (for j 0 32
      (let [idx (div (* j 8) 26)
            shift (mod (* j 8) 26)
            v (if (<= (+ shift 8) 26)
                (band (brshift (get a idx) shift) (int/s64 255))
                (band (bor (brshift (get a idx) shift)
                           (blshift (get a (+ idx 1)) (- 26 shift)))
                      (int/s64 255)))]
        (buffer/push-byte buf (s64->int v))))
    (string buf)))

(defn- exp-bit
  "Bit k of a 32-byte little-endian exponent string."
  [bytes k]
  (band (brshift (get bytes (div k 8)) (mod k 8)) 1))

(defn fe-pow
  "a^e mod p, e a 32-byte little-endian string."
  [a exp-bytes]
  (let [bytes (string/bytes exp-bytes)]
    (var top -1)
    (for k 0 256
      (when (= (exp-bit bytes k) 1)
        (set top k)))
    (var result (fe-one))
    (var k top)
    (while (>= k 0)
      (set result (fe-mul result result))
      (when (= (exp-bit bytes k) 1)
        (set result (fe-mul result a)))
      (-- k))
    result))

(defn- exp-bytes
  "Build a 32-byte little-endian exponent: first byte, then
   30 bytes of 0xFF, then the top byte."
  [first top]
  (let [buf @""]
    (buffer/push-byte buf first)
    (for i 0 30 (buffer/push-byte buf 255))
    (buffer/push-byte buf top)
    (string buf)))

# p - 2 = 2^255 - 21
(def p-minus-2-bytes (exp-bytes 235 127))
# (p - 5) / 8 = 2^252 - 3
(def p-minus-5-over-8-bytes (exp-bytes 253 15))
# (p - 1) / 4 = 2^253 - 5
(def p-minus-1-over-4-bytes (exp-bytes 251 31))

(defn fe-inv [a]
  (fe-pow a p-minus-2-bytes))

# --- curve constants ---------------------------------------------------------

# d = -121665 / 121666 mod p (computed, not hardcoded)
(def d-fe
  (fe-neg (fe-mul (fe-small 121665)
                  (fe-inv (fe-small 121666)))))

# sqrt(-1) = 2^((p-1)/4), computed once on first use
(var sqrt-m1 nil)

(defn- get-sqrt-m1 []
  (when (nil? sqrt-m1)
    (set sqrt-m1 (fe-pow (fe-small 2) p-minus-1-over-4-bytes)))
  sqrt-m1)

# L = 2^252 + 27742317777372353535851937790883648493
# (group order) and c = L - 2^252, as radix-2^26 limbs.
(def l-limbs
  (limbs-from-bytes
    (hex->bytes
      (string "edd3f55c1a631258d69cf7a2def9de14"
              "00000000000000000000000000000010"))))

(def c-limbs
  (limbs-from-bytes
    (hex->bytes
      (string "edd3f55c1a631258d69cf7a2def9de14"
              "00000000000000000000000000000000"))))

# p as little-endian bytes, for the y >= p check
(def p-bytes
  (let [buf @""]
    (buffer/push-byte buf 237)
    (for i 0 30 (buffer/push-byte buf 255))
    (buffer/push-byte buf 127)
    (string buf)))

(defn- bytes>=p?
  "True iff the 32-byte little-endian value is >= p."
  [s]
  (let [sb (string/bytes s)
        pb (string/bytes p-bytes)]
    (var gt false)
    (var decided false)
    (var k 31)
    (while (and (not decided) (>= k 0))
      (let [a (get sb k)
            b (get pb k)]
        (cond
          (> a b) (do (set gt true) (set decided true))
          (< a b) (do (set gt false) (set decided true))
          :else nil))
      (-- k))
    gt))

# --- scalar arithmetic mod L -------------------------------------------------

(defn- scalar-zeros []
  @[s64-zero s64-zero s64-zero s64-zero s64-zero
    s64-zero s64-zero s64-zero s64-zero s64-zero])

(defn- scalar-bit [limbs bit]
  (band (brshift (get limbs (div bit 26)) (mod bit 26)) s64-one))

(defn- scalar>=
  "True iff scalar a >= scalar b (limb-wise, top down)."
  [a b]
  (var gt false)
  (var decided false)
  (var i 9)
  (while (and (not decided) (>= i 0))
    (let [x (get a i)
          y (get b i)]
      (cond
        (> x y) (do (set gt true) (set decided true))
        (< x y) (do (set gt false) (set decided true))
        :else nil))
    (-- i))
  (if decided gt true))

(defn- scalar-propagate-0-8
  "Carry-propagate scalar limbs 0..8 in place."
  [a]
  (for i 0 9
    (let [c (brshift (get a i) 26)]
      (put a i (band (get a i) limb-mask))
      (put a (+ i 1) (+ (get a (+ i 1)) c))))
  a)

(defn- scalar-reduce-mod
  "Reduce a scalar < 2^260 (limbs 0..8 < 2^26) mod L in
   place: fold bits >= 252 via 2^252 == -c (mod L), then one
   conditional subtraction of L."
  [acc]
  (let [hi (brshift (get acc 9) 18)]
    (put acc 9 (band (get acc 9) (int/s64 262143)))
    # t = hi * c, as propagated limbs
    (let [t (scalar-zeros)]
      (for i 0 5
        (put t i (* (get c-limbs i) hi)))
      (for i 0 9
        (let [c (brshift (get t i) 26)]
          (put t i (band (get t i) limb-mask))
          (put t (+ i 1) (+ (get t (+ i 1)) c))))
      # acc = acc + L - t, with borrows
      (var borrow s64-zero)
      (for i 0 10
        (let [d (- (+ (get acc i) (get l-limbs i))
                   (+ (get t i) borrow))]
          (if (< d s64-zero)
            (do (put acc i (+ d limb-base)) (set borrow s64-one))
            (do (put acc i d) (set borrow s64-zero)))))
      # conditional subtract L if acc >= L
      (when (scalar>= acc l-limbs)
        (var borrow2 s64-zero)
        (for i 0 10
          (let [d (- (get acc i) (+ (get l-limbs i) borrow2))]
            (if (< d s64-zero)
              (do (put acc i (+ d limb-base)) (set borrow2 s64-one))
              (do (put acc i d) (set borrow2 s64-zero))))))))
  acc)

(defn- scalar-reduce
  "Reduce a 64-byte string (SHA-512 output) mod L, Horner
   from the most significant byte, reducing after each step."
  [h64]
  (let [hb (string/bytes h64)
        acc (scalar-zeros)]
    (for j 0 64
      (let [b (get hb (- 63 j))]
        (for i 0 10 (put acc i (* (get acc i) (int/s64 256))))
        (scalar-propagate-0-8 acc)
        (put acc 0 (+ (get acc 0) (int/s64 b)))
        (scalar-propagate-0-8 acc)
        (scalar-reduce-mod acc)))
    acc))

# --- points (extended twisted-Edwards coords, a = -1) -----------------------
#
# A point is {:x :y :t :z} of field elements, with x = X/Z,
# y = Y/Z, t = XY/Z. Addition/doubling are the Hisil et al.
# EFD formulas (add-2008-hwcd / dbl-2008-hwcd); note H = B -
# a*A = B + A in addition because a = -1.

(defn- identity-point []
  {:x (fe-zeros) :y (fe-one) :t (fe-zeros) :z (fe-one)})

(defn- point-add [p q]
  (let [a (fe-mul (p :x) (q :x))
        b (fe-mul (p :y) (q :y))
        c (fe-mul (fe-mul (p :t) d-fe) (q :t))
        d (fe-mul (p :z) (q :z))
        e (fe-sub (fe-sub (fe-mul (fe-add (p :x) (p :y))
                                  (fe-add (q :x) (q :y)))
                          a)
                  b)
        f (fe-sub d c)
        g (fe-add d c)
        h (fe-add b a)]
    {:x (fe-mul e f)
     :y (fe-mul g h)
     :t (fe-mul e h)
     :z (fe-mul f g)}))

(defn- point-double [p]
  (let [a (fe-mul (p :x) (p :x))
        b (fe-mul (p :y) (p :y))
        c (fe-mul (fe-small 2) (fe-mul (p :z) (p :z)))
        d (fe-neg a)
        e (fe-sub (fe-sub (fe-mul (fe-add (p :x) (p :y))
                                  (fe-add (p :x) (p :y)))
                          a)
                  b)
        g (fe-add d b)
        f (fe-sub g c)
        h (fe-sub d b)]
    {:x (fe-mul e f)
     :y (fe-mul g h)
     :t (fe-mul e h)
     :z (fe-mul f g)}))

(defn- scalar-mult
  "Scalar multiplication by double-and-add from bit 252 down
   to bit 0 (the scalar is < L < 2^253)."
  [p scalar-limbs]
  (var r (identity-point))
  (for k 0 253
    (let [bit (- 252 k)]
      (set r (point-double r))
      (when (= (scalar-bit scalar-limbs bit) s64-one)
        (set r (point-add r p)))))
  r)

(defn point-encode
  "Encode a point to its 32-byte compressed form (y bytes,
   little-endian, with the top bit set iff x is odd)."
  [p]
  (let [zi (fe-inv (p :z))
        x (fe-mul (p :x) zi)
        y (fe-mul (p :y) zi)
        bytes (fe-to-bytes y)]
    (if (fe-is-odd x)
      (let [b (string/bytes bytes)
            buf @""]
        (for i 0 31 (buffer/push-byte buf (get b i)))
        (buffer/push-byte buf (bor (get b 31) 128))
        (string buf))
      bytes)))

(defn decompress-point
  "Decompress a 32-byte point encoding. Returns the point
   {:x :y :t :z} or nil when the encoding is invalid (y >= p
   or x has no square root). x = (u*v^3)*(u*v^7)^((p-5)/8)
   with u = y^2-1, v = d*y^2+1; the v*x^2 = -u case is fixed
   by multiplying by sqrt(-1)."
  [s]
  (if (not= (length s) 32)
    nil
    (let [bytes (string/bytes s)
          sign (= (band (get bytes 31) 128) 128)
          y-bytes (let [buf @""]
                    (for i 0 31 (buffer/push-byte buf (get bytes i)))
                    (buffer/push-byte buf (band (get bytes 31) 127))
                    (string buf))]
      (if (bytes>=p? y-bytes)
        nil
        (let [y (fe-from-bytes y-bytes)
              y2 (fe-mul y y)
              u (fe-sub y2 (fe-one))
              v (fe-add (fe-mul d-fe y2) (fe-one))
              v3 (fe-mul (fe-mul v v) v)
              v7 (fe-mul (fe-mul v3 v3) v)
              x (fe-mul (fe-pow (fe-mul u v7) p-minus-5-over-8-bytes)
                        (fe-mul u v3))
              vx2 (fe-mul v (fe-mul x x))
              outcome (cond
                        (fe-equal vx2 u) :ok
                        (fe-equal vx2 (fe-neg u)) :neg
                        :else :fail)]
          (if (= outcome :fail)
            nil
            (do (var xx x)
                (when (= outcome :neg)
                  (set xx (fe-mul x (get-sqrt-m1))))
                (when (not= (fe-is-odd xx) sign)
                  (set xx (fe-neg xx)))
                {:x xx :y y :t (fe-mul xx y) :z (fe-one)})))))))

(def base-point-bytes
  (hex->bytes
    "5866666666666666666666666666666666666666666666666666666666666666"))

(def base-point (decompress-point base-point-bytes))

# --- verification --------------------------------------------------------------

(defn ed25519-verify
  "Verify an Ed25519 signature (RFC 8032). Returns
   {:valid bool :error-code int}: 0 = valid, 1 = invalid
   signature, 2 = invalid input (empty message, signature
   != 64 bytes, public key != 32 bytes, or an undecodable
   public key). The verification equation is [S]B = R + [k]A
   with k = SHA-512(R || A || M) mod L."
  [message signature public-key]
  (cond
    (= (length message) 0) {:valid false :error-code 2}
    (not= (length signature) 64) {:valid false :error-code 2}
    (not= (length public-key) 32) {:valid false :error-code 2}
    :else
    (let [a (decompress-point public-key)]
      (if (nil? a)
        {:valid false :error-code 2}
        (let [r-bytes (string/slice signature 0 32)
              s-bytes (string/slice signature 32 64)
              s-limbs (limbs-from-bytes s-bytes)]
          (if (scalar>= s-limbs l-limbs)
            {:valid false :error-code 1}
            (let [r (decompress-point r-bytes)]
              (if (nil? r)
                {:valid false :error-code 1}
                (let [h (sha512 (string r-bytes public-key message))
                      k (scalar-reduce h)
                      sb (scalar-mult base-point s-limbs)
                      ka (scalar-mult a k)
                      chk (point-add r ka)]
                  (if (= (point-encode sb) (point-encode chk))
                    {:valid true :error-code 0}
                    {:valid false :error-code 1}))))))))))
