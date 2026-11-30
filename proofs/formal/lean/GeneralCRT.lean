-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

import Std

-- Concrete ZM-02 facts (pairwise coprimality, residue matrix, large-number
-- modular arithmetic) are proved by kernel `decide`; the gcd/list reductions
-- are heartbeat-heavy, so raise the limit for this file.
set_option maxHeartbeats 800000

-- GeneralCRT.lean -- general Chinese Remainder Theorem and idempotent algebra.
--
-- Phase III (general CRT theorems, machine arithmetic refinement).
-- Lean 4 core + Std only, no Mathlib. No `sorry`, no `admit`, no `sorryAx`.
-- Every theorem is proved from the standard Lean axioms only
-- (propext, Quot.sound, Classical.choice); see the `#print axioms` lines
-- at the end of this file.
--
-- Contents:
--   bezout                -- Bezout's identity for Nat (Int coefficients).
--   int_emod_eq_of_dvd_sub-- a % n = b when n | (a - b) and b is canonical.
--   natCast_mod           -- the Nat cast of a Nat mod equals the Int emod.
--   crt_witness_sub       -- the CRT witness identity (first modulus).
--   crt_two               -- two-modulus CRT: existence + canonical bounds.
--   int_coprime_mul_dvd   -- coprime Int divisibility lifts to the product.
--   crt_two_unique        -- two-modulus CRT: uniqueness of the canonical x.
--   list_prod_pos, coprime_prod_right, list_dvd_prod, prod_dvd_of_all_dvd
--                         -- list helpers (not in core+Std).
--   crt_list              -- n-ary CRT over lists: existence + bounds.
--   int_prod_dvd_of_all_dvd, crt_list_unique
--                         -- n-ary CRT: uniqueness.
--   zm02_crt_general      -- ZM-02: the general CRT gives a reconstruction.
--   zm02_crt_value        -- ZM-02: the canonical reconstruction is 1111111110.
--
-- The ZM-02 theorems instantiate the general CRT with the moduli
-- [977, 983, 991, 997] (product 948892238557) and residues
-- [274, 652, 919, 472], recovering the Modula-2 backend's result
-- (1111111110) from the general theorem, not from the fixture.


theorem bezout : ∀ a b : Nat, ∃ x y : Int, (a : Int) * x + (b : Int) * y = (Nat.gcd a b : Int) := by
  intro a
  induction a using Nat.strongRecOn with
  | _ a ih =>
    intro b
    by_cases ha : a = 0
    · subst ha
      refine ⟨0, 1, ?_⟩
      simp [Nat.gcd_zero_left]
    · have hlt : b % a < a := Nat.mod_lt b (Nat.pos_of_ne_zero ha)
      obtain ⟨u, v, huv⟩ := ih (b % a) hlt a
      have hgcd : Nat.gcd a b = Nat.gcd (b % a) a := Nat.gcd_rec a b
      generalize hq : (b / a : Int) = q
      have hdiv : (b : Int) = (a : Int) * q + (b % a : Int) := by
        have h := Nat.div_add_mod b a
        have h2 : ((a * (b / a) + b % a : Nat) : Int) = (b : Int) := by rw [h]
        rw [Int.natCast_add, Int.natCast_mul] at h2
        rw [← hq]
        exact h2.symm
      refine ⟨v - q * u, u, ?_⟩
      rw [hgcd, hdiv]
      have hring : (a : Int) * (v - q * u) + ((a : Int) * q + (b % a : Int)) * u
          = (b % a : Int) * u + (a : Int) * v := by
        rw [Int.mul_sub, Int.add_mul, Int.mul_assoc, ← Int.add_assoc, Int.sub_add_cancel, Int.add_comm]
      rw [hring]
      exact huv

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

-- CRT witness identity (first modulus).
theorem crt_witness_sub (R1 R2 M1 M2 u v : Int) (h : M1*u + M2*v = 1) :
    R1*M2*v + R2*M1*u - R1 = M1*(u*(R2 - R1)) := by
  have hm2v : M2*v = 1 - M1*u := by omega
  calc R1*M2*v + R2*M1*u - R1
      = R1*(M2*v) + R2*M1*u - R1 := by rw [Int.mul_assoc]
    _ = R1*(1 - M1*u) + R2*M1*u - R1 := by rw [hm2v]
    _ = (R1 - R1*(M1*u)) + R2*M1*u - R1 := by rw [Int.mul_sub, Int.mul_one]
    _ = (R2*M1)*u - (R1*M1)*u := by
        rw [← Int.mul_assoc R1 M1 u]
        omega
    _ = ((R2 - R1)*M1)*u := by
        rw [← Int.sub_mul, ← Int.sub_mul]
    _ = M1*(u*(R2 - R1)) := by
        rw [Int.mul_assoc (R2 - R1) M1 u, Int.mul_comm (R2 - R1) (M1 * u), Int.mul_assoc M1 u (R2 - R1)]

