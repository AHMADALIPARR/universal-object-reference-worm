// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// LEXLEAN SYMBOLIC INVARIANT LATTICE -- architectural relationships.
// Worker 1 of 5 (Alloy 6 models). Ordered by Ahmad 2026-11-28 ~01:09 PST.
//
// Source ground (audit/lexlean-invariants.md, 60 rows R-01..R-09,
// L-01..L-16, M-01..M-14, P-01..P-10, C-01..C-11; pinned heads
// LexLean 8d3ab0a5, lexlean-mcp bea7b6dc, PrismPM 93f5640c,
// compression f3587217):
//   - Typed IR: LexLean crates/lexlean/src module layout (L-15),
//     lexlean-mcp crates (M-13), PrismPM crates + SDK npm (P-08),
//     compression crates (C-10); inductive typing R-01/R-02/R-08.
//   - Dependency closure: LCNF adapter/registry chain (L-01..L-03),
//     model pipeline closed .lex.tex source graph (P-02).
//   - Authority boundaries: SPEC section 22.10 adapter boundary (L-04,
//     kind (b) -- a spec statement, not a checked property); external
//     authority acceptance (C-08); evidence kinds are obligations, not
//     execution receipts (C-06).
//   - Artifact generation: CONFORMANCE.md is @generated from
//     model/ids.toml (M-11); compression generated docs are projections,
//     not independent authority (section 6 preamble).
//   - Interface compatibility: tool/CLI byte-equality (M-03); SDK
//     pins (M-10, P-07).
//   - Lockfile consistency: lexlean.lock pins differ per repo by design
//     -- LexLean main v4.32.2 (L-14), lexlean-mcp v4.32.1 (M-09),
//     PrismPM v4.32.2 (P-07), compression v4.32.1 + a branch-commit pin
//     c06c769c (C-09), NOT the LexLean main HEAD 8d3ab0a5.
//   - Canonical identity: conformance register bijection (L-06);
//     content-addressed attestation (L-05).
//   - Persistent evidence: evidence classification (C-06), research
//     dispositions (C-07), kernel-verified rows (L-13, M-08, C-04,
//     kind (e) as recorded, not re-executed here).
//
// Method: this model states structural facts only (what the repos do)
// and asserts the global properties as checks. Where a property is
// NOT enforced by the structure, Alloy finds a bounded counterexample
// -- that is the finding, not a modeling bug. Where a discipline
// (stated as a hypothesis) suffices, the check states the scope and
// reports no counterexample WITHIN THAT SCOPE ONLY. Absence of a
// bounded counterexample is NOT a universal theorem.
//
// Run with Alloy 6.2.0 under Temurin JRE 21 (see
// lexlean-fca-lattice.als header for the exact command).

// The four pinned repos.
abstract sig Repo {}
one sig LexLean, LexLeanMcp, PrismPM, Compression extends Repo {}

sig Toolchain {}
sig Version {}
sig Hash {}
sig CanonId {}
sig Resource {}
sig State {}

// One atom stands for "the local check passed".
one sig Pass {}

// A module: typed IR unit with a home repo, a toolchain, dependencies,
// a provided interface, required interfaces, shared resources it
// writes, its current content hash, and its local verification flag.
sig Module {
  repo: one Repo,
  tc: one Toolchain,
  deps: set Module,
  provides: one Interface,
  requires: set Interface,
  writes: set Resource,
  currentHash: one Hash,
  local: lone Pass
}

sig Interface { ver: one Version }

// An artifact generated from source modules: the source set it claims
// to cover, the toolchain that generated it, its content hash, its
// canonical id, and the per-module hash snapshot recorded at build time.
sig Artifact {
  src: set Module,
  genTc: one Toolchain,
  contentHash: one Hash,
  canonId: one CanonId,
  snap: Module -> lone Hash
}

// The lockfile: at most one pinned toolchain per repo.
one sig Lock { pin: Repo -> lone Toolchain }

// A claim with a kind (the manifest's kind discipline) and evidence.
abstract sig ClaimKind {}
one sig Implemented, Documented, Proposed, Measured, KernelVerified
  extends ClaimKind {}
sig KernelAudit {}
sig Evidence { kernel: lone KernelAudit }
sig Claim {
  kind: one ClaimKind,
  evidence: set Evidence
}

// The global attestation: which modules it covers.
one sig Attestation { covers: set Module }

// Authority boundary: the LCNF adapter (L-04) cites Lean's compiler
// behavior as external authority LEAN-LCNF-4-32-2, never a
// LexLean-proved fact. `claimsProved` models an adapter (or module)
// claiming an external fact as proved here -- the boundary violation.
sig Authority {}
sig ExternalFact { authority: one Authority }
sig Adapter {
  ext: set ExternalFact,
  claimsProved: set ExternalFact
}

// Protocol trace: steps linked by `next`; the protocol declares which
// state-to-state transitions are allowed.
sig Step {
  state: one State,
  next: lone Step
}
one sig Protocol { allowed: State -> State }
sig Trace { first: lone Step }

