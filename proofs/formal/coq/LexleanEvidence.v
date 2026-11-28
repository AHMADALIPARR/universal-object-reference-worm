(* Copyright (C) 2026 AHMADALIPARR
   SPDX-License-Identifier: AGPL-3.0-only *)
(* LexleanEvidence.v -- evidence/status for the LEXLEAN SYMBOLIC
   INVARIANT LATTICE (companion to LexleanLattice.v).
   Verification evidence is INDEPENDENT from mathematical obligations:
   a status label is a property the search consults, never a lattice
   operation, and no lattice operation promotes a Tested or Declared
   proposition to proven (KernelVerified). The status order is a
   strength order Declared <= Tested <= KernelVerified; the
   promotion-freedom theorems below are about the OPERATIONS
   (meet/join/composition): combining a Tested proposition with a
   KernelVerified one yields at most Tested, and a join/meet is
   KernelVerified only when BOTH inputs are.
   This file is also the Coq counterpart of proofs/formal/lean/
   LatticeIssue.lean and of the inductive classify constraint in
   lattice/lattice.rkt: a verified issue can only be constructed when
   SpecMet is paired with BuildPassed; (SpecMet, BuildFailed) is
   uninhabitable (the BotTrash case). No Admitted, no admit, no Abort,
   no Axiom. Stdlib only (ZArith, Lia, Bool). *)
Require Import Coq.ZArith.ZArith.
Require Import Coq.Bool.Bool.
Require Import Lia.
Require Import Formal.LexleanLattice.
Open Scope Z_scope.

(* ------------------------------------------------------------------ *)
(* Verification status, independent from obligations.                  *)
(* ------------------------------------------------------------------ *)

Inductive Status := Declared | Tested | KernelVerified.

(* Strength rank: 0 = declared, 1 = tested, 2 = kernel-verified. *)
Definition srank (s : Status) : Z :=
  match s with
  | Declared => 0
  | Tested => 1
  | KernelVerified => 2
  end.

Definition sle (a b : Status) : Prop := (srank a <= srank b)%Z.

Lemma sle_refl : forall s, sle s s.
Proof. intros s. unfold sle. lia. Qed.

Lemma sle_trans : forall a b c, sle a b -> sle b c -> sle a c.
Proof. intros a b c H1 H2. unfold sle in *. lia. Qed.

Lemma sle_antisym : forall a b, sle a b -> sle b a -> a = b.
Proof.
  intros a b H1 H2. unfold sle in *.
  destruct a, b; simpl in *; try lia; reflexivity.
Qed.

(* Meet / join on statuses.
   BOTH are the weakest link (the minimum): a combined claim is only
   as strong as its weakest required evidence. The meet (greatest
   lower bound of the strength order) is the minimum, as usual. The
   join is DELIBERATELY also the minimum, not the least upper bound
   of the strength order: the promotion-freedom rule (no lattice
   operation may promote Tested or Declared to KernelVerified) forbids
   the max, since max(Tested, KernelVerified) = KernelVerified would
   promote the Tested component. So the status join is a conservative
   combination, not a lattice LUB in the status component; the real
   lattice join laws live in the extent component (LexleanLattice.v),
   while the status component never over-claims. See sjoin_not_upper
   for the explicit statement that the status join is not an upper
   bound. *)
Definition smeet (a b : Status) : Status :=
  if Z.leb (srank a) (srank b) then a else b.

Definition sjoin (a b : Status) : Status := smeet a b.

Lemma sjoin_eq_smeet : forall a b, sjoin a b = smeet a b.
Proof. intros a b. reflexivity. Qed.

Lemma sjoin_comm : forall a b, sjoin a b = sjoin b a.
Proof. intros a b. destruct a, b; reflexivity. Qed.

Lemma smeet_comm : forall a b, smeet a b = smeet b a.
Proof. intros a b. destruct a, b; reflexivity. Qed.

Lemma sjoin_assoc : forall a b c, sjoin a (sjoin b c) = sjoin (sjoin a b) c.
Proof. intros a b c. destruct a, b, c; reflexivity. Qed.

