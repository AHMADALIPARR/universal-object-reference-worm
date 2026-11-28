# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Test for K121 soulvm-evaluator: the sovereign-runtime
# evaluator (JS Lisp + EmojiScript SoulVM) plus the
# lisp-expand and lisp-patterns companions.
# Equivalence sections: K19 (emojiscript-vm) and K51
# (lisp-machine-rs) on shared vectors.

(import ./soulvm-evaluator :as k121)
(import ./emojiscript-vm :as k19)
(import ./lisp-machine-rs :as k51)
(import ../arithmetic/blake3 :as blake)
(import ../arithmetic/ed25519-verify :as ed)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got: " (string/format "%j" got)
               " want: " (string/format "%j" want)))))

(defn check-err [name f want-substr]
  (let [res (try (do (f) nil) ([e] (string e)))]
    (if (and (string? res)
             (not (nil? (string/find want-substr res))))
      (++ passed)
      (do (++ failed)
          (print "FAIL " name " got: " (string/format "%j" res)
                 " want error containing: " want-substr)))))

(defn check-true [name v]
  (if v
    (++ passed)
    (do (++ failed) (print "FAIL " name " got false/nil"))))

(defn to-int [v]
  (if (= (type v) :core/s64) (scan-number (string v)) v))

(defn k51-plain [word]
  # K51 tagged words -> plain values.
  (cond
    (= (word :tag) :int) (to-int (word :val))
    (= (word :tag) :bool) (word :val)
    (= (word :tag) :nil) nil
    (word :val)))

(defn k51-eval [src]
  (let [m (k51/make-rs-machine)]
    (k51-plain (k51/rs-eval-str m src))))

(defn k121-eval [src]
  (let [r (k121/eval-lisp-source src)]
    (if (r :error) r (r :result))))

# --- Part 1: tokenizer --------------------------------------------------------

(check "tok-basic"
  (k121/tokenize-lisp "(+ 1 2)") ["(" "+" "1" "2" ")"])
(check "tok-quote"
  (k121/tokenize-lisp "'x") ["'" "x"])
(check "tok-comment"
  (k121/tokenize-lisp "; comment\n(+ 1 2)") ["(" "+" "1" "2" ")"])
(check "tok-string-loses-ness"
  (k121/tokenize-lisp "\"hello\" x") ["hello" "x"])
(check "tok-unterminated-string"
  (k121/tokenize-lisp "\"unterminated") ["unterminated"])
(check "tok-whitespace"
  (k121/tokenize-lisp "  (  a   b )  ") ["(" "a" "b" ")"])
(check "tok-empty" (k121/tokenize-lisp "") [])
(check "tok-numbers"
  (k121/tokenize-lisp "-5 1.5") ["-5" "1.5"])

# --- Part 2: parser -----------------------------------------------------------

(let [r (k121/parse-lisp "(+ 1 2)")]
  (check "parse-list-type" ((r :ast) :type) :list)
  (check "parse-list-len" (length ((r :ast) :elements)) 3)
  (check "parse-valid" (r :valid) true)
  (check "parse-tokens" (r :tokens) 5))
(check "parse-number" ((k121/parse-lisp "42") :ast)
  {:type :number :value 42})
(check "parse-negative" (((k121/parse-lisp "-5") :ast) :value) -5)
(check "parse-quote"
  ((k121/parse-lisp "'x") :ast)
  {:type :quote :value {:type :symbol :value "x"}})
(check "parse-empty-list" ((k121/parse-lisp "()") :ast)
  {:type :list :elements []})
(check "parse-empty-input" (k121/parse-lisp "")
  {:error true :message "Empty input" :phase "tokenize"})
(check "parse-unmatched" (k121/parse-lisp "(+ 1")
  {:error true :message "Unmatched opening parenthesis"})
(check "parse-unexpected-close" (k121/parse-lisp ")")
  {:error true :message "Unexpected closing parenthesis"})
(let [r (k121/parse-lisp "(+ 1 2) (+ 3 4)")]
  (check "parse-first-form-only" (r :tokens) 10)
  (check "parse-first-form-ast" (r :ast)
    {:type :list
     :elements [{:type :symbol :value "+"}
                {:type :number :value 1}
                {:type :number :value 2}]}))
(check "parse-tokens-eof" (k121/parse-tokens [] 0)
  {:error true :message "Unexpected end of input"})

# --- Part 3: evaluator ---------------------------------------------------------

