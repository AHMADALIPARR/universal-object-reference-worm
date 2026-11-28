# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Universal Object Reference Worm

Append-only provenance chain for the 173 verified source files.
Janet control plane + a tiny C11 SHA-256 native module. No shell
glue, no Rust, no Node, no OpenSSL, no external libraries.

## What it attests

Exactly the files in `manifest.txt` — the canonical, LC_ALL=C
sorted list of the 173 verified source files (ClojureScript,
Coq, Lean, Lisp, Perl, Haskell, Ruby, plus their docs and
data). The manifest is the deterministic input: the same
manifest seals the same chain on any machine.

Quarantined paths are never sealed. The engine refuses any
manifest entry under a quarantined prefix:

- `orchestrator/shadow/worm/` (injected meta-repos)
- `backend/bob/` (worm tree)
- `native/target/`, `native/build/` (committed build output)
- `docs/`, `.github/`, `target/`, `build/`, `.git/`

The genuine `orchestrator/shadow/` files (PROVENANCE.md,
constitution/, deeds/) are verified and in the manifest — the
worm prefix is `orchestrator/shadow/worm/`, not the whole
directory. Build artifacts, JS/HTML wrappers, and the prototype
Rust WORM crate are frozen historical inputs, not runtime
dependencies. The 999 original bridge files stay preserved
byte-identical in the repo (`original-manifest.txt`,
`original-hashes.txt`); this chain attests the 173 verified
core files only.

## Ledger record format (JDN)

One S-expression per line, fixed key order:

```
{:seq 0 :prev "000...0" :path "src/..." :lang :cljs
 :bytes 4096 :file-hash "a3f1..." :block-hash "9c82..."}
```

- `:seq` — monotonic sequence index, genesis 0.
- `:prev` — previous record's `:block-hash` as 64-char hex;
  genesis is 64 zeros.
- `:path` — repo-relative canonical path.
- `:lang` — language tag (`:cljs :coq :lean :lisp :forth
  :perl :hs :rb :md :txt :edn :deed :pli :sgml :json :yml
  :xml :toml :sh :sexp :lp :dsl :dtd :gitignore :unknown`).
- `:bytes` — raw byte length of the file.
- `:file-hash` — SHA-256 of the file bytes, 64-char hex.
- `:block-hash` — SHA-256 over the deterministic concatenation:
  `prev(hex) || u64le(seq) || u32le(len(path)) || path
  || u64le(bytes) || file-hash(hex)`.
  All integers little-endian. The chain link is
  `prev == previous block-hash`.

## Files

| File | Contents |
| --- | --- |
| `manifest.txt` | Canonical sorted 173 paths (read-only) |
| `worm.janet` | Ledger engine: seal + verify + tree walk |
| `worm_sha256.c` | Janet native module: `(sha256 bytes)` -> hex |
| `sha256.h`, `sha256.c` | FIPS 180-4 SHA-256, streaming, dependency-free |
| `worm_sha256.so` | Compiled native module (build artifact) |
| `ledger.jdn` | The sealed chain (read-only, 0444) |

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

## Seal and verify

```
# Seal a fresh chain (refuses to overwrite an existing ledger):
janet worm.janet build .. manifest.txt ledger.jdn

# Verify (re-hashes every file, checks seq, prev link,
# file-hash, and block-hash; exit 0 on success, 1 on failure):
janet worm.janet verify .. ledger.jdn

# List what the tree-walk would collect (manifest audit):
janet worm.janet collect ..
```

The sealed ledger is chmod 0444. A new genesis means a new
ledger path — a chain is never patched in place, because every
block's digest binds to its predecessor.

## This chain (genesis)

- Records: 173 (seq 0..172)
- Genesis `:block-hash` (seq 0, `BUILD_PLAN_5PHASE.md`):
  `3250cacbdbf15976ce69144a14c4be3827d8cc2c6d980048d85bd89ac54eecee`
- Head `:block-hash` (seq 172, `test/snapkitty/lisp/mcp_test.cljs`):
  `ebccbed3e2518a77c8c0e54c69d473cf07bced4b51fc67be6d8be6e4831bf260`

Verified: `janet worm.janet verify .. ledger.jdn` ->
`{:blocks 173 :head "ebccbed3..." :verified true}`.
Tamper tests pass: corrupting a record's `:file-hash` fails
with "File tampered", and appending a byte to a tracked file
fails the same way, both exit 1; restoring the file
byte-identical re-verifies green.
