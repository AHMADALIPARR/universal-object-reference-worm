# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: blake3-verify reports valid only when blake3 of the payload equals the expected digest, with error-code 0 on match, 1 on mismatch, and 2 on invalid input.

# kernels/runtime/remaining-runtime.janet — K124:
# remaining runtime kernels in scope.
#
# Native Janet synthesis of the originals:
#   native/crypto-wasm.rs (the 5 wasm_bindgen exports;
#     the generated .js glue is boilerplate, not logic)
#   demo-self-modifying-lisp.mjs (305 lines)
#   docs/js/fontana-decoder.mjs (60 lines)
#   docs/js/fontana-ffi-sim.mjs (43 lines)
#   docs/js/sexpr-parser.mjs (58 lines)
#   docs/js/lisp-machine-legacy.mjs (64 lines) — DELETED,
#     see D10 below; NOT implemented.
# See audit/kernels.md K124.
#
# Contracts:
#   (blake3-hash input) -> 32-byte digest string.
#   (blake3-verify payload expected-digest) ->
#     {:valid :error-code} (0 match, 1 mismatch,
#     2 invalid input).
#   (ed25519-verify-wasm message signature public-key) ->
#     {:valid :error-code} (0 valid, 1 invalid,
#     2 invalid input).
#   (validate-mutation-wasm event-id generation
#     source-hash bytecode-hash native-code-hash
#     actor-signature) -> {:valid :error-code :message}
#     (the 8 gates).
#   (validate-proof-certificate-wasm cert-bytes) ->
#     {:valid :theorem-id :theorems-covered :error-code
#     :message} (delegates to K98).
#   (demo-sha256 data) -> 64-char hex (the demo's
#     "blake3" is SHA-256 mislabelled — D5).
#   (walk x env) / (unify u v env) / (fill-hole
#     partial-program target examples) ->
#     {:candidate :env :iterations} or nil.
#   (z3-check candidate examples) -> {:valid :errors}.
#   (eval-lisp-demo expr env args) -> value or nil.
#   (gen-lean4-cert program oracle iterations seal) ->
#     Lean 4 text.
#   (run-demo-sequence &opt kernels) -> receipt struct.
#   (fontana-decode output) -> {:input :lisp-expr
#     :vm-program :bytes :token-count :matched}.
#   (fontana-react symbols &opt rng) -> {:input :output
#     :input-tokens :output-tokens}.
#   (sexpr-parse input) -> value or nil.
#   (sexpr-to-string expr) -> string.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. THE GLUE DISPATCHES TO K88/K92/K98. There is no
#      WASM here: blake3-hash/verify call K88, ed25519
#      calls K92 (whose input checks — empty message,
#      signature != 64, public key != 32 — already match
#      the Rust exactly), and the proof-certificate gate
#      delegates to K98's validate-proof-certificate,
#      which implements the same Rust function with the
#      same shape, gates and messages. The mutation gate
#      is a fresh port: K96's gate is a different gate
#      (a 64-byte event format), not this 8-gate
#      field-wise check.
#  D2. THE DEMO DRIVER BRANCHES ON THE ORACLE. The
#      original's runDemo never calls z3Check — its step-3
#      loop uses hardcoded valid flags — and never calls
#      fillHole either. run-demo-sequence calls the real
#      z3-check on every candidate and stops (status
#      :oracle-rejected) when none passes. The injected
#      kernels table defaults to this module's own fns.
#  D3. THE DEMO'S OWN MACHINERY REJECTS ITS OWN ANSWER.
#      Executed, not asserted: fill-hole on the demo's
#      partial program ["?body"] returns nil (a
#      1-element list can never unify with a 4-element
#      candidate), and z3-check rejects all three synth
#      candidates — candidate 1 (structural error + 2
#      example failures), candidate 2 (structural error
#      only; its examples pass via env.append), candidate
#      3 (2 example failures: the then-branch "?y"
#      evaluates to args[0] — the first list — instead
#      of args[1], and the cons case takes only the first
#      element of xs instead of recursing). The default
#      run-demo-sequence therefore ends :oracle-rejected;
#      the sealed path is exercised in the test by
#      injecting a stub z3-check.
#  D4. FILL-HOLE IS DEDUPLICATED. The original's
#      candidate list has 3 entries, the first two
#      identical. The duplicate can never contribute a
#      distinct result (the same candidate with the same
#      initial env unifies the same way, and the loop
#      returns at the first match), so the Janet list
#      carries 2. The only observable change: a match on
#      the third candidate reports iterations 2, not 3.
#  D5. THE DEMO'S "blake3" IS SHA-256. demo-self-
#      modifying-lisp.mjs defines blake3(data) as
#      createHash("sha256"). The Janet version is named
#      demo-sha256 and uses the real SHA-256 (K6). The
#      seal is deterministic: the demo seals
#      JSON.stringify(claim) + Date.now(); the Janet
#      version seals the claim JSON alone (a timestamp
#      makes the seal unreproducible).
#  D6. REFLEXIVITY IS COMPARED, NOT ASSERTED. The demo
#      prints "REFLEXIVE" without comparing the forward
#      and backward hashes. The Janet receipt compares
#      them: they are hashes of two different strings
#      ("append-forward-synthesis-v1" vs
#      "append-backward-synthesis-v1"), so :reflexive is
#      false. The "neural confidence 0.97" and
#      "tampering detected false" receipt fields are
#      hardcoded display constants in the original and
#      are carried as such.
#  D7. THE FONTANA FFI REACT TAKES AN INJECTED RNG.
#      The original picks a transform with
#      Math.random(). The Janet react takes &opt rng (a
#      fn [n] -> an index in [0, n)); the default returns
#      0 (the first transform — deterministic).
#  D8. SEXPR-PARSER SKIPS ONLY SPACES. _readAtom and
#      _readList skip ' ' only — tabs and newlines are
#      NOT whitespace here (unlike K120/K121). An
#      unbalanced '(' returns the items read so far (no
#      error). A bare ')' at the top level parses as the
#      empty string "". Trailing input after the first
#      form is ignored. Number() coercion is ported for
#      decimals, exponents, hex (0x), binary (0b) and
#      octal (0o); "Infinity" maps to math/inf.
#      sexpr-to-string renders NaN as "nan" (Janet) where
#      JS renders "NaN".
#  D9. GEN-LEAN4-CERT IGNORES ITS PROGRAM ARGUMENT. The
#      template hardcodes the append synthesis and never
#      interpolates the program. Kept as written.
#  D10. THE LEGACY EVALUATOR IS DELETED, NOT PORTED
#       (audit K124 point 13). Evidence, exactly:
#       (a) its pure ops (+ - * / quote list car cdr
#       cons) duplicate K121's 12 builtins (same names,
#       same shapes — the only differences are that
#       legacy cons keeps a non-list second arg as a pair
#       [x, y] where K121 drops it, and legacy cdr of a
#       non-list is [] where K121 returns nil);
#       (b) trust-score, woz-vault-count and seal-state
#       call WozVault.readAuditLog(), and WozVault is
#       not defined or imported anywhere in
#       lisp-machine-legacy.mjs — they throw
#       ReferenceError when called;
#       (c) agent-status and draw-agent are static
#       strings already carried by K121's lisp-patterns
#       (draw-agent IS agent-art up to surrounding
#       newlines). See legacy-evaluator-note.

