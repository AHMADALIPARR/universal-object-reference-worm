// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// tensor-shape.als -- Alloy countermodels for invalid shape, grade and
// interface compositions in the BOTT-GALOIS SYMBOLIC TENSOR KERNEL.
//
// Component 8 of the kernel. Works only in lattice/alloy/; see
// lattice/compiler_manifest.rkt for the invariant-bitmask conventions
// (bits 0-5: linearity, symmetry, rank-preserving, norm-preserving,
// group-equivariant, contraction-assoc) and the TensorSig shape
// conventions (tensors have input shapes, output shapes, invariant
// masks).
//
// Modelling choices:
//   - A Tensor carries a total shape map over a small fixed set of
//     Index atoms (Idx), a nominal rank, a Bott-period grade in
//     0..8, and a 6-bit invariant mask invMask in 0..63.
//   - A ContractStep contracts left.shape[leftIdx] against
//     right.shape[rightIdx] and produces result. Nothing in the
//     facts forces the contracted dims to agree or the result grade
//     to be bounded by the inputs: that is exactly what the
//     assertions below probe. A fact that forbade invalid
//     compositions would make the countermodels unfindable, so the
//     facts only enforce tensor well-formedness (positive dims,
//     grade in the Bott range, rank in 1..3, mask in 0..63).
//   - An Interface connects producer.shape[outIdx] (the producer
//     output dim) to consumer.shape[inIdx] (the consumer input dim).
//
// Expected outcomes (each check is bounded, scope 3, 7-bit ints --
// bitwidth 7, not 6, because the mask bound 63 is only
// representable with 7-bit signed ints, range -64..63; with
// bitwidth 6 the literal 63 makes the mask fact unsatisfiable):
//   - NoInvalidContract, GradePreserved, InterfaceMatch: FAIL with
//     a counterexample. The counterexample is the desired result: it
//     proves the model can express the invalid composition, so the
//     compiler must forbid it rather than the model ruling it out.
//   - ValidContractExists (run): SAT, exhibiting a well-formed
//     contraction of two rank-2 tensors over a shared dim.

module tensorShape

// A dimension position. The fixed Idx set stands in for the shape
// index set; a tensor's shape is a total map Idx -> Int.
sig Idx {}

// A symbolic tensor: shape over Idx, nominal rank, Bott grade,
// 6-bit invariant mask (see compiler_manifest.rkt, bits 0-5).
sig Tensor {
  shape: Idx -> one Int,
  rank: Int,
  grade: Int,
  invMask: Int
}

// One contraction step: contract left at leftIdx against right at
// rightIdx, yielding result.
sig ContractStep {
  left, right, result: Tensor,
  leftIdx, rightIdx: Idx
}

// A producer/consumer interface: the producer's output dim outIdx
// feeds the consumer's input dim inIdx.
sig Interface {
  producer, consumer: Tensor,
  outIdx, inIdx: Idx
}

// Tensor well-formedness only. Deliberately does NOT require
// contracted dims to agree, result grades to be bounded, or
// interface shapes to match; those are the assertions' job.
fact TensorWellFormed {
  // Valid shapes have all dims > 0.
  all t: Tensor, i: Idx | t.shape[i] > 0
  // Grades live in the Bott period range 0..8.
  all t: Tensor | t.grade >= 0 and t.grade <= 8
  // Nominal rank is small and positive.
  all t: Tensor | t.rank >= 1 and t.rank <= 3
  // Invariant mask is 6 bits: bits 0-5 per compiler_manifest.rkt.
  all t: Tensor | t.invMask >= 0 and t.invMask <= 63
}

// (a) Every contract step has equal contracted dims.
//     EXPECTED: VIOLATED -- counterexample shows a mismatched-dim
//     contraction, proving the model can express it.
assert NoInvalidContract {
  all s: ContractStep |
    s.left.shape[s.leftIdx] = s.right.shape[s.rightIdx]
}
check NoInvalidContract for 3 but 7 int

// (b) Contracting two tensors yields a result grade no larger than
//     the sum of the input grades (for two grade-g tensors: 2g).
//     EXPECTED: VIOLATED -- counterexample shows a result grade
//     above the bound, e.g. grade 0 + grade 0 contracting to a
//     grade > 0 result.
assert GradePreserved {
  all s: ContractStep |
    s.result.grade <= s.left.grade + s.right.grade
}
check GradePreserved for 3 but 7 int

// (c) Every interface connects tensors whose output/input shapes
//     agree.
//     EXPECTED: VIOLATED -- counterexample shows a shape-mismatched
//     interface.
assert InterfaceMatch {
  all i: Interface |
    i.producer.shape[i.outIdx] = i.consumer.shape[i.inIdx]
}
check InterfaceMatch for 3 but 7 int

// A well-formed contraction of two rank-2 tensors over a shared dim
// exists. EXPECTED: SAT (instance found).
pred ValidContractExists {
  some s: ContractStep |
    s.left.rank = 2 and s.right.rank = 2 and
    s.left.shape[s.leftIdx] = s.right.shape[s.rightIdx]
}
run ValidContractExists for 3 but 7 int
