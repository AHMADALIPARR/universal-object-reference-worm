(* Copyright (C) 2026 AHMADALIPARR
   SPDX-License-Identifier: AGPL-3.0-only *)
(* LexleanRealization.v -- the type-theoretic realization of the
   LEXLEAN SYMBOLIC INVARIANT LATTICE (companion to LexleanLattice.v).
   Bottom row of proofs/formal/lexlean-lattice.svg (Ahmad, 2026-11-28):
     Inductive Family (indexed Sigma-types) -> Recursor / NbE
     (canonical normal) -> Empty (bottom) Type (QTT weight).
   The vertical arrows of the diagram are the theorems below: the
   concept lattice (top row) is REALIZED by the inductive family +
   NbE + empty type (bottom row). Concretely:
   - the inductive family Fam ctx A is the Sigma-type of intents of
     the extent A (its sole inhabitant is the Galois intent up A);
   - the recursor fam_rect eliminates the family, and tm_fold is the
     recursor (catamorphism) of the lattice-term language Tm;
   - NbE normalizes a term to its canonical normal form, the closed
     extent cl (eval t); NbE is monotone (nbe_mono), so it respects
     the lattice order -- the correspondence the diagram demands;
   - the empty type BotTy, with QTT weight Q0 (erased), realizes the
     bottom concept: nbe of 0 is the Kernel K, and the bottom
     concept's intent is the full attribute set (up_kernel).
   No Admitted, no admit, no Abort, no Axiom. Stdlib only. *)
Require Import Coq.ZArith.ZArith.
Require Import Coq.Bool.Bool.
Require Import Lia.
Require Import Formal.LexleanLattice.
Open Scope Z_scope.

(* ------------------------------------------------------------------ *)
(* Inductive family: the Sigma-type of intents over an extent.         *)
(* ------------------------------------------------------------------ *)

Definition Fam (ctx : Context) (A : Z) : Type := { B : Z | B = up ctx A }.

Lemma fam_witness : forall ctx A, Fam ctx A.
Proof. intros ctx A. exists (up ctx A). reflexivity. Qed.

Definition fam_intent (ctx : Context) (A : Z) (f : Fam ctx A) : Z := proj1_sig f.

Lemma fam_intent_correct : forall ctx A (f : Fam ctx A),
  fam_intent ctx A f = up ctx A.
Proof. intros ctx A f. exact (proj2_sig f). Qed.

(* The recursor of the indexed family. *)
Definition fam_rect (ctx : Context)
  (P : forall A : Z, Fam ctx A -> Type)
  (step : forall (A B : Z) (H : B = up ctx A), P A (exist _ B H))
  (A : Z) (f : Fam ctx A) : P A f.
Proof. destruct f as [B H]. apply step. Defined.

Lemma fam_rect_eq : forall ctx P step A B H,
  fam_rect ctx P step A (exist _ B H) = step A B H.
Proof. intros. reflexivity. Qed.

(* Every extent -- in particular every closed extent and the bottom
   concept -- is realized by the family. *)
Lemma realize_closed : forall ctx A, closed ctx A -> Fam ctx A.
Proof. intros ctx A _. apply fam_witness. Qed.

Lemma realize_bot : forall ctx, Fam ctx (cbot ctx).
Proof. intros ctx. apply fam_witness. Qed.

Lemma fam_bot_intent : forall ctx,
  fam_intent ctx (kernel ctx) (fam_witness ctx (kernel ctx))
  = Z.ones (Z.of_nat (nattr ctx)).
Proof. intros ctx. rewrite fam_intent_correct. apply up_kernel. Qed.

(* ------------------------------------------------------------------ *)
(* Lattice terms, their recursor (catamorphism), and evaluation.       *)
(* ------------------------------------------------------------------ *)

Inductive Tm : Type :=
| TVar : Z -> Tm
| TMeet : Tm -> Tm -> Tm
| TJoin : Tm -> Tm -> Tm
| TClose : Tm -> Tm
| TBot : Tm
| TTop : Tm.