Lemma smeet_assoc : forall a b c, smeet a (smeet b c) = smeet (smeet a b) c.
Proof. intros a b c. destruct a, b, c; reflexivity. Qed.

Lemma sjoin_idem : forall a, sjoin a a = a.
Proof. intros a. destruct a; reflexivity. Qed.

Lemma smeet_idem : forall a, smeet a a = a.
Proof. intros a. destruct a; reflexivity. Qed.

Lemma sjoin_lower1 : forall a b, sle (sjoin a b) a.
Proof. intros a b. unfold sle, sjoin, smeet. destruct a, b; simpl; lia. Qed.

Lemma sjoin_lower2 : forall a b, sle (sjoin a b) b.
Proof. intros a b. unfold sle, sjoin, smeet. destruct a, b; simpl; lia. Qed.

(* The status join is a lower bound, not an upper bound (see the
   comment on sjoin): a KernelVerified component joined with a Tested
   one drops to Tested. *)
Lemma sjoin_not_upper : ~ sle KernelVerified (sjoin KernelVerified Tested).
Proof.
  intros H. unfold sle, sjoin, smeet in H. simpl in H. lia.
Qed.

Lemma sjoin_least : forall a b c, sle a c -> sle b c -> sle (sjoin a b) c.
Proof.
  intros a b c H1 H2. unfold sle in *. unfold sjoin.
  destruct a, b; simpl in *; lia.
Qed.

Lemma smeet_lower1 : forall a b, sle (smeet a b) a.
Proof. intros a b. unfold sle, smeet. destruct a, b; simpl; lia. Qed.

Lemma smeet_lower2 : forall a b, sle (smeet a b) b.
Proof. intros a b. unfold sle, smeet. destruct a, b; simpl; lia. Qed.

Lemma smeet_greatest : forall a b c, sle c a -> sle c b -> sle c (smeet a b).
Proof.
  intros a b c H1 H2. unfold sle in *. unfold smeet.
  destruct a, b; simpl in *; lia.
Qed.

Lemma smeet_mono : forall a a' b b',
  sle a a' -> sle b b' -> sle (smeet a b) (smeet a' b').
Proof.
  intros a a' b b' H1 H2. unfold sle in *. unfold smeet.
  destruct a, a', b, b'; simpl in *; lia.
Qed.

Lemma sjoin_mono : forall a a' b b',
  sle a a' -> sle b b' -> sle (sjoin a b) (sjoin a' b').
Proof.
  intros a a' b b' H1 H2. unfold sle in *. unfold sjoin.
  destruct a, a', b, b'; simpl in *; lia.
Qed.

(* ------------------------------------------------------------------ *)
(* PROMOTION-FREEDOM: no lattice operation promotes Tested or         *)
(* Declared to KernelVerified.                                         *)
(* ------------------------------------------------------------------ *)

Lemma sjoin_tested_verified : sjoin Tested KernelVerified = Tested.
Proof. reflexivity. Qed.

Lemma smeet_tested_verified : smeet Tested KernelVerified = Tested.
Proof. reflexivity. Qed.

Lemma sjoin_declared_verified : sjoin Declared KernelVerified = Declared.
Proof. reflexivity. Qed.

Lemma smeet_declared_verified : smeet Declared KernelVerified = Declared.
Proof. reflexivity. Qed.

(* A join is KernelVerified only when BOTH inputs are. *)
Lemma sjoin_kernel_verified : forall a b,
  sjoin a b = KernelVerified -> a = KernelVerified /\ b = KernelVerified.
Proof.
  intros a b. destruct a, b; simpl; intro H; try discriminate; split; reflexivity.
Qed.

(* A meet is KernelVerified only when BOTH inputs are. *)
Lemma smeet_kernel_verified : forall a b,
  smeet a b = KernelVerified -> a = KernelVerified /\ b = KernelVerified.
Proof.
  intros a b. destruct a, b; simpl; intro H; try discriminate; split; reflexivity.
Qed.

