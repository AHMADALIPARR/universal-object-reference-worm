# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-lisp-machine-rs.janet — reference
# equivalence tests for K51 (Rust Lisp evaluator).
#
# References:
#  R1 — backend/lisp-rs/eval.rs: special forms, builtins
#       0–14, truncating division, depth cap 512, error
#       strings; machine.rs tests (integer eval,
#       addition, define/lookup, if true/false, lambda
#       square, nested arithmetic, cons/car/cdr, display).
#  R2 — K1 (janet/lisp-machine.janet): the same
#       expressions must give the same results on the
#       shared subset (arithmetic, quote, define, if,
#       lambda); differences (D8) are asserted, not hidden.
#
# Run: janet test-lisp-machine-rs.janet (from kernels/symbolic/).

(import ./lisp-machine-rs :as rs)
(import ./lisp-word :as w)
(import ../../janet/lisp-machine :as k1)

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

(defn ev [src]
  # Evaluate in a fresh Rust machine, rendered as a
  # plain sexp.
  (let [m (rs/make-rs-machine)]
    (w/word->sexp (rs/rs-eval-str m src) (m :symtab))))

(defn ev-m [m src]
  (w/word->sexp (rs/rs-eval-str m src) (m :symtab)))

(defn k1-ev [src]
  # Same expression through K1's machine, rendered the
  # same way (K1's word->sexp is its own word-str shape;
  # use its word structs via its word-str for printing
  # and compare printed forms for the shared subset).
  (let [m (k1/make-machine)]
    (k1/word-str m (k1/machine-eval! m src))))

(defn rs-str [src]
  (let [m (rs/make-rs-machine)]
    (rs/word-str m (rs/rs-eval-str m src))))

