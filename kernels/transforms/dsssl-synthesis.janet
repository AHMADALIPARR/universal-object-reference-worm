# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: synthesize-bindings returns the first candidate whose binding makes the root grove evaluate to the target (default 20), and unify-hole extends the environment only on agreement, returning nil on contradiction.

# kernels/transforms/dsssl-synthesis.janet — K105:
# DSSSL synthesis kernel (grove eval + candidate
# search + construction rules).
#
# Native Janet synthesis of the originals:
#   dsssl-synthesis/dsssl-kernel.mjs
#     evalGroveNode / synthesizeBindings / applyRule /
#     serializeGrove / runDSSL (+ parseGrove, lookup,
#     unifyHole — see K103/K104 for those)
#   dsssl-synthesis/sovereign-dsssl.dsl (the spec;
#     lookup / unify-hole / eval-grove-node /
#     synthesize-bindings / construction rules)
#   dsssl-synthesis/test-dsssl.mjs (the one shipped
#     test: ?x = 1, result 20, VERIFIED)
# See audit/kernels.md K105.
#
# Model: groves are K103 trees (tables {:gi :data
# :children :attrs}); envs are alists of [var value]
# pairs (as in the kernel/.dsl); UNBOUND is nil, never
# a sentinel string.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. UNBOUND is nil. The kernel returns the sentinel
#      string 'UNBOUND' (which could collide with a
#      legitimate value); the .dsl returns the symbol
#      UNBOUND. nil cannot collide with a numeric
#      result, and it is falsy, so the call sites read
#      the same.
#  D2. The .dsl divergence is FIXED (audit K105 point
#      13): the .dsl's synthesize-bindings evaluates
#      the GROVE node, which yields 0 (its else branch),
#      so it can never satisfy the invariant. This
#      kernel evaluates the root EXPR, as the .mjs
#      implementation does.
#  D3. synthesize-bindings takes the hole variable and
#      the target invariant as parameters instead of
#      the kernel's hardcoded '?x' and 20 (audit K105
#      point 13). Defaults are '?x', [1 2 3 4 5], 20.
#  D4. Unknown operators evaluate to 0, as in the
#      kernel (its EXPR branch falls through to
#      `return 0`). The .dsl has only + and * and also
#      returns 0 for anything else.
#  D5. Division by zero is UNBOUND (nil), as in the
#      kernel. The .dsl has no division at all.
#  D6. INT parsing: an empty INT node evaluates to 0,
#      as in the kernel (JS Number("") is 0 — audit
#      K105 point 5). Hex ("0x10") and exponent ("1e3")
#      forms parse as in JS; unparseable text is UNBOUND.
#  D7. The worm seal is the full 64-hex-char SHA-256
#      (via the repo's own worm_sha256 module), not
#      truncated to 16 chars as in the kernel (audit
#      K105 point 13). The seal input is the JSON of
#      {output, synthesis} in that key order.
#  D8. apply-rule's GROVE case re-runs the synthesis
#      internally, as the kernel's does (runDSSL also
#      synthesizes separately for the report — the
#      double synthesis is inherited, not added).
#  D9. Attribute order in serialize-grove is sorted by
#      name (Janet table iteration order is unspecified;
#      the kernel uses JS insertion order). Single-
#      attribute cases render identically either way.
# D10. Multi-hole groves: only the parameterised hole
#      variable is synthesized; other holes stay
#      UNRESOLVED-HOLE, as in the kernel (audit K105
#      point 3).

(import ../symbolic/sgml-grove :as grove)
(import ../../worm/worm_sha256 :as crypto)

(def target-invariant 20)
(def default-candidates [1 2 3 4 5])
(def default-hole-var "?x")

(defn- json-string [s]
  # Minimal JSON string escaping (" \ newline tab CR).
  (let [out @""]
    (buffer/push out "\"")
    (each ch (string/bytes s)
      (cond
        (= ch 34) (buffer/push out "\\\"")
        (= ch 92) (buffer/push out "\\\\")
        (= ch 10) (buffer/push out "\\n")
        (= ch 13) (buffer/push out "\\r")
        (= ch 9) (buffer/push out "\\t")
        (buffer/push-byte out ch)))
    (buffer/push out "\"")
    (string out)))

(defn- json-encode [v &opt order]
  # Compact JSON. Struct keys encode in `order` (an array
  # of keys) when given, else sorted by name. Keyword keys
  # lose the colon; string keys are used as-is.
  (cond
    (nil? v) "null"
    (string? v) (json-string v)
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (or (tuple? v) (array? v))
    (string "[" (string/join (map (fn [x] (json-encode x order)) v) ",") "]")
    (or (struct? v) (table? v))
    (let [ks (if order
               (filter (fn [k] (has-key? v k)) order)
               (sorted-by (fn [k] (string k)) (keys v)))]
      (string "{" (string/join
                    (map (fn [k] (string (json-string (string k)) ":"
                                         (json-encode (get v k) order)))
                         ks)
                    ",") "}"))
    (string v)))

