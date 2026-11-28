<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Alloy 6 results — LEXLEAN SYMBOLIC INVARIANT LATTICE

Worker 1 of 5. Ordered by Ahmad 2026-11-28 ~01:09 PST.
Models: `lexlean-fca-lattice.als`, `lexlean-architecture.als`,
`lexlean-search.als` (this directory). Re-run with `./run-alloy.sh`.

## Toolchain (verified by execution)

- Alloy **6.2.0** (`org.alloytools.alloy.dist.jar`, 21,062,377 bytes,
  sha256 `6b8c1cb5bc93bedfc7c61435c4e1ab6e688a242dc702a394628d9a9801edb78d`),
  downloaded from
  `https://github.com/AlloyTools/org.alloytools.alloy/releases/download/v6.2.0/org.alloytools.alloy.dist.jar`
  (release tag `v6.2.0`; the `v6.1.0` asset URL 404s — there is no
  such release). Jar lives outside the repo at
  `~/workspace/.tools/alloy/org.alloytools.alloy.dist.jar`.
- Java: Temurin JRE 21.0.13.1+2 at
  `~/workspace/.tools/java/jdk-21.0.13.1+2-jre/bin/java`
  (`openjdk version "21.0.13.1" 2026-11-17 LTS`). `version` subcommand
  prints `6.2.0`. Default solver SAT4J (per receipt.json).
- Run command (per file; `*` runs every command in the file):
  `java -jar <alloy.jar> exec -c "*" -t xml -o /tmp/alloy-xml<N> <file>.als`
  (first pass used the default text output to `/tmp/alloy-out<N>`;
  the XML pass reproduced every verdict identically).
- Reading the verdicts: `SAT` = a counterexample/instance was found
  within the stated scope; `UNSAT` = **no counterexample found within
  that scope only** — never a universal theorem. Scopes are stated on
  every `check` command in the `.als` files.

## File 1 — `lexlean-fca-lattice.als` (15 commands)

Scope per check: `4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId`
(3 objects / 3 attributes admit at most 8 formal concepts, so 4
Concept atoms is a genuine small bound, not a vacuous one).

Actual Alloy output (all 15 commands, exit 0):

```
00. check GaloisExtensive               UNSAT
01. check GaloisIdempotent              UNSAT
02. check GaloisMonotone                UNSAT
03. check ExtentClosure                 UNSAT
04. check ConceptOrderAntisymmetric     UNSAT
05. check ConceptOrderTransitive        UNSAT
06. check ClosedSetHasNormal            SAT  (counterexample)
07. check NormalRespectsOrder           SAT  (counterexample)
08. check NextClosureCoversAll          SAT  (counterexample)
09. check NextClosureNoRepeat           SAT  (counterexample)
10. check WalkDisciplineCoversAll       UNSAT
11. check ClassifyTotal                 UNSAT
12. check ClassifyExclusive             UNSAT
13. check VerifiedExcludesFailed        UNSAT
14. run   ShowLattice                    SAT  (instance exists)
```

Bounded counterexamples found (from the XML witnesses):

- **ClosedSetHasNormal**: `Concept$0`, extent `{Object$0}`,
  intent `{Attr$0, Attr$1}`, has **no `normal` tuple at all** — a
  closed set with no canonical normal.
- **NormalRespectsOrder**: witness `c1 = Concept$0`, which has no
  normal, so order-preservation fails on the missing-normal branch.
  (The check covers both failure modes — missing normal, or a normal
  that violates the order; the solver returned the missing-normal one.)
- **NextClosureCoversAll**: `first = Concept$0`,
  `next = {Concept$0 -> Concept$0}` (self-loop);
  `Concept$1` (empty extent, full intent `{Attr$0, Attr$1, Attr$2}`,
  i.e. the **bottom concept**) is unreachable — a skipped concept.
- **NextClosureNoRepeat**: `next = {Concept$0 -> Concept$0}` — a
  self-loop, i.e. a repeated concept.

No counterexample within scope: Galois closure is extensive,
idempotent and monotone; extent closure is extensive/idempotent; the
concept-lattice order is antisymmetric and transitive; the walk
discipline (injective, acyclic, every non-first concept has a
predecessor, first has none) suffices for full coverage; `classify`
is total and exclusive; `VerifiedIssue` cannot hold `BuildFailed`.

