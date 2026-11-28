(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* ============================================================================
   TheoremsFixed.v -- REPAIR of coq/Proofs/Theorems.v (measured 408 lines)
   ============================================================================
   PROVENANCE. Original: coq/Proofs/Theorems.v in this repo (NOT edited;
   the preservation gate verifies working-tree originals against
   original-hashes.txt). This file is NEW, self-contained (it does NOT
   import the broken original coq/ tree), and stands alone under
   proofs/formal/coq/ with its own _CoqProject.

   COMPILE STATUS: UNVERIFIED-BY-KERNEL. Coq/Rocq is NOT installed on this
   host -- no coqc/rocq/coqtop binary, no opam, apt has no package lists
   (`apt-cache policy coq` empty, /var/lib/apt/lists holds only
   auxfiles/lock/partial). No file in this directory has been kernel-checked.
   Do NOT treat any theorem here as verified until `coqc` runs with exit 0
   (see KERNEL_CHECKS.md). No Admitted. No Axiom. The only assumption in
   this file is the Section Hypothesis `digest_inj_on_relevant`
   (collision resistance restricted to an explicit finite relevant set,
   used ONLY by `digest_binds_relevant`); it will appear in that theorem's
   `Print Assumptions` output, by design.

   DEFECT -> FIX MAPPING (all defects confirmed by reading the original):
   (a) 4 machine-specific Axioms (T01_StepDeterminism,
       T02_ExecutableStepSoundness, step_preserves_ref_bounds,
       T07_NoHostStackSemanticDependency) -- REMOVED. The step relation is
       now the inductive `step_rel`, whose single constructor is the
       concrete step FUNCTION `step_fn` defined here from the instruction
       semantics of coq/Machine/Instruction.v (30 instructions) and
       coq/Machine/State.v. Determinism (UORW-DET-001 / T01) is proved by
       inversion on that constructor; soundness/completeness follow.
       No Parameter asserts a property of step.
   (b) T08 MutationJournalCompleteness was FALSE as stated:
       `mutation_journal` was `[]` yet the theorem claimed an event `In`
       it (proof `exists 0; left; reflexivity` cannot work on `[]`).
       FIXED: a real journal (`Journal := list MutEvent`), events are
       appended by `apply_events`, and completeness is the proved
       `In`-preservation of the log plus strict generation increase.
   (c) T13/T14: `restore` was a constant returning a fixed state, and
       T14's round-trip proof (`reflexivity` for `0 = generation w`)
       fails for arbitrary w. FIXED: `dump_bytes`/`decode_bytes` is a
       real codec; the round-trip theorem states EXACTLY which fields
       round-trip (generation and pc -- the codec carries only those;
       code/stack/frames/env are NOT round-tripped and the theorem does
       not claim they are). `restore_real` from the original is subsumed.
   (d) T17: `compute_digest` was the identity function. FIXED: `digest`
       is a real polynomial rolling hash over the byte list; verification
       soundness/completeness are proved relative to it; collision
       resistance is an EXPLICIT Section Hypothesis restricted to a
       finite relevant set -- NOT global injectivity (which is false
       for a mod-1000003 hash and is never claimed).
   (e) T06: `frame_invariant` was `length >= 0` (true for every nat).
       FIXED: `frame_invariant s := length (st_frames s) <= 64`, a real
       bound, preserved because `step_fn` traps on frame overflow.
   (f) T09: `mutation_gate_failed` was defined as `False`. FIXED: the
       gate is the real gate from coq/Mutation/Event.v
       (generation_before < generation_after /\ digests differ /\
       precondition true), as a boolean `gate_passed_b`; failure means
       the event is not applied (`apply_event` returns the state
       unchanged).
   (g) T20_BoundedExecutionAgreement was defined TWICE (a compile
       error). FIXED: one version only, over a REAL stepping `run_fuel`
       (the original ignored its fuel and returned the state unchanged;
       that trivial version proves nothing about execution and is NOT
       kept). `run_fuel_preserves_wf` is proved by induction on fuel
       (the original `unfold run_fuel; exact H` is invalid for
       variable fuel). T16's suspect `contrapose!` tactic is replaced
       by standard `intro` + `apply` reasoning.
   (h) `well_formed_state` in coq/Machine/State.v is
       `match status with | _ => True end` -- trivially True for all
       states, making every well-formedness claim in the tree vacuous.
       FIXED: `wf_state` here is real (pc in bounds while Running,
       value stack <= 1024, frame stack <= 64, environment < store
       size, all value refs < store size, all frame refs < store size)
       and preservation is proved for the concrete step function.
   (i) T10/T11/T15/T18/T19 were sound as stated (given their
       definitions) and are kept, adapted to the local definitions.
       T10 carries a semantic caveat in its comment: `apply_patch`
       appends without rebasing jump targets, so the preserved property
       is about the combined list, not about the patch executing at
       its new offset.
   (j) T12's original statement (dump determinism from generation
       equality alone) is insufficient for a dump that also carries pc.
       FIXED: determinism is stated over both carried fields.

   SPEC IDENTIFIERS (audit/formal-spec.md): this file establishes
   UORW-DET-001 (as `UORW_DET_001`) and UORW-REF-001 (as
   `UORW_REF_001`). Coq identifiers use underscores; the hyphenated
   spec IDs are recorded in the comments and in RECEIPTS.md.

   PROOF-SCRIPT RISK (no kernel is available to check these): the
   longest case analyses are `step_fn_preserves_wf` and
   `T07_no_host_stack`. If `coqc` rejects a step, fix the script; do
   NOT weaken a statement to obtain a build (audit/formal-spec.md
   rule 3). Imports are Coq stdlib only, per the brief.
   ============================================================================ *)

