# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-repl-dispatch.janet — reference
# equivalence tests for K35 (repl-dispatch.janet).
#
# References:
#  R1 — src/snapkitty/lisp/cli/repl.cljs: the 18-command
#       table and help strings; eval-input's three-way
#       routing (leading "(" -> command, contains 🔢 ->
#       EmojiScript, else bare Lisp); history recorded
#       for parsed commands only; :kb:assert defaults
#       (confidence 0.9, priority 50); :jit:status
#       constant; unknown commands -> "Unknown command: …".
#  R2 — audit/kernels.md K35: no tests in scope, only
#       the in-file print-based smoke test.
#
# Evaluation is stubbed: every handler is a small fn
# recording its args, so the tests assert dispatch, not
# evaluation.
#
# Run: janet test-repl-dispatch.janet
#      (from kernels/runtime/).

(import ./repl-dispatch :as r)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# Stub deps: each handler echoes its call.
(def stub-deps
  {:read (fn [src] {:read src})
   :compile (fn [form] {:compiled form})
   :eval (fn [form] {:evaled form})
   :eval-form (fn [form] {:evaled form})
   :emoji-info (fn [] {:info "emoji-ref"})
   :emoji-compile (fn [src] {:bytecode src})
   :emoji-exec (fn [src] {:result 42 :source src})
   :jit-compile (fn [src cert] {:jit src :cert cert})
   :kb-query (fn [v] {:found true :value v})
   :kb-assert (fn [v s c p] {:asserted [v s c p]})
   :kb-disambiguate (fn [c ctx] {:concept c :ctx ctx})
   :crypto-blake3 (fn [p d] {:blake3 [p d]})
   :crypto-ed25519 (fn [m s k] {:ed25519 [m s k]})})

