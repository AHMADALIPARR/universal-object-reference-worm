# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Reference integrity of evaluation: evaluation introduces no dangling reference - every reference introduced resolves to an existing object with the digest it names.

# kernels/symbolic/lisp-bridge-js.janet — K66: JS Lisp evaluator.
#
# Native Janet synthesis of:
#   backend/ahmad-docking/lisp-bridge.mjs
#     (SovereignLispMachine: tokenize, parse, eval, evalSrc,
#      evalSexp, worldDump, _seal, ahmadDock; module singleton)
#   backend/ahmad-docking/machine-client.mjs
#     (evaluate, handshake, seal, batchEval, snapshot,
#      runSexpHandshake — the client half lives in K73,
#      kernels/memory/machine-handshake.janet)
#
# Values are plain Janet values, matching the original's plain
# JS values: numbers are doubles, lists are arrays, nil is
# nil, symbols are strings. This is deliberately NOT the K1
# tagged-word representation; equivalence with K1 is proven
# in test-lisp-bridge-js.janet on shared vectors.
#
# Deviations from the original (each documented):
#  D1. `/` returns 0 on divide-by-zero (original: the fold
#      yields 0 when any divisor is 0). K1 has no `/` at all.
#  D2. `define` returns the symbol NAME, not the value.
#  D3. No lambdas/closures: there is no `lambda` form, and
#      calling a non-builtin head throws "Unbound: <head>".
#  D4. A bare unbound symbol evaluates to ITSELF (the
#      original returns the string when it is not in env).
#      K1 throws "Unbound:" for non-builtin symbols.
#  D5. Quote-shorthand bug preserved in shape: the tokenizer
#      never spaces out `'`, so `'` is a separate token only
#      when followed by `(` or whitespace. `'(1 2)` parses as
#      (quote (1 2)); `'x` tokenizes as the single symbol
#      `'x`. The parser handles `'` exactly as written.
#  D6. Numbers are doubles (JS), not i64: no overflow
#      errors, no checked arithmetic.
#  D7. `eq?` uses Janet structural `=` for arrays (two
#      distinct but equal-content arrays compare equal);
#      JS `===` is identity for arrays. Scalars agree.
#  D8. Depth guard: evaluator and parser error past
#      max-depth 1000 (the original has no cap and can
#      stack-overflow). The parser also ERRORS on unbalanced
#      input, where the original loops forever pushing nulls.
#      Empty source parses to nil, as in the original.
#  D9. JSON key order is sorted alphabetically (Janet struct
#      iteration order is unspecified); JS JSON.stringify
#      preserves insertion order. Seals are therefore
#      self-consistent within Janet but may differ from a
#      Node run on the same input when a struct has more
#      than one key.
# D10. `(-)` with no args is nil (JS undefined); `car` of an
#      empty array is nil (JS undefined). `(if 0 ...)` and
#      `(if "" ...)` take the ELSE branch (JS falsiness: 0
#      and "" are falsy; Janet treats them as truthy, so
#      js-truthy? reproduces the JS rule).
# D11. `freq-anchor` takes its clock from the machine's
#      :now-ms function (injected; defaults to wall-clock
#      ms). The original calls Date.now() directly.
# D12. The module singleton is NOT reproduced: callers make
#      a machine with make-machine. K73 shares one machine
#      instance across its calls, matching the original's
#      shared singleton.

(import ../../worm/worm_sha256 :as crypto)

(def phi (/ (+ 1 (math/sqrt 5)) 2))
(def max-depth 1000)

# --- JS value helpers ---

# JS Number(t): decimal, hex 0x.., exponent, ".5" all parse;
# anything else is NaN (nil here). scan-number agrees on
# every form the tokenizer can produce.
(defn js-number [t] (scan-number t))

(defn js-array? [v] (or (array? v) (tuple? v)))

# JS truthiness: false, 0, "", null/undefined are falsy.
(defn js-truthy? [v]
  (not (or (nil? v) (= v false) (= v 0) (= v ""))))

# JS `a || b` (falsy, not just nil/false, falls through).
(defn js-or [a b]
  (if (js-truthy? a) a b))

# JS String(v). nil -> "null" (JS String(null)); arrays join
# with "," and render nil elements as "".
(defn js-string [v]
  (cond
    (nil? v) "null"
    (string? v) v
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (js-array? v)
    (string/join (map (fn [e] (if (nil? e) "" (js-string e))) v) ",")
    (or (struct? v) (table? v)) "[object Object]"
    :else (string v)))

