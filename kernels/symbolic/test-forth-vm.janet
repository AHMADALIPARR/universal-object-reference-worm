# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-forth-vm.janet — reference equivalence
# tests for K42 (Forth stack VM).
#
# References:
#  R1 — orchestrator/shadow/runtime/forth/interpreter.mjs:
#       ForthMachine, runForth.
#  R2 — audit/kernels.md K42 points 6/9/10 (the `over`
#       bug, the missing-`;` infinite loop, the unbounded
#       word expansion).
#
# Run: janet test-forth-vm.janet (from kernels/symbolic/).

(import ./forth-vm :as f)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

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

(defn run-stack [src]
  (let [m (f/new-machine)]
    (f/machine-run m src)
    (f/machine-stack m)))

(defn main [& args]
  # --- arithmetic (R1) ---
  (check "add" (run-stack "3 4 +") [7])
  (check "sub" (run-stack "10 4 -") [6])
  (check "mul" (run-stack "6 7 *") [42])
  (check "div" (run-stack "84 2 /") [42])
  (check "div-float" (run-stack "7 2 /") [3.5])
  (check "mod" (run-stack "7 3 mod") [1])
  (check "mod-neg-dividend" (run-stack "-7 3 mod") [-1])
  # JS: -7 % 3 is -1 (sign follows dividend); Janet % agrees.
  (check "div-by-zero" (run-stack "1 0 /") [(/ 1.0 0.0)])
  # JS division by zero yields Infinity, no error (R1).
  # --- comparisons: Forth-true is -1 ---
  (check "eq-true" (run-stack "5 5 =") [-1])
  (check "eq-false" (run-stack "5 6 =") [0])
  (check "lt" (run-stack "3 4 <") [-1])
  (check "gt" (run-stack "3 4 >") [0])
  (check "zero-eq" (run-stack "0 0=") [-1])
  (check "zero-lt" (run-stack "-1 0<") [-1])
  # --- stack ops (R1) ---
  (check "dup" (run-stack "5 dup") [5 5])
  (check "drop" (run-stack "5 6 drop") [5])
  (check "swap" (run-stack "1 2 swap") [2 1])
  (check "rot" (run-stack "1 2 3 rot") [2 3 1])
  (check "depth" (run-stack "1 2 3 depth") [1 2 3 3])
  # --- over: THE FIX (D1, R2) ---
  # Correct Forth: [x y] -> [x y x].
  (check "over-fixed" (run-stack "1 2 over") [1 2 1])
  # The original produces [x y x y] here (buggy); this
  # kernel deliberately does NOT reproduce that.
  (check "over-not-buggy" (not= (run-stack "1 2 over") [1 2 1 2]) true)
  # --- logic / bitwise (32-bit, R1) ---
  (check "and" (run-stack "12 10 and") [8])
  (check "or" (run-stack "12 10 or") [14])
  (check "invert" (run-stack "0 invert") [-1])
  (check "not-zero" (run-stack "0 not") [-1])
  (check "not-nonzero" (run-stack "5 not") [0])
  # --- output words (R1) ---
  (check "dot" (f/run-forth "42 .") "42")
  (check "dot-two" (f/run-forth "1 2 . .") "21")
  (check "cr-space" (f/run-forth "1 . cr 2 . space 3 .") "1\n2 3")
  (check "string-literal" (f/run-forth ".\" hello world \"") "hello world")
  (check "string-push" (run-stack "\"hi\"") ["hi"])
  # --- memory: variable + ! / @ (R1) ---
  (check "variable" (run-stack "variable x 42 x ! x @") [42])
  (check "variable-default" (run-stack "variable y y @") [0])
  (check "memory-addr" (run-stack "99 1000 ! 1000 @") [99])
  (check "memory-missing" (run-stack "1234 @") [0])
  # --- user definitions (R1) ---
  (check "def-square" (run-stack ": square dup * ; 5 square") [25])
  (check "def-calls-def" (run-stack ": double dup + ; : quad double double ; 3 quad") [12])
  (check "def-case-insensitive" (run-stack ": Foo 1 + ; 41 FOO") [42])
  # --- gravity predicates (R1) ---
  (check "alive" (run-stack "0.7 alive?") [0.7 -1])
  (check "broken" (run-stack "0.5 broken?") [0.5 -1])
  (check "orphan" (run-stack "0.1 orphan?") [0.1 -1])
  (check "alive-boundary" (run-stack "0.6 alive?") [0.6 -1])
  (check "broken-boundary" (run-stack "0.3 broken?") [0.3 -1])
  (check "not-alive" (run-stack "0.59 alive?") [0.59 0])
  # --- sovereign emit words (R1) ---
  (check "seal-word" (f/run-forth "7 seal") "[SEAL] 7")
  (check "flag-word" (f/run-forth "9 flag") "[FLAG] 9")
  (check "invert-repo-word" (f/run-forth "3 invert-repo") "[INVERT] 3")
  (check "repair-word" (f/run-forth "4 repair") "[REPAIR] 4")
  (check "gravity-noop" (run-stack "0.8 gravity") [0.8])
  # --- comments (R1 tokenizer) ---
  (check "paren-comment" (run-stack "1 ( this is a comment ) 2 +") [3])
  (check "line-comment" (run-stack "1 2 + \\ add them") [3])
  # --- errors (R1) ---
  (check-err "unknown-word"
             (fn [] (run-stack "1 nosuchword")) "unknown word: nosuchword")
  (check-err "underflow"
             (fn [] (run-stack "+")) "stack underflow")
  (check-err "underflow-drop"
             (fn [] (run-stack "drop")) "stack underflow")
  (check-err "over-underflow"
             (fn [] (run-stack "1 over")) "stack underflow")
  # --- D2: missing `;` ERRORS instead of looping forever ---
  (check-err "missing-semicolon"
             (fn [] (run-stack ": foo 1 2")) "missing ; in definition of foo")
  (check-err "missing-name"
             (fn [] (run-stack ":")) "missing word name after :")
  # --- D5: unterminated `."` errors ---
  (check-err "unterminated-string"
             (fn [] (f/run-forth ".\" hello")) "unterminated string literal")
  # --- D3: IF/ELSE/THEN rejected explicitly ---
  (check-err "if-rejected"
             (fn [] (run-stack "1 if 2 then")) "control flow not supported: if")
  (check-err "else-rejected"
             (fn [] (run-stack "else")) "control flow not supported: else")
  # --- D4: self-referential word is bounded ---
  (check-err "self-recursion-bounded"
             (fn [] (run-stack ": loop loop ; loop")) "word expansion too deep")
  # --- runForth entry point ---
  (check "run-forth-empty" (f/run-forth "") "")
  (check "run-forth-arith" (f/run-forth "40 2 + .") "42")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
