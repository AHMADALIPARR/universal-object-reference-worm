# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: evalo is the relational semantics of the expression language: every value it returns is a value the expression evaluates to in the given environment, and unify never mutates its input substitution.

# kernels/symbolic/minikanren.janet — K59: miniKanren
# relational evaluator evalo + unify.
#
# Native Janet synthesis of the originals:
#   backend/relational-engine/relational-refinement-engine.mjs
#     (411 lines: walk / unify / conde / fresh / reify /
#     lookupo / evalo / LH_REFINEMENTS / MUTATION_PASSES /
#     synthesizeAndVerify / synthesize / findQuines /
#     sealResult)
#   backend/relational-engine/evalo.mjs (271 lines:
#     the second copy of walk / unify / conde / fresh)
#   backend/relational-engine/Refinement.hs (124 lines:
#     the LiquidHaskell spec)
# See audit/kernels.md K59.
#
# The two .mjs files each carry their own near-identical
# copy of walk/unify/conde/fresh (evalo.mjs has no
# evalo/lookupo/reify; RRE has no processTag). They are
# consolidated here into ONE miniKanren core (audit K59
# point 13).
#
# Model: logic variables are strings "_.N". Terms are
# Janet values — numbers (doubles, as in JS), strings,
# booleans, tuples/arrays (lists), structs/tables
# (objects). Substitutions are immutable structs mapping
# "_.N" -> term; unify returns a fresh struct (copy on
# write) or nil (FAIL). evalo returns an ARRAY of
# substitutions (eager; see D1). Depth is capped at
# max-refinement-depth 10 (ENGINE_CONFIG).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Eager, not lazy. JS evalo is a generator (yield*).
#      The Janet evalo collects results into an array
#      and returns it. The result SET is identical for
#      terminating searches (the depth cap bounds every
#      search); only laziness is lost.
#  D2. NO occurs check — as written. The task brief says
#      "unification with occurs-check", but BOTH .mjs
#      sources bind a logic variable to ANY term without
#      checking whether the variable occurs in it
#      (audit K59 point 2: "logic var (string starting
#      \"_.\") binds (no occurs check)"), and the Haskell
#      spec has no occurs check either. Adding one would
#      change the semantics, so it is NOT added; the test
#      proves unify("_.1", ["_.1"]) binds cyclically,
#      exactly as the JS does.
#  D3. Object unification is asymmetric, as in JS: only
#      the keys of u are unified (extra keys in v are
#      ignored), and a missing key in v is FAIL.
#  D4. The fresh counter is module state with an explicit
#      reset (reset-fresh!). RRE resets _varN = 0 in
#      synthesize / findQuines; evalo.mjs's fresh._n is
#      never reset. Tests reset before deterministic
#      checks; the counter itself is monotonic, as in JS.
#  D5. Janet has no `undefined`. The Haskell/JS ValidAST
#      check "no undefined nodes" therefore has no Janet
#      counterpart: nil is a legitimate value here (the
#      JS INVARIANT_FIX pass itself replaces holes with
#      null). ValidAST checks only containsNoHoles.
#  D6. The Haskell spec DISAGREES with the JS
#      implementation (audit K59 point 12): the Haskell
#      App case evaluates BOTH f and x against the SAME
#      expected val, while the JS evalo applies the
#      closure properly (evalo e1 -> closure, evalo e2
#      -> arg, evalo body in the extended env). The JS
#      version is authoritative for this port; the
#      disagreement is recorded here, not resolved.
#  D7. Seals use the repo's own worm_sha256 module over
#      the K21 canonical encoding (JS uses
#      JSON.stringify). The seal property (a deterministic
#      digest of the verified payload) is the same; the
#      byte format differs and is recorded.
#  D9. synthesize-and-verify with NO spec succeeds
#      vacuously on any hole-free AST: success requires
#      only typeCheckStatus PASSED and a valid final AST;
#      evalo yielding zero results sets smt-status UNSAT
#      but does NOT fail the run. This is the JS logic
#      as written (not a Janet divergence) — the test
#      asserts it explicitly rather than hiding it.

(import ../../worm/worm_sha256 :as crypto)
(import ../memory/world-serializer :as ser)

(def max-refinement-depth 10)
(def max-mutation-depth 5)

