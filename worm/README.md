# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Universal Object Reference Worm

Append-only provenance chain for the repository's computational
objects. Janet control plane + a tiny C11 SHA-256 native
module. No shell glue, no Rust, no Node, no OpenSSL, no
external libraries.

## What an entry binds

Every entry binds a canonical object reference to its exact
byte payload and prior chain digest:

- `:oid` — content-addressed digest (`sha256:<hex>`) derived
  from the raw bytes of the object, so identity comes from
  content, not a mutable path.
- `:ref` — repository-relative canonical path, kept as a
  reference label alongside `:oid` so renames or moves are
  visible rather than silently mutating history.
- `:seq`, `:prev`, `:block-hash` — strictly monotonic
  sequence index (0, 1, 2...), previous block hash, and the
  current block hash sealing `:seq`, `:prev`, `:oid`,
  `:ref`, `:kind`, and `:bytes`.
- `:status` — explicit `:verified` vs `:quarantined`
  classification. Only `:verified` objects are sealed.

## What it seals

The sealed set is the tree-walk over the computational
extensions (`.cljs`, `.v`/`.coq`, `.lean`, `.lisp`,
`.forth`/`.fth`, `.pl`, `.hs`, `.rb`): **123 objects**
(118 originals + 5 OLSL engine `.lisp` files). The 55
docs/data files in the 173-file `manifest.txt` are not UORW
objects; they remain attested by the earlier `ledger.jdn`
chain (same directory, historical).

Quarantined paths are never sealed. The engine refuses any
path under a quarantined prefix:

- `orchestrator/shadow/worm/` (injected meta-repos)
- `backend/bob/` (worm tree)
- `native/target/`, `native/build/` (committed build output)
- `docs/`, `.github/`, `target/`, `build/`, `dist/`, `.git/`

Correction, measured: the as-written prefix list would have
sealed 42 worm-injected files from
`backend/bob/worm/meta-repos/` (verified by running
`collect-refs` against both lists — the original list
collected 164 files including all 42 worm files; the
corrected list collects 123 with zero worm leaks). The
orchestrator prefix is `orchestrator/shadow/worm/`, not the
whole `orchestrator/shadow/` — the genuine orchestrator
files (PROVENANCE.md, constitution/, deeds/) are verified.

Build artifacts, JS/HTML wrappers, and the prototype Rust
WORM crate are frozen historical inputs, not runtime
dependencies. The 999 original bridge files stay preserved
byte-identical in the repo (`original-manifest.txt`,
`original-hashes.txt`).

## Ledger record format (JDN)

One S-expression per line, fixed key order:

```
{:seq 0 :prev "000...0" :oid "sha256:a3f1..."
 :ref "src/..." :kind :cljs :bytes 4096
 :status :verified :block-hash "9c82..."}
```

- `:seq` — monotonic sequence index, genesis 0.
- `:prev` — previous record's `:block-hash` as 64-char hex;
  genesis is 64 zeros.
- `:oid` — `"sha256:<hex>"` of the file bytes.
- `:ref` — repo-relative canonical path.
- `:kind` — language tag (`:cljs :coq :lean :lisp :forth
  :perl :hs :rb`).
- `:bytes` — raw byte length of the file.
- `:status` — `:verified`.
- `:block-hash` — SHA-256 over the deterministic
  concatenation:
  `u64le(seq) || prev(hex) || oid || u32le(len(ref))
  || ref || kind-string || u64le(bytes)`.
  All integers little-endian. The chain link is
  `prev == previous block-hash`.

## Files

| File | Contents |
| --- | --- |
| `manifest.txt` | Canonical sorted 173 paths (read-only) |
| `worm.janet` | UORW engine: seal + verify + tree walk |
| `worm_sha256.c` | Janet native module: `(sha256 bytes)` -> hex |
| `sha256.h`, `sha256.c` | FIPS 180-4 SHA-256, streaming, dependency-free |
| `worm_sha256.so` | Compiled native module (build artifact) |
| `uorw.jdn` | The sealed UORW chain (read-only, 0444) |
| `ledger.jdn` | The earlier 173-file chain (historical) |

## Build the native module

No jpm, no Makefile. Direct compiler invocation:

```
cc -O2 -shared -fPIC -I<janet-include> worm_sha256.c sha256.c -o worm_sha256.so
```

`<janet-include>` is the directory holding the built `janet.h`
(here `~/workspace/.tools/janet-src/build`, plus
`src/include` and `src/conf`). The SHA-256 implementation was
verified against the FIPS 180-4 vectors: empty string,
"abc", and the 56-byte "abcdbcdec..." vector all match.

## Seal and verify (CLI)

```
# Seal a fresh chain (refuses to overwrite an existing ledger):
janet worm.janet seal .. uorw.jdn

# Verify (re-hashes every object, checks seq, prev link,
# oid, byte length, status, and block-hash; exit 0 on
# success, 1 on failure):
janet worm.janet verify .. uorw.jdn

# List what the tree-walk collects (manifest audit):
janet worm.janet collect ..
```

The sealed ledger is chmod 0444. A new genesis means a new
ledger path — a chain is never patched in place, because every
block's digest binds to its predecessor.

## This chain (genesis)

- Objects: 123 (seq 0..122)
- Genesis `:block-hash` (seq 0,
  `backend/relational-engine/Refinement.hs`):
  `e9a7da235c48d0c89bd162259edd60bbe3e0893128c543efafd1bbdd0f8b011b`
- Head `:block-hash` (seq 122,
  `test/snapkitty/lisp/mcp_test.cljs`):
  `5eb9b447703dc0dcac7e301cdbe80857b28560256c150f66f1fb656d9ff6116d`

Verified: `janet worm.janet verify .. uorw.jdn` ->
`{:objects 123 :head "5eb9b447..." :verified true}`.
Tamper tests pass: corrupting a record's `:block-hash` fails
with "Block hash mismatch", and appending a byte to a tracked
object fails with "Byte length mismatch", both exit 1;
restoring the object byte-identical re-verifies green.
