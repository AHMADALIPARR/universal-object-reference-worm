<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Zeta Mirror — Forensic Audit: Counts and Reconciliation

## Baseline reconciliation (the 999)

- `git ls-files` in the bridge clone: **999** files.
- `original-manifest.txt`: **999** paths. `original-hashes.txt`: **999** SHA-256 entries.
- Inventory entries assembled: **999** (0 missing, 0 extra, 0 duplicates).
- Discrepancy: **none**. The three independent counts agree exactly.

### By top-level directory (originals)

- `native`: 545
- `backend`: 167
- `orchestrator`: 70
- `src`: 53
- `docs`: 30
- `(root)`: 29
- `coq`: 27
- `dsssl-synthesis`: 13
- `lean-formalization`: 13
- `governance`: 10
- `skclisp-formal`: 10
- `test`: 7
- `pli-formalization`: 6
- `.github`: 5
- `assurance`: 4
- `clojure`: 4
- `funtan`: 4
- `assets`: 1
- `bin`: 1

### By file extension (originals, top 25)

- (no extension): 163
- `.json`: 85
- `.timestamp`: 69
- `.mjs`: 63
- `.rs`: 63
- `.d`: 60
- `.cljs`: 57
- `.lisp`: 49
- `.rlib`: 45
- `.rmeta`: 43
- `.forth`: 42
- `.md`: 28
- `.v`: 26
- `.pdb`: 25
- `.exe`: 20
- `.lean`: 17
- `.toml`: 13
- `.html`: 12
- `.tlog`: 8
- `.sexp`: 7
- `.sh`: 7
- `.yml`: 6
- `.deed`: 6
- `.pl`: 5
- `.txt`: 4

### By language (originals, as classified by readers)

