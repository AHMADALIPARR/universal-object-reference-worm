-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

import Std

-- QLBCircuit.lean -- QLB Part 3 (Lean + Coq formalization of QROM circuit
-- semantics and lookup correctness). Lean 4.34.1, core + Std only, no
-- Mathlib (matching the existing Lean files in this directory).
--
-- WHICH CIRCUITS ARE FORMALIZED: the QLB Part 2 OpenQASM 3 circuits
-- (qlb/qrom.qasm, qlb/oracle.qasm, qlb/grover.qasm) DO NOT EXIST yet in
-- this repo (no qlb/ directory at the time of writing, 2026-11-28) --
-- Part 2 runs in parallel and had not delivered them. This file therefore
-- formalizes the QROM DESIGN GENERICALLY, exactly as specified in the
-- QLB brief: address register (n = ceil(log2 N) qubits for N lemmas),
-- data register holding a 6-bit invariant mask + compact lemma payload,
-- ancilla register; address preparation (uniform superposition over valid
-- addresses), invariant-mask matching (multi-controlled phase marking
-- when the stored mask contains the required bits), amplitude
-- amplification (Grover iterations derived from the match fraction),
-- ancillary-register uncomputation (ancilla returns to |0>). When the
-- Part 2 circuits land, their gate-level semantics should be checked
-- against the functions defined here (qromLookup, maskMatches,
-- groverIters, ancillaWrite/ancillaUncompute).
--
-- CRITICAL DISTINCTION (preserved here, per the brief): the Racket mask
-- comparison establishes COMPATIBILITY between registered invariant sets;
-- the LCF thm (lisp/uor_lcf_kernel.lisp) is the SEMANTIC PROOF that an
-- implementation actually preserves those invariants. A certified FCA bit
-- is earned ONLY by an LCF thm, never by a mask alone. Accordingly,
-- `MaskMatches` below is a predicate about REGISTERED MASKS ONLY: it
-- says the stored mask contains the required bits. It does NOT claim the
-- implementation preserves any invariant. Nothing in this file proves an
-- implementation preserves an invariant; that is the LCF thm's job.
--
-- PARAMETERIZATION: everything is parameterized by table size N and mask
-- width (6 bits, fixed by the QROM design). No specific lemma count is
-- hardcoded in the general lemmas. A concrete 8-entry instance
-- (`exampleTable`, §6) is proved for the lookup / matching / iteration
-- lemmas.
--
-- PROVED IN THIS FILE (theorems, kernel-checked, no sorry):
--   maskMatches_refl, maskMatches_empty, maskMatches_trans,
--   maskMatches_full, maskMatchesB_iff,
--   lookup_correct, validAddrs_mem, matchingAddrs_mem, matchCount_le,
--   pow_addrBits_ge,
--   groverIters_sq_le, groverIters_sq_gt, groverBound_8_1,
--   uncompute_involutive, qromStep_data, qromStep_ancilla,
--   example_lookup_3, example_matchingAddrs, example_match_unique,
--   example_matchCount, example_groverIters, example_bound.
--
-- SOURCE-LEVEL ONLY / CONJECTURE (NOT a theorem -- see §5):
--   `groverSuccessBound` -- the intended Grover success-probability
--   lower bound (1 - M/N, as the fraction (N-M)/N). The CLAIM that a
--   Grover-amplified measurement returns a matching lemma address with
--   probability >= this bound is a CONJECTURE in this file: proving it
--   needs real analysis of the Grover rotation (sin/cos over R), which
--   core Lean (no Mathlib, no Real) cannot express. What IS proved is
--   the discrete part: the iteration count is the integer square root of
--   N/M (groverIters_sq_le / groverIters_sq_gt), and the bound's
--   numerator/denominator evaluate as stated (groverBound_8_1).
--   Do NOT cite this file as proving the Grover success probability.
--
-- VERIFICATION (exact commands, run 2026-11-28):
--   ~/.elan/toolchains/leanprover--lean4---v4.34.1/bin/lean \
--     proofs/formal/lean/QLBCircuit.lean
--   exit 0, no errors, no sorry. `#print axioms` output for the key
--   theorems is at the end of the file (standard axioms only:
--   propext, Classical.choice, Quot.sound).

namespace QLBCircuit

-- ============================================================================
-- §1. Invariant masks (6 bits).
-- Bit 0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving,
-- 4 group-equivariant, 5 contraction-assoc. A mask is a Nat < 64;
-- bit i is set iff `Nat.testBit mask i = true`.
-- ============================================================================

