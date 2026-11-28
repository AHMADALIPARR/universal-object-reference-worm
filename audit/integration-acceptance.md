<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Integration acceptance — consolidation + GRH oracle + UORW v1

Measured results from the final verification run (`./verify.sh`,
exit 0). All numbers are from actually running the commands, not
from a plan.

## Verification baseline (preserved)

- `main.janet verify`: 25/25, exit 0.
- AS reference oracle: 82/82 (historical, not in the production path).
- Clojure: 16/16. Integration: 12/12. (Historical reference.)
- ZM-02 CRT reconstruction: 1111111110, computed from a, b, moduli.
- SCCs: 13 (3 cycles of size 2 + 10 singletons). Condensed DAG: 4 edges.
- Zeta search: ZM-01, 0.9605851361647086. Sobol search: ZM-06, 0.9484129583333292.

## New assertions (Janet, all green)

- janet/ (K1–K9): 186 checks.
- kernels/ (CRT 35, graph 87, lowering 40, oracle 53, search baselines 34): 249 checks.
- uorw/ (chain core, incl. the double round-trip regression): 92 checks.
- Total new Janet checks: 527.
- Pipeline (CORPUS → INDEX → OWL → LISP → WASM → ORACLE → UORW → REPLAY): all green, 19 chain records.

## GRH oracle

- Corpus: proofs/grh-compact/, 807 files, commit 72fead102f663d5c7a407964a13dc0cf9d977207 (verified), Apache 2.0, Lean v4.35.0, Mathlib 56a005855ea17e0b0958f73ec801ae140b0a1679.
- Index: 10,957 declarations from 794 files (7,088 lemmas, 2,131 defs, 779 abbrevs, 694 instances, 162 structures, 86 classes, 14 theorems, 3 inductives, 0 axioms). SHA-256 258912efbbeffde3cb10fac0240eef7be55fa4b6a41c97368079f81470410a19.
- All 5 main theorems present (Main.riemannHypothesis, Main.riemannZeta_eq_zero_re, Main.LFunction_ne_zero_of_half_lt_re, Main.LFunction_eq_zero_re, Main.LFunction_eq_zero_re_of_isPrimitive).
- Oracle verdicts: 5 theorems → SOURCE_INDEXED. ZM-14 → UNRESOLVED (preserved). ZM-02-crt → NUMERICALLY_VERIFIED (computed). KERNEL_VERIFIED is defined but unreachable on this host.
- EmbeddingGemma: no vectors generated (no model, no runtime on this host). Configuration recorded as pending; retrieval is symbolic only.

## Search comparison (12 epochs, same candidate space and budget)

- zeta: ZM-01, 0.960585136164709.
- sobol: ZM-06, 0.948412958333329.
- random (LCG seed 20261127): ZM-06, 0.958571230962725.
- unperturbed: ZM-01, 0.96896.
- Best overall: unperturbed. Survivors in common (all four): 0.
- No ranking was hardcoded; the measurement says what it says.

## UORW v1 chain

- Chain-id: ceb3619f7cf1e44a5426ab8dd6d550b38ed39099191217561794179508753d4c (SHA-256 of "universal-object-reference-worm:uorw-v1").
- Genesis entry-hash: 8ac0abdee1a76c8898fe5ac901fac0c297e9c8dea09cddd4aba5de1edfe3b683 (Janet, C11, and Python hashlib agree).
- Pipeline chain: 19 records, head 5acc416a20072dc0c47a41bf821497fdde655ccdd9b488c5ca7ec1680ed8133f.
- The existing worm/uorw.jdn chain (123 objects, head 5eb9b447...) is preserved and still verifies.
- C11 bridge: 17/17 C tests, 10/10 Janet smoke. Janet chain core: 92/92.
- Real defect found and fixed during integration: Janet's %q does not round-trip every double (0.9484129583333292 prints as 0.948412958333329), which broke the payload-hash on replay. The ledger now serializes doubles with %.17g. Regression test added (4 checks).

## Files

- Tree: 2,043 files at verification time (1,087 at 50bd20f9).
- New: kernels/ (113 files), proofs/grh-compact/ (807 files), proofs/grh-oracle.owl, uorw/ (12 files), main.janet, pipeline.janet, dot.janet, verify.sh, audit/ (4 files), graphs/pipeline.dot + .svg, graphs/uorw-chain.dot + .svg, tests/test-gate-negative.sh.
- Modified: BUILD_SEQUENCE.md, SOVEREIGN_KNOWLEDGE_ENGINE.md, build.sh, olsl.sh, uorw/ledger.janet (the double round-trip fix).

## Remaining backend dependencies

- Lean kernel verification: unavailable on this host (v4.35.0 not installed, 7.7 GB RAM vs 24 GB required, Mathlib not fetched). No kernel receipts are manufactured.
- EmbeddingGemma inference: unavailable (no model, no runtime). No embedding vectors are fabricated.
- K10–K124 Janet synthesis: coordinator still running; its kernels land in a follow-up push.
- T4 (retire the AS/Clojure reference runtime from the active tree) is pending the K10–K124 coordinator finishing.
