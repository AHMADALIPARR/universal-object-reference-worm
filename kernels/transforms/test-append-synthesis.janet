# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-append-synthesis.janet — reference
# equivalence tests for K107 (append-synthesis.janet).
#
# References:
#  R1 — dsssl-synthesis/refine-eval-append.mjs:
#       CANDIDATES (candidate_1 / candidate_2),
#       validateWithZ3Semantics (the flag check),
#       synthesizeAppend (the driver), AppendDomain.
#  R2 — demo-self-modifying-lisp.mjs: z3Check /
#       evalLisp (example-based validation, in whose
#       STYLE the real validator is written).
#  R3 — audit/kernels.md K107 points 2, 12, 13.
#
# Run: janet test-append-synthesis.janet
#      (from kernels/transforms/).

(import ./append-synthesis :as a)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# A genuinely correct append AST (test fixture, NOT
# from the source): if x is empty, z = y; else the
# head of z is the head of x and the tail of z is the
# append of (cdr x) and y.
(def candidate-fixed
  {:id "candidate_fixed"
   :name "Corrected Append"
   :code ""
   :ast {:type "if"
         :test ["null" "_x"]
         :then ["eq" "_y" "_z"]
         :else ["and"
                ["eq" ["car" "_z"] ["car" "_x"]]
                ["append" ["cdr" "_x"] "_y" ["cdr" "_z"]]]}
   :is-correct true
   :validation-reason "head matches, tail recurses"})

(defn main [& args]
  # --- R1: the real append relation ---
  (check "append basic" (a/append-lists [1 2] [3]) [1 2 3])
  (check "append empty left" (a/append-lists [] [3]) [3])
  (check "append empty right" (a/append-lists [1] []) [1])
  (check "append both empty" (a/append-lists [] []) [])
  (check "append longer" (a/append-lists [1 2] [3 4]) [1 2 3 4])
  (check "format-list" (a/format-list [1 2 3]) "[1,2,3]")

  # --- R1/D2: executing candidate_2's AST ---
  # The "correct" candidate FAILS the headline example.
  (check "candidate_2 fails headline example"
         (a/eval-append-ast (a/candidate-2 :ast) [1 2] [3] [1 2 3]) false)
  (check "candidate_2 holds when y empty (x=[1 2])"
         (a/eval-append-ast (a/candidate-2 :ast) [1 2] [] [1 2]) true)
  # Its exact characterisation: it holds only when y is
  # empty (the recursion bottoms out at eq(y, [])).
  (check "candidate_2 holds when y empty"
         (a/eval-append-ast (a/candidate-2 :ast) [1] [] [1]) true)
  (check "candidate_2 holds empty/empty"
         (a/eval-append-ast (a/candidate-2 :ast) [] [] []) true)

  # --- R1: executing candidate_1's AST ---
  (check "candidate_1 fails headline example"
         (a/eval-append-ast (a/candidate-1 :ast) [1 2] [3] [1 2 3]) false)
  (check "candidate_1 fails base case"
         (a/eval-append-ast (a/candidate-1 :ast) [] [3] [3]) false)

  # --- the fixed candidate agrees with append-lists ---
  (each ex a/default-examples
    (check (string "fixed holds " (a/format-list (ex :x)))
           (a/eval-append-ast (candidate-fixed :ast) (ex :x) (ex :y) (ex :z))
           true))
  (check "fixed rejects wrong z"
         (a/eval-append-ast (candidate-fixed :ast) [1 2] [3] [1 2 4]) false)
  (check "fixed rejects short z"
         (a/eval-append-ast (candidate-fixed :ast) [1 2] [3] [1 2]) false)

  # --- R1/D1: validate-candidate (structural, NOT Z3) ---
  (let [r1 (a/validate-candidate a/candidate-1 a/default-examples)]
    (check "candidate_1 sat" (r1 :sat) false)
    (check "candidate_1 model nil" (r1 :model) nil)
    (check "candidate_1 unsat core" (r1 :unsat-core)
           ["Base case structure mismatch"
            "Expected: eq(_y, _z)"
            "Found: cons(...)"])
    (check "candidate_1 analysis" (r1 :semantic-analysis)
           {:base-case "cons" :validation "INVALID"}))
  (let [r2 (a/validate-candidate a/candidate-2 a/default-examples)]
    (check "candidate_2 sat" (r2 :sat) false)
    (check "candidate_2 model nil" (r2 :model) nil)
    (check "candidate_2 unsat core" (r2 :unsat-core)
           ["Example failed: append([1,2], [3]) — candidate predicate is false for Z=[1,2,3]"])
    (check "candidate_2 analysis" (r2 :semantic-analysis)
           {:base-case "eq" :validation "VALID"}))
  # The ORIGINAL flag check would have called
  # candidate_2 SAT (is-correct true AND base is eq) —
  # the contrast is the point: the flag check is not a
  # validation. Computed here, in the test, from the
  # source's own formula.
  (check "original flag check formula on candidate_2"
         (and (a/candidate-2 :is-correct)
              (= (get ((a/candidate-2 :ast) :then) 0) "eq"))
         true)
  (let [rf (a/validate-candidate candidate-fixed a/default-examples)]
    (check "fixed sat" (rf :sat) true)
    (check "fixed model" (rf :model) "Z = [1,2,3]")
    (check "fixed unsat core nil" (rf :unsat-core) nil)
    (check "fixed analysis" (rf :semantic-analysis)
           {:base-case "eq" :validation "VALID"}))

  # --- R1/D6: the driver ---
  (let [res (a/synthesize-append a/candidates a/default-examples)]
    (check "driver finds no success" (res :success) nil)
    (check "driver failures" (length (res :failures)) 2)
    (check "driver first failure"
           ((get (res :failures) 0) :candidate-id) "candidate_1")
    (check "driver second failure"
           ((get (res :failures) 1) :candidate-id) "candidate_2"))
  (let [res (a/synthesize-append [a/candidate-1 a/candidate-2 candidate-fixed]
                                 a/default-examples)]
    (check "driver selects fixed"
           ((res :success) :candidate-id) "candidate_fixed")
    (check "driver success model" ((res :success) :model) "Z = [1,2,3]")
    (check "driver success status" ((res :success) :status) "SAT")
    (check "driver failures before success" (length (res :failures)) 2))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
