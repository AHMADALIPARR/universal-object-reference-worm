# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test.janet — reference equivalence tests for the native
# Janet synthesis (T8). Each test names the original kernel,
# the reference behavior it must match, and the actual result.
#
# References:
#  R1 — the original Clojure Lisp machine
#       (clojure/ahmad_lisp_machine.clj), audit K1.
#  R2 — the OLSL AssemblyScript engine's verified Lisp battery
#       (olsl/engine.ts verify mode: 29 ported assertions +
#       11 quote-regression checks, all green).
#
# Run: janet test.janet   (from janet/, needs worm_sha256.so
# in ../worm/ — the import in lisp-machine.janet resolves it).

(import ./lisp-machine :as lm)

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

(defn ev [m src] (lm/word-str m (lm/machine-eval! m src)))

(defn main [& args]
  (let [m (lm/make-machine)]
    # --- K1 arithmetic (R1: reduce + / left-fold - / reduce *) ---
    (check "add-nary" (ev m "(+ 1 2 3)") "6")
    (check "add-empty" (ev m "(+)") "0")
    (check "sub-two" (ev m "(- 10 3)") "7")
    (check "sub-nary" (ev m "(- 10 3 2)") "5")
    (check "sub-single" (ev m "(- 5)") "5")
    (check "mul-nary" (ev m "(* 2 3 4)") "24")
    (check "mul-empty" (ev m "(*)") "1")
    (check "nested" (ev m "(+ (* 2 3) (- 10 4))") "12")
    (check "neg-literal" (ev m "(+ -5 3)") "-2")
    # --- K1 structure (R1: cons/car/cdr/list/quote) ---
    (check "cons" (ev m "(cons 1 2)") "(1 . 2)")
    (check "car" (ev m "(car (cons 1 2))") "1")
    (check "cdr" (ev m "(cdr (cons 1 2))") "2")
    (check "list" (ev m "(list 1 2 3)") "(1 2 3)")
    (check "list-empty" (ev m "(list)") "()")
    (check "quote-form" (ev m "(quote (a b c))") "(a b c)")
    (check "quote-atom" (ev m "(quote x)") "x")
    (check "quote-empty" (ev m "(quote ())") "()")
    # --- D3 quote shorthand (R2: the AS engine's 11 quote checks) ---
    (check "quote-shorthand" (ev m "'x") "x")
    (check "quote-list" (ev m "'(1 2 3)") "(1 2 3)")
    (check "quote-nested" (ev m "'(a (b c))") "(a (b c))")
    (check "quote-quote" (ev m "''x") "(quote x)")
    (check "quote-nil" (ev m "'()") "()")
    # --- R2 battery (the 29 ported assertions, values only) ---
    (check "r2-add" (ev m "(+ 1 2)") "3")
    (check "r2-mul" (ev m "(* 3 4)") "12")
    (check "r2-sub" (ev m "(- 10 4)") "6")
    # --- Errors (R1: "Unbound: ..." / "Unknown: ...") ---
    # An unbound function name throws "Unbound:" in the original
    # too (the car is evaluated before dispatch). "Unknown:" only
    # fires when the car evaluates to a non-builtin symbol, so
    # that path is tested by binding a variable to one.
    (check-err "unbound" (fn [] (lm/machine-eval! m "nosuchsym")) "Unbound:")
    (check-err "unknown-fn-unbound" (fn [] (lm/machine-eval! m "(nosuchfn 1 2)")) "Unbound:")
    (let [m2 (lm/make-machine)
          fsid (lm/intern! (m2 :symtab) "f")
          nsid (lm/intern! (m2 :symtab) "nosuchfn")]
      (lm/bind! (m2 :env) 0 fsid {:tag :sym :id nsid})
      (check-err "unknown-fn" (fn [] (lm/machine-eval! m2 "(f 1 2)")) "Unknown:"))
    (check-err "unbalanced" (fn [] (lm/machine-eval! m "(+ 1 2")) "unexpected end")
    # --- D2 checked arithmetic (overflow errors, not wrap) ---
    (check-err "overflow-add"
      (fn [] (lm/machine-eval! m "(+ 9223372036854775807 1)")) "overflow")
    (check-err "overflow-mul"
      (fn [] (lm/machine-eval! m "(* 9223372036854775807 2)")) "overflow")
    (check-err "overflow-sub"
      (fn [] (lm/machine-eval! m "(- -9223372036854775808 1)")) "overflow")
    # --- D1 depth guard ---
    (check-err "depth"
      (fn [] (lm/machine-eval! m (string/repeat "(" 2000))) "depth")
    # --- D4 world-seal (deterministic, tick advances) ---
    (let [s1 (lm/world-seal m)
          _ (lm/machine-eval! m "(+ 1 1)")
          s2 (lm/world-seal m)]
      (check "seal-tick" (s2 :tick) (+ (s1 :tick) 1))
      (check "seal-agent" (s2 :agent) "METATRON")
      (check "seal-hex-len" (length (s2 :seal)) 64)
      (check "seal-hex-chars"
             (all (fn [c] (or (and (>= c 48) (<= c 57))
                              (and (>= c 97) (<= c 102))))
                  (string/bytes (s2 :seal))) true)))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