(defn main [& args]
  # --- the reader ---
  (check "read-command-form" (r/read-forms "(read \"(+ 1 2)\")")
         [[:read "(+ 1 2)"]])
  (check "read-nested" (r/read-forms "(eval (+ 1 2))")
         [[:eval [:+ 1 2]]])
  (check "read-numbers" (r/read-forms "(kb:assert :v :s 0.9 50)")
         [[:kb:assert :v :s 0.9 50]])
  (check "read-empty" (r/read-forms "") [])
  (check "read-two-forms" (r/read-forms "(a) (b)")
         [[:a] [:b]])

  # --- parse-command ---
  (check "parse-basic" (r/parse-command "(read \"(+ 1 2)\")")
         {:command :read :args ["(+ 1 2)"]})
  (check "parse-multi-arg" (r/parse-command "(kb:assert :v :s 0.9 50)")
         {:command :kb:assert :args [:v :s 0.9 50]})
  (check "parse-no-args" (r/parse-command "(history)")
         {:command :history :args []})
  (check "parse-not-a-command" (r/parse-command "hello")
         {:error "Not a command"})
  (check "parse-unbalanced" (r/parse-command "(read \"x\"")
         {:error "Unbalanced parens"})

  # --- execute-command: every command dispatches ---
  (let [ctx (r/make-repl-context)]
    (check "exec-read" (r/execute-command ctx :read ["src"] stub-deps)
           {:read "src"})
    (check "exec-compile" (r/execute-command ctx :compile [[:+ 1 2]] stub-deps)
           {:compiled [:+ 1 2]})
    (check "exec-eval" (r/execute-command ctx :eval [42] stub-deps)
           {:evaled 42})
    (check "exec-emoji-info" (r/execute-command ctx :emoji:info [] stub-deps)
           {:info "emoji-ref"})
    (check "exec-emoji-compile"
           (r/execute-command ctx :emoji:compile ["🔢6"] stub-deps)
           {:bytecode "🔢6"})
    (check "exec-emoji-exec"
           (r/execute-command ctx :emoji:exec ["🔢6"] stub-deps)
           {:result 42 :source "🔢6"})
    (check "exec-jit-compile"
           (r/execute-command ctx :jit:compile ["src" "cert"] stub-deps)
           {:jit "src" :cert "cert"})
    (check "exec-jit-status" (r/execute-command ctx :jit:status [] stub-deps)
           {:status "JIT ready" :target "x86_64"})
    (check "exec-kb-query" (r/execute-command ctx :kb:query [:v] stub-deps)
           {:found true :value :v})
    (check "exec-kb-assert-full"
           (r/execute-command ctx :kb:assert [:v :s 0.9 50] stub-deps)
           {:asserted [:v :s 0.9 50]})
    (check "exec-kb-assert-defaults"
           (r/execute-command ctx :kb:assert [:v :s] stub-deps)
           {:asserted [:v :s 0.9 50]})
    (check "exec-kb-assert-partial-default"
           (r/execute-command ctx :kb:assert [:v :s 0.7] stub-deps)
           {:asserted [:v :s 0.7 50]})
    (check "exec-kb-disambiguate"
           (r/execute-command ctx :kb:disambiguate [:bank :ctx] stub-deps)
           {:concept :bank :ctx :ctx})
    (check "exec-crypto-blake3"
           (r/execute-command ctx :crypto:blake3 ["p" "d"] stub-deps)
           {:blake3 ["p" "d"]})
    (check "exec-crypto-ed25519"
           (r/execute-command ctx :crypto:ed25519 ["m" "s" "k"] stub-deps)
           {:ed25519 ["m" "s" "k"]})
    (check "exec-help" (r/execute-command ctx :help [] stub-deps)
           r/repl-commands)
    (check "exec-history-empty" (r/execute-command ctx :history [] stub-deps)
           [])
    (check "exec-unknown" (r/execute-command ctx :nope [] stub-deps)
           {:error "Unknown command: nope"})
    (check "exec-missing-handler"
           (r/execute-command ctx :read ["x"] {})
           {:error "Missing handler: :read"}))
  (check "help-has-17-commands" (length r/repl-commands) 17)
  (check "help-read-string"
         (r/repl-commands :read) "(read <source>) — Parse LISP code")

  # --- eval-input routing (R1) ---
  (let [ctx (r/make-repl-context)]
    (check "eval-command"
           (r/eval-input ctx "(read \"(+ 1 2)\")" stub-deps)
           {:read "(+ 1 2)"})
    (check "history-after-command" (r/repl-history ctx)
           [{:input "(read \"(+ 1 2)\")" :result {:read "(+ 1 2)"}}])
    (check "eval-unknown-command-recorded"
           (r/eval-input ctx "(nope 1)" stub-deps)
           {:error "Unknown command: nope"})
    (check "history-records-unknown-too" (length (r/repl-history ctx)) 2)
    (check "eval-parse-error-not-recorded"
           (r/eval-input ctx "(read \"x\"" stub-deps)
           {:error "Unbalanced parens"})
    (check "history-still-2" (length (r/repl-history ctx)) 2)
    (check "eval-emoji-not-recorded"
           (r/eval-input ctx "🔢6 🔢7 ✖️ ↩️" stub-deps)
           {:result 42 :source "🔢6 🔢7 ✖️ ↩️"})
    (check "history-still-2-after-emoji" (length (r/repl-history ctx)) 2)
    (check "eval-bare-lisp"
           (r/eval-input ctx "42" stub-deps)
           {:evaled 42})
    (check "history-still-2-after-bare" (length (r/repl-history ctx)) 2)
    (check "eval-empty" (r/eval-input ctx "   " stub-deps)
           {:error "Empty input"})
    (check "eval-history-command"
           (r/eval-input ctx "(history)" stub-deps)
           [{:input "(read \"(+ 1 2)\")" :result {:read "(+ 1 2)"}}
            {:input "(nope 1)" :result {:error "Unknown command: nope"}}])
    (check "eval-clear"
           (r/eval-input ctx "(clear)" stub-deps)
           {:status "history cleared"})
    (check "history-after-clear-has-only-clear"
           (r/repl-history ctx)
           [{:input "(clear)" :result {:status "history cleared"}}])
    (check "eval-help"
           (r/eval-input ctx "(help)" stub-deps)
           r/repl-commands))
  # Leading whitespace before a command still routes as a command.
  (let [ctx (r/make-repl-context)]
    (check "eval-leading-ws"
           (r/eval-input ctx "  (jit:status)" stub-deps)
           {:status "JIT ready" :target "x86_64"})
    (check "history-trims-input" (r/repl-history ctx)
           [{:input "(jit:status)" :result {:status "JIT ready"
                                            :target "x86_64"}}]))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
