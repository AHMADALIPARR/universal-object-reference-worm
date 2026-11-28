# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-lisp-bridge-js.janet — reference
# equivalence tests for K66 (lisp-bridge-js.janet).
#
# References:
#  R1 — backend/ahmad-docking/lisp-bridge.mjs: the
#       SovereignLispMachine (tokenize/parse/eval/evalSrc/
#       evalSexp/worldDump/_seal/ahmadDock) and its builtin
#       table. Seals are pinned against the system sha256sum
#       oracle, not against the JS file.
#  R2 — janet/lisp-machine.janet (K1): the shared-vector
#       equivalence battery below. K1 has no define/if/let/
#       begin or `/`, so those vectors are K66-only and the
#       divergences are asserted explicitly instead.
#  R3 — FIPS 180-4: SHA-256("abc") =
#       ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad.
#
# Run: janet test-lisp-bridge-js.janet
#      (from kernels/symbolic/).

(import ./lisp-bridge-js :as js)
(import ../../janet/lisp-machine :as k1)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

# NOTE: `=` on mutable arrays is identity-based in this
# Janet build (tuples compare structurally); all value
# comparisons here use `deep=` so array results compare
# by content.
(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn check-err [name f want-sub]
  (let [[ok err] (protect (f))]
    (if (and (not ok) (string/find want-sub (string err)))
      (do (++ passed) (print "PASS " name))
      (do (++ failed)
          (print "FAIL " name " — ok " ok ", err " err ", want substring " want-sub)))))

(defn fixed-clock [ms] (fn [] ms))

# Convert a K1 tagged word to a plain JS-style value.
(defn k1->plain [m w]
  (case (w :tag)
    :nil nil
    :bool (w :val)
    :int (scan-number (string (w :val)))
    :sym (k1/sym-name (m :symtab) (w :id))
    :cons (let [parts @[]]
            (var cur w)
            (while (= :cons (cur :tag))
              (array/push parts (k1->plain m (cur :car)))
              (set cur (cur :cdr)))
            (if (= :nil (cur :tag))
              parts
              (array/push parts (k1->plain m cur))))))

