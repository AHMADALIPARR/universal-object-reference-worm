# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: An accepted mutation advances the generation by exactly 1 and appends exactly one journal event; a rejected mutation leaves the world unchanged (atomicity).

# kernels/memory/mutation-gate-journal.janet — K113:
# Mutation gate + journal + rollback/replay.
#
# Native Janet synthesis of the original:
#   skclisp-formal/runtime/mutation-model.lisp
#     (8-check mutation gate, journal ops, generation
#     semantics, rollback/replay, atomicity, 7 named
#     mutation operations, T08/T09/T11 evidence)
# See audit/kernels.md K113.
#
# Contracts: a mutation-request is a table/struct with
# :mutation-id :actor :target :operation :replacement
# :old-digest :allocation-requested. apply-mutation-gate
# returns {:accepted :rejection-reason :mutation-event
# :new-world :new-generation}; on rejection :new-world is
# nil and the input world is untouched. Worlds are the
# K114 tables (kernels/memory/world-construction.janet).
# Digests are real SHA-256 hex of the canonical encoding
# (K21's canonical, shared with K22) — not printed
# representations.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. REAL COPY SEMANTICS. The original's copy-structure
#      is shallow, so the input world's object-store table
#      IS mutated by an accepted gate (audit K113 point
#      3/4). The Janet gate works on K114's copy-world
#      (fresh registries), so the input world is unchanged.
#      journal-append returns a NEW world instead of
#      mutating in place (audit K113 point 13).
#  D2. REAL DIGESTS. The original digests are (format nil
#      "~A" obj) — printed strings. The Janet digests are
#      SHA-256 hex of the canonical encoding, via the
#      repo's own worm_sha256 module.
#  D3. CHECK 3 IS REAL. The original's check-well-formed
#      is the constant t. The Janet version runs the K114
#      tag check (validate-value-tags); a nil replacement
#      is well-formed (it means "no replacement carried").
#  D4. CHECK 7 IS REAL. The original's
#      check-mutation-event-created is the constant t with
#      a "caller must create event" comment. The Janet
#      version verifies the event id is present in the
#      journal after append.
#  D5. REPLAY CARRIES THE REPLACEMENT. The original's
#      rebuild-world-at-generation stores nil over every
#      replayed target (audit K113 point 3): its
#      mutation-event has no field to replay from. The
#      Janet event gains a :replacement slot (set at gate
#      time), and rebuild replays through the gate with
#      that replacement.
#  D6. ALLOCATE ADVANCES next-object-id. The original's
#      mutation-allocate-object never advances it (audit
#      K113 point 3), so every allocation reuses id 1. The
#      Janet version advances it in the new world. The
#      freshly allocated object is also added to the root
#      set: the caller holds its id (in the machine it sits
#      on the value stack), so it is live, and the strict
#      reachability check (K114 D4) must not reject the
#      very next gate on its account.
#  D7. next-mutation-id ADVANCES on the named operations.
#      The original's mutation-replace-object,
#      mutation-update-binding and mutation-patch-code take
#      (world-next-mutation-id world) but never increment
#      it, so repeated calls reuse one id and break
#      journal-validate-sequence. The Janet versions
#      advance it (as mutation-install-code already does).
#  D8. mutation-update-binding is FIXED. In the original
#      the new-value argument is never put in the request,
#      so the gate stores nil over the environment object
#      (clobbering it). The Janet version builds the
#      replacement as a copy of the environment with the
#      binding set, and stores that.
#  D9. mutation-patch-code is FIXED the same way: the
#      original passes the raw instruction vector as the
#      replacement, storing a vector over the code object.
#      The Janet version patches a copy of the code object
#      and stores that, with a bounds error if the range
#      overflows.
#  D10. GENERATION CAP. Generations are bounded integers
#      with the 2^32 cap check (audit K113 point 13); the
#      gate errors "generation exceeds 2^32 - 1" instead of
#      incrementing past it.
#  D11. check-references-exist's vector-obj branch calls
#      object-id-p, which is UNDEFINED in the original
#      (audit K113 point 8). The Janet version treats
#      integers as ids (the same convention as K114's
#      dangling-refs check).
#  D12. The original's check-old-digest-matches treats a
#      missing object as digest "" (so an expected digest
#      of "" matches a never-existing target). Preserved
#      exactly, with the consequence documented in the
#      test: an allocation request with an empty expected
#      digest against a missing target passes check 2.

