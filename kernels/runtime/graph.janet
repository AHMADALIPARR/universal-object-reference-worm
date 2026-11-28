# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/graph.janet — graph kernels: Tarjan SCC,
# condensed DAG, deterministic topological order (Kahn,
# lowest index first), fitness consistency, the 2-D Sobol
# generator, and the spectral search.
#
# Native Janet synthesis of the AssemblyScript engine:
#   olsl/graph.ts (the graph kernels)
#   olsl/graph-data.ts (the lowered ontology values)
# The AssemblyScript engine is retired; this kernel is its
# verified replacement. The data tables below are the raw OWL
# values from olsl/graph-data.ts, copied exactly; every
# derived structure (SCCs, condensed DAG, order, search
# results) is COMPUTED here, never baked in.
#
# The DOT generators in olsl/graph.ts are presentation, not
# computation, and are not translated here. The CLI owns DOT
# output.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Sobol direction numbers are held as int/s64 masked to
#      32 bits (u32-mask). Janet's brshift is arithmetic, so
#      it is only a logical shift on non-negative values;
#      keeping every value masked non-negative makes every
#      shift in the recurrence a logical shift, matching the
#      AS u32 shifts. The final point converts the masked
#      32-bit value to a double with an exact string
#      round-trip (values are below 2^32).
#  D2. Janet `=` does NOT coerce across numeric types. All
#      integer comparisons in the graph code use plain ints;
#      all double comparisons use doubles. The two never
#      mix.
#  D3. Median: the AS code takes live[live.length >> 1] (the
#      upper median for even counts). The Janet code takes
#      (get live (brshift (length live) 1)) — the same index.

# --- The lowered ontology values (olsl/graph-data.ts) ---
(def candidate-ids
  ["ZM-01" "ZM-02" "ZM-03" "ZM-04" "ZM-05" "ZM-06" "ZM-07" "ZM-08"
   "ZM-09" "ZM-10" "ZM-11" "ZM-12" "ZM-13" "ZM-14" "ZM-15" "ZM-16"])

(def reported-verdicts
  ["ADMIT" "ADMIT" "ADMIT" "ADMIT" "ADMIT" "ADMIT" "ADMIT" "ADMIT"
   "ADMIT" "ADMIT" "REJECT" "REJECT" "REJECT"
   "UNRESOLVED" "UNRESOLVED" "UNRESOLVED"])

# Adjacency 16x16: reportedDependsOn, row = source, col = target.
(def adjacency
  [[0 0 0 0 0 1 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 1 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0]
   [1 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 1 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 1 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 1 0 0 0 0 0 0 0 0 0 0 0 0 0]
   [0 0 0 0 0 0 0 0 0 1 0 0 0 0 0 0]
   [0 0 1 0 0 0 0 0 0 1 0 0 0 0 0 0]])

# Fitness 16x7: columns N, C, E, R, U, K, F.
(def fitness
  [[0.99 0.99 0.99 0.99 0.99 0.2104 0.96896]
   [0.937655 0.99 0.99 0.99 0.99 0.2404 0.955491]
   [0.908373 0.99 0.99 0.99 0.99 0.2704 0.946635]
   [0.930255 0.99 0.99 0.99 0.99 0.2904 0.949011]
   [0.969113 0.99 0.99 0.99 0.99 0.3404 0.951783]
   [0.94302 0.99 0.99 0.99 0.99 0.1904 0.961564]
   [0.922935 0.99 0.99 0.99 0.978941 0.2704 0.947888]
   [0.971516 0.99 0.99 0.99 0.99 0.3304 0.953263]
   [0.89857 0.99 0.99 0.99 0.99 0.2104 0.950674]
   [0.909078 0.99 0.99 0.99 0.99 0.2304 0.950776]
   [0.6 0.05 0.02 0.9 0.05 0.5 0.23]
   [0.5 0.08 0.04 0.92 0.05 0.55 0.2205]
   [0.45 0.06 0.03 0.95 0.1 0.4 0.23]
   [0.78 0.78 0.78 0.725169 0.78 0.6404 0.707735]
   [0.78 0.78 0.760477 0.78 0.78 0.5904 0.716079]
   [0.78 0.78 0.78 0.697109 0.78 0.5704 0.710526]])

# The OWL's recomputed F per candidate.
(def recomputed-f
  [0.96896 0.955491 0.9466346 0.949011 0.9517826 0.961564 0.94788815
   0.9532632 0.950674 0.9507756 0.23 0.2205 0.23 0.70773535 0.71607925
   0.71052635])

