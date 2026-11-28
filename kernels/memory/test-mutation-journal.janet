# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-mutation-journal.janet — reference
# equivalence tests for K24 (mutation journal gate).
#
# References:
#  R1 — src/snapkitty/lisp/mutation/journal.cljs:
#       MutationEvent / next-mutation-id /
#       create-mutation-event / mutation-gate-passed? /
#       journal-append.
#
# Run: janet test-mutation-journal.janet (from kernels/memory/).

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
  # --- counter (R1, D1) ---
  (check "next-id-1" (j/next-mutation-id) 1)
  (check "next-id-2" (j/next-mutation-id) 2)
  (check "next-id-3" (j/next-mutation-id) 3)
  (j/reset-mutation-counter!)
  # --- create-mutation-event (R1, D2) ---
  (let [e (j/create-mutation-event 1 2 :obj-x "set" "aaa" "bbb")]
    (check "create-id" (e :mutation-id) 1)
    (check "create-before" (e :generation-before) 1)
    (check "create-after" (e :generation-after) 2)
    (check "create-actor-default" (e :actor) 0)
    (check "create-target" (e :target) :obj-x)
    (check "create-operation" (e :operation) "set")
    (check "create-old-digest" (e :old-digest) "aaa")
    (check "create-new-digest" (e :new-digest) "bbb")
    (check "create-precondition-default" (e :precondition) "")
    (check "create-proof-default" (e :proof-receipt) nil)
    (check "create-timestamp-default" (e :timestamp-policy) 0))
  (let [e2 (j/create-mutation-event 2 3 :obj-y "del" "bbb" "ccc")]
    (check "create-id-increments" (e2 :mutation-id) 2))
  # --- the gate (R1) ---
  (check "gate-passes"
         (j/mutation-gate-passed?
           (j/create-mutation-event 1 2 :t "set" "a" "b")) true)
  (check "gate-fails-equal-generations"
         (j/mutation-gate-passed?
           (j/create-mutation-event 2 2 :t "set" "a" "b")) false)
  (check "gate-fails-backwards-generations"
         (j/mutation-gate-passed?
           (j/create-mutation-event 3 2 :t "set" "a" "b")) false)
  (check "gate-fails-equal-digests"
         (j/mutation-gate-passed?
           (j/create-mutation-event 1 2 :t "set" "a" "a")) false)
  (check "gate-fails-empty-operation"
         (j/mutation-gate-passed?
           (j/create-mutation-event 1 2 :t "" "a" "b")) false)
  # --- journal-append (R1, D3) ---
  (let [e1 (j/create-mutation-event 1 2 :t "set" "a" "b")
        e2 (j/create-mutation-event 2 3 :t "set" "b" "c")
        j0 []
        j1 (j/journal-append j0 e1)
        j2 (j/journal-append j1 e2)]
    (check "append-extends" (length j1) 1)
    (check "append-extends-2" (length j2) 2)
    (check "append-keeps-events" j2 [e1 e2])
    (check "append-does-not-mutate-input" j0 [])
    (check "append-preserves-first" (first j2) e1))
  (check-err "append-gate-failure"
             (fn [] (j/journal-append
                      []
                      (j/create-mutation-event 2 2 :t "set" "a" "b")))
             "Mutation gate failed")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
