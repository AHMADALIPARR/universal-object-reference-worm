# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: History contains exactly the successfully parsed paren commands in arrival order, with parse errors, EmojiScript, and bare Lisp never recorded, and :clear leaves only its own entry.

# kernels/runtime/repl-dispatch.janet — K35: REPL command
# dispatch + history.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/cli/repl.cljs
#     (parse-command / execute-command / eval-input /
#      repl-commands / repl-context)
# See audit/kernels.md K35 and the 13-point analysis there.
#
# Only the DISPATCH logic is translated here. Evaluation
# is injected as function arguments — the Lisp evaluator
# is K1/K51's, not re-implemented here. The same applies
# to the EmojiScript compiler/executor, the JIT pipeline,
# the knowledge layer, and the WASM crypto calls: each is
# a `deps` fn.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Command forms are parsed by a minimal s-expression
#      reader in this file (parens, quoted strings,
#      numbers, symbols). The original uses the full
#      bridge reader; the dispatch only needs the command
#      keyword and its args. Symbols parse to keywords,
#      numbers to numbers, quoted strings to strings,
#      nested lists to tuples.
#  D2. `eval-input` routing is preserved exactly:
#      input starting with "(" is a command (parsed,
#      executed, and recorded in history); input
#      containing 🔢 is EmojiScript (executed, NOT
#      recorded); anything else is bare Lisp (read, then
#      the first form is evaluated, NOT recorded).
#  D3. History records {:input :result} for parsed
#      commands only — including unknown-command errors
#      (the original records any result after a successful
#      parse). Parse errors are NOT recorded. `:clear`
#      empties the history and its own result is then
#      recorded as the single entry, as in the original.
#  D4. `:kb:assert` defaults: confidence 0.9, priority 50
#      (the original's `(nth args 2 0.9)` / `(nth args 3
#      50)`).
#  D5. `:jit:status` is the constant {:status "JIT ready"
#      :target "x86_64"}; `:help` returns the full
#      17-command help map, with the original's exact
#      strings.

# --- the 17-command help map (exact strings) ---
# (The audit says 18, but the source lists 17: 3 Lisp +
# 3 EmojiScript + 2 JIT + 3 knowledge + 2 crypto + 4
# system. The map below is the source's exact 17.)

(def repl-commands
  {:read "(read <source>) — Parse LISP code"
   :compile "(compile <form>) — Compile to semantic graph"
   :eval "(eval <form>) — Evaluate form"
   :emoji:info "(emoji:info) — Show emoji instruction reference"
   :emoji:compile "(emoji:compile <source>) — Compile EmojiScript to bytecode"
   :emoji:exec "(emoji:exec <source>) — Execute EmojiScript"
   :jit:compile "(jit:compile <source> <proof-cert>) — Compile with JIT"
   :jit:status "(jit:status) — Show JIT compilation stats"
   :kb:query "(kb:query <value>) — Query belief base"
   :kb:assert "(kb:assert <value> <source> <confidence>) — Assert belief"
   :kb:disambiguate "(kb:disambiguate <concept> <context>) — Find senses"
   :crypto:blake3 "(crypto:blake3 <payload> <digest>) — Verify Blake3"
   :crypto:ed25519 "(crypto:ed25519 <msg> <sig> <pk>) — Verify Ed25519"
   :help "(help) — Show this list"
   :history "(history) — Show command history"
   :clear "(clear) — Clear history"
   :exit "(exit) — Exit REPL"})

(defn make-repl-context []
  @{:history @[]
    :variables @{}
    :loaded-files @[]
    :proof-certs @{}
    :wasm-ready? false})

(defn repl-history [ctx]
  (tuple ;(ctx :history)))

# --- minimal s-expression reader (D1) ---

(defn make-reader [s]
  @{:s s :i 0})

(defn reader-peek [r]
  (get (r :s) (r :i)))

(defn reader-next [r]
  (let [c (reader-peek r)]
    (put r :i (+ (r :i) 1))
    c))

(defn reader-skip-ws [r]
  (while (and (< (r :i) (length (r :s)))
              (index-of (reader-peek r) [32 9 10 13]))
    (reader-next r)))

(defn reader-read-string [r]
  # Opening quote already consumed.
  (let [out @""]
    (var done false)
    (while (not done)
      (let [c (reader-next r)]
        (cond
          (nil? c) (error "Unterminated string")
          (= c 34) (set done true)
          (= c 92)
          (let [e (reader-next r)]
            (cond
              (= e 34) (buffer/push-byte out 34)
              (= e 92) (buffer/push-byte out 92)
              (= e 110) (buffer/push-byte out 10)
              (= e 116) (buffer/push-byte out 9)
              (buffer/push-byte out e)))
          (buffer/push-byte out c))))
    (string out)))

(defn reader-read-atom [r]
  (let [start (r :i)]
    (while (and (< (r :i) (length (r :s)))
                (not (index-of (reader-peek r) [32 9 10 13 40 41])))
      (reader-next r))
    (let [tok (slice (r :s) start (r :i))
          num (scan-number tok)]
      (if (and (not (nil? num))
               (= (string num) tok))
        num
        # A leading ":" is the keyword marker, not part of
        # the name: (keyword ":v") would give ::v.
        (keyword (if (string/has-prefix? ":" tok)
                   (slice tok 1)
                   tok))))))

