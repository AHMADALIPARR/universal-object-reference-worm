# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-sexp-reader.janet — reference
# equivalence tests for K16 (S-expression reader).
#
# References:
#  R1 — src/snapkitty/lisp/bridge/reader.cljs: read-lisp
#       wraps input in parens and EDN-reads; the bridge
#       tests assert (number? (first (read-lisp "42"))) and
#       (list? (first (read-lisp "(+ 1 2)"))).
#  R2 — clojure/ahmad_lisp_machine.clj tokenize/parse, and
#       K1 (janet/lisp-machine.janet): the machine side must
#       produce the same tokens and the same tagged word
#       trees as K1 on shared vectors. Equivalence is
#       asserted directly, not assumed.
#
# Run: janet test-sexp-reader.janet (from kernels/symbolic/).

(import ./sexp-reader :as r)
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

(defn main [& args]
  # --- bridge reader (R1) ---
  (check "read-atom-42"
         (r/read-lisp "42") [(int/s64 42)])
  # The bridge test asserts (number? (first result)) in
  # ClojureScript, where numbers are doubles. In Janet,
  # number? and int? both exclude int/s64, so the
  # equivalent assertion is the int/s64 type itself.
  (check "read-atom-first-is-number"
         (type (first (r/read-lisp "42"))) :core/s64)
  (check "read-list"
         (r/read-lisp "(+ 1 2)")
         [(tuple (symbol "+") (int/s64 1) (int/s64 2))])
  (check "read-list-first-is-tuple"
         (tuple? (first (r/read-lisp "(+ 1 2)"))) true)
  (check "read-multi-forms"
         (r/read-lisp "1 2 3")
         [(int/s64 1) (int/s64 2) (int/s64 3)])
  (check "read-nested"
         (r/read-lisp "((+ 1 2) 3)")
         [(tuple (tuple (symbol "+") (int/s64 1) (int/s64 2)) (int/s64 3))])
  (check "read-empty" (r/read-lisp "") [])
  (check "read-empty-list" (r/read-lisp "()") [[]])
  (check "read-string"
         (r/read-lisp "(print \"hi\")")
         [(tuple (symbol "print") "hi")])
  (check "read-string-escape"
         (r/read-lisp "\"a\\nb\"") ["a\nb"])
  (check "read-bool-nil"
         (r/read-lisp "true false nil") [true false nil])
  (check "read-negative" (r/read-lisp "-7") [(int/s64 -7)])
  (check "read-float"
         (r/read-lisp "1.5") [1.5])
  (check "read-keyword"
         (r/read-lisp ":foo") [(keyword "foo")])
  (check "read-quote"
         (r/read-lisp "'x")
         [(tuple (symbol "quote") (symbol "x"))])
  (check "read-comment"
         (r/read-lisp "42 ; a comment\n") [(int/s64 42)])
  (check-err "read-unbalanced-open"
             (fn [] (r/read-lisp "(+ 1 2")) "LISP parse error")
  (check-err "read-unbalanced-close"
             (fn [] (r/read-lisp "(+ 1 2))")) "LISP parse error")
  # --- lisp->knowledge (R1) ---
  (check "knowledge-list"
         (r/lisp->knowledge (tuple (symbol "+") (int/s64 1)))
         {:form (tuple (symbol "+") (int/s64 1))
          :type :list :value (symbol "+")})
  (check "knowledge-atom"
         (r/lisp->knowledge (int/s64 42))
         {:form (int/s64 42) :type :atom :value (int/s64 42)})
  # --- read-lisp-file (R1) ---
  (spit "/tmp/k16-test.lisp" "(+ 40 2)")
  (check "read-file"
         (r/read-lisp-file "/tmp/k16-test.lisp")
         [(tuple (symbol "+") (int/s64 40) (int/s64 2))])
  # --- machine tokenizer equivalence with K1 (R2) ---
  (check "machine-tokenize-eq"
         (r/machine-tokenize "(+ 1 2)")
         (tuple ;(k1/tokenize "(+ 1 2)")))
  (check "machine-tokenize-quote-eq"
         (r/machine-tokenize "'x")
         (tuple ;(k1/tokenize "'x")))
  (check "machine-tokenize-nested-eq"
         (r/machine-tokenize "((+ 1 2) 3)")
         (tuple ;(k1/tokenize "((+ 1 2) 3)")))
  # --- machine parser equivalence with K1 (R2) ---
  # Fresh symtabs on both sides, same token order, so the
  # interned ids must match exactly.
  (defn parse-both [src]
    (let [t1 (k1/make-symtab)
          t2 (r/make-symtab)]
      [(k1/parse (k1/tokenize src) t1)
       (r/machine-parse (r/machine-tokenize src) t2)]))
  (let [[a b] (parse-both "(+ 1 2)")]
    (check "machine-parse-add-eq" a b))
  (let [[a b] (parse-both "42")]
    (check "machine-parse-int-eq" a b))
  (let [[a b] (parse-both "nil")]
    (check "machine-parse-nil-eq" a b))
  (let [[a b] (parse-both "(quote x)")]
    (check "machine-parse-quote-eq" a b))
  (let [[a b] (parse-both "'x")]
    (check "machine-parse-quote-shorthand-eq" a b))
  (let [[a b] (parse-both "((+ 1 2) 3)")]
    (check "machine-parse-nested-eq" a b))
  (let [[a b] (parse-both "(cons 1 (quote (2 3)))")]
    (check "machine-parse-cons-quote-eq" a b))
  (let [[a b] (parse-both "(+ true false)")]
    (check "machine-parse-bools-eq" a b))
  (check-err "machine-parse-unbalanced"
             (fn [] (r/machine-parse (r/machine-tokenize "((+ 1") (r/make-symtab)))
             "unexpected end of input")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
