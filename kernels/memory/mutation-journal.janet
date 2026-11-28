# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The journal is append-only and accepts only gate-passing events (generation-before < generation-after, digests differ, non-empty operation), with strictly increasing mutation ids.

# kernels/memory/mutation-journal.janet — K24: Mutation
# journal gate.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/mutation/journal.cljs (49 lines)
#     MutationEvent / mutation-counter / next-mutation-id /
#     create-mutation-event / mutation-gate-passed? /
#     journal-append
# See audit/kernels.md K24.
#
# Contracts: a MutationEvent is a struct with 11 fields
# (mutation-id, generation-before, generation-after,
# actor, target, operation, old-digest, new-digest,
# precondition, proof-receipt, timestamp-policy). Ids come
# from a global monotonic counter starting at 1. The gate
# passes iff generation-before < generation-after AND
# old-digest != new-digest AND operation != "". The journal
# is append-only: journal-append returns the extended
# journal or throws "Mutation gate failed".
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The counter is a module-level Janet var, not an
#      atom. next-mutation-id increments and returns it;
#      reset-mutation-counter! exists for tests (the
#      original has no reset — a test-only addition, so
#      ids stay deterministic across test runs).
#  D2. create-mutation-event keeps the original's fixed
#      defaults: actor 0, precondition "", proof-receipt
#      nil, timestamp-policy 0.
#  D3. Journals are tuples (the original's persistent
#      vectors). journal-append returns a NEW tuple; the
#      input journal is unchanged.

(var mutation-counter 0)

(defn next-mutation-id []
  (++ mutation-counter)
  mutation-counter)

(defn reset-mutation-counter! []
  (set mutation-counter 0))

(defn create-mutation-event
  [generation-before generation-after target operation old-digest new-digest]
  {:mutation-id (next-mutation-id)
   :generation-before generation-before
   :generation-after generation-after
   :actor 0
   :target target
   :operation operation
   :old-digest old-digest
   :new-digest new-digest
   :precondition ""
   :proof-receipt nil
   :timestamp-policy 0})

(defn mutation-gate-passed? [evt]
  (and (< (evt :generation-before) (evt :generation-after))
       (not= (evt :old-digest) (evt :new-digest))
       (not= (evt :operation) "")))

(defn journal-append [journal evt]
  (if (mutation-gate-passed? evt)
    (tuple ;(or journal []) evt)
    (error "Mutation gate failed")))
