# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Evaluation is deterministic, and for list xs, car(cons x xs) = x and cdr(cons x xs) = xs.

# kernels/symbolic/soulvm-evaluator.janet — K121: SoulVM /
# sovereign-runtime evaluator (JS Lisp + EmojiScript).
#
# Native Janet synthesis of the originals:
#   docs/js/sovereign-runtime.mjs (513 lines)
#     tokenizeLisp / parseTokens / parseLisp /
#     evaluateLisp / evalAst / builtinFunctions /
#     EMOJI_OPCODES / parseEmojiScript / SoulVM /
#     executeEmojiScript / blake3Hash / ed25519Verify /
#     getStatus / SovereignRuntime
#   docs/js/lisp-expand.mjs (77 lines)
#     LispExpand.expansions (10 entries) / expand /
#     _expandForm / render
#   docs/js/lisp-patterns.mjs (38 lines)
#     agentArt / vaultArt / sealArt / render
# See audit/kernels.md K121.
#
# Contracts:
#   (tokenize-lisp source) -> tuple of token strings.
#   (parse-tokens tokens pos) -> {:ast :pos} or
#     {:error true :message}.
#   (parse-lisp source) -> {:ast :tokens n :valid true
#     :phase "parse"} or {:error true :message :phase}.
#   (evaluate-lisp ast &opt env) -> {:result :valid true
#     :phase "evaluate"} or {:error true :message :phase}.
#   (eval-ast ast env) -> the plain value (throws on error).
#   (parse-emojiscript source) -> {:bytecode [...]} or
#     {:error true :message :phase "parse"}.
#   (make-soulvm) -> fresh VM table.
#   (soulvm-execute vm bytecode &opt caps) ->
#     {:stack :registers :instruction-count :halted?} or
#     {:trap true :message :stack :instruction-count}.
#   (execute-emojiscript source &opt caps) ->
#     {:result :stack :registers :instruction-count :valid
#     true :phase "execute"} or {:error true :message :phase}.
#   (blake3-hash data) -> {:hash hex :bytes :valid true
#     :phase "blake3"}; (ed25519-verify message signature
#     public-key) -> {:valid :error-code :phase "ed25519"}.
#   (get-status) -> {:wasm "ready" :wasm-module "initialized"}.
#   (expand expr-str) -> {:input :expansion :steps :safe true}.
#   (render-pattern pattern) -> art string or "".
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. WASM IS REAL, NOT A LOADER. The original imports
#      '../wasm/skclisp_crypto_wasm.js' — a path that does
#      not exist in the repo (the actual glue lived in
#      native/) — and returns {error NOT_READY} until the
#      async import succeeds. The Janet bridge calls K88
#      (BLAKE3) and K92 (Ed25519) directly; there is no
#      NOT_READY state and get-status always reports ready.
#  D2. SoulVM IS FULLY IMPLEMENTED (15 opcodes). The
#      original's switch implements only 9; JUMP/JIF/CAP/
#      CALL/ALLOC/LOAD throw "Unknown opcode" at runtime,
#      and STORE has no emoji mapping at all (there is no
#      STORE entry in EMOJI_OPCODES). The Janet VM
#      implements all 15 mapped opcodes: JUMP is a pc
#      assignment with a bounds trap; JIF pops the
#      condition and jumps when it is false (spec-faithful
#      — K19's JumpIf is inverted, see the test); CALL
#      pushes the return address on a call stack and jumps;
#      RET pops it (or halts at the top level); CAP checks
#      an injected caps table and traps 31 "capability
#      denied" when ungranted; ALLOC is a bump allocator
#      over the 1024-cell memory (pops the size, pushes the
#      base pointer, traps when the heap is exhausted);
#      LOAD pops an address and pushes the cell (traps out
#      of bounds). STORE is not an opcode in this VM at all.
#      The parser attaches an :operand only to PUSH, as
#      written; JUMP/JIF/CALL/CAP operands (:operand = the
#      target pc or the capability name) are fields on
#      hand-built instruction structs — the original never
#      defined a source syntax for them, since it never
#      executed those opcodes.
#  D3. TRAPS, NOT THROWS, AND NO SILENT NaN. The original
#      throws on unknown opcodes and silently produces NaN
#      on stack underflow (JS pop() of an empty array is
#      undefined). The Janet VM returns K10-style traps
#      ({:trap true :message ...}) on unknown opcodes,
#      underflow, bad jumps, capability denial, and heap
#      exhaustion. DIV is floor division as written; a
#      zero divisor yields inf/-inf/NaN exactly as the
#      original's Math.floor(a/b) does — no trap there.
#  D4. SP IS THE STACK LENGTH. The original's registers.SP
#      never moves (stays 0 — dead state). The Janet VM
#      reports SP as the current stack length after each
#      instruction.
#  D5. THE VM IS A VALUE. The original's SoulVM is a class
#      instance whose stack persists across execute() calls
#      on the same instance (executeEmojiScript creates a
#      fresh one per call, so nothing persists there). The
#      Janet VM is a plain table passed to soulvm-execute;
#      reusing the same table across calls persists the
#      stack, exactly like reusing the JS instance.
#  D6. STRINGS ARE NOT DISTINGUISHED. tokenizeLisp pushes a
#      string literal's bare content as a token, and
#      parseTokens treats it as a SYMBOL — string-ness is
#      lost. The Janet port keeps that behavior exactly.
#      An unterminated string runs to the end of the input
#      with no error, as written.
#  D7. parseLisp PARSES ONLY THE FIRST FORM. Trailing
#      tokens are ignored (parseTokens is called once at
#      pos 0 and the rest is never looked at). Kept as
#      written.
#  D8. `if` IS NOT SPECIAL. evaluateLisp has no special
#      forms: (if ...) throws "Unknown function: if", and
#      the arguments of every call are evaluated first —
#      including (quote x), whose builtin therefore receives
#      the evaluated argument. The reader form 'x is
#      different: eval-ast returns the inner AST node itself
#      for a :quote node. Both behaviors are kept exactly.
#  D9. eq IS STRUCTURAL ON TUPLES. JS === on two separately
#      built arrays is false (identity); Janet = on tuples
#      is structural. So (eq (list 1 2) (list 1 2)) is 'T'
#      here and 'nil' in JS. Numbers, strings, nil and
#      keywords compare the same in both.
#  D10. car OF AN EMPTY LIST IS nil. JS returns undefined
#       (lst[0] of []); Janet has no undefined, so it maps
#       to nil. The empty list () itself evaluates to nil,
#       and (car ()) is nil in both.
#  D11. THE EXPAND GENERIC PATH uses this file's own
#       parse-lisp (not SExprParser — K124's reader, a
#       different parser with different semantics). The 10
#       table entries are carried verbatim; _expandForm's
#       arithmetic and nullary-agent rewrites are ported
#       over the K121 AST.
#  D12. K85 (kernels/runtime/soulvm-runtime.janet) is NOT
#       imported: it is a different SoulVM (SoulIR
#       functions with gas, JIT and a capability ledger),
#       not this emoji-op stack VM. There is no shared
#       execution path to consolidate; the equivalence
#       section of the test covers K19 and K51 instead.

