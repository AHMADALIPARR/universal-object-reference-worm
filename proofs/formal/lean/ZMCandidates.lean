-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

import Std

-- ZMCandidates.lean -- per-candidate formalizations for ZM-01..ZM-16
-- (NEW file, Lean 4 core + Std only, no Mathlib).
--
-- Source of every claim: `zeta-mirror.owl` at the repo root
-- (`formalExpression` + `assumptions` + `counterexamples` + `oracle_verdict`
-- per candidate, epoch 12). For each candidate this file records the ORIGINAL
-- assertion, the CORRECTION where the original is invalid, and proves what
-- can actually be established in core Lean. Nothing is weakened to obtain a
-- build: a weaker supporting lemma carries a different name, and the spec
-- proposition itself is marked UNVERIFIED where it cannot be proven here.
--
-- Verdicts from the OWL (epoch 12): ADMIT 10 (ZM-01..ZM-10 except ZM-04? --
-- see below), REJECT 3 (ZM-11, ZM-12, ZM-13), UNRESOLVED 3 (ZM-14, ZM-15,
-- ZM-16). Per-candidate status in this file:
--   ZM-01  ADMIT, corrected: global equivalence FALSE (sign-flip
--          counterexample, proven); positive-orthant injectivity proven.
--   ZM-02  ADMIT: concrete CRT instance proven (M, pairwise coprimality,
--          reconstruction value, congruences). The GENERAL CRT isomorphism
--          is UNVERIFIED here (needs Mathlib's ModEq / CRT machinery).
--   ZM-03  ADMIT: mixing-time bound UNVERIFIED (needs Real/log/spectral gap).
--   ZM-04  ADMIT: Kleisli associativity UNVERIFIED (needs stochastic
--          kernels); plain function-composition associativity is a supporting
--          lemma only (different name, NOT the claim).
--   ZM-05  ADMIT: entropy bound UNVERIFIED (needs Real/log/quantum info).
--   ZM-06  ADMIT: SLERP formula UNVERIFIED (needs Real/trig).
--   ZM-07  ADMIT: shear determinants proven (det = 1, incl. the product);
--          the O(dt^2) energy error is UNVERIFIED (needs Real analysis).
--   ZM-08  ADMIT: Ramanujan bound UNVERIFIED (needs spectral graph theory).
--   ZM-09  ADMIT: max-flow min-cut UNVERIFIED (needs graph theory).
--   ZM-10  ADMIT as stated is FALSE for N > 3f+1 (counterexample proven);
--          the CORRECTED claim (N = 3f+1) is proven by counting.
--   ZM-11  REJECT: uniform-counting lemma proven; the original `≠` claim is
--          refuted (the count is exactly T).
--   ZM-12  REJECT: log/sqrt separation proven at N = 2^20 (20 < 1024); the
--          full BBBV theorem is UNVERIFIED (needs quantum query complexity).
--   ZM-13  REJECT: refutation proven conditional on the Strassen instance
--          (slice rank 4, exact rank 7), stated as explicit hypotheses.
--   ZM-14  UNRESOLVED: proposition stated, NO operator constructed, NO
--          theorem claimed. (Do NOT manufacture an operator; do NOT assert
--          imported RH proves its existence.)
--   ZM-15  UNRESOLVED: the claimed direction (P ≠ NP → OWF) is UNRESOLVED
--          (Pessiland); the contrapositive relating the two directions is
--          proven as pure logic.
--   ZM-16  UNRESOLVED: proposition stated, no theorem claimed.
-- Also: UORW-ORACLE-001 (admission soundness) and UORW-ORACLE-002
-- (kernel-verified requires a receipt) are proven here.

namespace ZMCandidates

-- ============================================================================
-- UORW-ORACLE-001 / UORW-ORACLE-002: oracle verdicts and receipts.
-- ============================================================================

/-- The seven oracle verdict states (from `kernels/symbolic/oracle.janet`). -/
inductive OracleVerdict where
  | sourceIndexed
  | symbolicMatch
  | numericallyVerified
  | kernelVerified
  | rejected
  | unresolved
  | backendUnavailable
  deriving DecidableEq, Repr

/-- A kernel receipt: the source digest, the prover, and its version.
    (Receipt format per `proofs/formal/RECEIPT.md`.) -/
structure Receipt where
  digest : String
  prover : String
  version : String
  deriving DecidableEq, Repr

/-- An oracle result: a verdict plus an optional receipt. -/
structure OracleResult where
  verdict : OracleVerdict
  receipt : Option Receipt
  deriving DecidableEq, Repr

/-- UORW-ORACLE-001: admission -- the four admit states. -/
def admitted (v : OracleVerdict) : Bool :=
  match v with
  | OracleVerdict.sourceIndexed => true
  | OracleVerdict.symbolicMatch => true
  | OracleVerdict.numericallyVerified => true
  | OracleVerdict.kernelVerified => true
  | OracleVerdict.rejected => false
  | OracleVerdict.unresolved => false
  | OracleVerdict.backendUnavailable => false

/-- UORW-ORACLE-001: admission never admits a rejected, unresolved, or
    backend-unavailable verdict. -/
theorem oracle_001_admission_sound (v : OracleVerdict) :
    admitted v = true →
      v ≠ OracleVerdict.rejected ∧ v ≠ OracleVerdict.unresolved ∧
        v ≠ OracleVerdict.backendUnavailable := by
  intro h
  cases v <;> simp only [admitted] at h <;> simp_all

/-- A result is well-formed when a kernel-verified verdict carries a receipt. -/
def WellFormed (r : OracleResult) : Prop :=
  r.verdict = OracleVerdict.kernelVerified → ∃ rc : Receipt, r.receipt = some rc

/-- The only way to build a kernel-verified result: with a receipt. -/
def kernelVerifiedWithReceipt (rc : Receipt) : OracleResult :=
  { verdict := OracleVerdict.kernelVerified, receipt := some rc }

/-- UORW-ORACLE-002: a kernel-verified result built with a receipt is
    well-formed. -/
theorem oracle_002_with_receipt (rc : Receipt) :
    WellFormed (kernelVerifiedWithReceipt rc) := by
  intro _
  exact ⟨rc, rfl⟩

/-- UORW-ORACLE-002: a kernel-verified verdict WITHOUT a receipt is NOT
    well-formed -- no successful receipt can ever be produced for it. -/
theorem oracle_002_without_receipt :
    ¬ WellFormed { verdict := OracleVerdict.kernelVerified, receipt := none } := by
  intro h
  have h2 := h rfl
  obtain ⟨rc, hrc⟩ := h2
  simp at hrc

-- ============================================================================
-- ZM-02: CRT over the explicit moduli 977, 983, 991, 997.
-- Original: "Z / (prod m_i) Z ~= prod (Z / m_i Z) for gcd(m_i, m_j) = 1",
-- assumptions: pairwise coprime moduli, inputs bounded within M = prod m_i.
-- ============================================================================

/-- The ZM-02 moduli. -/
def crtModuli : List Nat := [977, 983, 991, 997]

/-- ZM-02: the dynamic range M = 977 * 983 * 991 * 997. -/
theorem zm02_M : 977 * 983 * 991 * 997 = 948892238557 := by decide

/-- ZM-02: the moduli are pairwise coprime. -/
theorem zm02_pairwise_coprime :
    Nat.gcd 977 983 = 1 ∧ Nat.gcd 977 991 = 1 ∧ Nat.gcd 977 997 = 1 ∧
    Nat.gcd 983 991 = 1 ∧ Nat.gcd 983 997 = 1 ∧ Nat.gcd 991 997 = 1 := by
  decide

/-- ZM-02: the reconstruction value (a + b) mod M for a = 123456789,
    b = 987654321. -/
theorem zm02_reconstruction :
    (123456789 + 987654321) % 948892238557 = 1111111110 := by decide

/-- ZM-02: the reconstruction satisfies the CRT congruences (it reduces to
    a + b modulo each m_i). -/
theorem zm02_congruences :
    1111111110 % 977 = (123456789 + 987654321) % 977 ∧
    1111111110 % 983 = (123456789 + 987654321) % 983 ∧
    1111111110 % 991 = (123456789 + 987654321) % 991 ∧
    1111111110 % 997 = (123456789 + 987654321) % 997 := by
  decide

/-- ZM-02 counterexample (from the OWL): non-coprime moduli 6, 10 collapse
    the dynamic range to lcm(6, 10) = 30 < 60, and the CRT map is not
    injective -- 30 and 0 agree mod 6 and mod 10 but differ mod 60. -/
theorem zm02_nonCoprime_collapse :
    Nat.lcm 6 10 = 30 ∧ 30 < 60 ∧
    (∃ x y : Nat, x % 6 = y % 6 ∧ x % 10 = y % 10 ∧ x % 60 ≠ y % 60) := by
  refine ⟨by decide, by decide, 30, 0, by decide, by decide, by decide⟩

-- ============================================================================
-- ZM-01: Fisher-Rao / sphere isometry, p_i = x_i^2.
-- Original: "ds^2_FR(p) = sum_i (dp_i)^2 / p_i = 4 sum_i (dx_i)^2",
-- assumptions: x in S^(n-1)_+ (positive orthant), smooth interior p_i > 0.
-- Counterexample (OWL): sign flips x_i -> -x_i map to the same p_i.
-- ============================================================================

/-- ZM-01 sign-flip: squaring forgets the sign (the counterexample's core). -/
theorem zm01_signFlip (x : Int) : (-x) * (-x) = x * x := by
  rw [Int.neg_mul, Int.mul_neg, Int.neg_neg]

/-- ZM-01: the map x -> x^2 is NOT injective globally -- the original
    global equivalence is FALSE (2^n-fold cover). -/
theorem zm01_notInjective :
    ∃ x y : Int, x ≠ y ∧ x * x = y * y :=
  ⟨1, -1, by decide, by decide⟩

/-- ZM-01 CORRECTED (positive orthant, as assumed): on non-negative
    integers squaring IS injective. -/
theorem zm01_positiveInjective (x y : Nat) (h : x * x = y * y) : x = y :=
  Nat.mul_self_inj.mp h

-- ============================================================================
-- ZM-07: symplectic integrator, det(D Phi_dt) = 1.
-- Original: "det(D Phi_dt) = 1; |H(q_n, p_n) - H(q_0, p_0)| = O(dt^2)",
-- assumptions: separable Hamiltonian H(q,p) = T(p) + V(q), bounded dt.
-- The O(dt^2) energy error is UNVERIFIED here (needs Real analysis).
-- ============================================================================

/-- The 2x2 determinant. -/
def det2 (a b c d : Int) : Int := a * d - b * c

/-- ZM-07: a shear [[1, a], [0, 1]] has determinant 1. -/
theorem zm07_shear_upper (a : Int) : det2 1 a 0 1 = 1 := by
  simp [det2]

/-- ZM-07: a shear [[1, 0], [b, 1]] has determinant 1. -/
theorem zm07_shear_lower (b : Int) : det2 1 0 b 1 = 1 := by
  simp [det2]

/-- ZM-07: the product of the two shears (the leapfrog step's Jacobian
    [[1 + a*b, a], [b, 1]]) has determinant 1. -/
theorem zm07_shear_product (a b : Int) : det2 (1 + a * b) a b 1 = 1 := by
  unfold det2
  omega

-- ============================================================================
-- ZM-10: quorum intersection.
-- Original: "N >= 3f + 1 => Q1 intersect Q2 >= f + 1 for |Q| = 2f + 1".
-- The original is FALSE for N > 3f + 1 (counterexample below, f = 1, N = 7).
-- The CORRECTED claim (N = 3f + 1) is proven by counting.
-- ============================================================================

/-- ZM-10 counterexample: for f = 1, N = 7, the quorums {0,1,2} and
    {3,4,5} each have size 3 = 2f + 1 but intersect in 0 < f + 1 = 2.
    (N = 7 satisfies the original's N >= 3f + 1.) -/
theorem zm10_counterexample :
    ([0, 1, 2].filter (· ∈ ([3, 4, 5] : List Nat))).length = 0 := by
  decide

/-- ZM-10: the original claim (as stated, with only N >= 3f + 1) is FALSE:
    two quorums of size 2f + 1 can be disjoint. -/
theorem zm10_original_false :
    ¬ ∀ (f : Nat) (Q1 Q2 : List Nat),
      Q1.length = 2 * f + 1 → Q2.length = 2 * f + 1 →
        (Q1.filter (· ∈ Q2)).length ≥ f + 1 := by
  intro h
  have h1 := h 1 [0, 1, 2] [3, 4, 5] rfl rfl
  exact absurd h1 (by decide)

/-- Counting helper: for predicates p, q on a list, the count of
    (p ∧ q) plus the count of (p ∨ q) equals the count of p plus the
    count of q (inclusion-exclusion for counts). -/
theorem count_and_or (p q : Nat → Bool) : ∀ l : List Nat,
    ((l.filter (fun x => p x && q x)).length +
     (l.filter (fun x => p x || q x)).length)
    = (l.filter p).length + (l.filter q).length := by
  intro l
  induction l with
  | nil => rfl
  | cons a as ih =>
    cases hp : p a <;> cases hq : q a <;>
      simp [hp, hq] <;> omega

/-- The count of a predicate over `List.range N` (the N-element universe). -/
def qcount (N : Nat) (q : Nat → Bool) : Nat :=
  ((List.range N).filter q).length

/-- ZM-10 CORRECTED (N = 3f + 1): any two quorums of size >= 2f + 1
    intersect in at least f + 1 elements. Quorums are characteristic
    predicates over the N-element universe `List.range (3f + 1)`. -/
theorem zm10_corrected (f : Nat) (q1 q2 : Nat → Bool)
    (h1 : 2 * f + 1 ≤ qcount (3 * f + 1) q1)
    (h2 : 2 * f + 1 ≤ qcount (3 * f + 1) q2) :
    f + 1 ≤ qcount (3 * f + 1) (fun x => q1 x && q2 x) := by
  have hor : qcount (3 * f + 1) (fun x => q1 x || q2 x) ≤ 3 * f + 1 := by
    unfold qcount
    exact Nat.le_trans (List.length_filter_le _ _)
      (by simp [List.length_range])
  have handor := count_and_or q1 q2 (List.range (3 * f + 1))
  unfold qcount at h1 h2 hor ⊢
  omega

-- ============================================================================
-- ZM-11: SHA-256 uniformity (REJECT).
-- Original: "Pr[SHA256(gamma_k || nonce) < T] != T / 2^256",
-- assumption: "None (explicitly contradicted by pseudorandomness)".
-- The uniform-counting lemma below refutes the `≠`: the count of 256-bit
-- values below T is exactly T, so the fraction IS T / 2^256.
-- ============================================================================

/-- Uniform counting: the number of values in `range n` below T is min T n. -/
theorem count_lt_min (n T : Nat) :
    ((List.range n).filter (fun x => decide (x < T))).length = min T n := by
  induction n with
  | zero => simp
  | succ n ih =>
    rw [List.range_succ, List.filter_append, List.length_append, ih]
    by_cases hn : n < T
    · have h1 : (([n].filter (fun x => decide (x < T)))).length = 1 := by
        simp [hn]
      rw [h1]
      omega
    · have h1 : (([n].filter (fun x => decide (x < T)))).length = 0 := by
        simp [hn]
      rw [h1]
      omega

/-- ZM-11: the count of 256-bit values below T is exactly T (for T ≤ 2^256). -/
theorem zm11_count (T : Nat) (hT : T ≤ 2 ^ 256) :
    ((List.range (2 ^ 256)).filter (fun x => decide (x < T))).length = T := by
  rw [count_lt_min]
  omega

/-- ZM-11: the original `≠` claim is refuted -- the count EQUALS T. -/
theorem zm11_original_false (T : Nat) (hT : T ≤ 2 ^ 256) :
    ¬ ((List.range (2 ^ 256)).filter (fun x => decide (x < T))).length ≠ T := by
  intro h
  exact h (zm11_count T hT)

-- ============================================================================
-- ZM-12: quantum search (REJECT -- BBBV lower bound).
-- Original: "T_quantum(unstructured search of N) = O(log N)".
-- The full BBBV theorem is UNVERIFIED here (needs quantum query
-- complexity); the numeric separation at N = 2^20 is proven: the
-- quadratic lower bound (sqrt N = 1024) exceeds the logarithmic claim
-- (log2 N = 20), and 1024^2 = 2^20. (Core Lean's `Nat.sqrt` does not
-- reduce under `decide`, so the square root is carried as the number
-- 1024 with its defining property `1024 * 1024 = 2^20`.)
-- ============================================================================

/-- ZM-12: log2 (2^20) = 20. -/
theorem zm12_log2 : Nat.log2 (2 ^ 20) = 20 := by decide

/-- ZM-12: the quadratic scale 1024 satisfies 1024 * 1024 = 2^20. -/
theorem zm12_sqrt_sq : 1024 * 1024 = 2 ^ 20 := by decide

/-- ZM-12: the separation -- the logarithmic claim (20) is strictly below
    the quadratic lower bound (1024) at N = 2^20. -/
theorem zm12_separation : Nat.log2 (2 ^ 20) < 1024 := by
  rw [zm12_log2]
  decide

-- ============================================================================
-- ZM-13: tensor rank vs slice rank (REJECT).
-- Original: "rank(T) == max_slice_rank(T) for all 3-tensors T".
-- Counterexample (OWL): the 2x2 matrix multiplication tensor has slice
-- rank 4 but exact rank 7 (Strassen). The refutation below is conditional
-- on that instance, stated as explicit hypotheses (the instance itself is
-- a known mathematical fact, not proven in core Lean).
-- ============================================================================

/-- ZM-13: the Strassen instance (slice rank 4, exact rank 7) refutes the
    universal equality of rank and slice rank. -/
theorem zm13_refutation (Tensor : Type) (rank sliceRank : Tensor → Nat)
    (T : Tensor) (hSlice : sliceRank T = 4) (hRank : rank T = 7) :
    ¬ (∀ U : Tensor, rank U = sliceRank U) := by
  intro h
  have hT := h T
  omega

/-- ZM-13: the two numbers in the counterexample differ. -/
theorem zm13_four_ne_seven : (4 : Nat) ≠ 7 := by decide

-- ============================================================================
-- ZM-14: Hilbert-Polya (UNRESOLVED). Proposition stated; NO operator
-- constructed; NO theorem claimed. Do NOT manufacture an operator, do NOT
-- assert imported RH proves its existence.
-- Original: "Spec(H_zeta) = {gamma_k : zeta(1/2 + i*gamma_k) = 0},
-- H_zeta = H_zeta^*", assumption: existence of a Hilbert space and a
-- self-adjoint Hamiltonian H_zeta. Counterexample: no explicit
-- self-adjoint operator with exact zeta-zero spectrum has been proven.
-- ============================================================================

/-- ZM-14 proposition (UNRESOLVED): there exists a self-adjoint operator
    whose spectrum is exactly the zeta zeros. Stated, not proven. -/
def zm14_proposition (Operator : Type) (SelfAdjoint : Operator → Prop)
    (spectrum : Operator → List Int) (zetaZeros : List Int) : Prop :=
  ∃ H : Operator, SelfAdjoint H ∧ spectrum H = zetaZeros

-- ============================================================================
-- ZM-15: P != NP implies a one-way function (UNRESOLVED -- Pessiland).
-- Original: "(P != NP) => Exists One-Way Function f", assumption:
-- worst-case hardness of NP implies average-case hardness.
-- The claimed direction is UNRESOLVED. What IS proven here is only the
-- contrapositive relating the two directions (pure logic): the evidence
-- direction (OWF → P ≠ NP) and its contrapositive (P = NP → no OWF)
-- are equivalent statements.
-- ============================================================================

/-- ZM-15: the contrapositive -- (OWF → P ≠ NP) iff (P = NP → ¬OWF). -/
theorem zm15_contrapositive (P_eq_NP OWF : Prop) :
    (OWF → ¬ P_eq_NP) ↔ (P_eq_NP → ¬ OWF) :=
  ⟨fun h hP hOWF => h hOWF hP, fun h hOWF hP => h hP hOWF⟩

-- ============================================================================
-- ZM-16: percolation threshold (UNRESOLVED).
-- Original: "Exists p_c(G) separating consensus vs fragmentation under
-- adversarial drift". Counterexample: scale-free networks exhibit a
-- vanishing percolation threshold p_c -> 0. Proposition stated; no
-- theorem claimed.
-- ============================================================================

/-- ZM-16 proposition (UNRESOLVED): a percolation threshold separating
    consensus from fragmentation exists for the graph. Stated, not proven. -/
def zm16_proposition (Graph : Type) (HasThreshold : Graph → Prop) : Prop :=
  ∃ G : Graph, HasThreshold G

-- ============================================================================
-- Candidates whose claims need mathematics outside core Lean (recorded
-- UNVERIFIED, with the exact reason). No theorem about them is claimed.
--   ZM-03: mixing-time bound t_mix <= (1/(1-lambda_2)) * ln(1/(eps*pi_min))
--          -- needs Real, log, spectral gap of a reversible Markov chain.
--   ZM-04: Kleisli associativity (f >=> g) >=> h == f >=> (g >=> h)
--          -- needs measurable spaces and stochastic kernels.
--   ZM-05: von Neumann entropy S_vN(rho_A) <= ln(chi_bond)
--          -- needs Real, log, quantum information.
--   ZM-06: SLERP(u,v,lam) formula -- needs Real, sin, arccos.
--   ZM-08: Ramanujan bound |lambda_i(A)| <= 2*sqrt(d-1)
--          -- needs spectral graph theory.
--   ZM-09: max-flow min-cut -- needs graph theory / flow networks.
-- ============================================================================

/-- Supporting lemma ONLY (NOT the ZM-04 claim): plain function composition
    is associative. The Kleisli associativity for stochastic kernels is
    UNVERIFIED in core Lean. -/
theorem comp_assoc_supporting (f g h : Nat → Nat) (x : Nat) :
    ((f ∘ g) ∘ h) x = (f ∘ (g ∘ h)) x := rfl

end ZMCandidates

#print axioms ZMCandidates.zm02_reconstruction
#print axioms ZMCandidates.zm10_corrected
#print axioms ZMCandidates.zm11_count
#print axioms ZMCandidates.zm13_refutation
#print axioms ZMCandidates.zm15_contrapositive
#print axioms ZMCandidates.oracle_002_without_receipt
