# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: append-lists satisfies [] ++ ys = ys and (h::t) ++ ys = h :: (t ++ ys), and validate-candidate reports SAT iff the candidate AST holds on every example -- its :is-correct flag is never consulted.

# kernels/transforms/append-synthesis.janet — K107:
# Append synthesis + structural validation.
#
# Native Janet synthesis of the originals:
#   dsssl-synthesis/refine-eval-append.mjs
#     MiniKanren.run / AppendDomain.appendGoal /
#     CANDIDATES / validateWithZ3Semantics /
#     synthesizeAppend (the driver)
#   demo-self-modifying-lisp.mjs
#     fillHole / z3Check / evalLisp (the
#     example-based checker, read for this section)
# See audit/kernels.md K107.
#
# THE "Z3" IN THE ORIGINAL IS NOT Z3. The original's
# validateWithZ3Semantics does no solving at all: it
# checks `shouldPass = isCorrect && (ast.then[0] ===
# 'eq')` — the candidate's hardcoded isCorrect flag
# AND a one-element structural peek. No candidate code
# is ever executed (audit K107 points 2, 12). This
# module translates what the kernel was INTENDED to do
# (audit K107 point 13): a real append relation plus
# an example-based validator in the style of the demo's
# z3Check (run the candidate on examples, compare).
# Nothing here is presented as Z3, SMT, or a solver:
# the checker is called validate-candidate / the
# structural checker, its verdict is :sat true/false
# for the checked examples only, and the "Z3" label
# appears nowhere in the result shapes.
#
# Model: candidates are the source's two hardcoded ASTs
# (kept as test fixtures with the validator doing real
# work). An AST is {:type "if" :test :then :else} with
# forms as tuples: ["null" v], ["eq" a b], ["cons" ...],
# ["and" a b], ["append" a b c], ["car" v], ["cdr" v].
# Lists are flat tuples ([1 2 3]), NOT the nested-pair
# encoding of K104's append-goal.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. The flag check is NOT ported. validate-candidate
#      EXECUTES the candidate AST as a relational
#      predicate on the examples. The candidate's
#      :is-correct field is carried in the data (it is
#      part of the source) but is NEVER read by the
#      validator.
#  D2. REAL FINDING — candidate_2 ("Correct Append",
#      is-correct true, base case eq) does NOT
#      implement append when executed. Its else-branch
#      is (and (cons (car x) (cdr x) (car z) (cdr z))
#      (append (cdr x) y (cdr z))): under the only
#      consistent relational reading of 4-argument
#      cons (car x = car z AND cdr x = cdr z), the
#      branch constrains z = x, and the recursion
#      bottoms out at eq(y, []) — so the predicate
#      holds only when y is empty (e.g. append([1],
#      [], [1]) holds; append([1 2], [3], [1 2 3])
#      does not). The original's flag check called it
#      SAT and the repo's receipt records it as the
#      successful candidate; execution says otherwise.
#      The test proves both the failure and the exact
#      y-empty characterisation.
#  D3. 4-argument cons is read as h1 = h2 AND t1 = t2
#      (the only consistent relational reading of the
#      source's (cons (car x) (cdr x) (car z) (cdr z));
#      see D2). 3-argument cons(h, t, l) means
#      l = [h ;t]. "nil" as a form evaluates to the
#      empty list.
#  D4. The demo's evalLisp cons bug is NOT copied: the
#      demo's cons ignores its operands and returns
#      [args[0][0] ;args[1]] without recursing, so it
#      cannot validate append either (append([1 2],
#      [3]) evaluates to [1 3] there). This
#      interpreter evaluates every operand.
#  D5. Recursion depth is capped at 100 (the candidate
#      recurses on cdr x, so depth is len(x) + 1 for
#      terminating candidates); past the cap the
#      predicate returns false (a candidate that does
#      not terminate on an example is INVALID for that
#      example, not SAT).
#  D6. The driver selects the first SAT candidate, as
#      the original's driver does — but SAT now means
#      "passed every example", so with the two shipped
#      candidates the driver finds NO success (both
#      fail on execution). No timestamps are recorded
#      (deterministic output); no "z3" field names are
#      kept (see the header note).

(def max-append-depth 100)

(def default-examples
  [{:x [1 2] :y [3] :z [1 2 3]}
   {:x [] :y [3] :z [3]}
   {:x [1] :y [] :z [1]}
   {:x [1 2] :y [3 4] :z [1 2 3 4]}])

(def candidate-1
  {:id "candidate_1"
   :name "Wrong Base Case (mutation)"
   :code "(defun append (x y z)\n  (if (null x)\n    (cons y nil z)\n    (and (cons (car x) (cdr x) z)\n         (append (cdr x) y (cdr z)))))"
   :ast {:type "if"
         :test ["null" "_x"]
         :then ["cons" "_y" "nil" "_z"]
         :else ["and"
                ["append" ["cdr" "_x"] "_y" ["cdr" "_z"]]
                ["cons" ["car" "_x"] ["cdr" "_x"] "_z"]]}
   :is-correct false
   :validation-reason "Base case uses cons instead of unifying y with z"})

(def candidate-2
  {:id "candidate_2"
   :name "Correct Append"
   :code "(defun append (x y z)\n  (if (null x)\n    (eq y z)\n    (and (cons (car x) (cdr x) (car z) (cdr z))\n         (append (cdr x) y (cdr z)))))"
   :ast {:type "if"
         :test ["null" "_x"]
         :then ["eq" "_y" "_z"]
         :else ["and"
                ["cons" ["car" "_x"] ["cdr" "_x"] ["car" "_z"] ["cdr" "_z"]]
                ["append" ["cdr" "_x"] "_y" ["cdr" "_z"]]]}
   :is-correct true
   :validation-reason "Base case correctly unifies y with z"})

