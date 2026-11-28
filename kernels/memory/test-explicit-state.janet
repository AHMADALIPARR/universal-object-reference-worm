# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-explicit-state.janet — reference
# equivalence tests for K23 (explicit machine state +
# stack ops).
#
# References:
#  R1 — src/snapkitty/lisp/machine/explicit_state.cljs:
#       MachineState / initial-state / push-value /
#       pop-value / push-frame / pop-frame / well-formed?
#
# Run: janet test-explicit-state.janet (from kernels/memory/).

(import ./explicit-state :as st)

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
  # --- initial-state (R1) ---
  (let [s (st/initial-state)]
    (check "init-generation" (s :world-generation) 1)
    (check "init-control" (s :control) :fetch)
    (check "init-value-stack" (s :value-stack) [])
    (check "init-frame-stack" (s :frame-stack) [])
    (check "init-environment" (s :environment) 0)
    (check "init-heap" (s :heap) {})
    (check "init-code-store" (s :code-store) {})
    (check "init-pc" (s :program-counter) [0 0])
    (check "init-dynamic-context" (s :dynamic-context) {})
    (check "init-handlers" (s :handlers) [])
    (check "init-pending-effects" (s :pending-effects) [])
    (check "init-mutation-log" (s :mutation-log) [])
    (check "init-status" (s :status) :running))
  # --- push/pop value (R1) ---
  (let [s0 (st/initial-state)
        s1 (st/push-value s0 10)
        s2 (st/push-value s1 20)]
    (check "push-does-not-mutate" (s0 :value-stack) [])
    (check "push-one" (s1 :value-stack) [10])
    (check "push-two" (s2 :value-stack) [10 20])
    (let [[v s3] (st/pop-value s2)]
      (check "pop-returns-top" v 20)
      (check "pop-state" (s3 :value-stack) [10])
      (let [[v2 s4] (st/pop-value s3)]
        (check "pop-second" v2 10)
        (check "pop-empty-stack" (s4 :value-stack) []))))
  (check-err "pop-value-underflow"
             (fn [] (st/pop-value (st/initial-state))) "Value stack underflow")
  # --- push/pop frame (R1) ---
  (let [s0 (st/initial-state)
        s1 (st/push-frame s0 {:frame 1})
        s2 (st/push-frame s1 {:frame 2})]
    (check "push-frame" (s2 :frame-stack) [{:frame 1} {:frame 2}])
    (let [[f s3] (st/pop-frame s2)]
      (check "pop-frame-returns-top" f {:frame 2})
      (check "pop-frame-state" (s3 :frame-stack) [{:frame 1}])))
  (check-err "pop-frame-underflow"
             (fn [] (st/pop-frame (st/initial-state))) "Frame stack underflow")
  # --- well-formed? (R1, D2) ---
  # The initial state is NOT well-formed: pc [0 0] and
  # status :running — the original's predicate, kept as-is.
  (check "well-formed-initial-false"
         (st/well-formed? (st/initial-state)) false)
  (check "well-formed-halted-true"
         (st/well-formed?
           (struct ;(kvs (st/initial-state)) :status :halted)) true)
  (check "well-formed-pc-moved-true"
         (st/well-formed?
           (struct ;(kvs (st/initial-state)) :program-counter [1 0])) true)
  (check "well-formed-generation-zero-false"
         (st/well-formed?
           (struct ;(kvs (st/initial-state))
                   :world-generation 0
                   :program-counter [1 0])) false)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
