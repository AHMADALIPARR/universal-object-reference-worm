# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-emojiscript-vm.janet — reference
# equivalence tests for K19 (EmojiScript stack VM).
#
# References:
#  R1 — src/snapkitty/lisp/emojiscript.cljs:
#       execute-emojiscript.
#  R2 — test/emojiscript_tests.cljs: the 16 execution /
#       semantic tests with exact expected results
#       (42/60/42/42/7/13/9, div-by-zero, max-steps 100,
#       stream/policy/seal/readonly events).
#
# Run: janet test-emojiscript-vm.janet (from kernels/symbolic/).

(import ./emojiscript-lexer :as lx)
(import ./emojiscript-vm :as vm)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-contains [name haystack needle]
  # string/find is byte-indexed (an emoji prefix shifts the
  # index), so assert presence, not position 0.
  (if (not (nil? (string/find needle haystack)))
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — " needle " not found in " haystack))))

(defn run [source &opt opts]
  (default opts {})
  (vm/execute-emojiscript (get (lx/compile-emojiscript source) :bytecode) opts))

(defn main [& args]
  # --- the R2 execution vectors, computed by the VM ---
  (let [res (run "🔢40 🔢2 ➕ ↩️")]
    (check "add-halted" (res :halted?) true)
    (check "add-result" (res :result) (int/s64 42))
    (check "add-stack" (res :stack) [(int/s64 42)])
    (check "add-steps" (res :steps) 4))
  (check "sub-result" ((run "🔢100 🔢40 ➖ ↩️") :result) (int/s64 60))
  (check "mul-result" ((run "🔢6 🔢7 ✖️ ↩️") :result) (int/s64 42))
  (check "div-result" ((run "🔢84 🔢2 ➗ ↩️") :result) (int/s64 42))
  (check "and-result" ((run "🔢15 🔢7 🤝 ↩️") :result) (int/s64 7))
  (check "or-result" ((run "🔢12 🔢5 👐 ↩️") :result) (int/s64 13))
  (check "xor-result" ((run "🔢12 🔢5 🌀 ↩️") :result) (int/s64 9))
  # Truncating division (D2): -7 / 2 is -3, not -4.
  (check "div-trunc-neg" (vm/quot-trunc (int/s64 -7) (int/s64 2)) (int/s64 -3))
  (check "div-trunc-neg2" (vm/quot-trunc (int/s64 7) (int/s64 -2)) (int/s64 -3))
  (check "div-exact" (vm/quot-trunc (int/s64 -8) (int/s64 2)) (int/s64 -4))
  # --- division by zero (R2) ---
  (let [res (run "🔢10 🔢0 ➗ ↩️")]
    (check-contains "div-zero-has-error" (res :error) "Division by zero")
    (check "div-zero-not-halted" (res :halted?) false)
    (check "div-zero-steps" (res :steps) 3))
  # --- max steps / infinite loop (R2) ---
  (let [res (run "🔢0 ➡️" {:max-steps 100})]
    (check "max-steps-count" (res :steps) 100)
    (check "max-steps-not-halted" (res :halted?) false))
  # --- jumps (R1: out-of-range target exits, halted? false) ---
  (let [res (vm/execute-emojiscript
              [{:op :Push :value (int/s64 5)}
               {:op :Jump :target (int/s64 3)}
               {:op :Push :value (int/s64 99)}
               {:op :Ret}])]
    (check "jump-skips" (res :result) (int/s64 5))
    (check "jump-halted" (res :halted?) true)
    (check "jump-steps" (res :steps) 3))
  # JumpIf jumps on NON-ZERO, falls through on zero (D5).
  (let [res (vm/execute-emojiscript
              [{:op :Push :value (int/s64 1)}
               {:op :JumpIf :target (int/s64 3)}
               {:op :Push :value (int/s64 99)}
               {:op :Ret}])]
    (check "jumpif-nonzero-jumps" (res :result) nil)
    (check "jumpif-nonzero-halted" (res :halted?) true))
  (let [res (vm/execute-emojiscript
              [{:op :Push :value (int/s64 0)}
               {:op :JumpIf :target (int/s64 3)}
               {:op :Push :value (int/s64 99)}
               {:op :Ret}])]
    (check "jumpif-zero-falls-through" (res :result) (int/s64 99)))
  # --- CapGate is a no-op gate (R1) ---
  (let [res (run "🔢3 🔢5 🔑 ↩️")]
    (check "capgate-halted" (res :halted?) true)
    (check "capgate-result-nil" (res :result) nil))
  # --- semantic passes (R2) ---
  (let [res (run "🔢42 🌊 ↩️")]
    (check "stream-halted" (res :halted?) true)
    (check "stream-result" (res :result) (int/s64 42))
    (check "stream-event-type"
           ((first (res :events)) :type) :telemetry)
    (check "stream-event-name"
           ((first (res :events)) :event) :stream-push)
    (check "stream-event-value"
           (((first (res :events)) :data) :value) (int/s64 42)))
  (let [res (run "🔢100 🧠 ↩️")]
    (check "policy-result" (res :result) (int/s64 100))
    (check "policy-event-type"
           ((first (res :events)) :type) :policy-route)
    (check "policy-event-value"
           ((first (res :events)) :value) (int/s64 100)))
  (let [res (run "🔢777 🔒 ↩️" {:worm-ledger {}})]
    (check "seal-result" (res :result) (int/s64 777))
    (check "seal-event-type"
           ((first (res :events)) :type) :bifrost-seal)
    (check "seal-event-value"
           ((first (res :events)) :value) (int/s64 777)))
  (let [res (run "🔢255 🔓 ↩️")]
    (check "readonly-halted" (res :halted?) true)
    (check "readonly-result" (res :result) (int/s64 15))
    (check "readonly-lt-255" (< (res :result) (int/s64 255)) true)
    (check "readonly-event-type"
           ((first (res :events)) :type) :capability-downgrade))
  # --- not-yet-supported ops land in {:error …} (R1) ---
  (check-contains "call-error"
                  ((run "🔢2 ⚡ ↩️") :error) "Function calls not yet supported")
  (check-contains "alloc-error"
                  ((run "🔢64 🔢9 🏗️ ↩️") :error) "Memory allocation not yet supported")
  (check-contains "load-error"
                  ((run "🔢0 📤 ↩️") :error) "Memory load not yet supported")
  (check-contains "store-error"
                  ((run "🔢0 📦 ↩️") :error) "Memory store not yet supported")
  (check-contains "unknown-instr-error"
                  ((vm/execute-emojiscript [{:op :Nope}]) :error) "Unknown instruction")
  # --- defined empty-stack errors (D4) ---
  (check-contains "empty-stack-add-error"
                  ((vm/execute-emojiscript [{:op :Add}]) :error) "Stack underflow")
  (check-contains "empty-stack-stream-error"
                  ((vm/execute-emojiscript [{:op :Stream}]) :error)
                  "Stream requires value on stack")
  # --- execute-source convenience (K18 + K19) ---
  (check "execute-source"
         ((vm/execute-source "🔢40 🔢2 ➕ ↩️") :result) (int/s64 42))
  (check "execute-source-empty-stack-result"
         ((vm/execute-source "↩️") :result) nil)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
