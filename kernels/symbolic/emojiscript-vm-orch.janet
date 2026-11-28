# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The stack is balanced - every binary op pops two values and pushes one - division is floor division (rounding toward -inf), and :Ret halts with the stack top as the result.

# kernels/symbolic/emojiscript-vm-orch.janet — K46:
# EmojiScript stack virtual machine (orchestrator's
# version).
#
# Native Janet synthesis of the original:
#   orchestrator/shadow/emojiscript.html (compile, execute)
# See audit/kernels.md K46.
#
# This is the ORCHESTRATOR's EmojiScript, implemented from
# ITS OWN source — not a copy of K19
# (kernels/symbolic/emojiscript-vm.janet, the snapkitty
# Lisp-machine EmojiScript). The two VMs differ; see D5
# and the equivalence tests.
#
# Contracts: input an EmojiScript source string of
# whitespace-separated emoji tokens; compile produces a
# tuple of {:op :value?} instructions; execute runs them
# over a stack of JS doubles and returns
# {:result :stack :steps :halted?} or {:error ...}.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Push takes the digits as the NEXT whitespace token:
#      `🔢 40` (two tokens). The docs' attached form
#      `🔢40` (one token) does NOT match `tok === '🔢'`
#      and is silently ignored by the original's compile
#      AND execute — so the shipped default example
#      `🔢40 🔢2 ➕ ↩️` compiles to [Add, Ret] (2
#      instructions), not to the documented 42. The Janet
#      version reproduces that exactly (the audit's "zero
#      instructions" for the example is corrected here by
#      measurement: ➕ and ↩️ still compile).
#  D2. Numbers are doubles, as in JS. Push parses with
#      parseInt semantics (decimal digits, optional sign);
#      a missing or non-numeric digits token ERRORS
#      "Invalid number after 🔢" here — the original
#      pushes NaN (parseInt(undefined) / parseInt("abc"))
#      and lets NaN propagate silently through the
#      arithmetic. The error is defined instead of silent.
#  D3. Division is FLOORED (Math.floor(a / b)), matching
#      the original — this DIFFERS from K19's truncating
#      quot. -7 / 2 is -4 here, -3 in K19 (tested).
#      Division by zero throws "Division by zero", as in
#      the original.
#  D4. Stack underflow ERRORS ("Stack underflow") here.
#      The original pops `undefined` off an empty stack
#      and computes with it (undefined + n → NaN), so an
#      underflow silently poisons the result instead of
#      failing.
#  D5. Differences from K19 (kernels/symbolic/
#      emojiscript-vm.janet), all demonstrated in the
#      tests: (a) tokenization — orch splits on
#      whitespace and wants `🔢` + digits as separate
#      tokens, K19's lexer reads `🔢<digits>` attached;
#      (b) numbers — doubles here, int/s64 in K19;
#      (c) division — floored here, truncating in K19;
#      (d) underflow — NaN propagation in the original
#      here (error in Janet, D4), defined "Stack
#      underflow" error in K19; (e) unknown tokens are
#      silently ignored here, K19's lexer errors on them;
#      (f) Jump/JumpIf/Call/Alloc/Load/Store/CapGate are
#      documented but unimplemented in BOTH — here they
#      are ignored as unknown tokens, in K19 they are
#      real opcodes that throw "not yet supported" (Call/
#      Alloc/Load/Store) or no-op / jump (Jump/JumpIf/
#      CapGate). The 15-opcode set is NOT claimed.
#  D6. Bitwise ops use JS 32-bit semantics (operands
#      coerced to signed 32-bit, result coerced back),
#      as in the original's `a & b` / `a | b` / `a ^ b`.

(def max-steps 10000)

(defn- to-i32-s64 [x]
  (let [n (if (= (type x) :core/s64) x (int/s64 x))
        u (band n (int/s64 0xFFFFFFFF))]
    (if (>= u (int/s64 0x80000000))
      (- u (int/s64 0x100000000))
      u)))

(defn- to-i32 [x]
  (scan-number (string (to-i32-s64 x))))

(defn- parse-digits [tok]
  # parseInt semantics for the token after 🔢: optional
  # sign, then decimal digits (a leading run of digits;
  # parseInt("12abc") is 12). Returns nil when there is
  # no leading digit run (D2).
  (when (string? tok)
    (let [bs (string/bytes tok)
          n (length bs)]
      (var i 0)
      (when (and (< i n) (or (= (get bs i) 43) (= (get bs i) 45))) (++ i))
      (let [start i]
        (while (and (< i n) (and (>= (get bs i) 48) (<= (get bs i) 57)))
          (++ i))
        (if (> i start)
          (scan-number (string/slice tok 0 i))
          nil)))))

