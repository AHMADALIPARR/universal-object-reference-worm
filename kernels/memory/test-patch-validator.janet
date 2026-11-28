# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-patch-validator.janet — reference
# equivalence tests for K25 (opcode whitelist patch
# validation).
#
# References:
#  R1 — src/snapkitty/lisp/mutation/patch_validator.cljs:
#       valid-opcodes (31 opcodes) / validate-patch /
#       patch-gate-passed? / apply-patch.
#  R2 — audit K25 point 4: as written, validate-patch
#       always returns [], so the gate reduces to old !=
#       new. The Janet version collects errors properly
#       (D1); the tests below prove the whitelist actually
#       gates — an invalid opcode is reported AND blocks
#       the patch.
#
# Run: janet test-patch-validator.janet (from kernels/memory/).

(import ./patch-validator :as pv)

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
  # --- the 31-opcode set (R1) ---
  # NOTE: the audit says 30, but the source file lists 31
  # keywords (counted twice from patch_validator.cljs) —
  # the implementation follows the source, and the test
  # asserts 31.
  (check "opcode-count" (length (keys pv/valid-opcodes)) 31)
  (check "opcode-const" (get pv/valid-opcodes :const) true)
  (check "opcode-halt" (get pv/valid-opcodes :halt) true)
  (check "opcode-patch-code" (get pv/valid-opcodes :patch-code) true)
  (check "opcode-rollback-generation"
         (get pv/valid-opcodes :rollback-generation) true)
  (check "opcode-not-in-set" (get pv/valid-opcodes :bogus) nil)
  # --- validate-patch (R1, R2) ---
  (check "validate-empty" (pv/validate-patch []) [])
  (check "validate-valid"
         (pv/validate-patch [[:const 1] [:push 2] [:call :f] [:return]])
         [])
  (check "validate-one-bad"
         (pv/validate-patch [[:const 1] [:bogus 2]])
         ["Invalid opcode: :bogus"])
  # The fix (D1): MULTIPLE errors are all collected — the
  # original always returned [].
  (check "validate-collects-all-errors"
         (pv/validate-patch [[:bogus 1] [:const 2] [:nope 3]])
         ["Invalid opcode: :bogus" "Invalid opcode: :nope"])
  (check "validate-non-collection"
         (pv/validate-patch "not-a-collection")
         ["Instructions not a collection"])
  (check "validate-non-collection-nil"
         (pv/validate-patch nil)
         ["Instructions not a collection"])
  # --- patch-gate-passed? (R1) ---
  (check "gate-passes"
         (pv/patch-gate-passed? [[:const 1]] [[:const 2]]) true)
  (check "gate-fails-same"
         (pv/patch-gate-passed? [[:const 1]] [[:const 1]]) false)
  (check "gate-fails-invalid-new"
         (pv/patch-gate-passed? [[:const 1]] [[:bogus 2]]) false)
  (check "gate-fails-invalid-and-same"
         (pv/patch-gate-passed? [[:bogus 1]] [[:bogus 1]]) false)
  # --- apply-patch (R1) ---
  (let [obj {:name "f" :instructions [[:const 1]]}
        patched (pv/apply-patch obj [[:const 1]] [[:const 2] [:return]])]
    (check "apply-replaces"
           (patched :instructions) [[:const 2] [:return]])
    (check "apply-keeps-other-keys" (patched :name) "f")
    (check "apply-does-not-mutate"
           (obj :instructions) [[:const 1]]))
  (check-err "apply-fails-same"
             (fn [] (pv/apply-patch {:instructions [[:const 1]]}
                                    [[:const 1]] [[:const 1]]))
             "Patch validation failed")
  (check-err "apply-fails-invalid"
             (fn [] (pv/apply-patch {:instructions [[:const 1]]}
                                    [[:const 1]] [[:bogus 2]]))
             "Patch validation failed")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
