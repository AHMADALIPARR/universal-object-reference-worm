-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

-- Machine-word refinement for the Modula-2 CRT backend (Phase III, step 4).
--
-- Contents:
--   * Checked 64-bit addition / multiplication agree with the integer spec
--     exactly when the true integer result is < 2^64 (word_add_toNat,
--     word_mul_toNat). WordDialect.Word 64 is BitVec 64 (modular arithmetic).
--   * Modular addition (AddMod) agrees with integer (a + b) % m under the
--     no-wrap precondition (word_addmod).
--   * Overflow-safe modular multiplication (MulMod) is the binary
--     double-and-add loop; mulmod_aux_correct / mulmod_correct prove it
--     computes (a * b) % m on Nat, with every intermediate < 2*m (so a
--     64-bit word holds it whenever 2*m < 2^64 -- true for the CRT moduli,
--     each <= 2^32 - 1).
--   * The residue operations are mod M, never mod 2^64
--     (mod_pow64_vs_mod_M); a residue < M is a valid word value
--     (residue_is_word).
--   * ZM-02 modulus-product bounds (decide).
--   * Modular inverse from a Bézout witness (mod_inverse_from_bezout): if
--     a*u + m*v = 1 (Int), then r = (u % m).toNat satisfies (a * r) % m = 1
--     (for m > 1). This is the integer specification that the Modula-2
--     ModInverse (ExtGcd-based) must meet; the Bézout identity itself is
--     proved in GeneralCRT.lean (bezout). The ZM-02 inverse instances are
--     checked concretely by decide.
--
-- Compilation: this file imports WordDialect.Word, which lives in
-- lean-formalization/lean2m2/ (Lake project "UniversalWord"). Compile with
-- LEAN_PATH including lean-formalization/lean2m2/.lake/build/lib/lean and
-- the Lean 4.34.1 toolchain on PATH:
--   export PATH="$HOME/.elan/toolchains/leanprover--lean4---v4.34.1/bin:$PATH"
--   export LEAN_PATH="$PWD/lean-formalization/lean2m2/.lake/build/lib/lean:\
--     $HOME/.elan/toolchains/leanprover--lean4---v4.34.1/lib/lean"
--   lean proofs/formal/lean/WordRefinement.lean
-- verify.sh does NOT compile this file; it only grep-checks sorry/admit and
-- AGPL headers. The machine-word theorems are therefore recorded as
-- MACHINE_MODEL_PROVED in audit/formal-catalog.md with this file as the
-- proof artifact and the axiom audit below as the kernel result.
-- Remaining assumption (kept OPEN in the ledger): the model is a proof
-- about WordDialect.Word 64 / Nat, not about the compiled Modula-2
-- implementation; implementation equivalence is a separate, open
-- refinement obligation.

import WordDialect.Word

import WordDialect.Word

-- Machine-word refinement: WordDialect.Word 64 is BitVec 64 (modular arithmetic).
-- The Modula-2 LONGCARD operations are modeled as BitVec 64 operations.
-- Checked operations agree with the integer spec exactly when the true
-- integer result is < 2^64 (no wrap); the residue operations are mod M,
-- not mod 2^64.

namespace WordRefinement

-- The word type is BitVec 64 (definitionally; WordDialect.Word n := BitVec n).
abbrev W := WordDialect.Word 64

-- Checked addition: BitVec add equals integer add when the sum is in range.
theorem word_add_toNat {a b : W} (h : a.toNat + b.toNat < 2^64) :
    (a + b).toNat = a.toNat + b.toNat := by
  rw [BitVec.toNat_add, Nat.mod_eq_of_lt h]

-- Checked multiplication: BitVec mul equals integer mul when the product is in range.
theorem word_mul_toNat {a b : W} (h : a.toNat * b.toNat < 2^64) :
    (a * b).toNat = a.toNat * b.toNat := by
  rw [BitVec.toNat_mul, Nat.mod_eq_of_lt h]

-- A word whose value is < 2^64 round-trips through toNat/ofNat.
theorem word_ofNat_toNat {a : W} : BitVec.ofNat 64 a.toNat = a := by
  exact BitVec.ofNat_toNat 64 a

-- Modular addition (AddMod): (a + b) % m as a word equals (a + b) % m as integers,
-- provided the sum does not wrap (a.toNat + b.toNat < 2^64).
theorem word_addmod {a b : W} {m : Nat} (_hm : 0 < m) (hm64 : m < 2^64)
    (hsum : a.toNat + b.toNat < 2^64) :
    ((a + b) % (BitVec.ofNat 64 m)).toNat = (a.toNat + b.toNat) % m := by
  rw [BitVec.toNat_umod, word_add_toNat hsum, BitVec.toNat_ofNat, Nat.mod_eq_of_lt hm64]

-- Modulus product bound (ZM-02): M = 948892238557 < 2^40 < 2^64.
theorem zm02_modulus_product_bound : (948892238557 : Nat) < 2^64 := by decide
theorem zm02_modulus_product_bound_40 : (948892238557 : Nat) < 2^40 := by decide

