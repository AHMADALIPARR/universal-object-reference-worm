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
           rewrite Hland in EB. rewrite (Z.eqb_refl B) in EB. discriminate.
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

(* ------------------------------------------------------------------ *)
(* Galois connection: A ⊆ down B  <->  B ⊆ up A (for well-formed A, B). *)
(* ------------------------------------------------------------------ *)

Lemma galois : forall ctx A B,
  wf_obj ctx A -> wf_attr ctx B ->
  (bsub A (down ctx B) <-> bsub B (up ctx A)).
Proof.
  intros ctx A B HwA HwB. split.
  - intros H. apply bsub_testbit. intros n Hn HBn.
    unfold up. destruct (up_aux_spec ctx (nobj ctx) A n Hn) as [_ Hmpr]. apply Hmpr.
    split.
    + assert (Hones : Z.testbit (Z.ones (Z.of_nat (nattr ctx))) n = true)
        by (apply (bsub_testbit_mp B _ n HwB Hn HBn)).
      destruct (testbit_ones_nat_false _ _ Hones) as [_ Hlt]. exact Hlt.
    + intros i Hi1 Hi2 HAi.
      assert (Hdown : Z.testbit (down ctx B) i = true)
        by (apply (bsub_testbit_mp A _ i H Hi1 HAi)).
      unfold down in Hdown.
      destruct (down_aux_spec ctx (nobj ctx) B i Hi1) as [Hmp _].
      destruct (Hmp Hdown) as [_ Hall]. apply Hall. exact HBn.
  - intros H. apply bsub_testbit. intros n Hn HAn.
    unfold down. destruct (down_aux_spec ctx (nobj ctx) B n Hn) as [_ Hmpr]. apply Hmpr.
    split.
    + assert (Hones : Z.testbit (Z.ones (Z.of_nat (nobj ctx))) n = true)
        by (apply (bsub_testbit_mp A _ n HwA Hn HAn)).
      destruct (testbit_ones_nat_false _ _ Hones) as [_ Hlt]. exact Hlt.
    + intros j HjB.
      assert (Hj : 0 <= j) by (apply (testbit_true_nonneg B j HjB)).
      assert (Hup : Z.testbit (up ctx A) j = true)
        by (apply (bsub_testbit_mp B _ j H Hj HjB)).
      unfold up in Hup.
      destruct (up_aux_spec ctx (nobj ctx) A j Hj) as [Hmp _].
      destruct (Hmp Hup) as [_ Hall]. apply Hall.
      * exact Hn.
      * destruct (testbit_ones_nat_false _ _
                    (bsub_testbit_mp A _ n HwA Hn HAn)) as [_ Hlt]. exact Hlt.
      * exact HAn.
Qed.

(* ------------------------------------------------------------------ *)
(* Closure-operator laws: extensive, monotone, idempotent.             *)
(* ------------------------------------------------------------------ *)

Lemma cl_extensive : forall ctx A, wf_obj ctx A -> bsub A (cl ctx A).
Proof.
  intros ctx A HwA. unfold cl.
  apply (proj2 (galois ctx A (up ctx A) HwA (up_range ctx A))).
  apply bsub_refl.
Qed.

Lemma icl_extensive : forall ctx B, wf_attr ctx B -> bsub B (icl ctx B).
Proof.
  intros ctx B HwB. unfold icl.
  apply (proj1 (galois ctx (down ctx B) B (down_range ctx B) HwB)).
  apply bsub_refl.
Qed.

