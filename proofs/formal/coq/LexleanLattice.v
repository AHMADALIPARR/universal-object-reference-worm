(* Copyright (C) 2026 AHMADALIPARR
   SPDX-License-Identifier: AGPL-3.0-only *)
(* LexleanLattice.v -- LEXLEAN SYMBOLIC INVARIANT LATTICE, Coq kernel.
   Top row of proofs/formal/lexlean-lattice.svg (Ahmad, 2026-11-28):
     FCA Context (G, M, I) bitsets -> Galois Closure (up/down, bitwise AND)
     -> bottom (⊥) & Kernel K (spectral residue).
   The lattice is the COMPUTATIONAL FOUNDATION of the invariant search
   (lattice/lattice.rkt, lattice/next-closure.rkt): the search is driven
   by Galois closure, NextClosure enumeration, and Jaccard / power
   iteration over closed intents. Verification status (Declared / Tested /
   KernelVerified) is a SEPARATE property the search consults; it lives
   in LexleanEvidence.v, never inside the lattice operations here.
   Representation: bitsets are Z (BINARY integer arithmetic -- never unary
   nat for large values; the earlier ZMCandidates.v OOM'd on unary nat
   ~9.5e11). A bitset is a non-negative Z; x is a subset of y iff
   Z.land x y = x. The FCA context is a record: nobj objects, nattr
   attributes, attr i = attribute bitset of object i. up/down are
   computed by bounded bitwise AND / subset tests over the object bits,
   exactly as intent-up / extent-down in lattice.rkt (one Z word here
   plays the role of one 60-bit FxVector word there; WORD-MASK is
   Z.ones 60). No Admitted, no admit, no Abort, no Axiom. Stdlib only
   (ZArith, Lia). *)
Require Import Coq.ZArith.ZArith.
Require Import Coq.Bool.Bool.
Require Import Lia.
Open Scope Z_scope.

(* ------------------------------------------------------------------ *)
(* Bitsets over Z: subset order, meet (land), join (lor).             *)
(* ------------------------------------------------------------------ *)

(* x is a subset of y iff land x y = x. *)
Definition bsub (a b : Z) : Prop := Z.land a b = a.

Lemma bsub_refl : forall a, bsub a a.
Proof. intros a. unfold bsub. apply Z.land_diag. Qed.

Lemma bsub_trans : forall a b c, bsub a b -> bsub b c -> bsub a c.
Proof.
  intros a b c Hab Hbc. unfold bsub in *.
  rewrite <- Hab at 1. rewrite <- Z.land_assoc. rewrite Hbc. exact Hab.
Qed.

Lemma bsub_antisym : forall a b, bsub a b -> bsub b a -> a = b.
Proof.
  intros a b Hab Hba. unfold bsub in *.
  rewrite <- Hab. rewrite Z.land_comm. exact Hba.
Qed.

(* Bitwise characterisation of the subset order. *)
Lemma bsub_testbit : forall a b,
  bsub a b <-> (forall n, 0 <= n -> Z.testbit a n = true -> Z.testbit b n = true).
Proof.
  intros a b. split.
  - intros H n Hn Ha. unfold bsub in H.
    assert (Ht : Z.testbit (Z.land a b) n = true) by (rewrite H; exact Ha).
    rewrite Z.land_spec in Ht. rewrite Ha in Ht. simpl in Ht. exact Ht.
  - intros H. unfold bsub. apply Z.bits_inj. intros n.
    rewrite Z.land_spec.
    destruct n as [|p|p].
    + destruct (Z.testbit a 0) eqn:Ea.
      * assert (Hb : Z.testbit b 0 = true) by (apply H; [lia | exact Ea]).
        rewrite Hb. reflexivity.
      * reflexivity.
    + destruct (Z.testbit a (Z.pos p)) eqn:Ea.
      * assert (Hb : Z.testbit b (Z.pos p) = true) by (apply H; [lia | exact Ea]).
        rewrite Hb. reflexivity.
      * reflexivity.
    + reflexivity.
Qed.

Lemma bsub_testbit_mp : forall a b n,
  bsub a b -> 0 <= n -> Z.testbit a n = true -> Z.testbit b n = true.
Proof.
  intros a b n H Hn Ha. exact (proj1 (bsub_testbit a b) H n Hn Ha).
Qed.

(* A set bit is never at a negative index. *)
Lemma testbit_true_nonneg : forall a n, Z.testbit a n = true -> 0 <= n.
Proof. intros a [|p|p] H; [lia | lia | discriminate]. Qed.

Lemma bsub_0_l : forall a, bsub 0 a.
Proof. intros a. unfold bsub. apply Z.land_0_l. Qed.

