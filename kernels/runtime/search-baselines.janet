# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/search-baselines.janet -- search baselines for
# the spectral search: random and unperturbed controls, plus a
# four-way comparison against the zeta and Sobol seeds.
#
# PERTURBATION-PENALIZED RANKING, NOT DISCOVERY. Every
# function here re-ranks the FIXED set of 16 OWL candidates
# by a perturbation-penalized score (or, for the
# unperturbed control, by unperturbed score). Nothing here
# generates a new candidate or discovers one: every
# survivor is one of the 16 known candidate IDs, and every
# result table carries a :mode field saying exactly which
# ranking it is (:perturbation-ranking or
# :unperturbed-ranking; compare-all carries
# :ranking-comparison). Any log, metric, or report that
# describes these baselines as candidate discovery is wrong.
#
# The search procedure is the graph/search procedure from
# kernels/runtime/graph.janet (lines 331-409), replicated here
# with the perturbation source parameterized. The gradient step,
# the score function, and the median-contraction rule are
# IDENTICAL to graph/search; only the perturbation source
# changes. This file does NOT edit graph.janet -- it imports
# it and reuses its data (fitness, seed-matrix, seed-table,
# candidate-ids, n-cand, search-lambda, search-step0,
# search-eta0, sign) and its zeta/sobol search directly.
#
# Replicated from graph/search (lines 331-409):
#   - state: gamma/phase start at the seed-matrix values;
#     alive starts all true; best/best-score start -1/-1.0.
#   - each epoch: step = 0.25/(1+e), eta = 0.1/(1+e).
#   - perturb each surviving coordinate by (og, op), then one
#     gradient-ascent step: coordinate -= eta*0.5*sign(d),
#     where d is the drift from the seed-matrix value.
#   - score every survivor: sc = F - 0.5*(|dG| + |dP|);
#     best/best-score track the maximum.
#   - contract: sort the live scores, take the median at index
#     (length >> 1), drop survivors strictly below it.
#   - record {:epoch :alive :best :best-score}; stop when
#     alive-count <= 1.
#   - return {:seed :mode :epochs [...] :survivors [...] :best <index>
#     :best-score <double>}. :mode is :perturbation-ranking
#     for the zeta, sobol, and random runs and
#     :unperturbed-ranking for the unperturbed control: the
#     result re-ranks the fixed 16-candidate set. No new
#     candidate is generated or discovered.
#
# Perturbation sources:
#   zeta:       og = (gamma_k - 14.1347251417)*0.01*step,
#               op = phase_k*step, from the zeta zeros
#               (graph/search; not reimplemented here).
#   sobol:      og = (sobol-0.5)*step, op = (sobol-0.5)*step
#               from the 2-D Sobol sequence
#               (graph/search; not reimplemented here).
#   random:     og = (rand-0.5)*step, op = (rand-0.5)*step,
#               rand from a 32-bit LCG (below), fixed seed
#               20261127, so results are reproducible.
#   unperturbed: og = 0, op = 0 every epoch -- the control:
#               only the gradient step and the median
#               contraction run.

(import ./graph :as graph)

# --- 32-bit LCG -------------------------------------------------
# state = (state * 1664525 + 1013904223) mod 2^32.
# Output = state / 2^32 as a double in [0, 1).
# The multiplication cannot overflow i64: state < 2^32, so
# state * 1664525 < 7.2e15 < 2^63 - 1.
(def lcg-a (int/s64 1664525))
(def lcg-c (int/s64 1013904223))
(def lcg-m (int/s64 4294967296))
(def lcg-seed 20261127)

(defn to-double [x]
  # int/s64 -> double at the float boundary (Janet does not
  # auto-promote; scan-number of the string form is exact
  # for values below 2^53).
  (scan-number (string x)))

(defn make-lcg [seed]
  @{:state (int/s64 seed)})

(defn lcg-next [lcg]
  (let [s (get lcg :state)
        ns (mod (+ (* s lcg-a) lcg-c) lcg-m)]
    (put lcg :state ns)
    (/ (to-double ns) 4294967296.0)))