Fixpoint tm_ok (ctx : Context) (t : Tm) : Prop :=
  match t with
  | TVar i => 0 <= i < Z.of_nat (nobj ctx)
  | TMeet a b => tm_ok ctx a /\ tm_ok ctx b
  | TJoin a b => tm_ok ctx a /\ tm_ok ctx b
  | TClose a => tm_ok ctx a
  | TBot => True
  | TTop => True
  end.

Fixpoint eval (ctx : Context) (t : Tm) : Z :=
  match t with
  | TVar i => Z.shiftl 1 i
  | TMeet a b => Z.land (eval ctx a) (eval ctx b)
  | TJoin a b => Z.lor (eval ctx a) (eval ctx b)
  | TClose a => cl ctx (eval ctx a)
  | TBot => 0
  | TTop => Z.ones (Z.of_nat (nobj ctx))
  end.

Lemma singleton_wf : forall ctx i,
  0 <= i -> i < Z.of_nat (nobj ctx) -> wf_obj ctx (Z.shiftl 1 i).
Proof.
  intros ctx i Hi1 Hi2. unfold wf_obj. apply bsub_testbit. intros n Hn H.
  rewrite testbit_singleton in H by exact Hn.
  apply Z.eqb_eq in H. subst n.
  apply testbit_ones_nat_true; [exact Hi1 | exact Hi2].
Qed.

Lemma eval_wf : forall ctx t, tm_ok ctx t -> wf_obj ctx (eval ctx t).
Proof.
  intros ctx t. induction t as [i|a IHa b IHb|a IHa b IHb|a IHa| |]; intros Hok; simpl in *.
  - apply singleton_wf; lia.
  - apply wf_obj_land. apply IHa. tauto.
  - apply wf_obj_lor; [apply IHa | apply IHb]; tauto.
  - unfold cl. apply down_range.
  - apply wf_obj_zero.
  - apply wf_obj_ones.
Qed.

(* The recursor (catamorphism) of the term language. *)
Fixpoint tm_fold (fvar : Z -> Z) (fmeet fjoin : Z -> Z -> Z)
  (fclose : Z -> Z) (fbot ftop : Z) (t : Tm) : Z :=
  match t with
  | TVar i => fvar i
  | TMeet a b => fmeet (tm_fold fvar fmeet fjoin fclose fbot ftop a)
                      (tm_fold fvar fmeet fjoin fclose fbot ftop b)
  | TJoin a b => fjoin (tm_fold fvar fmeet fjoin fclose fbot ftop a)
                      (tm_fold fvar fmeet fjoin fclose fbot ftop b)
  | TClose a => fclose (tm_fold fvar fmeet fjoin fclose fbot ftop a)
  | TBot => fbot
  | TTop => ftop
  end.

Lemma tm_fold_var : forall fvar fmeet fjoin fclose fbot ftop i,
  tm_fold fvar fmeet fjoin fclose fbot ftop (TVar i) = fvar i.
Proof. intros. reflexivity. Qed.

Lemma tm_fold_meet : forall fvar fmeet fjoin fclose fbot ftop a b,
  tm_fold fvar fmeet fjoin fclose fbot ftop (TMeet a b)
  = fmeet (tm_fold fvar fmeet fjoin fclose fbot ftop a)
          (tm_fold fvar fmeet fjoin fclose fbot ftop b).
Proof. intros. reflexivity. Qed.

Lemma tm_fold_join : forall fvar fmeet fjoin fclose fbot ftop a b,
  tm_fold fvar fmeet fjoin fclose fbot ftop (TJoin a b)
  = fjoin (tm_fold fvar fmeet fjoin fclose fbot ftop a)
          (tm_fold fvar fmeet fjoin fclose fbot ftop b).
Proof. intros. reflexivity. Qed.