(check "eval-add" (k121-eval "(+ 1 2)") 3)
(check "eval-add-empty" (k121-eval "(+)") 0)
(check "eval-sub" (k121-eval "(- 10 3 2)") 5)
(check "eval-sub-one" (k121-eval "(- 5)") 5)
(check "eval-sub-empty" (k121-eval "(-)") 0)
(check "eval-mul" (k121-eval "(* 2 3 4)") 24)
(check "eval-mul-empty" (k121-eval "(*)") 1)
(check "eval-div" (k121-eval "(/ 8 2)") 4)
(check "eval-div-one" (k121-eval "(/ 5)") 5)
(check "eval-div-empty" (k121-eval "(/)") 0)
(check "eval-div-by-zero" (k121-eval "(/ 1 0)") math/inf)
(check-true "eval-div-zero-zero-is-nan"
  (let [v (k121-eval "(/ 0 0)")] (not= v v)))
(check "eval-list" (k121-eval "(list 1 2 3)") [1 2 3])
(check "eval-list-empty" (k121-eval "(list)") [])
(check "eval-car" (k121-eval "(car (cons 1 (list 2)))") 1)
(check "eval-cdr" (k121-eval "(cdr (cons 1 (list 2)))") [2])
(check "eval-cons-drops-nonlist" (k121-eval "(cons 1 2)") [1])
(check "eval-car-empty-list" (k121-eval "(car (list))") nil)
(check "eval-eq-t" (k121-eval "(eq 1 1)") "T")
(check "eval-eq-nil" (k121-eval "(eq 1 2)") "nil")
(check "eval-eq-structural-lists"
  ((get k121/builtin-functions "eq") [1 2] [1 2]) "T")
(check "eval-atom-number" (k121-eval "(atom 5)") "T")
(check "eval-atom-list" (k121-eval "(atom (list 1))") "nil")
(check "eval-atom-empty-list" (k121-eval "(atom ())") "nil")
(check "eval-null-empty" (k121-eval "(null ())") "T")
(check "eval-null-list" (k121-eval "(null (list 1))") "nil")
(check "eval-null-string-nil"
  ((get k121/builtin-functions "null") "nil") "T")
(check "eval-if-not-special" (k121-eval "(if 1 2 3)")
  {:error true :message "Unknown function: if" :phase "evaluate"})
(check "eval-unbound" (k121-eval "x")
  {:error true :message "Unbound symbol: x" :phase "evaluate"})
(check "eval-first-not-symbol" (k121-eval "(1 2)")
  {:error true :message "First element of list must be a symbol"
   :phase "evaluate"})
(check "eval-env" (k121/eval-lisp-source "(+ x 1)" @{"x" 41})
  {:result 42 :valid true :phase "evaluate"})
(check "eval-reader-quote-returns-ast" (k121-eval "'5")
  {:type :number :value 5})
(check "eval-quote-builtin" (k121-eval "(quote 5)") 5)
(check "eval-empty-list" (k121-eval "()") nil)

# --- Part 4: EmojiScript parser ----------------------------------------------

(check "emoji-parse-add"
  (k121/parse-emojiscript "🔢7🔢3➕")
  {:bytecode [{:op :push :operand 7}
              {:op :push :operand 3}
              {:op :add}]})
(check "emoji-parse-push-space-errors"
  # The original reads digits IMMEDIATELY after the emoji,
  # with no whitespace skip — "🔢 7" errors, as written.
  (k121/parse-emojiscript "🔢 7")
  {:error true :message "PUSH requires a number operand" :phase "parse"})
(check "emoji-parse-all-15"
  (k121/parse-emojiscript "🔢1➕➖✖️➗🤝👐🌀➡️❓↩️🔑⚡🏗️📤")
  {:bytecode [{:op :push :operand 1} {:op :add} {:op :sub}
              {:op :mul} {:op :div} {:op :and} {:op :or} {:op :xor}
              {:op :jump} {:op :jif} {:op :ret} {:op :cap}
              {:op :call} {:op :alloc} {:op :load}]})
(check "emoji-parse-push-no-number" (k121/parse-emojiscript "🔢 ")
  {:error true :message "PUSH requires a number operand" :phase "parse"})
(check "emoji-parse-push-no-digit" (k121/parse-emojiscript "🔢x")
  {:error true :message "PUSH requires a number operand" :phase "parse"})
(check "emoji-parse-unknown" (k121/parse-emojiscript "?")
  {:error true :message "Unknown emoji at position 0: ?" :phase "parse"})
(check "emoji-parse-push-no-space" (k121/parse-emojiscript "🔢7")
  {:bytecode [{:op :push :operand 7}]})
