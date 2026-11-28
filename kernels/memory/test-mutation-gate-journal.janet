# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-mutation-gate-journal.janet —
# reference equivalence tests for K113 (mutation gate +
# journal + rollback/replay).
#
# References:
#  R1 — skclisp-formal/runtime/mutation-model.lisp:
#       8 checks, apply-mutation-gate, journal ops,
#       commit-generation, generation-lookup, rollback,
#       atomic-mutation, 7 named operations, T08/T09/T11.
#  R2 — kernels/memory/mutation-journal.janet (K24):
#       create-mutation-event / mutation-gate-passed? /
#       journal-append.
#  R3 — kernels/memory/replay.janet (K26):
#       replay-mutations / rollback-to-generation /
#       validate-replay.
#
# Run: janet test-mutation-gate-journal.janet (from kernels/memory/).

(import ./mutation-gate-journal :as g)
(import ./world-construction :as wc)
(import ./mutation-journal :as k24)
(import ./replay :as k26)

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

# Helper: a world with one rooted cons cell (id 1), so the
# strict K114 invariants hold and the gate can run.
(defn rooted-world []
  (let [world (wc/make-world)
        [w1 id1] (wc/allocate-object world (wc/make-cons nil nil))
        w2 (let [c (table ;(kvs w1))]
             (put c :root-set @[id1])
             c)]
    [w2 id1]))

