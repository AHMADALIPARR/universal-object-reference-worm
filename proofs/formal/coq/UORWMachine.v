(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* ============================================================================
   UORWMachine.v -- the UORW v1 chain machine (uorw/canonical.janet,
   uorw/uorw.janet, uorw/ledger.janet, uorw/replay.janet, worm/worm.janet,
   pipeline.janet)
   ============================================================================
   PROVENANCE. All definitions mirror the named Janet/C11 implementations
   (NOT edited). Canonical form: uorw/canonical.janet -- sorted keys,
   u32be length-prefixed frames, i64be, f64be, keywords as name strings,
   booleans 1 byte, buffers raw, tables recursive, tuples/arrays counted
   frames. Entry hash: uorw/uorw.janet `entry-hash` (pure-Janet reference)
   and uorw/c11/ -- 113-byte envelope D || C || I || K || Hprev || P.
   Chain id C = SHA-256("universal-object-reference-worm:uorw-v1") =
   ceb3619f7cf1e44a5426ab8dd6d550b38ed39099191217561794179508753d4c
   (32 bytes, decoded below as `chain_id_bytes`). Append/verify:
   uorw/ledger.janet `append-record`, `verify-chain`, `read-chain`.
   Replay: uorw/replay.janet `replay` (hash-chain) vs
   `computational-replay` (computational). Quarantine: worm/worm.janet
   `quarantined?`, `object-kind`, `collect-refs`. Lineage:
   pipeline.janet typed stage records.
   Ledger state measured 2026-11-27 ~21:35 PST by reading
   uorw/ledger/chain.bin: 42 records; head
   19479a3945de3068a5fdbaf0211327f3a3e000c4f39165b7c1a7dd851a445e3a;
   genesis entry-hash 8ac0abdee1a76c8898fe5ac901fac0c297e9c8dea09cddd4aba5de1edfe3b683;
   the 19-record prefix of audit/formal-spec.md (head 5acc416a...) is
   byte-identical (record 18). State digest
   6dc6c486f42c11aaa375dc1293a0a6a39b2c44e0f3e28172e394e0fb674adb77.

   COMPILE STATUS: UNVERIFIED-BY-KERNEL. Coq/Rocq is NOT installed on
   this host -- no coqc/rocq/coqtop binary, no opam, apt has no package
   lists. No file here has been kernel-checked. No Admitted. No Axiom.
   No Parameter. One modelling substitution, stated explicitly: the
   hash function below (`toy_hash`) is a CONCRETE polynomial rolling
   hash returning a 32-byte digest. It stands in for SHA-256 ONLY for
   structural reasoning about the chain (lengths, links, append,
   replay separation). It is NOT SHA-256, and NO theorem here claims
   anything about SHA-256's collision resistance or about the real
   `oid = SHA-256(bytes)` identity -- that is UORW-CANON-003, recorded
   as a spec string and marked UNVERIFIED-as-stated. Collision
   resistance of the real SHA-256 is an external assumption, never an
   axiom in this file.

   SPEC IDENTIFIERS (audit/formal-spec.md). Proved here as Theorems
   (as written, over the model in this file):
   - UORW-APPEND-001 (UORW_APPEND_001), UORW-APPEND-002
     (UORW_APPEND_002), UORW-PREV-001 (UORW_PREV_001),
     UORW-QUAR-001 (UORW_QUAR_001), UORW-LINEAGE-001
     (UORW_LINEAGE_001), UORW-REPLAY-002 (UORW_REPLAY_002),
     UORW-ORACLE-002 (UORW_ORACLE_002).
   Recorded as spec STRINGS and marked UNVERIFIED-as-stated, with
   supporting lemmas under different names (rule 2: no weakening to
   obtain a build):
   - UORW-CANON-001 (canonical encoding injectivity, every record
     kind's schema incl. f64 bit-pattern semantics): supporting
     lemmas are the entry/table round-trips and table injectivity,
     all CONDITIONAL on the explicit Section Hypothesis `u32_rt`
     (the general u32 frame round-trip, unproved here; concrete
     vectors are proved by computation).
   - UORW-CANON-002 (serialization round-trip, incl. the 157-byte
     proof-certificate codec): supporting lemmas cover the canonical
     codec only; the certificate codec is not modelled here.
   - UORW-CANON-003 (oid = SHA-256 of actual bytes): supporting
     lemmas are store resolution correctness over the modelled store.
   - UORW-GENESIS-001, UORW-REPLAY-001 (genesis reconstruction,
     computational replay equivalence over the ACTUAL Lisp/WASM/
     tensor/oracle state): supporting lemmas are fold/replay
     determinism over the abstract transition model.
   - UORW-DET-001 and UORW-REF-001 live in TheoremsFixed.v;
     UORW-SPECTRAL-001..004 in SpectralOracle.v; UORW-ORACLE-001 in
     ZMCandidates.v.

   PROOF-SCRIPT RISK (no kernel available): the codec round-trip
   proofs (`decode_entry_encode_entry`, `decode_table_encode_table`)
   use `cbn [decode_entry app]` to control reduction; the
   `chain_ok_aux_snoc` arithmetic is the longest manual step. If
   `coqc` rejects a step, fix the script; do NOT weaken a statement.
   Imports are Coq stdlib only.
   ============================================================================ *)

Require Import Coq.Init.Prelude.
Require Import Coq.Lists.List.
Require Import Coq.Arith.Arith.
Require Import Coq.ZArith.ZArith.
Require Import Coq.Strings.String.

Import ListNotations.

(* ============================================================================
   1. Bytes and frames (uorw/canonical.janet: u32be, i64be, f64be)
   Bytes are `list nat` with each element < 256 (`bytes_ok`).
   ============================================================================ *)

Definition bytes_ok (bs : list nat) : Prop :=
  Forall (fun b => b < 256) bs.

Definition u32be (n : nat) : list nat :=
  [n / 16777216 mod 256; n / 65536 mod 256; n / 256 mod 256; n mod 256].

Definition u32decode (bs : list nat) : nat :=
  fold_left (fun acc b => acc * 256 + b) bs 0.

Definition u64be (n : nat) : list nat :=
  u32be (n / 4294967296) ++ u32be (n mod 4294967296).

Definition u64decode (bs : list nat) : nat :=
  fold_left (fun acc b => acc * 256 + b) bs 0.

(* i64be: two's complement over 2^64, via Z.mod (non-negative for a
   positive modulus). f64be: the IEEE-754 bit pattern as a nat < 2^64;
   the Janet `f64-bits` computation itself is NOT modelled here -- the
   Coq model takes the bit pattern as input. *)
