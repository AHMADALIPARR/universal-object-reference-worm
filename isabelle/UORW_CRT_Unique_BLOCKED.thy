(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* BLOCKED -- INCOMPLETE PROOF ATTEMPT, NOT VERIFIED. DO NOT USE AS EVIDENCE.
   Checkpoint of the n-ary CRT uniqueness attempt (crt_fun_unique), stopped
   by operator order 2026-11-29 18:06 PST. This lemma does NOT compile:
   the last verified error was at the hagree_tail step (bogus h1:
   "x mod prod_list ms = x mod ms!i", mathematically false; the correct
   lemma is mod_mod_cancel). A mod_mod_cancel fix was applied to the probe
   file but its build was interrupted before verification, so it is
   UNVERIFIED. Downstream steps (IH application via blast, crt_two_unique
   combination) were never reached. The verified n-ary CRT existence
   (crt_fun, crt_list) is on main at 68fbc74. This file is NOT wired into
   isabelle/ROOT and does not affect the session build. *)

lemma crt_fun_unique:
  fixes ms :: "int list" and x y :: int
  shows "(\<forall>m \<in> set ms. 1 < m) \<longrightarrow> (\<forall>x \<in> set ms. \<forall>y \<in> set ms. x \<noteq> y \<longrightarrow> coprime x y)
    \<longrightarrow> distinct ms \<longrightarrow> 0 \<le> x \<longrightarrow> x < prod_list ms \<longrightarrow> 0 \<le> y \<longrightarrow> y < prod_list ms
    \<longrightarrow> (\<forall>i < length ms. x mod ms!i = y mod ms!i) \<longrightarrow> x = y"
proof (induction ms arbitrary: x y)
  case Nil
  show ?case
  proof (intro impI)
    assume hpos: "\<forall>m \<in> set []. 1 < m"
    assume hcop: "\<forall>x \<in> set []. \<forall>y \<in> set []. x \<noteq> y \<longrightarrow> coprime x y"
    assume hdist: "distinct []"
    assume hx0: "0 \<le> x"
    assume hxlt: "x < prod_list []"
    assume hy0: "0 \<le> y"
    assume hylt: "y < prod_list []"
    assume hagree: "\<forall>i < length []. x mod []!i = y mod []!i"
    have h1: "x < 1" using hxlt by simp
    have h2: "y < 1" using hylt by simp
    show "x = y" using hx0 h1 hy0 h2 by presburger
  qed
next
  case (Cons a ms)
  show ?case
  proof (intro impI)
    assume hpos': "\<forall>m \<in> set (a # ms). 1 < m"
    assume hcop': "\<forall>x \<in> set (a # ms). \<forall>y \<in> set (a # ms). x \<noteq> y \<longrightarrow> coprime x y"
    assume hdist': "distinct (a # ms)"
    assume hx0: "0 \<le> x"
    assume hxlt: "x < prod_list (a # ms)"
    assume hy0: "0 \<le> y"
    assume hylt: "y < prod_list (a # ms)"
    assume hagree: "\<forall>i < length (a # ms). x mod (a # ms)!i = y mod (a # ms)!i"
    have ha0: "1 < a" using hpos' by simp
    have hpos_ms: "\<forall>m \<in> set ms. 1 < m" using hpos' by simp
    have hcop_ms: "\<forall>x \<in> set ms. \<forall>y \<in> set ms. x \<noteq> y \<longrightarrow> coprime x y"
      using hcop' by simp
    have hdist_ms: "distinct ms" using hdist' by simp
    have hpos0: "\<forall>m \<in> set ms. 0 < m"
    proof (rule ballI)
      fix k
      assume hk: "k \<in> set ms"
      have h1k: "1 < k" by (simp add: hpos_ms hk)
      show "0 < k" using h1k by presburger
    qed
    have hP: "0 < prod_list ms" by (simp add: prod_list_pos_int hpos0)
    have hprod: "prod_list (a # ms) = prod_list ms * a" by simp
    have hxltP: "x < prod_list ms * a" using hxlt hprod by presburger
    have hyltP: "y < prod_list ms * a" using hylt hprod by presburger
    have hxmodP0: "0 \<le> x mod prod_list ms" by (simp add: hx0 hP)
    have hxmodPlt: "x mod prod_list ms < prod_list ms" by (simp add: hx0 hP)
    have hymodP0: "0 \<le> y mod prod_list ms" by (simp add: hy0 hP)
    have hymodPlt: "y mod prod_list ms < prod_list ms" by (simp add: hy0 hP)
    have hagree_tail: "\<forall>i < length ms. (x mod prod_list ms) mod ms!i = (y mod prod_list ms) mod ms!i"
    proof (rule allI)
      fix i
      show "i < length ms \<longrightarrow> (x mod prod_list ms) mod ms!i = (y mod prod_list ms) mod ms!i"
      proof (rule impI)
        assume hi: "i < length ms"
        have hi': "Suc i < length (a # ms)" using hi by simp
        have hag: "x mod (a # ms)!(Suc i) = y mod (a # ms)!(Suc i)" using hagree hi' by blast
        have hdvd: "ms!i dvd prod_list ms" by (rule prod_list_dvd; simp add: hi)
        show "(x mod prod_list ms) mod ms!i = (y mod prod_list ms) mod ms!i"
          by (simp add: mod_mod_cancel[OF hdvd] hag)
      qed
    qed
    have hmodP_eq: "x mod prod_list ms = y mod prod_list ms"
      using Cons.IH hpos_ms hcop_ms hdist_ms hxmodP0 hxmodPlt hymodP0 hymodPlt hagree_tail by blast
    have hagree0: "x mod a = y mod a" using hagree by simp
    have hgcd: "gcd (prod_list ms) a = 1"
    proof -
      have hcop_all: "\<forall>m \<in> set ms. coprime m a"
      proof (rule ballI)
        fix m
        assume hm: "m \<in> set ms"
        have hna: "a \<notin> set ms" using hdist' by simp
        have hma: "m \<noteq> a" using hm hna by blast
        show "coprime m a" by (simp add: hcop' hm hma)
      qed
      have hcopPa: "coprime (prod_list ms) a" by (rule prod_list_coprime_left; simp add: hcop_all)
      show "gcd (prod_list ms) a = 1" using hcopPa by (simp add: coprime_iff_gcd_eq_1)
    qed
    show "x = y" by (rule crt_two_unique; simp add: hP ha0 hgcd hx0 hxltP hy0 hyltP hmodP_eq hagree0)
  qed
qed