(import ../arithmetic/blake3 :as blake)
(import ../arithmetic/ed25519-verify :as ed)

# --- Part 1: Lisp tokenizer ---------------------------------------------------------

(defn- whitespace-byte? [b]
  # JS /\s/: space, tab, newline, vertical tab, form feed,
  # carriage return.
  (or (= b 32) (= b 9) (= b 10) (= b 11) (= b 12) (= b 13)))

(defn- token-char? [b]
  # A token continues while the byte is not whitespace, a
  # paren, a quote, or a semicolon (D6: '"' is NOT a
  # terminator inside a token run).
  (not (or (whitespace-byte? b)
           (= b 40) (= b 41) (= b 39) (= b 59))))

(defn tokenize-lisp [source]
  # -> tuple of token strings, exactly as written.
  (let [tokens @[]
        n (length source)]
    (var i 0)
    (while (< i n)
      (let [ch (get source i)]
        (cond
          (whitespace-byte? ch)
          (++ i)

          (or (= ch 40) (= ch 41))
          (do (array/push tokens (string/slice source i (+ i 1)))
              (++ i))

          (= ch 39)
          (do (array/push tokens "'")
              (++ i))

          (= ch 59)
          (while (and (< i n) (not= (get source i) 10))
            (++ i))

          (= ch 34)
          (let [buf @""]
            (++ i)
            (while (and (< i n) (not= (get source i) 34))
              (buffer/push-byte buf (get source i))
              (++ i))
            (++ i) # closing quote (or end of input — D6)
            (array/push tokens (string buf)))

          (let [start i]
            (while (and (< i n) (token-char? (get source i)))
              (++ i))
            (when (< start i)
              (array/push tokens (string/slice source start i)))))))
    (tuple ;tokens)))