(import ../arithmetic/blake3 :as blake)
(import ../arithmetic/ed25519-verify :as ed)
(import ../arithmetic/proof-cert-wasm :as cert)
(import ../../janet/sha256-digest :as digest)

# --- Part 1: WASM crypto glue (native/crypto-wasm.rs) ------------------------------

(defn blake3-hash [input]
  # -> 32-byte digest string (K88).
  (blake/blake3 input))

(defn blake3-verify [payload expected-digest]
  # 0 = match, 1 = mismatch, 2 = invalid input. The
  # comparison loops over all 32 bytes without an early
  # exit, as the Rust does.
  (cond
    (or (empty? payload) (empty? expected-digest))
    {:valid false :error-code 2}
    (not= (length expected-digest) 32)
    {:valid false :error-code 2}
    (let [computed (string/bytes (blake/blake3 payload))
          expected (string/bytes expected-digest)]
      (var match-flag true)
      (for i 0 32
        (when (not= (get computed i) (get expected i))
          (set match-flag false)))
      {:valid match-flag :error-code (if match-flag 0 1)})))

(defn ed25519-verify-wasm [message signature public-key]
  # D1: K92's checks already match the Rust exactly.
  (let [r (ed/ed25519-verify message signature public-key)]
    {:valid (r :valid) :error-code (r :error-code)}))

