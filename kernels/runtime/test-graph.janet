# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-graph.janet — reference equivalence
# tests for the graph kernels (kernels/runtime/graph.janet)
# and the CRT oracle (kernels/arithmetic/crt.janet).
#
# References:
#  R1 — the AssemblyScript engine (olsl/graph.ts,
#       olsl/crt.ts): Tarjan SCC, condensed DAG, Kahn topo,
#       fitness checks, the 2-D Sobol generator, the spectral
#       search, and the ZM-02 oracle.
#  R2 — the OLSL engine's verified outputs (olsl/engine.ts
#       verify mode + the live CLI): 13 SCCs (3 pairs + 10
#       singletons); condensed topo covers 13 and respects
#       every condensed edge; fitness F == recomputedF within
#       1e-6; residuals within 5e-7; zeta search survivor
#       ZM-01 best 0.9605851361647086; sobol search survivor
#       ZM-06 best 0.9484129583333292; both searches
#       deterministic and contracting below 16.
#
# The search best-scores are asserted as exact doubles: the
# Janet computation follows the AS operation order exactly,
# so the IEEE-754 results are bit-identical.
#
# Run: janet test-graph.janet   (from kernels/runtime/).

(import ./graph :as g)
(import ../arithmetic/crt :as c)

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

(defn main [& args]
  # --- the CRT oracle, as the graph test reproduces it (R2) ---
  (check "factor-M" (c/factor c/zm02-m)
         [(int/s64 977) (int/s64 983) (int/s64 991) (int/s64 997)])
  (check "pairwise-coprime" (c/pairwise-coprime c/moduli) true)
  (check "product-eq-M" (c/product c/moduli) c/zm02-m)
  (let [residues (tuple ;(map (fn [mi] (c/mod-pos (c/checked-add c/zm02-a c/zm02-b) mi))
                              c/moduli))]
    (check "crt-reconstruct" (c/crt-reconstruct residues c/moduli)
           c/zm02-expected)
    (check "direct-mod" (c/direct-mod c/zm02-a c/zm02-b c/zm02-m)
           c/zm02-expected))
  (check "crt-check" (c/crt-check c/zm02-a c/zm02-b c/moduli) true)
  (check "crt-check-non-coprime"
         (c/crt-check c/zm02-a c/zm02-b @[(int/s64 6) (int/s64 10)]) false)
  (check-err "crt-check-zero-modulus"
             (fn [] (c/crt-check c/zm02-a c/zm02-b @[(int/s64 0) (int/s64 7)]))
             "modulus must be positive")
  (check-err "overflow-add"
             (fn [] (c/checked-add c/i64-max (int/s64 1)))
             "integer overflow")
  # --- Tarjan SCC (R2: 13 SCCs, 3 pairs + 10 singletons) ---
  (let [comps (g/scc)]
    (check "scc-count" (length comps) 13)
    (let [pairs (filter (fn [comp] (= (length comp) 2)) comps)
          singles (filter (fn [comp] (= (length comp) 1)) comps)]
      (check "scc-pairs" (length pairs) 3)
      (check "scc-singletons" (length singles) 10)
      # The three cycles, by member set (indices 0-based).
      (check "scc-pair-01-06"
             (not (nil? (find (fn [comp] (and (find (fn [v] (= v 0)) comp)
                                               (find (fn [v] (= v 5)) comp)))
                              pairs)))
             true)
      (check "scc-pair-03-08"
             (not (nil? (find (fn [comp] (and (find (fn [v] (= v 2)) comp)
                                               (find (fn [v] (= v 7)) comp)))
                              pairs)))
             true)
      (check "scc-pair-05-09"
             (not (nil? (find (fn [comp] (and (find (fn [v] (= v 4)) comp)
                                               (find (fn [v] (= v 8)) comp)))
                              pairs)))
             true)
      # Components sorted by lowest member: first members are
      # 0, 1, 2, 3, 4, 6, 9, 10, 11, 12, 13, 14, 15.
      (check "scc-order"
             (tuple ;(map (fn [comp] (apply min comp)) comps))
             [0 1 2 3 4 6 9 10 11 12 13 14 15]))
    # --- condensed DAG + Kahn topo (R2) ---
    (let [dag (g/condensed-dag comps)
          order (g/topo-order dag)]
      (check "condensed-size" (length dag) 13)
      (check "topo-covers-13" (length order) 13)
      (check "topo-order" order [0 1 3 4 5 7 8 9 10 11 12 2 6])
      # Topo respects every condensed edge.
      (let [pos (array/new-filled 13 -1)]
        (for i 0 13 (put pos (get order i) i))
        (var ok true)
        (for u 0 13
          (for v 0 13
            (when (= (get-in dag [u v]) 1)
              (when (not (< (get pos u) (get pos v)))
                (set ok false)))))
        (check "topo-respects-edges" ok true))
      # The condensed DAG has exactly 4 edges: 13->ZM-03,
      # 14->ZM-10, 15->ZM-03, 15->ZM-10 (components 10->2,
      # 11->6, 12->2, 12->6).
      (var nedges 0)
      (for u 0 13
        (for v 0 13
          (when (= (get-in dag [u v]) 1)
            (++ nedges))))
      (check "condensed-edges" nedges 4)
      (check "condensed-edge-10-2" (get-in dag [10 2]) 1)
      (check "condensed-edge-11-6" (get-in dag [11 6]) 1)
      (check "condensed-edge-12-2" (get-in dag [12 2]) 1)
      (check "condensed-edge-12-6" (get-in dag [12 6]) 1)))
  # --- fitness checks (R2) ---
  (check "fitness-in-range" (g/fitness-in-range) true)
  (check "fitness-matches-recomputed" (g/fitness-matches-recomputed) true)
  (check "residuals-zero" (g/residuals-zero) true)
  (for i 0 16
    (let [d (- (get-in g/fitness [i 6]) (get g/recomputed-f i))
          r (get g/score-residual i)]
      (check (string "fitness-tol-" (get g/candidate-ids i))
             (<= (math/abs d) 1e-6) true)
      (check (string "residual-tol-" (get g/candidate-ids i))
             (<= (math/abs r) 5e-7) true)))
  # --- Sobol generator (R1: Van der Corput dim 1, x^2+x+1 dim 2) ---
  (let [s (g/make-sobol)
        p1 (g/sobol-next s)
        p2 (g/sobol-next s)
        p3 (g/sobol-next s)
        p4 (g/sobol-next s)]
    # Gray code: n=1 -> (0.5, 0.5); n=2 -> (0.75, 0.25);
    # n=3 -> (0.25, 0.75); n=4 -> (0.375, 0.0). This is the
    # AS construction (x ^= v_c where c is the lowest set bit
    # of n), NOT the textbook Van der Corput order — the
    # sequence is still low-discrepancy, and the sobol search
    # below proves the stream matches the AS engine exactly.
    (check "sobol-p1" p1 [0.5 0.5])
    (check "sobol-p2" p2 [0.75 0.25])
    (check "sobol-p3" p3 [0.25 0.75])
    (check "sobol-p4" p4 [0.375 0.0]))
  # --- spectral search, zeta seed (R2) ---
  (let [r1 (g/search "zeta" 12)
        r2 (g/search "zeta" 12)]
    (check "zeta-survivors" (r1 :survivors) [0])
    (check "zeta-survivor-id" (get g/candidate-ids (r1 :best)) "ZM-01")
    (check "zeta-best" (r1 :best) 0)
    (check "zeta-best-score" (r1 :best-score) 0.9605851361647086)
    (check "zeta-epochs" (length (r1 :epochs)) 4)
    (check "zeta-epoch-3"
           [(get (get (r1 :epochs) 2) :alive)
            (get (get (r1 :epochs) 2) :best)
            (get (get (r1 :epochs) 2) :best-score)]
           [2 0 0.9621275592316462])
    (check "zeta-epoch-4"
           [(get (get (r1 :epochs) 3) :alive)
            (get (get (r1 :epochs) 3) :best)
            (get (get (r1 :epochs) 3) :best-score)]
           [1 0 0.9605851361647086])
    (check "zeta-deterministic" (= (r1 :survivors) (r2 :survivors)) true)
    (check "zeta-deterministic-score" (= (r1 :best-score) (r2 :best-score)) true)
    (check "zeta-contracts" (< (length (r1 :survivors)) 16) true)
    (check "zeta-has-survivor" (> (length (r1 :survivors)) 0) true)
    # Finding 7: the search is perturbation-penalized
    # RANKING, not discovery. The mode says so, and every
    # survivor is one of the 16 known candidate indices.
    (check "zeta-mode-is-perturbation-ranking"
           (r1 :mode) :perturbation-ranking)
    (check "zeta-survivors-subset-of-known-candidates"
           (all (fn [v] (and (>= v 0) (< v 16))) (r1 :survivors)) true)
    (check "zeta-survivor-ids-are-known"
           (tuple ;(map (fn [v] (get g/candidate-ids v)) (r1 :survivors)))
           ["ZM-01"]))
  # --- spectral search, sobol seed (R2) ---
  (let [r1 (g/search "sobol" 12)
        r2 (g/search "sobol" 12)]
    (check "sobol-survivors" (r1 :survivors) [5])
    (check "sobol-survivor-id" (get g/candidate-ids (r1 :best)) "ZM-06")
    (check "sobol-best" (r1 :best) 5)
    (check "sobol-best-score" (r1 :best-score) 0.9484129583333292)
    (check "sobol-epochs" (length (r1 :epochs)) 4)
    (check "sobol-epoch-3"
           [(get (get (r1 :epochs) 2) :alive)
            (get (get (r1 :epochs) 2) :best)
            (get (get (r1 :epochs) 2) :best-score)]
           [2 0 0.9522933333333329])
    (check "sobol-epoch-4"
           [(get (get (r1 :epochs) 3) :alive)
            (get (get (r1 :epochs) 3) :best)
            (get (get (r1 :epochs) 3) :best-score)]
           [1 5 0.9484129583333292])
    (check "sobol-deterministic" (= (r1 :survivors) (r2 :survivors)) true)
    (check "sobol-deterministic-score" (= (r1 :best-score) (r2 :best-score)) true)
    (check "sobol-contracts" (< (length (r1 :survivors)) 16) true)
    (check "sobol-has-survivor" (> (length (r1 :survivors)) 0) true)
    # Finding 7: same ranking discipline for the sobol seed.
    (check "sobol-mode-is-perturbation-ranking"
           (r1 :mode) :perturbation-ranking)
    (check "sobol-survivors-subset-of-known-candidates"
           (all (fn [v] (and (>= v 0) (< v 16))) (r1 :survivors)) true)
    (check "sobol-survivor-ids-are-known"
           (tuple ;(map (fn [v] (get g/candidate-ids v)) (r1 :survivors)))
           ["ZM-06"])
    # 0 survivors in common between the two seeds (R2: compare).
    (let [zs (g/search "zeta" 12)]
      (check "search-no-common-survivors"
             (tuple ;(filter (fn [v] (find (fn [w] (= w v)) (zs :survivors)))
                             (r1 :survivors)))
             [])))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
