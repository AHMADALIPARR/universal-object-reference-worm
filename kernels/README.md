# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/ — Native Janet Computational Kernels

Canonical computational kernel directory for
universal-object-reference-worm. Every kernel here is a real
Janet implementation of an original computational function
from the preserved bridge repository, verified by its own
reference equivalence test. No wrappers over retired
implementations, no TODOs, no placeholders, no hardcoded
mathematical answers — results are computed, then asserted.

## Layout

- `arithmetic/` — modular arithmetic, CRT, GCD, hashes,
  number-theoretic operations.
- `algebra/` — algebraic structures, validators, specs.
- `symbolic/` — Lisp / S-expression / EmojiScript /
  miniKanren / relational computation.
- `constraints/` — policy, proof certificates, ledgers,
  LTMS, JIT policy.
- `transforms/` — compilers, serializers, synthesis,
  text/HTML transforms.
- `memory/` — heaps, allocators, journals, dumps, restore,
  state machines.
- `runtime/` — dispatch, gateways, search, codecs, metrics.
- `lowering/` — OWL lowering, WASM build, XML parsing.
- `data/` — committed data (zeta zeros WASM/WAT, graph data).

## Pattern (per kernel)

1. Read the original file(s) in full (`audit/kernels.md`
   gives the 13-point analysis per kernel).
2. Write `kernels/<dir>/<name>.janet`: AGPL header,
   deviations D1..Dn documented in the file header.
3. Write `kernels/<dir>/test-<name>.janet`: check /
   check-err / check-close harness, prints
   `CHECKS n/n FAILURES 0`, exits 0 on green.
4. Run it:
   `cd kernels/<dir> && /home/hatch/workspace/.tools/janet-src/build/janet test-<name>.janet`
5. Add a row below + a section documenting deviations and
   gotchas.

## Status

