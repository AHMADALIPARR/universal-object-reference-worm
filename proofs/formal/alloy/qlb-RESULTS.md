<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Alloy 6 results — QLB Part 4: lemma composition

Worker 4 of 5 (Picat + ISO Prolog composition + Alloy). Ordered by Ahmad
2026-11-28 ~02:14 PST. Model: `qlb-composition.als` (this directory).
Companion engines: `kernels/symbolic/qlb-search.pi` (Picat) and
`proofs/grh-graph/qlb-compose.pl` (ISO Prolog) — the Alloy checks below
are the bounded counterexample search over the same composition
discipline (LCF-thm-as-premise rule, contract compatibility, FCA mask
meet). Re-run with the command in "Toolchain".

## Toolchain (verified by execution)

- Alloy **6.2.0** (`org.alloytools.alloy.dist.jar`, 21,062,377 bytes,
  sha256 `6b8c1cb5bc93bedfc7c61435c4e1ab6e688a242dc702a394628d9a9801edb78d`),
  jar at `~/workspace/.tools/alloy/org.alloytools.alloy.dist.jar`.
  `version` subcommand prints `6.2.0`.
- Java: Temurin JRE 21.0.13.1+2 at
  `~/workspace/.tools/java/jdk-21.0.13.1+2-jre/bin/java`
  (`openjdk version "21.0.13.1" 2026-11-17 LTS`). Default solver SAT4J
  (per `/tmp/alloy-qlb4/receipt.json`: `"solver":"sat4j"`).
- Run command (verbatim):
  `~/workspace/.tools/java/jdk-21.0.13.1+2-jre/bin/java -jar ~/workspace/.tools/alloy/org.alloytools.alloy.dist.jar exec -c "*" -t xml -o /tmp/alloy-qlb4 qlb-composition.als`
  (run from `proofs/formal/alloy/`).
- Reading the verdicts: `SAT` = a counterexample/instance was found
  within the stated scope; `UNSAT` = **no counterexample found within
  that scope only** — never a universal theorem. Scopes are stated on
  every `check`/`run` command in the `.als` file.
- Witness extraction used `xmllint`/`grep` only (zero Python).
  XML solutions are under `/tmp/alloy-qlb4/` (ephemeral; re-run to
  regenerate).

## Scope (every check and the run)

`4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
6 Inv, 4 Int` (Int bitwidth 4, i.e. -8..7). The 6 `Inv` atoms are exact
(`Linearity, Symmetry, RankPreserving, NormPreserving, Equivariant,
ContractionAssoc`); the 4 `Addr` atoms are exact enough for the
`AddrUnique` fact (4 lemmas need 4 distinct addresses).

## Actual Alloy output (all 8 commands, exit 0)

```
00. check CertifiedStepsButBadComposition     0     1/1     SAT
01. check LookupMaskMatches                   0     1/1     SAT
02. check AncillaUncomputed                   0     1/1     SAT
03. check NoVerifiedWithTestedPremise         0       UNSAT
04. check NoVerifiedWithDeclaredPremise       0       UNSAT
05. check VerifiedNeedsCompat                 0       UNSAT
06. check VerifiedNeedsMaskCover              0       UNSAT
07. run   ShowComposition                     0     1/1     SAT
```

## SAT/UNSAT table

| # | Check | Verdict | Scope | Witness (from the XML solution) |
|---|-------|---------|-------|---------------------------------|
| 00 | CertifiedStepsButBadComposition | SAT | as above | see (a) |
| 01 | LookupMaskMatches | SAT | as above | see (b) |
| 02 | AncillaUncomputed | SAT | as above | see (c) |
| 03 | NoVerifiedWithTestedPremise | UNSAT | as above | none within scope |
| 04 | NoVerifiedWithDeclaredPremise | UNSAT | as above | none within scope |
| 05 | VerifiedNeedsCompat | UNSAT | as above | none within scope |
| 06 | VerifiedNeedsMaskCover | UNSAT | as above | none within scope |
| 07 | run ShowComposition | SAT | as above | see (d) |

