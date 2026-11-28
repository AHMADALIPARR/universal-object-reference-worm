# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Unification is sound: the returned substitution makes the two terms equal when walked under it, and the occurs check rejects every cyclic binding.

# kernels/symbolic/minikanren-unify.janet — K104:
# miniKanren unification core (unify / deref /
# occurs-check).
#
# Native Janet synthesis of the originals:
#   dsssl-synthesis/dsssl-synthesis-fixed.mjs
#     unify / deref / isVariable / termsEqual /
#     occursCheck
#   dsssl-synthesis/dsssl-synthesis.mjs
#     SExprMiniKanren.unify / deref / isVariable /
#     termsEqual / occursCheck
#   dsssl-synthesis/refine-eval-append.mjs
#     MiniKanren.unify / deref / isVariable /
#     termsEqual / occursCheck / run / _runGoals /
#     solution + AppendDomain.appendGoal
#   demo-self-modifying-lisp.mjs
#     walk / unify / isVar (the `?`-prefix variant)
#   dsssl-synthesis/sovereign-dsssl.dsl
#     lookup / unify-hole (alist variant)
#   dsssl-synthesis/dsssl-kernel.mjs
#     lookup / unifyHole (alist variant)
# See audit/kernels.md K104.
#
# The four .mjs copies are the same algorithm; the .dsl
# and kernel carry the smaller alist lookup/unify-hole
# pair. This module is ONE core replacing all of them
# (audit K104 point 13).
#
# Model: terms are Janet values (strings, numbers,
# booleans, tuples/arrays as lists). Variables are
# strings starting with "_" (the dsssl convention).
# The env is an immutable struct var -> term, threaded
# functionally: unify returns a fresh struct or nil
# (FAIL). The input env is NEVER mutated, so a failed
# unify leaves no stray bindings behind.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. ONE variable convention: the "_" prefix (audit
#      K104 point 13). The demo's "?" prefix is NOT a
#      variable here — "?x" is a plain string. The
#      demo's isVar/unify are otherwise the same
#      algorithm (copy-on-bind, no occurs check — see
#      D4).
#  D2. Functional env (copy-on-bind, like the demo).
#      The three dsssl .mjs variants mutate the caller's
#      Map in place and do NOT roll back on later
#      failure (audit K104 point 3); refine-eval-append's
#      _runGoals even threads one Map through conde
#      branches, so a failed branch's bindings leak into
#      the next branch. Here a failed unify returns nil
#      and the caller's env is untouched; each conde
#      branch starts from the incoming env.
#  D3. deref carries an explicit visited set, bounding
#      the chain length (audit K104 point 13). A
#      hand-built cyclic env (impossible to construct
#      through unify, thanks to the occurs check) makes
#      the original deref loop forever; this one stops
#      at the repeated variable and returns it.
#  D4. Occurs check PRESENT, as in all four dsssl
#      sources. This is a REAL difference from K59
#      (kernels/symbolic/minikanren.janet, D2): K59's
#      two sources bind a logic variable to ANY term
#      with no occurs check, so K59 unify("_.1",
#      ["_.1"]) binds cyclically while this core
#      returns nil. The test proves both behaviours
#      side by side.
#  D5. Struct terms are NOT unified key-wise. K59
#      unifies objects (its D3); the dsssl sources only
#      handle arrays/scalars, so two structs unify only
#      when structurally equal (via terms-equal?). The
#      test asserts the difference explicitly.
#  D6. append_rec goals ARE handled (audit K104 point
#      13): run expands an :append-rec goal through
#      append-goal. The originals define appendGoal but
#      never call it, and run silently drops the
#      append_rec goal, so even run cannot recurse
#      there. Unknown goal types are skipped (the
#      originals drop the rest of the goal list; here
#      the remaining goals still run).
#  D7. append-goal generates FRESH variable names per
#      expansion (_h1/_t1/_z1, ...). The original
#      reuses the literal names "_h"/"_t"/"_z" at every
#      recursion level, which collides across levels
#      once the env already binds them.
#  D8. Binding a variable to nil is dropped: Janet
#      structs cannot hold a nil-valued key, so
#      (unify "_x" nil {}) returns {} (the var stays
#      unbound) rather than a binding to nil. The JS
#      Map can hold undefined; no shipped use binds nil.
#  D9. run is eager (collects solutions into an array),
#      like K59's D1: the original run is also eager
#      (it pushes into a solutions array), so nothing
#      is lost here. max-results defaults to 10, as in
#      the original.
# D10. reify is ADDED (taken from the K59 core). The
#      dsssl sources' `solution` derefs only the
#      top-level variable, so a solution like _z comes
#      back as ["_h1" "_z3"] with nested variables
#      unresolved. reify walks the whole term so a
#      caller can read the answer out. Depth is capped
#      at 100 so a hand-built cyclic env cannot loop
#      it (deref alone already bounds the chain, D3).

(defn variable? [t]
  (and (string? t) (string/has-prefix? "_" t)))

(defn- seq-term? [t]
  (or (tuple? t) (array? t)))

