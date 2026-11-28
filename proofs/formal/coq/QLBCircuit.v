(* Copyright (C) 2026 AHMADALIPARR
   SPDX-License-Identifier: AGPL-3.0-only *)
(* QLBCircuit.v -- QLB Part 3 (Lean + Coq formalization of QROM circuit
   semantics and lookup correctness). Coq 8.18.0, stdlib only
   (List, PeanoNat, Bool, Program.Equality, Lia), matching the existing
   Coq files in this directory. No Admitted, no admit, no Abort,
   no Axiom, no sorry. Stdlib imports are List, PeanoNat, Bool,
   String, Lia only -- in particular no Program.Equality: case-splits
   on the indexed registers are proved axiom-free via the eliminators
   with index-matching (convoy) motives (see bvec_S_inv), because
   `dependent destruction` would import the Eqdep.eq_rect_eq axiom.

   WHICH CIRCUITS ARE FORMALIZED: the QLB Part 2 OpenQASM 3 circuits
   (qlb/qrom.qasm, qlb/oracle.qasm, qlb/grover.qasm) DO NOT EXIST yet in
   this repo (no qlb/ directory at the time of writing, 2026-11-28) --
   Part 2 runs in parallel and had not delivered them. This file therefore
   formalizes the QROM DESIGN GENERICALLY, exactly as specified in the
   QLB brief: address register (n = ceil(log2 N) qubits for N lemmas),
   data register holding a 6-bit invariant mask + compact lemma payload,
   ancilla register; address preparation (uniform superposition over valid
   addresses), invariant-mask matching (multi-controlled phase marking
   when the stored mask contains the required bits), amplitude
   amplification (Grover iterations derived from the match fraction),
   ancillary-register uncomputation (ancilla returns to |0>). When the
   Part 2 circuits land, their gate-level semantics should be checked
   against the functions defined here (qrom_lookup, mask_matches,
   grover_iters, ancilla_compute / ancilla_uncompute).

   CRITICAL DISTINCTION (preserved here, per the brief): the Racket mask
   comparison establishes COMPATIBILITY between registered invariant sets;
   the LCF thm (lisp/uor_lcf_kernel.lisp) is the SEMANTIC PROOF that an
   implementation actually preserves those invariants. A certified FCA bit
   is earned ONLY by an LCF thm, never by a mask alone. Accordingly,
   `mask_matches` below is a predicate about REGISTERED MASKS ONLY: it
   says the stored mask contains the required bits. It does NOT claim the
   implementation preserves any invariant. Nothing in this file proves an
   implementation preserves an invariant; that is the LCF thm's job.

   PARAMETERIZATION: everything is parameterized by table size N and mask
   width (6 bits, fixed by the QROM design). No specific lemma count is
   hardcoded in the general lemmas. A concrete 8-entry instance
   (`example_table`, section 6) is proved for the lookup / matching /
   iteration lemmas.

   PROVED IN THIS FILE (lemmas/theorems, kernel-checked, zero axioms):
     bxor_self, bxor_cancel, bxor_zero_r,
     addr_bits_ok,
     uncompute_register, uncompute_zero_register,
     mask_matches_refl, mask_matches_empty, mask_matches_trans,
     mask_matches_dec, matchesb_true_iff,
     lookup_correct, lookup_build, matching_addrs_mem, match_count_le,
     exists_match_of_pos,
     grover_iters_sq_le, grover_iters_sq_gt, grover_bound_8_1,
     example_lookup_3, example_matching_addrs, example_match_unique,
     example_match_count, example_grover_iters, example_addr_bits,
     example_bound.

   SOURCE-LEVEL ONLY / CONJECTURE (NOT a theorem -- see section 5):
     `grover_success_bound_conjecture` -- the intended Grover
     success-probability lower bound (1 - M/N, as the fraction (N-M)/N).
     The CLAIM that a Grover-amplified measurement returns a matching
     lemma address with probability >= this bound is a CONJECTURE in this
     file: proving it needs real analysis of the Grover rotation, which
     Coq's stdlib nat rationals cannot express here. What IS proved is
     the discrete part: the iteration count is the integer square root of
     N/M (grover_iters_sq_le / grover_iters_sq_gt), and the bound's
     numerator/denominator evaluate as stated (grover_bound_8_1).
     Do NOT cite this file as proving the Grover success probability.

   VERIFICATION (exact commands, run 2026-11-28):
     coqc proofs/formal/coq/QLBCircuit.v
   exit 0, no errors, no warnings. `Print Assumptions` output for the key
   theorems is at the end of the file: "Closed under the global context"
   for each. Coq version: 8.18.0 (reinstalled via apt; see the report). *)

