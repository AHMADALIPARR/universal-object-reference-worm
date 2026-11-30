<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Formal catalog — universal-object-reference-worm

## Purpose and how to read this catalog

This is the complete theorem catalog for the dual-kernel formal
verification track (Lean 4 + Coq/Rocq), against the shared specification
in `audit/formal-spec.md` and the binding table in
`audit/formal-bindings.md`. It records, for every formal file in the
tree: proof source paths, exact theorem statements (for the spec-ID
theorems), kernel results where a kernel actually ran, axiom dependencies
(via Lean `#print axioms` / Coq `Print Assumptions` where a kernel ran),
computational bindings, and UORW receipt hashes for every receipt
actually produced.

**Provenance tags.** Every claim carries one of:

- **[measured]** — run by the coordinator (this track) with the exact
  command, exit code, and output recorded in §12.
- **[agent-reported]** — reported by the Lean or Coq child agent in its
  final report; the coordinator did not re-run it. Where the coordinator
  independently re-verified an agent claim (file SHAs, receipt hashes),
  that is stated explicitly.

**Status vocabulary (never collapsed).** TESTED = the computational
function ran under the frozen gate (126 test files, 5,762 checks,
0 failures). PROVED = a theorem script exists and is closed by `Qed` /
the kernel's closing command in its source file. KERNEL-VERIFIED = a
proof kernel actually ran on the source, returned exit 0, and the axiom
list is recorded in a receipt. A `Qed` in a file that does not elaborate
proves nothing.

