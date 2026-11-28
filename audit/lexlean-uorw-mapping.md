<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# LEXLEAN SYMBOLIC INVARIANT LATTICE — JSONL to UORW SHA-256 mapping

Worker 4 of 5 (UORW mapping). Ordered by Ahmad 2026-11-28 ~01:09 PST.
Source extraction: `audit/lexlean-invariants.md` (283 lines, 60 rows).
Mapping only: **no records were appended to the production ledger**,
**no push was made**. Nothing was written to `.github/workflows/`,
the 999 preserved bridge originals, the freeze seal
(`main.janet freeze` + `audit/freeze-k1-k124.jdn`), or the contract
coordinator's files (kernel invariant headers, `uorw-contracts.pl`).
Zero Python. AGPL-3.0-only header on this file. The SHA-256
implementation (`uorw/c11/` and the Janet `worm_sha256`) was not
modified or rebuilt. No theorem statement and no part of the
computational architecture was modified. The quarantined runtime
code (K68–K70 worm runtime) is not incorporated anywhere in this
mapping.

Production ledger state at mapping time (verified live, §6 and Appendix B):
54 records, head seq 53 `597f3a15…`, `verify-chain` green,
`replay` identical. The head is the freeze-seal checkpoint
(seq 53, operation `freeze-k1-k124`); it is unchanged by this task.

## 0. Schema decision: an extension WAS needed (minimal, additive-only)

The existing schemas in `uorw/canonical.janet` (`payload-schemas`)
cannot carry four things this mapping must preserve on every row:

1. **Source revision** — `:theorem` has `:file-sha256` (content
   address of one file) and `:artifact` has `:oid`, but no schema
   carries the *repo revision* (e.g. LexLean `8d3ab0a5…`). A file
   digest without its revision does not identify which pinned
   checkout the row came from.
2. **Kind-status** — the manifest's kind discipline
   (a) implemented / (b) documented claim / (c) proposed milestone /
   (d) measured result / (e) kernel-verified / undetermined. No
   schema has a status field except `:oracle :verdict` and
   `:search :oracle-state`, and those use the zeta-oracle vocabulary
   (`:source-indexed`, `:unresolved`, …), not the manifest's kinds.
   Without a dedicated field, a tested/declared proposition could
   be recorded in a way that reads as kernel-verified.
3. **Assumptions** — no schema carries them.
4. **Unresolved obligations** — no schema carries them (P-09,
   C-11 and the §9 coverage limits must travel with the records,
   not live only in this document). R-09 was listed here until its
   discharge 2026-11-28 (see §1 D-2).

What already worked without any change: extra keys are permitted by
`validate-payload` (it checks required presence only, never rejects
extras) and already serialize into the canonical digest, so the
*mechanism* for carrying extra fields existed. What was missing was
the *enforced contract*. The extension therefore adds the contract
and nothing else.

### What changed: `uorw/canonical.janet` (only file changed)

- Added `lexlean-mapping`, `lexlean-mapping-keys`,
  `lexlean-kind-statuses`, and `validate-lexlean-payload`, inserted
  between the `payload-schemas` def and `validate-payload`.
- Added one call, `(validate-lexlean-payload kind payload)`, at the
  end of `validate-payload`.
- **Zero existing lines were modified.** No required-key list
  changed, no opcode changed, `canonical-bytes` / `value-bytes` /
  `payload-digest` are untouched, the 113-byte envelope is untouched.
- Rule: a payload that opts in with
  `:mapping "lexlean-invariant-lattice"` MUST carry all of
  `[:invariant-id :kind-status :source-repo :source-revision
  :assumptions :obligations]`, and `:kind-status` MUST be one of
  `["a-implemented" "b-documented-claim" "c-proposed-milestone"
  "d-measured-result" "e-kernel-verified" "undetermined"]`.
  `:invariant-id` is one row id (`"R-08"`) or an array of row ids
  (one `:artifact` per reference file carries several rows).
  `:assumptions` / `:obligations` are arrays of strings;
  `:obligations` may be `[]`. Payloads without `:mapping` are
  unaffected: every existing record and append path validates
  exactly as before (proven by the existing suite still passing
  102/102, Appendix B).
- The validator enforces **presence and vocabulary only**. It
  cannot verify that a claim is truly kernel-verified. The
  anti-promotion rule is documentary and lives in §3, rule M7:
  only a manifest kind (e) row may carry `"e-kernel-verified"`.
  A producer who records a tested/declared proposition as
  `"e-kernel-verified"` commits a producer error the validator
  cannot detect — producers must check the manifest row, not the
  validator output.

## 1. Inputs pinned, and two drift findings

Pinned revisions (from the manifest, re-stated, not re-verified
here): LexLean `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a`,
lexlean-mcp `bea7b6dc4cac540b653e13e995b0ddcc320e0b55`,
PrismPM `93f5640c6014c9a4700ec5f5c0069b3f6e50d444`,
compression `f3587217f2a6ee41ee096a0573f18f38221957a8`.
Reference files: repo HEAD `50bd20f`, working tree, untracked.

### Finding D-1 (sha drift): the two Racket files changed after extraction

| File | Manifest sha / lines | Current sha / lines (as read for this mapping) |
| --- | --- | --- |
| `lattice/lattice.rkt` | `797206d2…` / 152 | `1a3fb2acd5584318e75555267e3dabcb39f974e9605986b9be2187d590b9cb41` / 174, 6,717 bytes |
| `lattice/next-closure.rkt` | `1ffedde0…` / 140 | `798196dbf316e1f9c56e595f3aa0fa9adeb76594c8e4104502b762f125877f03` / 172, 6,672 bytes |
| `proofs/formal/lean/LatticeIssue.lean` | `012c7017…` / 26 | `012c7017e8b7353c0e96a0fc849fcffafbb06cf29850ce36893e123ec823c9bd` / 26, 1,287 bytes — MATCHES |
| `lexlean-lisp-primitives.lisp` (scratch) | `669bee8c…` / 85 | `669bee8c1320fa610f44d47880e46ffe4b7f3cd00b1c04a30f77c9355516e05a` / 85, 3,825 bytes — MATCHES |
| `audit/lexlean-invariants.md` | — | `4952bccacbf8d36928e6f18c007e481a795019e8578fcbe019e3f9a8b021b13a`, 39,536 bytes, 288 lines |

This mapping uses the **current** file bytes for the two Racket
files, and re-pins their line numbers below. The manifest's R-01–R-06
line pins and shas were stale for those two files; they were re-pinned
2026-11-28 (independent reproduction, Part 2) and the manifest now
matches the current bytes. NOTE: `next-closure.rkt` grew again after
this mapping was written (143 → 172 lines, `close-intent!` fused
section); the current bytes in this table are as re-read 2026-11-28,
and the manifest was re-pinned to those same bytes. The payloads in
§3 carry the current digests; the R-09 `:obligations` entries in §3.2
/ §3.3 / Appendix A are superseded by the D-2 correction below.
A new file also exists that the manifest does not mention:
`lattice/test-lattice.rkt` (80 lines as re-read 2026-11-28,
sha256 `5082d56b6cb2bfff02fd6ea1b9067950ed4bfd7065b31b9ad04ef8b64e4ffff5`;
it was 63 lines at mapping time — the file grew after this mapping
was written; it runs exit 0, 0 failures, see D-2 correction).

Current line pins (re-measured with `grep -n` for this mapping):

- `lattice.rkt`: RegId :28, ClaimState :32, BuildState :36,
  RawAtom :38, VerifiedIssue :46, TrackedIssue :53, BotTrash :59,
  classify-inductive :70, WORD-MASK :91, popcount :96,
  bitset-and! :104, intent-up :110, subset-bitset? :117,
  extent-down :123, galois-close :131, lattice-jaccard :141,
  power-iter-top :154 (`#:iters [iters 25]`).
- `next-closure.rkt`: BITS-PER-WORD :17, Concept :20, words-for :29,
  last-word-mask :33, make-full-intent :40, bit-set? :48,
  subset-bitset? :54, extent-down :64, intent-up :71,
  close-intent :83, lectic-candidate :93, lectic-valid? :108,
  next-concept :121, all-concepts :134.
- `LatticeIssue.lean`: RegId :9, BuildState :10, ClaimState :11,
  ValidIssue :15, classify :21 — matches the manifest.
- Lisp (scratch): issue-atom :8, classify-inductive :14,
  bitset-and! :32, intent-up :38, extent-down :45, galois-close :53,
  lattice-jaccard :59, power-iter-top :70 — matches the manifest.