# JS JSON.stringify for the value shapes this machine
# produces. Struct keys are sorted (D9); strings are escaped.
(defn json-escape [s]
  (let [out @""]
    (each c (string/bytes s)
      (cond
        (= c 34) (buffer/push-string out "\\\"")
        (= c 92) (buffer/push-string out "\\\\")
        (= c 10) (buffer/push-string out "\\n")
        (= c 13) (buffer/push-string out "\\r")
        (= c 9) (buffer/push-string out "\\t")
        (= c 8) (buffer/push-string out "\\b")
        (= c 12) (buffer/push-string out "\\f")
        (< c 32) (buffer/push-string out (string/format "\\u%04x" c))
        (buffer/push-byte out c)))
    (string out)))

(defn json-encode [v]
  (cond
    (nil? v) "null"
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (string? v) (string "\"" (json-escape v) "\"")
    (js-array? v)
    (string "[" (string/join (map json-encode v) ",") "]")
    (or (struct? v) (table? v))
    (let [ks (sorted (map string (keys v)))]
      (string "{" (string/join
                     (map (fn [k] (string "\"" (json-escape k) "\":"
                                          (json-encode (get v (keyword k)))))
                          ks)
                     ",") "}"))
    :else (error (string "json-encode: unsupported value " (type v)))))

# --- Machine (original: new SovereignLispMachine(agentId)) ---

(defn make-machine [&opt agent now-ms-fn]
  (default agent "METATRON")
  @{:agent agent
    :tick @[0]
    :env @{}
    :vault @[]
    :now-ms (or now-ms-fn (fn [] (math/floor (* 1000 (os/time)))))})

(defn machine-tick [m] (get (m :tick) 0))
(defn bump-tick! [m] (put (m :tick) 0 (+ (machine-tick m) 1)))

# _seal: SHA-256 hex, first 16 chars.
(defn seal-string [m content]
  (string/slice (crypto/sha256 content) 0 16))

(defn world-dump [m]
  (let [dump {:tick (machine-tick m)
              :agent (m :agent)
              :env (struct ;(kvs (m :env)))
              :seal (seal-string m (string (machine-tick m) ":" (m :agent)))}]
    (array/push (m :vault) dump)
    dump))

# --- Tokenizer (original: tokenize) ---
# D5: `'` is NOT spaced out.

(defn tokenize [src]
  (let [spaced (->> src
                    (string/replace-all "(" " ( ")
                    (string/replace-all ")" " ) ")
                    (string/replace-all "\t" " ")
                    (string/replace-all "\n" " ")
                    (string/replace-all "\r" " "))]
    (filter |(not= $ "") (string/split " " (string/trim spaced)))))

# --- Parser (original: parse) ---

(defn parse [src]
  (let [tokens (tokenize src)]
    (if (empty? tokens)
      nil
      (do
        (var pos 0)
        (var expr nil)
        (var lst nil)
        (set expr
          (fn [depth]
            (when (> depth max-depth) (error "parser depth exceeded"))
            (when (>= pos (length tokens)) (error "unexpected end of input"))
            (let [t (get tokens pos)
                  n (js-number t)]
              (++ pos)
              (cond
                (= t "(") (lst (+ depth 1))
                (= t "'") @["quote" (expr (+ depth 1))]
                (= t "nil") nil
                (= t "true") true
                (= t "#t") true
                (= t "false") false
                (= t "#f") false
                (not (nil? n)) n
                t))))
        (set lst
          (fn [depth]
            (when (> depth max-depth) (error "parser depth exceeded"))
            (let [items @[]]
              (while (not= (get tokens pos) ")")
                (when (>= pos (length tokens)) (error "unexpected end of input"))
                (array/push items (expr depth)))
              (++ pos)
              items)))
        (expr 0)))))

# --- Builtins (original: _setupBuiltins) ---

(def builtin-names @{"+" true "-" true "*" true "/" true
                     "cons" true "car" true "cdr" true
                     "list" true "quote" true "null?" true
                     "atom?" true "eq?" true "phi" true
                     "freq-anchor" true "worm-seal" true
                     "world-dump" true "agent-id" true "tick" true})

