// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// LEXLEAN SYMBOLIC INVARIANT LATTICE -- FCA / Galois / concept-lattice core.
// Worker 1 of 5 (Alloy 6 models). Ordered by Ahmad 2026-11-28 ~01:09 PST.
//
// Source ground (audit/lexlean-invariants.md):
//   - FCA Context (G, M, I), Galois closure (up/down, bitwise AND),
//     concept lattice, and the inductive-family / Recursor-NbE /
//     Empty-type side exist ONLY in Ahmad's reference files
//     (lattice/lattice.rkt R-01..R-04, lattice/next-closure.rkt R-05..R-06,
//     proofs/formal/lean/LatticeIssue.lean R-08). None of the four
//     UOR-Foundation repos implements any lattice piece.
//   - Diagram: proofs/formal/lexlean-lattice.svg (top row FCA -> Galois ->
//     bottom-and-Kernel-K; bottom row Inductive Family -> Recursor/NbE ->
//     Empty Type; vertical arrows = the concept lattice is realized by
//     the inductive / recursor / empty-type side).
//   - The search is driven BY lattice operations (Galois closure,
//     NextClosure, Jaccard + power iteration over closed intents);
//     status labels (kernel_verified / tested / declared) are a property
//     the search consults, not the lattice's purpose.
//
// Scope discipline: every "no counterexample found" claim below is
// bounded. The exact scope is stated on each check command. Absence of
// a bounded counterexample is NOT a universal theorem.
//
// Run with Alloy 6.2.0 (org.alloytools.alloy.dist.jar, sha256
// 6b8c1cb5bc93bedfc7c61435c4e1ab6e688a242dc702a394628d9a9801edb78d)
// under Temurin JRE 21 (~/workspace/.tools/java/jdk-21.0.13.1+2-jre):
//   java -jar <alloy.jar> exec -c <CommandName> -o /tmp/alloy-out <file>.als

// ------------------------------------------------------------------
// 1. FCA context (G, M, I): objects = invariant rows (60 extracted),
//    attributes = the kinds / properties in the manifest.
//    The Racket reference uses 60-bit FxVector words (WORD-MASK);
//    Alloy models the same incidence as a relation, not as bit words.
// ------------------------------------------------------------------
sig Object {}
sig Attr {}
one sig Ctx { I: Object -> Attr }

// A-up: attributes shared by every object in A (bitwise AND over rows).
fun up[A: set Object]: set Attr {
  { m: Attr | all g: A | g -> m in Ctx.I }
}

// B-down: objects carrying every attribute in B.
fun down[B: set Attr]: set Object {
  { g: Object | all m: B | g -> m in Ctx.I }
}

// Galois closure of an intent: B |-> B-down-up (close-intent, R-06).
fun closeIntent[B: set Attr]: set Attr { up[down[B]] }

// Galois closure of an extent: A |-> A-up-down (galois-close, R-03).
fun closeExtent[A: set Object]: set Object { down[up[A]] }

// ------------------------------------------------------------------
// 2. Formal concepts: (extent, intent) with extent = intent-down and
//    intent = extent-up. Concepts are identified by their intent
//    (canonical identity: one concept per closed intent).
// ------------------------------------------------------------------
sig Concept {
  extent: set Object,
  intent: set Attr,
  // Vertical correspondence (diagram): the canonical normal form of
  // this concept on the inductive / NbE side. Deliberately partial:
  // nothing in the model forces every concept to HAVE a normal, so
  // the checks below can search for a closed set with no canonical
  // normal. (R-07: Lisp calls c(A) = (A-up)-down a "canonical normal
  // form"; no NbE implementation exists in any reference file.)
  normal: lone Concept
}
fact ConceptIsClosed {
  all c: Concept | c.extent = down[c.intent] and c.intent = up[c.extent]
}
fact ConceptIdentifiedByIntent {
  all c1, c2: Concept | c1.intent = c2.intent implies c1 = c2
}

// Concept-lattice order: c1 <= c2 iff extent(c1) subset extent(c2)
// (equivalently intent(c1) superset intent(c2)).
pred leq[c1, c2: Concept] { c1.extent in c2.extent }

// ------------------------------------------------------------------
// 3. NextClosure walk (Ganter, R-06): a step from one concept to the
//    next in lectic order. Deliberately unconstrained apart from
//    functionality: the checks search for a step that skips a concept
//    or repeats one. The discipline predicate states what a correct
//    NextClosure walk must satisfy.
// ------------------------------------------------------------------
one sig Walk {
  first: lone Concept,
  next: Concept -> lone Concept
}
fact WalkHasFirst { some Walk.first }

// A correct lectic walk: injective, acyclic, every non-first concept
// has a predecessor, the first concept has none.
pred walkDiscipline {
  all c: Concept | lone (Walk.next).c
  no c: Concept | c in c.^(Walk.next)
  all c: Concept | c != Walk.first implies some (Walk.next).c
  no (Walk.next).(Walk.first)
}