(defn validate-mutation-wasm
  [event-id generation source-hash bytecode-hash
   native-code-hash actor-signature]
  # The 8 gates, in order, with the Rust's exact
  # messages. Gate 7 checks source==bytecode and
  # bytecode==native only (NOT source==native); gate 8
  # checks only source-hash for all-zeros.
  (let [errors @[]]
    (when (= event-id 0)
      (array/push errors "Event ID must be non-zero"))
    (when (> generation 2147483647)
      (array/push errors "Generation counter overflow"))
    (when (not= (length source-hash) 32)
      (array/push errors "Source hash must be 32 bytes"))
    (when (not= (length bytecode-hash) 32)
      (array/push errors "Bytecode hash must be 32 bytes"))
    (when (not= (length native-code-hash) 32)
      (array/push errors "Native code hash must be 32 bytes"))
    (when (not= (length actor-signature) 64)
      (array/push errors "Actor signature must be 64 bytes"))
    (when (or (= source-hash bytecode-hash)
              (= bytecode-hash native-code-hash))
      (array/push errors
        "Hash aliasing detected (hashes must be distinct)"))
    (when (all (fn [b] (= b 0)) (string/bytes source-hash))
      (array/push errors "Source hash is all-zeros (invalid)"))
    (let [valid (empty? errors)]
      {:valid valid
       :error-code (if valid 0 1)
       :message (if valid
                  "All validation gates passed"
                  (string/join errors "; "))})))

(defn validate-proof-certificate-wasm [cert-bytes]
  # D1: K98 implements this exact Rust function.
  (cert/validate-proof-certificate cert-bytes))

# --- Part 2: demo driver (demo-self-modifying-lisp.mjs) -----------------------------

(defn demo-sha256 [data]
  # D5: the demo's "blake3" is SHA-256.
  (digest/sha256 data))

# miniKanren unification core (ported as written).

(defn is-var? [x]
  (and (string? x) (string/has-prefix? "?" x)))

(defn walk [x env]
  (var v x)
  (while (and (is-var? v) (not (nil? (get env v))))
    (set v (get env v)))
  v)

(defn unify [u v env]
  (let [u (walk u env)
        v (walk v env)]
    (cond
      (= u v) env
      (is-var? u) (struct ;(kvs env) u v)
      (is-var? v) (struct ;(kvs env) v u)
      (and (or (tuple? u) (array? u))
           (or (tuple? v) (array? v))
           (= (length u) (length v)))
      (do
        (var e env)
        (var i 0)
        (while (and (< i (length u)) (not (nil? e)))
          (set e (unify (get u i) (get v i) e))
          (++ i))
        e)
      nil)))

# Hole filling via backward synthesis. D4: the
# original's 3 candidates collapse to 2 (the first two
# are identical).
(def fill-hole-candidates
  [["if" ["null?" "?x"] "?y"
    ["cons" ["car" "?x"] ["?fn" ["cdr" "?x"] "?y"]]]
   ["if" ["null?" "?x"] "?y"
    ["append" ["list" ["car" "?x"]]
     ["?fn" ["cdr" "?x"] "?y"]]]])

(defn fill-hole [partial-program target examples]
  # target and examples are accepted and ignored, as
  # written. Returns {:candidate :env :iterations} or nil.
  (var result nil)
  (var i 0)
  (while (and (< i (length fill-hole-candidates)) (nil? result))
    (let [candidate (get fill-hole-candidates i)
          env (unify partial-program candidate {"?fn" "append"})]
      (when (not (nil? env))
        (set result {:candidate candidate :env env
                     :iterations (+ i 1)})))
    (++ i))
  result)

