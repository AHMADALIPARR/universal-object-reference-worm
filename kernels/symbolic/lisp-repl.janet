# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: History contains exactly the successful evaluations, in input order, and every run ends by attempting an exit checkpoint, even on quit, EOF, or error.

# kernels/symbolic/lisp-repl.janet — K67: Lisp REPL.
#
# Native Janet synthesis of:
#   backend/lisp-rs/repl.rs
#     (Repl {machine, history}, run, eval_line)
#   backend/lisp-rs/lisp_bin.rs
#     (main: Repl::new().run() — a 3-line entry point
#      with no computation of its own)
#
# The evaluator is INJECTED, not re-implemented here
# (the task's explicit rule): a repl takes a deps table
#   {:eval-fn       (string -> value; throws on error)
#    :display-fn    (value -> string)
#    :checkpoint-fn (label string -> seal string; throws on error)
#    :stats-fn      (-> {:tick :total-cells :live-cells
#                        :free-cells :gc-count :chain-length})}
# The caller wires these to a real machine (K1/K66 or the
# Rust machine's Janet equivalent). The REPL loop, the
# three commands, the history rule, and the exit checkpoint
# are the computation translated here.
#
# Commands (original: eval_line):
#   "seal!"            -> checkpoint("REPL"), "sealed: <first 16 of seal>"
#   "stats"            -> "tick={} heap={} live={} free={} gc_runs={}"
#   "(quit)" / "quit"  -> break (handled by the loop)
#   "" (empty line)    -> skip (handled by the loop)
#   anything else      -> eval + display
# History is appended ONLY on Ok results; errors are
# printed, not recorded. On exit the loop prints
# "Machine halted. Sealing final state..." and checkpoints
# ("REPL"), logging a seal failure instead of throwing.
#
# Deviations from the original (each documented):
#  D1. I/O is injected: repl-run takes :read-line-fn
#      (-> string or nil at EOF; a thrown read error ends
#      the loop silently, as in the original) and
#      :print-fn / :eprint-fn (string -> nil, no newline
#      added — the loop includes "\n" where println is
#      used). run-stdio wires these to real stdin/stdout.
#  D2. The banner is returned by banner-lines instead of
#      printed by a constructor: the original prints it in
#      run() from machine.tick / heap.len() / vault
#      .chain_length(). The values come from :stats-fn.
#  D3. History is a caller-visible array of [input output]
#      pairs (the original's Vec<(String, String)>). It is
#      unbounded, as in the original.
#  D4. "sealed: ..." truncates the seal to its first 16
#      chars with a length clamp; the original slices
#      &seal[..16] and would panic on a shorter seal.
#      The 16-char prefix is a display truncation only.
#  D5. eval-line returns {:ok true :output ...} or
#      {:ok false :error ...} instead of Rust's
#      Result<String, String>; the loop prints "=> <out>"
#      or "! <err>" from it, exactly as the original does.

(defn repl-new [deps]
  @{:deps deps :history @[]})

(defn banner-lines [state]
  (let [stats ((get (state :deps) :stats-fn))]
    ["SnapKitty LISP Machine v0.1"
     (string "Tick: " (stats :tick)
             " | Heap: " (stats :total-cells)
             " cells | Chain: " (stats :chain-length) " seals")
     "(seal! to checkpoint world state, (quit) to exit)"
     ""]))

(defn eval-line [state input]
  (let [deps (state :deps)]
    (cond
      (= input "seal!")
      (let [[ok res] (protect ((deps :checkpoint-fn) "REPL"))]
        (if ok
          (let [output (string "sealed: "
                               (string/slice res 0 (min 16 (length res))))]
            (array/push (state :history) [input output])
            {:ok true :output output})
          {:ok false :error (string res)}))
      (= input "stats")
      (let [stats ((deps :stats-fn))
            output (string/format "tick=%d heap=%d live=%d free=%d gc_runs=%d"
                                  (stats :tick) (stats :total-cells)
                                  (stats :live-cells) (stats :free-cells)
                                  (stats :gc-count))]
        (array/push (state :history) [input output])
        {:ok true :output output})
      (let [[ok res] (protect ((deps :eval-fn) input))]
        (if ok
          (let [output ((deps :display-fn) res)]
            (array/push (state :history) [input output])
            {:ok true :output output})
          {:ok false :error (string res)})))))

(defn repl-run [state read-line-fn print-fn eprint-fn]
  (each line (banner-lines state)
    (print-fn (string line "\n")))
  (var done false)
  (while (not done)
    (print-fn "λ> ")
    (let [[ok line] (protect (read-line-fn))]
      (cond
        (not ok) (set done true)
        (nil? line) (set done true)
        (do
          (let [trimmed (string/trim line)]
            (cond
              (= trimmed "") nil
              (or (= trimmed "(quit)") (= trimmed "quit")) (set done true)
              (let [res (eval-line state trimmed)]
                (if (res :ok)
                  (print-fn (string "=> " (res :output) "\n"))
                  (eprint-fn (string "! " (res :error) "\n"))))))))))
  (print-fn "\nMachine halted. Sealing final state...\n")
  (let [[ok res] (protect ((get (state :deps) :checkpoint-fn) "REPL"))]
    (if ok
      (let [stats ((get (state :deps) :stats-fn))]
        (print-fn (string "Final world state sealed. Chain length: "
                          (stats :chain-length) "\n")))
      (eprint-fn (string "Seal failed: " res "\n"))))
  {:history (tuple ;(state :history)) :halted true})

# Thin stdio entry point (original: lisp_bin.rs main).
(defn run-stdio [deps]
  (repl-run (repl-new deps)
            (fn [] (file/read stdin :line))
            (fn [s] (prin s) (flush))
            (fn [s] (eprin s) (flush))))
