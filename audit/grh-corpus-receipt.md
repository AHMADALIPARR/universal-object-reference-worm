<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# GRH Corpus Receipt — Source-Level Declaration Index

Verification receipt for the compact GRH Lean archive admitted into
`proofs/grh-compact/` and indexed at
`kernels/data/grh-declarations.janet`. Every number below was
measured by running a command; nothing is asserted from memory.

## Corpus identity

| Field | Value |
|---|---|
| Repository | https://github.com/lsernau/grh-lean |
| Commit | `72fead102f663d5c7a407964a13dc0cf9d977207` |
| Commit subject | `72fead1 Lean proof of GRH` |
| Corpus | `grh-compact/` |
| Local copy | `proofs/grh-compact/` (807 files, 8.8 MB) |

Commit verified by `git rev-parse HEAD` in the clone at
`~/workspace/.scratch/grh-lean`, which printed exactly
`72fead102f663d5c7a407964a13dc0cf9d977207`.

## License

Apache License 2.0. `LICENSE`, `NOTICE`, and `ATTRIBUTION.md` are
all present in `proofs/grh-compact/`. The corpus is preserved as-is
under its own license; no AGPL header was added to it and no file
in it was modified. The corpus is a formal proof artifact, not part
of the AGPL tree's computational code.

## Toolchain

| Field | Value |
|---|---|
| `lean-toolchain` | `leanprover/lean4:v4.35.0` |
| Mathlib (`lake-manifest.json`) | rev `56a005855ea17e0b0958f73ec801ae140b0a1679` |
| Build requirement (per README) | 1–2 hours on 12 cores, 24 GB memory |

## Theorem statements (quoted from source)

`proofs/grh-compact/src/Statements.lean` defines the four
propositions:

```lean
def RiemannZetaZerosOnLine : Prop :=
  ∀ s : ℂ, riemannZeta s = 0 → (¬∃ n : ℕ, s = -2 * ((n : ℂ) + 1)) → s ≠ 1 → s.re = 1 / 2

def DirichletLNonvanishingRightOfHalf : Prop :=
  ∀ (N : ℕ) [NeZero N] (χ : DirichletCharacter ℂ N) (s : ℂ),
    1 / 2 < s.re → (χ ≠ 1 ∨ s ≠ 1) → DirichletCharacter.LFunction χ s ≠ 0

def DirichletLZerosOnLine : Prop :=
  ∀ (N : ℕ) [NeZero N] (χ : DirichletCharacter ℂ N) (s : ℂ),
    0 < s.re → s.re < 1 → DirichletCharacter.LFunction χ s = 0 → s.re = 1 / 2

def PrimitiveDirichletLZerosOnLine : Prop :=
  ∀ (N : ℕ) [NeZero N] (χ : DirichletCharacter ℂ N), χ.IsPrimitive →
    ∀ s : ℂ, 0 < s.re → s.re < 1 → DirichletCharacter.LFunction χ s = 0 → s.re = 1 / 2
```

`proofs/grh-compact/src/Main.lean` proves the five theorems:

```lean
theorem riemannHypothesis : RiemannHypothesis := New.zeta_zeros_on_line New.grh

theorem riemannZeta_eq_zero_re : RiemannZetaZerosOnLine := riemannHypothesis

theorem LFunction_ne_zero_of_half_lt_re : DirichletLNonvanishingRightOfHalf := New.grh

theorem LFunction_eq_zero_re : DirichletLZerosOnLine := New.zeros_on_line New.grh

theorem LFunction_eq_zero_re_of_isPrimitive : PrimitiveDirichletLZerosOnLine :=
  fun N _ χ _ ↦ LFunction_eq_zero_re N χ
```

All five are present in the index (qualified names `Main.riemannHypothesis`,
`Main.riemannZeta_eq_zero_re`, `Main.LFunction_ne_zero_of_half_lt_re`,
`Main.LFunction_eq_zero_re`, `Main.LFunction_eq_zero_re_of_isPrimitive`).
The four statement definitions are present as
`Statements.RiemannZetaZerosOnLine`,
`Statements.DirichletLNonvanishingRightOfHalf`,
`Statements.DirichletLZerosOnLine`,
`Statements.PrimitiveDirichletLZerosOnLine`.

The axiom closure claimed by the corpus README is
`[propext, Classical.choice, Quot.sound]`; the corpus itself
declares zero axioms (no `axiom` command in `src/`).

## Measured corpus totals

| Measure | Value | How measured |
|---|---|---|
| `.lean` files in `src/` | 794 | `find . -name "*.lean" \| wc -l` |
| Total lines in `src/` | 112,827 | `find . -name "*.lean" \| xargs wc -l` |
| Files in `proofs/grh-compact/` | 807 | `find . -type f \| wc -l` |
| Files with ≥1 declaration | 794 | distinct `:file` values in the index |
| Declarations indexed | 10,957 | `(length grh-declarations)` in Janet |

