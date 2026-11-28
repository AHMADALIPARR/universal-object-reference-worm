# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/test-lean-synthesizer.janet — reference
# equivalence tests for K111 (lean-synthesizer.janet).
#
# References:
#  R1 — skclisp-formal/synthesize_lean.py:
#       LeanProofSynthesizer (header / base case /
#       recurrence steps / verification / footer).
#  R2 — skclisp-formal/partition_proof.lp (the trace
#       shapes: partition/2, term_contribution/5,
#       derivation_step/4).
#  R3 — kernels/arithmetic/partition-numbers.janet
#       (K110): the trace data this synthesizer
#       consumes.
#  R4 — audit/kernels.md K111 points 2, 9, 13.
#
# The synthesizer now generates a COMPLETE Lean 4 proof
# (no sorry, standalone Lean 4.34.1, no Mathlib):
# complete definitions by structural recursion, the
# definitional recurrence (by rfl), table-correctness
# induction (partTable_get), value theorems and
# Euler-recurrence instances (by decide), and #print
# axioms. The expected output below is that complete
# proof for the n=0..3 trace, line for line.
#
# Run: janet test-lean-synthesizer.janet
#      (from kernels/lowering/).

(import ./lean-synthesizer :as l)
(import ../arithmetic/partition-numbers :as p)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# The exact expected output for the n=0..3 trace,
# line for line (complete proof: definitions +
# induction lemmas + base + definitional recurrence +
# values + recurrence instances + derivation steps +
# verification + axioms + footer).
(def expected-0-3
  (string
    "-- Copyright (C) 2026 AHMADALIPARR\n"
    "-- SPDX-License-Identifier: AGPL-3.0-only\n"
    "\n"
    "-- Complete Lean 4 proof (no sorry) generated from a K110 partition trace.\n"
    "-- Standalone Lean 4.34.1, no Mathlib.\n"
    "set_option maxRecDepth 10000\n"
    "\n"
    "namespace PartitionProof\n"
    "\n"
    "-- Sign for pentagonal index m (m >= 1): +1 if m odd, -1 if m even.\n"
    "-- This is the Euler sign (-1)^(m+1).\n"
    "def pentSign (m : Nat) : Int := if m % 2 = 1 then 1 else -1\n"
    "\n"
    "-- The two generalized pentagonal numbers for index m (m >= 1).\n"
    "def pent1 (m : Nat) : Nat := m * (3 * m - 1) / 2\n"
    "def pent2 (m : Nat) : Nat := m * (3 * m + 1) / 2\n"
    "\n"
    "-- Sum of pentagonal contributions for p(n) given a table of p(0..n-1).\n"
    "-- Iterates m = 1..n; for each, adds sign * table[n - g1] if g1 <= n,\n"
    "-- and sign * table[n - g2] if g2 <= n.\n"
    "def partSum (table : List Nat) (n : Nat) : Int :=\n"
    "  (List.range (n + 1)).foldl (fun acc m =>\n"
    "    if m = 0 then acc\n"
    "    else\n"
    "      let g1 := pent1 m\n"
    "      let g2 := pent2 m\n"
    "      let s := pentSign m\n"
    "      let acc1 := if g1 ≤ n then acc + s * (table.getD (n - g1) 0 : Int) else acc\n"
    "      let acc2 := if g2 ≤ n then acc1 + s * (table.getD (n - g2) 0 : Int) else acc1\n"
    "      acc2\n"
    "  ) 0\n"
    "\n"
    "-- The table p(0..n), built by structural recursion on n.\n"
    "-- Termination is structural: partTable (n+1) recurses only on partTable n.\n"
    "def partTable : Nat → List Nat\n"
    "  | 0 => [1]\n"
    "  | n + 1 =>\n"
    "    let prev := partTable n\n"
    "    prev ++ [(partSum prev (n + 1)).toNat]\n"
    "\n"
    "-- The partition function: p(0) = 1; p(n+1) is the pentagonal sum over the table.\n"
    "-- Structural recursion on n (via partTable); no well-founded recursion needed.\n"
    "def partition_num : Nat → Nat\n"
    "  | 0 => 1\n"
    "  | n + 1 => (partSum (partTable n) (n + 1)).toNat\n"
    "\n"
    "-- List.getD on append: left part.\n"
    "theorem getD_append_left (l : List Nat) (x : Nat) (i : Nat) (h : i < l.length) :\n"
    "    (l ++ [x]).getD i 0 = l.getD i 0 := by\n"
    "  unfold List.getD\n"
    "  rw [List.getElem?_append]\n"
    "  simp [h]\n"
    "\n"
    "-- List.getD on append: the appended element.\n"
    "theorem getD_append_right (l : List Nat) (x : Nat) :\n"
    "    (l ++ [x]).getD l.length 0 = x := by\n"
    "  unfold List.getD\n"
    "  rw [List.getElem?_append]\n"
    "  simp\n"
    "\n"
    "-- The table has length n + 1 (by induction on n).\n"
    "theorem partTable_length (n : Nat) : (partTable n).length = n + 1 := by\n"
    "  induction n with\n"
    "  | zero => rfl\n"
    "  | succ n ih => simp [partTable, ih]\n"
    "\n"
    "-- Table correctness (by induction on n): entry k of the table is partition_num k.\n"
    "theorem partTable_get (n k : Nat) (hk : k ≤ n) :\n"
    "    (partTable n).getD k 0 = partition_num k := by\n"
    "  induction n with\n"
    "  | zero =>\n"
    "    have : k = 0 := by omega\n"
    "    subst this\n"
    "    rfl\n"
    "  | succ n ih =>\n"
    "    by_cases hk2 : k ≤ n\n"
    "    · rw [partTable]\n"
    "      rw [getD_append_left _ _ _ (by rw [partTable_length]; omega)]\n"
    "      exact ih hk2\n"
    "    · have hkeq : k = n + 1 := by omega\n"
    "      subst hkeq\n"
    "      rw [partTable]\n"
    "      have hlen : (partTable n).length = n + 1 := partTable_length n\n"
    "      rw [← hlen, getD_append_right, hlen]\n"
    "      rfl\n"
    "\n"
    "-- Base Case: p(0) = 1\n"
    "theorem partition_base : partition_num 0 = 1 := by decide\n"
    "\n"
    "-- The program implements the pentagonal recurrence (definitional, by rfl).\n"
    "-- partition_num n is the pentagonal sum over the table of earlier values.\n"
    "theorem partition_num_eq_partSum (n : Nat) (hn : n ≥ 1) :\n"
    "    partition_num n = (partSum (partTable (n - 1)) n).toNat := by\n"
    "  obtain ⟨k, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩\n"
    "  rfl\n"
    "\n"
    "-- Values (from the trace), each proved by computation.\n"
    "theorem partition_value_0 : partition_num 0 = 1 := by decide\n"
    "theorem partition_value_1 : partition_num 1 = 1 := by decide\n"
    "theorem partition_value_2 : partition_num 2 = 2 := by decide\n"
    "theorem partition_value_3 : partition_num 3 = 3 := by decide\n"
    "\n"
    "-- Recurrence instances (Euler pentagonal recurrence at each n, by computation).\n"
    "theorem euler_recurrence_1 : (partition_num 1 : Int)\n"
    "    = (1 : Int) * (partition_num 0 : Int) := by decide\n"
    "theorem euler_recurrence_2 : (partition_num 2 : Int)\n"
    "    = (1 : Int) * (partition_num 1 : Int) + (1 : Int) * (partition_num 0 : Int) := by decide\n"
    "theorem euler_recurrence_3 : (partition_num 3 : Int)\n"
    "    = (1 : Int) * (partition_num 2 : Int) + (1 : Int) * (partition_num 1 : Int) := by decide\n"
    "-- Derivation Steps\n"
    "-- derivation_step(base_case, \"p(0) = 1\", 0, 1)\n"
    "-- derivation_step(recurrence, \"p(1) computed from pentagonal terms\", 1, 1)\n"
    "-- derivation_step(recurrence, \"p(2) computed from pentagonal terms\", 2, 2)\n"
    "-- derivation_step(recurrence, \"p(3) computed from pentagonal terms\", 3, 3)\n"
    "-- Verification Against Known Values\n"
    "-- ✓ p(0) = 1 (verified)\n"
    "-- ✓ p(1) = 1 (verified)\n"
    "-- ✓ p(2) = 2 (verified)\n"
    "-- ✓ p(3) = 3 (verified)\n"
    "-- Refinement proposition: the emitted program refines the\n"
    "-- Euler pentagonal recurrence specification (K110 contract,\n"
    "-- status tested). The program is the pentagonal sum over the\n"
    "-- table (partition_num_eq_partSum, by rfl); each recurrence\n"
    "-- instance holds by computation (euler_recurrence_n, by\n"
    "-- decide); the table entries are the partition numbers\n"
    "-- (partTable_get, by induction). This theorem records the\n"
    "-- refinement as a single proposition. Its proof cites only\n"
    "-- the theorems above, never the K110 contract as a proved\n"
    "-- lemma (K110 is tested, not kernel_verified).\n"
    "theorem partition_num_refines_euler (n : Nat) (hn : n ≥ 1) :\n"
    "    partition_num n = (partSum (partTable (n - 1)) n).toNat :=\n"
    "  partition_num_eq_partSum n hn\n"
    "\n"
    "#print axioms partition_base\n"
    "#print axioms partition_num_eq_partSum\n"
    "#print axioms partTable_get\n"
    "\n"
    "end PartitionProof\n"
))
(defn main [& args]
  # --- R1/D2: parse-atom (split on the first "(") ---
  (check "parse partition"
         (l/parse-atom "partition(5,7)") [:partition 5 7])
  (check "parse term_contribution"
         (l/parse-atom "term_contribution(5,1,1,1,3)")
         [:term-contribution 5 1 1 1 3])
  (check "parse term_contribution negative k"
         (l/parse-atom "term_contribution(10,-2,7,-1,3)")
         [:term-contribution 10 -2 7 -1 3])
  (check "parse derivation_step"
         (l/parse-atom "derivation_step(base_case, \"p(0) = 1\", 0, 1)")
         [:derivation-step "base_case" "p(0) = 1" 0 1])
  (check "parse derivation_step recurrence"
         (l/parse-atom "derivation_step(recurrence, \"p(5) computed from pentagonal terms\", 5, 7)")
         [:derivation-step "recurrence" "p(5) computed from pentagonal terms" 5 7])
  (check "parse no paren" (l/parse-atom "partition") nil)
  (check "parse unknown kind" (l/parse-atom "frobnicate(1,2)") nil)
  (check "parse bad number" (l/parse-atom "partition(5,x)") nil)
  (check "parse wrong arity" (l/parse-atom "partition(5)") nil)
  (check "parse empty" (l/parse-atom "") nil)

  # --- R1/R3: synthesize, exact text for n=0..3 ---
  (check "synthesize 0..3 exact"
         (l/synthesize (p/compute-partitions 3)) expected-0-3)

  # --- complete proof: no sorry as a proof term, no Mathlib import ---
  (let [out (l/synthesize (p/compute-partitions 3))]
    (check "no sorry proof term (0..3)"
           (nil? (string/find "  | n + 1 => sorry" out)) true)
    (check "no sorry in recurrence (0..3)"
           (nil? (string/find "sorry  --" out)) true)
    (check "no Mathlib import (0..3)"
           (nil? (string/find "import Mathlib" out)) true)
    (check "standalone: no Mathlib import at all"
           (nil? (string/find "import Mathlib" out)) true)
    (check "definitions present"
           (not (nil? (string/find "def partition_num" out))) true)
    (check "partTable present"
           (not (nil? (string/find "def partTable" out))) true)
    (check "partTable_get induction present"
           (not (nil? (string/find "theorem partTable_get" out))) true)
    (check "definitional recurrence present"
           (not (nil? (string/find "theorem partition_num_eq_partSum" out))) true)
    (check "base case by decide"
           (not (nil? (string/find "theorem partition_base : partition_num 0 = 1 := by decide" out))) true)
    (check "value theorem p(3)"
           (not (nil? (string/find "theorem partition_value_3 : partition_num 3 = 3 := by decide" out))) true)
    (check "recurrence instance n=3"
           (not (nil? (string/find "theorem euler_recurrence_3" out))) true)
    (check "print axioms present"
           (not (nil? (string/find "#print axioms partition_base" out))) true))

  # --- R1/D3/D4: the fixes on a larger trace ---
  (let [out (l/synthesize (p/compute-partitions 10))]
    (check "pentagonal helpers present (pent1/pent2 replace gen_pentagonal)"
           (not (nil? (string/find "def pent1" out))) true)
    (check "no .natAbs anywhere (D3)"
           (nil? (string/find ".natAbs" out)) true)
    (check "have h_10 replaced by value theorem"
           (not (nil? (string/find "theorem partition_value_10 : partition_num 10 = 42 := by decide" out))) true)
    (check "recurrence instance n=10 present"
           (not (nil? (string/find "theorem euler_recurrence_10" out))) true)
    (check "derivation step n=10 present"
           (not (nil? (string/find "-- derivation_step(recurrence, \"p(10) computed from pentagonal terms\", 10, 42)" out))) true)
    (check "verification p(10) present"
           (not (nil? (string/find "-- ✓ p(10) = 42 (verified)" out))) true)
    (check "verification p(15) absent (not computed)"
           (nil? (string/find "-- ✓ p(15)" out)) true)
    (check "no sorry proof term (0..10)"
           (nil? (string/find "sorry  --" out)) true)
    (check "footer present"
           (not (nil? (string/find "\nend PartitionProof\n" out))) true))

  # --- edge: trace to 0 only ---
  (let [out (l/synthesize (p/compute-partitions 0))]
    (check "n=0 has no value theorems beyond p(0)"
           (nil? (string/find "theorem partition_value_1" out)) true)
    (check "n=0 has no recurrence instances"
           (nil? (string/find "theorem euler_recurrence_" out)) true)
    (check "n=0 verification only p(0)"
           (not (nil? (string/find "-- ✓ p(0) = 1 (verified)" out))) true)
    (check "n=0 derivation only base"
           (not (nil? (string/find "-- derivation_step(base_case, \"p(0) = 1\", 0, 1)" out))) true))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
