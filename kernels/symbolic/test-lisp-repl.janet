# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-lisp-repl.janet — reference
# equivalence tests for K67 (lisp-repl.janet).
#
# References:
#  R1 — backend/lisp-rs/repl.rs: the three commands
#       (seal!/stats/quit), the empty-line skip, history
#       on Ok only, the exit checkpoint, the exact banner
#       and exit strings.
#  R2 — backend/lisp-rs/lisp_bin.rs: main constructs the
#       REPL and runs it (no computation of its own).
#  R3 — kernels/symbolic/lisp-bridge-js.janet (K66): the
#       injected evaluator for the live-eval tests (the
#       REPL itself never evaluates; the injection is the
#       point).
#
# Run: janet test-lisp-repl.janet
#      (from kernels/symbolic/).

(import ./lisp-repl :as repl)
(import ./lisp-bridge-js :as lisp)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# A fake machine: K66 evaluator + deterministic checkpoint
# (64-hex-char seal) + fixed heap stats.
(defn make-deps [&opt checkpoint-fn]
  (let [m (lisp/make-machine)]
    {:eval-fn (fn [src] ((lisp/eval-src m src) :result))
     :display-fn (fn [v] (lisp/js-string v))
     :checkpoint-fn (or checkpoint-fn
                        (fn [label] (string/repeat "ab" 32)))
     :stats-fn (fn [] {:tick 3 :total-cells 10 :live-cells 7
                       :free-cells 3 :gc-count 2 :chain-length 4})}))

(defn make-reader [lines]
  (let [pos @[0]]
    (fn []
      (let [i (get pos 0)]
        (if (>= i (length lines))
          nil
          (do (put pos 0 (+ i 1))
              (get lines i)))))))

(defn main [& args]
  # --- banner (R1; D2) ---
  (let [state (repl/repl-new (make-deps))]
    (check "banner" (repl/banner-lines state)
           ["SnapKitty LISP Machine v0.1"
            "Tick: 3 | Heap: 10 cells | Chain: 4 seals"
            "(seal! to checkpoint world state, (quit) to exit)"
            ""]))

  # --- eval-line: seal! (R1; D4) ---
  (let [state (repl/repl-new (make-deps))]
    (check "eval-line seal!" (repl/eval-line state "seal!")
           {:ok true :output "sealed: abababababababab"})
    (check "history after seal!" (state :history) @[["seal!" "sealed: abababababababab"]]))
  (let [state (repl/repl-new (make-deps (fn [label] (error "vault locked"))))]
    (check "eval-line seal! failure"
           (repl/eval-line state "seal!")
           {:ok false :error "vault locked"})
    (check "history empty after failed seal!" (state :history) @[]))

  # --- eval-line: stats (R1) ---
  (let [state (repl/repl-new (make-deps))]
    (check "eval-line stats" (repl/eval-line state "stats")
           {:ok true :output "tick=3 heap=10 live=7 free=3 gc_runs=2"})
    (check "history after stats" (state :history)
           @[["stats" "tick=3 heap=10 live=7 free=3 gc_runs=2"]]))

  # --- eval-line: live eval via the injected K66 machine (R1, R3) ---
  (let [state (repl/repl-new (make-deps))]
    (check "eval-line expression" (repl/eval-line state "(+ 1 2)")
           {:ok true :output "3"})
    (check "eval-line list" (repl/eval-line state "(list 1 2)")
           {:ok true :output "1,2"})
    (check "history after evals" (state :history)
           @[["(+ 1 2)" "3"] ["(list 1 2)" "1,2"]])
    (check "eval-line error not recorded"
           (repl/eval-line state "(frobnicate 1)")
           {:ok false :error "Unbound: frobnicate"})
    (check "history unchanged after error" (state :history)
           @[["(+ 1 2)" "3"] ["(list 1 2)" "1,2"]]))

  # --- repl-run: full session (R1; D1, D3) ---
  (let [out @[]
        err @[]
        state (repl/repl-new (make-deps))
        res (repl/repl-run state
                           (make-reader ["(+ 1 2)" "" "(frobnicate 1)"
                                         "stats" "seal!" "quit"])
                           (fn [s] (array/push out s))
                           (fn [s] (array/push err s)))]
    (check "session stdout" (string/join out "")
           (string "SnapKitty LISP Machine v0.1\n"
                   "Tick: 3 | Heap: 10 cells | Chain: 4 seals\n"
                   "(seal! to checkpoint world state, (quit) to exit)\n"
                   "\n"
                   "λ> => 3\n"
                   "λ> "
                   "λ> "
                   "λ> => tick=3 heap=10 live=7 free=3 gc_runs=2\n"
                   "λ> => sealed: abababababababab\n"
                   "λ> "
                   "\nMachine halted. Sealing final state...\n"
                   "Final world state sealed. Chain length: 4\n"))
    (check "session stderr" (string/join err "") "! Unbound: frobnicate\n")
    (check "session history" (res :history)
           [["(+ 1 2)" "3"]
            ["stats" "tick=3 heap=10 live=7 free=3 gc_runs=2"]
            ["seal!" "sealed: abababababababab"]])
    (check "session halted" (res :halted) true))

  # --- repl-run: (quit) form + EOF (R1) ---
  (let [out @[]
        err @[]
        state (repl/repl-new (make-deps))
        res (repl/repl-run state (make-reader ["(+ 1 2)" "(quit)"])
                           (fn [s] (array/push out s))
                           (fn [s] (array/push err s)))]
    (check "quit form halts" (res :halted) true)
    (check "quit form history" (res :history) [["(+ 1 2)" "3"]])
    (check "quit form sealed at exit"
           (not (nil? (string/find "Final world state sealed" (string/join out ""))))
           true))
  (let [out @[]
        state (repl/repl-new (make-deps))
        res (repl/repl-run state (make-reader [])
                           (fn [s] (array/push out s))
                           (fn [s] nil))]
    (check "EOF halts with empty history" (res :history) [])
    (check "EOF still seals at exit"
           (not (nil? (string/find "Final world state sealed" (string/join out ""))))
           true))

  # --- repl-run: exit checkpoint failure (R1) ---
  (let [out @[]
        err @[]
        state (repl/repl-new (make-deps (fn [label] (error "vault locked"))))
        res (repl/repl-run state (make-reader ["quit"])
                           (fn [s] (array/push out s))
                           (fn [s] (array/push err s)))]
    (check "exit seal failure reported" (string/join err "") "Seal failed: vault locked\n")
    (check "exit seal failure still halts" (res :halted) true))

  # --- repl-run: read error ends the loop silently (R1) ---
  (let [out @[]
        state (repl/repl-new (make-deps))
        res (repl/repl-run state (fn [] (error "read failed"))
                           (fn [s] (array/push out s))
                           (fn [s] nil))]
    (check "read error halts" (res :halted) true)
    (check "read error history empty" (res :history) []))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
