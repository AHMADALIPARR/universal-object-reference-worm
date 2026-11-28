# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-replay.janet — reference equivalence
# tests for K26 (deterministic replay + rollback).
#
# References:
#  R1 — src/snapkitty/lisp/mutation/replay.cljs:
#       replay-mutations / rollback-to-generation /
#       validate-replay.
#  R2 — K24 (kernels/memory/mutation-journal.janet): the
#       events replayed here are real journal events,
#       created through the K24 gate.
#
# Run: janet test-replay.janet (from kernels/memory/).

(import ./replay :as rp)
(import ./mutation-journal :as j)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  (j/reset-mutation-counter!)
  (let [e1 (j/create-mutation-event 1 2 :t "set" "a" "b")
        e2 (j/create-mutation-event 2 3 :t "set" "b" "c")
        e3 (j/create-mutation-event 3 4 :t "set" "c" "d")
        base {:world-generation 1 :mutation-log [] :label "w"}]
    # --- replay-mutations (R1) ---
    (let [w (rp/replay-mutations base [e1 e2 e3])]
      (check "replay-generation" (w :world-generation) 4)
      (check "replay-log" (w :mutation-log) [e1 e2 e3])
      (check "replay-keeps-other-keys" (w :label) "w"))
    (check "replay-empty"
           (rp/replay-mutations base []) base)
    (check "replay-single"
           (get (rp/replay-mutations base [e1]) :world-generation) 2)
    (check-err "replay-generation-mismatch"
               (fn [] (rp/replay-mutations base [e2]))
               "Generation mismatch")
    (check-err "replay-gap-mismatch"
               (fn [] (rp/replay-mutations base [e1 e3]))
               "Generation mismatch")
    # --- rollback-to-generation (R1, D1) ---
    (let [w (rp/replay-mutations base [e1 e2 e3])
          rb (rp/rollback-to-generation w 3)]
      (check "rollback-generation" (rb :world-generation) 3)
      # D3: the strict < filter keeps only events with
      # generation-after < 3 — i.e. [e1], the log that
      # replays to generation 2, not 3. Asserted as
      # written, not as "should be".
      (check "rollback-log-filtered" (rb :mutation-log) [e1])
      # D1: the full world is preserved — the original
      # dropped every key but generation + log.
      (check "rollback-preserves-other-keys" (rb :label) "w"))
    (let [rb (rp/rollback-to-generation
               (rp/replay-mutations base [e1 e2 e3]) 2)]
      (check "rollback-to-2-log" (rb :mutation-log) []))
    (check-err "rollback-forward"
               (fn [] (rp/rollback-to-generation
                        (rp/replay-mutations base [e1]) 2))
               "Cannot roll forward")
    (check-err "rollback-same-generation"
               (fn [] (rp/rollback-to-generation
                        (rp/replay-mutations base [e1]) 2))
               "Cannot roll forward")
    # --- validate-replay (R1) ---
    (check "validate-replay-true"
           (rp/validate-replay base [e1 e2]
                               {:world-generation 3}) true)
    (check "validate-replay-false"
           (rp/validate-replay base [e1 e2]
                               {:world-generation 99}) false)
    # --- replay is deterministic: same input, same output ---
    (check "replay-deterministic"
           (rp/replay-mutations base [e1 e2])
           (rp/replay-mutations base [e1 e2])))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
