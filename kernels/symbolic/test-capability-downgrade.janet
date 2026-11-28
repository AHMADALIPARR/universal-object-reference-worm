# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-capability-downgrade.janet — reference
# equivalence tests for K20 (capability downgrade shift).
#
# References:
#  R1 — src/snapkitty/lisp/emojiscript.cljs:
#       capability-downgrade = (max 0 (rights >> (from - to))).
#  R2 — test/emojiscript_tests.cljs
#       test-semantic-pass-readonly: 255 downgrades to a
#       value < 255 (defaults from=7 to=3, shift 4).
#  R3 — audit K20 points 3/5: JS masks shift counts mod 32
#       and coerces rights to 32 bits; a negative shift
#       silently becomes a large shift in the original.
#       The Janet version rejects from < to (D1).
#
# Run: janet test-capability-downgrade.janet (from kernels/symbolic/).

(import ./capability-downgrade :as cap)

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

(defn main [& args]
  # --- the R2 vector, computed (D1/D2) ---
  (check "downgrade-255-defaults" (cap/capability-downgrade (int/s64 255) 7 3) (int/s64 15))
  (check "downgrade-255-lt-255"
         (< (cap/capability-downgrade (int/s64 255) 7 3) (int/s64 255)) true)
  # --- shift arithmetic ---
  (check "downgrade-shift-0" (cap/capability-downgrade (int/s64 255) 7 7) (int/s64 255))
  (check "downgrade-shift-1" (cap/capability-downgrade (int/s64 256) 7 6) (int/s64 128))
  (check "downgrade-shift-7" (cap/capability-downgrade (int/s64 256) 7 0) (int/s64 2))
  (check "downgrade-zero" (cap/capability-downgrade (int/s64 0) 7 3) (int/s64 0))
  (check "downgrade-one" (cap/capability-downgrade (int/s64 1) 7 3) (int/s64 0))
  # --- clamp at zero (D3) ---
  (check "downgrade-negative-rights"
         (cap/capability-downgrade (int/s64 -1) 7 3) (int/s64 0))
  (check "downgrade-negative-shifted"
         (cap/capability-downgrade (int/s64 -16) 7 3) (int/s64 0))
  # --- 32-bit coercion (D2) ---
  (check "to-i32-max" (cap/to-i32 (int/s64 2147483647)) (int/s64 2147483647))
  (check "to-i32-overflow" (cap/to-i32 (int/s64 2147483648)) (int/s64 -2147483648))
  (check "to-i32-all-bits" (cap/to-i32 (int/s64 4294967295)) (int/s64 -1))
  (check "to-i32-negative" (cap/to-i32 (int/s64 -1)) (int/s64 -1))
  (check "downgrade-wide-rights"
         (cap/capability-downgrade (int/s64 4294967295) 7 3) (int/s64 0))
  # --- explicit validation (D1, R3) ---
  (check-err "downgrade-from-lt-to"
             (fn [] (cap/capability-downgrade (int/s64 255) 3 7))
             "from-level must be >= to-level")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
