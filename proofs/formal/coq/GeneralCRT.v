(* Copyright (C) 2026 AHMADALIPARR
   SPDX-License-Identifier: AGPL-3.0-only *)
(* GeneralCRT.v -- general Chinese Remainder Theorem over Z, proved by the
   Coq kernel (Coq 8.18.0 via CI; coqc is NOT installed on the build host,
   so this file is NOT checked locally -- its status is whatever CI reports,
   recorded in the formal obligation ledger audit/formal-catalog.md).

   Scope: stdlib only (ZArith + Znumtheory). No Mathlib, no axioms, no
   Admitted, no admit, no Abort. The two-modulus CRT (existence +
   uniqueness) is proved from Bezout's identity (Zis_gcd_bezout, in
   Znumtheory). The ZM-02 concrete instance is proved by kernel evaluation
   (reflexivity / vm_compute-friendly `Z` arithmetic, binary -- the nat
   statement OOM-kills coqc, see KernelCheckNew.v).

   What is proved here:
     bezout_one_Z  -- Bezout from Z.gcd m1 m2 = 1.
     crt_witness_eq_Z / crt_witness_eq2_Z -- the CRT witness identity.
     crt_two_Z     -- two-modulus CRT existence with canonical bounds.
     crt_two_unique_Z -- two-modulus CRT uniqueness in [0, m1*m2).
     zm02_crt_Z    -- ZM-02 congruences for 1111111110 (by evaluation).

   What is NOT proved here (and is not claimed anywhere):
     The n-ary list CRT is proved in Lean (crt_list in
     proofs/formal/lean/GeneralCRT.lean) and in Isabelle only at the
     two-modulus level (crt_two in isabelle/UORW_CRT.thy). The Coq n-ary
     version is open work.
     No implementation refinement is claimed: the Modula-2 backend's
     agreement with these statements is runtime differential verification,
     not a formal implementation-equivalence theorem.
     Nothing here bears on the Riemann hypothesis or on any zeta-zero
     spectral correspondence. *)

Require Import Coq.ZArith.ZArith.
Require Import Coq.ZArith.Znumtheory.
Require Import Coq.micromega.Lia.
Open Scope Z_scope.