(defn main [& args]
  # --- machine.rs tests, ported verbatim (R1) ---
  (check "rs-int-42" (ev "42") (int/s64 42))
  (check "rs-addition" (ev "(+ 1 2)") (int/s64 3))
  (let [m (rs/make-rs-machine)]
    (rs/rs-eval-str m "(define x 99)")
    (check "rs-define-and-lookup" (ev-m m "x") (int/s64 99)))
  (check "rs-if-true" (ev "(if #t 1 2)") (int/s64 1))
  (check "rs-if-false" (ev "(if #f 1 2)") (int/s64 2))
  (let [m (rs/make-rs-machine)]
    (rs/rs-eval-str m "(define square (lambda (x) (* x x)))")
    (check "rs-lambda-square" (ev-m m "(square 7)") (int/s64 49)))
  (check "rs-nested-arith" (ev "(* (+ 2 3) (- 10 4))") (int/s64 30))
  (check "rs-cons-car" (ev "(car (cons 10 20))") (int/s64 10))
  (check "rs-cons-cdr" (ev "(cdr (cons 10 20))") (int/s64 20))
  (check "rs-display-list" (rs-str "(list 1 2 3)") "(1 2 3)")
  # --- self-evaluating words (R1) ---
  (check "rs-nil" (ev "nil") nil)
  (check "rs-bool" (ev "#f") false)
  (check "rs-str" (ev "\"hi\"") "hi")
  # --- arithmetic builtins (R1) ---
  (check "rs-add-nary" (ev "(+ 1 2 3 4)") (int/s64 10))
  (check "rs-add-empty" (ev "(+)") (int/s64 0))
  (check "rs-sub-binary" (ev "(- 10 4)") (int/s64 6))
  (check "rs-sub-unary" (ev "(- 5)") (int/s64 -5))
  (check "rs-mul-nary" (ev "(* 2 3 4)") (int/s64 24))
  (check "rs-mul-empty" (ev "(*)") (int/s64 1))
  (check "rs-div" (ev "(/ 7 2)") (int/s64 3))
  (check "rs-div-neg-trunc" (ev "(/ -7 2)") (int/s64 -3))
  (check "rs-div-neg-trunc-2" (ev "(/ 7 -2)") (int/s64 -3))
  (check-err "rs-div-zero" (fn [] (ev "(/ 1 0)")) "division by zero")
  (check-err "rs-sub-arity-0" (fn [] (ev "(-)"))
             "arity error: - expects 1 or 2 args, got 0")
  (check-err "rs-sub-arity-3" (fn [] (ev "(- 1 2 3)"))
             "arity error: - expects 1 or 2 args, got 3")
  (check-err "rs-div-arity" (fn [] (ev "(/ 1)"))
             "arity error: / expects 2 args, got 1")
  (check-err "rs-add-type" (fn [] (ev "(+ 1 #t)"))
             "type error: expected integer, got Bool")
  (check "rs-lt" (ev "(< 1 2)") true)
  (check "rs-lt-false" (ev "(< 2 1)") false)
  (check "rs-gt" (ev "(> 2 1)") true)
  (check-err "rs-lt-type" (fn [] (ev "(< 1 #t)"))
             "type error: expected integer integer, got other")
  # --- eq? / null? / atom? / not (R1) ---
  (check "rs-eq-true" (ev "(eq? 1 1)") true)
  (check "rs-eq-false" (ev "(eq? 1 2)") false)
  (check "rs-eq-nary" (ev "(eq? 1 1 1)") true)
  (check "rs-eq-nary-false" (ev "(eq? 1 1 2)") false)
  (check "rs-eq-zero-args" (ev "(eq?)") true)
  (check "rs-eq-one-arg" (ev "(eq? 1)") true)
  # D2 (K54): two separately built conses are NOT eq?
  # (Rust PartialEq compares heap pointers).
  (check "rs-eq-cons-identity" (ev "(eq? (cons 1 2) (cons 1 2))") false)
  (let [m (rs/make-rs-machine)]
    (rs/rs-eval-str m "(define p (cons 1 2))")
    (check "rs-eq-cons-same" (ev-m m "(eq? p p)") true))
  (check "rs-null-true" (ev "(null? nil)") true)
  (check "rs-null-false" (ev "(null? 1)") false)
  (check "rs-null-no-args" (ev "(null?)") true)
  (check "rs-atom-int" (ev "(atom? 1)") true)
  (check "rs-atom-cons" (ev "(atom? (cons 1 2))") false)
  (check "rs-atom-nil" (ev "(atom? nil)") true)
  (check "rs-not-true" (ev "(not #f)") true)
  (check "rs-not-false" (ev "(not 1)") false)
  (check "rs-not-nil" (ev "(not nil)") true)
  (check "rs-not-no-args" (ev "(not)") true)
  (check "rs-list" (ev "(list 1 2 3)") [(int/s64 1) (int/s64 2) (int/s64 3)])
  (check "rs-list-empty" (ev "(list)") nil)
  # --- quote / if / begin / let / cond / and / or (R1) ---
  (check "rs-quote" (ev "(quote (1 2))") [(int/s64 1) (int/s64 2)])
  (check "rs-quote-shorthand" (ev "'x") (symbol "x"))
  (check "rs-quote-sym" (ev "(quote foo)") (symbol "foo"))
  (check "rs-if-no-else" (ev "(if #f 1)") nil)
  (check "rs-if-truthy-int" (ev "(if 0 1 2)") (int/s64 1))
  (check "rs-if-truthy-nil" (ev "(if nil 1 2)") (int/s64 2))
  (check "rs-begin" (ev "(begin 1 2 3)") (int/s64 3))
  (check "rs-begin-empty" (ev "(begin)") nil)
  (check "rs-let" (ev "(let ((x 2) (y 3)) (+ x y))") (int/s64 5))
  (check "rs-let-parent-frame"
         (ev "(let ((x 1)) (let ((y 2)) (+ x y)))") (int/s64 3))
  (check "rs-cond-first" (ev "(cond (#f 1) (#t 2) (else 3))") (int/s64 2))
  (check "rs-cond-else" (ev "(cond (#f 1) (else 3))") (int/s64 3))
  (check "rs-cond-none" (ev "(cond (#f 1) (#f 2))") nil)
  (check "rs-and-all" (ev "(and 1 2 3)") (int/s64 3))
  (check "rs-and-short" (ev "(and 1 #f 3)") false)
  (check "rs-and-empty" (ev "(and)") true)
  (check "rs-or-first" (ev "(or #f 2 3)") (int/s64 2))
  (check "rs-or-none" (ev "(or #f nil)") false)
  (check "rs-or-empty" (ev "(or)") false)
  # --- define / set! (R1) ---
  (let [m (rs/make-rs-machine)]
    (rs/rs-eval-str m "(define x 1)")
    (rs/rs-eval-str m "(set! x 2)")
    (check "rs-set" (ev-m m "x") (int/s64 2))
    (check "rs-set-returns-nil" (ev-m m "(set! x 3)") nil)
    (check "rs-define-returns-sym"
           (ev-m m "(define y 9)") (symbol "y")))
  (check-err "rs-define-non-sym" (fn [] (ev "(define 1 2)"))
             "type error: expected symbol, got Integer")
  (check-err "rs-unbound" (fn [] (ev "nosuchvar"))
             "unbound symbol: nosuchvar")
  (check-err "rs-apply-non-fn" (fn [] (ev "(1 2)"))
             "type error: expected closure or builtin, got Integer")
  (check-err "rs-car-non-cons" (fn [] (ev "(car 1)"))
             "type error: expected cons, got Integer")
  (check-err "rs-cdr-non-cons" (fn [] (ev "(cdr nil)"))
             "type error: expected cons, got Nil")
  # --- closures: D1 bind ALL params (R1, fixed) ---
  (let [m (rs/make-rs-machine)]
    (rs/rs-eval-str m "(define add2 (lambda (a b) (+ a b)))")
    (check "rs-lambda-two-params" (ev-m m "(add2 3 4)") (int/s64 7))
    (rs/rs-eval-str m "(define f3 (lambda (a b c) (+ a (+ b c))))")
    (check "rs-lambda-three-params" (ev-m m "(f3 1 2 3)") (int/s64 6)))
  (let [m (rs/make-rs-machine)]
    # Variadic: a bare Symbol param binds the whole arg
    # list (Rust bind_params Symbol arm).
    (rs/rs-eval-str m "(define v (lambda args args))")
    (check "rs-lambda-variadic" (ev-m m "(v 1 2 3)")
           [(int/s64 1) (int/s64 2) (int/s64 3)]))
  (let [m (rs/make-rs-machine)]
    # Closures capture the defining frame.
    (rs/rs-eval-str m "(define x 10)")
    (rs/rs-eval-str m "(define getx (lambda () x))")
    (check "rs-closure-captures-env" (ev-m m "(getx)") (int/s64 10)))
  # --- recursion + depth cap (R1, D6) ---
  (let [m (rs/make-rs-machine)]
    (rs/rs-eval-str m "(define fact (lambda (n) (if (eq? n 0) 1 (* n (fact (- n 1))))))")
    (check "rs-fact-5" (ev-m m "(fact 5)") (int/s64 120)))
  (let [m (rs/make-rs-machine)]
    (rs/rs-eval-str m "(define loop (lambda (n) (loop (+ n 1))))")
    (check-err "rs-depth-cap" (fn [] (ev-m m "(loop 0)"))
               "stack overflow — recursion limit reached"))
  # --- print builtin (R1, D5) ---
  (let [m (rs/make-rs-machine)]
    (check "rs-print-returns-last"
           (w/word->sexp (rs/rs-eval-str m "(print 1 2)") (m :symtab))
           (int/s64 2))
    (check "rs-print-log" (tuple ;(m :print-log)) ["1 2 "])
    (check "rs-print-no-args"
           (w/word->sexp (rs/rs-eval-str m "(print)") (m :symtab)) nil))
  # --- Agent/Trust are self-evaluating (D8) ---
  (let [m (rs/make-rs-machine)]
    (check "rs-agent-self-eval"
           (w/word->sexp (rs/rs-eval m (w/agent-word 7) 0) (m :symtab))
           [:agent 7])
    (check "rs-trust-self-eval"
           (w/word->sexp (rs/rs-eval m (w/trust-word 3) 0) (m :symtab))
           [:trust 3]))
  # --- display (R1: machine.rs display) ---
  (check "rs-display-dotted" (rs-str "(cons 1 2)") "(1 . 2)")
  (check "rs-display-closure" (rs-str "(lambda (x) x)") "#<closure>")
  (check "rs-display-builtin" (rs-str "+") "#<builtin:3>")
  (check "rs-display-str" (rs-str "\"ab\"") "\"ab\"")
  # --- equivalence vs K1 (R2) on the shared subset ---
  # Same expressions -> same printed results.
  (each src ["42" "(+ 1 2)" "(* (+ 2 3) (- 10 4))" "(+ 1 2 3 4)"
             "(quote (1 2))" "'x" "(list 1 2 3)" "(car (cons 10 20))"
             "(cdr (cons 10 20))" "(cons 1 2)"]
    (check (string "k1-equiv: " src) (rs-str src) (k1-ev src)))
  (let [m1 (rs/make-rs-machine)
        m2 (k1/make-machine)]
    (rs/rs-eval-str m1 "(define x 99)")
    # K1 has no define special form: evaluating the
    # define itself throws "Unbound: define" (its
    # evaluator evaluates the car first), and a later
    # lookup of x throws too. The shared-subset claim is
    # only for expressions both machines evaluate;
    # define is NOT shared.
    (check "k1-define-throws"
           (let [[ok _] (protect (k1/machine-eval! m2 "(define x 99"))]
             ok)
           false)
    (check "k1-define-no-binding"
           (let [[ok _] (protect (k1/machine-eval! m2 "x"))]
             ok)
           false)
    (check "rs-define-works" (ev-m m1 "x") (int/s64 99)))
  # D8: K1's evaluator has no lambda/let/cond/set! and
  # no depth-512 cap (its cap is 1000); the Rust machine
  # pre-binds builtins in the env while K1 self-evaluates
  # builtin names. Asserted here as the boundary of the
  # shared subset.
  (check-err "k1-no-lambda"
             (fn [] (k1-ev "(lambda (x) x)")) "Unbound: lambda")

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