# --- Part 2: Lisp parser ---------------------------------------------------------------

(defn- number-token? [tok]
  # /^-?\d+$/
  (and (> (length tok) 0)
       (let [s (if (= (get tok 0) 45) (string/slice tok 1) tok)]
         (and (> (length s) 0)
              (all (fn [b] (and (>= b 48) (<= b 57))) (string/bytes s))))))

(defn parse-tokens [tokens pos]
  # -> {:ast :pos} or {:error true :message}.
  (if (>= pos (length tokens))
    {:error true :message "Unexpected end of input"}
    (let [token (get tokens pos)]
      (cond
        (= token "(")
        (let [elements @[]]
          (var p (+ pos 1))
          (var err nil)
          (while (and (< p (length tokens))
                      (not= (get tokens p) ")")
                      (nil? err))
            (let [result (parse-tokens tokens p)]
              (if (result :error)
                (set err result)
                (do (array/push elements (result :ast))
                    (set p (result :pos))))))
          (cond
            (not (nil? err)) err
            (>= p (length tokens))
            {:error true :message "Unmatched opening parenthesis"}
            {:ast {:type :list :elements (tuple ;elements)} :pos (+ p 1)}))

        (= token ")")
        {:error true :message "Unexpected closing parenthesis"}

        (= token "'")
        (let [result (parse-tokens tokens (+ pos 1))]
          (if (result :error)
            result
            {:ast {:type :quote :value (result :ast)} :pos (result :pos)}))

        (number-token? token)
        {:ast {:type :number :value (scan-number token)} :pos (+ pos 1)}

        {:ast {:type :symbol :value token} :pos (+ pos 1)}))))

(defn parse-lisp [source]
  # D7: only the first form is parsed.
  (try
    (let [tokens (tokenize-lisp source)]
      (if (empty? tokens)
        {:error true :message "Empty input" :phase "tokenize"}
        (let [ast (parse-tokens tokens 0)]
          (if (ast :error)
            ast
            {:ast (ast :ast)
             :tokens (length tokens)
             :valid true
             :phase "parse"}))))
    ([e] {:error true :message (string e) :phase "parse"})))

(defn ast->string [ast]
  # Render an AST node back to source text (used by the
  # expand generic path, D11).
  (cond
    (= (ast :type) :number) (string (ast :value))
    (= (ast :type) :symbol) (ast :value)
    (= (ast :type) :quote) (string "'" (ast->string (ast :value)))
    (= (ast :type) :list)
    (string "(" (string/join (map ast->string (ast :elements)) " ") ")")
    (string ast)))

# --- Part 3: Lisp evaluator ---------------------------------------------------------------

(defn- lisp-list? [v]
  (or (tuple? v) (array? v)))

(defn- builtin-add [& args]
  (reduce + 0 args))

(defn- builtin-sub [& args]
  (if (empty? args)
    0
    (reduce - (first args) (slice args 1))))

(defn- builtin-mul [& args]
  (reduce * 1 args))

(defn- builtin-div [& args]
  (if (empty? args)
    0
    (reduce / (first args) (slice args 1))))

(defn- builtin-list [& args]
  (tuple ;args))

(defn- builtin-quote [x] x)

(defn- builtin-eq [a b]
  (if (= a b) "T" "nil"))