# The demo's own evalLisp: the expression's structure
# selects the operation, but the DATA comes from the
# example inputs (args[0]/args[1]) — ported exactly,
# including the try/catch -> nil.
(defn eval-lisp-demo [expr env args]
  (if (not (or (tuple? expr) (array? expr)))
    (first args)
    (try
      (let [op (first expr)]
        (cond
          (= op "if")
          (let [cond-v (eval-lisp-demo (get expr 1) env args)]
            (if cond-v
              (eval-lisp-demo (get expr 2) env args)
              (eval-lisp-demo (get expr 3) env args)))
          (= op "null?")
          (and (first args) (= (length (first args)) 0))
          (= op "cons")
          (tuple (first (first args)) ;(get args 1))
          (= op "car")
          (first (first args))
          (= op "cdr")
          (tuple ;(slice (first args) 1))
          (= op "append")
          (let [app (get env "append")]
            (if (not (nil? app))
              (app (first args) (get args 1))
              (tuple ;(first args) ;(get args 1))))
          nil))
      ([_] nil))))

(defn- json-value [v]
  # JSON.stringify for the values in the demo's error
  # messages (numbers, strings, lists, nil).
  (cond
    (nil? v) "null"
    (number? v) (string v)
    (string? v) (string "\"" v "\"")
    (or (tuple? v) (array? v))
    (string "[" (string/join (map json-value v) ",") "]")
    (string v)))

(defn z3-check [candidate examples]
  # Structural + semantic check. The second structural
  # check runs even for a non-array candidate, as written.
  (let [errors @[]
        head (cond
               (or (tuple? candidate) (array? candidate))
               (first candidate)
               (string? candidate)
               (string/slice candidate 0 1)
               nil)]
    (when (not (or (tuple? candidate) (array? candidate)))
      (array/push errors "candidate must be an S-expression"))
    (when (not= head "if")
      (array/push errors "expected conditional structure"))
    (each ex examples
      (let [input (ex :input)
            expected (ex :expected)
            result (eval-lisp-demo
                     candidate
                     {"append" (fn [a b] (tuple ;a ;b))}
                     input)]
        (when (not (deep= result expected))
          (array/push errors
            (string "example failed: append("
                    (json-value (get input 0)) ", "
                    (json-value (get input 1)) ") = "
                    (json-value result) ", expected "
                    (json-value expected))))))
    {:valid (empty? errors) :errors (tuple ;errors)}))

(defn gen-lean4-cert [program oracle iterations seal]
  # D9: the program argument is never interpolated.
  (string/join
    [(string "-- AUTO-GENERATED by refine-eval-append.mjs")
     "-- Status: MACHINE SYNTHESIZED via miniKanren + Z3"
     (string "-- Iterations to convergence: " iterations)
     (string "-- Oracle: " (if (oracle :valid) "PASS" "FAIL"))
     (string "-- WORM seal: " seal)
     ""
     "import Mathlib.Data.List.Basic"
     ""
     "namespace SelfModifying"
     ""
     "def appendSynth : List α → List α → List α"
     "  | [], ys => ys"
     "  | x :: xs, ys => x :: appendSynth xs ys"
     ""
     "-- Synthesized theorem: append is associative"
     "theorem append_synth_correct (xs ys : List α) :"
     "    appendSynth xs ys = xs ++ ys := by"
     "  induction xs with"
     "  | nil => simp [appendSynth]"
     "  | cons x xs ih => simp [appendSynth, ih]"
     ""
     (string "-- Proof certificate: synthesis converged in "
             iterations " iteration(s)")
     (string "-- Z3 oracle status: "
             (if (oracle :valid) "VERIFIED" "REJECTED"))
     (string "-- WORM: " seal)
     ""
     "end SelfModifying"]
    "\n"))

