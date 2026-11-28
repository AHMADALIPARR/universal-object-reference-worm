(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW_Canon
  imports UORW_Chain
begin

text \<open>
Canonical encoding injectivity and object resolution.

This theory formalizes the canonical payload encoding in
uorw/canonical.janet (keys sorted, u32 big-endian length
frames, i64 big-endian, f64 big-endian), against the shared
specification (audit/formal-spec.md).

Status, per the spec's no-weakening rule:
  \<^item> @{text "UORW-CANON-001"} (canonical encoding injectivity):
    UNVERIFIED in this session. The scalar encoders are proved
    injective below, and the encoding is proved injective on flat
    values (no nested tables or sequences) as a supporting lemma
    (@{term enc_inj_flat}). Full injectivity over nested tables and
    sequences needs a decoder with a termination argument for the
    mutually recursive parser, which is future work. The weaker
    statement is recorded under its own name, never substituted for
    the identifier.
  \<^item> @{text "UORW-CANON-002"} (serialization round-trip):
    UNVERIFIED in this session. The canonical-codec round-trip needs
    the same decoder, and the 157-byte proof-certificate codec
    round-trip is not covered at all (its @{text "serialize"} returns
    a zero buffer and its @{text "deserialize"} returns none, in
    lean-formalization/skclisp/Skclisp/ProofCertificate.lean).
  \<^item> @{text "UORW-CANON-003"} (object resolution correctness):
    UNVERIFIED in this session. The resolution function is proved
    sound in the abstract-digest model below (@{term resolve_sound},
    @{term resolve_unique} — supporting lemmas), but the spec's
    property also requires the @{text ":bytes"} length and the
    @{text ":ref"} resolution, which are not modelled here. The
    instantiation of the abstract digest to SHA-256 is an external
    assumption, as with the envelope injectivity in
    UORW_Chain.

Modelling choices, stated explicitly:
  \<^item> Bytes are nats. A byte string is a nat list.
  \<^item> Strings, keywords and buffers are modelled as byte lists
    (their UTF-8 bytes), which is what the canonical encoder hashes.
  \<^item> A double is modelled by its IEEE-754 bit pattern (a nat below
    2^64). The encoding is injective in the bit pattern; the
    bit-extraction itself is outside the model.
  \<^item> Tables are modelled with their keys already sorted; the
    @{term canonical} predicate requires sorted keys, recursively, which
    is exactly what the canonical encoder enforces.
\<close>

section \<open>Big-endian byte encoding\<close>

text \<open>Fixed-width big-endian encoding: @{term "be k n"} is the
@{text "k"}-byte big-endian representation of @{text "n"}.\<close>

fun be :: "nat \<Rightarrow> nat \<Rightarrow> nat list" where
  "be 0 n = []"
| "be (Suc k) n = (n div 256 ^ k) # be k (n mod 256 ^ k)"

lemma be_length: "length (be k n) = k"
  by (induction k arbitrary: n) simp_all

lemma be_foldl:
  assumes "n < 256 ^ k"
  shows "foldl (\<lambda>a d. a * 256 + d) a (be k n) = a * 256 ^ k + n"
  using assms
proof (induction k arbitrary: a n)
  case 0
  then show ?case by simp
next
  case (Suc k)
  have h1: "n mod 256 ^ k < 256 ^ k" by simp
  have h2: "n div 256 ^ k * 256 ^ k + n mod 256 ^ k = n"
    by (simp add: div_mult_mod_eq)
  have step1: "foldl (\<lambda>a d. a * 256 + d) a (be (Suc k) n) =
      foldl (\<lambda>a d. a * 256 + d) (a * 256 + n div 256 ^ k) (be k (n mod 256 ^ k))"
    by simp
  have step2: "foldl (\<lambda>a d. a * 256 + d) (a * 256 + n div 256 ^ k) (be k (n mod 256 ^ k)) =
      (a * 256 + n div 256 ^ k) * 256 ^ k + n mod 256 ^ k"
    using Suc.IH h1 by simp
  have step3: "(a * 256 + n div 256 ^ k) * 256 ^ k + n mod 256 ^ k =
      a * 256 ^ Suc k + n"
    using h2 by (simp add: algebra_simps power_Suc)
  show ?case using step1 step2 step3 by simp
qed

text \<open>Fixed-width big-endian encoding is injective on its range:
the digits determine the number.\<close>

lemma be_inj:
  assumes "n1 < 256 ^ k" "n2 < 256 ^ k" "be k n1 = be k n2"
  shows "n1 = n2"
proof -
  have h: "foldl (\<lambda>a d. a * 256 + d) 0 (be k n1) =
           foldl (\<lambda>a d. a * 256 + d) 0 (be k n2)"
    using assms(3) by simp
  have e1: "foldl (\<lambda>a d. a * 256 + d) 0 (be k n1) = n1"
    using be_foldl assms(1) by simp
  have e2: "foldl (\<lambda>a d. a * 256 + d) 0 (be k n2) = n2"
    using be_foldl assms(2) by simp
  show ?thesis using h e1 e2 by simp
qed

section \<open>Scalar encoders\<close>

definition u32be :: "nat \<Rightarrow> nat list" where "u32be n \<equiv> be 4 n"
definition i64be :: "int \<Rightarrow> nat list" where
  "i64be i \<equiv> (if i < 0 then 1 else 0) # be 8 (nat (abs i))"
definition f64be :: "nat \<Rightarrow> nat list" where "f64be d \<equiv> be 8 d"

lemma u32be_inj:
  assumes "n1 < 256 ^ 4" "n2 < 256 ^ 4" "u32be n1 = u32be n2"
  shows "n1 = n2"
proof -
  have h: "be 4 n1 = be 4 n2" using assms(3) by (simp add: u32be_def)
  show ?thesis using be_inj[OF assms(1) assms(2) h] by simp
qed

lemma i64be_inj:
  assumes bnd1: "abs i1 < 2 ^ 63"
      and bnd2: "abs i2 < 2 ^ 63"
      and enc_eq: "i64be i1 = i64be i2"
  shows "i1 = i2"
proof -
  have head_eq:
    "hd (i64be i1) = hd (i64be i2)"
    by (rule arg_cong[OF enc_eq])

  have sign_eq:
    "(i1 < 0) = (i2 < 0)"
    using head_eq
    unfolding i64be_def
    by (cases "i1 < 0"; cases "i2 < 0"; simp)

  have tail_eq:
    "tl (i64be i1) = tl (i64be i2)"
    by (rule arg_cong[OF enc_eq])

  have bytes_eq:
    "be 8 (nat (abs i1)) =
     be 8 (nat (abs i2))"
    using tail_eq
    unfolding i64be_def by simp

  have bound1: "nat (abs i1) < 256 ^ 8"
    using bnd1 by simp

  have bound2: "nat (abs i2) < 256 ^ 8"
    using bnd2 by simp

  have magnitude_eq:
    "nat (abs i1) = nat (abs i2)"
    by (rule be_inj[OF bound1 bound2 bytes_eq])

  have absolute_eq: "abs i1 = abs i2"
    using magnitude_eq by simp

  show ?thesis
  proof (cases "i1 < 0")
    case True

    have neg1: "i1 < 0"
      by (rule True)

    have neg2: "i2 < 0"
      using sign_eq neg1 by simp

    show ?thesis
      using absolute_eq neg1 neg2 by simp
  next
    case False

    have nonneg1: "\<not> i1 < 0"
      by (rule False)

    have nonneg2: "\<not> i2 < 0"
      using sign_eq nonneg1 by simp

    show ?thesis
      using absolute_eq nonneg1 nonneg2 by simp
  qed
qed

lemma f64be_inj:
  assumes "d1 < 256 ^ 8" "d2 < 256 ^ 8" "f64be d1 = f64be d2"
  shows "d1 = d2"
proof -
  have h: "be 8 d1 = be 8 d2" using assms(3) by (simp add: f64be_def)
  show ?thesis using be_inj[OF assms(1) assms(2) h] by simp
qed

section \<open>Canonical values and encoding\<close>

datatype cval =
  CNil | CBool bool | CInt int | CDouble nat |
  CString "nat list" | CKey "nat list" | CBuffer "nat list" |
  CTable "(nat list \<times> cval) list" | CSeq "cval list"

text \<open>Length-lexicographic order on lists, giving @{typ "nat list"} a linear
order so table keys can be sorted. The session cannot import
HOL-Library.List_Lenlexorder (no prebuilt heap), so the
instance is stated here; it uses only @{term lenlex}, which is in @{theory Main}.\<close>

instantiation list :: (ord) ord
begin

definition
  list_less_def: "xs < ys \<longleftrightarrow> (xs, ys) \<in> lenlex {(u, v). u < v}"

definition
  list_le_def: "(xs :: _ list) \<le> ys \<longleftrightarrow> xs < ys \<or> xs = ys"

instance ..

end

instance list :: (order) order
proof
  have tr: "trans {(u, v::'a). u < v}"
    using trans_def by fastforce
  have irr: False
    if "(xs,ys) \<in> lenlex {(u, v). u < v}" "(ys,xs) \<in> lenlex {(u, v). u < v}" for xs ys :: "'a list"
  proof -
    have "(xs,xs) \<in> lenlex {(u, v). u < v}"
      using that transD [OF lenlex_transI [OF tr]] by blast
    then show False
      by (meson case_prodD lenlex_irreflexive less_irrefl mem_Collect_eq)
  qed
  show "xs \<le> xs" for xs :: "'a list" by (simp add: list_le_def)
  show "xs \<le> zs" if "xs \<le> ys" and "ys \<le> zs" for xs ys zs :: "'a list"
    using that transD [OF lenlex_transI [OF tr]] by (auto simp add: list_le_def list_less_def)
  show "xs = ys" if "xs \<le> ys" "ys \<le> xs" for xs ys :: "'a list"
    using irr that list_le_def list_less_def by blast
  show "xs < ys \<longleftrightarrow> xs \<le> ys \<and> \<not> ys \<le> xs" for xs ys :: "'a list"
    by (auto simp add: list_less_def list_le_def dest: irr)
qed

instance list :: (linorder) linorder
proof
  fix xs ys :: "'a list"
  have "total (lenlex {(u, v::'a). u < v})"
    by (rule total_lenlex) (auto simp: total_on_def)
  then show "xs \<le> ys \<or> ys \<le> xs"
    by (auto simp add: total_on_def list_le_def list_less_def)
qed

text \<open>Sort table entries by key, as the canonical encoder does.\<close>

definition sort_entries :: "(nat list \<times> cval) list \<Rightarrow> (nat list \<times> cval) list" where
  "sort_entries kvs \<equiv> sort_key fst kvs"

lemma set_sort_entries [simp]: "set (sort_entries kvs) = set kvs"
  by (simp add: sort_entries_def)

text \<open>Structural size: sorting preserves entry membership, and every value
recursed into by the encoder is strictly smaller than its enclosing
table or sequence. These two facts are the explicit termination
argument for @{term enc} below.\<close>

lemma enc_size_table:
  assumes "(k, v) \<in> set (sort_entries kvs)"
  shows "size v < size (CTable kvs)"
proof -
  have hmem : "(k, v) \<in> set kvs" using assms by (simp add: set_sort_entries)
  have hle : "size v \<le> size_list (size_prod (\<lambda>x. 0) size) kvs"
    by (rule size_list_estimation'[OF hmem]) simp
  have hsize : "size (CTable kvs) = Suc (size_list (size_prod (\<lambda>x. 0) size) kvs)" by simp
  show ?thesis using hle hsize by arith
qed

lemma enc_size_seq:
  assumes "v \<in> set vs"
  shows "size v < size (CSeq vs)"
proof -
  have hle : "size v \<le> size_list size vs"
    by (rule size_list_estimation'[OF assms]) simp
  have hsize : "size (CSeq vs) = Suc (size_list size vs)" by simp
  show ?thesis using hle hsize by arith
qed

lemma size_CTable: "size (CTable kvs) = Suc (size_list (size_prod (\<lambda>x. 0) size) kvs)"
  by simp
lemma size_CSeq: "size (CSeq vs) = Suc (size_list size vs)"
  by simp

function enc :: "cval \<Rightarrow> nat list" where
  "enc CNil = [0]"
| "enc (CBool b) = [1, if b then 1 else 0]"
| "enc (CInt i) = 2 # i64be i"
| "enc (CDouble d) = 3 # f64be d"
| "enc (CString s) = 4 # u32be (length s) @ s"
| "enc (CKey k) = 5 # u32be (length k) @ k"
| "enc (CBuffer bs) = 6 # u32be (length bs) @ bs"
| "enc (CTable kvs) = 7 # u32be (length kvs) @
     concat (map (\<lambda>(k, v). u32be (length k) @ k @ enc v) (sort_entries kvs))"
| "enc (CSeq vs) = 8 # u32be (length vs) @ concat (map enc vs)"
  by pat_completeness auto
termination
proof (relation "measure size")
  show "wf (measure size)" by (rule wf_measure)
next
  fix kvs x xa y
  assume h1: "x \<in> set (sort_entries kvs)" and h2: "(xa, y) = x"
  have h3: "(xa, y) \<in> set (sort_entries kvs)" using h1 h2 by simp
  have h4: "size y < size (CTable kvs)" by (rule enc_size_table[OF h3])
  show "(y, CTable kvs) \<in> measure size" unfolding in_measure by (rule h4)
next
  fix vs x
  assume h: "x \<in> set (vs :: cval list)"
  have h4: "size x < size (CSeq vs)" by (rule enc_size_seq[OF h])
  show "(x, CSeq vs) \<in> measure size" unfolding in_measure by (rule h4)
qed

text \<open>A canonical value has its table keys sorted, recursively.\<close>

fun canonical :: "cval \<Rightarrow> bool" where
  "canonical CNil = True"
| "canonical (CBool _) = True"
| "canonical (CInt _) = True"
| "canonical (CDouble _) = True"
| "canonical (CString _) = True"
| "canonical (CKey _) = True"
| "canonical (CBuffer _) = True"
| "canonical (CTable kvs) = (sorted (map fst kvs) \<and> (\<forall>(k, v) \<in> set kvs. canonical v))"
| "canonical (CSeq vs) = (\<forall>v \<in> set vs. canonical v)"

lemma sort_entries_sorted: "sorted (map fst (sort_entries kvs))"
  by (simp add: sort_entries_def sorted_sort_key)

lemma sort_entries_canonical:
  assumes "canonical (CTable kvs)"
  shows "sort_entries kvs = kvs"
proof -
  have "sorted (map fst kvs)" using assms by simp
  then show ?thesis by (simp add: sort_entries_def sort_key_id_if_sorted)
qed

text \<open>Range conditions of the scalar encoders: lengths below 2^32,
integers within i64 range, doubles below 2^64.\<close>

fun in_range :: "cval \<Rightarrow> bool" where
  "in_range CNil = True"
| "in_range (CBool _) = True"
| "in_range (CInt i) = (abs i < 2 ^ 63)"
| "in_range (CDouble d) = (d < 256 ^ 8)"
| "in_range (CString s) = (length s < 256 ^ 4)"
| "in_range (CKey k) = (length k < 256 ^ 4)"
| "in_range (CBuffer bs) = (length bs < 256 ^ 4)"
| "in_range (CTable kvs) = (length kvs < 256 ^ 4 \<and>
     (\<forall>(k, v) \<in> set kvs. length k < 256 ^ 4 \<and> in_range v))"
| "in_range (CSeq vs) = (length vs < 256 ^ 4 \<and> (\<forall>v \<in> set vs. in_range v))"

text \<open>A flat value has no nested tables or sequences.\<close>

fun flat :: "cval \<Rightarrow> bool" where
  "flat CNil = True"
| "flat (CBool _) = True"
| "flat (CInt _) = True"
| "flat (CDouble _) = True"
| "flat (CString _) = True"
| "flat (CKey _) = True"
| "flat (CBuffer _) = True"
| "flat (CTable _) = False"
| "flat (CSeq _) = False"

text \<open>Supporting lemma: the encoding is injective on flat values in
range. The tag (first byte) determines the constructor, and each
scalar encoder is injective. This is the proved fragment of
UORW-CANON-001; the nested case needs the decoder.\<close>

lemma u32be_append_inj:
  assumes "length x < 256 ^ 4" "length xa < 256 ^ 4"
          "u32be (length x) @ x = u32be (length xa) @ xa"
  shows "x = xa"
proof -
  have len4: "length (u32be (length x)) = 4" by (simp add: u32be_def be_length)
  have len4a: "length (u32be (length xa)) = 4" by (simp add: u32be_def be_length)
  have htake: "u32be (length x) = u32be (length xa)"
  proof -
    have "take 4 (u32be (length x) @ x) = take 4 (u32be (length xa) @ xa)"
      by (simp add: assms(3))
    then show ?thesis by (simp add: take_append len4 len4a)
  qed
  have hlen: "length x = length xa" by (rule u32be_inj[OF assms(1) assms(2) htake])
  have "drop 4 (u32be (length x) @ x) = drop 4 (u32be (length xa) @ xa)"
    by (simp add: assms(3))
  then show ?thesis by (simp add: drop_append len4 len4a)
qed

lemma bool_if_inj:
  assumes "(if b then (1::nat) else 0) = (if b' then 1 else 0)"
  shows "b = b'"
  using assms by (cases b; cases b'; auto)

lemma enc_inj_flat:
  assumes "flat v1" "flat v2" "in_range v1" "in_range v2" "enc v1 = enc v2"
  shows "v1 = v2"
  using assms
  by (cases v1; cases v2; simp add: u32be_inj i64be_inj f64be_inj u32be_append_inj bool_if_inj)

section \<open>Object resolution (UORW-CANON-003)\<close>

text \<open>Resolving an object reference: return the bytes exactly when
their digest equals the recorded @{text ":oid"}. The digest function
is a parameter; its instantiation to SHA-256 is an external
assumption.\<close>

definition resolve :: "(nat list \<Rightarrow> hash) \<Rightarrow> hash \<Rightarrow> nat list \<Rightarrow> nat list option" where
  "resolve d oid bs \<equiv> if d bs = oid then Some bs else None"

text \<open>UORW-CANON-003 (supporting lemma, abstract-digest model): the
resolution function returns exactly the bytes whose digest equals the
recorded @{text ":oid"}, and nothing else.\<close>

lemma resolve_sound:
  "resolve d oid bs = Some bs' \<Longrightarrow> d bs' = oid \<and> bs' = bs"
  by (simp add: resolve_def split: if_splits)

lemma resolve_none:
  "d bs \<noteq> oid \<Longrightarrow> resolve d oid bs = None"
  by (simp add: resolve_def)

text \<open>With an injective digest, the resolved bytes are the unique
preimage of the @{text ":oid"}: no sealed object resolves to different
bytes than its digest names.\<close>

lemma resolve_unique:
  assumes "inj d" "resolve d oid bs1 = Some bs1'" "resolve d oid bs2 = Some bs2'"
  shows "bs1' = bs2'"
proof -
  have h1: "d bs1' = oid \<and> bs1' = bs1" using assms(2) by (simp add: resolve_sound)
  have h2: "d bs2' = oid \<and> bs2' = bs2" using assms(3) by (simp add: resolve_sound)
  have h1a: "d bs1' = oid" by (rule conjunct1[OF h1])
  have h1b: "bs1' = bs1" by (rule conjunct2[OF h1])
  have h2a: "d bs2' = oid" by (rule conjunct1[OF h2])
  have h2b: "bs2' = bs2" by (rule conjunct2[OF h2])
  have e1: "d bs1 = oid" using h1a h1b by simp
  have e2: "d bs2 = oid" using h2a h2b by simp
  have "bs1 = bs2" using e1 e2 assms(1) by (simp add: inj_def)
  then show ?thesis using h1b h2b by simp
qed

end
