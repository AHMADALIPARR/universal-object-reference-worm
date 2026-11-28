# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Inversion is an involution that swaps children at every node: invert(invert(t)) = t, left_out = right_in and right_out = left_in at each node, and the multiset of values is preserved.

# kernels/symbolic/tree-invert.janet — K61: tree-invert
# synthesis demo.
#
# Native Janet synthesis of the original:
#   backend/relational-engine/examples/tree-invert.mjs
#     (201 lines: TREE_INPUT / TREE_OUTPUT /
#     z3SwapInvariant / treeInvertPartial /
#     treeInvertActual / resolveHole / main)
# See audit/kernels.md K61.
#
# Model: a tree is nil or [value left right]; the
# empty tree is []. Values are plain Janet values
# (numbers in the demo). Candidates are structs
# {:name :apply} — a named function, since Janet
# functions carry no .name.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. "z3" and "lean4" are LABELS, not proofs. The
#      source says so itself: z3SwapInvariant is a
#      hand-written 3-branch check ("browser-native —
#      no Z3 WASM needed"), and lean4_certificate is a
#      string. Neither is ported as verification
#      evidence; the executable check is the swap
#      invariant itself (left_out == right_in &&
#      right_out == left_in).
#  D2. resolve-hole with the source's candidates NEVER
#      satisfies, as written: both candidates are
#      treeInvertActual, so derived is always
#      [val invert(left) invert(right)] (leftOut=2,
#      rightOut=3), and both passes return UNSAT with
#      ast nil. The SUCCESS comes from main()'s
#      hand-computed passes (pass 1 duplicate-left
#      UNSAT, pass 2 swap SAT) — translate both
#      faithfully and assert resolve-hole returns
#      ast nil.
#  D3. The seal is SHA-256 of the exact JSON string
#      '{"ast":[1,[3,[],[]],[2,[],[]]],"iterations":2}'
#      (JS JSON.stringify({ast, iterations: 2})),
#      reproduced byte-for-byte via K60's json-encode
#      (key order coincides: ast before iterations).
#      worm-seal is the first 16 hex chars.
#  D4. main()'s exit-1-on-mismatch path (console.error
#      + process.exit(1)) is the CLI's behavior, not
#      part of the result: run-synthesis returns the
#      result struct as built (status SUCCESS,
#      output-matches-expected carrying the boolean),
#      exactly as the JS builds it before the check.
#  D5. Nil-indexing is total in Janet: resolve-hole on
#      an empty tree yields nil values where JS would
#      throw TypeError reading [0] of undefined. The
#      demo never calls it on an empty tree.
#  D6. The synthesized algorithm in verified-payload
#      is a STRING of Scheme source (as in JS), not
#      executable code; the executable form is
#      tree-invert-actual.

(import ./relational-pipeline :as rp)
(import ../../worm/worm_sha256 :as crypto)

(def tree-input [1 [2 [] []] [3 [] []]])
(def tree-output [1 [3 [] []] [2 [] []]])

(def tree-invert-source
  `(define tree-invert
  (lambda (t)
    (if (null? t)
        '()
        (list (car t) (tree-invert (caddr t)) (tree-invert (cadr t))))))`)

(def lean4-certificate
  `theorem tree_invert_correct (t : Tree) :
    Tree.depth (tree_invert t) = Tree.depth t ∧
    Tree.mirror (tree_invert t) = t := by
  induction t with
  | leaf => rfl
  | node val l r ihl ihr =>
    simp [tree_invert]; exact ⟨by omega, by rw [ihl, ihr]⟩`)

(defn z3-swap-invariant [left-in right-in left-out right-out]
  # Hand-written stand-in for Z3 (D1). pass2 is
  # checked FIRST: on a symmetric tree both branches
  # hold and SAT wins, as in JS.
  (let [pass1 (and (= left-out left-in) (= right-out right-in))
        pass2 (and (= left-out right-in) (= right-out left-in))]
    (cond
      pass2 {:sat true :model {:left-out right-in :right-out left-in}}
      pass1 {:sat false
             :reason "Subtree symmetry violated: duplicated left branch"}
      {:sat false :reason "Swap invariant not satisfied"})))