(defn- builtin-atom [x]
  # typeof null is 'object' in JS, so nil counts as an
  # object here (D8/D10).
  (if (or (nil? x) (lisp-list? x) (struct? x) (table? x))
    "nil"
    "T"))

(defn- builtin-null [x]
  (if (or (nil? x) (= x "nil")) "T" "nil"))

(defn- builtin-car [lst]
  (if (lisp-list? lst)
    (if (empty? lst) nil (first lst)) # D10: JS undefined -> nil
    nil))

(defn- builtin-cdr [lst]
  (if (lisp-list? lst)
    (slice lst 1)
    nil))

(defn- builtin-cons [x lst]
  (if (lisp-list? lst)
    (tuple x ;lst)
    (tuple x)))

(def builtin-functions
  {"+" builtin-add
   "-" builtin-sub
   "*" builtin-mul
   "/" builtin-div
   "list" builtin-list
   "quote" builtin-quote
   "eq" builtin-eq
   "atom" builtin-atom
   "null" builtin-null
   "car" builtin-car
   "cdr" builtin-cdr
   "cons" builtin-cons})

(defn eval-ast [ast env]
  # Throws on error (evaluate-lisp catches into {:error}).
  (cond
    (= (ast :type) :number)
    (ast :value)

    (= (ast :type) :symbol)
    (if (not (nil? (get env (ast :value))))
      (get env (ast :value))
      (error (string "Unbound symbol: " (ast :value))))

    (= (ast :type) :quote)
    (ast :value)

    (and (= (ast :type) :list) (> (length (ast :elements)) 0))
    (let [elements (ast :elements)
          head (first elements)
          args (slice elements 1)]
      (if (not= (head :type) :symbol)
        (error "First element of list must be a symbol")
        (let [fn-name (head :value)
              fn-impl (get builtin-functions fn-name)]
          (if (nil? fn-impl)
            (error (string "Unknown function: " fn-name))
            (apply fn-impl (map (fn [arg] (eval-ast arg env)) args))))))

    (and (= (ast :type) :list) (= (length (ast :elements)) 0))
    nil

    (error (string "Cannot evaluate: " (string/format "%j" ast)))))

(defn evaluate-lisp [ast &opt env]
  (default env @{})
  (try
    {:result (eval-ast ast env) :valid true :phase "evaluate"}
    ([e] {:error true :message (string e) :phase "evaluate"})))

(defn eval-lisp-source [source &opt env]
  # Convenience: parse then evaluate, in the JS
  # parseLisp -> evaluateLisp shape.
  (default env @{})
  (let [parsed (parse-lisp source)]
    (if (parsed :error)
      parsed
      (evaluate-lisp (parsed :ast) env))))

# --- Part 4: EmojiScript parser + SoulVM -----------------------------------------

# The 15-entry opcode map, in the original's order (order
# matters for prefix matching). STORE has no entry — D2.
(def emoji-opcodes
  [["🔢" :push]
   ["➕" :add]
   ["➖" :sub]
   ["✖️" :mul]
   ["➗" :div]
   ["🤝" :and]
   ["👐" :or]
   ["🌀" :xor]
   ["➡️" :jump]
   ["❓" :jif]
   ["↩️" :ret]
   ["🔑" :cap]
   ["⚡" :call]
   ["🏗️" :alloc]
   ["📤" :load]])

(defn- digit-byte? [b]
  (and (>= b 48) (<= b 57)))