(check "emoji-parse-empty" (k121/parse-emojiscript "")
  {:bytecode []})

# --- Part 5: SoulVM ------------------------------------------------------------

(check "vm-add"
  (k121/execute-emojiscript "🔢7🔢3➕")
  {:result 10 :stack [10] :registers {:ip 3 :sp 1}
   :instruction-count 3 :valid true :phase "execute"})
(check "vm-sub"
  ((k121/execute-emojiscript "🔢10🔢3➖") :result) 7)
(check "vm-mul"
  ((k121/execute-emojiscript "🔢6🔢7✖️") :result) 42)
(defn vm-run [bytecode &opt caps]
  (k121/soulvm-execute (k121/make-soulvm) bytecode caps))

(check "vm-div-floor"
  ((vm-run [{:op :push :operand -7} {:op :push :operand 2} {:op :div}])
   :stack)
  [-4])
(check "vm-div-by-zero"
  ((vm-run [{:op :push :operand 1} {:op :push :operand 0} {:op :div}])
   :stack)
  [math/inf])
(check-true "vm-div-zero-zero-is-nan"
  (let [v (first ((vm-run [{:op :push :operand 0}
                            {:op :push :operand 0} {:op :div}]) :stack))]
    (not= v v)))
(check "vm-bitwise"
  ((vm-run [{:op :push :operand 12} {:op :push :operand 10} {:op :and}])
   :stack)
  [8])
(check "vm-bitwise-or"
  ((vm-run [{:op :push :operand 12} {:op :push :operand 10} {:op :or}])
   :stack)
  [14])
(check "vm-bitwise-xor"
  ((vm-run [{:op :push :operand 12} {:op :push :operand 10} {:op :xor}])
   :stack)
  [6])
(check "vm-ret-halts"
  (vm-run [{:op :push :operand 5} {:op :ret} {:op :push :operand 99}])
  {:stack [5] :registers {:ip 1 :sp 1}
   :instruction-count 2 :halted? true})
(check "vm-jump"
  ((vm-run [{:op :push :operand 1} {:op :jump :operand 3}
            {:op :push :operand 99} {:op :push :operand 2}]) :stack)
  [1 2])
(check "vm-jump-out-of-range"
  (vm-run [{:op :push :operand 1} {:op :jump :operand 99}])
  {:trap true :message "Jump target out of range: 99"
   :stack [1] :instruction-count 2})
(check "vm-jif-jumps-on-zero"
  ((vm-run [{:op :push :operand 0} {:op :jif :operand 4}
            {:op :push :operand 99} {:op :ret}
            {:op :push :operand 7} {:op :ret}]) :stack)
  [7])
(check "vm-jif-falls-through-on-nonzero"
  ((vm-run [{:op :push :operand 5} {:op :jif :operand 4}
            {:op :push :operand 99} {:op :ret}
            {:op :push :operand 7} {:op :ret}]) :stack)
  [99])
(check "vm-jif-jumps-on-nil"
  ((vm-run [{:op :push :operand nil} {:op :jif :operand 4}
            {:op :push :operand 99} {:op :ret}
            {:op :push :operand 7} {:op :ret}]) :stack)
  [7])
(check "vm-call-ret"
  ((vm-run [{:op :push :operand 10} {:op :call :operand 4}
            {:op :push :operand 99} {:op :ret}
            {:op :push :operand 1} {:op :add} {:op :ret}]) :stack)
  [11 99])
(check "vm-cap-granted"
  ((vm-run [{:op :cap :operand "net"} {:op :push :operand 3}]
           @{"net" true}) :stack)
  [3])
(check "vm-cap-denied"
  (vm-run [{:op :cap :operand "net"} {:op :push :operand 3}] @{})
  {:trap true :message "capability denied"
   :stack [] :instruction-count 1})
(let [vm (k121/make-soulvm)
      res (k121/soulvm-execute
             vm [{:op :push :operand 4} {:op :alloc}
                 {:op :push :operand 0} {:op :load}])]
  (check "vm-alloc-load" (res :stack) [0 0])
  (check "vm-alloc-heap-ptr" (vm :heap-ptr) 4))
(check "vm-alloc-exhausted"
  (vm-run [{:op :push :operand 1025} {:op :alloc}])
  {:trap true :message "Heap exhausted"
   :stack [] :instruction-count 2})
(check "vm-load-out-of-range"
  (vm-run [{:op :push :operand 1024} {:op :load}])
  {:trap true :message "Memory address out of range: 1024"
   :stack [] :instruction-count 2})
