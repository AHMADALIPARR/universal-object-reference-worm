<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Acceptance Constraints — Evaluation Against Repo Evidence

Step 11 of the Mandatory Architectural Correction (2026-11-27).
Each constraint is evaluated against the actual repository
evidence as of 2026-11-27 ~19:57 PST. A constraint is PASS
only when the evidence supports it; otherwise it is VIOLATION
with the exact evidence and the work that remains.

## The constraints

```
:- original_file(F), not accounted_for(F).
:- original_file(F), not recoverable(F).
:- computational_symbol(S), not inventoried(S).
:- retired_symbol(S), not verified_replacement(S).
:- kernel(K), not tested(K).
:- active_dependency(python).
:- active_dependency(typescript).
:- active_dependency(javascript).
:- active_dependency(assemblyscript).
:- active_dependency(rust).
:- nested_shell_entrypoint(F).
:- verification_gate(G), false_positive(G).
:- implementation(I), placeholder(I).
:- build, external_untracked_source(F).
:- completion_claim, unresolved_blocker(B).
```

## Evaluation

### 1. `original_file(F), not accounted_for(F)` — VIOLATION (partial)

All 999 originals are listed in `original-manifest.txt` and
audited in `audit/inventory.md` (999/999, SHA-256 match).
But symbol-level accounting covers only the TS/JS/RS/PY
files (501 rows in `audit/migration-accounting.md`). 52 of
147 kernels sit outside that inventory (.cljs, .rb, .hs,
.asm, .cc, ASP, .lean/.pli, .v, .clj) — their symbols are
not individually inventoried. That is a second inventory
pass, recorded as a gap in the accounting.

### 2. `original_file(F), not recoverable(F)` — PASS

All 999 originals are recoverable two ways: the Git branch
`preserved/original-bridge` (remote, at 50bd20f9, 1087
files) and the full Git history (commit cf8291a3 onward).
The recovery branch `origin/recovery` (7d549b4) also holds
the pre-recovery state. Verified by `git ls-tree` counts.

### 3. `computational_symbol(S), not inventoried(S)` — VIOLATION (partial)

501 symbols inventoried (69 VERIFIED, 404 PENDING, 7
VERIFIED-excluded, 21 out of scope). The 52 kernels
outside the TS/JS/RS/PY inventory have symbols not yet
individually inventoried (same gap as constraint 1).

### 4. `retired_symbol(S), not verified_replacement(S)` — VIOLATION (in progress)

Retired so far with verified replacements:
- lower.py (32 symbols) → `kernels/lowering/` (40/40).
- build.mjs WASM builder (13 symbols) → `kernels/lowering/wasm-build.janet` (byte-identical WASM).
- crt.ts (15 symbols) → `kernels/arithmetic/crt.janet` (35/35).
- graph.ts (36 symbols) → `kernels/runtime/graph.janet` (87/87).

Still PENDING: the remaining ACTIVE build symbols
(engine.ts 38, lisp.ts 79, wasi.ts 17, graph-data.ts 9,
lisp-sources.ts 58, zeros-bytes.ts 2 — 203 symbols) and
the 132 PENDING kernels. The K10-K124 synthesis
coordinator is running.

### 5. `kernel(K), not tested(K)` — VIOLATION (in progress)

147 kernels: 9 VERIFIED (K1-K9), 132 PENDING, 3 EXCLUDED
from port (K68-K70, injected worm runtime — inventoried,
never translated), 3 KEEP INTACT (K116, K117, K123 —
Lean/Coq formal artifacts). The 132 PENDING are the
K10-K124 synthesis, in progress.

### 6. `active_dependency(python)` — PASS (new build)

The new root `build.sh` invokes only Janet. No `python3`
reference in `build.sh` or `verify.sh` (verified by grep).
The old `lower.py` is retired; the Janet lowering
replaces it. The only Python left is in the preserved
originals (1 in-tree .py), which are never executed.

### 7. `active_dependency(typescript)` — VIOLATION (in progress)