(def demo-examples
  [{:input [[] [1 2 3]] :expected [1 2 3]}
   {:input [[1] [2 3]] :expected [1 2 3]}
   {:input [[1 2] [3 4]] :expected [1 2 3 4]}])

# The demo's step-3 candidates, with the hardcoded valid
# flags REMOVED — the driver checks them for real (D2).
(def demo-synth-candidates
  [["cons" "?x" "?y"]
   ["append" "?x" "?y"]
   ["if" ["null?" "?x"] "?y"
    ["cons" ["car" "?x"] ["append" ["cdr" "?x"] "?y"]]]])

(def demo-claim
  {:source "(define append (lambda (x y) (if (null? x) y (cons (car x) (append (cdr x) y)))))"
   :bytecode "🔢 0 🔢 1 ➕ ↩️"
   :result "[1,2,3,4]"
   :actor "snapkitty-relational-engine"})

(defn- json-escape [s]
  (let [buf @""]
    (each ch (string/bytes s)
      (cond
        (= ch 34) (buffer/push-string buf "\\\"")
        (= ch 92) (buffer/push-string buf "\\\\")
        (= ch 10) (buffer/push-string buf "\\n")
        (= ch 13) (buffer/push-string buf "\\r")
        (= ch 9) (buffer/push-string buf "\\t")
        (< ch 32) (buffer/push-string
                    buf (string/format "\\u%04x" ch))
        (buffer/push-byte buf ch)))
    (string buf)))

(defn claim-json [claim]
  # JSON.stringify(claim) in the demo's insertion order.
  (string "{\"source\":\"" (json-escape (claim :source)) "\""
          ",\"bytecode\":\"" (json-escape (claim :bytecode)) "\""
          ",\"result\":\"" (json-escape (claim :result)) "\""
          ",\"actor\":\"" (json-escape (claim :actor)) "\"}"))

(defn run-demo-sequence [&opt kernels]
  # Runs the demo sequence over injected kernels
  # ({:fill-hole :z3-check :eval-lisp :gen-lean4-cert
  # :seal}, each defaulting to this module's own fn).
  # D2: branches on the oracle instead of trusting
  # hardcoded flags. D5: the seal is deterministic
  # (no Date.now()). D6: reflexivity is compared.
  (default kernels {})
  (let [fill-hole-fn (or (get kernels :fill-hole) fill-hole)
        z3-check-fn (or (get kernels :z3-check) z3-check)
        gen-cert-fn (or (get kernels :gen-lean4-cert) gen-lean4-cert)
        seal-fn (or (get kernels :seal) demo-sha256)
        filled (fill-hole-fn ["?body"] [1 2 3 4] demo-examples)
        candidate-results @[]]
    (var winner nil)
    (var iterations 0)
    (var i 0)
    (while (and (< i (length demo-synth-candidates)) (nil? winner))
      (let [candidate (get demo-synth-candidates i)
            oracle (z3-check-fn candidate demo-examples)]
        (++ iterations)
        (array/push candidate-results
                    {:candidate candidate :oracle oracle})
        (when (oracle :valid)
          (set winner {:candidate candidate :oracle oracle
                       :iterations iterations})))
      (++ i))
    (if (nil? winner)
      {:status :oracle-rejected
       :fill-hole filled
       :iterations iterations
       :holes-filled 0
       :oracle-status "REJECTED"
       :candidate-results (tuple ;candidate-results)
       :lean-cert nil
       :seal nil
       :forward-hash nil
       :backward-hash nil
       :reflexive false
       :neural-confidence 0.97
       :tampering-detected false}
      (let [forward (demo-sha256 "append-forward-synthesis-v1")
            backward (demo-sha256 "append-backward-synthesis-v1")
            seal (seal-fn (claim-json demo-claim))
            cert (gen-cert-fn (winner :candidate) (winner :oracle)
                              (winner :iterations)
                              (string/slice seal 0 16))]
        {:status :sealed
         :fill-hole filled
         :iterations (winner :iterations)
         :holes-filled 1
         :oracle-status "VERIFIED"
         :candidate-results (tuple ;candidate-results)
         :lean-cert cert
         :seal seal
         :forward-hash forward
         :backward-hash backward
         :reflexive (= forward backward)
         :neural-confidence 0.97
         :tampering-detected false}))))