(defn parse-js-number [s]
  # JS Number() semantics for INT node data (D6): empty
  # (or whitespace-only) text is 0; otherwise scan-number
  # (handles "1e3", "0x10", negatives); nil when
  # unparseable. NOTE: scan-number rejects leading
  # whitespace, so trim first.
  (let [t (string/trim s)]
    (if (= t "")
      0
      (scan-number t))))

(defn lookup-var [var-name env]
  # Alist lookup (K104's lookup, inlined here to keep
  # this module dependent only on K103 + worm_sha256):
  # env is an array of [var value] pairs; nil when unbound.
  (var found nil)
  (each [k v] env
    (when (and (nil? found) (= k var-name))
      (set found v)))
  found)

(defn eval-grove [node env]
  # Evaluate a grove node to a number, or nil (UNBOUND).
  (if (nil? node)
    nil
    (let [gi (node :gi)]
      (cond
        (= gi "INT")
        (parse-js-number (node :data))
        (= gi "HOLE")
        (let [var-name (or (grove/grove-attr node "VAR")
                           (grove/grove-attr node "var"))]
          (lookup-var var-name env))
        (= gi "EXPR")
        (let [op-node (grove/select-first node "OP")
              left-node (grove/select-first node "LEFT")
              right-node (grove/select-first node "RIGHT")]
          (if (or (nil? op-node) (nil? left-node) (nil? right-node))
            nil
            (let [op (string/trim (op-node :data))
                  l-node (if (empty? (left-node :children)) nil (get (left-node :children) 0))
                  r-node (if (empty? (right-node :children)) nil (get (right-node :children) 0))
                  l-val (eval-grove l-node env)
                  r-val (eval-grove r-node env)]
              (if (or (nil? l-val) (nil? r-val))
                nil
                (cond
                  (= op "+") (+ l-val r-val)
                  (= op "*") (* l-val r-val)
                  (= op "-") (- l-val r-val)
                  (= op "/") (if (= r-val 0) nil (/ l-val r-val))
                  0)))))
        nil))))

(defn unify-hole [var-name candidate env]
  # Alist unify-hole (K104): extend, keep on agreement,
  # nil on contradiction. Functional.
  (let [bound (lookup-var var-name env)]
    (cond
      (nil? bound) (tuple ;[[var-name candidate] ;env])
      (= bound candidate) env
      nil)))

(defn synthesize-bindings [hole-var candidates env root-node &opt target]
  # Linear search over candidates (D3): the first whose
  # binding makes the ROOT node (D2) evaluate to target.
  # Returns {:env :candidate :result} or nil.
  (default target target-invariant)
  (var found nil)
  (each cand candidates
    (when (nil? found)
      (let [test-env (unify-hole hole-var cand env)]
        (when test-env
          (let [result (eval-grove root-node test-env)]
            (when (= result target)
              (set found {:env test-env :candidate cand :result result})))))))
  found)

(defn apply-rule [node solved-env &opt opts]
  # Grove rewrite producing a fresh tree (D8/D10).
  # opts: :hole-var :candidates :target (defaults as in
  # synthesize-bindings). The GROVE case runs the
  # synthesis itself, as the kernel's does.
  (default opts {})
  (let [hole-var (get opts :hole-var default-hole-var)
        candidates (get opts :candidates default-candidates)
        target (get opts :target target-invariant)]
    (if (nil? node)
      nil
      (let [gi (node :gi)]
        (cond
          (= gi "GROVE")
          (let [root-expr (or (grove/select-first node "EXPR")
                              (if (empty? (node :children)) nil (get (node :children) 0)))
                synthesis (synthesize-bindings hole-var candidates [] root-expr target)
                status (if synthesis "VERIFIED" "FAILED")
                env (if synthesis (synthesis :env) [])
                child (if root-expr (apply-rule root-expr env opts) nil)]
            @{:gi "SYNTHESIZED-GROVE" :data ""
              :children (if child @[child] @[])
              :attrs @{"STATUS" status}})
          (= gi "EXPR")
          @{:gi "EXPR" :data ""
            :children (map (fn [c] (apply-rule c solved-env opts)) (node :children))
            :attrs @{"ID" (or (grove/grove-attr node "ID")
                              (grove/grove-attr node "id")
                              "")}}
          (or (= gi "OP") (= gi "INT"))
          @{:gi gi :data (node :data) :children @[] :attrs @{}}
          (or (= gi "LEFT") (= gi "RIGHT"))
          @{:gi gi :data ""
            :children (map (fn [c] (apply-rule c solved-env opts)) (node :children))
            :attrs @{}}
          (= gi "HOLE")
          (let [var-name (or (grove/grove-attr node "VAR")
                             (grove/grove-attr node "var"))
                resolved (lookup-var var-name solved-env)]
            (if (not (nil? resolved))
              @{:gi "SYNTHESIZED-INT" :data (string resolved) :children @[]
                :attrs @{"RESOLVED-FROM" var-name}}
              @{:gi "UNRESOLVED-HOLE" :data "" :children @[]
                :attrs @{"VAR" var-name}}))
          # Default: pass through.
          @{:gi gi :data (node :data)
            :children (map (fn [c] (apply-rule c solved-env opts)) (node :children))
            :attrs (table ;(kvs (node :attrs)))})))))