Totals: 8 commands executed, all by real Alloy runs: **3 bounded
counterexamples found** (00, 01, 02), **4 checks with no counterexample
within their stated scope** (03–06), plus 1 `run` command, SAT, showing
a non-degenerate verified derivation exists.

## Bounded counterexamples found (from the XML witnesses)

### (a) CertifiedStepsButBadComposition — steps individually certified, composition not

File: `/tmp/alloy-qlb4/CertifiedStepsButBadComposition-solution-0.xml`.

- `Derivation$0`: members `{Lemma$0, Lemma$1, Lemma$2}`,
  first `Lemma$0`, next `Lemma$0 -> Lemma$2`,
  `Lemma$2 -> Lemma$1`, required `{}` (empty), verified: none.
- All three lemmas are `KernelVerified` and each carries `Thm$0`, so
  `premiseOK` holds for every step (individually certified).
- `World.compat` is **empty** — no compatible pair at all. Both adjacent
  pairs (`Lemma$0 -> Lemma$2`, `Lemma$2 -> Lemma$1`) are incompatible.
  The skolem witness names the exhibited pair `a = Lemma$2`,
  `b = Lemma$1`.
- Masks: `Lemma$0.inv` = all six invariants; `Lemma$2.inv` =
  `{RankPreserving, NormPreserving, Equivariant}`; `Lemma$1.inv` = `{}`
  (no invariant at all).
- Reading: component correctness (even kernel_verified, even with an
  LCF thm) does NOT imply composition correctness. This is the Alloy
  form of the `uc_composition_correct/1` distinction in
  `uorw-contracts.pl`.

### (b) LookupMaskMatches — lookup returns a lemma whose mask does not match

File: `/tmp/alloy-qlb4/LookupMaskMatches-solution-0.xml`.

- `Query$0.required` =
  `{Linearity, Symmetry, RankPreserving, NormPreserving, Equivariant}`
  (5 of 6 invariants; only `ContractionAssoc` not required).
- Skolem witness `Lookup$1`: query `Query$0`, returned `Lemma$0`,
  ancilla `{Cell$0}` (val `-8`, irrelevant to this check).
- `Lemma$0.inv` =
  `{Symmetry, RankPreserving, NormPreserving, Equivariant,
  ContractionAssoc}` — it does **not** contain `Linearity`, so
  `Query$0.required` is not a subset of `Lemma$0.inv`. The missing bit
  is exactly `Linearity`.