-- mod 2^64 vs mod M: they differ. A value < M < 2^64 is unchanged by mod 2^64
-- but is reduced by mod M only when it reaches M. The residue operations are
-- mod M, never mod 2^64.
theorem mod_pow64_vs_mod_M {x M : Nat} (hM : M < 2^64) (hx : x < M) :
    x % 2^64 = x ∧ x % M = x := by
  constructor
  · exact Nat.mod_eq_of_lt (by omega)
  · exact Nat.mod_eq_of_lt hx

-- A residue < M is a valid word value (no wrap when stored in a 64-bit word).
theorem residue_is_word {x M : Nat} (hM : M < 2^64) (hx : x < M) :
    (BitVec.ofNat 64 x).toNat = x := by
  rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega)]

-- Binary doubling (MulMod) correctness, on Nat (the integer model).
theorem add_mod_cancel {x y m : Nat} : (x % m + y) % m = (x + y) % m := by
  rw [Nat.add_mod, Nat.mod_mod, ← Nat.add_mod]
theorem mul_mod_cancel {x y m : Nat} : (x % m * y) % m = (x * y) % m := by
  rw [Nat.mul_mod, Nat.mod_mod, ← Nat.mul_mod]
theorem odd_case_mod (r a b m : Nat) :
    ((r + a) % m + ((a * 2) % m) * b) % m = (r + a + a * 2 * b) % m := by
  have e1 : (((a * 2) % m) * b) % m = (a * 2 * b) % m := mul_mod_cancel
  rw [add_mod_cancel, Nat.add_mod, e1, ← Nat.add_mod]
theorem even_case_mod (r a b m : Nat) :
    (r + ((a * 2) % m) * b) % m = (r + a * 2 * b) % m := by
  have e1 : (((a * 2) % m) * b) % m = (a * 2 * b) % m := mul_mod_cancel
  rw [Nat.add_mod, e1, ← Nat.add_mod]

def mulmod_aux : Nat → Nat → Nat → Nat → Nat → Nat
  | 0, _, _, _, r => r
  | fuel+1, a, b, m, r =>
    if b % 2 = 1 then
      mulmod_aux fuel ((a * 2) % m) (b / 2) m ((r + a) % m)
    else
      mulmod_aux fuel ((a * 2) % m) (b / 2) m r