(defn compile-emojiscript-orch [source]
  # Compile to a tuple of {:op ...} instructions (D1:
  # unknown tokens, including attached `🔢40`, are
  # silently ignored).
  (let [tokens (filter (fn [t] (not= t ""))
                       (string/split " " (->> source
                                              (string/replace-all "\t" " ")
                                              (string/replace-all "\n" " ")
                                              (string/replace-all "\r" " "))))
        ops @[]
        n (length tokens)]
    (var i 0)
    (while (< i n)
      (let [tok (get tokens i)]
        (cond
          (= tok "🔢")
          (do (++ i)
              (when (>= i n) (error "Invalid number after 🔢"))
              (let [v (parse-digits (get tokens i))]
                (when (nil? v) (error "Invalid number after 🔢"))
                (array/push ops {:op :Push :value v})))
          (= tok "➕") (array/push ops {:op :Add})
          (= tok "➖") (array/push ops {:op :Sub})
          (or (= tok "✖️") (= tok "✖")) (array/push ops {:op :Mul})
          (= tok "➗") (array/push ops {:op :Div})
          (= tok "🤝") (array/push ops {:op :And})
          (= tok "👐") (array/push ops {:op :Or})
          (= tok "🌀") (array/push ops {:op :Xor})
          (or (= tok "↩️") (= tok "↩")) (array/push ops {:op :Ret})
          nil))
      (++ i))
    (tuple ;ops)))

(defn execute-orch [bytecode &opt opts]
  # Run compiled instructions. Returns {:result :stack
  # :steps :halted?} or {:error :stack :steps :halted?
  # false}. :result is the stack top (nil when empty);
  # :halted? is true only on :Ret.
  (default opts {})
  (let [max-steps (get opts :max-steps 10000)
        stack @[]
        n (length bytecode)]
    (var pc 0)
    (var steps 0)
    (var halted false)
    (var result nil)
    (defn pop1 []
      (when (empty? stack) (error "Stack underflow"))
      (array/pop stack))
    (defn pop2 []
      (when (< (length stack) 2) (error "Stack underflow"))
      (let [b (array/pop stack)
            a (array/pop stack)]
        [a b]))
    (try
      (do
        (while (and (< pc n) (< steps max-steps) (not halted))
          (let [instr (get bytecode pc)
                op (instr :op)]
            (++ steps)
            (cond
              (= op :Push)
              (do (array/push stack (instr :value)) (++ pc))
              (= op :Add)
              (let [[a b] (pop2)] (array/push stack (+ a b)) (++ pc))
              (= op :Sub)
              (let [[a b] (pop2)] (array/push stack (- a b)) (++ pc))
              (= op :Mul)
              (let [[a b] (pop2)] (array/push stack (* a b)) (++ pc))
              (= op :Div)
              (let [[a b] (pop2)]
                (when (= b 0) (error "Division by zero"))
                (array/push stack (math/floor (/ a b)))
                (++ pc))
              (= op :And)
              (let [[a b] (pop2)]
                (array/push stack (to-i32 (band (to-i32-s64 a) (to-i32-s64 b))))
                (++ pc))
              (= op :Or)
              (let [[a b] (pop2)]
                (array/push stack (to-i32 (bor (to-i32-s64 a) (to-i32-s64 b))))
                (++ pc))
              (= op :Xor)
              (let [[a b] (pop2)]
                (array/push stack (to-i32 (bxor (to-i32-s64 a) (to-i32-s64 b))))
                (++ pc))
              (= op :Ret)
              (set halted true)
              (error "Unknown instruction"))))
        (set result {:result (if (empty? stack) nil (last stack))
                     :stack (tuple ;stack)
                     :steps steps
                     :halted? halted}))
      ([e]
        (set result {:error (string e)
                     :stack (tuple ;stack)
                     :steps steps
                     :halted? false})))
    result))

(defn execute-source-orch [source &opt opts]
  (default opts {})
  (execute-orch (compile-emojiscript-orch source) opts))

(defn num-str [v]
  # JS String(v) rendering: integral doubles print
  # without a decimal point.
  (cond
    (nil? v) "undefined"
    (and (number? v) (= v (math/floor v))
         (< (math/abs v) 9007199254740992))
    (string (int/s64 v))
    (string v)))

(defn format-result [res]
  # The page's result text: "✅ Result: <v>\nStack: [...]".
  (if (res :error)
    (string "❌ Runtime: " (res :error))
    (string "✅ Result: " (num-str (res :result))
            "\nStack: [" (string/join (map num-str (res :stack)) ", ") "]")))
