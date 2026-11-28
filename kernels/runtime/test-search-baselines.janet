# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-search-baselines.janet -- reference
# equivalence tests for the search baselines
# (kernels/runtime/search-baselines.janet).
#
# References:
#  R1 -- kernels/runtime/graph.janet (search): the zeta and
#       sobol baselines. Known results, asserted exactly:
#       zeta survivor ZM-01 best 0.9605851361647086;
#       sobol survivor ZM-06 best 0.9484129583333292;
#       0 survivors in common.
#  R2 -- the search procedure: the random and unperturbed
#       baselines replicate the graph/search loop with a
#       parameterized perturbation source; the gradient step,
#       score function, and median contraction are identical.
#
# The expected values below exist only as assertion targets,
# as in the source. Every result is COMPUTED by the search;
# nothing is hardcoded as an answer.
#
# Run: janet test-search-baselines.janet
#   (from kernels/runtime/).

(import ./search-baselines :as sb)
(import ./graph :as graph)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print (string "PASS " name)))
    (do (++ failed)
        (print (string "FAIL " name " -- got " got ", want " want)))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print (string "PASS " name)))
    (do (++ failed)
        (print (string "FAIL " name " -- got " got ", want " want " ±" tol)))))

(defn check-true [name got]
  (if got
    (do (++ passed) (print (string "PASS " name)))
    (do (++ failed) (print (string "FAIL " name " -- got false")))))