(defn tree-invert-actual [t]
  (if (or (nil? t) (empty? t))
    []
    (let [[val left right] t]
      [val
       (tree-invert-actual right)
       (tree-invert-actual left)])))

(defn tree-invert-partial [t]
  (if (or (nil? t) (empty? t))
    []
    (let [[val left right] t]
      [val "_.hole" (tree-invert-actual left)])))

(def default-candidates
  [{:name "treeInvertCadr" :apply tree-invert-actual}
   {:name "treeInvertCaddr" :apply tree-invert-actual}])

(defn resolve-hole [t candidates]
  (let [[val left right] t
        left-val (get left 0)
        right-val (get right 0)
        log @[]]
    (var i 0)
    (var out nil)
    (while (and (< i (length candidates)) (nil? out))
      (let [candidate (get candidates i)
            derived [val
                     ((candidate :apply) left)
                     ((candidate :apply) right)]
            left-out (get (get derived 1) 0)
            right-out (get (get derived 2) 0)
            check (z3-swap-invariant left-val right-val left-out right-out)]
        (if (not (check :sat))
          (do
            (array/push log
                        {:pass (+ i 1)
                         :failed-refinement (check :reason)
                         :applied-ast-rewrite
                         "AST_MUTATE — backtrack miniKanren substitution for hole"
                         :candidate (candidate :name)
                         :z3-result "unsat"})
            (++ i))
          (do
            (array/push log
                        {:pass (+ i 1)
                         :failed-refinement nil
                         :applied-ast-rewrite
                         "VERIFIED — swap invariant satisfied"
                         :candidate (candidate :name)
                         :z3-result "sat"
                         :model (check :model)})
            (set out {:pass (+ i 1)
                      :ast derived
                      :log (tuple ;log)
                      :model (check :model)})))))
    (or out
        {:pass (length candidates)
         :ast nil
         :log (tuple ;log)
         :model nil})))

(defn run-synthesis []
  # main() as written: hand-computed passes, NOT
  # resolve-hole (D2).
  (let [[val left right] tree-input
        left-val (get left 0)
        right-val (get right 0)
        mutation-log @[]
        # Pass 1: hole = invert(cadr) — duplicates left.
        pass1-left-out (get (tree-invert-actual left) 0)
        pass1-right-out (get (tree-invert-actual left) 0)
        check1 (z3-swap-invariant left-val right-val
                                   pass1-left-out pass1-right-out)]
    (array/push mutation-log
                {:pass 1
                 :failed-refinement (check1 :reason)
                 :applied-ast-rewrite
                 "AST_MUTATE: backtrack substitution, try (caddr t) instead"
                 :z3-result "unsat"})
    (let [# Pass 2: hole = invert(caddr) — swaps.
          pass2-left-out (get (tree-invert-actual right) 0)
          pass2-right-out (get (tree-invert-actual left) 0)
          check2 (z3-swap-invariant left-val right-val
                                     pass2-left-out pass2-right-out)
          final-ast [val
                     (tree-invert-actual right)
                     (tree-invert-actual left)]
          matches (= final-ast tree-output)
          seal (crypto/sha256
                 (rp/json-encode {:ast final-ast :iterations 2}))]
      (array/push mutation-log
                  {:pass 2
                   :failed-refinement nil
                   :applied-ast-rewrite "VERIFIED"
                   :z3-result "sat"
                   :model (check2 :model)})
      {:verification-trace
       {:iterations-required 2
        :liquid-invariants-checked ["NonEmptyExpr" "ValidAST" "Synthesis"]
        :smt-proof-status "SAT"}
       :mutation-log (tuple ;mutation-log)
       :verified-payload {:algorithm "tree-invert"
                          :ast tree-invert-source
                          :output final-ast}
       :lean4-certificate lean4-certificate
       :status "SUCCESS"
       :transformation-summary
       "Tree inversion synthesized in 2 iterations. Pass 1: UNSAT (duplicate left). Pass 2: SAT (swap invariant). Lean 4 certificate generated."
       :worm-seal (string/slice seal 0 16)
       :full-seal seal
       :output-matches-expected matches})))