Lemma bsub_zero : forall a, bsub a 0 -> a = 0.
Proof. intros a H. unfold bsub in H. rewrite Z.land_0_r in H. symmetry. exact H. Qed.

Lemma bsub_land_lower1 : forall a b, bsub (Z.land a b) a.
Proof.
  intros a b. apply bsub_testbit. intros n Hn H.
  rewrite Z.land_spec in H. apply andb_true_iff in H. tauto.
Qed.

Lemma bsub_land_lower2 : forall a b, bsub (Z.land a b) b.
Proof.
  intros a b. apply bsub_testbit. intros n Hn H.
  rewrite Z.land_spec in H. apply andb_true_iff in H. tauto.
Qed.

Lemma bsub_lor_upper1 : forall a b, bsub a (Z.lor a b).
Proof.
  intros a b. apply bsub_testbit. intros n Hn H.
  rewrite Z.lor_spec. rewrite H. reflexivity.
Qed.

Lemma bsub_lor_upper2 : forall a b, bsub b (Z.lor a b).
Proof.
  intros a b. apply bsub_testbit. intros n Hn H.
  rewrite Z.lor_spec. rewrite H. apply orb_true_r.
Qed.

Lemma bsub_land_greatest : forall a b c,
  bsub c a -> bsub c b -> bsub c (Z.land a b).
Proof.
  intros a b c Hca Hcb. apply bsub_testbit. intros n Hn Hc.
  rewrite Z.land_spec.
  rewrite (bsub_testbit_mp _ _ _ Hca Hn Hc).
  rewrite (bsub_testbit_mp _ _ _ Hcb Hn Hc).
  reflexivity.
Qed.

Lemma bsub_lor_least : forall a b c,
  bsub a c -> bsub b c -> bsub (Z.lor a b) c.
Proof.
  intros a b c Hac Hbc. apply bsub_testbit. intros n Hn H.
  rewrite Z.lor_spec in H. apply orb_true_iff in H. destruct H as [Ha|Hb].
  - apply (bsub_testbit_mp _ _ _ Hac Hn Ha).
  - apply (bsub_testbit_mp _ _ _ Hbc Hn Hb).
Qed.

(* ------------------------------------------------------------------ *)
(* Single-bit and all-ones helpers.                                    *)
(* ------------------------------------------------------------------ *)

Lemma testbit_one : forall d, Z.testbit 1 d = (d =? 0)%Z.
Proof. intros [|p|p]; [reflexivity | destruct p; reflexivity | reflexivity]. Qed.

Lemma testbit_singleton : forall m i,
  0 <= i -> Z.testbit (Z.shiftl 1 m) i = (i =? m)%Z.
Proof.
  intros m i Hi. rewrite Z.shiftl_spec by exact Hi.
  rewrite testbit_one.
  destruct (Z.eq_dec i m) as [Heq|Hne].
  - subst m. rewrite Z.sub_diag, (Z.eqb_refl 0), (Z.eqb_refl i). reflexivity.
  - assert (Hdiff : i - m <> 0) by lia.
    destruct ((i - m =? 0)%Z) eqn:E1; destruct ((i =? m)%Z) eqn:E2; try reflexivity;
      exfalso; (apply Z.eqb_eq in E1 || apply Z.eqb_eq in E2); congruence.
Qed.

Lemma testbit_ones_true : forall n i,
  0 <= n -> 0 <= i -> i < n -> Z.testbit (Z.ones n) i = true.
Proof.
  intros n i Hn Hi Hin. rewrite Z.testbit_ones by exact Hn.
  apply andb_true_iff. split; [apply Z.leb_le | apply Z.ltb_lt]; lia.
Qed.

Lemma testbit_ones_false : forall n i,
  0 <= n -> Z.testbit (Z.ones n) i = true -> 0 <= i /\ i < n.
Proof.
  intros n i Hn H. rewrite Z.testbit_ones in H by exact Hn.
  apply andb_true_iff in H. destruct H as [H1 H2].
  apply Z.leb_le in H1. apply Z.ltb_lt in H2. auto.
Qed.

Lemma testbit_ones_nat_true : forall (m : nat) (i : Z),
  0 <= i -> i < Z.of_nat m -> Z.testbit (Z.ones (Z.of_nat m)) i = true.
Proof.
  intros m i Hi Hin. apply testbit_ones_true;
    [apply Nat2Z.is_nonneg | exact Hi | exact Hin].
Qed.

Lemma testbit_ones_nat_false : forall (m : nat) (i : Z),
  Z.testbit (Z.ones (Z.of_nat m)) i = true -> 0 <= i /\ i < Z.of_nat m.
Proof.
  intros m i H. apply testbit_ones_false; [apply Nat2Z.is_nonneg | exact H].
Qed.