(defn parse-emojiscript [source]
  # -> {:bytecode [...]} or {:error true :message :phase}.
  # PUSH reads digits immediately after the emoji, with no
  # whitespace skip, as written.
  (let [bytecode @[]
        n (length source)]
    (var i 0)
    (var err nil)
    (while (and (< i n) (nil? err))
      (let [ch (get source i)]
        (cond
          (whitespace-byte? ch)
          (++ i)

          (do
            (var found false)
            (each [emoji opcode] emoji-opcodes
              (when (and (not found)
                         (string/has-prefix? emoji (string/slice source i)))
                (set found true)
                (if (= opcode :push)
                  (do
                    (set i (+ i (length emoji)))
                    (let [start i]
                      (while (and (< i n) (digit-byte? (get source i)))
                        (++ i))
                      (if (= start i)
                        (set err {:error true
                                  :message "PUSH requires a number operand"
                                  :phase "parse"})
                        (array/push bytecode
                                    {:op :push
                                     :operand (scan-number
                                                (string/slice source start i))}))))
                  (do (array/push bytecode {:op opcode})
                      (set i (+ i (length emoji)))))))
            (when (not found)
              (set err {:error true
                        :message (string "Unknown emoji at position " i
                                         ": " (string/slice source i (+ i 1)))
                        :phase "parse"}))))))
    (if (nil? err)
      {:bytecode (tuple ;bytecode)}
      err)))

(def soulvm-memory-size 1024)

(defn make-soulvm []
  # D5: the VM is a plain table; reusing it across calls
  # persists the stack, like reusing the JS instance.
  @{:stack @[]
    :registers @{:ip 0 :sp 0}
    :memory (array/new-filled soulvm-memory-size 0)
    :call-stack @[]
    :heap-ptr 0
    :instruction-count 0})

(defn- vm-false? [v]
  # JS falsiness for the values this VM produces: false,
  # nil, numeric 0, and the empty string.
  (or (false? v) (nil? v)
      (and (number? v) (= v 0))
      (and (string? v) (= v ""))))

(defn- vm-pop [vm]
  (let [stack (vm :stack)]
    (if (empty? stack)
      (error "Stack underflow")
      (array/pop stack))))

(defn soulvm-execute [vm bytecode &opt caps]
  # -> {:stack :registers :instruction-count :halted?} or
  #    {:trap true :message :stack :instruction-count}.
  # D2/D3: all 15 opcodes implemented; traps, not throws.
  (default caps @{})
  (let [stack (vm :stack)
        registers (vm :registers)
        memory (vm :memory)
        call-stack (vm :call-stack)
        n (length bytecode)]
    (var instruction-count (vm :instruction-count))
    (var halted false)
    (var trap nil)
    (put registers :ip 0)
    (try
      (while (and (< (registers :ip) n) (not halted))
        (let [instr (get bytecode (registers :ip))
              op (instr :op)]
          (++ instruction-count)
          (cond
            (= op :push)
            (do (array/push stack (instr :operand))
                (put registers :ip (+ (registers :ip) 1)))

            (= op :add)
            (let [b (vm-pop vm) a (vm-pop vm)]
              (array/push stack (+ a b))
              (put registers :ip (+ (registers :ip) 1)))

            (= op :sub)
            (let [b (vm-pop vm) a (vm-pop vm)]
              (array/push stack (- a b))
              (put registers :ip (+ (registers :ip) 1)))

            (= op :mul)
            (let [b (vm-pop vm) a (vm-pop vm)]
              (array/push stack (* a b))
              (put registers :ip (+ (registers :ip) 1)))

            (= op :div)
            (let [divisor (vm-pop vm) a (vm-pop vm)]
              # Floor division, as written; a zero divisor
              # yields inf/-inf/NaN, no trap (D3).
              (array/push stack (math/floor (/ a divisor)))
              (put registers :ip (+ (registers :ip) 1)))

            (= op :and)
            (let [b (vm-pop vm) a (vm-pop vm)]
              (array/push stack (band a b))
              (put registers :ip (+ (registers :ip) 1)))

            (= op :or)
            (let [b (vm-pop vm) a (vm-pop vm)]
              (array/push stack (bor a b))
              (put registers :ip (+ (registers :ip) 1)))

            (= op :xor)
            (let [b (vm-pop vm) a (vm-pop vm)]
              (array/push stack (bxor a b))
              (put registers :ip (+ (registers :ip) 1)))

            (= op :jump)
            (let [target (instr :operand)]
              (if (or (nil? target) (< target 0) (>= target n))
                (error (string "Jump target out of range: " target))
                (put registers :ip target)))

            (= op :jif)
            (let [cond-value (vm-pop vm)
                  target (instr :operand)]
              (if (vm-false? cond-value)
                (if (or (nil? target) (< target 0) (>= target n))
                  (error (string "Jump target out of range: " target))
                  (put registers :ip target))
                (put registers :ip (+ (registers :ip) 1))))

            (= op :ret)
            (if (empty? call-stack)
              (set halted true)
              (put registers :ip (array/pop call-stack)))

            (= op :cap)
            (let [cap-name (instr :operand)]
              (if (get caps cap-name)
                (put registers :ip (+ (registers :ip) 1))
                (error "capability denied")))

            (= op :call)
            (let [target (instr :operand)]
              (if (or (nil? target) (< target 0) (>= target n))
                (error (string "Call target out of range: " target))
                (do (array/push call-stack (+ (registers :ip) 1))
                    (put registers :ip target))))

            (= op :alloc)
            (let [size (vm-pop vm)]
              (if (or (< size 0)
                      (> (+ (vm :heap-ptr) size) soulvm-memory-size))
                (error "Heap exhausted")
                (do (array/push stack (vm :heap-ptr))
                    (put vm :heap-ptr (+ (vm :heap-ptr) size))
                    (put registers :ip (+ (registers :ip) 1)))))

            (= op :load)
            (let [addr (vm-pop vm)]
              (if (or (< addr 0) (>= addr soulvm-memory-size))
                (error (string "Memory address out of range: " addr))
                (do (array/push stack (get memory addr))
                    (put registers :ip (+ (registers :ip) 1)))))

            (error (string "Unknown opcode: " op))))
        # D4: SP is the stack length.
        (put registers :sp (length stack)))
      ([e]
        (set trap (string e))))
    (put vm :instruction-count instruction-count)
    (if (nil? trap)
      {:stack (tuple ;stack)
       :registers {:ip (registers :ip) :sp (registers :sp)}
       :instruction-count instruction-count
       :halted? halted}
      {:trap true
       :message trap
       :stack (tuple ;stack)
       :instruction-count instruction-count})))