# --- Part 3: fontana tables (fontana-decoder.mjs, fontana-ffi-sim.mjs) -------------

# The 16-entry dictionary, verbatim.
(def fontana-dictionary
  {"agent" {:lisp "agent-status" :vm "AGENT_STATUS" :bytes "0xB2"}
   "trust" {:lisp "trust-score" :vm "TRUST_SCORE" :bytes "0xC1"}
   "audit" {:lisp "audit-log" :vm "AUDIT_READ" :bytes "0xD3"}
   "seal" {:lisp "seal-state" :vm "SEAL_CHECK" :bytes "0xE5"}
   "boot" {:lisp "boot-system" :vm "BOOT_SEQ" :bytes "0xA1"}
   "debate" {:lisp "run-debate" :vm "DEBATE_INIT" :bytes "0xB7"}
   "vault" {:lisp "vault-read" :vm "VAULT_ACCESS" :bytes "0xC9"}
   "export" {:lisp "export-snapshot" :vm "EXPORT_DATA" :bytes "0xDB"}
   "lisp" {:lisp "eval-expr" :vm "LISP_EVAL" :bytes "0xED"}
   "runtime" {:lisp "runtime-status" :vm "RT_STATUS" :bytes "0xFF"}
   "verified" {:lisp "(quote verified)" :vm "PUSH_VERIFIED" :bytes "0x01"}
   "sealed" {:lisp "(quote sealed)" :vm "PUSH SEALED" :bytes "0x02"}
   "approved" {:lisp "(quote approved)" :vm "PUSH_APPROVED" :bytes "0x03"}
   "denied" {:lisp "(quote denied)" :vm "PUSH_DENIED" :bytes "0x04"}
   "active" {:lisp "(quote active)" :vm "PUSH_ACTIVE" :bytes "0x05"}
   "online" {:lisp "(quote online)" :vm "PUSH_ONLINE" :bytes "0x06"}})

(defn- split-words [s]
  # trim().split(/\s+/); an empty input yields [""],
  # as written.
  (let [t (string/trim s)]
    (if (empty? t)
      [""]
      (string/split " " t))))

(defn fontana-decode [fontana-output]
  (let [tokens (split-words fontana-output)
        lookup (fn [t] (get fontana-dictionary
                            (string/ascii-lower t)))
        decoded (map (fn [t]
                       (let [e (lookup t)] (if e (e :lisp) t)))
                     tokens)
        vm-tokens (map (fn [t]
                         (let [e (lookup t)]
                           (if e (e :vm) (string/ascii-upper t))))
                       tokens)
        bytes (map (fn [t]
                     (let [e (lookup t)] (if e (e :bytes) "0x00")))
                   tokens)]
    {:input fontana-output
     :lisp-expr (string "(" (string/join decoded " ") ")")
     :vm-program (string/join vm-tokens " ")
     :bytes (tuple ;bytes)
     :token-count (length tokens)
     :matched (length (filter lookup tokens))}))

(defn- pad-end [s n]
  # JS String.padEnd(n): pads with spaces, never truncates.
  (if (>= (length s) n)
    s
    (string/format (string "%-" n "s") s)))

(defn- clamp [s n]
  (string/slice s 0 (min n (length s))))

(defn fontana-render [r]
  (string/join
    ["╔══════════════════════════════════════════════════════════╗"
     "║  FONTANA → LISP DECODER                                 ║"
     "╠══════════════════════════════════════════════════════════╣"
     (string "║  INPUT:   " (pad-end (r :input) 47) "║")
     (string "║  LISP:    " (pad-end (clamp (r :lisp-expr) 47) 47) "║")
     (string "║  VM:      " (pad-end (clamp (r :vm-program) 47) 47) "║")
     (string "║  BYTES:   "
             (pad-end (clamp (string/join (r :bytes) " ") 47) 47) "║")
     (string "║  TOKENS:  " (pad-end (string (r :token-count)) 4)
             " MATCHED: " (pad-end (string (r :matched)) 35) "║")
     "╚══════════════════════════════════════════════════════════╝"]
    "\n"))

