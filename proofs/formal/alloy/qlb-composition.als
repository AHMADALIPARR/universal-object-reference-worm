// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// QLB Part 4 -- Alloy 6: search for incompatible compositions and
// structural counterexamples in the QLB lemma-composition discipline.
//
// Worker 4 of 5 (Picat + ISO Prolog composition + Alloy). Ordered by
// Ahmad 2026-11-28 ~02:14 PST.
//
// Source ground:
//   - Lemma facts are the SEED-CORPUS-DERIVED table of
//     kernels/symbolic/qlb-search.pi and proofs/grh-graph/qlb-compose.pl:
//     2 LCF-certified ops (lisp/uor_lcf_kernel.lisp, FCA masks 33 and 4),
//     2 kernel_verified contracts (k66, k112, Lean receipts), tested
//     contracts (k110, k111, k51, k52, k114), kind-(a) corpus rows
//     (R-03, R-04), 1 declared synthesized artifact (partition_proof_n21).
//     Part 1's canonical lemma table (lattice/qlb-lemmas.rkt) did not
//     exist when this model ran; Part 2's QROM lookup was not delivered.
//   - The premise rule (Ahmad, 2026-11-28): a lemma is usable as a
//     PREMISE only if it carries an LCF thm or is kernel_verified;
//     tested / declared lemmas are CONSTRAINTS, never premises. Racket
//     mask comparison establishes COMPATIBILITY; the LCF thm is the
//     SEMANTIC PROOF.
//   - Compatibility: contract compatible/3 facts from
//     proofs/grh-graph/uorw-contracts.pl (abstracted here as the World
//     compat relation) and the FCA mask meet (verify-rewrite-fca gate
//     of lisp/uor_lcf_kernel.lisp).
//
// Method: as in lexlean-search.als, the compat relation and the lookup
// relation are left deliberately unconstrained where the discipline is
// the question, so Alloy searches for the failure modes. Every "no
// counterexample found" claim is bounded; the exact scope is stated on
// each check command. Absence of a bounded counterexample is NOT a
// universal theorem. The LCF ops are certified over the Boyer-Moore
// applicative model, not over extracted Rust source (none exists on
// this host).
//
// Run with Alloy 6.2.0 under Temurin JRE 21:
//   java -jar ~/workspace/.tools/alloy/org.alloytools.alloy.dist.jar \
//     exec -c "*" -t xml -o /tmp/alloy-qlb4 \
//     proofs/formal/alloy/qlb-composition.als
// (see qlb-RESULTS.md for verbatim commands and outputs).

// The six FCA invariant bits (lattice/compiler_manifest.rkt).
abstract sig Inv {}
one sig Linearity, Symmetry, RankPreserving, NormPreserving,
  Equivariant, ContractionAssoc extends Inv {}

// Verification status (kind discipline, uorw-contracts.pl).
abstract sig Status {}
one sig KernelVerified, Tested, Declared extends Status {}

// Evidence that licenses a premise: an LCF thm (lisp/uor_lcf_kernel.lisp)
// or a Lean kernel receipt (k66 ref_001, k112 det_001). A lemma with no
// thm tuple has no premise license, whatever its mask claims.
sig Thm {}

// A canonical address (file + anchor). Unique per lemma.
sig Addr {}

// A lemma: its claimed invariant mask (as a set of Inv), its status,
// its premise-licensing evidence (if any), and its canonical address.
sig Lemma {
  inv: set Inv,
  status: one Status,
  thm: lone Thm,
  addr: one Addr
}
fact AddrUnique {
  all disj l1, l2: Lemma | l1.addr != l2.addr
}

// A premise is licensed ONLY by kernel_verified status PLUS evidence.
// A tested/declared lemma, or a kernel_verified lemma with no thm, is
// not a premise. (A mask alone earns nothing.)
pred premiseOK[l: Lemma] {
  l.status = KernelVerified
  some l.thm
}

// Contract compatibility (compatible/3 in uorw-contracts.pl) and FCA
// mask-meet compatibility, abstracted as one relation. Deliberately
// unconstrained: the checks search for pairs it does NOT cover.
one sig World {
  compat: Lemma -> Lemma
}

// A composed derivation: a chain of lemmas (first + next, in order),
// the required invariant mask, and a verified marker (present only
// when the derivation is claimed verified).
one sig Verified {}
sig Derivation {
  members: set Lemma,
  first: one Lemma,
  next: Lemma -> lone Lemma,
  required: set Inv,
  verified: lone Verified
}

