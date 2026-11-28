; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

(ns sovereign.qsqrt5.z3
  (:require [clojure.string :as str]
            [sovereign.qsqrt5.symbolic :as s]))

(defn- rat->smt-real [r]
  (let [rt (rationalize r)]
    (if (ratio? rt)
      (let [num (numerator rt)
            den (denominator rt)]
        (format "(/ %s %d.0)"
                (if (neg? num)
                  (str "(- " (- num) ".0)")
                  (str num ".0"))
                den))
      ;; Integers arrive as BigInt via q5/rat; numerator/denominator
      ;; require Ratio and throw on BigInt, so emit them directly.
      (format "(%s %s.0)" (if (neg? rt) "-" "+") (str (if (neg? rt) (- rt) rt))))))

(defn- negate-s5-in
  "Whole-token substitution of the sqrt symbol s5 by (- s5) inside an
   already-encoded SMT string. The s5 symbol is a distinct token, so a
   word-boundary replacement is safe. Double application yields
   (- (- s5)), i.e. conj(conj(x)) = x at the string level."
  [smt s5-sym]
  (str/replace smt
               (re-pattern (str "\\b" (java.util.regex.Pattern/quote s5-sym) "\\b"))
               (str "(- " s5-sym ")")))

(defn q5->smt-expr
  "Encode a symbolic Q(sqrt(5)) AST into an SMT-LIB2 Real expression using s5 = sqrt(5).
   `var-env` maps a variable name (string) to its SMT form; with no entry a
   variable encodes as its bare name (an arbitrary Real). Conjugation is
   real: (conj (a + b*s5)) encodes as (a + b*(- s5)) = a - b*s5, via
   negate-s5-in on the encoded argument."
  ([expr s5-sym] (q5->smt-expr expr s5-sym {}))
  ([expr s5-sym var-env]
   (case (:op expr)
     :var   (get var-env (:name expr) (:name expr))
     :const (let [v (:val expr)]
              (format "(+ %s (* %s %s))"
                      (rat->smt-real (.a v))
                      (rat->smt-real (.b v))
                      s5-sym))
     :add   (format "(+ %s %s)"
                    (q5->smt-expr (:lhs expr) s5-sym var-env)
                    (q5->smt-expr (:rhs expr) s5-sym var-env))
     :sub   (format "(- %s %s)"
                    (q5->smt-expr (:lhs expr) s5-sym var-env)
                    (q5->smt-expr (:rhs expr) s5-sym var-env))
     :mul   (format "(* %s %s)"
                    (q5->smt-expr (:lhs expr) s5-sym var-env)
                    (q5->smt-expr (:rhs expr) s5-sym var-env))
     :conj  (negate-s5-in (q5->smt-expr (:arg expr) s5-sym var-env) s5-sym))))

(defn build-equivalence-check-smt2
  "Emit SMT-LIB2 script testing whether (= lhs rhs) holds given s5^2 = 5, s5 > 0.
   'unsat' on the negated equality means no counterexample exists in the encoded model."
  [vars lhs-expr rhs-expr]
  (let [s5 "s5_sqrt5"
        decls (map #(format "(declare-const %s Real)" %) (concat vars [s5]))
        axioms [(format "(assert (= (* %s %s) 5.0))" s5 s5)
                (format "(assert (> %s 0.0))" s5)]
        neg-goal (format "(assert (not (= %s %s)))"
                         (q5->smt-expr lhs-expr s5)
                         (q5->smt-expr rhs-expr s5))]
    (str/join
     "\n"
     (concat ["(set-logic QF_NRA)"]
             decls
             axioms
             [neg-goal
              "(check-sat)"
              "(get-model)"]))))

(defn q5-var-form
  "SMT form of a Q(sqrt(5)) variable v from its rational components:
   v = (+ v_a (* v_b s5)). Used only by the Q(√5)-form builder below."
  [vname s5-sym]
  (format "(+ %s_a (* %s_b %s))" vname vname s5-sym))

(defn build-q5-equivalence-check-smt2
  "Emit SMT-LIB2 script testing whether (= lhs rhs) holds, with each name in
   q5-vars ranging over Q(sqrt(5)) — NOT over all Reals. A variable meant to
   range over Q(sqrt(5)) is never declared as a bare Real: instead its two
   rational components (v_a, v_b) are declared as Reals and v stands for
   (+ v_a (* v_b s5)). Quantification tag: :q5-form. The bare-Real builder
   above tags :all-real and must only be used when the variable genuinely
   ranges over all Reals. 'unsat' on the negated equality means no
   counterexample exists among Q(sqrt(5)) elements."
  [q5-vars lhs-expr rhs-expr]
  (let [s5 "s5_sqrt5"
        var-env (into {} (map (fn [v] [v (q5-var-form v s5)]) q5-vars))
        decls (concat (mapcat (fn [v] [(format "(declare-const %s_a Real)" v)
                                       (format "(declare-const %s_b Real)" v)])
                      q5-vars)
                      [(format "(declare-const %s Real)" s5)])
        axioms [(format "(assert (= (* %s %s) 5.0))" s5 s5)
                (format "(assert (> %s 0.0))" s5)]
        neg-goal (format "(assert (not (= %s %s)))"
                         (q5->smt-expr lhs-expr s5 var-env)
                         (q5->smt-expr rhs-expr s5 var-env))]
    (str/join
     "\n"
     (concat ["(set-logic QF_NRA)"]
             decls
             axioms
             [neg-goal
              "(check-sat)"
              "(get-model)"]))))
