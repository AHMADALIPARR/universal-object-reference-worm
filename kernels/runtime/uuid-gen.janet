# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Every generated UUID matches the 8-4-4-4-12 lowercase-hex shape with version nibble 4 and variant nibble 8/9/a/b, and uuid-v4? accepts exactly those strings.

# kernels/runtime/uuid-gen.janet — K37: UUID generation.
#
# Native Janet synthesis of the original ClojureScript:
#   src/doomsun/solarium/util.cljs (gen-uuid)
#   src/snapkitty/lisp/mcp/util.cljs (uuid)
# See audit/kernels.md K37 and the 13-point analysis there.
#
# The Solarium behavior is translated: a real RFC 4122
# version-4 UUID from 16 random bytes. Randomness is
# injected as a byte-source function argument so tests are
# deterministic.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The snapkitty `uuid` is NOT ported. It returns
#      `(str (js/Math.random))` — a decimal string like
#      "0.123456789", not a UUID, with ~52 bits of entropy
#      and no uniqueness guarantee (audit K37 points 2 and
#      13). `gen-uuid` replaces it everywhere.
#  D2. Version and variant bits are set exactly per RFC
#      4122 §4.4: byte 6 is 0x40 | (b & 0x0f) (version 4),
#      byte 8 is 0x80 | (b & 0x3f) (variant 10xx). The
#      original's `(random-uuid)` does this in the JVM;
#      the Janet version does it explicitly on the injected
#      bytes.
#  D3. The default byte source uses `math/random` (a
#      non-cryptographic PRNG). Callers that need
#      cryptographic randomness inject a source backed by
#      the OS (e.g. /dev/urandom). The byte source takes a
#      count and returns a buffer or array of that many
#      byte values; a short source is an error.
#  D4. Output is lowercase hex in 8-4-4-4-12 groups.

(defn default-byte-source [n]
  # math/random doubles in [0,1) -> bytes. See D3.
  (let [buf (buffer/new n)]
    (for i 0 n
      (buffer/push-byte buf (math/floor (* 256 (math/random)))))
    buf))

(defn byte-hex [b]
  (string/format "%02x" b))

(defn gen-uuid [&opt byte-source]
  # A random RFC 4122 v4 UUID string.
  (let [source (or byte-source default-byte-source)
        bytes (source 16)]
    (if (not= (length bytes) 16)
      (error "Byte source must return 16 bytes"))
    (let [b (buffer/new 16)]
      (each x bytes (buffer/push-byte b x))
      # Version 4 in byte 6, variant 10xx in byte 8 (D2).
      (put b 6 (bor 0x40 (band (get b 6) 0x0F)))
      (put b 8 (bor 0x80 (band (get b 8) 0x3F)))
      (let [hex (string ;(map byte-hex b))]
        (string (slice hex 0 8) "-"
                (slice hex 8 12) "-"
                (slice hex 12 16) "-"
                (slice hex 16 20) "-"
                (slice hex 20 32))))))

(defn uuid-v4? [s]
  # Validate the 8-4-4-4-12 shape with version nibble 4
  # and variant nibble 8/9/a/b. Returns a boolean.
  (if (and (string? s)
           (= (length s) 36)
           (= (get s 8) 45) (= (get s 13) 45)
           (= (get s 18) 45) (= (get s 23) 45)
           (= (get s 14) 52) # "4"
           (index-of (get s 19) [56 57 97 98]) # "8" "9" "a" "b"
           (all (fn [i]
                  (let [c (get s i)]
                    (or (and (>= c 48) (<= c 57))
                        (and (>= c 97) (<= c 102)))))
                (filter (fn [i]
                          (not (index-of i [8 13 18 23 14 19])))
                        (range 36))))
    true
    false))