(import ./world-construction :as wc)
(import ./world-serializer :as ser)
(import ../../janet/sha256-digest :as digest)

(defn object-digest [obj]
  # Real digest: SHA-256 hex of the canonical encoding.
  (digest/sha256 (ser/canonical obj)))

(defn world-digest [world]
  # Digest of a whole world (for atomic-mutation / T09).
  (digest/sha256 (ser/canonical world)))

# --- Part 1: the 8 checks --------------------------------------------------

(defn check-target-exists [world target-id allocation-requested]
  (or allocation-requested
      (not (nil? (get (world :object-store) target-id)))))

(defn check-old-digest-matches [world target-id expected-digest]
  (let [obj (get (world :object-store) target-id)]
    (if obj
      (= (object-digest obj) expected-digest)
      (= "" expected-digest)))) # D12: missing object digests as "".

(defn check-well-formed [replacement-obj]
  # D3: real struct-shape check; nil means "no replacement".
  (or (nil? replacement-obj)
      (wc/validate-value-tags replacement-obj)))

(defn check-references-exist [world replacement-obj]
  (cond
    (and (struct? replacement-obj)
         (= (replacement-obj :kind) :cons))
    (let [ok-ref (fn [v]
                   (or (nil? v)
                       (not (or (int? v) (= (type v) :core/s64)))
                       (not (nil? (get (world :object-store) v)))))]
      (and (ok-ref (replacement-obj :car))
           (ok-ref (replacement-obj :cdr))))
    (and (struct? replacement-obj)
         (= (replacement-obj :kind) :vector))
    (do (var ok true)
        (each v (replacement-obj :data)
          (when (and (or (int? v) (= (type v) :core/s64))
                     (nil? (get (world :object-store) v)))
            (set ok false)))
        ok)
    true))

(defn check-code-valid [code-obj]
  (when (not= (code-obj :kind) :code-object)
    (error "check-code-valid: not a code-object"))
  (var ok true)
  (each instr (code-obj :instructions)
    (when (or (not (struct? instr))
              (not= (instr :kind) :instruction)
              (not (wc/instruction-opcode? (instr :opcode))))
      (set ok false)))
  ok)

(defn check-invariants-preserved [world]
  (and (wc/validate-no-dangling-refs world)
       (wc/validate-root-reachability world)
       (wc/validate-generation-monotonicity world)))

(defn check-mutation-event-created [world mutation-id]
  # D4: real check — the event id must be in the journal.
  (var found false)
  (each evt (world :mutation-journal)
    (when (= (evt :mutation-id) mutation-id)
      (set found true)))
  found)

(defn check-generation-advanced [old-generation new-generation]
  (> new-generation old-generation))

# --- Part 2: the gate ------------------------------------------------------