(defn call-builtin [m name args]
  (cond
    (= name "+") (reduce + 0 args)
    (= name "-") (if (empty? args)
                   nil
                   (reduce - (first args) (slice args 1)))
    (= name "*") (reduce * 1 args)
    (= name "/") (if (empty? args)
                   nil
                   (reduce (fn [a b] (if (= b 0) 0 (/ a b)))
                           (first args) (slice args 1)))
    (= name "cons") @[(get args 0) (get args 1)]
    (= name "car") (let [a (get args 0)]
                     (if (js-array? a) (get a 0) nil))
    (= name "cdr") (let [a (get args 0)]
                     (if (js-array? a) (array/slice a 1) @[]))
    (= name "list") args
    (= name "quote") (get args 0)
    (= name "null?") (let [a (get args 0)]
                       (or (nil? a) (and (js-array? a) (empty? a))))
    (= name "atom?") (not (js-array? (get args 0)))
    (= name "eq?") (= (get args 0) (get args 1))
    (= name "phi") phi
    (= name "freq-anchor")
    (let [hz (js-or (get args 0) 1618)]
      (mod ((m :now-ms)) (math/round (/ 1e9 hz))))
    (= name "worm-seal")
    (let [a (get args 0)]
      (seal-string m (if (nil? a) "" (js-string a))))
    (= name "world-dump") (world-dump m)
    (= name "agent-id") (m :agent)
    (= name "tick") (machine-tick m)
    (error (string "Unbound: " name))))

# --- Evaluator (original: eval) ---

(var eval-expr nil)
(set eval-expr
  (fn [m expr depth]
    (when (> depth max-depth) (error "evaluator depth exceeded"))
    (cond
      (nil? expr) nil
      (number? expr) expr
      (boolean? expr) expr
      # D4: unbound symbols evaluate to themselves; `in`
      # (has-key?) is the check, so a nil-valued binding
      # still counts as bound, as in the original.
      (string? expr) (if (has-key? (m :env) expr) (get (m :env) expr) expr)
      (not (js-array? expr)) expr
      (empty? expr) expr
      :else
      (let [head (get expr 0)
            rest (slice expr 1)]
        (cond
          (= head "quote") (get rest 0)
          # D2: define returns the name.
          (= head "define")
          (do (put (m :env) (get rest 0)
                   (eval-expr m (get rest 1) (+ depth 1)))
              (get rest 0))
          (= head "if")
          (if (js-truthy? (eval-expr m (get rest 0) (+ depth 1)))
            (eval-expr m (get rest 1) (+ depth 1))
            (eval-expr m (get rest 2) (+ depth 1)))
          (= head "let")
          (let [bindings (get rest 0)
                body (get rest 1)
                saved (table ;(kvs (m :env)))]
            (each b bindings
              (let [[nm val] b]
                (put (m :env) nm (eval-expr m val (+ depth 1)))))
            (let [result (eval-expr m body (+ depth 1))]
              (put m :env saved)
              result))
          (= head "begin")
          (do (var result nil)
              (each e rest (set result (eval-expr m e (+ depth 1))))
              result)
          # Call: evaluate the head, then dispatch.
          :else
          (let [fnv (eval-expr m head (+ depth 1))
                args (map (fn [a] (eval-expr m a (+ depth 1))) rest)]
            (cond
              (function? fnv) (fnv args)
              (and (string? head) (get builtin-names head))
              (call-builtin m head args)
              :else (error (string "Unbound: " (js-string head))))))))))

# --- Public API (original: evalSrc / evalSexp / worldDump /
#     parseLisp / ahmadDock / evalLisp) ---

(defn parse-lisp [src] (parse src))

(defn eval-src [m src]
  (bump-tick! m)
  (let [result (eval-expr m (parse src) 0)
        seal (seal-string m (string (machine-tick m) ":" (json-encode result)))]
    {:result result :tick (machine-tick m) :agent (m :agent) :seal seal}))

(defn eval-sexp [m sexp]
  (bump-tick! m)
  (let [result (eval-expr m sexp 0)
        seal (seal-string m (string (machine-tick m) ":" (json-encode result)))]
    {:result result :tick (machine-tick m) :agent (m :agent) :seal seal}))

(defn eval-lisp [m src] (eval-src m src))

# ahmadDock: observe a value exactly once, then seal.
(defn ahmad-dock [m token &opt meta]
  (default meta {})
  (let [seal (seal-string m (string "DOCKING:" token ":" (json-encode meta)))]
    {:token token :seal seal :agent (m :agent)
     :tick (machine-tick m) :observed true}))
