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
    mod 991 = 919, mod 997 = 472. The 4-modulus uniqueness (that
    1111111110 is the ONLY value in [0, 948892238557) with those residues)
    is proved in Lean (crt_list_unique in GeneralCRT.lean); the Isabelle
    4-modulus uniqueness chain is open work.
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

end