(defn apply-mutation-gate [world request]
  (let [mutation-id (get request :mutation-id)
        actor-id (get request :actor)
        target-id (get request :target)
        operation (get request :operation)
        replacement-obj (get request :replacement)
        old-digest (get request :old-digest)
        allocation-req (get request :allocation-requested)]
    (cond
      (not (check-target-exists world target-id allocation-req))
      {:accepted false
       :rejection-reason "target does not exist and allocation not requested"
       :mutation-event nil :new-world nil :new-generation nil}

      (and old-digest
           (not (check-old-digest-matches world target-id old-digest)))
      {:accepted false
       :rejection-reason "old digest mismatch: concurrent mutation detected"
       :mutation-event nil :new-world nil :new-generation nil}

      (not (check-well-formed replacement-obj))
      {:accepted false
       :rejection-reason "replacement object is malformed"
       :mutation-event nil :new-world nil :new-generation nil}

      (not (check-references-exist world replacement-obj))
      {:accepted false
       :rejection-reason "replacement contains dangling references"
       :mutation-event nil :new-world nil :new-generation nil}

      (and (struct? replacement-obj)
           (= (replacement-obj :kind) :code-object)
           (not (check-code-valid replacement-obj)))
      {:accepted false
       :rejection-reason "code object contains invalid instructions"
       :mutation-event nil :new-world nil :new-generation nil}

      (not (check-invariants-preserved world))
      {:accepted false
       :rejection-reason "invariants would be violated"
       :mutation-event nil :new-world nil :new-generation nil}

      # Checks 7-8: create the event, apply, advance.
      (let [mid (or mutation-id (world :next-mutation-id))
            old-generation (world :generation)]
        (when (> (+ old-generation 1) wc/max-generation)
          (error "generation exceeds 2^32 - 1")) # D10
        (let [event (struct
                      ;(kvs (wc/make-mutation-event
                             mid (or actor-id 0) (or target-id 0)
                             (or operation :replace-object)))
                      :old-digest (or old-digest "")
                      :new-digest (object-digest replacement-obj)
                      :generation-before old-generation
                      :generation-after (+ old-generation 1)
                      :accepted true
                      :replacement replacement-obj)
              new-world (let [w (table ;(kvs world))]
                          (put w :object-store
                               (table ;(kvs (world :object-store))))
                          (put w :mutation-journal
                               (array ;(world :mutation-journal)))
                          (put w :root-set (array ;(world :root-set)))
                          (put w :symbol-table
                               (table ;(kvs (world :symbol-table))))
                          (put w :package-table
                               (table ;(kvs (world :package-table))))
                          (put w :code-registry
                               (table ;(kvs (world :code-registry))))
                          (put w :capability-registry
                               (table ;(kvs (world :capability-registry))))
                          (put w :pending-effects
                               (array ;(world :pending-effects)))
                          w)]
          (put (new-world :object-store) target-id replacement-obj)
          (array/push (new-world :mutation-journal) event)
          (put new-world :generation (+ old-generation 1))
          (when (nil? mutation-id)
            (put new-world :next-mutation-id (+ mid 1)))
          # D4: verify the event really landed in the journal.
          (when (not (check-mutation-event-created new-world mid))
            (error "mutation event was not created in the journal"))
          {:accepted true
           :rejection-reason ""
           :mutation-event event
           :new-world new-world
           :new-generation (+ old-generation 1)})))))

# --- Part 3: journal ops ----------------------------------------------------

(defn journal-append [world mutation-event]
  # D1: returns a NEW world; the input world's journal is
  # untouched (the original mutates it in place despite its
  # "immutable journal" docstring).
  (let [w (table ;(kvs world))]
    (put w :mutation-journal (array ;(world :mutation-journal)))
    (array/push (w :mutation-journal) mutation-event)
    w))

(defn journal-length [world]
  (length (world :mutation-journal)))

(defn journal-get [world index]
  (let [journal (world :mutation-journal)]
    (if (< index (length journal))
      (get journal index)
      nil)))

(defn journal-validate-sequence [world]
  (var last-id -1)
  (var ok true)
  (each evt (world :mutation-journal)
    (let [id (evt :mutation-id)]
      (if (<= id last-id)
        (do (set last-id id) (set ok false))
        (set last-id id))))
  ok)

(defn journal-slice [world from-index to-index]
  (let [journal (world :mutation-journal)
        hi (min to-index (length journal))]
    (if (>= from-index hi)
      []
      (tuple ;(array/slice journal from-index hi)))))

# --- Part 4: generation semantics -------------------------------------------

(defn commit-generation [world mutations-this-gen]
  (let [old-gen (world :generation)
        w (table ;(kvs world))]
    (put w :mutation-journal (array ;(world :mutation-journal)))
    (each m mutations-this-gen
      (array/push (w :mutation-journal) m))
    (put w :generation (+ old-gen 1))
    (if (> (w :generation) old-gen)
      w
      (error "Generation did not advance"))))

(defn generation-lookup [world generation-num]
  (let [result @[]]
    (each m (world :mutation-journal)
      (when (= (m :generation-after) generation-num)
        (array/push result m)))
    (tuple ;result)))