/-- Mask width: the QROM data register holds a 6-bit invariant mask. -/
def maskWidth : Nat := 6

/-- Bit 0: linearity. -/
def bitLinearity : Nat := 0
/-- Bit 1: symmetry. -/
def bitSymmetry : Nat := 1
/-- Bit 2: rank-preserving. -/
def bitRankPreserving : Nat := 2
/-- Bit 3: norm-preserving. -/
def bitNormPreserving : Nat := 3
/-- Bit 4: group-equivariant. -/
def bitGroupEquivariant : Nat := 4
/-- Bit 5: contraction-assoc. -/
def bitContractionAssoc : Nat := 5

/-- The full 6-bit mask (all six invariant bits set). -/
def fullMask : Nat := 2 ^ maskWidth - 1

/-- The full mask is 63. -/
theorem fullMask_eq : fullMask = 63 := rfl

/-- A mask is well-formed when it fits in the 6-bit data register. -/
def WellFormedMask (m : Nat) : Prop := m < 2 ^ maskWidth

/-- The mask-matching predicate (REGISTERED MASKS ONLY -- see the header):
    the stored mask contains every required bit, i.e. the required bits
    are a subset of the stored bits. This is COMPATIBILITY between
    registered invariant sets, NOT a proof that an implementation
    preserves any invariant (that is the LCF thm's job). -/
def MaskMatches (req stored : Nat) : Prop := req &&& stored = req

/-- Boolean decider for mask matching (what the oracle circuit computes). -/
def maskMatchesB (req stored : Nat) : Bool := (req &&& stored) == req

/-- The decider agrees with the predicate. -/
theorem maskMatchesB_iff (req stored : Nat) :
    maskMatchesB req stored = true ↔ MaskMatches req stored := by
  simp only [maskMatchesB, MaskMatches, beq_iff_eq]

/-- Matching is reflexive: a mask contains its own bits. -/
theorem maskMatches_refl (m : Nat) : MaskMatches m m :=
  Nat.and_self m

/-- The empty requirement matches any stored mask. -/
theorem maskMatches_empty (stored : Nat) : MaskMatches 0 stored :=
  Nat.zero_and stored

/-- Matching is transitive (subset order on the required bits). -/
theorem maskMatches_trans {a b c : Nat}
    (h1 : MaskMatches a b) (h2 : MaskMatches b c) : MaskMatches a c := by
  show a &&& c = a
  have e1 : a &&& c = (a &&& b) &&& c := by rw [h1]
  rw [e1, Nat.and_assoc, h2, h1]

/-- Any well-formed mask matches the full mask. -/
theorem maskMatches_full (s : Nat) (h : WellFormedMask s) :
    MaskMatches s fullMask := by
  show s &&& (2 ^ maskWidth - 1) = s
  exact Nat.and_two_pow_sub_one_of_lt_two_pow h

/-- Matching is monotone in the stored mask's superset: if the required
    bits are in `s`, they are in `s` with extra bits OR-ed in. -/
theorem maskMatches_or_right {req s extra : Nat}
    (h : MaskMatches req s) : MaskMatches req (s ||| extra) := by
  show req &&& (s ||| extra) = req
  rw [Nat.and_or_distrib_left, h]
  apply Nat.eq_of_testBit_eq
  intro i
  simp only [Nat.testBit_or, Nat.testBit_and]
  cases hbit : req.testBit i <;> simp

-- ============================================================================
-- §2. The QROM table and lookup.
-- A table is a function from addresses to (mask, payload) entries. The
-- lookup function is the classical shadow of the QROM: address -> the
-- stored entry at that address.
-- ============================================================================

/-- A lemma entry: the stored 6-bit invariant mask plus a compact lemma
    payload (an index into the lemma store). -/
structure LemmaEntry where
  mask : Nat
  payload : Nat
  deriving DecidableEq, Repr

/-- A QROM table of N lemmas, as a function address -> entry. The table
    is parameterized by N only through its valid-address range (see
    `validAddrs`); the function itself is total, with out-of-range
    addresses returning whatever the table defines there (the circuit
    only ever prepares superpositions over valid addresses). -/
def QROMTable := Nat → LemmaEntry

/-- The QROM lookup function (address -> stored mask/payload). -/
def qromLookup (table : QROMTable) (a : Nat) : LemmaEntry := table a

/-- (QLB-QROM-LOOKUP) Lookup correctness: looking up an address returns
    the stored entry for that address. -/
theorem lookup_correct (table : QROMTable) (a : Nat) :
    qromLookup table a = table a := rfl

/-- The mask stored at an address. -/
def storedMask (table : QROMTable) (a : Nat) : Nat := (table a).mask

/-- Lookup returns the stored mask at the address. -/
theorem lookup_mask (table : QROMTable) (a : Nat) :
    (qromLookup table a).mask = storedMask table a := rfl

-- ============================================================================
-- §3. Address preparation and the matching set.
-- Address preparation produces the uniform superposition over the valid
-- addresses `0 .. N-1`. The oracle marks exactly the addresses whose
-- stored mask matches the requirement; `matchingAddrs` is that set.
-- ============================================================================

/-- The valid addresses for a table of N lemmas: 0 .. N-1. -/
def validAddrs (N : Nat) : List Nat := List.range N

/-- Valid addresses are exactly the naturals below N. -/
theorem validAddrs_mem (N a : Nat) :
    a ∈ validAddrs N ↔ a < N := by
  simp only [validAddrs, List.mem_range]

/-- There are exactly N valid addresses. -/
theorem validAddrs_length (N : Nat) : (validAddrs N).length = N := by
  simp [validAddrs]

/-- The number of address-register qubits: n = ceil(log2 N), i.e. the
    least n with N ≤ 2^n. For N ≥ 1 this is `Nat.log2 (N-1) + 1`. -/
def addrBits (N : Nat) : Nat := Nat.log2 (N - 1) + 1

/-- The address register is wide enough: N ≤ 2^(addrBits N). -/
theorem pow_addrBits_ge (N : Nat) (hN : 1 ≤ N) : N ≤ 2 ^ addrBits N := by
  by_cases h1 : N = 1
  · subst h1
    decide
  · have hne : (N - 1) ≠ 0 := by omega
    have hlt : N - 1 < 2 ^ (Nat.log2 (N - 1) + 1) :=
      (Nat.log2_lt hne).mp (Nat.lt_succ_self _)
    show N ≤ 2 ^ (Nat.log2 (N - 1) + 1)
    omega

/-- The matching addresses: valid addresses whose stored mask contains
    the required bits (the set the oracle phase-marks). -/
def matchingAddrs (table : QROMTable) (req : Nat) (N : Nat) : List Nat :=
  (validAddrs N).filter (fun a => maskMatchesB req (storedMask table a))

/-- Membership in the matching set, unfolded. -/
theorem matchingAddrs_mem (table : QROMTable) (req : Nat) (N a : Nat) :
    a ∈ matchingAddrs table req N ↔
      a < N ∧ MaskMatches req (storedMask table a) := by
  simp only [matchingAddrs, List.mem_filter, validAddrs_mem,
    maskMatchesB_iff]

/-- The number of matching addresses. -/
def matchCount (table : QROMTable) (req : Nat) (N : Nat) : Nat :=
  (matchingAddrs table req N).length

/-- There are never more matching addresses than valid addresses. -/
theorem matchCount_le (table : QROMTable) (req : Nat) (N : Nat) :
    matchCount table req N ≤ N := by
  simp only [matchCount]
  calc (matchingAddrs table req N).length
      ≤ (validAddrs N).length := List.length_filter_le _ _
    _ = N := validAddrs_length N

/-- A matching address exists whenever the match count is positive. -/
theorem exists_match_of_pos (table : QROMTable) (req : Nat) (N : Nat)
    (h : 0 < matchCount table req N) :
    ∃ a, a ∈ matchingAddrs table req N := by
  have hne : matchingAddrs table req N ≠ [] := by
    intro hnil
    unfold matchCount at h
    rw [hnil] at h
    exact Nat.lt_irrefl 0 h
  obtain ⟨a, rest, hcons⟩ := List.exists_cons_of_ne_nil hne
  exact ⟨a, by rw [hcons]; exact List.mem_cons_self⟩

-- ============================================================================
-- §4. Grover iteration count (the proved discrete part).
-- With M matching addresses out of N, the standard Grover iteration
-- count is ⌊π/4 · √(N/M)⌋. The π/4 factor and the success probability
-- are real analysis (see §5, conjecture). What core Lean CAN prove is
-- the integer square-root character of the count: groverIters is the
-- largest k with k² ≤ N/M.
-- ============================================================================

/-- The Grover iteration count (integer part): ⌊√(N/M)⌋. The π/4 factor
    is a real constant outside core Lean; see `groverSuccessBound`. -/
def groverIters (N M : Nat) : Nat := Nat.sqrt (N / M)

/-- The iteration count squared does not exceed N/M. -/
theorem groverIters_sq_le (N M : Nat) :
    groverIters N M * groverIters N M ≤ N / M :=
  Nat.sqrt_le (N / M)

/-- The next square strictly exceeds N/M (so the count is maximal). -/
theorem groverIters_sq_gt (N M : Nat) :
    N / M < (groverIters N M + 1) * (groverIters N M + 1) :=
  Nat.lt_succ_sqrt (N / M)

-- ============================================================================
-- §5. The Grover success-probability bound -- CONJECTURE, SOURCE-LEVEL ONLY.
-- The intended bound: after the optimal number of Grover iterations, a
-- measurement returns a matching lemma address with probability at
-- least 1 - M/N. Core Lean has no Real and no trigonometry, so the
-- probability claim CANNOT be stated as a proved theorem here. It is
-- recorded as a definition of the bound's numerator/denominator (the
-- fraction (N-M)/N) plus this explicit conjecture label. DO NOT cite
-- this file as proving the Grover success probability.
-- ============================================================================

