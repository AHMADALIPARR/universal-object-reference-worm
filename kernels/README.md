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
