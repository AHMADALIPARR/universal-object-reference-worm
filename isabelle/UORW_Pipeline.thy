(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Pipeline
  imports UORW_Chain
begin

text \<open>
Pipeline stage dataflow and computational replay.

This theory formalizes the reconstruction in
uorw/replay.janet (computational replay, G03) and the ledger
operations in uorw/ledger.janet:

  \<^item> The computational state has seven components --- Lisp, WASM,
    tensors, graph, oracle, search, CRT --- each produced by a pipeline
    stage and recomputed by the reconstruction (\<^text>\<open>make-state\<close>).
    Its digest is SHA-256 over the canonical bytes of the state.
  \<^item> Reconstruction follows exactly: empty workspace, resolve genesis
    objects, restore Lisp machine, restore graph + tensor state, reproduce
    recorded transitions, recompute oracle results, compare final state
    digest, ADMIT or REJECT. Each step consumes the previous step's output.
  \<^item> ADMIT only when the independently computed final state digest
    equals the committed state digest (the latest checkpoint record's
    @{text ":state-digest"}). A valid hash chain is necessary but
    insufficient --- the digest comparison is a separate, additional
    requirement.
  \<^item> G05, append-only persistence: a second production run extends the
    chain without modifying previous records.

The state components are abstracted to their digests (natural numbers).
The state digest function is a parameter; the theorems that need it to
distinguish states assume it is injective, stated explicitly as
@{term inj_sdigest}. That injectivity is the formal shadow of the
canonical-serialization determinism plus SHA-256 collision resistance,
and is an external assumption.
\<close>

section \<open>Computational state\<close>

record cstate =
  clisp :: nat
  cwasm :: nat
  ctensors :: nat
  cgraph :: nat
  coracle :: nat
  csearch :: nat
  ccrt :: nat

definition inj_sdigest :: "(cstate \<Rightarrow> hash) \<Rightarrow> bool" where
  "inj_sdigest d \<equiv> \<forall>s s'. d s = d s' \<longrightarrow> s = s'"

text \<open>Two different states have different digests (given an injective
digest function). In particular, changing any single component --- Lisp,
WASM, tensors, graph, oracle, search or CRT --- changes the digest, so a
reconstruction that differs anywhere cannot ADMIT against the committed
digest.\<close>

lemma state_digest_differs:
  assumes "inj_sdigest d" "s \<noteq> s'"
  shows "d s \<noteq> d s'"
proof
  assume h: "d s = d s'"
  have "s = s'" using assms h by (simp add: inj_sdigest_def)
  then show False using assms by simp
qed

lemma state_digest_lisp_differs:
  assumes "inj_sdigest d" "clisp s \<noteq> clisp s'"
  shows "d s \<noteq> d s'"
proof -
  have hne: "s \<noteq> s'"
  proof
    assume heq: "s = s'"
    then have "clisp s = clisp s'" by simp
    then show False using assms(2) by simp
  qed
  then show ?thesis using assms(1) by (simp add: state_digest_differs)
qed

lemma state_digest_crt_differs:
  assumes "inj_sdigest d" "ccrt s \<noteq> ccrt s'"
  shows "d s \<noteq> d s'"
proof -
  have hne: "s \<noteq> s'"
  proof
    assume heq: "s = s'"
    then have "ccrt s = ccrt s'" by simp
    then show False using assms(2) by simp
  qed
  then show ?thesis using assms(1) by (simp add: state_digest_differs)
qed

section \<open>Reconstruction steps and verdict\<close>

text \<open>A reconstruction step is a (name, succeeded) pair. The six step
names are exactly the steps of @{text "computational-replay"} in
uorw/replay.janet.\<close>

type_synonym rstep = "string \<times> bool"

definition recon_steps :: "string list" where
  "recon_steps = [''resolve-genesis-objects'', ''restore-lisp-machine'',
    ''restore-graph-tensor-state'', ''reproduce-recorded-transitions'',
    ''recompute-oracle-results'', ''compare-state-digest'']"