-- Two-modulus Chinese Remainder Theorem (general moduli, explicit witness).
theorem crt_two {m1 m2 r1 r2 : Nat} (h1 : 0 < m1) (h2 : 0 < m2)
    (hcop : Nat.Coprime m1 m2) (hr1 : r1 < m1) (hr2 : r2 < m2) :
    ∃ x : Nat, x < m1 * m2 ∧ x % m1 = r1 ∧ x % m2 = r2 := by
  obtain ⟨u, v, huv⟩ := bezout m1 m2
  rw [hcop] at huv
  -- Divisibility of the witness differences.
  have hdvd1 : (m1 : Int) ∣ ((r1 : Int) * (m2 : Int) * v + (r2 : Int) * (m1 : Int) * u - (r1 : Int)) := by
    refine ⟨u * ((r2 : Int) - (r1 : Int)), ?_⟩
    exact crt_witness_sub (r1 : Int) (r2 : Int) (m1 : Int) (m2 : Int) u v huv
  have hdvd2 : (m2 : Int) ∣ ((r1 : Int) * (m2 : Int) * v + (r2 : Int) * (m1 : Int) * u - (r2 : Int)) := by
    refine ⟨v * ((r1 : Int) - (r2 : Int)), ?_⟩
    have h := crt_witness_sub (r2 : Int) (r1 : Int) (m2 : Int) (m1 : Int) v u (by omega)
    rw [Int.add_comm ((r1 : Int) * (m2 : Int) * v) ((r2 : Int) * (m1 : Int) * u)]
    exact h
  -- The witness X has the right residues mod m1 and mod m2 (as Int).
  have hX1 : ((r1 : Int) * (m2 : Int) * v + (r2 : Int) * (m1 : Int) * u) % (m1 : Int) = (r1 : Int) := by
    apply int_emod_eq_of_dvd_sub hdvd1 (Int.natCast_nonneg _)
    have h := hr1
    omega
  have hX2 : ((r1 : Int) * (m2 : Int) * v + (r2 : Int) * (m1 : Int) * u) % (m2 : Int) = (r2 : Int) := by
    apply int_emod_eq_of_dvd_sub hdvd2 (Int.natCast_nonneg _)
    have h := hr2
    omega
  -- Name the witness and the product modulus.
  generalize hX : ((r1 : Int) * (m2 : Int) * v + (r2 : Int) * (m1 : Int) * u) = X
  rw [hX] at hX1 hX2
  -- Canonical representative: x := (X % (m1*m2 : Int)).toNat.
  refine ⟨(X % ((m1 * m2 : Nat) : Int)).toNat, ?_, ?_, ?_⟩
  · -- x < m1 * m2
    have hY0 : 0 ≤ X % ((m1 * m2 : Nat) : Int) := by
      apply Int.emod_nonneg
      have : (0 : Int) < ((m1 * m2 : Nat) : Int) := by
        have hm : 0 < m1 * m2 := Nat.mul_pos (by omega) (by omega)
        exact Int.natCast_pos.mpr hm
      omega
    have hYlt : X % ((m1 * m2 : Nat) : Int) < ((m1 * m2 : Nat) : Int) := by
      apply Int.emod_lt_of_pos
      have hm : 0 < m1 * m2 := Nat.mul_pos (by omega) (by omega)
      exact Int.natCast_pos.mpr hm
    have hx : ((X % ((m1 * m2 : Nat) : Int)).toNat : Int) = X % ((m1 * m2 : Nat) : Int) :=
      Int.toNat_of_nonneg hY0
    have : ((X % ((m1 * m2 : Nat) : Int)).toNat : Int) < ((m1 * m2 : Nat) : Int) := by
      rw [hx]; exact hYlt
    exact_mod_cast this
  · -- x % m1 = r1
    have hdvdM1 : (m1 : Int) ∣ ((m1 * m2 : Nat) : Int) := by
      refine ⟨(m2 : Int), ?_⟩
      exact (Int.natCast_mul m1 m2).symm
    have hcast : (((X % ((m1 * m2 : Nat) : Int)).toNat % m1 : Nat) : Int)
        = ((X % ((m1 * m2 : Nat) : Int)).toNat : Int) % (m1 : Int) :=
      natCast_mod (by omega)
    have hx : ((X % ((m1 * m2 : Nat) : Int)).toNat : Int) = X % ((m1 * m2 : Nat) : Int) :=
      Int.toNat_of_nonneg (by
        apply Int.emod_nonneg
        have hm : 0 < m1 * m2 := Nat.mul_pos (by omega) (by omega)
        have : (0 : Int) < ((m1 * m2 : Nat) : Int) := Int.natCast_pos.mpr hm
        omega)
    apply Int.natCast_inj.mp
    rw [hcast, hx, Int.emod_emod_of_dvd _ hdvdM1, hX1]
  · -- x % m2 = r2
    have hdvdM2 : (m2 : Int) ∣ ((m1 * m2 : Nat) : Int) := by
      refine ⟨(m1 : Int), ?_⟩
      rw [Int.natCast_mul, Int.mul_comm]
    have hcast : (((X % ((m1 * m2 : Nat) : Int)).toNat % m2 : Nat) : Int)
        = ((X % ((m1 * m2 : Nat) : Int)).toNat : Int) % (m2 : Int) :=
      natCast_mod (by omega)
    have hx : ((X % ((m1 * m2 : Nat) : Int)).toNat : Int) = X % ((m1 * m2 : Nat) : Int) :=
      Int.toNat_of_nonneg (by
        apply Int.emod_nonneg
        have hm : 0 < m1 * m2 := Nat.mul_pos (by omega) (by omega)
        have : (0 : Int) < ((m1 * m2 : Nat) : Int) := Int.natCast_pos.mpr hm
        omega)
    apply Int.natCast_inj.mp
    rw [hcast, hx, Int.emod_emod_of_dvd _ hdvdM2, hX2]

-- Helper: coprime Int divisibility lifts to the product.
theorem int_coprime_mul_dvd {m1 m2 : Nat} (hcop : Nat.Coprime m1 m2) {d : Int}
    (h1 : (m1 : Int) ∣ d) (h2 : (m2 : Int) ∣ d) : ((m1 * m2 : Nat) : Int) ∣ d := by
  have h1n : m1 ∣ d.natAbs := by
    rw [← Int.natCast_dvd_natCast, Int.dvd_natAbs]
    exact h1
  have h2n : m2 ∣ d.natAbs := by
    rw [← Int.natCast_dvd_natCast, Int.dvd_natAbs]
    exact h2
  have hprod : m1 * m2 ∣ d.natAbs := Nat.Coprime.mul_dvd_of_dvd_of_dvd hcop h1n h2n
  have hcast : ((m1 * m2 : Nat) : Int) ∣ (d.natAbs : Int) := by
    exact_mod_cast hprod
  rw [← Int.dvd_natAbs]
  exact hcast

-- Uniqueness of the canonical reconstruction (two moduli).
theorem crt_two_unique {m1 m2 : Nat} (h1 : 0 < m1) (h2 : 0 < m2)
    (hcop : Nat.Coprime m1 m2) {x y : Nat} (hx : x < m1 * m2) (hy : y < m1 * m2)
    (hx1 : x % m1 = y % m1) (hx2 : x % m2 = y % m2) : x = y := by
  -- (m1:Int) | (x - y) and (m2:Int) | (x - y).
  have hd1 : (m1 : Int) ∣ ((x : Int) - (y : Int)) := by
    have he : (x : Int) % (m1 : Int) = (y : Int) % (m1 : Int) := by
      rw [← natCast_mod (by omega), ← natCast_mod (by omega), hx1]
    rw [Int.emod_eq_emod_iff_emod_sub_eq_zero] at he
    exact (Int.dvd_iff_emod_eq_zero).mpr he
  have hd2 : (m2 : Int) ∣ ((x : Int) - (y : Int)) := by
    have he : (x : Int) % (m2 : Int) = (y : Int) % (m2 : Int) := by
      rw [← natCast_mod (by omega), ← natCast_mod (by omega), hx2]
    rw [Int.emod_eq_emod_iff_emod_sub_eq_zero] at he
    exact (Int.dvd_iff_emod_eq_zero).mpr he
  have hdprod : ((m1 * m2 : Nat) : Int) ∣ ((x : Int) - (y : Int)) :=
    int_coprime_mul_dvd hcop hd1 hd2
  -- Hence x % (m1*m2) = y % (m1*m2), and both are < m1*m2.
  have he : (x : Int) % ((m1 * m2 : Nat) : Int) = (y : Int) % ((m1 * m2 : Nat) : Int) := by
    rw [Int.emod_eq_emod_iff_emod_sub_eq_zero]
    exact Int.emod_eq_zero_of_dvd hdprod
  have hen : x % (m1 * m2) = y % (m1 * m2) := by
    have h1' : ((x % (m1 * m2) : Nat) : Int) = (x : Int) % ((m1 * m2 : Nat) : Int) :=
      natCast_mod (Nat.mul_pos (by omega) (by omega))
    have h2' : ((y % (m1 * m2) : Nat) : Int) = (y : Int) % ((m1 * m2 : Nat) : Int) :=
      natCast_mod (Nat.mul_pos (by omega) (by omega))
    have : ((x % (m1 * m2) : Nat) : Int) = ((y % (m1 * m2) : Nat) : Int) := by
      rw [h1', h2', he]
    exact Int.natCast_inj.mp this
  rw [Nat.mod_eq_of_lt hx, Nat.mod_eq_of_lt hy] at hen
  exact hen

