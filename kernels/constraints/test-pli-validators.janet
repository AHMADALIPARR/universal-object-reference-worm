# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-pli-validators.janet — K119 tests.
#
# References:
#  R1 — pli-formalization/src/M01_PrimitiveTypes.pli: the 12
#       validators, enum tables, constants, the 7-boundary
#       invariant check, module state.
#  R2 — pli-formalization/checkers/CHECK01_Invariants.pli:
#       the 17 invariant checkers and the comprehensive runner.
#  R3 — pli-formalization/tests/T01_PrimitiveTypes_Tests.pli:
#       the 25 tests in families T01.A-T01.G and the runner.
#
# Run: janet test-pli-validators.janet (from kernels/constraints/).

(import ./pli-validators :as pli)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- constants (M01 section 9) ---
  (check "const-max-object-id" pli/max-object-id 2147483647)
  (check "const-max-code-id" pli/max-code-id 2147483647)
  (check "const-max-frame-id" pli/max-frame-id 2147483647)
  (check "const-max-generation" pli/max-generation 2147483647)
  (check "const-max-frame-depth" pli/max-frame-depth 10000)
  (check "const-max-stack-depth" pli/max-stack-depth 100000)
  (check "const-max-mutation-journal" pli/max-mutation-journal 1000000)
  (check "const-format-version" pli/world-format-version 256)
  (check "const-endianness" pli/world-endianness 4660)
  (check "const-dump-magic" pli/dump-magic "LISP")
  (check "const-digest-length" pli/digest-length 32)

  # --- module state (D8) ---
  (check "state-initial" (pli/module-state :initialized) false)
  (check "state-version" (pli/module-state :module-version) 1)
  (check "init-returns-true" (pli/init-primitive-types) true)
  (check "state-initialized" (pli/module-state :initialized) true)

  # --- enum tables: spot values, sizes, reverse lookups ---
  (check "enum-value-kind-nil" (pli/value-kinds :nil) 1)
  (check "enum-value-kind-symbol" (pli/value-kinds :symbol) 7)
  (check "enum-value-kind-cons" (pli/value-kinds :cons) 8)
  (check "enum-value-kind-cap-ref" (pli/value-kinds :capability-ref) 17)
  (check "enum-value-kind-unknown" (pli/value-kinds :unknown) 255)
  (check "enum-value-kind-count" (length pli/value-kinds) 18)
  (check "enum-value-kind-name-1" (pli/value-kind-name 1) :nil)
  (check "enum-value-kind-name-255" (pli/value-kind-name 255) :unknown)
  (check "enum-value-kind-name-18" (pli/value-kind-name 18) nil)
  (check "enum-opcode-const" (pli/opcodes :const) 1)
  (check "enum-opcode-halt" (pli/opcodes :halt) 30)
  (check "enum-opcode-count" (length pli/opcodes) 30)
  (check "enum-opcode-no-make-closure" (pli/opcodes :make-closure) nil)
  (check "enum-opcode-name-30" (pli/opcode-name 30) :halt)
  (check "enum-opcode-name-31" (pli/opcode-name 31) nil)
  (check "enum-step-result-count" (length pli/step-result-kinds) 5)
  (check "enum-step-result-stepped" (pli/step-result-kinds :stepped) 1)
  (check "enum-step-result-trapped" (pli/step-result-kinds :trapped-with) 5)
  (check "enum-mutation-target-count" (length pli/mutation-target-kinds) 5)
  (check "enum-mutation-target-cap" (pli/mutation-target-kinds :capability) 5)
  (check "enum-mutation-op-count" (length pli/mutation-operation-kinds) 11)
  (check "enum-mutation-op-rollback" (pli/mutation-operation-kinds :rollback-gen) 11)
  (check "enum-capability-count" (length pli/capability-kinds) 8)
  (check "enum-capability-foreign" (pli/capability-kinds :foreign-runtime) 8)
  (check "enum-policy-count" (length pli/restoration-policies) 4)
  (check "enum-policy-snapshot" (pli/restoration-policies :snapshot) 4)
  (check "enum-validation-status-count" (length pli/validation-statuses) 8)
  (check "enum-validation-status-valid" (pli/validation-statuses :valid) 0)
  (check "enum-validation-status-checksum" (pli/validation-statuses :checksum-fail) 7)
  (check "enum-execution-status-count" (length pli/execution-statuses) 4)
  (check "enum-execution-status-suspended" (pli/execution-statuses :suspended) 4)

  # --- the 12 validators: boundaries ---
  # validate-object-id: (0, MAX].
  (check "valid-obj-1" (pli/validate-object-id 1) true)
  (check "valid-obj-max" (pli/validate-object-id 2147483647) true)
  (check "valid-obj-0" (pli/validate-object-id 0) false)
  (check "valid-obj-neg" (pli/validate-object-id -1) false)
  (check "valid-obj-over" (pli/validate-object-id 2147483648) false)
  (check "valid-obj-frac" (pli/validate-object-id 1.5) false)
  (check "valid-obj-str" (pli/validate-object-id "1") false)
  (check "valid-obj-nil" (pli/validate-object-id nil) false)
  # validate-generation: strictly increasing, within bounds.
  (check "valid-gen-11-10" (pli/validate-generation 11 10) true)
  (check "valid-gen-1-0" (pli/validate-generation 1 0) true)
  (check "valid-gen-max" (pli/validate-generation 2147483647 2147483646) true)
  (check "valid-gen-equal" (pli/validate-generation 5 5) false)
  (check "valid-gen-decreasing" (pli/validate-generation 15 20) false)
  (check "valid-gen-over-max" (pli/validate-generation 2147483648 1) false)
  # Quirk, as written: the PL/I check is only "strictly
  # increasing and <= MAX" — it never rejects a negative
  # generation, so (-1, -2) is valid.
  (check "valid-gen-neg" (pli/validate-generation -1 -2) true)
  # is-primitive-kind / is-composite-kind (D4: the kind-17 gap).
  (check "prim-nil" (pli/is-primitive-kind 1) true)
  (check "prim-symbol" (pli/is-primitive-kind 7) true)
  (check "prim-cons" (pli/is-primitive-kind 8) false)
  (check "prim-0" (pli/is-primitive-kind 0) false)
  (check "prim-kw" (pli/is-primitive-kind :nil) true)
  (check "prim-kw-cons" (pli/is-primitive-kind :cons) false)
  (check "prim-unknown-kw" (pli/is-primitive-kind :nope) false)
  (check "comp-cons" (pli/is-composite-kind 8) true)
  (check "comp-handler" (pli/is-composite-kind 16) true)
  (check "comp-nil" (pli/is-composite-kind 1) false)
  (check "comp-17" (pli/is-composite-kind 17) false)
  (check "prim-17" (pli/is-primitive-kind 17) false)
  (check "comp-kw" (pli/is-composite-kind :cons) true)
  (check "comp-255" (pli/is-composite-kind 255) false)
  (check "prim-255" (pli/is-primitive-kind 255) false)
  # D5: kinds 18..254 are unclassified.
  (check "kind-18-neither"
         (and (not (pli/is-primitive-kind 18))
              (not (pli/is-composite-kind 18))) true)
  (check "kind-254-neither"
         (and (not (pli/is-primitive-kind 254))
              (not (pli/is-composite-kind 254))) true)
  # Every value kind 1..17 is exactly one of primitive,
  # composite, or the kind-17 gap.
  (let [classified (tuple ;(map (fn [n]
                                   (cond (pli/is-primitive-kind n) :primitive
                                         (pli/is-composite-kind n) :composite
                                         :gap))
                                 (range 1 18)))]
    (check "kind-classification"
           classified
           [:primitive :primitive :primitive :primitive :primitive
            :primitive :primitive :composite :composite :composite
            :composite :composite :composite :composite :composite
            :composite :gap]))
  # validate-opcode: 1..30.
  (check "valid-op-const" (pli/validate-opcode 1) true)
  (check "valid-op-halt" (pli/validate-opcode 30) true)
  (check "valid-op-0" (pli/validate-opcode 0) false)
  (check "valid-op-31" (pli/validate-opcode 31) false)
  (check "valid-op-kw" (pli/validate-opcode :halt) true)
  (check "valid-op-kw-make-closure" (pli/validate-opcode :make-closure) false)
  # validate-step-result-kind: 1..5.
  (check "valid-step-1" (pli/validate-step-result-kind 1) true)
  (check "valid-step-5" (pli/validate-step-result-kind 5) true)
  (check "valid-step-0" (pli/validate-step-result-kind 0) false)
  (check "valid-step-6" (pli/validate-step-result-kind 6) false)
  (check "valid-step-kw" (pli/validate-step-result-kind :stepped) true)
  # validate-mutation-target-kind: 1..5.
  (check "valid-target-1" (pli/validate-mutation-target-kind 1) true)
  (check "valid-target-5" (pli/validate-mutation-target-kind 5) true)
  (check "valid-target-0" (pli/validate-mutation-target-kind 0) false)
  (check "valid-target-6" (pli/validate-mutation-target-kind 6) false)
  # validate-mutation-operation-kind: 1..11.
  (check "valid-opkind-1" (pli/validate-mutation-operation-kind 1) true)
  (check "valid-opkind-11" (pli/validate-mutation-operation-kind 11) true)
  (check "valid-opkind-0" (pli/validate-mutation-operation-kind 0) false)
  (check "valid-opkind-12" (pli/validate-mutation-operation-kind 12) false)
  # validate-capability-kind: 1..8.
  (check "valid-cap-1" (pli/validate-capability-kind 1) true)
  (check "valid-cap-8" (pli/validate-capability-kind 8) true)
  (check "valid-cap-0" (pli/validate-capability-kind 0) false)
  (check "valid-cap-9" (pli/validate-capability-kind 9) false)
  # validate-restoration-policy: 1..4.
  (check "valid-pol-1" (pli/validate-restoration-policy 1) true)
  (check "valid-pol-4" (pli/validate-restoration-policy 4) true)
  (check "valid-pol-0" (pli/validate-restoration-policy 0) false)
  (check "valid-pol-5" (pli/validate-restoration-policy 5) false)
  # validate-execution-status: 1..4.
  (check "valid-exec-1" (pli/validate-execution-status 1) true)
  (check "valid-exec-4" (pli/validate-execution-status 4) true)
  (check "valid-exec-0" (pli/validate-execution-status 0) false)
  (check "valid-exec-5" (pli/validate-execution-status 5) false)
  # validate-validation-status: 0..7.
  (check "valid-vstat-0" (pli/validate-validation-status 0) true)
  (check "valid-vstat-7" (pli/validate-validation-status 7) true)
  (check "valid-vstat-neg" (pli/validate-validation-status -1) false)
  (check "valid-vstat-8" (pli/validate-validation-status 8) false)
  (check "valid-vstat-kw" (pli/validate-validation-status :valid) true)

  # --- the 7-boundary invariant check ---
  (check "invariants-7" (pli/check-primitive-types-invariants) true)

  # --- the 25 T01 tests (families A-G), each as written ---
  (check "t01-count" (length pli/primitive-type-tests) 25)
  (each [name f] pli/primitive-type-tests
    (check (string "t01-" name) (f) true))
  (check "t01-run-all" (pli/run-all-primitive-type-tests) true)
  # D1/D7: the file claims 23 tests and families H-J; the
  # actual runner covers 25 tests in A-G only.
  (check "t01-no-family-h"
         (empty? (filter (fn [[n _]] (string/has-prefix? "test-family" n))
                         pli/primitive-type-tests))
         true)

  # --- the 17 invariant checkers ---
  (check "checkers-count" (length pli/invariant-checkers) 17)
  (check "checker-I01" (pli/check-invariant-I01) :pass)
  (check "checker-I02-I03" (pli/check-invariant-I02-I03) :deferred)
  (check "checker-I04" (pli/check-invariant-I04) :deferred)
  (check "checker-I05" (pli/check-invariant-I05) :deferred)
  (check "checker-I06" (pli/check-invariant-I06) :pass)
  (check "checker-I07" (pli/check-invariant-I07) :deferred)
  (check "checker-I08-I09" (pli/check-invariant-I08-I09) :deferred)
  (check "checker-I10-I11" (pli/check-invariant-I10-I11) :deferred)
  (check "checker-I12" (pli/check-invariant-I12) :pass)
  (check "checker-I13" (pli/check-invariant-I13) :deferred)
  (check "checker-I14" (pli/check-invariant-I14) :deferred)
  (check "checker-I15" (pli/check-invariant-I15) :deferred)
  (check "checker-I16" (pli/check-invariant-I16) :deferred)
  (check "checker-I17" (pli/check-invariant-I17) :deferred)
  (check "checker-I18" (pli/check-invariant-I18) :deferred)
  (check "checker-I19" (pli/check-invariant-I19) :deferred)
  (check "checker-I20" (pli/check-invariant-I20) :deferred)
  # The comprehensive runner: 3 really pass, 14 deferred,
  # 0 failed — and :overall is false (D3), not the '1'B
  # the PL/I runner reports for the same input.
  (let [r (pli/run-all-invariant-checks)]
    (check "run-all-overall" (r :overall) false)
    (check "run-all-checked" (r :checked) 17)
    (check "run-all-passed" (r :passed) 3)
    (check "run-all-deferred" (r :deferred) 14)
    (check "run-all-failed" (r :failed) 0)
    (check "run-all-I01" ((r :results) "I01") :pass)
    (check "run-all-I06" ((r :results) "I06") :pass)
    (check "run-all-I12" ((r :results) "I12") :pass)
    (check "run-all-I20" ((r :results) "I20") :deferred)
    (check "run-all-last-failure" (r :last-failure) ""))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