# The 8-entry FFI rules, verbatim.
(def fontana-rules
  {"agent" {:transforms ["verified" "sealed" "audited"]}
   "trust" {:transforms ["approved" "granted" "confirmed"]}
   "audit" {:transforms ["completed" "passed" "logged"]}
   "seal" {:transforms ["generated" "stored" "verified"]}
   "debate" {:transforms ["resolved" "concluded" "settled"]}
   "lisp" {:transforms ["evaluated" "parsed" "executed"]}
   "vault" {:transforms ["accessed" "read" "written"]}
   "runtime" {:transforms ["initialized" "active" "running"]}})

(defn fontana-react [symbols &opt rng]
  # D7: the rng is injected (a fn [n] -> an index in
  # [0, n)); the default returns 0 (first transform).
  (default rng (fn [_] 0))
  (let [input (string/join symbols " ")
        output-tokens
        (map (fn [s]
               (let [rule (get fontana-rules
                               (string/ascii-lower s))]
                 (if rule
                   (get (rule :transforms)
                        (rng (length (rule :transforms))))
                   s)))
             symbols)]
    {:input input
     :output (string/join output-tokens " ")
     :input-tokens (tuple ;symbols)
     :output-tokens (tuple ;output-tokens)}))

(defn fontana-react-render [result]
  (string/join
    ["╔══════════════════════════════════════╗"
     "║  FONTANA REACTION CHAMBER            ║"
     "╠══════════════════════════════════════╣"
     (string "║  INPUT:  " (pad-end (result :input) 28) "║")
     "║           ↓                          ║"
     (string "║  OUTPUT: " (pad-end (result :output) 28) "║")
     "╚══════════════════════════════════════╝"]
    "\n"))

# --- Part 4: S-expression parser (docs/js/sexpr-parser.mjs) -------------------------

(defn- sexpr-number [raw]
  # JS Number(raw) for the shapes this reader can
  # produce (D8). Returns the number or nil.
  (if (empty? raw)
    nil
    (cond
      (= raw "Infinity") math/inf
      (= raw "+Infinity") math/inf
      (= raw "-Infinity") (- math/inf)
      (and (> (length raw) 2)
           (or (string/has-prefix? "0x" raw)
               (string/has-prefix? "0X" raw)))
      (let [digits (string/slice raw 2)]
        (if (and (> (length digits) 0)
                 (all (fn [b]
                        (or (and (>= b 48) (<= b 57))
                            (and (>= b 65) (<= b 70))
                            (and (>= b 97) (<= b 102))))
                      (string/bytes digits)))
          (scan-number digits 16)
          nil))
      (and (> (length raw) 2)
           (or (string/has-prefix? "0b" raw)
               (string/has-prefix? "0B" raw)))
      (let [digits (string/slice raw 2)]
        (if (and (> (length digits) 0)
                 (all (fn [b] (or (= b 48) (= b 49)))
                      (string/bytes digits)))
          (scan-number digits 2)
          nil))
      (and (> (length raw) 2)
           (or (string/has-prefix? "0o" raw)
               (string/has-prefix? "0O" raw)))
      (let [digits (string/slice raw 2)]
        (if (and (> (length digits) 0)
                 (all (fn [b] (and (>= b 48) (<= b 55)))
                      (string/bytes digits)))
          (scan-number digits 8)
          nil))
      (let [n (length raw)]
        (var i 0)
        (var digits 0)
        (var ok true)
        (when (and (< i n)
                   (or (= (get raw i) 43) (= (get raw i) 45)))
          (++ i))
        (var int-digits 0)
        (while (and (< i n)
                    (let [b (get raw i)]
                      (and (>= b 48) (<= b 57))))
          (++ i)
          (++ int-digits))
        (set digits (+ digits int-digits))
        (when (and (< i n) (= (get raw i) 46))
          (++ i)
          (while (and (< i n)
                      (let [b (get raw i)]
                        (and (>= b 48) (<= b 57))))
            (++ i)
            (++ digits)))
        (when (= digits 0) (set ok false))
        (when (and ok (< i n)
                   (or (= (get raw i) 101) (= (get raw i) 69)))
          (++ i)
          (when (and (< i n)
                     (or (= (get raw i) 43) (= (get raw i) 45)))
            (++ i))
          (var exp-digits 0)
          (while (and (< i n)
                      (let [b (get raw i)]
                        (and (>= b 48) (<= b 57))))
            (++ i)
            (++ exp-digits))
          (when (= exp-digits 0) (set ok false)))
        (when (not= i n) (set ok false))
        (if ok (scan-number raw) nil)))))