-- List helpers (not in core+Std; proved by induction).
theorem list_prod_pos {ms : List Nat} (h : ∀ m ∈ ms, 0 < m) : 0 < ms.prod := by
  induction ms with
  | nil => simp
  | cons m ms ih =>
    simp only [List.prod_cons]
    apply Nat.mul_pos
    · exact h m List.mem_cons_self
    · exact ih (fun n hn => h n (List.mem_cons_of_mem m hn))

theorem coprime_prod_right {m : Nat} {ms : List Nat} (h : ∀ n ∈ ms, Nat.Coprime m n) :
    Nat.Coprime m ms.prod := by
  induction ms with
  | nil => simp [Nat.Coprime]
  | cons n ms ih =>
    simp only [List.prod_cons]
    rw [Nat.coprime_mul_iff_right]
    constructor
    · exact h n List.mem_cons_self
    · exact ih (fun k hk => h k (List.mem_cons_of_mem n hk))

theorem list_dvd_prod {m : Nat} {ms : List Nat} (h : m ∈ ms) : m ∣ ms.prod := by
  induction ms with
  | nil => simp at h
  | cons n ms ih =>
    simp only [List.prod_cons]
    rcases List.mem_cons.mp h with rfl | hmem
    · exact ⟨ms.prod, rfl⟩
    · obtain ⟨c, hc⟩ := ih hmem
      exact ⟨n * c, by rw [hc, Nat.mul_left_comm]⟩

theorem prod_dvd_of_all_dvd {ms : List Nat} {d : Nat}
    (hcop : ms.Pairwise Nat.Coprime) (hdvd : ∀ m ∈ ms, m ∣ d) : ms.prod ∣ d := by
  induction ms with
  | nil => simp
  | cons m ms ih =>
    simp only [List.prod_cons]
    rw [List.pairwise_cons] at hcop
    obtain ⟨hhead, htail⟩ := hcop
    have h1 : m ∣ d := hdvd m List.mem_cons_self
    have h2 : ms.prod ∣ d := ih htail (fun n hn => hdvd n (List.mem_cons_of_mem m hn))
    have hcop' : Nat.Coprime m ms.prod := coprime_prod_right hhead
    exact Nat.Coprime.mul_dvd_of_dvd_of_dvd hcop' h1 h2