# --- the parameterized search loop -------------------------------
# perturb is a function of [state e i step] returning a
# 2-tuple [og op]. state is an opaque per-run value (the LCG
# table for random, nil otherwise). Everything else is the
# graph/search loop, copied exactly.
(defn run-search [seed-name perturb state epochs]
  (let [gamma (array/new-filled graph/n-cand 0.0)
        phase (array/new-filled graph/n-cand 0.0)
        alive (array/new-filled graph/n-cand true)
        epoch-records @[]]
    (for i 0 graph/n-cand
      (put gamma i (get-in graph/seed-matrix [i 0]))
      (put phase i (get-in graph/seed-matrix [i 1])))
    (var alive-count graph/n-cand)
    (var best -1)
    (var best-score -1.0)
    (for e 0 epochs
      (let [step (/ graph/search-step0 (+ 1.0 e))
            eta (/ graph/search-eta0 (+ 1.0 e))]
        # Perturb, then one gradient-ascent step on the score.
        (for i 0 graph/n-cand
          (when (get alive i)
            (let [[og op] (perturb state e i step)]
              (put gamma i (+ (get gamma i) og))
              (put phase i (+ (get phase i) op))
              # Gradient ascent on score = F - LAMBDA*(|dG| + |dP|):
              # the gradient is -LAMBDA*sign(d), so step back toward
              # the seed.
              (let [dG (- (get gamma i) (get-in graph/seed-matrix [i 0]))
                    dP (- (get phase i) (get-in graph/seed-matrix [i 1]))]
                (put gamma i (- (get gamma i)
                                (* (* eta graph/search-lambda) (graph/sign dG))))
                (put phase i (- (get phase i)
                                (* (* eta graph/search-lambda) (graph/sign dP))))))))
        # Score every survivor.
        (let [scores (array/new-filled graph/n-cand -1.0)]
          (set best -1)
          (set best-score -1.0)
          (for i 0 graph/n-cand
            (when (get alive i)
              (let [dG (- (get gamma i) (get-in graph/seed-matrix [i 0]))
                    dP (- (get phase i) (get-in graph/seed-matrix [i 1]))
                    drift (+ (math/abs dG) (math/abs dP))
                    sc (- (get-in graph/fitness [i 6]) (* graph/search-lambda drift))]
                (put scores i sc)
                (when (> sc best-score)
                  (set best-score sc)
                  (set best i)))))
          # Contract: drop the survivors below the median score.
          (let [live @[]]
            (for i 0 graph/n-cand
              (when (get alive i)
                (array/push live (get scores i))))
            (let [sorted-live (sorted live)
                  median (get sorted-live (brshift (length sorted-live) 1))
                  dropped @[0]]
              (for i 0 graph/n-cand
                (when (and (get alive i) (< (get scores i) median))
                  (put alive i false)
                  (put dropped 0 (+ (get dropped 0) 1))))
              (set alive-count (- alive-count (get dropped 0))))))
        (array/push epoch-records
                    {:epoch (+ e 1) :alive alive-count
                     :best best :best-score best-score})
        (when (<= alive-count 1) (break))))
    (let [survivors @[]]
      (for i 0 graph/n-cand
        (when (get alive i)
          (array/push survivors i)))
      {:seed seed-name
       :mode (if (= seed-name "unperturbed")
               :unperturbed-ranking
               :perturbation-ranking)
       :epochs (tuple ;epoch-records)
       :survivors (tuple ;survivors)
       :best best
       :best-score best-score})))

# --- the two new baselines ---------------------------------------
# Random: perturbation from the fixed-seed LCG, paralleling
# the sobol branch's (sobol-0.5)*step.
(defn search-random [epochs]
  (let [lcg (make-lcg lcg-seed)]
    (run-search "random"
                (fn [state e i step]
                  [(* (- (lcg-next state) 0.5) step)
                   (* (- (lcg-next state) 0.5) step)])
                lcg
                epochs)))

# Unperturbed: no perturbation at all -- the control baseline.
# Only the gradient step and the median contraction run.
(defn search-unperturbed [epochs]
  (run-search "unperturbed"
              (fn [state e i step] [0.0 0.0])
              nil
              epochs))

# --- four-way comparison ------------------------------------------
(defn survivors-in-common [results]
  # Count candidate indices present in ALL FOUR survivor sets.
  # (Janet has no set constructor or contains?; a set is a
  # table mapping each member to true, membership is (get t i).)
  (let [sets (map (fn [r]
                    (let [t @{}]
                      (each i (get r :survivors)
                        (put t i true))
                      t))
                  results)]
    (length (filter (fn [i]
                      (all (fn [s] (get s i)) sets))
                    (range graph/n-cand)))))

(defn compare-all [epochs]
  "Run all four ranking baselines (zeta, sobol, random,
  unperturbed) for `epochs` epochs and compare them.
  Returns {:zeta :sobol :random :unperturbed
  :best-overall :best-score :survivors-in-common
  :mode :ranking-comparison}. This compares four rankings
  of the fixed 16-candidate set; it discovers nothing and
  generates no new candidate."
  (let [zeta (graph/search "zeta" epochs)
        sobol (graph/search "sobol" epochs)
        random (search-random epochs)
        unperturbed (search-unperturbed epochs)
        all [zeta sobol random unperturbed]
        best-r (reduce (fn [a b]
                         (if (> (get b :best-score) (get a :best-score)) b a))
                       (get all 0)
                       (drop 1 all))]
    {:zeta zeta
     :sobol sobol
     :random random
     :unperturbed unperturbed
     :best-overall (get best-r :seed)
     :best-score (get best-r :best-score)
     :survivors-in-common (survivors-in-common all)
     :mode :ranking-comparison}))

(defn baseline-report [epochs]
  "Printable four-way ranking comparison. The report is a
  ranking of the fixed 16-candidate set; it states its
  mode up front and discovers nothing."
  (let [c (compare-all epochs)
        lines @["ranking only: the 16 known candidates re-ranked; no new candidates discovered"]]
    (each [seed key] [["zeta" :zeta] ["sobol" :sobol]
                      ["random" :random] ["unperturbed" :unperturbed]]
      (let [r (get c key)]
        (array/push lines
                    (string/format "%s: survivor %s best %.15f (%d survivors)"
                                   seed
                                   (get graph/candidate-ids (get r :best))
                                   (get r :best-score)
                                   (length (get r :survivors))))))
    (array/push lines
                (string/format "best overall: %s %.15f"
                               (get c :best-overall) (get c :best-score)))
    (array/push lines
                (string/format "survivors in common (all four): %d"
                               (get c :survivors-in-common)))
    (string/join lines "\n")))