Lemma up_antitone : forall ctx A A',
  wf_obj ctx A -> wf_obj ctx A' -> bsub A A' -> bsub (up ctx A') (up ctx A).
Proof.
  intros ctx A A' HwA HwA' Hle.
  apply (proj1 (galois ctx A (up ctx A') HwA (up_range ctx A'))).
  apply (bsub_trans _ A' _ Hle).
  apply cl_extensive. exact HwA'.
Qed.

Lemma down_antitone : forall ctx B B',
  wf_attr ctx B -> wf_attr ctx B' -> bsub B B' -> bsub (down ctx B') (down ctx B).
Proof.
  intros ctx B B' HwB HwB' Hle.
  apply (proj2 (galois ctx (down ctx B') B (down_range ctx B') HwB)).
  apply (bsub_trans _ B' _ Hle).
  apply icl_extensive. exact HwB'.
Qed.

Lemma cl_mono : forall ctx A A',
  wf_obj ctx A -> wf_obj ctx A' -> bsub A A' -> bsub (cl ctx A) (cl ctx A').
Proof.
  intros ctx A A' HwA HwA' Hle. unfold cl.
  apply down_antitone.
  - apply up_range.
  - apply up_range.
  - apply up_antitone; assumption.
Qed.

Lemma icl_mono : forall ctx B B',
  wf_attr ctx B -> wf_attr ctx B' -> bsub B B' -> bsub (icl ctx B) (icl ctx B').
Proof.
  intros ctx B B' HwB HwB' Hle. unfold icl.
  apply up_antitone.
  - apply down_range.
  - apply down_range.
  - apply down_antitone; assumption.
Qed.

(* Galois identities: up . down . up = up, down . up . down = down. *)
Lemma up_down_up : forall ctx A,
  wf_obj ctx A -> up ctx (down ctx (up ctx A)) = up ctx A.
Proof.
  intros ctx A HwA. apply bsub_antisym.
  - apply up_antitone.
    + exact HwA.
    + apply down_range.
    + apply cl_extensive. exact HwA.
  - apply icl_extensive. apply up_range.
Qed.

Lemma down_up_down : forall ctx B,
  wf_attr ctx B -> down ctx (up ctx (down ctx B)) = down ctx B.
Proof.
  intros ctx B HwB. apply bsub_antisym.
  - apply (proj2 (galois ctx (down ctx (up ctx (down ctx B))) B
                   (down_range ctx (up ctx (down ctx B))) HwB)).
    rewrite up_down_up by (apply down_range).
    apply icl_extensive. exact HwB.
  - apply cl_extensive. apply down_range.
Qed.

Lemma cl_idem : forall ctx A, wf_obj ctx A -> cl ctx (cl ctx A) = cl ctx A.
Proof.
  intros ctx A HwA. unfold cl. rewrite up_down_up by exact HwA. reflexivity.
Qed.

Lemma icl_idem : forall ctx B, wf_attr ctx B -> icl ctx (icl ctx B) = icl ctx B.
Proof.
  intros ctx B HwB. unfold icl. rewrite down_up_down by exact HwB. reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* Closed extents / intents, Kernel K, spectral residue.               *)
(* ------------------------------------------------------------------ *)

Definition closed (ctx : Context) (A : Z) : Prop := cl ctx A = A.
Definition closed_intent (ctx : Context) (B : Z) : Prop := icl ctx B = B.

Lemma closed_cl : forall ctx A, wf_obj ctx A -> closed ctx (cl ctx A).
Proof. intros ctx A HwA. unfold closed. apply cl_idem. exact HwA. Qed.

Lemma closed_intent_icl : forall ctx B, wf_attr ctx B -> closed_intent ctx (icl ctx B).
Proof. intros ctx B HwB. unfold closed_intent. apply icl_idem. exact HwB. Qed.

Lemma closed_wf : forall ctx A, closed ctx A -> wf_obj ctx A.
Proof.
  intros ctx A H. unfold closed in H. rewrite <- H. unfold cl. apply down_range.
Qed.

Lemma closed_intent_wf : forall ctx B, closed_intent ctx B -> wf_attr ctx B.
Proof.
  intros ctx B H. unfold closed_intent in H. rewrite <- H. unfold icl. apply up_range.
Qed.

(* Kernel K: the least closed extent -- the bottom concept's extent.
   Spectral residue: what the closure adds beyond A (zero iff A closed). *)
Definition kernel (ctx : Context) : Z := cl ctx 0.
Definition sres (ctx : Context) (A : Z) : Z := Z.ldiff (cl ctx A) A.

Lemma kernel_closed : forall ctx, closed ctx (kernel ctx).
Proof. intros ctx. unfold kernel. apply closed_cl. apply wf_obj_zero. Qed.

Lemma kernel_least : forall ctx A, closed ctx A -> bsub (kernel ctx) A.
Proof.
  intros ctx A Hcl. unfold kernel. rewrite <- Hcl. apply cl_mono.
  - apply wf_obj_zero.
  - apply closed_wf. exact Hcl.
  - apply bsub_0_l.
Qed.

Lemma ldiff_eq_0 : forall a b, Z.ldiff a b = 0 <-> bsub a b.
Proof.
  intros a b. split.
  - intros H. apply bsub_testbit. intros n Hn Ha.
    assert (Ht : Z.testbit (Z.ldiff a b) n = false)
      by (rewrite H; apply Z.testbit_0_l).
    rewrite Z.ldiff_spec in Ht. rewrite Ha in Ht. simpl in Ht.
    destruct (Z.testbit b n) eqn:EB; [reflexivity | discriminate].
  - intros H. apply Z.bits_inj. intros n. rewrite Z.ldiff_spec. rewrite Z.testbit_0_l.
    destruct (Z.testbit a n) eqn:Ea; [|reflexivity].
    assert (Hn : 0 <= n) by (apply (testbit_true_nonneg a n Ea)).
    assert (Hb : Z.testbit b n = true) by (apply (bsub_testbit_mp a b n H Hn Ea)).
    rewrite Hb. reflexivity.
Qed.

Lemma sres_zero_iff_closed : forall ctx A,
  wf_obj ctx A -> (sres ctx A = 0 <-> closed ctx A).
Proof.
  intros ctx A HwA. unfold sres, closed. split.
  - intros H. apply bsub_antisym.
    + apply (proj1 (ldiff_eq_0 (cl ctx A) A) H).
    + apply cl_extensive. exact HwA.
  - intros H. rewrite H. apply Z.ldiff_diag.
Qed.

Lemma kernel_sres : forall ctx, sres ctx (kernel ctx) = 0.
Proof.
  intros ctx.
  assert (Hw : wf_obj ctx (kernel ctx)) by (apply closed_wf; apply kernel_closed).
  apply (proj2 (sres_zero_iff_closed ctx (kernel ctx) Hw)).
  apply kernel_closed.
Qed.

(* The bottom concept's intent is the full attribute set. *)
Lemma up_kernel : forall ctx, up ctx (kernel ctx) = Z.ones (Z.of_nat (nattr ctx)).
Proof.
  intros ctx. unfold kernel, cl. rewrite up_down_up by (apply wf_obj_zero).
  apply up_zero.
Qed.

(* ------------------------------------------------------------------ *)
(* Concept lattice on closed extents: meet = closure of intersection, *)
(* join = closure of union, bottom = Kernel K, top = all objects.     *)
(* ------------------------------------------------------------------ *)

Definition cmeet (ctx : Context) (A B : Z) : Z := cl ctx (Z.land A B).
Definition cjoin (ctx : Context) (A B : Z) : Z := cl ctx (Z.lor A B).
Definition cbot (ctx : Context) : Z := kernel ctx.
Definition ctop (ctx : Context) : Z := Z.ones (Z.of_nat (nobj ctx)).

Lemma wf_obj_land : forall ctx A B,
  wf_obj ctx A -> wf_obj ctx (Z.land A B).
Proof.
  intros ctx A B HwA. unfold wf_obj in *.
  apply (bsub_trans _ A _). apply bsub_land_lower1. exact HwA.
Qed.

Lemma wf_obj_lor : forall ctx A B,
  wf_obj ctx A -> wf_obj ctx B -> wf_obj ctx (Z.lor A B).
Proof.
  intros ctx A B HwA HwB. unfold wf_obj in *.
  apply bsub_lor_least; assumption.
Qed.

Lemma cmeet_closed : forall ctx A B,
  wf_obj ctx A -> wf_obj ctx B -> closed ctx (cmeet ctx A B).
Proof.
  intros ctx A B HwA HwB. unfold cmeet. apply closed_cl. apply wf_obj_land. exact HwA.
Qed.

Lemma cjoin_closed : forall ctx A B,
  wf_obj ctx A -> wf_obj ctx B -> closed ctx (cjoin ctx A B).
Proof.
  intros ctx A B HwA HwB. unfold cjoin. apply closed_cl. apply wf_obj_lor; assumption.
Qed.

(* Meet is the greatest lower bound among closed extents. *)
Lemma cmeet_lower1 : forall ctx A B,
  closed ctx A -> closed ctx B -> bsub (cmeet ctx A B) A.
Proof.
  intros ctx A B HA HB. unfold cmeet. rewrite <- HA at 2. apply cl_mono.
  - apply wf_obj_land. apply closed_wf. exact HA.
  - apply closed_wf. exact HA.
  - apply bsub_land_lower1.
Qed.

Lemma cmeet_lower2 : forall ctx A B,
  closed ctx A -> closed ctx B -> bsub (cmeet ctx A B) B.
Proof.
  intros ctx A B HA HB. unfold cmeet. rewrite <- HB at 2. apply cl_mono.
  - apply wf_obj_land. apply closed_wf. exact HA.
  - apply closed_wf. exact HB.
  - apply bsub_land_lower2.
Qed.

Lemma cmeet_greatest : forall ctx A B C,
  closed ctx A -> closed ctx B -> closed ctx C ->
  bsub C A -> bsub C B -> bsub C (cmeet ctx A B).
Proof.
  intros ctx A B C HA HB HC HCA HCB. unfold cmeet. rewrite <- HC. apply cl_mono.
  - apply closed_wf. exact HC.
  - apply wf_obj_land. apply closed_wf. exact HA.
  - apply bsub_land_greatest; assumption.
Qed.

(* Join is the least upper bound among closed extents. *)
Lemma cjoin_upper1 : forall ctx A B,
  closed ctx A -> closed ctx B -> bsub A (cjoin ctx A B).
Proof.
  intros ctx A B HA HB. unfold cjoin. rewrite <- HA at 1. apply cl_mono.
  - apply closed_wf. exact HA.
  - apply wf_obj_lor; apply closed_wf; assumption.
  - apply bsub_lor_upper1.
Qed.

Lemma cjoin_upper2 : forall ctx A B,
  closed ctx A -> closed ctx B -> bsub B (cjoin ctx A B).
Proof.
  intros ctx A B HA HB. unfold cjoin. rewrite <- HB at 1. apply cl_mono.
  - apply closed_wf. exact HB.
  - apply wf_obj_lor; apply closed_wf; assumption.
  - apply bsub_lor_upper2.
Qed.

Lemma cjoin_least : forall ctx A B C,
  closed ctx A -> closed ctx B -> closed ctx C ->
  bsub A C -> bsub B C -> bsub (cjoin ctx A B) C.
Proof.
  intros ctx A B C HA HB HC HAC HBC. unfold cjoin. rewrite <- HC. apply cl_mono.
  - apply wf_obj_lor; apply closed_wf; assumption.
  - apply closed_wf. exact HC.
  - apply bsub_lor_least; assumption.
Qed.

Lemma cmeet_comm : forall ctx A B, cmeet ctx A B = cmeet ctx B A.
Proof. intros ctx A B. unfold cmeet. rewrite Z.land_comm. reflexivity. Qed.

Lemma cjoin_comm : forall ctx A B, cjoin ctx A B = cjoin ctx B A.
Proof. intros ctx A B. unfold cjoin. rewrite Z.lor_comm. reflexivity. Qed.

Lemma cmeet_idem : forall ctx A, closed ctx A -> cmeet ctx A A = A.
Proof. intros ctx A HA. unfold cmeet. rewrite Z.land_diag. exact HA. Qed.

Lemma cjoin_idem : forall ctx A, closed ctx A -> cjoin ctx A A = A.
Proof. intros ctx A HA. unfold cjoin. rewrite Z.lor_diag. exact HA. Qed.

Lemma cmeet_assoc : forall ctx A B C,
  closed ctx A -> closed ctx B -> closed ctx C ->
  cmeet ctx (cmeet ctx A B) C = cmeet ctx A (cmeet ctx B C).
Proof.
  intros ctx A B C HA HB HC.
  assert (HwA := closed_wf ctx A HA).
  assert (HwB := closed_wf ctx B HB).
  assert (HwC := closed_wf ctx C HC).
  assert (HAB := cmeet_closed ctx A B HwA HwB).
  assert (HBC := cmeet_closed ctx B C HwB HwC).
  assert (HLHS := cmeet_closed ctx (cmeet ctx A B) C (closed_wf ctx _ HAB) HwC).
  assert (HRHS := cmeet_closed ctx A (cmeet ctx B C) HwA (closed_wf ctx _ HBC)).
  apply bsub_antisym.
  - (* LHS ⊆ RHS: LHS is below A and below (B ∧ C). *)
    apply cmeet_greatest; try assumption.
    + apply (bsub_trans _ (cmeet ctx A B) _).
      * apply cmeet_lower1; assumption.
      * apply cmeet_lower1; assumption.
    + apply cmeet_greatest; try assumption.
      * apply (bsub_trans _ (cmeet ctx A B) _).
        -- apply cmeet_lower1; assumption.
        -- apply cmeet_lower2; assumption.
      * apply cmeet_lower2; assumption.
  - (* RHS ⊆ LHS: RHS is below (A ∧ B) and below C. *)
    apply cmeet_greatest; try assumption.
    + apply cmeet_greatest; try assumption.
      * apply cmeet_lower1; assumption.
      * apply (bsub_trans _ (cmeet ctx B C) _).
        -- apply cmeet_lower2; assumption.
        -- apply cmeet_lower1; assumption.
    + apply (bsub_trans _ (cmeet ctx B C) _).
      * apply cmeet_lower2; assumption.
      * apply cmeet_lower2; assumption.
Qed.

Lemma cjoin_assoc : forall ctx A B C,
  closed ctx A -> closed ctx B -> closed ctx C ->
  cjoin ctx (cjoin ctx A B) C = cjoin ctx A (cjoin ctx B C).
Proof.
  intros ctx A B C HA HB HC.
  assert (HwA := closed_wf ctx A HA).
  assert (HwB := closed_wf ctx B HB).
  assert (HwC := closed_wf ctx C HC).
  assert (HAB := cjoin_closed ctx A B HwA HwB).
  assert (HBC := cjoin_closed ctx B C HwB HwC).
  assert (HLHS := cjoin_closed ctx (cjoin ctx A B) C (closed_wf ctx _ HAB) HwC).
  assert (HRHS := cjoin_closed ctx A (cjoin ctx B C) HwA (closed_wf ctx _ HBC)).
  apply bsub_antisym.
  - (* LHS ⊆ RHS: (A ∨ B) and C are both below RHS. *)
    apply cjoin_least; try assumption.
    + apply cjoin_least; try assumption.
      * apply cjoin_upper1; assumption.
      * apply (bsub_trans _ (cjoin ctx B C) _).
        -- apply cjoin_upper1; assumption.
        -- apply cjoin_upper2; assumption.
    + apply (bsub_trans _ (cjoin ctx B C) _).
      * apply cjoin_upper2; assumption.
      * apply cjoin_upper2; assumption.
  - (* RHS ⊆ LHS: A and (B ∨ C) are both below LHS. *)
    apply cjoin_least; try assumption.
    + apply (bsub_trans _ (cjoin ctx A B) _).
      * apply cjoin_upper1; assumption.
      * apply cjoin_upper1; assumption.
    + apply cjoin_least; try assumption.
      * apply (bsub_trans _ (cjoin ctx A B) _).
        -- apply cjoin_upper2; assumption.
        -- apply cjoin_upper1; assumption.
      * apply cjoin_upper2; assumption.
Qed.

Lemma cmeet_absorb : forall ctx A B,
  closed ctx A -> closed ctx B -> cmeet ctx A (cjoin ctx A B) = A.
Proof.
  intros ctx A B HA HB. apply bsub_antisym.
  - apply cmeet_lower1; [exact HA | apply cjoin_closed;
      apply closed_wf; assumption].
  - apply cmeet_greatest; [exact HA | apply cjoin_closed;
      apply closed_wf; assumption | exact HA | apply bsub_refl |
      apply cjoin_upper1; assumption].
Qed.

Lemma cjoin_absorb : forall ctx A B,
  closed ctx A -> closed ctx B -> cjoin ctx A (cmeet ctx A B) = A.
Proof.
  intros ctx A B HA HB. apply bsub_antisym.
  - apply cjoin_least; [exact HA | apply cmeet_closed;
      apply closed_wf; assumption | exact HA | apply bsub_refl |
      apply cmeet_lower1; assumption].
  - apply cjoin_upper1; [exact HA | apply cmeet_closed;
      apply closed_wf; assumption].
Qed.

Lemma cbot_closed : forall ctx, closed ctx (cbot ctx).
Proof. intros ctx. unfold cbot. apply kernel_closed. Qed.

Lemma cbot_least : forall ctx A, closed ctx A -> bsub (cbot ctx) A.
Proof. intros ctx A HA. unfold cbot. apply kernel_least. exact HA. Qed.

Lemma ctop_closed : forall ctx, closed ctx (ctop ctx).
Proof.
  intros ctx. unfold closed, ctop. apply bsub_antisym.
  - unfold cl. apply down_range.
  - apply cl_extensive. apply wf_obj_ones.
Qed.

Lemma ctop_greatest : forall ctx A, closed ctx A -> bsub A (ctop ctx).
Proof.
  intros ctx A HA. unfold ctop. rewrite <- HA. unfold cl. apply down_range.
Qed.

Lemma cmeet_bot : forall ctx A, closed ctx A -> cmeet ctx A (cbot ctx) = cbot ctx.
Proof.
  intros ctx A HA. apply bsub_antisym.
  - apply cmeet_lower2; [exact HA | apply cbot_closed].
  - apply cbot_least. apply cmeet_closed;
      [apply closed_wf; exact HA | apply closed_wf; apply cbot_closed].
Qed.

Lemma cjoin_top : forall ctx A, closed ctx A -> cjoin ctx A (ctop ctx) = ctop ctx.
Proof.
  intros ctx A HA. apply bsub_antisym.
  - apply ctop_greatest. apply cjoin_closed;
      [apply closed_wf; exact HA | apply closed_wf; apply ctop_closed].
  - apply cjoin_upper2; [exact HA | apply ctop_closed].
Qed.

(* ------------------------------------------------------------------ *)
(* Obligation closure, sound derivation, composition, refinement.      *)
(* ------------------------------------------------------------------ *)

Definition obl_closure (ctx : Context) (O : Z) : Z := cl ctx O.

Lemma obl_closure_extensive : forall ctx O,
  wf_obj ctx O -> bsub O (obl_closure ctx O).
Proof. intros ctx O H. unfold obl_closure. apply cl_extensive. exact H. Qed.

Lemma obl_closure_mono : forall ctx O O',
  wf_obj ctx O -> wf_obj ctx O' -> bsub O O' ->
  bsub (obl_closure ctx O) (obl_closure ctx O').
Proof.
  intros ctx O O' Hw Hw' Hle. unfold obl_closure. apply cl_mono; assumption.
Qed.

Lemma obl_closure_idem : forall ctx O,
  wf_obj ctx O -> obl_closure ctx (obl_closure ctx O) = obl_closure ctx O.
Proof. intros ctx O H. unfold obl_closure. apply cl_idem. exact H. Qed.

(* A derivation step is sound when it never goes below its input, never
   goes beyond the Galois closure, and is monotone: it preserves the
   order and never weakens a proven proposition. *)
Definition sound_step (ctx : Context) (d : Z -> Z) : Prop :=
  (forall A, wf_obj ctx A -> bsub A (d A)) /\
  (forall A, wf_obj ctx A -> bsub (d A) (cl ctx A)) /\
  (forall A B, wf_obj ctx A -> wf_obj ctx B -> bsub A B -> bsub (d A) (d B)).

Lemma wf_obj_of_sound : forall ctx d A,
  sound_step ctx d -> wf_obj ctx A -> wf_obj ctx (d A).
Proof.
  intros ctx d A [Hext [Hbound _]] HwA. unfold wf_obj in *.
  apply (bsub_trans _ (cl ctx A) _).
  - exact (Hbound A HwA).
  - unfold cl. apply down_range.
Qed.

Lemma cl_sound_step : forall ctx, sound_step ctx (cl ctx).
Proof.
  intros ctx. repeat split.
  - intros A HwA. apply cl_extensive. exact HwA.
  - intros A HwA. apply bsub_refl.
  - intros A B HwA HwB Hle. apply cl_mono; assumption.
Qed.

Lemma sound_step_compose : forall ctx d1 d2,
  sound_step ctx d1 -> sound_step ctx d2 ->
  sound_step ctx (fun A => d1 (d2 A)).
Proof.
  intros ctx d1 d2 [H1e [H1b H1m]] [H2e [H2b H2m]].
  assert (H2wf : forall A, wf_obj ctx A -> wf_obj ctx (d2 A)).
  { intros A HwA. apply (wf_obj_of_sound ctx d2 A).
    - repeat split; assumption.
    - exact HwA. }
  repeat split.
  - intros A HwA. apply (bsub_trans _ (d2 A) _).
    + apply H2e. exact HwA.
    + apply H1e. apply H2wf. exact HwA.
  - intros A HwA. apply (bsub_trans _ (d1 (cl ctx A)) _).
    + apply H1m.
      * apply H2wf. exact HwA.
      * apply closed_wf. apply closed_cl. exact HwA.
      * apply H2b. exact HwA.
    + apply (bsub_trans _ (cl ctx (cl ctx A)) _).
      * apply H1b. apply closed_wf. apply closed_cl. exact HwA.
      * rewrite cl_idem by exact HwA. apply bsub_refl.
  - intros A B HwA HwB Hle. apply H1m.
    + apply H2wf. exact HwA.
    + apply H2wf. exact HwB.
    + apply H2m; assumption.
Qed.

(* Refinement: an implementation refines a specification when its
   extent lies inside the specification's extent. *)
Definition refines (ctx : Context) (I S : Z) : Prop := bsub I S.

Lemma refines_refl : forall ctx I, refines ctx I I.
Proof. intros ctx I. unfold refines. apply bsub_refl. Qed.

Lemma refines_trans : forall ctx I S T,
  refines ctx I S -> refines ctx S T -> refines ctx I T.
Proof.
  intros ctx I S T H1 H2. unfold refines in *.
  apply (bsub_trans _ S _ H1 H2).
Qed.

(* Strengthening the implementation preserves refinement. *)
Lemma refines_impl_mono : forall ctx I I' S,
  bsub I' I -> refines ctx I S -> refines ctx I' S.
Proof.
  intros ctx I I' S Hle Href. unfold refines in *.
  apply (bsub_trans _ I _ Hle Href).
Qed.

(* Weakening the specification preserves refinement. *)
Lemma refines_spec_weakening : forall ctx I S S',
  refines ctx I S -> bsub S S' -> refines ctx I S'.
Proof.
  intros ctx I S S' Href Hle. unfold refines in *.
  apply (bsub_trans _ S _ Href Hle).
Qed.

Lemma refines_meet : forall ctx I J S T,
  wf_obj ctx I -> wf_obj ctx J -> wf_obj ctx S -> wf_obj ctx T ->
  refines ctx I S -> refines ctx J T ->
  refines ctx (cmeet ctx I J) (cmeet ctx S T).
Proof.
  intros ctx I J S T HwI HwJ HwS HwT HI HJ.
  unfold refines in *. unfold cmeet. apply cl_mono.
  - apply wf_obj_land. exact HwI.
  - apply wf_obj_land. exact HwS.
  - apply bsub_land_greatest.
    + apply (bsub_trans _ I _). apply bsub_land_lower1. exact HI.
    + apply (bsub_trans _ J _). apply bsub_land_lower2. exact HJ.
Qed.

(* ------------------------------------------------------------------ *)
(* Correspondence with lattice/lattice.rkt: one Z word is one 60-bit   *)
(* FxVector word; WORD-MASK keeps words non-negative. intent-up is    *)
(* bitwise AND over the rows (up), extent-down is the subset test      *)
(* (down), galois-close is (cl, up).                                   *)
(* ------------------------------------------------------------------ *)

Definition word_mask : Z := Z.ones 60.

Lemma word_mask_value : word_mask = 1152921504606846975.
Proof. reflexivity. Qed.

Definition intent_up (ctx : Context) (A : Z) : Z := up ctx A.
Definition extent_down (ctx : Context) (B : Z) : Z := down ctx B.
Definition galois_close (ctx : Context) (A : Z) : Z * Z := (cl ctx A, up ctx A).

Lemma galois_close_fst : forall ctx A, fst (galois_close ctx A) = cl ctx A.
Proof. intros ctx A. reflexivity. Qed.

Lemma galois_close_snd : forall ctx A, snd (galois_close ctx A) = up ctx A.
Proof. intros ctx A. reflexivity. Qed.

(* ------------------------------------------------------------------ *)
(* Binary-integer sanity: the ZM-02 modulus (~9.5e11) that OOM-killed *)
(* the unary-nat statement in ZMCandidates.v is cheap over Z.          *)
(* ------------------------------------------------------------------ *)

Theorem zm02_modulus_Z : 977 * 983 * 991 * 997 = 948892238557.
Proof. reflexivity. Qed.

Theorem zm02_crt_sum_Z : (123456789 + 987654321) mod 948892238557 = 1111111110.
Proof. reflexivity. Qed.
