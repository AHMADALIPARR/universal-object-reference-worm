<!-- SPDX-License-Identifier: AGPL-3.0-only -->
<!-- Copyright (C) 2026 AHMADALIPARR -->
# Modula-2 CRT verification backend

Native, independently implemented Modula-2 Chinese Remainder Theorem
verification for the ZM-02 instance. The backend reconstructs
`(a + b) mod M` from the component residues by two independent
algorithms and cross-checks the result against the Janet oracle,
the Coq theorems, the Isabelle oracle and the Lean theorems.

## Layout

| File | Purpose |
|---|---|
| `ExactInteger.def/.mod` | Bounded checked 64-bit arithmetic; documented integer-width bounds |
| `ModularArithmetic.def/.mod` | Modular operations (reused m2lib) + pairwise-coprime / modulus-product helpers |
| `CRT.def/.mod` | CRT reconstruction: classical (Algorithm A) + incremental (Algorithm B) |
| `CRTCertificate.def/.mod` | ZM-02 fixture constants (assertion targets) + certificate validation |
| `CRTIdempotents.def/.mod` | Canonical CRT idempotents `e_i = M_i * u_i mod M` + the five defining properties |
| `CRTIdempotentVerify.mod` | Driver: computes + verifies the idempotents, prints Modula-2 report |
| `CRToperators.def/.mod` | Residue-ring operators `P_i(x) = e_i * x mod M` + the four operator properties |
| `CRTVerify.mod` | Driver: builds + validates the certificate, prints Modula-2 report |
| `CRTTests.mod` | Negative + boundary tests |
| `crt-m2-diff.janet` | Differential check vs the Janet oracle; prints the acceptance report |
| `Makefile` | Build + verify entry point |

## Toolchain

GNU Modula-2, gm2 13.3.0, ISO dialect (`-fiso`). `LONGCARD` is
unsigned 64-bit, `LONGINT` signed 64-bit. No `REAL` or `LONGREAL`
anywhere in this backend; no floating-point conversion. All
arithmetic that can overflow returns `FALSE` and never wraps.

## Integer-width guarantees

- Each modulus `m_i`: `1 <= m_i <= 2^32 - 1` (`MaxSingleModulus`).
  Two coprime moduli at most `2^32 - 1` have an lcm below `2^64`,
  so every pairwise combination in the incremental CRT is
  representable.
- Modulus product `M`: built only by checked multiply, so `M < 2^64`
  by construction; a product that would reach `2^64` is rejected.
- ZM-02 is far inside these bounds: `M = 948892238557 < 2^40`,
  each `m_i < 2^10`, and every classical CRT intermediate is
  reduced modulo `M` at each step (`MulMod` never forms a product
  above the modulus).

## Reuse (no duplicate arithmetic)

All primitive arithmetic is reused from the existing m2lib
(`m2-workstation/lean-m2/m2lib/src/`): `NatArith` (checked add/mul),
`NumberTheory` (`Gcd`, `AddMod`, `MulMod` — overflow-safe binary
multiplication — `Coprime`), `ModArith` (`ExtGcd`, `Inverse`,
`Crt` — pairwise CRT). The new modules add only the CRT-specific
logic: the two reconstruction algorithms, the certificate, the
drivers and the tests. Nothing is reimplemented.

## The two algorithms

- **Algorithm A (classical):** `x = sum(r_i * P_i * inv_i) mod M`,
  where `P_i = M / m_i` and `inv_i = (P_i mod m_i)^-1 mod m_i`,
  both computed (never hardcoded). Every intermediate is reduced
  modulo `M` at each step.
- **Algorithm B (incremental / Garner-style):** successive pairwise
  `ModArith.Crt` combines, folding in one modulus at a time. Uses
  no partial products and no precomputed inverses.

Both must produce the same canonical representative in `[0, M)`.

## CRT idempotents (Phase II)

For pairwise coprime moduli `m_i` with product `M`, partial
products `M_i = M / m_i` and inverses `u_i = (M_i mod m_i)^-1`,
the canonical CRT idempotents are `e_i = M_i * u_i mod M`
(`CRTIdempotents`). They are computed from the moduli, never
hardcoded. The five defining properties, all verified at runtime:

- **Idempotence:** `e_i^2 = e_i mod M`.
- **Orthogonality:** `e_i * e_j = 0 mod M` for `i /= j`.
- **Partition of unity:** `sum_i e_i = 1 mod M`.
- **Component selection:** `e_i mod m_j = 1` if `i = j`, `0` otherwise.
- **Reconstruction:** `x = sum_i (x mod m_i) * e_i mod M`.