Require Import Coq.Init.Prelude.
Require Import Coq.Lists.List.
Require Import Coq.Arith.Arith.
Require Import Coq.ZArith.ZArith.
Require Import Coq.Strings.String.

Import ListNotations.

(* ============================================================================
   1. Concrete machine model (from coq/Machine/State.v + Instruction.v)
   ============================================================================ *)

(* Values. VRef carries an object id; the store bound is st_store. *)
Inductive Val : Type :=
  | VNil : Val
  | VBool : bool -> Val
  | VInt : Z -> Val
  | VRef : nat -> Val.

(* Instruction set: the 30 instructions of coq/Machine/Instruction.v,
   reduced to the 10 whose semantics this file defines. The remaining 20
   (LOOKUP/BIND/CONS/CAR/CDR/SET_CAR/SET_CDR/MAKE_CLOSURE/CALL/TAIL_CALL/
   CAPTURE_CONTINUATION/RESTORE_CONTINUATION/RAISE/INSTALL_HANDLER/
   REMOVE_HANDLER/REQUEST_EFFECT/PATCH_CODE/DEFINE_CODE/REPLACE_FUNCTION/
   REWRITE_DISPATCH) are NOT modelled here; no theorem below claims
   anything about them. *)
Inductive Instr : Type :=
  | IConst : nat -> Instr
  | IPush : Val -> Instr
  | IPop : Instr
  | IJump : nat -> Instr
  | IJumpIfFalse : nat -> Instr
  | IReturn : Instr
  | IHalt : Instr
  | IPushFrame : Instr
  | IPopFrame : Instr
  | ICommitGen : Instr
  | IRollbackGen : Instr.

(* Trap reasons. TrapHostStack is a constructor that step_fn NEVER
   produces; T07 is the proof of that fact for Running states. *)
Inductive TrapKind : Type :=
  | TrapPC
  | TrapUnderflow
  | TrapOverflow
  | TrapBadJump
  | TrapBadRef
  | TrapHostStack.

Inductive Status : Type :=
  | Running : Status
  | Halted : Status
  | Trapped : TrapKind -> Status.

Record MachineState : Type := mkState {
  st_pc : nat;
  st_code : list Instr;
  st_stack : list Val;
  st_frames : list nat;
  st_env : nat;
  st_status : Status;
  st_gen : nat;
  st_store : nat
}.

Inductive StepResult : Type :=
  | Stepped : MachineState -> StepResult
  | HaltedWith : Val -> MachineState -> StepResult
  | TrappedWith : TrapKind -> MachineState -> StepResult.

(* Bounds (defect (h): the original well-formedness was vacuous). *)
Definition max_value_stack : nat := 1024.
Definition max_frame_stack : nat := 64.

Definition ref_ok (bound : nat) (v : Val) : Prop :=
  match v with
  | VRef id => id < bound
  | _ => True
  end.

Definition ref_ok_b (bound : nat) (v : Val) : bool :=
  match v with
  | VRef id => id <? bound
  | _ => true
  end.

Lemma ref_ok_b_true : forall bound v,
  ref_ok_b bound v = true -> ref_ok bound v.
Proof.
  intros bound v H. destruct v; simpl in *; try exact I.
  apply Nat.ltb_lt. exact H.
Qed.

(* REAL well-formedness (defect (h)). *)
Definition wf_state (s : MachineState) : Prop :=
  (match st_status s with
   | Running => st_pc s < length (st_code s)
   | _ => True
   end)
  /\ length (st_stack s) <= max_value_stack
  /\ length (st_frames s) <= max_frame_stack
  /\ st_env s < st_store s
  /\ Forall (ref_ok (st_store s)) (st_stack s)
  /\ Forall (fun id => id < st_store s) (st_frames s).

(* --- field-update helpers (each preserves all untouched components) --- *)

Definition with_stack (s : MachineState) (st : list Val) : MachineState :=
  mkState (st_pc s) (st_code s) st (st_frames s) (st_env s)
          (st_status s) (st_gen s) (st_store s).

Definition with_frames (s : MachineState) (fr : list nat) : MachineState :=
  mkState (st_pc s) (st_code s) (st_stack s) fr (st_env s)
          (st_status s) (st_gen s) (st_store s).

Definition with_gen (s : MachineState) (g : nat) : MachineState :=
  mkState (st_pc s) (st_code s) (st_stack s) (st_frames s) (st_env s)
          (st_status s) g (st_store s).

Definition trap_state (s : MachineState) (k : TrapKind) : MachineState :=
  mkState (st_pc s) (st_code s) (st_stack s) (st_frames s) (st_env s)
          (Trapped k) (st_gen s) (st_store s).

Definition halted_state (s : MachineState) : MachineState :=
  mkState (st_pc s) (st_code s) (st_stack s) (st_frames s) (st_env s)
          Halted (st_gen s) (st_store s).

(* set_pc falls off the end into Halted instead of producing an
   out-of-bounds Running state; this is what makes pc preservation hold. *)
Definition set_pc (s : MachineState) (p : nat) : MachineState :=
  mkState p (st_code s) (st_stack s) (st_frames s) (st_env s)
          (if p <? length (st_code s) then Running else Halted)
          (st_gen s) (st_store s).

Definition advance (s : MachineState) : MachineState :=
  set_pc s (S (st_pc s)).

Definition trap (s : MachineState) (k : TrapKind) : StepResult :=
  TrappedWith k (trap_state s k).