Require Import Coq.Lists.List.
Require Import Coq.Arith.PeanoNat.
Require Import Coq.Bool.Bool.
Require Import Coq.Strings.String.
Require Import Lia.
Import ListNotations.

(* ------------------------------------------------------------------ *)
(* Section 1. Bit-vectors (the qubit registers' classical shadow).   *)
(* A BVec n is a length-n vector of bits. Registers are built from   *)
(* BVec below (section 2). XOR is defined by recursion on the index  *)
(* via head/tail projections: a direct two-vector match is rejected  *)
(* by Coq's exhaustiveness checker for indexed families, so bxor     *)
(* goes through bhead/btail (the bnil branches there are dead code   *)
(* that typechecks because their return type does not mention the    *)
(* impossible index).                                                *)
(* ------------------------------------------------------------------ *)

Inductive BVec : nat -> Type :=
| bnil : BVec 0
| bcons : bool -> forall n : nat, BVec n -> BVec (S n).

(* The all-false vector (the |0...0> state). *)
Fixpoint bzeros (n : nat) : BVec n :=
  match n with
  | 0 => bnil
  | S n' => bcons false n' (bzeros n')
  end.

(* Head of a non-empty vector (dead bnil branch returns false). *)
Definition bhead {n : nat} (v : BVec (S n)) : bool :=
  match v with
  | bnil => false
  | bcons b _ _ => b
  end.

(* Tail of a non-empty vector (dead bnil branch returns bzeros). *)
Definition btail {n : nat} (v : BVec (S n)) : BVec n :=
  match v in BVec m return (match m with 0 => BVec n | S n' => BVec n' end) with
  | bnil => bzeros n
  | bcons _ n' t => t
  end.

(* Bitwise XOR of two vectors of the same length. *)
Fixpoint bxor {n : nat} : BVec n -> BVec n -> BVec n :=
  match n as n0 return BVec n0 -> BVec n0 -> BVec n0 with
  | 0 => fun _ _ => bnil
  | S n' => fun x y => bcons (xorb (bhead x) (bhead y)) n' (bxor (btail x) (btail y))
  end.

(* A BVec 0 is bnil. Proved via the eliminator with an index-matching
   (convoy) motive -- plain `destruct` cannot case-split an indexed
   family when the goal mentions other terms at the same index, and
   `dependent destruction` would import the Eqdep.eq_rect_eq axiom, so
   the inversion lemmas below are all proved axiom-free this way. *)
Lemma bvec0_eq : forall v : BVec 0, v = bnil.
Proof.
  intros v.
  refine (BVec_ind (fun n0 v0 => match n0 as n2 return BVec n2 -> Prop with
                                  | 0 => fun v1 => v1 = bnil
                                  | S _ => fun _ => True
                                  end v0) _ _ 0 v).
  - reflexivity.
  - intros b n1 w _. exact I.
Qed.

(* Inversion for non-empty vectors, axiom-free (same convoy motive). *)
Lemma bvec_S_inv : forall n (v : BVec (S n)),
  exists (b : bool) (w : BVec n), v = bcons b n w.
Proof.
  intros n v.
  refine (BVec_ind (fun n0 v0 => match n0 as n2 return BVec n2 -> Prop with
                                  | 0 => fun _ => True
                                  | S n1 => fun v1 => exists (b : bool) (w : BVec n1),
                                                        v1 = bcons b n1 w
                                  end v0) _ _ (S n) v).
  - exact I.
  - intros b n1 w. exists b, w. reflexivity.
Qed.

(* XOR on cons cells, by computation. *)
Lemma bxor_cons : forall n (b c : bool) (x y : BVec n),
  bxor (bcons b n x) (bcons c n y) = bcons (xorb b c) n (bxor x y).
Proof. intros. reflexivity. Qed.

Lemma bxor_nil : bxor bnil bnil = bnil.
Proof. reflexivity. Qed.

(* XOR with itself is zero. *)
Lemma bxor_self : forall n (v : BVec n), bxor v v = bzeros n.
Proof.
  intros n v. induction v as [|b n' v' IH]; simpl.
  - reflexivity.
  - rewrite IH. rewrite Bool.xorb_nilpotent. reflexivity.
Qed.

(* XOR is involutive: XORing twice cancels. This is the engine of the
   uncomputation theorem (section 2). *)
Lemma bxor_cancel : forall n (a b : BVec n), bxor (bxor a b) b = a.
Proof.
  intros n a. induction a as [|b0 n' a' IH]; intros b.
  - reflexivity.
  - destruct (bvec_S_inv n' b) as [c [b' Hb]].
    rewrite Hb. rewrite bxor_cons. rewrite bxor_cons.
    rewrite Bool.xorb_assoc_reverse. rewrite Bool.xorb_nilpotent.
    rewrite Bool.xorb_false_r. rewrite IH. reflexivity.
Qed.

(* XOR with zero is the identity. *)
Lemma bxor_zero_r : forall n (v : BVec n), bxor v (bzeros n) = v.
Proof.
  intros n v. induction v as [|b n' v' IH]; simpl.
  - reflexivity.
  - rewrite Bool.xorb_false_r. rewrite IH. reflexivity.
Qed.

(* ------------------------------------------------------------------ *)
(* Section 2. The registers.                                          *)
(*   AddrReg n  : the address register (n qubits, n = ceil(log2 N)).  *)
(*   DataReg    : the data register (6-bit invariant mask + payload). *)
(*   AncillaReg : the ancilla register (m qubits).                    *)
(* ------------------------------------------------------------------ *)

Inductive AddrReg : nat -> Type :=
| mkAddr : forall n : nat, BVec n -> AddrReg n.

Inductive DataReg : Type :=
| mkData : BVec 6 -> nat -> DataReg.

Inductive AncillaReg : nat -> Type :=
| mkAnc : forall m : nat, BVec m -> AncillaReg m.

(* The address value held in an address register. *)
Definition addr_value {n : nat} (r : AddrReg n) : BVec n :=
  match r with mkAddr _ v => v end.

(* The mask held in a data register. *)
Definition data_mask (r : DataReg) : BVec 6 :=
  match r with mkData m _ => m end.

(* The payload held in a data register. *)
Definition data_payload (r : DataReg) : nat :=
  match r with mkData _ p => p end.

(* The number of address-register qubits: n = ceil(log2 N), i.e. the
   least n with N <= 2^n. For N >= 1 this is log2 (N-1) + 1. *)
Definition addr_bits (N : nat) : nat := Nat.log2 (N - 1) + 1.

(* The address register is wide enough: N <= 2^(addr_bits N). *)
Lemma addr_bits_ok : forall N, 1 <= N -> N <= 2 ^ (addr_bits N).
Proof.
  intros N HN. destruct N as [|N'].
  - lia.
  - destruct N' as [|N''].
    + simpl. lia.
    + unfold addr_bits.
      replace (S (S N'') - 1) with (S N'') by lia.
      pose proof (Nat.log2_spec (S N'')) as Hspec.
      assert (Hpos : 0 < S N'') by lia.
      specialize (Hspec Hpos).
      destruct Hspec as [Hle Hlt].
      replace (S (Nat.log2 (S N''))) with (Nat.log2 (S N'') + 1) in Hlt by lia.
      lia.
Qed.

(* The bits held in an ancilla register. *)
Definition ancilla_bits {m : nat} (r : AncillaReg m) : BVec m :=
  match r with mkAnc _ v => v end.

(* Case analysis on an ancilla register (plain destruct works here:
   the statement's motive abstracts the vector at the same index). *)
Lemma ancilla_cases : forall m (r : AncillaReg m),
  exists v, r = mkAnc m v.
Proof.
  intros m r. destruct r as [m' v]. exists v. reflexivity.
Qed.

(* The oracle writes the match information into the ancilla (XOR in). *)
Definition ancilla_compute {m : nat} (r : AncillaReg m) (mask : BVec m)
    : AncillaReg m :=
  mkAnc _ (bxor (ancilla_bits r) mask).

(* Uncomputation XORs the same value out again. *)
Definition ancilla_uncompute {m : nat} (r : AncillaReg m) (mask : BVec m)
    : AncillaReg m :=
  mkAnc _ (bxor (ancilla_bits r) mask).

(* (QLB-QROM-UNCOMPUTE) After the lookup + uncomputation sequence the
   ancilla register is back to its initial value. *)
Theorem uncompute_register : forall m (r : AncillaReg m) (mask : BVec m),
  ancilla_uncompute (ancilla_compute r mask) mask = r.
Proof.
  intros m r mask. destruct (ancilla_cases m r) as [v Hr].
  rewrite Hr. unfold ancilla_compute, ancilla_uncompute.
  simpl ancilla_bits.
  rewrite bxor_cancel. reflexivity.
Qed.

(* An ancilla starting at |0> returns to |0> after compute + uncompute. *)
Theorem uncompute_zero_register : forall m (mask : BVec m),
  ancilla_uncompute (ancilla_compute (mkAnc m (bzeros m)) mask) mask
    = mkAnc m (bzeros m).
Proof.
  intros m mask. apply uncompute_register.
Qed.

(* ------------------------------------------------------------------ *)
(* Section 3. Invariant masks (6 bits).                               *)
(* Bit 0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving, *)
(* 4 group-equivariant, 5 contraction-assoc. A mask is a nat < 64;   *)
(* bit i is set iff Nat.testbit mask i = true.                        *)
(* ------------------------------------------------------------------ *)

Definition Mask := nat.

(* The full 6-bit mask (all six invariant bits set). *)
Definition full_mask : Mask := 2 ^ 6 - 1.

Lemma full_mask_eq : full_mask = 63.
Proof. reflexivity. Qed.

(* The mask-matching predicate (REGISTERED MASKS ONLY -- see the header):
   the stored mask contains every required bit, i.e. the required bits
   are a subset of the stored bits. This is COMPATIBILITY between
   registered invariant sets, NOT a proof that an implementation
   preserves any invariant (that is the LCF thm's job). *)
Definition mask_matches (req stored : Mask) : Prop :=
  Nat.land req stored = req.

(* Boolean decider for mask matching (what the oracle circuit computes). *)
Definition matchesb (req stored : Mask) : bool :=
  Nat.eqb (Nat.land req stored) req.

Lemma matchesb_true_iff : forall req stored,
  matchesb req stored = true <-> mask_matches req stored.
Proof.
  intros req stored. unfold matchesb, mask_matches.
  rewrite Nat.eqb_eq. reflexivity.
Qed.

(* Matching is reflexive: a mask contains its own bits. *)
Lemma mask_matches_refl : forall m, mask_matches m m.
Proof. intros m. unfold mask_matches. apply Nat.land_diag. Qed.

(* The empty requirement matches any stored mask. *)
Lemma mask_matches_empty : forall stored, mask_matches 0 stored.
Proof. intros stored. unfold mask_matches. apply Nat.land_0_l. Qed.

(* Matching is transitive (subset order on the required bits). *)
Lemma mask_matches_trans : forall a b c,
  mask_matches a b -> mask_matches b c -> mask_matches a c.
Proof.
  intros a b c H1 H2. unfold mask_matches in *.
  transitivity (Nat.land (Nat.land a b) c).
  - rewrite H1. reflexivity.
  - rewrite <- Nat.land_assoc. rewrite H2. exact H1.
Qed.

(* Mask matching is decidable. *)
Lemma mask_matches_dec : forall req stored,
  {mask_matches req stored} + {~ mask_matches req stored}.
Proof.
  intros req stored. unfold mask_matches. apply Nat.eq_dec.
Qed.

(* ------------------------------------------------------------------ *)
(* Section 4. The QROM table and lookup.                              *)
(* The table is a function address -> mask; a list-built table is the *)
(* concrete form (map f (seq 0 N)) whose lookup is proved correct.    *)
(* ------------------------------------------------------------------ *)

(* A QROM table of N lemmas, as a function address -> stored mask. *)
Definition QROMTable := nat -> Mask.

(* The QROM lookup function (address -> stored mask). *)
Definition qrom_lookup (table : QROMTable) (a : nat) : Mask := table a.

(* (QLB-QROM-LOOKUP, function form) Lookup returns the stored mask. *)
Theorem lookup_correct : forall (table : QROMTable) (a : nat),
  qrom_lookup table a = table a.
Proof. reflexivity. Qed.

(* A list-built table: entry a is f a, for a = 0 .. N-1. *)
Definition build_table (f : nat -> Mask) (N : nat) : list Mask :=
  map f (seq 0 N).

(* Lookup in a sequence: the a-th entry of seq start len is start + a. *)
Lemma nth_error_seq_some : forall len start a, a < len ->
  nth_error (seq start len) a = Some (start + a).
Proof.
  induction len as [|len' IH]; intros start a Ha.
  - lia.
  - destruct a as [|a'].
    + simpl. rewrite Nat.add_0_r. reflexivity.
    + simpl. rewrite IH by lia. rewrite Nat.add_succ_r. reflexivity.
Qed.

(* (QLB-QROM-LOOKUP) Lookup correctness: looking up an address in a
   list-built table returns the stored mask for that address. *)
Theorem lookup_build : forall (f : nat -> Mask) (N : nat) (a : nat),
  a < N -> nth_error (build_table f N) a = Some (f a).
Proof.
  intros f N a Ha. unfold build_table. rewrite nth_error_map.
  rewrite nth_error_seq_some by exact Ha.
  reflexivity.
Qed.

(* The table as a function, backed by a list of entries (default 0
   out of range). *)
Definition table_of_list (entries : list Mask) : QROMTable :=
  fun a => nth a entries 0.

(* The matching addresses: valid addresses whose stored mask contains
   the required bits (the set the oracle phase-marks). *)
Definition matching_addrs (t : list Mask) (req N : nat) : list nat :=
  filter (fun a => matchesb req (nth a t 0)) (seq 0 N).

Lemma matching_addrs_mem : forall (t : list Mask) (req N a : nat),
  In a (matching_addrs t req N) <-> a < N /\ mask_matches req (nth a t 0).
Proof.
  intros t req N a. unfold matching_addrs.
  rewrite filter_In. rewrite in_seq. split.
  - intros [[H1 H2] H3]. split.
    + lia.
    + apply matchesb_true_iff. exact H3.
  - intros [H1 H2]. split.
    + lia.
    + apply matchesb_true_iff. exact H2.
Qed.

(* The number of matching addresses. *)
Definition match_count (t : list Mask) (req N : nat) : nat :=
  List.length (matching_addrs t req N).

Lemma qlb_filter_length_le : forall (f : nat -> bool) (l : list nat),
  List.length (filter f l) <= List.length l.
Proof.
  intros f l. induction l as [|x l IH]; simpl.
  - lia.
  - destruct (f x); simpl; lia.
Qed.

(* There are never more matching addresses than valid addresses. *)
Lemma match_count_le : forall (t : list Mask) (req N : nat),
  match_count t req N <= N.
Proof.
  intros t req N. unfold match_count, matching_addrs.
  apply Nat.le_trans with (List.length (seq 0 N)).
  - apply qlb_filter_length_le.
  - rewrite seq_length. lia.
Qed.

(* A matching address exists whenever the match count is positive. *)
Lemma exists_match_of_pos : forall (t : list Mask) (req N : nat),
  0 < match_count t req N -> exists a, In a (matching_addrs t req N).
Proof.
  intros t req N H. unfold match_count in H.
  destruct (matching_addrs t req N) as [|a rest] eqn:Heq.
  - simpl in H. lia.
  - exists a. apply in_eq.
Qed.

(* ------------------------------------------------------------------ *)
(* Section 5. Grover iteration count (the proved discrete part) and  *)
(* the success-probability bound (CONJECTURE, source-level only).     *)
(* With M matching addresses out of N, the standard Grover iteration *)
(* count is floor(pi/4 * sqrt(N/M)). The pi/4 factor and the success *)
(* probability are real analysis (see the conjecture below). What Coq *)
(* CAN prove is the integer square-root character of the count.       *)
(* ------------------------------------------------------------------ *)

(* The Grover iteration count (integer part): floor(sqrt(N/M)). *)
Definition grover_iters (N M : nat) : nat := Nat.sqrt (N / M).

(* The iteration count squared does not exceed N/M. *)
Lemma grover_iters_sq_le : forall N M,
  grover_iters N M * grover_iters N M <= N / M.
Proof.
  intros N M. unfold grover_iters.
  pose proof (Nat.sqrt_spec (N / M) (Nat.le_0_l (N / M))) as Hspec.
  destruct Hspec as [H1 H2]. exact H1.
Qed.

(* The next square strictly exceeds N/M (so the count is maximal). *)
Lemma grover_iters_sq_gt : forall N M,
  N / M < (grover_iters N M + 1) * (grover_iters N M + 1).
Proof.
  intros N M. unfold grover_iters.
  pose proof (Nat.sqrt_spec (N / M) (Nat.le_0_l (N / M))) as Hspec.
  destruct Hspec as [H1 H2].
  replace (S (Nat.sqrt (N / M))) with (Nat.sqrt (N / M) + 1) in H2 by lia.
  exact H2.
Qed.

(* Numerator of the conjectured Grover success-probability lower bound
   (the bound is the fraction (N-M)/N). *)
Definition grover_bound_num (N M : nat) : nat := N - M.

(* Denominator of the conjectured Grover success-probability lower
   bound. *)
Definition grover_bound_den (N M : nat) : nat := N.

(* CONJECTURE (QLB-GROVER-BOUND, UNPROVED -- source-level only):
   Let M = match_count t req N with 0 < M <= N. After
   `grover_iters N M` Grover iterations, measuring the address register
   returns a matching lemma address with probability >= (N-M)/N.
   Requires real analysis of the Grover rotation; not provable with the
   nat rationals available here. The discrete facts that ARE proved are
   grover_iters_sq_le / grover_iters_sq_gt above. *)
Definition grover_success_bound_conjecture : string :=
  "CONJECTURE (unproved): P(measure matching address) >= (N-M)/N after
   grover_iters N M Grover iterations. See grover_bound_num /
   grover_bound_den.".

(* The bound's value for the 8-entry, 1-match instance: 7/8. This is a
   computation about the DEFINITION, not a proof of the probability
   claim (see the conjecture above). *)
Lemma grover_bound_8_1 :
  grover_bound_num 8 1 = 7 /\ grover_bound_den 8 1 = 8.
Proof. split; reflexivity. Qed.

(* ------------------------------------------------------------------ *)
(* Section 6. Concrete instance: an 8-entry table (N = 8, n = 3      *)
(* address qubits). Masks are chosen so that exactly one entry        *)
(* (address 3) contains bit 5 (contraction-assoc); the requirement    *)
(* req = 32 (bit 5 only) therefore has match count M = 1,             *)
(* grover_iters 8 1 = 2, bound 7/8.                                   *)
(*   addr : mask (decimal) : payload (payload is illustrative; the    *)
(*   table here stores masks only, as in the QROMTable definition).   *)
(*   0 : 15   1 : 19   2 : 7   3 : 47 <- the unique match for req = 32 *)
(*   4 : 27   5 : 5    6 : 21  7 : 9                                    *)
(* ------------------------------------------------------------------ *)

Definition example_table : list Mask := [15; 19; 7; 47; 27; 5; 21; 9].

(* The example requirement: bit 5 (contraction-assoc) only. *)
Definition example_req : Mask := 2 ^ 5.

Lemma example_req_eq : example_req = 32.
Proof. reflexivity. Qed.

(* Lookup at address 3 returns the stored mask 47. *)
Lemma example_lookup_3 :
  nth_error example_table 3 = Some 47.
Proof. reflexivity. Qed.

(* The matching set for the example is exactly [3]. *)
Lemma example_matching_addrs :
  matching_addrs example_table example_req 8 = [3].
Proof. reflexivity. Qed.

(* The unique matching address is 3. *)
Lemma example_match_unique : forall a,
  In a (matching_addrs example_table example_req 8) -> a = 3.
Proof.
  intros a H. rewrite example_matching_addrs in H.
  simpl in H. destruct H as [H | H].
  - symmetry. exact H.
  - contradiction.
Qed.

(* The example match count is M = 1. *)
Lemma example_match_count :
  match_count example_table example_req 8 = 1.
Proof. reflexivity. Qed.

(* The example Grover iteration count is floor(sqrt(8/1)) = 2. *)
Lemma example_grover_iters : grover_iters 8 1 = 2.
Proof.
  unfold grover_iters. replace (8 / 1) with 8 by reflexivity.
  pose proof (Nat.sqrt_spec 8 (Nat.le_0_l 8)) as Hspec.
  destruct Hspec as [H1 H2].
  destruct (Nat.sqrt 8) as [| [| k]] eqn:E; simpl in *; lia.
Qed.

(* The example address register needs 3 qubits (8 <= 2^3). *)
Lemma example_addr_bits : addr_bits 8 = 3.
Proof. reflexivity. Qed.

(* The example bound is 7/8 (numerator/denominator of the definition). *)
Lemma example_bound :
  grover_bound_num 8 (match_count example_table example_req 8) = 7 /\
  grover_bound_den 8 (match_count example_table example_req 8) = 8.
Proof.
  rewrite example_match_count. apply grover_bound_8_1.
Qed.

(* ------------------------------------------------------------------ *)
(* Axiom audit for the key theorems: each must report               *)
(* "Closed under the global context".                                *)
(* ------------------------------------------------------------------ *)

Print Assumptions lookup_correct.
Print Assumptions lookup_build.
Print Assumptions matching_addrs_mem.
Print Assumptions uncompute_register.
Print Assumptions uncompute_zero_register.
Print Assumptions bxor_cancel.
Print Assumptions mask_matches_trans.
Print Assumptions grover_iters_sq_le.
Print Assumptions grover_iters_sq_gt.
Print Assumptions example_match_unique.