ZM-02 idempotents: `[342844380973, 778033717474, 362896224433,
414010154235]`. All products use the overflow-safe `MulMod`:
this is essential, because `e_i` is of order `M`, so `e_i^2`
overflows a 64-bit signed integer (`e_0 ~ 3.4e11`,
`e_0^2 ~ 1.2e23 > 2^63`). Direct multiplication is never used
on idempotent products.

## Residue-ring operators (Phase II)

The component-selection endomorphisms are `P_i(x) = e_i * x mod M`
(`CRToperators`). They satisfy, for every residue `x`:

- `P_i(P_i(x)) = P_i(x)` (idempotent operator).
- `P_i(P_j(x)) = 0` for `i /= j` (orthogonal operators).
- `sum_i P_i(x) = x mod M` (partition of unity / identity).
- `P_i(x) = (x mod m_i) * e_i mod M` (component selection).

Every residue has the unique component decomposition
`x = sum_i P_i(x) mod M`. Verified at runtime on the ZM-02
reconstruction, `0`, `1`, `M-1`, `12345`, and exhaustively for
all `1155` values of the small moduli `[3, 5, 7, 11]`.
A corrupted idempotent breaks every operator property (tested).

## ZM-02 fixture (assertion targets, not inputs)

```
a = 123456789, b = 987654321
moduli = [977, 983, 991, 997]
M = 948892238557
residues = [274, 652, 919, 472]
partial products = [971230541, 965302379, 957509827, 951747481]
inverses = [353, 806, 379, 435]
expected reconstruction = 1111111110
```

Every value is computed from `a`, `b` and the moduli; the fixture
is only the assertion target. The original operands `a` and `b`
come from the existing ZM-02 implementation
(`kernels/arithmetic/crt.janet`: `zm02-a`, `zm02-b`).

## Verification commands

```sh
cd kernels/arithmetic/modula2
make verify   # build, run CRTVerify + CRTTests, run the Janet
              # differential check, print the acceptance report
make test     # run CRTTests only
make clean    # remove build artifacts
```

`make verify` exits non-zero (and the repository gate fails) on a
missing compiler, a failed compilation, a failed arithmetic check,
a certificate disagreement, or a Janet differential mismatch.
It never reports PASS without running.

## Measured results

```
BACKEND: MODULA-2
COMPILER: gm2 13.3.0
MODULUS_PRODUCT: 948892238557
RESIDUES: 274 652 919 472
CLASSICAL_CRT: 1111111110
INCREMENTAL_CRT: 1111111110
JANET_AGREEMENT: PASS
CERTIFICATE_AGREEMENT: PASS
IDEMPOTENTS: 342844380973 778033717474 362896224433 414010154235
IDEMPOTENT_IDEMPOTENCE: PASS
IDEMPOTENT_ORTHOGONALITY: PASS
IDEMPOTENT_PARTITION_OF_UNITY: PASS
IDEMPOTENT_COMPONENT_SELECTION: PASS
IDEMPOTENT_RECONSTRUCTION: PASS
IDEMPOTENT_AGREEMENT: PASS
OVERFLOW_CHECKS: PASS
NEGATIVE_TESTS: 4706 passed, 0 failed
FORMAL_OBLIGATIONS: CRT-M2-001..009 registered in
  audit/formal-catalog.md as runtime-tested (not formally proved)
FINAL_VERDICT: ADMIT
```

The 4706 negative/boundary tests are: the original 2365
(45 named checks + 10 residue round-trips + 2310 exhaustive
reconstructions) + 1175 idempotent checks (16 named + 4 silent
small-modulus property checks + 1155 exhaustive idempotent
reconstructions for moduli `[3, 5, 7, 11]`) + 1166 operator
checks (6 named + 5 silent property checks on 5 values + 1155
exhaustive operator-property checks for moduli `[3, 5, 7, 11]`).
Corrupted idempotents and corrupted operators are rejected by
every property check (tested). The differential script adds
31 Janet-side checks (12 original + 19 idempotent checks).

## Formal obligations

CRT-M2-001..009 are registered in `audit/formal-catalog.md`
(Remaining obligations) as **runtime-tested, not formally proved**.
No obligation is marked proved. The differential check is a
runtime cross-check, not a new formal proof.