// ------------------------------------------------------------------
// 4. Inductive family side (R-01/R-02/R-08): RegId / ClaimState /
//    BuildState and the classify-inductive dispatch. VerifiedIssue
//    cannot hold BuildFailed; (SpecMet, BuildFailed) routes to the
//    bottom (BotTrash) partition. This is the bottom-row realization
//    of the concept lattice: only valid invariants inhabit ValidIssue.
// ------------------------------------------------------------------
sig RegId {}
abstract sig ClaimState {}
one sig SpecMet, OpenIssue extends ClaimState {}
abstract sig BuildState {}
one sig BuildPassed, BuildFailed extends BuildState {}

sig Issue {
  reg: one RegId,
  claim: one ClaimState,
  build: one BuildState
}
pred isVerified[i: Issue] { i.claim = SpecMet and i.build = BuildPassed }
pred isTracked[i: Issue] { i.claim = OpenIssue }
pred isBotTrash[i: Issue] { i.claim = SpecMet and i.build = BuildFailed }

// ------------------------------------------------------------------
// Checks. Scope: 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId.
// With 3 objects / 3 attributes there are at most 8 formal concepts,
// so 4 Concept atoms is a genuine (small) bound, not a vacuous one.
// ------------------------------------------------------------------

// Galois closure is extensive: B subset closeIntent[B]. EXPECTED: no
// counterexample within scope (mathematical property of the operators).
check GaloisExtensive {
  all B: set Attr | B in closeIntent[B]
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// Galois closure is idempotent: closing twice is closing once.
// EXPECTED: no counterexample within scope.
check GaloisIdempotent {
  all B: set Attr | closeIntent[closeIntent[B]] = closeIntent[B]
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// Galois closure is monotone. EXPECTED: no counterexample within scope.
check GaloisMonotone {
  all B1, B2: set Attr | B1 in B2 implies closeIntent[B1] in closeIntent[B2]
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// Extent closure is extensive and idempotent. EXPECTED: no
// counterexample within scope.
check ExtentClosure {
  all A: set Object | A in closeExtent[A] and
    closeExtent[closeExtent[A]] = closeExtent[A]
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// The concept-lattice order is antisymmetric (concepts are identified
// by intent, so mutual order forces identity). EXPECTED: no
// counterexample within scope.
check ConceptOrderAntisymmetric {
  all c1, c2: Concept | leq[c1, c2] and leq[c2, c1] implies c1 = c2
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// The concept-lattice order is transitive. EXPECTED: no counterexample
// within scope.
check ConceptOrderTransitive {
  all c1, c2, c3: Concept |
    leq[c1, c2] and leq[c2, c3] implies leq[c1, c3]
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// --- Search-driving role: counterexamples EXPECTED here. The model
// leaves `normal` and `Walk.next` unconstrained, so Alloy searches
// for the failure modes the discipline must rule out. ---

// A closed set with no canonical normal. EXPECTED: counterexample
// found within scope (a Concept whose `normal` is empty).
check ClosedSetHasNormal {
  all c: Concept | some c.normal
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// An NbE normal that violates the lattice order. EXPECTED:
// counterexample found within scope.
check NormalRespectsOrder {
  all c1, c2: Concept | leq[c1, c2] implies
    (some c1.normal and some c2.normal and leq[c1.normal, c2.normal])
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// A NextClosure step that skips a concept (a concept unreachable
// from the first concept). EXPECTED: counterexample found within scope.
check NextClosureCoversAll {
  all c: Concept | c in Walk.first.*(Walk.next)
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// A NextClosure step that repeats a concept (a cycle in `next`).
// EXPECTED: counterexample found within scope.
check NextClosureNoRepeat {
  no c: Concept | c in c.^(Walk.next)
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// The walk discipline suffices: an injective, acyclic walk in which
// every non-first concept has a predecessor and the first has none
// reaches every concept. EXPECTED: no counterexample within scope.
// (Finite descent: predecessors of any concept terminate, by
// acyclicity, at a concept with no predecessor, which can only be
// the first concept.)
check WalkDisciplineCoversAll {
  walkDiscipline implies all c: Concept | c in Walk.first.*(Walk.next)
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// --- Inductive-family side. EXPECTED: no counterexamples within
// scope; these are the R-01/R-02/R-08 invariants restated. ---

// classify-inductive is total: every issue lands in exactly one of
// Verified / Tracked / BotTrash (all four claim/build combinations
// are covered; the else branch is unreachable).
check ClassifyTotal {
  all i: Issue | isVerified[i] or isTracked[i] or isBotTrash[i]
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

check ClassifyExclusive {
  all i: Issue |
    (isVerified[i] and not isTracked[i] and not isBotTrash[i]) or
    (isTracked[i] and not isVerified[i] and not isBotTrash[i]) or
    (isBotTrash[i] and not isVerified[i] and not isTracked[i])
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// VerifiedIssue cannot hold BuildFailed (the bottom partition).
check VerifiedExcludesFailed {
  all i: Issue | isVerified[i] implies i.build != BuildFailed
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId

// Witness: a non-degenerate lattice instance exists within scope.
run ShowLattice {
  some c: Concept | some c.extent and some c.intent
  some i: Issue | isVerified[i]
  some j: Issue | isBotTrash[j]
} for 4 Concept, 3 Object, 3 Attr, 4 Issue, 3 RegId
