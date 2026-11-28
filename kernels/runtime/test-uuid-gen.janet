# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-uuid-gen.janet — reference
# equivalence tests for K37 (uuid-gen.janet).
#
# References:
#  R1 — src/doomsun/solarium/util.cljs: gen-uuid is
#       (str (random-uuid)) — a real RFC 4122 v4 UUID.
#  R2 — audit/kernels.md K37: the snapkitty uuid is
#       (str (js/Math.random)), NOT a UUID, and must be
#       replaced, not ported.
#
# Randomness is injected as a byte source, so every
# expected UUID below is computed from known input bytes,
# not from a random draw.
#
# Run: janet test-uuid-gen.janet
#      (from kernels/runtime/).

(import ./uuid-gen :as u)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn fixed-source [bytes]
  (fn [n] bytes))

(defn main [& args]
  # --- known vectors: version/variant bits forced (D2) ---
  (check "uuid-bytes-0-to-15"
         (u/gen-uuid (fixed-source [0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15]))
         "00010203-0405-4607-8809-0a0b0c0d0e0f")
  (check "uuid-all-ff"
         (u/gen-uuid (fixed-source [255 255 255 255 255 255 255 255
                                    255 255 255 255 255 255 255 255]))
         "ffffffff-ffff-4fff-bfff-ffffffffffff")
  (check "uuid-all-zero"
         (u/gen-uuid (fixed-source [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]))
         "00000000-0000-4000-8000-000000000000")
  # Only bytes 6 and 8 are modified; the rest pass through.
  (check "uuid-passes-through"
         (u/gen-uuid (fixed-source [0xDE 0xAD 0xBE 0xEF 0x01 0x23 0x45 0x67
                                    0x89 0xAB 0xCD 0xEF 0x11 0x22 0x33 0x44]))
         "deadbeef-0123-4567-89ab-cdef11223344")
  # Byte 6 keeps its low nibble; byte 8 keeps its low 6 bits.
  (check "uuid-low-nibble-kept"
         (u/gen-uuid (fixed-source [0 0 0 0 0 0 0xAB 0 0xCD 0 0 0 0 0 0 0]))
         "00000000-0000-4b00-8d00-000000000000")
  # Determinism: same source, same UUID.
  (check "uuid-deterministic"
         (= (u/gen-uuid (fixed-source [1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16]))
            (u/gen-uuid (fixed-source [1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16])))
         true)
  # Different sources differ.
  (check "uuid-differs"
         (not= (u/gen-uuid (fixed-source [1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16]))
               (u/gen-uuid (fixed-source [2 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16])))
         true)
  # A buffer source works too.
  (check "uuid-buffer-source"
         (u/gen-uuid (fn [n] (buffer/new-filled 16 0)))
         "00000000-0000-4000-8000-000000000000")
  (check-err "uuid-short-source"
             (fn [] (u/gen-uuid (fixed-source [1 2 3])))
             "must return 16 bytes")

  # --- validation ---
  (check "valid-v4" (u/uuid-v4? "00010203-0405-4607-8809-0a0b0c0d0e0f")
         true)
  (check "valid-v4-variant-9"
         (u/uuid-v4? "00000000-0000-4000-9000-000000000000") true)
  (check "valid-v4-variant-a"
         (u/uuid-v4? "00000000-0000-4000-a000-000000000000") true)
  (check "valid-v4-variant-b"
         (u/uuid-v4? "00000000-0000-4000-b000-000000000000") true)
  (check "invalid-wrong-version"
         (u/uuid-v4? "00000000-0000-5000-8000-000000000000") false)
  (check "invalid-variant-0"
         (u/uuid-v4? "00000000-0000-4000-0000-000000000000") false)
  (check "invalid-variant-c"
         (u/uuid-v4? "00000000-0000-4000-c000-000000000000") false)
  (check "invalid-short" (u/uuid-v4? "0000-4000-8000") false)
  (check "invalid-dashes"
         (u/uuid-v4? "00000000000040008000000000000000") false)
  (check "invalid-non-hex"
         (u/uuid-v4? "zzzzzzzz-0000-4000-8000-000000000000") false)
  (check "invalid-non-string" (u/uuid-v4? 42) false)
  # The snapkitty "uuid" (D1) is not a UUID.
  (check "snapkitty-math-random-is-not-uuid"
         (u/uuid-v4? "0.123456789") false)

  # --- default source: shape only (values are random) ---
  (let [a (u/gen-uuid)
        b (u/gen-uuid)]
    (check "default-source-valid-a" (u/uuid-v4? a) true)
    (check "default-source-valid-b" (u/uuid-v4? b) true)
    (check "default-source-length" (length a) 36))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