// ------------------------------------------------------------------
// Checks. Scope (each check): 4 Module, 3 Artifact, 3 Interface,
// 2 Version, 2 Toolchain, 3 Claim, 3 Evidence, 2 KernelAudit,
// 2 Resource, 3 State, 4 Step, 2 Trace, 4 Hash, 3 CanonId,
// 2 Authority, 3 ExternalFact, 2 Adapter.
// ------------------------------------------------------------------

// Incomplete dependency closure: an artifact must cover the
// dependencies of every module it covers. EXPECTED: counterexample
// found within scope (an artifact covering m but not m's dep).
check DependencyClosureComplete {
  all a: Artifact, m: a.src | m.deps in a.src
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Local-to-global correctness: every module locally verified does NOT
// imply the global attestation covers every module. EXPECTED:
// counterexample found within scope (all locals pass, attestation
// misses a module). Cf. L-06: conformance needs ALL 8 conditions.
check LocalToGlobal {
  (all m: Module | some m.local) implies
    (all m: Module | m in Attestation.covers)
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Semantic drift / reproducibility: the same source set built with the
// same toolchain must yield the same content hash. EXPECTED:
// counterexample found within scope (same inputs, different hash --
// a non-reproducible build, cf. L-08 byte-identical-oracles demand).
check NoSemanticDrift {
  all a1, a2: Artifact |
    a1.src = a2.src and a1.genTc = a2.genTc implies
      a1.contentHash = a2.contentHash
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Stale artifact identity: an artifact's recorded per-module snapshot
// must equal each source module's current hash. EXPECTED:
// counterexample found within scope (stale or missing snapshot).
check StaleArtifactIdentity {
  all a: Artifact, m: a.src | a.snap[m] = m.currentHash
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Incompatible interfaces: every dependency edge must be backed by a
// required interface version-compatible with what the provider
// provides. EXPECTED: counterexample found within scope (a dep whose
// provided interface version matches none the consumer requires).
check InterfaceCompatible {
  all m1, m2: Module | m2 in m1.deps implies
    (some i: m1.requires | i.ver = m2.provides.ver)
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Unsupported verification claims: a kernel-verified claim must carry
// kernel-audit evidence. EXPECTED: counterexample found within scope
// (a KernelVerified claim with no kernel evidence -- cf. C-06:
// ledger entries are obligations, not execution receipts).
check UnsupportedVerificationClaim {
  all c: Claim | c.kind = KernelVerified implies
    (some e: c.evidence | some e.kernel)
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Lockfile consistency: every module must be built with the toolchain
// its repo's lockfile pins. EXPECTED: counterexample found within
// scope (a module built with a toolchain other than the pin, or a
// repo with no pin at all -- cf. M-09 vs L-14 toolchain divergence
// and the C-09 branch-commit pin).
check LockfileConsistent {
  all m: Module | Lock.pin[m.repo] = m.tc
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Canonical identity: two artifacts sharing a canonical id must have
// the same content hash. EXPECTED: counterexample found within scope
// (same canonical id, different content).
check CanonicalIdentityUnique {
  all a1, a2: Artifact |
    a1.canonId = a2.canonId implies a1.contentHash = a2.contentHash
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Shared resources: no two distinct modules write the same resource.
// EXPECTED: counterexample found within scope (a write-write clash).
check SharedResourceExclusive {
  all disj m1, m2: Module | no (m1.writes & m2.writes)
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Protocol transitions: every step-to-step transition must be one the
// protocol allows. EXPECTED: counterexample found within scope (an
// illegal jump between states).
check ProtocolTransitionsLegal {
  all s: Step | some s.next implies
    s.state -> s.next.state in Protocol.allowed
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Authority boundary: no adapter may claim an external-authority fact
// as proved here (L-04: Lean's compiler behavior is cited and pinned,
// never a LexLean-proved fact). EXPECTED: counterexample found within
// scope -- the model does not enforce the boundary, so Alloy exhibits
// an adapter claiming an external fact as proved. The boundary as
// recorded in the manifest is kind (b), a spec statement.
check AuthorityBoundary {
  all ad: Adapter | no ad.claimsProved
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// --- Discipline-sufficiency checks. EXPECTED: no counterexample
// within scope. These state what the missing enforcement must
// establish; they do not claim the repos establish it. ---

// Direct dependency closure suffices for transitive closure: if every
// covered module's direct deps are covered, every transitive dep is
// covered too. EXPECTED: no counterexample within scope.
check ClosureTransitive {
  (all a: Artifact, m: a.src | m.deps in a.src) implies
    (all a: Artifact, m: a.src | m.^deps in a.src)
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// The lockfile pin is functional by construction (at most one pinned
// toolchain per repo). EXPECTED: no counterexample within scope.
check LockfilePinFunctional {
  all r: Repo | lone Lock.pin[r]
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter

// Witness: a non-degenerate architecture instance exists within scope.
run ShowArchitecture {
  some a: Artifact | some a.src
  some c: Claim | c.kind = KernelVerified and some c.evidence
  some m: Module | some m.local
} for 4 Module, 3 Artifact, 3 Interface, 2 Version, 2 Toolchain,
    3 Claim, 3 Evidence, 2 KernelAudit, 2 Resource, 3 State,
    4 Step, 2 Trace, 4 Hash, 3 CanonId, 2 Authority,
    3 ExternalFact, 2 Adapter