(check "vm-underflow-trap"
  (vm-run [{:op :add}])
  {:trap true :message "Stack underflow"
   :stack [] :instruction-count 1})
(check "vm-unknown-opcode-trap"
  (vm-run [{:op :frob}])
  {:trap true :message "Unknown opcode: frob"
   :stack [] :instruction-count 1})
(check "vm-sp-is-stack-length"
  ((vm-run [{:op :push :operand 1} {:op :push :operand 2}])
   :registers)
  {:ip 2 :sp 2})
(let [vm (k121/make-soulvm)]
  (k121/soulvm-execute vm [{:op :push :operand 1}])
  (check "vm-persists-across-calls"
    ((k121/soulvm-execute vm [{:op :push :operand 2}]) :stack)
    [1 2]))

# --- Part 6: execute-emojiscript + crypto + status ------------------------------

(check "exec-emoji-error" (k121/execute-emojiscript "🔢 ")
  {:error true :message "PUSH requires a number operand" :phase "parse"})
(let [r (k121/blake3-hash "abc")]
  (check "blake3-abc-hex" (r :hash)
    "6437b3ac38465133ffb63b75273a8db548c558465d79db03fd359c6cd5bd9d85")
  (check "blake3-abc-bytes" (length (r :bytes)) 32)
  (check "blake3-valid" (r :valid) true)
  (check "blake3-phase" (r :phase) "blake3"))
(check-true "blake3-distinct-inputs"
  (not= ((k121/blake3-hash "abc") :hash)
        ((k121/blake3-hash "abd") :hash)))
(let [msg "r"
      sig (ed/hex->bytes
            "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00")
      pk (ed/hex->bytes
           "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c")
      r (k121/ed25519-verify msg sig pk)]
  (check "ed25519-rfc8032-vector2" (r :valid) true)
  (check "ed25519-error-code" (r :error-code) 0)
  (check "ed25519-phase" (r :phase) "ed25519")
  (check "ed25519-tampered"
    ((k121/ed25519-verify "s" sig pk) :valid) false))
(check "get-status" (k121/get-status)
  {:wasm "ready" :wasm-module "initialized"})

# --- Part 7: lisp-expand -----------------------------------------------------------

(check "expand-agent-status" (k121/expand "(agent status)")
  {:input "(agent status)" :expansion "(agent-status)"
   :steps 1 :safe true})
(let [r (k121/expand "(agent trust audit)")]
  (check "expand-trust-audit-steps" (r :steps) 5)
  (check "expand-trust-audit-expansion" (r :expansion)
    (string/join
      ["(progn"
       "  (let ((agent-state (agent-status)))"
       "    (let ((trust-score (trust-score)))"
       "      (let ((audit-data (audit-log)))"
       "        (list agent-state trust-score audit-data)))))"]
      "\n")))
(check "expand-trust-score" ((k121/expand "(trust score)") :expansion)
  "(trust-score)")
(check "expand-seal-state" ((k121/expand "(seal state)") :expansion)
  "(seal-state)")
(check "expand-vault-count" ((k121/expand "(vault count)") :expansion)
  "(woz-vault-count)")
(check "expand-boot" ((k121/expand "(boot system)") :expansion) "(boot)")
(check "expand-debate" ((k121/expand "(run debate topic)") :expansion)
  "(debate topic)")
(check "expand-snapshot" ((k121/expand "(export snapshot)") :expansion)
  "(export-snapshot)")
(check "expand-draw-agent" ((k121/expand "(draw agent)") :expansion)
  "(draw-agent)")
(check "expand-eval-expr" ((k121/expand "(eval expr)") :expansion)
  "(eval expr)")
(check "expand-case-insensitive"
  ((k121/expand "(AGENT STATUS)") :expansion) "(agent-status)")
(check "expand-generic-arith"
  ((k121/expand "(+ 1 2)") :expansion) "(calc + 1 2)")
(check "expand-generic-nullary"
  ((k121/expand "(agent-status)") :expansion) "(agent-status)")
(check "expand-generic-passthrough"
  ((k121/expand "(foo bar)") :expansion) "(foo bar)")
(let [rendered (k121/render-expand (k121/expand "(agent status)"))]
  (check-true "render-expand-has-title"
    (not (nil? (string/find "LISP EXPAND" rendered))))
  (check-true "render-expand-has-input"
    (not (nil? (string/find "(agent status)" rendered)))))

# --- Part 8: lisp-patterns ----------------------------------------------------------

(check-true "pattern-agent-art"
  (not (nil? (string/find "[LISP AGENT: AWAKE]" k121/agent-art))))