/-- Numerator of the conjectured Grover success-probability lower bound
    (the bound is the fraction (N-M)/N). -/
def groverBoundNum (N M : Nat) : Nat := N - M

/-- Denominator of the conjectured Grover success-probability lower bound. -/
def groverBoundDen (N _M : Nat) : Nat := N

/-- CONJECTURE (QLB-GROVER-BOUND, UNPROVED -- source-level only):
    Let M = matchCount table req N with 0 < M ≤ N. After
    `groverIters N M` Grover iterations, measuring the address register
    returns a matching lemma address with probability ≥ (N-M)/N.
    Requires real analysis of the Grover rotation; not provable in core
    Lean (no Real, no sin/cos). The discrete facts that ARE proved are
    groverIters_sq_le / groverIters_sq_gt above. -/
def groverSuccessBoundConjecture : String :=
  "CONJECTURE (unproved): P(measure matching address) >= (N-M)/N after \
   groverIters N M Grover iterations. See groverBoundNum/groverBoundDen."

/-- The bound's value for the 8-entry, 1-match instance: 7/8. This is a
    computation about the DEFINITION, not a proof of the probability
    claim (see the conjecture above). -/
theorem groverBound_8_1 :
    groverBoundNum 8 1 = 7 ∧ groverBoundDen 8 1 = 8 :=
  ⟨rfl, rfl⟩