Definition i64be (z : Z) : list nat :=
  u64be (Z.to_nat (z mod 18446744073709551616)).

Definition f64be (bits : nat) : list nat := u64be bits.

Lemma u32be_length : forall n, length (u32be n) = 4.
Proof. intros n. reflexivity. Qed.

Lemma u64be_length : forall n, length (u64be n) = 8.
Proof.
  intros n. unfold u64be. rewrite app_length, !u32be_length.
  reflexivity.
Qed.

Lemma i64be_length : forall z, length (i64be z) = 8.
Proof. intros z. unfold i64be. apply u64be_length. Qed.

Lemma f64be_length : forall bits, length (f64be bits) = 8.
Proof. intros bits. unfold f64be. apply u64be_length. Qed.

Lemma u32be_bytes_ok : forall n, bytes_ok (u32be n).
Proof.
  intros n. unfold bytes_ok, u32be.
  repeat constructor; apply Nat.mod_upper_bound; discriminate.
Qed.

(* Concrete frame round-trips, by computation. *)
Lemma u32_roundtrip_0 : u32decode (u32be 0) = 0.
Proof. reflexivity. Qed.

Lemma u32_roundtrip_1 : u32decode (u32be 1) = 1.
Proof. reflexivity. Qed.

Lemma u32_roundtrip_255 : u32decode (u32be 255) = 255.
Proof. reflexivity. Qed.

Lemma u32_roundtrip_256 : u32decode (u32be 256) = 256.
Proof. reflexivity. Qed.

Lemma u32_roundtrip_max : u32decode (u32be 4294967295) = 4294967295.
Proof. vm_compute. reflexivity. Qed.

Lemma u64_roundtrip_0 : u64decode (u64be 0) = 0.
Proof. reflexivity. Qed.

Lemma u64_roundtrip_max :
  u64decode (u64be 18446744073709551615) = 18446744073709551615.
Proof. vm_compute. reflexivity. Qed.

(* The GENERAL u32 frame round-trip is NOT proved here (it needs a
   div/mod chain over Nat.div_mod_eq / Nat.div_div). It is recorded
   as the explicit Section Hypothesis `u32_rt` below, and the
   entry/table round-trips are proved CONDITIONAL on it -- so their
   dependency is explicit in `Print Assumptions` as a premise, not a
   hidden axiom. *)
Definition UORW_CANON_001 : string :=
  "Canonical encoding injectivity: for any two payloads p1, p2 of the same record kind, canonical-bytes(p1) = canonical-bytes(p2) -> p1 = p2 (uorw/canonical.janet, every record kind's schema). UNVERIFIED-AS-STATED in Coq: supporting lemmas below are conditional on u32_rt and cover the modelled codec only (f64 bit-pattern semantics and keyword normalization are not modelled).".

Definition UORW_CANON_002 : string :=
  "Serialization/deserialization round-trip: deserialize(serialize(p)) = p for every valid record payload p; serialize(deserialize(b)) = b or deserialization rejects b (canonical codec + 157-byte proof-certificate codec). UNVERIFIED-AS-STATED in Coq: supporting lemmas below cover the canonical codec only, conditional on u32_rt; the certificate codec is not modelled here.".

Definition UORW_CANON_003 : string :=
  "Object resolution correctness: every sealed object's :oid equals SHA-256 of its actual bytes, :bytes equals the actual byte length, and resolving :ref yields exactly those bytes. UNVERIFIED-AS-STATED in Coq: SHA-256 is not implemented here; supporting lemmas below prove resolution correctness over the modelled store with the toy hash standing in for SHA-256 structurally.".

(* ============================================================================
   2. Entries and tables (canonical.janet frames), conditional on u32_rt
   ============================================================================ *)

Definition encode_entry (k v : list nat) : list nat :=
  u32be (length k) ++ k ++ u32be (length v) ++ v.

(* decode_entry returns the entry AND the unconsumed remainder, so a
   table decoder can iterate. No `let` bindings: the u32decode terms
   stay visible for rewriting. *)