# The OWL's score residual per candidate.
(def score-residual
  [0.0 0.0 4e-07 0.0 4e-07 0.0 -1.5e-07 -2e-07 0.0 4e-07 0.0 0.0 0.0
   -3.5e-07 -2.5e-07 -3.5e-07])

# Spectral seeds 16x4: [gamma, phase, angleRad, seedIndex].
(def seed-matrix
  [[14.1347251417 0.1347251417 0.8465030308 1.0]
   [21.0220396388 0.0220396388 0.1384791347 2.0]
   [25.0108575801 0.0108575801 0.0682201878 3.0]
   [30.4248761259 0.4248761259 2.6695754316 4.0]
   [32.9350615877 0.9350615877 5.8751652291 5.0]
   [37.5861781588 0.5861781588 3.6830659948 6.0]
   [40.9187190121 0.9187190121 5.7724817983 7.0]
   [43.3270732809 0.3270732809 2.0550620329 8.0]
   [48.0051508812 0.0051508812 0.0323639411 9.0]
   [49.7738324777 0.7738324777 4.8621328541 10.0]
   [14.1347251417 0.1347251417 0.8465030308 1.0]
   [21.0220396388 0.0220396388 0.1384791347 2.0]
   [25.0108575801 0.0108575801 0.0682201878 3.0]
   [30.4248761259 0.4248761259 2.6695754316 4.0]
   [32.9350615877 0.9350615877 5.8751652291 5.0]
   [37.5861781588 0.5861781588 3.6830659948 6.0]])

# The ten spectral seeds, in seed order: [gamma, phase, angleRad].
(def seed-table
  [[14.1347251417 0.1347251417 0.8465030308]
   [21.0220396388 0.0220396388 0.1384791347]
   [25.0108575801 0.0108575801 0.0682201878]
   [30.4248761259 0.4248761259 2.6695754316]
   [32.9350615877 0.9350615877 5.8751652291]
   [37.5861781588 0.5861781588 3.6830659948]
   [40.9187190121 0.9187190121 5.7724817983]
   [43.3270732809 0.3270732809 2.0550620329]
   [48.0051508812 0.0051508812 0.0323639411]
   [49.7738324777 0.7738324777 4.8621328541]])

(def n-cand 16)
(def n-fit 7)

# --- Tarjan SCC (recursive; 16 nodes) ---
(defn comp-min [c]
  (apply min c))

(defn scc []
  (let [state @{:index 0 :stack @[] :on-stack @[] :idx @[] :low @[]
                :comps @[]}]
    (for i 0 n-cand
      (array/push (state :on-stack) false)
      (array/push (state :idx) -1)
      (array/push (state :low) -1))
    (var strongconnect nil)
    (set strongconnect
         (fn [v]
           (put (state :idx) v (state :index))
           (put (state :low) v (state :index))
           (put state :index (+ (state :index) 1))
           (array/push (state :stack) v)
           (put (state :on-stack) v true)
           (for w 0 n-cand
             (when (not= (get-in adjacency [v w]) 0)
               (if (< (get (state :idx) w) 0)
                 (do (strongconnect w)
                     (put (state :low) v
                          (min (get (state :low) v)
                               (get (state :low) w))))
                 (when (get (state :on-stack) w)
                   (put (state :low) v
                        (min (get (state :low) v)
                             (get (state :idx) w)))))))
           (when (= (get (state :low) v) (get (state :idx) v))
             (var comp @[])
             (var w -1)
             (while (not= w v)
               (set w (array/pop (state :stack)))
               (put (state :on-stack) w false)
               (array/push comp w))
             (array/push (state :comps) (tuple ;comp)))))
    (for v 0 n-cand
      (when (< (get (state :idx) v) 0)
        (strongconnect v)))
    # Deterministic order: sort components by their lowest member.
    (tuple ;(sorted-by comp-min (state :comps)))))

# Component id per candidate, from the SCCs.
(defn component-of [comps]
  (let [out (array/new-filled n-cand 0)]
    (for c 0 (length comps)
      (each v (get comps c)
        (put out v c)))
    (tuple ;out)))

# Condensed DAG adjacency (component x component), edges between
# distinct components only. Self-loops and intra-component edges
# are dropped: that is what makes it a DAG.
(defn condensed-dag [comps]
  (let [n (length comps)
        comp-of (component-of comps)
        dag (array/new n)]
    (for i 0 n
      (array/push dag (array/new-filled n 0)))
    (for a 0 n-cand
      (for b 0 n-cand
        (when (not= (get-in adjacency [a b]) 0)
          (let [ca (get comp-of a)
                cb (get comp-of b)]
            (when (not= ca cb)
              (put (get dag ca) cb 1))))))
    (tuple ;(map (fn [row] (tuple ;row)) dag))))

