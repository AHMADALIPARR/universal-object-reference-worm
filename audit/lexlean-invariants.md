<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# LEXLEAN SYMBOLIC INVARIANT LATTICE — source-linked invariant manifest

Worker 0 of 5 (source-grounded extraction). Ordered by Ahmad 2026-11-28
~01:09 PST; lattice-diagram update 2026-11-28 ~01:09 PST; Ahmad's
reference-implementation directive 2026-11-28 ~01:16 PST.
Authoritative lattice structure: `proofs/formal/lexlean-lattice.svg`
(FCA Context (G, M, I) bitsets → Galois Closure (↑ ↓ bitwise AND) →
⊥ & Kernel K (spectral residue); Inductive Family (indexed Σ-types) →
Recursor / NbE (canonical normal) → Empty (⊥) Type (QTT weight)).

No push was made. Nothing was written to `.github/workflows/`, the 999
preserved bridge originals, the freeze seal, or the contract
coordinator's files. Zero Python. Extraction only: read-only inspection
of shallow clones plus Ahmad's own in-repo / pasted reference files.

## 0. Kind discipline (strict)

- (a) implemented behavior — code or configuration read in the source
  that does the thing.
- (b) documented claim — a statement in a README / SPEC / CONFORMANCE /
  generated doc. Not an implementation by itself.
- (c) proposed milestone — scoped future work, an open issue, a release
  criterion not yet met.
- (d) measured result — a number / outcome recorded in the repo as the
  result of a run. Recorded here as the repo states it; NOT re-executed
  in this extraction.
- (e) kernel-verified proposition — a Lean kernel check (elaborate +
  `leanchecker` replay + `#print axioms` audit) recorded as having
  passed. Nothing is marked (e) on the strength of a spec requirement
  alone.
- undetermined — kind could not be fixed from the source; reason given.
  Never guessed.

## 1. Pinned revisions (all four verified)

Clones live outside the repo tree at
`~/workspace/.scratch/lexlean-extract/`. HEAD was verified by reading
each clone's `.git/HEAD` + ref file (not by trusting the clone log).

| Repo | Pinned HEAD (ordered) | HEAD actually inspected | Match |
| --- | --- | --- | --- |
| UOR-Foundation/LexLean (main) | `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a` | `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a` ("Merge #622: record accepted contributor evidence") | YES |
| UOR-Foundation/lexlean-mcp (main) | `bea7b6dc4cac540b653e13e995b0ddcc320e0b55` | `bea7b6dc4cac540b653e13e995b0ddcc320e0b55` | YES |
| UOR-Foundation/PrismPM (main) | `93f5640c6014c9a4700ec5f5c0069b3f6e50d444` | `93f5640c6014c9a4700ec5f5c0069b3f6e50d444` | YES |
| UOR-Foundation/compression (main) | `f3587217f2a6ee41ee096a0573f18f38221957a8` | `f3587217f2a6ee41ee096a0573f18f38221957a8` | YES |

Clone shapes: LexLean `--depth 1 --filter=blob:none --no-checkout`,
then sparse checkout of `crates/lexlean/src`, `crates/conformance/src`,
`language/lcnf-1.2`, `tests/lcnf`, `model`, `schemas`, `lean` + root
docs only (401 files, 26 MB — the full tree is 12,044 files, ~1.3 GB).
The other three are full `--depth 1` checkouts: lexlean-mcp 2,093 files
(28 MB), compression 476 files (69 MB), PrismPM 15,106 files (418 MB).

## 2. Ahmad's own reference implementations (working tree, uncommitted)

Revision for these files is the current working tree, NOT a repo commit:
repo HEAD is `50bd20f`; `git status` shows `lattice/` and
`proofs/formal/lean/LatticeIssue.lean` as untracked (`??`). SHA-256
below is of the file as read in this extraction. All four are kind (a):
the code is present and does what the row states. The Racket files'
typecheck status is VERIFIED (see R-09): Racket v8.10 at
`/usr/bin/racket`; `lattice.rkt`, `next-closure.rkt`, `hasse.rkt`,
`lexlean-chain.rkt` and `compiler_manifest.rkt` all typecheck + run
exit 0 (independent reproduction 2026-11-28; this CORRECTS the
earlier UNVERIFIED record — see the correction note on R-09). That
verifies the files execute; the static-proof claim's limits are in
R-02, not in the presence of the code.