| Kernel | Original | Janet file | Checks |
|---|---|---|---|
| (AS engine) CRT oracle | `olsl/crt.ts` | `arithmetic/crt.janet` | 35/35 |
| (AS engine) graph kernels | `olsl/graph.ts` | `runtime/graph.janet` | 87/87 |
| (lowering) OWL→Janet + WASM build | `lower.py` / `olsl/build.mjs` | `lowering/owl-lower.janet`, `lowering/wasm-build.janet`, `lowering/xml.janet` | 40/40 |
| K1–K9 | see `janet/README.md` | `janet/*.janet` | 186 checks |
| K10 — Token-bucket rate limiter | `src/snapkitty/lisp/knowledge/store.cljs` (`check-rate-limit!`) | `runtime/rate-limiter.janet` | 21/21 |
| K11 — Search dedup + rank + snippet truncate | `src/doomsun/solarium/tools/search.cljs` (`search-documents`) | `runtime/search-dedup.janet` | 20/20 |
| K12 — Tag frequency aggregation + set merge/remove | `src/doomsun/solarium/tools/tags.cljs` | `transforms/tags.janet` | 22/22 |
| K13 — Analytics aggregation | `src/doomsun/solarium/dashboard/views/analytics.cljs` (`page`) | `runtime/analytics.janet` | 15/15 |
| K14 — Hiccup HTML renderer + escaping | `src/doomsun/solarium/dashboard/html.cljs` (`render`/`escape-html`) | `transforms/hiccup.janet` | 28/28 |
| K15 — SSE broadcast + polling | `src/doomsun/solarium/dashboard/sse.cljs` | `runtime/sse.janet` | 29/29 |
| K16 — S-expression reader | `src/snapkitty/lisp/bridge/reader.cljs` + `clojure/ahmad_lisp_machine.clj` | `symbolic/sexp-reader.janet` | 33/33 |
| K17 — Form→knowledge compiler | `src/snapkitty/lisp/bridge/compiler.cljs` | `transforms/form-compiler.janet` | 19/19 |
| K18 — EmojiScript lexer | `src/snapkitty/lisp/emojiscript.cljs` (lex/split-graphemes/pop-number) | `symbolic/emojiscript-lexer.janet` | 40/40 |
| K19 — EmojiScript stack VM | `src/snapkitty/lisp/emojiscript.cljs` (execute-emojiscript) | `symbolic/emojiscript-vm.janet` | 50/50 |
| K20 — Capability downgrade shift | `src/snapkitty/lisp/emojiscript.cljs` (capability-downgrade) | `symbolic/capability-downgrade.janet` | 15/15 |
| K21 — Deterministic world serializer | `src/snapkitty/lisp/dump/serializer.cljs` | `memory/world-serializer.janet` | 44/44 |
| K22 — Defensive restore, 5 stages | `src/snapkitty/lisp/dump/restore.cljs` | `memory/world-restore.janet` | 31/31 |
| K23 — Explicit machine state + stack ops | `src/snapkitty/lisp/machine/explicit_state.cljs` | `memory/explicit-state.janet` | 29/29 |
| K24 — Mutation journal gate | `src/snapkitty/lisp/mutation/journal.cljs` | `memory/mutation-journal.janet` | 26/26 |
| K25 — Opcode whitelist patch validation | `src/snapkitty/lisp/mutation/patch_validator.cljs` | `memory/patch-validator.janet` | 21/21 |
| K26 — Deterministic replay + rollback | `src/snapkitty/lisp/mutation/replay.cljs` | `memory/replay.janet` | 16/16 |
| K27 — NASM mutation gate + Blake3/Ed25519 | `src/snapkitty/lisp/native.cljs` | `memory/native-mutation-gate.janet` | 48/48 |
| K28 — WASM crypto bridge | `src/snapkitty/lisp/wasm-bridge.cljs` | `memory/wasm-crypto-bridge.janet` | 30/30 |
| K29 — Proof-cert validation + bitmask + cost model | `src/snapkitty/lisp/jit.cljs` | `constraints/proof-cert.janet` | 54/54 |
| K30 — JIT ledger: hashing, signing, 8-gate append, JSONL, stats | `src/snapkitty/lisp/jit-ledger.cljs` | `constraints/jit-ledger.janet` | 95/95 |
| K31 — LTMS conflict resolution | `ltms.cljs` / `LTMS.hs` / `ltms.pl` | `constraints/ltms-conflict.janet` | 25/25 |
| K32 — LTMS exponential confidence decay | `ltms.cljs` / `LTMS.hs` / `ltms.pl` | `constraints/ltms-decay.janet` | 27/27 |
| K33 — LTMS subsumption transitive closure | `ltms.cljs` / `LTMS.hs` / `ltms.pl` | `constraints/ltms-subsumption.janet` | 27/27 |
| K34 — LTMS rule-limit guard + complexity | `ltms.cljs` / `LTMS.hs` / `ltms.pl` | `constraints/ltms-rule-limit.janet` | 41/41 |
| K35 — REPL command dispatch + history | `src/snapkitty/lisp/cli/repl.cljs` | `runtime/repl-dispatch.janet` | 48/48 |
| K36 — MCP tool dispatch + zod validation | `server.cljs` / `mcp/tools.cljs` | `runtime/mcp-dispatch.janet` | 50/50 |
| K37 — UUID v4 generation | `solarium/util.cljs` / `mcp/util.cljs` | `runtime/uuid-gen.janet` | 24/24 |
| K38 — Emoji benchmark timing | `src/snapkitty/lisp/emojiscript_adapter.cljs` | `runtime/emoji-bench.janet` | 24/24 |
| K39 — Gravity scoring | `orchestrator/shadow/constitution/arena.sexp` + `ahmad-bot.mjs` (`gravity`) | `arithmetic/gravity-score.janet` | 35/35 |
| K40 — djb2 string hash | `governance/worm-chain.mjs` (`djb2`) | `arithmetic/djb2.janet` | 16/16 |
| K41 — SHA-256 hash-chain seal + verify | `governance/worm-chain.mjs` + `bob-bridge/index.mjs` (`wormSeal`) + `benevolent-worm/index.mjs` (`auditArenaChain`) | `arithmetic/worm-seal.janet` | 37/37 |
| K42 — Forth stack VM | `orchestrator/shadow/runtime/forth/interpreter.mjs` (`ForthMachine`, `runForth`) | `symbolic/forth-vm.janet` | 63/63 |
| K43 — S-expression parsing | `funtan/deed_validator.hs` (`parseSExprs`) + `deed_validator_bridge.mjs` (`parseFuntan`) | `symbolic/deed-sexp.janet` | 45/45 |
| K44 — Deed validation V1–V8 | `funtan/deed_validator.hs` + `deed_validator_bridge.mjs` (`validateDeed`) | `algebra/deed-validation.janet` | 63/63 |
| K45 — WebSocket frame codec | `governance/agents/orchestrate.mjs` (`encodeWsFrame`, `decodeWsFrame`, `acceptHandshake`) | `runtime/websocket-codec.janet` | 46/46 |
| K46 — EmojiScript stack VM (orchestrator) | `orchestrator/shadow/emojiscript.html` (`compile`, `execute`) | `symbolic/emojiscript-vm-orch.janet` | 56/56 |
| K47 — Ed25519 signing + SHA-256 watermark | `governance/agents/watermark.mjs` | `arithmetic/ed25519-watermark.janet` | 48/48 |
| K48 — ICP state-drift detection | `governance/agents/icp-verifier.mjs` (`detectDrift`, `verifyOnce`) | `runtime/icp-drift.janet` | 25/25 |
| K49 — Prolog gravity classification + gating | `orchestrator/shadow/constitution/gravity.pl` + `orchestrate.mjs` (gating queries) | `arithmetic/prolog-gravity.janet` | 65/65 |
| K50 — Repository metric aggregation | `governance/agents/metric-stream.mjs` (`walkSync`, `gitMetrics`, `run`) | `runtime/repo-metrics.janet` | 43/43 |
| K51 — Lisp tree-walking evaluator (Rust machine) | `backend/lisp-rs/eval.rs`, `word.rs` (builtins 0–14) | `symbolic/lisp-machine-rs.janet` | 107/107 |
| K52 — Lisp s-expression parser, live `parse_and_alloc` path | `backend/lisp-rs/parser.rs` | `symbolic/lisp-parser-rs.janet` | 59/59 |
| K53 — Lisp agent heap, mark-and-sweep | `backend/lisp-rs/heap.rs` | `memory/lisp-heap.janet` | 40/40 |
| K54 — Lisp environment store + word/symbol model | `backend/lisp-rs/env.rs`, `word.rs` | `symbolic/lisp-word.janet` | 49/49 |
| K55 — World dump / vault / checkpoint chain | `backend/lisp-rs/world.rs`, `machine.rs` | `memory/world-dump.janet` | 42/42 |
| K56 — FORGE collision registry | `backend/lisp-rs/forge.rs` | `memory/forge-registry.janet` | 27/27 |
| K57 — FORGE generation engine | `backend/lisp-rs/forge_engine.rs` | `memory/forge-engine.janet` | 78/78 |
| K58 — HolyC mini-interpreter | `backend/lisp-rs/holyc_interp.rs` | `symbolic/holyc-interp.janet` | 42/42 |
| K59 — miniKanren relational evaluator evalo + unify | `backend/relational-engine/relational-refinement-engine.mjs`, `evalo.mjs`, `Refinement.hs` | `symbolic/minikanren.janet` | 76/76 |
| K60 — Relational tag pipeline + EmojiScript stack VM | `backend/relational-engine/pipeline.mjs`, `evalo.mjs` (`processTag`) | `symbolic/relational-pipeline.janet` | 143/143 |
| K61 — Tree-invert synthesis demo | `backend/relational-engine/examples/tree-invert.mjs` | `symbolic/tree-invert.janet` | 41/41 |
| K62 — TRS / φ orchestrator arithmetic | `backend/ruby/orchestrator.rb`, `axiom_stage.rb`, `orchestrator_stage4.rb` | `algebra/trs-ruby.janet` | 88/88 |
| K63 — JIT HTTP gateway | `backend/snap-os-bridge/jit-gateway.mjs` | `runtime/jit-gateway.janet` | 18/18 |
| K64 — GitLab WORM chain | `backend/gitlab/worm-chain.mjs` | `arithmetic/gitlab-worm-chain.janet` | 31/31 |
| K65 — GitLab webhook → ROBOB → Abzu → GitLab API | `backend/gitlab/webhook-receiver.mjs`, `robob-orchestrator.mjs`, `abzu-bridge.mjs`, `gitlab-api.mjs` | `runtime/gitlab-webhook.janet` | 68/68 |
| K66 — JS Lisp evaluator | `backend/ahmad-docking/lisp-bridge.mjs`; `machine-client.mjs` | `symbolic/lisp-bridge-js.janet` | 94/94 |
| K67 — Lisp REPL | `backend/lisp-rs/repl.rs`, `lisp_bin.rs` | `symbolic/lisp-repl.janet` | 25/25 |
| K71 — Tag refinement + self-correction | `backend/relational-engine/evalo.mjs` | `transforms/tag-refinement.janet` | 93/93 |
| K72 — LiquidHaskell relational spec | `backend/relational-engine/Refinement.hs` | `algebra/liquid-haskell.janet` | 70/70 |
| K73 — Machine-client handshake / seal chain | `backend/ahmad-docking/machine-client.mjs` | `memory/machine-handshake.janet` | 30/30 |
| K74 — Semantic passes router | `backend/semantic-passes.mjs` | `runtime/semantic-passes.janet` | 34/34 |
| K75 — Claim guard / SGML + hedge check | `backend/snap-os-bridge/claimguard.mjs` | `transforms/claimguard.janet` | 33/33 |
| K76 — Bifrost policy decision | `Bifrost/Policy.lean` + `Bifrost/State.lean` + `Bifrost/Attestation.lean`; `bifrost-policy/src/lib.rs`; `policy/*.pl` | `constraints/bifrost-policy.janet` | 89/89 |
| K77 — Bifrost audit chain: CID / seal / DAG / WORM / verify | `backend/snap-os/bifrost/src/event.rs`, `dag.rs`, `worm.rs`, `seal.rs`, `verify.rs`, `append.rs`, `bin/bifrost.rs` | `constraints/bifrost-audit.janet` | 86/86 |
| K78 — JIT compile policy: opt level + gas budget | `backend/snap-os/bifrost/policy/jit_compile.pl`; `soulvm/src/bridge.rs`; `soulvm/src/jit/compiler.rs` | `constraints/jit-compile-policy.janet` | 43/43 |
| K79 — Context hydrator | `backend/snap-os/context-hydrator/src/lib.rs` | `runtime/context-hydrator.janet` | 27/27 |
| K80 — Dialect compilers: EmojiScript / PoetCode / Scratch → SoulFunc | `backend/snap-os/craft-crypto/src/emoji.rs`, `poet.rs`, `scratch.rs`, `lib.rs` | `runtime/dialect-compilers.janet` | 78/78 |
| K81 — LispMachine composition | `backend/lisp-rs/machine.rs` | `symbolic/lisp-machine-compose.janet` | 44/44 |
| K82 — Buddy allocator | `backend/snap-os/silverback/src/memory/buddy.rs` | `memory/buddy-alloc.janet` | 46/46 |
| K83 — Soul agent + bus | `backend/snap-os/soul-agent/src/agent.rs`, `handle.rs`, `error.rs`; `soul-bus/src/bus.rs`, `error.rs` | `runtime/soul-agent.janet` | 34/34 |
| K84 — Soul narrator | `backend/snap-os/soul-narrator/src/lib.rs` | `runtime/soul-narrator.janet` | 19/19 |
| K85 — SoulVM runtime + Cranelift JIT + bridge + genesis | `backend/snap-os/soulvm/src/runtime.rs`, `jit/compiler.rs`, `bridge.rs`, `genesis.rs`, `bytecode.rs` | `runtime/soulvm-runtime.janet` | 70/70 |
| K86 — Immix GC heap | `backend/snap-os/soulvm/src/gc/immix.rs` | `memory/immix-gc.janet` | 33/33 |
| K87 — Silverback capability system | `backend/snap-os/silverback/src/capability/cnode.rs`, `mint.rs`, `rights.rs` | `memory/capability-system.janet` | 51/51 |
| K103 — SGML grove parser | `dsssl-synthesis/dsssl-kernel.mjs` (`parseGrove`); `dsssl-synthesis-fixed.mjs` (`parseSGML`); `dsssl-synthesis.mjs` (`SGMLGrove`) | `symbolic/sgml-grove.janet` | 39/39 |
| K104 — miniKanren unification core | `dsssl-synthesis/dsssl-synthesis-fixed.mjs`; `dsssl-synthesis.mjs` (`SExprMiniKanren`); `refine-eval-append.mjs` (`MiniKanren`); `demo-self-modifying-lisp.mjs` | `symbolic/minikanren-unify.janet` | 51/51 |
| K105 — DSSSL synthesis kernel | `dsssl-synthesis/sovereign-dsssl.dsl`; `dsssl-kernel.mjs`; `test-dsssl.mjs` | `transforms/dsssl-synthesis.janet` | 39/39 |
| K106 — DSSSL rule evaluator | `dsssl-synthesis/dsssl-synthesis.mjs` (`DSSSLEvaluator`); `dsssl-synthesis-fixed.mjs` (Phase 2) | `transforms/dsssl-rules.janet` | 31/31 |
| K107 — Append synthesis + pseudo-Z3 validation | `dsssl-synthesis/refine-eval-append.mjs`; `demo-self-modifying-lisp.mjs` | `transforms/append-synthesis.janet` | 39/39 |
| K108 — Receipt signing + Lean certificate generation | `dsssl-synthesis/refine-eval-append.mjs`; `verify_receipt.mjs`; `lean/append_certificate.lean` | `lowering/receipt-signing.janet` | 33/33 |
| K109 — Receipt verification | `dsssl-synthesis/verify_receipt.mjs` | `lowering/receipt-verification.janet` | 15/15 |
| K110 — Partition-number ASP recurrence (Euler pentagonal) | `skclisp-formal/partition_proof.lp`; `SELF_MODIFYING_PROOF.md` | `arithmetic/partition-numbers.janet` | 29/29 |
| K111 — Lean proof synthesizer (ASP trace → complete Lean 4 proof) | `skclisp-formal/synthesize_lean.py`; `run_partition_proof.sh` | `lowering/lean-synthesizer.janet` | 36/36 |
| K88 — BLAKE3 hash (pure Janet) | `native/src/lib.rs`, `native/crypto-wasm.rs` | `arithmetic/blake3.janet` | 26/26 |
| K89 — BLAKE3 verify (WASM wrapper) | `native/src/lib.rs`, `native/crypto-wasm.rs` | `arithmetic/blake3-verify.janet` | 11/11 |
| K90 — BLAKE3 verify (NASM stub, real verification) | `native/digest-verifier.asm` | `arithmetic/blake3-verify-stub.janet` | 13/13 |
| K91 — BLAKE3 verify (NASM production) | `native/digest-verifier-prod.asm` | `arithmetic/blake3-verify-prod.janet` | 14/14 |
| K92 — Ed25519 verify (pure Janet) | `native/src/lib.rs`, `native/crypto-wasm.rs` | `arithmetic/ed25519-verify.janet` | 21/21 |
| K93 — Ed25519 verify (NASM stub, real verification) | `native/digest-verifier.asm` | `arithmetic/ed25519-verify-stub.janet` | 13/13 |
| K94 — Ed25519 verify (NASM production) | `native/digest-verifier-prod.asm` | `arithmetic/ed25519-verify-prod.janet` | 14/14 |
| K95 — Mutation validation gate (8-point, WASM) | `native/src/lib.rs`, `native/crypto-wasm.rs` | `arithmetic/validate-mutation.janet` | 20/20 |
| K96 — Mutation validation gate (NASM, 8-point) | `native/mutation-validator.asm` | `memory/mutation-validate-gate.janet` | 18/18 |
| K97 — Generation monotonicity helper | `native/mutation-validator.asm` | `memory/generation-monotonic.janet` | 10/10 |
| K98 — Proof certificate validation (WASM) | `native/src/lib.rs`, `native/crypto-wasm.rs` | `arithmetic/proof-cert-wasm.janet` | 28/28 |
| K99 — EmojiScript parse + compile to IR | `native/cranelift-backend.rs` | `arithmetic/emojiscript-ir.janet` | 29/29 |
| K100 — EmojiScript native codegen | `native/cranelift-backend.rs` | `arithmetic/emojiscript-codegen.janet` | 15/15 (EXCLUDED-STUB) |
| K101 — WASM module initialization | `native/src/lib.rs`, `native/crypto-wasm.rs` | `arithmetic/init-wasm.janet` | 6/6 |
| K102 — Node.js binding wrappers | `native/binding.cc` | `arithmetic/binding-wrappers.janet` | 32/32 |
| K112 — Lisp machine step dispatch + run loop | `skclisp-formal/runtime/machine-architecture.lisp`; `skclisp-formal/runtime/world-reconstruction.lisp` | `symbolic/lisp-step-dispatch.janet` | 117/117 |
| K113 — Mutation gate + journal + rollback/replay | `skclisp-formal/runtime/mutation-model.lisp`; `skclisp-formal/runtime/world-reconstruction.lisp` | `memory/mutation-gate-journal.janet` | 107/107 |
| K114 — World construction, validation, allocation | `skclisp-formal/runtime/world-reconstruction.lisp` | `memory/world-construction.janet` | 92/92 |
| K115 — Canonical dump encoding + defensive restore | `skclisp-formal/runtime/dump-restore.lisp` | `memory/dump-restore.janet` | 161/161 |
| K118 — Lean proof-certificate codec (157-byte) | `lean-formalization/skclisp/Skclisp/ProofCertificate.lean`; `docs/SOULVM_JIT.md` | `constraints/proof-cert-codec.janet` | 114/114 |
| K119 — PL/I primitive-type validators + invariant checkers | `pli-formalization/src/M01_PrimitiveTypes.pli`; `pli-formalization/checkers/CHECK01_Invariants.pli`; `pli-formalization/tests/T01_PrimitiveTypes_Tests.pli` | `constraints/pli-validators.janet` | 172/172 |
| K120 — Clojure → EmojiScript compiler | `docs/js/clojure-to-emojiscript.mjs`; `bin/clojure-to-bytecode.mjs` | `transforms/clojure-emojiscript.janet` | 84/84 |
| K121 — SoulVM / sovereign-runtime evaluator | `docs/js/sovereign-runtime.mjs` | `symbolic/soulvm-evaluator.janet` | 142/142 |
| K122 — ONNX embedding bridge | `docs/js/onnx-bridge.mjs` | `arithmetic/onnx-bridge.janet` | 55/55 |
| K124 — Remaining runtime kernels | `native/crypto-wasm.rs`; `demo-self-modifying-lisp.mjs`; `docs/js/fontana-decoder.mjs`, `fontana-ffi-sim.mjs`, `sexpr-parser.mjs`, `lisp-machine-legacy.mjs`; `docs/assets/skclisp_crypto_wasm.js` | `runtime/remaining-runtime.janet` | 135/135 |
| K68–K70 | injected worm runtime | EXCLUDED from port — inventoried, never translated | — |
| K116, K117, K123 | Lean / Coq formal artifacts | KEEP INTACT — not translated | — |