(defn execute-emojiscript [source &opt caps]
  # Mirrors executeEmojiScript's return shape.
  (default caps @{})
  (try
    (let [parsed (parse-emojiscript source)]
      (if (parsed :error)
        parsed
        (let [vm (make-soulvm)
              result (soulvm-execute vm (parsed :bytecode) caps)]
          (if (result :trap)
            {:error true :message (result :message) :phase "execute"}
            {:result (if (empty? (result :stack))
                       nil
                       (last (result :stack)))
             :stack (result :stack)
             :registers (result :registers)
             :instruction-count (result :instruction-count)
             :valid true
             :phase "execute"}))))
    ([e] {:error true :message (string e) :phase "execute"})))

# --- Part 5: WASM crypto bridge (real: K88/K92) -----------------------------------------

(defn get-status []
  # D1: no async loader exists here; the crypto modules are
  # linked in, so the runtime is always ready.
  {:wasm "ready" :wasm-module "initialized"})

(defn blake3-hash [data]
  # data: a string or a byte string. Returns the hex hash
  # and the raw bytes, as the original did.
  (let [bytes (if (string? data) data (string data))
        hex (blake/blake3-hex bytes)]
    {:hash hex
     :bytes (tuple ;(string/bytes (ed/hex->bytes hex)))
     :valid true
     :phase "blake3"}))

(defn ed25519-verify [message signature public-key]
  # message/signature/public-key: strings or byte strings.
  (let [msg (if (string? message) message (string message))
        sig (if (string? signature) signature (string signature))
        pk (if (string? public-key) public-key (string public-key))
        result (ed/ed25519-verify msg sig pk)]
    {:valid (result :valid)
     :error-code (result :error-code)
     :phase "ed25519"}))

# --- Part 6: LispExpand ---------------------------------------------------------------------