(* ------------------------------------------------------------------ *)
(* FCA context (G, M, I): G = objects 0..nobj-1, M = attributes     *)
(* 0..nattr-1, I via attr i = attribute bitset of object i.           *)
(* up A = bitwise AND of the rows of the objects in A (intent-up);    *)
(* down B = objects whose row contains B (extent-down).                *)
(* ------------------------------------------------------------------ *)

Record Context := mkContext { nobj : nat; nattr : nat; attr : Z -> Z }.

Definition wf_obj (ctx : Context) (A : Z) : Prop :=
  bsub A (Z.ones (Z.of_nat (nobj ctx))).
Definition wf_attr (ctx : Context) (B : Z) : Prop :=
  bsub B (Z.ones (Z.of_nat (nattr ctx))).

Fixpoint up_aux (ctx : Context) (k : nat) (A : Z) : Z :=
  match k with
  | O => Z.ones (Z.of_nat (nattr ctx))
  | S k' => let r := up_aux ctx k' A in
            if Z.testbit A (Z.of_nat k')
            then Z.land r (attr ctx (Z.of_nat k'))
            else r
  end.

Definition up (ctx : Context) (A : Z) : Z := up_aux ctx (nobj ctx) A.

Fixpoint down_aux (ctx : Context) (k : nat) (B : Z) : Z :=
  match k with
  | O => 0
  | S k' => let r := down_aux ctx k' B in
            if Z.eqb (Z.land B (attr ctx (Z.of_nat k'))) B
            then Z.lor r (Z.shiftl 1 (Z.of_nat k'))
            else r
  end.

Definition down (ctx : Context) (B : Z) : Z := down_aux ctx (nobj ctx) B.

(* Galois closure on extents; intent closure on intents. *)
Definition cl (ctx : Context) (A : Z) : Z := down ctx (up ctx A).
Definition icl (ctx : Context) (B : Z) : Z := up ctx (down ctx B).

Lemma up_aux_spec : forall (ctx : Context) (k : nat) (A j : Z),
  0 <= j ->
  (Z.testbit (up_aux ctx k A) j = true <->
   (j < Z.of_nat (nattr ctx) /\
    forall i, 0 <= i -> i < Z.of_nat k ->
              Z.testbit A i = true -> Z.testbit (attr ctx i) j = true)).
Proof.
  intros ctx k. induction k as [|k' IH]; intros A j Hj.
  - simpl. split.
    + intros H. destruct (testbit_ones_nat_false _ _ H) as [Hj1 Hj2].
      split; [exact Hj2|]. intros i Hi1 Hi2 Ha. lia.
    + intros [Hj2 _]. apply testbit_ones_nat_true; assumption.
  - simpl. destruct (Z.testbit A (Z.of_nat k')) eqn:EA.
    + rewrite Z.land_spec. split.
      * intros H. apply andb_true_iff in H. destruct H as [Hr Hattr].
        destruct (IH A j Hj) as [IHmp IHmpr].
        assert (Hrec := IHmp Hr). destruct Hrec as [Hjlt Hall'].
        split; [exact Hjlt|].
        intros i Hi1 Hi2 Hai.
        assert (i < Z.of_nat k' \/ i = Z.of_nat k') as [Hlt|Heq] by lia.
        -- apply Hall'; [exact Hi1 | exact Hlt | exact Hai].
        -- subst i. exact Hattr.
      * intros [Hjlt Hall]. apply andb_true_iff. split.
        -- destruct (IH A j Hj) as [IHmp IHmpr]. apply IHmpr. split; [exact Hjlt|].
           intros i Hi1 Hi2 Hai. apply Hall; [exact Hi1 | lia | exact Hai].
        -- apply Hall; [lia | lia | exact EA].
    + split.
      * intros H. destruct (IH A j Hj) as [IHmp _].
        assert (Hrec := IHmp H). destruct Hrec as [Hjlt Hall'].
        split; [exact Hjlt|].
        intros i Hi1 Hi2 Hai.
        assert (i < Z.of_nat k' \/ i = Z.of_nat k') as [Hlt|Heq] by lia.
        -- apply Hall'; [exact Hi1 | exact Hlt | exact Hai].
        -- subst i. rewrite Hai in EA. discriminate.
      * intros [Hjlt Hall]. destruct (IH A j Hj) as [_ IHmpr]. apply IHmpr.
        split; [exact Hjlt|].
        intros i Hi1 Hi2 Hai. apply Hall; [exact Hi1 | lia | exact Hai].
Qed.

Lemma down_aux_spec : forall (ctx : Context) (k : nat) (B i : Z),
  0 <= i ->
  (Z.testbit (down_aux ctx k B) i = true <->
   (i < Z.of_nat k /\
    forall j, Z.testbit B j = true -> Z.testbit (attr ctx i) j = true)).
Proof.
  intros ctx k. induction k as [|k' IH]; intros B i Hi.
  - simpl. rewrite Z.testbit_0_l. split.
    + intros H. discriminate.
    + intros [Hlt _]. lia.
  - simpl. destruct (Z.eqb (Z.land B (attr ctx (Z.of_nat k'))) B) eqn:EB.
    + rewrite Z.lor_spec. rewrite testbit_singleton by exact Hi. split.
      * intros H. apply orb_true_iff in H. destruct H as [Hr|Hsing].
        -- destruct (IH B i Hi) as [IHmp _].
           assert (Hrec := IHmp Hr). destruct Hrec as [Hlt Hall].
           split; [lia | exact Hall].
        -- apply Z.eqb_eq in Hsing. subst i. split; [lia|].
           intros j HjB.
           assert (Hland : Z.land B (attr ctx (Z.of_nat k')) = B)
             by (apply Z.eqb_eq; exact EB).
           assert (Ht : Z.testbit (Z.land B (attr ctx (Z.of_nat k'))) j = true)
             by (rewrite Hland; exact HjB).
           rewrite Z.land_spec in Ht. rewrite HjB in Ht. simpl in Ht. exact Ht.
      * intros [Hlt Hall]. apply orb_true_iff.
        assert (i < Z.of_nat k' \/ i = Z.of_nat k') as [Hlt'|Heq] by lia.
        -- left. destruct (IH B i Hi) as [_ IHmpr]. apply IHmpr.
           split; [exact Hlt' | exact Hall].
        -- right. subst i. apply Z.eqb_refl.
    + split.
      * intros H. destruct (IH B i Hi) as [IHmp _].
        assert (Hrec := IHmp H). destruct Hrec as [Hlt Hall].
        split; [lia | exact Hall].
      * intros [Hlt Hall].
        assert (i < Z.of_nat k' \/ i = Z.of_nat k') as [Hlt'|Heq] by lia.
        -- destruct (IH B i Hi) as [_ IHmpr]. apply IHmpr.
           split; [exact Hlt' | exact Hall].
        -- subst i. exfalso.
           assert (Hland : Z.land B (attr ctx (Z.of_nat k')) = B).
           { apply Z.bits_inj. intros n. rewrite Z.land_spec.
             destruct (Z.testbit B n) eqn:EBn; [|reflexivity].
             rewrite (Hall n EBn). reflexivity. }
           rewrite Hland in EB. discriminate.
Qed.

Lemma up_range : forall ctx A, wf_attr ctx (up ctx A).
Proof.
  intros ctx A. unfold wf_attr, up. apply bsub_testbit. intros n Hn H.
  destruct (up_aux_spec ctx (nobj ctx) A n Hn) as [Hmp _].
  destruct (Hmp H) as [Hlt _].
  apply testbit_ones_nat_true; [exact Hn | exact Hlt].
Qed.

Lemma down_range : forall ctx B, wf_obj ctx (down ctx B).
Proof.
  intros ctx B. unfold wf_obj, down. apply bsub_testbit. intros n Hn H.
  destruct (down_aux_spec ctx (nobj ctx) B n Hn) as [Hmp _].
  destruct (Hmp H) as [Hlt _].
  apply testbit_ones_nat_true; [exact Hn | exact Hlt].
Qed.

Lemma wf_obj_zero : forall ctx, wf_obj ctx 0.
Proof. intros ctx. unfold wf_obj, bsub. apply Z.land_0_l. Qed.

Lemma wf_attr_zero : forall ctx, wf_attr ctx 0.
Proof. intros ctx. unfold wf_attr, bsub. apply Z.land_0_l. Qed.

Lemma wf_obj_ones : forall ctx, wf_obj ctx (Z.ones (Z.of_nat (nobj ctx))).
Proof. intros ctx. unfold wf_obj, bsub. apply Z.land_diag. Qed.

Lemma wf_attr_ones : forall ctx, wf_attr ctx (Z.ones (Z.of_nat (nattr ctx))).
Proof. intros ctx. unfold wf_attr, bsub. apply Z.land_diag. Qed.

(* The intent of the empty extent is the full attribute set. *)
Lemma up_zero : forall ctx, up ctx 0 = Z.ones (Z.of_nat (nattr ctx)).
Proof.
  intros ctx. apply bsub_antisym.
  - apply up_range.
  - apply bsub_testbit. intros n Hn Hones.
    unfold up. destruct (up_aux_spec ctx (nobj ctx) 0 n Hn) as [_ Hmpr]. apply Hmpr.
    destruct (testbit_ones_nat_false _ _ Hones) as [_ Hlt]. split; [exact Hlt|].
    intros i _ _ Hi. rewrite Z.testbit_0_l in Hi. discriminate.
Qed.