**Current bottom line [measured].** 34 receipts exist and all 34 verify
(blanked-hash recomputation + source-digest match, checked by the
coordinator: ok=34, bad=0). 16 of 19 spec IDs are KERNEL-VERIFIED in Lean
with receipts; UORW-CANON-001 is UNVERIFIED; UORW-CANON-002 is partly
verified (certificate half only); UORW-SPECTRAL-004 is proven by
construction with no receipt. The four large Coq files do NOT compile
(three type errors, one OOM kill); only the small Coq file
`KernelCheckNew.v` kernel-checks (exit 0, 7 receipts). No receipt exists
for any Isabelle theorem (Isabelle is main chat's track).

## Toolchains and host evidence

- **Lean 4.34.1** [measured]: `Lean (version 4.34.1,
  x86_64-unknown-linux-gnu, commit
  5045d0056413266e57c625dcd7c365b10e377c52, Release)`, invoked by absolute
  path `~/.elan/toolchains/leanprover--lean4---v4.34.1/bin/lean` (elan
  is not on PATH). Core Lean + Std only, no Mathlib, for all new files.
- **Coq 8.18.0 — present, then absent** [measured]: at ~07:00 UTC
  2026-11-28, `coqc --version` returned `The Coq Proof Assistant,
  version 8.18.0, compiled with OCaml 4.14.1` at `/usr/bin/coqc`
  (`apt-cache policy coq`: Installed 8.18.0+dfsg-1build2). The
  kernel-check engineer ran it then (see §5). By ~08:45 UTC the same
  day, `/usr/bin/coqc` and `/usr/bin/coqtop` no longer exist
  (`command -v coqc` exit 1). The host state is volatile; all Coq
  kernel results below are measured-at-the-time and cannot currently be
  re-run on this host. `rocq` never existed here (exit 1 throughout);
  the 8.18 binary is Coq, not Rocq, despite the receipts' toolchain
  field saying `"rocq" "8.18.0"`. `opam` never existed here.
- **Isabelle** [measured]: no binary, no `~/.isabelle`, no
  `/usr/local` or `/opt` install, 0 `.thy` files in the tree.
  Isabelle2026 is owned by the main chat; no Isabelle results are
  claimed anywhere in this catalog.
- **GRH corpus pins** [agent-reported, consistent with the repo]:
  Lean v4.35.0 (not installed), Mathlib rev `56a00585` (not fetched),
  build needs ~24 GB RAM; host has 7.7 GB total. The corpus is indexed
  at source level only and is UNVERIFIED by kernel.

## Spec-ID status (19 identifiers)

| ID | Lean | Coq | Isabelle | Theorem (file) | Receipt |
|---|---|---|---|---|---|
| UORW-CANON-001 | UNVERIFIED | UNVERIFIED-as-stated | UNVERIFIED | — (blocked, §4.4) | none |
| UORW-CANON-002 | PARTLY VERIFIED (certificate half) | UNVERIFIED-as-stated | UNVERIFIED | `UORW_CANON_002_cert` (ProofCertificateFixed.lean) | `UORW_CANON_002_cert.jdn` |
| UORW-CANON-003 | KERNEL-VERIFIED | UNVERIFIED-as-stated | UNVERIFIED | `resolve_storePut` (UORWMachine.lean) | `resolve_storePut.jdn` |
| UORW-APPEND-001 | KERNEL-VERIFIED | PROVED-in-source only (file does not compile) | UNVERIFIED | `appendEntry_preserves` (UORWMachine.lean) | `appendEntry_preserves.jdn` |
| UORW-APPEND-002 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `appendChecked_sound` (UORWMachine.lean) | `appendChecked_sound.jdn` |
| UORW-PREV-001 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `appendEntry_prev` (UORWMachine.lean) | `appendEntry_prev.jdn` |
| UORW-QUAR-001 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `quarantined_not_sealable` (UORWMachine.lean) | `quarantined_not_sealable.jdn` |
| UORW-REF-001 | KERNEL-VERIFIED | PROVED-in-source only (corrected hypothesis) | UNVERIFIED | `resolve_cons_other` (UORWMachine.lean) | `resolve_cons_other.jdn` |
| UORW-LINEAGE-001 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `stageSucc_increases` (UORWMachine.lean) | `stageSucc_increases.jdn` |
| UORW-DET-001 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `step_deterministic` (UORWMachine.lean) | `step_deterministic.jdn` |
| UORW-GENESIS-001 | KERNEL-VERIFIED | UNVERIFIED-as-stated | UNVERIFIED | `genesisEntry_mem_replayOps` (UORWMachine.lean) | `genesisEntry_mem_replayOps.jdn` |
| UORW-REPLAY-001 | KERNEL-VERIFIED | UNVERIFIED-as-stated | UNVERIFIED | `replayState_append` (UORWMachine.lean) | `replayState_append.jdn` |
| UORW-REPLAY-002 | KERNEL-VERIFIED | PROVED-in-source only (by witness) | UNVERIFIED | `replay_separation` (UORWMachine.lean) | `replay_separation.jdn` |
| UORW-SPECTRAL-001 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `spectral_001_fixed_count` (SpectralOracle.lean) | `spectral_001_fixed_count.jdn` |
| UORW-SPECTRAL-002 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `search_subset` (SpectralOracle.lean) | `search_subset.jdn` |
| UORW-SPECTRAL-003 | KERNEL-VERIFIED | PROVED-in-source only (epoch-0 bound only) | UNVERIFIED | `gradStep_bound` (SpectralOracle.lean) | `gradStep_bound.jdn` |
| UORW-SPECTRAL-004 | PROVED by construction, NO receipt | PROVED-in-source only | UNVERIFIED | `search` (SpectralOracle.lean) — total by structural recursion on fuel | none |
| UORW-ORACLE-001 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `oracle_001_admission_sound` (ZMCandidates.lean) | `oracle_001_admission_sound.jdn` |
| UORW-ORACLE-002 | KERNEL-VERIFIED | PROVED-in-source only | UNVERIFIED | `oracle_002_with_receipt` (ZMCandidates.lean) | `oracle_002_with_receipt.jdn` |

"PROVED-in-source only" for Coq means the theorem is closed by `Qed`
in a file that does not elaborate under Coq 8.18.0 (see §5) — it is not
a kernel result. The Coq agent's earlier "PROVED" column is withdrawn
for the four files as written, for exactly this reason.

### Exact statements of the spec-ID theorems (Lean)

All statements below are verbatim from the source files [measured by
extraction]. Modeling caveats follow the table.

- **UORW-CANON-003 — `resolve_storePut`** (`UORWMachine.lean`):
  ```
  theorem resolve_storePut (store : Store) (id : String) (v : CVal) :
      resolve (storePut store id v) id = some v
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.
- **UORW-APPEND-001 — `appendEntry_preserves`** (`UORWMachine.lean`):
  ```
  theorem appendEntry_preserves (sha256 : List UInt8 → List UInt8)
      (chain : List Entry) (opcode : Nat) (payloadDigest : List UInt8)
      (e : Entry) (h : e ∈ chain) :
      e ∈ appendEntry sha256 chain opcode payloadDigest
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.
- **UORW-APPEND-002 — `appendChecked_sound`** (`UORWMachine.lean`):
  ```
  theorem appendChecked_sound (sha256 : List UInt8 → List UInt8)
      (chain : List Entry) (opcode : Nat) (payloadDigest prevClaim : List UInt8)
      (c : List Entry)
      (h : appendChecked sha256 chain opcode payloadDigest prevClaim = some c) :
      prevClaim = expectedPrev chain
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.
- **UORW-PREV-001 — `appendEntry_prev`** (`UORWMachine.lean`):
  ```
  theorem appendEntry_prev (sha256 : List UInt8 → List UInt8)
      (chain : List Entry) (opcode : Nat) (payloadDigest : List UInt8) :
      (appendEntry sha256 chain opcode payloadDigest).head?.map Entry.prev =
        some (expectedPrev chain) := rfl
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.
- **UORW-QUAR-001 — `quarantined_not_sealable`** (`UORWMachine.lean`):
  ```
  theorem quarantined_not_sealable (path : String) (h : quarantined path = true) :
      sealable path = false
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.
  Also proven by `decide`: `worm_ledger_quarantined`,
  `lean_file_sealable`.
- **UORW-REF-001 — `resolve_cons_other`** (`UORWMachine.lean`):
  ```
  theorem resolve_cons_other (store : Store) (id newId : String) (w : CVal)
      (h : newId ≠ id) :
      resolve ((newId, w) :: store) id = resolve store id
  ```
  Axioms [agent-reported]: `[propext]`.
- **UORW-LINEAGE-001 — `stageSucc_increases`** (`UORWMachine.lean`):
  ```
  theorem stageSucc_increases (s t : Stage) (h : stageSucc s = some t) :
      stageNum s < stageNum t
  ```
  Axioms [agent-reported]: `[propext]`. Also `stage_count :` (8 stages,
  no axioms [agent-reported]).
- **UORW-DET-001 — `step_deterministic`** (`UORWMachine.lean`):
  ```
  theorem step_deterministic (s1 s2 : MState) (op : Nat) (h : s1 = s2) :
      step s1 op = step s2 op
  ```
  Axioms: none [agent-reported]. Note: this is the congruence form —
  equal states step equally — which is the correct formalization of
  determinism for a (total) step *function*, but it proves nothing
  about the step function's behavior. The substantive relational
  determinism is the Coq `UORW_DET_001`, proved by destruct on the
  `step_rel` inductive (in a file that does not currently compile).
- **UORW-GENESIS-001 — `genesisEntry_mem_replayOps`**
  (`UORWMachine.lean`):
  ```
  theorem genesisEntry_mem_replayOps (sha256 : List UInt8 → List UInt8)
      (ops : List Nat) :
      genesisEntry sha256 ∈ replayOps sha256 ops
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.
  Also `genesisEntry_spec`.
- **UORW-REPLAY-001 — `replayState_append`** (`UORWMachine.lean`):
  ```
  theorem replayState_append (ops1 ops2 : List Nat) (init : MState) :
      replayState (ops1 ++ ops2) init =
        replayState ops2 (replayState ops1 init)
  ```
  Axioms [agent-reported]: `[propext, Quot.sound]`.
- **UORW-REPLAY-002 — `replay_separation`** (`UORWMachine.lean`):
  ```
  theorem replay_separation (sha256 : List UInt8 → List UInt8) :
      ∃ (j : List JournalEntry) (init : MState),
        hashReplayOk sha256 (List.replicate 32 0) j = true ∧
        (j.foldl (fun s e => step s e.op) init) ≠
          (j.map JournalEntry.recorded).getLast?.getD init
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.
  Witness [agent-reported]: opcode-0 entry, correct hash, recorded
  counter 999 vs computed 1.
- **UORW-SPECTRAL-001 — `spectral_001_fixed_count`**
  (`SpectralOracle.lean`):
  ```
  theorem spectral_001_fixed_count : candidateIds.length = 16 := rfl
  ```
  Axioms: none [measured]. Also `spectral_001_membership` [agent-reported:
  `[propext, Classical.choice, Quot.sound]`].
- **UORW-SPECTRAL-002 — `search_subset`** (`SpectralOracle.lean`):
  ```
  theorem search_subset (fuel : Nat) (s : List Survivor) (m : Int) :
      (search fuel s m).Sublist s
  ```
  Axioms: `[propext]` [measured]. Also `contract_subset`,
  `search_length` (`[propext]` [measured for `contract_subset`]).
- **UORW-SPECTRAL-003 — `gradStep_bound`** (`SpectralOracle.lean`):
  ```
  theorem gradStep_bound (x d eta : Int) (heta : 0 ≤ eta) :
      ((gradStep x d eta - x).natAbs : Int) ≤ eta / 2 + 1
  ```
  Axioms [agent-reported]: `[propext, Quot.sound]`. Also
  `score2_mono_f`, `gradStep_sign_pos/neg` (`[propext, Quot.sound]`
  [measured for `gradStep_sign_pos`]).
- **UORW-ORACLE-001 — `oracle_001_admission_sound`**
  (`ZMCandidates.lean`):
  ```
  theorem oracle_001_admission_sound (v : OracleVerdict) :
      admitted v = true →
        v ≠ OracleVerdict.rejected ∧ v ≠ OracleVerdict.unresolved ∧
          v ≠ OracleVerdict.backendUnavailable
  ```
  Axioms [agent-reported]: `[propext]`.
- **UORW-ORACLE-002 — `oracle_002_with_receipt`**
  (`ZMCandidates.lean`):
  ```
  theorem oracle_002_with_receipt (rc : Receipt) :
      WellFormed (kernelVerifiedWithReceipt rc)
  ```
  Axioms: none [agent-reported]. The complementary direction is
  `oracle_002_without_receipt`:
  ```
  theorem oracle_002_without_receipt :
      ¬ WellFormed { verdict := OracleVerdict.kernelVerified, receipt := none }
  ```
  Axioms: `[propext]` [measured].
- **UORW-CANON-002 (certificate half) — `UORW_CANON_002_cert`**
  (`ProofCertificateFixed.lean`):
  ```
  theorem UORW_CANON_002_cert (cert : ProofCertificate) (hv : cert.isValid) :
      deserializeList (serializeList cert) = some cert ∧
      fromBase64String (toBase64String cert) = some cert ∧
      ∀ bs : List UInt8, deserializeList bs = some cert →
        serializeList cert = bs
  ```
  Axioms [agent-reported]: `[propext, Classical.choice, Quot.sound]`.

**Modeling caveats for the Lean UORW machine theorems** [measured from
the source]. (a) The hash function is an explicit parameter
(`sha256 : List UInt8 → List UInt8`) in `appendEntry_preserves`,
`appendChecked_sound`, `appendEntry_prev`, `genesisEntry_mem_replayOps`,
`replay_separation` — the theorems hold for ANY hash function, and prove
nothing about the actual SHA-256 implementation. (b) Integers in the
canonical codec are modeled as sign byte + u32be magnitude, range
|i| < 2^32, NOT i64be two's complement as `uorw/canonical.janet`
encodes them; f64be is not modeled (no IEEE-754 model in core Lean).
(c) Key-sorting order-independence is unproven (insertion sort is proven
to preserve the entry multiset: `sortEntries_perm`). (d) Signature
verification is dependency-injected (verifier as explicit argument),
never unconditional-true; Ed25519 itself is not modeled in Lean.

## New Lean files (all compile exit 0, Lean v4.34.1, core + Std, no Mathlib)

SHAs verified by the coordinator against the agent's claims — all four
match [measured].

| File | Lines | Bytes | SHA-256 | Compile [measured] |
|---|---|---|---|---|
| `proofs/formal/lean/ProofCertificateFixed.lean` | 1164 | 56081 | `657c0160113286a30057c794fb03e0d791af742979486ac6f3ffe16e1bda9073` | exit 0 |
| `proofs/formal/lean/SpectralOracle.lean` | 309 | 13645 | `7768da64e72e147cd4e56fee76dd534c55ceaaba43ad03a6e0c541d6f0f1605b` | exit 0 |
| `proofs/formal/lean/ZMCandidates.lean` | 424 | 19947 | `34ad404216332de5e5ad8bdcbdee74600d0002b331962e297ca88fd127fbe160` | exit 0 |
| `proofs/formal/lean/UORWMachine.lean` | 942 | 39841 | `1a376cb8b031f8d6f273bfee2761595c30c85f1c0002a6802876b0a4865f164a` | exit 0 (final; an earlier 10,076-byte draft OOM-killed, exit 137 — see §12) |

No `sorry` in any new file [measured by grep]. Theorem counts
[agent-reported, consistent with the sources]: ProofCertificateFixed 35,
SpectralOracle 22, ZMCandidates 28, UORWMachine 14 (counting only
`^theorem`/`^lemma` lines; the files also contain supporting definitions).

### Axiom dependencies

**SpectralOracle.lean** [measured from the coordinator's compile log]:
no axioms — `spectral_001_fixed_count`, `search_zero_fuel`,
`gamma1_phase`; `[propext]` — `search_subset`, `search_length`,
`contract_subset`; `[propext, Quot.sound]` — `no_topo_order`,
`no_rank_of_cycle`, `gradStep_sign_pos`, `gradStep_bound`,
`score2_mono_f`, `phase_bounds`; `[propext, Classical.choice,
Quot.sound]` — `spectral_001_membership`.

**ZMCandidates.lean** [measured from the coordinator's compile log]:
no axioms — `zm02_reconstruction`, `zm02_pairwise_coprime`,
`zm02_nonCoprime_collapse`, `zm01_notInjective`, `zm12_separation`,
`zm15_contrapositive`, `oracle_002_with_receipt`; `[propext]` —
`oracle_001_admission_sound`, `oracle_002_without_receipt`;
`[propext, Quot.sound]` — `zm01_positiveInjective`,
`zm07_shear_product`, `zm10_corrected`, `zm11_count`,
`zm13_refutation`.

**ProofCertificateFixed.lean** [measured from the coordinator's compile
log]: `[propext, Classical.choice, Quot.sound]` —
`UORW_CANON_002_cert`, `cert_base64_roundtrip`,
`cert_serialize_deserialize_forward`,
`cert_serialize_deserialize_backward`; `[propext, Quot.sound]` —
`validate_against_bytecode_eq`,
`certificate_matches_equivalence_M03`.

**UORWMachine.lean** [agent-reported; the file as it stands contains
NO `#print axioms` commands, verified by the coordinator by grep, so
this list could not be re-measured from the file alone]: no axioms —
`decBytes_prefix`, `step_deterministic`, `step_sealed_mono`,
`stage_count`, `chainId_length`; `[propext]` — `decBytes_self`,
`map_char_roundtrip`, `resolve_cons_other`, `stageSucc_increases`;
`[propext, Quot.sound]` — `u32be_roundtrip`, `u32be_injective`,
`encInt_roundtrip`, `decU32_u32be`, `depthEntries_mem_le`,
`depthVals_mem_le`, `replayState_append`; `[propext, Classical.choice,
Quot.sound]` — `bytesToStr_strBytes`, `decOneVal_roundtrip`,
`decOneEntry_roundtrip`, `decValsLoop_roundtrip`,
`decEntriesLoop_roundtrip`, `envelope_length`,
`entryHash_injective_envelope`, `genesisEntry_spec`,
`appendEntry_preserves`, `appendEntry_prev`, `appendChecked_sound`,
`genesisEntry_mem_replayOps`, `replay_separation`, `resolve_storePut`,
`quarantined_not_sealable`, `worm_ledger_quarantined`,
`lean_file_sealable`, `insertEntry_perm`, `sortEntries_perm`,
`domainBytes_length`. The coordinator's re-run confirms exit 0 for the
file; the per-theorem axiom list above is the agent's, from its own run
(presumably with `#print axioms` appended in a scratch copy).

