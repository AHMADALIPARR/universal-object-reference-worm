# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Replaying a journal from a base world reproduces the exact state, each accepted event advancing the generation by exactly 1; rollback restores only a strictly earlier generation.

# kernels/memory/replay.janet — K26: Deterministic replay +
# rollback.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/mutation/replay.cljs (30 lines)
#     replay-mutations / rollback-to-generation /
#     validate-replay
# See audit/kernels.md K26.
#
# Contracts: replay-mutations folds a mutation seq over a
# base world; each event's :generation-after must equal
# (inc (:world-generation world)) or it throws "Generation
# mismatch". Each accepted event increments the world's
# generation by 1 and is conj'd onto :mutation-log.
# rollback-to-generation restores a prior generation
# (target < current, else "Cannot roll forward") with the
# log filtered to events with :generation-after < target.
# validate-replay replays and compares the final
# generation with the expected result's.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. ROLLBACK PRESERVES THE FULL WORLD. As written, the
#      original's rollback returns a map with ONLY
#      :world-generation and :mutation-log — every other
#      world key is dropped (audit K26 point 3). The Janet
#      version returns the current world with the
#      generation replaced and the log filtered, keeping
#      all other keys. This is the spec decision audit
#      K26 point 13 recommends, recorded here explicitly
#      rather than reproduced as an accident.
#  D2. Worlds are structs; replay/rollback return NEW
#      structs (struct-splice idiom). A missing
#      :mutation-log is treated as empty.
#  D3. THE STRICT `<` FILTER IS KEPT AS WRITTEN, with its
#      off-by-one consequence flagged, not silently
#      corrected. The original filters the log to events
#      with :generation-after < target — so a rollback to
#      generation G keeps the log that replays to G-1,
#      not G (e.g. rolling a generation-4 world back to 3
#      keeps only the event that brought it to 2). A `<=`
#      filter would make the log replay to the claimed
#      generation, but that is not what the original does;
#      the Janet version preserves the original's filter
#      and the test asserts the `<` behavior explicitly.

(defn replay-mutations [base-world mutations]
  (reduce
    (fn [world evt]
      (when (not= (evt :generation-after)
                  (+ (world :world-generation) 1))
        (error "Generation mismatch"))
      (struct ;(kvs world)
              :world-generation (+ (world :world-generation) 1)
              :mutation-log (tuple ;(or (world :mutation-log) []) evt)))
    base-world
    mutations))

(defn rollback-to-generation [current-world target-generation]
  (when (>= target-generation (current-world :world-generation))
    (error "Cannot roll forward"))
  (struct ;(kvs current-world)
          :world-generation target-generation
          :mutation-log
          (tuple ;(filter
                    (fn [e] (< (e :generation-after) target-generation))
                    (or (current-world :mutation-log) [])))))

(defn validate-replay [base mutations expected-result]
  (= (get (replay-mutations base mutations) :world-generation)
     (get expected-result :world-generation)))