### Finding D-2 (CORRECTED 2026-11-28 — racket present, typecheck verified)

CORRECTION of the finding as first written ("racket vanished", R-09
UNVERIFIED): re-checked 2026-11-28 by independent reproduction
(Part 2). `/usr/bin/racket` EXISTS — Racket v8.10 [cs] — and every
file typechecks + runs exit 0: `racket lattice/lattice.rkt`,
`lattice/next-closure.rkt`, `lattice/hasse.rkt`,
`lattice/lexlean-chain.rkt`, `lattice/compiler_manifest.rkt`
(Typed Racket typechecks at compile time, so exit 0 is the typecheck
+ run). `lattice/test-lattice.rkt` and `lattice/test-hasse.rkt` exit
0 with 0 failures. R-09 is therefore VERIFIED, kind (d) measured —
not UNVERIFIED — and the manifest, the Picat context
(`lattice_context.pi` row R-09 is now `[3,10,17]`, kind_d) and the
re-run log were updated to match. The original "absent" report was
the mapping-time `ls` result; the re-check finds the binary present
and working, and no tool was installed to work around anything.
Lattice executability in this mapping now rests on a fresh run, not
on code-presence alone. The R-02 static-proof note is corrected too:
a /tmp copy of `lattice.rkt` with the BotTrash clause removed ALSO
typechecks (exit 0) — the `[else (error ...)]` clause covers
exhaustiveness — so branch omission is NOT checker-enforced; what
occurrence typing enforces is the per-branch narrowing in the
intact file.

## 2. Mapping rules

- **M1 — Reference files are content-addressed.** One `:artifact`
  record per reference file (`:ref`, `:oid` = `"sha256:"` + file
  sha256, `:bytes`). The per-row detail (line pins, operator
  inventory) lives in this document and in `:assumptions` /
  `:obligations`. R-08 additionally gets a `:theorem` record for
  the `ValidIssue` proposition (§4).
- **M2 — External (a) implemented rows are `:oracle` records.**
  The manifest gives file+line pins but no per-file sha for
  external-repo files, and the files are not in this repo tree, so
  `:artifact` (whose `:ref` replay resolves inside this repo)
  cannot carry them. `:method "source-index-lookup"` (the existing
  vocabulary — 6 production records use it),
  `:verdict :source-indexed`, `:scope "source-level"`,
  `:proof-term "<file>:<line>"`.
- **M3 — (b) documented claims are `:oracle` records** with
  `:method "documented-claim"`, `:verdict :source-indexed`,
  `:scope "source-level"`, and an `:assumptions` entry stating the
  claim is as documented and the implementation is not asserted
  by this record.
- **M4 — (c) proposed milestones are `:oracle` records** with
  `:method "proposed-milestone"`, `:verdict :unresolved`, and
  `:scope` carrying the gating condition (e.g. `"just release
  refused until 1.0.0"`).
- **M5 — (d) measured results are `:oracle` records** with
  `:method "recorded-measurement"`, `:verdict :source-indexed`,
  `:scope` carrying the run context exactly as the repo recorded
  it (host, toolchain, branch), and an `:assumptions` entry:
  `"recorded as the repo states it; NOT re-executed in extraction"`.
- **M6 — (e) kernel-verified rows are `:oracle` records, NOT
  `:theorem` records.** The manifest records each (e) outcome in
  a doc (VERIFICATION.md / README.md / UORC-VARINT.md), not as a
  single Lean declaration with file+line+sha, so no `:theorem`
  payload can be honestly filled. `:method
  "lean-kernel-verify-recorded"`, `:verdict :source-indexed`,
  `:kind-status "e-kernel-verified"`, `:scope` naming the recorded
  gate. A future worker holding the exact Lean declaration may add
  a `:theorem` record carrying the same `:invariant-id`; dedupe is
  on (kind, payload-hash), so it will not collide.
- **M7 — Anti-promotion (hard rule).** `:kind-status` is the ONLY
  field that carries the manifest kind. `:verdict` NEVER carries
  it: `:verdict` stays in the existing oracle vocabulary
  (`:source-indexed`, `:unresolved`, …). Only a manifest kind (e)
  row may carry `"e-kernel-verified"`. In particular R-08 (Lean
  inductive, kind (a)) maps to `"a-implemented"` — being
  definitional Lean code is not a kernel check — and no (a)/(b)/
  (c)/(d) row is ever recorded as `"e-kernel-verified"`.
- **M8 — Undetermined rows get no standalone record.** P-09,
  C-11 are carried as `:obligations` strings on the records that
  carry the related rows (§5). (R-09 was carried this way until its
  discharge 2026-11-28; see §1 D-2.) An undetermined row is the absence
  of a determination, not a proposition, and inventing a record
  for it would fabricate content.
- **M9 — Dependencies.** `:theorem` / `:lemma` `:dependencies`
  carry declaration dependencies. For `:oracle` rows the
  dependency relationship is carried in `:assumptions` /
  `:proof-term` text (the oracle schema has no `:dependencies`
  field); no dependency is invented where the manifest lists none.
- **M10 — Alloy scope.** Model-checking scope bounds ride in the
  existing `:oracle :scope` as `"alloy: <exact bounds>"`.
  **Zero Alloy rows exist in the extraction** — no row in the
  manifest mentions Alloy or gives scope bounds — so this mapping
  defines the carrier and records zero Alloy payloads. If the
  coordinator supplies Alloy results, they map to `:oracle` with
  `:method "alloy-model-check"`, `:verdict` per the check outcome,
  and `:scope` carrying the exact bounds. Do not cite an Alloy
  number from this mapping.

### Receipt-hash definition (lexlean `:oracle` records)

`:receipt-hash` = `"sha256:"` + hex(SHA-256(canonical-bytes(R)))
where R = `{:invariant-id I :source-repo S :source-revision V
:file F :line L :kind-status K}`. `:file` / `:line` are the
manifest's source path and line pin as recorded in `:proof-term`'s
`"<file>:<line>"` prefix; `:line` is `"listing"` when the evidence
is a directory listing and `"§…"` verbatim when the pin is a
section (e.g. `"§22.10"`). All six fields are in (or derivable
from) the payload, so any verifier recomputes the receipt from the
record alone. The receipt binds the row's **identity fields**; it
does not independently prove the code does what the row states.
The (a)/(d) classifications rest on the extractor having read the
code / the repo's record, preserved in the manifest `:artifact`
(§4). For `:theorem` records there is no `:receipt-hash` field;
the binding there is `:file-sha256`.

### `:source-repo` / `:source-revision` values

- LexLean: `UOR-Foundation/LexLean` /
  `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a`
- lexlean-mcp: `UOR-Foundation/lexlean-mcp` /
  `bea7b6dc4cac540b653e13e995b0ddcc320e0b55`
- PrismPM: `UOR-Foundation/PrismPM` /
  `93f5640c6014c9a4700ec5f5c0069b3f6e50d444`
- compression: `UOR-Foundation/compression` /
  `f3587217f2a6ee41ee096a0573f18f38221957a8`
- Reference files + manifest: `zeta-mirror-working-tree` /
  `50bd20f+untracked`

## 3. Reference-file payloads (exact payloads, ready to append)

These are the only payloads in this mapping given with complete
field values. All other rows (§5) are specified by kind + method +
proof-term pin + kind-status; their `:receipt-hash` is computed at
append time by the formula in §2. The three payloads below were
actually appended to a scratch ledger and verified (Appendix A).

### 3.1 Manifest `:artifact` (carries all 60 rows + the §7 absences)

- `:ref "audit/lexlean-invariants.md"`, `:oid
  "sha256:4952bccacbf8d36928e6f18c007e481a795019e8578fcbe019e3f9a8b021b13a"`,
  `:bytes 39536`
- `:mapping "lexlean-invariant-lattice"`, `:invariant-id` = the
  array of all 60 row ids (`["R-01" … "R-09", "L-01" … "L-16",
  "M-01" … "M-14", "P-01" … "P-10", "C-01" … "C-11"]`, ranges
  expanded by the producer), `:kind-status` — **not applicable**:
  the manifest mixes all six kinds, so this record carries NO
  single `:kind-status`. This is the one deliberate exception to
  the extension contract: a manifest `:artifact` MUST NOT claim a
  kind-status for the whole file. Record it with
  `:kind-status "undetermined"` and the `:assumptions` entry
  `"manifest mixes kinds (a) 29 / (b) 11 / (c) 6 / (d) 9 / (e) 3 /
  undetermined 2; per-row status lives on the per-row records"`.
  (The validator accepts `"undetermined"`; the assumption text is
  what prevents the misreading.)