Declarations by kind (from the index):

| Kind | Count |
|---|---|
| lemma | 7,088 |
| def | 2,131 |
| abbrev | 779 |
| instance | 694 |
| structure | 162 |
| class | 86 |
| theorem | 14 |
| inductive | 3 |
| axiom | 0 |
| **Total** | **10,957** |

Other measured properties of the index:

- 558 anonymous instances (named `anonymous-instance-<line>`).
- 0 empty names, 0 missing file SHA-256 values, 0 duplicate
  (name, file, line) triples.
- 1,022 entries have an empty `:type` (abbrevs/defs with no binders
  or explicit type, and structures/classes with no binders — the
  `:=`/`where` preamble is empty, as written).
- Longest `:type` is exactly 500 code points (121 entries hit the
  truncation cap).

## Index file

- Path: `kernels/data/grh-declarations.janet`
- Size: 3,471,100 bytes
- SHA-256: `258912efbbeffde3cb10fac0240eef7be55fa4b6a41c97368079f81470410a19`
- `grh-declaration-count`: 10,957
- `grh-theorem-count`: 14
- `grh-index-source`: `:source-text`
- `grh-corpus-commit`: `"72fead102f663d5c7a407964a13dc0cf9d977207"`
- `grh-axiom-closure`: `["propext" "Classical.choice" "Quot.sound"]`

## Verification performed

The index was verified by running it in Janet (no Lean involved):

```
cd ~/workspace/zeta-mirror/kernels/data
janet -e '(import ./grh-declarations :as g)
  (print (length g/grh-declarations))
  (print g/grh-declaration-count)
  (print g/grh-theorem-count)'
```

Output: `10957`, `10957`, `14` — the loaded count matches the
declared count, and the theorem count matches the 14 real
`theorem` declarations in the corpus.

Spot checks performed against the source:

- `Main.riemannHypothesis` — `src/Main.lean:4`, type
  `: RiemannHypothesis`, file SHA-256 matches.
- `@[simp] lemma psi_toAdele` at
  `src/Lib/Adelic/Adeles/AdditiveCharBasic.lean:62` is indexed as
  `Lib.Adelic.Adels.AdicAbs.psi_toAdele` with type
  `x : stdAddChar E (toAdele x) = 1` at line 62.
- A first extractor pass missed 1,103 attribute-prefixed
  declarations (a leading-space bug after `@[...]` stripping);
  after the fix, all 794 files are represented, including the
  three files the first pass missed entirely
  (`PsiSmooth.lean`, `SchurContinuous.lean`,
  `MixedModelIntegrable.lean`).
- The rough `theorem` count of 18 from a plain grep is 14 real
  theorems plus 4 mentions inside comments (verified by reading
  each line); the index correctly holds 14.

## Honest limitation

**This index is source-level only (`grh-index-source` is
`:source-text`), NOT elaborated-environment extraction.**

- The elaborated Lean environment is unavailable on this host.
- The pinned toolchain `leanprover/lean4:v4.35.0` is NOT installed.
  Only `v4.12.0` and `v4.34.1` are present under `~/.elan/toolchains`,
  and no default toolchain is configured (`lean --version` errors).
- Total host RAM is 7,934 MB; the corpus README requires 24 GB
  to build.
- Mathlib for the pinned commit is not fetched (no `.lake`
  directory in `proofs/grh-compact/`).
- No Lean command was run: no `lake build`, no `lake exe cache get`,
  no `elan`, no `lean`. The corpus was read as plain text only.
- Consequently: fully qualified names follow the source convention
  (enclosing namespace, or the file module path when there is no
  namespace); types are source header text before `:=` / `where`,
  truncated to 500 code points; proof dependencies, universe
  parameters, and the axiom dependency closure are NOT extracted
  from an elaborated environment — the axiom closure above is the
  corpus README's claim, not a kernel-verified fact.
- The five theorems are NOT verified on this host. Their truth is
  asserted by the upstream corpus (which states every file compiles
  with the pinned Lean and Mathlib, without errors or `sorry`, and
  was replayed through the Lean kernel). Nothing here re-verifies
  that claim.

## Extraction method

Extractor: `/tmp/grh-extract.janet` (read-only over the corpus;
kept out of the repo). It strips `--` line comments, `/- -/`
block comments (nested), and string literals (contents blanked,
newlines preserved), tracks `namespace`/`section`/`end` to build
qualified names, handles `@[...]` attributes (same-line and
multi-line), `private`/`protected`/`noncomputable`/`unsafe`/`scoped`
modifiers, and `variable`/`include ... in` prefixes, and reads
declaration headers up to the first depth-0 `:=` or `where`.
File SHA-256 values come from `sha256sum` over all 794 files.
