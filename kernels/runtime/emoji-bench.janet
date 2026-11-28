# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: total-time-ms equals end minus start, avg-time-ms equals total divided by iterations, ops-per-sec equals 1000 times iterations divided by total (0 when total is 0), and :result is the last execution result.

# kernels/runtime/emoji-bench.janet — K38: Emoji benchmark
# timing.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/emojiscript_adapter.cljs
#     (bench-emoji-program)
# See audit/kernels.md K38 and the 13-point analysis there.
#
# Only `bench-emoji-program` is translated (the task
# scope). The compile and execute steps are injected
# functions and the clock is injected, so the benchmark
# is deterministic in tests and measures a real executor
# in production.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The docstring promises a `:result` key but the
#      returned map has none — the `doseq` discards every
#      execution result (audit K38 point 3). The Janet
#      version KEEPS the last execution result under
#      `:result` (audit K38 point 13: "keep the last
#      execution result if :result is wanted").
#  D2. Division by zero is GUARDED (audit K38 point 13).
#      When the total is 0 ms the original yields
#      Infinity for ops/sec. The Janet version reports
#      0 ops/sec — an honest "too fast to measure" rather
#      than an infinite rate. avg is 0 in that case, as
#      in the original (0 / iterations).
#  D3. Iterations must be positive. The original assumes
#      iterations > 0; with 0 it would divide by zero for
#      the average. The Janet version errors
#      "iterations must be positive".
#  D4. The clock is injected (a fn [] -> ms) instead of
#      js/Date.now, and the executor is injected
#      (compile-fn: source -> {:bytecode ...},
#      execute-fn: bytecode -> result) instead of the
#      EmojiScript compiler/executor. A monotonic clock
#      should be supplied in production (audit K38
#      point 13); the injected clock makes that the
#      caller's choice and keeps tests deterministic.

(defn bench-emoji-program [source iterations compile-fn execute-fn clock-fn]
  # Benchmark an EmojiScript program.
  # Returns {:source :iterations :total-time-ms
  #          :avg-time-ms :ops-per-sec :result} where
  # :result is the LAST execution's result (see D1).
  (if (or (nil? iterations) (<= iterations 0))
    (error "iterations must be positive"))
  (let [compiled (compile-fn source)
        bytecode (compiled :bytecode)
        start (clock-fn)]
    (var result nil)
    (for i 0 iterations
      (set result (execute-fn bytecode)))
    (let [end (clock-fn)
          total (- end start)]
      {:source source
       :iterations iterations
       :total-time-ms total
       :avg-time-ms (/ total iterations)
       :ops-per-sec (if (= total 0) 0 (* 1000 (/ iterations total)))
       :result result})))
