# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-ltms-conflict.janet — reference
# equivalence tests for K31 (ltms-conflict.janet).
#
# References:
#  R1 — the three built-in runners' Test 1 (color-car):
#       priority 10 / confidence 0.8 beats priority 5 /
#       confidence 0.9.
#  R2 — audit/kernels.md K31: total order (priority desc,
#       confidence desc); ties broken by sort stability.
#
# The equivalence demonstration: the same fact vectors
# are run through the CLJS, Haskell, and Prolog adapters
# and all three must return the same winner.
#
# Run: janet test-ltms-conflict.janet
#      (from kernels/constraints/).

(import ./ltms-conflict :as c)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(def fact-a {:value :color-car :source :source-a :timestamp 100
             :confidence 0.8 :priority 10})
(def fact-b {:value :color-car :source :source-b :timestamp 100
             :confidence 0.9 :priority 5})
(def fact-c {:value :sky-color :source :observation :timestamp 100
             :confidence 0.95 :priority 100})

(def fact-tuples
  [[:color-car :source-a 100 0.8 10]
   [:color-car :source-b 100 0.9 5]
   [:sky-color :observation 100 0.95 100]])

(defn main [& args]
  # --- core: the runners' Test 1 (R1) ---
  (check "core-color-car" (c/resolve-conflict [fact-a fact-b] :color-car)
         fact-a)
  (check "core-color-car-reversed-input"
         (c/resolve-conflict [fact-b fact-a] :color-car) fact-a)
  (check "core-other-value" (c/resolve-conflict [fact-a fact-b fact-c]
                                                :sky-color)
         fact-c)
  (check "core-no-match" (c/resolve-conflict [fact-a fact-b] :nope) nil)
  (check "core-empty" (c/resolve-conflict [] :color-car) nil)

  # --- order: priority dominates confidence ---
  (check "priority-beats-confidence"
         (c/resolve-conflict
           [{:value :v :source :s1 :timestamp 0 :confidence 0.1 :priority 9}
            {:value :v :source :s2 :timestamp 0 :confidence 1.0 :priority 8}]
           :v)
         {:value :v :source :s1 :timestamp 0 :confidence 0.1 :priority 9})
  # --- order: confidence breaks a priority tie ---
  (check "confidence-breaks-priority-tie"
         (c/resolve-conflict
           [{:value :v :source :s1 :timestamp 0 :confidence 0.5 :priority 5}
            {:value :v :source :s2 :timestamp 0 :confidence 0.7 :priority 5}]
           :v)
         {:value :v :source :s2 :timestamp 0 :confidence 0.7 :priority 5})
  # --- stability (D1): exact tie goes to the first in input order ---
  (let [f1 {:value :v :source :first :timestamp 1 :confidence 0.5 :priority 5}
        f2 {:value :v :source :second :timestamp 2 :confidence 0.5 :priority 5}]
    (check "tie-first-wins" (c/resolve-conflict [f1 f2] :v) f1)
    (check "tie-first-wins-swapped" (c/resolve-conflict [f2 f1] :v) f2))
  # --- negative priorities and zero confidence ---
  (check "negative-priority"
         (c/resolve-conflict
           [{:value :v :source :s1 :timestamp 0 :confidence 0.0 :priority -1}
            {:value :v :source :s2 :timestamp 0 :confidence 0.0 :priority -2}]
           :v)
         {:value :v :source :s1 :timestamp 0 :confidence 0.0 :priority -1})

  # --- query API ---
  (check "get-belief" (c/get-belief [fact-a fact-b] :color-car) fact-a)
  (check "get-belief-nil" (c/get-belief [fact-a] :nope) nil)
  (check "get-confidence" (c/get-confidence [fact-a fact-b] :color-car) 0.8)
  (check "get-confidence-nil" (c/get-confidence [fact-a] :nope) nil)

  # --- three-way equivalence (the K31 requirement) ---
  (let [kb @{:facts @[fact-a fact-b fact-c]}
        hs-facts [fact-a fact-b fact-c]]
    (check "equiv-cljs-color-car"
           (c/resolve-conflict-cljs kb :color-car) fact-a)
    (check "equiv-hs-color-car"
           (c/resolve-conflict-hs hs-facts :color-car) fact-a)
    (check "equiv-pl-color-car"
           (c/resolve-conflict-pl fact-tuples :color-car)
           [:color-car :source-a 100 0.8 10])
    (check "equiv-cljs-sky" (c/resolve-conflict-cljs kb :sky-color) fact-c)
    (check "equiv-hs-sky" (c/resolve-conflict-hs hs-facts :sky-color) fact-c)
    (check "equiv-pl-sky"
           (c/resolve-conflict-pl fact-tuples :sky-color)
           [:sky-color :observation 100 0.95 100])
    (check "equiv-cljs-none" (c/resolve-conflict-cljs kb :nope) nil)
    (check "equiv-hs-none" (c/resolve-conflict-hs hs-facts :nope) nil)
    (check "equiv-pl-none" (c/resolve-conflict-pl fact-tuples :nope) nil)
    # The three adapters agree on every value in the vector.
    (let [values [:color-car :sky-color :nope]
          cljs-winners (tuple ;(map (fn [v] (c/resolve-conflict-cljs kb v))
                                    values))
          hs-winners (tuple ;(map (fn [v] (c/resolve-conflict-hs hs-facts v))
                                  values))
          pl-winners (tuple ;(map (fn [v] (c/resolve-conflict-pl fact-tuples v))
                                  values))]
      (check "equiv-all-three-agree-cljs-hs" cljs-winners hs-winners)
      (check "equiv-pl-matches-after-unpack"
             (tuple ;(map (fn [w]
                            (if (nil? w) nil
                              {:value (get w 0) :source (get w 1)
                               :timestamp (get w 2) :confidence (get w 3)
                               :priority (get w 4)}))
                          pl-winners))
             cljs-winners)))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