<!-- K10–K124 rows are added by the synthesis coordinator as
     each batch lands. -->

## K10 — Token-bucket rate limiter

Original: `src/snapkitty/lisp/knowledge/store.cljs` (`check-rate-limit!`).
Janet: `kernels/runtime/rate-limiter.janet`.

### Deviations from the original (each documented in-code)

- **D1 — time is injected.** The original calls `(js/Date.now)` itself. `check-rate-limit!` takes now-ms directly; `check-rate-limit-with-clock!` takes a zero-argument clock function. The state is a caller-owned table, not a global atom.
- **D2 — retry-after is a named constant** (`retry-after` 0.1); the error string is `"Rate limit exceeded"`, matching the original message exactly.
- **D3 — float tokens preserved** (elapsed is a double, refill capped with `min`); a backwards clock drains tokens by the same arithmetic — no clamp added.
- **D4 — state unchanged on throw**, as in the original's success-only `swap!`.

### Verification (21/21 in `test-rate-limiter.janet`)

Fresh state, ten rapid successes then the throw, state unchanged on throw, +100 ms refills exactly 1 token, +1000 ms refills to the cap, partial (float) refill 5 → 6.5 at +250 ms, the constants, the clock-injected variant, and the backwards-clock throw.

## K11 — Search dedup + rank + snippet truncate