(defn main [& args]
  # --- the 8 checks, individually (R1 Part 1) ---
  (let [[world id1] (rooted-world)
        cons1 (wc/get-object world id1)]
    (check "check-1-exists" (g/check-target-exists world id1 false) true)
    (check "check-1-missing" (g/check-target-exists world 999 false) false)
    (check "check-1-alloc" (g/check-target-exists world 999 true) true)
    (check "check-2-match"
           (g/check-old-digest-matches world id1 (g/object-digest cons1)) true)
    (check "check-2-mismatch"
           (g/check-old-digest-matches world id1 "deadbeef") false)
    # D12: a missing object digests as "".
    (check "check-2-missing-empty"
           (g/check-old-digest-matches world 999 "") true)
    (check "check-2-missing-nonempty"
           (g/check-old-digest-matches world 999 "x") false)
    (check "check-3-nil" (g/check-well-formed nil) true)
    (check "check-3-cons" (g/check-well-formed (wc/make-cons nil nil)) true)
    (check "check-3-malformed"
           (g/check-well-formed {:kind :nope}) false)
    (check "check-4-cons-ok"
           (g/check-references-exist world (wc/make-cons id1 nil)) true)
    (check "check-4-cons-dangling"
           (g/check-references-exist world (wc/make-cons 999 nil)) false)
    (check "check-4-vector-ok"
           (g/check-references-exist world (wc/make-vector-obj 1 id1)) true)
    (check "check-5-code-valid"
           (g/check-code-valid
             (wc/make-code-object "c" 0 [(wc/make-instruction :halt)] [])) true)
    (check "check-5-code-invalid"
           (g/check-code-valid
             (wc/make-code-object "c" 0 [{:kind :instruction :opcode :frob
                                          :operands []}] [])) false)
    (check "check-6-invariants" (g/check-invariants-preserved world) true)
    (check "check-7-absent" (g/check-mutation-event-created world 1) false)
    (check "check-8-advanced" (g/check-generation-advanced 0 1) true)
    (check "check-8-not-advanced" (g/check-generation-advanced 1 1) false)
    # Digests are real SHA-256 hex (D2), not printed strings.
    (check "digest-length" (length (g/object-digest cons1)) 64)
    (check "digest-deterministic"
           (= (g/object-digest cons1) (g/object-digest cons1)) true)
    (check "digest-differs"
           (not= (g/object-digest cons1)
                 (g/object-digest (wc/make-cons 9 9))) true))

  # --- apply-mutation-gate: accept path (R1 Part 2) ---
  (let [[world id1] (rooted-world)
        cons1 (wc/get-object world id1)
        req {:mutation-id 1 :actor 0 :target id1 :operation :replace-object
             :replacement (wc/make-cons "x" "y")
             :old-digest (g/object-digest cons1)}
        res (g/apply-mutation-gate world req)]
    (check "gate-accepted" (res :accepted) true)
    (check "gate-new-generation" (res :new-generation) 1)
    (check "gate-event-before" ((res :mutation-event) :generation-before) 0)
    (check "gate-event-after" ((res :mutation-event) :generation-after) 1)
    (check "gate-event-accepted" ((res :mutation-event) :accepted) true)
    # D5: the event carries the replacement for replay.
    (check "gate-event-replacement"
           ((res :mutation-event) :replacement) (wc/make-cons "x" "y"))
    (check "gate-new-world-object"
           (wc/get-object (res :new-world) id1) (wc/make-cons "x" "y"))
    (check "gate-new-world-generation" ((res :new-world) :generation) 1)
    (check "gate-new-world-journal"
           (length ((res :new-world) :mutation-journal)) 1)
    # D1: the input world is unchanged.
    (check "gate-input-unchanged-object"
           (wc/get-object world id1) cons1)
    (check "gate-input-unchanged-generation" (world :generation) 0)
    (check "gate-input-unchanged-journal"
           (length (world :mutation-journal)) 0)
    # D4: the event is verifiably in the new journal.
    (check "gate-event-in-journal"
           (g/check-mutation-event-created (res :new-world) 1) true))

  # --- apply-mutation-gate: rejection paths ---
  (let [[world id1] (rooted-world)]
    (check "reject-target-missing"
           ((g/apply-mutation-gate
              world {:mutation-id 1 :actor 0 :target 999
                     :operation :replace-object
                     :replacement (wc/make-cons "u" "v")}) :rejection-reason)
           "target does not exist and allocation not requested")
    (check "reject-digest-mismatch"
           ((g/apply-mutation-gate
              world {:mutation-id 1 :actor 0 :target id1
                     :operation :replace-object
                     :replacement (wc/make-cons "u" "v")
                     :old-digest "nope"}) :rejection-reason)
           "old digest mismatch: concurrent mutation detected")
    (check "reject-malformed"
           ((g/apply-mutation-gate
              world {:mutation-id 1 :actor 0 :target id1
                     :operation :replace-object
                     :replacement {:kind :nope}}) :rejection-reason)
           "replacement object is malformed")
    (check "reject-dangling"
           ((g/apply-mutation-gate
              world {:mutation-id 1 :actor 0 :target id1
                     :operation :replace-object
                     :replacement (wc/make-cons 999 nil)}) :rejection-reason)
           "replacement contains dangling references")
    # A rejected gate changes nothing (atomicity).
    (let [res (g/apply-mutation-gate
                world {:mutation-id 1 :actor 0 :target 999
                       :operation :replace-object
                       :replacement (wc/make-cons "u" "v")})]
      (check "reject-accepted-false" (res :accepted) false)
      (check "reject-new-world-nil" (res :new-world) nil)
      (check "reject-world-unchanged" (world :generation) 0)))

  # --- journal ops (R1 Part 3) ---
  (let [[world id1] (rooted-world)
        res (g/apply-mutation-gate
              world {:mutation-id 5 :actor 0 :target id1
                     :operation :replace-object
                     :replacement (wc/make-cons "x" "y")})
        w1 (res :new-world)
        evt (g/journal-get w1 0)]
    (check "journal-length" (g/journal-length w1) 1)
    (check "journal-get-id" (evt :mutation-id) 5)
    (check "journal-get-oob" (g/journal-get w1 9) nil)
    (check "journal-validate-sequence" (g/journal-validate-sequence w1) true)
    (check "journal-slice" (g/journal-slice w1 0 1) [(g/journal-get w1 0)])
    (check "journal-slice-clamped"
           (length (g/journal-slice w1 0 99)) 1)
    # journal-append returns a NEW world (D1).
    (let [evt2 (struct ;(kvs (wc/make-mutation-event
                               6 0 id1 :replace-object))
                      :generation-before 1 :generation-after 2
                      :accepted true)
          w2 (g/journal-append w1 evt2)]
      (check "journal-append-new-length" (g/journal-length w2) 2)
      (check "journal-append-input-unchanged" (g/journal-length w1) 1)
      (check "journal-append-sequence-ok"
             (g/journal-validate-sequence w2) true)))

  # --- generation semantics (R1 Part 4) ---
  (let [[world id1] (rooted-world)
        res (g/apply-mutation-gate
              world {:mutation-id 1 :actor 0 :target id1
                     :operation :replace-object
                     :replacement (wc/make-cons "x" "y")})
        w1 (res :new-world)]
    (check "generation-lookup"
           (length (g/generation-lookup w1 1)) 1)
    (check "generation-lookup-miss"
           (length (g/generation-lookup w1 2)) 0)
    (check "generation-checkpoint"
           (g/generation-checkpoint w1)
           {:generation 1 :journal-length 1 :object-count 1})
    (let [w2 (g/commit-generation w1 [])]
      (check "commit-generation" (w2 :generation) 2)
      (check "commit-generation-journal"
             (length (w2 :mutation-journal)) 1)))

  # --- rollback / replay (R1 Part 5, D5) ---
  (let [[world id1] (rooted-world)
        r1 (g/apply-mutation-gate
             world {:mutation-id 1 :actor 0 :target id1
                    :operation :replace-object
                    :replacement (wc/make-cons "x" "y")
                    :old-digest (g/object-digest (wc/make-cons nil nil))})
        w1 (r1 :new-world)
        # Root the new object too so the second gate's invariant
        # check (strict reachability) passes.
        w1r (let [c (table ;(kvs w1))]
              (put c :root-set @[id1])
              c)
        r2 (g/apply-mutation-gate
             w1r {:mutation-id 2 :actor 0 :target id1
                  :operation :replace-object
                  :replacement (wc/make-cons "p" "q")
                  :old-digest (g/object-digest (wc/make-cons "x" "y"))})
        w2 (r2 :new-world)]
    (check "rollback-precondition-ok"
           (g/rollback-precondition-met w2 1) true)
    (check "rollback-precondition-forward"
           (g/rollback-precondition-met w2 2) false)
    (check "rollback-precondition-negative"
           (g/rollback-precondition-met w2 -1) false)
    # Rebuild at generation 1 from the initial world: the
    # replayed target holds the FIRST replacement (D5 — the
    # original stored nil here).
    (let [rb (g/rebuild-world-at-generation w2 1 world)]
      (check "rebuild-generation" (rb :generation) 1)
      (check "rebuild-object"
             (wc/get-object rb id1) (wc/make-cons "x" "y"))
      (check "rebuild-correctness"
             (g/validate-rollback-correctness w2 rb 1) true))
    (let [rb2 (g/rebuild-world-at-generation w2 2 world)]
      (check "rebuild-gen-2-object"
             (wc/get-object rb2 id1) (wc/make-cons "p" "q"))))

  # --- atomic-mutation (R1 Part 6) ---
  (let [[world id1] (rooted-world)
        ok (g/atomic-mutation
             world {:mutation-id 1 :actor 0 :target id1
                    :operation :replace-object
                    :replacement (wc/make-cons "x" "y")})
        bad (g/atomic-mutation
              world {:mutation-id 1 :actor 0 :target 999
                     :operation :replace-object
                     :replacement (wc/make-cons "u" "v")})]
    (check "atomic-accepted" (ok :accepted) true)
    (check "atomic-new-digest-length" (length (ok :new-digest)) 64)
    (check "atomic-new-digest-differs"
           (not= (ok :new-digest) (g/world-digest world)) true)
    (check "atomic-rejected" (bad :accepted) false)
    (check "atomic-rejected-world-is-original" (bad :world) world)
    (check "atomic-rejected-digest"
           (bad :world-digest) (g/world-digest world)))

  # --- named operations (R1 Part 7) ---
  (let [[world id1] (rooted-world)]
    # allocate: D6 advances next-object-id.
    (let [[w1 oid ok] (g/mutation-allocate-object world 0 (wc/make-cons "a" "b"))]
      (check "alloc-ok" ok true)
      (check "alloc-oid" oid 2)
      (check "alloc-next-advanced" (w1 :next-object-id) 3)
      (check "alloc-generation" (w1 :generation) 1)
      (let [[w2 oid2 ok2] (g/mutation-allocate-object w1 0 (wc/make-cons "c" "d"))]
        (check "alloc-second-ok" ok2 true)
        (check "alloc-second-oid" oid2 3)
        (check "alloc-second-next" (w2 :next-object-id) 4)))
    # replace-object: D7 advances next-mutation-id.
    (let [[w1 evt ok] (g/mutation-replace-object
                        world 0 id1 (wc/make-cons "x" "y") nil)]
      (check "replace-ok" ok true)
      (check "replace-event-id" (evt :mutation-id) 1)
      (check "replace-next-mutation-id" (w1 :next-mutation-id) 2)
      (check "replace-object" (wc/get-object w1 id1) (wc/make-cons "x" "y")))
    # update-binding: D8 carries the new value.
    (let [env-id id1
          [w0 _] (wc/allocate-object world (wc/make-environment))
          _ nil
          # Rebuild: put the env in the store at id 2 and root it.
          wenv (let [c (table ;(kvs w0))]
                 (put c :root-set @[id1 2])
                 c)
          [w1 evt ok] (g/mutation-update-binding wenv 0 2 :x 99 nil)]
      (check "update-binding-ok" ok true)
      (check "update-binding-value"
             (get ((wc/get-object w1 2) :bindings) :x) 99)
      (check "update-binding-env-intact"
             (= ((wc/get-object w1 2) :kind) :environment) true))
    # patch-code: D9 patches a copy of the code object.
    (let [code (wc/make-code-object "c" 0 [(wc/make-instruction :push 1)
                                           (wc/make-instruction :halt)] [])
          [w0 code-id] (wc/allocate-object world code)
          wcode (let [c (table ;(kvs w0))]
                  (put c :root-set @[id1 code-id])
                  c)
          [w1 evt ok] (g/mutation-patch-code
                        wcode 0 code-id 0 [(wc/make-instruction :push 2)] nil)]
      (check "patch-ok" ok true)
      (check "patch-instructions"
             ((wc/get-object w1 code-id) :instructions)
             [(wc/make-instruction :push 2) (wc/make-instruction :halt)])
      (check-err "patch-out-of-bounds"
                 (fn [] (g/mutation-patch-code
                          wcode 0 code-id 5 [(wc/make-instruction :halt)] nil))
                 "patch range out of bounds"))
    # install-code / replace-function.
    (let [code (wc/make-code-object "c" 0 [(wc/make-instruction :halt)] [])
          [w1 evt ok] (g/mutation-install-code world 0 code)]
      (check "install-code-ok" ok true)
      (check "install-code-registered"
             (get (w1 :code-registry) 1) code)
      (check "install-code-next" (w1 :next-code-id) 2)
      (check "install-code-generation" (w1 :generation) 1))
    (let [code (wc/make-code-object "f" 0 [(wc/make-instruction :halt)] [])
          cl (wc/make-closure code (wc/make-environment))
          [w1 evt ok] (g/mutation-replace-function world 0 :my-fn cl)]
      (check "replace-fn-ok" ok true)
      (check "replace-fn-binding"
             (get ((w1 :global-environment) :bindings) :my-fn) cl)
      (check "replace-fn-generation" (w1 :generation) 1)))

  # --- evidence T08/T09/T11 (R1 Part 8) ---
  (let [[world id1] (rooted-world)
        res (g/apply-mutation-gate
              world {:mutation-id 1 :actor 0 :target id1
                     :operation :replace-object
                     :replacement (wc/make-cons "x" "y")})
        w1 (res :new-world)
        evt (res :mutation-event)]
    (check "t08-found" (g/evidence-t08-journal-completeness w1 true 1) true)
    (check "t08-missing" (g/evidence-t08-journal-completeness w1 true 9) false)
    (check "t08-no-change" (g/evidence-t08-journal-completeness w1 false 9) true)
    (check "t11-monotonic" (g/evidence-t11-generation-monotonicity w1 evt) true)
    (let [bad (g/atomic-mutation
                world {:mutation-id 1 :actor 0 :target 999
                       :operation :replace-object
                       :replacement (wc/make-cons "u" "v")})]
      (check "t09-failed-atomic"
             (g/evidence-t09-failed-mutation-atomicity world bad) true)))

  # --- relationship to K24 (R2): the same event passes K24's gate ---
  (k24/reset-mutation-counter!)
  (let [[world id1] (rooted-world)
        res (g/apply-mutation-gate
              world {:mutation-id 1 :actor 0 :target id1
                     :operation :replace-object
                     :replacement (wc/make-cons "x" "y")})
        evt (res :mutation-event)
        # K24's event shape: same generation/digest/operation fields.
        k24evt (k24/create-mutation-event
                 (evt :generation-before) (evt :generation-after)
                 (evt :target) (string (evt :operation))
                 (evt :old-digest) (evt :new-digest))]
    (check "k24-gate-passes-k113-event"
           (k24/mutation-gate-passed? k24evt) true)
    (check "k24-journal-append-k113-event"
           (length (k24/journal-append [] k24evt)) 1)
    # And K24's gate rejects a K113 event whose digests match
    # (old == new cannot happen for a real replacement).
    (check "k24-gate-rejects-equal-digests"
           (k24/mutation-gate-passed?
             (k24/create-mutation-event 0 1 :t "set" "same" "same")) false))

  # --- relationship to K26 (R3): K113's journal replays under K26 ---
  (let [[world id1] (rooted-world)
        r1 (g/apply-mutation-gate
             world {:mutation-id 1 :actor 0 :target id1
                    :operation :replace-object
                    :replacement (wc/make-cons "x" "y")})
        w1 (r1 :new-world)
        w1r (let [c (table ;(kvs w1))]
              (put c :root-set @[id1])
              c)
        r2 (g/apply-mutation-gate
             w1r {:mutation-id 2 :actor 0 :target id1
                  :operation :replace-object
                  :replacement (wc/make-cons "p" "q")
                  :old-digest (g/object-digest (wc/make-cons "x" "y"))})
        w2 (r2 :new-world)
        w2r (let [c (table ;(kvs w2))]
              (put c :root-set @[id1])
              c)
        r3 (g/apply-mutation-gate
             w2r {:mutation-id 3 :actor 0 :target id1
                  :operation :replace-object
                  :replacement (wc/make-cons "m" "n")
                  :old-digest (g/object-digest (wc/make-cons "p" "q"))})
        w3 (r3 :new-world)
        journal (w3 :mutation-journal)
        base {:world-generation 0 :mutation-log []}
        replayed (k26/replay-mutations base journal)]
    (check "k26-replay-k113-journal-generation"
           (replayed :world-generation) 3)
    (check "k26-replay-k113-journal-log"
           (length (replayed :mutation-log)) 3)
    (check "k26-validate-replay"
           (k26/validate-replay base journal {:world-generation 3}) true)
    # K26's rollback keeps K26's strict `<` filter (its
    # documented off-by-one): rolling a generation-3 world
    # back to 2 keeps only the generation-1 event.
    (let [rb (k26/rollback-to-generation replayed 2)]
      (check "k26-rollback-generation" (rb :world-generation) 2)
      (check "k26-rollback-log-length" (length (rb :mutation-log)) 1)
      (check "k26-rollback-kept-event"
             ((first (rb :mutation-log)) :generation-after) 1)))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