# Kahn topological order over the condensed DAG. Deterministic:
# at every step the lowest-index available component is taken.
(defn topo-order [dag]
  (let [n (length dag)
        indeg (array/new-filled n 0)]
    (for i 0 n
      (for j 0 n
        (when (= (get-in dag [i j]) 1)
          (put indeg j (+ (get indeg j) 1)))))
    (let [order @[]
          used (array/new-filled n false)]
      (for k 0 n
        (var pick -1)
        (for i 0 n
          (when (and (= pick -1) (not (get used i)) (= (get indeg i) 0))
            (set pick i)))
        (when (< pick 0) (break))
        (put used pick true)
        (array/push order pick)
        (for j 0 n
          (when (= (get-in dag [pick j]) 1)
            (put indeg j (- (get indeg j) 1)))))
      (tuple ;order))))

# --- fitness consistency (the OWL's own claims) ---
(defn fitness-in-range []
  (var ok true)
  (for i 0 n-cand
    (for j 0 n-fit
      (let [v (get-in fitness [i j])]
        (when (or (< v 0.0) (> v 1.0))
          (set ok false)))))
  ok)

# The OWL stores F rounded to 6 decimals, so F is the 6-decimal
# rounding of recomputedF: the difference is at most 5e-7.
# The check uses the 1e-6 tolerance from the AS engine.
(defn fitness-matches-recomputed []
  (var ok true)
  (for i 0 n-cand
    (let [d (- (get-in fitness [i 6]) (get recomputed-f i))]
      (when (or (< d -1e-6) (> d 1e-6))
        (set ok false))))
  ok)

# The OWL's score residual is exactly F minus recomputedF, the
# 6-decimal rounding residual, so it is consistent and within 5e-7.
(defn residuals-zero []
  (var ok true)
  (for i 0 n-cand
    (let [r (get score-residual i)]
      (when (or (< r -5e-7) (> r 5e-7))
        (set ok false))
      (let [d (- r (- (get-in fitness [i 6]) (get recomputed-f i)))]
        (when (or (< d -1e-12) (> d 1e-12))
          (set ok false)))))
  ok)

# --- Sobol sequence (2-D, Gray code) ---
# Dimension 1 is the Van der Corput sequence in base 2.
# Dimension 2 uses the primitive polynomial x^2 + x + 1 with the
# standard initial direction numbers v1 = 1/2, v2 = 3/4.
# See D1: all state is int/s64 masked to 32 bits.
(def u32-mask (int/s64 0xFFFFFFFF))
(def u32-two32 4294967296.0)

(defn u32->double [x]
  # x is a masked 32-bit value held as int/s64; the string
  # round-trip is exact for values below 2^32.
  (scan-number (string x)))

(defn make-sobol []
  (let [v1 (array/new-filled 32 (int/s64 0))
        v2 (array/new-filled 32 (int/s64 0))]
    (for j 0 32
      (put v1 j (blshift (int/s64 1) (- 31 j))))
    (put v2 0 (int/s64 0x80000000))
    (put v2 1 (int/s64 0xC0000000))
    (for j 2 32
      (put v2 j
           (band (bxor (bxor (brshift (get v2 (- j 1)) 1)
                             (get v2 (- j 2)))
                       (brshift (get v2 (- j 2)) 2))
                 u32-mask)))
    @{:v1 v1 :v2 v2 :x1 (int/s64 0) :x2 (int/s64 0) :n 0}))

# Next point in [0,1)^2.
(defn sobol-next [s]
  (put s :n (+ (s :n) 1))
  # Index of the lowest set bit of n (Gray code).
  (var c 0)
  (var m (s :n))
  (while (= (band m 1) 0)
    (set m (brshift m 1))
    (++ c))
  (put s :x1 (bxor (s :x1) (get (s :v1) c)))
  (put s :x2 (bxor (s :x2) (get (s :v2) c)))
  [(/ (u32->double (s :x1)) u32-two32)
   (/ (u32->double (s :x2)) u32-two32)])

# --- the spectral search ---
# PERTURBATION-PENALIZED RANKING, NOT DISCOVERY. This
# search re-ranks the FIXED set of 16 OWL candidates
# (candidate-ids ZM-01..ZM-16) by a perturbation-penalized
# score. It generates no new candidates and discovers
# nothing: every survivor is one of the 16 known
# candidates, and the only thing that changes across
# epochs is the ranking. Any log, metric, or report that
# describes this search as candidate discovery is wrong.
# The OLSL search procedure (defined in olsl/graph.ts):
#   state: each candidate has fitness F and a spectral coordinate
#     (gamma, phase) starting at its seed.
#   score(c) = F_c - LAMBDA * (|dGamma| + |dPhase|), LAMBDA = 0.5,
#     where d is the drift of the coordinate from its seed.
#   each epoch: perturb every surviving coordinate by a deterministic
#     offset (zeta seed: the zeta zeros; sobol seed: a 2-D Sobol
#     sequence), then take one gradient-ascent step on the score
#     (the gradient of -LAMBDA*|d| is -LAMBDA*sign(d), so the step
#     pulls the coordinate back toward its seed), with a step size
#     that decays per epoch. Then contract: drop the candidates
#     below the median score. Deterministic: same input, same output.
(def search-lambda 0.5)
(def search-step0 0.25)
(def search-eta0 0.1)

