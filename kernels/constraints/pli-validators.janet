# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Object IDs are valid only in 1..2147483647, generations only when strictly increasing, and primitive kinds 1..7 are disjoint from composite kinds 8..16.

# kernels/constraints/pli-validators.janet — K119: PL/I
# primitive-type validators + invariant checkers + tests.
#
# Native Janet synthesis of the originals:
#   pli-formalization/src/M01_PrimitiveTypes.pli (518 lines)
#     12 validators, enum tables, constants,
#     check_primitive_types_invariants (7 assertions),
#     init_primitive_types, module state
#   pli-formalization/checkers/CHECK01_Invariants.pli (569 lines)
#     17 invariant checkers (I01, I02-I03, I04, I05, I06, I07,
#     I08-I09, I10-I11, I12, I13..I20), run_all_invariant_checks
#   pli-formalization/tests/T01_PrimitiveTypes_Tests.pli (675 lines)
#     25 tests in families T01.A-T01.G, run_all_primitive_type_tests
# See audit/kernels.md K119.
#
# Contracts:
#   Validators take a number (the raw discriminant) or a
#   keyword (looked up in the enum table) and return bool.
#   (check-primitive-types-invariants) -> bool (the 7
#   boundary assertions).
#   The 25 test procedures test-* each return bool;
#   (run-all-primitive-type-tests) -> bool (AND of all 25).
#   The 17 checkers check-invariant-* each return :pass,
#   :fail, or :deferred (never a bare boolean — a deferred
#   checker must not read as a pass).
#   (run-all-invariant-checks) -> {:overall bool :results
#   {:I01 kw ...} :passed n :deferred n :failed n :checked n}.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. COUNTS: the sources claim 23 tests and 20 checkers.
#      The actual counts are 25 test procedures (5+4+3+4+
#      3+3+3) and 17 checker procedures (three cover two
#      invariants each: I02-I03, I08-I09, I10-I11). The
#      Janet port implements the actual 25 and 17.
#  D2. OVERFLOW CASE: PL/I's `MAX_OBJECT_ID + 1` in FIXED
#      BIN(31) violates the type's own precondition (a
#      FIXED BIN(31) cannot hold 2147483648 — SIZE
#      condition). The Janet version expresses the case as
#      the literal 2147483648.
#  D3. DEFERRED CHECKERS return :deferred, never :pass.
#      The PL/I checkers return '1'B unconditionally for
#      deferred invariants, so run_all_invariant_checks
#      reports '1'B while 14 of 17 invariants were never
#      checked. The Janet run-all-invariant-checks reports
#      :overall false with the deferred count, so the
#      incompleteness is visible instead of hidden.
#  D4. is_composite_kind's range is 8..16, which leaves kind
#      17 (CAPABILITY_REF) unclassified — neither primitive
#      (1..7) nor composite (8..16). The Janet port keeps
#      the ranges exactly as written; the test asserts the
#      gap.
#  D5. ValueKind discriminators occupy 1..17 and 255,
#      leaving 18..254 unclassified (neither primitive nor
#      composite; the enum lookup returns nil for them).
#      The opcode table has 30 entries (no make-closure) —
#      it matches the PL/I table exactly, not K114's 31.
#  D6. Validators accept keywords as well as numbers (a
#      keyword is looked up in the enum table; an unknown
#      keyword is invalid). PL/I takes FIXED BIN(8) numbers
#      only. Non-numeric input returns false rather than
#      raising (PL/I would raise a type condition).
#  D7. Families T01.H/I/J are listed in the test file's
#      header but have no procedures; the runner covers
#      A-G only (25 tests). The Janet runner implements
#      exactly the 25 that exist.
#  D8. Module state: PL/I's module state is a global
#      struct; the Janet version keeps a `module-state`
#      table (mutable) with init-primitive-types setting
#      :initialized true. The constants are also exposed
#      as defs.

# --- constants (M01 section 9) ---------------------------------------------------

