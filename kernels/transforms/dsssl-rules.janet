# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: eval-rule preserves the context: process-children returns exactly the children after the leading :key value pairs, and a refinement node becomes VERIFIED-AST-NODE iff its :status is CANDIDATE_2, else MUTATE-BACKTRACK-NODE.

# kernels/transforms/dsssl-rules.janet — K106:
# DSSSL rule evaluator (S-expr rule language).
#
# Native Janet synthesis of the originals:
#   dsssl-synthesis/dsssl-synthesis.mjs
#     DSSSLEvaluator (evaluateRule / processElement /
#     processChildren / makeElement / getAttribute)
#     + the Phase 2 inline mapping in
#     synthesizeWithDSSL (processedNodes)
#   dsssl-synthesis/dsssl-synthesis-fixed.mjs
#     the Phase 2 inline mapping (processedNodes)
# See audit/kernels.md K106.
#
# Model: rules and contexts are S-exprs — Janet tuples
# / arrays of the shape (TAG :attr val ... children),
# as produced by K103's grove->sexpr. The env is an
# explicit table passed as an argument (functional —
# there is no mutable this.environment to leak).
#
# Operators: element, process-children, make,
# attribute-string, string=?, if, let*. Unknown
# operators return the rule unchanged.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. process-children returns CHILDREN ONLY: the
#      leading ":key value" pairs are stripped (audit
#      K106 point 13). The JS version returns
#      context.slice(1), leaking the attribute pairs
#      into the result.
#  D2. let* binds SEQUENTIALLY (true let*): each
#      binding value is evaluated in the env extended
#      by the earlier bindings. The JS version
#      evaluates every binding value against the OLD
#      env (it swaps this.environment only after the
#      loop) — a let-vs-let* bug. It is UNOBSERVABLE
#      through eval-rule either way: NO operator reads
#      the env (there is no variable-reference form),
#      so the env is vestigial in both versions. True
#      let* is kept as the documented intent.
#  D3. let* cannot leak the env on a throw: the env is
#      a function argument, not mutable state, so
#      there is no save/restore to get wrong (the JS
#      version restores this.environment after the body
#      but not on exception — audit K106 point 3).
#  D4. Condition truthiness is JANET truthiness (only
#      nil/false are false). JS treats 0 and "" as
#      falsy too; a rule that tests the number 0 or the
#      empty string as a condition evaluates the other
#      branch here.
#  D5. string=? compares its operands RAW (unevaluated),
#      as in the JS version (it destructures the
#      operands without evaluating them).
#  D6. process-children on a non-array context ERRORS
#      ("process-children: context is not an S-expr").
#      The JS version returns silent garbage there
#      (context[0] on a string is a char, slice(1) on
#      a string is a string — audit K106 point 9).
#  D7. The Phase 2 node mapping follows the FIXED
#      variant: status CANDIDATE_2 ->
#      [VERIFIED-AST-NODE :status <status>], anything
#      else -> [MUTATE-BACKTRACK-NODE :status <status>],
#      compared with ===. The synthesis variant adds
#      ":verification PASSED/REJECTED" pairs and uses
#      .includes — that shape is NOT kept.
#  D8. `solutions` is DELETED: declared in the JS class
#      but never used (audit K106 point 4).
#  D9. make returns its operands UNEVALUATED, as in the
#      JS version (makeElement returns [elementType,
#      ...attrs] as-is).
# D10. This is a SPEC-LEVEL kernel (audit K106 point 13):
#      the shipped code never calls evaluateRule with a
#      real rule — Phase 2 builds nodes by hand. The
#      evaluator is ported as written, and the Phase 2
#      mapping (the part actually exercised) is ported
#      as process-refinement-node / process-refinement-
#      tree and tested against the shipped SGML input.

(defn get-attribute [attr-name context]
  # Scan the context's leading ":key value" pairs; nil
  # when the attribute is absent (JS getAttribute
  # returns null). The scan stops at the first element
  # that is not a ":key" string (attributes are a
  # leading run in the S-expr layout).
  (let [rest (drop 1 context)
        n (length rest)]
    (var found nil)
    (var i 0)
    (while (and (nil? found) (< i n)
                (string? (get rest i))
                (string/has-prefix? ":" (get rest i)))
      (if (= (get rest i) (string ":" attr-name))
        (set found (if (< (+ i 1) n) (get rest (+ i 1)) nil)))
      (set i (+ i 2)))
    found))

(defn process-children [context]
  # Children only (D1): strip the leading ":key value"
  # pairs, return the rest as a tuple.
  (if (not (or (tuple? context) (array? context)))
    (error "process-children: context is not an S-expr"))
  (let [rest (drop 1 context)
        n (length rest)]
    (var i 0)
    (while (and (< (+ i 1) n)
                (string? (get rest i))
                (string/has-prefix? ":" (get rest i)))
      (set i (+ i 2)))
    (tuple ;(drop i rest))))

(defn eval-rule [rule context &opt env]
  # Evaluate a DSSSL rule S-expr against a context
  # S-expr. env is a table (default empty); rules are
  # strings/scalars (returned as-is), arrays/tuples
  # (dispatched on the operator), or anything else
  # (returned as-is).
  (default env @{})
  (cond
    (string? rule) rule
    (not (or (tuple? rule) (array? rule))) rule
    (do
      (let [operator (get rule 0)
            operands (drop 1 rule)]
        (cond
          (= operator "element")
          (let [[pattern body] operands]
            (eval-rule body context env))
          (= operator "process-children")
          (process-children context)
          (= operator "make")
          (let [[element-type & attrs] operands]
            (tuple ;[element-type ;attrs]))
          (= operator "attribute-string")
          (get-attribute (get operands 0) context)
          (= operator "string=?")
          (= (get operands 0) (get operands 1))
          (= operator "if")
          (let [[condition then-branch else-branch] operands]
            (if (eval-rule condition context env)
              (eval-rule then-branch context env)
              (eval-rule else-branch context env)))
          (= operator "let*")
          (let [[bindings & body] operands
                new-env (table ;(kvs env))]
            (each [name value] bindings
              (put new-env name (eval-rule value context new-env)))
            (let [results (map (fn [b] (eval-rule b context new-env)) body)]
              (if (= (length results) 1)
                (get results 0)
                (tuple ;results))))
          # Unknown operator: return the rule unchanged.
          (tuple ;rule))))))

(defn process-refinement-node [node]
  # The Phase 2 inline mapping (D7): a REFINEMENT-TREE
  # child node becomes VERIFIED-AST-NODE when its
  # :status is CANDIDATE_2, else MUTATE-BACKTRACK-NODE.
  # Non-array nodes pass through unchanged.
  (if (not (or (tuple? node) (array? node)))
    node
    (let [status (get-attribute "status" node)]
      (if (= status "CANDIDATE_2")
        ["VERIFIED-AST-NODE" ":status" status]
        ["MUTATE-BACKTRACK-NODE" ":status" status]))))

(defn process-refinement-tree [sexpr]
  # Find the REFINEMENT-TREE child of a grove S-expr and
  # map its children through process-refinement-node
  # (mirrors Phase 2 in both .mjs variants).
  (var tree nil)
  (each e (drop 1 sexpr)
    (when (and (nil? tree)
               (or (tuple? e) (array? e))
               (= (get e 0) "REFINEMENT-TREE"))
      (set tree e)))
  (if (nil? tree)
    []
    (map process-refinement-node (drop 1 tree))))
