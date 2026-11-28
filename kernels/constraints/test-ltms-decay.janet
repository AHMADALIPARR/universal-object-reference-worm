# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-ltms-decay.janet — reference
# equivalence tests for K32 (ltms-decay.janet).
#
# References:
#  R1 — the three built-in runners' Test 2: a 10 s old
#       fact (CLJS/Prolog, ms) / 10 min old fact
#       (Haskell, seconds) at 0.5 confidence is outdated.
#  R2 — audit/kernels.md K32: Conf(t) = Conf(0) *
#       exp(-0.0001 * age); outdated iff decayed < 0.15;
#       half-life ln 2 / 0.0001 ≈ 6931 time units.
#
# The equivalence demonstration: the same fact, expressed
# in each original's units, decays identically through
# all three adapters once the Haskell seconds are
# converted to milliseconds.
#
# Run: janet test-ltms-decay.janet
#      (from kernels/constraints/).

(import ./ltms-decay :as d)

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

(defn main [& args]
  # --- constants ---
  (check "decay-per-ms" d/decay-per-ms 0.0001)
  (check "outdated-threshold" d/outdated-threshold 0.15)
  (check-close "half-life-ms" (d/half-life-ms) 6931.471805599453 1e-9)

  # --- core decay values (computed, not hardcoded answers:
  #     each expected value is recomputed here from math/exp
  #     in the test itself would be circular, so the
  #     expectations below are the closed forms) ---
  # 0.5 * exp(-0.0001 * 10000) = 0.5 * exp(-1).
  (check-close "decay-10s-0.5"
               (d/decay-at-time 0.5 0 10000) 0.18393972058572117 1e-12)
  # Fresh fact: no decay.
  (check "decay-age-0" (d/decay-at-time 0.8 5000 5000) 0.8)
  # Half-life: exactly 0.5 * confidence.
  (check-close "decay-half-life"
               (d/decay-at-time 0.9 0 (d/half-life-ms)) 0.45 1e-12)
  # Full confidence decays to the threshold at
  # age = -ln(0.15)/0.0001.
  (check-close "decay-to-threshold"
               (d/decay-at-time 1.0 0 (/ (math/log (/ 1 0.15)) 0.0001))
               0.15 1e-12)
  # Very old: underflows to 0.0, still a number.
  (check "decay-ancient" (d/decay-at-time 0.5 0 100000000) 0.0)

  # --- outdated? ---
  (check "outdated-10s-0.5-is-false" (d/outdated? 0.5 0 10000) false)
  # 10 minutes old at 0.5 (the runners' Test 2, R1).
  (check "outdated-10min-0.5-is-true" (d/outdated? 0.5 0 600000) true)
  # Boundary: decayed == 0.15 is NOT outdated (strict <).
  (check "outdated-at-threshold-is-false"
         (d/outdated? 1.0 0 (/ (math/log (/ 1 0.15)) 0.0001)) false)
  (check "outdated-just-past-threshold"
         (d/outdated? 1.0 0 (+ (/ (math/log (/ 1 0.15)) 0.0001) 1)) true)
  # D2: negative age (clock skew) clamps to no decay.
  (check "decay-negative-age-clamped"
         (d/decay-at-time 0.5 10000 0) 0.5)
  (check "outdated-negative-age-false" (d/outdated? 0.5 10000 0) false)

  # --- prune ---
  (let [facts [{:value :fresh :timestamp 599000 :confidence 0.9 :priority 1}
               {:value :old :timestamp 0 :confidence 0.5 :priority 1}
               {:value :mid :timestamp 590000 :confidence 0.9 :priority 1}]
        res (d/prune-outdated-facts facts 600000)]
    (check "prune-count" (res :pruned) 1)
    (check "prune-remaining" (res :remaining) 2)
    (check "prune-kept" (res :facts)
           [{:value :fresh :timestamp 599000 :confidence 0.9 :priority 1}
            {:value :mid :timestamp 590000 :confidence 0.9 :priority 1}]))
  (check "prune-empty"
         (d/prune-outdated-facts [] 1000)
         {:pruned 0 :remaining 0 :facts []})
  (check "prune-none-outdated"
         (d/prune-outdated-facts
           [{:value :v :timestamp 1000 :confidence 1.0 :priority 1}] 1000)
         {:pruned 0 :remaining 1
          :facts [{:value :v :timestamp 1000 :confidence 1.0 :priority 1}]})

  # --- three-way equivalence ---
  # One fact, three representations: CLJS/Prolog in ms
  # (created at 1000 ms, now 11000 ms), Haskell in seconds
  # (created at 1 s, now 11 s). Same age: 10000 ms = 10 s.
  (let [cljs-fact {:value :old-value :source :old-source
                   :timestamp 1000 :confidence 0.5 :priority 1}
        hs-fact {:value "old-value" :source "old-source"
                 :timestamp 1 :confidence 0.5 :priority 1}
        pl-fact [:old-value :old-source 1000 0.5 1]]
    (check-close "equiv-cljs-decay"
                 (d/decay-at-time-cljs cljs-fact 11000)
                 0.18393972058572117 1e-12)
    (check-close "equiv-hs-decay"
                 (d/decay-at-time-hs hs-fact 11)
                 0.18393972058572117 1e-12)
    (check-close "equiv-pl-decay"
                 (d/decay-at-time-pl pl-fact 11000)
                 0.18393972058572117 1e-12)
    (check "equiv-cljs-eq-hs"
           (= (d/decay-at-time-cljs cljs-fact 11000)
              (d/decay-at-time-hs hs-fact 11)) true)
    (check "equiv-cljs-eq-pl"
           (= (d/decay-at-time-cljs cljs-fact 11000)
              (d/decay-at-time-pl pl-fact 11000)) true)
    (check "equiv-outdated-all-false"
           [(d/outdated-cljs? cljs-fact 11000)
            (d/outdated-hs? hs-fact 11)
            (d/outdated-pl? pl-fact 11000)]
           [false false false])
    # The runners' Test 2 (R1): 10 minutes old at 0.5 is
    # outdated in every implementation. Haskell's runner
    # uses 10 minutes because its unit is seconds; the
    # CLJS/Prolog runners use 10 seconds in ms — which is
    # NOT outdated (0.184 > 0.15). The test below pins the
    # 10-minute age in all three units, showing the unit
    # drift the audit flags: same age, same answer.
    (let [cljs-old {:value :o :source :s :timestamp 0
                    :confidence 0.5 :priority 1}
          hs-old {:value "o" :source "s" :timestamp 0
                  :confidence 0.5 :priority 1}
          pl-old [:o :s 0 0.5 1]]
      (check "equiv-10min-outdated"
             [(d/outdated-cljs? cljs-old 600000)
              (d/outdated-hs? hs-old 600)
              (d/outdated-pl? pl-old 600000)]
             [true true true])
      # And the CLJS/Prolog 10-SECOND case is not outdated.
      (check "equiv-10s-not-outdated"
             [(d/outdated-cljs? cljs-old 10000)
              (d/outdated-pl? pl-old 10000)]
             [false false])))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