(def max-object-id 2147483647)
(def max-code-id 2147483647)
(def max-frame-id 2147483647)
(def max-generation 2147483647)
(def max-frame-depth 10000)
(def max-stack-depth 100000)
(def max-mutation-journal 1000000)
(def world-format-version 256) # 0x0100
(def world-endianness 4660) # 0x1234
(def dump-magic "LISP")
(def digest-length 32)

# --- module state (M01 section 11) -------------------------------------------------

(def module-state
  @{:initialized false
    :module-version 1
    :max-object-id max-object-id
    :max-generation max-generation
    :max-code-id max-code-id})

(defn init-primitive-types []
  # Mark the module as initialized. Returns true.
  (put module-state :initialized true)
  true)

# --- enum tables (M01 sections 2-6, 8) -----------------------------------------------

(def value-kinds
  {:nil 1 :boolean 2 :fixnum 3 :float64 4 :character 5 :string 6
   :symbol 7 :cons 8 :vector 9 :code-object 10 :closure 11 :macro 12
   :environment 13 :continuation 14 :frame 15 :handler 16
   :capability-ref 17 :unknown 255})

(def opcodes
  {:const 1 :lookup 2 :bind 3 :push 4 :pop 5 :cons 6 :car 7 :cdr 8
   :set-car 9 :set-cdr 10 :call 11 :tail-call 12 :return 13 :jump 14
   :jump-if-false 15 :push-frame 16 :pop-frame 17 :capture-cont 18
   :restore-cont 19 :raise 20 :install-handler 21 :remove-handler 22
   :request-effect 23 :patch-code 24 :define-code 25 :replace-func 26
   :rewrite-dispatch 27 :commit-gen 28 :rollback-gen 29 :halt 30})

(def step-result-kinds
  {:stepped 1 :emitted 2 :requested 3 :halted-with 4 :trapped-with 5})

(def mutation-target-kinds
  {:object 1 :binding 2 :code-region 3 :dispatch-entry 4 :capability 5})

(def mutation-operation-kinds
  {:allocate-obj 1 :replace-obj 2 :update-binding 3 :patch-code 4
   :install-code 5 :replace-func 6 :rewrite-dispatch 7 :install-macro 8
   :remove-binding 9 :commit-gen 10 :rollback-gen 11})

(def capability-kinds
  {:file 1 :socket 2 :clock 3 :random-source 4 :process 5
   :thread 6 :device 7 :foreign-runtime 8})

(def restoration-policies
  {:reject 1 :detach 2 :reopen 3 :snapshot 4})

(def validation-statuses
  {:valid 0 :invalid-format 1 :dangling-ref 2 :duplicate-id 3
   :out-of-bounds 4 :type-mismatch 5 :integrity-fail 6 :checksum-fail 7})

(def execution-statuses
  {:running 1 :halted 2 :trapped 3 :suspended 4})

(defn- reverse-enum [table]
  # int -> keyword, for name lookups.
  (let [r @{}]
    (eachp [k v] table (put r v k))
    r))

(def value-kind-names (reverse-enum value-kinds))
(def opcode-names (reverse-enum opcodes))
(def step-result-kind-names (reverse-enum step-result-kinds))
(def mutation-target-kind-names (reverse-enum mutation-target-kinds))
(def mutation-operation-kind-names (reverse-enum mutation-operation-kinds))
(def capability-kind-names (reverse-enum capability-kinds))
(def restoration-policy-names (reverse-enum restoration-policies))
(def validation-status-names (reverse-enum validation-statuses))
(def execution-status-names (reverse-enum execution-statuses))

(defn value-kind-id [kw] (get value-kinds kw))
(defn value-kind-name [n] (get value-kind-names n))
(defn opcode-id [kw] (get opcodes kw))
(defn opcode-name [n] (get opcode-names n))

# --- numeric helpers -------------------------------------------------------------------

(defn- whole-number? [x]
  (and (number? x) (= x (math/floor x))))

(defn- in-range? [x lo hi]
  (and (whole-number? x) (>= x lo) (<= x hi)))

(defn- kind-number [x table]
  # Resolve a validator argument to a number: a number
  # passes through; a keyword is looked up (D6); anything
  # else resolves to nil (invalid).
  (cond
    (number? x) x
    (keyword? x) (get table x)
    nil))

