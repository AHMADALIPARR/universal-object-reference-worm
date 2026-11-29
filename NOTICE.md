<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# NOTICE — provenance and attribution

## Origin

This repository (`universal-object-reference-worm`, "zeta-mirror") is the
work of **Ahmad** (AHMADALIPARR, `ahmedparr93@gmail.com`). Every commit on
`main` is authored and committed by him (55 of 55 at `3aad0ac`, 2026-11-28).

## License

**AGPL-3.0-only.** The full license text is in `LICENSE` at the repo root,
and every source file that can take one carries an AGPL-3.0-only SPDX
header. No other license applies to this tree. Any copy, fork, or derivative
must remain AGPL-3.0-only, must preserve this NOTICE and all copyright
headers, and must state its changes (AGPLv3 §5). Relicensing, stripping
attribution, or presenting this work under another name is a license
violation.

## Provenance (content-addressed, tamper-evident)

Provenance here is not a claim in a README. It is a hash chain.

- **UORW ledger** (`worm/uorw.jdn`): 123 objects, sealed, read-only
  (chmod 0444). Head `5eb9b447703dc0dcac7e301cdbe80857b28560256c150f66f1fb656d9ff6116d`.
  Every tracked object's SHA-256, byte length, and block hash are recorded;
  `verify.sh` re-hashes every object and fails the gate on any mismatch.
- **Production ledger** (`uorw/ledger/`): 58 records, head `026efe99`.
- **Freeze seal**: 5,774 checks, 0 failures (recomputed 2026-11-28).
- **Preserved originals**: 999 files recoverable byte-identical from the
  `preserved/original-bridge` branch, verified by SHA-256 in `verify.sh`.

A copy of this tree that cannot reproduce these hashes is not this tree.
A claim about this work that cannot point to a ledger entry, a gate run, or
a commit in this history is unverified prose, not evidence.

## What is verified, and what is not

- Verified means a check actually ran and passed: Z3 suite 157/157,
  CHAIN-02 PASS, 109 Janet kernels, 93 QLB lemmas, Isabelle2026 session
  green (14 spec IDs proved, 0 `sorry`), retrieval lookup test 99/99.
- Two files carry open, quarantined proof obligations and are labelled as
  such in the source: `proofs/grh-compact/Challenge.lean` (5 deliberate
  `sorry`s, nothing imports it) and
  `backend/snap-os/bifrost-policy/lean/Bifrost/Policy.lean:91` (tracked,
  Week-3 TODO). They are never counted as "proven". `verify.sh` fails if
  an unquarantined `sorry` or `admit` appears in any `.lean` file.

## Boundaries

This repo is one system. It does not contain, import, or mirror any other
project's code. Work from other repos lives in its own repo and its own
chat. The benchmark comparison with LexLean is in
`audit/lexlean-benchmark.md` — that file is the public, checkable record
of what each side measured, and it is the only provenance this repo grants
to that project.
