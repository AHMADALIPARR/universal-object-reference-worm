(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Quarantine
  imports Main
begin

text \<open>
Quarantine filter --- which paths may be sealed into the object chain.

This theory formalizes @{text "quarantined-prefixes"} and
@{text "collect-refs"} in @{file "worm/worm.janet"} (the older
@{file "worm/uorw.jdn"} object-reference chain):

  \<^item> A path is quarantined when one of the listed prefixes is a prefix
    of it. The corrected prefix list below is the measured one: the
    as-written list would have sealed 42 worm-injected files from
    @{text "backend/bob/worm/meta-repos/"}, so the list adds
    @{text "backend/bob/"}, @{text "docs/"}, @{text ".github/"},
    @{text "target/"}, @{text "build/"}, @{text "dist/"}, @{text ".git/"},
    and narrows @{text "orchestrator/shadow/"} to
    @{text "orchestrator/shadow/worm/"} so the genuine orchestrator files
    (@{text "PROVENANCE.md"}, @{text "constitution/"}, @{text "deeds/"}) are
    still sealed.
  \<^item> The sealed set is the tree-walk over the computational extensions,
    minus quarantined paths. Only @{text ":verified"} objects are sealed;
    quarantined paths never enter the chain.

The prefix list here is taken verbatim from the code, not from prose
descriptions of it. The code's list is @{text "target/"} / @{text "build/"} /
@{text "dist/"} (not @{text "native/target/"} / @{text "native/build/"}).
\<close>

definition quarantined_prefixes :: "string list" where
  "quarantined_prefixes = [''orchestrator/shadow/worm/'', ''backend/bob/'',
    ''docs/'', ''.github/'', ''target/'', ''build/'', ''dist/'', ''.git/'']"

definition has_prefix :: "string \<Rightarrow> string \<Rightarrow> bool" where
  "has_prefix q p \<equiv> take (length q) p = q"

definition quarantined :: "string \<Rightarrow> bool" where
  "quarantined p \<equiv> \<exists>q \<in> set quarantined_prefixes. has_prefix q p"

text \<open>The sealable extensions, from @{text "object-kind"} in
@{file "worm/worm.janet"}: only computational objects are sealed. A path
passes the extension filter when it ends in one of these extensions.\<close>

definition allowed_exts :: "string list" where
  "allowed_exts = [''.cljs'', ''.coq'', ''.v'', ''.lean'', ''.lisp'', ''.forth'',
    ''.fth'', ''.pl'', ''.hs'', ''.rb'']"

definition has_allowed_ext :: "string \<Rightarrow> bool" where
  "has_allowed_ext p \<equiv> \<exists>e \<in> set allowed_exts.
     length e \<le> length p \<and> drop (length p - length e) p = e"

text \<open>The sealed set: every collected reference that is not quarantined
AND has a sealable extension. This is exactly @{text "collect-refs"}:
it checks @{text "object-kind"} (the extension) before sealing, and
skips quarantined paths. A file can be unquarantined without being sealed
(e.g. a documentation file) and can be extension-sealable without being
sealed (e.g. a worm-injected file under a quarantined prefix).\<close>

definition sealed :: "string list \<Rightarrow> string list" where
  "sealed refs \<equiv> filter (\<lambda>r. \<not> quarantined r \<and> has_allowed_ext r) refs"

text \<open>UORW-QUAR-001: nothing quarantined ever enters the sealed set, and
nothing outside the sealable extensions does either.\<close>

lemma sealed_no_quarantine:
  "\<forall>r \<in> set (sealed refs). \<not> quarantined r"
  by (simp add: sealed_def)

lemma sealed_allowed_ext:
  "\<forall>r \<in> set (sealed refs). has_allowed_ext r"
  by (simp add: sealed_def)

lemma sealed_subset: "set (sealed refs) \<subseteq> set refs"
  by (simp add: sealed_def)

