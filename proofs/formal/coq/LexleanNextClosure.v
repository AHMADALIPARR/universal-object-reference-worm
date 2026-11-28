(* Copyright (C) 2026 AHMADALIPARR
   SPDX-License-Identifier: AGPL-3.0-only *)
(* LexleanNextClosure.v -- Ganter's NextClosure enumeration for the
   LEXLEAN SYMBOLIC INVARIANT LATTICE (companion to LexleanLattice.v).
   Coq counterpart of lattice/next-closure.rkt: close-intent,
   lectic-candidate, lectic-valid?, next-concept, all-concepts -- every
   formal concept in canonical lectic order.
   Proved here: the lectic order is a strict order (irreflexive,
   transitive); the lectic candidate agrees with its source below the
   differing attribute and contains it; a next concept, when it
   exists, is a closed intent lectically greater than its source;
   the enumerated list has no duplicates and every listed intent is
   closed; and the core of the completeness argument
   (lectic_candidate_valid_of_greater): from any closed intent B
   lectically greater than A, the candidate at the least differing
   attribute is valid. COMPLETENESS itself (every closed intent is
   enumerated) is stated below as nextclosure_complete -- a
   DEFINITION of the proposition, NOT a proved theorem: the remaining
   step (the descending search returns the lectically LEAST greater
   closed intent) is not proved here and is labelled as such.
   Appended: the Jaccard lattice kernel (popcount, jaccard with
   symmetry / nonnegativity / <= 1 / zero-iff / reflexivity) and the
   L1-normalized spectral power iteration (qsum/qdot, nonnegativity,
   zero preservation, L1-simplex preservation, scale-invariance of
   the normalized step; the raw dot products are homogeneous --
   qdot_scal). The Racket L2 normalization is not in Q and is not
   claimed.
   No Admitted, no admit, no Abort, no Axiom. Stdlib only. *)
Require Import Coq.ZArith.ZArith.
Require Import Coq.Bool.Bool.
Require Import Coq.Lists.List.
Require Import Lia.
Require Import Formal.LexleanLattice.
Import ListNotations.
Open Scope Z_scope.

(* Close an intent (Racket close-intent): the extent is down B, the
   intent is the intent closure icl B. *)
Definition close_intent (ctx : Context) (B : Z) : Z := icl ctx B.

Definition close_concept (ctx : Context) (B : Z) : Z * Z :=
  (down ctx B, icl ctx B).

Lemma close_concept_fst : forall ctx B, fst (close_concept ctx B) = down ctx B.
Proof. intros ctx B. reflexivity. Qed.

Lemma close_concept_snd : forall ctx B, snd (close_concept ctx B) = icl ctx B.
Proof. intros ctx B. reflexivity. Qed.

(* ------------------------------------------------------------------ *)
(* Lectic order: A < B iff at the least differing attribute i, A has *)
(* 0 and B has 1.                                                      *)
(* ------------------------------------------------------------------ *)

Definition lectic_lt_at (ctx : Context) (A B i : Z) : Prop :=
  0 <= i < Z.of_nat (nattr ctx) /\
  Z.testbit A i = false /\
  Z.testbit B i = true /\
  (forall j, 0 <= j < i -> Z.testbit A j = Z.testbit B j).

Definition lectic_lt (ctx : Context) (A B : Z) : Prop :=
  exists i, lectic_lt_at ctx A B i.

Lemma lectic_lt_irrefl : forall ctx A, ~ lectic_lt ctx A A.
Proof.
  intros ctx A [i [_ [HA [HB _]]]]. rewrite HA in HB. discriminate.
Qed.

Lemma lectic_lt_trans : forall ctx A B C,
  lectic_lt ctx A B -> lectic_lt ctx B C -> lectic_lt ctx A C.
Proof.
  intros ctx A B C [i Hi] [k Hk].
  destruct Hi as [Hi1 [Hi2 [Hi3 Hi4]]].
  destruct Hk as [Hk1 [Hk2 [Hk3 Hk4]]].
  assert (i < k \/ i = k \/ k < i) as [Hlt|[Heq|Hgt]] by lia.
  - (* i < k: the least difference between A and C is i. *)
    exists i. split; [exact Hi1|]. split; [exact Hi2|]. split.
    + rewrite <- (Hk4 i) by lia. exact Hi3.
    + intros j [Hj1 Hj2]. rewrite (Hi4 j) by lia. apply Hk4. lia.
  - subst k. rewrite Hi3 in Hk2. discriminate.
  - (* k < i: the least difference between A and C is k. *)
    exists k. split; [exact Hk1|]. split.
    + rewrite (Hi4 k) by lia. exact Hk2.
    + split; [exact Hk3|].
      intros j [Hj1 Hj2]. rewrite (Hi4 j) by lia. apply Hk4. lia.
Qed.

(* ------------------------------------------------------------------ *)
(* Lectic candidate: (A ∩ {0, ..., j-1}) ∪ {j}.                       *)
(* ------------------------------------------------------------------ *)

Definition lectic_candidate (ctx : Context) (A j : Z) : Z :=
  Z.lor (Z.land A (Z.ones j)) (Z.shiftl 1 j).

Lemma lectic_candidate_spec : forall ctx A j t,
  0 <= j -> 0 <= t ->
  Z.testbit (lectic_candidate ctx A j) t =
  (if Z.ltb t j then Z.testbit A t else if Z.eqb t j then true else false)%bool.
