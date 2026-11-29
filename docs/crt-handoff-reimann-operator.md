<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Reimann-Operator handoff — versioned arithmetic specification (Phase III)

Version: Phase III, 2026-11-29. Source repository: UORW
(`github.com/AHMADALIPARR/universal-object-reference-worm`).
Sealed baseline: commit `2658957a` (Phase I + II, Modula-2 CRT backend +
idempotents + operators, 4706 tests, 31 Janet checks, five-stage pipeline
green). Phase III commit: PENDING — the Phase III files listed below are
in the UORW working tree and are NOT yet pushed; the commit hash will be
recorded here once Ahmad approves the push. Do not consume this handoff
as a released version until that hash is filled in.

This document is delivered IN UORW. It is not written into the
Reimann-Operator repository (that is the main chat's lane). The receiving
repository imports the specification and the evidence manifest below; it
does not import UORW code.

## 1. General CRT statements (proved)

Two-modulus CRT, existence with canonical bounds. For `0 < m1`, `0 < m2`,
`gcd m1 m2 = 1`, `0 <= r1 < m1`, `0 <= r2 < m2`, there is `x` with
`0 <= x < m1 * m2`, `x mod m1 = r1`, `x mod m2 = r2`.
- Lean: `GeneralCRT.crt_two` (core + Std, no Mathlib).
- Isabelle: `UORW_CRT.crt_two` (Main only, no Cong).
- Coq: `GeneralCRT.crt_two_Z` (submitted to CI; result pending).

Two-modulus CRT, uniqueness. Two numbers in `[0, m1*m2)` agreeing on both
residues are equal.
- Lean: `GeneralCRT.crt_two_unique`.
- Isabelle: `UORW_CRT.crt_two_unique`.
- Coq: `GeneralCRT.crt_two_unique_Z` (CI pending).

N-ary CRT (arbitrary finite families, pairwise coprime, list form).
- Lean: `GeneralCRT.crt_list` (existence), `GeneralCRT.crt_list_unique`
  (uniqueness). This is the ONLY n-ary proof; Isabelle and Coq prove the
  two-modulus case only. The Isabelle/Coq n-ary versions are open work.

Bézout's identity (the engine underneath the CRT).
- Lean: `GeneralCRT.bezout` (proved from scratch by strong induction;
  core + Std has no Bézout).
- Isabelle: `UORW_CRT.bezout_one` (from `bezout_int`, in Main).
- Coq: `GeneralCRT.bezout_one_Z` (from `Zis_gcd_bezout`; CI pending).

Witness identities (both directions).
- Lean: `GeneralCRT.crt_witness_sub`.
- Isabelle: `UORW_CRT.crt_witness_eq`, `UORW_CRT.crt_witness_eq2`.
- Coq: `GeneralCRT.crt_witness_eq_Z`, `GeneralCRT.crt_witness_eq2_Z`
  (CI pending).

## 2. Idempotent definitions and properties (ZM-02 concrete instance)

Moduli `[977, 983, 991, 997]`; product `M = 948892238557`;
residues `[274, 652, 919, 472]`; reconstruction `1111111110`.
Idempotents `e = [342844380973, 778033717474, 362896224433, 414010154235]`
(`e_i = M_i * u_i mod M`, `M_i = M / m_i`, `u_i` the inverse of `M_i`
mod `m_i`).

Proved in Lean (`GeneralCRT.lean`, all by `decide` unless noted):
- `zm02_idem_select`: residue matrix is the Kronecker delta.
- `zm02_idem_idempotent_0..3`: `e_i^2 % M = e_i`.
- `zm02_idem_orthogonal_01/02/03/12/13/23`: `e_i*e_j % M = 0`.
- `zm02_idem_partition`: `(Σ e_i) % M = 1`.
- `zm02_idem_reconstruct`: `(Σ r_i*e_i) % M = 1111111110`.
- `zm02_idem_canonical_0`: any `x < M` with residues `(1,0,0,0)` equals
  `e_0` — derived from the general `crt_list_unique` (this is the
  "derived from the general CRT" part).
The `decide` facts depend on NO axioms. `zm02_idem_canonical_0` depends
on propext, Classical.choice, Quot.sound.

NOT proved anywhere (open work): the general (arbitrary-n) idempotent
algebra, and the operator properties `P_i` idempotence / orthogonality /
identity / selection (CRT-M2-013/014). Those are runtime-tested only
(4706 Modula-2 tests). Do not treat them as proved.

## 3. Operator properties (runtime-tested only)

`P_i(x) = e_i * x mod M`. Verified at runtime by the Modula-2 backend
(`CRToperators`): `CheckOperatorIdempotence`, `CheckOperatorOrthogonality`,
`CheckOperatorIdentity`, `CheckOperatorSelection`,
`CheckOperatorProperties` — 4706 tests, 0 failures, incl. 1155
exhaustive operator checks on moduli `[3, 5, 7, 11]`. No kernel proves
these. The receiving repository must not cite them as theorems.

## 4. ZM-02 certificates

- Modulus product: `977 * 983 * 991 * 997 = 948892238557`.
- Residues of `a + b = 123456789 + 987654321 = 1111111110`:
  `[274, 652, 919, 472]`.
- Partial products: `[971230541, 965302379, 957509827, 951747481]`.
- Modular inverses: `[353, 806, 379, 435]`.
- Reconstruction (classical, incremental, direct): `1111111110`.
- Lean: `zm02_crt_general`, `zm02_crt_value` (via `crt_list_unique`).
- Isabelle: `zm02_crt_two` (the four congruences by evaluation).
  The Isabelle 4-modulus uniqueness chain is open work.
- Coq: `zm02_crt_Z`, `zm02_crt_value_Z` (CI pending).

## 5. Machine-word bounds

- Word model: `WordDialect.Word 64` (= `BitVec 64`).
- Checked add/mul equal the true integer operation when the true result
  is `< 2^64` (`WordRefinement.word_add_toNat`, `word_mul_toNat`).
- `(a + b) % m` as a word equals `(a + b) % m` as integers when
  `0 < m`, `m < 2^64`, `a + b < 2^64` (`word_addmod`).
- MulMod (double-and-add) equals `(a*b) % m`
  (`WordRefinement.mulmod_correct`).
- Inverse from Bézout (`mod_inverse_from_bezout`); requires `1 < m`
  (false for `m = 1`; the backend special-cases `m = 1` to `r = 0`).
- ZM-02 bounds: `M < 2^64` and `M < 2^40`
  (`zm02_modulus_product_bound`, `zm02_modulus_product_bound_40`).
- mod 2^64 vs mod M are distinct (`mod_pow64_vs_mod_M`): `x % 2^64 = x`
  and `x % M = x` when `M < 2^64` and `x < M`. Do NOT equate a 2^64 wrap
  with a mod-M reduction.
- These are theorems about the `Word 64` MODEL, not about compiled
  Modula-2 code. Implementation equivalence is OPEN (see §7).

## 6. Evidence manifest (artifact hashes)

Hashes below are SHA-256 of the files as of this handoff (working tree,
unpushed; recompute after the push and record the commit hash).

| Artifact | SHA-256 |
|---|---|
| `proofs/formal/lean/GeneralCRT.lean` | `ffe9e9d85afbd4e8ab076c112b4170318491ea2c89a8ac363f5ea36b9dcf98a8` |
| `proofs/formal/lean/WordRefinement.lean` | `8a64ecc1b96f7b6f5ae9a925ab001c555083cfff56df48c439f41bec02513ebf` |
| `isabelle/UORW_CRT.thy` | `18a22f8c0ca20faa7648ba5a7c68894f85aecd9fc832911e5ac46c69ec9a1d15` |
| `proofs/formal/coq/GeneralCRT.v` | `b678da550a3e069d9e8b0df82e8034a8501a8f13724b3b1b3c615a71282605dc` |
| `audit/crt-refinement.md` | `ce872abad26da7f98489aec2a0f77f9ae3b6dd5d61f698200ddd040905b02211` |
| `audit/formal-catalog.md` | `e6ac11964ff2c200ec9e9e2a82ea98549dff1909967c7c5a7aede0b99d335e65` |

Kernel verification results (observed):
- Lean: `GeneralCRT.lean` compiles with plain `lean` (v4.34.1), exit 0.
  `WordRefinement.lean` compiles, exit 0. Axiom audit: no sorryAx
  anywhere; `bezout`/`crt_two` depend on propext/Quot.sound;
  `crt_two_unique`/`crt_list`/`crt_list_unique`/`zm02_crt_*` on
  propext/Classical.choice/Quot.sound; the `decide` idempotent facts
  depend on no axioms.
- Isabelle: full UORW session build exit 0 (`./isabelle/build.sh`),
  receipt `isabelle/receipt.json` includes `UORW_CRT` and theorems
  `crt_two` (CRT-M2-001), `crt_two_unique` (CRT-M2-002),
  `zm02_crt_two` (CRT-M2-003). Isabelle2026.
- Coq: NOT verified locally (coqc not installed on this host). File +
  workflow submitted; CI result pending after the push. Do not mark any
  Coq entry proved until CI reports exit 0.
- Modula-2 runtime: `make verify` in `kernels/arithmetic/modula2/`
  exit 0; 4706 tests, 0 failures; classical = incremental = direct =
  1111111110; Janet differential agreement PASS (31/31 checks).

## 7. Remaining assumptions (the receiving repository must carry these)

1. Implementation equivalence is OPEN. No kernel proves that the
   Modula-2 procedures compute the mathematical functions. The claim is
   runtime differential agreement only.
2. Modula-2 semantics and m2lib correctness are not formally established.
3. The `Word 64` theorems are about a model, not compiled code.
4. The general (arbitrary-n) idempotent algebra and the operator
   properties are runtime-tested only, not proved.
5. The Isabelle/Coq n-ary CRT is open work (Lean alone proves it).
6. The Coq results are pending CI.

## 8. Boundary — what this handoff does NOT establish

Finite CRT arithmetic, idempotents, residue-ring operators, and
machine-word bounds are NOT evidence of a Hilbert–Pólya spectral
correspondence, NOT evidence about zeta zeros, and NOT evidence for the
Riemann hypothesis. The receiving repository must not treat any result
in this handoff as evidence of a complete zeta-zero spectral
correspondence. The spectral correspondence remains a hypothesis; the
arithmetic here is a substrate for it, nothing more.