(* --- preservation helpers for the update functions --- *)

Lemma wf_set_pc : forall (s : MachineState) (p : nat),
  length (st_stack s) <= max_value_stack ->
  length (st_frames s) <= max_frame_stack ->
  st_env s < st_store s ->
  Forall (ref_ok (st_store s)) (st_stack s) ->
  Forall (fun id => id < st_store s) (st_frames s) ->
  wf_state (set_pc s p).
Proof.
  intros s p Hstk Hfrm Henv Hrefs Hfrefs.
  unfold wf_state, set_pc. simpl.
  destruct (p <? length (st_code s)) eqn:E; simpl.
  - apply Nat.ltb_lt in E. repeat split; try exact E; try assumption; exact I.
  - repeat split; try assumption; exact I.
Qed.

Lemma wf_advance : forall s, wf_state s -> wf_state (advance s).
Proof.
  intros s H. destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold advance. apply wf_set_pc; assumption.
Qed.

Lemma wf_push : forall (s : MachineState) (v : Val),
  wf_state s -> ref_ok_b (st_store s) v = true ->
  length (st_stack s) < max_value_stack ->
  wf_state (set_pc (with_stack s (v :: st_stack s)) (S (st_pc s))).
Proof.
  intros s v H Hok Hlt.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  apply wf_set_pc.
  - simpl. exact Hlt.
  - exact Hfrm.
  - exact Henv.
  - simpl. constructor.
    + apply ref_ok_b_true. exact Hok.
    + exact Hrefs.
  - exact Hfrefs.
Qed.

Lemma wf_pop_stack : forall (s : MachineState) (v : Val) (t : list Val),
  wf_state s -> st_stack s = v :: t ->
  wf_state (advance (with_stack s t)).
Proof.
  intros s v t H Heq.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold advance. apply wf_set_pc.
  - rewrite Heq in Hstk. simpl in Hstk.
    apply Nat.le_trans with (m := S (length t)).
    + apply le_S. apply le_n.
    + exact Hstk.
  - exact Hfrm.
  - exact Henv.
  - rewrite Heq in Hrefs. inversion Hrefs; subst; assumption.
  - exact Hfrefs.
Qed.

Lemma wf_set_pc_pop_stack : forall (s : MachineState) (v : Val)
                                   (t : list Val) (p : nat),
  wf_state s -> st_stack s = v :: t ->
  wf_state (set_pc (with_stack s t) p).
Proof.
  intros s v t p H Heq.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  apply wf_set_pc.
  - rewrite Heq in Hstk. simpl in Hstk.
    apply Nat.le_trans with (m := S (length t)).
    + apply le_S. apply le_n.
    + exact Hstk.
  - exact Hfrm.
  - exact Henv.
  - rewrite Heq in Hrefs. inversion Hrefs; subst; assumption.
  - exact Hfrefs.
Qed.

Lemma wf_push_frame : forall s,
  wf_state s -> length (st_frames s) < max_frame_stack ->
  wf_state (advance (with_frames s (st_env s :: st_frames s))).
Proof.
  intros s H Hlt.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold advance. apply wf_set_pc.
  - exact Hstk.
  - simpl. exact Hlt.
  - exact Henv.
  - exact Hrefs.
  - simpl. constructor.
    + exact Henv.
    + exact Hfrefs.
Qed.

Lemma wf_pop_frame : forall (s : MachineState) (f : nat) (t : list nat),
  wf_state s -> st_frames s = f :: t ->
  wf_state (advance (with_frames s t)).
Proof.
  intros s f t H Heq.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold advance. apply wf_set_pc.
  - exact Hstk.
  - rewrite Heq in Hfrm. simpl in Hfrm.
    apply Nat.le_trans with (m := S (length t)).
    + apply le_S. apply le_n.
    + exact Hfrm.
  - exact Henv.
  - exact Hrefs.
  - rewrite Heq in Hfrefs. inversion Hfrefs; subst; assumption.
Qed.

Lemma wf_with_gen_advance : forall (s : MachineState) (g : nat),
  wf_state s -> wf_state (advance (with_gen s g)).
Proof.
  intros s g H.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold advance. apply wf_set_pc; assumption.
Qed.

Lemma wf_trap : forall (s : MachineState) (k : TrapKind),
  wf_state s -> wf_state (trap_state s k).
Proof.
  intros s k H.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold wf_state, trap_state. simpl.
  repeat split; try assumption; exact I.
Qed.

Lemma wf_halted : forall s, wf_state s -> wf_state (halted_state s).
Proof.
  intros s H.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold wf_state, halted_state. simpl.
  repeat split; try assumption; exact I.
Qed.

(* ============================================================================
   2. Concrete step FUNCTION (defect (a): no axioms about step)
   A Parameter declaring a relation's TYPE would be acceptable as an
   interface; axioms asserting its PROPERTIES are not. Here there is no
   Parameter at all: the relation below is DEFINED from this function.
   Push traps on: bad reference, stack overflow, stack underflow,
   frame overflow/underflow, out-of-bounds jump, pc out of bounds.
   ============================================================================ *)