(var fresh-n 0)

(defn reset-fresh! []
  (set fresh-n 0))

(defn fresh-var []
  (++ fresh-n)
  (string "_." fresh-n))

(defn logic-var? [v]
  (and (string? v) (string/has-prefix? "_." v)))

(defn walk [u s]
  # Follow "_.N" chains while the variable is bound.
  # (has-key? distinguishes a binding to nil from an
  # unbound variable, as JS `u in s` does.)
  (var cur u)
  (while (and (logic-var? cur) (has-key? s cur))
    (set cur (get s cur)))
  cur)

(defn unify [u v s]
  # Returns a new substitution struct, or nil (FAIL).
  # Copy-on-write: the input substitution is never
  # mutated (JS spread {...s}).
  (let [u (walk u s)
        v (walk v s)]
    (cond
      (= u v) s
      (logic-var? u) (struct ;(kvs s) u v)
      (logic-var? v) (struct ;(kvs s) v u)
      (and (or (tuple? u) (array? u))
           (or (tuple? v) (array? v))
           (= (length u) (length v)))
      (do
        (var cur s)
        (var i 0)
        (while (and cur (< i (length u)))
          (set cur (unify (get u i) (get v i) cur))
          (++ i))
        cur)
      (and (or (struct? u) (table? u))
           (or (struct? v) (table? v)))
      (do
        (var cur s)
        (each k (keys u)
          (when cur
            (if (not (has-key? v k))
              (set cur nil)
              (set cur (unify (get u k) (get v k) cur)))))
        cur)
      (= u v) s
      nil)))

(defn conde [& clauses]
  # Concatenate the result arrays of the clauses.
  (let [out @[]]
    (each c clauses
      (array/concat out c))
    out))

(defn fresh [f]
  (f (fresh-var)))

(defn lookupo [sym env val s]
  # env is an array of 2-element [k v] entries. A
  # non-array/empty env, or a non-array first entry, is
  # FAIL (not a skip), as in JS.
  (if (or (not (or (tuple? env) (array? env)))
          (empty? env))
    nil
    (let [first (get env 0)]
      (if (not (or (tuple? first) (array? first)))
        nil
        (let [[k v] first
              s2 (unify sym k s)]
          (if s2
            (unify val v s2)
            (lookupo sym (tuple ;(drop 1 env)) val s)))))))

(defn reify [v s]
  (let [v (walk v s)]
    (cond
      (logic-var? v) v
      (or (tuple? v) (array? v))
      (tuple ;(map (fn [x] (reify x s)) v))
      (or (struct? v) (table? v))
      (let [out @{}]
        (each [k val] (pairs v)
          (put out k (reify val s)))
        (table/to-struct out))
      v)))

(var evalo-fn nil)

(set evalo-fn
  (fn [expr env val &opt s depth]
    (default s {})
    (default depth 0)
    (if (> depth max-refinement-depth)
      @[]
      (let [e (walk expr s)
            v (walk val s)
            out @[]]
        (cond
          # Clause 1: symbol lookup.
          (and (string? e) (not (logic-var? e)))
          (let [s2 (lookupo e env v s)]
            (when s2 (array/push out s2)))

          # Clause 2: number/boolean literal.
          (or (number? e) (boolean? e))
          (let [s2 (unify e v s)]
            (when s2 (array/push out s2)))

          # Clauses 3 + 4 (D8: clause 3 always runs).
          :else
          (do
            # Clause 3: lambda -> closure.
            (let [x (fresh-var)
                  body (fresh-var)
                  s2 (unify e ["lambda" [x] body] s)]
              (when s2
                (let [s3 (unify v ["closure" x body env] s2)]
                  (when s3 (array/push out s3)))))
            # Clause 4: application, 2-element arrays only.
            (when (and (or (tuple? e) (array? e)) (= (length e) 2))
              (let [[e1 e2] e
                    x (fresh-var)
                    body (fresh-var)
                    env-prime (fresh-var)
                    arg (fresh-var)]
                (each s2 (evalo-fn e1 env ["closure" x body env-prime]
                                   s (+ depth 1))
                  (each s3 (evalo-fn e2 env arg s2 (+ depth 1))
                    (let [ext-env (walk env-prime s3)]
                      (when (or (tuple? ext-env) (array? ext-env))
                        (let [ext [[(walk x s3) (walk arg s3)]
                                   ;ext-env]]
                          (each s4 (evalo-fn body ext v s3 (+ depth 1))
                            (array/push out s4)))))))))))
        out))))

