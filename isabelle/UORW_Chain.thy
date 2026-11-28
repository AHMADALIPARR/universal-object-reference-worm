(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Chain
  imports Main
begin

text \<open>
UORW v1 hash chain --- append-only ledger continuity.

This theory formalizes the chain that the Janet control plane implements in
uorw/uorw.janet, uorw/ledger.janet and
uorw/replay.janet:

  \<^item> A record carries @{term "useq"} (sequence number), @{term "ukind"} (opcode
    0--10: genesis, artifact, theorem, lemma, embedding, search, oracle,
    graph, wasm, checkpoint, rejection), @{term "uprev"} (previous entry
    hash), @{term "upayload"} (payload digest = SHA-256 over the canonical
    payload bytes, see uorw/canonical.janet), and @{term "uentry"}
    (entry hash).
  \<^item> The entry hash is the 113-byte envelope
    H_i = SHA256(D || C || I_i || K_i || H_i_-_1 || P_i),
    with D = "UORWv001", C = chain id, I_i = big-endian sequence,
    K_i = opcode, H_i_-_1 = previous digest, P_i = payload digest.
    Genesis has previous digest 32 zero bytes, modelled here as @{term 0}.
  \<^item> @{term "valid_chain"} is a direct transcription of
    @{text "verify-chain"} in uorw/ledger.janet: sequences are
    0..N-1 in order with no duplicates, every prev-hash links to the
    previous entry-hash, every record's hashes recompute, and the genesis
    record has prev-hash 0.

The envelope is abstracted as a function env. The chain theorems
hold for ANY envelope function. The tamper theorem additionally assumes
@{term inj_payload}: the envelope is injective in its payload argument.
That injectivity is the formal shadow of SHA-256 collision resistance and
is an EXTERNAL cryptographic assumption, not something this theory proves.
A concrete hash collision would falsify @{term inj_payload} and with it
only the tamper theorem, never the structural theorems.
\<close>

type_synonym hash = nat

text \<open>A chain record. The payload content itself is abstracted to its
digest @{term upayload}: the payload hash IS the content identity
(two records with the same payload hash are the same computation), exactly
as @{text "record-present?"} uses it in uorw/ledger.janet.
A datatype (not a record) is used so record equality is by constructor
injectivity, with no extensible @{text "more"} field to discharge.\<close>

datatype urecord = URecord nat nat hash hash hash

fun useq :: "urecord \<Rightarrow> nat" where "useq (URecord s _ _ _ _) = s"
fun ukind :: "urecord \<Rightarrow> nat" where "ukind (URecord _ k _ _ _) = k"
fun uprev :: "urecord \<Rightarrow> hash" where "uprev (URecord _ _ p _ _) = p"
fun upayload :: "urecord \<Rightarrow> hash" where "upayload (URecord _ _ _ p _) = p"
fun uentry :: "urecord \<Rightarrow> hash" where "uentry (URecord _ _ _ _ e) = e"

type_synonym env = "nat \<Rightarrow> nat \<Rightarrow> hash \<Rightarrow> hash \<Rightarrow> hash"

text \<open>The entry hash recomputes from the envelope: @{term "uentry r"} must
equal the envelope applied to the record's own sequence, kind, previous
hash and payload hash. This is @{text "verify-record"} in
uorw/uorw.janet.\<close>

definition valid_record :: "env \<Rightarrow> urecord \<Rightarrow> bool" where
  "valid_record env r \<equiv> uentry r = env (useq r) (ukind r) (uprev r) (upayload r)"

text \<open>Chain validity, transcribed from @{text "verify-chain"} in
uorw/ledger.janet: sequences 0..N-1, every record recomputes,
every prev-hash links to the previous entry-hash, genesis prev is 0.\<close>

definition valid_chain :: "env \<Rightarrow> urecord list \<Rightarrow> bool" where
  "valid_chain env cs \<equiv>
     (\<forall>i < length cs. useq (cs ! i) = i) \<and>
     (\<forall>i < length cs. valid_record env (cs ! i)) \<and>
     (\<forall>i. i + 1 < length cs \<longrightarrow> uprev (cs ! (i + 1)) = uentry (cs ! i)) \<and>
     (cs \<noteq> [] \<longrightarrow> uprev (hd cs) = 0)"

text \<open>Extractors for the conjuncts of @{term valid_chain}, proved once so
later proofs do not have to re-derive them under a rewritten goal.\<close>

lemma valid_chain_seq:
  assumes "valid_chain env cs" "i < length cs"
  shows "useq (cs ! i) = i"
  using assms by (simp add: valid_chain_def)

lemma valid_chain_rec:
  assumes "valid_chain env cs" "i < length cs"
  shows "valid_record env (cs ! i)"
  using assms by (simp add: valid_chain_def)

lemma valid_chain_link:
  assumes "valid_chain env cs" "i + 1 < length cs"
  shows "uprev (cs ! (i + 1)) = uentry (cs ! i)"
  using assms by (simp add: valid_chain_def)

lemma valid_chain_gen:
  assumes "valid_chain env cs" "cs \<noteq> []"
  shows "uprev (hd cs) = 0"
  using assms by (simp add: valid_chain_def)

text \<open>The envelope is injective in its payload argument (for fixed
sequence, kind and previous hash). This is the SHA-256 collision-resistance
assumption, stated explicitly as a hypothesis wherever it is used.\<close>

definition inj_payload :: "env \<Rightarrow> bool" where
  "inj_payload env \<equiv> \<forall>s k p p1 p2. env s k p p1 = env s k p p2 \<longrightarrow> p1 = p2"

text \<open>Shared specification identifiers (audit/formal-spec.md):
@{text "UORW-APPEND-001"} (append-prefix preservation),
@{text "UORW-APPEND-002"} (append admits only continuity-checked records),
@{text "UORW-PREV-001"} (predecessor digest continuity).
The lemmas below carry those identifiers in their statements' comments.\<close>

lemma urecord_eq:
  assumes "useq r = useq r'" "ukind r = ukind r'" "uprev r = uprev r'"
          "upayload r = upayload r'" "uentry r = uentry r'"
  shows "r = r'"
  using assms by (cases r; cases r'; simp)

lemma valid_chain_nil: "valid_chain env []"
  by (simp add: valid_chain_def)

text \<open>Appending a record the way @{text "append-record"} does in
uorw/ledger.janet --- sequence = tip + 1, prev = tip entry-hash,
hashes recompute, and the chain was verified green before appending ---
preserves validity. This is the append-only step.\<close>

lemma valid_chain_append:
  assumes vc: "valid_chain env cs"
      and vr: "valid_record env r"
      and sq: "useq r = length cs"
      and lnk: "cs \<noteq> [] \<Longrightarrow> uprev r = uentry (last cs)"
      and gen: "cs = [] \<Longrightarrow> uprev r = 0"
  shows "valid_chain env (cs @ [r])"
proof -
  have len: "length (cs @ [r]) = length cs + 1" by simp
  have seq: "\<forall>i < length (cs @ [r]). useq ((cs @ [r]) ! i) = i"
  proof (intro allI impI)
    fix i assume hi: "i < length (cs @ [r])"
    show "useq ((cs @ [r]) ! i) = i"
    proof (cases "i < length cs")
      case True
      then have "(cs @ [r]) ! i = cs ! i" by (simp add: nth_append)
      then show ?thesis using vc True by (simp add: valid_chain_def)
    next
      case False
      then have ieq: "i = length cs" using hi len by simp
      then have "(cs @ [r]) ! i = r" by (simp add: nth_append_length)
      then show ?thesis using sq ieq by simp
    qed
  qed
  have rec: "\<forall>i < length (cs @ [r]). valid_record env ((cs @ [r]) ! i)"
  proof (intro allI impI)
    fix i assume hi: "i < length (cs @ [r])"
    show "valid_record env ((cs @ [r]) ! i)"
    proof (cases "i < length cs")
      case True
      then have "(cs @ [r]) ! i = cs ! i" by (simp add: nth_append)
      then show ?thesis using vc True by (simp add: valid_chain_def)
    next
      case False
      then have ieq: "i = length cs" using hi len by simp
      then have "(cs @ [r]) ! i = r" by (simp add: nth_append_length)
      then show ?thesis using vr by simp
    qed
  qed
  have lnk2: "\<forall>i. i + 1 < length (cs @ [r]) \<longrightarrow>
      uprev ((cs @ [r]) ! (i + 1)) = uentry ((cs @ [r]) ! i)"
  proof (intro allI impI)
    fix i assume hi: "i + 1 < length (cs @ [r])"
    show "uprev ((cs @ [r]) ! (i + 1)) = uentry ((cs @ [r]) ! i)"
    proof (cases "i + 1 < length cs")
      case True
      then have hlt: "Suc i < length cs" by simp
      have ilt: "i < length cs" using hlt by simp
      have e1: "(cs @ [r]) ! Suc i = cs ! Suc i" by (simp add: nth_append hlt)
      have e2: "(cs @ [r]) ! i = cs ! i"
        by (simp add: nth_append ilt)
      show ?thesis using vc hlt by (simp add: valid_chain_def e1 e2)
    next
      case False
      then have ieq: "Suc i = length cs" using hi len by simp
      then have csne: "cs \<noteq> []" by (cases cs; simp)
      have e1: "(cs @ [r]) ! (i + 1) = r" by (simp add: nth_append_length ieq)
      have e2: "(cs @ [r]) ! i = last cs"
      proof -
        have ilt: "i < length cs" using ieq by simp
        have ieq': "i = length cs - Suc 0" using ieq by arith
        have "(cs @ [r]) ! i = cs ! i" by (simp add: nth_append ilt)
        also have "cs ! i = last cs"
          by (simp add: last_conv_nth csne ieq')
        finally show ?thesis .
      qed
      show ?thesis using lnk csne e1 e2 by simp
    qed
  qed
  have gen2: "cs @ [r] \<noteq> [] \<longrightarrow> uprev (hd (cs @ [r])) = 0"
  proof (intro impI)
    assume ne: "cs @ [r] \<noteq> []"
    show "uprev (hd (cs @ [r])) = 0"
    proof (cases "cs = []")
      case True
      then have "hd (cs @ [r]) = r" by simp
      then show ?thesis using gen True by simp
    next
      case False
      then have "hd (cs @ [r]) = hd cs" by simp
      then show ?thesis using vc False by (simp add: valid_chain_def)
    qed
  qed
  show "valid_chain env (cs @ [r])"
    using seq rec lnk2 gen2 by (simp add: valid_chain_def)
qed

text \<open>UORW-APPEND-002 (converse): a valid appended chain forces the
continuity conditions on the appended record. Together with
@{term valid_chain_append} this says the append operation admits a record
exactly when its sequence is tip + 1 and its prev-hash is the tip hash;
a rewrite, truncation or overwrite that breaks continuity is not a valid
chain.\<close>

lemma valid_chain_append_inv:
  assumes "valid_chain env (cs @ [r])"
  shows "useq r = length cs \<and>
         (cs \<noteq> [] \<longrightarrow> uprev r = uentry (last cs)) \<and>
         (cs = [] \<longrightarrow> uprev r = 0)"
proof -
  have len: "length (cs @ [r]) = length cs + 1" by simp
  have nth_r: "(cs @ [r]) ! length cs = r" by (simp add: nth_append_length)
  have sq: "useq r = length cs"
  proof -
    have hlt: "length cs < length (cs @ [r])" by simp
    have h1: "useq ((cs @ [r]) ! length cs) = length cs"
      using valid_chain_seq[OF assms hlt] by simp
    then show ?thesis by (simp add: nth_r)
  qed
  have lnk: "cs \<noteq> [] \<longrightarrow> uprev r = uentry (last cs)"
  proof (intro impI)
    assume csne: "cs \<noteq> []"
    have pos: "0 < length cs" using csne by simp
    have i_lt: "(length cs - 1) + 1 < length (cs @ [r])"
    proof -
      have hsucc: "(length cs - 1) + 1 = length cs" using pos by simp
      then show ?thesis by (simp add: len)
    qed
    have h: "uprev ((cs @ [r]) ! Suc (length cs - 1)) =
             uentry ((cs @ [r]) ! (length cs - 1))"
      using valid_chain_link[OF assms i_lt] by simp
    have e1: "(cs @ [r]) ! Suc (length cs - 1) = r"
    proof -
      have hsucc: "Suc (length cs - Suc 0) = length cs" using pos by simp
      show ?thesis by (simp add: nth_append_length hsucc)
    qed
    have e2: "(cs @ [r]) ! (length cs - 1) = last cs"
    proof -
      have hlt: "length cs - 1 < length cs" using pos by arith
      have "(cs @ [r]) ! (length cs - 1) = cs ! (length cs - 1)"
        by (simp only: nth_append hlt if_True)
      also have "cs ! (length cs - 1) = last cs" by (simp add: last_conv_nth csne)
      finally show ?thesis .
    qed
    show "uprev r = uentry (last cs)" using h e1 e2 by simp
  qed
  have gen: "cs = [] \<longrightarrow> uprev r = 0"
  proof (intro impI)
    assume cs0: "cs = []"
    have hr: "hd (cs @ [r]) = r" by (simp add: cs0)
    have hg: "uprev (hd (cs @ [r])) = 0" using valid_chain_gen[OF assms] by simp
    then show "uprev r = 0" using hr by simp
  qed
  show ?thesis using sq lnk gen by simp
qed

text \<open>UORW-PREV-001: predecessor digest continuity, stated directly.
Every non-genesis record's prev-hash is the previous record's entry hash,
the genesis record's prev-hash is 0, and every record's entry hash
recomputes from its own fields. Any break (missing record, reordered
record, altered digest) is detectable by recomputation.\<close>

lemma prev_continuity:
  assumes "valid_chain env cs"
  shows "(\<forall>i. i + 1 < length cs \<longrightarrow> uprev (cs ! (i + 1)) = uentry (cs ! i)) \<and>
         (cs \<noteq> [] \<longrightarrow> uprev (hd cs) = 0) \<and>
         (\<forall>i < length cs. valid_record env (cs ! i))"
  using assms by (simp add: valid_chain_def)

text \<open>Any prefix of a valid chain is valid. The ledger never rewrites
history; a prefix is the chain as it stood at an earlier tip.\<close>

lemma valid_chain_prefix:
  assumes "valid_chain env cs"
  shows "valid_chain env (take n cs)"
proof -
  have len: "length (take n cs) = min n (length cs)" by simp
  have seq: "\<forall>i < length (take n cs). useq ((take n cs) ! i) = i"
  proof (intro allI impI)
    fix i assume hi: "i < length (take n cs)"
    then have hi_cs: "i < length cs" using len by simp
    then have hi_n: "i < n" using hi len by simp
    then have "(take n cs) ! i = cs ! i" by (simp add: nth_take hi_cs hi_n)
    then show "useq ((take n cs) ! i) = i" using assms hi_cs
      by (simp add: valid_chain_def)
  qed
  have rec: "\<forall>i < length (take n cs). valid_record env ((take n cs) ! i)"
  proof (intro allI impI)
    fix i assume hi: "i < length (take n cs)"
    then have hi_cs: "i < length cs" using len by simp
    then have hi_n: "i < n" using hi len by simp
    then have "(take n cs) ! i = cs ! i" by (simp add: nth_take hi_cs hi_n)
    then show "valid_record env ((take n cs) ! i)" using assms hi_cs
      by (simp add: valid_chain_def)
  qed
  have lnk: "\<forall>i. i + 1 < length (take n cs) \<longrightarrow>
      uprev ((take n cs) ! (i + 1)) = uentry ((take n cs) ! i)"
  proof (intro allI impI)
    fix i assume hi: "i + 1 < length (take n cs)"
    then have h1: "i + 1 < length cs" using len by simp
    then have h1n: "i + 1 < n" using hi len by simp
    then have hi_cs: "i < length cs" using h1 by simp
    then have hi_n: "i < n" using h1n by simp
    then have h1n': "Suc i < n" using h1n by simp
    then have e1: "(take n cs) ! Suc i = cs ! Suc i" by (simp add: nth_take h1n')
    have e2: "(take n cs) ! i = cs ! i" by (rule nth_take[OF hi_n])
    show "uprev ((take n cs) ! (i + 1)) = uentry ((take n cs) ! i)"
      using assms h1 by (simp add: valid_chain_def e1 e2)
  qed
  have gen: "take n cs \<noteq> [] \<longrightarrow> uprev (hd (take n cs)) = 0"
  proof (intro impI)
    assume ne: "take n cs \<noteq> []"
    then have hne: "n > 0 \<and> cs \<noteq> []" by (cases n; simp add: ne)
    then have hcs: "cs \<noteq> []" using hne by simp
    then have hn: "n > 0" using hne by simp
    have htake: "hd (take n cs) = hd cs" by (simp add: hd_take hn)
    show "uprev (hd (take n cs)) = 0" using assms hcs htake by (simp add: valid_chain_def)
  qed
  show "valid_chain env (take n cs)"
    using seq rec lnk gen by (simp add: valid_chain_def)
qed

text \<open>A valid chain is determined by its payloads and kinds: two valid
chains of the same length, agreeing on sequence, kind and payload hash at
every position, are the same chain. The entry hashes are forced by the
envelope, and the prev-hashes are forced by the linkage. No injectivity
assumption is needed for this direction --- it is pure function
congruence.\<close>

lemma chain_determined:
  assumes vc: "valid_chain env cs"
      and vc': "valid_chain env cs'"
      and len: "length cs = length cs'"
      and same: "\<forall>i < length cs. useq (cs' ! i) = useq (cs ! i) \<and>
        ukind (cs' ! i) = ukind (cs ! i) \<and> upayload (cs' ! i) = upayload (cs ! i)"
  shows "cs = cs'"
proof -
  have key: "\<forall>i < length cs. cs ! i = cs' ! i"
  proof -
    { fix i
      have "i < length cs \<Longrightarrow> cs ! i = cs' ! i"
      proof (induction i)
        case 0
        show "0 < length cs \<Longrightarrow> cs ! 0 = cs' ! 0"
        proof -
          assume h0: "0 < length cs"
          then have csne: "cs \<noteq> []" by simp
          have cs'ne: "cs' \<noteq> []" using len h0 by simp
          have s0: "useq (cs ! 0) = 0" using vc h0 by (simp add: valid_chain_def)
          have s0': "useq (cs' ! 0) = 0" using vc' h0 len by (simp add: valid_chain_def)
          have p0: "uprev (cs ! 0) = 0"
            using vc csne by (simp add: valid_chain_def hd_conv_nth)
          have p0': "uprev (cs' ! 0) = 0"
            using vc' cs'ne by (simp add: valid_chain_def hd_conv_nth)
          have h0': "0 < length cs'" using h0 len by simp
          have e0: "uentry (cs ! 0) = env 0 (ukind (cs ! 0)) 0 (upayload (cs ! 0))"
            using valid_chain_rec[OF vc h0] by (simp only: valid_record_def s0 p0)
          have e0': "uentry (cs' ! 0) = env 0 (ukind (cs' ! 0)) 0 (upayload (cs' ! 0))"
            using valid_chain_rec[OF vc' h0'] by (simp only: valid_record_def s0' p0')
          have ku0: "ukind (cs ! 0) = ukind (cs' ! 0)" using same h0 by simp
          have pu0: "uprev (cs ! 0) = uprev (cs' ! 0)" using p0 p0' by simp
          have yu0: "upayload (cs ! 0) = upayload (cs' ! 0)" using same h0 by simp
          have ue0: "uentry (cs ! 0) = uentry (cs' ! 0)"
            by (simp only: e0 e0' ku0 yu0)
          show "cs ! 0 = cs' ! 0"
          proof (rule urecord_eq)
            show "useq (cs ! 0) = useq (cs' ! 0)" using s0 s0' by simp
            show "ukind (cs ! 0) = ukind (cs' ! 0)" using ku0 by simp
            show "uprev (cs ! 0) = uprev (cs' ! 0)" using pu0 by simp
            show "upayload (cs ! 0) = upayload (cs' ! 0)" using yu0 by simp
            show "uentry (cs ! 0) = uentry (cs' ! 0)" using ue0 by simp
          qed
        qed
      next
        case (Suc i)
        show "Suc i < length cs \<Longrightarrow> cs ! Suc i = cs' ! Suc i"
        proof -
          assume hi: "Suc i < length cs"
          then have hi': "i < length cs" by simp
          have ih: "cs ! i = cs' ! i" using Suc.IH hi' by simp
          have s1: "useq (cs ! Suc i) = Suc i" using vc hi by (simp add: valid_chain_def)
          have s1': "useq (cs' ! Suc i) = Suc i" using vc' hi len by (simp add: valid_chain_def)
          have p1: "uprev (cs ! Suc i) = uentry (cs ! i)" using vc hi by (simp add: valid_chain_def)
          have p1': "uprev (cs' ! Suc i) = uentry (cs' ! i)" using vc' hi len by (simp add: valid_chain_def)
          have hi': "Suc i < length cs'" using hi len by simp
          have ku: "ukind (cs ! Suc i) = ukind (cs' ! Suc i)" using same hi by simp
          have pu: "uprev (cs ! Suc i) = uprev (cs' ! Suc i)" using p1 p1' ih by simp
          have yu: "upayload (cs ! Suc i) = upayload (cs' ! Suc i)" using same hi by simp
          have e1: "uentry (cs ! Suc i) =
              env (Suc i) (ukind (cs ! Suc i)) (uprev (cs ! Suc i)) (upayload (cs ! Suc i))"
            using valid_chain_rec[OF vc hi] by (simp only: valid_record_def s1)
          have e1': "uentry (cs' ! Suc i) =
              env (Suc i) (ukind (cs' ! Suc i)) (uprev (cs' ! Suc i)) (upayload (cs' ! Suc i))"
            using valid_chain_rec[OF vc' hi'] by (simp only: valid_record_def s1')
          have ue: "uentry (cs ! Suc i) = uentry (cs' ! Suc i)"
            by (simp only: e1 e1' ku pu yu)
          show "cs ! Suc i = cs' ! Suc i"
          proof (rule urecord_eq)
            show "useq (cs ! Suc i) = useq (cs' ! Suc i)" using s1 s1' by simp
            show "ukind (cs ! Suc i) = ukind (cs' ! Suc i)" using ku by simp
            show "uprev (cs ! Suc i) = uprev (cs' ! Suc i)" using pu by simp
            show "upayload (cs ! Suc i) = upayload (cs' ! Suc i)" using yu by simp
            show "uentry (cs ! Suc i) = uentry (cs' ! Suc i)" using ue by simp
          qed
        qed
      qed
    }
    then show ?thesis by simp
  qed
  show "cs = cs'" using key len by (simp add: list_eq_iff_nth_eq)
qed

text \<open>Tamper evidence: change a payload hash at one position while keeping
every other field --- including the entry hash at that position --- and the
chain stops being valid, provided the envelope is injective in its payload
argument. This is the formal content of "corrupting a block-hash fails" and
"appending a byte to a tracked object fails" in the UORW tamper tests: the
old entry hash no longer recomputes from the new payload.\<close>

lemma tamper_detected:
  assumes vc: "valid_chain env cs"
      and vc': "valid_chain env cs'"
      and len: "length cs = length cs'"
      and i_lt: "i < length cs"
      and inj: "inj_payload env"
      and rest: "\<forall>j < length cs. j \<noteq> i \<longrightarrow> cs' ! j = cs ! j"
      and seq_i: "useq (cs' ! i) = useq (cs ! i)"
      and kind_i: "ukind (cs' ! i) = ukind (cs ! i)"
      and prev_i: "uprev (cs' ! i) = uprev (cs ! i)"
      and entry_i: "uentry (cs' ! i) = uentry (cs ! i)"
      and pay_ne: "upayload (cs' ! i) \<noteq> upayload (cs ! i)"
  shows "False"
proof -
  have r1: "valid_record env (cs ! i)" using vc i_lt by (simp add: valid_chain_def)
  have r2: "valid_record env (cs' ! i)" using vc' i_lt len by (simp add: valid_chain_def)
  have e1: "uentry (cs ! i) = env (useq (cs ! i)) (ukind (cs ! i)) (uprev (cs ! i)) (upayload (cs ! i))"
    using r1 by (simp add: valid_record_def)
  have e2: "uentry (cs' ! i) = env (useq (cs' ! i)) (ukind (cs' ! i)) (uprev (cs' ! i)) (upayload (cs' ! i))"
    using r2 by (simp add: valid_record_def)
  have "env (useq (cs ! i)) (ukind (cs ! i)) (uprev (cs ! i)) (upayload (cs ! i)) =
        env (useq (cs ! i)) (ukind (cs ! i)) (uprev (cs ! i)) (upayload (cs' ! i))"
    using e1 e2 seq_i kind_i prev_i entry_i by simp
  then have "upayload (cs ! i) = upayload (cs' ! i)"
    using inj by (simp add: inj_payload_def)
  then show False using pay_ne by simp
qed

end
