# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-emojiscript-vm-orch.janet —
# reference equivalence tests for K46 (EmojiScript stack
# VM, orchestrator's version).
#
# References:
#  R1 — orchestrator/shadow/emojiscript.html: compile,
#       execute (and the documented examples).
#  R2 — K19 (kernels/symbolic/emojiscript-vm.janet +
#       emojiscript-lexer.janet): equivalence on shared
#       vectors, and the documented differences (D5).
#
# Run: janet test-emojiscript-vm-orch.janet (from
# kernels/symbolic/).

(import ./emojiscript-vm-orch :as orch)
(import ./emojiscript-lexer :as k18lex)
(import ./emojiscript-vm :as k19)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-contains [name haystack needle]
  (if (not (nil? (string/find needle haystack)))
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — " needle " not found in " haystack))))

(defn check-err [name thunk needle]
  (try
    (do (thunk)
        (++ failed)
        (print "FAIL " name " — no error thrown"))
    ([e]
      (if (string/find needle (string e))
        (do (++ passed) (print "PASS " name))
        (do (++ failed)
            (print "FAIL " name " — error " e " lacks " needle))))))

(defn num [v]
  # Normalize a K19 int/s64 result to a plain number so
  # it compares with the orch doubles (Janet `=` is
  # type-strict across int/s64 and int).
  (if (= (type v) :core/s64) (scan-number (string v)) v))

(defn main [& args]
  # --- compile (R1): separate 🔢 + digits tokens ---
  (check "compile-push"
         (orch/compile-emojiscript-orch "🔢 40 🔢 2 ➕ ↩️")
         [{:op :Push :value 40} {:op :Push :value 2}
          {:op :Add} {:op :Ret}])
  (check "compile-all-ops"
         (orch/compile-emojiscript-orch "🔢 1 🔢 2 ➖ 🔢 3 ✖️ 🔢 4 ➗ 🔢 5 🤝 🔢 6 👐 🔢 7 🌀 ↩️")
         [{:op :Push :value 1} {:op :Push :value 2} {:op :Sub}
          {:op :Push :value 3} {:op :Mul}
          {:op :Push :value 4} {:op :Div}
          {:op :Push :value 5} {:op :And}
          {:op :Push :value 6} {:op :Or}
          {:op :Push :value 7} {:op :Xor} {:op :Ret}])
  (check "compile-mul-variant"
         (orch/compile-emojiscript-orch "🔢 6 🔢 7 ✖ ↩️")
         [{:op :Push :value 6} {:op :Push :value 7} {:op :Mul} {:op :Ret}])
  (check "compile-ret-variant"
         (orch/compile-emojiscript-orch "🔢 1 ↩")
         [{:op :Push :value 1} {:op :Ret}])
  # --- D1: the attached form is ignored; the shipped
  # default example compiles to [Add, Ret] ---
  (check "compile-attached-ignored"
         (orch/compile-emojiscript-orch "🔢40 🔢2 ➕ ↩️")
         [{:op :Add} {:op :Ret}])
  (check "compile-unknown-ignored"
         (orch/compile-emojiscript-orch "🔢 1 ➡️ ❓ 🔑 ⚡ 🏗️ 📤 📦 ↩️")
         [{:op :Push :value 1} {:op :Ret}])
  (check "compile-empty" (orch/compile-emojiscript-orch "") [])
  # --- execute: the documented examples, in orch form ---
  (check "exec-add"
         ((orch/execute-source-orch "🔢 40 🔢 2 ➕ ↩️") :result) 42)
  (check "exec-sub"
         ((orch/execute-source-orch "🔢 100 🔢 40 ➖ ↩️") :result) 60)
  (check "exec-mul"
         ((orch/execute-source-orch "🔢 6 🔢 7 ✖️ ↩️") :result) 42)
  (check "exec-div"
         ((orch/execute-source-orch "🔢 84 🔢 2 ➗ ↩️") :result) 42)
  (check "exec-and"
         ((orch/execute-source-orch "🔢 15 🔢 7 🤝 ↩️") :result) 7)
  (check "exec-or"
         ((orch/execute-source-orch "🔢 12 🔢 5 👐 ↩️") :result) 13)
  (check "exec-xor"
         ((orch/execute-source-orch "🔢 12 🔢 5 🌀 ↩️") :result) 9)
  (let [res (orch/execute-source-orch "🔢 40 🔢 2 ➕ ↩️")]
    (check "exec-halted" (res :halted?) true)
    (check "exec-stack" (res :stack) [42])
    (check "exec-steps" (res :steps) 4))
  # Implicit halt at end of input (no ↩️).
  (let [res (orch/execute-source-orch "🔢 40 🔢 2 ➕")]
    (check "exec-implicit-halt" (res :halted?) false)
    (check "exec-implicit-result" (res :result) 42))
  # Empty program: nil result, empty stack.
  (let [res (orch/execute-source-orch "")]
    (check "exec-empty-result" (res :result) nil)
    (check "exec-empty-stack" (res :stack) []))
  # --- D3: floored division (-7/2 = -4, not -3) ---
  (check "div-floor-neg"
         ((orch/execute-source-orch "🔢 0 🔢 7 ➖ 🔢 2 ➗ ↩️") :result) -4)
  (check "div-floor-neg2"
         ((orch/execute-source-orch "🔢 7 🔢 0 🔢 2 ➖ ➗ ↩️") :result) -4)
  # --- div by zero (R1) ---
  (let [res (orch/execute-source-orch "🔢 10 🔢 0 ➗ ↩️")]
    (check-contains "div-zero-error" (res :error) "Division by zero")
    (check "div-zero-not-halted" (res :halted?) false))
  # --- D4: underflow errors instead of NaN ---
  (let [res (orch/execute-source-orch "➕")]
    (check-contains "underflow-error" (res :error) "Stack underflow"))
  # --- D2: bad Push digits error ---
  (check-err "push-no-digits"
             (fn [] (orch/compile-emojiscript-orch "🔢")) "Invalid number after 🔢")
  (check-err "push-nonnumeric"
             (fn [] (orch/compile-emojiscript-orch "🔢 abc")) "Invalid number after 🔢")
  # --- result formatting (R1) ---
  (check "format-result"
         (orch/format-result (orch/execute-source-orch "🔢 40 🔢 2 ➕ ↩️"))
         "✅ Result: 42\nStack: [42]")
  (check "format-error"
         (orch/format-result (orch/execute-source-orch "🔢 10 🔢 0 ➗ ↩️"))
         "❌ Runtime: Division by zero")
  # --- equivalence vs K19 (R2, D5) on shared vectors ---
  # Same arithmetic, orch's separate-token source vs
  # K19's attached-token source: identical results.
  (each [orch-src k19-src want]
        [["🔢 40 🔢 2 ➕ ↩️" "🔢40 🔢2 ➕ ↩️" 42]
         ["🔢 100 🔢 40 ➖ ↩️" "🔢100 🔢40 ➖ ↩️" 60]
         ["🔢 6 🔢 7 ✖️ ↩️" "🔢6 🔢7 ✖️ ↩️" 42]
         ["🔢 84 🔢 2 ➗ ↩️" "🔢84 🔢2 ➗ ↩️" 42]
         ["🔢 15 🔢 7 🤝 ↩️" "🔢15 🔢7 🤝 ↩️" 7]
         ["🔢 12 🔢 5 👐 ↩️" "🔢12 🔢5 👐 ↩️" 13]
         ["🔢 12 🔢 5 🌀 ↩️" "🔢12 🔢5 🌀 ↩️" 9]]
    (let [o (orch/execute-source-orch orch-src)
          k (k19/execute-emojiscript
              (get (k18lex/compile-emojiscript k19-src) :bytecode))]
      (check (string "equiv-" want) (o :result) want)
      (check (string "equiv-k19-" want) (num (k :result)) want)
      (check (string "equiv-agree-" want) (o :result) (num (k :result)))))
  # --- documented DIFFERENCE (D5c): floored vs truncating
  # division on a negative quotient ---
  (let [o (orch/execute-source-orch "🔢 0 🔢 7 ➖ 🔢 2 ➗ ↩️")
        k (k19/execute-source "🔢0 🔢7 ➖ 🔢2 ➗ ↩️")]
    (check "div-differs-orch" (o :result) -4)
    (check "div-differs-k19" (num (k :result)) -3)
    (check "div-differs" (not= (o :result) (num (k :result))) true))
  # --- documented DIFFERENCE (D5a): the attached form
  # runs in K19 but compiles to [Add, Ret] here ---
  (let [o (orch/execute-source-orch "🔢40 🔢2 ➕ ↩️")
        k (k19/execute-source "🔢40 🔢2 ➕ ↩️")]
    (check "attached-orch-result" (o :result) nil)
    (check "attached-k19-result" (num (k :result)) 42))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