// The chain discipline (same walk discipline as lexlean-search.als):
// first has no predecessor, every other step has exactly one, the walk
// is acyclic and reaches every step from the first.
fact ChainWellFormed {
  all d: Derivation {
    some d.members
    d.first in d.members
    d.next in d.members -> d.members
    no c: d.members | c in c.^(d.next)
    all c: d.members | c != d.first implies one (d.next).c
    no (d.next).(d.first)
    d.members in d.first.*(d.next)
  }
}

// The FCA mask meet over a derivation's steps: an invariant survives
// the composition only if every step carries it.
fun chainMeet[d: Derivation]: set Inv {
  { i: Inv | all s: d.members | i in s.inv }
}

// What a VERIFIED derivation must satisfy (the enforcement point):
// every step is a licensed premise, every adjacent pair is compatible
// (contract compat OR mask-meet cover -- both are folded into compat
// plus the meet check below), and the meet covers the required mask.
fact VerifiedRequires {
  all d: Derivation | some d.verified implies {
    all s: d.members | premiseOK[s]
    all a, b: Lemma | a -> b in d.next implies a -> b in World.compat
    d.required in chainMeet[d]
  }
}

// A lookup: a query (required mask) and the lemma it returned, plus
// ancilla cells that the lookup was supposed to uncompute to zero.
// The lookup relation is deliberately unconstrained: the checks search
// for lookups that return the wrong lemma or leave ancilla non-zero.
sig Query {
  required: set Inv
}
sig Cell {
  val: Int
}
sig Lookup {
  query: one Query,
  returned: lone Lemma,
  ancilla: set Cell
}

// ------------------------------------------------------------------
// Checks. Scope (each check): 4 Lemma, 3 Derivation, 3 Lookup,
// 3 Query, 3 Cell, 4 Addr, 3 Thm, 6 Inv, 4 Int.
// ------------------------------------------------------------------

// (a) A composed derivation whose steps are individually certified
// but whose composition is not: every step is a licensed premise,
// yet some adjacent pair is incompatible.
assert CertifiedStepsButBadComposition {
  no d: Derivation |
    (all s: d.members | premiseOK[s]) and
    (some a, b: Lemma | a -> b in d.next and a -> b not in World.compat)
}
check CertifiedStepsButBadComposition for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int

// (b) A lookup that returns a lemma whose mask does not match the
// required mask: the returned lemma's invariants do not cover the
// query's required mask.
assert LookupMaskMatches {
  no l: Lookup |
    some l.returned and not (l.query.required in l.returned.inv)
}
check LookupMaskMatches for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int

// (c) An ancilla left non-zero after the lookup (uncomputation
// failure): some ancilla cell of a lookup has a non-zero value.
assert AncillaUncomputed {
  no l: Lookup | some c: l.ancilla | c.val != 0
}
check AncillaUncomputed for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int

// (d) No verified derivation may use a tested lemma as a premise.
// Must hold within scope: it follows from VerifiedRequires.
assert NoVerifiedWithTestedPremise {
  no d: Derivation |
    some d.verified and some s: d.members | s.status = Tested
}
check NoVerifiedWithTestedPremise for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int

// (e) No verified derivation may use a declared lemma as a premise.
assert NoVerifiedWithDeclaredPremise {
  no d: Derivation |
    some d.verified and some s: d.members | s.status = Declared
}
check NoVerifiedWithDeclaredPremise for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int

// (f) No verified derivation may contain an incompatible adjacent pair.
assert VerifiedNeedsCompat {
  no d: Derivation |
    some d.verified and
    (some a, b: Lemma | a -> b in d.next and a -> b not in World.compat)
}
check VerifiedNeedsCompat for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int

// (g) No verified derivation may claim a required mask its meet does
// not cover (the e8 -> lut BOT-TRASH shape: individually certified
// steps, joint meet 0, required 33).
assert VerifiedNeedsMaskCover {
  no d: Derivation |
    some d.verified and not (d.required in chainMeet[d])
}
check VerifiedNeedsMaskCover for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int

// A non-degenerate verified derivation exists: at least two steps,
// a non-empty required mask, verified. (Shows the discipline is
// satisfiable, not vacuous.)
run ShowComposition {
  some d: Derivation |
    some d.verified and #d.members >= 2 and some d.required
} for
  4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm,
  6 Inv, 4 Int