(defn evalo [expr env val &opt s depth]
  (evalo-fn expr env val s depth))

# --- LiquidHaskell refinements (JS predicates) ---
(defn- has-hole? [node]
  (cond
    (logic-var? node) true
    (or (tuple? node) (array? node))
    (some (fn [x] (has-hole? x)) node)
    (or (struct? node) (table? node))
    (some (fn [x] (has-hole? x)) (values node))
    false))

(defn- count-holes [n]
  (cond
    (logic-var? n) 1
    (or (tuple? n) (array? n))
    (reduce (fn [a x] (+ a (count-holes x))) 0 n)
    (or (struct? n) (table? n))
    (reduce (fn [a x] (+ a (count-holes x))) 0 (values n))
    0))

(defn non-empty-expr [e]
  # {e: SExpr | len e > 0}; D5: no undefined in Janet.
  (cond
    (nil? e) {:ok false :err "NonEmptyExpr: null input"}
    :else
    (let [len (if (or (tuple? e) (array? e))
                (length e)
                (length (string e)))]
      (if (= len 0)
        {:ok false :err "NonEmptyExpr: len e > 0 violated"}
        {:ok true}))))

(defn valid-ast [a]
  # {a: AST | isWellFormed a && containsNoHoles a}.
  # isWellFormed is trivially true here (D5: no
  # undefined values exist in Janet).
  (cond
    (nil? a) {:ok false :err "ValidAST: null AST"}
    (has-hole? a)
    {:ok false
     :err "ValidAST: containsNoHoles violated — unresolved logic var"}
    {:ok true}))

(defn quine-proof [p]
  # {p: AST | eval p == p} — evalo(p, [], p) yields >= 1.
  (if (empty? (evalo p [] p))
    {:ok false :err "QuineProof: eval p == p not satisfied"}
    {:ok true}))

(defn synthesis-check [s spec]
  # {s: AST | satisfiesInvariants s && verifiesSMT s}.
  (let [valid (valid-ast s)]
    (if (not (valid :ok))
      valid
      (if spec
        (let [sub (unify s spec {})]
          (if (nil? sub)
            {:ok false
             :err "Synthesis: verifiesSMT — unification with spec failed"}
            {:ok true}))
        {:ok true}))))

# --- Mutation passes ---
(defn mutation-refactor [ast s]
  (reify ast s))

(defn mutation-invariant-fix [ast _s]
  (let [fix (fn fix [node]
              (cond
                (logic-var? node) nil
                (or (tuple? node) (array? node))
                (let [fixed (tuple ;(map fix node))]
                  (if (empty? fixed) [nil] fixed))
                (or (struct? node) (table? node))
                (let [out @{}]
                  (each [k v] (pairs node)
                    (put out k (fix v)))
                  (table/to-struct out))
                node))]
    (fix ast)))

(defn mutation-structural-prune [ast _s]
  (let [prune (fn prune [node]
                (cond
                  (or (nil? node)) nil
                  (or (tuple? node) (array? node))
                  (let [pruned (tuple ;(filter (fn [x] (not (nil? x)))
                                               (map prune node)))]
                    (if (empty? pruned) nil pruned))
                  (or (struct? node) (table? node))
                  (let [out @{}]
                    (each [k v] (pairs node)
                      (let [pv (prune v)]
                        (when (not (nil? pv))
                          (put out k pv))))
                    (if (empty? out) nil (table/to-struct out)))
                  node))]
    (prune ast)))

(def mutation-passes
  [:refactor :invariant-fix :structural-prune])

(defn- apply-mutation [pass-name ast s]
  (cond
    (= pass-name :refactor) (mutation-refactor ast s)
    (= pass-name :invariant-fix) (mutation-invariant-fix ast s)
    (= pass-name :structural-prune) (mutation-structural-prune ast s)
    ast))

(defn- sha16 [v]
  (string/slice (crypto/sha256 (ser/canonical v)) 0 16))