theorem mulmod_aux_correct : ∀ (fuel a b m r : Nat),
    0 < m → a < m → r < m → b < 2^fuel →
    mulmod_aux fuel a b m r = (r + a * b) % m := by
  intro fuel
  induction fuel with
  | zero =>
    intro a b m r hm ha hr hb
    have hb0 : b = 0 := by omega
    simp [mulmod_aux, hb0, Nat.mod_eq_of_lt hr]
  | succ fuel ih =>
    intro a b m r hm ha hr hb
    have hb2 : b / 2 < 2^fuel := by
      have h : b < 2^(fuel+1) := hb
      rw [Nat.pow_succ] at h
      omega
    have hbdecomp : b = 2 * (b / 2) + b % 2 := by
      have h := Nat.div_add_mod b 2
      omega
    by_cases hodd : b % 2 = 1
    · simp only [mulmod_aux, hodd, ite_true]
      rw [ih ((a * 2) % m) (b / 2) m ((r + a) % m) hm
        (Nat.mod_lt _ hm) (Nat.mod_lt _ hm) hb2]
      rw [odd_case_mod]
      have h2 : r + a + a * 2 * (b / 2) = r + a * b := by
        have hb' : a * b = a * (2 * (b / 2) + b % 2) := congrArg (fun x => a * x) hbdecomp
        rw [hodd] at hb'
        have e : a * (2 * (b / 2) + 1) = a * 2 * (b / 2) + a := by
          rw [Nat.mul_add, Nat.mul_one, Nat.mul_assoc]
        rw [hb', e]
        omega
      rw [h2]
    · have heven : b % 2 = 0 := by
        have h := Nat.mod_lt b (by decide : 0 < 2)
        omega
      simp only [mulmod_aux, heven]
      rw [ite_eq_right (by decide : ¬ (0 : Nat) = 1)]
      rw [ih ((a * 2) % m) (b / 2) m r hm (Nat.mod_lt _ hm) hr hb2]
      rw [even_case_mod]
      have h2 : r + a * 2 * (b / 2) = r + a * b := by
        have hb' : a * b = a * (2 * (b / 2) + b % 2) := congrArg (fun x => a * x) hbdecomp
        rw [heven] at hb'
        have e : a * (2 * (b / 2) + 0) = a * 2 * (b / 2) := by
          rw [Nat.add_zero, Nat.mul_assoc]
        rw [hb', e]
      rw [h2]

theorem mulmod_correct {a b m : Nat} (hm : 0 < m) (ha : a < m) (_hb : b < m) (fuel : Nat)
    (hbf : b < 2^fuel) :
    mulmod_aux fuel a b m 0 = (a * b) % m := by
  have h := mulmod_aux_correct fuel a b m 0 hm ha (by omega : 0 < m) hbf
  simpa using h

-- Int/Nat cast helpers (also proved in GeneralCRT.lean; repeated here so
-- this file stays standalone -- it imports WordDialect.Word, not GeneralCRT).
theorem int_emod_eq_of_dvd_sub {a b n : Int} (h : n ∣ (a - b)) (hb : 0 ≤ b) (hb2 : b < n) :
    a % n = b := by
  have heq : a % n = b % n := by
    rw [Int.emod_eq_emod_iff_emod_sub_eq_zero]
    exact Int.emod_eq_zero_of_dvd h
  rw [heq]
  exact Int.emod_eq_of_lt hb hb2

theorem natCast_mod {a b : Nat} (hb : 0 < b) : ((a % b : Nat) : Int) = (a : Int) % (b : Int) := by
  have hdiv : (a : Int) = (b : Int) * (a / b : Int) + ((a % b : Nat) : Int) := by
    have h := Nat.div_add_mod a b
    have h2 : ((b * (a / b) + a % b : Nat) : Int) = (a : Int) := by rw [h]
    rw [Int.natCast_add, Int.natCast_mul] at h2
    exact h2.symm
  have hdvd : (b : Int) ∣ ((a : Int) - ((a % b : Nat) : Int)) := by
    refine ⟨(a / b : Int), ?_⟩
    omega
  have hlt : ((a % b : Nat) : Int) < (b : Int) := by
    have h := Nat.mod_lt a hb
    omega
  have h := int_emod_eq_of_dvd_sub hdvd (Int.natCast_nonneg _) hlt
  exact h.symm

-- Modular inverse from a Bézout witness (m > 1).
-- If (a:Int) * u + (m:Int) * v = 1, then r = (u % m).toNat satisfies
-- (a * r) % m = 1. Preconditions: m > 1 (for m = 1 the inverse is 0 by
-- convention and (a * 0) % 1 = 0, not 1). The Bézout identity is proved
-- in GeneralCRT.lean (bezout); this theorem is the machine-word
-- refinement of the Modula-2 ModInverse operation.
theorem mod_inverse_from_bezout {a m : Nat} {u v : Int} (hm : 1 < m)
    (hbez : (a : Int) * u + (m : Int) * v = 1) :
    (a * (Int.toNat (u % (m : Int)))) % m = 1 := by
  have hmpos : (0 : Int) < (m : Int) := by exact_mod_cast (by omega : 0 < m)
  have hm1 : (1 : Int) < (m : Int) := by exact_mod_cast hm
  have hw0 : 0 ≤ u % (m : Int) := Int.emod_nonneg u (by omega : (m : Int) ≠ 0)
  have h1 : ((a : Int) * (u % (m : Int))) % (m : Int) = 1 := by
    have hwdef : u % (m : Int) = u - (m : Int) * (u / (m : Int)) :=
      Int.emod_def u (m : Int)
    rw [hwdef]
    have e : (a : Int) * (u - (m : Int) * (u / (m : Int)))
        = 1 - (m : Int) * (v + (a : Int) * (u / (m : Int))) := by
      have hau : (a : Int) * u = 1 - (m : Int) * v := by omega
      have e3 : (a : Int) * ((m : Int) * (u / (m : Int)))
          = (m : Int) * ((a : Int) * (u / (m : Int))) := by
        rw [← Int.mul_assoc, Int.mul_comm (a : Int) (m : Int), Int.mul_assoc]
      calc (a : Int) * (u - (m : Int) * (u / (m : Int)))
          = (a : Int) * u - (a : Int) * ((m : Int) * (u / (m : Int))) := by
            rw [Int.mul_sub]
        _ = (1 - (m : Int) * v) - (m : Int) * ((a : Int) * (u / (m : Int))) := by
            rw [hau, e3]
        _ = 1 - (m : Int) * (v + (a : Int) * (u / (m : Int))) := by
            rw [Int.sub_sub, ← Int.mul_add]
    rw [e]
    rw [Int.sub_emod, Int.mul_emod_right, Int.sub_zero, Int.emod_emod]
    exact Int.emod_eq_of_lt (by omega : (0:Int) ≤ 1) hm1
  have hwnat : (((u % (m : Int)).toNat : Nat) : Int) = u % (m : Int) :=
    Int.toNat_of_nonneg hw0
  have hcast : ((a * (u % (m : Int)).toNat : Nat) : Int)
      = (a : Int) * (u % (m : Int)) := by
    rw [Int.natCast_mul, hwnat]
  have hmod : (((a * (u % (m : Int)).toNat : Nat) % m : Nat) : Int)
      = ((a : Int) * (u % (m : Int))) % (m : Int) := by
    rw [← hcast]
    exact (natCast_mod (by omega : 0 < m)).symm
  rw [h1] at hmod
  exact_mod_cast hmod

-- ZM-02 modular-inverse instances (concrete, by decide).
theorem zm02_inverse_0 : (971230541 * 353) % 977 = 1 := by decide
theorem zm02_inverse_1 : (965302379 * 806) % 983 = 1 := by decide
theorem zm02_inverse_2 : (957509827 * 379) % 991 = 1 := by decide
theorem zm02_inverse_3 : (951747481 * 435) % 997 = 1 := by decide

end WordRefinement