The AssemblyScript engine (olsl/*.ts, 8 files) is still
the runtime in `verify --all`: the compiled `verify.wasm`
runs under wasmtime and produces the 82/82. The Janet
kernels reproduce its computation (348 checks) but have
not yet replaced it as the runtime. The AS engine retires
only when the Janet CLI (main.janet) takes over the
`verify` path.

### 8. `active_dependency(javascript)` — PASS (execution)

No JavaScript is executed by the new build or verify.
`olsl/build.mjs` is referenced only as a hash input for
the evidence receipt (olsl.sh line 401, `sha256sum`), not
executed. The new `build.sh` does not invoke Node.

### 9. `active_dependency(assemblyscript)` — VIOLATION (in progress)

Same as constraint 7: the .ts files ARE AssemblyScript,
and the compiled WASM still runs. Retires with the Janet
CLI.

### 10. `active_dependency(rust)` — PASS

No Rust is compiled, linked, or executed in the active
build. The 63 .rs files are preserved originals, never
built (no cargo on this host; the crate was never
compiled). The Janet synthesis does not invoke Rust.

### 11. `nested_shell_entrypoint(F)` — VIOLATION (documented tension)

`native/build.sh`, `native/build-wasm.sh`, and
`native/build-prod.sh` still exist under `native/`.
They are preserved originals (part of the 999) and are
NOT executed by the build — the maintained entry points
are root `build.sh` and `verify.sh` only. Removing them
from the tree would break the 999-file preservation gate,
which the earlier mandatory directive requires. They are
preserved in Git history and in the
`preserved/original-bridge` branch. Resolution of this
tension (delete from tree vs keep as preserved originals)
is a decision for Ahmad, not taken unilaterally here.

### 12. `verification_gate(G), false_positive(G)` — PASS

The paren gate is fixed (nclose rename; real counts
verified: 42/42 through 218/218 across 14 files) and
fail-closed (awk failure, empty result, or malformed
count is a FAIL). 5/5 negative gate tests pass
(unbalanced parens, missing key file, corrupted UORW,
missing header, deleted original — all exit nonzero and
name the fault). No known false positive remains.

### 13. `implementation(I), placeholder(I)` — PASS (active)

Every active Janet implementation is real code with
passing tests — no stubs, no TODOs, no hardcoded
answers. The stubs flagged by the audit (NASM
digest-verifier always-pass stubs, Cranelift empty-vector
codegen, worm-chain always-valid verifier) are in the
PRESERVED originals, not in active implementations, and
are inventoried as such.

### 14. `build, external_untracked_source(F)` — PASS (new build)

The new `build.sh` uses only Janet and in-repo files.
The external `lower.py` (untracked, in scratch) is
retired. The generated data (`kernels/data/`) is
reproducible from scratch by the Janet lowering
(verified: delete + regenerate + retest, 40/40).
Note: the OLD AS build path (asc from scratch, wat2wasm)
is still referenced by the retired build.sh in Git
history, not by the active build.

### 15. `completion_claim, unresolved_blocker(B)` — PASS

No completion is claimed. The blockers are stated
plainly: 132 PENDING kernels (K10-K124, in progress),
the AS engine still the runtime (constraints 7 and 9),
and the nested-shell tension (constraint 11). This
document does not claim the consolidation is complete.

## Summary

| # | Constraint | Verdict |
|---|---|---|
| 1 | original_file accounted for | VIOLATION (partial — 52 kernels' symbols) |
| 2 | original_file recoverable | PASS |
| 3 | computational_symbol inventoried | VIOLATION (partial — same 52) |
| 4 | retired_symbol verified replacement | VIOLATION (in progress) |
| 5 | kernel tested | VIOLATION (in progress — 132 PENDING) |
| 6 | active_dependency(python) | PASS |
| 7 | active_dependency(typescript) | VIOLATION (in progress — AS still runs) |
| 8 | active_dependency(javascript) | PASS (execution) |
| 9 | active_dependency(assemblyscript) | VIOLATION (in progress — AS still runs) |
| 10 | active_dependency(rust) | PASS |
| 11 | nested_shell_entrypoint | VIOLATION (documented tension) |
| 12 | verification_gate false_positive | PASS |
| 13 | implementation placeholder | PASS (active) |
| 14 | build external_untracked_source | PASS (new build) |
| 15 | completion_claim unresolved_blocker | PASS |

6 PASS, 6 VIOLATION (4 in progress, 2 partial/documentation),
3 of the violations resolve when K10-K124 lands and the
Janet CLI replaces the AS runtime.