Original: `src/doomsun/solarium/tools/search.cljs` (`search-documents`).
Janet: `kernels/runtime/search-dedup.janet`.

### Deviations from the original (each documented in-code)

- **D1 — embed + Qdrant are retained interfaces.** `search-documents-with` takes the embed function and the search function as arguments; the pure pipeline is implemented and tested directly.
- **D2 — the query prefix is shared, not duplicated**: it comes from `janet/chunking.janet` `prefix-query` (`"search_query: "` + query).
- **D3 — dedup order is deterministic first-occurrence order**; the final sort by score desc makes the original's map order observable only for exact score ties.
- **D4 — byte lengths.** Janet counts UTF-8 bytes, the original UTF-16 units; ASCII text agrees and the tests use ASCII.
- **D5 — nil doc_ids collapse to one survivor**, as the original's nil map key does; tracked with a flag because Janet tables cannot hold a nil key.
- **D6 — nil `:content` truncates to nil**, matching `(count nil)` = 0 in the original.

### Verification (20/20 in `test-search-dedup.janet`)

Dedup (first kept, empty, nil doc_id), rank desc + take limit, snippet boundaries (500 unchanged, 501 → 503 chars, nil), result rows, the full pure pipeline, and the retained interfaces (prefix asserted, 3×limit fetch asserted, default limit 10 → 30 candidates).

## K12 — Tag frequency aggregation + set merge/remove

Original: `src/doomsun/solarium/tools/tags.cljs` (`list-tags`, `tag-document!`, `untag-document!`).
Janet: `kernels/transforms/tags.janet`.

### Deviations from the original (each documented in-code)

