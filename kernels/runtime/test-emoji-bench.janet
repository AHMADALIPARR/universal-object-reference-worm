# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-emoji-bench.janet — reference
# equivalence tests for K38 (emoji-bench.janet).
#
# References:
#  R1 — src/snapkitty/lisp/emojiscript_adapter.cljs:
#       bench-emoji-program returns {:source :iterations
#       :total-time-ms :avg-time-ms :ops-per-sec} with
#       total = end - start, avg = total/iterations,
#       ops/sec = 1000 * iterations/total.
#  R2 — audit/kernels.md K38: the docstring promises a
#       :result key the map lacks; total = 0 ms yields
#       Infinity for ops/sec; no tests in scope.
#
# The clock and executor are injected stubs, so every
# timing below is exact and computed, not measured.
#
# Run: janet test-emoji-bench.janet
#      (from kernels/runtime/).

(import ./emoji-bench :as b)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

# A clock that advances by `step` ms per call.
(defn stepping-clock [start step]
  (let [now @[start]]
    (fn []
      (let [t (get now 0)]
        (put now 0 (+ t step))
        t))))

# An executor that counts calls and returns its call count.
(defn counting-executor []
  (let [calls @[0]]
    {:calls calls
     :fn (fn [bytecode]
           (put calls 0 (+ (get calls 0) 1))
           (get calls 0))}))

(defn stub-compile [source]
  {:bytecode (string "BC:" source)})

(defn main [& args]
  # --- the R1 math, exactly ---
  (let [clock (stepping-clock 1000 5)
        ex (counting-executor)
        r (b/bench-emoji-program "🔢6 🔢7 ✖️ ↩️" 10 stub-compile
                                 (ex :fn) clock)]
    # start 1000, end 1005 (one 5 ms step between the two
    # clock reads): total 5, avg 0.5, ops/sec 2000.
    (check "total" (r :total-time-ms) 5)
    (check "avg" (r :avg-time-ms) 0.5)
    (check "ops-per-sec" (r :ops-per-sec) 2000)
    (check "source" (r :source) "🔢6 🔢7 ✖️ ↩️")
    (check "iterations" (r :iterations) 10)
    (check "executor-called-10-times" (get (ex :calls) 0) 10)
    # D1: the last execution result is kept (the original
    # drops it).
    (check "result-kept" (r :result) 10))
  # One iteration.
  (let [clock (stepping-clock 0 250)
        ex (counting-executor)
        r (b/bench-emoji-program "src" 1 stub-compile (ex :fn) clock)]
    (check "single-total" (r :total-time-ms) 250)
    (check "single-avg" (r :avg-time-ms) 250)
    (check "single-ops" (r :ops-per-sec) 4)
    (check "single-result" (r :result) 1))
  # Fractional average.
  (let [clock (stepping-clock 0 7)
        ex (counting-executor)
        r (b/bench-emoji-program "src" 3 stub-compile (ex :fn) clock)]
    (check "frac-total" (r :total-time-ms) 7)
    (check-close "frac-avg" (r :avg-time-ms) (/ 7 3) 1e-12)
    (check-close "frac-ops" (r :ops-per-sec) (* 1000 (/ 3 7)) 1e-9))
  # The compiled bytecode is what the executor receives.
  (let [seen @[nil]
        clock (stepping-clock 0 10)
        r (b/bench-emoji-program "my-src" 2 stub-compile
                                 (fn [bc] (put seen 0 bc) :done)
                                 clock)]
    (check "executor-gets-bytecode" (get seen 0) "BC:my-src")
    (check "result-is-last" (r :result) :done))
  # D2: total 0 ms -> ops/sec 0, not Infinity.
  (let [clock (stepping-clock 500 0)
        ex (counting-executor)
        r (b/bench-emoji-program "src" 4 stub-compile (ex :fn) clock)]
    (check "zero-total" (r :total-time-ms) 0)
    (check "zero-avg" (r :avg-time-ms) 0)
    (check "zero-ops-guarded" (r :ops-per-sec) 0))
  # D3: non-positive iterations error.
  (check-err "zero-iterations"
             (fn [] (b/bench-emoji-program "src" 0 stub-compile
                                          (fn [bc] :x)
                                          (stepping-clock 0 1)))
             "iterations must be positive")
  (check-err "negative-iterations"
             (fn [] (b/bench-emoji-program "src" -3 stub-compile
                                          (fn [bc] :x)
                                          (stepping-clock 0 1)))
             "iterations must be positive")
  # A throwing executor propagates (the original has no
  # try/catch around the loop either).
  (check-err "executor-throws"
             (fn [] (b/bench-emoji-program "src" 2 stub-compile
                                          (fn [bc] (error "boom"))
                                          (stepping-clock 0 1)))
             "boom")
  # A throwing compiler propagates before any execution.
  (let [calls @[0]]
    (check-err "compiler-throws"
               (fn [] (b/bench-emoji-program
                        "src" 2
                        (fn [s] (error "compile boom"))
                        (fn [bc] (put calls 0 (+ (get calls 0) 1)))
                        (stepping-clock 0 1)))
               "compile boom")
    (check "compiler-throws-before-exec" (get calls 0) 0))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
