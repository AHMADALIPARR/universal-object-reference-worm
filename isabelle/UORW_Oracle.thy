(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Oracle
  imports Main
begin

text \<open>
Oracle verdicts --- replacing the symbolic index with kernel-checked
statements.

This theory formalizes the oracle in kernels/symbolic/oracle.janet.
That module defines seven verdict states and is explicit that
@{text ":kernel-verified"} is defined but unreachable: "Nothing here is
@{text ":kernel-verified"}. There is no code path in this module that
returns @{text ":kernel-verified"}, by design." The oracle acted only as a
source-level symbolic index: a theorem was @{text ":source-indexed"} when
its declaration appeared in the GRH corpus index, @{text ":symbolic-match"}
on a name/type match, @{text ":numerically-verified"} when its numerical
content was recomputed.

This theory replaces that index with a kernel-checked interface:

  \<^item> verdict is the seven verdict states, as a datatype, so
    distinctness is kernel-checked.
  \<^item> @{term symbolic_oracle} is the old oracle, as a function of a
    proposition's symbolic status. It is PROVED never to return
    @{term KernelVerified} --- the formal statement of "nothing here is
    @{text ":kernel-verified"}".
  \<^item> @{term kernel_oracle} is the new oracle. It takes @{text kc}, the
    kernel-checked predicate: @{text "kc p"} holds exactly when the
    proposition @{text p} has been checked by the Isabelle kernel. The
    interface theorem kernel_oracle_verified proves
    @{text "kernel_oracle kc status p = KernelVerified \<longleftrightarrow> kc p"}:
    the new oracle says @{term KernelVerified} exactly for kernel-checked
    propositions, never otherwise.

What @{text kc} is: it is the instantiation supplied by the session build.
A proposition is kernel-checked when its theorem is proved in a @{text ".thy"}
theory of this session and @{text "isabelle build"} exits 0. The build is
what makes @{text kc} non-vacuous; this theory proves the interface the
build must satisfy. The GRH corpus (10,957 declarations, indexed from
proofs/grh-compact/) stays a source index: its theorems are
@{term SourceIndexed} here, and this session does NOT claim
@{term KernelVerified} for any GRH theorem.
\<close>

datatype verdict =
  SourceIndexed | SymbolicMatch | NumericallyVerified | KernelVerified |
  Rejected | Unresolved | BackendUnavailable

datatype prop_status =
  Indexed | Matched | NumericOk | Refuted | Unknown | NeedsBackend

text \<open>The old symbolic oracle, as a function of a proposition's symbolic
status. It has no path to @{term KernelVerified}.\<close>

definition symbolic_oracle :: "prop_status \<Rightarrow> verdict" where
  "symbolic_oracle st \<equiv>
     (case st of
        Indexed \<Rightarrow> SourceIndexed
      | Matched \<Rightarrow> SymbolicMatch
      | NumericOk \<Rightarrow> NumericallyVerified
      | Refuted \<Rightarrow> Rejected
      | Unknown \<Rightarrow> Unresolved
      | NeedsBackend \<Rightarrow> BackendUnavailable)"

text \<open>The formal statement of "nothing here is @{text ":kernel-verified"}":
the symbolic oracle never returns @{term KernelVerified}, for any status.
Shared specification identifier: @{text "UORW-ORACLE-002"} --- the
verdict is unreachable without a proof-kernel receipt, and the symbolic
oracle has no path to it.\<close>

lemma symbolic_oracle_never_kernel:
  "symbolic_oracle st \<noteq> KernelVerified"
  by (cases st; simp add: symbolic_oracle_def)

text \<open>The seven verdicts are pairwise distinct (datatype distinctness,
kernel-checked).\<close>

lemma kernel_verified_distinct:
  "KernelVerified \<noteq> SourceIndexed \<and> KernelVerified \<noteq> SymbolicMatch \<and>
   KernelVerified \<noteq> NumericallyVerified \<and> KernelVerified \<noteq> Rejected \<and>
   KernelVerified \<noteq> Unresolved \<and> KernelVerified \<noteq> BackendUnavailable"
  by simp

text \<open>The new oracle. @{text kc} is the kernel-checked predicate and
@{text status} is the proposition's symbolic status. A proposition is
reported @{term KernelVerified} exactly when the kernel checked it;
otherwise the verdict falls back to the symbolic oracle.\<close>

definition kernel_oracle :: "(nat \<Rightarrow> bool) \<Rightarrow> (nat \<Rightarrow> prop_status) \<Rightarrow> nat \<Rightarrow> verdict" where
  "kernel_oracle kc status p \<equiv>
     if kc p then KernelVerified else symbolic_oracle (status p)"

text \<open>Interface theorem: the new oracle reports @{term KernelVerified}
exactly for kernel-checked propositions. This is what replaces the
symbolic index: a @{term KernelVerified} verdict is now backed by the
kernel, not by a name match. Shared specification identifier:
@{text "UORW-ORACLE-002"} --- the receipt-binding check's formal content:
@{term KernelVerified} is assigned exactly when the kernel-checked
predicate holds, which is what a receipt (per proofs/formal/RECEIPT.md)
must establish.\<close>

lemma kernel_oracle_verified:
  "kernel_oracle kc status p = KernelVerified \<longleftrightarrow> kc p"
  by (simp add: kernel_oracle_def symbolic_oracle_never_kernel)

lemma kernel_oracle_sound:
  "kernel_oracle kc status p = KernelVerified \<Longrightarrow> kc p"
  using kernel_oracle_verified by simp

lemma kernel_oracle_complete:
  "kc p \<Longrightarrow> kernel_oracle kc status p = KernelVerified"
  using kernel_oracle_verified by simp

text \<open>The symbolic fallback is preserved: a proposition the kernel has
not checked gets exactly the verdict the old oracle gave it.\<close>

lemma kernel_oracle_fallback:
  "\<not> kc p \<Longrightarrow> kernel_oracle kc status p = symbolic_oracle (status p)"
  by (simp add: kernel_oracle_def)

section \<open>Proof-kernel receipt check: UORW-ORACLE-002\<close>

text \<open>The six binding fields of a receipt (proofs/formal/RECEIPT.md):
proposition, proof artifact (ref, oid, bytes), toolchain (name,
version, commit), source digest, kernel result (status, exit code,
axioms), receipt hash. The version and the verification timestamp are
metadata, not binding fields: they do not enter the check. Digests are
abstracted to strings; SHA-256 collision resistance is the external
assumption (the same shadow as @{text "inj_payload"} and
@{term inj_sdigest} in the chain and pipeline theories). The six
binding-check steps of RECEIPT.md are the six conjuncts of
@{term receipt_check}: (1) the source digest equals the artifact oid
and the recomputed source digest; (2) the toolchain is pinned;
(3) the kernel result is verified with exit code 0; (4) every axiom is
a standard axiom; (5) the proposition equals the THEOREM record's
type; (6) the receipt hash equals the recomputed receipt hash. Only
then may the oracle return @{term KernelVerified} for that
proposition.\<close>

type_synonym artifact = "string \<times> string \<times> nat"

type_synonym kernel_result = "bool \<times> nat \<times> string list"

record receipt =
  rprop :: string
  rartifact :: artifact
  rtoolchain :: string
  rsource_digest :: string
  rkernel :: kernel_result
  rreceipt_hash :: string

text \<open>The permitted axioms (proofs/formal/RECEIPT.md): Lean's standard
axioms and Coq's standard axioms, listed explicitly, never hidden.
Anything else fails the binding.\<close>

definition standard_axioms :: "string set" where
  "standard_axioms \<equiv> {''propext'', ''Classical.choice'', ''Quot.sound'',
    ''Classical'', ''functional_extensionality''}"

