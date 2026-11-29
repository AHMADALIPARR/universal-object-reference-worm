<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# CRT Implementation Refinement — Modula-2 backend to mathematical specification

Phase III, step 5. Sealed baseline: commit 2658957a. This document maps
every relevant Modula-2 function in `kernels/arithmetic/modula2/` to the
mathematical specification it refines, states the exact precondition under
which the refinement holds, and records the refinement status. It does NOT
claim implementation equivalence as proved: Modula-2 semantics and m2lib
correctness are not formally established in any kernel, so every
implementation-equivalence obligation stays OPEN. What is proved is the
mathematics (Lean / Isabelle / Coq, see the ledger in
`audit/formal-catalog.md`); what is runtime-tested is the backend's
agreement with the mathematics on the exercised inputs (4706 Modula-2
tests, 31 Janet differential checks, `make verify` green).

## Conventions

- `LONGCARD` = unsigned 64-bit, range [0, 2^64 - 1]. `LONGINT` = signed
  64-bit, range [-2^63, 2^63 - 1]. No REAL / LONGREAL anywhere.
- A Modula-2 procedure returning BOOLEAN returns FALSE (and leaves its VAR
  result undefined) on any invalid input; it never returns a value for an
  invalid input. The refinement obligation for such a procedure is twofold:
  (a) when it returns TRUE, its result satisfies the spec; (b) when the
  spec's preconditions fail, it returns FALSE. Part (a) is what the
  mathematics covers; part (b) is runtime-tested only.
- "Math spec" names the Lean theorem in
  `proofs/formal/lean/GeneralCRT.lean` or `proofs/formal/lean/WordRefinement.lean`,
  the Isabelle theorem in `isabelle/UORW_CRT.thy`, or the Coq theorem in
  `proofs/formal/coq/GeneralCRT.v`. "—" means no proved spec exists for
  that operation; the obligation is runtime-tested only.
- Machine arithmetic (mod 2^64, checked add/mul) and residue arithmetic
  (mod M, AddMod/MulMod) are distinct: a checked operation fails (FALSE)
  when its true integer result reaches 2^64; a modular operation reduces
  modulo its modulus m and never exceeds m. The refinement keeps them
  separate; no theorem equates a 2^64 wrap with a mod-M reduction.

## ExactInteger — checked 64-bit contract

| Modula-2 | Math spec | Precondition (for the spec to apply) | Status |
|---|---|---|---|
| `CheckedAdd(a, b, VAR r)` | `WordRefinement.word_add_toNat`: `(ofNat 64 a + ofNat 64 b).toNat = a + b` when `a + b < 2^64` | `a + b < 2^64`; else FALSE | MACHINE_MODEL_PROVED (model) / OPEN (implementation) |
| `CheckedMul(a, b, VAR r)` | `WordRefinement.word_mul_toNat`: `(ofNat 64 a * ofNat 64 b).toNat = a * b` when `a * b < 2^64` | `a * b < 2^64`; else FALSE | MACHINE_MODEL_PROVED (model) / OPEN (implementation) |
| `CheckedSub(a, b, VAR r)` | Nat subtraction `a - b` (no Lean/Isabelle theorem; trivially `a - b` when `b <= a`) | `b <= a`; else FALSE | RUNTIME_TESTED |
| `InModulusRange(m)` | `1 <= m <= 2^32 - 1` (a bound, not a theorem) | — | RUNTIME_TESTED |

## ModularArithmetic — adapter to m2lib