(defn reader-read-form [r]
  (reader-skip-ws r)
  (let [c (reader-peek r)]
    (cond
      (nil? c) (error "Unexpected end of input")
      (= c 40) # (
      (do
        (reader-next r)
        (let [items @[]]
          (var done false)
          (while (not done)
            (reader-skip-ws r)
            (let [n (reader-peek r)]
              (cond
                (nil? n) (error "Unbalanced parens")
                (= n 41) (do (reader-next r) (set done true))
                (array/push items (reader-read-form r)))))
          (tuple ;items)))
      (= c 41) (error "Unexpected )")
      (= c 34) (do (reader-next r) (reader-read-string r))
      (reader-read-atom r))))

(defn read-forms [input]
  # All top-level forms in the input, as a tuple.
  (let [r (make-reader input)
        forms @[]]
    (var done false)
    (while (not done)
      (reader-skip-ws r)
      (if (>= (r :i) (length (r :s)))
        (set done true)
        (array/push forms (reader-read-form r))))
    (tuple ;forms)))

# --- command parsing ---

(defn parse-command [input]
  # Returns {:command :args} or {:error ...}.
  (let [[ok forms] (protect (read-forms input))]
    (if (not ok)
      {:error (string forms)}
      (if (or (empty? forms) (not (tuple? (get forms 0))))
        {:error "Not a command"}
        {:command (get (get forms 0) 0)
         :args (tuple ;(slice (get forms 0) 1))}))))

# --- command execution ---

(defn nth-arg [args i dflt]
  (if (< i (length args)) (get args i) dflt))

(defn execute-command [ctx command args deps]
  # deps: handler fns keyed by command keyword (see D5
  # for the pure commands). A missing handler is an error,
  # not a crash.
  (let [handler (fn [k] (get deps k))]
    (cond
      (= command :read)
      (if (handler :read) ((handler :read) (get args 0))
        {:error "Missing handler: :read"})
      (= command :compile)
      (if (handler :compile) ((handler :compile) (get args 0))
        {:error "Missing handler: :compile"})
      (= command :eval)
      (if (handler :eval) ((handler :eval) (get args 0))
        {:error "Missing handler: :eval"})
      (= command :emoji:info)
      (if (handler :emoji-info) ((handler :emoji-info))
        {:error "Missing handler: :emoji-info"})
      (= command :emoji:compile)
      (if (handler :emoji-compile)
        ((handler :emoji-compile) (get args 0))
        {:error "Missing handler: :emoji-compile"})
      (= command :emoji:exec)
      (if (handler :emoji-exec) ((handler :emoji-exec) (get args 0))
        {:error "Missing handler: :emoji-exec"})
      (= command :jit:compile)
      (if (handler :jit-compile)
        ((handler :jit-compile) (get args 0) (get args 1))
        {:error "Missing handler: :jit-compile"})
      (= command :jit:status)
      {:status "JIT ready" :target "x86_64"}
      (= command :kb:query)
      (if (handler :kb-query) ((handler :kb-query) (get args 0))
        {:error "Missing handler: :kb-query"})
      (= command :kb:assert)
      (if (handler :kb-assert)
        ((handler :kb-assert) (get args 0) (get args 1)
                              (nth-arg args 2 0.9) (nth-arg args 3 50))
        {:error "Missing handler: :kb-assert"})
      (= command :kb:disambiguate)
      (if (handler :kb-disambiguate)
        ((handler :kb-disambiguate) (get args 0) (get args 1))
        {:error "Missing handler: :kb-disambiguate"})
      (= command :crypto:blake3)
      (if (handler :crypto-blake3)
        ((handler :crypto-blake3) (get args 0) (get args 1))
        {:error "Missing handler: :crypto-blake3"})
      (= command :crypto:ed25519)
      (if (handler :crypto-ed25519)
        ((handler :crypto-ed25519) (get args 0) (get args 1)
                                   (nth-arg args 2 nil))
        {:error "Missing handler: :crypto-ed25519"})
      (= command :help)
      repl-commands
      (= command :history)
      (repl-history ctx)
      (= command :clear)
      (do (put ctx :history @[])
          {:status "history cleared"})
      {:error (string "Unknown command: " command)})))

# --- input routing ---

(defn eval-input [ctx input deps]
  # deps: the execute-command handlers, plus :read-lisp
  # (string -> forms tuple or {:error ...}) and
  # :eval-form (form -> result) for bare Lisp input, and
  # :emoji-exec for EmojiScript input.
  (let [trimmed (string/trim input)]
    (cond
      (empty? trimmed)
      {:error "Empty input"}
      (string/has-prefix? "(" trimmed)
      (let [parsed (parse-command trimmed)]
        (if (parsed :error)
          parsed
          (let [result (execute-command ctx (parsed :command)
                                        (parsed :args) deps)]
            (array/push (ctx :history)
                        {:input trimmed :result result})
            result)))
      (not (nil? (string/find "🔢" trimmed)))
      (if (deps :emoji-exec)
        ((deps :emoji-exec) trimmed)
        {:error "Missing handler: :emoji-exec"})
      true
      (let [[ok forms] (protect (read-forms trimmed))]
        (if (not ok)
          {:error (string forms)}
          (if (empty? forms)
            {:error "Empty input"}
            (if (deps :eval-form)
              ((deps :eval-form) (get forms 0))
              {:error "Missing handler: :eval-form"})))))))