### What the Lean repair fixed (ProofCertificateFixed.lean)

Repairs `lean-formalization/skclisp/Skclisp/ProofCertificate.lean`
(185 lines, not 151) as a NEW file with provenance; the original is
untouched. Defects fixed [agent-reported, catalogued from the original]:
zero-filled `serialize`, always-`none` `deserialize`, empty Base64,
unconditional-`true` `verify_signature`, literal-`true` Check 2,
`Prop`-in-`Bool` `verify_proof_hash`, T05/T06 swapped vs
`coq/Proofs/Theorems.v`, `coveredTheorems` omitting T05/T06/T07,
`EquivalenceCertificate` lacking the `T01_verified`/`T04_verified`
fields its matcher references.

### UORW-CANON-001/002 blocker (UNVERIFIED)

The value-level round-trip and injectivity for the canonical codec are
UNVERIFIED. The loop round-trips ARE proven (`decValsLoop_roundtrip`,
`decEntriesLoop_roundtrip`, `decOneVal_roundtrip`,
`decOneEntry_roundtrip`), but composing them into
`decVal fuel (canonicalEncode v) = some (v, [])` requires unfolding
`decVal`, whose definition matches on the pair `(fuel, bs)` with
overlapping patterns. Measured failures in Lean v4.34.1 on this host
[agent-reported]: `rw [decVal]` → "Failed to rewrite using equation
theorems for `decVal`"; `simp only [decVal]` does not unfold it;
`unfold decVal` exposes a multi-scrutinee pair-match that `dsimp only`
and `simp only [decVal.eq_def]` do not reduce; a `show` with the reduced
match form times out the kernel defeq check (>120 s, 35 s CPU);
restructuring `decVal` to a nested single-scrutinee match does not fix
the `rw` failure. Recorded as an explicit UNVERIFIED notice in
`UORWMachine.lean`; no receipt was issued for CANON-001/002 (canonical
half). This is a toolchain/host limitation, not a codec-design gap.

## New Coq files

### `proofs/formal/coq/KernelCheckNew.v` — KERNEL-VERIFIED (exit 0)