definition receipt_check :: "receipt \<Rightarrow> string \<Rightarrow> string \<Rightarrow> string \<Rightarrow> string list \<Rightarrow> bool" where
  "receipt_check r theorem_type recomputed_source_oid recomputed_receipt_hash pinned \<equiv>
     rsource_digest r = fst (snd (rartifact r)) \<and>
     rsource_digest r = recomputed_source_oid \<and>
     rtoolchain r \<in> set pinned \<and>
     fst (rkernel r) \<and>
     fst (snd (rkernel r)) = 0 \<and>
     (\<forall>a \<in> set (snd (snd (rkernel r))). a \<in> standard_axioms) \<and>
     rprop r = theorem_type \<and>
     rreceipt_hash r = recomputed_receipt_hash"

lemma receipt_check_iff:
  "receipt_check r theorem_type source_oid receipt_hash pinned \<longleftrightarrow>
     rsource_digest r = fst (snd (rartifact r)) \<and>
     rsource_digest r = source_oid \<and>
     rtoolchain r \<in> set pinned \<and>
     fst (rkernel r) \<and>
     fst (snd (rkernel r)) = 0 \<and>
     (\<forall>a \<in> set (snd (snd (rkernel r))). a \<in> standard_axioms) \<and>
     rprop r = theorem_type \<and>
     rreceipt_hash r = receipt_hash"
  by (simp add: receipt_check_def)

text \<open>A receipt that fails the kernel result can never pass the
check: a non-zero exit, a timeout, or any @{text "sorry"} /
@{text "Admitted"} in the source invalidates the receipt outright.\<close>

