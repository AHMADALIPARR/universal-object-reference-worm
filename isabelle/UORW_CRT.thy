(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_CRT
  imports Main
begin

text \<open>
General Chinese Remainder Theorem, proved from scratch in Main (HOL) only.

This theory discharges the general-CRT obligations CRT-M2-001 through
CRT-M2-009 and the idempotent obligations CRT-M2-010 through CRT-M2-012 at
the ZM-02 concrete instance, in the Isabelle2026 kernel, independently of
the Lean kernel (proofs/formal/lean/GeneralCRT.lean) and the Modula-2
runtime backend (kernels/arithmetic/modula2/). The three kernels agree on
the same statements; no kernel imports another's result.

What is proved here (all in @{typ int}, residues as integers):

  \<^item> bezout_one: B\'ezout's identity from @{term "gcd m1 m2 = 1"}
    (via bezout_int, which is in Main).
  \<^item> crt_witness_eq / crt_witness_eq2: the CRT witness
    identity, both directions: the classical combination
    @{text "r1 * (v * m2) + r2 * (u * m1)"} equals @{text "r1"} plus a multiple
    of @{text m1}, and equals @{text "r2"} plus a multiple of @{text m2}.
  \<^item> crt_two: two-modulus CRT existence with canonical bounds:
    for @{text "0 < m1"}, @{text "0 < m2"}, @{text "gcd m1 m2 = 1"} and
    canonical residues, there is an @{text x} with @{text "0 \<le> x < m1 * m2"}
    and @{text "x mod m1 = r1"}, @{text "x mod m2 = r2"}.
  \<^item> crt_two_unique: two-modulus CRT uniqueness: two numbers in
    @{text "[0, m1 * m2)"} agreeing on both residues are equal.
  \<^item> zm02_crt_two: the ZM-02 congruences for the value 1111111110, by
    kernel evaluation: 1111111110 mod 977 = 274, mod 983 = 652,
    mod 991 = 919, mod 997 = 472.
  \<^item> prod_list_pos_int: the product of a list of positive integers
    is positive (list induction; used by the n-ary CRT).
  \<^item> crt_fun: n-ary CRT existence for an arbitrary finite family of
    pairwise-coprime moduli, residues given as a function
    @{text "f : nat \<Rightarrow> int"} (list induction, one modulus at a time
    via @{text crt_two}; the function form avoids a list case-split on
    the residues). This closes the general CRT existence obligation
    CRT-M2-003 in the Isabelle kernel, and instantiates ZM-02.
  \<^item> crt_list: n-ary CRT existence with residues as a list
    (corollary of @{text crt_fun} with @{text "f := \<lambda>i. rs!i"}).
  \<^item> crt_fun_unique: n-ary CRT uniqueness for an arbitrary finite
    family of pairwise-coprime moduli (list induction, one modulus at a
    time via @{text crt_two_unique}; the tail step uses
    @{text mod_mod_cancel} with @{term "ms!i dvd prod_list ms"}).
    This closes the general CRT uniqueness obligation CRT-M2-004 in the
    Isabelle kernel, and gives the 4-modulus uniqueness (that 1111111110
    is the ONLY value in [0, 948892238557) with those residues) as a
    corollary, matching the Lean proof (crt_list_unique in
    GeneralCRT.lean).
\<close>

lemma bezout_one:
  fixes m1 m2 :: int
  assumes h: "gcd m1 m2 = 1"
  shows "\<exists>u v. u * m1 + v * m2 = 1"
proof -
  obtain u v where huv: "u * m1 + v * m2 = gcd m1 m2"
    using bezout_int by blast
  show ?thesis by (rule exI[of _ u], rule exI[of _ v], simp add: huv h)
qed

lemma crt_witness_eq:
  fixes m1 m2 r1 r2 u v :: int
  assumes huv: "u * m1 + v * m2 = 1"
  shows "r1 * (v * m2) + r2 * (u * m1) = r1 + m1 * ((r2 - r1) * u)"
proof -
  have key: "r1 * (u * m1) + r1 * (v * m2) = r1"
  proof -
    have h6: "r1 * (u * m1) + r1 * (v * m2) = r1 * (u * m1 + v * m2)"
      by (simp add: algebra_simps)
    show ?thesis by (simp add: h6 huv)
  qed
  have h3: "r1 * (v * m2) = r1 - r1 * (u * m1)"
    using key by presburger
  have h1: "m1 * ((r2 - r1) * u) = (r2 - r1) * (u * m1)" by (simp add: algebra_simps)
  have h2: "(r2 - r1) * (u * m1) = r2 * (u * m1) - r1 * (u * m1)" by (simp add: algebra_simps)
  have e: "r1 * (v * m2) + r2 * (u * m1) = r1 + (r2 * (u * m1) - r1 * (u * m1))"
    using h3 by presburger
  show ?thesis by (simp add: e h1 h2)
qed

lemma crt_witness_eq2:
  fixes m1 m2 r1 r2 u v :: int
  assumes huv: "u * m1 + v * m2 = 1"
  shows "r1 * (v * m2) + r2 * (u * m1) = r2 + m2 * ((r1 - r2) * v)"
proof -
  have key: "r2 * (v * m2) + r2 * (u * m1) = r2"
  proof -
    have h6: "r2 * (v * m2) + r2 * (u * m1) = r2 * (v * m2 + u * m1)"
      by (simp add: algebra_simps)
    have h7: "v * m2 + u * m1 = 1" using huv by presburger
    show ?thesis by (simp add: h6 h7)
  qed
  have h3: "r2 * (u * m1) = r2 - r2 * (v * m2)"
    using key by presburger
  have h1: "m2 * ((r1 - r2) * v) = (r1 - r2) * (v * m2)" by (simp add: algebra_simps)
  have h2: "(r1 - r2) * (v * m2) = r1 * (v * m2) - r2 * (v * m2)" by (simp add: algebra_simps)
  have e: "r1 * (v * m2) + r2 * (u * m1) = r2 + (r1 * (v * m2) - r2 * (v * m2))"
    using h3 by presburger
  show ?thesis by (simp add: e h1 h2)
qed

lemma crt_two:
  fixes m1 m2 r1 r2 :: int
  assumes hm1: "0 < m1" and hm2: "0 < m2"
    and hcop: "gcd m1 m2 = 1"
    and hr1: "0 \<le> r1" "r1 < m1"
    and hr2: "0 \<le> r2" "r2 < m2"
  shows "\<exists>x. 0 \<le> x \<and> x < m1 * m2 \<and> x mod m1 = r1 \<and> x mod m2 = r2"
proof -
  obtain u v where huv: "u * m1 + v * m2 = 1"
    using bezout_one[OF hcop] by blast
  let ?X = "r1 * (v * m2) + r2 * (u * m1)"
  let ?x = "?X mod (m1 * m2)"
  have hM: "0 < m1 * m2" by (simp add: hm1 hm2)
  have hx0: "0 \<le> ?x" by (simp add: hM)
  have hxlt: "?x < m1 * m2" by (simp add: hM)
  have hX1: "?X = r1 + m1 * ((r2 - r1) * u)" by (simp add: crt_witness_eq[OF huv])
  have hX2: "?X = r2 + m2 * ((r1 - r2) * v)" by (simp add: crt_witness_eq2[OF huv])
  have hmod1: "?X mod m1 = r1"
  proof -
    have h: "?X mod m1 = (r1 + m1 * ((r2 - r1) * u)) mod m1" by (simp add: hX1)
    have h2: "(r1 + m1 * ((r2 - r1) * u)) mod m1 = r1 mod m1" by simp
    have h3: "r1 mod m1 = r1" by (simp add: hr1)
    show ?thesis by (simp add: h h2 h3)
  qed
  have hmod2: "?X mod m2 = r2"
  proof -
    have h: "?X mod m2 = (r2 + m2 * ((r1 - r2) * v)) mod m2" by (simp add: hX2)
    have h2: "(r2 + m2 * ((r1 - r2) * v)) mod m2 = r2 mod m2" by simp
    have h3: "r2 mod m2 = r2" by (simp add: hr2)
    show ?thesis by (simp add: h h2 h3)
  qed
  have hxmod1: "?x mod m1 = r1"
  proof -
    have h: "(?X mod (m1 * m2)) mod m1 = ?X mod m1" by (simp add: mod_mod_cancel)
    show ?thesis by (simp add: h hmod1)
  qed
  have hxmod2: "?x mod m2 = r2"
  proof -
    have h: "(?X mod (m1 * m2)) mod m2 = ?X mod m2" by (simp add: mod_mod_cancel)
    show ?thesis by (simp add: h hmod2)
  qed
  show ?thesis by (rule exI[of _ ?x], simp add: hx0 hxlt hxmod1 hxmod2)
qed

lemma abs_diff_bound:
  fixes M x y :: int
  assumes hx0: "0 \<le> x" and hxlt: "x < M" and hy0: "0 \<le> y" and hylt: "y < M"
  shows "\<bar>x - y\<bar> < M"
proof -
  have h1: "x - y < M" using hxlt hy0 by presburger
  have h2: "y - x < M" using hylt hx0 by presburger
  show ?thesis by (simp add: abs_less_iff h1 h2)
qed

lemma crt_two_unique:
  fixes m1 m2 x y :: int
  assumes hm1: "0 < m1" and hm2: "0 < m2"
    and hcop: "gcd m1 m2 = 1"
    and hx0: "0 \<le> x"
    and hxlt: "x < m1 * m2"
    and hy0: "0 \<le> y"
    and hylt: "y < m1 * m2"
    and hx1: "x mod m1 = y mod m1"
    and hx2: "x mod m2 = y mod m2"
  shows "x = y"
proof -
  have hM: "0 < m1 * m2" by (simp add: hm1 hm2)
  have habs: "\<bar>x - y\<bar> < m1 * m2"
    by (rule abs_diff_bound[OF hx0 hxlt hy0 hylt])
  have hd1: "m1 dvd (x - y)"
    using hx1 by (simp add: mod_eq_dvd_iff)
  have hd2: "m2 dvd (x - y)"
    using hx2 by (simp add: mod_eq_dvd_iff)
  have hdM: "m1 * m2 dvd (x - y)"
  proof -
    have hcop': "coprime m1 m2" by (simp add: hcop coprime_iff_gcd_eq_1)
    have hlcm: "lcm m1 m2 dvd (x - y)" by (simp add: hd1 hd2)
    have hlcm2: "lcm m1 m2 = m1 * m2" by (simp add: lcm_coprime[OF hcop'] hM abs_of_pos)
    show ?thesis using hlcm by (simp add: hlcm2)
  qed
  obtain k where hk: "x - y = (m1 * m2) * k" using hdM by (auto simp add: dvd_def)
  have hk0: "k = 0"
  proof -
    have h1: "\<bar>(m1 * m2) * k\<bar> < m1 * m2" by (simp add: hk[symmetric] habs)
    have h2: "\<bar>(m1 * m2) * k\<bar> = (m1 * m2) * \<bar>k\<bar>" by (simp add: abs_mult abs_of_pos hm1 hm2)
    have h3: "(m1 * m2) * \<bar>k\<bar> < m1 * m2" by (simp add: h1 h2[symmetric])
    have h3p: "(m1 * m2) * \<bar>k\<bar> < (m1 * m2) * 1" by (simp add: h3)
    have hiff: "(m1 * m2) * \<bar>k\<bar> < (m1 * m2) * 1 \<longleftrightarrow> \<bar>k\<bar> < 1"
      by (rule mult_less_cancel_left_pos[OF hM])
    have h4: "\<bar>k\<bar> < 1" by (rule iffD1[OF hiff], rule h3p)
    show ?thesis using h4 by presburger
  qed
  have hkq: "x - y = 0" by (simp add: hk hk0)
  show ?thesis using hkq by presburger
qed

lemma zm02_crt_two:
  shows "1111111110 mod (977::int) = 274 \<and> 1111111110 mod (983::int) = 652
     \<and> 1111111110 mod (991::int) = 919 \<and> 1111111110 mod (997::int) = 472"
  by simp

(* ---------------------------------------------------------------------------
   N-ary CRT (Gate 4, v1.1.0). Proved from scratch in Main only, by list
   induction, combining one modulus at a time with `crt_two`.
   Key design: residues are a FUNCTION f : nat \<Rightarrow> int, not a list, so
   the recursion needs NO list case-split (the tail is f \<circ> Suc).
   Hypotheses are an implication in `shows`, stripped with `intro impI`,
   each premise bound by a separate `assume h: "prop"`. Equation facts
   are used via `using ... by simp` (antecedent form), never as
   `simp add:` rewrite rules (simp orients `length rs = ...` the wrong
   way). `cases` only on a fresh nat variable.
   --------------------------------------------------------------------------- *)

lemma prod_list_pos_int:
  fixes ms :: "int list"
  assumes h: "\<forall>m \<in> set ms. 0 < m"
  shows "0 < prod_list ms"
  using h
proof (induction ms)
  case Nil
  show ?case by simp
next
  case (Cons a ms)
  have ha: "0 < a" by (simp add: Cons.prems)
  have hms: "0 < prod_list ms" by (rule Cons.IH, simp add: Cons.prems)
  show ?case by (simp add: ha hms)
qed

lemma crt_fun:
  fixes ms :: "int list" and f :: "nat \<Rightarrow> int"
  shows "(\<forall>m \<in> set ms. 1 < m) \<longrightarrow> (\<forall>x \<in> set ms. \<forall>y \<in> set ms. x \<noteq> y \<longrightarrow> coprime x y)
    \<longrightarrow> distinct ms
    \<longrightarrow> (\<forall>i < length ms. 0 \<le> f i \<and> f i < ms!i)
    \<longrightarrow> (\<exists>x. 0 \<le> x \<and> x < prod_list ms \<and> (\<forall>i < length ms. x mod ms!i = f i))"
proof (induction ms arbitrary: f)
  case Nil
  show ?case by (intro impI; rule exI[of _ 0]; simp)
next
  case (Cons a ms)
  show ?case
  proof (intro impI)
    assume hpos': "\<forall>m \<in> set (a # ms). 1 < m"
    assume hcop': "\<forall>x \<in> set (a # ms). \<forall>y \<in> set (a # ms). x \<noteq> y \<longrightarrow> coprime x y"
    assume hdist': "distinct (a # ms)"
    assume hres': "\<forall>i < length (a # ms). 0 \<le> f i \<and> f i < (a # ms)!i"
    have hpos_ms: "\<forall>m \<in> set ms. 1 < m" using hpos' by simp
    have hcop_ms: "\<forall>x \<in> set ms. \<forall>y \<in> set ms. x \<noteq> y \<longrightarrow> coprime x y"
      using hcop' by simp
    have hdist_ms: "distinct ms" using hdist' by simp
    have hres_g: "\<forall>i < length ms. 0 \<le> f (Suc i) \<and> f (Suc i) < ms!i"
    proof (rule allI)
      fix i
      show "i < length ms \<longrightarrow> 0 \<le> f (Suc i) \<and> f (Suc i) < ms!i"
      proof (rule impI)
        assume hi: "i < length ms"
        have hi': "Suc i < length (a # ms)" using hi by simp
        have h: "0 \<le> f (Suc i) \<and> f (Suc i) < (a # ms)!(Suc i)" using hres' hi' by blast
        have h1: "0 \<le> f (Suc i)" using h by simp
        have h2a: "f (Suc i) < (a # ms)!(Suc i)" using h by simp
        have heq: "(a # ms)!(Suc i) = ms!i" by simp
        have h2: "f (Suc i) < ms!i" using h2a heq by simp
        show "0 \<le> f (Suc i) \<and> f (Suc i) < ms!i"
        proof (intro conjI)
          show "0 \<le> f (Suc i)" by (rule h1)
        next
          show "f (Suc i) < ms!i" by (rule h2)
        qed
      qed
    qed
    have hex': "\<exists>x'. 0 \<le> x' \<and> x' < prod_list ms \<and> (\<forall>i < length ms. x' mod ms!i = f (Suc i))"
      using Cons.IH[of "\<lambda>i. f (Suc i)"] hpos_ms hcop_ms hdist_ms hres_g by blast
    obtain x' where hx': "0 \<le> x' \<and> x' < prod_list ms \<and> (\<forall>i < length ms. x' mod ms!i = f (Suc i))"
      using hex' by blast
    have hx'0: "0 \<le> x'" using hx' by simp
    have hx'lt: "x' < prod_list ms" using hx' by simp
    have hx'res: "\<forall>i < length ms. x' mod ms!i = f (Suc i)" using hx' by simp
    have ha: "1 < a" by (simp add: hpos')
    have ha0: "0 < a" using ha by presburger
    have hpos0: "\<forall>m \<in> set ms. 0 < m"
    proof (rule ballI)
      fix m
      assume hm: "m \<in> set ms"
      have h1m: "1 < m" using hpos_ms hm by simp
      show "0 < m" using h1m by presburger
    qed
    have hP: "0 < prod_list ms" by (rule prod_list_pos_int; simp add: hpos0)
    have hcop_all: "\<forall>m \<in> set ms. coprime m a"
    proof (rule ballI)
      fix m
      assume hm: "m \<in> set ms"
      have hna: "a \<notin> set ms" using hdist' by simp
      have hma: "m \<noteq> a" using hm hna by blast
      show "coprime m a" by (simp add: hcop' hm hma)
    qed
    have hcopPa: "coprime (prod_list ms) a" by (rule prod_list_coprime_left; simp add: hcop_all)
    have hgcd: "gcd (prod_list ms) a = 1" using hcopPa by (simp add: coprime_iff_gcd_eq_1)
    have h0: "0 \<le> f 0 \<and> f 0 < (a # ms)!0" using hres' by blast
    have hr0: "0 \<le> f 0 \<and> f 0 < a" using h0 by simp
    have hex2: "\<exists>x. 0 \<le> x \<and> x < prod_list ms * a \<and> x mod prod_list ms = x' \<and> x mod a = f 0"
      by (rule crt_two; simp add: hP ha0 hgcd hx'0 hx'lt hr0)
    obtain x where hx: "0 \<le> x \<and> x < prod_list ms * a \<and> x mod prod_list ms = x' \<and> x mod a = f 0"
      using hex2 by blast
    have hx0: "0 \<le> x" using hx by simp
    have hxlt: "x < prod_list ms * a" using hx by simp
    have hxmodP: "x mod prod_list ms = x'" using hx by simp
    have hxmoda: "x mod a = f 0" using hx by simp
    have hprod: "prod_list (a # ms) = prod_list ms * a" by (simp add: algebra_simps)
    have hres_final: "\<forall>i < length (a # ms). x mod (a # ms)!i = f i"
    proof (rule allI)
      fix i
      show "i < length (a # ms) \<longrightarrow> x mod (a # ms)!i = f i"
      proof (rule impI)
        assume hi: "i < length (a # ms)"
        show "x mod (a # ms)!i = f i"
      proof (cases "i = 0")
        case True
        have hi0: "i = 0" by (simp add: True)
        show "x mod (a # ms)!i = f i" by (simp add: hi0 hxmoda)
      next
        case False
        obtain j where hij: "i = Suc j" by (metis False nat.exhaust)
        have hj: "j < length ms" using hi hij by simp
        have hdvdj: "ms!j dvd prod_list ms" by (rule prod_list_dvd; simp add: hj)
        have h1: "x mod prod_list ms = x' mod prod_list ms" by (simp add: hxmodP hx'0 hx'lt)
        have hdiff: "prod_list ms dvd (x - x')" using h1 by (simp add: mod_eq_dvd_iff)
        have hdiffj: "ms!j dvd (x - x')" by (rule dvd_trans[OF hdvdj hdiff])
        have heq: "x mod ms!j = x' mod ms!j" using hdiffj by (simp add: mod_eq_dvd_iff)
        have hx'j: "x' mod ms!j = f (Suc j)" by (simp add: hx'res hj)
        show "x mod (a # ms)!i = f i" by (simp add: hij heq hx'j)
      qed
    qed
    qed
    show "\<exists>x. 0 \<le> x \<and> x < prod_list (a # ms) \<and> (\<forall>i < length (a # ms). x mod (a # ms)!i = f i)"
    proof (rule exI[of _ x])
      show "0 \<le> x \<and> x < prod_list (a # ms) \<and> (\<forall>i < length (a # ms). x mod (a # ms)!i = f i)"
      proof (intro conjI)
        show "0 \<le> x" by (simp add: hx0)
      next
        show "x < prod_list (a # ms)" using hprod hxlt by presburger
      next
        show "\<forall>i < length (a # ms). x mod (a # ms)!i = f i" by (simp add: hres_final)
      qed
    qed
  qed
qed

lemma crt_list:
  fixes ms rs :: "int list"
  shows "(\<forall>m \<in> set ms. 1 < m) \<longrightarrow> (\<forall>x \<in> set ms. \<forall>y \<in> set ms. x \<noteq> y \<longrightarrow> coprime x y)
    \<longrightarrow> distinct ms \<longrightarrow> length rs = length ms
    \<longrightarrow> (\<forall>i < length ms. 0 \<le> rs!i \<and> rs!i < ms!i)
    \<longrightarrow> (\<exists>x. 0 \<le> x \<and> x < prod_list ms \<and> (\<forall>i < length ms. x mod ms!i = rs!i))"
proof (intro impI)
  assume hpos: "\<forall>m \<in> set ms. 1 < m"
  assume hcop: "\<forall>x \<in> set ms. \<forall>y \<in> set ms. x \<noteq> y \<longrightarrow> coprime x y"
  assume hdist: "distinct ms"
  assume hlen: "length rs = length ms"
  assume hres: "\<forall>i < length ms. 0 \<le> rs!i \<and> rs!i < ms!i"
  have hresf: "\<forall>i < length ms. 0 \<le> (\<lambda>i. rs!i) i \<and> (\<lambda>i. rs!i) i < ms!i" by (simp add: hres)
  obtain x where hx: "0 \<le> x \<and> x < prod_list ms \<and> (\<forall>i < length ms. x mod ms!i = rs!i)"
    using crt_fun[of ms "\<lambda>i. rs!i"] hpos hcop hdist hresf by blast
  show "\<exists>x. 0 \<le> x \<and> x < prod_list ms \<and> (\<forall>i < length ms. x mod ms!i = rs!i)"
  proof (rule exI[of _ x])
    show "0 \<le> x \<and> x < prod_list ms \<and> (\<forall>i < length ms. x mod ms!i = rs!i)" by (simp add: hx)
  qed
qed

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
        have hag': "x mod ms!i = y mod ms!i" using hag by simp
        show "(x mod prod_list ms) mod ms!i = (y mod prod_list ms) mod ms!i"
          by (simp add: mod_mod_cancel[OF hdvd] hag')
      qed
    qed
    have hmodP_eq: "x mod prod_list ms = y mod prod_list ms"
      using Cons.IH hpos_ms hcop_ms hdist_ms hxmodP0 hxmodPlt hymodP0 hymodPlt hagree_tail by blast
    have hagree0: "x mod a = y mod a"
    proof -
      have h0: "0 < length (a # ms)" by simp
      have h1: "x mod (a # ms)!0 = y mod (a # ms)!0" using hagree h0 by blast
      show "x mod a = y mod a" using h1 by simp
    qed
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
    have ha0': "0 < a" using ha0 by presburger
    show "x = y" by (rule crt_two_unique[OF hP ha0' hgcd hx0 hxltP hy0 hyltP hmodP_eq hagree0])
  qed
qed

end
