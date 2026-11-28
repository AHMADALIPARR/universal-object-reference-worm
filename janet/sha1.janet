# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: sha1-hex is deterministic: the same input always yields the same 160-bit digest, matching the FIPS 180-1 test vectors.

# janet/sha1.janet — SHA-1 (FIPS 180-1), pure Janet.
#
# Written for K5 (the uuid-v5 kernel needs SHA-1; Janet's
# crypto module has no sha1). The implementation is the
# standard algorithm: padding, 80 rounds, 5 state words.
#
# Janet has no int/u32 type, so all arithmetic is int/s64
# with an explicit 32-bit mask (u32) after every operation
# that can exceed 32 bits. This matches the spec's mod-2^32
# additions and 32-bit rotates exactly.
#
# Verified against the FIPS 180-1 test vectors (see
# test-sha1.janet): "" -> da39a3ee..., "abc" ->
# a9993e36..., and the 56-byte "abcdbcdec..." vector.

(def mask32 (int/s64 0xFFFFFFFF))
(defn u32 [x] (band x mask32))

(defn rotl32 [x n]
  (u32 (bor (blshift x n) (brshift x (- 32 n)))))

(defn sha1-hex [input]
  (let [msg (if (string? input) input (string input))
        # --- Padding ---
        bitlen (* (length msg) 8)
        padded (do
                 (var p (buffer msg))
                 (buffer/push-byte p 0x80)
                 (while (not= (% (length p) 64) 56)
                   (buffer/push-byte p 0))
                 # 64-bit big-endian bit length. NOTE: bitlen must
                 # be int/s64 here — brshift on a DOUBLE wraps the
                 # shift mod 32, so a 32-bit shift would return the
                 # value unchanged and corrupt the length. And
                 # buffer/push-byte wants a plain number, not an
                 # int/s64, so the byte is converted back.
                 (let [bl64 (int/s64 bitlen)]
                   (each i (range 8)
                     (buffer/push-byte
                       p (scan-number
                           (string (band (brshift bl64 (* 8 (- 7 i))) 0xFF))))))
                 p)]
    (var s0 (int/s64 0x67452301))
    (var s1 (int/s64 0xEFCDAB89))
    (var s2 (int/s64 0x98BADCFE))
    (var s3 (int/s64 0x10325476))
    (var s4 (int/s64 0xC3D2E1F0))
    # --- Process each 64-byte block ---
    (var off 0)
    (while (< off (length padded))
      (let [w @[]]
        # First 16 words, big-endian.
        (each i (range 16)
          (array/push w (u32 (+ (blshift (get padded (+ off (* i 4))) 24)
                                (blshift (get padded (+ off (* i 4) 1)) 16)
                                (blshift (get padded (+ off (* i 4) 2)) 8)
                                (get padded (+ off (* i 4) 3))))))
        # Extend to 80 words.
        (each i (range 16 80)
          (array/push w (rotl32 (bxor (bxor (get w (- i 3)) (get w (- i 8)))
                                      (bxor (get w (- i 14)) (get w (- i 16)))) 1)))
        (var a s0) (var b s1) (var c s2) (var d s3) (var e s4)
        (each i (range 80)
          (let [f (cond (< i 20) (bor (band b c) (band (band (bnot b) mask32) d))
                        (< i 40) (bxor (bxor b c) d)
                        (< i 60) (bor (bor (band b c) (band b d)) (band c d))
                        (bxor (bxor b c) d))
                k (cond (< i 20) (int/s64 0x5A827999)
                        (< i 40) (int/s64 0x6ED9EBA1)
                        (< i 60) (int/s64 0x8F1BBCDC)
                        (int/s64 0xCA62C1D6))
                temp (u32 (+ (+ (+ (+ (rotl32 a 5) f) e) k) (get w i)))]
            (set e d)
            (set d c)
            (set c (rotl32 b 30))
            (set b a)
            (set a temp)))
        (set s0 (u32 (+ s0 a)))
        (set s1 (u32 (+ s1 b)))
        (set s2 (u32 (+ s2 c)))
        (set s3 (u32 (+ s3 d)))
        (set s4 (u32 (+ s4 e))))
      (set off (+ off 64)))
    # --- Output: 5 words, big-endian hex ---
    (string/format "%08x%08x%08x%08x%08x" s0 s1 s2 s3 s4)))