- binary/text build artifact — Cargo fingerprint marker (extensionless, dep-info/checksum record): 160
- unknown: 130
- text build artifact — Cargo fingerprint JSON: 70
- text build artifact — Cargo fingerprint timestamp marker: 69
- Rust: 60
- text build artifact — Makefile dependency info (.d, ASCII, Windows paths): 60
- ClojureScript: 49
- binary build artifact — Rust library (.rlib, ar archive): 45
- binary build artifact — Rust metadata (.rmeta, rustc 1.95.0 header): 43
- JavaScript (ESM): 30
- Coq: 26
- binary build artifact — MSVC program database (PDB v7.00, debug info): 25
- binary build artifact — PE32+ executable, x86-64 Windows (build script): 20
- Markdown: 20
- Lean 4: 15
- TOML (Cargo manifest): 11
- binary/text build artifact — MSBuild tracker log (.tlog, UTF-16LE-ish): 8
- ClojureScript (cljs.test): 6
- JavaScript (Node.js ESM, shebang): 6
- YAML (GitHub Actions): 5
- JSON (data): 4
- binary build artifact — PE32+ DLL, x86-64 Windows (proc-macro): 4
- binary build artifact — PE export file (.exp): 4
- binary build artifact — PE import library (.lib, ar archive): 4
- Bash: 4
- HTML + inline JS module: 4
- Common Lisp: 4
- Clojure (JVM): 3
- S-expression (deed DSL): 3
- S-expression (data): 3
- Ruby: 3
- Prolog: 3
- plain text: 3
- JavaScript (Node.js ESM): 3
- PL/I: 3
- binary build artifact — MSVC COFF object (.obj): 2
- binary build artifact — ELF64 relocatable object (.o, NASM): 2
- NASM x86-64 assembly (System V AMD64 ABI): 2
- text build artifact — cache-directory tag (bford.info/cachedir): 2
- binary build artifact — empty Cargo lock marker (0 bytes): 2
- binary build artifact — WebAssembly module v0x1 (MVP): 2
- gitignore: 2
- MP4 video (binary asset): 2
- JSON (Web App Manifest): 2
- JSON: 2
- EDN (Clojure deps file): 1
- CSS (Tailwind v4: `@import "tailwindcss"`, `@plugin "@tailwindcss/typography"`, `@theme`, `@source`): 1
- ClojureScript (with an embedded JavaScript string): 1
- Haskell (GHC; `OverloadedStrings`, `DeriveGeneric`): 1
- Prolog (SWI-style: `:- dynamic`, `get_time`, `initialization/1`): 1
- ClojureScript (cljs.test, async): 1
- JSON (protocol spec/data): 1
- Haskell (LiquidHaskell annotations): 1
- SGML DTD (ISO 8879:1986): 1
- SGML/XML (execution trace, with an inline copy of the DTD in its DOCTYPE): 1
- SGML/XML (system prompt / agent spec): 1
- TOML (Cargo workspace manifest): 1
- Lean 4 (Lake build file): 1
- TOML (Cargo lockfile): 1
- C++17 (Node.js N-API/node.h addon): 1
- JSON (node-gyp build definition): 1
- Bash (production build script): 1
- Bash (WASM build script): 1
- Bash (build script): 1
- text build artifact — MSBuild recipe XML: 1
- text build artifact — MSBuild last-build-state: 1
- binary build artifact — Node.js native addon (PE32+ DLL): 1
- binary build artifact — shared library (PE32+ DLL despite .so name, Windows): 1
- MSVC solution file (text): 1
- JSON-ish (node-gyp generated config): 1
- XML (MSBuild C++ project): 1
- XML (MSBuild file filters): 1
- Rust (Cranelift JIT; orphan file, not in Cargo.toml): 1
- Rust (wasm-bindgen; duplicate of src/lib.rs, NOT the crate root): 1
- NASM x86-64 assembly (System V AMD64 ABI, production): 1
- JavaScript (wasm-bindgen generated glue, --target web): 1
- binary build artifact — WebAssembly module (wasm-pack --target web output): 1
- Rust (wasm-bindgen; the actual Cargo crate root): 1
- Git attributes: 1
- YAML: 1
- EDN (Clojure data): 1
- GIF image (binary asset): 1
- SVG (XML, single line, 9,731 bytes, 0 newlines): 1
- ffmpeg concat demuxer list: 1
- Coq project configuration: 1
- EDN (Clojure deps): 1
- (empty file, 0 bytes): 1
- JavaScript (wasm-bindgen generated glue, 543 lines): 1
- WebAssembly binary (compiled Rust, wasm-bindgen): 1
- HTML + CSS (no <script> at all): 1
- JavaScript (ESM-shaped, but uses bare `var FontanaDecoder` global, no export): 1
- JavaScript (bare `var FontanaFFI` global, no export): 1
- JavaScript (bare `var LispExpand` global, no export): 1
- JavaScript (bare `var LispMachine` global, no export): 1
- JavaScript (bare `var LispPatterns` global, no export): 1
- JavaScript (bare `var LispToVM` global, no export): 1
- JavaScript (bare `var SExprParser` global, no export): 1
- HTML + inline JS (no modules): 1
- HTML + inline JS module (no imports): 1
- TypeScript/TSX (Next.js page): 1
- HTML + inline JS (module + classic script): 1
- HTML + inline JS (classic script, no imports): 1
- HTML + inline JS (2,214 lines, 101,426 bytes — largest file in scope): 1
- JavaScript (Service Worker): 1
- SGML (ISO 8879:1986 concrete syntax declaration + DTD + instance): 1
- Lean 4 (generated certificate text): 1
- DSSSL (Scheme-based style-sheet language; DOCTYPE `-//James Clark//DTD DSSSL Style Sheet//EN`): 1
- SVG (XML, 9,480 bytes): 1
- TOML (Lake): 1
- plain text (toolchain pin): 1
- JSON (npm lockfile v3, 120,566 bytes): 1
- EDN (Clojure): 1
- ASP (Answer Set Programming, Clingo): 1
- Python 3 (note: the repo's stated zero-Python posture does not apply here — this file IS Python, invoked by entry 130 via `python3`; it was read only, never executed): 1

### By classification (originals)

- asset: 536
- source: 144
- unknown: 130
- configuration: 48
- kernel: 23
- documentation: 23
- test: 14
- source (kernel): 13
- source — INJECTED: 12
- documentation (interactive console page): 8
- asset (data) — INJECTED: 5
- source (crate root): 5
- source (formal specification): 4
- source (module index): 4
- source (policy): 3
- asset (configuration/data) — INJECTED: 2
- configuration (build script; READ ONLY, never executed): 2
- configuration (receipt artifact): 2
- asset (configuration/data) — INJECTED content, see note: 1
- source — INJECTED (the worm injector itself): 1
- asset (configuration) — INJECTED: 1
- source (spec/proof): 1
- asset (data): 1
- documentation (configuration): 1
- source (formal specification / export entry): 1
- source (package entry): 1
- source (stub): 1
- configuration (bootstrap script; READ ONLY, never executed): 1
- configuration (script; READ ONLY, never executed): 1
- documentation (landing page): 1
- documentation (marketing/landing page component): 1
- source (browser application): 1
- configuration (input data): 1
- source (formal proof artifact): 1
- source (kernel, declarative): 1
- test (verification script): 1
- test (invariant checker suite): 1
- source (tooling): 1
- source (tooling / generator): 1

### By synthesis status (originals; first word of the reader's synthesis status)

- not: 601
- retained: 142
- (none): 130
- translated: 108
- consolidated: 18

## Audit counts

- Original files: 999 — audit status complete 999, partial 0, blocked 0.
- Readers: A 64/64, B 88/88, C+C2 167/167, D 545/545, E+E2 135/135 — every file read in full or inspected by the prescribed binary-metadata method; 0 blocked in any scope.
- Additive files: 56 — audit status complete 41, partial 15, blocked 0. Partial additive files (surveyed/metadata only, not read in full): `olsl/verify.wat` (20,681-line generated file, structural survey), `original-hashes.txt` and `original-manifest.txt` (head/tail + line counts), `LICENSE` (head + structural markers), `olsl/verify.wasm`, `olsl/zeta-zeros.wasm`, 9× `graphs/*.svg` (metadata only).

## Kernel counts

- Original kernels: **124** — A 38, B 12, C2 37, D 15, E2 22.
- Additive kernels: **23** (appendix of kernels.md, not counted in the 124).
- Total kernels documented: **147**.
- Kernel categories present include: Lisp/Clojure runtime and VM ops, parsing/IR transformations, symbolic computation, cryptographic primitives (BLAKE3, SHA-256, Ed25519), graph traversal and scheduling, constraint-solving (miniKanren, LTMS), formal verification kernels (Coq/Lean), serialization/binary encoding, memory allocation/buffer ops, and hardware/native kernels (NASM digest verifiers, Cranelift backend, WASM bindings). No tensor/matrix, attention, quantization, SIMD, or GPU kernels were found in scopes B and C2; see kernels.md per-kernel for the category of each.

## Preservation verdict — 5/5 PASS

| Invariant | Result | Evidence |
| --- | --- | --- |
| Every original file exists | PASS | 999/999 present; 0 missing |
| SHA256(original) = SHA256(preserved) | PASS | 999/999 SHA-256 match; 0 mismatches |
| deleted_original_files = 0 | PASS | 0 manifest paths absent |
| unapproved_original_modifications = 0 | PASS | 0 SHA-256 mismatches |
| unaccounted_original_files = 0 | PASS | 999 inventory entries, 0 missing, 0 extra, 0 duplicates |

Recovery status: preserved 0, restored 999, unresolved 0 (see inventory.md for the reasoning and the 7 collisions).

## Additive files (separate from the 999)

- Additive files: **56** (enumerated by walking the zeta-mirror tree and excluding manifest paths, `.git`, and `audit/`).
- Contents: the OLSL engine (`olsl/`, 29 files), `olsl.sh`, `build.sh`, `zeta-mirror.owl`, `ENGINE.md`, `BUILD_SEQUENCE.md`, `SOVEREIGN_KNOWLEDGE_ENGINE.md`, `LICENSE`, `graphs/` (18 generated DOT/SVG), the two manifests. `olsl/state/tensors.edn` is named in ENGINE.md and olsl.sh but was NOT present on disk at audit time and is therefore not counted in the 56 (see gaps below).

## Entry-body SHA cross-check

The provenance block on every entry carries the manifest SHA-256 (authoritative, verified 999/999 against the recovered tree). Separately, the SHA-256 as written inside each reader's entry body was cross-checked against the manifest:

- Entries with no per-entry SHA line in the reader body: **90** — 88 in scope B (orchestrator/governance/funtan/assurance; that reader verified hashes in bulk via `sha256sum -c`, 88/88 OK, instead of per-entry lines) and 2 compact worm items in scope C. Their provenance blocks carry the verified manifest SHA.
- Entries with a wrong SHA as written (reader transcription errors; manifest SHA authoritative, preservation check unaffected): **2**:
  - `backend/bob/shadow-runtime/crawlers/edualc.mjs`: entry body says `8e83c7d7712dfa30b7afdf5bbb0e3630bfb42e6c601618ae546108ff6664d2d9`, manifest says `8e83c7d7712dfa30b7afdf5bbb0e3630fb42e6c601618ae546108ff6664d2d9b`
  - `backend/bob/worm/edualc-crawl.sexp`: entry body says `a7f228bd21583c8353f23b07c2c60e8c69f0f3462ab54b562031756b5b4a7f9e`, manifest says `a7f228bd21583c8353f23b07c2c60e8c69f0f3462ab54b562031756b5b5adff0`
- Net: 0 preservation violations. The 2 wrong values are transcription errors inside entry bodies only; the files themselves match the manifest (999/999).

## Gaps and discrepancies flagged by readers (reported, not fixed)

- Additive: `olsl/state/tensors.edn` does not exist on disk (named in ENGINE.md and olsl.sh).
- Additive: ENGINE.md says "27 key files" vs 29 in `olsl.sh`.
- Additive: README vs `engine.ts` disagree on the evidence-sized Lisp CRT outcome (reader F).
- Additive: `modeReplay` compares reports including the timing footer (reader F; flagged, not independently confirmed in this audit).
- Reader A: `snapkitty.lisp.crypto` / `snapkitty.lisp.worm` namespaces required by `jit.cljs` and `jit-ledger.cljs` do not exist under `src/`; several files reference undefined symbols (`emoji-reference`, `native/is-loaded?`, unqualified `clojure.string`/`clojure.set` uses); LTMS exists in 3 parallel implementations with a seconds-vs-milliseconds decay-unit drift; EmojiScript's grapheme splitter breaks its own multi-code-point tokens.
- Reader B: `governance/agents/*.mjs` (all five) import `./worm-chain.mjs`, which does not exist at that path (only `governance/worm-chain.mjs` one level up).
- Reader C: `backend/bob/` worm files record an `agentic-arena` endpoint and `collectivekitty.com` contact; recorded only, never contacted. The `lisp-rs` crate as declared does not compile (missing `chain`/`decision_seal` modules, per reader C2).
- Reader C2: ASM digest verifiers and Node wrappers are stubs that always return valid (K3/K6/K15); prod ASM variants have a stack-overlap bug, a destructive message overwrite, and unpreserved callee-saved registers; `src/lib.rs` and `crypto-wasm.rs` are near-duplicates; `cranelift-backend.rs` is an orphan with undeclared Cranelift deps and stub codegen; Rust and ASM 8-point mutation validators are different gate sets.
- Reader E2: `dsssl-synthesis.mjs` null-derefs before writing a receipt; the Lean cert is ill-typed; `make-world` recurses infinitely; mutation replay stores nil; Coq/Lean layers do not compile as a set.
- Reader E: `ROCQ_KERNEL_VERIFICATION_LOG.md` claims "22 Coq files" (actual `coq/` tree has 27 `.v` files; `_CoqProject` lists 18) and "3 intentional axioms" (actual: 4 Axioms + 3 Parameters in `Theorems.v`); status self-declared "WRITTEN_NOT_KERNEL_VERIFIED".
