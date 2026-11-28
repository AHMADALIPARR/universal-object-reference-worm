(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* BOTT-GALOIS SYMBOLIC TENSOR KERNEL -- component 7 *)
(* Contraction equivalence at the shape level, in Coq. *)
(* Invariant bitmask (lattice/compiler_manifest.rkt, bits 0-5): *)
(*   0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving, *)
(*   4 group-equivariant, 5 contraction-assoc. *)
(* This file bears on bit 5 (contraction-assoc): a contraction path *)
(* rewrite is admissible iff the meet of invariants is preserved, *)
(* which requires contraction to be order-independent and associative *)
(* at the shape level, as proved below.  Shapes are lists of nats *)
(* (dimension sizes); a contraction of two shapes over a shared index *)
(* removes that index from each shape and concatenates the rest. *)

Require Import List.
Require Import Lia.
Import ListNotations.

(* A shape is a list of dimension sizes. *)
Definition shape := list nat.

(* Remove the element at position n (0-based); out-of-range is the identity. *)
Fixpoint remove_at (n : nat) (l : list nat) : list nat :=
  match n, l with
  | 0, _ :: t => t
  | S n', h :: t => h :: remove_at n' t
  | _, [] => []
  end.

(* Contract shapes s1 and s2 over index i of s1 and index j of s2. *)
(* The shared index must satisfy nth i s1 0 = nth j s2 0; the shape *)
(* result does not depend on the value, only on the positions. *)
Definition contract (s1 s2 : shape) (i j : nat) : shape :=
  remove_at i s1 ++ remove_at j s2.

(* Remove a list of indices, in order, from a shape. *)
Fixpoint remove_all (is : list nat) (l : list nat) : list nat :=
  match is with
  | [] => l
  | i :: is' => remove_all is' (remove_at i l)
  end.

(* Contract two shapes over a list of index pairs (here given as two *)
(* parallel index lists).  The empty contraction is the identity. *)
Definition contract_all (s1 s2 : shape) (is js : list nat) : shape :=
  remove_all is s1 ++ remove_all js s2.

(* ------------------------------------------------------------------ *)
(* remove_at lemmas                                                   *)
(* ------------------------------------------------------------------ *)

Lemma length_remove_at :
  forall l n, (n < length l)%nat -> (length (remove_at n l) = length l - 1)%nat.
Proof.
  induction l as [| h t IH]; intros n Hn; simpl in Hn.
  - lia.
  - destruct n as [| n']; simpl.
    + lia.
    + specialize (IH n'). assert (Hlt : (n' < length t)%nat) by lia.
      specialize (IH Hlt). rewrite IH. lia.
Qed.

Lemma remove_at_app_lt :
  forall l1 l2 n, (n < length l1)%nat ->
    remove_at n (l1 ++ l2) = remove_at n l1 ++ l2.