- **D1 — Qdrant is a retained interface.** `tag-document` / `untag-document` take fetch (id → tags or nil) and write (id, tags) functions; the pure cores are tested directly.
- **D2 — the 1000-point scan window is the caller's responsibility** (`scan-limit` 1000 records the original's scroll limit); counts are exact ints over the scanned window.
- **D3 — tie-break is deterministic**: equal counts sort by tag name ascending; the original's tie order is unspecified Clojure map order.
- **D4 — a nil fetch means `[]`** (the original's get-in default) and the write still happens — the silent write to zero points on a nonexistent doc.
- **D5 — remove drops every occurrence** of a removed tag.

### Verification (22/22 in `test-tags.janet`)

Sorted frequencies incl. ties and empty/no-tag points, the frequency struct, the scan limit, merge order/dedup (incl. duplicates in both inputs), remove (incl. all occurrences), and the read-merge-write flow against stubs (incl. the missing-doc case).

## K13 — Analytics aggregation

Original: `src/doomsun/solarium/dashboard/views/analytics.cljs` (`page`).
Janet: `kernels/runtime/analytics.janet`.

### Deviations from the original (each documented in-code)

- **D1 — Qdrant is a retained interface.** Aggregation runs over caller-supplied points; scroll limits (1000/1000) are recorded as constants.
- **D2 — chart rendering stays Vega-Lite/CDN.** This module computes the exact data the three chart specs and the stats table consume.
- **D3 — dates are string prefixes, not parsed dates.** `string/slice` errors on a `created_at` shorter than 10 chars, the same throw as the original's `(subs d 0 10)`; missing dates are skipped.
- **D4 — the tag distribution is an input** (`{:tags [...]}` from K12), not recomputed here.
- **D5 — chunk sizes count bytes** (UTF-8 vs the original's UTF-16 units; ASCII agrees); missing content counts as 0.

### Verification (15/15 in `test-analytics.janet`)

Date frequencies incl. sorting, nil skipping, and the short-date throw; chunk sizes incl. nil/empty content; the stats table incl. 0 defaults; the scroll limits; and the combined `analytics` result incl. the empty case.

## K14 — Hiccup HTML renderer + escaping

Original: `src/doomsun/solarium/dashboard/html.cljs` (`render`, `escape-html`, `raw`).
Janet: `kernels/transforms/hiccup.janet`.

### Deviations from the original (each documented in-code)

- **D1 — `string/replace-all` argument order.** This Janet's form is `(string/replace-all patt subst str)` and replaces all occurrences; the replacement order is the original's: `&` first, then `< > " '`.
- **D2 — attribute order is deterministic**: attrs render sorted by name (Janet struct/table iteration order is unspecified; the original uses Clojure map order). All single-attribute cases render identically either way.
- **D3 — depth guard.** `render` errors past `max-render-depth` 1000; the original can stack-overflow on deep trees.
- **D4 — tuples are hiccup vectors, arrays are sequences.** The original splits on `vector?` vs `seq?`; Janet's `(map ...)` returns an array, so the split is preserved exactly.
- **D5 — a tuple with a non-nameable first element (incl. empty) errors** (`"hiccup: tag must be a keyword or string"`), matching the original's throw on `(name ...)`).
- **D6 — RawHTML is a plain struct** `{:raw-html html-str}`.
- **D7 — a RawHTML form in second position is treated as the attrs map**, because the original's `(map? (second form))` is true for its RawHTML record too.

### Janet gotchas (in addition to the K1–K9 lists)

- This Janet has **no `#{...}` set literal** — `#` starts a comment, so the set never opens and the closing `}` is a parse error. Void elements are a struct lookup table.
- `cond` needs test/result pairs; a bare trailing expression is not a default — use `:else`.

### Verification (28/28 in `test-hiccup.janet`)

All 10 original exact-output cljs.test assertions ported verbatim, plus direct escaping (all five chars, `&` first), raw HTML, nil-attr omission, sorted multi-attrs, escaped attr values, keyword/string tags, double/boolean children, the non-nameable-tag and empty-tuple errors, and the depth guard (1005 nested divs).

## K15 — SSE broadcast + polling

Original: `src/doomsun/solarium/dashboard/sse.cljs`.
Janet: `kernels/runtime/sse.janet`.

### Deviations from the original (each documented in-code)

- **D1 — no real sockets, no timers.** A client is `{:id :write}` with `:write` taking the frame string and throwing on failure; the registry is caller-owned. The close hook is the caller's job via `remove-client!`.
- **D2 — broadcast order is deterministic**: ascending `:id`; the original iterates a Clojure set (unspecified order). Every client still receives exactly one frame.
- **D3 — the frame format is the portable contract**: `sse-frame` builds it purely (`event: <name>\ndata: <html>\n\n`, newlines → `\ndata: `).
- **D4 — polling is per-tick, not a loop.** `setInterval` is retained and not implemented; `poll-once` performs one tick (skip when no clients, skip a nil fragment, broadcast `"morph"`) and returns a status struct instead of logging.
- **D5 — `broadcast!` returns the count written** (the original returns nil); dropped clients are visible in the registry afterwards.

### Verification (29/29 in `test-sse.janet`)

Exact frame strings (single/multi-line, custom event), broadcast to two clients, empty-channel broadcast, channel isolation, failing-client drop with survivor re-broadcast, close-hook removal, poll-once (no-clients skips render, sent frame, nil fragment, render error keeps the client), and the poll periods (60000/10000) plus the `"morph"` event name.

## K16–K26

K16 is the S-expression reader: the bridge reader (wrap-in-parens,
recursive-descent parser) plus the machine tokenizer/parser, with
equivalence against K1's parser proven on shared vectors (identical
tokens, identical tagged word trees, identical symbol ids).
K17 is the form→knowledge compiler (symbol/number/string/sexpr/
unknown, head kept raw). K18 is the EmojiScript lexer with a correct
UTF-8 grapheme scanner — the original's UTF-16 splitting defect,
which made ✖️/↩️ unlexable, is fixed, not reproduced. K19 is the
EmojiScript stack VM (all 16 original execution/semantic vectors
reproduced, truncating division, JS 32-bit bitwise semantics,
inverted JumpIf preserved). K20 is the capability downgrade shift
(255 → 15 at the 7→3 defaults, from < to rejected). K21 is the
deterministic world serializer with a pinned canonical encoding
shared with K22. K22 is the 5-stage defensive restore; the
serializer/restore digest mismatch is asserted explicitly via the
legacy vector-print encoding, and the corrected stage 4 makes the
dump→restore round-trip verify. K23 is the explicit machine state
(well-formed? kept exactly — the initial state is not well-formed).
K24 is the mutation journal gate. K25 is the opcode whitelist with
the original's always-[] accumulation bug fixed (31 opcodes, not
the audit's 30 — the source lists 31). K26 is deterministic replay +
rollback, preserving the full world on rollback (the original
dropped all but two keys) and keeping the original's strict `<`
log filter with its off-by-one flagged.

New Janet gotchas from this batch: keyword-first calls
`(:key ds)` return nil — use struct-first `(ds :key)` or `get`;
`(< (int/s64 0) 1)` is false and int/s64 cannot index a tuple —
coerce jump targets to plain ints; no `assoc`, `update` refuses
structs, `merge` returns a table — use the struct-splice idiom;
`(string :kw)` drops the colon; `number?`/`int?` exclude int/s64;
Janet `div` floors, so the VM uses truncating `quot-trunc`.

## K27–K30 — native/bridge, proof certificates, JIT ledger

The 8-point mutation gate is implemented in Janet (packing
rewritten from the 64-byte layout comment; the original's
packing loop is garbled); Blake3/Ed25519 are injected native
interfaces with known-vector stub tests. The WASM bridge keeps
the ready-guard, marshalling, error-code tables, and the
four-step compile-with-proof pipeline (cert, Blake3, Ed25519;
"compiled" only when all three validate). K29 fixes
`extract-required-ops` to read op maps and strips NUL padding
from the cert backend string; K30 fixes the signing
serialization to a real 160-byte buffer, uses a safe monotonic
event-id counter, hashes with the repo's own `worm_sha256`
module, and hand-writes the JSONL codec (no `json` module in
this build).

## K31–K34 — LTMS, three implementations consolidated

Each kernel is one Janet implementation with three thin adapters
(CLJS/Haskell/Prolog calling conventions), and the tests prove all
three agree on shared vectors: conflict order (priority desc,
confidence desc, stable ties via explicit index); decay
`Conf(0)·exp(−0.0001·age)` pinned to milliseconds with negative
ages clamped; subsumption closure from the Haskell version (the
CLJS transducer form is broken; Prolog `is_a/2` is direct lookup
only); rule-limit cap 80, complexity count/80, refactor flag >70%,
with one error core behind the three original error surfaces.

## K35–K38 — runtime dispatch and utilities

REPL dispatch translates the 17-command table (the audit says 18;
the source lists 17), the three-way routing, and history rules
(commands recorded, EmojiScript/bare Lisp not); evaluation is
injected. MCP dispatch keeps both result shapes and both
registries separate (same tool names, different schemas), with a
zod-equivalent schema validator (defaults, type checks,
unknown-key stripping) and the Solarium catch-all error
convention. UUID v4 is real RFC 4122 from injected random bytes
(the snapkitty `Math.random` string is replaced, not ported). The
emoji benchmark keeps the last execution result, guards the
total=0 division, and rejects non-positive iterations.

## K39–K50 — orchestrator / governance kernels

K39 is the canonical gravity formula `(lines × dep_fan_out ×
recursion_depth) / total_lines` with the crawler's zero-total
guard, clamp + 4-decimal formatting, and the 0.6/0.3 status
thresholds; the injector 0.2-sum and dashboard size/1000 variants
are kept as separate, explicitly divergent functions. K40 is djb2
with explicit 32-bit masking and UTF-16 code-unit decoding
(surrogate pairs for astral characters), verified against a Node
oracle. K41 is the ledger seal/verify logic (governance djb2 +
SHA-256 event seal, BOB arena seal, benevolent-worm audit) with a
genuine recomputing verifier — the original `verifyChain` stub is
not ported — and an explicit ordered-pairs JSON encoder, since
Janet has no insertion order; the BOB/audit genesis-prev
disagreement (64 zeros vs `ARENA_GENESIS`) is a parameter, not
silently resolved. K42 is the Forth VM with the `over` bug fixed
(`[x y x]`, not `[x y x y]`), bounds-checked `:`/`."` parsing,
explicit IF/ELSE/THEN rejection, and a 100-deep word-expansion
bound. K43 is one S-expression parser with explicit
unbalanced-paren errors, Haskell (atoms-as-strings) and JS
(coerced) modes, and equivalence vs K16 proven on shared vectors.
K44 is the V1–V8 validator with the stricter semantics
(exact-match V8, real `now` for V6, real seal-coverage V7) plus
the Haskell smart constructors and the strict short-circuit entry
point. K45 is the pure RFC 6455 codec (real pure-Janet SHA-1
handshake accept, both RFC vectors) with the pipelined-frame
remainder-discard bug fixed via consumed counts. K46 is the
orchestrator's EmojiScript VM from its own source — separate-token
`🔢` + digits, doubles, floored division — with equivalence vs K19
proven on shared vectors and the differences (tokenization, div
floor vs trunc, underflow, unknown-token handling) demonstrated;
the shipped default example compiles to [Add, Ret], measured,
correcting the audit's "zero instructions". K47 keeps Ed25519
behind an injected native interface with a stub-signer test
double, real SHA-256, the exact watermark block/comment styles,
skip rules, and a new `verify-mark` (the original never persisted
a verifiable signature); no key-file I/O and no receipt POST. K48
is the corrected drift kernel — timestamp-free snapshot hashing
and direct stored-vs-current hash comparison, with the original's
ts false-positive and hash-of-hash shape kept as documented
comparison functions. K49 translates the Prolog rules to Janet
data/functions, delegates classification to K39 (agreement proven
on shared vectors), and keeps the Tau-Prolog query shapes behind
an injected engine. K50 is pure aggregation over caller-supplied
file/git data (no shell-outs, no FS): canonical `wc -l` line
counting with the split-method +1 discrepancy measured,
symlink-cycle protection via `:real-path` dedup, deterministic
ranking, and the full metrics object including the headline.

New Janet gotchas from this batch: `buffer` stringifies number
arguments — byte literals go through `buffer/push-byte`;
`sorted-by` takes the key function first; `math/floor` rejects
int/s64 (use truncation for JS ToInt32); `merge` drops nil values;
`=` is type-strict across int/s64 and plain int (normalize in
equivalence tests); `break` works as a function-level early
return.

## K51–K62 — Rust Lisp machine + relational engine

K51–K58 translate the Rust Lisp machine (`backend/lisp-rs/`)
from source as read — the crate was never compiled on this host
(no cargo/rustc), and no Rust verification is claimed. K51 is the
tree-walking evaluator (special forms, builtins 0–14, truncating
i64 division, cons identity); K52 translates only the live
`parse_and_alloc` path and documents the dead broken `parse()`
path with exact evidence; K53 is the mark-and-sweep heap; K54 the
tagged word model and env store; K55 the world dump/vault/
checkpoint chain (seal fixed to cover full snapshot content,
unlike the Rust stats-only seal); K56/K57 the FORGE registry and
generation engine. K58 is the HolyC mini-interpreter with its
rfind operator precedence kept verbatim (`10-2*3` = 4).

K59 consolidates the two near-identical miniKanren cores
(`relational-refinement-engine.mjs`, `evalo.mjs`) into one eager
evaluator with no occurs check (as written in both sources) and
the LH refinements, mutation passes, `synthesize-and-verify`,
`synthesize`, `find-quines`, and `seal-result`. K60 ports
`processTag` (self-correction, `compileForward` /
`compileBackward`, proof certificates) and the six-phase pipeline
(`runPipeline`) plus the EmojiScript stack VM;
`compileForward("(+ 1 2)")` emits prefix order and executes to 2,
not 3, and the `"ed25519:"` signature is a labelled fake, never
genuine. K61 ports the tree-invert demo faithfully, including the
fact that `resolve-hole` with the source's identical candidates
never satisfies (the SUCCESS comes from `main()`'s hand-computed
passes). K62 ports the Ruby TRS/φ orchestrator (WORM seal chain,
Clojure/APL stages, axiom stage, Stage 4) with the computed TRS
388.985128 asserted against the canon, the `python3
axiom_kernel.py` call dropped, and the axiom sorry-count text
scan never presented as verification. Equivalence is demonstrated
vs K1 (K51), K16 (K52), K21/K22 (K55), K19 (K60), and K2 (K62,
round6 values).

## K63–K67, K71–K75

K63 is the JIT HTTP gateway as a pure router (method, pathname,
parsed body) with the seal step injected; the verify stub fails
closed (valid:false, never valid:true for an unverified claim)
and the fallback receipt keeps its "blake3:" label only as a
byte-identical receipt. K64 is the GitLab WORM chain with the
data overwrite fixed (seal fields last), the restart fork fixed
(restore resumes from the last entry), and a new verify-chain
over linkage + hash recomputation. K65 is the webhook classifier,
the five ROBOB prompts (asserted verbatim), the Abzu signature
(first 16 hex of SHA-256, pinned), the GitLab comment formatter
(verdict emoji, 800/600/1000 slices), and the webhook entry;
verify-token is fixed to return false on length mismatch instead
of throwing. K66 is the JS Lisp evaluator with plain JS values,
proven equivalent to K1 on ten shared vectors, with the
divergences (/ → 0, define returns the name, bare symbols
self-evaluate, no lambdas) asserted explicitly. K67 is the REPL
loop over an injected evaluator (seal!/stats/quit, history on Ok
only, exit checkpoint). K71 is the five REFINEMENTS predicates
plus the self-correction loop, with unknown types failing closed
and sealed tags never auto-patched. K72 translates the
LiquidHaskell spec's executable content (slen, isWellFormed,
containsNoHoles, lookupo, fromLst, evalo, synthesizeAndVerify)
exactly as written, including the App-case spec bugs, with the
`trivial` theorems as runtime checks, not proofs. K73 is the
machine-client handshake over K66 (handshake/seal/batchEval/
snapshot/runSexpHandshake). K74 is the four semantic passes with
the exact thresholds and the no-short-circuit sealing of DENIED
payloads. K75 is the SGML encoder plus the structural/hedge check
with the CID label fixed to sha256:.