Definition decode_entry (bs : list nat)
  : option ((list nat * list nat) * list nat) :=
  match bs with
  | b0 :: b1 :: b2 :: b3 :: rest =>
      match skipn (u32decode [b0; b1; b2; b3]) rest with
      | c0 :: c1 :: c2 :: c3 :: rest'' =>
          Some ((firstn (u32decode [b0; b1; b2; b3]) rest,
                 firstn (u32decode [c0; c1; c2; c3]) rest''),
                skipn (u32decode [c0; c1; c2; c3]) rest'')
      | _ => None
      end
  | _ => None
  end.

Definition encode_table (entries : list (list nat * list nat)) : list nat :=
  concat (map (fun e => encode_entry (fst e) (snd e)) entries).

Fixpoint decode_table (fuel : nat) (bs : list nat)
  : option (list (list nat * list nat)) :=
  match fuel with
  | 0 => match bs with [] => Some [] | _ => None end
  | S fuel' =>
      match bs with
      | [] => Some []
      | _ => match decode_entry bs with
             | Some ((k, v), rest) =>
                 match decode_table fuel' rest with
                 | Some t => Some ((k, v) :: t)
                 | None => None
                 end
             | None => None
             end
      end
  end.

Lemma firstn_prefix : forall (l rest : list nat),
  firstn (length l) (l ++ rest) = l.
Proof.
  induction l as [| x l IH]; intros rest; simpl; [reflexivity|].
  rewrite IH. reflexivity.
Qed.

Lemma skipn_prefix : forall (l rest : list nat),
  skipn (length l) (l ++ rest) = rest.
Proof.
  induction l as [| x l IH]; intros rest; simpl; [reflexivity|].
  rewrite IH. reflexivity.
Qed.

Lemma encode_entry_length : forall k v,
  length (encode_entry k v) = 8 + length k + length v.
Proof.
  intros k v. unfold encode_entry.
  rewrite !app_length, !u32be_length. ring.
Qed.

(* Concrete entry round-trip, by computation. *)
Lemma decode_entry_example :
  decode_entry (encode_entry [104; 105] [1; 2; 3]) =
  Some (([104; 105], [1; 2; 3]), []).
Proof. reflexivity. Qed.

Section CodecRoundTrip.
Hypothesis u32_rt : forall n,
  n < 4294967296 -> u32decode (u32be n) = n.

Lemma decode_entry_encode_entry : forall k v rest,
  length k < 4294967296 -> length v < 4294967296 ->
  decode_entry (encode_entry k v ++ rest) = Some ((k, v), rest).
Proof.
  intros k v rest Hk Hv.
  assert (Hshape_k : exists a b c d, u32be (length k) = [a; b; c; d]).
  { unfold u32be. eauto. }
  assert (Hshape_v : exists e f g h, u32be (length v) = [e; f; g; h]).
  { unfold u32be. eauto. }
  destruct Hshape_k as [a [b [c [d Hk4]]]].
  destruct Hshape_v as [e [f [g [h Hv4]]]].
  assert (Hklen : u32decode [a; b; c; d] = length k).
  { rewrite <- Hk4. apply u32_rt. exact Hk. }
  assert (Hvlen : u32decode [e; f; g; h] = length v).
  { rewrite <- Hv4. apply u32_rt. exact Hv. }
  unfold encode_entry, decode_entry.
  rewrite Hk4. cbn [app].
  rewrite Hklen. rewrite firstn_prefix. rewrite skipn_prefix.
  rewrite Hv4. cbn [app].
  rewrite Hvlen. rewrite firstn_prefix. rewrite skipn_prefix.
  reflexivity.
Qed.

Lemma decode_table_encode_table_aux : forall entries fuel,
  length (encode_table entries) <= fuel ->
  (forall e, In e entries ->
             length (fst e) < 4294967296 /\ length (snd e) < 4294967296) ->
  decode_table fuel (encode_table entries) = Some entries.