(defn sign [x]
  (cond (> x 0.0) 1.0
        (< x 0.0) -1.0
        0.0))

# Run the search for `epochs` epochs from the named seed.
# seed "zeta" draws perturbation offsets from the zeta zeros;
# seed "sobol" draws them from the 2-D Sobol sequence.
# Returns {:seed :mode :epochs [{:epoch :alive :best :best-score} ...]
#          :survivors [...] :best <index> :best-score <double>}.
# :mode is :perturbation-ranking: the result re-ranks the
# fixed 16-candidate set by perturbation-penalized score.
# No new candidate is generated or discovered; every
# survivor is one of the 16 known candidate IDs.
(defn search [seed epochs]
  (let [sobol (make-sobol)
        gamma (array/new-filled n-cand 0.0)
        phase (array/new-filled n-cand 0.0)
        alive (array/new-filled n-cand true)
        epoch-records @[]]
    (for i 0 n-cand
      (put gamma i (get-in seed-matrix [i 0]))
      (put phase i (get-in seed-matrix [i 1])))
    (var alive-count n-cand)
    (var best -1)
    (var best-score -1.0)
    (for e 0 epochs
      (let [step (/ search-step0 (+ 1.0 e))
            eta (/ search-eta0 (+ 1.0 e))]
        # Perturb, then one gradient-ascent step on the score.
        (for i 0 n-cand
          (when (get alive i)
            (var og 0.0)
            (var op 0.0)
            (if (= seed "sobol")
              (let [p (sobol-next sobol)]
                (set og (* (- (get p 0) 0.5) step))
                (set op (* (- (get p 1) 0.5) step)))
              (let [z (get seed-table (mod (+ e i) 10))]
                (set og (* (* (- (get z 0) 14.1347251417) 0.01) step))
                (set op (* (get z 1) step))))
            (put gamma i (+ (get gamma i) og))
            (put phase i (+ (get phase i) op))
            # Gradient ascent on score = F - LAMBDA*(|dG| + |dP|):
            # the gradient is -LAMBDA*sign(d), so step back toward
            # the seed.
            (let [dG (- (get gamma i) (get-in seed-matrix [i 0]))
                  dP (- (get phase i) (get-in seed-matrix [i 1]))]
              (put gamma i (- (get gamma i)
                              (* (* eta search-lambda) (sign dG))))
              (put phase i (- (get phase i)
                              (* (* eta search-lambda) (sign dP)))))))
        # Score every survivor.
        (let [scores (array/new-filled n-cand -1.0)]
          (set best -1)
          (set best-score -1.0)
          (for i 0 n-cand
            (when (get alive i)
              (let [dG (- (get gamma i) (get-in seed-matrix [i 0]))
                    dP (- (get phase i) (get-in seed-matrix [i 1]))
                    drift (+ (math/abs dG) (math/abs dP))
                    sc (- (get-in fitness [i 6]) (* search-lambda drift))]
                (put scores i sc)
                (when (> sc best-score)
                  (set best-score sc)
                  (set best i)))))
          # Contract: drop the survivors below the median score.
          (let [live @[]]
            (for i 0 n-cand
              (when (get alive i)
                (array/push live (get scores i))))
            (let [sorted-live (sorted live)
                  median (get sorted-live (brshift (length sorted-live) 1))
                  dropped @[0]]
              (for i 0 n-cand
                (when (and (get alive i) (< (get scores i) median))
                  (put alive i false)
                  (put dropped 0 (+ (get dropped 0) 1))))
              (set alive-count (- alive-count (get dropped 0))))))
        (array/push epoch-records
                    {:epoch (+ e 1) :alive alive-count
                     :best best :best-score best-score})
        (when (<= alive-count 1) (break))))
    (let [survivors @[]]
      (for i 0 n-cand
        (when (get alive i)
          (array/push survivors i)))
      {:seed seed
       :mode :perturbation-ranking
       :epochs (tuple ;epoch-records)
       :survivors (tuple ;survivors)
       :best best
       :best-score best-score})))