- (`Lookup$0` also mismatches: it returns `Lemma$1`, whose inv is
  `{Linearity}` only; the solver's skolem names `Lookup$1`.)
- Reading: a lookup with no mask enforcement can return a lemma that
  fails the query's required mask. Retrieval is not licensing — the
  Picat/Prolog engines must re-check the mask at composition time
  (they do: `lookup_by_mask` + the FCA-meet step check).

### (c) AncillaUncomputed — ancilla left non-zero after the lookup

File: `/tmp/alloy-qlb4/AncillaUncomputed-solution-0.xml`.

- Skolem witness: `Lookup$2` with ancilla `Cell$2`, `Cell$2.val = -8`
  (non-zero). `Lookup$2`: query `Query$0`, returned `Lemma$0`.
- Every ancilla cell in this instance is non-zero: `Cell$0.val = 7`,
  `Cell$1.val = -7`, `Cell$2.val = -8`. The other lookups also fail
  uncomputation: `Lookup$0.ancilla = {Cell$2}`, `Lookup$1.ancilla =
  {Cell$0, Cell$1}`.
- Reading: uncomputation is not free — a lookup that does not
  explicitly zero its ancillae leaves them non-zero. The QROM lookup
  (Part 2) must uncompute, and the composition engines must treat a
  non-zero ancilla as a failed lookup, not as a retrieved lemma.

### (d) run ShowComposition — a non-degenerate verified derivation exists

File: `/tmp/alloy-qlb4/ShowComposition-solution-0.xml`.

- `Derivation$0`: members `{Lemma$0, Lemma$1}`, first `Lemma$1`,
  next `Lemma$1 -> Lemma$0`, required `{Symmetry}`, verified present.
- `Lemma$0`: `KernelVerified`, thm `Thm$0`, inv = all six invariants.
  `Lemma$1`: `KernelVerified`, thm `Thm$0`, inv = `{Symmetry}`.
- `World.compat` = `{Lemma$1 -> Lemma$0}` — the single adjacent pair
  is compatible. Chain meet = `{Symmetry}`, which covers required
  `{Symmetry}`.
- Reading: the discipline is satisfiable and non-vacuous — a 2-step
  verified derivation with a non-empty required mask exists within
  scope. (The companion engines exhibit the concrete one: the LCF
  e8 -> e8 rewrite, mask 33.)

## No counterexample within scope

- **NoVerifiedWithTestedPremise** (UNSAT): no verified derivation
  within scope uses a `Tested` lemma as a premise. Follows from the
  `VerifiedRequires` fact (every step of a verified derivation must be
  `premiseOK`, i.e. `KernelVerified` + evidence).
- **NoVerifiedWithDeclaredPremise** (UNSAT): same for `Declared`.
- **VerifiedNeedsCompat** (UNSAT): no verified derivation within scope
  contains an incompatible adjacent pair.
- **VerifiedNeedsMaskCover** (UNSAT): no verified derivation within
  scope claims a required mask its chain meet does not cover (the
  e8 -> lut BOT-TRASH shape: individually certified steps, joint meet
  0, required 33).

These are bounded results only (max 4 lemmas, 3 derivations, 3
lookups). They are not universal theorems and are not claimed as such
anywhere.

## What could not be verified

- All "no counterexample" results are bounded by the small scope above
  (max 4 lemmas, 3 derivations). They are not universal theorems.
- The `compat` and `Lookup` relations were left deliberately
  unconstrained so the checks could find the failure modes; the
  counterexamples therefore show what the discipline must rule out,
  not defects in the Picat/Prolog engines (which enforce the same
  rules explicitly and were run for real — see `qlb-search-run.log`
  and `qlb-compose-run.log`).
- The Alloy model abstracts the seed-corpus lemma table (12 lemmas) to
  at most 4 anonymous `Lemma` atoms with solver-chosen masks/statuses;
  it does not re-prove any concrete Picat/Prolog derivation. The
  concrete derivations live in the companion engines.
- The `AncillaUncomputed` witness is degenerate in one respect: every
  cell in the instance is non-zero (the solver was not forced to also
  exhibit a zeroed ancilla in the same instance). The failure mode
  itself (a non-zero ancilla cell on a lookup) is real.

## Toolchain note

Alloy 6 reserves `steps` as a field name: `sig Derivation {
steps: set Lemma }` fails to parse (`Syntax error ... line 4 column 3`,
expected `}`). The field is named `members` in `qlb-composition.als`
instead. (The sibling model `lexlean-search.als` uses `first`/`next`
as field names without issue; only `steps` collided.) The rename is
presentational only — the chain discipline is unchanged.

## Provenance

- Nothing was pushed. No changes to `.github/workflows/`, the 999
  preserved bridge originals, the freeze seal, `uorw-contracts.pl`,
  or the contract coordinator's files. Zero Python (witness extraction
  used `xmllint`/`grep` only). AGPL-3.0-only header on every new file.
- Lemma facts are seed-corpus-derived (Part 1's `lattice/qlb-lemmas.rkt`
  did not exist at run time; Part 2's QROM lookup was not delivered).
  The LCF ops are certified over the Boyer-Moore applicative model in
  `lisp/uor_lcf_kernel.lisp`, not over extracted Rust source (none
  exists on this host).