(defn synthesize-and-verify [input &opt spec]
  # INSPECT -> GENERATE -> VERIFY -> MUTATE -> EMIT.
  # The loop runs i = 0..max-mutation-depth inclusive
  # (6 iterations), as in JS (`i <= max_mutation_depth`).
  (let [invariants ["NonEmptyExpr" "ValidAST" "Synthesis"]
        mutation-log @[]
        input-check (non-empty-expr input)]
    (if (not (input-check :ok))
      {:verification-trace
       {:iterations-required 0
        :liquid-invariants-checked invariants
        :smt-proof-status "UNSAT"}
       :mutation-log [{:pass 0
                       :failed-refinement (input-check :err)
                       :applied-ast-rewrite "INPUT_REJECTED"}]
       :verified-payload nil
       :status "ERROR"
       :transformation-summary
       (string "Input rejected: " (input-check :err))}
      (do
        (var current-ast input)
        (var type-check-status "PENDING")
        (var smt-status "UNSAT")
        (var current-iteration 0)
        (var holes 0)
        (var i 0)
        (while (<= i max-mutation-depth)
          (set current-iteration i)
          (let [eval-results (evalo current-ast [] (or spec current-ast))
                best-sub (or (get eval-results 0) {})
                candidate (reify current-ast best-sub)
                ast-check (valid-ast candidate)
                synth-check (synthesis-check candidate spec)]
            (if (and (ast-check :ok) (synth-check :ok))
              (do
                (set type-check-status "PASSED")
                (set smt-status
                     (if (empty? eval-results) "UNSAT" "SAT"))
                (set holes 0)
                (set current-ast candidate)
                (set i (+ max-mutation-depth 1)))
              (do
                (let [failed-ref (if (not (ast-check :ok))
                                   (ast-check :err)
                                   (synth-check :err))
                      pass-name (get mutation-passes (% i 3))
                      mutated (apply-mutation pass-name candidate best-sub)]
                  (array/push mutation-log
                              {:pass i
                               :failed-refinement failed-ref
                               :applied-ast-rewrite (string pass-name)
                               :before-hash (sha16 candidate)
                               :after-hash (sha16 mutated)})
                  (set current-ast mutated)
                  (set holes (count-holes current-ast))
                  (++ i))))))
        (let [final-check (valid-ast current-ast)
              success (and (= type-check-status "PASSED")
                           (final-check :ok))]
          {:verification-trace
           {:iterations-required current-iteration
            :liquid-invariants-checked invariants
            :smt-proof-status smt-status}
           :mutation-log (tuple ;mutation-log)
           :verified-payload current-ast
           :status (if success "SUCCESS" "ERROR")
           :transformation-summary
           (if success
             (string "Verified in " current-iteration
                     " iteration(s). SMT: " smt-status ".")
             (string "Max depth reached. " (length mutation-log)
                     " mutation(s) applied. Holes: " holes "."))
           :engine-state {:current-iteration current-iteration
                          :holes-unfilled holes
                          :proof-status (if success "SATISFIED" "UNSATISFIED")
                          :type-check-status type-check-status}})))))

(defn synthesize [expected-val &opt env]
  # Backward synthesis: evalo(_.expr, env, expected).
  # Returns an array of {:expr :substitution}.
  (default env [])
  (reset-fresh!)
  (let [expr-var (string "_.expr_" (do (++ fresh-n) fresh-n))
        out @[]]
    (each s (evalo expr-var env expected-val)
      (let [expr (reify expr-var s)]
        (when (not (and (string? expr) (logic-var? expr)))
          (array/push out {:expr expr :substitution s}))))
    out))

(defn find-quines [&opt seed]
  # evalo(e, [], e) -> e is a quine.
  (reset-fresh!)
  (let [e (or seed (string "_.quine_" (do (++ fresh-n) fresh-n)))
        out @[]]
    (each s (evalo e [] e)
      (let [result (reify e s)]
        (when ((valid-ast result) :ok)
          (array/push out {:quine result
                           :proof "eval quine == quine"}))))
    out))

(defn seal-result [result]
  (let [seal (crypto/sha256 (ser/canonical (result :verified-payload)))]
    (struct ;(kvs result)
            :worm-seal (string/slice seal 0 16)
            :full-seal seal)))