-- General (n-ary) Chinese Remainder Theorem over lists of pairwise-coprime moduli.
theorem crt_list {ms : List Nat} {rs : List Nat}
    (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime)
    (hlen : rs.length = ms.length)
    (hrs : ∀ i (h : i < rs.length), rs[i] < ms[i]) :
    ∃ x : Nat, x < ms.prod ∧ ∀ i (h : i < ms.length), x % ms[i] = rs[i] := by
  induction ms generalizing rs with
  | nil =>
    refine ⟨0, by simp, ?_⟩
    intro i hi
    simp at hi
  | cons m ms ih =>
    obtain ⟨r, rs', hrs_eq⟩ : ∃ r rs', rs = r :: rs' := by
      cases rs with
      | nil => simp at hlen
      | cons r rs' => exact ⟨r, rs', rfl⟩
    subst hrs_eq
    have hlen' : rs'.length = ms.length := by
      simp only [List.length_cons] at hlen
      omega
    obtain ⟨x', hx'lt, hx'⟩ := ih
      (fun n hn => hpos n (List.mem_cons_of_mem m hn))
      (by rw [List.pairwise_cons] at hcop; exact hcop.2)
      hlen'
      (fun i hi => by
        have h1 : i + 1 < (r :: rs').length := by simp; omega
        have h2 := hrs (i + 1) h1
        simp only [List.getElem_cons_succ] at h2
        exact h2)
    have hmpos : 0 < m := by have h := hpos m List.mem_cons_self; omega
    have hPpos : 0 < ms.prod :=
      list_prod_pos (fun n hn => by have h := hpos n (List.mem_cons_of_mem m hn); omega)
    have hcopm : Nat.Coprime m ms.prod := coprime_prod_right (by
      rw [List.pairwise_cons] at hcop; exact hcop.1)
    have hr : r < m := by
      have h := hrs 0 (by simp)
      simpa using h
    obtain ⟨x, hxlt, hxm, hxP⟩ := crt_two hmpos hPpos hcopm hr hx'lt
    refine ⟨x, ?_, ?_⟩
    · simpa [List.prod_cons] using hxlt
    · intro i hi
      simp only [List.length_cons] at hi
      cases i with
      | zero => simpa using hxm
      | succ j =>
        have hj : j < ms.length := by omega
        have hdvd : ms[j] ∣ ms.prod := list_dvd_prod (List.getElem_mem hj)
        have hmod : x % ms[j] = x' % ms[j] := by
          have h1 : x % ms.prod % ms[j] = x % ms[j] := Nat.mod_mod_of_dvd x hdvd
          rw [← h1, hxP]
        simp only [List.getElem_cons_succ]
        rw [hmod]
        exact hx' j hj

-- Int version: a pairwise-coprime list's product divides d when each element does.
theorem int_prod_dvd_of_all_dvd {ms : List Nat} {d : Int}
    (hcop : ms.Pairwise Nat.Coprime) (hdvd : ∀ m ∈ ms, (m : Int) ∣ d) :
    ((ms.prod : Nat) : Int) ∣ d := by
  induction ms with
  | nil => simp
  | cons m ms ih =>
    simp only [List.prod_cons]
    rw [List.pairwise_cons] at hcop
    obtain ⟨hhead, htail⟩ := hcop
    have h1 : (m : Int) ∣ d := hdvd m List.mem_cons_self
    have h2 : ((ms.prod : Nat) : Int) ∣ d := ih htail (fun n hn => hdvd n (List.mem_cons_of_mem m hn))
    have hcop' : Nat.Coprime m ms.prod := coprime_prod_right hhead
    exact int_coprime_mul_dvd hcop' h1 h2

-- Uniqueness of the canonical reconstruction (n-ary, lists).
theorem crt_list_unique {ms : List Nat} {rs : List Nat}
    (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime)
    (hlen : rs.length = ms.length)
    {x y : Nat} (hx : x < ms.prod) (hy : y < ms.prod)
    (hx' : ∀ i (h : i < rs.length), x % ms[i] = rs[i])
    (hy' : ∀ i (h : i < rs.length), y % ms[i] = rs[i]) : x = y := by
  -- Each ms[i] divides (x - y) as Int.
  have hdvd : ∀ m ∈ ms, (m : Int) ∣ ((x : Int) - (y : Int)) := by
    intro m hm
    obtain ⟨i, hi, rfl⟩ := List.getElem_of_mem hm
    have hi' : i < rs.length := by rw [hlen]; exact hi
    have he : (x : Int) % (ms[i] : Int) = (y : Int) % (ms[i] : Int) := by
      have hxi := hx' i hi'
      have hyi := hy' i hi'
      rw [← natCast_mod (by have h := hpos ms[i] (List.getElem_mem hi); omega),
          ← natCast_mod (by have h := hpos ms[i] (List.getElem_mem hi); omega), hxi, hyi]
    rw [Int.emod_eq_emod_iff_emod_sub_eq_zero] at he
    exact (Int.dvd_iff_emod_eq_zero).mpr he
  have hdprod : ((ms.prod : Nat) : Int) ∣ ((x : Int) - (y : Int)) :=
    int_prod_dvd_of_all_dvd hcop hdvd
  have he : (x : Int) % ((ms.prod : Nat) : Int) = (y : Int) % ((ms.prod : Nat) : Int) := by
    rw [Int.emod_eq_emod_iff_emod_sub_eq_zero]
    exact Int.emod_eq_zero_of_dvd hdprod
  have hen : x % ms.prod = y % ms.prod := by
    have hP : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
    have h1' : ((x % ms.prod : Nat) : Int) = (x : Int) % ((ms.prod : Nat) : Int) := natCast_mod hP
    have h2' : ((y % ms.prod : Nat) : Int) = (y : Int) % ((ms.prod : Nat) : Int) := natCast_mod hP
    have h3 : ((x % ms.prod : Nat) : Int) = ((y % ms.prod : Nat) : Int) := by
      rw [h1', h2', he]
    exact Int.natCast_inj.mp h3
  rw [Nat.mod_eq_of_lt hx, Nat.mod_eq_of_lt hy] at hen
  exact hen

-- ZM-02 instantiation: the general CRT recovers the Modula-2 fixture.
-- Moduli [977, 983, 991, 997], product 948892238557, residues [274, 652, 919, 472].
theorem zm02_crt_general : ∃ x : Nat, x < 948892238557 ∧
    x % 977 = 274 ∧ x % 983 = 652 ∧ x % 991 = 919 ∧ x % 997 = 472 := by
  have h := crt_list (ms := [977, 983, 991, 997]) (rs := [274, 652, 919, 472])
    (by decide) (by decide) (by decide) (by decide)
  obtain ⟨x, hxlt, hx⟩ := h
  refine ⟨x, ?_, ?_, ?_, ?_, ?_⟩
  · -- x < prod = 948892238557
    have : ([977, 983, 991, 997] : List Nat).prod = 948892238557 := by decide
    rw [this] at hxlt
    exact hxlt
  · have h0 := hx 0 (by decide)
    simpa using h0
  · have h1 := hx 1 (by decide)
    simpa using h1
  · have h2 := hx 2 (by decide)
    simpa using h2
  · have h3 := hx 3 (by decide)
    simpa using h3

-- The canonical reconstruction is exactly 1111111110 (uniqueness).
theorem zm02_crt_value : ∀ x : Nat, x < 948892238557 →
    x % 977 = 274 → x % 983 = 652 → x % 991 = 919 → x % 997 = 472 → x = 1111111110 := by
  intro x hx hx0 hx1 hx2 hx3
  have hprod : ([977, 983, 991, 997] : List Nat).prod = 948892238557 := by decide
  have hcop : ([977, 983, 991, 997] : List Nat).Pairwise Nat.Coprime := by decide
  have hpos : ∀ m ∈ ([977, 983, 991, 997] : List Nat), 1 < m := by decide
  have hlen : ([274, 652, 919, 472] : List Nat).length = ([977, 983, 991, 997] : List Nat).length := by decide
  -- 1111111110 satisfies the same residues and bound, so uniqueness gives x = 1111111110.
  have h1110 : (1111111110 : Nat) < ([977, 983, 991, 997] : List Nat).prod := by
    rw [hprod]; decide
  have hres : ∀ i (h : i < ([274, 652, 919, 472] : List Nat).length),
      (1111111110 : Nat) % ([977, 983, 991, 997] : List Nat)[i] = [274, 652, 919, 472][i] := by
    intro i hi
    have hi4 : i < 4 := by simpa using hi
    have hcases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
    rcases hcases with rfl | rfl | rfl | rfl
    · show (1111111110 : Nat) % 977 = 274; decide
    · show (1111111110 : Nat) % 983 = 652; decide
    · show (1111111110 : Nat) % 991 = 919; decide
    · show (1111111110 : Nat) % 997 = 472; decide
  have hx' : ∀ i (h : i < ([274, 652, 919, 472] : List Nat).length),
      x % ([977, 983, 991, 997] : List Nat)[i] = [274, 652, 919, 472][i] := by
    intro i hi
    have hi4 : i < 4 := by simpa using hi
    have hcases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
    rcases hcases with rfl | rfl | rfl | rfl
    · simpa using hx0
    · simpa using hx1
    · simpa using hx2
    · simpa using hx3
  have hxu : x = 1111111110 := crt_list_unique hpos hcop hlen (by rw [hprod]; exact hx) h1110 hx' hres
  exact hxu

#print axioms bezout
#print axioms crt_two
#print axioms crt_two_unique
#print axioms crt_list
#print axioms crt_list_unique
#print axioms zm02_crt_general
#print axioms zm02_crt_value

-- ---------------------------------------------------------------------------
-- ZM-02 idempotents and residue-ring operators (concrete instance, proved
-- in Lean). The idempotents are the Modula-2 backend's values
-- [342844380973, 778033717474, 362896224433, 414010154235]; the properties
-- below are proved here by kernel computation (decide), and the
-- canonicality (that these ARE the CRT idempotents) follows from the
-- general crt_list_unique together with the residue matrix. This discharges
-- CRT-M2-010..014 at the CONCRETE_INSTANCE_PROVED level. The general
-- (arbitrary-n) idempotent algebra remains open work.
-- ---------------------------------------------------------------------------

-- Component selection: the residue matrix is the Kronecker delta.
theorem zm02_idem_select :
    ([342844380973, 778033717474, 362896224433, 414010154235] : List Nat).map
      (fun e => [977, 983, 991, 997].map (fun m => e % m))
    = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]] := by decide

-- Idempotence: e_i^2 = e_i (mod M).
theorem zm02_idem_idempotent_0 : (342844380973 : Nat)^2 % 948892238557 = 342844380973 := by decide
theorem zm02_idem_idempotent_1 : (778033717474 : Nat)^2 % 948892238557 = 778033717474 := by decide
theorem zm02_idem_idempotent_2 : (362896224433 : Nat)^2 % 948892238557 = 362896224433 := by decide
theorem zm02_idem_idempotent_3 : (414010154235 : Nat)^2 % 948892238557 = 414010154235 := by decide

-- Orthogonality: e_i * e_j = 0 (mod M) for i /= j.
theorem zm02_idem_orthogonal_01 : (342844380973 : Nat) * 778033717474 % 948892238557 = 0 := by decide
theorem zm02_idem_orthogonal_02 : (342844380973 : Nat) * 362896224433 % 948892238557 = 0 := by decide
theorem zm02_idem_orthogonal_03 : (342844380973 : Nat) * 414010154235 % 948892238557 = 0 := by decide
theorem zm02_idem_orthogonal_12 : (778033717474 : Nat) * 362896224433 % 948892238557 = 0 := by decide
theorem zm02_idem_orthogonal_13 : (778033717474 : Nat) * 414010154235 % 948892238557 = 0 := by decide
theorem zm02_idem_orthogonal_23 : (362896224433 : Nat) * 414010154235 % 948892238557 = 0 := by decide

-- Partition of unity: (sum e_i) = 1 (mod M). (Raw sum is 2M + 1.)
theorem zm02_idem_partition :
    (342844380973 + 778033717474 + 362896224433 + 414010154235) % 948892238557 = 1 := by decide

-- Reconstruction via idempotents: (sum r_i * e_i) = 1111111110 (mod M).
theorem zm02_idem_reconstruct :
    (274 * 342844380973 + 652 * 778033717474 + 919 * 362896224433 + 472 * 414010154235)
      % 948892238557 = 1111111110 := by decide

-- Canonicality: the e_i are THE CRT idempotents. Any x < M whose residues
-- are the Kronecker delta for component i equals e_i. (Derived from the
-- general crt_list_unique; the residue matrix above is the input.)
theorem zm02_idem_canonical_0 : ∀ x : Nat, x < 948892238557 →
    x % 977 = 1 → x % 983 = 0 → x % 991 = 0 → x % 997 = 0 → x = 342844380973 := by
  intro x hx hx0 hx1 hx2 hx3
  have hprod : ([977, 983, 991, 997] : List Nat).prod = 948892238557 := by decide
  have hcop : ([977, 983, 991, 997] : List Nat).Pairwise Nat.Coprime := by decide
  have hpos : ∀ m ∈ ([977, 983, 991, 997] : List Nat), 1 < m := by decide
  have hlen : ([1, 0, 0, 0] : List Nat).length = ([977, 983, 991, 997] : List Nat).length := by decide
  have he : (342844380973 : Nat) < ([977, 983, 991, 997] : List Nat).prod := by
    rw [hprod]; decide
  have hx' : ∀ i (h : i < ([1, 0, 0, 0] : List Nat).length),
      x % ([977, 983, 991, 997] : List Nat)[i] = [1, 0, 0, 0][i] := by
    intro i hi
    have hi4 : i < 4 := by simpa using hi
    have hcases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
    rcases hcases with rfl | rfl | rfl | rfl
    · simpa using hx0
    · simpa using hx1
    · simpa using hx2
    · simpa using hx3
  have he' : ∀ i (h : i < ([1, 0, 0, 0] : List Nat).length),
      (342844380973 : Nat) % ([977, 983, 991, 997] : List Nat)[i] = [1, 0, 0, 0][i] := by
    intro i hi
    have hi4 : i < 4 := by simpa using hi
    have hcases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
    rcases hcases with rfl | rfl | rfl | rfl
    · show (342844380973 : Nat) % 977 = 1; decide
    · show (342844380973 : Nat) % 983 = 0; decide
    · show (342844380973 : Nat) % 991 = 0; decide
    · show (342844380973 : Nat) % 997 = 0; decide
  have hxu : x = 342844380973 :=
    crt_list_unique hpos hcop hlen (by rw [hprod]; exact hx) he hx' he'
  exact hxu

#print axioms zm02_idem_select
#print axioms zm02_idem_idempotent_0
#print axioms zm02_idem_orthogonal_01
#print axioms zm02_idem_partition
#print axioms zm02_idem_reconstruct
#print axioms zm02_idem_canonical_0


-- ---------------------------------------------------------------------------
-- General idempotent algebra (v1.1.0 Gate 4). The idempotent for component
-- `i` is the canonical CRT reconstruction of the Kronecker-delta residue
-- list (1 at `i`, 0 elsewhere), taken from the general `crt_list`. Every
-- property below is derived from `crt_list` / `crt_list_unique` -- nothing
-- is hardcoded to ZM-02 and no per-component value is asserted by
-- computation. The Modula-2 backend computes the same numbers as
-- `M_i * u_i mod M` (see `audit/crt-refinement.md`); the bridge from the
-- explicit partial-product formula to this definition is the remaining
-- implementation-refinement step, kept OPEN.
-- ---------------------------------------------------------------------------

/-- The Kronecker-delta residue list for component `i`: 1 at `i`, 0 elsewhere. -/
def kronecker (n i : Nat) : List Nat :=
  (List.range n).map (fun j => if j = i then 1 else 0)

theorem kronecker_length (n i : Nat) : (kronecker n i).length = n := by
  simp [kronecker]

theorem kronecker_get {n i j : Nat} (hj : j < n) :
    (kronecker n i)[j]'(by rw [kronecker_length]; exact hj) = if j = i then 1 else 0 := by
  simp [kronecker, List.getElem_map, List.getElem_range]

/-- The CRT idempotent for component `i`: the canonical reconstruction of
the Kronecker-delta residues. -/
noncomputable def crtIdem {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) (i : Nat) (_hi : i < ms.length) : Nat :=
  Classical.choose (crt_list (ms := ms) (rs := kronecker ms.length i) hpos hcop
    (by rw [kronecker_length])
    (fun j hj => by
      have hj' : j < ms.length := by rw [kronecker_length] at hj; exact hj
      have hget : (kronecker ms.length i)[j]'hj = if j = i then 1 else 0 :=
        kronecker_get hj'
      rw [hget]
      by_cases hji : j = i
      · rw [ite_eq_left hji]
        exact hpos ms[j] (List.getElem_mem hj')
      · rw [ite_eq_right hji]
        have h1 := hpos ms[j] (List.getElem_mem hj')
        omega))

/-- The defining property of the CRT idempotent: canonical bound plus the
Kronecker-delta residues. -/
theorem crtIdem_spec {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i : Nat} (hi : i < ms.length) :
    crtIdem hpos hcop i hi < ms.prod ∧
    ∀ j (hj : j < ms.length),
      (crtIdem hpos hcop i hi) % ms[j] = if j = i then 1 else 0 := by
  have h := Classical.choose_spec (crt_list (ms := ms) (rs := kronecker ms.length i) hpos hcop
    (by rw [kronecker_length])
    (fun j hj => by
      have hj' : j < ms.length := by rw [kronecker_length] at hj; exact hj
      have hget : (kronecker ms.length i)[j]'hj = if j = i then 1 else 0 :=
        kronecker_get hj'
      rw [hget]
      by_cases hji : j = i
      · rw [ite_eq_left hji]
        exact hpos ms[j] (List.getElem_mem hj')
      · rw [ite_eq_right hji]
        have h1 := hpos ms[j] (List.getElem_mem hj')
        omega))
  obtain ⟨hlt, hres⟩ := h
  refine ⟨hlt, fun j hj => ?_⟩
  have hjk : j < (kronecker ms.length i).length := by
    rw [kronecker_length]; exact hj
  have hget : (kronecker ms.length i)[j]'hjk = if j = i then 1 else 0 :=
    kronecker_get hj
  have h2 := hres j hj
  rw [hget] at h2
  exact h2


-- ---------------------------------------------------------------------------
-- General idempotent algebra, continued: uniqueness helpers and sum lemmas.
-- ---------------------------------------------------------------------------

/-- Two numbers below the product with the same residues are equal. -/
theorem crt_eq_of_residues {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {x y : Nat} (hx : x < ms.prod) (hy : y < ms.prod)
    (h : ∀ j (hj : j < ms.length), x % ms[j] = y % ms[j]) : x = y := by
  have hlen : (ms.map (fun m => x % m)).length = ms.length := by simp
  apply crt_list_unique hpos hcop hlen hx hy
  · intro j hj
    have hj' : j < ms.length := by rw [hlen] at hj; exact hj
    simpa only [List.getElem_map] using h j hj'
  · intro j hj
    have hj' : j < ms.length := by rw [hlen] at hj; exact hj
    simpa only [List.getElem_map] using (h j hj').symm

/-- Reducing a sum modulo `m` is the same as reducing each summand first. -/
theorem list_sum_mod {l : List Nat} {m : Nat} :
    l.sum % m = (l.map (· % m)).sum % m := by
  induction l with
  | nil => simp
  | cons a l ih =>
    simp only [List.sum_cons, List.map_cons, Nat.add_mod, Nat.mod_mod, ih]

/-- A sum of zeros is zero. -/
theorem list_sum_eq_zero_of_all_zero {l : List Nat} (h : ∀ x ∈ l, x = 0) :
    l.sum = 0 := by
  induction l with
  | nil => simp
  | cons a l ih =>
    simp only [List.sum_cons]
    rw [h a List.mem_cons_self, ih (fun x hx => h x (List.mem_cons_of_mem a hx)),
      Nat.add_zero]

/-- A weighted Kronecker sum collapses to the single selected term. -/
theorem range_single_sum {n : Nat} {f : Nat → Nat} {j : Nat} (hj : j < n) :
    ((List.range n).map (fun k => f k * (if k = j then 1 else 0))).sum = f j := by
  induction n with
  | zero => simp at hj
  | succ n ih =>
    simp only [List.range_succ, List.map_append, List.map_cons, List.map_nil,
      List.sum_append, List.sum_cons, List.sum_nil, Nat.add_zero]
    by_cases hjn : j < n
    · have h1 := ih hjn
      rw [h1]
      have h2 : (if n = j then 1 else 0) = 0 :=
        ite_eq_right (show ¬ n = j by omega)
      rw [h2, Nat.mul_zero, Nat.add_zero]
    · have hjn' : j = n := by omega
      rw [hjn']
      have h0 : ((List.range n).map (fun k => f k * (if k = n then 1 else 0))).sum = 0 := by
        apply list_sum_eq_zero_of_all_zero
        intro x hx
        obtain ⟨k, hk, rfl⟩ := List.mem_map.mp hx
        have hk' : k < n := List.mem_range.mp hk
        rw [ite_eq_right (show ¬ k = n by omega), Nat.mul_zero]
      rw [h0, Nat.zero_add, ite_eq_left rfl, Nat.mul_one]

/-- The Kronecker-delta list sums to 1. -/
theorem kronecker_sum {n i : Nat} (hi : i < n) : (kronecker n i).sum = 1 := by
  have h := range_single_sum (f := fun _ => 1) hi
  simpa [kronecker] using h


-- ---------------------------------------------------------------------------
-- General idempotent algebra, continued: the weighted-sum collapse and the
-- idempotent / orthogonality theorems.
-- ---------------------------------------------------------------------------

/-- A sum of idempotent-weighted terms, reduced modulo one modulus,
collapses to the single selected term. The hypothesis is the
Kronecker-delta form produced by `crtIdem_spec`. -/
theorem range_sum_mod_delta {n : Nat} {w e : Nat → Nat}
    {j m : Nat} (hj : j < n)
    (he : ∀ k, k < n → e k % m = if j = k then 1 else 0) :
    (((List.range n).map (fun k => w k * e k)).sum) % m = (w j) % m := by
  induction n with
  | zero => simp at hj
  | succ n ih =>
    have hrange : (List.range (n + 1)).map (fun k => w k * e k)
        = ((List.range n).map (fun k => w k * e k)) ++ [w n * e n] := by
      simp [List.range_succ]
    rw [hrange, List.sum_append, List.sum_singleton]
    by_cases hjn : j < n
    · have ih' := ih hjn (fun k hk => he k (by omega))
      have hen : e n % m = 0 := by
        have h := he n (by omega)
        rw [ite_eq_right (show ¬ j = n by omega)] at h
        exact h
      have hterm : (w n * e n) % m = 0 := by
        rw [Nat.mul_mod, hen, Nat.mul_zero, Nat.zero_mod]
      rw [Nat.add_mod, ih', hterm, Nat.add_zero, Nat.mod_mod]
    · have hjn' : j = n := by omega
      have hS : (((List.range n).map (fun k => w k * e k)).sum) % m = 0 := by
        rw [list_sum_mod]
        have hsum0 : (((List.range n).map (fun k => w k * e k)).map (· % m)).sum = 0 := by
          apply list_sum_eq_zero_of_all_zero
          intro x hx
          obtain ⟨y, hy, rfl⟩ := List.mem_map.mp hx
          obtain ⟨k, hk, rfl⟩ := List.mem_map.mp hy
          have hk' : k < n := List.mem_range.mp hk
          have hek : e k % m = 0 := by
            have h := he k (by omega)
            rw [ite_eq_right (show ¬ j = k by omega)] at h
            exact h
          rw [Nat.mul_mod, hek, Nat.mul_zero, Nat.zero_mod]
        rw [hsum0, Nat.zero_mod]
      have hen : e n % m = 1 := by
        have h := he n (by omega)
        rw [ite_eq_left hjn'] at h
        exact h
      have hterm : (w n * e n) % m = (w n) % m := by
        rw [Nat.mul_mod, hen, Nat.mul_one, Nat.mod_mod]
      rw [Nat.add_mod, hS, hterm, Nat.zero_add, Nat.mod_mod, hjn']

/-- Total version of the idempotent: 0 outside the index range. -/
noncomputable def idemAt {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) (k : Nat) : Nat :=
  if h : k < ms.length then crtIdem hpos hcop k h else 0

theorem idemAt_eq {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {k : Nat} (hk : k < ms.length) :
    idemAt hpos hcop k = crtIdem hpos hcop k hk := by
  unfold idemAt
  rw [dite_eq_left hk]

/-- General idempotence: `e_i ^ 2 % M = e_i` (CRT-M2-011, general form). -/
theorem crtIdem_idempotent {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i : Nat} (hi : i < ms.length) :
    (crtIdem hpos hcop i hi) ^ 2 % ms.prod = crtIdem hpos hcop i hi := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hlt : (crtIdem hpos hcop i hi) ^ 2 % ms.prod < ms.prod := Nat.mod_lt _ hM
  apply crt_eq_of_residues hpos hcop hlt (crtIdem_spec hpos hcop hi).1
  intro j hj
  have hdvd : ms[j] ∣ ms.prod := list_dvd_prod (List.getElem_mem hj)
  have h1 : ((crtIdem hpos hcop i hi) ^ 2 % ms.prod) % ms[j]
      = ((crtIdem hpos hcop i hi) % ms[j]) ^ 2 % ms[j] := by
    rw [Nat.mod_mod_of_dvd _ hdvd, Nat.pow_mod]
  rw [h1, (crtIdem_spec hpos hcop hi).2 j hj]
  by_cases hji : j = i
  · rw [ite_eq_left hji, show (1 : Nat) ^ 2 = 1 from rfl,
      Nat.mod_eq_of_lt (hpos ms[j] (List.getElem_mem hj))]
  · rw [ite_eq_right hji, show (0 : Nat) ^ 2 = 0 from rfl, Nat.zero_mod]

/-- General orthogonality: `e_i * e_j % M = 0` for `i ≠ j` (CRT-M2-011). -/
theorem crtIdem_orthogonal {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i j : Nat} (hi : i < ms.length)
    (hj : j < ms.length) (hij : i ≠ j) :
    (crtIdem hpos hcop i hi) * (crtIdem hpos hcop j hj) % ms.prod = 0 := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hlt : (crtIdem hpos hcop i hi) * (crtIdem hpos hcop j hj) % ms.prod < ms.prod :=
    Nat.mod_lt _ hM
  apply crt_eq_of_residues hpos hcop hlt hM
  intro k hk
  have hdvd : ms[k] ∣ ms.prod := list_dvd_prod (List.getElem_mem hk)
  have h1 : ((crtIdem hpos hcop i hi) * (crtIdem hpos hcop j hj) % ms.prod) % ms[k]
      = ((crtIdem hpos hcop i hi) % ms[k]) * ((crtIdem hpos hcop j hj) % ms[k]) % ms[k] := by
    rw [Nat.mod_mod_of_dvd _ hdvd, Nat.mul_mod]
  rw [h1, (crtIdem_spec hpos hcop hi).2 k hk, (crtIdem_spec hpos hcop hj).2 k hk]
  by_cases hki : k = i
  · rw [ite_eq_left hki]
    have hkj : k ≠ j := by rw [hki]; exact hij
    rw [ite_eq_right hkj]
  · rw [ite_eq_right hki]
    simp


-- ---------------------------------------------------------------------------
-- General idempotent algebra, continued: partition of unity and
-- reconstruction via idempotents (CRT-M2-012, general form).
-- ---------------------------------------------------------------------------

/-- General partition of unity: `(Σ e_i) % M = 1` (CRT-M2-012). Requires a
nonempty modulus list; for the empty list the product is 1 and the sum
is 0, so the statement is false there. -/
theorem crtIdem_partition {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) (hne : 0 < ms.length) :
    ((List.range ms.length).map (idemAt hpos hcop)).sum % ms.prod = 1 := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hlt : ((List.range ms.length).map (idemAt hpos hcop)).sum % ms.prod < ms.prod :=
    Nat.mod_lt _ hM
  have h1 : (1 : Nat) < ms.prod := by
    cases ms with
    | nil => simp at hne
    | cons m ms' =>
      simp only [List.prod_cons]
      have hm : 1 < m := hpos m List.mem_cons_self
      have hP : 0 < ms'.prod := list_prod_pos (fun n hn => by
        have h := hpos n (List.mem_cons_of_mem m hn); omega)
      have hle : m ≤ m * ms'.prod := Nat.le_mul_of_pos_right m hP
      omega
  apply crt_eq_of_residues hpos hcop hlt h1
  intro j hj
  have hdvd : ms[j] ∣ ms.prod := list_dvd_prod (List.getElem_mem hj)
  have hres : (((List.range ms.length).map (idemAt hpos hcop)).sum % ms.prod) % ms[j]
      = ((List.range ms.length).map (idemAt hpos hcop)).sum % ms[j] :=
    Nat.mod_mod_of_dvd _ hdvd
  rw [hres]
  have hsum : (((List.range ms.length).map (idemAt hpos hcop)).sum) % ms[j] = 1 := by
    have h := range_sum_mod_delta (n := ms.length) (w := fun _ => 1)
      (e := idemAt hpos hcop) (m := ms[j]) hj
      (fun k hk => by
        rw [idemAt_eq hpos hcop hk]
        exact (crtIdem_spec hpos hcop hk).2 j hj)
    have hmap : (List.range ms.length).map (fun k => (1 : Nat) * idemAt hpos hcop k)
        = (List.range ms.length).map (idemAt hpos hcop) := by
      simp only [Nat.one_mul]
    rw [hmap] at h
    rw [h, Nat.mod_eq_of_lt (hpos ms[j] (List.getElem_mem hj))]
  rw [hsum]
  exact (Nat.mod_eq_of_lt (hpos ms[j] (List.getElem_mem hj))).symm

/-- General reconstruction via idempotents (CRT-M2-012): the weighted sum
`(Σ r_k * e_k) % M` is the CRT reconstruction of the residues `r_k`. -/
theorem crt_reconstruct_via_idem {ms rs : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime)
    (hlen : rs.length = ms.length)
    (hrs : ∀ j (hj : j < rs.length), rs[j] < ms[j])
    {x : Nat} (hx : x < ms.prod)
    (hxres : ∀ j (hj : j < ms.length), x % ms[j] = rs[j]) :
    ((List.range ms.length).map
      (fun k => (if h : k < rs.length then rs[k]'h else 0) * idemAt hpos hcop k)).sum
      % ms.prod = x := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hbound : ((List.range ms.length).map
      (fun k => (if h : k < rs.length then rs[k]'h else 0) * idemAt hpos hcop k)).sum
      % ms.prod < ms.prod := Nat.mod_lt _ hM
  apply crt_eq_of_residues hpos hcop hbound hx
  intro j hj
  have hdvd : ms[j] ∣ ms.prod := list_dvd_prod (List.getElem_mem hj)
  have hres : ((((List.range ms.length).map
      (fun k => (if h : k < rs.length then rs[k]'h else 0) * idemAt hpos hcop k)).sum
      % ms.prod) % ms[j])
      = ((List.range ms.length).map
      (fun k => (if h : k < rs.length then rs[k]'h else 0) * idemAt hpos hcop k)).sum
      % ms[j] := Nat.mod_mod_of_dvd _ hdvd
  rw [hres]
  have h := range_sum_mod_delta (n := ms.length)
    (w := fun k => if h : k < rs.length then rs[k]'h else 0)
    (e := idemAt hpos hcop) (m := ms[j]) hj
    (fun k hk => by
      rw [idemAt_eq hpos hcop hk]
      exact (crtIdem_spec hpos hcop hk).2 j hj)
  rw [h]
  have hjr : j < rs.length := by rw [hlen]; exact hj
  have hwj : (if h : j < rs.length then rs[j]'h else 0) = rs[j] := dite_eq_left hjr
  rw [hwj, Nat.mod_eq_of_lt (hrs j hjr)]
  exact (hxres j hj).symm


-- ---------------------------------------------------------------------------
-- General idempotent algebra, continued: residue operators (CRT-M2-013/014,
-- general form). The operator for component `i` is `P_i(x) = (e_i * x) % M`.
-- ---------------------------------------------------------------------------

/-- The residue operator for component `i`. -/
noncomputable def crtOp {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i : Nat} (hi : i < ms.length) (x : Nat) : Nat :=
  (crtIdem hpos hcop i hi * x) % ms.prod

/-- The residue of `P_i(x)` at component `j` is the Kronecker delta times
the residue of `x` at `j`. -/
theorem crtOp_residue {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i : Nat} (hi : i < ms.length)
    {j : Nat} (hj : j < ms.length) (x : Nat) :
    (crtOp hpos hcop hi x) % ms[j]
      = ((if j = i then 1 else 0) * (x % ms[j])) % ms[j] := by
  have hdvd : ms[j] ∣ ms.prod := list_dvd_prod (List.getElem_mem hj)
  unfold crtOp
  rw [Nat.mod_mod_of_dvd _ hdvd, Nat.mul_mod, (crtIdem_spec hpos hcop hi).2 j hj]

/-- Operator idempotence: `P_i(P_i(x)) = P_i(x)` (CRT-M2-013). -/
theorem crtOp_idempotent {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i : Nat} (hi : i < ms.length) (x : Nat) :
    crtOp hpos hcop hi (crtOp hpos hcop hi x) = crtOp hpos hcop hi x := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hlt : crtOp hpos hcop hi (crtOp hpos hcop hi x) < ms.prod := by
    unfold crtOp; exact Nat.mod_lt _ hM
  apply crt_eq_of_residues hpos hcop hlt (by unfold crtOp; exact Nat.mod_lt _ hM)
  intro j hj
  rw [crtOp_residue hpos hcop hi hj, crtOp_residue hpos hcop hi hj]
  by_cases hji : j = i
  · rw [ite_eq_left hji]
    simp only [Nat.one_mul, Nat.mod_mod]
  · rw [ite_eq_right hji]
    simp only [Nat.zero_mul, Nat.zero_mod]

/-- Operator orthogonality: `P_i(P_j(x)) = 0` for `i ≠ j` (CRT-M2-013). -/
theorem crtOp_orthogonal {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i j : Nat} (hi : i < ms.length)
    (hj : j < ms.length) (hij : i ≠ j) (x : Nat) :
    crtOp hpos hcop hi (crtOp hpos hcop hj x) = 0 := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hlt : crtOp hpos hcop hi (crtOp hpos hcop hj x) < ms.prod := by
    unfold crtOp; exact Nat.mod_lt _ hM
  apply crt_eq_of_residues hpos hcop hlt hM
  intro k hk
  rw [crtOp_residue hpos hcop hi hk, crtOp_residue hpos hcop hj hk]
  by_cases hki : k = i
  · rw [ite_eq_left hki]
    have hkj : k ≠ j := by rw [hki]; exact hij
    rw [ite_eq_right hkj]
    simp only [Nat.zero_mul, Nat.one_mul, Nat.zero_mod]
  · rw [ite_eq_right hki]
    simp only [Nat.zero_mul, Nat.zero_mod]

/-- Operator identity: `Σ_k P_k(x) % M = x % M` (CRT-M2-014). -/
theorem crtOp_identity {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) (x : Nat) :
    ((List.range ms.length).map
      (fun k => if h : k < ms.length then crtOp hpos hcop h x else 0)).sum
      % ms.prod = x % ms.prod := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hlt : ((List.range ms.length).map
      (fun k => if h : k < ms.length then crtOp hpos hcop h x else 0)).sum
      % ms.prod < ms.prod := Nat.mod_lt _ hM
  apply crt_eq_of_residues hpos hcop hlt (Nat.mod_lt _ hM)
  intro j hj
  have hdvd : ms[j] ∣ ms.prod := list_dvd_prod (List.getElem_mem hj)
  have hmj : 1 < ms[j] := hpos ms[j] (List.getElem_mem hj)
  have hres : ((((List.range ms.length).map
      (fun k => if h : k < ms.length then crtOp hpos hcop h x else 0)).sum
      % ms.prod) % ms[j])
      = ((List.range ms.length).map
      (fun k => if h : k < ms.length then crtOp hpos hcop h x else 0)).sum
      % ms[j] := Nat.mod_mod_of_dvd _ hdvd
  rw [hres, list_sum_mod]
  have hterm : ∀ k (hk : k < ms.length),
      (if h : k < ms.length then crtOp hpos hcop h x else 0) % ms[j]
        = (x % ms[j]) * (if j = k then 1 else 0) := by
    intro k hk
    rw [dite_eq_left hk, crtOp_residue hpos hcop hk hj]
    by_cases hjk : j = k
    · rw [ite_eq_left hjk, Nat.mul_one, Nat.one_mul, Nat.mod_mod]
    · rw [ite_eq_right hjk, Nat.mul_zero, Nat.zero_mul, Nat.zero_mod]
  have hmap : (((List.range ms.length).map
      (fun k => if h : k < ms.length then crtOp hpos hcop h x else 0)).map (· % ms[j]))
      = (List.range ms.length).map (fun k => (x % ms[j]) * (if j = k then 1 else 0)) := by
    rw [List.map_map, List.map_eq_map_iff]
    intro k hk
    have hk' : k < ms.length := List.mem_range.mp hk
    exact hterm k hk'
  rw [hmap, Nat.mod_mod_of_dvd _ hdvd]
  have h := range_sum_mod_delta (n := ms.length)
    (w := fun _ => x % ms[j]) (e := fun k => if j = k then 1 else 0) (m := ms[j]) hj
    (fun k _ => by
      by_cases hjk : j = k
      · rw [ite_eq_left hjk, Nat.mod_eq_of_lt hmj]
      · rw [ite_eq_right hjk, Nat.zero_mod])
  rw [h]
  exact Nat.mod_mod _ _

/-- Operator selection: `P_i(x) = ((x % m_i) * e_i) % M` (CRT-M2-014). -/
theorem crtOp_selection {ms : List Nat} (hpos : ∀ m ∈ ms, 1 < m)
    (hcop : ms.Pairwise Nat.Coprime) {i : Nat} (hi : i < ms.length) (x : Nat) :
    crtOp hpos hcop hi x = ((x % ms[i]) * crtIdem hpos hcop i hi) % ms.prod := by
  have hM : 0 < ms.prod := list_prod_pos (fun n hn => by have h := hpos n hn; omega)
  have hlt : crtOp hpos hcop hi x < ms.prod := by
    unfold crtOp; exact Nat.mod_lt _ hM
  have hlt2 : ((x % ms[i]) * crtIdem hpos hcop i hi) % ms.prod < ms.prod :=
    Nat.mod_lt _ hM
  apply crt_eq_of_residues hpos hcop hlt hlt2
  intro j hj
  have hdvd : ms[j] ∣ ms.prod := list_dvd_prod (List.getElem_mem hj)
  rw [crtOp_residue hpos hcop hi hj]
  have h2 : (((x % ms[i]) * crtIdem hpos hcop i hi) % ms.prod) % ms[j]
      = ((x % ms[i]) % ms[j]) * ((crtIdem hpos hcop i hi) % ms[j]) % ms[j] := by
    rw [Nat.mod_mod_of_dvd _ hdvd, Nat.mul_mod]
  rw [h2, (crtIdem_spec hpos hcop hi).2 j hj]
  by_cases hji : j = i
  · rw [ite_eq_left hji]
    have hmi : ms[i] = ms[j] := by subst hji; rfl
    rw [hmi]
    simp only [Nat.mul_one, Nat.one_mul, Nat.mod_mod]
  · rw [ite_eq_right hji]
    simp only [Nat.zero_mul, Nat.mul_zero, Nat.zero_mod]

#print axioms crtOp_residue
#print axioms crtOp_idempotent
#print axioms crtOp_orthogonal
#print axioms crtOp_identity
#print axioms crtOp_selection
