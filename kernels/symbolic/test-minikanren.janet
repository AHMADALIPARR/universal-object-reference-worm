# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-minikanren.janet — reference
# equivalence tests for K59 (miniKanren evalo + unify).
#
# References:
#  R1 — backend/relational-engine/relational-refinement-
#       engine.mjs: walk / unify / lookupo / evalo (4
#       clauses) / reify / LH_REFINEMENTS / mutation
#       passes / synthesizeAndVerify / synthesize /
#       findQuines / sealResult; evalo.mjs's second copy
#       of the same core.
#  R2 — backend/relational-engine/Refinement.hs: the
#       LiquidHaskell spec (NonEmptyExpr / ValidAST /
#       QuineProof / Synthesis; the App-case disagreement
#       is D6).
#  R3 — the source's own examples: QuineProof (evalo(p,
#       [], p)), backward synthesis, ValidAST hole
#       detection.
#
# Run: janet test-minikanren.janet (from kernels/symbolic/).

(import ./minikanren :as mk)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn reified [expr env val]
  # evalo results, reified against the value.
  (tuple ;(map (fn [s] (mk/reify val s))
               (mk/evalo expr env val))))

(defn main [& args]
  # --- walk (R1) ---
  (check "walk-unbound" (mk/walk "_.1" {}) "_.1")
  (check "walk-chain"
         (mk/walk "_.1" {"_.1" "_.2" "_.2" 42}) 42)
  (check "walk-ground" (mk/walk 7 {"_.1" 8}) 7)
  # --- unify (R1) ---
  (check "unify-identical" (mk/unify 42 42 {}) {})
  (check "unify-identical-list" (mk/unify [1 2] [1 2] {}) {})
  (check "unify-fail" (mk/unify 42 43 {}) nil)
  (check "unify-var-left" (mk/unify "_.1" 42 {}) {"_.1" 42})
  (check "unify-var-right" (mk/unify 42 "_.1" {}) {"_.1" 42})
  (check "unify-var-var" (mk/unify "_.1" "_.2" {}) {"_.1" "_.2"})
  (check "unify-list"
         (mk/unify ["_.1" 2] [1 2] {}) {"_.1" 1})
  (check "unify-list-length-fail" (mk/unify [1] [1 2] {}) nil)
  (check "unify-list-nested"
         (mk/unify [["_.1" "_.2"]] [[1 2]] {})
         {"_.1" 1 "_.2" 2})
  # D3: objects unify over the keys of u only — extra
  # keys in v are ignored; a missing key is FAIL. The
  # result is a SUBSTITUTION: no variables bound here.
  (check "unify-object-subset"
         (mk/unify {:a 1} {:a 1 :b 2} {}) {})
  (check "unify-object-missing-key"
         (mk/unify {:a 1 :b 2} {:a 1} {}) nil)
  (check "unify-object-var"
         (mk/unify {:a "_.1"} {:a 9} {}) {"_.1" 9})
  # D2: NO occurs check — a variable binds to a term
  # containing itself, exactly as the JS does.
  (check "unify-no-occurs-check"
         (mk/unify "_.1" ["_.1"] {}) {"_.1" ["_.1"]})
  # Unify never mutates its input substitution.
  (let [s {"_.1" 1}]
    (check "unify-copy-on-write"
           (mk/unify "_.2" 2 s) {"_.1" 1 "_.2" 2})
    (check "unify-input-unchanged" s {"_.1" 1}))
  # --- lookupo (R1) ---
  (check "lookupo-found"
         (mk/lookupo "x" [["x" 42]] "_.v" {}) {"_.v" 42})
  (check "lookupo-second"
         (mk/lookupo "y" [["x" 1] ["y" 2]] "_.v" {}) {"_.v" 2})
  (check "lookupo-missing" (mk/lookupo "z" [["x" 1]] 1 {}) nil)
  (check "lookupo-empty-env" (mk/lookupo "x" [] 1 {}) nil)
  (check "lookupo-non-array-first"
         (mk/lookupo "x" ["not-a-pair"] 1 {}) nil)
  (check "lookupo-unify-val"
         (mk/lookupo "x" [["x" ["a" "b"]]] ["a" "b"] {}) {})
  # --- reify (R1) ---
  (check "reify-list"
         (mk/reify ["_.1" 2] {"_.1" 1}) [1 2])
  (check "reify-unbound-var" (mk/reify "_.9" {}) "_.9")
  (check "reify-object"
         (mk/reify {:a "_.1"} {"_.1" 5}) {:a 5})
  # --- evalo clause 2: literals (R1) ---
  (mk/reset-fresh!)
  (check "evalo-literal-42" (reified 42 [] 42) [42])
  (check "evalo-literal-fail" (reified 42 [] 43) [])
  (check "evalo-literal-bool" (reified true [] true) [true])
  (check "evalo-literal-var-val"
         (tuple ;(map (fn [s] (mk/reify "_.v" s))
                      (mk/evalo 42 [] "_.v")))
         [42])
  # --- evalo clause 1: symbols (R1) ---
  (check "evalo-symbol"
         (reified "x" [["x" 42]] 42) [42])
  (check "evalo-symbol-missing" (reified "x" [] 42) [])
  (check "evalo-symbol-var-val"
         (tuple ;(map (fn [s] (mk/reify "_.v" s))
                      (mk/evalo "x" [["x" 7]] "_.v")))
         [7])
  # --- evalo clause 3: lambda -> closure (R1) ---
  (mk/reset-fresh!)
  (let [results (mk/evalo ["lambda" ["x"] "x"] [] ["closure" "x" "x" []])]
    (check "evalo-lambda-closure" (length results) 1)
    (check "evalo-lambda-reified"
           (mk/reify ["lambda" ["x"] "x"] (get results 0))
           ["lambda" ["x"] "x"]))
  (check "evalo-lambda-mismatch"
         (tuple ;(mk/evalo ["lambda" ["x"] "x"] [] 42)) [])
  # --- evalo clause 4: application (R1) ---
  (mk/reset-fresh!)
  (check "evalo-app-identity"
         (reified [["lambda" ["x"] "x"] 42] [] 42) [42])
  (mk/reset-fresh!)
  (check "evalo-app-const"
         (reified [["lambda" ["x"] ["lambda" ["y"] "x"]] 1] []
                  ["closure" "y" "x" [[ "x" 1]]])
         [["closure" "y" "x" [["x" 1]]]])
  (mk/reset-fresh!)
  # The closure captures its defining env: ((lambda (x)
  # (lambda (y) x)) 5) applied to 9 is 5.
  (check "evalo-app-nested"
         (reified [[["lambda" ["x"] ["lambda" ["y"] "x"]] 5] 9] [] 5)
         [5])
  (mk/reset-fresh!)
  (check "evalo-app-not-a-closure"
         (reified [[42 1] []] [] 1) [])
  # --- backward mode (R1/R3) ---
  # evalo with an unbound expr: clause 3 binds it to a
  # lambda form, but unifying the ground value 42 with a
  # closure fails, and clause 4 needs a 2-array expr —
  # so synthesis of a ground value yields nothing. This
  # is the JS behavior, asserted, not hidden.
  (mk/reset-fresh!)
  (check "evalo-backward-ground-empty"
         (tuple ;(mk/evalo "_.expr" [] 42)) [])
  (check "synthesize-ground-empty"
         (tuple ;(mk/synthesize 42)) [])
  # --- quines (R1/R3) ---
  (mk/reset-fresh!)
  (check "quine-proof-42" (mk/quine-proof 42) {:ok true})
  (mk/reset-fresh!)
  (check "quine-proof-lambda-fails"
         (mk/quine-proof ["lambda" ["x"] "x"])
         {:ok false
          :err "QuineProof: eval p == p not satisfied"})
  (mk/reset-fresh!)
  (check "find-quines-42"
         (tuple ;(mk/find-quines 42))
         [{:quine 42 :proof "eval quine == quine"}])
  # --- refinements (R1/R2) ---
  (check "nonempty-ok" (mk/non-empty-expr [1]) {:ok true})
  (check "nonempty-empty"
         (mk/non-empty-expr []) {:ok false :err "NonEmptyExpr: len e > 0 violated"})
  (check "nonempty-nil"
         (mk/non-empty-expr nil) {:ok false :err "NonEmptyExpr: null input"})
  (check "valid-ast-ok" (mk/valid-ast [1 2]) {:ok true})
  (check "valid-ast-hole"
         (mk/valid-ast ["_.1" 2])
         {:ok false
          :err "ValidAST: containsNoHoles violated — unresolved logic var"})
  (check "valid-ast-nil"
         (mk/valid-ast nil) {:ok false :err "ValidAST: null AST"})
  (check "synthesis-ok" (mk/synthesis-check [1 2] nil) {:ok true})
  (check "synthesis-spec-match"
         (mk/synthesis-check [1 2] [1 2]) {:ok true})
  (check "synthesis-spec-fail"
         (mk/synthesis-check [1 2] [1 3])
         {:ok false
          :err "Synthesis: verifiesSMT — unification with spec failed"})
  # --- mutation passes (R1) ---
  (check "mutate-refactor"
         (mk/mutation-refactor ["_.1" 2] {"_.1" 1}) [1 2])
  (check "mutate-invariant-fix"
         (mk/mutation-invariant-fix ["_.1" []] {}) [nil [nil]])
  (check "mutate-prune"
         (mk/mutation-structural-prune [1 nil [nil 2]] {}) [1 [2]])
  (check "mutate-prune-all-nil"
         (mk/mutation-structural-prune [nil] {}) nil)
  # --- synthesize-and-verify (R1/R3) ---
  (mk/reset-fresh!)
  (let [r (mk/synthesize-and-verify 42)]
    (check "synth-verify-42-status" (r :status) "SUCCESS")
    (check "synth-verify-42-payload" (r :verified-payload) 42)
    (check "synth-verify-42-iterations"
           ((r :verification-trace) :iterations-required) 0)
    (check "synth-verify-42-smt"
           ((r :verification-trace) :smt-proof-status) "SAT")
    (check "synth-verify-42-log" (r :mutation-log) []))
  (let [r (mk/synthesize-and-verify [])]
    (check "synth-verify-empty-status" (r :status) "ERROR")
    (check "synth-verify-empty-payload" (r :verified-payload) nil))
  (mk/reset-fresh!)
  (let [r (mk/synthesize-and-verify ["lambda" ["x"] "x"])]
    # D9: SUCCESS is vacuous here — the lambda is
    # hole-free and there is no spec, so the refinement
    # gate passes even though evalo proves nothing
    # (smt UNSAT, 0 mutations, 0 iterations).
    (check "synth-verify-lambda-status" (r :status) "SUCCESS")
    (check "synth-verify-lambda-smt"
           ((r :verification-trace) :smt-proof-status) "UNSAT")
    (check "synth-verify-lambda-mutations"
           (length (r :mutation-log)) 0))
  # --- seal-result (R1) ---
  (mk/reset-fresh!)
  (let [r (mk/seal-result (mk/synthesize-and-verify 42))]
    (check "seal-result-worm-16"
           (= (length (r :worm-seal)) 16) true)
    (check "seal-result-full-64"
           (= (length (r :full-seal)) 64) true)
    (check "seal-result-prefix"
           (string/slice (r :full-seal) 0 16) (r :worm-seal)))
  # --- fresh counter (D4) ---
  (mk/reset-fresh!)
  (check "fresh-var-1" (mk/fresh-var) "_.1")
  (check "fresh-var-2" (mk/fresh-var) "_.2")
  (mk/reset-fresh!)
  (check "fresh-reset" (mk/fresh-var) "_.1")
  # --- conde ---
  (check "conde" (tuple ;(mk/conde [1 2] [] [3])) [1 2 3])

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
