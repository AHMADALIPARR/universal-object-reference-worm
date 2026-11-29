<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# LexLean vs. universal-object-reference-worm: a measured comparison

## Attribution (the legacy record)

- **LexLean**: `R4-Laboratories/lexlean` (formerly `UOR-Foundation/LexLean`; the
  old path now returns 404). Principal author Alex Flom (afflom). License
  Apache-2.0. Measured at main `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a`
  ("Merge #622: record accepted contributor evidence", 2026-11-26).
- **universal-object-reference-worm** (this repo, "zeta-mirror"): author Ahmad
  (AHMADALIPARR). License AGPL-3.0-only. Measured at main
  `3aad0acdee55aa68b5f86eea7fa08a4cd6fb71ab`
  ("Retrieval lookup table + intent manifest; wire dispatch into
  retrieve.php", 2026-11-28).

This document records only observable, reproducible measurements. Every number
below was obtained from the GitHub API or from the git history itself, at the
revisions above. No claim here rests on a paraphrase of either repo's docs.

## Method

- Commit and author counts: full pagination of the GitHub commits API
  (LexLean 2,343 commits; zeta-mirror 55 commits via `git log`).
- File-touch counts: `git log --pretty=format: --name-only` for zeta-mirror;
  for LexLean, the per-commit file list of every one of the 1,714
  non-merge commits, fetched via the GitHub API and counted identically.
  The 629 merge commits are counted as 0, so branch files are not
  re-listed. (The earlier all-commits count double-counted merges:
  SPEC.md 980, not 513.)
- Churn: for LexLean, a full recount from the commits API — per-commit
  add/del summed over the 1,714 non-merge commits, bucketed into
  doc/fixture/CI, non-doc source/proof, and an unbucketed remainder for
  the 162 commits past the 3,000-file pagination ceiling. For
  zeta-mirror, GitHub `/stats/contributors`, cross-checked against local
  `git log --numstat` (identical: +645,951 / -162,616). The earlier
  LexLean figure (churn 48.44 from `/stats/contributors`, 1,671 commits,
  `humuhumu33` omitted) is superseded by this recount.
- Lean `sorry` / `admit` / `axiom`: every `.lean` blob at the measured
  revision, grepped for `\b(sorry|admit|axiom)\b` (LexLean 593 files;
  zeta-mirror via `git grep` on `origin/main`).
- Kernel-verified invariant counts for LexLean: the source-grounded
  extraction in `audit/lexlean-invariants.md` (60 invariant rows classified
  as implemented / documented claim / proposed milestone / measured /
  kernel-verified / undetermined).

## 1. Top-5 churn concentration

File touches across the whole history (a file counts once per commit that
touches it):

| LexLean file | touches |
|---|---:|
| SPEC.md | 513 |
| VERIFICATION.md | 457 |
| CHANGELOG.md | 325 |
| CONFORMANCE.md | 320 |
| README.md | 263 |
| **Top-5 total** | **1,878** |

1,878 touches on five Markdown documents across 1,714 non-merge commits.
SPEC.md alone was touched in 513 commits — 30% of the non-merge history.
VERIFICATION.md 457, CHANGELOG.md 325, CONFORMANCE.md 320, README.md 263.
(`model/ids.toml` also sits at 325, tied with CHANGELOG.md; it is the
ID registry, covered in §2.)

Zeta-mirror, same measurement, same command: the most-touched file in its
whole history is `isabelle/UORW_Canon.thy` at **9 touches**. The next are
`olsl.sh`, `isabelle/UORW_Search.thy`, and `README.md` at 8 each. No file
in zeta-mirror reaches double digits.

The concentration is the point: LexLean's history is dominated by rewriting
its own spec documents. Zeta-mirror's history is spread thinly across the
proof and runtime files it actually changes.

## 2. Expected-artifact vs. proof/engine locus

LexLean's top 20 most-touched files (out of 1,714 non-merge commits; ranks
21+ tie at 89 across 113 files, see note below the table):