Lemma status_combine_promotion_free : forall a b,
  (sjoin a b = KernelVerified \/ smeet a b = KernelVerified) ->
  a = KernelVerified /\ b = KernelVerified.
Proof.
  intros a b [H|H].
  - apply sjoin_kernel_verified. exact H.
  - apply smeet_kernel_verified. exact H.
Qed.

(* Nothing at or below Tested is KernelVerified. *)
Lemma sle_tested_bound : forall a, sle a Tested -> a = Declared \/ a = Tested.
Proof.
  intros a H. destruct a; [left; reflexivity | right; reflexivity |].
  exfalso. assert (H2 : (2 <= 1)%Z) by exact H. lia.
Qed.

Lemma sle_declared_bound : forall a, sle a Declared -> a = Declared.
Proof.
  intros a H. destruct a; [reflexivity | |].
  - exfalso. assert (H2 : (1 <= 0)%Z) by exact H. lia.
  - exfalso. assert (H2 : (2 <= 0)%Z) by exact H. lia.
Qed.

(* ------------------------------------------------------------------ *)
(* Inductive classify constraint -- Coq counterpart of                *)
(* proofs/formal/lean/LatticeIssue.lean and lattice/lattice.rkt.      *)
(* A verified issue can only be constructed when SpecMet is paired    *)
(* with BuildPassed; (SpecMet, BuildFailed) is uninhabitable.         *)
(* NOTE: the Lean UInt64 commit / UInt16 section and error-class      *)
(* payloads are Z here; their bit-widths are NOT range-checked in     *)
(* this kernel.                                                        *)
(* ------------------------------------------------------------------ *)

Inductive RegId := OB01 | SM23 | SP07.

Inductive BuildState :=
| BuildPassed (commit : Z)
| BuildFailed (errClass : Z).

Inductive ClaimState :=
| SpecMet (sec : Z)
| OpenIssue.

Inductive ValidIssue : RegId -> ClaimState -> BuildState -> Type :=
| VI_verified : forall (r : RegId) (sec : Z) (c : Z),
    ValidIssue r (SpecMet sec) (BuildPassed c)
| VI_tracked : forall (r : RegId) (b : BuildState),
    ValidIssue r OpenIssue b.

(* The excluded combination is uninhabitable: no constructor applies. *)
Lemma valid_issue_specMet_failed_empty : forall (r : RegId) (sec : Z) (e : Z),
  ValidIssue r (SpecMet sec) (BuildFailed e) -> False.
Proof. intros r sec e H. inversion H; discriminate. Qed.

(* Every valid issue is verified (SpecMet + BuildPassed) or tracked
   (OpenIssue, any build). *)
Lemma valid_issue_cases : forall (r : RegId) (c : ClaimState) (b : BuildState),
  ValidIssue r c b ->
  (exists sec cmt, c = SpecMet sec /\ b = BuildPassed cmt) \/ c = OpenIssue.
Proof.
  intros r c b H. destruct H.
  - left. exists sec, c. auto.
  - right. reflexivity.
Qed.

(* classify: the Lean `classify` (Except = Coq sum; inl = error pair,
   inr = valid issue). The (SpecMet, BuildFailed) case routes to the
   error / BotTrash partition. *)
Definition classify (r : RegId) (c : ClaimState) (b : BuildState) :
  (ClaimState * BuildState) + ValidIssue r c b :=
  match c, b with
  | SpecMet sec, BuildPassed hash => inr (VI_verified r sec hash)
  | OpenIssue, b' => inr (VI_tracked r b')
  | SpecMet _, BuildFailed _ => inl (c, b)
  end.

Lemma classify_verified : forall r sec hash,
  classify r (SpecMet sec) (BuildPassed hash) = inr (VI_verified r sec hash).
Proof. intros. reflexivity. Qed.

Lemma classify_tracked : forall r b,
  classify r OpenIssue b = inr (VI_tracked r b).
Proof. intros. reflexivity. Qed.

Lemma classify_trash : forall r sec e,
  classify r (SpecMet sec) (BuildFailed e) = inl (SpecMet sec, BuildFailed e).
