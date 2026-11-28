(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Machine
  imports Main
begin

text \<open>
Lisp machine state and mutation journal.

This theory extends the Lean modules lean-formalization/skclisp/Skclisp/Machine.lean
and lean-formalization/skclisp/Skclisp/Mutation.lean (which mirror
coq/Machine/ and coq/Mutation/). The Lean files state the
definitions and --- as comments --- the theorems T08--T11 and the
preservation theorem, with proofs deferred to a Coq equivalence proof that
was never carried out in the tree. Here the theorems are PROVED in the
Isabelle kernel; nothing is deferred and nothing is a comment.

Differences from the Lean sources, stated explicitly:
  \<^item> The instruction set is the minimal faithful core (push / add /
    return). The Lean file lists more instructions but its step function
    only implements push, add and return --- every other instruction falls
    through to @{text "pc + 1"} --- so the executable content is the same
    three instructions.
  \<^item> The stack is a list with the top at the head (push is cons). The
    Lean stack is an array; the bounds (256) and the pop-two-push-sum
    behaviour of add are preserved.
  \<^item> @{text "ProofCertificate.lean"} is NOT extended here: its
    @{text "serialize"} returns a zero buffer, @{text "deserialize"} returns
    none, and @{text "verify_signature"} returns true --- all placeholders.
    The certificate envelope is modelled instead by the chain record in
    UORW_Chain and the verdicts in UORW_Oracle; signature
    verification stays outside the formal model.
\<close>

section \<open>Machine state\<close>

record mstate =
  mpc :: nat
  mstack :: "nat list"
  mheap :: "nat list"
  mgen :: nat
  mhalted :: bool

definition valid_state :: "mstate \<Rightarrow> bool" where
  "valid_state s \<equiv> length (mstack s) \<le> 256 \<and> length (mheap s) \<le> 4096 \<and> mgen s < 2 ^ 32"

definition initial_state :: mstate where
  "initial_state \<equiv> \<lparr>mpc = 0, mstack = [], mheap = [], mgen = 0, mhalted = False\<rparr>"

lemma valid_initial_state: "valid_state initial_state"
  by (simp add: valid_state_def initial_state_def)

datatype instr = Push nat | Add | Ret

text \<open>Executable step function. Push fails (None) on a full stack, add
fails on a stack of fewer than two elements, return halts. This is the
executable content of @{text "stepInstruction"} in Machine.lean.\<close>

fun step :: "mstate \<Rightarrow> instr \<Rightarrow> mstate option" where
  "step s (Push v) =
     (if length (mstack s) < 256
      then Some (s\<lparr>mstack := v # mstack s, mpc := mpc s + 1\<rparr>)
      else None)"
| "step s Add =
     (if 2 \<le> length (mstack s)
      then Some (s\<lparr>mstack := (mstack s ! 0 + mstack s ! 1) # drop 2 (mstack s),
                     mpc := mpc s + 1\<rparr>)
      else None)"
| "step s Ret = Some (s\<lparr>mhalted := True\<rparr>)"

text \<open>Preservation: a step from a valid state either fails or reaches a
valid state. This is the theorem Machine.lean leaves as a comment
("Proof deferred to Coq equivalence proof").\<close>

lemma step_preserves_valid:
  assumes vs: "valid_state s" and st: "step s i = Some s'"
  shows "valid_state s'"
proof (cases i)
  case (Push v)
  show ?thesis
  proof (cases "length (mstack s) < 256")
    case True
    have e: "s' = s\<lparr>mstack := v # mstack s, mpc := mpc s + 1\<rparr>"
      using st Push True by (simp add: step.simps)
    show ?thesis using vs True e by (simp add: valid_state_def)
  next
    case False
    have "step s (Push v) = None" using Push False by (simp add: step.simps)
    then show ?thesis using st Push by simp
  qed
next
  case Add
  show ?thesis
  proof (cases "2 \<le> length (mstack s)")
    case True
    have e: "s' = s\<lparr>mstack := (mstack s ! 0 + mstack s ! 1) # drop 2 (mstack s),
                 mpc := mpc s + 1\<rparr>"
      using st Add True by (simp add: step.simps)
    have llen: "length (mstack s') = length (mstack s) - 1"
    proof -
      have "length (mstack s') = Suc (length (mstack s) - 2)"
        using e by (simp add: length_drop)
      also have "Suc (length (mstack s) - 2) = length (mstack s) - 1"
        using True by arith
      finally show ?thesis .
    qed
    have h1: "length (mstack s) \<le> 256" using vs by (simp add: valid_state_def)
    have hs: "length (mstack s') \<le> 256" using h1 llen by arith
    show ?thesis using vs hs e by (simp add: valid_state_def)
  next
    case False
    have "step s Add = None" using Add False by (simp add: step.simps)
    then show ?thesis using st Add by simp
  qed
next
  case Ret
  have e: "s' = s\<lparr>mhalted := True\<rparr>" using st Ret by (simp add: step.simps)
  show ?thesis using vs e by (simp add: valid_state_def)
qed

text \<open>Execution relation, mirroring @{text "ExecRelation"} in Machine.lean:
a step that succeeds, or a stuck state when the state is invalid.\<close>

inductive exec :: "instr \<Rightarrow> mstate \<Rightarrow> mstate \<Rightarrow> bool" where
  exec_ok: "step s i = Some s' \<Longrightarrow> exec i s s'"
| exec_invalid: "\<not> valid_state s \<Longrightarrow> exec i s s"

lemma exec_preserves_valid:
  assumes "exec i s s'" "valid_state s"
  shows "valid_state s'"
  using assms
proof (induction rule: exec.induct)
  case (exec_ok s i s')
  then show ?case using step_preserves_valid by simp
next
  case (exec_invalid s i)
  then show ?case by simp
qed

text \<open>UORW-DET-001: state transition determinism. The step function is a
function, so the execution relation derived from it is functional on
valid states: the same instruction from the same valid state can only
reach one next state. This is derived from the concrete step function,
not assumed. (The exec_invalid fallback for invalid states is excluded
by the validity hypothesis; an invalid state has no unique successor.)\<close>

lemma exec_deterministic:
  assumes h1: "exec i s s'" and h2: "exec i s s''" and vs: "valid_state s"
  shows "s' = s''"
proof -
  have st1: "step s i = Some s'"
  proof -
    obtain "step s i = Some s' \<or> (\<not> valid_state s \<and> s' = s)"
      using h1 by (cases rule: exec.cases) auto
    then show ?thesis using vs by auto
  qed
  have st2: "step s i = Some s''"
  proof -
    obtain "step s i = Some s'' \<or> (\<not> valid_state s \<and> s'' = s)"
      using h2 by (cases rule: exec.cases) auto
    then show ?thesis using vs by auto
  qed
  show ?thesis using st1 st2 by simp
qed

section \<open>Mutation journal\<close>

text \<open>Mutation events and the append-only journal, mirroring
@{text "MutationEvent"}, @{text "isValidEvent"}, @{text "MutationJournal"}
and @{text "appendEvent"} in Mutation.lean. The journal is sealed by a flag;
a sealed journal refuses appends.\<close>

record mevent =
  egen_before :: nat
  egen_after :: nat
  eactor :: nat
  etarget :: nat

definition valid_event :: "mevent \<Rightarrow> bool" where
  "valid_event e \<equiv> egen_after e = egen_before e + 1 \<and> eactor e < 1024 \<and> etarget e < 1024"

record journal =
  jevents :: "mevent list"
  jsealed :: bool

definition last_gen :: "mevent list \<Rightarrow> nat" where
  "last_gen j \<equiv> if j = [] then 0 else egen_after (last j)"

definition append_event :: "journal \<Rightarrow> mevent \<Rightarrow> journal option" where
  "append_event j e \<equiv> if jsealed j then None
    else if valid_event e \<and> egen_before e = last_gen (jevents j)
    then Some (j\<lparr>jevents := jevents j @ [e]\<rparr>)
    else None"

lemma append_event_Some:
  "append_event j e = Some j' \<longleftrightarrow>
     \<not> jsealed j \<and> valid_event e \<and> egen_before e = last_gen (jevents j) \<and>
     j' = j\<lparr>jevents := jevents j @ [e]\<rparr>"
  by (auto simp add: append_event_def split: if_splits)

text \<open>T08 --- journal completeness: a valid event chaining from the
journal's last generation can always be appended to an unsealed journal.
Mutation.lean states this as a comment; here it is proved.\<close>

lemma journal_completeness:
  assumes "valid_event e" "egen_before e = last_gen (jevents j)" "\<not> jsealed j"
  shows "\<exists>j'. append_event j e = Some j'"
  using assms by (auto simp add: append_event_def)

text \<open>T11 --- generation monotonicity: two successive appends strictly
increase the generation. Mutation.lean states this as a comment; here it
is proved.\<close>

lemma generation_monotonicity:
  assumes a1: "append_event j e1 = Some j'" and a2: "append_event j' e2 = Some j''"
  shows "egen_after e1 < egen_after e2"
proof -
  have h1: "\<not> jsealed j" "valid_event e1" "egen_before e1 = last_gen (jevents j)"
      "j' = j\<lparr>jevents := jevents j @ [e1]\<rparr>"
    using a1 by (auto simp add: append_event_Some)
  have h2: "valid_event e2" "egen_before e2 = last_gen (jevents j')"
    using a2 by (auto simp add: append_event_Some)
  have lg: "last_gen (jevents j') = egen_after e1"
  proof -
    have "jevents j' = jevents j @ [e1]" using h1 by simp
    then show ?thesis by (simp add: last_gen_def last_append)
  qed
  have "egen_after e2 = egen_before e2 + 1" using h2 by (simp add: valid_event_def)
  then show ?thesis using h2 lg by simp
qed

section \<open>Replay\<close>

text \<open>Replay consumes the journal in order. Each event must be valid,
chain from the current generation, and have its actor in bounds of the
current stack; the generation advances to the event's after-generation and
nothing else changes. This is @{text "replayEvent"} / @{text "replayJournal"}
in Mutation.lean.\<close>

fun replay :: "mstate \<Rightarrow> mevent list \<Rightarrow> mstate option" where
  "replay s [] = Some s"
| "replay s (e # es) =
     (if valid_event e \<and> egen_before e = mgen s \<and> eactor e < length (mstack s)
      then replay (s\<lparr>mgen := egen_after e\<rparr>) es
      else None)"

text \<open>T09 --- replay determinism. In HOL replay is a total function, so
determinism is definitional; the Lean statement is the same claim, and
here it is proved rather than deferred.\<close>

lemma replay_determinism:
  assumes "replay s es = r1" "replay s es = r2"
  shows "r1 = r2"
  using assms by simp

text \<open>Replay changes nothing but the generation.\<close>

lemma replay_preserves_rest:
  assumes "replay s es = Some s'"
  shows "mstack s' = mstack s \<and> mheap s' = mheap s \<and> mpc s' = mpc s \<and> mhalted s' = mhalted s"
  using assms
proof (induction es arbitrary: s s')
  case Nil
  then show ?case by simp
next
  case (Cons e es)
  show ?case
  proof (cases "valid_event e \<and> egen_before e = mgen s \<and> eactor e < length (mstack s)")
    case True
    then have "replay (s\<lparr>mgen := egen_after e\<rparr>) es = Some s'"
      using Cons.prems by (simp add: replay.simps)
    then have "mstack s' = mstack (s\<lparr>mgen := egen_after e\<rparr>) \<and>
                mheap s' = mheap (s\<lparr>mgen := egen_after e\<rparr>) \<and>
                mpc s' = mpc (s\<lparr>mgen := egen_after e\<rparr>) \<and>
                mhalted s' = mhalted (s\<lparr>mgen := egen_after e\<rparr>)"
      using Cons.IH by simp
    then show ?thesis by simp
  next
    case False
    then have "replay s (e # es) = None" by (simp add: replay.simps False)
    then show ?thesis using Cons.prems by simp
  qed
qed

text \<open>Chained events: each event starts where the previous one ended.\<close>

fun chained_from :: "nat \<Rightarrow> mevent list \<Rightarrow> bool" where
  "chained_from g [] = True"
| "chained_from g (e # es) = (egen_before e = g \<and> chained_from (egen_after e) es)"

text \<open>A valid, chained journal with in-bounds actors replays successfully
from any state. This is the replay half of T09 made constructive.\<close>

lemma replay_chained_success:
  assumes ch: "chained_from (mgen s) es"
      and val: "\<forall>e \<in> set es. valid_event e"
      and bnd: "\<forall>e \<in> set es. eactor e < length (mstack s)"
  shows "\<exists>s'. replay s es = Some s'"
  using ch val bnd
proof (induction es arbitrary: s)
  case Nil
  then show ?case by simp
next
  case (Cons e es)
  have h1: "valid_event e" using Cons.prems by simp
  have h2: "egen_before e = mgen s" using Cons.prems by simp
  have h3: "eactor e < length (mstack s)" using Cons.prems by simp
  have h4: "chained_from (egen_after e) es" using Cons.prems by simp
  have h5: "\<forall>e \<in> set es. valid_event e" using Cons.prems by simp
  have h6: "\<forall>e \<in> set es. eactor e < length (mstack s)" using Cons.prems by simp
  have ih: "\<exists>s'. replay (s\<lparr>mgen := egen_after e\<rparr>) es = Some s'"
  proof -
    have "chained_from (mgen (s\<lparr>mgen := egen_after e\<rparr>)) es" using h4 by simp
    moreover have "\<forall>e \<in> set es. eactor e < length (mstack (s\<lparr>mgen := egen_after e\<rparr>))"
      using h6 by simp
    ultimately show ?thesis using Cons.IH h5 by simp
  qed
  then obtain s' where s': "replay (s\<lparr>mgen := egen_after e\<rparr>) es = Some s'" by blast
  have hrep: "replay s (e # es) = replay (s\<lparr>mgen := egen_after e\<rparr>) es"
    using h1 h2 h3 by (simp add: replay.simps)
  then show ?case using s' hrep by auto
qed

section \<open>Rollback\<close>

text \<open>Rollback truncates the journal at the first event whose
after-generation exceeds the target, mirroring
@{text "rollbackToGeneration"} in Mutation.lean.\<close>

definition rollback :: "journal \<Rightarrow> nat \<Rightarrow> journal option" where
  "rollback j gen \<equiv> if gen \<le> last_gen (jevents j)
    then Some (j\<lparr>jevents := takeWhile (\<lambda>e. egen_after e \<le> gen) (jevents j)\<rparr>)
    else None"

lemma last_takeWhile:
  assumes "takeWhile P xs \<noteq> []"
  shows "P (last (takeWhile P xs))"
  using assms
proof (induction xs)
  case Nil
  then show ?case by simp
next
  case (Cons x xs)
  show ?case
  proof (cases "P x")
    case True
    show ?thesis
    proof (cases "takeWhile P xs = []")
      case True
      then have "takeWhile P (x # xs) = [x]" by (simp add: takeWhile.simps True)
      then show ?thesis using True by simp
    next
      case False
      then have "last (takeWhile P (x # xs)) = last (takeWhile P xs)"
        using True by simp
      then show ?thesis using Cons.IH False by simp
    qed
  next
    case False
    then have "takeWhile P (x # xs) = []" by simp
    then show ?thesis using Cons.prems by simp
  qed
qed

text \<open>T10 --- rollback soundness: rolling back to any generation at or
before the journal's last generation succeeds, and the resulting
journal's last generation is at or before the target. Mutation.lean
states this as a comment; here it is proved.\<close>

lemma rollback_soundness:
  assumes "gen \<le> last_gen (jevents j)"
  shows "\<exists>j'. rollback j gen = Some j' \<and> last_gen (jevents j') \<le> gen"
proof -
  have rb: "rollback j gen =
      Some (j\<lparr>jevents := takeWhile (\<lambda>e. egen_after e \<le> gen) (jevents j)\<rparr>)"
    using assms by (simp add: rollback_def)
  have lg: "last_gen (takeWhile (\<lambda>e. egen_after e \<le> gen) (jevents j)) \<le> gen"
  proof (cases "takeWhile (\<lambda>e. egen_after e \<le> gen) (jevents j) = []")
    case True
    then show ?thesis by (simp add: last_gen_def)
  next
    case False
    have "egen_after (last (takeWhile (\<lambda>e. egen_after e \<le> gen) (jevents j))) \<le> gen"
      using last_takeWhile False by simp
    then show ?thesis by (simp add: last_gen_def False)
  qed
  show ?thesis
  proof (rule exI)
    show "rollback j gen = Some (j\<lparr>jevents := takeWhile (\<lambda>e. egen_after e \<le> gen) (jevents j)\<rparr>) \<and>
          last_gen (jevents (j\<lparr>jevents := takeWhile (\<lambda>e. egen_after e \<le> gen) (jevents j)\<rparr>)) \<le> gen"
      using rb lg by simp
  qed
qed

end