(defn main [& args]
  # --- tokenizer (R1; D5) ---
  (check "tokenize basic" (js/tokenize "(+ 1 2)") @["(" "+" "1" "2" ")"])
  (check "tokenize quote-list" (js/tokenize "'(1 2)") @["'" "(" "1" "2" ")"])
  (check "tokenize quote-atom" (js/tokenize "'x") @["'x"])
  (check "tokenize empty" (js/tokenize "") @[])

  # --- parser (R1; D5, D8) ---
  (check "parse call" (js/parse "(+ 1 2)") @["+" 1 2])
  (check "parse quote-list" (js/parse "'(1 2)") @["quote" @[1 2]])
  (check "parse quote-atom is symbol" (js/parse "'x") "'x")
  (check "parse empty is nil" (js/parse "") nil)
  (check "parse nil" (js/parse "nil") nil)
  (check "parse true/#t" (js/parse "#t") true)
  (check "parse false" (js/parse "false") false)
  (check "parse hex" (js/parse "0x10") 16)
  (check "parse float" (js/parse "1.5") 1.5)
  (check "parse nested" (js/parse "(+ (* 2 3) 4)") @["+" @["*" 2 3] 4])
  (check-err "parse unbalanced errors" (fn [] (js/parse "(1 2")) "unexpected end of input")

  # --- arithmetic builtins (R1; D1, D6, D10) ---
  (let [m (js/make-machine)]
    (check "eval (+ 1 2 3)" ((js/eval-src m "(+ 1 2 3)") :result) 6)
    (check "eval tick 2" ((js/eval-src m "(* 3 4)") :tick) 2)
    # Seal pinned by the sha256sum oracle: SHA-256("1:3") first 16 hex.
    (let [m2 (js/make-machine)
          r (js/eval-src m2 "(+ 1 2)")]
      (check "eval-src seal" (r :seal) "85f2ef987b76f4c3")
      (check "eval-src agent" (r :agent) "METATRON"))
    (check "eval -" ((js/eval-src m "(- 10 3 2)") :result) 5)
    (check "eval - unary" ((js/eval-src m "(- 5)") :result) 5)
    (check "eval - empty is nil" ((js/eval-src m "(-)") :result) nil)
    (check "eval /" ((js/eval-src m "(/ 10 2)") :result) 5)
    (check "eval / by zero is 0" ((js/eval-src m "(/ 10 0)") :result) 0)
    (check "eval / zero then divide" ((js/eval-src m "(/ 10 0 2)") :result) 0)
    (check "eval + empty" ((js/eval-src m "(+)") :result) 0)
    (check "eval * empty" ((js/eval-src m "(*)") :result) 1))

  # --- list builtins (R1) ---
  (let [m (js/make-machine)]
    (check "car" ((js/eval-src m "(car (list 1 2 3))") :result) 1)
    (check "cdr" ((js/eval-src m "(cdr (list 1 2 3))") :result) @[2 3])
    (check "cons" ((js/eval-src m "(cons 1 2)") :result) @[1 2])
    (check "car non-array" ((js/eval-src m "(car 5)") :result) nil)
    (check "cdr non-array" ((js/eval-src m "(cdr 5)") :result) @[])
    (check "list empty" ((js/eval-src m "(list)") :result) @[])
    # Fresh machine: tick 1 then 2; seal is SHA-256("2:[1,2,3]") first 16.
    (let [m2 (js/make-machine)]
      (js/eval-src m2 "(+ 1 2)")
      (check "list seal" ((js/eval-src m2 "(list 1 2 3)") :seal) "a24065fa5dc693ad")))

  # --- quote / define / if / let / begin (R1; D2, D4, D10) ---
  (let [m (js/make-machine)]
    (check "quote list" ((js/eval-src m "(quote (1 2))") :result) @[1 2])
    (check "quote shorthand" ((js/eval-src m "'(1 2)") :result) @[1 2])
    (check "quote symbol" ((js/eval-src m "(quote x)") :result) "x")
    (check "define returns name" ((js/eval-src m "(define y 7)") :result) "y")
    (check "defined value" ((js/eval-src m "y") :result) 7)
    (check "define then use" ((js/eval-src m "(+ y 1)") :result) 8)
    (check "if true" ((js/eval-src m "(if true 1 2)") :result) 1)
    (check "if false" ((js/eval-src m "(if false 1 2)") :result) 2)
    (check "if 0 is falsy" ((js/eval-src m "(if 0 1 2)") :result) 2)
    # There are no string literals in this Lisp: `""` is a
    # 2-char SYMBOL, hence truthy -> then-branch. The JS
    # falsy-empty-string rule is unit-tested directly below.
    (check "if quote-symbol is truthy" ((js/eval-src m "(if \"\" 1 2)") :result) 1)
    (check "js-truthy? empty string" (js/js-truthy? "") false)
    (check "js-truthy? zero" (js/js-truthy? 0) false)
    (check "js-truthy? non-empty" (js/js-truthy? "x") true)
    (check "if missing else" ((js/eval-src m "(if false 1)") :result) nil)
    (check "let" ((js/eval-src m "(let ((x 5) (y 2)) (+ x y))") :result) 7)
    (check "let restores env" ((js/eval-src m "x") :result) "x")
    (check "begin" ((js/eval-src m "(begin 1 2 3)") :result) 3)
    (check "begin empty" ((js/eval-src m "(begin)") :result) nil))

  # --- predicates (R1; D7) ---
  (let [m (js/make-machine)]
    (check "null? nil" ((js/eval-src m "(null? nil)") :result) true)
    (check "null? empty list" ((js/eval-src m "(null? (list))") :result) true)
    (check "null? number" ((js/eval-src m "(null? 1)") :result) false)
    (check "atom? number" ((js/eval-src m "(atom? 1)") :result) true)
    (check "atom? list" ((js/eval-src m "(atom? (list 1))") :result) false)
    (check "eq? equal" ((js/eval-src m "(eq? 1 1)") :result) true)
    (check "eq? unequal" ((js/eval-src m "(eq? 1 2)") :result) false)
    (check "eq? symbols" ((js/eval-src m "(eq? (quote a) (quote a))") :result) true))

  # --- extensions: phi / freq-anchor / worm-seal / tick / agent-id (R1; D11) ---
  (let [m (js/make-machine "METATRON" (fixed-clock 1700000000000))]
    (check-close "phi" ((js/eval-src m "(phi)") :result) 1.618033988749895 1e-12)
    (check "freq-anchor default hz" ((js/eval-src m "(freq-anchor)") :result) 539847)
    (check "freq-anchor hz 100" ((js/eval-src m "(freq-anchor 100)") :result) 0)
    # R3: SHA-256("abc") first 16 hex.
    (check "worm-seal" ((js/eval-src m "(worm-seal abc)") :result) "ba7816bf8f01cfea")
    (check "tick builtin" ((js/eval-src m "(tick)") :result) 5)
    (check "agent-id builtin" ((js/eval-src m "(agent-id)") :result) "METATRON"))

  # --- world dump + ahmad-dock (R1) ---
  (let [m (js/make-machine)
        d (js/world-dump m)]
    # SHA-256("0:METATRON") first 16 hex, pinned by the oracle.
    (check "world-dump seal" (d :seal) "3f7ce07f9cb45923")
    (check "world-dump tick" (d :tick) 0)
    (check "world-dump agent" (d :agent) "METATRON")
    (check "vault length" (length (m :vault)) 1)
    (check "world-dump via eval" (((js/eval-src m "(world-dump)") :result) :tick) 1)
    (check "vault length 2" (length (m :vault)) 2))
  (let [m (js/make-machine)
        d (js/ahmad-dock m "tok")]
    # SHA-256("DOCKING:tok:{}") first 16 hex, pinned by the oracle.
    (check "ahmad-dock seal" (d :seal) "7d50eb97df5151b2")
    (check "ahmad-dock observed" (d :observed) true)
    (check "ahmad-dock token" (d :token) "tok"))

  # --- eval-sexp + errors (R1; D3, D4) ---
  (let [m (js/make-machine)
        r (js/eval-sexp m @["+" 1 2])]
    (check "eval-sexp" (r :result) 3)
    (check "eval-sexp tick" (r :tick) 1))
  (let [m (js/make-machine)]
    (check "bare unbound symbol is itself" ((js/eval-src m "zzz") :result) "zzz")
    (check-err "unbound head throws" (fn [] (js/eval-src m "(frobnicate 1)")) "Unbound: frobnicate")
    (check-err "eval depth guard" (fn [] (js/eval-src m (string/repeat "(" 1100))) "depth exceeded"))

  # --- K1 equivalence on shared vectors (R2) ---
  (each src ["(+ 1 2 3)" "(* 3 4)" "(- 10 3 2)"
             "(car (list 1 2 3))" "(cdr (list 1 2 3))"
             "(quote (1 2))" "'(1 2)"
             "(car (cdr (list 1 2 3)))"
             "(+ (* 2 3) (- 10 4))"
             "(list 1 (+ 2 3) 4)"]
    (let [mj (js/make-machine)
          mk (k1/make-machine)
          got ((js/eval-src mj src) :result)
          want (k1->plain mk (k1/machine-eval! mk src))]
      (check (string "K1 == K66 " src) got want)))

  # --- K1 divergences, asserted explicitly (R2) ---
  (let [mk (k1/make-machine)]
    (check-err "K1 define is Unbound" (fn [] (k1/machine-eval! mk "(define y 7)")) "Unbound: define")
    (check-err "K1 bare symbol is Unbound" (fn [] (k1/machine-eval! mk "zzz")) "Unbound: zzz"))
  (let [mj (js/make-machine)]
    (check "K66 define works" ((js/eval-src mj "(define y 7)") :result) "y")
    (check "K66 (-) is nil, K1 (-) is 0" ((js/eval-src mj "(-)") :result) nil))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