Proof.
  intros ctx A j t Hj Ht. unfold lectic_candidate.
  rewrite Z.lor_spec, Z.land_spec.
  destruct (Z.ltb t j) eqn:Elt.
  - apply Z.ltb_lt in Elt.
    rewrite (testbit_ones_true j t ltac:(lia) Ht Elt).
    rewrite testbit_singleton by exact Ht.
    destruct (Z.testbit A t) eqn:EAt; destruct ((t =? j)%Z) eqn:EE;
      simpl; try reflexivity; apply Z.eqb_eq in EE; lia.
  - apply Z.ltb_ge in Elt.
    assert (Hones : Z.testbit (Z.ones j) t = false).
    { destruct (Z.testbit (Z.ones j) t) eqn:Eo; [|reflexivity].
      rewrite Z.testbit_ones in Eo by exact Hj. apply andb_true_iff in Eo.
      destruct Eo as [_ Eo2]. apply Z.ltb_lt in Eo2. lia. }
    rewrite Hones. rewrite testbit_singleton by exact Ht.
    destruct (Z.testbit A t); destruct ((t =? j)%Z); reflexivity.
Qed.

Lemma lectic_candidate_below : forall ctx A j t,
  0 <= j -> 0 <= t -> t < j ->
  Z.testbit (lectic_candidate ctx A j) t = Z.testbit A t.
Proof.
  intros ctx A j t Hj Ht Htj.
  rewrite lectic_candidate_spec by assumption.
  rewrite (proj2 (Z.ltb_lt t j) Htj). reflexivity.
Qed.

Lemma lectic_candidate_at : forall ctx A j,
  0 <= j -> Z.testbit (lectic_candidate ctx A j) j = true.
Proof.
  intros ctx A j Hj. rewrite lectic_candidate_spec by exact Hj.
  rewrite (proj2 (Z.ltb_ge j j) ltac:(lia)). rewrite (Z.eqb_refl j). reflexivity.
Qed.

Lemma lectic_candidate_wf : forall ctx A j,
  wf_attr ctx A -> 0 <= j -> j < Z.of_nat (nattr ctx) ->
  wf_attr ctx (lectic_candidate ctx A j).
Proof.
  intros ctx A j HwA Hj1 Hj2. unfold wf_attr in *.
  apply bsub_testbit. intros n Hn H.
  rewrite lectic_candidate_spec in H by assumption.
  destruct (Z.ltb n j) eqn:Elt.
  - apply Z.ltb_lt in Elt. simpl in H.
    apply (bsub_testbit_mp _ _ _ HwA Hn H).
  - apply Z.ltb_ge in Elt.
    destruct (Z.eqb n j) eqn:EE; simpl in H.
    + apply Z.eqb_eq in EE. subst n. apply testbit_ones_nat_true; assumption.
    + discriminate.
Qed.

(* ------------------------------------------------------------------ *)
(* Lectic validity: the closed candidate adds no attribute < j.        *)
(* ------------------------------------------------------------------ *)

Definition lectic_valid (ctx : Context) (A j : Z) : Prop :=
  forall t, 0 <= t -> t < j ->
    Z.testbit (close_intent ctx (lectic_candidate ctx A j)) t = Z.testbit A t.