- `:source-repo "zeta-mirror-working-tree"`,
  `:source-revision "50bd20f+untracked"`
- `:assumptions ["extraction only: read-only inspection of shallow
  clones plus Ahmad's own in-repo / pasted reference files"
  "no builds or tests were run in any of the four repos"
  "LexLean tests/ (4,480 files), examples/ (3,015), bootstrap/
  (1,233), compiler/ (1,230), stdlib/ (621) and the language/
  remainder were NOT content-searched"]`
- `:obligations ["§9 coverage limits apply to every absence claim
  in §7 of the manifest" "no GitHub issue discussion was read"]`

### 3.2 `lattice.rkt` `:artifact` (R-01–R-04) — demo-verified

- `:ref "lattice/lattice.rkt"`, `:oid
  "sha256:1a3fb2acd5584318e75555267e3dabcb39f974e9605986b9be2187d590b9cb41"`,
  `:bytes 6717`
- `:mapping "lexlean-invariant-lattice"`,
  `:invariant-id ["R-01" "R-02" "R-03" "R-04"]`,
  `:kind-status "a-implemented"`,
  `:source-repo "zeta-mirror-working-tree"`,
  `:source-revision "50bd20f+untracked"`
- `:assumptions ["code present and read in the extraction; file
  bytes are the CURRENT working-tree bytes, not the
  manifest-pinned bytes (sha drift, §1 D-1)"
  "60-bit FxVector words; WORD-MASK keeps every word a
  non-negative Fixnum"]`
- `:obligations ["R-09: typecheck status UNVERIFIED — no typecheck
  run on this host" "R-02: occurrence-typing static-proof claim
  UNVERIFIED" "no composed pipeline exists: intent-up/extent-down
  duplicated in next-closure.rkt with different signatures"]`
- Demo result: appended seq 3, payload-digest
  `07750608eb6fdd27bc913805a9e2dfe271d97123312ec2a2f49a16dfd0535787`
  (Appendix A).
  Correction 2026-11-28: the R-09 and R-02 `:obligations` entries in
  this payload are the demo record as appended (hence the digest
  above, which is NOT recomputed here); both are superseded — R-09
  discharged, R-02 tested — see §1 D-2. Future appends must omit
  them.

### 3.3 `next-closure.rkt` `:artifact` (R-05–R-06)

- `:ref "lattice/next-closure.rkt"`, `:oid
  "sha256:798196dbf316e1f9c56e595f3aa0fa9adeb76594c8e4104502b762f125877f03"`,
  `:bytes 6672`
- `:mapping "lexlean-invariant-lattice"`,
  `:invariant-id ["R-05" "R-06"]`,
  `:kind-status "a-implemented"`,
  `:source-repo "zeta-mirror-working-tree"`,
  `:source-revision "50bd20f+untracked"`
- `:assumptions ["code present and read in the extraction; file
  bytes are the CURRENT working-tree bytes (sha drift resolved
  2026-11-28; manifest re-pinned to current bytes)"
  "Racket 8.10 typecheck + run exit 0 (R-09, measured (d) 2026-11-28)"
  "all-concepts starts from the top concept (closure of the empty
  intent) and iterates next-concept to exhaustion"
  "\"zero hash-table allocations\" is the file's own comment
  (lines 5–8), not measured here"]`
- `:obligations ["no composed pipeline exists: intent-up /
  extent-down duplicated in lattice.rkt with different signatures
  (intent-up takes words here, m there)"]`

### 3.4 Lisp `:artifact` (R-07) — append only after in-repo placement

- `:ref "lattice/lexlean-lisp-primitives.lisp"`, `:oid
  "sha256:669bee8c1320fa610f44d47880e46ffe4b7f3cd00b1c04a30f77c9355516e05a"`,
  `:bytes 3825`
- `:mapping "lexlean-invariant-lattice"`, `:invariant-id "R-07"`,
  `:kind-status "a-implemented"`,
  `:source-repo "zeta-mirror-working-tree"`,
  `:source-revision "50bd20f+untracked"`
- `:assumptions ["pasted by Ahmad 2026-11-28 ~01:15 PST; file lives
  only at ~/.scratch/zeta/lexlean-lisp-primitives.lisp at mapping
  time" "64-bit words (unsigned-byte 64) vs Racket 60-bit words:
  same operators, different word width" "classify-inductive has a
  4th exhaustive-fallback arm routing anything else to :bot,
  unlike Racket's error-on-unreachable" "galois-close doc calls
  c(A) = (A↑)↓ a \"Canonical normal form\" — closure-as-normal-form,
  NOT normalization-by-evaluation"]`
- `:obligations ["file NOT in the repo tree at mapping time — do
  NOT append until it is placed in-repo byte-identical and :oid
  re-verified" "scratch paste carries no AGPL header; placement
  must settle the header question" "no QTT weight is defined;
  do not claim QTT"]`

### 3.5 `LatticeIssue.lean` `:theorem` (R-08) — demo-verified

```janet
{:name "ValidIssue"
 :type "RegId -> ClaimState -> BuildState -> Type"
 :file "proofs/formal/lean/LatticeIssue.lean"
 :line 15
 :file-sha256 "012c7017e8b7353c0e96a0fc849fcffafbb06cf29850ce36893e123ec823c9bd"
 :dependencies ["RegId" "ClaimState" "BuildState"]
 :proof-reference "definitional-only: constructors verified/tracked; classify routes (specMet, failed) to .error; no proof term; no leanchecker/axiom audit recorded"
 :mapping "lexlean-invariant-lattice"
 :invariant-id "R-08"
 :kind-status "a-implemented"
 :source-repo "zeta-mirror-working-tree"
 :source-revision "50bd20f+untracked"
 :assumptions ["Lean file is definitional only: no simp, no by decide"
               "Compiles exit 0 per the 2026-11-28 ~01:16 PST directive; NOT re-verified in this extraction"]
 :obligations ["no leanchecker replay recorded for this file"
               "no #print axioms audit recorded for this file"]}
```

Demo result: payload-digest
`ebf73b8b4e4eb57e948ab48a26d832361429d47f7d61cca63545b87b84ac3d81`
(key-order independent: true), appended seq 1, entry-hash
`c988f70230b34656cf134dc5c68ec02eef444645f40d1641afa3b350f58d7896`
(Appendix A). Note the anti-promotion point: this is Lean code and it is
kind (a), NOT (e). The indexed inductive `ValidIssue` with only
`verified` / `tracked` constructors makes `(specMet, failed)`
uninhabited *by construction*; that is a definitional fact, not a
kernel-verified proposition — no `leanchecker` replay and no
`#print axioms` audit exist for it.

### 3.6 The three (e) rows: exact receipt-table inputs

| ID | `:file` | `:line` | Recording file sha256 (scratch clone, pinned rev) | bytes |
| --- | --- | --- | --- | --- |
| L-13 | `VERIFICATION.md` | `"33-48"` | `90f62bdec9b05a8bfcd3e758601f5e3fa83a92dd8effa8aeb9ad2cf8b2914fa4` | 992,890 |
| M-08 | `README.md` | `"48-51"` | `b83418614c5a38988e2594a61b7e8caf3375efc92957db71c3722d08475d1744` | 21,412 |
| C-04 | `UORC-VARINT.md` | `"10"` | `57401f463414a74452c19f340c7dccf84585cbb0ab01a902b3b9fc44a29377db` | 3,152 |

L-13 demo-verified: `:receipt-hash`
`sha256:494220af7a545cca48330d256b674131b4ef906373d98a36a6d2d8d0410b6216`,
payload-digest
`c914deab974fdccb5e643d9aa28c47bd10332b55013bf59162d179c3cbf00303`,
appended seq 2, entry-hash
`e8171717406fbb58c439fc2c10226e4adb0eb5d49fa3878e94aef27ca3764eb2`
(Appendix A).

## 4. Invariant → payload table (all 60 rows)

Common to every `:oracle` row below: `:mapping
"lexlean-invariant-lattice"`, `:invariant-id` = the row id,
`:kind-status` = the table's kind column, `:source-repo` /
`:source-revision` per §2, `:receipt-hash` computed by the §2
formula, `:assumptions` / `:obligations` as noted. `:verdict` is
always in the existing oracle vocabulary (never the manifest kind).
Line pins are the manifest's, except the Racket rows (§1, §3).

### 4.1 Reference rows (R-01–R-09) — payloads in §3