text \<open>Prefix is transitive, so quarantine is inherited by every path
under a quarantined directory.\<close>

lemma quarantine_mono:
  assumes "has_prefix q p" "has_prefix p p'"
  shows "has_prefix q p'"
proof -
  have hq: "take (length q) p = q" using assms(1) by (simp add: has_prefix_def)
  have hp: "take (length p) p' = p" using assms(2) by (simp add: has_prefix_def)
  have h1: "length q \<le> length p"
  proof -
    have "length q = length (take (length q) p)" by (simp add: hq)
    also have "length (take (length q) p) = min (length q) (length p)" by simp
    finally show ?thesis by simp
  qed
  have step1: "take (length q) (take (length p) p') = take (length q) p'"
    by (simp add: take_take h1)
  have "take (length q) p' = q"
  proof -
    have a: "take (length q) p' = take (length q) (take (length p) p')"
      by (simp add: step1 h1)
    have b: "take (length q) (take (length p) p') = take (length q) p"
      by (simp add: hp)
    show ?thesis by (simp only: a b hq)
  qed
  then show ?thesis by (simp add: has_prefix_def)
qed

lemma quarantined_extend:
  assumes "quarantined p" "has_prefix p p'"
  shows "quarantined p'"
proof -
  obtain q where q1: "q \<in> set quarantined_prefixes" and q2: "has_prefix q p"
    using assms(1) by (auto simp add: quarantined_def)
  have "has_prefix q p'" using quarantine_mono q2 assms(2) by simp
  then show ?thesis using q1 by (auto simp add: quarantined_def)
qed

text \<open>Measured quarantine facts, checked by computation against the
verbatim prefix list and the sealable extensions. The worm-injected tree
is excluded; the genesis object (a computational file outside every
quarantined prefix) is sealed; the orchestrator provenance document is
not quarantined but is also not a sealed object, because it is
documentation, not a computational object.\<close>

lemma worm_injected_quarantined:
  "quarantined ''backend/bob/worm/meta-repos/example.cljs''"
  by (simp add: quarantined_def has_prefix_def quarantined_prefixes_def)

lemma worm_injected_quarantined2:
  "quarantined ''orchestrator/shadow/worm/meta-repos/x.lisp''"
  by (simp add: quarantined_def has_prefix_def quarantined_prefixes_def)

lemma genuine_orchestrator_not_quarantined:
  "\<not> quarantined ''orchestrator/PROVENANCE.md''"
  by (simp add: quarantined_def has_prefix_def quarantined_prefixes_def)

lemma provenance_doc_not_sealed:
  "''orchestrator/PROVENANCE.md'' \<notin>
    set (sealed [''backend/relational-engine/Refinement.hs'',
                  ''orchestrator/PROVENANCE.md'',
                  ''backend/bob/worm/meta-repos/example.cljs''])"
  by (simp add: sealed_def quarantined_def has_prefix_def quarantined_prefixes_def
               has_allowed_ext_def allowed_exts_def)

lemma genesis_object_sealed:
  "''backend/relational-engine/Refinement.hs'' \<in>
    set (sealed [''backend/relational-engine/Refinement.hs'',
                  ''orchestrator/PROVENANCE.md'',
                  ''backend/bob/worm/meta-repos/example.cljs''])"
  by (simp add: sealed_def quarantined_def has_prefix_def quarantined_prefixes_def
               has_allowed_ext_def allowed_exts_def)

lemma worm_injected_not_sealed:
  "''backend/bob/worm/meta-repos/example.cljs'' \<notin>
    set (sealed [''backend/relational-engine/Refinement.hs'',
                  ''orchestrator/PROVENANCE.md'',
                  ''backend/bob/worm/meta-repos/example.cljs''])"
  by (simp add: sealed_def quarantined_def has_prefix_def quarantined_prefixes_def
               has_allowed_ext_def allowed_exts_def)

end