(def candidates [candidate-1 candidate-2])

(defn append-lists [xs ys]
  # The real append relation, recursive over flat
  # tuples/arrays: [] ++ ys = ys; (h::t) ++ ys =
  # h :: (t ++ ys). Returns a tuple.
  (if (empty? xs)
    (tuple ;ys)
    (tuple ;[(get xs 0) ;(append-lists (tuple ;(drop 1 xs)) ys)])))

(defn format-list [xs]
  # JS JSON style: "[1,2,3]".
  (string "[" (string/join (map string xs) ",") "]"))

(defn- truthy [v]
  (if v true false))

# Forward declaration: eval-form and eval-append-ast
# are mutually recursive (the same pattern as K59's
# evalo-fn).
(var eval-append-ast-fn nil)

(defn- eval-form [form env ast depth]
  # Evaluate one AST form. Variables are "_"-prefixed
  # strings looked up in env; "nil" is the empty list;
  # anything else that is not a tuple is itself.
  (cond
    (string? form)
    (cond
      (= form "nil") []
      (string/has-prefix? "_" form) (get env form)
      form)
    (not (tuple? form)) form
    (do
      (let [op (get form 0)]
        (cond
          (= op "null")
          (empty? (eval-form (get form 1) env ast depth))
          (= op "eq")
          (deep= (eval-form (get form 1) env ast depth)
                 (eval-form (get form 2) env ast depth))
          (= op "cons")
          (if (= (length form) 4)
            # 3-arg cons(h, t, l): l = [h ;t] (D3).
            (deep= (eval-form (get form 3) env ast depth)
                   (tuple ;[(eval-form (get form 1) env ast depth)
                            ;(eval-form (get form 2) env ast depth)]))
            # 4-arg cons(h1, t1, h2, t2): h1 = h2 AND
            # t1 = t2 (D2/D3).
            (and (deep= (eval-form (get form 1) env ast depth)
                        (eval-form (get form 3) env ast depth))
                 (deep= (eval-form (get form 2) env ast depth)
                        (eval-form (get form 4) env ast depth))))
          (= op "and")
          (do (var ok true)
              (each sub (drop 1 form)
                (when (and ok (not (truthy (eval-form sub env ast depth))))
                  (set ok false)))
              ok)
          (= op "append")
          (eval-append-ast-fn ast
                              (eval-form (get form 1) env ast depth)
                              (eval-form (get form 2) env ast depth)
                              (eval-form (get form 3) env ast depth)
                              depth)
          (= op "car")
          (let [v (eval-form (get form 1) env ast depth)]
            (if (empty? v) nil (get v 0)))
          (= op "cdr")
          (let [v (eval-form (get form 1) env ast depth)]
            (if (empty? v) [] (tuple ;(drop 1 v))))
          # Unknown form: false (a predicate that cannot
          # be evaluated does not hold).
          false)))))

(defn eval-append-ast [ast x y z &opt depth]
  # Interpret a candidate AST as the predicate
  # append(x, y, z). Returns true/false (D5: false past
  # the depth cap).
  (default depth 0)
  (if (> depth max-append-depth)
    false
    (let [env {"_x" x "_y" y "_z" z}
          test (eval-form (ast :test) env ast (+ depth 1))]
      (truthy (eval-form (if test (ast :then) (ast :else))
                         env ast (+ depth 1))))))

(set eval-append-ast-fn eval-append-ast)

(defn validate-candidate [candidate examples]
  # Example-based structural validation (NOT Z3 — see
  # the header). Runs the candidate AST on every
  # example and compares. Returns {:sat :model
  # :unsat-core :semantic-analysis}. The candidate's
  # :is-correct flag is NEVER consulted (D1).
  (let [ast (candidate :ast)
        base-head (if (tuple? (ast :then)) (get (ast :then) 0) (ast :then))
        first-failure (do (var f nil)
                          (each ex examples
                            (when (and (nil? f)
                                       (not (eval-append-ast ast (ex :x) (ex :y) (ex :z))))
                              (set f ex)))
                          f)
        sat (nil? first-failure)]
    {:sat sat
     :model (if sat
              (string "Z = " (format-list ((get examples 0) :z)))
              nil)
     :unsat-core (if sat
                   nil
                   (if (not= base-head "eq")
                     ["Base case structure mismatch"
                      "Expected: eq(_y, _z)"
                      (string "Found: " base-head "(...)")]
                     [(string "Example failed: append("
                             (format-list (first-failure :x)) ", "
                             (format-list (first-failure :y))
                             ") — candidate predicate is false for Z="
                             (format-list (first-failure :z)))]))
     :semantic-analysis {:base-case base-head
                         # :validation keeps the source's
                         # meaning: the BASE-CASE structural
                         # verdict (eq -> VALID). The overall
                         # verdict is :sat, not this field.
                         :validation (if (= base-head "eq") "VALID" "INVALID")}}))

(defn synthesize-append [cands examples]
  # The driver: validate each candidate in order, select
  # the first SAT one (D6). Returns {:success
  # {:candidate-id :model :status} | nil :failures
  # [{:candidate-id :reason :unsat-core}]}.
  (var success nil)
  (let [failures @[]]
    (each cand cands
      (when (nil? success)
        (let [res (validate-candidate cand examples)]
          (if (res :sat)
            (set success {:candidate-id (cand :id)
                          :model (res :model)
                          :status "SAT"})
            (array/push failures {:candidate-id (cand :id)
                                  :reason "structural validation failed"
                                  :unsat-core (res :unsat-core)})))))
    {:success success :failures (tuple ;failures)}))