# --- the 12 validators (M01 section 10) -------------------------------------------------

(defn validate-object-id [obj-id]
  # I01: positive and within bounds.
  (and (whole-number? obj-id) (> obj-id 0) (<= obj-id max-object-id)))

(defn validate-generation [current-gen previous-gen]
  # I19: strictly increasing and within bounds.
  (and (whole-number? current-gen) (whole-number? previous-gen)
       (> current-gen previous-gen) (<= current-gen max-generation)))

(defn is-primitive-kind [kind]
  # Primitive kinds: NIL..SYMBOL (1..7).
  (let [n (kind-number kind value-kinds)]
    (and (not (nil? n)) (in-range? n 1 7))))

(defn is-composite-kind [kind]
  # Composite kinds: CONS..HANDLER (8..16). D4: kind 17
  # (CAPABILITY_REF) is neither primitive nor composite.
  (let [n (kind-number kind value-kinds)]
    (and (not (nil? n)) (in-range? n 8 16))))

(defn validate-opcode [opcode]
  # Opcodes 1..30 (CONST..HALT). D5: no make-closure here.
  (let [n (kind-number opcode opcodes)]
    (and (not (nil? n)) (in-range? n 1 30))))

(defn validate-step-result-kind [kind]
  (let [n (kind-number kind step-result-kinds)]
    (and (not (nil? n)) (in-range? n 1 5))))

(defn validate-mutation-target-kind [kind]
  (let [n (kind-number kind mutation-target-kinds)]
    (and (not (nil? n)) (in-range? n 1 5))))

(defn validate-mutation-operation-kind [kind]
  (let [n (kind-number kind mutation-operation-kinds)]
    (and (not (nil? n)) (in-range? n 1 11))))

(defn validate-capability-kind [kind]
  (let [n (kind-number kind capability-kinds)]
    (and (not (nil? n)) (in-range? n 1 8))))

(defn validate-restoration-policy [policy]
  (let [n (kind-number policy restoration-policies)]
    (and (not (nil? n)) (in-range? n 1 4))))

(defn validate-execution-status [status]
  (let [n (kind-number status execution-statuses)]
    (and (not (nil? n)) (in-range? n 1 4))))

(defn validate-validation-status [vstatus]
  (let [n (kind-number vstatus validation-statuses)]
    (and (not (nil? n)) (in-range? n 0 7))))

# --- the 7-boundary invariant check (M01 section 11) -------------------------------------

(defn check-primitive-types-invariants []
  # The 7 assertions, exactly as written — except the
  # overflow case, which is the literal 2147483648 (D2).
  (and (validate-object-id 1)
       (validate-object-id max-object-id)
       (not (validate-object-id 0))
       (not (validate-object-id 2147483648))
       (validate-generation 1 0)
       (validate-generation max-generation (- max-generation 1))
       (not (validate-generation 1 1))))

# --- the 25 T01 tests (families A-G) -------------------------------------------------------

# T01.A: ObjectId validation.
(defn test-object-id-valid-positive [] (validate-object-id 1))
(defn test-object-id-valid-max [] (validate-object-id max-object-id))
(defn test-object-id-invalid-zero [] (not (validate-object-id 0)))
(defn test-object-id-invalid-negative [] (not (validate-object-id -1)))
(defn test-object-id-invalid-overflow [] (not (validate-object-id 2147483648)))

# T01.B: Generation validation.
(defn test-generation-strictly-increasing [] (validate-generation 11 10))
(defn test-generation-not-equal [] (not (validate-generation 5 5)))
(defn test-generation-not-decreasing [] (not (validate-generation 15 20)))
(defn test-generation-from-zero [] (validate-generation 1 0))

# T01.C: ValueKind discrimination.
(defn test-is-primitive-nil [] (is-primitive-kind (value-kinds :nil)))
(defn test-is-composite-cons [] (is-composite-kind (value-kinds :cons)))
(defn test-primitive-excludes-composite []
  (not (is-primitive-kind (value-kinds :cons))))