lemma receipt_check_requires_verified:
  "receipt_check r theorem_type source_oid receipt_hash pinned \<Longrightarrow>
     fst (rkernel r) \<and> fst (snd (rkernel r)) = 0"
  by (simp add: receipt_check_def)

text \<open>A machine-specific correctness axiom can never pass the check:
every axiom in the receipt must be a standard axiom.\<close>

lemma receipt_check_requires_standard_axioms:
  "receipt_check r theorem_type source_oid receipt_hash pinned \<Longrightarrow>
     \<forall>a \<in> set (snd (snd (rkernel r))). a \<in> standard_axioms"
  by (simp add: receipt_check_def)

text \<open>The digest binding: the source digest must equal the artifact
oid and the recomputed source digest, or the receipt binds to
nothing.\<close>

lemma receipt_check_binds_digest:
  "receipt_check r theorem_type source_oid receipt_hash pinned \<Longrightarrow>
     rsource_digest r = fst (snd (rartifact r)) \<and> rsource_digest r = source_oid"
proof -
  assume h: "receipt_check r theorem_type source_oid receipt_hash pinned"
  have hc: "rsource_digest r = fst (snd (rartifact r)) \<and>
            rsource_digest r = source_oid \<and>
            rtoolchain r \<in> set pinned \<and>
            fst (rkernel r) \<and>
            fst (snd (rkernel r)) = 0 \<and>
            (\<forall>a \<in> set (snd (snd (rkernel r))). a \<in> standard_axioms) \<and>
            rprop r = theorem_type \<and>
            rreceipt_hash r = receipt_hash"
    using h by (rule iffD1[OF receipt_check_iff])
  have h1: "rsource_digest r = fst (snd (rartifact r))" by (rule conjunct1[OF hc])
  have h2: "rsource_digest r = source_oid" by (rule conjunct1[OF conjunct2[OF hc]])
  show "rsource_digest r = fst (snd (rartifact r)) \<and> rsource_digest r = source_oid"
    by (rule conjI[OF h1 h2])
qed

text \<open>The proposition binding: the receipt's proposition must equal
the THEOREM record's type, or the receipt is for a different
statement.\<close>

lemma receipt_check_binds_proposition:
  "receipt_check r theorem_type source_oid receipt_hash pinned \<Longrightarrow>
     rprop r = theorem_type"
  by (simp add: receipt_check_def)

text \<open>The oracle connection: instantiate the kernel-checked predicate
@{text "kc"} with the receipt check, and the oracle reports
@{term KernelVerified} exactly when the receipt check passes. This is
the executable form of @{term kernel_oracle_verified} --- the
receipt-binding check is what makes @{text "kc"} non-vacuous for a
proposition that carries a receipt.\<close>

lemma receipt_check_kernel_oracle:
  "kernel_oracle (\<lambda>p. receipt_check (rf p) (tt p) (so p) (rh p) pinned) status p = KernelVerified \<longleftrightarrow>
     receipt_check (rf p) (tt p) (so p) (rh p) pinned"
  by (simp add: kernel_oracle_verified)

text \<open>A receipt that fails the check can never yield
@{term KernelVerified}: there is no fallback to a weaker verdict that
claims proof.\<close>

lemma receipt_check_failure_no_kernel:
  "\<not> receipt_check (rf p) (tt p) (so p) (rh p) pinned \<Longrightarrow>
     kernel_oracle (\<lambda>p. receipt_check (rf p) (tt p) (so p) (rh p) pinned) status p \<noteq> KernelVerified"
  by (simp add: kernel_oracle_verified)

section \<open>Numerically verified content: ZM-02\<close>

text \<open>The one numerical oracle result this session checks directly.
ZM-02 is the CRT claim with moduli 977, 983, 991, 997, a = 123456789,
b = 987654321, result 1111111110. The direct modular computation is
proved here by kernel evaluation; the CRT reconstruction algorithm
itself (in kernels/arithmetic/crt.janet) stays outside the
formal model, and the full CRT reconstruction theorem is not claimed.
Shared specification identifier: @{text "UORW-ORACLE-001"} --- a
@{term NumericallyVerified} verdict requires the numerical content to
have been actually computed, and here it is, by the kernel.\<close>

lemma zm02_sum:
  "123456789 + 987654321 = (1111111110 :: nat)"
  by simp

lemma zm02_numerical:
  "((123456789 + 987654321) mod (977 * 983 * 991 * 997) :: nat) = 1111111110"
proof -
  have hlt: "(1111111110 :: nat) < 977 * 983 * 991 * 997" by simp
  show ?thesis by (simp add: zm02_sum hlt mod_less)
qed

end
