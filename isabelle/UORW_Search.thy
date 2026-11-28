(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Search
  imports Main "HOL.Real"
begin

text \<open>
Spectral search invariants.

This theory formalizes the search in kernels/runtime/graph.janet
(@{text "search"}), against the shared specification
(audit/formal-spec.md):

  \<^item> The candidate set is FIXED: the 16 candidates ZM-01..ZM-16 from
    the OWL. The search generates no new candidates and discovers none;
    it only re-ranks. Every survivor at every epoch is a member of the
    original 16.
  \<^item> The score is @{text "score(c) = F_c - 0.5 * (|dGamma| + |dPhase|)"}
    with @{text "lambda = 0.5"}.
  \<^item> One epoch: perturb survivors by a deterministic offset, take one
    gradient-ascent step (@{text "eta = 0.1 / (1 + e)"}), then contract by
    dropping survivors below the median score of the current epoch.
  \<^item> The search terminates after the bounded epoch count (12 by
    default): the epoch loop is a bounded iteration, not an unbounded
    fixpoint.

Candidates are modelled as the naturals 0..15. The score components
(fitness, gamma deviation, phase deviation) are parameters, so the
score definition and the gradient-step bound hold for any candidate
data. The epoch threshold is the median score of the current epoch;
the median's order statistics (that it splits the set) are not proved
here, only the contraction rule that uses it.

Shared specification identifiers: @{text "UORW-SPECTRAL-001"},
@{text "UORW-SPECTRAL-002"}, @{text "UORW-SPECTRAL-003"},
@{text "UORW-SPECTRAL-004"}. Convergence to a global optimum is NOT
claimed: only the properties justified by the actual objective and
algorithm are proved.
\<close>

section \<open>Candidate set and score\<close>

text \<open>UORW-SPECTRAL-001 (fixed set): the 16 candidates, as the naturals
0..15.\<close>

definition candidates :: "nat set" where
  "candidates = {0..<16}"

lemma candidates_card: "card candidates = 16"
  by (simp add: candidates_def)

text \<open>UORW-SPECTRAL-003 (score definition): the score is
@{text "F_c - 0.5 * (|dGamma| + |dPhase|)"}.\<close>

definition score :: "(nat \<Rightarrow> real) \<Rightarrow> (nat \<Rightarrow> real) \<Rightarrow> (nat \<Rightarrow> real) \<Rightarrow> nat \<Rightarrow> real" where
  "score F dG dP c \<equiv> F c - 0.5 * (abs (dG c) + abs (dP c))"

lemma score_eq:
  "score F dG dP c = F c - 0.5 * (abs (dG c) + abs (dP c))"
  by (simp add: score_def)

section \<open>Gradient step\<close>

text \<open>One gradient-ascent step on a deviation: move toward the seed by
@{text "eta * lambda * sign(d)"} with @{text "lambda = 0.5"}. The step
moves the deviation by at most @{text "eta * 0.5"}, so the distance from
the seed grows by at most @{text "eta * 0.5"} --- it never jumps beyond
the perturbation bound. This is the distance property of
UORW-SPECTRAL-003.\<close>

definition gstep :: "real \<Rightarrow> real \<Rightarrow> real" where
  "gstep \<eta> d \<equiv> d - \<eta> * 0.5 * sgn d"

lemma gstep_bound:
  assumes "\<eta> \<ge> 0"
  shows "abs (gstep \<eta> d) \<le> abs d + \<eta> * 0.5"
proof -
  have tri: "abs (d - \<eta> * 0.5 * sgn d) \<le> abs d + abs (\<eta> * 0.5 * sgn d)"
    by (rule abs_triangle_ineq4)
  have sgn_le: "abs (\<eta> * 0.5 * sgn d) \<le> \<eta> * 0.5"
  proof -
    have h1: "abs (\<eta> * 0.5 * sgn d) = abs (\<eta> * 0.5) * abs (sgn d)"
      by (simp add: abs_mult)
    have h2: "abs (\<eta> * 0.5) = \<eta> * 0.5" using assms by simp
    have h3: "abs (sgn d) \<le> 1" by simp
    have h4: "abs (\<eta> * 0.5) * abs (sgn d) \<le> \<eta> * 0.5 * 1"
    proof (rule mult_mono)
      show "abs (\<eta> * 0.5) \<le> \<eta> * 0.5" using h2 by simp
      show "abs (sgn d) \<le> 1" using h3 by simp
      show "0 \<le> \<eta> * 0.5" using assms by simp
      show "0 \<le> abs (sgn d)" by simp
    qed
    show ?thesis using h1 h2 h4 by simp
  qed
  show ?thesis using tri sgn_le by (simp add: gstep_def)
qed

text \<open>The step size at epoch @{text "e"} is @{text "eta = 0.1 / (1 + e)"},
so the per-epoch move is at most @{text "0.05 / (1 + e)"}, hence at most
0.05.\<close>

lemma eta_bound:
  assumes "(e :: real) \<ge> 0"
  shows "0.1 / (1 + e) * 0.5 \<le> 0.05"
proof -
  have hpos: "1 + e > 0" using assms by simp
  have h1: "0.1 / (1 + e) * 0.5 = 0.05 / (1 + e)"
  proof -
    have a1: "0.1 / (1 + e) * 0.5 = inverse (1 + e) * (0.1 * 0.5)"
      by (simp only: divide_inverse mult.assoc mult.left_commute)
    have a2: "(0.1 :: real) * 0.5 = 0.05" by simp
    have a3: "inverse (1 + e) * 0.05 = 0.05 * inverse (1 + e)" by (rule mult.commute)
    have a4: "0.05 / (1 + e) = 0.05 * inverse (1 + e)" by (simp only: divide_inverse)
    show ?thesis by (simp only: a1 a2 a3 a4)
  qed
  have h2: "0.05 / (1 + e) \<le> 0.05"
  proof -
    have h1e: "1 \<le> 1 + e" using assms by arith
    have hle: "0.05 / (1 + e) \<le> 0.05 / 1"
    proof (rule divide_left_mono)
      show "1 \<le> 1 + e" using h1e by simp
      show "(0::real) \<le> 0.05" by simp
      show "0 < (1 + e) * 1" using hpos by simp
    qed
    have h01: "(0.05::real) / 1 = 0.05" by simp
    show ?thesis
    proof (rule order_trans)
      show "0.05 / (1 + e) \<le> 0.05 / 1" by (rule hle)
      show "(0.05::real) / 1 \<le> 0.05" by simp
    qed
  qed
  show ?thesis using h1 h2 by simp
qed

section \<open>Epoch and search\<close>

text \<open>The median score of the current epoch's survivors, as the middle
element of the sorted score list. The epoch keeps exactly the survivors
whose score is at or above this median.\<close>

definition scores_sorted :: "(nat \<Rightarrow> real) \<Rightarrow> nat set \<Rightarrow> real list" where
  "scores_sorted sc S \<equiv> sort (map sc (sorted_list_of_set S))"

definition median_threshold :: "(nat \<Rightarrow> real) \<Rightarrow> nat set \<Rightarrow> real" where
  "median_threshold sc S \<equiv>
     (if S = {} then 0
      else scores_sorted sc S ! (length (scores_sorted sc S) div 2))"

text \<open>One epoch: contract by dropping survivors below the median score
of the current epoch. The perturbation and gradient step change the
scores between epochs; the contraction itself is a subset operation.\<close>

definition epoch :: "(nat \<Rightarrow> real) \<Rightarrow> nat set \<Rightarrow> nat set" where
  "epoch sc S \<equiv> {c \<in> S. sc c \<ge> median_threshold sc S}"

lemma epoch_subset: "epoch sc S \<subseteq> S"
  by (simp add: epoch_def)

text \<open>The search is a bounded recursion on the epoch count: it runs
exactly @{text "e"} epochs, no more. This is UORW-SPECTRAL-004's
bounded iteration.\<close>

fun search_n :: "(nat \<Rightarrow> real) \<Rightarrow> nat \<Rightarrow> nat set \<Rightarrow> nat set" where
  "search_n sc 0 S = S"
| "search_n sc (Suc e) S = epoch sc (search_n sc e S)"

lemma search_n_subset: "search_n sc e S \<subseteq> S"
proof (induction e arbitrary: S)
  case 0
  then show ?case by simp
next
  case (Suc e)
  have "search_n sc (Suc e) S = epoch sc (search_n sc e S)" by simp
  also have "epoch sc (search_n sc e S) \<subseteq> search_n sc e S"
    by (simp add: epoch_subset)
  also have "search_n sc e S \<subseteq> S" using Suc.IH by simp
  finally show ?case .
qed

text \<open>UORW-SPECTRAL-001: every survivor at every epoch is a member of
the original 16. The search only re-ranks; it never adds a candidate.\<close>

lemma search_fixed_set:
  "search_n sc e candidates \<subseteq> candidates"
  by (simp add: search_n_subset)

text \<open>UORW-SPECTRAL-002: the survivor set after an epoch is a subset of
the survivor set before it (monotone decreasing contraction). Adding
one more epoch can only shrink the survivor set, never grow it.\<close>

lemma search_monotone_epoch:
  "search_n sc (Suc e) S \<subseteq> search_n sc e S"
  by (simp add: epoch_subset)

text \<open>UORW-SPECTRAL-004: the search terminates after the bounded epoch
count (12 by default). The 12-epoch search is a primitive recursion on
the epoch count, so it always returns a result within the bound; the
result is a subset of the initial candidates.\<close>

lemma search12_fixed_set:
  "search_n sc 12 candidates \<subseteq> candidates"
  by (simp add: search_n_subset)

lemma search12_subset: "search_n sc 12 S \<subseteq> S"
  by (simp add: search_n_subset)

end
