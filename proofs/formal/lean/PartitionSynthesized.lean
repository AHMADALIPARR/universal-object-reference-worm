-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

-- Complete Lean 4 proof (no sorry) generated from a K110 partition trace.
-- Standalone Lean 4.34.1, no Mathlib.
set_option maxRecDepth 10000

namespace PartitionProof

-- Sign for pentagonal index m (m >= 1): +1 if m odd, -1 if m even.
-- This is the Euler sign (-1)^(m+1).
def pentSign (m : Nat) : Int := if m % 2 = 1 then 1 else -1

-- The two generalized pentagonal numbers for index m (m >= 1).
def pent1 (m : Nat) : Nat := m * (3 * m - 1) / 2
def pent2 (m : Nat) : Nat := m * (3 * m + 1) / 2

-- Sum of pentagonal contributions for p(n) given a table of p(0..n-1).
-- Iterates m = 1..n; for each, adds sign * table[n - g1] if g1 <= n,
-- and sign * table[n - g2] if g2 <= n.
def partSum (table : List Nat) (n : Nat) : Int :=
  (List.range (n + 1)).foldl (fun acc m =>
    if m = 0 then acc
    else
      let g1 := pent1 m
      let g2 := pent2 m
      let s := pentSign m
      let acc1 := if g1 ≤ n then acc + s * (table.getD (n - g1) 0 : Int) else acc
      let acc2 := if g2 ≤ n then acc1 + s * (table.getD (n - g2) 0 : Int) else acc1
      acc2
  ) 0

-- The table p(0..n), built by structural recursion on n.
-- Termination is structural: partTable (n+1) recurses only on partTable n.
def partTable : Nat → List Nat
  | 0 => [1]
  | n + 1 =>
    let prev := partTable n
    prev ++ [(partSum prev (n + 1)).toNat]

-- The partition function: p(0) = 1; p(n+1) is the pentagonal sum over the table.
-- Structural recursion on n (via partTable); no well-founded recursion needed.
def partition_num : Nat → Nat
  | 0 => 1
  | n + 1 => (partSum (partTable n) (n + 1)).toNat

-- List.getD on append: left part.
theorem getD_append_left (l : List Nat) (x : Nat) (i : Nat) (h : i < l.length) :
    (l ++ [x]).getD i 0 = l.getD i 0 := by
  unfold List.getD
  rw [List.getElem?_append]
  simp [h]

-- List.getD on append: the appended element.
theorem getD_append_right (l : List Nat) (x : Nat) :
    (l ++ [x]).getD l.length 0 = x := by
  unfold List.getD
  rw [List.getElem?_append]
  simp

-- The table has length n + 1 (by induction on n).
theorem partTable_length (n : Nat) : (partTable n).length = n + 1 := by
  induction n with
  | zero => rfl
  | succ n ih => simp [partTable, ih]

-- Table correctness (by induction on n): entry k of the table is partition_num k.
theorem partTable_get (n k : Nat) (hk : k ≤ n) :
    (partTable n).getD k 0 = partition_num k := by
  induction n with
  | zero =>
    have : k = 0 := by omega
    subst this
    rfl
  | succ n ih =>
    by_cases hk2 : k ≤ n
    · rw [partTable]
      rw [getD_append_left _ _ _ (by rw [partTable_length]; omega)]
      exact ih hk2
    · have hkeq : k = n + 1 := by omega
      subst hkeq
      rw [partTable]
      have hlen : (partTable n).length = n + 1 := partTable_length n
      rw [← hlen, getD_append_right, hlen]
      rfl

-- Base Case: p(0) = 1
theorem partition_base : partition_num 0 = 1 := by decide

-- The program implements the pentagonal recurrence (definitional, by rfl).
-- partition_num n is the pentagonal sum over the table of earlier values.
theorem partition_num_eq_partSum (n : Nat) (hn : n ≥ 1) :
    partition_num n = (partSum (partTable (n - 1)) n).toNat := by
  obtain ⟨k, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩
  rfl

-- Values (from the trace), each proved by computation.
theorem partition_value_0 : partition_num 0 = 1 := by decide
theorem partition_value_1 : partition_num 1 = 1 := by decide
theorem partition_value_2 : partition_num 2 = 2 := by decide
theorem partition_value_3 : partition_num 3 = 3 := by decide
theorem partition_value_4 : partition_num 4 = 5 := by decide
theorem partition_value_5 : partition_num 5 = 7 := by decide
theorem partition_value_6 : partition_num 6 = 11 := by decide
theorem partition_value_7 : partition_num 7 = 15 := by decide
theorem partition_value_8 : partition_num 8 = 22 := by decide
theorem partition_value_9 : partition_num 9 = 30 := by decide
theorem partition_value_10 : partition_num 10 = 42 := by decide