-- ============================================================================
-- §6. Ancilla uncomputation.
-- The oracle writes the match bit into the ancilla register (XOR with
-- the stored mask's match information) and the uncomputation step XORs
-- it again, returning the ancilla to its initial value (|0> when it
-- starts at 0). Modelled on Nat XOR, which is involutive.
-- ============================================================================

/-- Write into the ancilla register (XOR the mask-derived value in). -/
def ancillaWrite (anc mask : Nat) : Nat := anc ^^^ mask

/-- Uncompute the ancilla register (XOR the same value out). -/
def ancillaUncompute (anc mask : Nat) : Nat := anc ^^^ mask

/-- (QLB-QROM-UNCOMPUTE, Lean half) Uncomputation is involutive: writing
    then uncomputing returns the ancilla to its initial value. -/
theorem uncompute_involutive (anc mask : Nat) :
    ancillaUncompute (ancillaWrite anc mask) mask = anc := by
  simp [ancillaWrite, ancillaUncompute, Nat.xor_assoc]

/-- An ancilla starting at |0> returns to |0> after write + uncompute. -/
theorem uncompute_zero (mask : Nat) :
    ancillaUncompute (ancillaWrite 0 mask) mask = 0 :=
  uncompute_involutive 0 mask

/-- One full QROM step: look the entry up and write-then-uncompute the
    ancilla. The data returned is the stored entry; the ancilla is
    unchanged by the round trip. -/
def qromStep (table : QROMTable) (a anc : Nat) : LemmaEntry × Nat :=
  (table a, ancillaUncompute (ancillaWrite anc (table a).mask)
    (table a).mask)

/-- The step returns the stored entry. -/
theorem qromStep_data (table : QROMTable) (a anc : Nat) :
    (qromStep table a anc).1 = qromLookup table a := rfl

/-- The step leaves the ancilla register unchanged. -/
theorem qromStep_ancilla (table : QROMTable) (a anc : Nat) :
    (qromStep table a anc).2 = anc :=
  uncompute_involutive anc (table a).mask

-- ============================================================================
-- §7. Concrete instance: an 8-entry table (N = 8, n = 3 address qubits).
-- Masks are chosen so that exactly one entry (address 3) contains bit 5
-- (contraction-assoc); the requirement req = 32 (bit 5 only) therefore
-- has match count M = 1, groverIters 8 1 = 2, bound 7/8.
--   addr : mask (binary) : payload
--   0 : 0b001111 (15) : 100
--   1 : 0b010011 (19) : 101
--   2 : 0b000111 ( 7) : 102
--   3 : 0b101111 (47) : 103   <- the unique match for req = 32
--   4 : 0b011011 (27) : 104
--   5 : 0b000101 ( 5) : 105
--   6 : 0b010101 (21) : 106
--   7 : 0b001001 ( 9) : 107
-- ============================================================================

/-- The 8-entry example QROM table. -/
def exampleTable : QROMTable
  | 0 => ⟨0b001111, 100⟩
  | 1 => ⟨0b010011, 101⟩
  | 2 => ⟨0b000111, 102⟩
  | 3 => ⟨0b101111, 103⟩
  | 4 => ⟨0b011011, 104⟩
  | 5 => ⟨0b000101, 105⟩
  | 6 => ⟨0b010101, 106⟩
  | 7 => ⟨0b001001, 107⟩
  | _ => ⟨0, 0⟩

/-- The example requirement: bit 5 (contraction-assoc) only. -/
def exampleReq : Nat := 2 ^ bitContractionAssoc

/-- The example requirement is 32. -/
theorem exampleReq_eq : exampleReq = 32 := rfl

/-- Lookup at address 3 returns the stored mask 47 and payload 103. -/
theorem example_lookup_3 :
    qromLookup exampleTable 3 = ⟨0b101111, 103⟩ := rfl

/-- The matching set for the example is exactly [3]. -/
theorem example_matchingAddrs :
    matchingAddrs exampleTable exampleReq 8 = [3] := by decide

/-- The unique matching address is 3. -/
theorem example_match_unique (a : Nat)
    (h : a ∈ matchingAddrs exampleTable exampleReq 8) : a = 3 := by
  rw [example_matchingAddrs] at h
  exact List.eq_of_mem_singleton h

/-- The example match count is M = 1. -/
theorem example_matchCount :
    matchCount exampleTable exampleReq 8 = 1 := by decide

/-- The example Grover iteration count is ⌊√(8/1)⌋ = 2. (Proved from
    the sqrt bounds, since `Nat.sqrt` does not reduce by `decide`.) -/
theorem example_groverIters : groverIters 8 1 = 2 := by
  show Nat.sqrt (8 / 1) = 2
  have hle := Nat.sqrt_le (8 / 1)
  have hgt : 8 / 1 < (Nat.sqrt (8 / 1) + 1) * (Nat.sqrt (8 / 1) + 1) :=
    Nat.lt_succ_sqrt (8 / 1)
  by_cases h3 : 3 ≤ Nat.sqrt (8 / 1)
  · have h9 : 3 * 3 ≤ Nat.sqrt (8 / 1) * Nat.sqrt (8 / 1) :=
      Nat.mul_le_mul h3 h3
    omega
  · by_cases h2 : 2 ≤ Nat.sqrt (8 / 1)
    · omega
    · have h4 : (Nat.sqrt (8 / 1) + 1) * (Nat.sqrt (8 / 1) + 1) ≤ 2 * 2 :=
        Nat.mul_le_mul (by omega) (by omega)
      omega

/-- The example address register needs 3 qubits (8 ≤ 2^3). -/
theorem example_addrBits : addrBits 8 = 3 := rfl

/-- The example bound is 7/8 (numerator/denominator of the definition). -/
theorem example_bound :
    groverBoundNum 8 (matchCount exampleTable exampleReq 8) = 7 ∧
      groverBoundDen 8 (matchCount exampleTable exampleReq 8) = 8 := by
  rw [example_matchCount]
  exact groverBound_8_1

end QLBCircuit

-- Axiom audit for the key theorems (standard axioms only).
#print axioms QLBCircuit.maskMatches_trans
#print axioms QLBCircuit.lookup_correct
#print axioms QLBCircuit.matchingAddrs_mem
#print axioms QLBCircuit.pow_addrBits_ge
#print axioms QLBCircuit.groverIters_sq_le
#print axioms QLBCircuit.uncompute_involutive
#print axioms QLBCircuit.qromStep_ancilla
#print axioms QLBCircuit.example_match_unique