Lemma tm_fold_close : forall fvar fmeet fjoin fclose fbot ftop a,
  tm_fold fvar fmeet fjoin fclose fbot ftop (TClose a)
  = fclose (tm_fold fvar fmeet fjoin fclose fbot ftop a).
Proof. intros. reflexivity. Qed.

Lemma tm_fold_bot : forall fvar fmeet fjoin fclose fbot ftop,
  tm_fold fvar fmeet fjoin fclose fbot ftop TBot = fbot.
Proof. intros. reflexivity. Qed.

Lemma tm_fold_top : forall fvar fmeet fjoin fclose fbot ftop,
  tm_fold fvar fmeet fjoin fclose fbot ftop TTop = ftop.
Proof. intros. reflexivity. Qed.

(* Evaluation is the fold with the lattice operations. *)
Lemma eval_eq_fold : forall ctx t,
  eval ctx t = tm_fold (fun i => Z.shiftl 1 i) Z.land Z.lor (cl ctx) 0
    (Z.ones (Z.of_nat (nobj ctx))) t.
Proof.
  intros ctx t.
  induction t as [i|a IHa b IHb|a IHa b IHb|a IHa| |]; simpl;
    try rewrite IHa; try rewrite IHb; reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* NbE: normalization to canonical normal forms (closed extents).      *)
(* ------------------------------------------------------------------ *)

Definition nbe (ctx : Context) (t : Tm) : Z := cl ctx (eval ctx t).
Definition nbe_bs (ctx : Context) (A : Z) : Z := cl ctx A.
Definition Nf (ctx : Context) : Type := { A : Z | closed ctx A }.

Lemma nbe_closed : forall ctx t, tm_ok ctx t -> closed ctx (nbe ctx t).
Proof. intros ctx t Hok. unfold nbe. apply closed_cl. apply eval_wf. exact Hok. Qed.

Lemma nbe_bs_closed : forall ctx A, wf_obj ctx A -> closed ctx (nbe_bs ctx A).
Proof. intros ctx A HwA. unfold nbe_bs. apply closed_cl. exact HwA. Qed.

Lemma nbe_idem : forall ctx A,
  wf_obj ctx A -> nbe_bs ctx (nbe_bs ctx A) = nbe_bs ctx A.
Proof. intros ctx A HwA. unfold nbe_bs. apply cl_idem. exact HwA. Qed.

(* THE correspondence (vertical arrows of the diagram): NbE preserves
   the lattice order -- if x <= y in the concept lattice then
   nbe(x) <= nbe(y). *)
Lemma nbe_mono : forall ctx x y,
  wf_obj ctx x -> wf_obj ctx y -> bsub x y -> bsub (nbe_bs ctx x) (nbe_bs ctx y).
Proof. intros ctx x y HwX HwY Hle. unfold nbe_bs. apply cl_mono; assumption. Qed.

Lemma nbe_sound : forall ctx A, wf_obj ctx A -> bsub A (nbe_bs ctx A).
Proof. intros ctx A HwA. unfold nbe_bs. apply cl_extensive. exact HwA. Qed.

Lemma nbe_complete : forall ctx A C,
  wf_obj ctx A -> closed ctx C -> bsub A C -> bsub (nbe_bs ctx A) C.
Proof.
  intros ctx A C HwA HC Hle. unfold nbe_bs. rewrite <- HC. apply cl_mono.
  - exact HwA.
  - apply closed_wf. exact HC.
  - exact Hle.
Qed.

(* NbE is the least closed extent above its input. *)
Lemma nbe_least_closed : forall ctx A C,
  wf_obj ctx A -> closed ctx C -> bsub A C -> bsub (nbe_bs ctx A) C.
Proof. intros ctx A C HwA HC Hle. apply nbe_complete; assumption. Qed.

Lemma nbe_nf : forall ctx A, wf_obj ctx A -> Nf ctx.
Proof.
  intros ctx A HwA. exists (nbe_bs ctx A). apply nbe_bs_closed. exact HwA.