New Janet gotchas from this batch: `=` on mutable arrays is
identity-based — use `deep=` for value comparison (and match
array vs tuple in expectations); `string/replace` takes
(pattern, replacement, string); structs drop nil-valued keys
(matching JS `undefined`, not `null`, in JSON); `slice` on an
array returns a tuple, `array/slice` returns an array.

## K76–K87 — Bifrost policy, SoulVM, and Silverback memory

Twelve kernels closing the Bifrost/SoulVM/Silverback arc. K76
translates the Bifrost policy three times (Lean `decide` as
canonical, the Rust stub as a separate `rust-decide` adapter,
Prolog trust/gas/INV-1..INV-5 as predicates) and proves the three
agree on shared vectors — including proving where the Rust stub
diverges from Lean. K77 rebuilds the audit chain (SHA-256 CIDs via
the repo's own `worm_sha256`, Ed25519 as an injected signer,
in-memory DAG/WORM stores, all four verify layers with the Rust
error strings). K78 reproduces the JIT compile policy failing
closed on missing trust (no 128 default) with the real 1,000,000
gas default. K79 hydrates context with injected time and the exact
non-object `:custom` freshen rule. K80 compiles EmojiScript/
PoetCode/Scratch to a shared SoulFunc model, proves K19 agreement,
and proves the 🤝 divergence (AND here, MODULO in K60). K81
composes K51–K58 into one LispMachine (eval, checkpoint, restore,
GC) with the forge and HolyC subsystems attached and exercised
end-to-end. K82/K86 model the buddy allocator and Immix heap over
Janet byte arrays, proving split/coalesce and live-survival. K83
runs soul agents and the message bus synchronously with the
Sprint-3 arity gate and proper `[:err …]` broadcast values. K84
narrates with the seven exact format strings. K85 is a full
40-variant SoulVM interpreter (the correctness reference), a
native-interface JIT with the translator's exact error surface,
bridge derivations (SoulIR CID, `:native` wasm proxy, 10/
instruction gas, 17-byte cap encoding), and genesis sealing
`[:genesis :jit-compile :cap-transfer]` with chain-height 2. K87
is the capability system (rights ints, CNode/CSpace, exact Rust
error strings).

