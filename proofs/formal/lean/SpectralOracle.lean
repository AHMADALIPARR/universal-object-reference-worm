-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

import Std

-- `SpectralOracle.lean` -- spectral-oracle formalization for the
--     universal-object-reference-worm repo (NEW file, Lean 4 core + Std only,
--     no Mathlib).
--
--     Proves the spec identifiers UORW-SPECTRAL-001..004 (from
--     `audit/formal-spec.md`) for the search/oracle layer as it actually runs
--     in `kernels/runtime/graph.janet` and `kernels/runtime/search-baselines.janet`:
--       UORW-SPECTRAL-001 -- the candidate set is FIXED (16 candidates, no discovery);
--       UORW-SPECTRAL-002 -- survivor contraction is a subset, monotone nonincreasing;
--       UORW-SPECTRAL-003 -- the score definition and the gradient step's properties;
--       UORW-SPECTRAL-004 -- search termination by bounded fuel.
--
--     DESIGN CHOICE (documented): arithmetic is over SCALED INTEGERS (units of
--     10^-10), NOT over `Rat`. Core Lean v4.34.1 has no usable `Rat` decision
--     procedures (`omega` does not work on `Rat`, `decide` does not reduce
--     `Rat.normalize`, and the generic ordered-field lemmas are unavailable
--     without Mathlib). All quantities below are therefore `Int` in units of
--     10^-10 (e.g. the first zeta zero is stored as `141347251417`, meaning
--     14.1347251417). The score `F - 0.5*(|dGamma| + |dPhase|)` is carried in
--     DOUBLED units (`score2 = 2*F - (natAbs dGamma + natAbs dPhase)`) so the factor
--     0.5 is exact with no division.
--
--     WHAT IS NOT CLAIMED HERE:
--     * The stored decimal constants (e.g. gamma = 14.1347251417) are NOT
--       proven to be zeta zeros. Decimal-string matching does not establish a
--       zeta zero. The zeta-seed interval below carries the true value plus
--       lo/hi bounds as an explicit PROOF OBLIGATION (hypotheses `hLo`/`hHi`
--       that must be discharged externally); nothing in this file discharges
--       them.
--     * The gradient step is proven SIGN-CORRECT and BOUNDED. It is NOT proven
--       to converge to a global optimum (the objective is not shown convex,
--       and the algorithm perturbs before stepping, so no convergence theorem
--       is claimed).
--     * Contraction is MONOTONE NONINCREASING, not strictly decreasing: if all
--       survivors share the same score, none is strictly below the median and
--       the contraction keeps all of them. Termination therefore rests on the
--       FUEL bound (12 epochs by default), not on strict contraction.


namespace SpectralOracle

-- ============================================================================
-- UORW-SPECTRAL-001: the candidate set is fixed (16 candidates, no discovery).
-- ============================================================================

/-- The fixed candidate set: ZM-01..ZM-16, identified by their numbers.
    The search (`kernels/runtime/graph.janet` `search`) re-ranks these 16
    only; it discovers no new candidates. -/
def candidateIds : List Nat :=
  [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]

/-- UORW-SPECTRAL-001: exactly 16 candidates. -/
theorem spectral_001_fixed_count : candidateIds.length = 16 := rfl

/-- UORW-SPECTRAL-001: membership is exactly the range 1..16. -/
theorem spectral_001_membership (i : Nat) :
    i ∈ candidateIds ↔ 1 ≤ i ∧ i ≤ 16 := by
  constructor
  · intro h
    simp only [candidateIds] at h
    simp only [List.mem_cons, List.not_mem_nil, or_false] at h
    omega
  · intro h
    simp only [candidateIds, List.mem_cons, List.not_mem_nil, or_false]
    omega

-- ============================================================================
-- Spectral phase: the fractional part (scaled integers, units of 10^-10).
-- ============================================================================

/-- The scale: one unit is 10^-10. -/
def scale : Int := 10000000000

/-- Phase = fractional part of a scaled gamma value, in units of 10^-10.
    (`kernels/runtime/graph.janet` computes `phase = gamma - floor(gamma)`.) -/
def phase (gamma : Int) : Int := gamma % scale

/-- The phase lies in [0, scale): it is a genuine fractional part. -/
theorem phase_bounds (gamma : Int) :
    0 ≤ phase gamma ∧ phase gamma < scale := by
  unfold phase scale
  constructor <;> omega

/-- The defining property of the fractional part: gamma splits into its
    integer part and its phase. -/
theorem phase_split (gamma : Int) :
    gamma = (gamma / scale) * scale + phase gamma := by
  unfold phase scale
  omega

/-- The first stored zero (gamma_1 = 14.1347251417, scaled): its phase is
    the stored phase 0.1347251417 (scaled: 1347251417). This verifies the
    ARITHMETIC of the stored constants only -- it does not establish that
    14.1347251417 is a zeta zero. -/
theorem gamma1_phase : phase 141347251417 = 1347251417 := by
  unfold phase scale
  decide