(check-true "pattern-vault-art"
  (not (nil? (string/find "WOZ VAULT" k121/vault-art))))
(check-true "pattern-seal-art"
  (not (nil? (string/find "SEAL STATE" k121/seal-art))))
(check "pattern-unknown" (k121/render-pattern "nope") "")

# --- Part 9: equivalence vs K19 ------------------------------------------------------

(let [prog [{:op :Push :value 7} {:op :Push :value 3} {:op :Add}]
      k19r (k19/execute-emojiscript prog)
      k121r (vm-run [{:op :push :operand 7} {:op :push :operand 3}
                     {:op :add}])]
  (check "k19-k121-add-agree" (k19r :result) ((k121r :stack) 0))
  (check "k19-k121-add-stack" (k19r :stack) (k121r :stack)))
(let [prog [{:op :Push :value -7} {:op :Push :value 2} {:op :Div}]]
  # K19's quot-trunc adjustment never fires for plain ints
  # (its (int/s64 0) comparisons are always false), so both
  # divide by flooring in practice.
  (check "k19-k121-div-floor-agree"
    ((k19/execute-emojiscript prog) :result) -4)
  (check "k121-div-floor-agree"
    ((vm-run [{:op :push :operand -7} {:op :push :operand 2}
              {:op :div}]) :stack)
    [-4]))
(let [k19prog [{:op :Push :value 5} {:op :JumpIf :target 4}
               {:op :Push :value 99} {:op :Ret}
               {:op :Push :value 7} {:op :Ret}]
      k121prog [{:op :push :operand 5} {:op :jif :operand 4}
                {:op :push :operand 99} {:op :ret}
                {:op :push :operand 7} {:op :ret}]]
  # K19's JumpIf jumps for EVERY plain-int condition (its
  # (= c (int/s64 0)) check is false for 0 and for 5 alike);
  # K121's JIF jumps only when the condition is false-ish.
  (check "k19-jumpif-jumps-on-5" ((k19/execute-emojiscript k19prog) :result) 7)
  (check "k121-jif-falls-through-on-5" ((vm-run k121prog) :stack) [99]))
(let [k19prog [{:op :Push :value 0} {:op :JumpIf :target 4}
               {:op :Push :value 99} {:op :Ret}
               {:op :Push :value 7} {:op :Ret}]
      k121prog [{:op :push :operand 0} {:op :jif :operand 4}
                {:op :push :operand 99} {:op :ret}
                {:op :push :operand 7} {:op :ret}]]
  (check "k19-k121-jif-agree-on-zero"
    ((k19/execute-emojiscript k19prog) :result) 7)
  (check "k121-jif-jumps-on-zero" ((vm-run k121prog) :stack) [7]))
(check "k19-call-errors"
  ((k19/execute-emojiscript [{:op :Call}]) :error)
  "Function calls not yet supported")
(check "k121-call-works"
  ((vm-run [{:op :push :operand 10} {:op :call :operand 4}
            {:op :push :operand 99} {:op :ret}
            {:op :push :operand 1} {:op :add} {:op :ret}]) :stack)
  [11 99])
(check "k19-alloc-errors"
  ((k19/execute-emojiscript [{:op :Alloc}]) :error)
  "Memory allocation not yet supported")
(check "k121-alloc-works"
  ((vm-run [{:op :push :operand 4} {:op :alloc}]) :stack)
  [0])

# --- Part 10: equivalence vs K51 ------------------------------------------------------

(check "k51-k121-add-agree" (k51-eval "(+ 1 2)") (k121-eval "(+ 1 2)"))
(check "k51-k121-car-agree"
  (k51-eval "(car (cons 1 2))") (k121-eval "(car (cons 1 2))"))
(check "k51-k121-nested-car-agree"
  (k51-eval "(car (cdr (cons 1 (list 2 3))))")
  (k121-eval "(car (cdr (cons 1 (list 2 3))))"))
(check "k51-if-works" (k51-eval "(if 1 2 3)") 2)
(check "k121-if-throws" (k121-eval "(if 1 2 3)")
  {:error true :message "Unknown function: if" :phase "evaluate"})
(let [m (k51/make-rs-machine)
      w (k51/rs-eval-str m "(quote x)")]
  (check "k51-quote-is-symbol-word" (w :tag) :sym))
(check "k121-reader-quote-is-ast" (k121-eval "'x")
  {:type :symbol :value "x"})
(check "k121-quote-builtin-evaluates-arg" (k121-eval "(quote x)")
  {:error true :message "Unbound symbol: x" :phase "evaluate"})

(print "CHECKS " passed "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