(defn serialize-grove [node &opt indent]
  # Mirror the kernel's serializeGrove exactly, except
  # attributes are sorted (D9). No content -> bare open
  # tag with no closing tag; data -> inline; children ->
  # newline-joined at indent + 1 (2 spaces per level).
  (default indent 0)
  (if (nil? node)
    ""
    (let [pad (string/repeat "  " indent)
          attrs (string/join
                  (map (fn [k] (string " " k "=\"" (get (node :attrs) k) "\""))
                       (sorted (keys (node :attrs))))
                  "")
          has-content (or (> (length (node :children)) 0)
                          (not= (string/trim (node :data)) ""))]
      (if (not has-content)
        (string pad "<" (node :gi) attrs ">")
        (let [inner (if (not= (string/trim (node :data)) "")
                      (string/trim (node :data))
                      (string "\n"
                             (string/join (map (fn [c] (serialize-grove c (+ indent 1)))
                                               (node :children))
                                          "\n")
                             "\n" pad))]
          (string pad "<" (node :gi) attrs ">" inner "</" (node :gi) ">"))))))

(defn find-holes [node]
  # All hole variable names in DFS order.
  (let [out @[]]
    (when node
      (when (= (node :gi) "HOLE")
        (array/push out (or (grove/grove-attr node "VAR")
                            (grove/grove-attr node "var"))))
      (each c (node :children)
        (array/concat out (find-holes c))))
    out))

(defn seal-input-string [output-sgml synthesis]
  # The exact string the worm seal hashes (D7): JSON of
  # {output, synthesis} with synthesis keys in
  # env/candidate/result order.
  (string "{\"output\":" (json-encode output-sgml)
          ",\"synthesis\":"
          (if synthesis
            (json-encode {:env (synthesis :env)
                          :candidate (synthesis :candidate)
                          :result (synthesis :result)}
                         [:env :candidate :result])
            "null")
          "}"))

(defn run-dsssl [sgml-input &opt opts]
  # Full kernel run (mirrors runDSSL): parse, find holes,
  # synthesize, apply rules, serialize, verify, seal.
  # Throws "DSSSL: failed to parse SGML input grove" on
  # unparseable input, as the kernel does.
  (default opts {})
  (let [hole-var (get opts :hole-var default-hole-var)
        candidates (get opts :candidates default-candidates)
        target (get opts :target target-invariant)
        parsed (grove/parse-grove sgml-input)]
    (if (not (parsed :ok))
      (error "DSSSL: failed to parse SGML input grove"))
    (let [g (parsed :tree)
          hole-vars (find-holes g)
          root-expr (or (grove/select-first g "EXPR")
                        (if (empty? (g :children)) nil (get (g :children) 0)))
          synthesis (synthesize-bindings hole-var candidates [] root-expr target)
          output-grove (apply-rule g (if synthesis (synthesis :env) []) opts)
          output-sgml (serialize-grove output-grove)
          verified-result (if synthesis (eval-grove root-expr (synthesis :env)) nil)
          seal (crypto/sha256 (seal-input-string output-sgml synthesis))]
      {:status (if synthesis "VERIFIED" "FAILED")
       :transformation-summary
       (if synthesis
         (string "Hole " hole-var " resolved to " (synthesis :candidate)
                 ". Grove evaluates to " verified-result
                 " (target: " target ").")
         (string "No candidate satisfies invariant = " target "."))
       :holes-found hole-vars
       :synthesis (if synthesis
                    {:hole-var hole-var
                     :candidate (synthesis :candidate)
                     :env (synthesis :env)
                     :result (synthesis :result)}
                    nil)
       :output-grove-sgml output-sgml
       :worm-seal seal
       :verification-trace {:target-invariant target
                            :candidates-tried candidates
                            # "smt-proof-status" is the source's label
                            # for the candidate-search verdict, not an
                            # SMT solver result.
                            :smt-proof-status (if synthesis "SAT" "UNSAT")}})))