-- ============================================================================
-- Zeta seed: an interval [lo, hi] carrying the true value as a proof
-- obligation (discharged externally, never by decimal-string matching).
-- ============================================================================

/-- A zeta seed: the true zero (external, in scaled units) together with an
    interval that must contain it. `hLo`/`hHi` are the proof obligations. -/
structure ZetaSeed where
  gammaTrue : Int
  lo : Int
  hi : Int
  hLo : lo ≤ gammaTrue
  hHi : gammaTrue ≤ hi

/-- The interval of a seed contains the true value (by the obligations). -/
theorem seed_contains (s : ZetaSeed) :
    s.lo ≤ s.gammaTrue ∧ s.gammaTrue ≤ s.hi :=
  ⟨s.hLo, s.hHi⟩

/-- The gamma_1 seed: the interval [gamma_1 - 1, gamma_1 + 1] in scaled
    units (i.e. 14.1347251417 ± 10^-10), for a true value `g` supplied
    with the two bound proofs. -/
def gamma1Seed (g : Int) (h1 : 141347251416 ≤ g) (h2 : g ≤ 141347251418) :
    ZetaSeed :=
  { gammaTrue := g, lo := 141347251416, hi := 141347251418, hLo := h1, hHi := h2 }

/-- The gamma_1 interval has width 2 scaled units (2 * 10^-10). -/
theorem gamma1Seed_width (g : Int) (h1 : 141347251416 ≤ g)
    (h2 : g ≤ 141347251418) :
    (gamma1Seed g h1 h2).hi - (gamma1Seed g h1 h2).lo = 2 := rfl

-- ============================================================================
-- UORW-SPECTRAL-003: score definition and gradient-step properties.
-- ============================================================================

/-- The score in DOUBLED units: `score2 = 2*F - (natAbs dGamma + natAbs dPhase)`.
    This is exactly twice the algorithm's `F - 0.5*(|dGamma| + |dPhase|)`
    (`kernels/runtime/search-baselines.janet`), so the factor 0.5 is exact
    and no division is needed. All arguments are scaled integers.
    Absolute values are `Int.natAbs` (core Lean has no `Int.abs` / `|x|`
    notation for `Int` without Mathlib); `omega` understands `natAbs`. -/
def score2 (f dGamma dPhase : Int) : Int :=
  2 * f - ((dGamma.natAbs : Int) + (dPhase.natAbs : Int))

/-- UORW-SPECTRAL-003: the score is monotone in the fitness F. -/
theorem score2_mono_f {f1 f2 dGamma dPhase : Int} (h : f1 ≤ f2) :
    score2 f1 dGamma dPhase ≤ score2 f2 dGamma dPhase := by
  unfold score2
  omega

/-- UORW-SPECTRAL-003: the score is antitone in |dGamma|. -/
theorem score2_anti_dGamma {f dGamma1 dGamma2 dPhase : Int}
    (h : dGamma1.natAbs ≤ dGamma2.natAbs) :
    score2 f dGamma2 dPhase ≤ score2 f dGamma1 dPhase := by
  unfold score2
  omega

/-- UORW-SPECTRAL-003: the score is antitone in |dPhase|. -/
theorem score2_anti_dPhase {f dGamma dPhase1 dPhase2 : Int}
    (h : dPhase1.natAbs ≤ dPhase2.natAbs) :
    score2 f dGamma dPhase2 ≤ score2 f dGamma dPhase1 := by
  unfold score2
  omega

/-- One gradient-ascent step on a coordinate, as run by the search:
    `x' = x - eta * sign(d) / 2` where `sign(d)` is 1 / -1 / 0.
    (The algorithm's `coordinate -= eta * 0.5 * sign(d)`; the `/ 2` is the
    0.5 factor, kept as integer division on scaled integers.) -/
def gradStep (x d eta : Int) : Int :=
  x - eta * (if d > 0 then 1 else if d < 0 then -1 else 0) / 2

/-- UORW-SPECTRAL-003: the step is SIGN-CORRECT -- when the deviation is
    positive and the rate is non-negative, the step does not increase x. -/
theorem gradStep_sign_pos {x d eta : Int} (hd : 0 < d) (heta : 0 ≤ eta) :
    gradStep x d eta ≤ x := by
  unfold gradStep
  rw [if_pos hd]
  omega

/-- UORW-SPECTRAL-003: the step is SIGN-CORRECT in the other direction. -/
theorem gradStep_sign_neg {x d eta : Int} (hd : d < 0) (heta : 0 ≤ eta) :
    x ≤ gradStep x d eta := by
  unfold gradStep
  rw [if_neg (by omega : ¬ d > 0), if_pos hd]
  omega

/-- UORW-SPECTRAL-003: the step is BOUNDED -- it moves x by at most
    `eta / 2 + 1` (the `+ 1` covers integer-division rounding). -/
theorem gradStep_bound (x d eta : Int) (heta : 0 ≤ eta) :
    ((gradStep x d eta - x).natAbs : Int) ≤ eta / 2 + 1 := by
  unfold gradStep
  by_cases h1 : d > 0
  · rw [if_pos h1]
    omega
  · by_cases h2 : d < 0
    · rw [if_neg h1, if_pos h2]
      omega
    · rw [if_neg h1, if_neg h2]
      omega