(defn main [& args]
  # --- search-random ---
  (let [r1 (sb/search-random 12)
        r2 (sb/search-random 12)]
    (check "random: deterministic survivor"
           (get r1 :best) (get r2 :best))
    (check-close "random: deterministic best-score"
                 (get r1 :best-score) (get r2 :best-score) 1e-15)
    (check "random: seed label" (get r1 :seed) "random")
    (check-true "random: contracts below 16"
                (< (length (get r1 :survivors)) 16))
    (check-true "random: at least 1 survivor"
                (>= (length (get r1 :survivors)) 1))
    (check-true "random: best is a survivor"
                (index-of (get r1 :best) (get r1 :survivors)))
    # Finding 7: ranking, not discovery.
    (check "random: mode is :perturbation-ranking"
           (get r1 :mode) :perturbation-ranking)
    (check-true "random: survivors are a subset of the 16 known candidates"
                (all (fn [v] (and (>= v 0) (< v 16))) (get r1 :survivors)))
    # LCG sanity: the first output for seed 20261127 is
    # reproducible and in [0, 1).
    (let [lcg (sb/make-lcg sb/lcg-seed)
          u (sb/lcg-next lcg)]
      (check-true "lcg: first output in [0, 1)" (and (>= u 0.0) (< u 1.0)))
      (check-close "lcg: first output deterministic"
                   u (sb/lcg-next (sb/make-lcg sb/lcg-seed)) 0.0)))
  # --- search-unperturbed ---
  (let [u1 (sb/search-unperturbed 12)
        u2 (sb/search-unperturbed 12)]
    (check "unperturbed: deterministic survivor"
           (get u1 :best) (get u2 :best))
    (check-close "unperturbed: deterministic best-score"
                 (get u1 :best-score) (get u2 :best-score) 1e-15)
    (check "unperturbed: seed label" (get u1 :seed) "unperturbed")
    (check-true "unperturbed: contracts below 16"
                (< (length (get u1 :survivors)) 16))
    (check-true "unperturbed: at least 1 survivor"
                (>= (length (get u1 :survivors)) 1))
    # With no perturbation the drift stays 0, so the score
    # of every survivor is its fitness F. The best-score
    # must equal the max F among the final survivors --
    # computed, not hardcoded.
    (let [max-f (reduce (fn [a i]
                          (max a (get-in graph/fitness [i 6])))
                        -1.0
                        (get u1 :survivors))]
      (check-close "unperturbed: best-score is max F of survivors"
                   (get u1 :best-score) max-f 1e-15))
    # Finding 7: the unperturbed control is still a ranking
    # (of unperturbed scores), never a discovery.
    (check "unperturbed: mode is :unperturbed-ranking"
           (get u1 :mode) :unperturbed-ranking)
    (check-true "unperturbed: survivors are a subset of the 16 known candidates"
                (all (fn [v] (and (>= v 0) (< v 16))) (get u1 :survivors))))
  # --- compare-all ---
  (let [c (sb/compare-all 12)]
    (check-true "compare: zeta present" (get c :zeta))
    (check-true "compare: sobol present" (get c :sobol))
    (check-true "compare: random present" (get c :random))
    (check-true "compare: unperturbed present" (get c :unperturbed))
    # Best-overall is one of the four seeds and its score
    # is the max of the four best-scores.
    (check-true "compare: best-overall is a known seed"
                (index-of (get c :best-overall)
                          ["zeta" "sobol" "random" "unperturbed"]))
    (let [max-score (reduce max -1.0
                            (map (fn [k] (get (get c k) :best-score))
                                 [:zeta :sobol :random :unperturbed]))]
      (check-close "compare: best-score is max of four"
                   (get c :best-score) max-score 1e-15))
    # The zeta and sobol results match the known baselines
    # exactly (assertion targets, computed by the search).
    (check "compare: zeta survivor is ZM-01"
           (get graph/candidate-ids (get (get c :zeta) :best)) "ZM-01")
    (check-close "compare: zeta best"
                 (get (get c :zeta) :best-score) 0.9605851361647086 1e-15)
    (check "compare: sobol survivor is ZM-06"
           (get graph/candidate-ids (get (get c :sobol) :best)) "ZM-06")
    (check-close "compare: sobol best"
                 (get (get c :sobol) :best-score) 0.9484129583333292 1e-15)
    # Survivors-in-common is a count in [0, 16] and matches
    # a direct recomputation.
    (let [common (sb/survivors-in-common
                   [(get c :zeta) (get c :sobol)
                    (get c :random) (get c :unperturbed)])]
      (check "compare: survivors-in-common matches recomputation"
             (get c :survivors-in-common) common)
      (check-true "compare: survivors-in-common in [0, 16]"
                  (and (>= common 0) (<= common 16))))
    # Finding 7: the comparison compares four rankings and
    # discovers nothing; every sub-result carries its mode
    # and every survivor is a known candidate.
    (check "compare: mode is :ranking-comparison"
           (get c :mode) :ranking-comparison)
    (check "compare: sub-result modes are ranking modes"
           [(get (get c :zeta) :mode)
            (get (get c :sobol) :mode)
            (get (get c :random) :mode)
            (get (get c :unperturbed) :mode)]
           [:perturbation-ranking :perturbation-ranking
            :perturbation-ranking :unperturbed-ranking])
    (check-true "compare: all survivors are known candidates"
                (all (fn [k]
                       (all (fn [v] (and (>= v 0) (< v 16)))
                            (get (get c k) :survivors)))
                     [:zeta :sobol :random :unperturbed])))
  # --- baseline-report ---
  (let [report (sb/baseline-report 12)]
    (check-true "report: contains zeta"
                (string/find "zeta" report))
    (check-true "report: contains sobol"
                (string/find "sobol" report))
    (check-true "report: contains random"
                (string/find "random" report))
    (check-true "report: contains unperturbed"
                (string/find "unperturbed" report))
    (check-true "report: contains best overall"
                (string/find "best overall" report))
    (check-true "report: contains survivors in common"
                (string/find "survivors in common" report))
    (check-true "report: contains ZM-01"
                (string/find "ZM-01" report))
    (check-true "report: contains ZM-06"
                (string/find "ZM-06" report))
    # Finding 7: the report states its mode up front and
    # never claims discovery.
    (check-true "report: states ranking only, no discovery"
                (string/find "no new candidates discovered" report))
    (check-true "report: never says discovered as a result"
                (nil? (string/find "discovered " report))))
  (print (string/format "CHECKS %d/%d FAILURES %d"
                        passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
