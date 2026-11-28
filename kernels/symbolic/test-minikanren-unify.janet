# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-minikanren-unify.janet — reference
# equivalence tests for K104 (minikanren-unify.janet).
#
# References:
#  R1 — dsssl-synthesis/dsssl-synthesis-fixed.mjs:
#       unify/deref/isVariable/termsEqual/occursCheck
#       (the "_" convention, Map mutated in place).
#  R2 — dsssl-synthesis/refine-eval-append.mjs:
#       MiniKanren.run/_runGoals/solution +
#       AppendDomain.appendGoal (append_rec unhandled).
#  R3 — demo-self-modifying-lisp.mjs: walk/unify/isVar
#       (the "?" convention, copy-on-bind, NO occurs
#       check).
#  R4 — dsssl-synthesis/sovereign-dsssl.dsl +
#       dsssl-kernel.mjs: lookup/unify-hole (alist).
#  R5 — kernels/symbolic/minikanren.janet (K59):
#       equivalence on shared vectors + the occurs-check
#       difference (K59 D2: no occurs check) and the
#       struct-unification difference (K59 D3).
#  R6 — audit/kernels.md K104 points 2, 3, 10, 13.
#
# Run: janet test-minikanren-unify.janet
#      (from kernels/symbolic/).

(import ./minikanren-unify :as u)
(import ./minikanren :as k59)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- R1: unify basics ---
  (check "identical returns env" (u/unify 1 1 {}) {})
  (check "var binds" (u/unify "_x" 5 {}) {"_x" 5})
  (check "var binds other side" (u/unify 5 "_x" {}) {"_x" 5})
  (check "var var binds" (u/unify "_x" "_y" {}) {"_x" "_y"})
  (check "scalar mismatch" (u/unify 1 2 {}) nil)
  (check "nested lists" (u/unify ["_x" 2] [5 2] {}) {"_x" 5})
  (check "length mismatch" (u/unify [1 2] [1] {}) nil)
  (check "nested failure" (u/unify ["_x" 1] [5 2] {}) nil)
  (check "deep nested" (u/unify ["a" ["_x" "b"]] ["a" [1 "b"]] {})
         {"_x" 1})
  (check "tuple and array unify"
         (u/unify @["_x" 2] [5 2] {}) {"_x" 5})

  # --- R1: deref ---
  (check "deref chain" (u/deref "_a" {"_a" "_b" "_b" 5}) 5)
  (check "deref unbound" (u/deref "_a" {}) "_a")
  (check "deref non-var" (u/deref [1 "_a"] {"_a" 2}) [1 "_a"])
  # D3: hand-built cyclic env stops instead of looping.
  (check "deref cyclic env bounded"
         (u/deref "_a" {"_a" "_b" "_b" "_a"}) "_a")

  # --- R1: occurs check ---
  (check "occurs direct" (u/unify "_x" ["_x"] {}) nil)
  (check "occurs nested" (u/unify "_x" ["a" "_x"] {}) nil)
  (check "occurs after deref"
         (u/unify "_x" ["_y"] {"_y" "_x"}) nil)
  (check "occurs no false positive"
         (u/unify "_x" ["_y"] {}) {"_x" ["_y"]})

  # --- R1/D2: no partial mutation on failure ---
  (let [env0 {}]
    (check "failed unify returns nil" (u/unify ["_a" 3] [1 2] env0) nil)
    (check "input env untouched" env0 {})
    (check "fresh unify still works" (u/unify "_a" 1 env0) {"_a" 1}))

  # --- R3/D1: "?" is NOT a variable here ---
  (check "question var is plain" (u/variable? "?x") false)
  (check "question var does not bind" (u/unify "?x" 1 {}) nil)

  # --- R4: alist lookup / unify-hole ---
  (check "lookup missing" (u/lookup "?x" []) nil)
  (check "lookup found" (u/lookup "?x" [["?x" 1] ["?y" 2]]) 1)
  (check "unify-hole extends"
         (u/unify-hole "?x" 1 []) [["?x" 1]])
  (check "unify-hole agrees"
         (u/unify-hole "?x" 1 [["?x" 1]]) [["?x" 1]])
  (check "unify-hole contradicts"
         (u/unify-hole "?x" 2 [["?x" 1]]) nil)
  (let [env [["?x" 1]]]
    (check "unify-hole input unchanged"
           (do (u/unify-hole "?x" 2 env) env) [["?x" 1]]))

  # --- R2: run (unify / conde / append-rec) ---
  # run returns an ARRAY of env structs (D9).
  (check "run one unify"
         (u/run [{:type :unify :left "_x" :right 1}])
         @[{"_x" 1}])
  (check "run failing unify" (u/run [{:type :unify :left 1 :right 2}]) @[])
  (check "run conde two solutions"
         (u/run [{:type :conde
                  :branches [[{:type :unify :left "_x" :right 1}]
                             [{:type :unify :left "_x" :right 2}]]}])
         @[{"_x" 1} {"_x" 2}])
  # D2: a failed conde branch leaks nothing into the next.
  (check "run conde branch isolation"
         (u/run [{:type :conde
                  :branches [[{:type :unify :left "_x" :right 1}
                              {:type :unify :left 1 :right 2}]
                             [{:type :unify :left "_x" :right 2}]]}])
         @[{"_x" 2}])
  (check "run max-results cap"
         (u/run [{:type :conde
                  :branches [[{:type :unify :left "_x" :right 1}]
                             [{:type :unify :left "_x" :right 2}]
                             [{:type :unify :left "_x" :right 3}]]}] 2)
         @[{"_x" 1} {"_x" 2}])
  # D6/D7: append_rec is handled. Lists are nested pairs
  # ([1 [2 []]] is [1 2]), as in the original's
  # appendGoal — flat arrays do NOT work there either
  # (unify(2, [_h _t]) fails), and they do not work here.
  # D10: solutions are read out with reify (the raw
  # solution derefs only the top level).
  (let [env (get (u/run [(u/append-goal [1 [2 []]] [3 []] "_z")]) 0)]
    (check "run append ground" (u/reify "_z" env) [1 [2 [3 []]]])
    (check "solution is shallow (as in original)"
           # Fresh vars share one counter: call 1 makes
           # _h1, _t2, _z3 — so the top pair is [_h1 _z3].
           (get (u/solution env ["_z"]) "_z") ["_h1" "_z3"]))
  (check "run append flat arrays fail (as in original)"
         (u/run [(u/append-goal [1 2] [3] "_z")]) @[])
  # append([1 2 3]) splits four ways.
  (check "run append splits"
         (length (u/run [(u/append-goal "_x" "_y" [1 [2 [3 []]]])])) 4)
  (let [env (get (u/run [(u/append-goal [] [3] "_z")]) 0)]
    (check "run append empty" (u/reify "_z" env) [3]))

  # --- D10: reify ---
  (check "reify nested" (u/reify ["_a" "_b"] {"_a" 1 "_b" 2}) [1 2])
  (check "reify unbound var" (u/reify "_a" {}) "_a")

  # --- R2: solution derefs ---
  (check "solution derefs"
         (u/solution {"_x" 1 "_y" "_x"} ["_x" "_y"])
         {"_x" 1 "_y" 1})

  # --- R5: equivalence vs K59 on shared vectors ---
  (check "k59 agree var binds"
         (u/unify "_.1" 5 {}) (k59/unify "_.1" 5 {}))
  (check "k59 agree nested"
         (u/unify ["_.1" 2] [5 2] {}) (k59/unify ["_.1" 2] [5 2] {}))
  (check "k59 agree deref chain"
         (u/deref "_.1" {"_.1" "_.2" "_.2" 7})
         (k59/walk "_.1" {"_.1" "_.2" "_.2" 7}))
  # D4: the REAL difference — K59 has NO occurs check.
  (check "k59 binds cyclically (no occurs check)"
         (k59/unify "_.1" ["_.1"] {}) {"_.1" ["_.1"]})
  (check "k104 refuses cyclically (occurs check)"
         (u/unify "_.1" ["_.1"] {}) nil)
  # D5: K59 unifies structs key-wise; this core does not.
  (check "k59 struct unify binds"
         (k59/unify {:a "_.1"} {:a 1} {}) {"_.1" 1})
  (check "k104 struct unify fails"
         (u/unify {:a "_x"} {:a 1} {}) nil)
  (check "k104 equal structs unify"
         (u/unify {:a 1} {:a 1} {}) {})

  # --- D8: nil is not a bindable value ---
  (check "bind nil dropped" (u/unify "_x" nil {}) {})

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