Run each test from its own directory, e.g.
`cd kernels/constraints && janet test-bifrost-policy.janet`.
Total for this batch: 620 checks, all green.

## K103–K111 — DSSSL synthesis, receipts, partition numbers

K103 is the SGML grove parser: a single recursive-descent parser
replacing the three originals. Nodes are tables `{:gi :data
:children :attrs}`; GI uppercased, text concatenated/trimmed into
`:data`, self-closing tags handled, HOLE is EMPTY. Fixes vs
originals: closing-tag names validated, missing `>` errors (no
`pos=0` non-termination risk), EOF-inside-element errors,
1,000,000-char input cap.

K104 is the miniKanren unification core. One `_`-prefix variable
convention; immutable struct env (functional copy-on-bind, no stray
bindings across conde branches); `deref` with explicit visited
set; occurs check PRESENT — the real difference from K59 (which
has none as written): K59 `unify("_.1", ["_.1"])` binds cyclically,
K104 returns nil. `reify` added; `:append-rec` goals handled via
`append-goal` with a shared fresh-var counter.

K105 is the DSSSL synthesis kernel. UNBOUND is nil (never a
sentinel); evaluates the root EXPR, not the GROVE node (fixed.dsl
divergence); hole-var/target parameterised (defaults `?x`,
`[1 2 3 4 5]`, 20); unknown op → 0, div-by-zero → nil; worm seal
is full 64-hex SHA-256. Verified exact output SGML for the shipped
input (`(?x + 4) * 4 = 20`, `?x=1`).

K106 is the DSSSL rule evaluator. `eval-rule` over S-exprs with
explicit env table; `process-children` returns children only (JS
leaks `:attr` pairs); `let*` truly sequential; Janet truthiness
for `if` (0 truthy); Phase 2 mapping follows the FIXED variant.
Phase 2→3 flow tested end-to-end (K103 parse →
process-refinement-tree → K104 unify).