Proof.
  intros l1; induction l1 as [| h t IH]; intros l2 n Hn; simpl in Hn.
  - lia.
  - destruct n as [| n']; simpl.
    + reflexivity.
    + rewrite (IH l2 n') by lia. reflexivity.
Qed.

Lemma remove_at_app_ge :
  forall l1 l2 n, (length l1 <= n)%nat ->
    remove_at n (l1 ++ l2) = l1 ++ remove_at (n - length l1)%nat l2.
Proof.
  intros l1; induction l1 as [| h t IH]; intros l2 n Hn.
  - simpl. replace (n - 0)%nat with n by lia. reflexivity.
  - destruct n as [| n']; simpl in Hn.
    + lia.
    + simpl. rewrite (IH l2 n') by lia. reflexivity.
Qed.

Lemma remove_at_nil : forall n, remove_at n [] = [].
Proof. destruct n; reflexivity. Qed.

Lemma remove_at_remove_at :
  forall l i j, (i < j)%nat ->
    remove_at i (remove_at j l) = remove_at (j - 1)%nat (remove_at i l).
Proof.
  intros l; induction l as [| h t IH]; intros i j Hij.
  - rewrite !remove_at_nil. reflexivity.
  - destruct i as [| i']; destruct j as [| j']; simpl in Hij; try lia.
    + (* i = 0, j = S j' *)
      replace (S j' - 1)%nat with j' by lia. simpl. reflexivity.
    + (* i = S i', j = S j' *)
      destruct j' as [| j'']; simpl in Hij; try lia.
      replace (S (S j'') - 1)%nat with (S j'') by lia.
      replace (remove_at (S (S j'')) (h :: t))
        with (h :: remove_at (S j'') t) by reflexivity.
      replace (remove_at (S i') (h :: remove_at (S j'') t))
        with (h :: remove_at i' (remove_at (S j'') t)) by reflexivity.
      replace (remove_at (S i') (h :: t))
        with (h :: remove_at i' t) by reflexivity.
      replace (remove_at (S j'') (h :: remove_at i' t))
        with (h :: remove_at j'' (remove_at i' t)) by reflexivity.
      pose proof (IH i' (S j'') ltac:(lia)) as Hih.
      replace (S j'' - 1)%nat with j'' in Hih by lia.
      rewrite Hih. reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* (a) Contraction commutation for disjoint index pairs               *)
(* Contracting pair (i2,j2) first and then (i1,j1) gives the same     *)
(* shape as contracting (i1,j1) first and then the shifted pair       *)
(* (i2-1, j2-1): both remove exactly {i1,i2} from s1 and {j1,j2}     *)
(* from s2.                                                           *)
(* ------------------------------------------------------------------ *)

Theorem contract_commute :
  forall s1 s2 i1 i2 j1 j2,
    (i1 < i2)%nat -> (j1 < j2)%nat ->
    remove_at i1 (remove_at i2 s1) ++ remove_at j1 (remove_at j2 s2) =
    remove_at (i2 - 1)%nat (remove_at i1 s1) ++
    remove_at (j2 - 1)%nat (remove_at j1 s2).
Proof.
  intros s1 s2 i1 i2 j1 j2 H1 H2.
  rewrite (remove_at_remove_at s1 i1 i2 H1).
  rewrite (remove_at_remove_at s2 j1 j2 H2).
  reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* (b) Contraction associativity at the shape level                   *)
(* (A*B)*C = A*(B*C) when the two contractions are the A-B contraction *)
(* over (i,j) and the B-C contraction over (k,l) with j < k (the B    *)
(* indices are distinct, j first).  On the left, the B-C contraction *)
(* hits the concatenated shape at offset length (remove_at i a) +     *)
(* (k-1): the length of the A-part plus the B-index k shifted down by *)
(* one for the removed index j.  On the right, the A-B contraction    *)
(* hits the concatenated B-C shape at index j, unshifted since j < k. *)
(* ------------------------------------------------------------------ *)

Theorem contract_assoc :
  forall a b c i j k l,
    (j < k)%nat -> (k < length b)%nat ->
    (i < length a)%nat -> (l < length c)%nat ->
    contract (contract a b i j) c
             (length (remove_at i a) + (k - 1))%nat l =
    contract a (contract b c k l) i j.
Proof.
  intros a b c i j k l Hjk Hkb Hia Hlc.
  unfold contract.
  assert (Hjb : (j < length b)%nat) by lia.
  pose proof (length_remove_at b k Hkb) as HlenBk.
  pose proof (length_remove_at b j Hjb) as HlenB.
  rewrite (remove_at_app_ge (remove_at i a) (remove_at j b)
             (length (remove_at i a) + (k - 1))%nat ltac:(lia)).
  replace ((length (remove_at i a) + (k - 1) - length (remove_at i a))%nat)
    with (k - 1)%nat by lia.
  rewrite (remove_at_app_lt (remove_at k b) (remove_at l c) j ltac:(lia)).
  rewrite (remove_at_remove_at b j k Hjk).
  rewrite app_assoc.
  reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* (c) The empty contraction is the identity on shapes                *)
(* ------------------------------------------------------------------ *)

Theorem contract_empty :
  forall s1 s2, contract_all s1 s2 [] [] = s1 ++ s2.
Proof.
  intros s1 s2. reflexivity.
Qed.

Theorem remove_all_nil :
  forall l, remove_all [] l = l.
Proof.
  intros l. reflexivity.
Qed.

(* Print Assumptions checks (also run from the command line). *)
Print Assumptions contract_commute.
Print Assumptions contract_assoc.
Print Assumptions contract_empty.
Print Assumptions remove_all_nil.