definition all_steps_ok :: "rstep list \<Rightarrow> bool" where
  "all_steps_ok steps \<equiv> \<forall>(name, ok) \<in> set steps. ok"

definition failing_step :: "rstep list \<Rightarrow> string option" where
  "failing_step steps \<equiv>
     (case filter (\<lambda>(_, ok). \<not> ok) steps of
        [] \<Rightarrow> None
      | (name, _) # _ \<Rightarrow> Some name)"

datatype replay_verdict = Admit | Reject string

definition replay_verdict_of :: "rstep list \<Rightarrow> hash \<Rightarrow> hash \<Rightarrow> replay_verdict" where
  "replay_verdict_of steps computed committed \<equiv>
     (case failing_step steps of
        Some name \<Rightarrow> Reject name
      | None \<Rightarrow> if computed = committed then Admit else Reject ''state digest differs'')"

lemma failing_step_None:
  "failing_step steps = None \<longleftrightarrow> all_steps_ok steps"
proof (induction steps)
  case Nil
  then show ?case by (simp add: failing_step_def all_steps_ok_def)
next
  case (Cons s steps)
  obtain nm ok where seq: "s = (nm, ok)" by (cases s) auto
  show ?case
  proof (cases ok)
    case True
    then have "failing_step (s # steps) = failing_step steps"
      by (simp add: failing_step_def seq)
    then show ?thesis using Cons.IH by (simp add: all_steps_ok_def seq True)
  next
    case False
    then have "failing_step (s # steps) = Some nm"
      by (simp add: failing_step_def seq)
    then show ?thesis using False by (simp add: all_steps_ok_def seq)
  qed
qed

text \<open>ADMIT exactly when every reconstruction step succeeded AND the
independently computed state digest equals the committed digest. Hash
integrity alone (all steps ok) is not enough; the digest comparison is
required. This is G04.\<close>

lemma admit_iff:
  "replay_verdict_of steps computed committed = Admit
   \<longleftrightarrow>
   all_steps_ok steps \<and> computed = committed"
proof
  assume admitted:
    "replay_verdict_of steps computed committed = Admit"

  have no_failure: "failing_step steps = None"
  proof (cases "failing_step steps")
    case None
    show ?thesis by (rule None)
  next
    case (Some name)

    have rejected:
      "replay_verdict_of steps computed committed
       = Reject name"
      unfolding replay_verdict_of_def
      using Some by simp

    have impossible: "Reject name = Admit"
      using rejected admitted by simp

    from impossible show ?thesis by simp
  qed

  have steps_ok: "all_steps_ok steps"
    by (rule iffD1[OF failing_step_None no_failure])

  have digest_eq: "computed = committed"
    using admitted no_failure
    unfolding replay_verdict_of_def
    by (cases "computed = committed") simp_all

  show "all_steps_ok steps \<and> computed = committed"
    by (rule conjI[OF steps_ok digest_eq])

next
  assume h:
    "all_steps_ok steps \<and> computed = committed"

  have steps_ok: "all_steps_ok steps"
    by (rule conjunct1[OF h])

  have digest_eq: "computed = committed"
    by (rule conjunct2[OF h])

  have no_failure: "failing_step steps = None"
    by (rule iffD2[OF failing_step_None steps_ok])

  show "replay_verdict_of steps computed committed = Admit"
    unfolding replay_verdict_of_def
    using no_failure digest_eq by simp
qed

text \<open>A named failure is always one of the steps that ran, and it is a
step that failed.\<close>

lemma failing_step_in_list:
  "failing_step steps = Some name \<Longrightarrow> \<exists>ok. (name, ok) \<in> set steps \<and> \<not> ok"
proof -
  assume h: "failing_step steps = Some name"
  show "\<exists>ok. (name, ok) \<in> set steps \<and> \<not> ok"
  proof (cases "filter (\<lambda>(_, ok). \<not> ok) steps")
    case Nil
    have "failing_step steps = None" by (simp add: failing_step_def Nil)
    then show ?thesis using h by simp
  next
    case (Cons x xs)
    obtain nm ok where hx: "x = (nm, ok)" by (cases x) auto
    have hnm: "nm = name"
    proof -
      have hfs: "failing_step steps = Some nm" by (simp add: failing_step_def Cons hx)
      show "nm = name" using h hfs by simp
    qed
    have hconj: "(nm, ok) \<in> set steps \<and> \<not> ok"
    proof -
      have hmemf: "(nm, ok) \<in> set (filter (\<lambda>(_, ok). \<not> ok) steps)" by (simp add: Cons hx)
      show "(nm, ok) \<in> set steps \<and> \<not> ok" using hmemf by (auto simp: set_filter)
    qed
    have hmem: "(nm, ok) \<in> set steps" using hconj by (rule conjunct1)
    have hok: "\<not> ok" using hconj by (rule conjunct2)
    show "\<exists>ok. (name, ok) \<in> set steps \<and> \<not> ok" using hnm hmem hok by auto
  qed
qed

section \<open>Append-only persistence (G05)\<close>

text \<open>UORW-APPEND-001: a second production run extends the chain: the new
chain contains the old chain as an unmodified prefix, and that prefix is
still valid. Nothing in the earlier history is rewritten, truncated or
deleted. This is the formal content of G05, and it is what the destructive
@{text "chain.bin"} deletion in kernels/runtime/pipeline.janet
violated: deleting the previous chain before rebuilding breaks exactly
this prefix property.\<close>

lemma run_extends_valid_prefix:
  assumes "valid_chain env (cs @ extra)"
  shows "valid_chain env (take (length cs) (cs @ extra)) \<and>
         take (length cs) (cs @ extra) = cs"
proof -
  have htake: "take (length cs) (cs @ extra) = cs" by simp
  have hvalid: "valid_chain env (take (length cs) (cs @ extra))"
    by (rule valid_chain_prefix[OF assms])
  show ?thesis by (rule conjI[OF hvalid htake])
qed

section \<open>Stage-to-stage artifact lineage\<close>

text \<open>UORW-LINEAGE-001: a pipeline stage record carries the digest of its
inputs and the digest of its outputs. A stage may consume the previous
stage's output only when its input digest equals the previous stage's
output digest. A lineage mismatch makes the corresponding reconstruction
step fail, so the verdict is REJECT, never ADMIT.\<close>

record stage_rec =
  sname :: string
  sinputs :: hash
  soutputs :: hash
  sdigest :: hash

definition stage_link_ok :: "stage_rec \<Rightarrow> stage_rec \<Rightarrow> bool" where
  "stage_link_ok a b \<equiv> sinputs b = soutputs a"

definition lineage_ok :: "stage_rec list \<Rightarrow> bool" where
  "lineage_ok stages \<equiv> \<forall>i. i + 1 < length stages \<longrightarrow>
     stage_link_ok (stages ! i) (stages ! (i + 1))"

definition stage_steps :: "stage_rec list \<Rightarrow> rstep list" where
  "stage_steps stages \<equiv>
     map (\<lambda>(a, b). (sname b, stage_link_ok a b)) (zip stages (tl stages))"

lemma lineage_failure_blocks_admit:
  assumes "\<not> lineage_ok stages"
  shows "replay_verdict_of (stage_steps stages) computed committed \<noteq> Admit"
proof -
  obtain i where hi: "i + 1 < length stages"
      and bad: "\<not> stage_link_ok (stages ! i) (stages ! (i + 1))"
    using assms by (auto simp add: lineage_ok_def)
  have zlen: "length (zip stages (tl stages)) = length stages - 1"
    by (simp add: length_zip min_absorb2)
  have hi2: "i < length (zip stages (tl stages))" using hi zlen by simp
  have tl_lt: "i < length (tl stages)"
  proof -
    have hlen: "length (tl stages) = length stages - 1" by (simp only: length_tl)
    show ?thesis using hi hlen by arith
  qed
  have hi_stages: "i < length stages" using hi by simp
  have zp: "zip stages (tl stages) ! i = (stages ! i, stages ! (i + 1))"
  proof -
    have "zip stages (tl stages) ! i = (stages ! i, tl stages ! i)"
      by (rule nth_zip[OF hi_stages tl_lt])
    also have "tl stages ! i = stages ! (i + 1)"
      by (simp add: nth_tl[OF tl_lt])
    finally show ?thesis by simp
  qed
  have pair_mem: "(stages ! i, stages ! (i + 1)) \<in> set (zip stages (tl stages))"
  proof -
    have hmem: "zip stages (tl stages) ! i \<in> set (zip stages (tl stages))"
      by (rule nth_mem[OF hi2])
    show "(stages ! i, stages ! (i + 1)) \<in> set (zip stages (tl stages))"
      using hmem zp by simp
  qed
  have step_eq: "(\<lambda>(a, b). (sname b, stage_link_ok a b)) (stages ! i, stages ! (i + 1)) =
                (sname (stages ! (i + 1)), False)"
    using bad by (simp add: stage_link_ok_def)
  have mem: "(sname (stages ! (i + 1)), False) \<in> set (stage_steps stages)"
  proof -
    have himg: "(sname (stages ! (i + 1)), False) \<in> (\<lambda>(a, b). (sname b, stage_link_ok a b)) ` set (zip stages (tl stages))"
    proof -
      have h1: "(\<lambda>(a, b). (sname b, stage_link_ok a b)) (stages ! i, stages ! (i + 1)) \<in> (\<lambda>(a, b). (sname b, stage_link_ok a b)) ` set (zip stages (tl stages))"
        by (rule imageI[OF pair_mem])
      show "(sname (stages ! (i + 1)), False) \<in> (\<lambda>(a, b). (sname b, stage_link_ok a b)) ` set (zip stages (tl stages))"
        using h1 step_eq by simp
    qed
    show "(sname (stages ! (i + 1)), False) \<in> set (stage_steps stages)"
      using himg by (simp add: stage_steps_def)
  qed
  have not_ok: "\<not> all_steps_ok (stage_steps stages)"
    using mem by (auto simp add: all_steps_ok_def)
  then show ?thesis by (simp add: admit_iff)
qed

section \<open>Hash-chain replay versus computational replay\<close>

text \<open>Hash-chain replay recomputes the stored record hashes in order;
it establishes record integrity only.\<close>

definition hash_replay_ok :: "env \<Rightarrow> urecord list \<Rightarrow> bool" where
  "hash_replay_ok env cs \<equiv> valid_chain env cs"

text \<open>UORW-REPLAY-002: hash-chain replay is not computational replay.
The two checks are distinct functions with distinct labels. Here is a
concrete separation: the empty chain hash-replays fine, but a
computational replay whose independently computed digest differs from
the committed digest still REJECTs. A hash-only replay never implies
ADMIT.\<close>

lemma hash_replay_not_computational:
  "\<exists>steps computed committed env cs.
     hash_replay_ok env cs \<and>
     replay_verdict_of steps computed committed \<noteq> Admit"
proof -
  have h: "hash_replay_ok (\<lambda>s k p q. 0) [] \<and> replay_verdict_of [] 0 1 \<noteq> Admit"
    by (simp add: hash_replay_ok_def valid_chain_nil replay_verdict_of_def failing_step_def)
  then show ?thesis by blast
qed

section \<open>Genesis reconstruction (UORW-GENESIS-001)\<close>

text \<open>Genesis reconstruction: replaying the committed transition
records from the genesis state reproduces the committed final state.
The reconstruction is the fold of the transition function from
genesis (uorw/replay.janet @{text "computational-replay"}, G03): an
empty workspace, genesis objects resolved, Lisp machine restored,
graph and tensor state restored, recorded transitions reproduced,
oracle results recomputed, final state digest compared. The genesis
state is the empty workspace: every component is the genesis value.
A recorded transition is a nat (its digest); @{text "transfn"} is the
transition function, a parameter of the model, exactly as the state
digest function is a parameter. No final state is copied in: the fold
starts at @{term genesis_state}, never at the committed state.\<close>

definition genesis_state :: cstate where
  "genesis_state \<equiv> \<lparr>clisp = 0, cwasm = 0, ctensors = 0, cgraph = 0, coracle = 0, csearch = 0, ccrt = 0\<rparr>"

definition replay_from_genesis :: "(cstate \<Rightarrow> nat \<Rightarrow> cstate) \<Rightarrow> nat list \<Rightarrow> cstate" where
  "replay_from_genesis transfn transitions \<equiv> foldl transfn genesis_state transitions"

text \<open>No final state is copied in: replaying no transitions is the
genesis state itself.\<close>

lemma replay_from_genesis_starts_at_genesis:
  "replay_from_genesis transfn [] = genesis_state"
  by (simp add: replay_from_genesis_def)

text \<open>Reconstruction is the fold: appending one more transition
applies it to the state the earlier transitions produced.\<close>

lemma replay_from_genesis_append:
  "replay_from_genesis transfn (transitions @ [t]) = transfn (replay_from_genesis transfn transitions) t"
  by (simp add: replay_from_genesis_def foldl_append)

text \<open>Replaying the transitions in order reproduces the committed
final state exactly when the digests match: the recomputed digest
equals the committed digest.\<close>

lemma genesis_reconstruction_digest:
  assumes "replay_from_genesis transfn transitions = committed"
  shows "d (replay_from_genesis transfn transitions) = d committed"
  by (simp add: assms)

text \<open>If the replayed state differs from the committed state, the
digests differ (given an injective digest function), so the verdict
is REJECT. This is the invariant: if any input, operand, or
referenced object differs, the digest differs.\<close>

lemma genesis_reconstruction_reject:
  assumes "inj_sdigest d"
    and "replay_from_genesis transfn transitions \<noteq> committed"
  shows "d (replay_from_genesis transfn transitions) \<noteq> d committed"
  by (rule state_digest_differs[OF assms])

text \<open>All steps ok and the replayed state equal to the committed
state: ADMIT.\<close>

lemma genesis_reconstruction_admit:
  assumes "all_steps_ok steps"
    and "replay_from_genesis transfn transitions = committed"
  shows "replay_verdict_of steps (d (replay_from_genesis transfn transitions)) (d committed) = Admit"
  by (simp add: admit_iff assms)

text \<open>UORW-GENESIS-001: the verdict is ADMIT exactly when the
replayed state equals the committed state (given an injective digest
function and all reconstruction steps ok). The reconstruction is the
fold of the transition function from genesis; the digest comparison
is the separate, additional requirement that makes ADMIT mean the
replay reproduced the committed state, not merely that the hash chain
is valid.\<close>

lemma genesis_reconstruction_verdict:
  assumes "inj_sdigest d" "all_steps_ok steps"
  shows "replay_verdict_of steps (d (replay_from_genesis transfn transitions)) (d committed) = Admit \<longleftrightarrow>
           replay_from_genesis transfn transitions = committed"
proof -
  have h1: "replay_verdict_of steps (d (replay_from_genesis transfn transitions)) (d committed) = Admit \<longleftrightarrow>
              d (replay_from_genesis transfn transitions) = d committed"
    by (simp add: admit_iff assms(2))
  have h2: "d (replay_from_genesis transfn transitions) = d committed \<longleftrightarrow>
              replay_from_genesis transfn transitions = committed"
  proof
    assume hd: "d (replay_from_genesis transfn transitions) = d committed"
    show "replay_from_genesis transfn transitions = committed"
      using assms(1) hd by (simp add: inj_sdigest_def)
  next
    assume hs: "replay_from_genesis transfn transitions = committed"
    show "d (replay_from_genesis transfn transitions) = d committed" by (simp add: hs)
  qed
  show ?thesis by (simp add: h1 h2)
qed

end
