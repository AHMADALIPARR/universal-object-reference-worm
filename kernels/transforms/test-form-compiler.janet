# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-form-compiler.janet — reference
# equivalence tests for K17 (form→knowledge compiler).
#
# References:
#  R1 — src/snapkitty/lisp/bridge/compiler.cljs:
#       compile-form / compile-lisp.
#  R2 — test/snapkitty/lisp/bridge_test.cljs: symbol ->
#       :symbol, number -> :number, sexpr -> :sexpr.
#  R3 — K16 (kernels/symbolic/sexp-reader.janet): the forms
#       compiled here are the bridge reader's values.
#
# Run: janet test-form-compiler.janet (from kernels/transforms/).

(import ./form-compiler :as c)
(import ../symbolic/sexp-reader :as r)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- compile-form (R1, R2) ---
  (check "symbol"
         (c/compile-form (symbol "x")) {:type :symbol :name "x"})
  (check "symbol-type"
         ((c/compile-form (symbol "x")) :type) :symbol)
  (check "number-int"
         (c/compile-form (int/s64 42)) {:type :number :value (int/s64 42)})
  (check "number-type"
         ((c/compile-form 42) :type) :number)
  (check "number-float"
         (c/compile-form 1.5) {:type :number :value 1.5})
  (check "string"
         (c/compile-form "hi") {:type :string :value "hi"})
  (check "sexpr"
         (c/compile-form (tuple (symbol "+") (int/s64 1) (int/s64 2)))
         {:type :sexpr
          :head (symbol "+")
          :args [{:type :number :value (int/s64 1)}
                 {:type :number :value (int/s64 2)}]})
  (check "sexpr-type"
         ((c/compile-form (tuple (symbol "+") (int/s64 1) (int/s64 2))) :type)
         :sexpr)
  # The head stays RAW (uncompiled) while the args compile.
  (check "sexpr-head-raw"
         ((c/compile-form (tuple (symbol "+") (symbol "x"))) :head)
         (symbol "+"))
  (check "sexpr-arg-symbol-compiled"
         (first ((c/compile-form (tuple (symbol "+") (symbol "x"))) :args))
         {:type :symbol :name "x"})
  (check "sexpr-nested"
         (c/compile-form (tuple (symbol "f")
                                (tuple (symbol "g") (int/s64 1))))
         {:type :sexpr
          :head (symbol "f")
          :args [{:type :sexpr
                  :head (symbol "g")
                  :args [{:type :number :value (int/s64 1)}]}]})
  (check "sexpr-empty"
         (c/compile-form []) {:type :sexpr :head nil :args []})
  (check "unknown-keyword"
         (c/compile-form (keyword "foo"))
         {:type :unknown :value (keyword "foo")})
  (check "unknown-nil"
         (c/compile-form nil) {:type :unknown :value nil})
  (check "unknown-bool"
         (c/compile-form true) {:type :unknown :value true})
  # --- compile-lisp (R1, R3) ---
  (check "compile-lisp-one"
         (c/compile-lisp "(+ 1 2)")
         [{:type :sexpr
           :head (symbol "+")
           :args [{:type :number :value (int/s64 1)}
                  {:type :number :value (int/s64 2)}]}])
  (check "compile-lisp-multi"
         (c/compile-lisp "x 42")
         [{:type :symbol :name "x"}
          {:type :number :value (int/s64 42)}])
  (check "compile-lisp-empty" (c/compile-lisp "") [])
  # compile-lisp agrees with compiling the reader's forms.
  (check "compile-lisp-matches-reader"
         (c/compile-lisp "(f \"s\" :k)")
         (tuple ;(map c/compile-form (r/read-lisp "(f \"s\" :k)"))))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
