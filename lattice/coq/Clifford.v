(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* BOTT-GALOIS SYMBOLIC TENSOR KERNEL -- component 7 *)
(* Clifford algebra Cl(p,q) over a finite generator set, in Coq. *)
(* Abstract free algebra with relations; no external code is mirrored. *)
(* Invariant bitmask (lattice/compiler_manifest.rkt, bits 0-5): *)
(*   0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving, *)
(*   4 group-equivariant, 5 contraction-assoc. *)
(* This file bears on bits 0 (linearity, via the signed-word algebra) *)
(* and 5 (contraction-assoc, via associativity of the product). *)

Require Import ZArith.
Require Import List.
Require Import Lia.
Import ListNotations.
Open Scope Z_scope.

(* A signed word is (coefficient, canonical word).  The canonical word *)
(* is a strictly increasing list of generator indices; coefficient 0 *)
(* is the zero element.  A word is a plain list of generator indices. *)

Definition sword := (Z * list nat)%type.

Definition neg_sw (a : sword) : sword := (- fst a, snd a).

Section Clifford.

Variable sq : nat -> Z.
(* sq i is the square of generator i.  In Cl(p,q), sq i = 1 for i < p *)
(* and sq i = -1 for i >= p; here sq is kept general. *)

(* Insert generator i in front of a canonical (sorted) word, producing *)
(* the canonical form of i * word, with the sign from swapping i past *)
(* larger generators and the square law when i is repeated. *)
Fixpoint insert_front (i : nat) (l : list nat) : sword :=
  match l with
  | [] => (1, [i])
  | j :: l' =>
      if Nat.eq_dec i j then (sq i, l')
      else if Nat.ltb i j then (1, i :: j :: l')
      else let (s, l'') := insert_front i l' in (- s, j :: l'')
  end.

(* Multiply a list of generators on the left of a canonical word. *)
(* mul_list l acc is the canonical form of (product of l) * acc. *)
Fixpoint mul_list (l : list nat) (acc : list nat) : sword :=
  match l with
  | [] => (1, acc)
  | i :: l' =>
      let (s, l'') := mul_list l' acc in
      let (t, l''') := insert_front i l'' in
      (s * t, l''')
  end.

(* Reduce a word to canonical signed form. *)
Definition reduce (w : list nat) : sword := mul_list w [].

(* Geometric product of two signed words. *)
Definition sw_mul (a b : sword) : sword :=
  let (s, l) := mul_list (snd a) (snd b) in
  (fst a * fst b * s, l).

(* Geometric product of two words. *)
Definition word_mul (w1 w2 : list nat) : sword :=
  sw_mul (reduce w1) (reduce w2).

(* Grade: length of the word after reduction. *)
Definition word_grade (w : list nat) : nat := length (snd (reduce w)).

Definition sw_grade (a : sword) : nat := length (snd a).

(* Grade involution: negate odd-grade words, leave even-grade words. *)
Definition invol_sw (a : sword) : sword :=
  (if Nat.even (sw_grade a) then fst a else - fst a, snd a).

(* ------------------------------------------------------------------ *)
(* insert_front: length and parity lemmas                             *)
(* ------------------------------------------------------------------ *)

Lemma insert_front_length :
  forall i l, (length (snd (insert_front i l)) <= S (length l))%nat.
Proof.
  intros i l; revert i.
  induction l as [| j l' IH]; intros i; simpl.
  - lia.
  - destruct (Nat.eq_dec i j) as [->|Hne].
    + simpl. lia.
    + destruct (Nat.ltb i j) eqn:E.
      * simpl. lia.
      * destruct (insert_front i l') as [s l''] eqn:Hi.
        simpl. specialize (IH i). rewrite Hi in IH. simpl in IH. lia.
Qed.

Lemma insert_front_even :
  forall i l,
    Nat.even (length (snd (insert_front i l))) = Nat.even (S (length l)).
Proof.
  intros i l; revert i.
  induction l as [| j l' IH]; intros i; simpl.
  - reflexivity.
  - destruct (Nat.eq_dec i j) as [->|Hne].
    + (* i = j: result length is length l'; S (length (j::l')) = S (S (length l')) *)
      reflexivity.
    + destruct (Nat.ltb i j) eqn:E.
      * reflexivity.
      * destruct (insert_front i l') as [s l''] eqn:Hi.
        specialize (IH i). rewrite Hi in IH.
        cbn [insert_front length snd].
        cbn [length snd].
        cbn [snd] in IH.
        rewrite Nat.even_succ.
        rewrite <- Nat.negb_even.
        rewrite IH.
        rewrite Nat.even_succ.
        rewrite <- Nat.negb_even.
        destruct (Nat.even (length l')); reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* mul_list: length and parity lemmas                                 *)
(* ------------------------------------------------------------------ *)

Lemma mul_list_length :
  forall l acc, (length (snd (mul_list l acc)) <= length l + length acc)%nat.
Proof.
  induction l as [| i l' IH]; intros acc; simpl.
  - lia.
  - destruct (mul_list l' acc) as [s l''] eqn:Hm.
    destruct (insert_front i l'') as [t l'''] eqn:Hi.
    simpl. pose proof (insert_front_length i l'') as Hlen.
    rewrite Hi in Hlen. simpl in Hlen.
    specialize (IH acc). rewrite Hm in IH. simpl in IH. lia.
Qed.

Lemma mul_list_even :
  forall l acc,
    Nat.even (length (snd (mul_list l acc))) =
    Nat.even (length l + length acc).
Proof.
  induction l as [| i l' IH]; intros acc.
  - reflexivity.
  - destruct (mul_list l' acc) as [s l''] eqn:Hm.
    destruct (insert_front i l'') as [t l'''] eqn:Hi.
    specialize (IH acc). rewrite Hm in IH. cbn [snd] in IH.
    cbn [mul_list length snd].
    rewrite Hm. rewrite Hi.
    cbn [length snd].
    pose proof (insert_front_even i l'') as Hif.
    rewrite Hi in Hif. cbn [snd] in Hif.
    rewrite Hif.
    rewrite Nat.add_succ_l.
    rewrite Nat.even_succ. rewrite Nat.even_succ.
    rewrite <- Nat.negb_even. rewrite <- Nat.negb_even.
    rewrite IH. reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* (a) Generator square law                                           *)
(* ------------------------------------------------------------------ *)

Theorem gen_square : forall i, word_mul [i] [i] = (sq i, []).
Proof.
  intros i. unfold word_mul, sw_mul, reduce. simpl.
  destruct (Nat.eq_dec i i) as [_|Hne]; [|congruence].
  destruct (sq i); reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* (b) Anticommutation                                                *)
(* ------------------------------------------------------------------ *)

Theorem gen_anticomm :
  forall i j, i <> j -> word_mul [i] [j] = neg_sw (word_mul [j] [i]).
Proof.
  intros i j Hij. unfold word_mul, sw_mul, reduce, neg_sw. simpl.
  destruct (Nat.eq_dec i j) as [Heq|Hne]; [congruence|].
  destruct (Nat.eq_dec j i) as [Heq2|Hne2]; [congruence|].
  destruct (Nat.ltb i j) eqn:Eij; destruct (Nat.ltb j i) eqn:Eji.
  - apply Nat.ltb_lt in Eij. apply Nat.ltb_lt in Eji. lia.
  - (* i < j: LHS (1,[i;j]), RHS neg of (-1,[i;j]) *)
    reflexivity.
  - (* j < i: LHS (-1,[j;i]), RHS neg of (1,[j;i]) *)
    reflexivity.
  - apply Nat.ltb_ge in Eij. apply Nat.ltb_ge in Eji. lia.
Qed.

(* ------------------------------------------------------------------ *)
(* (c) Grade of a product                                             *)
(* ------------------------------------------------------------------ *)

Theorem grade_add :
  forall w1 w2,
    (sw_grade (word_mul w1 w2) <= word_grade w1 + word_grade w2)%nat.
Proof.
  intros w1 w2. unfold word_mul, sw_mul, word_grade, sw_grade, reduce.
  destruct (mul_list (snd (mul_list w1 [])) (snd (mul_list w2 [])))
    as [s l] eqn:Hm.
  simpl. pose proof (mul_list_length (snd (mul_list w1 []))
                                     (snd (mul_list w2 []))) as Hlen.
  rewrite Hm in Hlen. simpl in Hlen. exact Hlen.
Qed.

Theorem grade_parity :
  forall w1 w2,
    Nat.even (sw_grade (word_mul w1 w2)) =
    Nat.even (word_grade w1 + word_grade w2).
Proof.
  intros w1 w2. unfold word_mul, sw_mul, word_grade, sw_grade, reduce.
  destruct (mul_list (snd (mul_list w1 [])) (snd (mul_list w2 [])))
    as [s l] eqn:Hm.
  simpl. pose proof (mul_list_even (snd (mul_list w1 []))
                                   (snd (mul_list w2 []))) as Hev.
  rewrite Hm in Hev. simpl in Hev. exact Hev.
Qed.

(* ------------------------------------------------------------------ *)
(* (d) Grade involution is an algebra automorphism on words           *)
(* ------------------------------------------------------------------ *)

Lemma invol_sw_snd : forall a, snd (invol_sw a) = snd a.
Proof. intros [s l]. unfold invol_sw, sw_grade. simpl.
       destruct (Nat.even (length l)); reflexivity. Qed.

Lemma invol_sw_grade : forall a, sw_grade (invol_sw a) = sw_grade a.
Proof. intros a. unfold sw_grade. rewrite invol_sw_snd. reflexivity. Qed.

Theorem invol_invol : forall a, invol_sw (invol_sw a) = a.
Proof.
  intros [s l]. unfold invol_sw, sw_grade. simpl.
  destruct (Nat.even (length l)) eqn:E; simpl.
  - reflexivity.
  - f_equal; try reflexivity. apply Z.opp_involutive.
Qed.

Theorem invol_mul :
  forall a b, invol_sw (sw_mul a b) = sw_mul (invol_sw a) (invol_sw b).
Proof.
  intros [sa la] [sb lb].
  unfold invol_sw, sw_mul, sw_grade. simpl.
  destruct (mul_list la lb) as [s l] eqn:Hm.
  simpl.
  (* parity of the product grade *)
  pose proof (mul_list_even la lb) as Hev.
  rewrite Hm in Hev. simpl in Hev.
  rewrite Hev. rewrite Nat.even_add.
  destruct (Nat.even (length la)) eqn:Ea;
  destruct (Nat.even (length lb)) eqn:Eb; simpl; f_equal; ring.
Qed.

End Clifford.

(* ------------------------------------------------------------------ *)
(* (c) Associativity for the concrete 2-generator case Cl(1,1),       *)
(* by exhaustive case analysis over the four basis words [], [0],     *)
(* [1], [0;1].  sq11 i = 1 for i = 0 and -1 otherwise (p = 1, q = 1). *)
(* ------------------------------------------------------------------ *)

Definition sq11 (n : nat) : Z := if Nat.eq_dec n 0 then 1 else -1.

Definition cl11_basis (w : list nat) : Prop :=
  w = [] \/ w = [0%nat] \/ w = [1%nat] \/ w = [0%nat; 1%nat].

Theorem cl11_assoc :
  forall w1 w2 w3,
    cl11_basis w1 -> cl11_basis w2 -> cl11_basis w3 ->
    sw_mul sq11 (word_mul sq11 w1 w2) (reduce sq11 w3) =
    sw_mul sq11 (reduce sq11 w1) (word_mul sq11 w2 w3).
Proof.
  intros w1 w2 w3 H1 H2 H3.
  destruct H1 as [E1 | [E1 | [E1 | E1]]]; subst w1;
  destruct H2 as [E2 | [E2 | [E2 | E2]]]; subst w2;
  destruct H3 as [E3 | [E3 | [E3 | E3]]]; subst w3; reflexivity.
Qed.

(* Print Assumptions checks (also run from the command line). *)
Print Assumptions gen_square.
Print Assumptions gen_anticomm.
Print Assumptions grade_add.
Print Assumptions grade_parity.
Print Assumptions invol_invol.
Print Assumptions invol_mul.
Print Assumptions cl11_assoc.