K107 is append synthesis + structural validation. The "pseudo-Z3"
is NOT Z3: the original checks only a hardcoded flag plus one
structural peek and never executes candidate code. Ported the
intended kernel: real recursive `append-lists` + example-based
structural validator. Finding: candidate_2 ("Correct Append",
recorded as successful/SAT in the repo's receipt) does NOT
implement append when executed — under the only consistent
relational reading of 4-arg cons it holds only when y is empty.
The driver therefore finds no success with the two shipped
candidates; a corrected candidate fixture (in the test file, not
the module) validates and is selected.

K108 is receipt signing + Lean certificate generation. Hashes are
SHA-256 via the repo's own `worm_sha256`, correctly labelled (the
original's `blake3Hash` is SHA3-256 mislabelled as BLAKE3);
Ed25519 is an injected native interface (test uses a deterministic
stub signer, labelled as a test double); timestamp excluded from
hashed receipt content; Lean certificate template byte-faithful to
the source generator including its defects (ill-typed theorem
statement, "Z3" labels kept). `generate-lean4-certificate` with
the source's claimed inputs is byte-identical to committed
`dsssl-synthesis/lean/append_certificate.lean` (1374 bytes).

K109 is receipt verification. Independent checker returning
per-check results instead of exiting; verifies signature,
receipt-content hash, Lean certificate hash, plus ast-hash and
code-hash recomputation from candidate sources (new checks the
original never did); missing inputs are error values, not throws;
signature check requires the signed message to equal the claimed
receipt-content hash.

K110 is the partition-number ASP recurrence. Euler pentagonal
recurrence by dynamic programming (int/s64). Finding: the `.lp`'s
negative-k sign rule is inverted — under it p(2)=0, p(3)=−1; the
module uses the correct signs and keeps the `.lp` rule only to
demonstrate the defect. Computed: p(0..10)=1,1,2,3,5,7,11,15,22,30,
42; p(50)=204226; p(100)=190569292. Verification enforced against
the known table (no vacuous pass).

K111 is the Lean proof synthesizer. Generates Lean 4 sketch TEXT
from a K110 trace (no Clingo JSON input; `parse-atom` splits on the
first `(`). Audit correction: the audit's claim that `atom[18:-1]`
drops all `term_contribution` atoms is wrong — the prefix is 18
chars and the slice is correct; the real drops are
`derivation_step` and invalid-JSON-continue. Fixes: recurrence
statement keeps the sign as ℤ (no `.natAbs`), guards the sum to
g_k ≤ n; `derivation_step` atoms emitted as trace comments. Every
non-base step is `sorry` — a sketch, never presented as verified
proof; output asserted byte-exact for n=0..3.

## K88–K102 — Native crypto: BLAKE3, Ed25519, mutation gates, proof certs, EmojiScript, bindings

K88 is a full pure-Janet BLAKE3 verified against the official test
vectors (the coordinator's brief supplied a wrong "abc" vector in
bytes 16–31; the repo's own WASM artifact run under node confirms
the true value `6437b3ac…c6cd5bd9d85`, which the tests assert). K92
is pure-Janet Ed25519 (radix-2²⁶ field, extended twisted-Edwards
points, SHA-512) verified against RFC 8032 vectors 2–3 plus an
openssl vector; the original rejects empty messages, so RFC test 1
returns error 2. K90/K93 keep the NASM stubs only as documented
models and verify really; K91/K94 keep the prod shapes and prove
input immutability (K94's `crypto_sign_open` overwrites the
caller's buffer in the original). K95 implements the lib.rs shape
(message discarded) including the gate-7/8 gaps; K96 marks checks
4–7 UNIMPLEMENTED-IN-ORIGINAL; K98 records the exact message-text
difference between the two Rust files. K99 translates the real IR
(including the `iconst 42` placeholder and the silent no-op arms);
K100 is EXCLUDED-STUB — all three codegen entry points return
`Ok(vec![])` (verified in source: `cranelift-backend.rs:224-228`,
`:239-243`, `:254-258`). K101 models the once-only panic-hook
install; K102 keeps the real load/dispatch logic and dispatches to
K88/K92/K96, with the constant-1 stub bodies isolated as loadable
stub symbols.

## K112–K115, K118–K122, K124 — Final batch: step dispatch, worlds, proof certs, SoulVM, ONNX, remaining runtime

K112 is the step dispatch + run loop; equivalence vs K1/K51/K81 on
shared cons/car/cdr vectors (values 101/102/103 avoid the oid/int
collision); `(+ 1 2)` = 3 in K1/K51/K81 vs no arithmetic opcode here.
D17: return/restore resumes the caller's code via K114's optional
`:code` slot (a real bug found by the tests). K113 is the mutation
gate + journal; equivalence vs K24 (events pass its
gate/journal-append) and K26 (3-event journal replays to gen 3;
rollback to 2 keeps only the gen-1 event). K114 builds, validates,
and allocates worlds (25 value kinds, 31 opcodes); its relationship
to K23 (fresh state not well-formed until pc moves or status halts)
and K55 (generation/tick agreement) is demonstrated. K115 is the
canonical 10-section dump (64-byte header + 80-byte section table)
with defensive restore and real SHA-256 digests; equivalence vs
K21/K22 proven on shared sections, differences asserted not hidden
(10 vs 9 sections, bytes vs struct value, real S3/S5 vs K21's
passthroughs, digests over different encodings). K118 is the
157-byte Lean proof-cert codec, LE u32s, exact layout + round-trip,
pure-Janet base64, real Ed25519 via K92 (RFC 8032 vector 2);
theorem-ID masks overlap (covering T01 also "covers" T03/T05/T09/T11
by the mask test); differences vs K98 demonstrated (wasm32 allowed
by K98, not by Lean; theorem-id 999 valid per Lean, invalid per
K98). K119 is the PL/I validators + invariant checkers: 25 tests
(the file claims 23), 17 checkers (the file claims 20; 14 return
`:deferred`, only I01/I06/I12 really pass); kind 17 is neither
primitive nor composite; `MAX_OBJECT_ID + 1` is an overflow literal.
K121 is the SoulVM / sovereign-runtime evaluator: full 15-opcode
SoulVM (the original implements 9; JUMP/JIF/CAP/CALL/ALLOC/LOAD
throw "Unknown opcode", STORE has no emoji mapping), traps instead
of throws/silent-NaN, SP = stack length (the original leaves SP at
0), real K88 BLAKE3 + K92 Ed25519 (no NOT_READY — the WASM path
`../wasm/skclisp_crypto_wasm.js` does not exist in the repo), 12
builtins with `if` NOT special (throws "Unknown function: if"),
10-entry expand table (not 9). Equivalence vs K19 measured
(correcting the audit): arithmetic agrees; K19's JumpIf jumps for
every plain-int condition while K121's JIF only fires when
false-ish (condition 5: K19 → 7, K121 → 99; agreement on 0); K19
Call/Alloc error, K121 implements them. K120 is the Clojure →
EmojiScript compiler (`bin/clojure-to-bytecode.mjs` verified by diff
to carry the identical compiler); labels resolved to indices in a
second pass (the original leaves `__label_N` strings and never
returns the labels map); `(/ 8 2)` fails in the original
("Unexpected character: /") and `(- 10 3)` compiles to three PUSHes
with a NaN constant and no SUB — both verified by running the
original under node; only `+ * and or if` are reachable specials;
maps compile to nothing; the CLI is folded in as `cli-run` over
injected read/write fns. K122 is the ONNX bridge composing K7/K8/K9:
real mean-pool (the original's `meanPool` takes the first 384
values — a misnomer); token-level session (K8's is text-level);
18-entry vocabulary (not 19); the `hashCode` + LCG fallback ported
exactly, first-5 LCG values and PRECOMPUTED vectors checked against
values measured from the original under node; `generate-embedding`
returns `{:vector :provider}` so the silent fallback is observable.
K124 is the remaining runtime: WASM crypto glue dispatching to
K88/K92/K98 plus the 8-gate mutation validator (a fresh port — K96
is a different gate; gate 7 does not check source==native, gate 8
checks only source for all-zeros); the demo driver branching on the
oracle — executed finding: the demo's own machinery rejects its own
answer (fill-hole on `["?body"]` returns nil; z3-check rejects all
three synth candidates), so the default sequence ends
`:oracle-rejected`; the sealed path runs via an injected stub
z3-check (seal = SHA-256 of the claim JSON, deterministic — no
`Date.now()`; the demo's "blake3" is SHA-256 mislabelled). Fontana:
16-entry dictionary + 8 FFI rules as data, decode/render ported
exactly. The S-expr parser is ported exactly (space-only skipping,
unbalanced `(` returns items-so-far, bare `)` parses as `""`,
`Number()` coercion). The legacy evaluator is DELETED per audit
point 13 — not implemented; evidence in `legacy-evaluator-note`
(pure ops duplicate K121's builtins; `trust-score`/
`woz-vault-count`/`seal-state` call undefined
`WozVault.readAuditLog()`).

Sources for K120/K121/K122/K124 were read from
`preserved/original-bridge` (the working-tree `docs/js/` and
`native/` were removed by the parent mid-batch); nothing was
re-created outside `kernels/`.