# T01.D: Opcode validation.
(defn test-opcode-const-valid [] (validate-opcode (opcodes :const)))
(defn test-opcode-halt-valid [] (validate-opcode (opcodes :halt)))
(defn test-opcode-invalid-zero [] (not (validate-opcode 0)))
(defn test-opcode-invalid-overflow [] (not (validate-opcode 31)))

# T01.E: Mutation type validation.
(defn test-mutation-target-object-valid []
  (validate-mutation-target-kind (mutation-target-kinds :object)))
(defn test-mutation-operation-allocate-valid []
  (validate-mutation-operation-kind (mutation-operation-kinds :allocate-obj)))
(defn test-mutation-operation-rollback-valid []
  (validate-mutation-operation-kind (mutation-operation-kinds :rollback-gen)))

# T01.F: Capability type validation.
(defn test-capability-file-valid []
  (validate-capability-kind (capability-kinds :file)))
(defn test-capability-foreign-runtime-valid []
  (validate-capability-kind (capability-kinds :foreign-runtime)))
(defn test-restoration-policy-reject-valid []
  (validate-restoration-policy (restoration-policies :reject)))

# T01.G: Status code validation.
(defn test-execution-status-running-valid []
  (validate-execution-status (execution-statuses :running)))
(defn test-validation-status-valid-code []
  (validate-validation-status (validation-statuses :valid)))
(defn test-step-result-kind-stepped []
  (validate-step-result-kind (step-result-kinds :stepped)))

(def primitive-type-tests
  # name -> test fn, in the file's runner order (D1: 25).
  [["test-object-id-valid-positive" test-object-id-valid-positive]
   ["test-object-id-valid-max" test-object-id-valid-max]
   ["test-object-id-invalid-zero" test-object-id-invalid-zero]
   ["test-object-id-invalid-negative" test-object-id-invalid-negative]
   ["test-object-id-invalid-overflow" test-object-id-invalid-overflow]
   ["test-generation-strictly-increasing" test-generation-strictly-increasing]
   ["test-generation-not-equal" test-generation-not-equal]
   ["test-generation-not-decreasing" test-generation-not-decreasing]
   ["test-generation-from-zero" test-generation-from-zero]
   ["test-is-primitive-nil" test-is-primitive-nil]
   ["test-is-composite-cons" test-is-composite-cons]
   ["test-primitive-excludes-composite" test-primitive-excludes-composite]
   ["test-opcode-const-valid" test-opcode-const-valid]
   ["test-opcode-halt-valid" test-opcode-halt-valid]
   ["test-opcode-invalid-zero" test-opcode-invalid-zero]
   ["test-opcode-invalid-overflow" test-opcode-invalid-overflow]
   ["test-mutation-target-object-valid" test-mutation-target-object-valid]
   ["test-mutation-operation-allocate-valid" test-mutation-operation-allocate-valid]
   ["test-mutation-operation-rollback-valid" test-mutation-operation-rollback-valid]
   ["test-capability-file-valid" test-capability-file-valid]
   ["test-capability-foreign-runtime-valid" test-capability-foreign-runtime-valid]
   ["test-restoration-policy-reject-valid" test-restoration-policy-reject-valid]
   ["test-execution-status-running-valid" test-execution-status-running-valid]
   ["test-validation-status-valid-code" test-validation-status-valid-code]
   ["test-step-result-kind-stepped" test-step-result-kind-stepped]])

(defn run-all-primitive-type-tests []
  # AND of all 25 tests, in the file's runner order (D7).
  (all (fn [[_ f]] (f)) primitive-type-tests))

# --- the 17 invariant checkers (CHECK01) ------------------------------------------------------

(def check-state
  @{:invariants-checked 0
    :invariants-passed 0
    :invariants-failed 0
    :invariants-deferred 0
    :last-failure ""})

(defn- record-check [result failure-message]
  # Bookkeeping in the CHECK01 InvariantCheckState shape,
  # with an added :invariants-deferred count (D3).
  (put check-state :invariants-checked (+ (check-state :invariants-checked) 1))
  (cond
    (= result :pass)
    (put check-state :invariants-passed (+ (check-state :invariants-passed) 1))
    (= result :fail)
    (do (put check-state :invariants-failed (+ (check-state :invariants-failed) 1))
        (when failure-message
          (put check-state :last-failure failure-message)))
    (= result :deferred)
    (put check-state :invariants-deferred (+ (check-state :invariants-deferred) 1)))
  result)

