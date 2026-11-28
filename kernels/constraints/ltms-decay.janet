# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Confidence decays as conf * exp(-0.0001 * age) with age clamped at 0, so a non-negative confidence stays non-negative and halves every ln 2 / 0.0001 ms, and is outdated below 0.15.

# kernels/constraints/ltms-decay.janet — K32: LTMS
# exponential confidence decay.
#
# Native Janet synthesis of the same kernel in three
# original implementations:
#   src/snapkitty/ltms/ltms.cljs
#     (outdated? / decay-at-time / half-life-ms /
#      prune-outdated-facts!)
#   src/snapkitty/ltms/LTMS.hs
#     (decayedConfidence / isOutdated / halfLifeSeconds /
#      pruneOutdated)
#   src/snapkitty/ltms/ltms.pl
#     (is_outdated/2 / prune_outdated_facts /
#      compute_half_life)
# See audit/kernels.md K32 and the 13-point analysis there.
#
# The three implementations are the same kernel:
#   Conf(t) = Conf(0) * exp(-0.0001 * age)
#   outdated iff decayed < 0.15
#   half-life = ln 2 / 0.0001
# They are consolidated into ONE Janet implementation
# with three thin adapters — and the tests prove all three
# agree on shared vectors.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The time unit is pinned to MILLISECONDS (audit K32
#      point 13). CLJS and Prolog use milliseconds
#      (half-life ~6931 ms ≈ 6.9 s); Haskell uses seconds
#      (half-life ~6931 s ≈ 1.9 h). The constant is named
#      `decay-per-ms` so the unit is visible. The Haskell
#      adapter converts seconds to milliseconds before
#      calling the core, and the tests prove the converted
#      Haskell form equals the CLJS/Prolog form.
#  D2. Negative ages are CLAMPED to 0 (audit K32 point
#      13). A clock-skewed fact (timestamp in the future)
#      would otherwise decay to MORE than its confidence.
#      With the clamp, decayed == confidence and the fact
#      is never outdated by skew alone.
#  D3. The outdated threshold is exactly 0.15 (strict
#      less-than), as in all three originals.
#  D4. `prune-outdated-facts` is pure: it takes a fact
#      sequence and returns {:pruned :remaining :facts}
#      (the CLJS version mutates the global atom and the
#      Prolog version retracts; the counts are the same).

(def decay-per-ms 0.0001)
(def outdated-threshold 0.15)

(defn half-life-ms []
  # Time for confidence to drop to 50%.
  (/ (math/log 2.0) decay-per-ms))

(defn decay-at-time [confidence timestamp now-ms]
  # Conf(now) = Conf(0) * exp(-0.0001 * age); age clamped
  # at 0 (see D2). now-ms and timestamp are milliseconds.
  (let [age (max 0 (- now-ms timestamp))]
    (* confidence (math/exp (* (- decay-per-ms) age)))))

(defn outdated? [confidence timestamp now-ms]
  (< (decay-at-time confidence timestamp now-ms)
     outdated-threshold))

(defn prune-outdated-facts [facts now-ms]
  # facts: sequence of {:timestamp :confidence ...} maps.
  # Returns {:pruned :remaining :facts} with the surviving
  # facts in input order.
  (let [kept (tuple ;(filter (fn [f]
                               (not (outdated? (f :confidence)
                                               (f :timestamp) now-ms)))
                             facts))]
    {:pruned (- (length facts) (length kept))
     :remaining (length kept)
     :facts kept}))

# --- adapters, one per original ---

(defn decay-at-time-cljs [fact now-ms]
  # CLJS: (decay-at-time {:keys [timestamp confidence]} now-ms)
  (decay-at-time (fact :confidence) (fact :timestamp) now-ms))

(defn outdated-cljs? [fact now-ms]
  (outdated? (fact :confidence) (fact :timestamp) now-ms))

(defn decay-at-time-hs [fact now-seconds]
  # Haskell: age in SECONDS. Convert to ms so the core
  # (milliseconds, D1) computes the same value.
  (decay-at-time (fact :confidence)
                 (* (fact :timestamp) 1000)
                 (* now-seconds 1000)))

(defn outdated-hs? [fact now-seconds]
  (< (decay-at-time-hs fact now-seconds) outdated-threshold))

(defn decay-at-time-pl [fact-tuple now-ms]
  # Prolog: is_outdated(fact(_,_,Created,Conf,_), Now)
  # with a fact tuple [value source timestamp confidence
  # priority] and Now in ms.
  (decay-at-time (get fact-tuple 3) (get fact-tuple 2) now-ms))

(defn outdated-pl? [fact-tuple now-ms]
  (< (decay-at-time-pl fact-tuple now-ms) outdated-threshold))