(defn deref [term env]
  # Follow the binding chain; stop at a repeated variable
  # (D3) instead of looping forever on a cyclic env.
  (var cur term)
  (let [seen @{}]
    (while (and (variable? cur) (has-key? env cur) (not (get seen cur)))
      (put seen cur true)
      (set cur (get env cur)))
    cur))

(defn terms-equal? [t1 t2]
  # Structural equality; tuples and arrays compare as
  # lists (the JS side has only arrays).
  (cond
    (and (seq-term? t1) (seq-term? t2))
    (and (= (length t1) (length t2))
         (all (fn [i] (terms-equal? (get t1 i) (get t2 i)))
              (range (length t1))))
    (= t1 t2)))

(defn occurs-check? [variable term env]
  (let [t (deref term env)]
    (cond
      (terms-equal? t variable) true
      (seq-term? t)
      (do (var found false)
          (each x t
            (when (occurs-check? variable x env)
              (set found true)))
          found)
      false)))

(defn unify [u v env]
  # First-order syntactic unification. Returns a fresh env
  # struct, or nil on failure. Never mutates env (D2).
  (let [u (deref u env)
        v (deref v env)]
    (cond
      (terms-equal? u v) env
      (variable? u)
      (if (occurs-check? u v env)
        nil
        (struct ;(kvs env) u v))
      (variable? v)
      (if (occurs-check? v u env)
        nil
        (struct ;(kvs env) v u))
      (and (seq-term? u) (seq-term? v) (= (length u) (length v)))
      (do (var cur env)
          (var i 0)
          (while (and cur (< i (length u)))
            (set cur (unify (get u i) (get v i) cur))
            (++ i))
          cur)
      nil)))

(defn reify [term env &opt depth]
  # Deep deref: resolve variables everywhere inside the
  # term (D10). Depth-capped at 100.
  (default depth 0)
  (if (> depth 100)
    term
    (let [t (deref term env)]
      (cond
        (variable? t) t
        (seq-term? t)
        (tuple ;(map (fn [x] (reify x env (+ depth 1))) t))
        t))))

(defn solution [env variables]
  # Deref each variable in the solution env (mirrors
  # MiniKanren.solution). NOTE: shallow, as in the
  # original — nested variables stay unresolved; use
  # reify to read a solution out fully (D10).
  (let [out @{}]
    (each v variables
      (put out v (deref v env)))
    (table/to-struct out)))

(var append-var-n 0)

(defn- fresh-append-var [prefix]
  (++ append-var-n)
  (string prefix append-var-n))

(defn append-goal [x y z]
  # append(X, Y, Z) :- Z = X ++ Y. Base: append([], Y, Y).
  # Step: append([H|T], Y, [H|Z]) :- append(T, Y, Z).
  # Fresh variables per expansion (D7).
  (let [h (fresh-append-var "_h")
        t (fresh-append-var "_t")
        z2 (fresh-append-var "_z")]
    {:type :conde
     :branches [[{:type :unify :left x :right []}
                 {:type :unify :left y :right z}]
                [{:type :unify :left x :right [h t]}
                 {:type :unify :left z :right [h z2]}
                 {:type :append-rec :t t :y y :z z2}]]}))

(defn- run-goals [goals env solutions max-results]
  (when (< (length solutions) max-results)
    (if (empty? goals)
      (array/push solutions env)
      (let [goal (get goals 0)
            rest (tuple ;(drop 1 goals))]
        (cond
          (= (goal :type) :unify)
          (let [env2 (unify (goal :left) (goal :right) env)]
            (when env2
              (run-goals rest env2 solutions max-results)))
          (= (goal :type) :conde)
          (each branch (goal :branches)
            (run-goals (tuple ;branch ;rest) env solutions max-results))
          (= (goal :type) :append-rec)
          (run-goals (tuple ;[(append-goal (goal :t) (goal :y) (goal :z))] ;rest)
                     env solutions max-results)
          # Unknown goal type: skip it and keep going (D6).
          (run-goals rest env solutions max-results))))))

(defn run [goals &opt max-results]
  # Depth-first relational search over :unify / :conde /
  # :append-rec goals. Returns an array of env structs
  # (eager; D9). max-results caps the stream (default 10).
  (default max-results 10)
  (let [solutions @[]]
    (run-goals goals {} solutions max-results)
    solutions))

(defn lookup [var-name env]
  # Alist lookup (sovereign-dsssl.dsl / dsssl-kernel.mjs):
  # env is an array of [var value] pairs; nil when unbound.
  (var found nil)
  (each [k v] env
    (when (and (nil? found) (= k var-name))
      (set found v)))
  found)

(defn unify-hole [var-name candidate env]
  # Alist unify-hole (sovereign-dsssl.dsl /
  # dsssl-kernel.mjs): extend the alist, keep it on
  # agreement, nil on contradiction. Functional: the
  # input alist is never mutated.
  (let [bound (lookup var-name env)]
    (cond
      (nil? bound) (tuple ;[[var-name candidate] ;env])
      (= bound candidate) env
      nil)))
