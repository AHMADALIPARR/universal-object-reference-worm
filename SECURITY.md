<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Security policy

## Reporting a vulnerability

Do not open a public issue for a security problem. Contact Ahmad
(AHMADALIPARR) directly with the details. Include the file, the revision,
and a reproduction if you have one. Do not publish the report before it is
fixed.

## What this repo guarantees (and how it is enforced)

- **No secrets in the tree.** No passwords, tokens, private keys, or
  credentials are committed. `verify.sh` and the structure gate do not
  scan for secrets, so do not rely on them for this — do not put a secret
  in the tree in the first place. If one is found, it is revoked and the
  history is rewritten.
- **AGPL-3.0-only, everywhere.** Every source file that can take one
  carries an AGPL-3.0-only SPDX header. The structure gate fails if a
  header is missing. No other license is named anywhere in the tree.
- **Content-addressed provenance.** Every tracked object is hashed into
  the UORW ledger (`worm/uorw.jdn`, 123 objects, sealed). `verify.sh`
  re-hashes every object and fails on any mismatch. Tampering with a
  single file breaks verification.
- **Fail-closed verification.** `verify.sh` exits 0 only when every stage
  passes: Janet runtime verification, the structure gate (preservation
  999/999, AGPL headers, paren balance, key-file inventory, UORW chain,
  Janet tests, G01 closure, unquarantined `sorry`/`admit` gate,
  retrieval lookup test), the integrated pipeline, negative gate tests,
  and the Isabelle2026 formal gate. A missing tool is a failure, not a
  skip.
- **No unverified claims as proof.** Prose alone never counts as evidence.
  Every claim in docs or specs must point to a check target (a Lean/Coq/
  Isabelle theorem, a Z3 script, a Racket/ATS2/SBCL test, or a ledger
  entry) that actually executes and passes. The two quarantined open
  obligations (`proofs/grh-compact/Challenge.lean`,
  `backend/snap-os/bifrost-policy/lean/Bifrost/Policy.lean:91`) are
  labelled as such and are never counted as "proven".
- **Preserved originals are immutable.** The 999 original bridge files are
  recoverable byte-identical from `preserved/original-bridge`. Any
  modification in the working tree without an explicit, revision-bound
  authorization in `audit/preservation-authorizations.txt` fails the
  gate.

## Out of scope

- The pinned GRH corpus (`proofs/grh-compact/src/`) is preserved
  byte-for-byte as pulled in (Apache 2.0, its own LICENSE/NOTICE/
  ATTRIBUTION intact). It is not active code and is not edited.
- The retired runtimes (TypeScript/AssemblyScript, Rust, ClojureScript)
  live on `preserved/original-bridge` only. They are not executed by
  this build and are not security-relevant to it.