(* Bezout's identity from Z.gcd = 1, via Zis_gcd_bezout (Znumtheory). *)
Theorem bezout_one_Z : forall m1 m2 : Z,
  Z.gcd m1 m2 = 1 ->
  exists u v : Z, u * m1 + v * m2 = 1.
Proof.
  intros m1 m2 Hgcd.
  assert (H : Zis_gcd m1 m2 1).
  { rewrite <- Hgcd. apply Zgcd_is_gcd. }
  destruct (Zis_gcd_bezout _ _ _ H) as [u v Huv].
  exists u, v. exact Huv.
Qed.

(* CRT witness identity, first direction:
   r1*(v*m2) + r2*(u*m1) = r1 + m1 * ((r2 - r1) * u). *)
Theorem crt_witness_eq_Z : forall m1 m2 r1 r2 u v : Z,
  u * m1 + v * m2 = 1 ->
  r1 * (v * m2) + r2 * (u * m1) = r1 + m1 * ((r2 - r1) * u).
Proof.
  intros m1 m2 r1 r2 u v Huv.
  assert (Hkey : r1 * (u * m1) + r1 * (v * m2) = r1).
  { replace (r1 * (u * m1) + r1 * (v * m2))
      with (r1 * (u * m1 + v * m2)) by ring.
    rewrite Huv. ring. }
  (* r1*(v*m2) = r1 - r1*(u*m1), by linear rearrangement of Hkey. *)
  assert (H3 : r1 * (v * m2) = r1 - r1 * (u * m1)) by lia.
  (* m1 * ((r2 - r1) * u) = (r2 - r1) * (u * m1), by ring. *)
  assert (H1 : m1 * ((r2 - r1) * u) = (r2 - r1) * (u * m1)) by ring.
  assert (H2 : (r2 - r1) * (u * m1) = r2 * (u * m1) - r1 * (u * m1)) by ring.
  rewrite H1, H2. lia.
Qed.

(* CRT witness identity, second direction. *)
Theorem crt_witness_eq2_Z : forall m1 m2 r1 r2 u v : Z,
  u * m1 + v * m2 = 1 ->
  r1 * (v * m2) + r2 * (u * m1) = r2 + m2 * ((r1 - r2) * v).
Proof.
  intros m1 m2 r1 r2 u v Huv.
  assert (Hkey : r2 * (v * m2) + r2 * (u * m1) = r2).
  { replace (r2 * (v * m2) + r2 * (u * m1))
      with (r2 * (v * m2 + u * m1)) by ring.
    assert (H7 : v * m2 + u * m1 = 1) by lia.
    rewrite H7. ring. }
  assert (H3 : r2 * (u * m1) = r2 - r2 * (v * m2)) by lia.
  assert (H1 : m2 * ((r1 - r2) * v) = (r1 - r2) * (v * m2)) by ring.
  assert (H2 : (r1 - r2) * (v * m2) = r1 * (v * m2) - r2 * (v * m2)) by ring.
  rewrite H1, H2. lia.
Qed.

(* Two-modulus CRT existence with canonical bounds. *)
Theorem crt_two_Z : forall m1 m2 r1 r2 : Z,
  0 < m1 -> 0 < m2 ->
  Z.gcd m1 m2 = 1 ->
  0 <= r1 < m1 -> 0 <= r2 < m2 ->
  exists x : Z, 0 <= x /\ x < m1 * m2 /\
    x mod m1 = r1 /\ x mod m2 = r2.
Proof.
  intros m1 m2 r1 r2 Hm1 Hm2 Hgcd Hr1 Hr2.
  destruct (bezout_one_Z _ _ Hgcd) as [u [v Huv]].
  set (X := r1 * (v * m2) + r2 * (u * m1)).
  set (x := X mod (m1 * m2)).
  assert (HM : 0 < m1 * m2) by (apply Zmult_lt_0_compat; assumption).
  assert (Hx0 : 0 <= x).
  { unfold x. apply Z.mod_pos_bound. exact HM. }
  assert (Hxlt : x < m1 * m2).
  { unfold x. apply Z.mod_pos_bound. exact HM. }
  assert (HX1 : X = r1 + m1 * ((r2 - r1) * u)).
  { unfold X. apply crt_witness_eq_Z. exact Huv. }
  assert (HX2 : X = r2 + m2 * ((r1 - r2) * v)).
  { unfold X. apply crt_witness_eq2_Z. exact Huv. }
  assert (Hmod1 : X mod m1 = r1).
  { rewrite HX1.
    rewrite Z.add_mod by lia.
    rewrite (Z.mul_mod m1 ((r2 - r1) * u) m1) by lia.
    rewrite Z.mod_same by lia.
    rewrite Z.mul_0_l, Z.mod_0_l by lia.
    rewrite Z.add_0_r, Z.mod_mod by lia.
    rewrite Z.mod_small by lia. reflexivity. }
  assert (Hmod2 : X mod m2 = r2).
  { rewrite HX2.
    rewrite Z.add_mod by lia.
    rewrite (Z.mul_mod m2 ((r1 - r2) * v) m2) by lia.
    rewrite Z.mod_same by lia.
    rewrite Z.mul_0_l, Z.mod_0_l by lia.
    rewrite Z.add_0_r, Z.mod_mod by lia.
    rewrite Z.mod_small by lia. reflexivity. }
  assert (Hxmod1 : x mod m1 = r1).
  { unfold x.
    rewrite (Z.mod_eq X (m1 * m2)) by lia.
    replace ((m1 * m2) * (X / (m1 * m2)))
      with (m1 * (m2 * (X / (m1 * m2)))) by ring.
    replace (X - m1 * (m2 * (X / (m1 * m2))))
      with (X + (- (m2 * (X / (m1 * m2)))) * m1) by ring.
    rewrite Z.mod_add by lia.
    exact Hmod1. }
  assert (Hxmod2 : x mod m2 = r2).
  { unfold x.
    rewrite (Z.mod_eq X (m1 * m2)) by lia.
    replace ((m1 * m2) * (X / (m1 * m2)))
      with (m2 * (m1 * (X / (m1 * m2)))) by ring.
    replace (X - m2 * (m1 * (X / (m1 * m2))))
      with (X + (- (m1 * (X / (m1 * m2)))) * m2) by ring.
    rewrite Z.mod_add by lia.
    exact Hmod2. }
  exists x. repeat split; assumption.
Qed.

(* Two-modulus CRT uniqueness in [0, m1*m2). *)
Theorem crt_two_unique_Z : forall m1 m2 x y : Z,
  0 < m1 -> 0 < m2 ->
  Z.gcd m1 m2 = 1 ->
  0 <= x -> x < m1 * m2 ->
  0 <= y -> y < m1 * m2 ->
  x mod m1 = y mod m1 ->
  x mod m2 = y mod m2 ->
  x = y.
Proof.
  intros m1 m2 x y Hm1 Hm2 Hgcd Hx0 Hxlt Hy0 Hylt Hx1 Hx2.
  assert (HM : 0 < m1 * m2) by (apply Zmult_lt_0_compat; assumption).
  (* m1 divides x - y, via the mod equality. *)
  assert (Hd1 : (m1 | x - y)).
  { apply (proj1 (Z.mod_divide (x - y) m1 ltac:(lia))).
    rewrite Zminus_mod.
    rewrite Hx1, Z.sub_diag.
    apply Z.mod_0_l. lia. }
  assert (Hd2 : (m2 | x - y)).
  { apply (proj1 (Z.mod_divide (x - y) m2 ltac:(lia))).
    rewrite Zminus_mod.
    rewrite Hx2, Z.sub_diag.
    apply Z.mod_0_l. lia. }
  (* m1*m2 divides x - y, since m1, m2 are coprime. *)
  assert (HdM : (m1 * m2 | x - y)).
  { destruct Hd1 as [k1 Hk1].
    assert (Hd2' : (m2 | k1)).
    { apply (Z.gauss m2 m1 k1).
      - rewrite Z.mul_comm. rewrite <- Hk1. exact Hd2.
      - rewrite Z.gcd_comm. exact Hgcd. }
    destruct Hd2' as [k2 Hk2].
    exists k2. rewrite Hk1, Hk2. ring. }
  destruct HdM as [k Hk].
  (* |x - y| < m1*m2, so k = 0. *)
  assert (Habs : Z.abs (x - y) < m1 * m2).
  { apply Z.abs_lt. split; lia. }
  assert (Hk0 : k = 0).
  { assert (Heq : Z.abs (x - y) = Z.abs k * (m1 * m2)) by
      (rewrite Hk, Z.abs_mul, (Z.abs_eq (m1 * m2) (Z.lt_le_incl _ _ HM));
       reflexivity).
    rewrite Heq in Habs.
    assert (H1 : Z.abs k < 1).
    { apply (Z.mul_lt_mono_pos_r _ _ _ HM).
      rewrite Z.mul_1_l. exact Habs. }
    apply Z.abs_lt in H1. lia. }
  lia.
Qed.

(* Nested-mod collapse: reducing mod a product, then mod one factor, is
   the same as reducing mod that factor directly. (Z.mod_mod only
   collapses nested mods with the SAME modulus.) *)
Lemma mod_mod_mul_left : forall a m1 m2 : Z,
  m1 <> 0 -> m2 <> 0 ->
  (a mod (m1 * m2)) mod m1 = a mod m1.
Proof.
  intros a m1 m2 H1 H2.
  rewrite (Z.mod_eq a (m1 * m2)) by lia.
  replace ((m1 * m2) * (a / (m1 * m2)))
    with (m1 * (m2 * (a / (m1 * m2)))) by ring.
  replace (a - m1 * (m2 * (a / (m1 * m2))))
    with (a + (- (m2 * (a / (m1 * m2)))) * m1) by ring.
  rewrite Z.mod_add by lia.
  reflexivity.
Qed.

Lemma mod_mod_mul_right : forall a m1 m2 : Z,
  m1 <> 0 -> m2 <> 0 ->
  (a mod (m1 * m2)) mod m2 = a mod m2.
Proof.
  intros a m1 m2 H1 H2.
  rewrite (Z.mod_eq a (m1 * m2)) by lia.
  replace ((m1 * m2) * (a / (m1 * m2)))
    with (m2 * (m1 * (a / (m1 * m2)))) by ring.
  replace (a - m2 * (m1 * (a / (m1 * m2))))
    with (a + (- (m1 * (a / (m1 * m2)))) * m2) by ring.
  rewrite Z.mod_add by lia.
  reflexivity.
Qed.

(* ZM-02 congruences for 1111111110, by kernel evaluation. *)
Theorem zm02_crt_Z :
  1111111110 mod 977 = 274 /\
  1111111110 mod 983 = 652 /\
  1111111110 mod 991 = 919 /\
  1111111110 mod 997 = 472.
Proof. repeat split; reflexivity. Qed.

(* ZM-02 reconstruction value: any x in [0, M) with the ZM-02 residues
   is 1111111110. Proved by chaining crt_two_unique_Z through the
   pairwise combinations (977,983) -> 960391, (960391,991) -> 951747481,
   (951747481,997) -> 948892238557. Each combination's coprimality is
   checked by the kernel (vm_compute on Z.gcd). *)
(* Discharges the side goals of crt_two_unique_Z: positivity and gcd by
   lia/reflexivity, and the mod bounds 0 <= a mod b < b via Z.mod_pos_bound
   (lia does not derive mod bounds for a literal modulus on its own). *)
Ltac crt_goals :=
  try lia; try reflexivity;
  try (match goal with
       | |- 0 <= ?a mod ?b =>
           destruct (Z.mod_pos_bound a b ltac:(lia)) as [Hlo _]; lia
       | |- ?a mod ?b < _ =>
           destruct (Z.mod_pos_bound a b ltac:(lia)) as [_ Hhi]; lia
       | _ => idtac
       end);
  try lia.

Theorem zm02_crt_value_Z : forall x : Z,
  0 <= x -> x < 948892238557 ->
  x mod 977 = 274 ->
  x mod 983 = 652 ->
  x mod 991 = 919 ->
  x mod 997 = 472 ->
  x = 1111111110.
Proof.
  intros x Hx0 Hxlt H1 H2 H3 H4.
  (* Combine 977 and 983. *)
  assert (Hg12 : Z.gcd 977 983 = 1) by reflexivity.
  destruct (crt_two_Z 977 983 274 652) as [x12 Hx12]; try lia; try reflexivity.
  destruct Hx12 as [Hx12a [Hx12b [Hx12c Hx12d]]].
  (* Combine 960391 and 991. *)
  assert (Hg123 : Z.gcd 960391 991 = 1) by reflexivity.
  destruct (crt_two_Z 960391 991 x12 919) as [x123 Hx123]; try lia; try reflexivity.
  destruct Hx123 as [Hx123a [Hx123b [Hx123c Hx123d]]].
  (* Combine 951747481 and 997. *)
  assert (Hg1234 : Z.gcd 951747481 997 = 1) by reflexivity.
  destruct (crt_two_Z 951747481 997 x123 472) as [x1234 Hx1234]; try lia; try reflexivity.
  destruct Hx1234 as [Hx1234a [Hx1234b [Hx1234c Hx1234d]]].
  (* 1111111110 mod 960391 = x12, by uniqueness. *)
  assert (Hv12 : 1111111110 mod 960391 = x12).
  { apply (crt_two_unique_Z 977 983); crt_goals.
    - replace 960391 with (977 * 983) by reflexivity.
      rewrite mod_mod_mul_left by lia.
      change (1111111110 mod 977) with 274.
      rewrite Hx12c. reflexivity.
    - replace 960391 with (977 * 983) by reflexivity.
      rewrite mod_mod_mul_right by lia.
      change (1111111110 mod 983) with 652.
      rewrite Hx12d. reflexivity. }
  (* 1111111110 mod 951747481 = x123, by uniqueness. *)
  assert (Hv123 : 1111111110 mod 951747481 = x123).
  { apply (crt_two_unique_Z 960391 991); crt_goals.
    - replace 951747481 with (960391 * 991) by reflexivity.
      rewrite mod_mod_mul_left by lia.
      rewrite Hv12. rewrite Hx123c. reflexivity.
    - replace 951747481 with (960391 * 991) by reflexivity.
      rewrite mod_mod_mul_right by lia.
      change (1111111110 mod 991) with 919.
      rewrite Hx123d. reflexivity. }
  (* 1111111110 mod 948892238557 = x1234, by uniqueness. *)
  assert (Hv1234 : 1111111110 mod 948892238557 = x1234).
  { apply (crt_two_unique_Z 951747481 997); crt_goals.
    - replace 948892238557 with (951747481 * 997) by reflexivity.
      rewrite mod_mod_mul_left by lia.
      rewrite Hv123. rewrite Hx1234c. reflexivity.
    - replace 948892238557 with (951747481 * 997) by reflexivity.
      rewrite mod_mod_mul_right by lia.
      change (1111111110 mod 997) with 472.
      rewrite Hx1234d. reflexivity. }
  (* x mod 951747481 = x123, by uniqueness (x agrees with x12 on 977, 983). *)
  assert (Hx123v : x mod 951747481 = x123).
  { assert (Hx12v : x mod 960391 = x12).
    { apply (crt_two_unique_Z 977 983); crt_goals.
      - replace 960391 with (977 * 983) by reflexivity.
        rewrite mod_mod_mul_left by lia.
        rewrite H1, Hx12c. reflexivity.
      - replace 960391 with (977 * 983) by reflexivity.
        rewrite mod_mod_mul_right by lia.
        rewrite H2, Hx12d. reflexivity. }
    apply (crt_two_unique_Z 960391 991); crt_goals.
    - replace 951747481 with (960391 * 991) by reflexivity.
      rewrite mod_mod_mul_left by lia.
      rewrite Hx12v, Hx123c. reflexivity.
    - replace 951747481 with (960391 * 991) by reflexivity.
      rewrite mod_mod_mul_right by lia.
      rewrite H3, Hx123d. reflexivity. }
  (* x mod 948892238557 = x1234, by uniqueness. *)
  assert (Hx1234v : x mod 948892238557 = x1234).
  { apply (crt_two_unique_Z 951747481 997); crt_goals.
    - replace 948892238557 with (951747481 * 997) by reflexivity.
      rewrite mod_mod_mul_left by lia.
      rewrite Hx123v, Hx1234c. reflexivity.
    - replace 948892238557 with (951747481 * 997) by reflexivity.
      rewrite mod_mod_mul_right by lia.
      rewrite H4, Hx1234d. reflexivity. }
  (* x < M so x mod M = x; 1111111110 < M so its mod is itself. *)
  rewrite Z.mod_small in Hx1234v by lia.
  rewrite Z.mod_small in Hv1234 by lia.
  rewrite Hx1234v. rewrite <- Hv1234. reflexivity.
Qed.
