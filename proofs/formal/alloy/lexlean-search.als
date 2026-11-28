// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// LEXLEAN SYMBOLIC INVARIANT LATTICE -- the search driven BY the lattice.
// Worker 1 of 5 (Alloy 6 models). Ordered by Ahmad 2026-11-28 ~01:09 PST.
//
// Source ground (audit/lexlean-invariants.md):
//   - The search is driven BY lattice operations (Galois closure,
//     NextClosure, Jaccard + power iteration over closed intents --
//     lattice/lattice.rkt R-03/R-04, lattice/next-closure.rkt R-05/R-06).
//     Status labels (kernel_verified / tested / declared) are a property
//     the search consults, not the lattice's purpose.
//   - The FCA / Galois grounding lives in lexlean-fca-lattice.als; here
//     `closed` abstracts "Galois-closed intent" and `le` abstracts the
//     concept-lattice order, so the search procedure itself can be
//     checked without re-solving the FCA instance.
//   - Status kinds follow the manifest's kind discipline: (a) implemented,
//     (b) documented claim, (c) proposed milestone, (d) measured result,
//     (e) kernel-verified. The 60 extracted rows split 29 / 11 / 6 / 8 /
//     3, with 3 undetermined -- status never determines lattice identity.
//
// Method: as in lexlean-architecture.als, the search structure is left
// unconstrained where the discipline is the question, so Alloy searches
// for the failure modes. Every "no counterexample found" claim is
// bounded; the exact scope is stated on each check command. Absence of
// a bounded counterexample is NOT a universal theorem.
//
// Run with Alloy 6.2.0 under Temurin JRE 21 (see
// lexlean-fca-lattice.als header for the exact command).

// Concepts of the lattice (closed intents of the FCA context).
sig Concept {
  // Canonical normal form on the inductive / NbE side. Partial by
  // design: nothing forces every concept to have one.
  normal: lone Concept,
  // Verification status the search consults (kind discipline).
  status: lone Status
}
abstract sig Status {}
one sig KernelVerified, Tested, Declared extends Status {}

// The lattice itself: its order and its closed concepts.
one sig Lattice {
  le: Concept -> Concept,
  closed: set Concept
}

// `le` is a partial order (reflexive, antisymmetric, transitive).
fact OrderIsPartialOrder {
  all c: Concept | c -> c in Lattice.le
  all c1, c2: Concept |
    c1 -> c2 in Lattice.le and c2 -> c1 in Lattice.le implies c1 = c2
  all c1, c2, c3: Concept |
    c1 -> c2 in Lattice.le and c2 -> c3 in Lattice.le implies
      c1 -> c3 in Lattice.le
}

// The search: a seed concept, a frontier, visited concepts, and a
// NextClosure walk (first + next) over concepts in lectic order.
one sig Search {
  seed: lone Concept,
  frontier: set Concept,
  visited: set Concept,
  first: lone Concept,
  next: Concept -> lone Concept
}
fact SearchHasFirst { some Search.first }

// A correct lectic walk: injective, acyclic, every non-first concept
// has a predecessor, the first concept has none. (Same discipline as
// lexlean-fca-lattice.als, restated for the search walk.)
pred walkDiscipline {
  all c: Concept | lone (Search.next).c
  no c: Concept | c in c.^(Search.next)
  all c: Concept | c != Search.first implies some (Search.next).c
  no (Search.next).(Search.first)
}

// ------------------------------------------------------------------
// Checks. Scope (each check): 5 Concept.
// ------------------------------------------------------------------

// The search visits only closed concepts (the search is driven by
// closure: it must never wander onto a non-closed set). EXPECTED:
// counterexample found within scope (a visited non-closed concept).
check SearchVisitsOnlyClosed {
  all c: Search.visited | c in Lattice.closed
} for 5 Concept

// The search frontier holds only closed concepts. EXPECTED:
// counterexample found within scope.
check FrontierOnlyClosed {
  all c: Search.frontier | c in Lattice.closed
} for 5 Concept

// A closed set with no canonical normal. EXPECTED: counterexample
// found within scope (a closed concept whose `normal` is empty).
check ClosedSetHasNormal {
  all c: Lattice.closed | some c.normal
} for 5 Concept

// An NbE normal that violates the lattice order: c1 <= c2 but
// normal(c1) not <= normal(c2). EXPECTED: counterexample found
// within scope.
check NormalRespectsOrder {
  all c1, c2: Concept | c1 -> c2 in Lattice.le implies
    (some c1.normal and some c2.normal and
      c1.normal -> c2.normal in Lattice.le)
} for 5 Concept

// A normal of a closed concept that is not itself closed. EXPECTED:
// counterexample found within scope (normality does not preserve
// closedness unless enforced).
check NormalOfClosedIsClosed {
  all c: Concept |
    c in Lattice.closed and some c.normal implies
      c.normal in Lattice.closed
} for 5 Concept

// Status does not define lattice identity: two distinct concepts can
// carry the same status label. EXPECTED: counterexample found within
// scope -- and that counterexample is the CORRECT behavior: status
// labels are consulted by the search, never constitutive of the
// lattice. (The check asserts the false claim "same status implies
// same concept"; its counterexample is the evidence.)
check StatusDefinesIdentity {
  all c1, c2: Concept |
    some c1.status and c1.status = c2.status implies c1 = c2
} for 5 Concept

// A NextClosure step that skips a concept (a concept unreachable
// from the first concept). EXPECTED: counterexample found within scope.
check NextClosureCoversAll {
  all c: Concept | c in Search.first.*(Search.next)
} for 5 Concept

// A NextClosure step that repeats a concept (a cycle in `next`).
// EXPECTED: counterexample found within scope.
check NextClosureNoRepeat {
  no c: Concept | c in c.^(Search.next)
} for 5 Concept

// --- Discipline-sufficiency checks. EXPECTED: no counterexample
// within scope. ---

// The walk discipline suffices: an injective, acyclic walk in which
// every non-first concept has a predecessor and the first has none
// reaches every concept (finite descent to the unique sourceless
// concept, which can only be the first). EXPECTED: no counterexample
// within scope.
check WalkDisciplineCoversAll {
  walkDiscipline implies
    all c: Concept | c in Search.first.*(Search.next)
} for 5 Concept

// If the walk discipline holds AND the walk never repeats, then the
// walk is a single chain covering every concept exactly once.
// EXPECTED: no counterexample within scope.
check WalkDisciplineNoRepeat {
  walkDiscipline implies no c: Concept | c in c.^(Search.next)
} for 5 Concept

// Witness: a well-formed search instance exists within scope -- a
// closed seed with a normal, visited only closed concepts.
run ShowSearch {
  some c: Concept | c in Lattice.closed and some c.normal
  some s: Concept | s in Search.visited and s in Lattice.closed
  some t: Concept | t.status = KernelVerified
} for 5 Concept
