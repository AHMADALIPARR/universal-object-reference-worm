<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# UORW Isabelle2026 formal layer

Real Isabelle/HOL theories (`.thy`) for the Universal Object Reference
Worm, targeting **Isabelle2026**. The kernel checks every proof step;
`isabelle build` exiting 0 is the formal-verification gate.

## What this is

The previous formal oracle was a source-level symbolic index: a theorem
was `:source-indexed` when its declaration appeared in the GRH corpus
index, and `:kernel-verified` was defined but unreachable — no code path
returned it. This layer replaces the index with kernel-checked
statements: the chain, quarantine, machine, pipeline and oracle
invariants are stated as Isabelle/HOL theories and proved by the kernel.

## Theories

| Theory | What it proves |
|---|---|
| `UORW_Chain.thy` | Append-only chain validity (`valid_chain`, a direct transcription of `verify-chain`); appending a record the way `append-record` does preserves validity; prefixes stay valid; the chain is determined by its payloads and kinds; tamper evidence (changing a payload without recomputing breaks validity, given envelope injectivity). |
| `UORW_Quarantine.thy` | Nothing quarantined enters the sealed set; quarantine is inherited by paths under a quarantined directory; the measured quarantine facts (worm-injected tree excluded, genuine orchestrator files sealed). |
| `UORW_Machine.thy` | Step preservation and execution-relation preservation (the theorem `Machine.lean` left as a comment); journal completeness T08, replay determinism T09, rollback soundness T10, generation monotonicity T11 (all four left as comments in `Mutation.lean`). |
| `UORW_Pipeline.thy` | ADMIT exactly when all reconstruction steps succeed and the computed digest equals the committed digest (G04); a second run extends the chain prefix without modifying it (G05). |
| `UORW_Oracle.thy` | The symbolic oracle never returns `KernelVerified` (proved); the new oracle reports `KernelVerified` exactly for kernel-checked propositions (`kernel_oracle_verified`); ZM-02's numerical content, checked by kernel evaluation. |
| `UORW_Canon.thy` | Fixed-width big-endian encoding proved injective (`be_inj`); `u32be` / `i64be` / `f64be` proved injective; the canonical encoding (`enc`, sorted keys) proved injective on flat values (`enc_inj_flat`, supporting lemma); object resolution proved sound in the abstract-digest model (`resolve_sound`, `resolve_unique`, supporting lemmas). CANON-001, CANON-002, and CANON-003 are UNVERIFIED — CANON-001/002 need the decoder, CANON-003 also needs the `:bytes` length and `:ref` resolution. |
| `UORW_Search.thy` | Fixed 16-candidate set (`search_fixed_set` — UORW-SPECTRAL-001); monotone contraction (`search_monotone_epoch` — UORW-SPECTRAL-002); score definition and gradient-step bound (`score_eq`, `gstep_bound`, `eta_bound` — UORW-SPECTRAL-003); bounded 12-epoch search (`search_n` is a primitive recursion on the epoch count — UORW-SPECTRAL-004). |
| `UORW.thy` | Session entry point: summary theorems combining the theories. |

`LEAN_TO_ISABELLE.md` maps every Lean, Coq and Janet source module to its
`.thy` theory, with the exact types and theorem statements.

## Build

Requires Isabelle2026 (`isabelle` on PATH). From the repository root:

```sh
./isabelle/build.sh
```

or directly:

```sh
isabelle build -d isabelle -j1 UORW
```

Exit 0 means every theory is kernel-checked. The session uses the
prebuilt HOL heap from the Isabelle bundle; it does not rebuild HOL.
`-j1` keeps memory use down on a small machine.

There are no `sorry` placeholders, no `oops` shortcuts, and no
un-grounded `axiomatization` anywhere in this session. The only
assumptions are the named external ones (SHA-256 collision resistance as
`inj_payload` / `inj_sdigest`, canonical-serialization determinism, WASM
and Janet runtime correctness, the C11 SHA-256 module) — see
`LEAN_TO_ISABELLE.md` for the full list. Those assumptions are stated
explicitly as hypotheses wherever they are used; no theorem depends on
one silently.

## Verification wiring

`verify.sh` runs this session as its formal gate (stage: `isabelle`).
If `isabelle` is not on PATH the gate reports `FORMAL: NOT VERIFIED
(isabelle not installed)` and the run fails closed — it never claims
formal verification passed without the kernel check.

## Install

```sh
tar -xzf Isabelle2026_linux.tar.gz
export PATH="$PWD/Isabelle2026/bin:$PATH"
```

SHA-256 of the Linux bundle:
`858c995b32216b3876bf395c3be843147d1f1eee404bc6c958d7534ee335e48d`
(1,412,134,191 bytes). Mirrors: Cambridge
(`https://www.cl.cam.ac.uk/research/hvg/Isabelle/dist/`), Sydney
(`https://proofcraft.systems/isabelle/dist/`), Potsdam NY
(`https://mirror.clarkson.edu/isabelle`).