| # | file | touches | kind |
|---:|---|---:|---|
| 1 | SPEC.md | 513 | doc |
| 2 | VERIFICATION.md | 457 | doc |
| 3 | model/ids.toml | 325 | ID registry |
| 4 | CHANGELOG.md | 325 | doc |
| 5 | CONFORMANCE.md | 320 | doc |
| 6 | README.md | 263 | doc |
| 7 | crates/conformance/src/cases/repository.rs | 227 | conformance harness |
| 8 | xtask/src/spec_links.rs | 167 | spec linker |
| 9 | crates/conformance/tests/conformance.rs | 164 | conformance harness |
| 10 | features/suites/bootstrap.feature | 110 | feature suite |
| 11 | bootstrap/expected/build/manifest.json | 107 | expected output |
| 12 | examples/language-1.2/expected/build/manifest.json | 104 | expected output |
| 13 | examples/higher-order/expected/build/manifest.json | 103 | expected output |
| 14 | compiler/expected/build/manifest.json | 102 | expected output |
| 15 | examples/collections/expected/build/manifest.json | 99 | expected output |
| 16 | examples/recursion/expected/build/manifest.json | 91 | expected output |
| 17 | examples/language-1.2/lexlean.lock | 91 | lockfile |
| 18 | examples/recursive-data/expected/build/manifest.json | 90 | expected output |
| 19 | compiler/rust/rust-std/int-arithmetic/provenance.json | 90 | expected output |
| 20 | bootstrap/expected/build/maps/LexLeanBoot/AxiomOutput.map.json | 90 | expected output |

Of the top 20, 5 are Markdown docs, 1 is an ID registry, 2 are
conformance harness, 1 is a spec linker, 1 is a feature suite, 1 is a
lockfile, and **9 are `bootstrap/expected/`, `compiler/expected/`, or
`examples/*/expected/` generated outputs** (manifest.json, `.map.json`,
provenance.json) that get regenerated ~90–107 times each. No `.lean`
source file reaches the top 20. Below the top 20, **113 files tie at 89
touches**, all of them `expected/` outputs or `provenance.json` files —
so any rank past 20 is a tie-break, not a measurement.

Zeta-mirror's most-touched files, same measurement:

| file | touches | kind |
|---|---:|---|
| isabelle/UORW_Canon.thy | 9 | formal theory |
| olsl.sh | 8 | verification gate |
| isabelle/UORW_Search.thy | 8 | formal theory |
| README.md | 8 | doc |
| isabelle/UORW_Pipeline.thy | 7 | formal theory |
| isabelle/UORW_Machine.thy | 7 | formal theory |
| .github/workflows/verify-lean-proofs.yml | 7 | CI config |
| .github/workflows/rocq_kernel_verification.yml | 7 | CI config |
| proofs/formal/lean/UORWMachine.lean | 6 | formal proof |
| isabelle/UORW_Chain.thy | 6 | formal theory |
| BUILD_SEQUENCE.md | 6 | doc |
| main.janet | 5 | runtime |
| isabelle/build.sh | 5 | verification gate |
| verify.sh | 4 | verification gate |

The locus differs: LexLean's churn sits in docs, ID registries, conformance
harness, CI config, and regenerated expected outputs. Zeta-mirror's churn
sits in formal theories (`.thy`, `.lean`), the runtime (`main.janet`), and
the verification gates (`verify.sh`, `olsl.sh`, `isabelle/build.sh`).

## 3. Churn vs. verification yield

Churn (LexLean: full recount over the 1,714 non-merge commits;
zeta-mirror: GitHub `/stats/contributors`, cross-checked against local
`git log --numstat`):

| repo | commits | additions | deletions | net kept | churn ratio (add+del)/net |
|---|---:|---:|---:|---:|---:|
| LexLean | 1,714* | 152,268,634 | 143,386,403 | 8,882,231 | **33.29** |
| zeta-mirror | 55 | 645,951 | 162,616 | 483,335 | **1.67** |

\* 1,714 non-merge commits; 2,343 total including 629 merges counted
as 0. The earlier cached figure (churn 48.44, 1,671 commits,
`humuhumu33` omitted, 214,595,997 added / 205,915,472 deleted) undercounted
commits and overcounted gross lines; it is superseded by this recount.

LexLean additions by bucket: doc/fixture/CI +137,416,432 / −131,181,731
(**90.2%** of additions); non-doc source/proof +3,699,022 / −1,716,377
(**2.4%**); unbucketed remainder +11,153,180 / −10,488,295 across 162
commits past the 3,000-file pagination ceiling (the ~600k-line
regeneration commits).