| Modula-2 | Math spec | Precondition | Status |
|---|---|---|---|
| `Gcd(a, b)` | `Nat.gcd` (Lean core) / `Z.gcd` (Coq) / `gcd` (Isabelle, `bezout_one`) | — | MACHINE_MODEL_PROVED (model, via the kernels' gcd) / OPEN (m2lib) |
| `ExtGcd(a, b, VAR x, y)` | `GeneralCRT.bezout`: `∃ u v : Int, u*a + v*b = gcd a b` (Lean); `bezout_one_Z` (Coq); `bezout_one` (Isabelle) | `|a|, |b| < 2^62` (ModArith's documented bound; the math spec has no such bound) | GENERAL_THEOREM_PROVED (math) / OPEN (implementation: the 2^62 bound is a Modula-2-side restriction with no kernel counterpart) |
| `ModInverse(a, m, VAR r)` | `WordRefinement.mod_inverse_from_bezout`: if `(a:Int)*u + (m:Int)*v = 1` and `1 < m` then `(a * (u % m).toNat) % m = 1` | `1 < m`, `gcd(a, m) = 1`; `m = 1` gives `r = 0` (the math spec is FALSE for `m = 1`, and the backend returns 0 there — the two agree only because the backend special-cases it) | MACHINE_MODEL_PROVED (model, `1 < m` case) / OPEN (implementation) |
| `AddMod(a, b, m)` | `WordRefinement.word_addmod`: `(ofNat 64 ((a+b) % m)).toNat = (a+b) % m` when the sum is `< 2^64` | `0 < m`, `m < 2^64`, `a + b < 2^64` | MACHINE_MODEL_PROVED (model) / OPEN (implementation) |
| `MulMod(a, b, m)` | `WordRefinement.mulmod_correct`: the double-and-add `mulmod_aux` equals `(a*b) % m` | `0 < m`, `a < m`, `b < 2^fuel` (fuel suffices) | MACHINE_MODEL_PROVED (model) / OPEN (implementation: the Modula-2 MulMod is m2lib's binary multiplication, not the Lean `mulmod_aux`; they agree on all runtime-tested inputs) |
| `Coprime(a, b)` | `Nat.Coprime` / `Z.gcd = 1` / `coprime` | — | RUNTIME_TESTED (decision procedure; the kernels prove the same gcd facts) |
| `PairwiseCoprime(n, VAR moduli)` | `List.Pairwise Nat.Coprime` (Lean `crt_list` hypothesis) | `n >= 1`, every modulus `1 <= m <= 2^32 - 1` | GENERAL_THEOREM_PROVED (as a hypothesis of `crt_list`) / OPEN (implementation) |
| `ModulusProduct(n, VAR moduli, VAR product)` | Product construction: only the ZM-02 concrete bound is proved (`WordRefinement.zm02_modulus_product_bound`: `M < 2^64`; `zm02_modulus_product_bound_40`: `M < 2^40`). A general two-factor checked-product lemma is OPEN (redundant with `word_mul_toNat`). | product `< 2^64`, built only by `CheckedMul` | CONCRETE_INSTANCE_PROVED (ZM-02) / OPEN (general construction, implementation) |

## CRT — the two reconstruction algorithms

| Modula-2 | Math spec | Precondition | Status |
|---|---|---|---|
| `ResidueDecompose(a, b, n, VAR moduli, VAR residues)` | Residue definition `r_i = (a+b) mod m_i` (used in `crt_list`; no standalone theorem) | `a + b < 2^64`, `1 <= n <= 8`, moduli in range | RUNTIME_TESTED |
| `PartialProducts(n, VAR moduli, product, VAR partials)` | `P_i = M / m_i` (definition; `crt_list` uses the complementary product implicitly via `crt_two`) | product divisible by every modulus | RUNTIME_TESTED |
| `ModularInverses(n, VAR moduli, VAR partials, VAR inverses)` | `GeneralCRT` inverse existence (from `bezout` + `mod_inverse_from_bezout`); ZM-02 instances `zm02_inverse_0..3` by `decide` | pairwise coprime, `1 < m_i` | CONCRETE_INSTANCE_PROVED (ZM-02 inverses) / GENERAL_THEOREM_PROVED (existence) / OPEN (implementation) |
| `ClassicalCRT(n, VAR residues, VAR moduli, VAR x)` | `GeneralCRT.crt_list` (Lean, n-ary, existence); `UORW_CRT.crt_two` (Isabelle, two-modulus); `GeneralCRT.crt_two_Z` (Coq, two-modulus) | pairwise coprime, `0 < m_i`, residues canonical | GENERAL_THEOREM_PROVED (math, Lean n-ary) / OPEN (implementation: the classical partial-product algorithm is not formally tied to `crt_list`) |
| `IncrementalCRT(n, VAR residues, VAR moduli, VAR x)` | Same as `ClassicalCRT` (the spec is algorithm-independent: existence + uniqueness pin the value) | pairwise coprime, `0 < m_i`, residues canonical | GENERAL_THEOREM_PROVED (math) / OPEN (implementation: the Garner-style fold is not formally tied to `crt_list`) |
| `ComponentAdd(a, b, n, VAR moduli, VAR residues)` | Addition preservation (part of the CRT: `(a+b) mod m_i` is the componentwise sum; proved as a consequence of `crt_list` + `Nat.add_mod`, not as a standalone theorem) | `a + b < 2^64` | GENERAL_THEOREM_PROVED (as a consequence) / OPEN (implementation) |
| `DirectMod(a, b, m, VAR r)` | `r = (a+b) mod m` (definition; `WordRefinement.word_addmod`) | `a + b < 2^64`, `m > 0` | MACHINE_MODEL_PROVED (model) / OPEN (implementation) |

## CRTIdempotents — idempotent algebra (ZM-02 concrete instance)

| Modula-2 | Math spec | Precondition | Status |
|---|---|---|---|
| `Idempotents(VAR e, m, n, M)` | `e_i = M_i * u_i mod M` (definition; Lean `zm02_idem_*` prove the ZM-02 values) | pairwise coprime, `M` the product | CONCRETE_INSTANCE_PROVED (ZM-02 values, Lean) / OPEN (general construction, implementation) |
| `CheckIdempotence(e, n, M)` | Lean `zm02_idem_idempotent_0..3`: `e_i^2 % M = e_i` (by `decide`, no axioms) | ZM-02 moduli | CONCRETE_INSTANCE_PROVED (Lean) / RUNTIME_TESTED (backend check) |
| `CheckOrthogonality(e, n, M)` | Lean `zm02_idem_orthogonal_01/02/03/12/13/23`: `e_i*e_j % M = 0` (by `decide`, no axioms) | ZM-02 moduli | CONCRETE_INSTANCE_PROVED (Lean) / RUNTIME_TESTED (backend check) |
| `CheckPartitionOfUnity(e, n, M)` | Lean `zm02_idem_partition`: `(Σ e_i) % M = 1` (by `decide`, no axioms) | ZM-02 moduli | CONCRETE_INSTANCE_PROVED (Lean) / RUNTIME_TESTED (backend check) |
| `CheckComponentSelection(e, m, n)` | Lean `zm02_idem_select`: the residue matrix is the Kronecker delta (by `decide`, no axioms) | ZM-02 moduli | CONCRETE_INSTANCE_PROVED (Lean) / RUNTIME_TESTED (backend check) |
| `ReconstructViaIdempotents(r, e, n, M, VAR x)` | Lean `zm02_idem_reconstruct`: `(Σ r_i*e_i) % M = 1111111110` (by `decide`, no axioms); `zm02_idem_canonical_0` derives `e_0` from `crt_list_unique` | ZM-02 moduli/residues | CONCRETE_INSTANCE_PROVED (Lean) / RUNTIME_TESTED (backend check) |

## CRToperators — residue-ring operators

| Modula-2 | Math spec | Precondition | Status |
|---|---|---|---|
| `ApplyOperator(e_i, x, M)` | `P_i(x) = e_i * x mod M` (definition; `MulMod` spec) | `0 < M` | RUNTIME_TESTED (no Lean formalization of the operator properties) |
| `CheckOperatorIdempotence(e, n, M, x)` | — (not formalized in Lean/Isabelle/Coq) | — | RUNTIME_TESTED |
| `CheckOperatorOrthogonality(e, n, M, x)` | — | — | RUNTIME_TESTED |
| `CheckOperatorIdentity(e, n, M, x)` | — | — | RUNTIME_TESTED |
| `CheckOperatorSelection(e, m, n, M, x)` | — | — | RUNTIME_TESTED |
| `CheckOperatorProperties(e, m, n, M, x)` | — | — | RUNTIME_TESTED |

The operator properties (CRT-M2-013/014) are NOT formalized in any kernel.
The Modula-2 runtime verification (4706 tests, incl. 1155 exhaustive
operator checks on moduli [3,5,7,11]) is the only evidence for them, and
the ledger records them as RUNTIME_TESTED. Formalizing `P_i` idempotence /
orthogonality / identity / selection as Lean theorems is open work.

## Remaining implementation assumptions (explicit)

1. **Modula-2 semantics.** There is no formal semantics for GNU Modula-2
   (gm2 13.3.0, ISO dialect) in any kernel used here. The claim "this
   Modula-2 procedure computes the mathematical function" is therefore not
   a theorem anywhere; it is a runtime differential claim (the backend's
   outputs agree with the Janet oracle and the Lean/Isabelle/Coq theorems
   on all exercised inputs).
2. **m2lib correctness.** `NatArith`, `NumberTheory`, `ModArith` (incl.
   `ModArith.Crt`, `ModInverse`, `ExtGcd`) are reused, not re-proved.
   Their correctness is runtime-tested (m2lib's own test suites, claimed
   in its README: TestCore 1673/0, TestBig 980/0, TestSeq 86/0,
   TestSearch 167/0, TestOeis 559/0) and differentially cross-checked, not
   formally proved.
3. **Checked-operation contract.** `CheckedAdd`/`CheckedMul` returning
   FALSE on overflow is a documented contract (ExactInteger.def), not a
   proved property. The Lean `word_add_toNat` / `word_mul_toNat` prove the
   corresponding statements about `WordDialect.Word 64`, a model of a
   64-bit word, not about the compiled Modula-2 code.
4. **ModInverse `m = 1` case.** The Lean `mod_inverse_from_bezout`
   requires `1 < m` (the statement is false for `m = 1`). The backend
   returns `r = 0` for `m = 1` by special case. The two agree only because
   of that special case; there is no unified theorem covering `m = 1`.
5. **The `2^62` ExtGcd bound.** `ModArith.ExtGcd` requires `|a|, |b| < 2^62`
   so the Bézout coefficients stay representable. The mathematical Bézout
   theorem has no such bound. Inputs outside it are rejected by the
   backend, not handled by the mathematics.
6. **Classical vs incremental.** Both algorithms are proved (in the math)
   to return the canonical representative by existence + uniqueness, but
   the algorithms themselves (partial-product summation; Garner fold) are
   not formally tied to `crt_list` / `crt_two`. Their equivalence is
   runtime evidence (both return 1111111110 on ZM-02; 4706 tests).