Qed.

Lemma nf_canonical : forall ctx (n : Nf ctx),
  nbe_bs ctx (proj1_sig n) = proj1_sig n.
Proof. intros ctx [A HA]. unfold nbe_bs. exact HA. Qed.

Lemma nbe_realizes_closed : forall ctx A, closed ctx A -> nbe_bs ctx A = A.
Proof. intros ctx A HA. unfold nbe_bs. exact HA. Qed.

Lemma realize_nbe : forall ctx t, tm_ok ctx t -> Fam ctx (nbe ctx t).
Proof. intros ctx t Hok. apply fam_witness. Qed.

(* NbE computes meet / join as the concept-lattice operations. *)
Lemma nbe_meet : forall ctx a b,
  nbe ctx (TMeet a b) = cmeet ctx (eval ctx a) (eval ctx b).
Proof. intros ctx a b. reflexivity. Qed.

Lemma nbe_join : forall ctx a b,
  nbe ctx (TJoin a b) = cjoin ctx (eval ctx a) (eval ctx b).
Proof. intros ctx a b. reflexivity. Qed.

(* NbE of the empty extent is the Kernel K. *)
Lemma nbe_bot : forall ctx, nbe_bs ctx 0 = kernel ctx.
Proof. intros ctx. reflexivity. Qed.

(* ------------------------------------------------------------------ *)
(* Empty (bottom) type with its Quantitative Type Theory weight.       *)
(* ------------------------------------------------------------------ *)

(* The empty type: no constructors. *)
Inductive BotTy : Type := .

(* QTT quantities: Q0 = erased (weight 0), Q1 = linear (used once),
   Qw = unrestricted. *)
Inductive Qty := Q0 | Q1 | Qw.

Definition qrank (q : Qty) : Z :=
  match q with Q0 => 0 | Q1 => 1 | Qw => 2 end.

Definition qle (a b : Qty) : Prop := (qrank a <= qrank b)%Z.

(* The empty type carries weight Q0: it is never used. *)
Definition bot_weight : Qty := Q0.

Lemma bot_elim : forall (X : Type), BotTy -> X.
Proof. intros X b. destruct b. Qed.

Lemma qle_refl : forall q, qle q q.
Proof. intros q. unfold qle. lia. Qed.

Lemma qle_trans : forall a b c, qle a b -> qle b c -> qle a c.
Proof. intros a b c H1 H2. unfold qle in *. lia. Qed.

Lemma qle_antisym : forall a b, qle a b -> qle b a -> a = b.
Proof.
  intros a b H1 H2. unfold qle in *.
  destruct a, b; simpl in *; try lia; reflexivity.
Qed.

Lemma q0_least : forall q, qle Q0 q.
Proof. intros q. destruct q; unfold qle; simpl; lia. Qed.

Lemma bot_weight_least : forall q, qle bot_weight q.
Proof. intros q. unfold bot_weight. apply q0_least. Qed.

(* The QTT weight of a normal form: Q0 for the empty extent, Q1
   otherwise. The weight is monotone in the lattice order. *)
Definition nf_weight (ctx : Context) (A : Z) : Qty :=
  if Z.eqb A 0 then Q0 else Q1.

Lemma nf_weight_zero : forall ctx, nf_weight ctx 0 = Q0.
Proof. intros ctx. reflexivity. Qed.

Lemma nf_weight_mono : forall ctx A B,
  bsub A B -> qle (nf_weight ctx A) (nf_weight ctx B).
Proof.
  intros ctx A B Hle. unfold nf_weight, qle.
  destruct (Z.eqb A 0) eqn:EA; destruct (Z.eqb B 0) eqn:EB; simpl; try lia.
  exfalso. apply Z.eqb_neq in EA. apply Z.eqb_eq in EB. subst B.
  apply bsub_zero in Hle. congruence.
Qed.