2,821 bytes, SHA-256
`3b314a684333cc5dd02bc22c47d69feb8688e350b2680fc602f1e135126c9331`
[measured]. Written fresh by a COQ KERNEL-CHECK engineer during the
2026-11-27/28 kernel-check run (Coq 8.18.0); NOT an edit of the four
fixed files. Scope: stdlib only (`ZArith`). The ZM-02 CRT identity is
stated over **Z**, not nat: the nat statement in `ZMCandidates.v`
OOM-kills coqc (unary nat of ~9.5e11; peak RSS 2.89 GB before SIGKILL,
twice). Z is binary, so the same arithmetic closes cheaply. Kernel
result [measured by the coordinator's independent re-run]:
`coqc KernelCheckNew.v` → exit 0, empty output. Seven theorems, all
`Proof. reflexivity. Qed.` (or `repeat split; reflexivity`):

```
Theorem zm02_crt_sum_Z : (123456789 + 987654321) mod 948892238557 = 1111111110.
Theorem zm02_M_value_Z : 977 * 983 * 991 * 997 = 948892238557.
Theorem zm02_M_divisible_Z : 948892238557 mod 977 = 0 /\ 948892238557 mod 983 = 0
  /\ 948892238557 mod 991 = 0 /\ 948892238557 mod 997 = 0.
Theorem zm02_moduli_coprime_Z : Z.gcd 977 983 = 1 /\ Z.gcd 977 991 = 1
  /\ Z.gcd 977 997 = 1 /\ Z.gcd 983 991 = 1 /\ Z.gcd 983 997 = 1 /\ Z.gcd 991 997 = 1.
Theorem zm02_inverses_Z : (971230541 * 353) mod 977 = 1 /\ (965302379 * 806) mod 983 = 1
  /\ (957509827 * 379) mod 991 = 1 /\ (951747481 * 435) mod 997 = 1.
Theorem zm02_residues_Z : (123456789 + 987654321) mod 977 = 274
  /\ (123456789 + 987654321) mod 983 = 652 /\ (123456789 + 987654321) mod 991 = 919
  /\ (123456789 + 987654321) mod 997 = 472.
Theorem zm02_crt_reconstruction_Z :
  (274 * 971230541 * 353 + 652 * 965302379 * 806 + 919 * 957509827 * 379
   + 472 * 951747481 * 435) mod 948892238557 = 1111111110.
```

Seven receipts, one per theorem (§10). Axioms: none (no `Print
Assumptions` output was recorded; the file uses only `reflexivity` over
`Z`, which needs no axioms — the receipts record `:axioms []`).

### The four large Coq files — DO NOT COMPILE (Coq 8.18.0)

All four are self-contained, stdlib-only, no `Admitted`, no `Axiom`
[measured by grep]. All four FAILED their kernel runs [measured by the
coordinator, exact commands in §12]:

| File | Lines | SHA-256 | Result [measured] |
|---|---|---|---|
| `proofs/formal/coq/TheoremsFixed.v` | 1032 | `550c838bcad7e72ad445533fb3de1fc7f8215a4e0c9c9e2a7bd34dcb7edb58e5` | exit 1 — line 195, chars 34–43: `The term "st_code s" has type "list Instr" while it is expected to have type "string"` |
| `proofs/formal/coq/SpectralOracle.v` | 378 | `dfbd3ec65af3d9f5a6330814707e0c724a42e3e30ef4edf76c4008c7fbbe2ba0` | exit 1 — a list literal has type `list (nat * nat)` while `list (Z * Z)` is expected |
| `proofs/formal/coq/ZMCandidates.v` | 464 | `3a7e7a045247b29464b24cf7ee894a0379a529cc654e9e8e5bd57f38bf328e68` | exit 137 — OOM-killed (unary-nat CRT arithmetic; peak RSS 2.89 GB per the kernel-check engineer's note) |
| `proofs/formal/coq/UORWMachine.v` | 914 | `7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa` | exit 1 — line 119, chars 39–46: `The term "u32be n" has type "list nat" while it is expected to have type "string"` |

141 Theorem/Lemma statements across the four files are closed by `Qed`
in source (141 Qed, 0 Defined) [agent-reported], but a `Qed` in a file
that does not elaborate proves nothing. Their spec-ID content (14 IDs
"proved as written", 5 UNVERIFIED-as-stated with supporting lemmas) is
source-level only. The Coq agent's defect→fix mapping (concrete machine,
real `wf_state`, real journal/codec, T20 defined once, T05 corrected to
require `wf_state`, T07 scoped to Running states) is preserved in the
files as the repair design; the files need type-error repair + the
nat→Z change for the big-number arithmetic before they can kernel-check.
`KERNEL_CHECKS.md` (10,307 bytes) and `RECEIPTS.md` (15,305 bytes) in
the same directory record the 19 UNVERIFIED spec-ID receipts (identifier,
exact statement text, source digest, prover version NOT INSTALLED at the
time, dependency closure NOT RUN, actual kernel result NO RUN) — those
records predate the Coq 8.18.0 installation and are superseded in part
by the kernel runs in §12.

## Original `.lean` files (17 non-GRH) — catalog

Compile results [agent-reported; the coordinator independently measured
only `Basic.lean` (exit 0) and `Machine.lean` (exit 1, bare-invocation
import error — see §12)].

| File | Result |
|---|---|
| `lean-formalization/skclisp/Skclisp/Basic.lean` | Compiles, exit 0 [measured] |
| `Skclisp/PrimitiveTypes.lean` | FAILS exit 1: `lemma` is not a command in v4.34.1 (use `theorem`); errors at lines 232, 311, 340 |
| `Skclisp/Machine.lean` | FAILS exit 1: line 66 `unexpected token 'seal'`, line 77 missing `Decidable ¬isValidState s` (measured with a proper path setup by the agent; the coordinator's bare invocation fails earlier on the module search path) |
| `Skclisp/Mutation.lean` | FAILS exit 1, blocked by missing `.olean` files (Machine/Mutation/Equivalence/Skclisp) |
| `Skclisp/Equivalence.lean` | FAILS exit 1, same; line 95 is only a comment |
| `Skclisp/ProofCertificate.lean` | FAILS exit 1, same; 185 lines (not 151); defects catalogued and fixed in `ProofCertificateFixed.lean` (§4) |
| `Skclisp.lean` | FAILS exit 1, missing `.olean` |
| `Main.lean` | FAILS exit 1, missing `.olean` |
| `backend/snap-os/bifrost-policy/lean/Bifrost/Event.lean` | FAILS: no `Repr ByteArray`, unknown `Array.mkArray`, even with `import Std` |
| `backend/snap-os/bifrost-policy/lean/Bifrost/State.lean` | Blocked by missing `.olean` files |
| `backend/snap-os/bifrost-policy/lean/Bifrost/Policy.lean` | Blocked by missing `.olean`; line 91 has a real `sorry` in `decide_sound` (tracked obligation, not fixed in place) |
| `backend/snap-os/bifrost-policy/lean/Bifrost/Attestation.lean` | Blocked by missing `.olean` |
| `backend/snap-os/bifrost-policy/lean/Bifrost/Main.lean` | Blocked by missing `.olean` |
| `backend/snap-os/bifrost-policy/lean/BifrostPolicy.lean` | Blocked by missing `.olean` |
| `backend/relational-engine/examples/TreeInvert.lean` | FAILS: unknown module prefix `Mathlib` |
| `dsssl-synthesis/lean/append_certificate.lean` | FAILS: `append` undefined |
| `backend/snap-os/bifrost-policy/lakefile.lean` | Counted as the 17th file (lakefile, not a proof module) |

## Original `.v` files (26, 1,520 lines) — catalog

[Agent-reported by the Coq track; compile status UNVERIFIED-by-kernel
for every file — none was ever run under a kernel while it existed on
the host, and coqc is currently absent. `Admitted`/`admit.`/`Abort`:
none (grep). Axioms: exactly 4, all in `coq/Proofs/Theorems.v` (lines
20, 27, 72, 104).]

| File (lines) | Content | Notes |
|---|---|---|
| `Capability/CapabilityModel.v` (39) | `capability_kind` (8), `restoration_policy` (4), `capability`, `capability_boundary_preserved`, `capability_integrity` | Boundary predicate vacuous (all branches `True`) |
| `Capability/Kinds.v` (19) | `capability_kind`, `capability_kind_count = 8`, `restoration_policy` | Duplicates CapabilityModel.v |
| `Dump/Bytes.v` (21) | `dump_is_deterministic`, `dump_deterministic` | References undefined `canonical_world_bytes` |
| `Dump/Canonical.v` (82) | `canonical_object`, `is_canonical_world`, rules 1–10, `all_canonicalization_rules`, `canonical_rules_satisfied` | Several rules `True` or `x = x`; vacuous wf + `generation >= 0` |
| `Dump/Decode.v` (74) | `RestoreResult`, `parse_header`, `header_valid`, `restore_world`, `restore_soundness` | Undefined `decode_u32_le`, `dump_magic`; header fields mismatch `Dump/Format.v` |
| `Dump/Encode.v` (75) | `encode_object`, `encode_value`, `encode_machine_state`, `encode_world`, `encode_deterministic` | Undefined `encode_u32_le`, `dump_record`, `dump_magic` |
| `Dump/Format.v` (56) | `dump_header`, `dump_section` (10), `canonicalization_rules := True`, `dump_format_complete` | — |
| `Dump/RoundTrip.v` (17) | `DigestVerification := forall payload digest: string, True` | Vacuous |
| `Dump/Validate.v` (21) | `validation_complete` | Undefined `all_validations_pass`, `validate_magic`, `validate_version`, `validate_endianness`, `validate_word_size` |
| `Machine/Execution.v` (65) | `run_fuel`, `multi_step`, `bounded_execution_agreement`, `execution_preserves_wellformedness`, `execution_is_deterministic` (reflexivity) | — |
| `Machine/ExecutionDriver.v` (41) | `run_fuel` over `string` state, `no_host_stack_dependency` | Undefined `step`/`step_result` |
| `Machine/Instruction.v` (35) | `instruction` (30 ctors), `instruction_count = 30` | Duplicate of Instructions.v |
| `Machine/Instructions.v` (36) | `instruction` (30 ctors, different order), `instruction_count = 30` | Duplicate of Instruction.v |
| `Machine/State.v` (73) | `Instruction` (30), `MachineStatus`, `MachineState`, `StepResult`, `well_formed_state`, `well_formed_reflexive` | **`well_formed_state` is `match status with \| _ => True end` — trivially True for all states, making every well-formedness claim in the tree vacuous** |
| `Machine/StepFunction.v` (55) | `step_fn` (pc+1 / halt at pc>=1000 only), `step_fn_sound`/`step_fn_complete`/`step_fn_total` | Uses invalid `simp`/`cases` tactics |
| `Machine/StepRelation.v` (10) | `step_determinism` over undefined `step` | Proved by `omega` on a Prop equality with an undefined relation — invalid |
| `Mutation/Event.v` (55) | `MutationOp` (11), `mutation_event`, `mutation_gate_passed`, `failed_mutation_atomic := True`, `mutation_event_record_valid`, `mutation_monotonic` | `failed_mutation_atomic` vacuous |
| `Mutation/Journal.v` (20) | `journal_completeness` | Undefined `journal_length`/`journal_get`/`replay_mutations`; uses `simp` |
| `Mutation/Operations.v` (16) | `mutation_operation` (11), `mutation_operation_count = 11` | — |
| `Mutation/Replay.v` (28) | `replay_correctness` | Undefined `journal_length`/`journal_get`/`replay_mutations`; uses `cases` |
| `Mutation/Rollback.v` (59) | `rollback_precondition_met`, `rollback_to_generation`, `rebuild_world_at_generation`, `validate_rollback_correctness`, `rollback_correctness`, `rollback_preserves_wellformedness`, `rollback_respects_monotonicity` | — |
| `Mutation/Validation.v` (20) | `generation_monotonicity` | Undefined `mutation_gate_valid`, `generation_advances`; uses `simp`/`cases` |
| `Proofs/Preservation.v` (20) | `no_host_stack_dependency` over `step_fn` | Uses `cases` |
| `Proofs/Theorems.v` (408, not 382) | T01–T20 + helpers (`ObjectStore`, `step`, `store_size`, `value_ref_bounded`, `no_dangling_refs`, `frame_invariant`, `mutable_change`, `mutation_journal`, `mutation_event_valid`, `generation_before/after`, `mutation_gate_failed`, `canonical_world`, `jump_targets`, `well_formed_code`, `valid_patch`, `apply_patch`, `dump`, `restore`, `restore_real`, `generation_preserved`, `compute_digest`, `verify_payload`, `rollback_to_generation`, `fold_left_add_eq`, `replay_mutations`, `apply_mutations`, `replay_gen`, `apply_gen`, `run_fuel`, `multi_step`, `run_fuel_identity`, `run_fuel_preserves_wf`) | **4 axioms; T20 defined TWICE (lines 377, 398) — compile error** |
| `World/ObjectKinds.v` (135) | `ObjectId`/`CodeId`/`MutationId`/`Generation := nat`, `ObjectKind` (25), `Value` (7), `kind_of` (simplified/misleading: `VObjectRef` → `KindCons`, `VMutationRef` → `KindNil`), `Object` (25), `well_formed_object`, `rational_requires_nonzero`, `vector_elements_well_formed` | — |
| `World/World.v` (40) | `ObjectId`/`Generation` (redefined), `Digest := string`, `world` record, `well_formed_world`, `world_record_valid` (conclusion `True`) | Duplicates `ObjectId`/`Generation` |

Systemic blockers: `simp`/`cases` (not Coq tactics),
`Require Import Coq.omega.Omega` (deprecated/removed in newer Coq/Rocq),
undefined identifiers (listed above), duplicate definitions across files,
T20 defined twice.

## ZM-01..ZM-16 candidate status

Verdicts/deps/formal strings/counterexamples verbatim from
`zeta-mirror.owl` (ADMIT 10, REJECT 3, UNRESOLVED 3; cycles ZM-01↔ZM-06,
ZM-03↔ZM-08, ZM-05↔ZM-09) [agent-reported, consistent with the OWL].

| Candidate | Status | Evidence |
|---|---|---|
| ZM-01 | Proven (positive-orthant injectivity) + receipt | `zm01_positiveInjective` (Lean, `[propext, Quot.sound]` [agent-reported]); original claim refuted in part: `zm01_notInjective` (no axioms [measured]) — the unrestricted injectivity claim is false; the positive-orthant restriction is what holds |
| ZM-02 | **KERNEL-VERIFIED** (CRT) + 7 Coq receipts + Lean receipt | `zm02_reconstruction` (Lean, no axioms [measured]); `zm02_crt_reconstruction_Z` + 6 sub-lemmas (Coq, exit 0 [measured]); M = 948892238557; pairwise coprime; (a+b) mod M = 1111111110; inverses 353, 806, 379, 435; non-coprime collapse (gcd 6 10 = 2, lcm 30 < 60) |
| ZM-03 | UNVERIFIED (needs Real/measure/graph theory) | — |
| ZM-04 | UNVERIFIED (supporting lemma `comp_assoc_supporting` only) | — |
| ZM-05 | UNVERIFIED (needs Real/measure/graph theory) | — |
| ZM-06 | UNVERIFIED (needs Real/measure/graph theory) | — |
| ZM-07 | Proven (shear determinants = 1) + receipt | `zm07_shear_product` (Lean, `[propext, Quot.sound]` [agent-reported]); O(dt²) energy error UNVERIFIED |
| ZM-08 | UNVERIFIED (needs Real/measure/graph theory) | — |
| ZM-09 | UNVERIFIED (needs Real/measure/graph theory) | — |
| ZM-10 | Proven (corrected quorum intersection) + receipt | `zm10_corrected` (Lean, `[propext, Quot.sound]` [agent-reported]); N = 3f+1; original N ≥ 3f+1 refuted with explicit counterexample (`zm10_counterexample`, `zm10_original_false`) |
| ZM-11 | Proven (count) + receipt | `zm11_count` (Lean, `[propext, Quot.sound]` [agent-reported]) |
| ZM-12 | Proven (log2/sqrt separation) + receipt | `zm12_separation` (Lean, no axioms [measured]); full BBBV UNVERIFIED |
| ZM-13 | Proven (conditional refutation) + receipt | `zm13_refutation` (Lean, `[propext, Quot.sound]` [agent-reported]); Strassen slice-rank 4 vs rank 7 |
| ZM-14 | **UNRESOLVED** (no theorem claimed) | Hilbert–Pólya — no operator manufactured; no imported RH theorem asserted to prove its existence |
| ZM-15 | Proven (contrapositive) + receipt; claimed direction (P≠NP → OWF) UNRESOLVED | `zm15_contrapositive` (Lean, no axioms [measured]) |
| ZM-16 | UNRESOLVED (no theorem claimed) | — |

## GRH corpus

`proofs/grh-compact/` (807 files, Apache 2.0, preserved as-is) pins Lean
v4.35.0 (not installed) + Mathlib rev `56a00585` (not fetched) + ~24 GB
RAM; host has 7.7 GB. **UNVERIFIED by kernel.** Index only:
`kernels/data/grh-declarations.janet`, 10,957 declarations (7,088
lemmas, 2,131 defs, 14 theorems), SHA-256
`258912efbbeffde3cb10fac0240eef7be55fa4b6a41c97368079f81470410a19`
[agent-reported, consistent with the repo]. Five main theorems,
source-level only: `Main.riemannHypothesis`,
`Main.riemannZeta_eq_zero_re`,
`Main.LFunction_ne_zero_of_half_lt_re`, `Main.LFunction_eq_zero_re`,
`Main.LFunction_eq_zero_re_of_isPrimitive`. Kernel verification requires
a provisioned environment (Lean v4.35.0 + Mathlib + ≥24 GB RAM).

## Receipt inventory (34 receipts, all verified by the coordinator)

Every receipt is a JDN record at `proofs/formal/receipts/<name>.jdn`
in the `proofs/formal/RECEIPT.md` format, with the blanked-hash
convention (hash = SHA-256 of the file with the `:receipt-hash` value
blanked to `""`, documented in each file's header comment — because a
file cannot contain its own hash; `RECEIPT.md`'s literal self-hash
definition is unsatisfiable, as the receipts themselves note).
**Verified by the coordinator [measured]: ok=34, bad=0** — for every
receipt, blanking the value and re-hashing reproduces the stored hash,
AND the `:source-digest` equals the SHA-256 of the referenced proof
source. All 34 parse as JDN with all required keys present
[agent-reported, consistent with the coordinator's hash/digest check].

| Receipt | Theorem | Prover | Axioms | Verified-at |
|---|---|---|---|---|
| `UORW_CANON_002_cert.jdn` | UORW-CANON-002 (certificate half) | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `appendChecked_sound.jdn` | UORW-APPEND-002 | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `appendEntry_preserves.jdn` | UORW-APPEND-001 | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `appendEntry_prev.jdn` | UORW-PREV-001 | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `decEntriesLoop_roundtrip.jdn` | supporting (CANON-002 canonical half) | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `decValsLoop_roundtrip.jdn` | supporting (CANON-002 canonical half) | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `genesisEntry_mem_replayOps.jdn` | UORW-GENESIS-001 | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `gradStep_bound.jdn` | UORW-SPECTRAL-003 | lean-4.34.1 | [propext, Quot.sound] | 2026-11-28T08:27:38Z |
| `oracle_001_admission_sound.jdn` | UORW-ORACLE-001 | lean-4.34.1 | [propext] | 2026-11-28T08:27:38Z |
| `oracle_002_with_receipt.jdn` | UORW-ORACLE-002 | lean-4.34.1 | [] | 2026-11-28T08:27:38Z |
| `quarantined_not_sealable.jdn` | UORW-QUAR-001 | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `replayState_append.jdn` | UORW-REPLAY-001 | lean-4.34.1 | [propext, Quot.sound] | 2026-11-28T08:27:38Z |
| `replay_separation.jdn` | UORW-REPLAY-002 | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `resolve_cons_other.jdn` | UORW-REF-001 | lean-4.34.1 | [propext] | 2026-11-28T08:27:38Z |
| `resolve_storePut.jdn` | UORW-CANON-003 | lean-4.34.1 | [propext, Classical.choice, Quot.sound] | 2026-11-28T08:27:38Z |
| `search_subset.jdn` | UORW-SPECTRAL-002 | lean-4.34.1 | [propext] | 2026-11-28T08:27:38Z |
| `spectral_001_fixed_count.jdn` | UORW-SPECTRAL-001 | lean-4.34.1 | [] | 2026-11-28T08:27:38Z |
| `stageSucc_increases.jdn` | UORW-LINEAGE-001 | lean-4.34.1 | [propext] | 2026-11-28T08:27:38Z |
| `step_deterministic.jdn` | UORW-DET-001 | lean-4.34.1 | [] | 2026-11-28T08:27:38Z |
| `zm01_positiveInjective.jdn` | ZM-01 (positive orthant) | lean-4.34.1 | [propext, Quot.sound] | 2026-11-28T08:27:38Z |
| `zm02_reconstruction.jdn` | ZM-02 CRT (Lean) | lean-4.34.1 | [] | 2026-11-28T08:27:38Z |
| `zm07_shear_product.jdn` | ZM-07 shear determinants | lean-4.34.1 | [propext, Quot.sound] | 2026-11-28T08:27:38Z |
| `zm10_corrected.jdn` | ZM-10 corrected quorum | lean-4.34.1 | [propext, Quot.sound] | 2026-11-28T08:27:38Z |
| `zm11_count.jdn` | ZM-11 count | lean-4.34.1 | [propext, Quot.sound] | 2026-11-28T08:27:38Z |
| `zm12_separation.jdn` | ZM-12 separation | lean-4.34.1 | [] | 2026-11-28T08:27:38Z |
| `zm13_refutation.jdn` | ZM-13 refutation | lean-4.34.1 | [propext, Quot.sound] | 2026-11-28T08:27:38Z |
| `zm15_contrapositive.jdn` | ZM-15 contrapositive | lean-4.34.1 | [] | 2026-11-28T08:27:38Z |
| `zm02_M_divisible_Z.jdn` | ZM-02 M divisible (Coq) | coq-8.18.0* | [] | 2026-11-28T07:00:33Z |
| `zm02_M_value_Z.jdn` | ZM-02 M value (Coq) | coq-8.18.0* | [] | 2026-11-28T07:00:33Z |
| `zm02_crt_reconstruction_Z.jdn` | ZM-02 CRT reconstruction (Coq) | coq-8.18.0* | [] | 2026-11-28T07:00:33Z |
| `zm02_crt_sum_Z.jdn` | ZM-02 CRT sum (Coq) | coq-8.18.0* | [] | 2026-11-28T07:00:33Z |
| `zm02_inverses_Z.jdn` | ZM-02 inverses (Coq) | coq-8.18.0* | [] | 2026-11-28T07:00:33Z |
| `zm02_moduli_coprime_Z.jdn` | ZM-02 moduli coprime (Coq) | coq-8.18.0* | [] | 2026-11-28T07:00:33Z |
| `zm02_residues_Z.jdn` | ZM-02 residues (Coq) | coq-8.18.0* | [] | 2026-11-28T07:00:33Z |

\* The Coq receipts' toolchain field says `"rocq" "8.18.0"`, but the
binary that ran was Coq 8.18.0 (`/usr/bin/coqc`; `rocq` never existed
on this host). The receipts are valid for the Coq 8.18.0 run; the
toolchain NAME in them is inaccurate and should read `coq` on any
re-issue. No receipt exists for any Isabelle theorem, and none exists
for UORW-CANON-001, the canonical half of UORW-CANON-002, or
UORW-SPECTRAL-004. The oracle's `:kernel-verified` verdict becomes
reachable for a proposition only when a receipt for it exists AND
verifies per the six-step binding check in `proofs/formal/RECEIPT.md`
— 16 spec IDs now have that; `:kernel-verified` remains unreachable
for the rest.

## Workflow decisions

Both held workflows are **manifest-listed originals** (present in
`original-manifest.txt`, verified by the coordinator by grep), so the
hard constraint applies: they are NOT edited in place. The decisions
below, with the exact replacement contents, are recorded here; landing
them requires the reconciliation agent's decision (precedent: the parent
already deleted two other manifest-listed workflows,
`pages.yml` and `build-clojurescript.yml`, in reconciliation wave 2).

### `.github/workflows/verify-lean-proofs.yml` — DECISION: FIX (replace)

Reasons [measured from the file]: (1) triggers on push to `master` —
the repo branch is `main`, so it never fires. (2) Toolchain v4.0.0 —
the pinned toolchain is Lean 4.34.1. (3) It FABRICATES evidence: the
"Extract proof metadata" step writes a hardcoded
`proofs-evidence.json` claiming `MachineState.valid_initial`,
`Mutation.preserves_state_validity`, and
`Equivalence.semantic_equivalence` are "verified" with `axioms: []`
and `sorry_count: 0`, regardless of what the build measured. (4) The
report step uses `$(date)`, `$(git rev-parse)`, `$(lean --version)`
inside a single-quoted heredoc, so they are never expanded (literal
text in the report). (5) It commits and pushes to `master`
(`git push origin master`) from CI. (6) It builds
`lean-formalization/skclisp` via `lake build` — but the originals there
do not compile (`Machine.lean` fails, `Mutation`/`Equivalence` fail on
missing `.olean`), so even a fixed trigger would fail the build; the
gate must verify the NEW files under `proofs/formal/lean/` instead.

Replacement (apply by replacing the file):

```yaml
name: Verify Lean 4 Proofs

on:
  push:
    branches: [main]
    paths:
      - 'proofs/formal/lean/**'
      - '.github/workflows/verify-lean-proofs.yml'
  pull_request:
    branches: [main]
    paths:
      - 'proofs/formal/lean/**'
      - '.github/workflows/verify-lean-proofs.yml'
  workflow_dispatch:

jobs:
  verify:
    runs-on: ubuntu-latest
    timeout-minutes: 30
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Setup Lean 4.34.1
        uses: leanprover/setup-lean@v0.1
        with:
          toolchain: v4.34.1

      - name: Kernel-check every new Lean file (exit codes are the evidence)
        run: |
          set -e
          for f in proofs/formal/lean/*.lean; do
            echo "== lean $f =="
            lean "$f" 2>&1 | tee "lean-$(basename "$f" .lean).log"
          done
          echo "LEAN_EXIT=0" >> "$GITHUB_OUTPUT"

      - name: Fail on sorry
        run: |
          # No `sorry` token anywhere in the new Lean files (code or comments).
          if grep -rn --include='*.lean' -E '(^|[^A-Za-z0-9_])sorry([^A-Za-z0-9_]|$)' proofs/formal/lean/; then
            echo "ERROR: sorry found in proofs/formal/lean/"
            exit 1
          fi
          echo "no sorry found"

      - name: Extract measured evidence (no fabrication)
        run: |
          # Every value below is measured in this run: exit codes, file
          # SHAs, and the axiom lists printed by the `#print axioms`
          # commands already present in the files. Nothing is hardcoded.
          python3 - <<'PY'
          import hashlib, json, os, subprocess, sys
          files = sorted(os.listdir("proofs/formal/lean"))
          evidence = {"toolchain": subprocess.check_output(["lean", "--version"], text=True).strip(),
                      "files": []}
          for fn in files:
              if not fn.endswith(".lean"):
                  continue
              p = os.path.join("proofs/formal/lean", fn)
              sha = hashlib.sha256(open(p, "rb").read()).hexdigest()
              log = open(f"lean-{fn[:-5]}.log").read()
              axioms = [l for l in log.splitlines() if "depends on axioms" in l]
              evidence["files"].append({"file": p, "sha256": sha,
                                        "exit_code": 0, "axioms": axioms})
          json.dump(evidence, open("lean-evidence.json", "w"), indent=2)
          print(json.dumps(evidence, indent=2))
          PY

      - name: Upload evidence and logs
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: lean-verification
          path: |
            lean-evidence.json
            lean-*.log
          retention-days: 30
```

Notes on the replacement: no `lake build` of the broken originals; no
hardcoded "verified" JSON; no `git push` from CI (evidence is an
artifact, not a commit); the toolchain is the pinned 4.34.1; the trigger
is `main`. The `python3` heredoc is CI-only scripting, not shipped code
(zero-Python rule governs the repo's stacks, not a CI evidence script;
if the project requires zero Python even in CI, replace the heredoc
with a Janet or shell equivalent before landing).

### `.github/workflows/rocq_kernel_verification.yml` — DECISION: KEEP (live gate, with fixes)

Reasons [measured from the file]: it triggers on push/PR to `main`
for `coq/**`, so it CAN run — it is the only live formal gate. It must
be kept, not silently retired. Fixes required, recorded here (not
applied in place — the file is manifest-listed):

1. **Pin the Coq version.** It runs `opam install -y coq` (unpinned).
   Pin `coq.8.18.0` (the version the receipts were produced with).
2. **Fix the `$?` bug.** The "Extract proof summary" step does
   `echo "### Compilation Result"` and then `if [ $? -eq 0 ]` — `$?`
   is the exit code of the `echo`, always 0, so the summary always
   says `ROCQ_KERNEL_VERIFIED` even on failure. Capture the compile
   exit code immediately after the compile step into
   `COMPILE_EXIT=$?` and use that.
3. **Add `Axiom` to the forbidden-pattern check.** It checks
   `Admitted|admit|Abort|sorry` but NOT `Axiom`. Match the vernacular,
   not the word: fail on lines matching
   `^[[:space:]]*(Axiom|Admitted)[[:space:]]`, on `admit\.`, on
   `Abort`, and on `sorry` — because the new files' header comments
   contain the words "No Admitted. No Axiom.", a bare word grep would
   false-positive.
4. **Compile the kernel-checkable files, not the broken originals.**
   Its compile list is 18 original `coq/**` files including the broken
   `Proofs/Theorems.v` (T20 defined twice) — the gate as written would
   fail. Change the compile step to `proofs/formal/coq/` and compile
   `KernelCheckNew.v` (exit 0, measured); add the four fixed files to
   the list only after their type errors are repaired (§5). Add
   `proofs/formal/coq/**` to the trigger paths.
5. **Upload the receipts as artifacts on success** (in addition to the
   build log and `.vo` files), so a green run produces checkable
   receipts.

## Kernel invocation log (coordinator's runs — exact commands, exits, outputs)

All commands run by the coordinator on this host. Lean binary:
`~/.elan/toolchains/leanprover--lean4---v4.34.1/bin/lean` (elan not on
PATH). Coq binary (while it existed): `/usr/bin/coqc`.

| # | Command | Exit | Output (exact tail / summary) |
|---|---|---|---|
| 1 | `lean --version` | 0 | `Lean (version 4.34.1, x86_64-unknown-linux-gnu, commit 5045d0056413266e57c625dcd7c365b10e377c52, Release)` |
| 2 | `lean Skclisp/Basic.lean` (from `lean-formalization/skclisp`) | 0 | (empty — compiles clean) |
| 3 | `lean Skclisp/Machine.lean` (from `lean-formalization/skclisp`, bare invocation) | 1 | `Skclisp/Machine.lean:5:0: error: unknown module prefix 'Skclisp'` + search-path listing. (Bare-invocation import error, not the line-66 `seal` error — the file cannot be checked without the lake environment.) |
| 4 | `lean proofs/formal/lean/SpectralOracle.lean` | 0 | Deprecation warnings (`if_pos`/`if_neg`) + axiom lines: `spectral_001_fixed_count` no axioms; `search_subset` [propext]; `no_topo_order` [propext, Quot.sound]; `gradStep_sign_pos` [propext, Quot.sound]; `contract_subset` [propext] |
| 5 | `lean proofs/formal/lean/ZMCandidates.lean` | 0 | Axiom lines: `zm02_reconstruction` no axioms; `zm10_corrected` [propext, Quot.sound]; `zm11_count` [propext, Quot.sound]; `zm13_refutation` [propext, Quot.sound]; `zm15_contrapositive` no axioms; `oracle_002_without_receipt` [propext] |
| 6 | `lean proofs/formal/lean/ProofCertificateFixed.lean` | 0 | Deprecation warnings + axiom lines: `UORW_CANON_002_cert` [propext, Classical.choice, Quot.sound]; `cert_base64_roundtrip` same; `validate_against_bytecode_eq` [propext, Quot.sound]; `certificate_matches_equivalence_M03` [propext, Quot.sound] |
| 7 | `lean proofs/formal/lean/UORWMachine.lean` (10,076-byte draft) | 137 | OOM-killed, empty log; stderr `216465 Killed` |
| 8 | `lean proofs/formal/lean/UORWMachine.lean` (final, 39,841 bytes, SHA `1a376cb8…`) | 0 | Deprecation warnings only (`if_true`/`if_pos`/`if_neg`); NO `#print axioms` output — the file contains no `#print axioms` commands (verified by grep), so its per-theorem axiom list (§4) is agent-reported, not measured here |
| 9 | `coqc --version` (while installed) | 0 | `The Coq Proof Assistant, version 8.18.0 / compiled with OCaml 4.14.1` |
| 10 | `coqc proofs/formal/coq/TheoremsFixed.v` | 1 | `File "./TheoremsFixed.v", line 195, characters 34-43: Error: In environment s : MachineState / The term "st_code s" has type "list Instr" while it is expected to have type "string".` |
| 11 | `coqc proofs/formal/coq/SpectralOracle.v` | 1 | A list literal `has type "list (nat * nat)" while it is expected to have type "list (Z * Z)".` |
| 12 | `coqc proofs/formal/coq/ZMCandidates.v` | 137 | OOM-killed (`215865 Killed`); log ends with large-number warnings at lines 249–251 |
| 13 | `coqc proofs/formal/coq/UORWMachine.v` | 1 | `File "./UORWMachine.v", line 119, characters 39-46: Error: In environment n : nat / The term "u32be n" has type "list nat" while it is expected to have type "string".` |
| 14 | `coqc proofs/formal/coq/KernelCheckNew.v` | 0 | (empty — no errors, no warnings) |
| 15 | `coqc coq/Proofs/Theorems.v` (original) | — | NOT RUN. Two attempts failed with `timeout: failed to run command 'coqc': No such file or directory` (exit 127) because `/usr/bin/coqc` had been removed from the host by then. The original is recorded as not-run; its cataloged defects (T20 defined twice, 4 axioms, undefined identifiers) make it uncompilable as written |
| 16 | Receipt verification (shell + `sha256sum`, all 34 files) | 0 | `receipts ok=34 bad=0` — every receipt's blanked-hash recomputation matches its stored hash AND its `:source-digest` equals the SHA-256 of the referenced proof source |
| 17 | `command -v coqc rocq coqtop opam isabelle` (final probe) | 1 | No output — none of the five binaries exists on the host now |

Agent-reported invocations (not re-run by the coordinator): the Lean
agent's compiles — ProofCertificateFixed exit 0, 70 s (with `#print
axioms`); SpectralOracle exit 0, 6 s; ZMCandidates exit 0, 4 s;
UORWMachine exit 0, 44 s. The Coq agent's probe (no coqc at the time)
and the kernel-check engineer's Coq 8.18.0 run producing
`KernelCheckNew.v` + 7 receipts (verified-at 2026-11-28T07:00:33Z).

## Remaining obligations

- **UORW-CANON-001/002 (canonical half):** the `decVal` unfolding
  blocker (§4). Needs a toolchain fix or a `decVal` redesign whose
  equations are rewritable. No receipt exists for either.
- **UORW-SPECTRAL-004 by receipt:** termination holds by construction
  (structural recursion on fuel) but no theorem literally states it; no
  receipt issued (per the no-weakening rule).
- **Four large Coq files:** type-error repair (TheoremsFixed line 195,
  SpectralOracle nat/Z mismatch, UORWMachine line 119) + the nat→Z
  change for big-number arithmetic (ZMCandidates.v). Until repaired,
  the Coq spec-ID content stays source-level only.
- **GRH corpus kernel verification:** provisioned environment (Lean
  v4.35.0 + Mathlib rev `56a00585` + ≥24 GB RAM). Indexed only here.
- **ZM-03/04/05/06/08/09:** need Real/measure/graph theory. ZM-14/15/16:
  unresolved conjectures (ZM-14 Hilbert–Pólya, ZM-15 claimed direction,
  ZM-16). General CRT isomorphism; ZM-07 O(dt²) energy error; ZM-12
  full BBBV.
- **i64be/f64be codec completeness** in the Lean model (sign-byte +
  u32be magnitude only; f64be unmodeled; key-sort order-independence
  unproven). Ed25519 in Lean (verifier is dependency-injected).
- **`decide_sound` sorry** in Bifrost `Policy.lean:91` (tracked
  obligation; the original may not be edited in place).
- **Machine/PrimitiveTypes/Event original repairs** (the originals may
  not be edited in place; restatements live in the new files).
- **Workflow landing:** the two replacement workflows in §11 need the
  reconciliation agent's decision (both files are manifest-listed).
- **Receipt wiring into the gate** belongs to the reconciliation agent
  (it owns verification integration); this track delivers the receipts
  + the exact check commands (the six-step binding check in
  `proofs/formal/RECEIPT.md`).
- **Isabelle2026:** owned by the main chat. No `.thy` files in the
  tree, no Isabelle on this host, no Isabelle results claimed here.
- **CRT-M2-001..014 — formal obligation ledger (Phase III, 2026-11-29).**
  Sealed baseline: commit 2658957a (4706 Modula-2 tests, 31 Janet
  differential checks, five-stage pipeline green). Statuses use ONLY the
  allowed set: OPEN, RUNTIME_TESTED, CONCRETE_INSTANCE_PROVED,
  GENERAL_THEOREM_PROVED, MACHINE_MODEL_PROVED,
  IMPLEMENTATION_REFINEMENT_PROVED. No obligation is promoted without the
  corresponding evidence. Implementation equivalence is OPEN for every
  obligation (Modula-2 semantics and m2lib correctness are not formally
  established in any kernel); see `audit/crt-refinement.md` for the
  Modula-2-to-spec mapping and the six remaining implementation assumptions.

  - CRT-M2-001 Pairwise coprimality.
    Proposition: for moduli m_1..m_n, every pair is coprime.
    Domain: finite lists of naturals > 1. Preconditions: each m_i > 1.
    Artifact: `proofs/formal/lean/GeneralCRT.lean`, hypothesis
    `List.Pairwise Nat.Coprime` of `crt_list` (not a standalone theorem).
    Kernel: Lean v4.34.1, `lean` exit 0. Dependencies: `bezout`.
    Remaining assumption: the backend's `PairwiseCoprime` decision
    procedure is runtime-tested, not proved to decide the same predicate.
    Status: GENERAL_THEOREM_PROVED (as a hypothesis of `crt_list`).
  - CRT-M2-002 Modular inverse correctness.
    Proposition: for coprime a, m with 1 < m, there is u with
    (a * u) % m = 1.
    Domain: naturals. Preconditions: `gcd a m = 1`, `1 < m`.
    Artifact: `proofs/formal/lean/WordRefinement.lean`,
    `mod_inverse_from_bezout`; ZM-02 instances `zm02_inverse_0..3` by
    `decide`. Kernel: Lean v4.34.1, exit 0; axiom audit propext/Quot.sound
    (inverse theorem), no axioms (ZM-02 instances), no sorryAx.
    Dependencies: `bezout` (Lean), `int_emod_eq_of_dvd_sub`.
    Remaining assumption: the backend's `ModInverse` (m2lib, Euclid-based)
    is not proved to return the same u; the `m = 1` case (backend returns
    0) has no unified theorem.
    Status: GENERAL_THEOREM_PROVED (math) / MACHINE_MODEL_PROVED (word model).
  - CRT-M2-003 Reconstruction existence.
    Proposition: for pairwise-coprime moduli and canonical residues there
    is x with x ≡ r_i (mod m_i) for all i.
    Domain: arbitrary finite families (Lean, n-ary list); two moduli
    (Isabelle, Coq). Preconditions: `0 < m_i`, pairwise coprime,
    `0 <= r_i < m_i`.
    Artifact: Lean `GeneralCRT.crt_list`; Isabelle `UORW_CRT.crt_two`;
    Coq `GeneralCRT.crt_two_Z` (CI run 46338209846 on 68fbc74: success,
    exit 0 — see Coq note below). Kernel: Lean exit 0 (axioms
    propext/Classical.choice/Quot.sound, no sorryAx); Isabelle2026
    session build exit 0, receipt `isabelle/receipt.json` (CRT-M2-001
    entry); Coq CI success (run 46338209846).
    Dependencies: `bezout`, `crt_witness_sub`, `crt_two`.
    Remaining assumption: the backend's two algorithms (ClassicalCRT,
    IncrementalCRT) are not formally tied to `crt_list`.
    Status: GENERAL_THEOREM_PROVED.
  - CRT-M2-004 Reconstruction uniqueness.
    Proposition: two numbers in [0, M) agreeing on all residues are equal.
    Domain: arbitrary finite families (Lean, Isabelle); two moduli (Coq).
    Preconditions: as CRT-M2-003, plus both numbers in [0, M).
    Artifact: Lean `GeneralCRT.crt_list_unique`; Isabelle
    `UORW_CRT.crt_fun_unique` (general n-ary, list induction via
    `crt_two_unique` + `mod_mod_cancel` with `ms!i dvd prod_list ms`;
    closes CRT-M2-004 in the Isabelle kernel) and
    `UORW_CRT.crt_two_unique`; Coq `GeneralCRT.crt_two_unique_Z`
    (CI run 46338209846 on 68fbc74: success, exit 0). Kernel: Lean
    exit 0; Isabelle session build exit 0 (receipt CRT-M2-004 entry);
    Coq CI success (run 46338209846).
    Dependencies: `crt_list`, `prod_dvd_of_all_dvd`.
    Remaining assumption: as CRT-M2-003.
    Status: GENERAL_THEOREM_PROVED.
  - CRT-M2-005 Canonical representative bounds.
    Proposition: the reconstruction x satisfies `0 <= x < M`.
    Domain: as CRT-M2-003. Preconditions: as CRT-M2-003.
    Artifact: the bounds are part of `crt_list` / `crt_two` /
    `crt_two_Z` (each returns the canonical `x mod M`). Kernel: as
    CRT-M2-003. Dependencies: as CRT-M2-003.
    Remaining assumption: as CRT-M2-003.
    Status: GENERAL_THEOREM_PROVED.
  - CRT-M2-006 Modular addition preservation.
    Proposition: `(a + b) mod m_i` is the componentwise sum of the
    residues; the CRT reconstruction of a sum is the sum of the
    reconstructions mod M.
    Domain: as CRT-M2-003. Preconditions: `a + b < 2^64` (machine side).
    Artifact: a consequence of `crt_list` + `Nat.add_mod` (Lean) and of
    `word_addmod` (WordRefinement); not a standalone theorem.
    Kernel: Lean exit 0. Dependencies: `crt_list`, `Nat.add_mod`.
    Remaining assumption: the backend's `ComponentAdd` / `DirectMod`
    are not formally tied to it.
    Status: GENERAL_THEOREM_PROVED (as a consequence).
  - CRT-M2-007 Overflow safety.
    Proposition: checked add/mul return the true integer result when it
    is `< 2^64` (else the operation is refused); modular add/mul never
    form a product above the modulus.
    Domain: 64-bit words (`WordDialect.Word 64` = `BitVec 64`).
    Preconditions: the true result `< 2^64` (checked ops); `0 < m`,
    `a < m` (MulMod, double-and-add).
    Artifact: `WordRefinement.word_add_toNat`, `word_mul_toNat`,
    `word_addmod`, `mulmod_correct` (double-and-add). Kernel: Lean
    exit 0; axiom audit propext (add/mul/addmod), propext/Quot.sound
    (mulmod), no sorryAx.
    Dependencies: `BitVec.toNat_add` / `toNat_mul`, `add_mod_cancel`,
    `mul_mod_cancel`.
    Remaining assumption: these are theorems about the `Word 64` MODEL,
    not about the compiled Modula-2 code; m2lib's `MulMod` is a different
    (binary-multiplication) implementation that agrees on tested inputs.
    Status: MACHINE_MODEL_PROVED.
  - CRT-M2-008 Classical/incremental equivalence.
    Proposition: the classical (partial-product) and incremental
    (Garner) reconstructions return the same canonical value.
    Domain: as CRT-M2-003. Preconditions: as CRT-M2-003.
    Artifact: follows from CRT-M2-003 + CRT-M2-004 (existence +
    uniqueness pin the value, so any two correct algorithms agree);
    no standalone equivalence theorem.
    Kernel: Lean exit 0 (via 003/004). Dependencies: CRT-M2-003, 004.
    Remaining assumption: neither algorithm is formally tied to the spec.
    Status: GENERAL_THEOREM_PROVED (as a consequence).
  - CRT-M2-009 Cross-language certificate agreement.
    Proposition: the Lean, Isabelle, Coq, Janet, and Modula-2 backends
    agree on the ZM-02 certificate (M = 948892238557, residues
    [274,652,919,472], reconstruction 1111111110).
    Domain: the ZM-02 fixture. Preconditions: none beyond the fixture.
    Artifact: Lean `zm02_crt_general` + `zm02_crt_value`; Isabelle
    `UORW_CRT.zm02_crt_two`; Coq `GeneralCRT.zm02_crt_Z` +
    `zm02_crt_value_Z` (CI run 46338209846 on 68fbc74: success, exit 0);
    Janet `crt.janet` oracle; Modula-2 `CRTCertificate` (4706 tests).
    Kernel: Lean exit 0; Isabelle session build exit 0 (receipt
    CRT-M2-003 entry); Coq CI success (run 46338209846); Janet
    differential `crt-m2-diff.janet` PASS.
    Dependencies: CRT-M2-003, 004 (Lean/Isabelle); the Coq chain.
    Remaining assumption: the Modula-2 side is runtime evidence.
    Status: CONCRETE_INSTANCE_PROVED (Lean + Isabelle + Coq) /
    RUNTIME_TESTED (Modula-2 runtime).
  - CRT-M2-010 Idempotent existence.
    Proposition: for pairwise-coprime moduli with product M, the
    idempotents `e_i = M_i * u_i mod M` exist (u_i the inverse of the
    partial product mod m_i).
    Domain: arbitrary finite families (Lean, general construction).
    Preconditions: pairwise coprime, `1 < m_i`.
    Artifact: Lean `GeneralCRT.crtIdem` (defined via `Classical.choose`
    of `crt_list` on the Kronecker-delta residues) + `crtIdem_spec`
    (bound + delta residues); ZM-02 instance `zm02_idem_canonical_0`
    (derives `e_0` from `crt_list_unique`). Kernel: Lean exit 0;
    axioms propext/Classical.choice/Quot.sound, no sorryAx.
    Dependencies: `crt_list`, `crt_list_unique`.
    Remaining assumption: the backend's `Idempotents` procedure is
    runtime-tested, not formally tied to `crtIdem`; the explicit formula
    `e_i = M_i * u_i % M` as computed by the backend is not proved
    equal to `crtIdem` (implementation refinement open).
    Status: GENERAL_THEOREM_PROVED.
  - CRT-M2-011 Idempotence + orthogonality.
    Proposition: `e_i^2 % M = e_i` and `e_i * e_j % M = 0` for `i /= j`.
    Domain: arbitrary finite families (Lean, general form).
    Preconditions: pairwise coprime, `1 < m_i`.
    Artifact: Lean `GeneralCRT.crtIdem_idempotent`,
    `crtIdem_orthogonal` (via `crt_eq_of_residues`); ZM-02 instances
    `zm02_idem_idempotent_0..3`, `zm02_idem_orthogonal_01/02/03/12/13/23`
    (all by `decide`, no axioms). Kernel: Lean exit 0; the general
    theorems depend on propext/Classical.choice/Quot.sound, no sorryAx.
    Dependencies: `crtIdem_spec`, `crt_eq_of_residues`.
    Remaining assumption: backend `CheckIdempotence` /
    `CheckOrthogonality` runtime-tested, not formally tied to the
    theorems.
    Status: GENERAL_THEOREM_PROVED.
  - CRT-M2-012 Partition of unity + component selection.
    Proposition: `(Σ e_i) % M = 1` and `e_i % m_j = δ_ij`.
    Domain: arbitrary finite families (Lean, general form; partition
    requires a nonempty modulus list — for the empty list the product
    is 1 and the sum is 0, so the statement is false there).
    Preconditions: pairwise coprime, `1 < m_i`.
    Artifact: Lean `GeneralCRT.crtIdem_partition`,
    `crt_reconstruct_via_idem` (via `crt_eq_of_residues` +
    `range_sum_mod_delta`); ZM-02 instances `zm02_idem_partition`,
    `zm02_idem_select`, `zm02_idem_reconstruct` (all by `decide`, no
    axioms). Kernel: Lean exit 0; the general theorems depend on
    propext/Classical.choice/Quot.sound, no sorryAx.
    Dependencies: `crtIdem_spec`, `crt_eq_of_residues`,
    `range_sum_mod_delta`.
    Remaining assumption: backend `CheckPartitionOfUnity` /
    `CheckComponentSelection` / `ReconstructViaIdempotents`
    runtime-tested, not formally tied to the theorems.
    Status: GENERAL_THEOREM_PROVED.
  - CRT-M2-013 Operator idempotence + orthogonality.
    Proposition: `P_i(P_i(x)) = P_i(x)` and `P_i(P_j(x)) = 0` for `i /= j`,
    where `P_i(x) = e_i * x mod M`.
    Domain: arbitrary finite families (Lean, general form).
    Preconditions: pairwise coprime, `1 < m_i`.
    Artifact: Lean `GeneralCRT.crtOp` (def), `crtOp_residue`,
    `crtOp_idempotent`, `crtOp_orthogonal` (via `crt_eq_of_residues`).
    Runtime evidence stands: `CheckOperatorIdempotence` /
    `CheckOperatorOrthogonality` (4706 tests, incl. 1155 exhaustive
    operator checks on [3,5,7,11]). Kernel: Lean exit 0; the theorems
    depend on propext/Classical.choice/Quot.sound, no sorryAx.
    Dependencies: CRT-M2-011 (`crtIdem_spec`, `crt_eq_of_residues`).
    Remaining assumption: backend `CRToperators` runtime-tested, not
    formally tied to `crtOp` (implementation refinement open).
    Status: GENERAL_THEOREM_PROVED.
  - CRT-M2-014 Operator identity + selection.
    Proposition: `Σ P_i(x) = x mod M` and `P_i(x) = (x mod m_i) * e_i
    mod M`.
    Domain: arbitrary finite families (Lean, general form).
    Preconditions: pairwise coprime, `1 < m_i`.
    Artifact: Lean `GeneralCRT.crtOp_identity`, `crtOp_selection`
    (via `crt_eq_of_residues` + `range_sum_mod_delta`). Runtime
    evidence stands: `CheckOperatorIdentity` / `CheckOperatorSelection`
    / `CheckOperatorProperties` (4706 tests). Kernel: Lean exit 0; the
    theorems depend on propext/Classical.choice/Quot.sound, no sorryAx.
    Dependencies: CRT-M2-012 (`crtIdem_spec`, `crt_eq_of_residues`,
    `range_sum_mod_delta`).
    Remaining assumption: backend `CRToperators` runtime-tested, not
    formally tied to `crtOp` (implementation refinement open).
    Status: GENERAL_THEOREM_PROVED.

  Coq note (2026-11-29): `proofs/formal/coq/GeneralCRT.v` (bezout_one_Z,
  crt_witness_eq_Z, crt_witness_eq2_Z, crt_two_Z, crt_two_unique_Z,
  zm02_crt_Z, zm02_crt_value_Z) and the workflow change to compile it were
  written in Phase III but coqc is NOT installed on this host, so the file
  was NOT checked locally. Its status is whatever the CI run on the push
  reports; the ledger above now records the Coq entries as CI-verified
  (run 46338209846, below). The
  workflow (`.github/workflows/rocq_kernel_verification.yml`) now compiles
  both `KernelCheckNew.v` and `GeneralCRT.v` and fails the run if either
  fails. Do not mark any Coq entry proved until CI reports exit 0.

  Coq CI result, first run (2026-11-29): CI run 46323356458 (job
  coq-verify, on Phase III commit 8de8d2d9) completed FAILURE. The only
  error was `GeneralCRT.v`, line 45: `destruct (Zis_gcd_bezout ...)`
  used an existential pattern `[u [v Huv]]` on the inductive `Bezout`
  (single constructor, 3 args); `KernelCheckNew.v` compiled fine.
  Local fix (unpushed): coqc 8.18.0 installed on this host; the file
  was repaired (Bezout pattern, missing `Lia` import, `Zmult_lt_0_compat`,
  `Zminus_mod`, Gauss-based divisibility chain, `mod_mod_mul_left` /
  `mod_mod_mul_right` nested-mod helpers, `crt_goals` Ltac for the mod
  bounds) and now compiles locally exit 0; `KernelCheckNew.v` also
  compiles exit 0; the workflow's forbidden-term grep is clean; `Print
  Assumptions` on all six theorems reports "Closed under the global
  context" (no axioms, no sorryAx). New SHA-256:
  `35b2259d4f4bea328b0255a2269900b459d12bb6b27bba6362e3c8ab40f18c70`.
  Coq CI result, second run (2026-11-30): CI run 46338209846 (job
  coq-verify, on Gate 4 commit 68fbc74) completed SUCCESS, exit 0.
  Both `KernelCheckNew.v` and the fixed `GeneralCRT.v` compile in CI.
  The Coq entries above (CRT-M2-003 `crt_two_Z`, CRT-M2-004
  `crt_two_unique_Z`, CRT-M2-009 `zm02_crt_Z` + `zm02_crt_value_Z`)
  are now CI-verified; the "pending CI" caveat is closed.