-- ============================================================================
-- UORW-SPECTRAL-002: contraction (median rule) and admission.
-- ============================================================================

/-- A survivor is a (candidate id, score) pair. -/
abbrev Survivor := Nat × Int

/-- The median-contraction rule: keep exactly the survivors whose score is
    at least the median `m` (the median itself is computed externally, at
    index `length >> 1` of the sorted scores). -/
def contract (s : List Survivor) (m : Int) : List Survivor :=
  s.filter (fun p => decide (m ≤ p.2))

/-- Admission predicate: a score is admitted iff it is at least the median. -/
def admitted (score median : Int) : Bool := decide (median ≤ score)

/-- Admission holds exactly when the score is at least the median. -/
theorem admitted_eq (score median : Int) :
    admitted score median = true ↔ median ≤ score := by
  simp only [admitted, decide_eq_true_eq]

/-- UORW-SPECTRAL-002: contraction keeps a SUBSET of the survivors. -/
theorem contract_subset (s : List Survivor) (m : Int) :
    (contract s m).Sublist s :=
  List.filter_sublist

/-- UORW-SPECTRAL-002: contraction is MONOTONE NONINCREASING in length. -/
theorem contract_length (s : List Survivor) (m : Int) :
    (contract s m).length ≤ s.length :=
  List.length_filter_le _ _

/-- Contraction keeps exactly the admitted survivors. -/
theorem contract_mem (s : List Survivor) (m : Int) (p : Survivor) :
    p ∈ contract s m ↔ p ∈ s ∧ admitted p.2 m = true := by
  simp only [contract, List.mem_filter, admitted, decide_eq_true_eq]

-- ============================================================================
-- UORW-SPECTRAL-004: search termination by bounded fuel.
-- ============================================================================

/-- Bounded search: iterate the contraction at most `fuel` times, stopping
    early when at most one survivor remains (the algorithm's stop condition
    `alive ≤ 1`; 12 epochs by default). Termination is structural on `fuel`. -/
def search (fuel : Nat) (s : List Survivor) (m : Int) : List Survivor :=
  match fuel with
  | 0 => s
  | fuel + 1 => if s.length ≤ 1 then s else search fuel (contract s m) m

/-- UORW-SPECTRAL-004: the search result is a SUBSET of the input. -/
theorem search_subset (fuel : Nat) (s : List Survivor) (m : Int) :
    (search fuel s m).Sublist s := by
  induction fuel generalizing s with
  | zero => exact List.Sublist.refl s
  | succ fuel ih =>
    simp only [search]
    by_cases h : s.length ≤ 1
    · rw [if_pos h]
      exact List.Sublist.refl s
    · rw [if_neg h]
      exact List.Sublist.trans (ih (contract s m)) (contract_subset s m)

/-- UORW-SPECTRAL-004: the search result is no longer than the input. -/
theorem search_length (fuel : Nat) (s : List Survivor) (m : Int) :
    (search fuel s m).length ≤ s.length :=
  List.Sublist.length_le (search_subset fuel s m)

/-- UORW-SPECTRAL-004: with zero fuel the search returns its input. -/
theorem search_zero_fuel (s : List Survivor) (m : Int) :
    search 0 s m = s := rfl

-- ============================================================================
-- Dependency-respecting computation: the OWL dependency graph has cycles,
-- so NO topological order (rank function) exists for the full graph.
-- ============================================================================

/-- The dependency relation from `zeta-mirror.owl` (the three 2-cycles):
    ZM-01 <-> ZM-06, ZM-03 <-> ZM-08, ZM-05 <-> ZM-09. -/
def depends (a b : Nat) : Prop :=
  (a = 1 ∧ b = 6) ∨ (a = 6 ∧ b = 1) ∨
  (a = 3 ∧ b = 8) ∨ (a = 8 ∧ b = 3) ∨
  (a = 5 ∧ b = 9) ∨ (a = 9 ∧ b = 5)

/-- A 2-cycle defeats any rank function: no assignment of ranks can make
    every dependency strictly decrease. -/
theorem no_rank_of_cycle (rank : Nat → Nat) (a b : Nat)
    (h1 : depends a b) (h2 : depends b a) :
    ¬ (∀ x y : Nat, depends x y → rank x < rank y) := by
  intro h
  have h1' := h a b h1
  have h2' := h b a h2
  omega

/-- The full OWL dependency graph admits NO topological order. -/
theorem no_topo_order (rank : Nat → Nat) :
    ¬ (∀ x y : Nat, depends x y → rank x < rank y) := by
  apply no_rank_of_cycle rank 1 6
  · simp [depends]
  · simp [depends]

end SpectralOracle

#print axioms SpectralOracle.spectral_001_fixed_count
#print axioms SpectralOracle.search_subset
#print axioms SpectralOracle.no_topo_order
#print axioms SpectralOracle.gradStep_sign_pos
#print axioms SpectralOracle.contract_subset