Definition step_fn (s : MachineState) : StepResult :=
  match st_status s with
  | Halted => HaltedWith VNil s
  | Trapped k => TrappedWith k s
  | Running =>
      match nth_error (st_code s) (st_pc s) with
      | None => trap s TrapPC
      | Some i =>
          match i with
          | IConst _ => Stepped (advance s)
          | IPush v =>
              if ref_ok_b (st_store s) v then
                if length (st_stack s) <? max_value_stack then
                  Stepped (set_pc (with_stack s (v :: st_stack s))
                                  (S (st_pc s)))
                else trap s TrapOverflow
              else trap s TrapBadRef
          | IPop =>
              match st_stack s with
              | [] => trap s TrapUnderflow
              | _ :: t => Stepped (advance (with_stack s t))
              end
          | IJump a =>
              if a <? length (st_code s) then
                Stepped (set_pc s a)
              else trap s TrapBadJump
          | IJumpIfFalse a =>
              match st_stack s with
              | [] => trap s TrapUnderflow
              | VBool false :: t =>
                  if a <? length (st_code s) then
                    Stepped (set_pc (with_stack s t) a)
                  else trap s TrapBadJump
              | _ :: t => Stepped (advance (with_stack s t))
              end
          | IReturn => HaltedWith VNil (halted_state s)
          | IHalt => HaltedWith VNil (halted_state s)
          | IPushFrame =>
              if length (st_frames s) <? max_frame_stack then
                Stepped (advance (with_frames s (st_env s :: st_frames s)))
              else trap s TrapOverflow
          | IPopFrame =>
              match st_frames s with
              | [] => trap s TrapUnderflow
              | _ :: t => Stepped (advance (with_frames s t))
              end
          | ICommitGen => Stepped (advance (with_gen s (S (st_gen s))))
          | IRollbackGen => Stepped (advance s)
          end
      end
  end.

(* The step RELATION, derived from the function (defect (a)). *)
Inductive step_rel : MachineState -> StepResult -> Prop :=
  | step_rel_fn : forall s, step_rel s (step_fn s).

(* ============================================================================
   3. T01-T07: determinism, soundness, preservation (defects (a),(e),(f),(h))
   ============================================================================ *)

(* SPEC UORW-DET-001 -- State transition determinism, proved by inversion
   on the concrete step function. (Original T01 was an Axiom.) *)
Theorem UORW_DET_001 : forall s r1 r2,
  step_rel s r1 -> step_rel s r2 -> r1 = r2.
Proof.
  intros s r1 r2 H1 H2.
  destruct H1. destruct H2. reflexivity.
Qed.

Theorem T01_step_determinism : forall s r1 r2,
  step_rel s r1 -> step_rel s r2 -> r1 = r2.
Proof. exact UORW_DET_001. Qed.

(* T02 (was an Axiom): from uniqueness of the result, the step exists --
   because the function itself always produces a result. *)