(defn generation-checkpoint [world]
  {:generation (world :generation)
   :journal-length (length (world :mutation-journal))
   :object-count (length (world :object-store))})

# --- Part 5: rollback / replay ----------------------------------------------

(defn rollback-precondition-met [world target-generation]
  (and (>= target-generation 0)
       (< target-generation (world :generation))))

(defn rebuild-world-at-generation [world target-generation initial-world]
  # Replays the CURRENT world's journal up to the target
  # generation through the gate (D5: the replacement rides
  # in the event), starting from initial-world's state.
  # FIXED vs the original: it collects mutations from
  # initial-world's journal, which is empty for a true
  # pre-mutation base — so it replays nothing (and, when
  # the base already holds the mutation, the old-digest
  # check fails). The journal is the current world's
  # history; the base is the initial state.
  (var restored initial-world)
  (let [to-apply @[]]
    (each m (world :mutation-journal)
      (when (<= (m :generation-after) target-generation)
        (array/push to-apply m)))
    (each m to-apply
      (let [request {:mutation-id (m :mutation-id)
                     :actor (m :actor)
                     :target (m :target)
                     :operation (m :operation)
                     :replacement (m :replacement)
                     :old-digest (m :old-digest)
                     :allocation-requested false}
            result (apply-mutation-gate restored request)]
        (if (result :accepted)
          (set restored (result :new-world))
          (error (string "Replay failed: " (result :rejection-reason))))))
    (let [w (table ;(kvs restored))]
      (put w :generation target-generation)
      w)))

(defn validate-rollback-correctness [original-world rolled-back-world target-gen]
  (= (rolled-back-world :generation) target-gen))

# --- Part 6: atomicity --------------------------------------------------------

(defn atomic-mutation [world mutation-request]
  (let [original-digest (world-digest world)
        gate-result (apply-mutation-gate world mutation-request)]
    (if (not (gate-result :accepted))
      {:accepted false
       :world world
       :world-digest original-digest
       :rejection (gate-result :rejection-reason)}
      {:accepted true
       :world (gate-result :new-world)
       :mutation-event (gate-result :mutation-event)
       :new-digest (world-digest (gate-result :new-world))})))

# --- Part 7: named mutation operations ----------------------------------------

(defn mutation-allocate-object [world actor new-obj]
  # D6: advances next-object-id in the new world.
  (let [oid (world :next-object-id)
        request {:mutation-id (world :next-mutation-id)
                 :actor actor
                 :target oid
                 :operation :allocate-object
                 :replacement new-obj
                 :allocation-requested true}
        result (apply-mutation-gate world request)]
    (if (result :accepted)
      (let [w (result :new-world)]
        (put w :next-object-id (+ oid 1))
        (put w :next-mutation-id
             (+ (world :next-mutation-id) 1))
        # A freshly allocated object is live: the caller
        # holds its id (in the machine it sits on the value
        # stack). Root it, so the strict reachability check
        # (K114 D4) does not reject the very next gate.
        (array/push (w :root-set) oid)
        [w oid true])
      [world nil false])))

(defn mutation-replace-object [world actor target-id new-obj old-digest]
  (let [mid (world :next-mutation-id)
        request {:mutation-id mid
                 :actor actor
                 :target target-id
                 :operation :replace-object
                 :replacement new-obj
                 :old-digest old-digest}
        result (apply-mutation-gate world request)]
    (if (result :accepted)
      (let [w (result :new-world)]
        (put w :next-mutation-id (+ mid 1)) # D7
        [w (result :mutation-event) true])
      [world nil false])))

