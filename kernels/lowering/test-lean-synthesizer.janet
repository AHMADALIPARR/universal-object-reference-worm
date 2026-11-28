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
# line for line (header + base + fixed recurrence
# statement + have steps + derivation steps +
# verification + footer).
(def expected-0-3
  (string
    "import Mathlib.Data.Nat.Basic\n"
    "import Mathlib.Data.Finset.Basic\n"
    "import Mathlib.Tactic.Omega\n"
    "import Mathlib.Algebra.BigOperators.Basic\n"
    "\n"
    "namespace PartitionProof\n"
    "\n"
    "-- Partition function definition\n"
    "def partition_num : ℕ → ℕ\n"
    "  | 0 => 1\n"
    "  | n + 1 => sorry  -- Will be defined by recurrence\n"
    "\n"
    "-- Generalized pentagonal numbers: g_k = k(3k-1)/2\n"
    "def gen_pentagonal (k : ℤ) : ℤ :=\n"
    "  if k = 0 then 0 else k * (3 * k - 1) / 2\n"
    "\n"
    "-- Sign function: (-1)^(k-1)\n"
    "def sign_pentagonal (k : ℤ) : ℤ :=\n"
    "  if k = 0 then 0 else if (k - 1) % 2 = 0 then 1 else -1\n"
    "\n"
    "-- Base Case: p(0) = 1\n"
    "theorem partition_base : partition_num 0 = 1 := by\n"
    "  unfold partition_num\n"
    "  rfl\n"
    "\n"
    "-- Recurrence Steps\n"
    "theorem euler_pentagonal_recurrence (n : ℕ) (hn : n ≥ 1) :\n"
    "    (partition_num n : ℤ) = ∑ k in Finset.range 100,\n"
    "      if k = 0 ∨ gen_pentagonal k > (n : ℤ) then 0\n"
    "      else ((-1 : ℤ) ^ (k - 1)) * (partition_num (((n : ℤ) - gen_pentagonal k).toNat) : ℤ) := by\n"
    "  intro n hn\n"
    "\n"
    "  have h_1 : partition_num 1 = 1 := by\n"
    "    -- Sum of pentagonal terms for p(1)\n"
    "    -- Term k=1: g_k=1, sign=+, p(0)=1\n"
    "    sorry  -- Sum = 1\n"
    "\n"
    "  have h_2 : partition_num 2 = 2 := by\n"
    "    -- Sum of pentagonal terms for p(2)\n"
    "    -- Term k=1: g_k=1, sign=+, p(1)=1\n"
    "    -- Term k=-1: g_k=2, sign=+, p(0)=1\n"
    "    sorry  -- Sum = 2\n"
    "\n"
    "  have h_3 : partition_num 3 = 3 := by\n"
    "    -- Sum of pentagonal terms for p(3)\n"
    "    -- Term k=1: g_k=1, sign=+, p(2)=2\n"
    "    -- Term k=-1: g_k=2, sign=+, p(1)=1\n"
    "    sorry  -- Sum = 3\n"
    "\n"
    "  sorry  -- Final proof by induction\n"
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
    "end PartitionProof\n"))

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

  # --- R1/D3/D4: the fixes on a larger trace ---
  (let [out (l/synthesize (p/compute-partitions 10))]
    (check "fixed statement guards g_k <= n"
           (not (nil? (string/find "gen_pentagonal k > (n : ℤ)" out))) true)
    (check "fixed statement keeps sign as Z"
           (not (nil? (string/find "((-1 : ℤ) ^ (k - 1)) * (partition_num" out))) true)
    (check "no .natAbs anywhere (D3)"
           (nil? (string/find ".natAbs" out)) true)
    (check "have h_10 present"
           (not (nil? (string/find "  have h_10 : partition_num 10 = 42 := by" out))) true)
    (check "term comment n=10"
           (not (nil? (string/find "    -- Term k=-2: g_k=7, sign=-, p(3)=3" out))) true)
    (check "derivation step n=10 present"
           (not (nil? (string/find "-- derivation_step(recurrence, \"p(10) computed from pentagonal terms\", 10, 42)" out))) true)
    (check "verification p(10) present"
           (not (nil? (string/find "-- ✓ p(10) = 42 (verified)" out))) true)
    (check "verification p(15) absent (not computed)"
           (nil? (string/find "-- ✓ p(15)" out)) true)
    (check "sketch labelled by sorry"
           (not (nil? (string/find "sorry  -- Final proof by induction" out))) true)
    (check "footer present"
           (not (nil? (string/find "\nend PartitionProof\n" out))) true))

  # --- edge: trace to 0 only ---
  (let [out (l/synthesize (p/compute-partitions 0))]
    (check "n=0 has no have lines"
           (nil? (string/find "have h_" out)) true)
    (check "n=0 verification only p(0)"
           (not (nil? (string/find "-- ✓ p(0) = 1 (verified)" out))) true)
    (check "n=0 derivation only base"
           (not (nil? (string/find "-- derivation_step(base_case, \"p(0) = 1\", 0, 1)" out))) true))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