# The 10-entry table, verbatim (the '(agent trust audit)'
# expansion is 5 lines, so its steps count is 5).
(def expand-table
  {"(agent trust audit)"
   (string/join
     ["(progn"
      "  (let ((agent-state (agent-status)))"
      "    (let ((trust-score (trust-score)))"
      "      (let ((audit-data (audit-log)))"
      "        (list agent-state trust-score audit-data)))))"]
     "\n")
   "(agent status)" "(agent-status)"
   "(trust score)" "(trust-score)"
   "(seal state)" "(seal-state)"
   "(vault count)" "(woz-vault-count)"
   "(boot system)" "(boot)"
   "(run debate topic)" "(debate topic)"
   "(export snapshot)" "(export-snapshot)"
   "(draw agent)" "(draw-agent)"
   "(eval expr)" "(eval expr)"})

(def expand-nullary-agents
  ["agent-status" "trust-score" "seal-state"
   "woz-vault-count" "draw-agent"])

(defn- expand-form [form-ast]
  # The generic path of LispExpand._expandForm, over the
  # K121 AST (D11).
  (if (or (not= (form-ast :type) :list)
          (empty? (form-ast :elements)))
    (ast->string form-ast)
    (let [elements (form-ast :elements)
          op (first elements)]
      (if (not= (op :type) :symbol)
        (ast->string form-ast)
        (let [op-name (op :value)
              args (slice elements 1)]
          (cond
            (or (= op-name "+") (= op-name "-")
                (= op-name "*") (= op-name "/"))
            (string "(calc " op-name " "
                    (string/join (map ast->string args) " ") ")")

            (not (nil? (index-of op-name expand-nullary-agents)))
            (string "(" op-name ")")

            (ast->string form-ast)))))))

(defn expand [expr-str]
  (let [key (string/ascii-lower (string/trim expr-str))
        hit (get expand-table key)]
    (if (not (nil? hit))
      {:input expr-str
       :expansion hit
       :steps (length (string/split "\n" hit))
       :safe true}
      (let [parsed (parse-lisp expr-str)]
        (if (parsed :error)
          {:input expr-str :expansion expr-str :steps 1 :safe true}
          {:input expr-str
           :expansion (expand-form (parsed :ast))
           :steps 1
           :safe true})))))

(defn render-expand [r]
  # LispExpand.render's box formatter, verbatim.
  (string/join
    ["╔══════════════════════════════════════════════════════════╗"
     "║  LISP EXPAND                                            ║"
     "╠══════════════════════════════════════════════════════════╣"
     (string "║  INPUT:     " (string/format "%-45s" (r :input)) "║")
     (string "║  EXPANSION: " (string/format "%-45s"
                                             (string/slice (r :expansion) 0
                                                           (min 45 (length (r :expansion))))) "║")
     (string "║  STEPS:     " (string/format "%-45s" (string (r :steps))) "║")
     (string "║  SAFE:      " (string/format "%-45s" (string (r :safe))) "║")
     "╚══════════════════════════════════════════════════════════╝"]
    "\n"))

# --- Part 7: LispPatterns --------------------------------------------------------------------

(def agent-art
  (string/join
    [""
     "      .---."
     "     /     \\      [LISP AGENT: AWAKE]"
     "    | () () |     [TRUST: VERIFIED]"
     "     \\  ^  /      [ADA CONTRACT: ALLOWED]"
     "      |||||       [WOZ VAULT: ONLINE]"
     ""]
    "\n"))

(def vault-art
  (string/join
    [""
     "    ╔══════════════════════╗"
     "    ║  WOZ VAULT (LISP)    ║"
     "    ╠══════════════════════╣"
     "    ║  Local-first memory   ║"
     "    ║  Append-only log      ║"
     "    ║  SHA-256 sealed       ║"
     "    ╚══════════════════════╝"
     ""]
    "\n"))

(def seal-art
  (string/join
    [""
     "    ╔══════════════════════╗"
     "    ║  SEAL STATE           ║"
     "    ╠══════════════════════╣"
     "    ║  SHA-256 (Web Crypto) ║"
     "    ║  Integrity: VERIFIED  ║"
     "    ╚══════════════════════╝"
     ""]
    "\n"))

(defn render-pattern [pattern]
  (cond
    (= pattern "agentArt") agent-art
    (= pattern "vaultArt") vault-art
    (= pattern "sealArt") seal-art
    ""))