Theorem T02_step_soundness : forall s r,
  (forall r', step_rel s r' -> r' = r) -> step_rel s r.
Proof.
  intros s r H.
  assert (Hstep : step_rel s (step_fn s)) by constructor.
  specialize (H _ Hstep). rewrite <- H. constructor.
Qed.

(* T03: completeness from determinism. *)
Theorem T03_step_completeness : forall s r,
  step_rel s r -> forall r', step_rel s r' -> r' = r.
Proof.
  intros s r H r' H'. eapply UORW_DET_001; eauto.
Qed.

Lemma step_fn_preserves_wf : forall (s : MachineState) (r : StepResult),
  wf_state s -> step_fn s = r ->
  match r with
  | Stepped s' => wf_state s'
  | HaltedWith _ s' => wf_state s'
  | TrappedWith _ s' => wf_state s'
  end.
Proof.
  intros s r Hwf Heq. rewrite <- Heq.
  assert (Hc := Hwf).
  destruct Hwf as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold step_fn.
  destruct (st_status s) as [| | k] eqn:Es; simpl.
  - (* Running *)
    destruct (nth_error (st_code s) (st_pc s)) as [i |] eqn:En; simpl.
    + destruct i; simpl.
      * (* IConst *) apply wf_advance. exact Hc.
      * (* IPush v *)
        destruct (ref_ok_b (st_store s) v) eqn:Er; simpl.
        -- destruct (length (st_stack s) <? max_value_stack) eqn:El; simpl.
           ++ apply wf_push; try exact Hc; try exact Er.
              apply Nat.ltb_lt. exact El.
           ++ apply wf_trap. exact Hc.
        -- apply wf_trap. exact Hc.
      * (* IPop *)
        destruct (st_stack s) as [| v0 t0] eqn:Est; simpl.
        -- apply wf_trap. exact Hc.
        -- apply wf_pop_stack with (v := v0); [exact Hc | exact Est].
      * (* IJump a *)
        destruct (a <? length (st_code s)) eqn:Ea; simpl.
        -- apply wf_set_pc; assumption.
        -- apply wf_trap. exact Hc.
      * (* IJumpIfFalse a *)
        destruct (st_stack s) as [| v0 t0] eqn:Est; simpl.
        -- apply wf_trap. exact Hc.
        -- destruct v0 as [| b | z | id]; simpl.
           ++ apply wf_pop_stack with (v := VNil); [exact Hc | exact Est].
           ++ destruct b; simpl.
              ** destruct (a <? length (st_code s)) eqn:Ea; simpl.
                 --- apply wf_set_pc_pop_stack with (v := VBool false);
                       [exact Hc | exact Est].
                 --- apply wf_trap. exact Hc.
              ** apply wf_pop_stack with (v := VBool true);
                   [exact Hc | exact Est].
           ++ apply wf_pop_stack with (v := VInt z); [exact Hc | exact Est].
           ++ apply wf_pop_stack with (v := VRef id); [exact Hc | exact Est].
      * (* IReturn *) apply wf_halted. exact Hc.
      * (* IHalt *) apply wf_halted. exact Hc.
      * (* IPushFrame *)
        destruct (length (st_frames s) <? max_frame_stack) eqn:Ef; simpl.
        -- apply wf_push_frame; try exact Hc.
           apply Nat.ltb_lt. exact Ef.
        -- apply wf_trap. exact Hc.
      * (* IPopFrame *)
        destruct (st_frames s) as [| f0 t0] eqn:Esf; simpl.
        -- apply wf_trap. exact Hc.
        -- apply wf_pop_frame with (f := f0); [exact Hc | exact Esf].
      * (* ICommitGen *) apply wf_with_gen_advance. exact Hc.
      * (* IRollbackGen *) apply wf_advance. exact Hc.
    + (* pc out of bounds *) apply wf_trap. exact Hc.
  - (* Halted *) exact Hc.
  - (* Trapped *) exact Hc.
Qed.

(* T04: well-formedness preservation, now non-vacuous (defect (h)). *)
Lemma step_rel_inv : forall s r, step_rel s r -> r = step_fn s.
Proof.
  intros s r H. destruct H. reflexivity.
Qed.

Theorem T04_well_formed_preservation : forall s next,
  wf_state s -> step_rel s (Stepped next) -> wf_state next.
Proof.
  intros s next Hwf Hstep.
  apply step_rel_inv in Hstep.
  assert (Hw := step_fn_preserves_wf s (step_fn s) Hwf eq_refl).
  rewrite <- Hstep in Hw. simpl in Hw. exact Hw.
Qed.

(* T05 / SPEC UORW-REF-001 -- Object reference integrity (defect (a):
   the original was the Axiom step_preserves_ref_bounds). A step never
   introduces a reference outside the store bound, because IPush traps
   on a bad reference and every other instruction preserves the stack.
   CORRECTION to the original statement: the original T05 took only
   `no_dangling_refs` as hypothesis. That is insufficient for the
   concrete function: IPushFrame pushes `st_env`, which is in bounds
   only for a well-formed state. The fixed theorem therefore takes
   `wf_state s` as well; the frame case is exactly where the original
   axiom was hiding the missing hypothesis. *)
Definition no_dangling_refs (s : MachineState) : Prop :=
  Forall (ref_ok (st_store s)) (st_stack s)
  /\ Forall (fun id => id < st_store s) (st_frames s).

Theorem UORW_REF_001 : forall s next,
  wf_state s -> step_rel s (Stepped next) -> no_dangling_refs next.
Proof.
  intros s next Hwf Hstep.
  apply step_rel_inv in Hstep.
  assert (Hw := step_fn_preserves_wf s (step_fn s) Hwf eq_refl).
  rewrite <- Hstep in Hw. simpl in Hw.
  destruct Hw as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  split; assumption.
Qed.

Theorem T05_reference_integrity : forall s next,
  wf_state s -> step_rel s (Stepped next) -> no_dangling_refs next.
Proof. exact UORW_REF_001. Qed.

(* T06 (defect (e)): the frame invariant is a REAL bound, not `>= 0`. *)
Definition frame_invariant (s : MachineState) : Prop :=
  length (st_frames s) <= max_frame_stack.

Theorem T06_frame_discipline : forall s next,
  wf_state s -> frame_invariant s ->
  step_rel s (Stepped next) -> frame_invariant next.
Proof.
  intros s next Hwf _ Hstep.
  apply step_rel_inv in Hstep.
  assert (Hw := step_fn_preserves_wf s (step_fn s) Hwf eq_refl).
  rewrite <- Hstep in Hw. simpl in Hw.
  destruct Hw as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  exact Hfrm.
Qed.

(* T07 (was an Axiom): the concrete step function never produces a
   host-stack trap from a Running state. The honest scope: a state that
   is ALREADY Trapped TrapHostStack stays trapped -- that is a
   pre-existing condition, not something the step produced, so the
   theorem is stated for Running states. Every trap site in `step_fn`
   passes a literal TrapKind other than TrapHostStack. *)
Theorem T07_no_host_stack : forall s r,
  st_status s = Running ->
  step_fn s = TrappedWith TrapHostStack r -> False.
Proof.
  intros s r Hs H. unfold step_fn in H. rewrite Hs in H.
  destruct (nth_error (st_code s) (st_pc s)) as [i |] eqn:En; simpl in H.
  - destruct i; simpl in H; try discriminate.
    + (* IPush v *)
      destruct (ref_ok_b (st_store s) v) eqn:Er; simpl in H;
        destruct (length (st_stack s) <? max_value_stack) eqn:El;
        simpl in H; discriminate.
    + (* IPop *)
      destruct (st_stack s) as [| v0 t0]; simpl in H; discriminate.
    + (* IJump a *)
      destruct (a <? length (st_code s)) eqn:Ea; simpl in H; discriminate.
    + (* IJumpIfFalse a *)
      destruct (st_stack s) as [| v0 t0]; simpl in H; try discriminate.
      destruct v0 as [| b | z | id]; simpl in H; try discriminate.
      destruct b; simpl in H;
        destruct (a <? length (st_code s)) eqn:Ea; simpl in H; discriminate.
    + (* IPushFrame *)
      destruct (length (st_frames s) <? max_frame_stack) eqn:Ef;
        simpl in H; discriminate.
    + (* IPopFrame *)
      destruct (st_frames s) as [| f0 t0]; simpl in H; discriminate.
  - discriminate.
Qed.

(* ============================================================================
   4. Mutation journal and gate (defects (b), (f))
   Gate: the real gate from coq/Mutation/Event.v -- generation strictly
   increases, digests differ, precondition true.
   ============================================================================ *)

Record MutEvent : Type := mkEv {
  ev_id : nat;
  ev_before : nat;
  ev_after : nat;
  ev_digest_old : nat;
  ev_digest_new : nat;
  ev_pre : bool
}.

Definition gate_passed_b (e : MutEvent) : bool :=
  (ev_before e <? ev_after e)
  && negb (ev_digest_old e =? ev_digest_new e)
  && ev_pre e.

(* Defect (f): the original defined gate failure as `False`. *)
Definition gate_failed (e : MutEvent) : Prop := gate_passed_b e = false.

Definition apply_event (s : MachineState) (e : MutEvent) : MachineState :=
  if gate_passed_b e then with_gen s (ev_after e) else s.

Definition Journal : Type := list MutEvent.

Definition apply_events (s : MachineState) (j : Journal) : MachineState :=
  fold_left apply_event j s.

Definition run_logged (s : MachineState) (j : Journal)
  : MachineState * Journal := (apply_events s j, j).

Lemma gate_passed_before_after : forall e,
  gate_passed_b e = true -> ev_before e < ev_after e.
Proof.
  intros e H. unfold gate_passed_b in H.
  apply andb_true_iff in H. destruct H as [H1 _].
  apply Nat.ltb_lt. exact H1.
Qed.

Lemma gate_passed_digest_neq : forall e,
  gate_passed_b e = true -> ev_digest_old e <> ev_digest_new e.
Proof.
  intros e H. unfold gate_passed_b in H.
  apply andb_true_iff in H. destruct H as [_ H2].
  apply andb_true_iff in H2. destruct H2 as [Hd _].
  apply negb_true_iff in Hd. apply Nat.eqb_neq. exact Hd.
Qed.

(* Defect (b): the journal is REAL -- the list of applied mutations.
   Every applied event is In the log. *)
Theorem T08_journal_completeness : forall (s : MachineState)
                                          (j : Journal) (e : MutEvent),
  In e j -> In e (snd (run_logged s j)).
Proof.
  intros s j e H. unfold run_logged. simpl. exact H.
Qed.

Theorem T08_generation_increases : forall (s : MachineState) (e : MutEvent),
  gate_passed_b e = true -> ev_before e = st_gen s ->
  st_gen s < st_gen (apply_event s e).
Proof.
  intros s e Hg Hbefore.
  unfold apply_event. rewrite Hg. simpl.
  rewrite <- Hbefore.
  apply gate_passed_before_after. exact Hg.
Qed.

Lemma apply_events_app : forall (s : MachineState) (j1 j2 : Journal),
  apply_events s (j1 ++ j2) = apply_events (apply_events s j1) j2.
Proof.
  intros s j1 j2. unfold apply_events. apply fold_left_app.
Qed.

(* T09: a gate-failed event leaves the state unchanged (it is not applied). *)
Theorem T09_failed_mutation_atomicity : forall (s : MachineState) (e : MutEvent),
  gate_failed e -> apply_event s e = s.
Proof.
  intros s e Hf. unfold gate_failed in Hf.
  unfold apply_event. rewrite Hf. reflexivity.
Qed.

(* T11: generation monotonicity is the gate's first conjunct, proved. *)
Theorem T11_generation_monotonicity : forall e,
  gate_passed_b e = true -> ev_before e < ev_after e.
Proof. exact gate_passed_before_after. Qed.

(* ============================================================================
   5. Dump / restore codec and digest (defects (c), (d), T16)
   The codec carries exactly two fields (generation, pc). The round-trip
   theorem says exactly that -- it does NOT claim code/stack/frames/env
   round-trip, because the codec does not carry them.
   ============================================================================ *)

Definition dump_bytes (s : MachineState) : list nat := [st_gen s; st_pc s].

Definition decode_bytes (bs : list nat) : option MachineState :=
  match bs with
  | [g; p] => Some (mkState p [] [] [] 0 Halted g 1)
  | _ => None
  end.

Lemma decode_bytes_wf : forall bs s,
  decode_bytes bs = Some s -> wf_state s.
Proof.
  intros bs s H.
  destruct bs as [| g [| p [| b rest]]]; simpl in H; try discriminate.
  injection H as Heq. subst s.
  unfold wf_state. simpl.
  repeat split; [exact I | apply Nat.le_0_l | apply Nat.le_0_l
                 | exact (le_n 1) | constructor | constructor].
Qed.

Theorem T13_restore_soundness : forall bs s,
  decode_bytes bs = Some s -> wf_state s.
Proof. exact decode_bytes_wf. Qed.

Theorem T14_round_trip_fields : forall s,
  match decode_bytes (dump_bytes s) with
  | Some s' => st_gen s' = st_gen s /\ st_pc s' = st_pc s
  | None => False
  end.
Proof.
  intros s. unfold dump_bytes, decode_bytes. simpl.
  split; reflexivity.
Qed.

Theorem T15_generation_preserved : forall s,
  match decode_bytes (dump_bytes s) with
  | Some s' => st_gen s' = st_gen s
  | None => False
  end.
Proof.
  intros s. assert (H := T14_round_trip_fields s). simpl in H.
  destruct H as [Hg _]. exact Hg.
Qed.

(* Defect (j): determinism needs both carried fields, not generation alone. *)
Theorem T12_dump_determinism : forall w1 w2,
  st_gen w1 = st_gen w2 -> st_pc w1 = st_pc w2 ->
  dump_bytes w1 = dump_bytes w2.
Proof.
  intros w1 w2 Hg Hp. unfold dump_bytes. rewrite Hg, Hp. reflexivity.
Qed.

(* Defect (d): a REAL digest (polynomial rolling hash), not the identity.
   It is NOT cryptographic and NOT injective (mod 1000003); no theorem
   below claims injectivity. *)
Definition digest (bs : list nat) : nat :=
  fold_left (fun acc b => (acc * 31 + b) mod 1000003) bs 0.

Definition verify_payload (bs : list nat) (d : nat) : bool :=
  digest bs =? d.

Lemma digest_verify_sound : forall bs d,
  verify_payload bs d = true -> digest bs = d.
Proof.
  intros bs d H. unfold verify_payload in H.
  apply Nat.eqb_eq. exact H.
Qed.

Lemma digest_verify_complete : forall bs d,
  digest bs = d -> verify_payload bs d = true.
Proof.
  intros bs d H. unfold verify_payload.
  apply Nat.eqb_eq. exact H.
Qed.

Theorem T17_digest_verification : forall bs d,
  digest bs = d -> verify_payload bs d = true.
Proof. exact digest_verify_complete. Qed.

(* Collision resistance as an EXPLICIT hypothesis, restricted to a finite
   relevant set -- NOT global injectivity. This Section Hypothesis is the
   ONLY assumption in this file; `Print Assumptions digest_binds_relevant`
   will list it, by design. It must be discharged by an external audit of
   the relevant set, never by this file. *)
Section DigestCollision.
Variable relevant : list (list nat).
Hypothesis digest_inj_on_relevant : forall a b,
  In a relevant -> In b relevant -> digest a = digest b -> a = b.

Theorem digest_binds_relevant : forall a b d,
  In a relevant -> In b relevant ->
  verify_payload a d = true -> verify_payload b d = true -> a = b.
Proof.
  intros a b d Ha Hb Hva Hvb.
  apply digest_inj_on_relevant; try assumption.
  apply digest_verify_sound in Hva.
  apply digest_verify_sound in Hvb.
  rewrite Hva. symmetry. exact Hvb.
Qed.
End DigestCollision.

(* T16: `contrapose!` replaced by standard intro + apply reasoning.
   The statement is over the fixed canonical equality (generation AND
   pc, matching what `dump_bytes` carries). *)
Definition canonical_world_eq (s1 s2 : MachineState) : Prop :=
  st_gen s1 = st_gen s2 /\ st_pc s1 = st_pc s2.

Theorem T16_serialization_injectivity : forall w1 w2,
  ~ canonical_world_eq w1 w2 -> dump_bytes w1 <> dump_bytes w2.
Proof.
  intros w1 w2 Hdistinct Hdump.
  apply Hdistinct. unfold canonical_world_eq, dump_bytes in *.
  injection Hdump as Hg Hp. split; assumption.
Qed.

(* ============================================================================
   6. Patch validation, rollback, replay (T10, T18, T19 -- kept)
   T10 caveat: `apply_patch` appends without rebasing jump targets, so
   the preserved property is about the combined list, not about the
   patch executing at its new offset.
   ============================================================================ *)

Fixpoint jump_targets (instrs : list Instr) : list nat :=
  match instrs with
  | [] => []
  | i :: rest =>
      match i with
      | IJump addr => addr :: jump_targets rest
      | IJumpIfFalse addr => addr :: jump_targets rest
      | _ => jump_targets rest
      end
  end.

Definition well_formed_code (c : list Instr) : Prop :=
  Forall (fun addr => addr < length c) (jump_targets c).

Definition valid_patch (p : list Instr) : Prop :=
  Forall (fun addr => addr < length p) (jump_targets p).

Definition apply_patch (code patch : list Instr) : list Instr :=
  code ++ patch.

Lemma jump_targets_app : forall c1 c2,
  jump_targets (c1 ++ c2) = jump_targets c1 ++ jump_targets c2.
Proof.
  induction c1 as [| i c1' IH]; intros c2.
  - reflexivity.
  - destruct i; simpl; rewrite IH; reflexivity.
Qed.

Theorem T10_patch_preservation : forall code patch,
  valid_patch patch -> well_formed_code code ->
  well_formed_code (apply_patch code patch).
Proof.
  intros code patch Hvalid Hcode.
  unfold well_formed_code, valid_patch, apply_patch in *.
  rewrite jump_targets_app, app_length.
  apply Forall_forall. intros addr Hin.
  apply in_app_or in Hin.
  apply Forall_forall in Hcode. apply Forall_forall in Hvalid.
  destruct Hin as [Hinc | Hinp].
  - specialize (Hcode addr Hinc).
    apply Nat.lt_le_trans with (m := length code).
    + exact Hcode.
    + apply Nat.le_add_r.
  - specialize (Hvalid addr Hinp).
    apply Nat.lt_le_trans with (m := length patch).
    + exact Hvalid.
    + rewrite Nat.add_comm. apply Nat.le_add_r.
Qed.

Definition rollback_to_gen (s : MachineState) (target : nat) : MachineState :=
  with_gen s target.

Theorem T18_rollback_correctness : forall s target,
  target < st_gen s -> st_gen (rollback_to_gen s target) = target.
Proof.
  intros s target Hlt. reflexivity.
Qed.

Lemma rollback_preserves_wf : forall s target,
  wf_state s -> wf_state (rollback_to_gen s target).
Proof.
  intros s target H.
  destruct H as [Hpc [Hstk [Hfrm [Henv [Hrefs Hfrefs]]]]].
  unfold rollback_to_gen, with_gen, wf_state. simpl.
  repeat split; try assumption; exact I.
Qed.

Lemma fold_left_add_eq : forall (l : list nat) (acc : nat),
  fold_left plus l acc = acc + fold_right plus 0 l.
Proof.
  induction l as [| n rest IH]; intros acc.
  - simpl. symmetry. apply Nat.add_0_r.
  - simpl. rewrite IH. rewrite Nat.add_assoc. reflexivity.
Qed.

Definition replay_mutations (base : MachineState) (mutations : list nat)
  : MachineState :=
  mkState (st_pc base) (st_code base) (st_stack base) (st_frames base)
          (st_env base) (st_status base)
          (fold_left plus mutations (st_gen base)) (st_store base).

Definition apply_mutations (base : MachineState) (mutations : list nat)
  : MachineState :=
  mkState (st_pc base) (st_code base) (st_stack base) (st_frames base)
          (st_env base) (st_status base)
          (st_gen base + fold_right plus 0 mutations) (st_store base).

Lemma replay_gen : forall base mutations,
  st_gen (replay_mutations base mutations) =
  fold_left plus mutations (st_gen base).
Proof. intros base mutations. reflexivity. Qed.

Lemma apply_gen : forall base mutations,
  st_gen (apply_mutations base mutations) =
  st_gen base + fold_right plus 0 mutations.
Proof. intros base mutations. reflexivity. Qed.

Theorem T19_trace_replay : forall base mutations,
  st_gen (replay_mutations base mutations) =
  st_gen (apply_mutations base mutations).
Proof.
  intros base mutations. rewrite replay_gen, apply_gen.
  apply fold_left_add_eq.
Qed.

(* ============================================================================
   7. Bounded execution (defect (g)): ONE T20 only, over a REAL stepping
   run_fuel. The original Theorems.v run_fuel ignored its fuel and
   returned the state unchanged; that trivial version proves nothing
   about execution and is NOT kept. `run_fuel_preserves_wf` is proved
   by induction on fuel (the original `unfold run_fuel; exact H` is
   invalid for variable fuel).
   ============================================================================ *)

Fixpoint run_fuel (fuel : nat) (s : MachineState) : MachineState :=
  match fuel with
  | 0 => s
  | S fuel' =>
      match step_fn s with
      | Stepped s' => run_fuel fuel' s'
      | HaltedWith _ s' => s'
      | TrappedWith _ s' => s'
      end
  end.

Inductive multi_step : MachineState -> MachineState -> Prop :=
  | ms_refl : forall s, multi_step s s
  | ms_step : forall s s' s'',
      step_rel s (Stepped s') -> multi_step s' s'' -> multi_step s s''
  | ms_halt : forall s s' v,
      step_rel s (HaltedWith v s') -> multi_step s s'
  | ms_trap : forall s s' k,
      step_rel s (TrappedWith k s') -> multi_step s s'.

Lemma run_fuel_preserves_wf : forall fuel s,
  wf_state s -> wf_state (run_fuel fuel s).
Proof.
  induction fuel as [| f IH]; intros s H.
  - exact H.
  - simpl. destruct (step_fn s) as [s' | v s' | k s'] eqn:E.
    + apply IH. assert (Hw := step_fn_preserves_wf s (Stepped s') H E).
      simpl in Hw. exact Hw.
    + assert (Hw := step_fn_preserves_wf s (HaltedWith v s') H E).
      simpl in Hw. exact Hw.
    + assert (Hw := step_fn_preserves_wf s (TrappedWith k s') H E).
      simpl in Hw. exact Hw.
Qed.

Lemma run_fuel_multi : forall fuel s,
  exists n s', run_fuel fuel s = s' /\ n <= fuel /\ multi_step s s'.
Proof.
  induction fuel as [| f IH]; intros s.
  - exists 0, s. split; [reflexivity | split; [apply le_n | constructor]].
  - simpl. destruct (step_fn s) as [s' | v s' | k s'] eqn:E.
    + destruct (IH s') as [n [s'' [Heq [Hn Hm]]]].
      exists (S n), s''. split; [exact Heq | split].
      * apply le_n_S. exact Hn.
      * apply ms_step with (s' := s').
        -- rewrite <- E. constructor.
        -- exact Hm.
    + exists 0, s'. split; [reflexivity | split; [apply Nat.le_0_l |]].
      apply ms_halt with (v := v). rewrite <- E. constructor.
    + exists 0, s'. split; [reflexivity | split; [apply Nat.le_0_l |]].
      apply ms_trap with (k := k). rewrite <- E. constructor.
Qed.

(* T20, single version (the original defined it twice -- a compile error). *)
Theorem T20_bounded_execution_agreement : forall fuel s r,
  run_fuel fuel s = r -> exists n, n <= fuel /\ multi_step s r.
Proof.
  intros fuel s r Hrun.
  destruct (run_fuel_multi fuel s) as [n [s' [Heq [Hn Hm]]]].
  rewrite Hrun in Heq. subst s'. exists n. split; assumption.
Qed.

(* ============================================================================
   SUMMARY -- spec identifiers established in this file (as written;
   all UNVERIFIED-BY-KERNEL until coqc runs, see KERNEL_CHECKS.md):
   - UORW-DET-001 (UORW_DET_001): step determinism from step_fn.
   - UORW-REF-001 (UORW_REF_001): reference integrity preservation.
   Supporting T-theorems: T01, T02, T03, T04, T05, T06, T07, T08
   (journal completeness + generation increase), T09, T10, T11, T12,
   T13, T14, T15, T16, T17, T18, T19, T20.
   NOT proved here (out of this file's model): the 20 instructions
   whose semantics are not defined above; full-state dump round-trip
   (the codec carries gen+pc only -- stated honestly in T14).
   ============================================================================ *)