(defn check-invariant-I01 []
  # I01: Unique object IDs — REAL (M01 validate_object_id).
  (var result :pass)
  (when (not (validate-object-id 1))
    (set result :fail)
    (put check-state :last-failure "I01: validate_object_id failed for ID=1"))
  (when (not (validate-object-id max-object-id))
    (set result :fail)
    (put check-state :last-failure "I01: validate_object_id failed for ID=MAX"))
  (when (validate-object-id 0)
    (set result :fail)
    (put check-state :last-failure "I01: validate_object_id should reject ID=0"))
  (record-check result nil))

(defn check-invariant-I02-I03 []
  # I02/I03: deferred to M05 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I04 []
  # I04: deferred to M09 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I05 []
  # I05: deferred to M08 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I06 []
  # I06: Value tag integrity — REAL (M01 kind predicates).
  (var result :pass)
  (when (not (is-primitive-kind (value-kinds :nil)))
    (set result :fail)
    (put check-state :last-failure "I06: NIL should be primitive"))
  (when (not (is-composite-kind (value-kinds :cons)))
    (set result :fail)
    (put check-state :last-failure "I06: CONS should be composite"))
  (record-check result nil))

(defn check-invariant-I07 []
  # I07: deferred to M06 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I08-I09 []
  # I08/I09: deferred to M09 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I10-I11 []
  # I10/I11: deferred to M12 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I12 []
  # I12: Generation monotonicity — REAL (M01 validate_generation).
  (var result :pass)
  (when (not (validate-generation 1 0))
    (set result :fail)
    (put check-state :last-failure "I12: Generation 0->1 should be valid"))
  (when (validate-generation 5 5)
    (set result :fail)
    (put check-state :last-failure "I12: Equal generations should be invalid"))
  (record-check result nil))

(defn check-invariant-I13 []
  # I13: deferred to M11 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I14 []
  # I14: deferred to M02 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I15 []
  # I15: deferred to M17 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I16 []
  # I16: deferred to M18 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I17 []
  # I17: deferred to M17 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I18 []
  # I18: deferred to M15 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I19 []
  # I19: deferred to M14 checkers (D3).
  (record-check :deferred nil))

(defn check-invariant-I20 []
  # I20: deferred to M12 checkers (D3).
  (record-check :deferred nil))

(def invariant-checkers
  # name -> checker fn, in the file's runner order (D1: 17).
  [["I01" check-invariant-I01]
   ["I02-I03" check-invariant-I02-I03]
   ["I04" check-invariant-I04]
   ["I05" check-invariant-I05]
   ["I06" check-invariant-I06]
   ["I07" check-invariant-I07]
   ["I08-I09" check-invariant-I08-I09]
   ["I10-I11" check-invariant-I10-I11]
   ["I12" check-invariant-I12]
   ["I13" check-invariant-I13]
   ["I14" check-invariant-I14]
   ["I15" check-invariant-I15]
   ["I16" check-invariant-I16]
   ["I17" check-invariant-I17]
   ["I18" check-invariant-I18]
   ["I19" check-invariant-I19]
   ["I20" check-invariant-I20]])

(defn run-all-invariant-checks []
  # Runs all 17 checkers, in the file's runner order.
  # :overall is true only when every checker really passed
  # (D3: with 14 deferred, the result is incomplete).
  (put check-state :invariants-checked 0)
  (put check-state :invariants-passed 0)
  (put check-state :invariants-failed 0)
  (put check-state :invariants-deferred 0)
  (put check-state :last-failure "")
  (let [results @{}]
    (each [name f] invariant-checkers
      (put results name (f)))
    {:overall (= (check-state :invariants-passed) (length invariant-checkers))
     :results results
     :checked (check-state :invariants-checked)
     :passed (check-state :invariants-passed)
     :deferred (check-state :invariants-deferred)
     :failed (check-state :invariants-failed)
     :last-failure (check-state :last-failure)}))