| ID | Kind | Payload | Fields preserved |
| --- | --- | --- | --- |
| R-01 | (a) | `:artifact` lattice.rkt (§3.2) | Types `RegId`/`ClaimState`/`BuildState`/`RawAtom`/`VerifiedIssue`/`TrackedIssue`/`BotTrash`, current lines 28/32/36/38/46/53/59; file digest |
| R-02 | (a) | `:artifact` lattice.rkt (§3.2) | `classify-inductive` routing (SpecMet+Passed→Verified; Open→Tracked; SpecMet+Failed→BotTrash), line 70; static-proof note tested 2026-11-28: intact file typechecks; BotTrash-clause omission still typechecks (exit 0), so omission is NOT checker-enforced |
| R-03 | (a) | `:artifact` lattice.rkt (§3.2) | `WORD-MASK`, `bitset-and!`, `intent-up`, `subset-bitset?`, `extent-down`, `galois-close`, lines 91–131; 60-bit words |
| R-04 | (a) | `:artifact` lattice.rkt (§3.2) | `lattice-jaccard`, `power-iter-top` (default 25 iters, L2-normalized), lines 141/154 |
| R-05 | (a) | `:artifact` next-closure.rkt (§3.3) | `Concept`, `words-for`, `last-word-mask`, `make-full-intent`, `bit-set?`, `subset-bitset?`, lines 19–54 |
| R-06 | (a) | `:artifact` next-closure.rkt (§3.3) | `extent-down`, `intent-up`, `close-intent`, `lectic-candidate`, `lectic-valid?`, `next-concept`, `all-concepts`, lines 64–134 |
| R-07 | (a) | `:artifact` Lisp (§3.4) | `issue-atom`/`classify-inductive`, Galois ops, Jaccard, power-iter, lines 8/14/32/38/45/53/59/70; 64-bit words; placement obligation |
| R-08 | (a) | `:theorem` (§3.5) | `ValidIssue` indexed inductive + `classify` routing to `.error`; line 15; file digest; definitional-only |
| R-09 | (d) | `:artifact` lattice.rkt (§3.2) + next-closure.rkt (§3.3) | Typecheck + run exit 0 on Racket 8.10, measured 2026-11-28 (five files + two smoke tests, 0 failures); DISCHARGED — no longer an obligation |

### 4.2 LexLean (L-01–L-16) — `8d3ab0a5…`

| ID | Kind | Payload | `:method` / `:verdict` | `:proof-term` pin; preserved notes |
| --- | --- | --- | --- | --- |
| L-01 | (a) | `:oracle` | source-index-lookup / :source-indexed | `crates/lexlean/src/production/lcnf.rs:1-17`; named-root extraction, `Lean.Compiler.LCNF.toDecl` base phase only, `lexlean/lcnf-extraction/2` records |
| L-02 | (a) | `:oracle` | source-index-lookup / :source-indexed | `crates/conformance/src/lcnf_adapter.rs` (1,401 lines); `lcnf_extract.rs` (2,562); `lcnf_registry.rs` (487) |
| L-03 | (a) | `:oracle` | source-index-lookup / :source-indexed | `language/lcnf-1.2/tooling/lean-toolchain` (`leanprover/lean4:v4.32.2`); `src/Extract.lex.tex` (15,031 lines); `tests/lcnf/registry.json` (9,408 lines) |
| L-04 | (b) | `:oracle` | documented-claim / :source-indexed | `SPEC.md §22.10, lines ~10472-10530`; adapter is the only Lean run, never a LexLean-proved fact; no user source can supply LCNF. Assumption: requirement, not code |
| L-05 | (a) | `:oracle` | source-index-lookup / :source-indexed | `README.md:59,140`; `lexlean verify` compiles under pinned toolchain, `leanchecker` replay, `#print axioms` audit, attestation |
| L-06 | (b) | `:oracle` | documented-claim / :source-indexed | `SPEC.md:14-31 (§1)`; all 8 conformance conditions; "MUST NOT ship a partial implementation under the LexLean 1.0 language identifier" |
| L-07 | (a) | `:oracle` | source-index-lookup / :source-indexed | `model/ids.toml` (519 `id = ` rows, 3,122 lines); `SPEC.md:12050-12056`. Obligation: whether all 519 currently pass was not re-run |
| L-08 | (d) | `:oracle` | recorded-measurement / :source-indexed | `VERIFICATION.md:56,66`; scope: Linux x86-64 (WSL 2); `conformance_rp_20` 16 s, 30 files identical; `lean-wasm.sh 0.4.3` 412 s, 35 files; byte-identical across two builds. Not re-measured |
| L-09 | (d) | `:oracle` | recorded-measurement / :source-indexed | `VERIFICATION.md:223`; scope: compilation run 41.22 s, helper tests without Lean work. Not re-measured |
| L-10 | (b) | `:oracle` | documented-claim / :source-indexed | `README.md` (Install; SPEC §30.1); `0.1.0` initial, `1.0.0` first release satisfying the complete spec; only tag `v0.1.0` |
| L-11 | (c) | `:oracle` | proposed-milestone / :unresolved | `VERIFICATION.md:31`; scope: `just release` refused until 1.0.0 |
| L-12 | (a) | `:oracle` | source-index-lookup / :source-indexed | `lean/wasm-prover/driver/Elab.lean:129-130`; `splitUnchanged` reuses a kernel verdict only for identical declarations. Assumption: NOT a lattice piece — kernel-verdict reuse, not indexed Σ-types / recursor / NbE / FCA |
| L-13 | (e) | `:oracle` (§3.6, demo-verified) | lean-kernel-verify-recorded / :source-indexed | `VERIFICATION.md:33-48`; every §31 ID level `build`, attestation ID recomputed by `conformance_vr_14`. Assumption: recorded by the repo's gate; not re-executed |
| L-14 | (a) | `:oracle` | source-index-lookup / :source-indexed | `lean-toolchain` (whole file, 1 line); `leanprover/lean4:v4.32.2` |
| L-15 | (a) | `:oracle` | source-index-lookup / :source-indexed | `crates/lexlean/src/` (directory listing); module structure |
| L-16 | (b) | `:oracle` | documented-claim / :source-indexed | `README.md` (Checked examples). Obligation: `examples/` (3,015 files) NOT inspected |

### 4.3 lexlean-mcp (M-01–M-14) — `bea7b6dc…`