(defn mutation-update-binding [world actor env-id symbol new-value old-digest]
  # D8: the replacement is a copy of the environment with the
  # binding set (the original never carries new-value at all).
  (let [env (get (world :object-store) env-id)]
    (if (or (nil? env) (not= (env :kind) :environment))
      [world nil false]
      (let [new-env (struct ;(kvs env)
                            :bindings (let [b (table ;(kvs (env :bindings)))]
                                        (put b symbol new-value)
                                        b))
            mid (world :next-mutation-id)
            request {:mutation-id mid
                     :actor actor
                     :target env-id
                     :operation :update-binding
                     :replacement new-env
                     :old-digest old-digest}
            result (apply-mutation-gate world request)]
        (if (result :accepted)
          (let [w (result :new-world)]
            (put w :next-mutation-id (+ mid 1)) # D7
            [w (result :mutation-event) true])
          [world nil false])))))

(defn mutation-patch-code [world actor code-id start-addr new-instructions old-digest]
  # D9: the replacement is a patched copy of the code object.
  (let [code (get (world :object-store) code-id)]
    (if (or (nil? code) (not= (code :kind) :code-object))
      [world nil false]
      (let [instrs (code :instructions)
            end-addr (+ start-addr (length new-instructions))]
        (if (> end-addr (length instrs))
          (error "patch range out of bounds")
          (let [patched (array ;instrs)]
            (var i 0)
            (each ni new-instructions
              (put patched (+ start-addr i) ni)
              (++ i))
            (let [new-code (struct ;(kvs code)
                                   :instructions (tuple ;patched))
                  mid (world :next-mutation-id)
                  request {:mutation-id mid
                           :actor actor
                           :target code-id
                           :operation :patch-code-range
                           :replacement new-code
                           :old-digest old-digest}
                  result (apply-mutation-gate world request)]
              (if (result :accepted)
                (let [w (result :new-world)]
                  (put w :next-mutation-id (+ mid 1)) # D7
                  [w (result :mutation-event) true])
                [world nil false]))))))))

(defn mutation-install-code [world actor code-obj]
  (let [code-id (world :next-code-id)
        w (table ;(kvs world))]
    (put w :code-registry (table ;(kvs (world :code-registry))))
    (put w :mutation-journal (array ;(world :mutation-journal)))
    (put (w :code-registry) code-id code-obj)
    (put w :next-code-id (+ code-id 1))
    (let [mutation (struct
                     ;(kvs (wc/make-mutation-event
                            (world :next-mutation-id)
                            actor code-id :install-code-object))
                     :old-digest ""
                     :new-digest (object-digest code-obj)
                     :generation-before (world :generation)
                     :generation-after (+ (world :generation) 1)
                     :accepted true
                     :replacement code-obj)]
      (array/push (w :mutation-journal) mutation)
      (put w :next-mutation-id (+ (world :next-mutation-id) 1))
      (put w :generation (+ (world :generation) 1))
      [w mutation true])))

(defn mutation-replace-function [world actor function-symbol new-closure]
  (let [env (world :global-environment)
        new-env (struct ;(kvs env)
                        :bindings (let [b (table ;(kvs (env :bindings)))]
                                    (put b function-symbol new-closure)
                                    b))
        w (table ;(kvs world))]
    (put w :global-environment new-env)
    (put w :mutation-journal (array ;(world :mutation-journal)))
    (let [mutation (struct
                     ;(kvs (wc/make-mutation-event
                            (world :next-mutation-id)
                            actor 0 :replace-function-cell))
                     :old-digest ""
                     :new-digest (object-digest new-closure)
                     :generation-before (world :generation)
                     :generation-after (+ (world :generation) 1)
                     :accepted true
                     :replacement new-closure)]
      (array/push (w :mutation-journal) mutation)
      (put w :next-mutation-id (+ (world :next-mutation-id) 1))
      (put w :generation (+ (world :generation) 1))
      [w mutation true])))

# --- Part 8: theorem evidence -------------------------------------------------

(defn evidence-t08-journal-completeness [world mutable-change-occurred mutation-id]
  (if mutable-change-occurred
    (check-mutation-event-created world mutation-id)
    true))

(defn evidence-t09-failed-mutation-atomicity [original-world mutation-result]
  (if (not (mutation-result :accepted))
    (= (world-digest original-world)
       (world-digest (mutation-result :world)))
    true))

(defn evidence-t11-generation-monotonicity [world event]
  (< (event :generation-before) (event :generation-after)))