Proof. intros. reflexivity. Qed.

Lemma classify_ok_cases : forall r c b v,
  classify r c b = inr v ->
  (exists sec hash, c = SpecMet sec /\ b = BuildPassed hash) \/ c = OpenIssue.
Proof.
  intros r c b v H.
  destruct c as [sec|]; destruct b as [hash|e]; simpl in H;
    [left; exists sec, hash; auto | discriminate | right; reflexivity
    | right; reflexivity].
Qed.

Lemma classify_never_verified_on_failed : forall r sec e v,
  classify r (SpecMet sec) (BuildFailed e) = inr v -> False.
Proof.
  intros r sec e v H. rewrite classify_trash in H. discriminate.
Qed.

(* BotTrash partition (lattice.rkt BotTrash struct) and the Racket
   classify-inductive over a RawAtom. *)
Record BotTrash := mkBotTrash { bt_reg : RegId; bt_sec : Z; bt_err : Z }.

Record RawAtom := mkRawAtom
  { ra_id : Z; ra_reg : RegId; ra_claim : ClaimState; ra_build : BuildState }.

Definition Classified (r : RegId) (c : ClaimState) (b : BuildState) : Type :=
  (ValidIssue r c b + BotTrash)%type.

Definition classify_inductive (a : RawAtom) :
  Classified (ra_reg a) (ra_claim a) (ra_build a) :=
  match ra_claim a as c, ra_build a as b
        return Classified (ra_reg a) c b with
  | SpecMet sec, BuildPassed hash => inl (VI_verified (ra_reg a) sec hash)
  | OpenIssue, b' => inl (VI_tracked (ra_reg a) b')
  | SpecMet sec, BuildFailed e => inr (mkBotTrash (ra_reg a) sec e)
  end.

Lemma classify_inductive_verified : forall (id : Z) (r : RegId) (sec hash : Z),
  classify_inductive (mkRawAtom id r (SpecMet sec) (BuildPassed hash))
  = inl (VI_verified r sec hash).
Proof. intros. reflexivity. Qed.

Lemma classify_inductive_tracked : forall (id : Z) (r : RegId) (b : BuildState),
  classify_inductive (mkRawAtom id r OpenIssue b)
  = inl (VI_tracked r b).
Proof. intros. reflexivity. Qed.

Lemma classify_inductive_trash : forall (id : Z) (r : RegId) (sec e : Z),
  classify_inductive (mkRawAtom id r (SpecMet sec) (BuildFailed e))
  = inr (mkBotTrash r sec e).
Proof. intros. reflexivity. Qed.

(* The trash partition is inhabited exactly by (SpecMet, BuildFailed). *)
Lemma classify_inductive_trash_iff : forall a,
  (exists sec e, ra_claim a = SpecMet sec /\ ra_build a = BuildFailed e) <->
  (exists t : BotTrash, classify_inductive a = inr t).
Proof.
  intros a. split.
  - intros [sec [e [Hc Hb]]]. exists (mkBotTrash (ra_reg a) sec e).
    unfold classify_inductive. rewrite Hc, Hb. reflexivity.
  - intros [t Ht]. destruct a as [id r c b]. simpl in Ht.
    destruct c as [sec|]; destruct b as [hash|e]; simpl in Ht; try discriminate.
    exists sec, e. split; reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* Evidenced concepts: a concept extent paired with independent       *)
(* evidence. Meet/join act componentwise; the status component can    *)
(* never be promoted by a lattice operation.                           *)
(* ------------------------------------------------------------------ *)

Definition EvConcept := (Z * Status)%type.

Definition ev_le (e1 e2 : EvConcept) : Prop :=
  bsub (fst e1) (fst e2) /\ sle (snd e1) (snd e2).

Definition ev_meet (ctx : Context) (e1 e2 : EvConcept) : EvConcept :=
  (cmeet ctx (fst e1) (fst e2), smeet (snd e1) (snd e2)).

Definition ev_join (ctx : Context) (e1 e2 : EvConcept) : EvConcept :=
  (cjoin ctx (fst e1) (fst e2), sjoin (snd e1) (snd e2)).