| ID | Invariant statement | Source file + line | Kind | Evidence / notes |
| --- | --- | --- | --- | --- |
| R-01 | Typed inductive constraints: `RegId` (OB-01, SM-23, SP-07), `ClaimState` (SpecMet / OpenIssue), `BuildState` (BuildPassed / BuildFailed), `RawAtom`, `VerifiedIssue` (cannot hold BuildFailed), `TrackedIssue`, `BotTrash` | `lattice/lattice.rkt:21,25,28,31,38,46,53` | (a) | File sha256 `1a3fb2acd5584318e75555267e3dabcb39f974e9605986b9be2187d590b9cb41`, 174 lines. AGPL header lines 2–3. |
| R-02 | `classify-inductive`: (SpecMet, BuildPassed) → VerifiedIssue; OpenIssue → TrackedIssue; (SpecMet, BuildFailed) → BotTrash. Occurrence typing makes the dispatch a static inductive proof per the file's own comment (lines 6–10). | `lattice/lattice.rkt:69–85` | (a) | Code present. Tested 2026-11-28 (independent reproduction): the intact file typechecks + runs exit 0, and a /tmp copy with the BotTrash clause removed ALSO typechecks (exit 0) — the `[else (error ...)]` clause covers exhaustiveness, so branch omission is NOT checker-enforced. This CORRECTS the earlier note ("UNVERIFIED; stated to fail typecheck; not tested"): the file comment does not state omission fails, and the test shows it does not. What occurrence typing does enforce (verified by the successful typecheck) is the per-branch narrowing: within each clause the constructor is only reachable under its guard. |
| R-03 | Bitwise Galois closure over 60-bit FxVector words: `WORD-MASK #x0FFFFFFFFFFFFFFF` keeps every word a non-negative Fixnum; `bitset-and!`, `intent-up` (A↑ = AND over attribute rows), `subset-bitset?`, `extent-down` (B↓), `galois-close` | `lattice/lattice.rkt:91,104,110,117,123,131` | (a) | `WORD-MASK` line 91; `galois-close` lines 131–134 returns `(values extent intent)`. |
| R-04 | Sparse Jaccard-lattice kernel + spectral power iteration: `lattice-jaccard` (intersection/union bit-counts), `power-iter-top` (default 25 iterations, L2-normalized) | `lattice/lattice.rkt:141,154` | (a) | `power-iter-top` lines 154–174, `#:iters [iters 25]`. |
| R-05 | Ganter NextClosure bitset base: `Concept` struct (extent, intent), `words-for`, `last-word-mask`, `make-full-intent`, `bit-set?`, `subset-bitset?` | `lattice/next-closure.rkt:20,30,34,41,49,55` | (a) | File sha256 `798196dbf316e1f9c56e595f3aa0fa9adeb76594c8e4104502b762f125877f03`, 172 lines. AGPL header lines 2–3. |
| R-06 | Galois operators + NextClosure: `extent-down`, `intent-up`, `close-intent` (B↓↑), `lectic-candidate`, `lectic-valid?`, `next-concept`, `all-concepts` enumerating every formal concept in canonical lectic order | `lattice/next-closure.rkt:65,72,84,94,109,122,135` | (a) | `all-concepts` lines 135–144 starts from the top concept (closure of the empty intent) and iterates `next-concept` to exhaustion. "Zero hash-table allocations" is the file's own comment (lines 5–8), not measured here. |
| R-07 | Common Lisp reference: `issue-atom` / `classify-inductive` (total match, contradictions → `:bot`), `bitset-and!`, `intent-up`, `extent-down`, `galois-close` ("Canonical normal form c(A) = (A↑)↓"), `lattice-jaccard`, `power-iter-top` | `~/workspace/.scratch/zeta/lexlean-lisp-primitives.lisp:8,14,32,38,45,53,59,70` | (a) | File sha256 `669bee8c1320fa610f44d47880e46ffe4b7f3cd00b1c04a30f77c9355516e05a`, 85 lines. Pasted by Ahmad 2026-11-28 ~01:15 PST (header comment lines 1–7). No AGPL header on the scratch paste itself. |
| R-08 | Lean counterpart of the same inductive invariant: `RegId` / `BuildState` / `ClaimState` inductives, indexed inductive `ValidIssue : RegId → ClaimState → BuildState → Type` (only `verified` and `tracked` constructors), `classify` routing (specMet, failed) to `.error` (⊥ trash partition). Definitional only: no `simp`, no `by decide` (file comment). | `proofs/formal/lean/LatticeIssue.lean:9,10,11,15,21` | (a) | File sha256 `012c7017e8b7353c0e96a0fc849fcffafbb06cf29850ce36893e123ec823c9bd`, 26 lines. AGPL header lines 1–2. Compiles exit 0 per the 2026-11-28 ~01:16 PST directive; NOT re-verified in this extraction (no `lean`/`lake`/`elan` on this host's PATH). |
| R-09 | Typecheck status of `lattice.rkt` and `next-closure.rkt` | — | (d) | VERIFIED by execution 2026-11-28 (independent reproduction, Part 2; CORRECTS the earlier UNVERIFIED record — Racket was recorded absent, but `/usr/bin/racket` exists: Racket v8.10 [cs]). `racket lattice/lattice.rkt`, `lattice/next-closure.rkt`, `lattice/hasse.rkt`, `lattice/lexlean-chain.rkt`, `lattice/compiler_manifest.rkt` all exit 0 — Typed Racket typechecks at compile time, so exit 0 is the typecheck + run. `lattice/test-lattice.rkt` and `lattice/test-hasse.rkt` exit 0, 0 failures. |

## 3. LexLean — `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a`

Tree: 12,044 files. Inspected in full: root docs (README, SPEC.md,
VERIFICATION.md, CONFORMANCE.md), `model/`, `schemas/`, `lean/`,
`crates/lexlean/src` (160 files), `crates/conformance/src` (155 files),
`language/lcnf-1.2`, `tests/lcnf`. NOT content-searched: `tests/`
(4,480 files), `examples/` (3,015 files), `bootstrap/` (1,233),
`compiler/` (1,230), `language/` remainder (874), `stdlib/` (621),
`crates/` remainder — see §8.

| ID | Invariant statement | Source file + line | Kind | Evidence / notes |
| --- | --- | --- | --- | --- |
| L-01 | Named-root LCNF extraction is implemented: `crates/lexlean/src/production/lcnf.rs` (1,731 lines) — "Named-root extraction through Lean's compiler front end (SPEC.md §22.10)", base-phase `Lean.Compiler.LCNF.toDecl`, no LCNF pass after translation, canonical `lexlean/lcnf-extraction/2` records | `crates/lexlean/src/production/lcnf.rs:1–17` (header comment), constants `EXTRACTION_SPEC` / `INPUT_SPEC` | (a) | File read in sparse checkout. Header comment states the boundary; the module owns the adapter facts. |
| L-02 | LCNF conformance renderer + registry: `lcnf_adapter.rs` (1,401 lines), `lcnf_extract.rs` (2,562 lines), `lcnf_registry.rs` (487 lines) | `crates/conformance/src/lcnf_adapter.rs`, `lcnf_extract.rs`, `lcnf_registry.rs` | (a) | Files present with those line counts; `just calculus` compares the committed project against what these render over `tests/lcnf/registry.json` (VERIFICATION.md). |
| L-03 | LCNF tooling project + closed registry: embedded project `language/lcnf-1.2/tooling/` (lean-toolchain `leanprover/lean4:v4.32.2`), `src/Extract.lex.tex` (15,031 lines), `tests/lcnf/registry.json` (9,408 lines, `"plumbing"` list incl. `Lean.Compiler.LCNF.*` casesOn entries) | `language/lcnf-1.2/tooling/lean-toolchain`, `language/lcnf-1.2/tooling/src/Extract.lex.tex`, `tests/lcnf/registry.json:1–30` | (a) | Registry head read; entries are Lean constant names, not hand-written Lean. |
| L-04 | Normative LCNF boundary (SPEC §22.10): the adapter is the only Lean the extraction runs and is not written as Lean; Lean's compiler behavior is external authority `LEAN-LCNF-4-32-2`, cited and pinned, never a LexLean-proved fact; no user source can supply LCNF, a Lean expression, or a root name; `Lean.Compiler.LCNF.toDecl` in the base phase only | `SPEC.md` §22.10, lines ~10472–10530 (heading + "Authority interface" + "Adapter." paragraphs) | (b) | Normative spec text. The implementation rows are L-01–L-03; this row is the requirement, not the code. |
| L-05 | `lexlean verify` compiles generated Lean under pinned `leanprover/lean4:v4.32.2`, replays every module with `leanchecker`, audits axioms with exact `#print axioms` parsing, publishes a content-addressed attestation | `README.md:59` and `README.md:140` | (a) | The verify command path is implemented (crate `src/verify/` exists in the checked-out tree); the README states the pipeline. The empty-axiom-set recording is also at README.md:140. |
| L-06 | Conformance contract (SPEC §1): an implementation conforms only when all 8 conditions hold — every §31 ID at honesty level `build`, register/scenario/test bijection, all fixtures pass, `just vv` succeeds from a clean checkout, byte-identical oracles, all verification fixtures pass with the pinned Lean toolchain, no public capability shown complete while any branch/error path/artifact/audit is absent | `SPEC.md:14–31` (§1, "Normative force") | (b) | Normative requirement text, incl. "The repository MUST NOT ship a partial implementation under the LexLean 1.0 language identifier." |
| L-07 | Conformance registry: `model/ids.toml` holds 519 `id = ` rows (3,122 lines); SPEC §31 complete registry starts at line 12050 and requires every row copied byte-for-byte into `model/ids.toml` with a `conformance_<id>` Rust test | `model/ids.toml` (519 ids), `SPEC.md:12050–12056` | (a) | Counts measured by `grep -c` in this extraction. Registry artifact exists; whether every one of the 519 currently passes was not re-run. |
| L-08 | Measured: `conformance_rp_20` passed in 16 s on Linux x86-64 (WSL 2) with 30 runtime build files identical; `.github/lean-wasm.sh 0.4.3` on that host took 412 s and produced 35 labelled files; every published file agreed byte-for-byte across two builds, `lexlean.wasm` included | `VERIFICATION.md:56,66` (RP-20 falsifiability record) | (d) | Numbers as recorded in VERIFICATION.md (15,037 lines). Not re-measured here. |
| L-09 | Measured: a compilation run "took 41.22 seconds; these are helper tests without Lean work" | `VERIFICATION.md:223` | (d) | As recorded; not re-measured. |
| L-10 | Version honesty: `0.1.0` is the initial implementation version, `1.0.0` the first release satisfying the complete specification; a `0.1.0` tag does not claim the §30 release criterion; `cargo xtask release-check` reports exactly which parts do not hold; only tag so far is `v0.1.0`, image `ghcr.io/afflom/lexlean:0.1.0` | `README.md` (Install section, "Versions follow SPEC.md §30.1") | (b) | Documented claim. The `release-check` behavior is specified, not executed here. |
| L-11 | Release 1.0.0 satisfying the complete specification | `VERIFICATION.md:31` ("It is refused until 1.0.0") | (c) | Proposed milestone: `just release` is refused until 1.0.0. |
| L-12 | Wasm-prover declaration splitting: an inductive family is never split — if any part changed, all of it is checked (`splitUnchanged` reuses a kernel verdict only for declarations identical under the same imports) | `lean/wasm-prover/driver/Elab.lean:129–130` (comment + `def splitUnchanged`) | (a) | Implemented Lean behavior of the prover driver. NOT a lattice piece: it is about kernel-verdict reuse, not indexed Σ-types, recursor/NbE, or FCA. Recorded here so it is not mistaken for one. |
| L-13 | Every §31 conformance ID is level `build`, validated against its oracle by `conformance_<id>`; `lexlean verify` attestation records toolchain hashes, per-process records, and per-declaration observed axiom sets, its ID recomputed by `conformance_vr_14` | `VERIFICATION.md` ("What the claims mean", lines ~33–48) | (e) | Kernel-verified proposition as recorded by the repo's own gate (Lean kernel + leanchecker + axiom audit). Not re-executed in this extraction. |
| L-14 | Pinned Lean toolchain `leanprover/lean4:v4.32.2` | `lean-toolchain` (whole file, 1 line) | (a) | Configuration fact; the gate enforces it (README.md:71, VERIFICATION.md). |
| L-15 | Compiler crate layout: `crates/lexlean/src/` contains `api`, `artifact`, `backend`, `calculus`, `elaborate`, `grammar`, `ir`, `lexicon`, `production`, `verify`, `gnaf`, `surface`, `source`, `cli.rs`, `lib.rs`, `main.rs` and more | `crates/lexlean/src/` (directory listing) | (a) | Implemented module structure, read from the sparse checkout. |
| L-16 | "Examples that verify under the pinned toolchain" (README section) | `README.md` ("Checked examples" link) | (b) | Documented claim only: `examples/` content (3,015 files) was NOT inspected in this extraction — see §8. |

## 4. lexlean-mcp — `bea7b6dc4cac540b653e13e995b0ddcc320e0b55`

Full `--depth 1` checkout, 2,093 files, 28 MB. Product model is LexLean
language 1.2 (`src/`), built with LexLean v0.4.0, locked in
`lexlean.lock` (`lexlean/lock/2`).

| ID | Invariant statement | Source file + line | Kind | Evidence / notes |
| --- | --- | --- | --- | --- |
| M-01 | One capability is built: the Unicode 17.0.0 NFC decision (#25), registered NF-01 to NF-15, used by path admission | `README.md:27–29` | (a) | "One capability is built" — the README's own status wording. Authorities: UCD 17.0.0 files with SHA-256 in `model/authorities.toml:25–27`. |
| M-02 | AC-07 fixture register FX-01 to FX-08 classifies the 298 negative fixtures of LexLean v0.4.0 at `e0b74b8`, 285 of which reach a tool, each with its expected command result | `README.md:30–32` | (d) | Counts as recorded in the README (298 total, 285 reaching a tool). Not re-counted here. |
| M-03 | Engine tools TL-01 to TL-09 run the fixtures beside the CLI of the same commit; a tool's `result` is built with `lexlean::api::command_result_json`, so tool output and `lexlean --diagnostic-format json --color never <command>` stdout are the same bytes | `TOOLS.md:3–14` (header + "What a tool returns") | (a) | Tool/CLI byte-equality is implemented in the binding, per TOOLS.md. Tests: `cargo test -p repo-model --test tools` and gateway `gateway-tool-tests`. |
| M-04 | Observability model OB-01 to OB-10 is modeled (telemetry record types, redaction as a type, 8 SLIs, alert predicates, trace context, closed notification set) — but "Nothing is emitted and no alert fires yet; both wait for the verify task (#11) and the host (#17)" | `README.md:33–38` | (b) | Documented model + explicit not-built statement. The model existing is (a)-adjacent, but the row is filed (b) because the observable behavior (emission/alerts) does not exist. |
| M-05 | Not built yet: the store waits for verification and signing (#11); the generated host adapter and `gateway` binary wait on PrismPM#216 and MCP#14; stdio, MCP Apps and remote authorized deployment wait for oracles of their own (UOR-Foundation/MCP#15); v0.1 scoped to Streamable HTTP on loopback, one principal, no authorization | `README.md:39–44, 75–80` | (c) | Proposed milestones / open issues. |
| M-06 | One threat-model measurement executed: R5 path escape (#14), by admission rows NF-09, NF-12 and DL-01 to DL-04, registered as SM-01; the symlink clause of its control waits for materialization (#9); the other eight controlled risks stay pending | `README.md:63–66` | (d) | A single executed measurement, as recorded. The pending remainder is (c)-flavored but filed here under the measured row. |
| M-07 | Two quality-model measures executed (#15): Q2 — each of the 33 public functions of LexLean's stable API reaches one tool or states why none does; Q8 — each of its 86 diagnostic codes is explained (QM-01 to QM-08, `crates/quality-map`); Q1, Q3–Q7 and the runtime halves of Q2/Q8 stay pending | `README.md:67–70` | (d) | Measured as recorded (33 functions, 86 codes). |
| M-08 | `lexlean verify` accepts the product model with an exact axiom policy on every declaration | `README.md:48–51` | (e) | Kernel-verified proposition as recorded by the repo (exact axiom policy on every declaration). Not re-run here. |
| M-09 | Pinned LexLean: `lexlean.lock` — spec `lexlean/lock/2`, language `1.2`, `lean_toolchain = "leanprover/lean4:v4.32.1"`, `compiler_semantics` SHA-256 | `lexlean.lock:1–5` | (a) | Lockfile fact. Note the toolchain (v4.32.1) differs from LexLean main's v4.32.2 — pinned per-repo, not a mismatch to "fix" here. |
| M-10 | Pinned SDK: `prismpm.lock` selects SDK `0.3.0` (258,608-byte single-line JSON); `just vv` and `prismpm check` pass on it | `prismpm.lock` (whole file; `sdk_version":"0.3.0"`), `README.md:71–73` | (a) | Lockfile fact; the passing-gate statement is the README's record. |
| M-11 | Conformance register generated from `model/ids.toml` (252 `id = ` rows); `CONFORMANCE.md` is `@generated` and must not be edited by hand | `CONFORMANCE.md:1–8`, `model/ids.toml` (252 ids) | (a) | Register artifact exists with that count (measured by grep). |
| M-12 | Honesty levels: `some-true` = fact reproduced from an authority, not established here; `build` = constructed here and validated against its oracle, evidence not proof; `open` = measured and reported, never asserted | `CONFORMANCE.md:10–16` | (b) | Documented level semantics. |
| M-13 | Implemented crates: `nfc-oracle`, `nfc-tables`, `quality-map`, `negative-fixtures`, `conformance`, `model`, `build-id`; `src/` LexLean modules incl. `Admission`, `Effects`, `Nfc`, `Store`, `Profiles`, `Security`, `Quality` | `crates/` (directory listing), `src/` (listing) | (a) | Crate/module structure read from the checkout. |
| M-14 | v0.1.0 tracked in #20 with upstream dependencies in LexLean, PrismPM, the UOR template and UOR-Foundation/MCP | `README.md:74` | (c) | Proposed milestone / tracked issue, not a release. |

## 5. PrismPM — `93f5640c6014c9a4700ec5f5c0069b3f6e50d444`

Full `--depth 1` checkout, 15,106 files, 418 MB. VERIFICATION.md is
3,798 lines.

| ID | Invariant statement | Source file + line | Kind | Evidence / notes |
| --- | --- | --- | --- | --- |
| P-01 | EX-01: "lean4-prod exports compilable LCNF from LexLean-generated Lean modules" — registered at level `build` in the conformance register | `SPEC.md:4629`, `CONFORMANCE.md:88` | (b) | Spec-table requirement + the register's `build` claim. The export implementation itself (`lean4-prod`, `prod-ir`, `prod-codegen`) was not read in this extraction, so this stays (b), not (a). |
| P-02 | Model pipeline as specified: closed `.lex.tex` source graph → LexLean semantic snapshot + Lean → Lean checks proofs → `lean4-prod` exports only named verified roots → generic generators produce Cargo, Core-Wasm, View, browser, Hologram artifacts; "Prism application behavior is never supplied by handwritten Lean or target-specific application code" | `README.md` ("Technical model and release boundaries") | (b) | Documented claim about the pipeline. The generators were not executed here. |
| P-03 | v0.4.0 production SDK release acceptance is INCOMPLETE: "Version 0.4.0 is not an accepted production-system release. Component tests, contract fixtures and a successful Pages upload do not establish that acceptance." As of 6 October 2026 all six release obligations remain mandatory | `README.md` ("Technical model"), `RELEASE-STATUS.md:3–6` | (c) | Proposed milestone with explicit non-acceptance. The v0.4.0 SDK candidate exists; acceptance does not. |
| P-04 | Measured: PR #48's first `just vv` passed all 15 gates for tested merge revision `08861e3caf1db0c8c9332d750b513506dec4b8e8`; its second full invocation was cancelled at GitHub's six-hour job limit; the PR is not accepted | `RELEASE-STATUS.md:11–15, 27–33` | (d) | Numbers + outcome as recorded (15 gates, one pass, one cancelled run). Not a two-pass receipt. |
| P-05 | Measured (branch `guest/binary-profile`, WSL Ubuntu 26.04, Rust 1.97.1, Node 22.22.2): HO-49 `node --test` 6 passed; HO-50 `cargo test -p prismpm --test binary_application` 6 passed; repo-conformance HO-44/45/47/48/49/50 each passed; `cargo test -p prismpm --lib` filtered 168 passed, 0 failed; `sdk/npm/spec` 142, `sdk/npm/verify` 264, `sdk/npm/conformance` 86 passed | `VERIFICATION.md:4–24` | (d) | As recorded in VERIFICATION.md, on the named branch — not on main at this revision. Not re-run here. |
| P-06 | Verification requirements VR-01–VR-12 (SPEC §8): LexLean verifies models against the Lean 4.32.2 kernel; `leanchecker` replays compiled environments; axiom audits enforce empty observed axiom sets for all PrismPM-owned theorems; verification fails on any Lean elaboration / replay / axiom failure; no hidden network access; planted defects reliably trigger failure | `SPEC.md:4639–4656` (VR-01 at 4639, VR-05 at 4643) | (b) | Spec requirements. No single named theorem with a recorded kernel pass was found in the inspected material, so no (e) row is claimed for PrismPM — see §8. |
| P-07 | Pinned LexLean: `lexlean.lock` — spec `lexlean/lock/2`, language `1.2`, `lean_toolchain = "leanprover/lean4:v4.32.2"`, `compiler_semantics = "4b3ed2378d6c43bb32a41d466cf140337e8b1cedc5e1f345aaf3395f488f63a9"` | `lexlean.lock:1–5` (2,695 bytes) | (a) | Lockfile fact. Note: no `prismpm.lock` file exists at the repo root at this revision. |
| P-08 | Implemented workspace crates (`conformance`, `model`, `prismpm`) and SDK npm packages (`sdk/npm/spec`, `sdk/npm/verify`, `sdk/npm/conformance`, `sdk/npm/prism-code`, `sdk/npm/lean-prover`) | `crates/` and `sdk/npm/` (directory listings) | (a) | Structure read from the checkout. |
| P-09 | SPEC.md:1361 cites "The extraction adapter (`language/lcnf-1.2/tooling/src`)" — that path does NOT exist in the checked-out tree (`language/` holds only `prism.arch`, `prism.qual`, `prism.sec`) | `SPEC.md:1361` vs `language/` listing | undetermined | Discrepancy, not a classification: the spec cites an adapter path absent from this revision's tree. Whether the adapter lives elsewhere (e.g. inside a crate) was not traced. Do not claim the PrismPM-side LCNF adapter exists. |
| P-10 | Foundry / Browser profile / crates.io publication still open: `PP2011` remains closed; owner deferred first-party crates.io publication until Foundry is published and verified; no bootstrap fixture authorizes an upload | `RELEASE-STATUS.md:17–26, 35–44` | (c) | Proposed milestones. |

## 6. compression (UORC) — `f3587217f2a6ee41ee096a0573f18f38221957a8`

Full `--depth 1` checkout, 476 files, 69 MB. Authority is the LexLean
graph rooted at `src/Uorc/Specification.lex.tex` and
`src/Uorc/Registry.lex.tex`; generated Markdown/TOML are projections,
not independent authority (README "Authority").

| ID | Invariant statement | Source file + line | Kind | Evidence / notes |
| --- | --- | --- | --- | --- |
| C-01 | Shipped product: the `uorc` command-line client, the `uorc` Rust library, and the WebAssembly client on GitHub Pages, each release published from a tagged workspace version | `README.md:17` | (a) | Shipped-product statement in the repo's own status section. |
| C-02 | Encoder behavior: each frame coded with the context-mixing coder chosen per frame by outcome from a portfolio of coder profiles, consolidated model states and the x86 branch filter; repeated runs stored once as reference frames; raw archive kept when it is not larger | `README.md:17` | (a) | Implemented behavior as stated in the status section. The coder portfolio itself was not executed here. |
| C-03 | "The coding rules are LexLean definitions exported to certified Rust, and the native ports write byte-identical archives" | `README.md:17` | (b) | Documented claim. Byte-identity across native ports was not verified in this extraction. |
| C-04 | ULEB128 axiom policy: computational entry points have empty axiom sets; proof declarations carry their exact kernel-audited subset of Lean foundations (`propext`, `Quot.sound`, `Classical.choice`); no additional axiom or admitted proof allowed | `UORC-VARINT.md:10` | (e) | Kernel-verified proposition as recorded in the generated doc ("kernel-audited subset"). The doc is `@generated from the UORC LexLean authority graph`; the kernel audit was not re-run here. |
| C-05 | ULEB128 codec: shortest unsigned little-endian base-128; prefix decoding consumes at most ten bytes and returns value + consumed length + untouched suffix; exact decoding rejects any suffix; u64 domain 0..18446744073709551615; per-byte error order (exhaustion, absent byte, invalid domain, termination/continuation, then overflow, non-shortest, trailing bytes) | `UORC-VARINT.md:12–30` (decoding / domain / encoding / errorOrder / offsets) | (a) | Implemented behavior: the doc states "The native core declarations, computational definitions, and proof terms in Uorc.Varint are LexLean source." The LexLean source itself (`src/Uorc/…`) was listed, not fully read — the behavior is filed (a) on the doc's authority statement. |
| C-06 | Evidence classification: 11 evidence kinds (`none`, `imported_fact`, `build_evidence`, `kernel_theorem`, `fixture_result`, `scoped_minimum_certificate`, `benchmark_target_unmet`, `benchmark_target_met`, `benchmark_measurement`, `external_record_acceptance`, `version_metadata`) with levels and research dispositions; "Registered ledger entries are obligations, not current-build execution receipts" | `README.md` ("Evidence classification" table) | (b) | Documented classification. Note the explicit warning that ledger entries are not execution receipts. |
| C-07 | Research dispositions: `UC-PERF-01` = `measured_target_unmet` (evidence `benchmark_target_unmet`, honesty `open`); `UC-REC-01` = `not_measured` (evidence `none`, honesty `open`) | `README.md:65–66` | (d) | A benchmark target was measured and NOT met; the record claim was not measured. No numeric ratios/timings appear in the inspected README/UORC-VERIFICATION.md text. |
| C-08 | External record acceptance exists only when the identified external authority accepts the measured result under that authority's rules; compression superiority / novelty / record status remain open until exact evidence requirements are met | `README.md` ("Claim boundaries", "Evidence and dependency boundaries") | (c) | Proposed milestone: record status is future-gated on external acceptance. |
| C-09 | Pinned LexLean: `lexlean.lock` language 1.2, `lean_toolchain = "leanprover/lean4:v4.32.1"`; `lexlean.pin.json` pins LexLean revision `c06c769c044335a3e87d5d1ac96ee255687f493b` on branch `claude/export-parallel-store-2`, carrying LexLean#441, #443, #537, #553 | `lexlean.lock:1–5`, `lexlean.pin.json` (whole file) | (a) | Lockfile facts. NOTE: the pin is a branch commit, NOT the pinned LexLean main HEAD `8d3ab0a5…` — the two revisions differ by design of the pin. |
| C-10 | Implemented crates: `conformance`, `engine`, `figures`, `frontier`, `model`, `uorc`, `uorc-wasm`; LexLean sources under `src/Uorc/` + `src/Core`, `src/Integrity`, `src/Search`, `Claims.lex.tex`, `Engine.lex.tex`, `Host.lex.tex`, `Performance.lex.tex`, `Registry.lex.tex` | `crates/` and `src/` (directory listings) | (a) | Structure read from the checkout. |
| C-11 | Benchmark numbers (ratios, timings) for UC-PERF-01 | — | undetermined | No numeric benchmark results were found in the inspected README.md / UORC-VERIFICATION.md text. `docs/governance/claim-disposition-evidence.md` exists but was NOT inspected. Do not cite a compression number from this extraction. |

## 7. Lattice-structure coverage (diagram nodes × source)

Authoritative structure: `proofs/formal/lexlean-lattice.svg`.

| Diagram node | Four external repos | Ahmad's reference files |
| --- | --- | --- |
| FCA Context (G, M, I) bitsets | ABSENT. Zero hits for "formal concept", "concept lattice", "FCA" (word-boundary) in lexlean-mcp, compression, PrismPM source/docs, and in the inspected LexLean subset (crates/lexlean/src, crates/conformance/src, language/lcnf-1.2, tests/lcnf, model, schemas, lean). Bare-"FCA" substring hits were hex-hash false positives (e.g. `…fca…` inside SHA-256 strings in `lexlean-mcp/crates/negative-fixtures/register.toml`). LexLean filenames: no FCA/concept files in all 12,044 tree paths. | IMPLEMENTED: `lattice.rkt` FxVector attribute rows (R-03), `next-closure.rkt` Concept + bitset helpers (R-05), Lisp `attr-rows` (R-07). |
| Galois Closure (↑ ↓ bitwise AND) | ABSENT in all four repos (same searches; "galois" hits in PrismPM were vendored crypto test-vector JSON, e.g. ECDSA/WPT fixtures — Galois-field arithmetic, not a lattice Galois connection — and were not counted as lattice pieces). LexLean filenames with "closure" are `*.closure.json` lexicon-closure oracle files (e.g. `bootstrap/expected/build/lexicons/*.closure.json`), a different "closure". | IMPLEMENTED: `intent-up` / `extent-down` / `galois-close` / `close-intent` (R-03, R-05, R-06, R-07). |
| ⊥ & Kernel K (spectral residue) | ABSENT in all four repos. No spectral/kernel-K implementation found; no "spectral" filenames in the LexLean tree. | PARTLY IMPLEMENTED: spectral power iteration exists (`lattice-jaccard` / `power-iter-top`, R-04/R-07) as the kernel; a "Kernel K" / spectral-residue object as such is NOT defined in the reference files — do not claim it is. The ⊥ side is the trash partition (R-02/R-08). |
| Inductive Family (indexed Σ-types) | ABSENT as a lattice piece. Nearest neighbor: LexLean `lean/wasm-prover/driver/Elab.lean:129` — "An inductive family is never split" in `splitUnchanged` (L-12): implemented behavior of the prover's kernel-verdict reuse, NOT an indexed Σ-type realization of the concept lattice. | IMPLEMENTED as the invariant itself: Lean indexed inductive `ValidIssue : RegId → ClaimState → BuildState → Type` (R-08); Racket sum types `ValidIssue` / `Classified` (R-01/R-02); Lisp `issue-atom` + total match (R-07). No Σ-type encoding is written in any of the four files — do not claim one. |
| Recursor / NbE (canonical normal) | ABSENT in all four repos. Zero hits for "NbE", "normalization by evaluation", "normalisation by evaluation" in lexlean-mcp, compression, PrismPM, and the inspected LexLean subset. | PARTLY: the Lisp `galois-close` doc calls `c(A) = (A↑)↓` a "Canonical normal form" (R-07, line 54) — closure-as-normal-form, NOT normalization-by-evaluation. No NbE implementation exists in the reference files either. Do not claim NbE anywhere. |
| Empty (⊥) Type (QTT weight) | ABSENT in all four repos. Zero hits for "quantitative type theory" / word-boundary "QTT" everywhere searched. Incidental "empty type" mentions in LexLean (`crates/lexlean/src/production/certificate/data_b/align.rs:564`, `crates/conformance/src/cases/bootstrap/kernel_terms.rs:193,198`) are about empty types in certificate/kernel-term contexts, not a QTT-weighted ⊥ type. | PARTLY: ⊥ as the trash partition — Lean `classify` `.error` (R-08), Racket `BotTrash` (R-01/R-02), Lisp `:bot` (R-07). No QTT weight is defined in any reference file. Do not claim QTT anywhere. |

Bottom line for the coordinator: the FCA/Galois/spectral/inductive
machinery of the lattice diagram exists ONLY in Ahmad's four reference
files (§2). None of the four UOR-Foundation repos implements any of
the six diagram nodes as lattice pieces; LexLean's LCNF subsystem
(§3, L-01–L-04) is the closest real machinery — a Lean-compiler
normal-form extraction boundary — and it is NOT FCA/Galois/NbE/QTT.

## 8. Counts by kind

60 invariant rows total (R-01–R-09, L-01–L-16, M-01–M-14, P-01–P-10,
C-01–C-11).

| Kind | Count |
| --- | --- |
| (a) implemented behavior | 29 |
| (b) documented claim | 11 |
| (c) proposed milestone | 6 |
| (d) measured result | 9 |
| (e) kernel-verified proposition | 3 |
| undetermined | 2 |
| **Total** | **60** |

## 9. What could NOT be inspected or classified, and why

- LexLean full-tree content search: UNINSPECTED. The partial clone
  (`--filter=blob:none`) fetches each file's blob on demand; a
  full-tree `git grep` for the lattice terms was killed after ~7
  minutes with no output, and a scoped `git grep` over
  `crates language model lean schemas stdlib` hit the 100 s timeout
  with no output. Filename search over all 12,044 tree paths found no
  FCA/Galois/NbE/QTT/concept/spectral files, and the compiler core,
  conformance, LCNF tooling, model, schemas and lean dirs were
  content-searched with zero lattice hits — but `tests/` (4,480),
  `examples/` (3,015), `bootstrap/` (1,233), `compiler/` (1,230),
  `stdlib/` (621) and the `language/` remainder were NOT
  content-searched. A lattice piece hiding in an example or test
  fixture cannot be ruled out from this extraction.
- No builds or tests were run in any of the four repos (extraction
  only; no `cargo test`, no `just vv`, no `lean`). All (d) and (e)
  rows are the repos' own recorded results, not re-measurements.
- No GitHub issue discussion was read (API / web issue reads were not
  in scope for this pass); issue numbers cited above (e.g. lexlean-mcp
  #10/#11/#25, PrismPM#216, MCP#14/#15) come from the repos' own
  README/SPEC text, not from fetched issue pages.
- R-09: Racket typecheck status VERIFIED by execution 2026-11-28 (see §2; corrects the earlier UNVERIFIED record).
- R-08: Lean "compiles exit 0" per the 2026-11-28 ~01:16 PST
  directive; not re-verified here (no Lean toolchain on PATH).
- P-09: PrismPM SPEC cites an LCNF adapter path that does not exist
  in the tree at this revision — unresolved discrepancy.
- C-11: compression benchmark numbers not found in inspected text;
  `docs/governance/claim-disposition-evidence.md` not inspected.
- L-16: LexLean `examples/` content not inspected.
- PrismPM "galois" hits in vendored JSON test vectors (ECDSA/WPT/
  CAVP fixtures) were inspected only as file names, not line by line;
  they are Galois-field crypto fixtures, not lattice Galois
  connections — filed as absent, with this caveat.
- Execution-risk flag: one `process.poll` result (clone progress
  output) was flagged by an execution-risk check. Response: read-only
  inspection only — no builds, no scripts, no execution of cloned
  content. LexLean HEADs were verified by reading `.git/HEAD` /
  `packed-refs` / `refs/heads/main` files directly; the LexLean sparse
  checkout was done only after reading `.gitattributes` (sole rule:
  `* text=auto eol=lf`, no smudge/clean filters). No repo code was
  executed at any point in this extraction.

## 10. Commands run (exact commands, real outputs)

All run from `~/workspace/.scratch/lexlean-extract/` unless noted.

1. `git clone --depth 1 https://github.com/UOR-Foundation/lexlean-mcp.git`
   → `Updating files: 100% (2093/2093), done.` (28 MB)
2. `git clone --depth 1 https://github.com/UOR-Foundation/compression.git`
   → `Updating files: 100% (476/476), done.` (69 MB)
3. `git clone --depth 1 https://github.com/UOR-Foundation/PrismPM.git`
   → `Updating files: 100% (15128/15128), done.` (418 MB)
4. `git clone --depth 1 --filter=blob:none --no-checkout https://github.com/UOR-Foundation/LexLean.git LexLean`
   → clone ok; `.git/refs/heads/main` =
   `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a`; `.git/packed-refs`:
   same hash at `refs/remotes/origin/main`.
5. Ref reads: lexlean-mcp `bea7b6dc4cac540b653e13e995b0ddcc320e0b55`;
   compression `f3587217f2a6ee41ee096a0573f18f38221957a8`; PrismPM
   `93f5640c6014c9a4700ec5f5c0069b3f6e50d444` — all match the pinned
   revisions.
6. `git ls-tree -r HEAD --name-only > /tmp/lexlean-tree.txt` (LexLean)
   → 12,044 files.
7. `git sparse-checkout init --cone && git sparse-checkout set
   crates/lexlean/src crates/conformance/src language/lcnf-1.2
   tests/lcnf model schemas lean && git reset --hard HEAD`
   → `Updating files: 100% (397/397), done. HEAD is now at 8d3ab0a
   Merge #622: record accepted contributor evidence`; 401 files, 26 MB.
8. Keyword greps (refined, word-boundary where noted) for
   `formal concept|galois|normalization by evaluation|NbE|quantitative
   type theory|QTT|concept lattice|inductive family` and `LCNF` across
   all four checkouts; `LCNF` filename grep over `/tmp/lexlean-tree.txt`;
   `grep -c` counts (LexLean `model/ids.toml` 519 ids; lexlean-mcp
   `model/ids.toml` 252 ids); `sha256sum` + `wc -l` on the four
   reference files; `grep -n` line pins for every table row above.
9. `git status --short lattice/ proofs/formal/lean/LatticeIssue.lean`
   (in `~/workspace/zeta-mirror/`) → `?? lattice/`,
   `?? proofs/formal/lean/LatticeIssue.lean`; repo HEAD `50bd20f`.
10. `command -v racket lean lake elan` → `/usr/bin/racket` only.