Proof.
  induction entries as [| e entries IH]; intros fuel Hfuel Hbounds.
  - destruct fuel; simpl; reflexivity.
  - assert (Hhead := Hbounds e (or_introl eq_refl)).
    destruct Hhead as [Hk Hv].
    assert (Henc : encode_table (e :: entries) =
                   encode_entry (fst e) (snd e) ++ encode_table entries).
    { reflexivity. }
    rewrite Henc.
    destruct fuel as [| fuel'].
    + exfalso.
      rewrite app_length, encode_entry_length in Hfuel.
      apply (proj1 (Nat.le_0_r _)) in Hfuel. discriminate Hfuel.
    + simpl.
      rewrite decode_entry_encode_entry by assumption.
      apply IH.
      * (* length (encode_table entries) <= fuel' *)
        rewrite app_length, encode_entry_length in Hfuel.
        apply Nat.le_trans with
          (m := length (encode_table entries) + 7).
        -- apply Nat.le_add_r.
        -- apply (proj2 (Nat.succ_le_mono _ _)).
           replace (length (encode_table entries) + 7 + 1)
             with (length (encode_table entries) + 8)
             by (rewrite Nat.add_succ_r; reflexivity).
           exact Hfuel.
      * intros e' Hin. apply Hbounds. right. exact Hin.
Qed.

(* Supporting lemma for UORW-CANON-002 (canonical codec only,
   conditional on u32_rt): decode inverts encode on tables. *)
Theorem encode_table_roundtrip : forall entries,
  (forall e, In e entries ->
             length (fst e) < 4294967296 /\ length (snd e) < 4294967296) ->
  decode_table (length (encode_table entries))
               (encode_table entries) = Some entries.
Proof.
  intros entries Hbounds.
  apply decode_table_encode_table_aux; [apply Nat.le_refl | exact Hbounds].
Qed.

(* Supporting lemma for UORW-CANON-001 (conditional on u32_rt):
   the table encoding is injective -- from the round-trip. *)
Theorem encode_table_injective : forall l1 l2,
  (forall e, In e l1 ->
             length (fst e) < 4294967296 /\ length (snd e) < 4294967296) ->
  (forall e, In e l2 ->
             length (fst e) < 4294967296 /\ length (snd e) < 4294967296) ->
  encode_table l1 = encode_table l2 -> l1 = l2.
Proof.
  intros l1 l2 Hb1 Hb2 Heq.
  assert (H1 := encode_table_roundtrip l1 Hb1).
  assert (H2 := encode_table_roundtrip l2 Hb2).
  rewrite Heq in H1. rewrite H1 in H2.
  injection H2 as Heq2. exact Heq2.
Qed.

(* Canonical append: encoding a concatenation is the concatenation of
   encodings (the append-prefix shape at the codec level). *)
Lemma encode_table_app : forall l1 l2,
  encode_table (l1 ++ l2) = encode_table l1 ++ encode_table l2.
Proof.
  intros l1 l2. unfold encode_table.
  rewrite map_app, concat_app. reflexivity.
Qed.
End CodecRoundTrip.

(* ============================================================================
   3. Object resolution (worm/worm.janet verify / uorw/ledger.janet)
   The store maps an oid (hex string) to bytes. Supporting lemmas for
   UORW-CANON-003; the SHA-256 identity itself is UNVERIFIED-as-stated.
   ============================================================================ *)

Definition Store : Type := list (string * list nat).

Definition resolve (store : Store) (oid : string) : option (list nat) :=
  match find (fun '(o, _) => String.eqb o oid) store with
  | Some (_, bs) => Some bs
  | None => None
  end.

Lemma resolve_in : forall store oid bs,
  resolve store oid = Some bs -> In (oid, bs) store.
Proof.
  intros store oid bs H. unfold resolve in H.
  destruct (find (fun '(o, _) => String.eqb o oid) store)
    as [[o bs0] |] eqn:E; [| discriminate].
  injection H as Heq. subst bs0.
  apply find_some in E. destruct E as [Hin Hf].
  simpl in Hf. apply String.eqb_eq in Hf. subst o. exact Hin.
Qed.

Lemma store_lookup_unique : forall store oid bs1 bs2,
  NoDup (map fst store) ->
  In (oid, bs1) store -> In (oid, bs2) store -> bs1 = bs2.
Proof.
  induction store as [| [o b] rest IH]; intros oid bs1 bs2 Hnd H1 H2;
    simpl in *.
  - destruct H1.
  - assert (Hnd' : NoDup (map fst rest)) by (inversion Hnd; assumption).
    assert (Hnin : ~ In o (map fst rest)) by (inversion Hnd; assumption).
    destruct H1 as [H1 | H1]; destruct H2 as [H2 | H2].
    + injection H1 as Ho1 Hb1. injection H2 as Ho2 Hb2. congruence.
    + injection H1 as Ho1 Hb1. subst o. exfalso. apply Hnin.
      apply in_map_iff. exists (oid, bs2). split; [reflexivity | exact H2].
    + injection H2 as Ho2 Hb2. subst o. exfalso. apply Hnin.
      apply in_map_iff. exists (oid, bs1). split; [reflexivity | exact H1].
    + apply (IH oid bs1 bs2); assumption.
Qed.

Lemma resolve_unique : forall store oid bs1 bs2,
  NoDup (map fst store) ->
  resolve store oid = Some bs1 -> resolve store oid = Some bs2 ->
  bs1 = bs2.
Proof.
  intros store oid bs1 bs2 Hnd H1 H2.
  apply resolve_in in H1. apply resolve_in in H2.
  apply (store_lookup_unique store oid bs1 bs2); assumption.
Qed.

(* ============================================================================
   4. The chain: records, 113-byte envelope, checker (uorw/uorw.janet,
   uorw/ledger.janet). Digests are 32-byte lists; `toy_hash` is the
   concrete stand-in for SHA-256 (see header -- structural only).
   ============================================================================ *)

Definition Digest : Type := list nat.
Definition zero_digest : Digest := repeat 0 32.

Definition toy_hash (bs : list nat) : Digest :=
  repeat (fold_left (fun acc b => (acc * 31 + b) mod 1000003) bs 0 mod 256) 32.

Lemma toy_hash_length : forall bs, length (toy_hash bs) = 32.
Proof. intros bs. unfold toy_hash. apply repeat_length. Qed.

Definition digest_eqb (a b : Digest) : bool :=
  if list_eq_dec Nat.eq_dec a b then true else false.

Lemma digest_eqb_eq : forall a b, digest_eqb a b = true <-> a = b.
Proof.
  intros a b. unfold digest_eqb.
  destruct (list_eq_dec Nat.eq_dec a b) as [Heq | Hneq].
  - split; [reflexivity | intros _; exact Heq].
  - split; [discriminate | intros Hc; apply Hneq; exact Hc].
Qed.

(* Chain id C, decoded from ceb3619f7cf1e44a5426ab8dd6d550b38ed39099191217561794179508753d4c. *)
Definition chain_id_bytes : list nat :=
  [206; 179; 97; 159; 124; 241; 228; 74; 84; 38; 171; 141; 214; 213;
   80; 179; 142; 211; 144; 153; 25; 18; 23; 86; 23; 148; 23; 149;
   8; 117; 61; 76].

Lemma chain_id_length : length chain_id_bytes = 32.
Proof. reflexivity. Qed.

Definition domain_separator : list nat := [85; 79; 82; 87; 118; 48; 48; 49].

(* The 113-byte envelope: D (8) || C (32) || I (8) || K (1) ||
   Hprev (32) || P (32). *)
Definition envelope_bytes (seq kind : nat) (prev payload : Digest)
  : list nat :=
  domain_separator ++ chain_id_bytes ++ u64be seq ++ [kind] ++ prev ++ payload.

Lemma envelope_length : forall seq kind prev payload,
  length prev = 32 -> length payload = 32 ->
  length (envelope_bytes seq kind prev payload) = 113.
Proof.
  intros seq kind prev payload Hp Hq. unfold envelope_bytes.
  rewrite !app_length. rewrite u64be_length. simpl.
  rewrite Hp, Hq. reflexivity.
Qed.

Definition envelope_hash (seq kind : nat) (prev payload : Digest)
  : Digest :=
  toy_hash (envelope_bytes seq kind prev payload).

Record UORWRecord : Type := mkRec {
  rec_seq : nat;
  rec_kind : nat;
  rec_prev : Digest;
  rec_payload : Digest;
  rec_entry : Digest
}.

(* The checker: uorw/ledger.janet `verify-chain` -- sequences 0..n-1
   in order, every prev-hash links to the previous entry-hash, every
   record's entry hash recomputes from its own fields. *)
Fixpoint chain_ok_aux (expected_seq : nat) (expected_prev : Digest)
           (c : list UORWRecord) : bool :=
  match c with
  | [] => true
  | r :: rest =>
      (rec_seq r =? expected_seq)
      && digest_eqb (rec_prev r) expected_prev
      && digest_eqb (rec_entry r)
             (envelope_hash (rec_seq r) (rec_kind r)
                            (rec_prev r) (rec_payload r))
      && chain_ok_aux (S expected_seq) (rec_entry r) rest
  end.

Definition chain_ok (c : list UORWRecord) : bool :=
  chain_ok_aux 0 zero_digest c.

Fixpoint last_entry (def : Digest) (c : list UORWRecord) : Digest :=
  match c with
  | [] => def
  | r :: rest => last_entry (rec_entry r) rest
  end.

Definition chain_head (c : list UORWRecord) : Digest :=
  last_entry zero_digest c.

Definition append_record (c : list UORWRecord) (r : UORWRecord)
  : list UORWRecord := c ++ [r].

(* Append that enforces continuity (uorw/ledger.janet `append-record`):
   the record's sequence must be exactly tip+1 and its prev-hash must
   equal the current tip's entry-hash. *)
Definition append_checked (c : list UORWRecord) (r : UORWRecord)
  : option (list UORWRecord) :=
  if (rec_seq r =? length c) && digest_eqb (rec_prev r) (chain_head c)
  then Some (c ++ [r])
  else None.

(* ============================================================================
   5. Append-only chain preservation (UORW-APPEND-001/002, UORW-PREV-001)
   ============================================================================ *)

Lemma firstn_app_self : forall (c : list UORWRecord) (r : UORWRecord),
  firstn (length c) (c ++ [r]) = c.
Proof.
  induction c as [| x c IH]; intros r; simpl.
  - reflexivity.
  - rewrite IH. reflexivity.
Qed.

(* SPEC UORW-APPEND-001 -- append-prefix preservation: appending a
   record never modifies, removes, or reorders a prior record. *)
Theorem UORW_APPEND_001 : forall c r,
  firstn (length c) (append_record c r) = c.
Proof.
  intros c r. unfold append_record. apply firstn_app_self.
Qed.

(* SPEC UORW-APPEND-002 -- append admits only continuity-checked
   records: the sequence must be exactly tip+1 and the prev-hash must
   equal the tip's entry-hash, else the append fails (None). *)
Theorem UORW_APPEND_002 : forall c r c',
  append_checked c r = Some c' ->
  rec_seq r = length c /\ rec_prev r = chain_head c.
Proof.
  intros c r c' H. unfold append_checked in H.
  destruct ((rec_seq r =? length c)
            && digest_eqb (rec_prev r) (chain_head c)) eqn:E;
    [| discriminate].
  apply andb_true_iff in E. destruct E as [Hseq Hprev].
  apply Nat.eqb_eq in Hseq.
  apply (proj1 (digest_eqb_eq _ _)) in Hprev.
  split; assumption.
Qed.

Theorem append_checked_fails : forall c r,
  rec_seq r <> length c -> append_checked c r = None.
Proof.
  intros c r Hseq. unfold append_checked.
  destruct ((rec_seq r =? length c)
            && digest_eqb (rec_prev r) (chain_head c)) eqn:E;
    [| reflexivity].
  apply andb_true_iff in E. destruct E as [H1 _].
  apply Nat.eqb_eq in H1. contradiction.
Qed.

(* Predecessor continuity as a Prop over the list. *)
Fixpoint prev_ok (prev : Digest) (c : list UORWRecord) : Prop :=
  match c with
  | [] => True
  | r :: rest => rec_prev r = prev /\ prev_ok (rec_entry r) rest
  end.

Fixpoint entry_ok (c : list UORWRecord) : Prop :=
  match c with
  | [] => True
  | r :: rest =>
      rec_entry r =
      envelope_hash (rec_seq r) (rec_kind r) (rec_prev r) (rec_payload r)
      /\ entry_ok rest
  end.

Lemma chain_ok_aux_prev_ok : forall exp_seq exp_prev c,
  chain_ok_aux exp_seq exp_prev c = true -> prev_ok exp_prev c.
Proof.
  intros exp_seq exp_prev c.
  induction c as [| r rest IH]; intros H; simpl in *.
  - exact I.
  - apply andb_true_iff in H. destruct H as [Hseq H].
    apply andb_true_iff in H. destruct H as [Hprev H].
    apply andb_true_iff in H. destruct H as [Hentry Hrec].
    apply (proj1 (digest_eqb_eq _ _)) in Hprev.
    split; [exact Hprev | apply IH; exact Hrec].
Qed.

Lemma chain_ok_aux_entry_ok : forall exp_seq exp_prev c,
  chain_ok_aux exp_seq exp_prev c = true -> entry_ok c.
Proof.
  intros exp_seq exp_prev c.
  induction c as [| r rest IH]; intros H; simpl in *.
  - exact I.
  - apply andb_true_iff in H. destruct H as [Hseq H].
    apply andb_true_iff in H. destruct H as [Hprev H].
    apply andb_true_iff in H. destruct H as [Hentry Hrec].
    apply (proj1 (digest_eqb_eq _ _)) in Hentry.
    split; [exact Hentry | apply IH; exact Hrec].
Qed.

(* SPEC UORW-PREV-001 -- predecessor digest continuity: every
   record's prev-hash is the previous record's entry-hash, genesis
   prev is 32 zero bytes, and every entry hash is the envelope hash
   of its own fields. *)
Theorem UORW_PREV_001 : forall c,
  chain_ok c = true -> prev_ok zero_digest c /\ entry_ok c.
Proof.
  intros c H. unfold chain_ok in H.
  split.
  - apply (chain_ok_aux_prev_ok 0 zero_digest c). exact H.
  - apply (chain_ok_aux_entry_ok 0 zero_digest c). exact H.
Qed.

(* A checked append preserves validity. *)
Lemma chain_ok_aux_snoc : forall exp_seq exp_prev c r,
  chain_ok_aux exp_seq exp_prev c = true ->
  rec_seq r = exp_seq + length c ->
  rec_prev r = last_entry exp_prev c ->
  rec_entry r =
  envelope_hash (rec_seq r) (rec_kind r) (rec_prev r) (rec_payload r) ->
  chain_ok_aux exp_seq exp_prev (c ++ [r]) = true.
Proof.
  intros exp_seq exp_prev c.
  induction c as [| x rest IH]; intros r Hok Hseq Hprev Hentry; simpl in *.
  - apply andb_true_iff. split.
    + apply andb_true_iff. split.
      * apply Nat.eqb_eq. rewrite Hseq. simpl. reflexivity.
      * apply (proj2 (digest_eqb_eq _ _)). exact Hprev.
    + apply andb_true_iff. split.
      * apply (proj2 (digest_eqb_eq _ _)). exact Hentry.
      * reflexivity.
  - apply andb_true_iff in Hok. destruct Hok as [Hseqx Hok].
    apply andb_true_iff in Hok. destruct Hok as [Hprevx Hok].
    apply andb_true_iff in Hok. destruct Hok as [Hentryx Hrec].
    apply andb_true_iff. split.
    + apply andb_true_iff. split.
      * exact Hseqx.
      * exact Hprevx.
    + apply andb_true_iff. split.
      * exact Hentryx.
      * apply IH; try exact Hrec.
        -- rewrite Hseq. simpl.
           rewrite Nat.add_succ_r. rewrite Nat.add_succ_l. reflexivity.
        -- exact Hprev.
        -- exact Hentry.
Qed.

Theorem append_preserves_validity : forall c r,
  chain_ok c = true ->
  rec_seq r = length c ->
  rec_prev r = chain_head c ->
  rec_entry r =
  envelope_hash (rec_seq r) (rec_kind r) (rec_prev r) (rec_payload r) ->
  chain_ok (append_record c r) = true.
Proof.
  intros c r Hok Hseq Hprev Hentry.
  unfold chain_ok, append_record in *.
  apply (chain_ok_aux_snoc 0 zero_digest c r); try exact Hok.
  - rewrite Hseq. simpl. reflexivity.
  - exact Hprev.
  - exact Hentry.
Qed.

(* ============================================================================
   6. Quarantine exclusion (worm/worm.janet quarantined? / object-kind)
   Paths are modelled as (directory components, extension with dot) --
   the same predicates as worm.janet, over the same 8 prefixes and 10
   sealable extensions.
   ============================================================================ *)

Definition Path : Type := (list string * string)%type.

Definition quarantined_prefixes : list (list string) :=
  [["orchestrator"; "shadow"; "worm"]; ["backend"; "bob"]; ["docs"];
   [".github"]; ["target"]; ["build"]; ["dist"]; [".git"]].

Fixpoint is_prefix (p l : list string) : bool :=
  match p with
  | [] => true
  | x :: p' =>
      match l with
      | [] => false
      | y :: l' => String.eqb x y && is_prefix p' l'
      end
  end.

Definition quarantined_b (p : Path) : bool :=
  existsb (fun pre => is_prefix pre (fst p)) quarantined_prefixes.

Definition sealable_exts : list string :=
  [".cljs"; ".coq"; ".v"; ".lean"; ".lisp"; ".forth"; ".fth";
   ".pl"; ".hs"; ".rb"].

Definition sealable_b (p : Path) : bool :=
  existsb (String.eqb (snd p)) sealable_exts.

Definition quarantined (p : Path) : Prop := quarantined_b p = true.
Definition sealable (p : Path) : Prop := sealable_b p = true.

(* collect-refs (worm.janet): only non-quarantined, sealable paths. *)
Definition collect_sealable (paths : list Path) : list Path :=
  filter (fun p => negb (quarantined_b p) && sealable_b p) paths.

(* SPEC UORW-QUAR-001 -- quarantine exclusion: no collected path is
   quarantined, and every collected path has a sealable extension. *)
Theorem UORW_QUAR_001 : forall paths p,
  In p (collect_sealable paths) -> ~ quarantined p /\ sealable p.
Proof.
  intros paths p Hin. unfold collect_sealable in Hin.
  apply (proj1 (filter_In _ paths p)) in Hin. destruct Hin as [_ Hf].
  apply andb_true_iff in Hf. destruct Hf as [Hq Hs].
  apply negb_true_iff in Hq. split.
  - unfold quarantined. intros Hc. rewrite Hq in Hc. discriminate.
  - unfold sealable. exact Hs.
Qed.

(* The 42 worm-injected files live under backend/bob/worm/meta-repos/
   and orchestrator/shadow/worm/meta-repos/ -- both quarantined, by
   computation over the recorded prefix table. *)
Lemma worm_backend_quarantined :
  quarantined (["backend"; "bob"; "worm"; "meta-repos"; "x"], ".lisp").
Proof. reflexivity. Qed.

Lemma worm_shadow_quarantined :
  quarantined (["orchestrator"; "shadow"; "worm"; "meta-repos"; "x"], ".lisp").
Proof. reflexivity. Qed.

(* ============================================================================
   7. Stage-to-stage lineage (pipeline.janet typed stage records)
   ============================================================================ *)

Record StageRecord : Type := mkStage {
  stage_name : string;
  stage_inputs : nat;
  stage_outputs : nat
}.

Definition compose_stages (s1 s2 : StageRecord) : option StageRecord :=
  if stage_outputs s1 =? stage_inputs s2
  then Some (mkStage (stage_name s2) (stage_inputs s1) (stage_outputs s2))
  else None.

(* SPEC UORW-LINEAGE-001 -- stage-to-stage artifact lineage: a stage
   consumes the previous stage's outputs by digest; a digest mismatch
   fails the composition, and a successful composition matches. *)
Theorem UORW_LINEAGE_001 : forall s1 s2,
  compose_stages s1 s2 = None -> stage_outputs s1 <> stage_inputs s2.
Proof.
  intros s1 s2 H. unfold compose_stages in H.
  destruct (stage_outputs s1 =? stage_inputs s2) eqn:E;
    [discriminate|].
  apply Nat.eqb_neq. exact E.
Qed.

Theorem lineage_compose_ok : forall s1 s2,
  compose_stages s1 s2 <> None -> stage_outputs s1 = stage_inputs s2.
Proof.
  intros s1 s2 H. unfold compose_stages in H.
  destruct (stage_outputs s1 =? stage_inputs s2) eqn:E.
  - apply Nat.eqb_eq. exact E.
  - exfalso. apply H. reflexivity.
Qed.

Fixpoint consecutive (stages : list StageRecord)
  : list (StageRecord * StageRecord) :=
  match stages with
  | [] => []
  | s :: rest =>
      match rest with
      | [] => []
      | t :: _ => (s, t) :: consecutive rest
      end
  end.

Definition pipeline_ok (stages : list StageRecord) : bool :=
  forallb (fun '(a, b) => stage_outputs a =? stage_inputs b)
          (consecutive stages).

Theorem lineage_pipeline_ok : forall stages a b,
  pipeline_ok stages = true -> In (a, b) (consecutive stages) ->
  stage_outputs a = stage_inputs b.
Proof.
  intros stages a b Hok Hin.
  unfold pipeline_ok in Hok.
  apply forallb_forall in Hok.
  specialize (Hok (a, b) Hin). simpl in Hok.
  apply Nat.eqb_eq. exact Hok.
Qed.

(* ============================================================================
   8. Genesis reconstruction / computational replay (uorw/replay.janet)
   UORW-GENESIS-001 and UORW-REPLAY-001 concern the ACTUAL state (Lisp
   machine, WASM memory, tensors, oracle verdicts) and are recorded as
   spec strings, UNVERIFIED-as-stated. Supporting lemmas below are
   about the abstract transition fold only.
   ============================================================================ *)

Definition UORW_GENESIS_001 : string :=
  "Genesis reconstruction correctness: from an EMPTY workspace with only the genesis objects and recorded transition records, replaying the transitions in order reproduces the committed final state, and the recomputed final state digest equals the committed state digest. UNVERIFIED-AS-STATED in Coq: supporting lemmas below are about the abstract transition fold only, not the actual Lisp/WASM/tensor/oracle state.".

Definition UORW_REPLAY_001 : string :=
  "Computational replay equivalence: replaying the recorded transitions from the genesis state yields a state equal (by the defined state equality) to the committed state. UNVERIFIED-AS-STATED in Coq: supporting lemmas below are about the abstract transition fold only.".

Definition replay_transitions (trans : nat -> nat -> nat) (genesis : nat)
           (inputs : list nat) : nat :=
  fold_left trans inputs genesis.

Lemma replay_app : forall trans s i1 i2,
  replay_transitions trans s (i1 ++ i2) =
  replay_transitions trans (replay_transitions trans s i1) i2.
Proof.
  intros trans s i1 i2. unfold replay_transitions. apply fold_left_app.
Qed.

Lemma replay_ext : forall trans1 trans2 s inputs,
  (forall s x, trans1 s x = trans2 s x) ->
  fold_left trans1 inputs s = fold_left trans2 inputs s.
Proof.
  intros trans1 trans2 s inputs Hext.
  induction inputs as [| x rest IH]; simpl.
  - reflexivity.
  - rewrite (Hext s x). apply IH. exact Hext.
Qed.

(* The hash-chain replay (uorw/replay.janet `replay`) and the
   computational replay (`computational-replay`) are distinct checks.
   The state digest of a chain is the toy hash of its entry hashes
   concatenated; the committed digest is compared against it. *)
Definition state_digest_of_chain (c : list UORWRecord) : Digest :=
  toy_hash (concat (map rec_entry c)).

Definition hash_replay_ok (c : list UORWRecord) : bool := chain_ok c.

Definition computational_replay_ok (c : list UORWRecord)
           (committed : Digest) : bool :=
  digest_eqb (state_digest_of_chain c) committed.

Definition genesis_rec : UORWRecord :=
  mkRec 0 0 zero_digest zero_digest
        (envelope_hash 0 0 zero_digest zero_digest).

(* SPEC UORW-REPLAY-002 -- hash-chain replay is not computational
   replay: there is a chain whose hashes verify (record integrity)
   but whose recomputed state digest differs from the committed one.
   Witness: the genesis chain with a wrong committed digest. (The
   recomputed state digest byte is 152, not 0, by computation.) *)
Theorem UORW_REPLAY_002 :
  exists c committed,
    hash_replay_ok c = true /\ computational_replay_ok c committed = false.
Proof.
  exists [genesis_rec], zero_digest.
  split; vm_compute; reflexivity.
Qed.

(* ============================================================================
   9. Receipt binding (proofs/formal/RECEIPT.md, UORW-ORACLE-002)
   A :kernel-verified verdict is assigned only when a receipt exists
   and all six binding checks verify. Measured status: no receipt
   exists yet (proofs/formal/RECEIPT.md), so the verdict is
   unreachable -- proved below as a computation.
   ============================================================================ *)

Record ReceiptChecks : Type := mkChecks {
  rc_prop : bool;
  rc_digest : bool;
  rc_toolchain : bool;
  rc_exit0 : bool;
  rc_axioms : bool;
  rc_receipt_hash : bool
}.

Definition receipt_binds (ch : ReceiptChecks) : bool :=
  rc_prop ch && rc_digest ch && rc_toolchain ch && rc_exit0 ch
  && rc_axioms ch && rc_receipt_hash ch.

Definition kernel_verified_assignable (receipt_present : bool)
           (ch : ReceiptChecks) : bool :=
  receipt_present && receipt_binds ch.

(* SPEC UORW-ORACLE-002 -- kernel-verified requires a receipt: the
   check returns true only when a receipt is present AND all six
   binding fields verify (in particular exit code 0 and a clean
   axiom list). *)
Theorem UORW_ORACLE_002 : forall rp ch,
  kernel_verified_assignable rp ch = true ->
  rp = true /\ rc_exit0 ch = true /\ rc_axioms ch = true.
Proof.
  intros rp ch H. unfold kernel_verified_assignable, receipt_binds in H.
  apply andb_true_iff in H. destruct H as [Hrp Hb].
  apply andb_true_iff in Hb. destruct Hb as [Hp Hb].
  apply andb_true_iff in Hb. destruct Hb as [Hd Hb].
  apply andb_true_iff in Hb. destruct Hb as [Ht Hb].
  apply andb_true_iff in Hb. destruct Hb as [He Hb].
  apply andb_true_iff in Hb. destruct Hb as [Ha Hrh].
  split; [exact Hrp | split; [exact He | exact Ha]].
Qed.

(* Measured fact: no receipt exists yet. *)
Definition receipt_exists : bool := false.

Theorem no_receipt_no_kernel_verified : forall ch,
  kernel_verified_assignable receipt_exists ch = false.
Proof.
  intros ch. reflexivity.
Qed.

(* ============================================================================
   SUMMARY -- spec identifiers in this file (as written; all
   UNVERIFIED-BY-KERNEL until coqc runs, see KERNEL_CHECKS.md):
   Proved as Theorems: UORW-APPEND-001, UORW-APPEND-002,
   UORW-PREV-001, UORW-QUAR-001, UORW-LINEAGE-001, UORW-REPLAY-002,
   UORW-ORACLE-002.
   Recorded as spec strings, UNVERIFIED-as-stated, with supporting
   lemmas: UORW-CANON-001 (encode_table_injective, conditional on
   u32_rt), UORW-CANON-002 (encode_table_roundtrip, conditional on
   u32_rt), UORW-CANON-003 (resolve_in, resolve_unique),
   UORW-GENESIS-001 (replay_app, replay_ext), UORW-REPLAY-001
   (replay_app, replay_ext).
   ============================================================================ *)