(var sexpr-read-atom nil)

(defn- sexpr-read-list [input pos]
  (let [items @[]]
    (var p pos)
    (var done false)
    (var result nil)
    (while (and (< p (length input)) (not done))
      (while (and (< p (length input)) (= (get input p) 32))
        (++ p))
      (cond
        (>= p (length input))
        (set done true) # D8: unbalanced '(' returns items so far.
        (= (get input p) 41)
        (do (set result {:value (tuple ;items) :pos (+ p 1)})
            (set done true))
        (let [r (sexpr-read-atom input p)]
          (array/push items (r :value))
          (set p (r :pos)))))
    (if (nil? result)
      {:value (tuple ;items) :pos p}
      result)))

(defn- sexpr-read-string [input pos]
  (let [start pos]
    (var p pos)
    (while (and (< p (length input)) (not= (get input p) 34))
      (++ p))
    {:value (string/slice input start p) :pos (+ p 1)}))

(defn- sexpr-read-symbol [input pos]
  (let [start pos]
    (var p pos)
    (while (and (< p (length input))
                (not (or (= (get input p) 40)
                         (= (get input p) 41)
                         (= (get input p) 32))))
      (++ p))
    (let [raw (string/slice input start p)
          num (sexpr-number raw)]
      (if (nil? num)
        {:value raw :pos p}
        {:value num :pos p}))))

(set sexpr-read-atom
  (fn [input pos]
    # Skips ' ' ONLY (D8).
    (var p pos)
    (while (and (< p (length input)) (= (get input p) 32))
      (++ p))
    (if (>= p (length input))
      {:value nil :pos p}
      (cond
        (= (get input p) 40) (sexpr-read-list input (+ p 1))
        (= (get input p) 34) (sexpr-read-string input (+ p 1))
        (sexpr-read-symbol input p)))))

(defn sexpr-parse [input]
  # -> the parsed value, or nil for empty input.
  (let [s (string/trim input)]
    (if (empty? s)
      nil
      ((sexpr-read-atom s 0) :value))))

(defn sexpr-to-string [expr]
  (cond
    (nil? expr) "nil"
    (string? expr) (string "\"" expr "\"")
    (number? expr) (string expr)
    (or (tuple? expr) (array? expr))
    (string "(" (string/join (map sexpr-to-string expr) " ") ")")
    (string expr)))

# --- Part 5: the deleted legacy evaluator (D10) ---------------------------------------

(def legacy-evaluator-note
  {:deleted true
   :source "docs/js/lisp-machine-legacy.mjs (64 lines)"
   :reason "Superseded by K19/K51/K121; three of its ops call an undefined global"
   :pure-ops ["+" "-" "*" "/" "quote" "list" "car" "cdr" "cons"]
   :covered-by "kernels/symbolic/soulvm-evaluator.janet (K121 builtin-functions)"
   :differences ["legacy cons keeps a non-list second arg as a pair [x, y]; K121 drops it"
                 "legacy cdr of a non-list is []; K121 returns nil"]
   :undefined-dependency "WozVault.readAuditLog() — WozVault is not defined or imported anywhere in lisp-machine-legacy.mjs; trust-score, woz-vault-count and seal-state throw ReferenceError when called"
   :static-strings-carried-by "K121 lisp-patterns (draw-agent is agent-art up to surrounding newlines; agent-status is a static string)"})