Lemma ev_le_refl : forall e, ev_le e e.
Proof.
  intros [x s]. unfold ev_le. simpl. split; [apply bsub_refl | apply sle_refl].
Qed.

Lemma ev_le_trans : forall e1 e2 e3, ev_le e1 e2 -> ev_le e2 e3 -> ev_le e1 e3.
Proof.
  intros [x1 s1] [x2 s2] [x3 s3] [H1 H2] [H3 H4]. unfold ev_le. simpl.
  split.
  - apply (bsub_trans _ x2 _ H1 H3).
  - apply (sle_trans _ s2 _ H2 H4).
Qed.

Lemma ev_le_antisym : forall e1 e2, ev_le e1 e2 -> ev_le e2 e1 -> e1 = e2.
Proof.
  intros [x1 s1] [x2 s2] [H1 H2] [H3 H4]. unfold ev_le in *. simpl in *.
  f_equal.
  - apply bsub_antisym; assumption.
  - apply sle_antisym; assumption.
Qed.

Lemma ev_meet_status : forall ctx e1 e2,
  snd (ev_meet ctx e1 e2) = smeet (snd e1) (snd e2).
Proof. intros ctx e1 e2. reflexivity. Qed.

Lemma ev_join_status : forall ctx e1 e2,
  snd (ev_join ctx e1 e2) = sjoin (snd e1) (snd e2).
Proof. intros ctx e1 e2. reflexivity. Qed.

Lemma ev_meet_extent : forall ctx e1 e2,
  fst (ev_meet ctx e1 e2) = cmeet ctx (fst e1) (fst e2).
Proof. intros ctx e1 e2. reflexivity. Qed.

Lemma ev_join_extent : forall ctx e1 e2,
  fst (ev_join ctx e1 e2) = cjoin ctx (fst e1) (fst e2).
Proof. intros ctx e1 e2. reflexivity. Qed.

(* Evidence propagation through composition: the status of a meet/join
   is the meet/join of the statuses -- and therefore never promoted. *)
Lemma ev_meet_promotion_free : forall ctx e1 e2,
  snd (ev_meet ctx e1 e2) = KernelVerified ->
  snd e1 = KernelVerified /\ snd e2 = KernelVerified.
Proof.
  intros ctx e1 e2 H. rewrite ev_meet_status in H.
  apply smeet_kernel_verified. exact H.
Qed.

Lemma ev_join_promotion_free : forall ctx e1 e2,
  snd (ev_join ctx e1 e2) = KernelVerified ->
  snd e1 = KernelVerified /\ snd e2 = KernelVerified.
Proof.
  intros ctx e1 e2 H. rewrite ev_join_status in H.
  apply sjoin_kernel_verified. exact H.
Qed.

Lemma ev_meet_le1 : forall ctx e1 e2,
  closed ctx (fst e1) -> closed ctx (fst e2) -> ev_le (ev_meet ctx e1 e2) e1.
Proof.
  intros ctx [x1 s1] [x2 s2] H1 H2. unfold ev_le. simpl.
  split.
  - apply cmeet_lower1; assumption.
  - apply smeet_lower1.
Qed.

Lemma ev_meet_le2 : forall ctx e1 e2,
  closed ctx (fst e1) -> closed ctx (fst e2) -> ev_le (ev_meet ctx e1 e2) e2.
Proof.
  intros ctx [x1 s1] [x2 s2] H1 H2. unfold ev_le. simpl.
  split.
  - apply cmeet_lower2; assumption.
  - apply smeet_lower2.
Qed.

(* The evidenced join is above its components in the EXTENT component
   (the real lattice join) and below them in the STATUS component
   (weakest link, never promoted): it is neither above nor below its
   components in the evidenced order as a whole. *)
Lemma ev_join_extent_ge1 : forall ctx e1 e2,
  closed ctx (fst e1) -> closed ctx (fst e2) ->
  bsub (fst e1) (fst (ev_join ctx e1 e2)).
