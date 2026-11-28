# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: djb2-hash is deterministic with h0 = 5381 and h(i+1) = ((h(i) * 33) XOR code(i)) mod 2^32 over UTF-16 code units, so the same string always yields the same 32-bit hash.

# kernels/arithmetic/djb2.janet — K40: djb2 string hash
# (WORM seal component).
#
# Native Janet synthesis of the original:
#   governance/worm-chain.mjs (djb2)
# See audit/kernels.md K40.
#
#   h0 = 5381
#   h(i+1) = ((h(i) * 33) XOR code(i)) over UTF-16 code units
#   seal = hex8(h >>> 0) + "-worm-" + hex(length)
#
# Translation notes (deviations from the original, each
# documented):
#  D1. 32-bit wraparound is explicit. JS does it implicitly:
#      `h * 33` may exceed 32 bits, `^` coerces both sides
#      to signed 32-bit (ToInt32), and `>>> 0` restores
#      unsigned. Janet int/s64 arithmetic is exact, so each
#      step masks to the low 32 bits with (band ... mask32)
#      before and after the XOR, which is exactly the
#      ToInt32-then-unsigned conversion.
#  D2. UTF-16 code units, not UTF-8 bytes. Janet strings
#      are UTF-8; JS strings are UTF-16. `utf16-units`
#      decodes the UTF-8 bytes into code units, emitting a
#      surrogate pair for code points above U+FFFF (as JS
#      does for astral characters). ASCII strings agree
#      byte-for-byte; the length suffix is the UTF-16 code
#      unit count, matching JS `str.length`.
#  D3. This is a checksum, not a cryptographic hash (audit
#      K40 point 6). It is kept for seal-format parity with
#      the existing ledger only; security rests on the
#      accompanying SHA-256 (K41). Do not use it as a
#      security primitive.

(def djb2-seed (int/s64 5381))
(def mask32 (int/s64 0xFFFFFFFF))

(defn utf16-units [s]
  # Decode a UTF-8 Janet string into a tuple of UTF-16 code
  # units (plain ints). Invalid UTF-8 bytes are passed
  # through as single units (matching nothing in JS — they
  # cannot occur in a valid JS string either; documented so
  # the behaviour is defined, not silent).
  (let [bs (string/bytes s)
        n (length bs)
        out @[]]
    (var i 0)
    (while (< i n)
      (let [b (get bs i)]
        (cond
          (< b 128)
          (do (array/push out b) (++ i))
          (and (>= b 192) (< b 224))
          (if (>= (+ i 1) n)
            (do (array/push out b) (++ i))
            (do (array/push out (bor (blshift (band b 0x1F) 6)
                                     (band (get bs (+ i 1)) 0x3F)))
                (+= i 2)))
          (and (>= b 224) (< b 240))
          (if (>= (+ i 2) n)
            (do (array/push out b) (++ i))
            (do (array/push out (bor (blshift (band b 0x0F) 12)
                                     (blshift (band (get bs (+ i 1)) 0x3F) 6)
                                     (band (get bs (+ i 2)) 0x3F)))
                (+= i 3)))
          (and (>= b 240) (< b 248))
          (if (>= (+ i 3) n)
            (do (array/push out b) (++ i))
            (let [cp (bor (blshift (band b 0x07) 18)
                          (blshift (band (get bs (+ i 1)) 0x3F) 12)
                          (blshift (band (get bs (+ i 2)) 0x3F) 6)
                          (band (get bs (+ i 3)) 0x3F))
                  v (- cp 0x10000)]
              (array/push out (+ 0xD800 (brshift v 10)))
              (array/push out (+ 0xDC00 (band v 0x3FF)))
              (+= i 4)))
          (do (array/push out b) (++ i)))))
    (tuple ;out)))

(defn djb2-hash [s]
  # The raw unsigned 32-bit hash as an int/s64 (the value
  # of `h >>> 0` in the original).
  (var h djb2-seed)
  (each code (utf16-units s)
    (set h (band (bxor (band (* h 33) mask32) code) mask32)))
  h)

(defn djb2 [s]
  # The seal string: 8 hex digits (zero-padded) + "-worm-"
  # + the UTF-16 length in hex (no padding, as in the
  # original's `length.toString(16)`).
  (let [h (djb2-hash s)
        n (length (utf16-units s))]
    (string (string/format "%08x" (scan-number (string h))) "-worm-"
            (string/format "%x" n))))
