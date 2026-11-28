# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-ltms-rule-limit.janet —
# reference equivalence tests for K34
# (ltms-rule-limit.janet).
#
# References:
#  R1 — the CLJS/Haskell runners' Test 4: 1 rule in :main
#       -> 1.25% full (1/80).
#  R2 — audit/kernels.md K34: hard cap 80 rules/module;
#       complexity = count/80; refactor flag at > 0.7
#       (> 56 rules); the three error surfaces disagree
#       (ex-info / Left / error(module_overflow,...)).
#
# The equivalence demonstration: the same add-rule
# sequence, run through the CLJS (throwing), Haskell
# (Either), and Prolog (throwing) adapters, accepts and
# rejects at exactly the same counts with the same
# complexity values.
#
# Run: janet test-ltms-rule-limit.janet
#      (from kernels/constraints/).

(import ./ltms-rule-limit :as r)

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

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn fixed-clock [ms]
  (fn [] ms))

(defn add-n-cljs [kb module n]
  # Add n rules via the CLJS adapter; returns the stats.
  (var stats nil)
  (for i 0 n
    (set stats (r/add-rule-cljs! kb module :head :body 1 (fixed-clock 5000))))
  stats)

(defn main [& args]
  # --- constants ---
  (check "max-rules" r/max-rules 80)
  (check "refactor-threshold" r/refactor-threshold 0.7)

  # --- core guard ---
  (let [stats (r/make-module-stats :main (fixed-clock 100))]
    (check "fresh-stats"
           stats {:module :main :count 0 :max-rules 80
                  :updated 100 :complexity 0.0})
    (check "fresh-complexity" (r/module-complexity stats) 0)
    (check "fresh-refactor" (r/needs-refactor? stats) false))
  # R1: 1 rule -> 1.25%.
  (let [[tag stats] (r/add-rule (r/make-module-stats :main) {:head :t
                                                             :body :b
                                                             :priority 1}
                                (fixed-clock 200))]
    (check "one-rule-ok" tag :ok)
    (check "one-rule-count" (stats :count) 1)
    (check "one-rule-complexity" (r/module-complexity stats) 1.25)
    (check "one-rule-ratio" (r/complexity-ratio stats) 0.0125)
    (check "one-rule-updated" (stats :updated) 200)
    (check "one-rule-no-refactor" (r/needs-refactor? stats) false))
  # Refactor boundary: 56 rules is exactly 70% (no flag);
  # 57 rules is 71.25% (flag).
  (let [stats-56 {:module :m :count 56 :max-rules 80 :updated 0
                  :complexity (/ 56 80)}
        stats-57 {:module :m :count 57 :max-rules 80 :updated 0
                  :complexity (/ 57 80)}]
    (check "complexity-56" (r/module-complexity stats-56) 70.0)
    (check "refactor-56-false" (r/needs-refactor? stats-56) false)
    (check "complexity-57" (r/module-complexity stats-57) 71.25)
    (check "refactor-57-true" (r/needs-refactor? stats-57) true))
  # Cap: the 80th rule is accepted, the 81st is refused.
  (let [stats-79 {:module :m :count 79 :max-rules 80 :updated 0
                  :complexity (/ 79 80)}
        [tag-80 stats-80] (r/add-rule stats-79 {:head :h :body :b
                                                :priority 1})
        [tag-81 err-81] (r/add-rule stats-80 {:head :h :body :b
                                              :priority 1})]
    (check "80th-rule-ok" tag-80 :ok)
    (check "80th-rule-count" (stats-80 :count) 80)
    (check "80th-rule-complexity" (r/module-complexity stats-80) 100)
    (check "81st-rule-err" tag-81 :err)
    (check "81st-rule-msg" err-81 "Module m exceeded rule limit (80)"))

  # --- CLJS adapter (mutating, throwing) ---
  (let [kb (r/make-kb)
        stats (add-n-cljs kb :main 1)]
    (check "cljs-one-rule" (stats :count) 1)
    (check "cljs-complexity" (r/module-complexity-cljs kb :main) 1.25)
    (check "cljs-rules-stored" (length (get (kb :rules) :main)) 1)
    (check "cljs-no-refactor-yet"
           (r/modules-needing-refactor-cljs kb) []))
  (let [kb (r/make-kb)]
    (add-n-cljs kb :busy 57)
    (check "cljs-refactor-list"
           (r/modules-needing-refactor-cljs kb)
           [{:module :busy :rules 57 :percentage 71.25}])
    (check "cljs-complexity-missing-module"
           (r/module-complexity-cljs kb :nope) nil))
  (let [kb (r/make-kb)]
    (add-n-cljs kb :main 80)
    (check-err "cljs-81st-throws"
               (fn [] (r/add-rule-cljs! kb :main :h :b 1))
               "Module main exceeded rule limit (80)")
    (check "cljs-count-stays-80"
           ((get (kb :module-stats) :main) :count) 80))

  # --- Haskell adapter (pure Either) ---
  (let [stats (r/make-module-stats "main")
        [tag1 s1] (r/add-rule-hs stats {:head "h" :body "b" :priority 1})]
    (check "hs-one-rule" [tag1 (s1 :count)] [:ok 1])
    (check "hs-complexity" (r/complexity-ratio s1) 0.0125))
  (let [stats {:module "m" :count 80 :max-rules 80 :updated 0
               :complexity 1.0}
        [tag err] (r/add-rule-hs stats {:head "h" :body "b" :priority 1})]
    (check "hs-81st-left" tag :err)
    (check "hs-81st-msg" err "Module m exceeded rule limit (80)"))

  # --- Prolog adapter (mutating, Prolog-style throw) ---
  (let [kb (r/make-kb)]
    (r/assert-rule-pl! kb :h :b :main 1 (fixed-clock 300))
    (check "pl-one-rule"
           ((get (kb :module-stats) :main) :count) 1)
    (check "pl-complexity"
           (r/module-complexity (get (kb :module-stats) :main)) 1.25))
  (let [kb (r/make-kb)]
    (for i 0 80
      (r/assert-rule-pl! kb :h :b :main 1))
    (check-err "pl-81st-throws"
               (fn [] (r/assert-rule-pl! kb :h :b :main 1))
               "error(module_overflow")
    (check "pl-count-stays-80"
           ((get (kb :module-stats) :main) :count) 80))

  # --- modules-needing-refactor over several modules ---
  (check "refactor-multi"
         (r/modules-needing-refactor
           {:a {:module :a :count 10 :max-rules 80 :updated 0
                :complexity (/ 10 80)}
            :b {:module :b :count 57 :max-rules 80 :updated 0
                :complexity (/ 57 80)}
            :c {:module :c :count 80 :max-rules 80 :updated 0
                :complexity 1.0}})
         [{:module :b :rules 57 :percentage 71.25}
          {:module :c :rules 80 :percentage 100}])

  # --- three-way equivalence: same sequence, same verdicts ---
  (let [kb-cljs (r/make-kb)
        kb-pl (r/make-kb)
        hs-stats (r/make-module-stats :main)]
    (var hs-cur hs-stats)
    (var cljs-counts @[])
    (var hs-counts @[])
    (var pl-counts @[])
    (for i 0 82
      (let [[ok-c res-c] (protect
                           (r/add-rule-cljs! kb-cljs :main :h :b 1))
            [tag-h res-h] (r/add-rule-hs hs-cur {:head :h :body :b
                                                 :priority 1})
            [ok-p res-p] (protect
                           (r/assert-rule-pl! kb-pl :h :b :main 1))]
        (array/push cljs-counts (if ok-c ((get (kb-cljs :module-stats) :main)
                                          :count)
                                  :err))
        (array/push hs-counts (if (= tag-h :ok)
                                (do (set hs-cur res-h) (res-h :count))
                                :err))
        (array/push pl-counts (if ok-p ((get (kb-pl :module-stats) :main)
                                        :count)
                              :err))))
    (check "equiv-counts-agree" (tuple ;cljs-counts) (tuple ;hs-counts))
    (check "equiv-counts-agree-pl" (tuple ;cljs-counts) (tuple ;pl-counts))
    (check "equiv-80-accepted"
           [(get cljs-counts 79) (get cljs-counts 80) (get cljs-counts 81)]
           [80 :err :err])
    (check "equiv-complexity-agrees"
           [(r/module-complexity-cljs kb-cljs :main)
            (r/module-complexity hs-cur)
            (r/module-complexity (get (kb-pl :module-stats) :main))]
           [100 100 100]))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