Proof.
  intros ctx [x1 s1] [x2 s2] H1 H2. simpl.
  apply cjoin_upper1; assumption.
Qed.

Lemma ev_join_extent_ge2 : forall ctx e1 e2,
  closed ctx (fst e1) -> closed ctx (fst e2) ->
  bsub (fst e2) (fst (ev_join ctx e1 e2)).
Proof.
  intros ctx [x1 s1] [x2 s2] H1 H2. simpl.
  apply cjoin_upper2; assumption.
Qed.

Lemma ev_join_status_le1 : forall ctx e1 e2,
  sle (snd (ev_join ctx e1 e2)) (snd e1).
Proof. intros ctx [x1 s1] [x2 s2]. simpl. apply sjoin_lower1. Qed.

Lemma ev_join_status_le2 : forall ctx e1 e2,
  sle (snd (ev_join ctx e1 e2)) (snd e2).
Proof. intros ctx [x1 s1] [x2 s2]. simpl. apply sjoin_lower2. Qed.

Lemma ev_join_mono : forall ctx e1 e1' e2 e2',
  closed ctx (fst e1) -> closed ctx (fst e2) ->
  closed ctx (fst e1') -> closed ctx (fst e2') ->
  ev_le e1 e1' -> ev_le e2 e2' -> ev_le (ev_join ctx e1 e2) (ev_join ctx e1' e2').
Proof.
  intros ctx [x1 s1] [x1' s1'] [x2 s2] [x2' s2'] H1 H2 H1' H2' [Ha1 Hb1] [Ha2 Hb2].
  simpl in H1, H2, H1', H2', Ha1, Ha2.
  unfold ev_le. simpl. split.
  - assert (HJ' : closed ctx (cjoin ctx x1' x2')).
    { apply cjoin_closed; [apply closed_wf; exact H1' | apply closed_wf; exact H2']. }
    apply cjoin_least; [exact H1 | exact H2 | exact HJ' | |].
    + apply (bsub_trans _ x1' _ Ha1). apply cjoin_upper1; [exact H1' | exact H2'].
    + apply (bsub_trans _ x2' _ Ha2). apply cjoin_upper2; [exact H1' | exact H2'].
  - apply sjoin_mono; assumption.
Qed.

(* Composition of evidenced concepts preserves the order. *)
Lemma ev_meet_mono : forall ctx e1 e1' e2 e2',
  closed ctx (fst e1) -> closed ctx (fst e2) ->
  closed ctx (fst e1') -> closed ctx (fst e2') ->
  ev_le e1 e1' -> ev_le e2 e2' -> ev_le (ev_meet ctx e1 e2) (ev_meet ctx e1' e2').
Proof.
  intros ctx [x1 s1] [x1' s1'] [x2 s2] [x2' s2'] H1 H2 H1' H2' [Ha1 Hb1] [Ha2 Hb2].
  simpl in H1, H2, H1', H2', Ha1, Ha2.
  unfold ev_le. simpl. split.
  - apply refines_meet; [apply closed_wf; exact H1 | apply closed_wf; exact H2
      | apply closed_wf; exact H1' | apply closed_wf; exact H2'
      | exact Ha1 | exact Ha2].
  - apply smeet_mono; assumption.
Qed.

(* Refinement of evidenced concepts is transitive and never promotes
   the status past the specification's status. *)
Definition ev_refines (e1 e2 : EvConcept) : Prop := ev_le e1 e2.

Lemma ev_refines_trans : forall e1 e2 e3,
  ev_refines e1 e2 -> ev_refines e2 e3 -> ev_refines e1 e3.
Proof. intros e1 e2 e3 H1 H2. apply (ev_le_trans _ e2 _ H1 H2). Qed.

Lemma ev_le_status_bound : forall e1 e2,
  ev_le e1 e2 -> snd e2 = Tested -> snd e1 <> KernelVerified.
Proof.
  intros [x1 s1] [x2 s2] [Hle Hsle] H2 Heq.
  simpl in H2, Heq. subst s2. subst s1.
  unfold sle in Hsle. simpl in Hsle. lia.
Qed.