## File 2 — `lexlean-architecture.als` (14 commands)

Scope per check: `4 Module, 3 Artifact, 3 Interface, 2 Version,
2 Toolchain, 3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority, 3 ExternalFact,
2 Adapter`.

Actual Alloy output (exit 0):

```
00. check DependencyClosureComplete     SAT  (counterexample)
01. check LocalToGlobal                 SAT  (counterexample)
02. check NoSemanticDrift               SAT  (counterexample)
03. check StaleArtifactIdentity         SAT  (counterexample)
04. check InterfaceCompatible           SAT  (counterexample)
05. check UnsupportedVerificationClaim  SAT  (counterexample)
06. check LockfileConsistent            SAT  (counterexample)
07. check CanonicalIdentityUnique       SAT  (counterexample)
08. check SharedResourceExclusive       SAT  (counterexample)
09. check ProtocolTransitionsLegal       SAT  (counterexample)
10. check AuthorityBoundary             SAT  (counterexample)
11. check ClosureTransitive             UNSAT
12. check LockfilePinFunctional          UNSAT
13. run   ShowArchitecture               SAT  (instance exists)
```

Bounded counterexamples found (from the XML witnesses; `$N` are
Alloy's generated atoms):

- **DependencyClosureComplete**: `Artifact$1` covers only
  `Module$2`, but `Module$2` depends on `Module$0`, `Module$1` and
  itself — `Module$0`/`Module$1` are missing from the artifact's
  source set. Incomplete dependency closure.
- **LocalToGlobal**: all three modules carry `local -> Pass$0`
  (every local check passes), but `Attestation` covers only
  `Module$0` and `Module$1` — `Module$2` is locally verified yet
  unattested. Local correctness does not imply global correctness.
- **NoSemanticDrift**: all three artifacts have empty `src` and the
  same generator `Toolchain$0`, yet `Artifact$0 -> Hash$1` while
  `Artifact$1 -> Hash$0` — identical inputs, different content hash
  (non-reproducible build). Degenerate in that the shared source set
  is empty; the drift itself is real.
- **StaleArtifactIdentity**: `Artifact$0` covers `Module$0` and
  `Module$1` but records a snapshot only for `Module$0`
  (`Artifact$0 -> Module$0 -> Hash$0`); `Module$1` has no recorded
  snapshot — stale/missing artifact identity.
- **InterfaceCompatible**: `Module$0` depends on `Module$2`, but
  every interface in the instance is `Interface$0` and
  `Module$0.requires` is empty — the dependency edge is backed by no
  required interface at all (the solver's minimal witness uses a
  single shared interface version with an undeclared requirement).
- **UnsupportedVerificationClaim**: `Claim$1` has kind
  `KernelVerified` and evidence `Evidence$0`, but `Evidence$0` has
  **no `kernel` tuple** — a kernel-verified claim with no kernel-audit
  evidence (cf. manifest C-06: ledger entries are obligations, not
  execution receipts).
- **LockfileConsistent**: the lockfile pins only
  `LexLean -> Toolchain$0`; `Module$0` belongs to `Compression` and
  `Module$1`/`Module$2` to `LexLeanMcp`, and neither repo has a pin —
  modules built with a toolchain their repo's lockfile does not pin
  (mirrors the real divergence: mcp v4.32.1 vs LexLean v4.32.2, and
  compression's branch-commit pin C-09).
- **CanonicalIdentityUnique**: `Artifact$1` and `Artifact$2` share
  `CanonId$0` but have content hashes `Hash$1` vs `Hash$0` — same
  canonical identity, different content.
- **SharedResourceExclusive**: `Module$1 -> Resource$0` and
  `Module$2 -> Resource$0` — two modules write the same resource.
- **ProtocolTransitionsLegal**: `Step$1` (state `State$1`) steps to
  `Step$2` (state `State$1`), but the protocol allows only
  `State$1 -> State$0` — an illegal self-transition.
- **AuthorityBoundary**: `Adapter$0` cites `ExternalFact$0`
  (`ext`) **and** claims it as proved (`claimsProved -> ExternalFact$0`)
  — the L-04 boundary violated (as recorded, the boundary is kind (b),
  a spec statement, not a checked property).

No counterexample within scope: direct dependency closure implies
transitive closure (`ClosureTransitive`); the lockfile pin is
functional by construction (at most one toolchain per repo).

## File 3 — `lexlean-search.als` (11 commands)

Scope per check: `5 Concept`.

Actual Alloy output (exit 0):

```
00. check SearchVisitsOnlyClosed     SAT  (counterexample)
01. check FrontierOnlyClosed         SAT  (counterexample)
02. check ClosedSetHasNormal         SAT  (counterexample)
03. check NormalRespectsOrder        SAT  (counterexample)
04. check NormalOfClosedIsClosed     SAT  (counterexample)
05. check StatusDefinesIdentity      SAT  (counterexample)
06. check NextClosureCoversAll       SAT  (counterexample)
07. check NextClosureNoRepeat        SAT  (counterexample)
08. check WalkDisciplineCoversAll    UNSAT
09. check WalkDisciplineNoRepeat     UNSAT
10. run   ShowSearch                 SAT  (instance exists)
```

Bounded counterexamples found:

- **SearchVisitsOnlyClosed / FrontierOnlyClosed**: witness
  `Concept$0` is in `visited` / `frontier` but `Lattice.closed` is
  empty in the witness — the search visits a non-closed concept.
- **ClosedSetHasNormal**: a closed concept with no `normal`.
- **NormalRespectsOrder**: an order pair whose normals are missing
  or order-violating (same shape as file 1).
- **NormalOfClosedIsClosed**: `Concept$1` is closed, its normal is
  `Concept$0`, and `Concept$0` is **not** closed — normality does not
  preserve closedness unless enforced.
- **StatusDefinesIdentity**: `Concept$1` and `Concept$2` both carry
  status `Tested` yet are distinct concepts (with
  `Concept$0 <= Concept$2` in the order). This counterexample is the
  **correct** behavior: it refutes "same status implies same
  concept", i.e. status labels are consulted by the search, never
  constitutive of lattice identity.
- **NextClosureCoversAll**: `first = Concept$0`, `next` reaches only
  `Concept$0`/`Concept$1` while another concept is unreached — a
  skipped concept.
- **NextClosureNoRepeat**: `next = {Concept$0 -> Concept$0}` — a
  self-loop, i.e. a repeated concept.

No counterexample within scope: the walk discipline suffices for full
coverage (`WalkDisciplineCoversAll`) and for no-repeat
(`WalkDisciplineNoRepeat`).

## Totals

- 40 commands executed, all by real Alloy runs: **23 bounded
  counterexamples found** (4 + 11 + 8), **14 checks with no
  counterexample within their stated scope** (file 1 UNSAT 10,
  file 2 UNSAT 2, file 3 UNSAT 2), plus 3 `run` commands, all SAT,
  showing non-degenerate instances exist.
- Nothing was pushed. No changes to `.github/workflows/`, the 999
  preserved bridge originals, the freeze seal, or the contract
  coordinator's files. Zero Python (witness extraction used
  `xmllint`/`gawk`/`grep` only). AGPL-3.0-only header on every new
  file in this directory. No theorem statement or computational
  architecture was modified — the models restate the extracted
  relationships; the Racket/Lean reference files were read, not edited.

## What could not be verified

- All "no counterexample" results are bounded by the small scopes
  above (max 5 concepts, 3 objects/attributes). They are not
  universal theorems and are not claimed as such anywhere.
- The `NoSemanticDrift` witness is degenerate (empty shared source
  set); a non-degenerate drift witness (same non-empty source set,
  same toolchain, different hash) was not separately forced — the
  check as written admits the degenerate one first.
- The `NormalRespectsOrder` witnesses returned by the solver are the
  missing-normal failure mode, not a normal that exists yet violates
  the order; both modes falsify the check, but only the first was
  exhibited.
- Alloy's `next`/`normal` relations were left deliberately
  unconstrained so the checks could find the failure modes; the
  counterexamples therefore show what the discipline must rule out,
  not defects in the Racket/Lean reference implementations (which
  were not executed here).