-- Recurrence instances (Euler pentagonal recurrence at each n, by computation).
theorem euler_recurrence_1 : (partition_num 1 : Int)
    = (1 : Int) * (partition_num 0 : Int) := by decide
theorem euler_recurrence_2 : (partition_num 2 : Int)
    = (1 : Int) * (partition_num 1 : Int) + (1 : Int) * (partition_num 0 : Int) := by decide
theorem euler_recurrence_3 : (partition_num 3 : Int)
    = (1 : Int) * (partition_num 2 : Int) + (1 : Int) * (partition_num 1 : Int) := by decide
theorem euler_recurrence_4 : (partition_num 4 : Int)
    = (1 : Int) * (partition_num 3 : Int) + (1 : Int) * (partition_num 2 : Int) := by decide
theorem euler_recurrence_5 : (partition_num 5 : Int)
    = (1 : Int) * (partition_num 4 : Int) + (1 : Int) * (partition_num 3 : Int) + (-1 : Int) * (partition_num 0 : Int) := by decide
theorem euler_recurrence_6 : (partition_num 6 : Int)
    = (1 : Int) * (partition_num 5 : Int) + (1 : Int) * (partition_num 4 : Int) + (-1 : Int) * (partition_num 1 : Int) := by decide
theorem euler_recurrence_7 : (partition_num 7 : Int)
    = (1 : Int) * (partition_num 6 : Int) + (1 : Int) * (partition_num 5 : Int) + (-1 : Int) * (partition_num 2 : Int) + (-1 : Int) * (partition_num 0 : Int) := by decide
theorem euler_recurrence_8 : (partition_num 8 : Int)
    = (1 : Int) * (partition_num 7 : Int) + (1 : Int) * (partition_num 6 : Int) + (-1 : Int) * (partition_num 3 : Int) + (-1 : Int) * (partition_num 1 : Int) := by decide
theorem euler_recurrence_9 : (partition_num 9 : Int)
    = (1 : Int) * (partition_num 8 : Int) + (1 : Int) * (partition_num 7 : Int) + (-1 : Int) * (partition_num 4 : Int) + (-1 : Int) * (partition_num 2 : Int) := by decide
theorem euler_recurrence_10 : (partition_num 10 : Int)
    = (1 : Int) * (partition_num 9 : Int) + (1 : Int) * (partition_num 8 : Int) + (-1 : Int) * (partition_num 5 : Int) + (-1 : Int) * (partition_num 3 : Int) := by decide
-- Derivation Steps
-- derivation_step(base_case, "p(0) = 1", 0, 1)
-- derivation_step(recurrence, "p(1) computed from pentagonal terms", 1, 1)
-- derivation_step(recurrence, "p(2) computed from pentagonal terms", 2, 2)
-- derivation_step(recurrence, "p(3) computed from pentagonal terms", 3, 3)
-- derivation_step(recurrence, "p(4) computed from pentagonal terms", 4, 5)
-- derivation_step(recurrence, "p(5) computed from pentagonal terms", 5, 7)
-- derivation_step(recurrence, "p(6) computed from pentagonal terms", 6, 11)
-- derivation_step(recurrence, "p(7) computed from pentagonal terms", 7, 15)
-- derivation_step(recurrence, "p(8) computed from pentagonal terms", 8, 22)
-- derivation_step(recurrence, "p(9) computed from pentagonal terms", 9, 30)
-- derivation_step(recurrence, "p(10) computed from pentagonal terms", 10, 42)
-- Verification Against Known Values
-- ✓ p(0) = 1 (verified)
-- ✓ p(1) = 1 (verified)
-- ✓ p(2) = 2 (verified)
-- ✓ p(3) = 3 (verified)
-- ✓ p(4) = 5 (verified)
-- ✓ p(5) = 7 (verified)
-- ✓ p(6) = 11 (verified)
-- ✓ p(7) = 15 (verified)
-- ✓ p(8) = 22 (verified)
-- ✓ p(9) = 30 (verified)
-- ✓ p(10) = 42 (verified)
#print axioms partition_base
#print axioms partition_num_eq_partSum
#print axioms partTable_get

end PartitionProof
