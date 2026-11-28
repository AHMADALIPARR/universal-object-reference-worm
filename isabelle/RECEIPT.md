<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# UORW Isabelle2026 receipt format

The `.thy` build output is the receipt. No `KERNEL_VERIFIED` verdict is
assigned without one. This document defines the receipt's format so the
oracle (`kernels/symbolic/oracle.janet`) can bind a proposition to its
proof artifact, toolchain, and source digest.

## What counts as a receipt

A receipt exists only when `isabelle build -d isabelle -j1 UORW` exits 0.
A missing prover, an unsuccessful build, or a build that was never run
produces NO receipt — the obligation is reported UNVERIFIED, never
"verified" by default.

The receipt is the file `isabelle/receipt.json`, emitted by
`isabelle/build.sh` after a successful build (exit 0). `build.sh` never
writes a receipt on failure, and never writes one when `isabelle` is not
on PATH.

**Alignment with the shared receipt format.** The shared format is
defined in `proofs/formal/RECEIPT.md` (the coordinator's document): a
JDN record at `proofs/formal/receipts/<theorem-name>.jdn` with
`:proposition`, `:proof-artifact {:ref :oid :bytes}`, `:toolchain {:name
:version :commit}`, `:source-digest`, `:kernel-result {:status
:exit-code :axioms}`, `:receipt-hash`, `:verified-at`. The Isabelle
layer produces receipts in that same shape, with `:toolchain {:name
"isabelle" :version "Isabelle2026"}` and `:method "isabelle-kernel"`.
The shared document's toolchain list currently names only `lean` and
`rocq`; the Isabelle entry is a one-line addition for the coordinator
(this is their file — the Isabelle layer does not edit it). The JSON
shape below is the Isabelle layer's working form of the same six fields;
the emitted JDN receipt carries the identical content.

## Fields

| Field | Meaning | Source |
|---|---|---|
| `session` | `"UORW"` | `isabelle/ROOT` |
| `status` | `"ok"` — only ever written on exit 0 | `isabelle build` exit code |
| `toolchain` | `isabelle version` output, e.g. `"Isabelle2026"` | `isabelle version` |
| `build_command` | The exact invocation, `"isabelle build -d isabelle -j1 UORW"` | `isabelle/build.sh` |
| `built_at` | UTC timestamp of the successful build (ISO 8601) | build time |
| `theories` | One entry per `.thy` theory in the session, in build order: `{ "name": "<Theory>", "file": "isabelle/<Theory>.thy", "sha256": "<SHA-256 of the .thy file>" }` | `sha256sum` over the session's `.thy` files |
| `theorems` | One entry per summary theorem in `UORW.thy`, each binding a proposition to its proof artifact: `{ "spec_id": "<stable identifier, e.g. UORW-APPEND-001>", "theorem": "<Isabelle theorem name>", "theory": "<Theory>", "statement": "<proposition identity, the exact statement text>" }` | `UORW.thy` |
| `axioms` | The dependency closure: the output of `print_axioms` for the session's theorems. For this session it is the standard Isabelle/HOL axioms only; any machine-specific correctness axiom here invalidates the receipt. | `isabelle` `print_axioms` |
| `exit_code` | `0` | `isabelle build` |

## How the oracle binds it (UORW-ORACLE-002)

The oracle assigns `:kernel-verified` to a proposition only when a
receipt exists and verifies, per `proofs/formal/RECEIPT.md`:

1. **Proposition identity matches** — the receipt's `theorems[]` entry
   with the proposition's `spec_id` has a `statement` identical to the
   THEOREM record's proposition.
2. **Source digest matches** — the receipt's `theories[]` entry for the
   theorem's theory has a `sha256` equal to the SHA-256 of the `.thy`
   file named by the ARTIFACT record.
3. **Toolchain is pinned** — `toolchain` is `Isabelle2026` and
   `build_command` is the exact invocation above.
4. **Kernel exit code is 0** — `exit_code` is `0` and `status` is `"ok"`.
5. **No machine-specific correctness axiom** — `axioms` contains only
   the standard Isabelle/HOL axioms.

Until such a receipt exists, the verdict is unreachable by design
(`symbolic_oracle_never_kernel`, `kernel_oracle_verified` in
`UORW_Oracle.thy`).

## Example (shape only — values are filled by a real build)

```json
{
  "session": "UORW",
  "status": "ok",
  "toolchain": "Isabelle2026",
  "build_command": "isabelle build -d isabelle -j1 UORW",
  "built_at": "2026-11-27T00:00:00Z",
  "theories": [
    {"name": "UORW_Chain", "file": "isabelle/UORW_Chain.thy", "sha256": "<sha256>"},
    {"name": "UORW_Quarantine", "file": "isabelle/UORW_Quarantine.thy", "sha256": "<sha256>"},
    {"name": "UORW_Machine", "file": "isabelle/UORW_Machine.thy", "sha256": "<sha256>"},
    {"name": "UORW_Pipeline", "file": "isabelle/UORW_Pipeline.thy", "sha256": "<sha256>"},
    {"name": "UORW_Oracle", "file": "isabelle/UORW_Oracle.thy", "sha256": "<sha256>"},
    {"name": "UORW_Canon", "file": "isabelle/UORW_Canon.thy", "sha256": "<sha256>"},
    {"name": "UORW_Search", "file": "isabelle/UORW_Search.thy", "sha256": "<sha256>"},
    {"name": "UORW", "file": "isabelle/UORW.thy", "sha256": "<sha256>"}
  ],
  "theorems": [
    {"spec_id": "UORW-APPEND-001", "theorem": "uorw_chain_invariants", "theory": "UORW", "statement": "<exact statement text>"},
    {"spec_id": "UORW-APPEND-002", "theorem": "uorw_chain_invariants", "theory": "UORW", "statement": "<exact statement text>"},
    {"spec_id": "UORW-PREV-001", "theorem": "uorw_chain_invariants", "theory": "UORW", "statement": "<exact statement text>"}
  ],
  "axioms": ["<standard Isabelle/HOL axioms only>"],
  "exit_code": 0
}
```

The `theorems[]` list grows as summary theorems are added to `UORW.thy`;
every entry must carry its `spec_id` from `audit/formal-spec.md`.
