(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Oracle
  imports Main
begin

text \<open>
Oracle verdicts --- replacing the symbolic index with kernel-checked
statements.

This theory formalizes the oracle in @{file "kernels/symbolic/oracle.janet"}.
That module defines seven verdict states and is explicit that
@{text ":kernel-verified"} is defined but unreachable: "Nothing here is
@{text ":kernel-verified"}. There is no code path in this module that
returns @{text ":kernel-verified"}, by design." The oracle acted only as a
source-level symbolic index: a theorem was @{text ":source-indexed"} when
its declaration appeared in the GRH corpus index, @{text ":symbolic-match"}
on a name/type match, @{text ":numerically-verified"} when its numerical
content was recomputed.

This theory replaces that index with a kernel-checked interface:

  \<^item> @{type verdict} is the seven verdict states, as a datatype, so
    distinctness is kernel-checked.
  \<^item> @{term symbolic_oracle} is the old oracle, as a function of a
    proposition's symbolic status. It is PROVED never to return
    @{term KernelVerified} --- the formal statement of "nothing here is
    @{text ":kernel-verified"}".
  \<^item> @{term kernel_oracle} is the new oracle. It takes @{text kc}, the
    kernel-checked predicate: @{text "kc p"} holds exactly when the
    proposition @{text p} has been checked by the Isabelle kernel. The
    interface theorem @{thm kernel_oracle_verified} proves
    @{text "kernel_oracle kc status p = KernelVerified \<longleftrightarrow> kc p"}:
    the new oracle says @{term KernelVerified} exactly for kernel-checked
    propositions, never otherwise.

What @{text kc} is: it is the instantiation supplied by the session build.
A proposition is kernel-checked when its theorem is proved in a @{text ".thy"}
theory of this session and @{text "isabelle build"} exits 0. The build is
what makes @{text kc} non-vacuous; this theory proves the interface the
build must satisfy. The GRH corpus (10,957 declarations, indexed from
@{file "proofs/grh-compact/"}) stays a source index: its theorems are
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
predicate holds, which is what a receipt (per @{file "proofs/formal/RECEIPT.md"})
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

section \<open>Numerically verified content: ZM-02\<close>

text \<open>The one numerical oracle result this session checks directly.
ZM-02 is the CRT claim with moduli 977, 983, 991, 997, a = 123456789,
b = 987654321, result 1111111110. The direct modular computation is
proved here by kernel evaluation; the CRT reconstruction algorithm
itself (in @{file "kernels/arithmetic/crt.janet"}) stays outside the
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