| ID | Kind | Payload | `:method` / `:verdict` | `:proof-term` pin; preserved notes |
| --- | --- | --- | --- | --- |
| M-01 | (a) | `:oracle` | source-index-lookup / :source-indexed | `README.md:27-29`; Unicode 17.0.0 NFC decision (#25), NF-01–NF-15; authorities UCD 17.0.0 SHA-256 in `model/authorities.toml:25-27` |
| M-02 | (d) | `:oracle` | recorded-measurement / :source-indexed | `README.md:30-32`; scope: AC-07 FX-01–FX-08; 298 negative fixtures of LexLean v0.4.0 at `e0b74b8`, 285 reaching a tool. Not re-counted |
| M-03 | (a) | `:oracle` | source-index-lookup / :source-indexed | `TOOLS.md:3-14`; TL-01–TL-09, tool output == CLI stdout bytes via `lexlean::api::command_result_json` |
| M-04 | (b) | `:oracle` | documented-claim / :source-indexed | `README.md:33-38`; OB-01–OB-10 modeled. Assumption: nothing emitted, no alert fires yet; waits for verify task (#11) and host (#17) |
| M-05 | (c) | `:oracle` | proposed-milestone / :unresolved | `README.md:39-44,75-80`; store waits for verification/signing (#11); gateway waits on PrismPM#216 and MCP#14; v0.1 Streamable HTTP loopback, one principal, no auth |
| M-06 | (d) | `:oracle` | recorded-measurement / :source-indexed | `README.md:63-66`; scope: R5 path escape (#14), NF-09/NF-12/DL-01–DL-04, SM-01; symlink clause waits for #9; other eight risks pending |
| M-07 | (d) | `:oracle` | recorded-measurement / :source-indexed | `README.md:67-70`; scope: Q2 — 33 public functions; Q8 — 86 diagnostic codes, QM-01–QM-08; Q1, Q3–Q7 and runtime halves pending |
| M-08 | (e) | `:oracle` (§3.6) | lean-kernel-verify-recorded / :source-indexed | `README.md:48-51`; `lexlean verify` accepts the product model with exact axiom policy on every declaration. Assumption: recorded by the repo; not re-run |
| M-09 | (a) | `:oracle` | source-index-lookup / :source-indexed | `lexlean.lock:1-5`; `lexlean/lock/2`, language 1.2, `leanprover/lean4:v4.32.1`. Note: toolchain differs from LexLean main's v4.32.2 by design, not a mismatch |
| M-10 | (a) | `:oracle` | source-index-lookup / :source-indexed | `prismpm.lock` (SDK `0.3.0`, 258,608 bytes); `README.md:71-73`; `just vv` and `prismpm check` pass on it |
| M-11 | (a) | `:oracle` | source-index-lookup / :source-indexed | `CONFORMANCE.md:1-8`; `model/ids.toml` (252 ids); `CONFORMANCE.md` is `@generated`, must not be hand-edited |
| M-12 | (b) | `:oracle` | documented-claim / :source-indexed | `CONFORMANCE.md:10-16`; honesty levels `some-true` / `build` / `open` |
| M-13 | (a) | `:oracle` | source-index-lookup / :source-indexed | `crates/` + `src/` listings; `nfc-oracle`, `nfc-tables`, `quality-map`, `negative-fixtures`, `conformance`, `model`, `build-id` |
| M-14 | (c) | `:oracle` | proposed-milestone / :unresolved | `README.md:74`; v0.1.0 tracked in #20 |

### 4.4 PrismPM (P-01–P-10) — `93f5640c…`

| ID | Kind | Payload | `:method` / `:verdict` | `:proof-term` pin; preserved notes |
| --- | --- | --- | --- | --- |
| P-01 | (b) | `:oracle` | documented-claim / :source-indexed | `SPEC.md:4629`; `CONFORMANCE.md:88`; EX-01 `lean4-prod` exports compilable LCNF, level `build`. Assumption: export implementation not read; stays (b) |
| P-02 | (b) | `:oracle` | documented-claim / :source-indexed | `README.md` (Technical model and release boundaries); closed `.lex.tex` graph → snapshot → Lean checks → `lean4-prod` exports only named verified roots. Assumption: generators not executed |
| P-03 | (c) | `:oracle` | proposed-milestone / :unresolved | `README.md`; `RELEASE-STATUS.md:3-6`; scope: v0.4.0 NOT an accepted production release; all six obligations mandatory as of 6 Oct 2026 |
| P-04 | (d) | `:oracle` | recorded-measurement / :source-indexed | `RELEASE-STATUS.md:11-15,27-33`; scope: PR #48 first `just vv` passed all 15 gates (rev `08861e3…`); second invocation cancelled at GitHub 6 h limit; PR not accepted. Not a two-pass receipt |
| P-05 | (d) | `:oracle` | recorded-measurement / :source-indexed | `VERIFICATION.md:4-24`; scope: branch `guest/binary-profile`, WSL Ubuntu 26.04, Rust 1.97.1, Node 22.22.2; HO-49 6, HO-50 6, HO-44/45/47/48/49/50 passed, lib 168 passed, spec 142, verify 264, conformance 86. Not on main; not re-run |
| P-06 | (b) | `:oracle` | documented-claim / :source-indexed | `SPEC.md:4639-4656` (VR-01–VR-12, §8); empty observed axiom sets for all PrismPM-owned theorems. Obligation: no single named theorem with a recorded kernel pass was found — no (e) row is claimed for PrismPM |
| P-07 | (a) | `:oracle` | source-index-lookup / :source-indexed | `lexlean.lock:1-5` (2,695 bytes); `leanprover/lean4:v4.32.2`; `compiler_semantics 4b3ed237…`. Note: no `prismpm.lock` at repo root at this revision |
| P-08 | (a) | `:oracle` | source-index-lookup / :source-indexed | `crates/` + `sdk/npm/` listings; `conformance`, `model`, `prismpm`; `spec`, `verify`, `conformance`, `prism-code`, `lean-prover` |
| P-09 | undetermined | **no standalone record** (M8) | — | Carried as `:obligations` on the P-01 and P-06 records: `SPEC.md:1361` cites `language/lcnf-1.2/tooling/src`, absent from the tree at this revision; adapter location untraced; do not claim the PrismPM-side LCNF adapter exists |
| P-10 | (c) | `:oracle` | proposed-milestone / :unresolved | `RELEASE-STATUS.md:17-26,35-44`; Foundry / Browser profile / crates.io publication open; PP2011 closed; publication deferred until Foundry is published and verified |

### 4.5 compression / UORC (C-01–C-11) — `f3587217…`

| ID | Kind | Payload | `:method` / `:verdict` | `:proof-term` pin; preserved notes |
| --- | --- | --- | --- | --- |
| C-01 | (a) | `:oracle` | source-index-lookup / :source-indexed | `README.md:17`; shipped `uorc` CLI, Rust library, WASM client on GitHub Pages |
| C-02 | (a) | `:oracle` | source-index-lookup / :source-indexed | `README.md:17`; per-frame context-mixing coder portfolio, consolidated model states, x86 branch filter, reference frames, raw archive kept when not larger. Assumption: coder portfolio not executed |
| C-03 | (b) | `:oracle` | documented-claim / :source-indexed | `README.md:17`; "coding rules are LexLean definitions exported to certified Rust; native ports write byte-identical archives". Assumption: byte-identity not verified in extraction |
| C-04 | (e) | `:oracle` (§3.6) | lean-kernel-verify-recorded / :source-indexed | `UORC-VARINT.md:10`; ULEB128 axiom policy: computational entry points empty axiom sets; proof declarations exact kernel-audited subset (`propext`, `Quot.sound`, `Classical.choice`); no additional axiom/admitted proof. Obligation: kernel audit not re-run; doc is `@generated` from the UORC LexLean authority graph |
| C-05 | (a) | `:oracle` | source-index-lookup / :source-indexed | `UORC-VARINT.md:12-30`; shortest ULEB128, ≤10-byte prefix decode, u64 domain, per-byte error order. Assumption: LexLean source listed, not fully read; filed (a) on the doc's authority statement |
| C-06 | (b) | `:oracle` | documented-claim / :source-indexed | `README.md` (Evidence classification); 11 evidence kinds. Assumption, quoted verbatim: "Registered ledger entries are obligations, not current-build execution receipts" — this row is itself the warning that UORW records are obligations, not receipts |
| C-07 | (d) | `:oracle` | recorded-measurement / :source-indexed | `README.md:65-66`; scope: `UC-PERF-01` = `measured_target_unmet`, `UC-REC-01` = `not_measured`. Obligation (C-11): no numeric ratios/timings found in inspected text; `docs/governance/claim-disposition-evidence.md` NOT inspected |
| C-08 | (c) | `:oracle` | proposed-milestone / :unresolved | `README.md` (Claim boundaries; Evidence and dependency boundaries); record status future-gated on external acceptance |
| C-09 | (a) | `:oracle` | source-index-lookup / :source-indexed | `lexlean.lock:1-5`; `lexlean.pin.json`; pin is branch commit `c06c769c…`, NOT LexLean main HEAD `8d3ab0a5…` — differs by design |
| C-10 | (a) | `:oracle` | source-index-lookup / :source-indexed | `crates/` + `src/` listings; `conformance`, `engine`, `figures`, `frontier`, `model`, `uorc`, `uorc-wasm` |
| C-11 | undetermined | **no standalone record** (M8) | — | Carried as `:obligations` on the C-07 record (see C-07) |

### 4.6 Lattice-diagram node absences (manifest §7) — six `:oracle` records

The key finding — none of the four repos implements any lattice
piece — is preserved as first-class records, not just as prose.
Each is `:method "extraction-search"`, `:verdict :source-indexed`,
`:kind-status "d-measured-result"`, `:proof-term
"audit/lexlean-invariants.md §7"`, `:scope` = the search coverage,
with the §9 limits in `:assumptions`. A zero-hit search result is
a measured outcome of the extraction search, not an open question,
hence (d) and not `:unresolved`.

| Diagram node | `:proposition` (summary) | `:scope` |
| --- | --- | --- |
| FCA Context (G, M, I) bitsets | ABSENT in all four repos (zero word-boundary hits for "formal concept" / "concept lattice" / "FCA"; bare-"FCA" hits were hex-hash false positives) | Searched: lexlean-mcp, compression, PrismPM (full), LexLean inspected subset. NOT content-searched: LexLean tests/, examples/, bootstrap/, compiler/, stdlib/, language/ remainder |
| Galois Closure (↑ ↓ bitwise AND) | ABSENT in all four repos ("galois" hits in PrismPM were vendored crypto test-vector JSON — Galois-field arithmetic, not a lattice Galois connection; LexLean `*.closure.json` are lexicon-closure oracles, a different "closure") | Same coverage as above |
| ⊥ & Kernel K (spectral residue) | ABSENT as such. Spectral power iteration exists only in the reference files (R-04/R-07); no "Kernel K" / spectral-residue object is defined anywhere; ⊥ exists only as the trash partition (R-02/R-08) | Same coverage as above |
| Inductive Family (indexed Σ-types) | ABSENT as a lattice piece. Nearest neighbor L-12 (`splitUnchanged`) is kernel-verdict reuse, not an indexed Σ-type realization. No Σ-type encoding is written in any reference file either | Same coverage as above |
| Recursor / NbE (canonical normal) | ABSENT in all four repos (zero hits for "NbE" / "normalization by evaluation"). Lisp `galois-close` doc calls closure a "Canonical normal form" — NOT NbE. No NbE implementation exists in the reference files either | Same coverage as above |
| Empty (⊥) Type (QTT weight) | ABSENT in all four repos (zero hits for "quantitative type theory" / word-boundary "QTT"). No QTT weight is defined in any reference file | Same coverage as above |

Bottom line carried by these records: the FCA/Galois/spectral/
inductive machinery exists ONLY in Ahmad's four reference files.
LexLean's LCNF subsystem (L-01–L-04) is the closest real machinery
— a Lean-compiler normal-form extraction boundary — and it is NOT
FCA/Galois/NbE/QTT.

## 5. The three correctness kinds — kept apart

This mapping distinguishes three kinds of correctness. Conflating
them is the promotion error the mapping is built to prevent.

- **Component correctness.** Each lattice operator as code in a
  reference file (`intent-up`, `extent-down`, `galois-close`,
  `next-concept`, `lattice-jaccard`, `power-iter-top`,
  `classify-inductive`) and each external row as read in the
  extraction. Carried by the `:artifact` / `:oracle` (a) rows.
  "Correct" here means only "the code as read does the thing the
  row states". No proof of the Galois laws (idempotence,
  extensivity, monotonicity) exists in the extraction, and none is
  claimed by this mapping.
- **Composition correctness.** The lattice as a composed pipeline
  (FCA context → Galois closure → NextClosure enumeration →
  Jaccard/power-iteration ranking → classify routing). **NOT
  established.** Evidence against a naive composition claim:
  `intent-up` / `extent-down` are duplicated in `lattice.rkt` and
  `next-closure.rkt` with different signatures (one takes `words`,
  the other `m`); the Lisp uses 64-bit words against Racket's
  60-bit words; no composed pipeline file exists; the diagram
  (`proofs/formal/lexlean-lattice.svg`) asserts the pipeline shape
  only. The mapping carries this as `:obligations` on the artifact
  records, never as a composed claim.
- **Artifact refinement.** The UORW record faithfully records the
  manifest row (receipt binding + file digests + kind-status +
  assumptions + obligations). This is what the ledger properties
  in §6 actually establish. A green chain means the record is
  intact and in order — not that the invariant holds. A green
  `:oracle` record for a (b) documented claim refines the claim
  into the ledger; it does not make the claim implemented. A green
  record for an (e) row refines the repo's recorded gate outcome;
  it does not re-run the gate.

## 6. Ledger properties (formal statements + live evidence)

All three properties are stated under their precise assumptions.
None is claimed unconditionally. The evidence is the actual output
of the commands run for this mapping (Appendix B).

### Property 1 — Append preservation

**Statement.** Let C be a chain with N records with
`verify-chain(C) = {:objects N, :head H, :verified true}`. Let
`(kind, payload)` pass `validate-payload` (including the §0
extension when the payload opts in with `:mapping
"lexlean-invariant-lattice"`). Then `append-record` returns a
record R with `:sequence N`, `:prev-hash H`, and `:entry-hash`
= SHA-256 over the 113-byte envelope
`D ‖ C ‖ I ‖ K ‖ H_{i-1} ‖ P_i`, and the resulting chain C'
satisfies: (i) C' has N+1 records; (ii) records 0..N−1 of C' are
byte-identical to C; (iii) `verify-chain(C')` is green with head
`R.entry-hash`; (iv) `R.payload-hash` =
SHA-256(`canonical-bytes(payload)`).

**Precise assumptions.**
- (A1) SHA-256 is collision-resistant: the envelope binds the
  domain separator, chain id, sequence, opcode, previous
  entry-hash, and payload digest, so R commits to exactly this
  payload at exactly this position.
- (A2) Single-writer appends: no concurrent `append-record`
  calls and no direct edits to `chain.bin` between the pre-append
  verify and the write. `ledger.janet` performs no file locking;
  two racing appends could both read the same tip and produce
  two records with the same sequence.
- (A3) The pre-append verify passed. `append-record` verifies the
  chain green first and refuses to append otherwise (proven by
  the test suite: "append-record refuses a tampered chain").
- (A4) The payload passes `validate-payload`. A missing required
  key — including a missing lexlean extension key on an opted-in
  payload — is an error and nothing is appended (proven in the
  demo: two rejected payloads left the chain at 4 records).
- (A5) Canonical serialization is deterministic (key-order
  independent). Proven in the demo: the R-08 payload digests
  identically under two key orders
  (`ebf73b8b…`, key-order independent: true), and by the existing
  suite (102/102).

**What it does NOT say.** Append preservation proves the payload
bytes were committed in order. It does not prove any claim inside
the payload is true.

### Property 2 — Predecessor continuity

**Statement.** For a chain of N records, for all i in 1..N−1:
`rec[i].prev-hash = rec[i-1].entry-hash`; `rec[0].prev-hash` is
64 zeros; sequences are exactly 0..N−1 in order with no
duplicates. `verify-chain` checks all three and lists any failure
by sequence number.

**Precise assumptions.**
- (B1) `chain.bin` is read in full, in file order.
- (B2) Each record's entry-hash recomputes from its stored
  payload via the 113-byte envelope with the same chain id and
  the same SHA-256 implementation.
- (B3) **No wholesale history replacement.** `verify-chain`
  detects in-place tampering of any record (a changed payload or
  entry-hash breaks the recomputation or the next record's prev
  link — proven by the suite: tampered entry-hash → verify fails
  naming seq 1). But a fully re-derived chain with recomputed
  hashes would still verify. Tamper-evidence against wholesale
  replacement requires an external anchor (a published/signed
  checkpoint file); that is out of scope for `verify-chain`
  itself (see the `checkpoint` comment in `ledger.janet`: "a hash
  chain provides tamper evidence, not write-once storage"). The
  freeze seal (seq 52–53) is the anchor for the current 54
  records; it was not re-sealed or touched here.

**Live evidence.** Production: `uorw: 54 records, head
597f3a15…, verified true`. Demo chain: 4 records, every prev-hash
links: true.

### Property 3 — Replay

**Statement.** `replay(dir)` recomputes `pd_i` =
SHA-256(`canonical-bytes(payload_i)`) and `eh_i` = envelope-hash
for each record in order, and returns `identical = true` iff for
every i: `pd_i` equals the stored `:payload-hash`, `eh_i` equals
the stored `:entry-hash`, and the prev-hash link holds — and the
recomputed entry-hash tuple equals the stored tuple.

**Precise assumptions.**
- (C1) The same canonical serialization and SHA-256 as at append
  time.
- (C2) The same chain id (`ceb3619f…`, SHA-256 of
  `"universal-object-reference-worm:uorw-v1"`).
- (C3) **Replay is record integrity only, NOT re-execution**
  (`replay.janet` says so explicitly). It does not re-run
  Racket/Lean/Lisp, does not re-check any (e) kernel gate, and
  does not re-derive any lattice concept. An (e) row's
  `kernel_verified` status rests on the source repo's recorded
  gate, never on UORW replay. `computational-replay` (G03) is a
  separate, stronger check that ADMITs only on state-digest
  equality — and it is zeta-specific (§7.1), so it does not cover
  lexlean records at all.

**Live evidence.** Production: `uorw: replay 54 records,
identical true`. Demo chain: `replay: 4 records, identical true`.
Test suite: tampered chain → `identical false` with mismatches
listed.

## 7. What this mapping does NOT do

### 7.1 Computational replay does not cover lexlean records

`replay.janet`'s `computational-replay` (G03) is zeta-specific.
Its resolve step reads artifacts at `root/<ref>`, theorems at
`proofs/grh-compact/<file>`, the OWL at `<owl-ref>`, and the WASM
module from `:module-hex`. A lexlean `:theorem` record (whose
`:file` is e.g. `VERIFICATION.md`, not under
`proofs/grh-compact/`) or a lexlean `:artifact` record (whose
`:ref` is an external-clone file not in this repo) would be
counted **unresolved** and the replay would REJECT at the resolve
step. This mapping does NOT modify `replay.janet` — the
computational architecture is frozen for this task. Coordinator
decision required before any lexlean `:theorem` / `:artifact`
record is appended to the production chain: either scope the
resolve step to zeta records or extend it for lexlean records.
Hash-chain replay (`replay` / `verify-chain`) is kind-agnostic
and is unaffected.

### 7.2 Schema validation is append-time only (proven by the production chain)

`verify-chain` and `replay` recompute hashes; they never call
`validate-payload`. The production chain proves it: seq 2–3
`:theorem` records lack `:dependencies` / `:proof-reference`;
seq 8–13 `:oracle` records lack `:method` / `:scope`; seq 14
`:search` lacks `:epochs` / `:candidate-set-digest` / `:mode` /
`:survivors`; seq 18 `:graph` lacks the tensor fields; seq 26
(lisp-eval `:oracle`) carries `:verdict :` — an empty keyword —
yet the chain verifies green and replays identical. The schemas
evolved after those records were appended, and nothing
re-validates them. Consequences: (a) the §0 extension likewise
gates **future appends only** — it cannot retroactively validate
records already in the chain; (b) a future schema change cannot
invalidate the 54 records; (c) hash verification is a check on
bytes, not on semantic validity — a record can verify green while
carrying a meaningless verdict, which is why the lexlean
`:kind-status` discipline (§3 M7) matters at the producer, not
at the verifier.

### 7.3 Nothing was appended, pushed, or re-sealed

No lexlean record was appended to `uorw/ledger` in this task
(the mapping defines the payloads; appending them is the
coordinator's decision, subject to §7.1). No push was made. The
freeze seal (seq 52 `:artifact` `audit/freeze-k1-k124.jdn`, seq 53
`:checkpoint` operation `freeze-k1-k124`) is untouched; the head
is unchanged at `597f3a15…`. K68–K70 quarantined worm runtime was
not incorporated.

## 8. What could not be verified

- **D-1 (sha drift):** `lattice.rkt` and `next-closure.rkt` changed
  after extraction (manifest shas stale; current shas in §1). The
  mapping uses current bytes; the manifest must be re-pinned
  before append.
- **D-2 (racket vanished — CORRECTED 2026-11-28):** `/usr/bin/racket`
  is present (Racket v8.10); all five Racket files typecheck + run
  exit 0 and both smoke tests pass, 0 failures. R-09 VERIFIED (kind
  (d)); see §1 D-2.
- **R-08 compile:** "compiles exit 0" is per the 2026-11-28 ~01:16
  PST directive; not re-verified in this mapping (no Lean
  toolchain was invoked).
- **No Alloy rows:** no Alloy result or scope bound exists in the
  inputs (M10). The carrier is defined; zero rows are recorded.
- **L-16:** LexLean `examples/` (3,015 files) not inspected.
- **P-09:** PrismPM SPEC cites an LCNF adapter path absent from
  the tree; unresolved, carried as an obligation only.
- **C-11:** compression benchmark numbers not found in inspected
  text; `docs/governance/claim-disposition-evidence.md` not
  inspected.
- **LexLean unsearched subtrees:** `tests/`, `examples/`,
  `bootstrap/`, `compiler/`, `stdlib/`, `language/` remainder
  were NOT content-searched (§9 of the manifest). A lattice piece
  hiding in an example or test fixture cannot be ruled out from
  this extraction — every §4.6 absence record carries this limit
  in `:assumptions`.
- **No GitHub issue discussion was read** (issue numbers come from
  the repos' own README/SPEC text).
- **PrismPM "galois" hits** in vendored JSON test vectors were
  inspected as filenames only, not line by line (manifest §9).
- **Janet binary location:** `janet` is not on this host's PATH;
  the binary used was `~/workspace/.tools/janet-src/build/janet`
  (the path `verify.sh` expects). `~/.tools/janet-src/` does not
  exist; the source tree is under `~/workspace/.tools/janet-src/`.

## Appendix A — Demo script (verbatim, run from /tmp)

Scratch-only: `/tmp/lexlean-uorw-demo.janet`. It appends the §3.5
R-08 `:theorem`, the §3.6 L-13 `:oracle`, and the §3.2
`lattice.rkt` `:artifact` to a fresh ledger under `/tmp`, proves
the two rejections, and checks all three §6 properties. It never
touches `uorw/ledger`. Run with
`JANET_PATH=/home/hatch/workspace/zeta-mirror
~/workspace/.tools/janet-src/build/janet
/tmp/lexlean-uorw-demo.janet`. Real output (second run, after a
one-line demo-script comparison fix — array vs tuple equality,
not a ledger issue):

```
chain-id: ceb3619f7cf1e44a5426ab8dd6d550b38ed39099191217561794179508753d4c
R-08 payload-digest: ebf73b8b4e4eb57e948ab48a26d832361429d47f7d61cca63545b87b84ac3d81
R-08 digest key-order independent: true
R-08 appended seq 1 entry-hash c988f70230b34656cf134dc5c68ec02eef444645f40d1641afa3b350f58d7896
L-13 receipt-hash: sha256:494220af7a545cca48330d256b674131b4ef906373d98a36a6d2d8d0410b6216
L-13 payload-digest: c914deab974fdccb5e643d9aa28c47bd10332b55013bf59162d179c3cbf00303
L-13 appended seq 2 entry-hash e8171717406fbb58c439fc2c10226e4adb0eb5d49fa3878e94aef27ca3764eb2
lattice.rkt artifact appended seq 3 payload-digest 07750608eb6fdd27bc913805a9e2dfe271d97123312ec2a2f49a16dfd0535787
missing :kind-status rejected: true (lexlean payload for oracle is missing required key: kind-status)
bad kind-status vocabulary rejected: true (lexlean payload for oracle has kind-status outside the manifest vocabulary: kernel_verified)
chain length after rejections: 4
verify-chain: 4 records, head 86ca3b9bb8fae5fdac629e1f1b0a4eaae2fafcd03132b6d57d83859ac8c28507, verified true
head: seq 3 86ca3b9bb8fae5fdac629e1f1b0a4eaae2fafcd03132b6d57d83859ac8c28507
replay: 4 records, identical true
append preservation: sequences 0..3 in order: true
predecessor continuity: every prev-hash links: true
```

```janet
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# /tmp demo only (NOT part of the repo): exercises the lexlean
# mapping extension in uorw/canonical.janet against a scratch
# ledger under /tmp. Nothing here touches uorw/ledger.
# Run: JANET_PATH=/home/hatch/workspace/zeta-mirror janet /tmp/lexlean-uorw-demo.janet
# (janet binary: ~/workspace/.tools/janet-src/build/janet)

(import uorw/canonical :as can)
(import uorw/uorw :as u)
(import uorw/ledger :as led)
(import uorw/replay :as rep)
(import worm/worm_sha256 :as crypto)

(defn main [& args]
  (print (string "chain-id: " (u/chain-id-hex)))
  (let [tmp (string (or (os/getenv "TMPDIR") "/tmp") "/uorw-lexlean-demo-" (os/getpid))
        _ (led/init-ledger tmp)
        # --- R-08 :theorem (ValidIssue, kind (a)) ---
        r08 {:name "ValidIssue"
             :type "RegId -> ClaimState -> BuildState -> Type"
             :file "proofs/formal/lean/LatticeIssue.lean"
             :line 15
             :file-sha256 "012c7017e8b7353c0e96a0fc849fcffafbb06cf29850ce36893e123ec823c9bd"
             :dependencies ["RegId" "ClaimState" "BuildState"]
             :proof-reference "definitional-only: constructors verified/tracked; classify routes (specMet, failed) to .error; no proof term; no leanchecker/axiom audit recorded"
             :mapping "lexlean-invariant-lattice"
             :invariant-id "R-08"
             :kind-status "a-implemented"
             :source-repo "zeta-mirror-working-tree"
             :source-revision "50bd20f+untracked"
             :assumptions ["Lean file is definitional only: no simp, no by decide"
                           "Compiles exit 0 per the 2026-11-28 ~01:16 PST directive; NOT re-verified in this extraction"]
             :obligations ["no leanchecker replay recorded for this file"
                           "no #print axioms audit recorded for this file"]}
        # Determinism: same entries, different insertion order.
        r08-reordered {:obligations (get r08 :obligations)
                       :assumptions (get r08 :assumptions)
                       :source-revision (get r08 :source-revision)
                       :source-repo (get r08 :source-repo)
                       :kind-status (get r08 :kind-status)
                       :invariant-id (get r08 :invariant-id)
                       :mapping (get r08 :mapping)
                       :proof-reference (get r08 :proof-reference)
                       :dependencies (get r08 :dependencies)
                       :file-sha256 (get r08 :file-sha256)
                       :line (get r08 :line)
                       :file (get r08 :file)
                       :type (get r08 :type)
                       :name (get r08 :name)}
        d1 (can/payload-digest r08)
        d2 (can/payload-digest r08-reordered)]
    (print (string "R-08 payload-digest: " d1))
    (print (string "R-08 digest key-order independent: " (= d1 d2)))
    (let [rec (led/append-record tmp 2 r08)]
      (print (string "R-08 appended seq " (get rec :sequence)
                     " entry-hash " (get rec :entry-hash))))
    # --- L-13 :oracle (kind (e)) with computed receipt-hash ---
    (let [receipt-table {:invariant-id "L-13"
                         :source-repo "UOR-Foundation/LexLean"
                         :source-revision "8d3ab0a55a3d4ac6357403c03760e79c5d22f64a"
                         :file "VERIFICATION.md"
                         :line "33-48"
                         :kind-status "e-kernel-verified"}
          receipt (string "sha256:" (crypto/sha256 (can/canonical-bytes receipt-table)))
          l13 {:proposition "Every §31 conformance ID is level build, validated against its oracle by conformance_<id>; lexlean verify attestation records toolchain hashes, per-process records, and per-declaration observed axiom sets; attestation ID recomputed by conformance_vr_14"
               :proof-term "VERIFICATION.md:33-48 (LexLean 8d3ab0a5)"
               :verdict :source-indexed
               :receipt-hash receipt
               :method "lean-kernel-verify-recorded"
               :scope "source-level; LexLean repo gate (Lean kernel + leanchecker replay + #print axioms audit) as recorded; not re-executed here"
               :mapping "lexlean-invariant-lattice"
               :invariant-id "L-13"
               :kind-status "e-kernel-verified"
               :source-repo "UOR-Foundation/LexLean"
               :source-revision "8d3ab0a55a3d4ac6357403c03760e79c5d22f64a"
               :assumptions ["kernel-verified as recorded by the repo's own gate"
                             "NOT re-executed in this extraction"]
               :obligations []}
          rec (led/append-record tmp 6 l13)]
      (print (string "L-13 receipt-hash: " receipt))
      (print (string "L-13 payload-digest: " (get rec :payload-hash)))
      (print (string "L-13 appended seq " (get rec :sequence)
                     " entry-hash " (get rec :entry-hash))))
    # --- lattice.rkt :artifact (R-01..R-04, kind (a)) ---
    (let [art {:ref "lattice/lattice.rkt"
               :oid "sha256:1a3fb2acd5584318e75555267e3dabcb39f974e9605986b9be2187d590b9cb41"
               :bytes 6717
               :mapping "lexlean-invariant-lattice"
               :invariant-id ["R-01" "R-02" "R-03" "R-04"]
               :kind-status "a-implemented"
               :source-repo "zeta-mirror-working-tree"
               :source-revision "50bd20f+untracked"
               :assumptions ["code present and read in the extraction; file bytes are the CURRENT working-tree bytes (sha drift resolved 2026-11-28; manifest re-pinned to current bytes)"
                             "Racket 8.10 typecheck + run exit 0 (R-09, measured (d) 2026-11-28)"
                             "60-bit FxVector words; WORD-MASK keeps every word a non-negative Fixnum"]
               :obligations ["R-02: occurrence-typing dispatch tested 2026-11-28 - intact file typechecks; BotTrash-clause omission still typechecks (exit 0), so omission is NOT checker-enforced"
                             "no composed pipeline exists: intent-up/extent-down duplicated in next-closure.rkt with different signatures"]}
          rec (led/append-record tmp 1 art)]
      (print (string "lattice.rkt artifact appended seq " (get rec :sequence)
                     " payload-digest " (get rec :payload-hash))))
    # --- rejections: the extension refuses bad lexlean payloads ---
    (let [[ok res] (protect
                     (can/validate-payload :oracle
                       {:proposition "p" :proof-term "t" :verdict :unresolved
                        :receipt-hash "sha256:00" :method "m" :scope "s"
                        :mapping "lexlean-invariant-lattice"
                        :invariant-id "X-01"
                        :source-repo "r" :source-revision "rev"
                        :assumptions [] :obligations []}))]
      (print (string "missing :kind-status rejected: " (not ok) " (" res ")")))
    (let [[ok res] (protect
                     (can/validate-payload :oracle
                       {:proposition "p" :proof-term "t" :verdict :unresolved
                        :receipt-hash "sha256:00" :method "m" :scope "s"
                        :mapping "lexlean-invariant-lattice"
                        :invariant-id "X-01" :kind-status "kernel_verified"
                        :source-repo "r" :source-revision "rev"
                        :assumptions [] :obligations []}))]
      (print (string "bad kind-status vocabulary rejected: " (not ok) " (" res ")")))
    (print (string "chain length after rejections: " (length (led/read-chain tmp))))
    # --- ledger properties on the demo chain ---
    (let [v (led/verify-chain tmp)]
      (print (string "verify-chain: " (get v :objects) " records, head " (get v :head)
                     ", verified " (get v :verified))))
    (let [h (led/head tmp)]
      (print (string "head: seq " (get h :sequence) " " (get h :entry-hash))))
    (let [r (rep/replay tmp)]
      (print (string "replay: " (get r :objects) " records, identical " (get r :identical))))
    (let [v (led/verify-chain tmp)
          chain (led/read-chain tmp)]
      (print (string "append preservation: sequences 0.."
                     (- (length chain) 1) " in order: "
                     (= (tuple ;(map (fn [rec] (get rec :sequence)) chain))
                        (tuple ;(range (length chain))))))
      (print (string "predecessor continuity: every prev-hash links: "
                     (do (var ok true)
                         (var prev u/zero-hash)
                         (each rec chain
                           (when (not= (get rec :prev-hash) prev) (set ok false))
                           (set prev (get rec :entry-hash)))
                         ok))))))
```

## Appendix B — Commands run (exact, real outputs)

Janet binary: `~/workspace/.tools/janet-src/build/janet`
(`janet` is not on PATH). All from `~/workspace/zeta-mirror/`
unless noted.

1. `janet main.janet uorw verify` →
   `uorw: 54 records, head 597f3a151fce1375232e0c009a84b473ea3ff489b704743049e88a7a591f114c, verified true`
2. `janet main.janet uorw head` →
   `uorw: head seq 53 597f3a151fce1375232e0c009a84b473ea3ff489b704743049e88a7a591f114c`
3. `janet main.janet uorw replay` →
   `uorw: replay 54 records, identical true`
4. `janet uorw/tests/test-uorw.janet` (before and after the
   `canonical.janet` extension) → `CHECKS 102/102 FAILURES 0`
   both times; chain-id
   `ceb3619f7cf1e44a5426ab8dd6d550b38ed39099191217561794179508753d4c`.
5. Demo script (Appendix A) → full output quoted in Appendix A;
   exit 0.
6. `sha256sum` / `wc -l` / `stat` on the four reference files, the
   manifest, and the three (e) recording files in the scratch
   clones (§1, §3.6). `grep -n` line re-pins (§1).
7. Chain inspection (read-only `grep` on `uorw/ledger/chain.bin`):
   kind counts genesis 1, artifact 9, checkpoint 5, graph 2,
   oracle 14, search 8, theorem 13, wasm 2 (54 total); zero hits
   for `lexlean` / `lattice` / `galois` — no lexlean record exists
   in the production chain yet.
8. `racket test-lattice.rkt` — RUN 2026-11-28 (independent
   reproduction, Part 2; CORRECTS the mapping-time "absent" report):
   `/usr/bin/racket` is Racket v8.10 [cs]; `racket
   lattice/lattice.rkt`, `lattice/next-closure.rkt`,
   `lattice/hasse.rkt`, `lattice/lexlean-chain.rkt`,
   `lattice/compiler_manifest.rkt` all exit 0;
   `lattice/test-lattice.rkt` and `lattice/test-hasse.rkt` exit 0,
   0 failures.