Fixpoint valid_aux (ctx : Context) (A C : Z) (k : nat) : bool :=
  match k with
  | O => true
  | S k' => Bool.eqb (Z.testbit C (Z.of_nat k')) (Z.testbit A (Z.of_nat k'))
            && valid_aux ctx A C k'
  end.

Lemma valid_aux_spec : forall ctx A C k,
  valid_aux ctx A C k = true <->
  (forall t, 0 <= t -> t < Z.of_nat k -> Z.testbit C t = Z.testbit A t).
Proof.
  intros ctx A C k. induction k as [|k' IH]; simpl.
  - split.
    + intros _. intros t Ht1 Ht2. lia.
    + intros _. reflexivity.
  - rewrite andb_true_iff. rewrite IH. split.
    + intros [Heq Hall] t Ht1 Ht2.
      assert (t < Z.of_nat k' \/ t = Z.of_nat k') as [Hlt|Heq2] by lia.
      * apply Hall; [exact Ht1 | exact Hlt].
      * subst t. apply Bool.eqb_prop. exact Heq.
    + intros Hall. split.
      * rewrite <- (Hall (Z.of_nat k')) by lia. apply Bool.eqb_reflx.
      * intros t Ht1 Ht2. apply Hall; [exact Ht1 | lia].
Qed.

Definition lectic_valid_b (ctx : Context) (A j : Z) : bool :=
  valid_aux ctx A (close_intent ctx (lectic_candidate ctx A j)) (Z.to_nat j).

Lemma lectic_valid_b_spec : forall ctx A j,
  0 <= j -> (lectic_valid_b ctx A j = true <-> lectic_valid ctx A j).
Proof.
  intros ctx A j Hj. unfold lectic_valid_b, lectic_valid.
  rewrite valid_aux_spec. split.
  - intros H t Ht1 Ht2. apply H; [exact Ht1|].
    rewrite Z2Nat.id by exact Hj. exact Ht2.
  - intros H t Ht1 Ht2. apply H; [exact Ht1|].
    rewrite (Z2Nat.id j Hj) in Ht2. exact Ht2.
Qed.

(* ------------------------------------------------------------------ *)
(* next-concept: descending search for the first valid candidate.      *)
(* ------------------------------------------------------------------ *)

Definition desc_indices (m : nat) : list Z := map Z.of_nat (rev (seq 0 m)).

Lemma desc_indices_bound : forall m j,
  In j (desc_indices m) -> 0 <= j < Z.of_nat m.
Proof.
  intros m j Hin. unfold desc_indices in Hin.
  apply in_map_iff in Hin. destruct Hin as [k [Hjk Hkin]].
  apply in_rev in Hkin. apply in_seq in Hkin.
  subst j. split; [apply Nat2Z.is_nonneg | apply Nat2Z.inj_lt; lia].
Qed.

Fixpoint next_aux (ctx : Context) (A : Z) (js : list Z) : option Z :=
  match js with
  | [] => None
  | j :: rest =>
      if Z.testbit A j then next_aux ctx A rest
      else let C := close_intent ctx (lectic_candidate ctx A j) in
           if lectic_valid_b ctx A j then Some C else next_aux ctx A rest
  end.

Lemma next_aux_cons : forall ctx A j rest,
  next_aux ctx A (j :: rest) =
  (if Z.testbit A j then next_aux ctx A rest
   else if lectic_valid_b ctx A j
        then Some (close_intent ctx (lectic_candidate ctx A j))
        else next_aux ctx A rest).
Proof. intros. reflexivity. Qed.

Definition next_concept (ctx : Context) (A : Z) : option Z :=
  next_aux ctx A (desc_indices (nattr ctx)).

Lemma next_aux_closed : forall ctx A js C,
  wf_attr ctx A ->
  (forall j, In j js -> 0 <= j < Z.of_nat (nattr ctx)) ->
  next_aux ctx A js = Some C -> closed_intent ctx C.
Proof.
  intros ctx A js. induction js as [|j rest IH]; intros C HwA Hbound H.
  - simpl in H. discriminate.
  - rewrite next_aux_cons in H.
    destruct (Z.testbit A j) eqn:EA.
    + apply (IH C HwA); [intros k Hk; apply Hbound; right; exact Hk | exact H].
    + destruct (lectic_valid_b ctx A j) eqn:EB.
      * injection H as Heq. subst C. unfold close_intent.
        apply closed_intent_icl. apply lectic_candidate_wf;
          [exact HwA | apply Hbound; left; reflexivity
          | apply Hbound; left; reflexivity].
      * apply (IH C HwA); [intros k Hk; apply Hbound; right; exact Hk | exact H].
Qed.

Lemma next_aux_lectic : forall ctx A js C,
  wf_attr ctx A ->
  (forall j, In j js -> 0 <= j < Z.of_nat (nattr ctx)) ->
  next_aux ctx A js = Some C -> lectic_lt ctx A C.
Proof.
  intros ctx A js. induction js as [|j rest IH]; intros C HwA Hbound H.
  - simpl in H. discriminate.
  - rewrite next_aux_cons in H.
    destruct (Hbound j (or_introl eq_refl)) as [Hj1 Hj2].
    destruct (Z.testbit A j) eqn:EA.
    + apply (IH C HwA); [intros k Hk; apply Hbound; right; exact Hk | exact H].
    + destruct (lectic_valid_b ctx A j) eqn:EB.
      * injection H as Heq. subst C. exists j. unfold lectic_lt_at.
        split; [split; [exact Hj1 | exact Hj2]|].
        split; [exact EA|]. split.
        -- assert (Hwf : wf_attr ctx (lectic_candidate ctx A j))
             by (apply lectic_candidate_wf; assumption).
           assert (Hsub : bsub (lectic_candidate ctx A j)
                            (close_intent ctx (lectic_candidate ctx A j))).
           { unfold close_intent. apply icl_extensive. exact Hwf. }
           assert (Hbit : Z.testbit (lectic_candidate ctx A j) j = true)
             by (apply lectic_candidate_at; exact Hj1).
           apply (bsub_testbit_mp _ _ _ Hsub Hj1 Hbit).
        -- intros t [Ht1 Ht2]. symmetry.
           apply (proj1 (lectic_valid_b_spec ctx A j Hj1) EB); [exact Ht1 | exact Ht2].
      * apply (IH C HwA); [intros k Hk; apply Hbound; right; exact Hk | exact H].
Qed.

Lemma next_concept_closed : forall ctx A C,
  wf_attr ctx A -> next_concept ctx A = Some C -> closed_intent ctx C.
Proof.
  intros ctx A C HwA H. unfold next_concept in H.
  apply (next_aux_closed ctx A (desc_indices (nattr ctx)) C).
  - exact HwA.
  - intros j Hj. apply desc_indices_bound. exact Hj.
  - exact H.
Qed.

Lemma next_concept_lectic : forall ctx A C,
  wf_attr ctx A -> next_concept ctx A = Some C -> lectic_lt ctx A C.
Proof.
  intros ctx A C HwA H. unfold next_concept in H.
  apply (next_aux_lectic ctx A (desc_indices (nattr ctx)) C).
  - exact HwA.
  - intros j Hj. apply desc_indices_bound. exact Hj.
  - exact H.
Qed.

(* ------------------------------------------------------------------ *)
(* Completeness core: from any closed intent B lectically greater     *)
(* than A, the candidate at the least differing attribute is valid.    *)
(* ------------------------------------------------------------------ *)

Lemma lectic_candidate_valid_of_greater : forall ctx A B i,
  closed_intent ctx A -> closed_intent ctx B ->
  lectic_lt_at ctx A B i -> lectic_valid ctx A i.
Proof.
  intros ctx A B i HA HB [Hi1 [Hi2 [Hi3 Hi4]]].
  destruct Hi1 as [Hi1a Hi1b].
  assert (HwA : wf_attr ctx A) by (apply closed_intent_wf; exact HA).
  assert (HwB : wf_attr ctx B) by (apply closed_intent_wf; exact HB).
  assert (HPB : bsub (lectic_candidate ctx A i) B).
  { apply bsub_testbit. intros n Hn H.
    rewrite lectic_candidate_spec in H by (try exact Hi1a; exact Hn).
    destruct (Z.ltb n i) eqn:Elt.
    - apply Z.ltb_lt in Elt. simpl in H.
      assert (Hi4n : Z.testbit A n = Z.testbit B n) by (apply Hi4; lia).
      rewrite <- Hi4n. exact H.
    - apply Z.ltb_ge in Elt.
      destruct (Z.eqb n i) eqn:EE; simpl in H.
      + apply Z.eqb_eq in EE. subst n. exact Hi3.
      + discriminate. }
  assert (HCB : bsub (close_intent ctx (lectic_candidate ctx A i)) B).
  { unfold close_intent. rewrite <- HB. apply icl_mono.
    - apply lectic_candidate_wf; assumption.
    - exact HwB.
    - exact HPB. }
  intros t Ht1 Ht2.
  destruct (Z.testbit (close_intent ctx (lectic_candidate ctx A i)) t) eqn:EC;
  destruct (Z.testbit A t) eqn:EA2; try reflexivity.
  - exfalso.
    assert (HBt : Z.testbit B t = true)
      by (apply (bsub_testbit_mp _ _ _ HCB Ht1 EC)).
    assert (Hi4t : Z.testbit A t = Z.testbit B t) by (apply Hi4; lia).
    rewrite <- Hi4t in HBt. rewrite EA2 in HBt. discriminate.
  - exfalso.
    assert (Hcand : Z.testbit (lectic_candidate ctx A i) t = true).
    { rewrite lectic_candidate_below by assumption. exact EA2. }
    assert (Hext : bsub (lectic_candidate ctx A i)
                     (close_intent ctx (lectic_candidate ctx A i))).
    { unfold close_intent. apply icl_extensive.
      apply lectic_candidate_wf; assumption. }
    assert (HCt : Z.testbit (close_intent ctx (lectic_candidate ctx A i)) t = true)
      by (apply (bsub_testbit_mp _ _ _ Hext Ht1 Hcand)).
    rewrite EC in HCt. discriminate.
Qed.

(* ------------------------------------------------------------------ *)
(* all-concepts: iterate next-concept from the bottom intent.          *)
(* ------------------------------------------------------------------ *)

Fixpoint all_aux (ctx : Context) (fuel : nat) (A : Z) (acc : list Z) : list Z :=
  match fuel with
  | O => acc
  | S f' => match next_concept ctx A with
            | None => A :: acc
            | Some C => all_aux ctx f' C (A :: acc)
            end
  end.

Lemma all_aux_S : forall ctx f' A acc,
  all_aux ctx (S f') A acc =
  match next_concept ctx A with
  | None => A :: acc
  | Some C => all_aux ctx f' C (A :: acc)
  end.
Proof. intros. reflexivity. Qed.

Definition all_concepts (ctx : Context) (fuel : nat) : list Z :=
  rev (all_aux ctx fuel (icl ctx 0) []).

Lemma all_aux_contains_acc : forall ctx fuel A acc C,
  In C acc -> In C (all_aux ctx fuel A acc).
Proof.
  intros ctx fuel. induction fuel as [|f' IH]; intros A acc C Hin.
  - exact Hin.
  - rewrite all_aux_S. destruct (next_concept ctx A) as [C'|].
    + apply (IH C' (A :: acc)). right. exact Hin.
    + right. exact Hin.
Qed.

Lemma all_aux_head_in : forall ctx fuel A acc,
  In A (all_aux ctx (S fuel) A acc).
Proof.
  intros ctx fuel A acc. rewrite all_aux_S.
  destruct (next_concept ctx A) as [C'|].
  - apply all_aux_contains_acc. left. reflexivity.
  - left. reflexivity.
Qed.

Lemma all_aux_nodup : forall ctx fuel A acc,
  wf_attr ctx A ->
  NoDup acc ->
  (forall C, In C acc -> lectic_lt ctx C A) ->
  NoDup (all_aux ctx fuel A acc).
Proof.
  intros ctx fuel. induction fuel as [|f' IH]; intros A acc HwA Hnd Hlt.
  - exact Hnd.
  - rewrite all_aux_S. destruct (next_concept ctx A) as [C|] eqn:EN.
    + apply (IH C (A :: acc)).
      * apply closed_intent_wf. exact (next_concept_closed ctx A C HwA EN).
      * constructor.
        -- intro Hin. exact (lectic_lt_irrefl ctx A (Hlt A Hin)).
        -- exact Hnd.
      * intros D HDin. destruct HDin as [Heq|HDin].
        -- subst D. apply (next_concept_lectic ctx A C HwA EN).
        -- apply (lectic_lt_trans ctx D A C (Hlt D HDin)
                    (next_concept_lectic ctx A C HwA EN)).
    + constructor.
      * intro Hin. exact (lectic_lt_irrefl ctx A (Hlt A Hin)).
      * exact Hnd.
Qed.

Lemma all_aux_all_closed : forall ctx fuel A acc,
  wf_attr ctx A -> closed_intent ctx A ->
  (forall C, In C acc -> closed_intent ctx C) ->
  (forall C, In C (all_aux ctx fuel A acc) -> closed_intent ctx C).
Proof.
  intros ctx fuel. induction fuel as [|f' IH]; intros A acc HwA HA Hacc C Hin.
  - exact (Hacc C Hin).
  - rewrite all_aux_S in Hin. destruct (next_concept ctx A) as [C'|] eqn:EN.
    + apply (IH C' (A :: acc)).
      * apply closed_intent_wf. exact (next_concept_closed ctx A C' HwA EN).
      * exact (next_concept_closed ctx A C' HwA EN).
      * intros D HDin. destruct HDin as [Heq|HDin]; [subst D; exact HA | apply Hacc; exact HDin].
      * exact Hin.
    + simpl in Hin. destruct Hin as [Heq|Hin]; [subst C; exact HA | apply Hacc; exact Hin].
Qed.

Lemma all_concepts_nodup : forall ctx fuel,
  NoDup (all_concepts ctx fuel).
Proof.
  intros ctx fuel. unfold all_concepts. apply NoDup_rev.
  apply (all_aux_nodup ctx fuel (icl ctx 0) []).
  - apply up_range.
  - constructor.
  - intros C Hin. destruct Hin.
Qed.

Lemma all_concepts_all_closed : forall ctx fuel C,
  In C (all_concepts ctx fuel) -> closed_intent ctx C.
Proof.
  intros ctx fuel C Hin. unfold all_concepts in Hin. apply in_rev in Hin.
  apply (all_aux_all_closed ctx fuel (icl ctx 0) []).
  - apply up_range.
  - apply closed_intent_icl. apply wf_attr_zero.
  - intros D HDin. destruct HDin.
  - exact Hin.
Qed.

Lemma all_concepts_head_in : forall ctx fuel,
  In (icl ctx 0) (all_concepts ctx (S fuel)).
Proof.
  intros ctx fuel. unfold all_concepts. rewrite <- in_rev.
  apply all_aux_head_in.
Qed.

(* COMPLETENESS (UNPROVED -- source-level statement only). Every
   formal concept (closed intent) is enumerated by iterating
   next_concept from the bottom intent, given enough fuel. The proved
   core of the argument is lectic_candidate_valid_of_greater above.
   The remaining step -- that the descending search in next_concept
   returns the LECTICALLY LEAST greater closed intent, hence that
   iteration reaches every closed intent -- is NOT proved here and
   must not be claimed as proved. *)
Definition nextclosure_complete (ctx : Context) : Prop :=
  forall B, closed_intent ctx B ->
    exists fuel, In B (all_concepts ctx fuel).

(* ------------------------------------------------------------------ *)
(* Jaccard lattice kernel + spectral power iteration (Racket           *)
(* lattice-jaccard / power-iter-top in lattice/lattice.rkt).           *)
(* The Racket power iteration uses L2 normalization, which is NOT     *)
(* representable in Q (no square root); the iteration here is the      *)
(* L1-normalized variant and is labelled as such -- it is not the      *)
(* Racket L2 version.                                                  *)
(* ------------------------------------------------------------------ *)

Require Import QArith.

Open Scope Z_scope.

(* popcount: number of set bits of A among positions [0, k). *)
Fixpoint popcount (A : Z) (k : nat) : Z :=
  match k with
  | O => 0
  | S k' => (if Z.testbit A (Z.of_nat k') then 1 else 0) + popcount A k'
  end.

Lemma popcount_nonneg : forall A k, 0 <= popcount A k.
Proof.
  intros A k. induction k as [|k' IH]; simpl; [lia|].
  destruct (Z.testbit A (Z.of_nat k')); lia.
Qed.

Lemma popcount_0 : forall k, popcount 0 k = 0.
Proof.
  induction k as [|k' IH]; simpl; [reflexivity|].
  rewrite Z.testbit_0_l. exact IH.
Qed.

Lemma popcount_mono : forall A B k,
  bsub A B -> popcount A k <= popcount B k.
Proof.
  intros A B k Hsub. induction k as [|k' IH]; simpl; [lia|].
  assert (Hle : (if Z.testbit A (Z.of_nat k') then 1 else 0) <=
                (if Z.testbit B (Z.of_nat k') then 1 else 0)).
  { destruct (Z.testbit A (Z.of_nat k')) eqn:EA;
    destruct (Z.testbit B (Z.of_nat k')) eqn:EB.
    - lia.
    - exfalso.
      assert (HB : Z.testbit B (Z.of_nat k') = true).
      { apply (bsub_testbit_mp _ _ _ Hsub (Nat2Z.is_nonneg k') EA). }
      rewrite EB in HB. discriminate.
    - lia.
    - lia. }
  lia.
Qed.

Lemma popcount_ext : forall A B k,
  (forall t, 0 <= t -> t < Z.of_nat k -> Z.testbit A t = Z.testbit B t) ->
  popcount A k = popcount B k.
Proof.
  intros A B k H. induction k as [|k' IH]; simpl; [reflexivity|].
  assert (Heq : Z.testbit A (Z.of_nat k') = Z.testbit B (Z.of_nat k')).
  { apply H; [apply Nat2Z.is_nonneg | apply Nat2Z.inj_lt; lia]. }
  assert (HIH : popcount A k' = popcount B k').
  { apply IH. intros t Ht1 Ht2. apply H; [exact Ht1|].
    assert (Hlt : Z.of_nat k' < Z.of_nat (S k')) by (apply Nat2Z.inj_lt; lia).
    lia. }
  rewrite Heq. rewrite HIH. reflexivity.
Qed.

Lemma bsub_land_lor : forall A B, bsub (Z.land A B) (Z.lor A B).
Proof.
  intros A B. apply bsub_testbit. intros n Hn H.
  rewrite Z.land_spec in H. apply andb_true_iff in H. destruct H as [H1 _].
  rewrite Z.lor_spec. rewrite H1. reflexivity.
Qed.

Lemma popcount_land_le_lor : forall A B k,
  popcount (Z.land A B) k <= popcount (Z.lor A B) k.
Proof. intros A B k. apply popcount_mono. apply bsub_land_lor. Qed.

Open Scope Q_scope.

(* Jaccard similarity of two intents over the context's attributes:
   |A /\ B| / |A \/ B|, 0 when the union is empty. *)
Definition jaccard (ctx : Context) (a b : Z) : Q :=
  let inter := popcount (Z.land a b) (nattr ctx) in
  let uni := popcount (Z.lor a b) (nattr ctx) in
  if Z.eqb uni 0%Z then 0 else Qmake inter (Z.to_pos uni).

Lemma jaccard_sym : forall ctx a b, jaccard ctx a b == jaccard ctx b a.
Proof.
  intros ctx a b. unfold jaccard.
  rewrite (Z.land_comm a b), (Z.lor_comm a b). apply Qeq_refl.
Qed.

Lemma jaccard_nonneg : forall ctx a b, 0 <= jaccard ctx a b.
Proof.
  intros ctx a b. unfold jaccard.
  destruct (Z.eqb (popcount (Z.lor a b) (nattr ctx)) 0%Z) eqn:E.
  - apply Qle_refl.
  - unfold Qle. simpl.
    pose proof (popcount_nonneg (Z.land a b) (nattr ctx)). lia.
Qed.

Lemma jaccard_le_1 : forall ctx a b, jaccard ctx a b <= 1.
Proof.
  intros ctx a b. unfold jaccard.
  destruct (Z.eqb (popcount (Z.lor a b) (nattr ctx)) 0%Z) eqn:E.
  - unfold Qle. simpl. lia.
  - assert (Hle : (popcount (Z.land a b) (nattr ctx) <=
                   popcount (Z.lor a b) (nattr ctx))%Z).
    { apply popcount_mono. apply bsub_land_lor. }
    assert (Hpos : (0 < popcount (Z.lor a b) (nattr ctx))%Z).
    { apply Z.eqb_neq in E.
      pose proof (popcount_nonneg (Z.lor a b) (nattr ctx)). lia. }
    unfold Qle. simpl. rewrite Z2Pos.id by exact Hpos. lia.
Qed.

Lemma jaccard_zero_iff : forall ctx a b,
  jaccard ctx a b == 0 <-> (popcount (Z.land a b) (nattr ctx) = 0)%Z.
Proof.
  intros ctx a b. unfold jaccard.
  destruct (Z.eqb (popcount (Z.lor a b) (nattr ctx)) 0%Z) eqn:E.
  - split.
    + intros _. apply Z.eqb_eq in E.
      pose proof (popcount_nonneg (Z.land a b) (nattr ctx)) as H1.
      pose proof (popcount_land_le_lor a b (nattr ctx)) as H2. lia.
    + intros _. apply Qeq_refl.
  - split.
    + intros H. unfold Qeq in H. simpl in H. lia.
    + intros H. rewrite H. unfold Qeq. simpl. lia.
Qed.

Lemma jaccard_refl : forall ctx a,
  (popcount a (nattr ctx) <> 0)%Z -> jaccard ctx a a == 1.
Proof.
  intros ctx a Hne. unfold jaccard.
  rewrite Z.land_diag, Z.lor_diag.
  destruct (Z.eqb (popcount a (nattr ctx)) 0%Z) eqn:E.
  - apply Z.eqb_eq in E. congruence.
  - assert (Hpos : (0 < popcount a (nattr ctx))%Z).
    { pose proof (popcount_nonneg a (nattr ctx)). lia. }
    unfold Qeq. simpl. rewrite Z2Pos.id by exact Hpos. lia.
Qed.

(* Rational vectors: sums, dot products, scaling. *)
Fixpoint qsum (v : list Q) : Q :=
  match v with
  | [] => 0
  | x :: v' => x + qsum v'
  end.

Fixpoint qdot (u v : list Q) : Q :=
  match u, v with
  | x :: u', y :: v' => x * y + qdot u' v'
  | _, _ => 0
  end.

Lemma qsum_nonneg : forall v,
  Forall (fun x => 0 <= x) v -> 0 <= qsum v.
Proof.
  intros v H. induction H as [|x v' Hx Hv' IH]; simpl.
  - apply Qle_refl.
  - assert (H0 : 0 + 0 <= x + qsum v') by (apply Qplus_le_compat; assumption).
    rewrite Qplus_0_l in H0. exact H0.
Qed.

Lemma qdot_nonneg : forall u v,
  Forall (fun x => 0 <= x) u -> Forall (fun x => 0 <= x) v -> 0 <= qdot u v.
Proof.
  intros u v Hu Hv. revert v Hv.
  induction Hu as [|x u' Hx Hu' IH]; intros v Hv;
    destruct v as [|y v']; simpl.
  - apply Qle_refl.
  - apply Qle_refl.
  - apply Qle_refl.
  - assert (Hy : 0 <= y) by (apply (Forall_inv Hv)).
    assert (Hv' : Forall (fun x => 0 <= x) v') by (apply (Forall_inv_tail Hv)).
    assert (Hxy : 0 <= x * y) by (apply Qmult_le_0_compat; assumption).
    assert (Hrec : 0 <= qdot u' v') by (apply IH; assumption).
    assert (H0 : 0 + 0 <= x * y + qdot u' v') by (apply Qplus_le_compat; assumption).
    rewrite Qplus_0_l in H0. exact H0.
Qed.

Lemma qdot_zeros : forall u v,
  (forall x, In x v -> x == 0) -> qdot u v == 0.
Proof.
  intros u v H. revert v H. induction u as [|x u' IH]; intros v H;
    destruct v as [|y v']; simpl.
  - apply Qeq_refl.
  - apply Qeq_refl.
  - apply Qeq_refl.
  - assert (Hy : y == 0) by (apply H; left; reflexivity).
    assert (Hxy : x * y == 0) by (rewrite Hy; apply Qmult_0_r).
    assert (Hrec : qdot u' v' == 0).
    { apply IH. intros z Hz. apply H. right. exact Hz. }
    rewrite Hxy, Hrec. apply Qplus_0_l.
Qed.

Lemma qsum_scal : forall c v, qsum (map (Qmult c) v) == c * qsum v.
Proof.
  intros c v. induction v as [|x v' IH]; simpl.
  - rewrite Qmult_0_r. apply Qeq_refl.
  - rewrite IH. field.
Qed.

Lemma qdot_scal : forall c u v, qdot u (map (Qmult c) v) == c * qdot u v.
Proof.
  intros c u v. revert v. induction u as [|x u' IH]; intros v;
    destruct v as [|y v']; simpl.
  - rewrite Qmult_0_r. apply Qeq_refl.
  - rewrite Qmult_0_r. apply Qeq_refl.
  - rewrite Qmult_0_r. apply Qeq_refl.
  - rewrite IH. field.
Qed.

Lemma qsum_map_scal : forall (f g : list Q -> Q) M c,
  (forall row, In row M -> g row == c * f row) ->
  qsum (map g M) == c * qsum (map f M).
Proof.
  intros f g M c H. induction M as [|row M' IH]; simpl.
  - rewrite Qmult_0_r. apply Qeq_refl.
  - assert (Hg : g row == c * f row) by (apply H; left; reflexivity).
    assert (HIH : qsum (map g M') == c * qsum (map f M')).
    { apply IH. intros r Hr. apply H. right. exact Hr. }
    rewrite Hg, HIH. field.
Qed.

(* The Jaccard similarity matrix of a list of atoms. *)
Definition jac_matrix (ctx : Context) (atoms : list Z) : list (list Q) :=
  map (fun a => map (jaccard ctx a) atoms) atoms.

Lemma jac_matrix_nonneg : forall ctx atoms,
  Forall (fun row => Forall (fun x => 0 <= x) row) (jac_matrix ctx atoms).
Proof.
  intros ctx atoms. unfold jac_matrix.
  apply (proj2 (Forall_forall _ _)). intros row Hrow.
  destruct (proj1 (in_map_iff _ _ _) Hrow) as [a [Ha Hin]].
  subst row. apply (proj2 (Forall_forall _ _)). intros x Hx.
  destruct (proj1 (in_map_iff _ _ _) Hx) as [b [Hb _]].
  rewrite <- Hb. apply jaccard_nonneg.
Qed.

(* L1 normalization (see the header note: this is NOT the Racket L2
   normalization, which needs a square root and is not in Q). *)
Lemma qdiv_nonneg : forall x s : Q, 0 <= x -> 0 < s -> 0 <= x / s.
Proof.
  intros x s Hx Hs. apply (Qle_shift_div_l 0 x s Hs).
  rewrite Qmult_0_l. exact Hx.
Qed.

Definition qnormalize (v : list Q) : list Q :=
  let s := qsum v in
  if Qeq_dec s 0 then v else map (fun x => x / s) v.

Lemma qnormalize_nonneg : forall v,
  Forall (fun x => 0 <= x) v -> Forall (fun x => 0 <= x) (qnormalize v).
Proof.
  intros v H.
  assert (Hnorm : qnormalize v =
    (if Qeq_dec (qsum v) 0 then v else map (fun x => x / qsum v) v)).
  { unfold qnormalize. reflexivity. }
  rewrite Hnorm. destruct (Qeq_dec (qsum v) 0) as [Heq|Hne].
  - exact H.
  - assert (Hs : 0 < qsum v).
    { destruct (Qlt_le_dec 0 (qsum v)) as [Hlt|Hle]; [exact Hlt|].
      exfalso. apply Hne. apply Qle_antisym; [exact Hle | apply qsum_nonneg; exact H]. }
    apply (proj2 (Forall_forall _ _)). intros x Hx.
    destruct (proj1 (in_map_iff _ _ _) Hx) as [y [Hy Hyin]].
    rewrite <- Hy. apply qdiv_nonneg.
    + rewrite Forall_forall in H. apply H. exact Hyin.
    + exact Hs.
Qed.

Lemma qsum_div : forall s v,
  ~ s == 0 -> qsum (map (fun x => x / s) v) == qsum v / s.
Proof.
  intros s v Hs. induction v as [|x v' IH]; simpl.
  - unfold Qdiv. rewrite Qmult_0_l. apply Qeq_refl.
  - rewrite IH. field. exact Hs.
Qed.

(* L1-simplex preservation: normalizing a vector with positive sum
   yields a vector whose entries sum to 1. *)
Lemma qnormalize_sum_1 : forall v,
  0 < qsum v -> qsum (qnormalize v) == 1.
Proof.
  intros v Hs.
  assert (Hnorm : qnormalize v =
    (if Qeq_dec (qsum v) 0 then v else map (fun x => x / qsum v) v)).
  { unfold qnormalize. reflexivity. }
  rewrite Hnorm. destruct (Qeq_dec (qsum v) 0) as [Heq|Hne].
  - exfalso. rewrite Heq in Hs. unfold Qlt in Hs. simpl in Hs. lia.
  - rewrite (qsum_div (qsum v) v Hne). field. exact Hne.
Qed.

(* L1-normalized power iteration over a similarity matrix. *)
Definition power_step (M : list (list Q)) (v : list Q) : list Q :=
  qnormalize (map (fun row => qdot row v) M).

Fixpoint power_iter (M : list (list Q)) (v : list Q) (n : nat) : list Q :=
  match n with
  | O => v
  | S n' => power_iter M (power_step M v) n'
  end.

Lemma power_step_nonneg : forall M v,
  Forall (fun row => Forall (fun x => 0 <= x) row) M ->
  Forall (fun x => 0 <= x) v ->
  Forall (fun x => 0 <= x) (power_step M v).
Proof.
  intros M v HM Hv. unfold power_step.
  apply qnormalize_nonneg.
  apply (proj2 (Forall_forall _ _)). intros x Hx.
  destruct (proj1 (in_map_iff _ _ _) Hx) as [row [Hrow Hrowin]].
  rewrite <- Hrow. apply qdot_nonneg.
  - rewrite Forall_forall in HM. apply HM. exact Hrowin.
  - exact Hv.
Qed.

Lemma power_iter_nonneg : forall M v n,
  Forall (fun row => Forall (fun x => 0 <= x) row) M ->
  Forall (fun x => 0 <= x) v ->
  Forall (fun x => 0 <= x) (power_iter M v n).
Proof.
  intros M v n HM. revert v. induction n as [|n' IH]; intros v Hv; simpl.
  - exact Hv.
  - apply IH. apply power_step_nonneg; assumption.
Qed.

Lemma power_step_zero : forall M v,
  (forall y, In y v -> y == 0) ->
  Forall (fun x => x == 0) (power_step M v).
Proof.
  intros M v Hv.
  assert (Hstep : power_step M v =
    (if Qeq_dec (qsum (map (fun row => qdot row v) M)) 0
     then map (fun row => qdot row v) M
     else map (fun x => x / qsum (map (fun row => qdot row v) M))
              (map (fun row => qdot row v) M))).
  { unfold power_step, qnormalize. reflexivity. }
  rewrite Hstep.
  destruct (Qeq_dec (qsum (map (fun row => qdot row v) M)) 0) as [Heq|Hne].
  - apply (proj2 (Forall_forall _ _)). intros x Hx.
    destruct (proj1 (in_map_iff _ _ _) Hx) as [row [Hrow _]].
    rewrite <- Hrow. apply qdot_zeros. exact Hv.
  - apply (proj2 (Forall_forall _ _)). intros x Hx.
    destruct (proj1 (in_map_iff _ _ _) Hx) as [y [Hy Hyin]].
    rewrite <- Hy.
    destruct (proj1 (in_map_iff _ _ _) Hyin) as [row [Hrow _]].
    assert (Hy0 : y == 0) by (rewrite <- Hrow; apply qdot_zeros; exact Hv).
    rewrite Hy0. unfold Qdiv. rewrite Qmult_0_l. apply Qeq_refl.
Qed.

Lemma Forall2_map : forall (A B C : Type) (R : B -> C -> Prop)
  (f : A -> B) (g : A -> C) (l : list A),
  (forall x, In x l -> R (f x) (g x)) -> Forall2 R (map f l) (map g l).
Proof.
  intros A B C R f g l H. induction l as [|x l' IH]; simpl.
  - constructor.
  - constructor; [apply H; left; reflexivity | apply IH; intros y Hy; apply H; right; exact Hy].
Qed.

(* Scale-invariance of the normalized step (c <> 0, nonzero sum):
   scaling the input vector does NOT change the normalized output --
   the factor c cancels in (c*x)/(c*s) = x/s. The raw (unnormalized)
   dot products are homogeneous instead: see qdot_scal. *)
Lemma Forall2_power_step : forall M c v s' s,
  ~ c == 0 -> ~ s == 0 -> s' == c * s ->
  Forall2 Qeq (map (fun x => x / s') (map (fun row => qdot row (map (Qmult c) v)) M))
              (map (fun x => x / s) (map (fun row => qdot row v) M)).
Proof.
  intros M c v s' s Hc Hs Hs'. induction M as [|row M' IH]; simpl.
  - constructor.
  - constructor.
    + rewrite (qdot_scal c row v). rewrite Hs'. field. split; assumption.
    + apply IH.
Qed.

Lemma power_step_scal_inv : forall M c v,
  ~ c == 0 ->
  ~ qsum (map (fun row => qdot row v) M) == 0 ->
  Forall2 Qeq (power_step M (map (Qmult c) v)) (power_step M v).
Proof.
  intros M c v Hc Hsum.
  assert (Hs' : qsum (map (fun row => qdot row (map (Qmult c) v)) M)
               == c * qsum (map (fun row => qdot row v) M)).
  { apply (qsum_map_scal _ _ _ c). intros row _. apply qdot_scal. }
  assert (Hstep : forall w,
    power_step M w =
    (if Qeq_dec (qsum (map (fun row => qdot row w) M)) 0
     then map (fun row => qdot row w) M
     else map (fun x => x / qsum (map (fun row => qdot row w) M))
              (map (fun row => qdot row w) M))).
  { intros w. unfold power_step, qnormalize. reflexivity. }
  rewrite (Hstep (map (Qmult c) v)), (Hstep v).
  destruct (Qeq_dec (qsum (map (fun row => qdot row (map (Qmult c) v)) M)) 0) as [E1|N1];
  destruct (Qeq_dec (qsum (map (fun row => qdot row v) M)) 0) as [E2|N2].
  - exfalso. apply Hsum. exact E2.
  - exfalso.
    assert (Hcs : c * qsum (map (fun row => qdot row v) M) == 0).
    { apply (Qeq_trans _ (qsum (map (fun row => qdot row (map (Qmult c) v)) M)) _).
      - symmetry. exact Hs'.
      - exact E1. }
    apply Qmult_integral in Hcs. destruct Hcs as [H0|H0].
    + apply Hc. exact H0.
    + apply N2. exact H0.
  - exfalso. apply Hsum. exact E2.
  - apply (Forall2_power_step M c v
             (qsum (map (fun row => qdot row (map (Qmult c) v)) M))
             (qsum (map (fun row => qdot row v) M)) Hc N2 Hs').
Qed.