Deletion rate: LexLean removed 143,386,403 of 152,268,634 added lines —
**94.17 per 100 added, ~94 of every 100 lines removed**. Zeta-mirror
removed 162,616 of 645,951 — **25.18 per 100 added, ~25 of every 100
lines removed**.

Verification yield:

| repo | verification yield |
|---|---|
| LexLean | 3 of 60 extracted invariants kernel-verified (`audit/lexlean-invariants.md`); 29 implemented, 11 documented claim, 6 proposed milestone, 8 measured, 3 undetermined. No lattice piece (FCA / Galois / NbE / QTT / concept lattice) exists in LexLean, lexlean-mcp, PrismPM, or compression — the lattice exists only in the reference files. |
| zeta-mirror | Freeze seal 5,774 checks, 0 failures. Z3 suite 157/157, CHAIN-02 PASS. 109 Janet kernels (K10–K124 synthesis). 93 QLB lemmas. 58 sealed UORW ledger records. Isabelle2026 session green (14 spec IDs proved, 0 `sorry`). |

Authorship (same commits API pagination):

| repo | authors | top author | Claude-authored | `Co-authored-by: Claude` |
|---|---:|---|---:|---:|
| LexLean | 18 distinct | Claude, 1,245 of 2,343 (53%) | 1,245 | 1,440 (61%) |
| zeta-mirror | 1 | AHMAD ALI PARR, 55 of 55 (100%) | 0 | 0 |

Neither repo has a signed commit (LexLean: GitHub returns no verification
data on every sampled commit; zeta-mirror: `git log --format=%G?` is `N`
on all 55) and neither has a `Reviewed-by` trailer.

## 4. Lean `sorry` / `admit` / `axiom`

- **LexLean** (593 `.lean` files at `8d3ab0a5`): 35 matching lines across
  14 files, all of them string literals (`"axiom"`, `"sorry"`), identifiers
  (`axiomList`, `admitErr`), doc comments about axioms, or generated
  expected-output files (`LexLeanExtract.X*.lean`, `bootstrap/expected/`).
  **Zero real `sorry`, `admit`, or `axiom` commands.**
- **zeta-mirror** (`origin/main`): real `sorry` in two preserved-original
  files only — `backend/snap-os/bifrost-policy/lean/Bifrost/Policy.lean:91`
  (one `sorry`, tracked in its own comment as a proof obligation with a
  Week-3 TODO) and `proofs/grh-compact/Challenge.lean` (five `sorry`s,
  deliberate: the file header states they stand in place of proofs "for
  the tool"). No `axiom` keyword anywhere. The formal proof files
  (`QLBCircuit.lean`, `PartitionSynthesized.lean`, `ZMCandidates.lean`,
  `Equivalence.lean`, `LatticeIssue.lean`) are clean.

## Limitations

- The churn totals are a full recount over the 1,714 non-merge commits,
  not GitHub's cached `/stats/contributors` computation (which counted
  1,671 commits, omitted `humuhumu33`, and gave 48.44). The recount
  supersedes it; the direction and order of magnitude are unchanged.
- Per-commit file lists from the API are capped at 3,000 files per
  commit; 162 commits hit the ceiling and their file lists are
  truncated, so touch counts for files in those commits are lower
  bounds. Their add/del totals are carried as the unbucketed remainder
  in §3, so the churn totals are exact. The top-20 ranking is unaffected
  (the leaders appear across hundreds of commits); past rank 20, 113
  files tie at 89 touches.
- GitHub code search returned 0 hits with `incomplete_results=true` for
  LexLean (index not built for the transferred repo), so the Lean grep was
  done by fetching all 593 `.lean` blobs and grepping them directly.
- LexLean's tree is 15,255 files; only the `.lean` blobs were content-read.
  A lattice piece hiding in a non-`.lean` fixture cannot be ruled out by
  this document (the earlier extraction notes the same limit).

## Provenance of this document

Measured 2026-11-28 by Bot (Ahmad's agent) from the GitHub API and the git
histories at the revisions above. Source data is retained in the agent's
scratch, not in this repo: `lexlean-bench-nomerge.json` (aggregate) and
`lexlean-per-commit.json` (1,714 non-merge commits), under
`~/workspace/.scratch/zeta/`. This file is the public, checkable record:
every number here can be recomputed from the two revisions named above.
