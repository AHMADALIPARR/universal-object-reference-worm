<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Zeta Mirror — Forensic Audit: Computational Kernels

## Scope and method

Every computational kernel found in the 999 original files, in any language or directory: tensor/matrix ops, numerical/algebraic kernels, crypto primitives, symbolic computation, polynomial arithmetic, graph traversal/transformations, attention mechanisms, quantization/dequantization, memory allocation/buffer ops, parallel/concurrent computation, SIMD/vectorized ops, GPU/accelerator kernels, parsing/IR transformations, runtime/VM ops, optimization/scheduling, constraint-solving, serialization/binary encoding. Each kernel entry gives all 13 points: (1) input/output contracts, (2) mathematical definition, (3) preconditions/postconditions, (4) mutation/side effects, (5) numerical representation, (6) overflow/precision behavior, (7) memory ownership/layout, (8) dependencies and call sites, (9) error handling, (10) termination conditions, (11) computational complexity, (12) existing verification evidence, (13) Janet integration strategy. No Janet code is written here. Hardware-specific kernels are noted for real minimal native interfaces; Janet is not claimed to reproduce hardware instructions. Optimized native kernels are not replaced with slower interpreted implementations without measuring and documenting the consequences — no such replacement is made in this audit.

Kernel counts by reader scope: A (src/clojure) 38, B (orchestrator/governance) 12, C2 (backend) 37, D (native) 15, E2 (formalizations) 22 — total 124 original kernels. Additive kernels (23) are in the appendix and are not counted in the 124.

## Original kernels (K1–K124)

### K1 — K-01. Lisp machine evaluator (clojure/ahmad_lisp_machine.clj: evaluate/parse/tokenize) (reader A)
1. Contracts: in: source string + machine map `{:symtab :heap :env :tick :agent :vault}` + frame id; out: tagged word map `{:tag :int/:bool/:nil/:sym/:cons …}`. `machine-eval!` increments `:tick` then parses+evaluates in frame 0.
2. Math: integer arithmetic only: `+` = n-ary sum, `-` = left fold (`(- a r…)`), `*` = n-ary product over evaluated arg `:val`s; `cons/car/cdr/list/quote` are structural.
3. Pre/post: pre — input is a single S-expression string; symbols must be bound or evaluation throws "Unbound: …"; unknown function name throws "Unknown: …". Post — pure value, no mutation except tick increment and symbol interning (new symbols added to symtab).
4. Mutation/side effects: `intern!` mutates symtab atom; `swap!` on `:tick`; heap is allocated but never used by `evaluate` (`halloc!`/`hget` are dead as read).
5. Numbers: JVM `long` via `Long/parseLong`, regex `-?\d+`; Clojure `+`/`*` are exact on longs until overflow (no checked arithmetic).
6. Overflow/precision: long overflow wraps silently in Clojure (unchecked `+`/`*` on longs); `reduce +` on empty args returns 0; `-` with a single arg returns that arg (reduce with no rest); no float path.
7. Memory: heap = atom `{:cells [] :free [] :n 0}` with freelist reuse; env = atom of frame maps with `:parent` chains; words are immutable maps, cons cells are maps (no pointer sharing).
8. Deps/call sites: `clojure.string`; called by `machine-eval!`, `run-repl`. No callers in scope besides the REPL.
9. Errors: `ex-info` "Unbound: …" / "Unknown: …"; `Long/parseLong` throws `NumberFormatException` only if regex passes but parse fails (practically unreachable); `parse` on unbalanced input: `lst` recurses on `nil` peek → `(adv)` returns nil → `expr` cond falls to symbol branch with `nil` name (read behavior, not an error).
10. Termination: parser recursion depth = nesting depth; evaluator recursion depth = expression depth; no fuel limit — deeply nested input can stack-overflow.
11. Complexity: tokenize O(n); parse O(tokens); evaluate O(nodes × env-chain length) for symbol lookup (linear parent-chain walk).
12. Verification: no tests in scope cover this file; header comment claims equivalence with a Rust canonical source not in scope.
13. Janet strategy: translate directly to Janet — tagged structs/tables, a recursive evaluator with an explicit environment chain; add a depth/fuel guard and checked integer arithmetic; the heap/freelist is dead code in the evaluator path and can be dropped or kept as a separate allocator kernel.

### K2 — K-02. Fibonacci φ-power / TRS exact arithmetic (clojure/sovereign/resonance.clj) (reader A)
1. Contracts: in: integer n/d, bias vectors (8 floats), depths `[0 1 2 3 4 5 5 6]`; out: `{:phi-coef A :const B}` representing Aφ+B ∈ Q(√5), plus float evaluations and a printed report.
2. Math: φ²=φ+1 ⇒ φⁿ = F(n)·φ + F(n−1) with F the Fibonacci sequence; `symbol-sum-exact` = Σ bias[i]·φ^(depth[i]+1); TRS = Σ over 4 symbols; σ(Aφ+B) = A·(−1/φ)+B; norm N = (Aφ+B)(Aφ̂+B) ∈ Q.
3. Pre/post: pre — n ≥ 0 (`fib` loops k from 0; `(dec n)` for n=0 gives F(−1) via loop that never terminates — `fib` with n<0 loops forever since k never equals a negative n); bias vectors must have 8 entries (zip stops at the shorter). Post — exact integer coefficients; float evaluation via φ≈1.618033988749895.
4. Mutation/side effects: none (pure fns); `report` prints to stdout and returns `trs`.
5. Numbers: exact integers for coefficients (JVM longs via `fib` loop); floats for `phi-weight-num`, `galois-conjugate`, `trs-norm`, `evaluate` (double arithmetic).
6. Overflow/precision: `fib` uses unchecked long addition — overflows past F(92); float path has normal double rounding; the printed `"TRS canon = 388.985128"` is a literal, not computed, so it can disagree with the computed value.
7. Memory: small immutable maps/vectors; no allocation concerns.
8. Deps/call sites: `sicmutils.env` (`literal-number` for `PHI` — `PHI` itself is never used in any computation as read), `sicmutils.expression` (required, unused); called by `sovereign.core/-main`.
9. Errors: none raised; negative n hangs (see 3).
10. Termination: `fib` terminates iff n ≥ 0; all reductions terminate (finite 8×4 data).
11. Complexity: `fib` O(n) per call; `phi-power-exact` calls `fib` twice; total work O(Σ depths) ≈ trivial.
12. Verification: no tests in scope; the hard-coded canon line is unverified against the computed TRS.
13. Janet strategy: translate directly — iterative Fibonacci with Janet integers (bignum not needed at this scale; guard n ≥ 0), float evaluation in doubles; drop the unused sicmutils literal; either compute the canon value or carry the literal as a documented constant, not as a computed claim.

### K3 — K-03. Paragraph-aware text chunker with overlap (src/doomsun/solarium/chunking.cljs: chunk-text) (reader A)
1. Contracts: in: config map `{:chunk-max-chars (1600) :chunk-overlap (200)}` + text string; out: vector of chunk strings.
2. Math: chunking is a greedy bin-packing over paragraphs: accumulate while `count(combined) ≤ max`; carry = last `overlap` chars of the finalized chunk; sentence fallback splits on `(?<=[.!?])\s+`.
3. Pre/post: pre — text is a string; max > overlap assumed (not checked). Post — chunks are trimmed; if `count(text) ≤ max`, result is `[text]` untrimmed; every paragraph's characters appear in at least one chunk except overlap regions repeat.
4. Mutation/side effects: none (pure).
5. Numbers: character counts are JS string lengths (UTF-16 code units, not grapheme/code-point counts).
6. Overflow/precision: `subs` indices clamped with `max 0`; a single sentence longer than max is force-included whole, so the max is a soft bound; `carry-start` uses the last sub-chunk, so overlap after a sentence-split paragraph comes from that sub-chunk only.
7. Memory: intermediate paragraph/sentence vectors; output vector of strings; overlap duplicates up to `overlap` chars per boundary.
8. Deps/call sites: `clojure.string`; called by `tools/documents.cljs` store/update and (via prefix fns) by search; tested by `test/doomsun/solarium/chunking_test.cljs`.
9. Errors: none raised; empty text → `[""]`? — `split-paragraphs` removes blanks, loop over empty paras returns `chunks` = `[]` unless text ≤ max, in which case `[text]`; empty string returns `[""]` via the short path.
10. Termination: loops consume one paragraph or one sentence per iteration; terminates.
11. Complexity: O(n) in text length for the paragraph pass; sentence pass O(sentences × chunk length) worst case due to repeated `count`/`str` concatenation.
12. Verification: 6 cljs.test deftests (chunk counts, prefix strings); overlap content itself is never asserted.
13. Janet strategy: translate directly; use Janet string functions with byte-length awareness (note UTF-16 vs UTF-8 length difference for non-ASCII text) and preserve the soft-max sentence behavior.

### K4 — K-04. Chunk overlap dedup / longest suffix-prefix join (views/documents.cljs + views/random.cljs: find-overlap/deduplicate-chunks) (reader A)
1. Contracts: in: vector of chunk strings (ordered by chunk_index); out: single joined string with maximal overlaps removed.
2. Math: for adjacent chunks a,b, find largest L ≤ min(|a|,|b|) with suffix_L(a) = prefix_L(b); join = a + b[L:]. Two independent implementations (documents.cljs named `find-overlap`, random.cljs inline loop) with identical logic.
3. Pre/post: pre — chunks ordered; 0 chunks → `deduplicate-chunks` returns `nil` in documents.cljs (`(first chunks)` of empty) vs random.cljs same; 1 chunk → that chunk. Post — joined string; overlap removal is exact-match only.
4. Mutation/side effects: none (pure).
5. Numbers: character indices in UTF-16 code units.
6. Overflow/precision: exact string equality; no numeric issues.
7. Memory: builds progressively larger strings; O(total length) output.
8. Deps/call sites: `clojure.string`; called by `detail-page` and `random-doc-fragment`.
9. Errors: none raised; `subs` on mismatched lengths guarded by `max-check`.
10. Termination: inner loop decrements L to 0; outer loop consumes one chunk per step.
11. Complexity: O(k × L²) worst case (each L trial does two `subs` + string compare); k = chunk count, L = overlap length.
12. Verification: no dedicated tests in scope.
13. Janet strategy: consolidate the two copies into one Janet function; keep the naive algorithm or replace with a KMP-style overlap search only if profiling warrants it — semantics (largest exact overlap) must be preserved.

### K5 — K-05. SHA-1 deterministic UUID-v5-style IDs (src/doomsun/solarium/util.cljs: uuid-v5) (reader A)
1. Contracts: in: doc-id string + chunk-index integer; out: UUID-formatted string `8-4-4-4-12` with version nibble `5`.
2. Math: SHA-1(`"doc-id:chunk-index"`) hex; layout takes hex chars [0:8], [8:12], `5`+[13:16], [16:20], [20:32].
3. Pre/post: pre — any strings/numbers (stringified). Post — deterministic: same inputs → same id; not RFC 4122 v5 (no namespace, no variant bits, version nibble forced).
4. Mutation/side effects: none.
5. Numbers: SHA-1 digest, 160-bit, hex-encoded.
6. Overflow/precision: n/a (hash).
7. Memory: one hash object per call; trivial.
8. Deps/call sites: Node `crypto`; called by `tools/documents.cljs` store/update for point ids.
9. Errors: none raised (hash of any string succeeds).
10. Termination: always terminates.
11. Complexity: O(len(input)) SHA-1.
12. Verification: no tests in scope.
13. Janet strategy: translate directly using Janet's SHA-1 (or a native SHA-1) with the exact input string and substring layout; document the non-RFC-4122 status.

### K6 — K-06. SHA-256 digest helpers (dump/serializer.cljs, dump/restore.cljs stage-4, mcp/util.cljs: sha256) (reader A)
1. Contracts: in: string/Buffer payload (+ expected hex digest for verify); out: hex digest string / boolean.
2. Math: SHA-256 as provided by Node `crypto`.
3. Pre/post: pre — payload is a string (serializer hashes `(str s1…s9)`; restore hashes `(str sections)` where sections is parsed JSON); post — lowercase hex.
4. Mutation/side effects: none.
5. Numbers: 256-bit digest.
6. Overflow/precision: n/a.
7. Memory: transient hash objects.
8. Deps/call sites: Node `crypto`; serializer `dump`, restore `stage-4-verify-integrity`, mcp `verify-model-sha256` (embedding.cljs, never called).
9. Errors: `restore` stage 4 throws `ex-info` "Stage 4: Digest mismatch" on inequality; serializer never fails.
10. Termination: always.
11. Complexity: O(payload bytes).
12. Verification: no tests in scope; serializer/restore round-trip is broken as written (different payload encodings — see header findings).
13. Janet strategy: translate using Janet's built-in SHA-256; the critical work is pinning the exact payload encoding (stringification) before translating, since dump and restore currently disagree.

### K7 — K-07. Embedding invocation: mean-pool + L2-normalize, 768-dim fp32 (embedding/pipeline.cljs + model.cljs) (reader A)
1. Contracts: in: config (model name) + text(s); out: 768-dim float vector(s) (normalized).
2. Math: transformer feature extraction with mean pooling over token embeddings and L2 normalization (options `{:pooling "mean" :normalize true}` passed to the HF pipeline; the math itself runs inside `@huggingface/transformers`).
3. Pre/post: pre — model cached after first load (`pipeline-atom`); texts are strings. Post — one 768-float vector per input text, unit-norm (per the normalize option).
4. Mutation/side effects: lazy singleton load mutates `pipeline-atom`; model download/cache on first call (remote unless cached).
5. Numbers: fp32 dtype requested; output converted via `.tolist` to JS numbers (doubles).
6. Overflow/precision: fp32 model compute; JS doubles on return; normalization makes cosine similarity = dot product.
7. Memory: model weights in process memory; output vectors are plain JS arrays.
8. Deps/call sites: `@huggingface/transformers`, `promesa.core`; called by `tools/documents.cljs` and `tools/search.cljs`.
9. Errors: load/inference failures propagate as rejected promises; no local error mapping.
10. Termination: inference terminates per model; no timeout in scope.
11. Complexity: transformer forward pass (model-dependent); client-side cost is O(texts).
12. Verification: no tests in scope.
13. Janet strategy: retained as a native interface — Janet calls an embedding runtime (ONNX or HF) with the same contract (mean-pool, L2-normalize, 768-dim, fp32); do not attempt to reimplement the transformer in Janet.

### K8 — K-08. ONNX MiniLM embedding, 384-dim (src/snapkitty/lisp/knowledge/embedding.cljs: embed/load-model!) (reader A)
1. Contracts: in: text string; out: `last_hidden_state` as CLJS data (claimed 384-dim per the 384-dim Qdrant collection).
2. Math: ONNX Runtime inference on `all-MiniLM-L6-v2.onnx`, execution provider `"node"`; no pooling/normalization in scope — raw `last_hidden_state` is returned.
3. Pre/post: pre — model file `"onnx:all-MiniLM-L6-v2.onnx"` must exist; session cached in `model-cache`. Post — tensor output converted with `js->clj`.
4. Mutation/side effects: session cache mutation on first load.
5. Numbers: model dtype as stored in the ONNX file; output is a nested tensor (sequence × hidden), not a single vector — the "384-dim vector" claim in the collection schema does not match returning `last_hidden_state` as-is.
6. Overflow/precision: n/a beyond model numerics.
7. Memory: ONNX session + model weights in process.
8. Deps/call sites: `onnxruntime-node`, `node-fetch` (unused), `mcp.util/sha256` (unused); called by `knowledge/store.cljs` upsert/search.
9. Errors: inference errors propagate as rejected promises; `verify-model-sha256` exists but is never invoked, so a corrupt model is not detected.
10. Termination: inference terminates per runtime; no timeout.
11. Complexity: transformer forward pass.
12. Verification: no tests in scope.
13. Janet strategy: retained as a native interface with a corrected contract — tokenizer + mean-pool + fixed-dim output must be specified before any Janet-side use; the 384 vs 768 schema conflict with the Solarium side must be resolved first.

### K9 — K-09. Cosine vector search (Qdrant; points.cljs search / knowledge/qdrant.cljs search-points) (reader A)
1. Contracts: in: query vector (768-dim Solarium / 384-dim snapkitty side) + limit + optional filter; out: ranked points with `:score` (cosine similarity) and payloads.
2. Math: cosine similarity over stored vectors; Qdrant computes it server-side; client only passes the vector and reads scores.
3. Pre/post: pre — vector dimension must match the collection (768 Solarium, 384 snapkitty); post — results ranked by score desc (assumed; relied on by `tools/search.cljs` dedup).
4. Mutation/side effects: read-only (search); upsert/scroll/delete mutate the collection.
5. Numbers: float vectors; scores are doubles in [−1, 1] for cosine.
6. Overflow/precision: server-side; client formats scores with `.toFixed 3` for display.
7. Memory: result sets capped by limit (scroll caps 100/1000 in callers).
8. Deps/call sites: `fetch`/`node-fetch` + Qdrant REST; called by `tools/search.cljs`, views, `knowledge/store.cljs`.
9. Errors: non-ok HTTP throws `ex-info` with status/body (Solarium) or status only (snapkitty side).
10. Termination: HTTP request/response; no client timeout in scope.
11. Complexity: server-side ANN search; client O(results).
12. Verification: no tests in scope.
13. Janet strategy: retained — vector search stays in Qdrant; Janet needs only an HTTP client and the exact request/response shapes (vector size + distance per collection).

### K10 — K-10. Token-bucket rate limiter (src/snapkitty/lisp/knowledge/store.cljs: check-rate-limit!) (reader A)
1. Contracts: in: none (reads/writes `rate-limiter` atom); out: `true` or throws.
2. Math: tokens refill at 10/sec: `refilled = min(10, tokens + elapsed_s × 10)`; consume 1 per call; throw when `refilled < 1`.
3. Pre/post: pre — atom `{:capacity 10 :tokens 10 :last-refill now-ms}`. Post — tokens decremented, `:last-refill` set to now on success; unchanged on throw.
4. Mutation/side effects: mutates the global atom via `swap!`.
5. Numbers: float token counts (`elapsed/1000 × 10`); `dec` on floats.
6. Overflow/precision: float rounding only; no overflow path.
7. Memory: single atom.
8. Deps/call sites: none; called by `upsert!` only (search/delete are not rate-limited).
9. Errors: throws `ex-info` "Rate limit exceeded" `{:retry-after 0.1}`.
10. Termination: always.
11. Complexity: O(1).
12. Verification: no tests in scope.
13. Janet strategy: translate directly (atom → Janet table/ref with a clock); preserve capacity 10 / refill 10/s / retry-after 0.1.

### K11 — K-11. Search dedup + rank + snippet truncate (src/doomsun/solarium/tools/search.cljs: search-documents) (reader A)
1. Contracts: in: config + `{:query :limit (10)}`; out: `{:results [{:doc_id :title :tags :score :snippet}]}`.
2. Math: candidate set = top `3×limit` by cosine score; dedup keeps first occurrence per `doc_id` (relying on Qdrant's ranking); final sort by `:score` desc, take limit.
3. Pre/post: pre — query string. Post — at most `limit` results, one per doc, snippets ≤ 503 chars (500 + `"..."`).
4. Mutation/side effects: none (pure transform over fetched results).
5. Numbers: scores are doubles; snippet length counts UTF-16 units.
6. Overflow/precision: n/a.
7. Memory: holds up to `3×limit` points transiently.
8. Deps/call sites: `qdrant.points/search`, `embedding.pipeline/embed-single`, `chunking/prefix-query`; called by `server.cljs` search tool and `views/search.cljs`.
9. Errors: embed/search failures propagate as rejected promises.
10. Termination: terminates after one search round.
11. Complexity: O(3·limit log 3·limit) for the sort; dedup is O(candidates).
12. Verification: no tests in scope.
13. Janet strategy: translate directly (pure reduce/sort/take); embed + Qdrant calls stay retained interfaces.

### K12 — K-12. Tag frequency aggregation + set merge/remove (src/doomsun/solarium/tools/tags.cljs) (reader A)
1. Contracts: in: config (+ doc id + tags for mutations); out: `{:tags [{:tag :count}]}` sorted by count desc; tag/untag return `{:id :tags merged}`.
2. Math: frequency count over tags of up to 1000 chunk_index=0 points; merge = `distinct(concat(existing, new))`; remove = filter out a set.
3. Pre/post: pre — tags are strings. Post — counts are exact ints over the scanned window (not the whole collection when > 1000 docs); merged tag order = existing order then new tags in order.
4. Mutation/side effects: tag/untag write payloads to all chunks of a doc via Qdrant `set-payload!`.
5. Numbers: integer counts.
6. Overflow/precision: n/a.
7. Memory: one frequency map over the scan window.
8. Deps/call sites: `qdrant.points/scroll`, `set-payload!`; called by views + MCP tools.
9. Errors: Qdrant failures propagate; reading tags from an empty scroll yields `[]` via `get-in` default (tag on a nonexistent doc silently writes tags to zero points).
10. Termination: single scroll round.
11. Complexity: O(points × tags-per-doc).
12. Verification: no tests in scope.
13. Janet strategy: translate directly (frequency map + set ops); Qdrant calls retained.

### K13 — K-13. Analytics aggregation: date frequencies + chunk-size distribution (views/analytics.cljs: page) (reader A)
1. Contracts: in: config; out: hiccup page with three Vega-Lite specs + stats table.
2. Math: docs-by-date = `frequencies` of 10-char date prefixes of `:created_at` (chunk_index=0 points, ≤ 1000); chunk sizes = `count` of `:content` per point (≤ 1000 points); tag distribution from `list-tags`.
3. Pre/post: pre — Qdrant reachable. Post — bar-chart specs (date temporal, tag nominal sorted −y, size quantitative binned) + counts table.
4. Mutation/side effects: none (read-only).
5. Numbers: integer counts/sizes; dates are string prefixes, not parsed dates.
6. Overflow/precision: n/a; `(subs d 0 10)` throws if a `created_at` is shorter than 10 chars.
7. Memory: holds up to 2000 points transiently.
8. Deps/call sites: `qdrant.collections/collection-info`, `qdrant.points/scroll`, `tools.tags/list-tags`; Vega-Lite via CDN.
9. Errors: Qdrant failures propagate as rejected promises; malformed dates throw inside the `map`.
10. Termination: two scrolls + one tag aggregation.
11. Complexity: O(points).
12. Verification: no tests in scope.
13. Janet strategy: translate the aggregation (frequencies, counts) directly; chart rendering stays a retained CDN/Vega-Lite concern.

### K14 — K-14. Hiccup HTML renderer + escaping (src/doomsun/solarium/dashboard/html.cljs: render/escape-html) (reader A)
1. Contracts: in: hiccup form (nil/string/number/keyword/seq/vector/`RawHTML`); out: HTML string.
2. Math: none — tree walk with string concatenation; escaping replaces `& < > " '` in that order.
3. Pre/post: pre — first vector element must be a tag name (keyword/string); second element may be an attrs map. Post — void tags have no close tag; boolean true attrs render bare; false/nil attrs omitted; `RawHTML` is inserted unescaped.
4. Mutation/side effects: none (pure).
5. Numbers: n/a.
6. Overflow/precision: n/a; recursion depth = tree depth (deep trees can stack-overflow).
7. Memory: builds the full HTML string in memory.
8. Deps/call sites: `clojure.string`; called by routes, views, SSE broadcast; tested by `test/doomsun/solarium/dashboard/html_test.cljs` (10 exact-string tests).
9. Errors: non-vector/non-scalar forms fall through to `(escape-html (str form))`; a vector with a non-nameable first element throws on `(name …)`.
10. Termination: terminates for finite trees; cyclic data would loop (not constructible from normal hiccup).
11. Complexity: O(output length).
12. Verification: 10 exact-output cljs.test assertions.
13. Janet strategy: translate directly; the 10 exact-output tests port verbatim as conformance tests.

### K15 — K-15. SSE broadcast + polling (src/doomsun/solarium/dashboard/sse.cljs) (reader A)
1. Contracts: in: config + HTTP response objects; out: side effects (writes `event: morph` frames to registered clients).
2. Math: none; polling periods 60 s (overview) and 10 s (random).
3. Pre/post: pre — clients registered per channel (`:overview`, `:documents`, `:random`). Post — each broadcast writes one SSE frame per live client; dead clients are dropped on write failure or `"close"`.
4. Mutation/side effects: mutates the `clients` atom; performs I/O writes; `setInterval` timers run for process lifetime (never cleared).
5. Numbers: periods in ms (60000/10000).
6. Overflow/precision: n/a.
7. Memory: one response object per connected client, held in the atom until close/error.
8. Deps/call sites: `dashboard.http/respond-sse`, `dashboard.html/render`, views `overview`/`random`; wired by `dashboard/main.cljs` + routes.
9. Errors: broadcast write failures are caught and drop the client; poll failures are logged, not fatal.
10. Termination: polling loops run indefinitely by design.
11. Complexity: O(clients) per broadcast.
12. Verification: no tests in scope.
13. Janet strategy: retained pattern — Janet needs an event loop/fiber + HTTP-streaming equivalent; the channel model and `morph` event format are the portable contract.

### K16 — K-16. S-expression reader (src/snapkitty/lisp/bridge/reader.cljs + clojure/ahmad_lisp_machine.clj tokenize/parse) (reader A)
1. Contracts: in: Lisp source string (bridge: any code; machine: one form); out: Clojure data (bridge: list of forms; machine: tagged word tree).
2. Math: none — lexical scan + recursive descent; bridge wraps input as `"(" code ")"` then EDN-reads; machine splits on whitespace after spacing parens, classifies tokens (`nil`/`true`/`false`/int regex/symbol).
3. Pre/post: pre — text. Post — bridge returns a seq of forms; machine returns a word tree with interned symbols. Bridge: unbalanced input throws "LISP parse error"; machine: unbalanced input mis-parses silently (see K-01.9).
4. Mutation/side effects: machine interns symbols into the symtab atom; bridge is pure apart from file I/O in `read-lisp-file`.
5. Numbers: machine ints are JVM longs; bridge numbers are EDN numbers.
6. Overflow/precision: machine `Long/parseLong` on regex-matched digits can throw for > 19 digits.
7. Memory: token vector + parse tree; recursion depth = nesting depth.
8. Deps/call sites: bridge uses `cljs.reader`; machine uses `clojure.string`; called by compiler, REPL, world bridge; tested by `test/snapkitty/lisp/bridge_test.cljs` (2 reader tests).
9. Errors: bridge throws `ex-info` with code + message; machine throws on unparseable ints.
10. Termination: linear in input size; deep nesting risks stack overflow.
11. Complexity: O(n) tokens; parse O(tokens).
12. Verification: 2 reader deftests + REPL smoke usage.
13. Janet strategy: translate directly — Janet's own parser/reader can serve; preserve the bridge's wrap-in-parens behavior and the machine's token classification (ints, nil/true/false, symbols).

### K17 — K-17. Form→knowledge compiler (src/snapkitty/lisp/bridge/compiler.cljs: compile-form/compile-lisp) (reader A)
1. Contracts: in: Clojure form; out: `{:type :symbol|:number|:string|:sexpr|:unknown …}` tree.
2. Math: none — structural recursion: `:sexpr` nodes keep `:head` = first element and `:args` = recursively compiled rest.
3. Pre/post: pre — any form. Post — total function; every input maps to one of the five types.
4. Mutation/side effects: none.
5. Numbers: numbers pass through unchanged.
6. Overflow/precision: n/a.
7. Memory: output tree proportional to input.
8. Deps/call sites: `bridge.reader`; called by REPL `compile-form` and `integration/world.cljs` `knowledge-bridge`; tested by `bridge_test.cljs` (3 tests).
9. Errors: none raised.
10. Termination: recursion depth = form depth.
11. Complexity: O(nodes).
12. Verification: 3 deftests (symbol/number/sexpr).
13. Janet strategy: translate directly (recursive tree walk).

### K18 — K-18. EmojiScript lexer (src/snapkitty/lisp/emojiscript.cljs: lex/split-graphemes/pop-number) (reader A)
1. Contracts: in: EmojiScript source string; out: vector of SigilOp maps (`{:op …}` + args).
2. Math: none — table-driven scan: `🔢<digits>` → `:Push` (decimal parse); 33-entry `emoji-tokens` map; arg-consuming ops pop preceding `:Push` ops to build `:CapGate/:Call/:Alloc/:Load/:Store/:Jump/:JumpIf`.
3. Pre/post: pre — non-empty program; numbers are decimal digit runs; arg-ops require the right number of preceding pushes. Post — op vector, or throw. Known defect: `split-graphemes` splits UTF-16 code units, so multi-code-point tokens (`✖️`, `↩️`, `🏗️`, `🔢` is single code point U+1F522 — a surrogate pair, also split into two units) cannot match the table as written; the lexer's `re-matches #"^\d$"` and `#"^\s$"` tests run per code unit.
4. Mutation/side effects: builds ops in an atom during the scan (local only).
5. Numbers: `js/parseInt` base 10 on digit runs; no range check (values > 2^53 lose precision as doubles).
6. Overflow/precision: JS number semantics (IEEE doubles); large literals silently round.
7. Memory: grapheme vector + ops vector, O(input).
8. Deps/call sites: none; called by `compile-emojiscript`; tested by `test/emojiscript_tests.cljs` (9 compile tests).
9. Errors: throws `ex-info` "Invalid number after 🔢", "🔑/⚡/🏗️/📤/📦/➡️/❓ requires 🔢 argument(s)", "Unknown emoji: …", "Empty program".
10. Termination: index advances ≥ 1 per iteration (or throws); terminates.
11. Complexity: O(n) scan; `pop-number` O(digits).
12. Verification: 9 compile deftests; 2 of them (`✖️`, `↩️` cases) cannot pass against the lexer as written.
13. Janet strategy: translate with a correct UTF-8 grapheme/code-point scanner (Janet strings are byte-oriented — decode UTF-8 code points explicitly); preserve the token table and error messages; do not reproduce the UTF-16 splitting defect.

### K19 — K-19. EmojiScript stack VM (src/snapkitty/lisp/emojiscript.cljs: execute-emojiscript) (reader A)
1. Contracts: in: bytecode vector (SigilOp maps) + opts `{:max-steps 10000 :telemetry-bus :policy-registry :worm-ledger}`; out: `{:result :stack :steps :halted? :events}` or `{:error :stack :steps :halted? false :events}`.
2. Math: integer `+ - *`, `quot` division; bitwise `bit-and/or/xor` (JS 32-bit semantics via ClojureScript bit ops); `:ReadOnly` downgrade `(max 0 (bit-shift-right rights (from−to)))` with defaults from=7 to=3 (i.e. `rights >> 4`, clamped ≥ 0).
3. Pre/post: pre — bytecode is a vector of op maps; `:Jump`/`:JumpIf` targets are indices. Post — `:result` is stack top (nil when empty); `:halted?` true only on `:Ret`; `:steps` counts executed instructions.
4. Mutation/side effects: local atoms only (stack, pc, steps, halted?, events); `:Stream`/`:PolicyCheck`/`:Seal` append stub event maps (no real I/O — telemetry-bus/policy-registry/worm-ledger args are accepted but never used beyond being stored in the event).
5. Numbers: JS doubles for arithmetic; `quot` truncates toward zero; bit ops coerce to 32-bit ints; `peek` on an empty stack returns nil, so `:Add` on an empty stack computes `(+ nil nil)` → throws (caught as `:error`); `:Div` checks divisor zero explicitly.
6. Overflow/precision: double arithmetic — `+`/`*` lose integer precision past 2^53; bit ops truncate to 32 bits; no overflow detection.
7. Memory: stack is a persistent vector in an atom; events accumulate unboundedly (one per Stream/Policy/Seal/ReadOnly op).
8. Deps/call sites: none; called by `mcp/tools.cljs` execute handler, REPL, adapter `bench-emoji-program`; tested by `test/emojiscript_tests.cljs` (16 execution/semantic tests).
9. Errors: div-by-zero, Call/Alloc/Load/Store "not yet supported", unknown instruction, empty-stack ops — all caught into `{:error …}` except errors thrown before the `try` (none as read).
10. Termination: bounded by `max-steps` (default 10000) and pc range; `:Jump` to an out-of-range target exits the `while` (pc ≥ count) with `halted? false`; `:JumpIf` jumps only when popped cond is non-zero (note: inverted vs the usual "jump if false" — non-zero jumps).
11. Complexity: O(steps); each step O(1) amortized.
12. Verification: 16 deftests with exact expected results (42/60/42/42/7/13/9, div-by-zero, max-steps 100).
13. Janet strategy: translate directly — the VM is the primary Janet kernel: explicit stack (array), pc, step counter; use Janet integers (fixnums, 64-bit) and define the overflow/division semantics explicitly (Janet `/` differs from `quot` — use integer division); fix the empty-stack behavior to a defined error; preserve the `:JumpIf` non-zero-jumps semantics.

### K20 — K-20. Capability downgrade shift (src/snapkitty/lisp/emojiscript.cljs: capability-downgrade) (reader A)
1. Contracts: in: rights int, from-level, to-level; out: int ≥ 0.
2. Math: `(max 0 (rights >> (from − to)))`; called with defaults from=7, to=3 ⇒ shift 4.
3. Pre/post: pre — from ≥ to assumed (negative shift would throw in JS `>>` semantics — actually JS masks shift counts mod 32, so a negative shift silently becomes a large shift). Post — non-negative int.
4. Mutation/side effects: none.
5. Numbers: 32-bit shift semantics.
6. Overflow/precision: shift count is masked mod 32 by JS; rights coerced to 32-bit.
7. Memory: none.
8. Deps/call sites: `:ReadOnly` arm of `execute-emojiscript`.
9. Errors: none raised directly.
10. Termination: always.
11. Complexity: O(1).
12. Verification: `test-semantic-pass-readonly` asserts result < 255 for input 255.
13. Janet strategy: translate with explicit shift-count validation (reject from < to) and Janet bit-shift semantics.

### K21 — K-21. Deterministic world serializer (src/snapkitty/lisp/dump/serializer.cljs: dump) (reader A)
1. Contracts: in: world map with keys `:generation :root-set :object-store :code-registry :mutation-journal :symbol-table :environment-chain :machine-state :capability-registry`; out: `{:header {...} :sections [s1…s9]}` with `:payload-length` and `:payload-digest` (SHA-256 hex).
2. Math: none — canonical ordering: sections 1–2 sorted by first element; payload = string concatenation of the `str` of all nine sections.
3. Pre/post: pre — world keys present (missing keys → `count` of nil = 0, sections nil). Post — deterministic for equal inputs per `dump-determinism-check`.
4. Mutation/side effects: none.
5. Numbers: counts are ints; header constants magic `"LISP"`, version `0x0100`, endianness `0x1234`, word-size 64, char-encoding 0.
6. Overflow/precision: n/a.
7. Memory: builds the full payload string in memory.
8. Deps/call sites: Node `crypto` (SHA-256); no callers in scope (no dump consumer besides `dump-determinism-check`).
9. Errors: none raised; `count` on nil is 0 in ClojureScript.
10. Termination: always (sorting finite collections).
11. Complexity: O(n log n) for the two sorts; O(payload) for stringify + hash.
12. Verification: no tests in scope; `dump-determinism-check` is a function, not a test.
13. Janet strategy: translate after pinning the exact canonical encoding — the current payload is Clojure `str` of data structures, which has no Janet equivalent; define a canonical Janet serialization (e.g. sorted key/value encoding) and treat the CLJS `str` form as a spec to replace, not reproduce byte-for-byte.

### K22 — K-22. Defensive restore 5-stage validation (src/snapkitty/lisp/dump/restore.cljs) (reader A)
1. Contracts: in: dump byte string; out: world map or `{:error …}`.
2. Math: none — structural checks + SHA-256 comparison.
3. Pre/post: pre — string input. Post — world map with keys `:format-version :generation :symbol-table :object-store :environment-chain :code-registry :machine-state :mutation-journal :capability-registry :root-set`, or an error map (all exceptions caught).
4. Mutation/side effects: none.
5. Numbers: version must equal 256; `parseInt` on 2-char substrings.
6. Overflow/precision: n/a.
7. Memory: parses the whole dump with `JSON.parse`.
8. Deps/call sites: Node `crypto`; no callers in scope.
9. Errors: stage failures throw `ex-info` (caught by `restore` into `{:error}`); `stage-5` uses `(nth sections 5)` etc. — throws on short sections (caught).
10. Termination: terminates; no loops.
11. Complexity: O(dump size) for parse + hash.
12. Verification: no tests in scope; the stage-1/stage-2/stage-5 field inconsistencies (see header findings) mean no valid dump from the serializer can pass restore as written.
13. Janet strategy: translate the 5-stage shape (parse → structure → content → integrity → publish) but against a single pinned wire format shared with K-21; the stage boundaries are the portable design, the current field offsets are not.

### K23 — K-23. Explicit machine state + stack ops (src/snapkitty/lisp/machine/explicit_state.cljs) (reader A)
1. Contracts: in: `MachineState` record; out: new state (push) or `[value new-state]` (pop).
2. Math: none — stack discipline; `well-formed?` = generation > 0 ∧ (pc ≠ [0 0] ∨ status = :halted).
3. Pre/post: pre — stacks are vectors. Post — push appends; pop on empty throws "Value stack underflow"/"Frame stack underflow".
4. Mutation/side effects: none (persistent updates).
5. Numbers: generation is an int; pc is `[code-id offset]`.
6. Overflow/precision: n/a.
7. Memory: stacks grow with pushes; no bound in scope.
8. Deps/call sites: none; no callers in scope.
9. Errors: underflow throws `ex-info`.
10. Termination: O(1) per op.
11. Complexity: O(1) amortized (persistent vector conj/pop).
12. Verification: no tests in scope.
13. Janet strategy: translate directly to Janet structs/tables with explicit underflow errors.

### K24 — K-24. Mutation journal gate (src/snapkitty/lisp/mutation/journal.cljs) (reader A)
1. Contracts: in: journal vector + `MutationEvent`; out: extended journal or throw.
2. Math: gate = generation-before < generation-after ∧ old-digest ≠ new-digest ∧ operation ≠ `""`.
3. Pre/post: pre — event has the 11 record fields; ids from a global monotonic counter starting at 1. Post — journal has the event appended (append-only).
4. Mutation/side effects: `mutation-counter` atom increments per event creation; journal itself is a persistent value.
5. Numbers: generation ints; counter is a JVM/JS number.
6. Overflow/precision: counter overflow not handled (practically unreachable).
7. Memory: journal grows by one record per append.
8. Deps/call sites: none in scope (journal is constructed but no caller appends in scope).
9. Errors: gate failure throws `ex-info` "Mutation gate failed" with the event.
10. Termination: O(1).
11. Complexity: O(1).
12. Verification: no tests in scope.
13. Janet strategy: translate directly; the counter becomes a Janet ref/counter.

### K25 — K-25. Opcode whitelist patch validation (src/snapkitty/lisp/mutation/patch_validator.cljs) (reader A)
1. Contracts: in: instruction seq (each `[opcode …]`); out: error vector (intended) / boolean gate / patched code object.
2. Math: set membership over a 30-element opcode keyword set.
3. Pre/post: pre — instructions is a collection. Post — `apply-patch` replaces `:instructions` iff gate passes. As written `validate-patch` always returns `[]` (see inventory entry 51), so the gate reduces to old ≠ new.
4. Mutation/side effects: none (pure; `apply-patch` returns a new map).
5. Numbers: n/a.
6. Overflow/precision: n/a.
7. Memory: O(instructions).
8. Deps/call sites: none in scope.
9. Errors: `apply-patch` throws "Patch validation failed" with old/new when the gate fails.
10. Termination: O(n) scan.
11. Complexity: O(n) with O(1) set lookups.
12. Verification: no tests in scope.
13. Janet strategy: translate with the accumulation bug fixed (collect errors properly); the 30-opcode set is the portable spec.

### K26 — K-26. Deterministic replay + rollback (src/snapkitty/lisp/mutation/replay.cljs) (reader A)
1. Contracts: in: base world + mutation seq; out: world with incremented generation and extended `:mutation-log`, or throw.
2. Math: generation must advance by exactly +1 per event (`:generation-after` = `(inc (:world-generation world))`); rollback filters log to events with `:generation-after` < target.
3. Pre/post: pre — events are consecutive from base generation; rollback target < current generation. Post — replayed world (same keys plus updated generation/log); rollback returns a map with only `:world-generation` and `:mutation-log` (all other world keys dropped as written).
4. Mutation/side effects: none (pure reduce/filter).
5. Numbers: generation ints.
6. Overflow/precision: n/a.
7. Memory: log grows with replay; rollback allocates a filtered vector.
8. Deps/call sites: none in scope.
9. Errors: "Generation mismatch" (with event + world) / "Cannot roll forward"; `validate-replay` returns boolean comparing only final generations.
10. Termination: O(events).
11. Complexity: O(n).
12. Verification: no tests in scope.
13. Janet strategy: translate directly; decide explicitly whether rollback preserves the full world (recommended) or reproduces the key-dropping shape — flag as a spec decision, not an accident.

### K27 — K-27. NASM native mutation gate + Blake3/Ed25519 bindings (src/snapkitty/lisp/native.cljs) (reader A)
1. Contracts: in: mutation event map / payload + digest / message + signature + public key; out: promise of `{:passes-gate :error-code :details :native-result}` / `{:digest-valid :error-code :details …}` / `{:signature-valid :error-code :details …}`.
2. Math: the math (Blake3, Ed25519, 8-point gate) runs in the NASM/Node addon; the CLJS side only packs buffers and decodes a 2-byte result (byte 0 = pass flag, byte 1 = error code).
3. Pre/post: pre — native library loaded (`lib-loaded?`), else rejected promise. Post — error codes: mutation 0–7 = failed check 1–8 (note: the code maps code 7 to check 8, and the integration test expects 8 — contradiction), 255 = pass; Blake3 0 match / 1 mismatch / 2 invalid input; Ed25519 0 valid / 1 invalid / 2 invalid input.
4. Mutation/side effects: allocates `Uint8Array`s per call; no JS-visible mutation besides the load atoms.
5. Numbers: 64-byte mutation buffer layout (offsets in inventory entry 53); digests/keys are byte arrays.
6. Overflow/precision: buffer writes are single-byte `aset` of JS numbers — values > 255 are silently truncated by Uint8Array semantics; the packing loop as written is garbled (see inventory entry 53).
7. Memory: per-call typed arrays; the addon owns its own memory.
8. Deps/call sites: `.node` addon (`validateMutation`, `verifyBlake3`, `verifyEd25519`); called by `mcp/tools.cljs` handlers and the integration tests; loaded by `mcp/server.cljs`.
9. Errors: not-loaded → rejected promise; addon throws propagate as rejections; unknown error codes map to "Unknown error".
10. Termination: synchronous addon calls inside promises; no timeout.
11. Complexity: addon-internal (hashing is O(payload); Ed25519 verify is O(1) crypto).
12. Verification: 9 integration deftests with placeholder zeroed digests/signatures (see inventory entry 61).
13. Janet strategy: retained as real minimal native interfaces — Janet must call native Blake3/Ed25519 implementations (library or FFI) and a native 8-point gate with the exact 64-byte layout and error-code table; the CLJS buffer-packing loop must be rewritten from the layout comment, not translated literally.

### K28 — K-28. WASM crypto bridge: Blake3 / Ed25519 / proof certificates (src/snapkitty/lisp/wasm-bridge.cljs) (reader A)
1. Contracts: in: byte payloads/digests/keys, 157-byte cert bytes; out: `{:valid? :error-code :message …}` (+ theorem ids for certs).
2. Math: Blake3 (32-byte digest), Ed25519 verification, 157-byte proof-certificate structure validation — all computed in the Rust WASM module (`skclisp_crypto_wasm.js`); the CLJS side only marshals Buffers and maps error codes 0/1/2.
3. Pre/post: pre — `init-wasm!` must have run (`wasm-ready?` true) or `ensure-wasm-ready` throws. Post — `compile-with-proof-browser` returns `"compiled"` only if cert, Blake3, and Ed25519 all validate.
4. Mutation/side effects: sets `wasm-ready?` on init; `update-dashboard-metrics!` writes `innerHTML` into a DOM container.
5. Numbers: 32-byte hashes, 64-byte signatures, 32-byte keys, 157-byte certs, u32 theorem ids.
6. Overflow/precision: n/a (opaque to CLJS).
7. Memory: WASM linear memory owned by the module; Buffers copied per call.
8. Deps/call sites: `/assets/skclisp_crypto_wasm.js`; called by REPL crypto commands; no tests in scope.
9. Errors: WASM init failure rethrows; `ensure-wasm-ready` throws `ex-info`; per-call errors surface as `{:valid? false :error-code …}`.
10. Termination: WASM calls are synchronous; no timeout.
11. Complexity: crypto-bound (hash O(n), verify O(1)).
12. Verification: no tests in scope.
13. Janet strategy: retained as native interfaces — Janet needs Blake3/Ed25519 (native library) and the 157-byte cert layout; the browser/WASM loading glue is not portable and is replaced by direct native calls.

### K29 — K-29. Proof-certificate validation + theorem bitmask + JIT cost model (src/snapkitty/lisp/jit.cljs) (reader A)
1. Contracts: in: EmojiScript source + proof cert map + target `"x86_64"|"aarch64"`; out: `{:native-code :proof-id :theorems-covered :signature :performance-estimate :target}`.
2. Math: cert checks — proof-hash is 32 bytes; Ed25519 signature over bytecode; required-op set vs covered-op bitmask (bits over `[:T01 :T02 :T03 :T04 :T05 :T06 :T08 :T09 :T10 :T11]`, note missing :T07); invariant bits 0–2 (stack bounds, heap bounds, generation valid); backend string in set; cost model `factor × (50 + 10 × op-count)` ns.
3. Pre/post: pre — cert has `:proof-hash :signature :public-key :theorems-covered :machine-state-invariants :cranelift-backend`. Post — throws "Proof does not cover bytecode" when invalid; otherwise returns native code + estimate.
4. Mutation/side effects: none in CLJS (native compile is external).
5. Numbers: u32 bitmask; 157-byte cert layout (LE u32s at 0/36/40, 16-byte backend string at 44, u8 opt level at 60, 64-byte sig at 61, 32-byte key at 125).
6. Overflow/precision: bitmask ops are 32-bit; cost model uses doubles then `long`.
7. Memory: native code bytes returned opaquely.
8. Deps/call sites: `snapkitty.lisp.crypto`/`worm` (missing), Cranelift binding `./build/Release/binding.node`; called by REPL `compile-with-jit`; `run-jit-tests` is an in-file assert script.
9. Errors: invalid cert → throw; missing theorems listed in `:missing-theorems`; `jit-compile-cranelift` requires a non-existent binding file as written.
10. Termination: validation is O(bytecode); native compile unbounded from CLJS's view.
11. Complexity: O(bytecode) for op extraction (which never matches map-form bytecode — see header findings).
12. Verification: in-file `run-jit-tests` (3 asserts); no cljs.test coverage.
13. Janet strategy: translate the validation/bitmask/cost-model/cert-parsing logic directly (pure); the Cranelift compile step is a retained native interface with the 157-byte cert as its contract; fix `extract-required-ops` to read op maps (or a byte encoding) before translating.

### K30 — K-30. JIT ledger: event hashing, signing, 8-gate append, JSONL codec, stats (src/snapkitty/lisp/jit-ledger.cljs) (reader A)
1. Contracts: in: source + proof cert + bytecode + native code + target + actor + private key + worm ledger; out: `{:success? :ledger-generation :ledger-entry-hash :errors …}` / event maps / JSONL strings / stats maps.
2. Math: Blake3 over source/bytecode/native code; Ed25519 sign/verify over a canonical serialization; generation arithmetic (+1 per append); stats = counts by actor/proof/arch + total/avg compile time.
3. Pre/post: pre — event unsigned with generation 0, actor signature present after signing, ledger unsealed, proof-id ≠ 0. Post — appended event has generation = old+1 and status `:verified`; failures return `{:success? false :errors […]}`.
4. Mutation/side effects: appends to the worm ledger (external); `rand-int` event ids (up to 2^64−1 — note `rand-int` with that bound exceeds JS safe-integer range and ClojureScript `rand-int` semantics); `create-compilation-event` uses JVM `System/currentTimeMillis`.
5. Numbers: u64 event-id/timestamp, u32 proof-id/theorems-covered/generation, ns compile times; serialization writes at fixed offsets into a zero-length Buffer (broken as written — writes to `Buffer.alloc 0` are no-ops/out-of-range).
6. Overflow/precision: `rand-int 0xFFFFFFFFFFFFFFFF` is not representable exactly; timestamp ms as double.
7. Memory: events hold source + bytecode + native code in memory; JSONL export builds one string for the whole ledger.
8. Deps/call sites: `worm`/`crypto` (missing namespaces), `jit.cljs`'s `deserialize-proof-certificate` (unqualified, missing require); called by REPL `compile-with-jit`; tested by `test/jit_ledger_tests.cljs` (20 deftests).
9. Errors: 8 gates each contribute an error string; append failure returns the worm error; `mcp-compile-and-record` catches JS errors into `{:status "error"}`.
10. Termination: append is O(1) plus hash costs O(source+bytecode+native); queries are O(entries).
11. Complexity: append O(payload); queries O(n); export O(n).
12. Verification: 20 deftests, several vacuous (see inventory entry 62); no test exercises a real worm ledger (none exists in scope).
13. Janet strategy: translate the event model, gates, JSONL codec, and stats directly; replace Blake3/Ed25519/worm calls with retained native interfaces; fix the signing serialization to a real fixed-size buffer and the event-id generation to a safe monotonic counter.

### K31 — K-31. LTMS conflict resolution (ltms.cljs resolve-conflict / LTMS.hs resolveConflict / ltms.pl resolve_conflict/2) (reader A)
1. Contracts: in: value + fact set/list; out: winning fact or nil/fail.
2. Math: total order by (priority desc, confidence desc); ties broken by sort stability (CLJS `sort-by` is stable; Haskell `sortBy` is stable; Prolog `predsort` is stable for `=`).
3. Pre/post: pre — facts share the queried value. Post — the maximal fact under the order, or nothing when no facts match.
4. Mutation/side effects: none (pure query; CLJS reads the global `facts` atom).
5. Numbers: priority ints; confidence doubles in [0,1] (not enforced).
6. Overflow/precision: float comparison only.
7. Memory: sorts a filtered copy; O(matches).
8. Deps/call sites: `clojure.set` (CLJS, used only by `ancestors`); called by `get-belief`/`query`/`hybrid-query` and the REPL.
9. Errors: none (nil/fail on no match).
10. Termination: sort terminates.
11. Complexity: O(m log m) for m matching facts.
12. Verification: Test 1 in all three implementations' built-in runners (color-car: priority 10/conf 0.8 beats priority 5/conf 0.9).
13. Janet strategy: consolidate the three into one Janet implementation; preserve the (priority, confidence) order and the stable-tie behavior.

### K32 — K-32. LTMS exponential confidence decay (ltms.cljs outdated?/decay-at-time / LTMS.hs decayedConfidence / ltms.pl is_outdated/2) (reader A)
1. Contracts: in: fact `{timestamp, confidence}` + now; out: decayed confidence (double) / outdated boolean.
2. Math: `Conf(t) = Conf(0) · exp(−0.0001 · age)`; outdated iff decayed < 0.15; half-life ln 2 / 0.0001 ≈ 6931 time units.
3. Pre/post: pre — confidence in [0,1] (assumed), timestamps in the same unit as now. Post — decayed value in [0, Conf(0)]. Unit conflict: CLJS/Prolog use milliseconds (half-life ≈ 6.9 s); Haskell uses seconds (half-life ≈ 6931 s ≈ 1.9 h).
4. Mutation/side effects: none for the pure fns; `prune-outdated-facts!` (CLJS) mutates the facts atom; `prune_outdated_facts` (Prolog) retracts.
5. Numbers: doubles; `Math/exp` underflows to 0 for very large ages (fine — outdated).
6. Overflow/precision: `exp` of a large negative → 0.0; age computed as `now − timestamp` (negative age if clock skew → decayed > confidence, not clamped).
7. Memory: O(1) per fact; prune is O(n).
8. Deps/call sites: `Math/exp` / `exp`; called by prune fns; tested in all three built-in runners (10 s/min-old fact at 0.5 confidence).
9. Errors: none raised.
10. Termination: O(1)/O(n).
11. Complexity: O(1) per fact.
12. Verification: built-in Test 2 in all three (note the Haskell test uses a 10-minute-old fact while the CLJS/Prolog tests use 10 s — both pass under their own units, which masks the unit drift).
13. Janet strategy: consolidate into one Janet implementation with the time unit pinned explicitly (recommend milliseconds, matching CLJS/Prolog, with the constant named `decay-per-ms`); add a clamp for negative ages.

### K33 — K-33. LTMS subsumption transitive closure (ltms.cljs ancestors / LTMS.hs ancestors / ltms.pl is_a/2) (reader A)
1. Contracts: in: concept + is-a relations; out: set of all ancestors including the concept itself (CLJS/Haskell) — Prolog's `is_a/2` is only a direct-fact lookup, not a closure.
2. Math: transitive closure over a directed graph with cycle protection via a visited set.
3. Pre/post: pre — relations stored as `{:is-a [specific general]}` facts (CLJS), `Subsumption` values (Haskell), or `fact(is_a(S,G),…)` (Prolog). Post — visited set containing the concept and all reachable ancestors.
4. Mutation/side effects: none (pure).
5. Numbers: n/a.
6. Overflow/precision: n/a.
7. Memory: visited set + recursion depth = longest chain.
8. Deps/call sites: `clojure.set/union` (CLJS); called by nothing in scope.
9. Errors: CLJS version is broken as written (transducer composed then called as a function of the fact set — does not yield parents); Haskell version is correct; Prolog version does not compute a closure at all.
10. Termination: visited-set guard guarantees termination on cyclic graphs (Haskell); CLJS version's behavior is undefined by the bug.
11. Complexity: O(V + E) for the correct versions.
12. Verification: no tests in scope cover `ancestors`.
13. Janet strategy: translate the Haskell version (the correct one) into Janet with an explicit visited set and worklist; do not port the CLJS transducer form.

### K34 — K-34. LTMS rule-limit guard + complexity metric (ltms.cljs add-rule! / LTMS.hs addRule / ltms.pl assert_rule/4) (reader A)
1. Contracts: in: module + rule (head/body/priority); out: updated stats or throw/Left.
2. Math: hard cap 80 rules/module; complexity = count/80; refactor flag at complexity > 0.7 (i.e. > 56 rules).
3. Pre/post: pre — count < 80 to accept. Post — count incremented and `:updated` timestamp refreshed (CLJS/Prolog) or new `ModuleStats` (Haskell).
4. Mutation/side effects: CLJS mutates `rules` + `module-stats` atoms; Prolog asserts/retracts; Haskell is pure (`Either`).
5. Numbers: integer counts; complexity is a double percentage (CLJS `module-complexity` returns 0–100).
6. Overflow/precision: n/a.
7. Memory: one rule map per rule per module.
8. Deps/call sites: called by nothing in scope except the built-in tests.
9. Errors: CLJS throws `ex-info` "exceeded rule limit (80)"; Haskell returns `Left` string; Prolog throws `error(module_overflow, …)` with a broken `+`-concatenated message.
10. Termination: O(1) (count of a stored vector/list).
11. Complexity: O(1) amortized.
12. Verification: Test 4 in the CLJS/Haskell runners (1 rule → 1.25%); Prolog runner only reports complexity if the module exists.
13. Janet strategy: consolidate into one Janet guard (cap 80, complexity ratio, >70% flag) with a single error convention.

### K35 — K-35. REPL command dispatch + history (src/snapkitty/lisp/cli/repl.cljs: parse-command/execute-command/eval-input) (reader A)
1. Contracts: in: input string; out: command result map (or `{:error …}`); history appended for command inputs only.
2. Math: none — `case` dispatch over 18 command keywords; bare input routes on leading `(` (command) vs containing 🔢 (EmojiScript) vs Lisp.
3. Pre/post: pre — input is a string. Post — `repl-context` history gains `{:input :result}` for parsed commands; bare-input results are not recorded.
4. Mutation/side effects: history atom; LTMS assertions as a side effect of `compile-form`; JIT/ledger calls from `:jit:compile`.
5. Numbers: `kb:assert` defaults confidence 0.9, priority 50.
6. Overflow/precision: n/a.
7. Memory: history grows unboundedly (cleared only by `:clear`).
8. Deps/call sites: reader/compiler/emoji/ltms/jit/ledger/wasm; no tests in scope (only the in-file `run-repl-tests` prints).
9. Errors: parse failures return `{:error …}`; unknown commands return `{:error "Unknown command: …"}`; handler exceptions are caught per-fn into error maps (except `compile-with-jit`'s promise path).
10. Termination: each command terminates modulo its callee.
11. Complexity: O(1) dispatch + callee cost.
12. Verification: in-file print-based smoke test only.
13. Janet strategy: translate the dispatch table and routing rules directly; the history atom becomes a Janet table/array.

### K36 — K-36. MCP tool dispatch + zod validation (solarium server.cljs / snapkitty mcp/tools.cljs) (reader A)
1. Contracts: in: MCP tool name + JSON params; out: MCP text-content result (`{:content [{:type "text" :text …}] :isError?}`) or tool-result maps.
2. Math: none — schema validation then handler dispatch; Solarium wraps handlers with try/catch → `tool-result`/`tool-error`; snapkitty handlers validate via `z/parse` then call store/native/emoji.
3. Pre/post: pre — params match the zod schema. Post — JSON-stringified result text on success; `"Error: <msg>"` text on failure.
4. Mutation/side effects: handlers mutate Qdrant, the knowledge store, and (via native) nothing locally.
5. Numbers: n/a (limits are passed through as numbers).
6. Overflow/precision: n/a.
7. Memory: per-request only.
8. Deps/call sites: MCP SDK `McpServer.tool`/`addTool`, zod, promesa; no tests in scope except `mcp_test.cljs` (util/config only, not dispatch).
9. Errors: validation failures and handler throws are caught and returned as error text (Solarium) or rejected promises (snapkitty `z/parse` failures are not caught in the handlers as read — `handle-*` uses `p/let` without `p/catch`).
10. Termination: per-request; no timeouts.
11. Complexity: O(params) validation + handler cost.
12. Verification: no dispatch tests in scope.
13. Janet strategy: retained pattern — the tool surface (9 Solarium tools + 8 snapkitty tools) is a contract to re-implement on a Janet MCP/JSON-RPC transport with equivalent schemas; zod itself is not portable.

### K37 — K-37. UUID generation (solarium util.cljs gen-uuid / mcp/util.cljs uuid) (reader A)
1. Contracts: in: none; out: string claimed to be a UUID.
2. Math: Solarium: `(random-uuid)` (real v4 UUID). Snapkitty: `(str (js/Math.random))` — a decimal string like `"0.123456789"`, not a UUID, ~52 bits of entropy, no uniqueness guarantee.
3. Pre/post: pre — none. Post — Solarium: RFC-4122 v4 format. Snapkitty: arbitrary double string.
4. Mutation/side effects: none (PRNG state only).
5. Numbers: Math.random double in [0,1).
6. Overflow/precision: n/a.
7. Memory: trivial.
8. Deps/call sites: Solarium `gen-uuid` called by `tools/documents.cljs` store; snapkitty `uuid` has no callers in scope.
9. Errors: none.
10. Termination: always.
11. Complexity: O(1).
12. Verification: no tests in scope.
13. Janet strategy: translate the Solarium behavior (real UUID v4 from Janet's RNG/crypto); do not port the snapkitty `Math.random` version — replace it.

### K38 — K-38. Emoji benchmark timing (src/snapkitty/lisp/emojiscript_adapter.cljs: bench-emoji-program) (reader A)
1. Contracts: in: source + iteration count; out: `{:source :iterations :total-time-ms :avg-time-ms :ops-per-sec}`.
2. Math: total = end − start (ms, `js/Date.now`); avg = total/iterations; ops/sec = 1000 × iterations/total.
3. Pre/post: pre — iterations > 0 assumed. Post — the docstring promises a `:result` key but the returned map has none (the `doseq` discards all execution results); callers expecting `:result` get nil.
4. Mutation/side effects: none besides timing.
5. Numbers: ms-resolution wall clock; division by zero when total = 0 ms (ops/sec → Infinity, avg = 0).
6. Overflow/precision: ms clock resolution limits short benchmarks.
7. Memory: none.
8. Deps/call sites: `emojiscript/compile-emojiscript` + `execute-emojiscript`; no callers in scope.
9. Errors: none raised; division by zero when total = 0 ms yields Infinity for ops/sec (point 5).
10. Termination: O(iterations × program steps).
11. Complexity: O(iterations × steps).
12. Verification: no tests in scope.
13. Janet strategy: not applicable as a kernel — benchmarking harness only; if ported, use a monotonic clock, keep the last execution result if `:result` is wanted, and guard the total = 0 division.

### K39 — K1 — Gravity scoring (repo load-bearing score) (reader B)
- **Sources:** `orchestrator/shadow/constitution/arena.sexp` (formula), `orchestrator/shadow/runtime/crawlers/ahmad-bot.mjs` (`gravity`), `orchestrator/shadow/runtime/injector/index.mjs` (`crawlTarget` — different 0.2-sum variant), `orchestrator/shadow/index.html` (`fetchRepos` — `size/1000` variant).
- **(1) Input/output contracts:** Canonical form: input `(lines, dep_fan_out, recursion_depth, total_lines)`; output a float gravity score, clamped to `[0, 1]` by the crawler (`Math.min(score, 1.0).toFixed(4)` — a string). Injector variant: input five booleans (readme/tests/build/CI/docs); output sum of 0.2 each. Dashboard variant: input repo `size` (KB); output `min(size/1000, 1)`.
- **(2) Mathematical definition:** `gravity = (lines × dep_fan_out × recursion_depth) / total_lines`. Crawler instantiation: `lines = repo.size` (GitHub API size, KB, not lines), `dep_fan_out = depCount + 1` (depCount ∈ {0,1}), `recursion_depth ∈ {1,2}`, `total_lines = 1000` (hardcoded). Status: `≥ 0.6` alive, `≥ 0.3` broken, else orphan.
- **(3) Preconditions/postconditions:** Pre: `total_lines ≠ 0` (guarded: returns 0 when 0). Post: score is a finite number in `[0, 1]` (crawler clamps; the raw formula in `arena.sexp` has no clamp). Status is one of three atoms.
- **(4) Mutation/side effects:** None (pure arithmetic); callers write results to files.
- **(5) Numerical representation:** IEEE-754 double throughout; crawler formats to 4 decimal places as a string (`"0.6000"`); the Forth renderer prints full double precision (`0.6000000000000001`).
- **(6) Overflow/precision behavior:** No overflow risk at these magnitudes; precision loss visible only in rendering (0.6 → `0.6000000000000001`). Division by zero guarded only in the crawler (`totalLines === 0` → 0); the Prolog/Forth thresholds compare raw doubles.
- **(7) Memory ownership/layout:** Scalar values on the JS stack; no allocation beyond the result string.
- **(8) Dependencies and call sites:** `arena.sexp` (spec) → `ahmad-bot.mjs:crawlRepo` (per repo), `bob-bridge:reason` (averages scores), `gravity.pl:repo_gravity` (thresholds), Forth `alive?`/`broken?`/`orphan?` (thresholds), `index.html` (own variant).
- **(9) Error handling:** None beyond the zero-total guard; a failed repo read yields a `missing_wire` gap with gravity 0 instead of a score.
- **(10) Termination conditions:** Single arithmetic expression; always terminates.
- **(11) Computational complexity:** O(1) per repo; O(n) for n repos in the crawl loop.
- **(12) Existing verification evidence:** None in scope — no tests; the three different formulas (canonical, injector 0.2-sum, dashboard size/1000) disagree with each other, and the crawler substitutes repo size (KB) for lines.
- **(13) Janet integration strategy:** Implement one canonical Janet function `gravity` taking a struct of the four inputs, returning a double, plus a `gravity-status` threshold function; keep the three observed variants documented as divergent and pick the canonical formula only. Pure translation, no native interface needed.

### K40 — K2 — djb2 string hash (WORM seal component) (reader B)
- **Sources:** `governance/worm-chain.mjs` (`djb2`).
- **(1) Input/output contracts:** Input a JS string; output a string `<8-hex-digits>-worm-<hex length>`, e.g. `GENESIS:b1ada656-worm-1e`.
- **(2) Mathematical definition:** `h₀ = 5381`; `hᵢ₊₁ = ((hᵢ × 33) XOR codeᵢ)` over UTF-16 code units; final `h >>> 0` (unsigned 32-bit), hex-padded to 8, suffixed with `-worm-` + `length` in hex.
- **(3) Preconditions/postconditions:** Pre: string input. Post: deterministic 32-bit-derived seal string; same input → same seal.
- **(4) Mutation/side effects:** None.
- **(5) Numerical representation:** 32-bit unsigned integer arithmetic via JS bitwise ops (`>>> 0`); `h * 33` may exceed 32 bits before truncation by `^` (ToInt32) — the XOR coerces to signed 32-bit, then `>>> 0` restores unsigned.
- **(6) Overflow/precision behavior:** Intentional 32-bit wraparound; collisions expected (32-bit space) — this is a checksum, not a cryptographic hash.
- **(7) Memory ownership/layout:** Scalar; O(1) memory.
- **(8) Dependencies and call sites:** Called only by `sealEvent` in the same file to produce the chain `seal`; the SHA-256 in the same function is the cryptographic component.
- **(9) Error handling:** None; any string hashes.
- **(10) Termination conditions:** Loop over `str.length`; terminates.
- **(11) Computational complexity:** O(n) in string length.
- **(12) Existing verification evidence:** None; no tests in scope. Note the seal is not a secure hash — security rests on the accompanying SHA-256.
- **(13) Janet integration strategy:** Translate directly to Janet with explicit 32-bit masking (`band`/`bxor` with `0xFFFFFFFF` semantics); keep as a compatibility function only for seal-format parity with the existing ledger, not as a security primitive.

### K41 — K3 — SHA-256 hash-chain seal and verification (WORM ledger) (reader B)
- **Sources:** `governance/worm-chain.mjs` (`sealEvent`, `sha256`), `orchestrator/shadow/runtime/bob-bridge/index.mjs` (`wormSeal`), `orchestrator/shadow/runtime/benevolent-worm/index.mjs` (`auditArenaChain`, `verify`, `sealReport`).
- **(1) Input/output contracts:** Seal: input `{agent, action, payload, ts, prev}` (or `{...data, prev}`); output `{seal, sha}` / chain entry `{hash, ts, data}` appended to a JSON ledger. Verify (benevolent-worm only): input the chain array; output `{valid, length, lastSeal, broken?}`.
- **(2) Mathematical definition:** `hash = SHA-256(JSON.stringify({...data, prev}))`, hex-encoded; chain invariant: entry `i`'s `prev` equals entry `i-1`'s `hash` (genesis prev `ARENA_GENESIS` or 64 zeroes for BOB's first entry). Joint seal: SHA-256 over `{arena_seal, grisp_seal, ts, checks_passed, checks_total}`.
- **(3) Preconditions/postconditions:** Pre: ledger is a JSON array; `prev` is the previous hash. Post: new head equals the new entry hash; verification passes iff every recomputed hash matches.
- **(4) Mutation/side effects:** Appends to the ledger file and rewrites it wholesale (`writeFileSync` of the full JSON); updates `ledger.head`.
- **(5) Numerical representation:** Hex strings; timestamps are JS epoch milliseconds (`Date.now()`).
- **(6) Overflow/precision behavior:** None (hashing is exact); JSON key order matters — `JSON.stringify` preserves insertion order, so seal and verify must construct the object with identical key order (BOB's `wormSeal` and the worm's audit both use `{...data, prev}`).
- **(7) Memory ownership/layout:** Whole ledger loaded into memory as parsed JSON; file rewritten in full on each seal (O(chain) write per event).
- **(8) Dependencies and call sites:** `sealEvent` is imported by all five governance agents (dangling import — see findings), `benevolent-worm:sealReport`, `bob-bridge:wormSeal`; `auditArenaChain` is the only real verifier.
- **(9) Error handling:** `load()` falls back to an empty chain with a genesis head when the file is missing; corrupt JSON would throw (no try/catch in `load`/`wormSeal`). `verifyChain()` in `governance/worm-chain.mjs` always returns valid — a stub, not a verifier.
- **(10) Termination conditions:** Seal is O(1) entries; audit loops over the chain once.
- **(11) Computational complexity:** Seal O(n) in payload size + O(chain) file rewrite; audit O(chain × entry size).
- **(12) Existing verification evidence:** `worm/scoreboard.json` (injected data) contains 8 entries whose hashes are claimed; not recomputed in this audit (read-only, no execution). The two hardcoded `pass: true` checks in `benevolent-worm:verify` are not verification.
- **(13) Janet integration strategy:** Translate the seal/verify logic to Janet with SHA-256 from a real minimal native interface (Janet has no built-in SHA-256 in the core language); implement `verifyChain` as a genuine recomputation loop, not the always-true stub; keep the JSON key-order discipline explicit in the Janet encoder.

### K42 — K4 — Forth stack virtual machine (reader B)
- **Sources:** `orchestrator/shadow/runtime/forth/interpreter.mjs` (`ForthMachine`, `runForth`); consumers `orchestrator/shadow/runtime/forth/render.mjs`, `worm/meta-repos/*/graveyard.forth` (injected data, excluded as kernels but run by this VM in principle).
- **(1) Input/output contracts:** Input a Forth source string; output the accumulated `output` string (`getOutput()` joins emitted fragments). State: data stack, return stack (unused), dictionary, memory map.
- **(2) Mathematical definition:** Stack machine over JS numbers: arithmetic `+ - * / mod` (binary, `a op b` with `b` on top); comparisons `= < > 0= 0<` push Forth-true `-1` / false `0`; bitwise `and or invert not`; stack ops `dup drop swap over rot depth`; memory `!`/`@` over a `Map`; gravity predicates `alive?` (`peek ≥ 0.6`), `broken?` (`0.3 ≤ peek < 0.6`), `orphan?` (`peek < 0.3`).
- **(3) Preconditions/postconditions:** Pre: source is whitespace-tokenised text. Post: output string; stack may hold leftover values; dictionary holds user definitions. Invariant claimed but not enforced: stack depth ≥ 0.
- **(4) Mutation/side effects:** Mutates `stack`, `dict`, `memory`, `output` on the machine instance; no I/O.
- **(5) Numerical representation:** JS doubles (`Number`/`parseFloat`); division is floating-point; `mod` is JS `%` (sign follows dividend); bitwise ops coerce to 32-bit ints.
- **(6) Overflow/precision behavior:** No checks: division by zero yields `Infinity` (no error); stack underflow throws `Error('stack underflow')`; `over()` is buggy (produces `[x y x y]` instead of `[x y x]` — see inventory #37).
- **(7) Memory ownership/layout:** `stack`/`rstack` JS arrays (owned by the instance), `dict` plain object mapping lowercase names to bodies (arrays) or JS functions, `memory` a `Map` from name/address to value.
- **(8) Dependencies and call sites:** `runForth(source)` is the entry point; no in-scope caller actually invokes it (the CLI never runs Forth); `render.mjs` output and worm `.forth` files are its intended inputs but use `IF`/`THEN`/`ELSE`/`s"`/`has-token?`/`xor`, which are undefined here.
- **(9) Error handling:** Unknown word throws `Error('unknown word: …')`; underflow throws; missing `;` in a definition runs off the end of the token array (`tokens[++i]` becomes `undefined`, pushed into the body until an eventual `undefined !== ';'` loop ends at array exhaustion — actually the loop condition `tokens[++i] !== ';'` keeps pushing `undefined` past the end and never terminates? No — `tokens[++i]` beyond the array is `undefined`, `undefined !== ';'` is true, so the loop increments `i` indefinitely pushing `undefined` — an infinite loop on a missing `;`. Read from the code: `while (tokens[++i] !== ';') body.push(tokens[i]);` with no bounds check.)
- **(10) Termination conditions:** Main loop terminates when tokens are exhausted, provided every `:` definition has a `;` and user-word expansion terminates (no recursion depth limit — a self-referential word recurses until the JS stack overflows).
- **(11) Computational complexity:** O(tokens) for straight-line code; user-word expansion is O(total expanded tokens); dictionary lookup is O(1) amortised.
- **(12) Existing verification evidence:** None in scope — no tests; the interpreter cannot run its own renderer's output (missing control flow).
- **(13) Janet integration strategy:** Translate the stack machine to Janet directly (arrays for stacks, a table for the dictionary, a table for memory); fix `over`, add bounds-checked definition parsing, add `IF`/`ELSE`/`THEN` (or reject them explicitly), and bound word-expansion recursion. No native interface needed; this is a pure Janet VM.

### K43 — K5 — S-expression parsing (deed rules and crawl data) (reader B)
- **Sources:** `funtan/deed_validator.hs` (`parseSExprs`), `funtan/deed_validator_bridge.mjs` (`tokenize`, `parseExpr`, `parseFuntan`); producers/consumers: `funtan/deed-rules.lisp`, `governance/deed-rules.lisp`, `orchestrator/shadow/constitution/arena.sexp`, `orchestrator/shadow/deeds/*.deed`, `orchestrator/shadow/worm/*.sexp` (injected data, parsed by regex in `bob-bridge`, not by these parsers).
- **(1) Input/output contracts:** Input an S-expression source string; output a list/tree of atoms/lists. Haskell: `[SExpr]` where `SExpr = Atom String | SList [SExpr]`. JS: nested arrays with strings, numbers, booleans.
- **(2) Mathematical definition:** Recursive-descent over the grammar: `expr := atom | '(' expr* ')' | '"' chars '"'`; atoms are maximal runs of non-space, non-paren characters; `;;` comments stripped to end of line (Haskell) or per-line regex (JS).
- **(3) Preconditions/postconditions:** Pre: balanced parentheses for well-formed input. Post: parse tree preserving order and nesting. Neither parser validates balance (see §9).
- **(4) Mutation/side effects:** None (pure).
- **(5) Numerical representation:** JS version coerces numeric-looking atoms with `Number(tok)`; Haskell keeps everything as `String` and converts later with `reads`.
- **(6) Overflow/precision behavior:** JS `Number` conversion may lose precision on long integers; Haskell `reads` fails to `Nothing` on malformed numbers (handled by `lookupFloat` defaulting).
- **(7) Memory ownership/layout:** Haskell builds immutable lists; JS builds nested arrays; both O(input size).
- **(8) Dependencies and call sites:** Haskell `loadDeedSpec` → `lookupList`/`lookupAtom`/`lookupFloat`/`lookupAtoms`; JS `loadFuntanSpec` → `extractSpec`; `bob-bridge` does NOT use a parser — it regex-extracts from sexps.
- **(9) Error handling:** Haskell: unbalanced input — `parseOne` on `(` calls `parseMany` which stops at `)` or end-of-string and then drops a `)` if present, silently accepting malformed input; empty input yields `[]`. JS: `parseExpr` returns `[null, pos]` past end; unmatched `)` is treated as an atom terminator; no error is ever raised.
- **(10) Termination conditions:** Both recurse on strictly shrinking input; terminate on all inputs (Haskell `stripComments` is also structurally recursive).
- **(11) Computational complexity:** O(n) in input length, O(depth) stack.
- **(12) Existing verification evidence:** None in scope; the two parsers disagree on number/boolean coercion (JS coerces, Haskell does not).
- **(13) Janet integration strategy:** Translate to a single Janet S-expression parser (peg or hand-rolled recursive descent) with explicit unbalanced-paren errors; use it for deed rules, arena schema, and deed files; keep the JS numeric coercion as an explicit, documented choice.

### K44 — K6 — Deed validation rule evaluation (V1–V8) (reader B)
- **Sources:** `funtan/deed_validator.hs` (`checkStructure`…`checkBlockedActions`, `validateDeed`), `funtan/deed_validator_bridge.mjs` (`validateDeed`); data `funtan/deed-rules.lisp` / `governance/deed-rules.lisp`.
- **(1) Input/output contracts:** Input a deed (agent id, allowed/restricted action lists, trust score, seal string, expiry unix seconds, status, escalation authority) + a `DeedSpec`; output a validation record (`valid` boolean, first-failure reason, per-check pass/fail + message). Haskell prints `key=value` lines; JS returns `{valid, errors, spec, deed}`.
- **(2) Mathematical definition:** Conjunction of 8 predicates: V1 agent non-empty ∧ allowed non-empty; V2 `allowed ∩ restricted = ∅`; V3 `specMin ≤ score ≤ specMax` (defaults 0.01–1.0); V4 `len(seal) ≥ 64 ∧ all hex`; V5 authority claims require `authority-model = role-based`; V6 expiry present, `now ≤ expires_at`, status ∈ status-values ∧ status = active; V7 seal covers the 7 integrity fields; V8 no globally-blocked action in allowed. Haskell V8 uses prefix matching; JS uses exact matching.
- **(3) Preconditions/postconditions:** Pre: trust score and seal already passed smart constructors in Haskell (`mkTrustScore`/`mkValidSeal`); spec loaded (defaults on failure). Post: `valid` true iff all 8 checks pass; `reason` is the first failing check's message or `ALL_CHECKS_PASSED`.
- **(4) Mutation/side effects:** None in the checks; Haskell `main` reads stdin lines and prints results.
- **(5) Numerical representation:** Trust score is a double; expiry is an integer unix timestamp; seal length is a character count.
- **(6) Overflow/precision behavior:** Double comparison at the 0.01/1.0 bounds (exact for these decimal literals in binary? 0.01 is not exact in binary — boundary scores within 1 ulp of 0.01 could compare either way; no epsilon is used). No integer overflow (arbitrary-precision `Integer` in Haskell; JS `Number` in the bridge).
- **(7) Memory ownership/layout:** Small fixed records; lists of short strings.
- **(8) Dependencies and call sites:** `loadDeedSpec`/`extractSpec` supply the spec; `validateDeed` is the single entry point in both implementations; the Rust runtime (out of scope) is the claimed caller of the Haskell binary.
- **(9) Error handling:** Smart-constructor failures short-circuit with `V3:TRUST_BELOW_MIN/ABOVE_MAX` or `V4:NO_SEAL/SEAL_TOO_SHORT/SEAL_NOT_HEX`; `main` uses `read` on the score/expiry lines, which throws on malformed input (no handling); `nowTs` is hardcoded 0 so V6 expiry is advisory only; V7 cannot fail (hardcoded list compared to itself).
- **(10) Termination conditions:** Eight fixed checks over small lists; always terminates.
- **(11) Computational complexity:** O(a + r + b) where a = allowed actions, r = restricted, b = blocked list (set intersection is O(a×r) via `intersect`).
- **(12) Existing verification evidence:** None in scope — no tests; the two implementations disagree on V8 semantics and on expiry enforcement, and V6/V7 are vacuous as written.
- **(13) Janet integration strategy:** Translate as one pure Janet validator over Janet tables, taking the stricter semantics (exact-match blocked actions, real `now` passed in by the caller, real seal-coverage check against the deed's declared covered fields); keep the V1–V8 check codes as the output vocabulary. No native interface needed.

### K45 — K7 — WebSocket frame codec (orchestrator relay) (reader B)
- **Sources:** `governance/agents/orchestrate.mjs` (`encodeWsFrame`, `decodeWsFrame`, `acceptHandshake`).
- **(1) Input/output contracts:** Encode: input a UTF-8 string; output a `Buffer` with opcode `0x81` (text) and a length header. Decode: input a `Buffer`; output `{text}` or `{close: true}` or `null` (incomplete). Handshake: input an HTTP request string containing `Sec-WebSocket-Key`; output the `101 Switching Protocols` response with `Sec-WebSocket-Accept`.
- **(2) Mathematical definition:** RFC 6455 framing: payload < 126 → 2-byte header; ≤ 0xffff → `126` + 16-bit big-endian length; else `127` + 64-bit big-endian length. Accept key: `base64(SHA-1(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"))`. Decode unmasks with the 4-byte mask XORed cyclically (`payload[i] ^= mask[i % 4]`).
- **(3) Preconditions/postconditions:** Pre: encode input is a string; decode input starts with a complete frame header. Post: encoded frame is a valid text frame; decoded text is the unmasked UTF-8 payload.
- **(4) Mutation/side effects:** None in the codec; the relay mutates `relaySockets` and writes frames to sockets.
- **(5) Numerical representation:** Lengths as unsigned 16/64-bit big-endian; `BigInt` for the 64-bit length on encode; `Number(readBigUInt64BE)` on decode (precision loss above 2^53 — irrelevant for this relay).
- **(6) Overflow/precision behavior:** Payloads over 2^53 bytes would lose precision on decode; the encoder uses `Buffer` lengths, so no overflow in practice. Masked/unmasked and fragmented frames: decode assumes a single complete frame in the buffer and returns `null` otherwise; any bytes after the first frame are discarded by the caller (`pending = Buffer.alloc(0)`).
- **(7) Memory ownership/layout:** `Buffer` allocations per frame; the relay accumulates `pending` by `Buffer.concat` on each chunk.
- **(8) Dependencies and call sites:** `startRelay` (TCP server on 127.0.0.1, `ORCHESTRATE_WS_PORT`), `writeJsonLine` (broadcasts tick JSON to relay sockets), `handleRelayMessage` (dispatch gating).
- **(9) Error handling:** Missing `Sec-WebSocket-Key` → socket destroyed; incomplete frame → `null` (caller waits for more data); close opcode `0x8` → `{close: true}`; malformed JSON in a message is swallowed (`try/catch` → return).
- **(10) Termination conditions:** Encode/decode are single-pass; the relay loop is event-driven and runs until process exit.
- **(11) Computational complexity:** O(payload) per frame; unmasking is O(payload).
- **(12) Existing verification evidence:** None in scope — no tests; the single-frame assumption means pipelined frames lose data.
- **(13) Janet integration strategy:** Implement the frame codec in pure Janet over buffers, with SHA-1 from a real minimal native interface; the TCP server itself needs a native socket interface — keep the codec in Janet and the socket loop behind that interface; fix the remainder-discard bug (return consumed length + leftover buffer).

### K46 — K8 — EmojiScript stack virtual machine (reader B)
- **Sources:** `orchestrator/shadow/emojiscript.html` (`compile`, `execute`); spec references in `funtan/funtan-spec.lisp` (🔑 CapGate, 🧠 PolicyCheck, 🔒 Seal).
- **(1) Input/output contracts:** Input an EmojiScript source string (whitespace-separated emoji tokens); output a result value and final stack (`✅ Result: <v>\nStack: [...]`) or an error string. Compile output: a list of `{op, value?}` instructions with indices.
- **(2) Mathematical definition:** Stack machine over integers: Push `🔢<n>`; Add/Sub/Mul (binary, `a op b`); Div floored integer division; And/Or/Xor bitwise; Return halts. Documented but unimplemented: Jump/JumpIf (PC targets), Call, Alloc, Load, Store, CapGate.
- **(3) Preconditions/postconditions:** Pre: tokens are whitespace-separated. Post: stack top is the result; `Return` stops execution; end-of-tokens also stops (implicit halt).
- **(4) Mutation/side effects:** None beyond the local stack array; the page writes results into the DOM.
- **(5) Numerical representation:** JS doubles; bitwise ops coerce to 32-bit ints; `parseInt` on the digits token (no radix issues for decimal digits); Push is documented as i64 but implemented as a JS number.
- **(6) Overflow/precision behavior:** No checks: `parseInt` of a non-numeric token yields `NaN`, which propagates silently through arithmetic; division by zero throws `Error('Division by zero')`; stack underflow yields `undefined` operands (`undefined + n` → `NaN`).
- **(7) Memory ownership/layout:** A single JS array as the stack, owned by `execute()`; no heap/memory model (Alloc/Load/Store unimplemented).
- **(8) Dependencies and call sites:** Page buttons call `compile()`/`execute()`/`clear_all()`; `window load` auto-compiles. No other in-scope caller.
- **(9) Error handling:** `compile`/`execute` wrap in try/catch and display `❌ <message>`; unknown tokens are silently ignored in both functions; the shipped default example compiles to zero instructions (see inventory #27).
- **(10) Termination conditions:** Linear scan of tokens; halts on `↩️` or end of input. Jump is unimplemented, so no loops are possible in the shipped executor (the docs' `🔢0 ➡️` "infinite loop" example cannot run).
- **(11) Computational complexity:** O(tokens) time, O(stack depth) space.
- **(12) Existing verification evidence:** None — the page is labelled a "stub for Web"; the documented examples (`🔢40 🔢2 ➕ ↩️` → 42) do not execute as written.
- **(13) Janet integration strategy:** Translate the implemented opcodes (push/add/sub/mul/div/and/or/xor/ret) to a small Janet stack VM with explicit underflow and div-by-zero errors and integer (not double) arithmetic; treat Jump/Call/Alloc/Load/Store/CapGate as a separate, explicitly-unimplemented extension — do not claim the full 15-opcode set.

### K47 — K9 — Ed25519 signing + SHA-256 content hash (watermarking) (reader B)
- **Sources:** `governance/agents/watermark.mjs` (`getOrCreateKey`, `contentHash`, `sign`, `buildWatermarkBlock`, `watermarkFile`, `runtimeCheckJS`); also `governance/agents/metric-stream.mjs` (SHA-256 not used) — no; Ed25519 appears only here.
- **(1) Input/output contracts:** Input a file path + content; output the file with a prepended watermark comment block and a manifest entry `{filePath, contentSha, sig (truncated to 32 hex chars + '...'), ts}`. Key input/output: `getOrCreateKey` reads or generates `../.watermark-key.json` with an Ed25519 keypair (PEM pkcs8/spki).
- **(2) Mathematical definition:** `contentSha = SHA-256(content)` (hex); `sig = Ed25519_sign(privateKey, "ENTITY:file:contentSha:ts")` (hex); the block records entity, file basename, full SHA-256, first 32 hex chars of the signature, and ISO timestamp.
- **(3) Preconditions/postconditions:** Pre: file is UTF-8 text with a supported extension and does not already contain `SOVEREIGN_FINGERPRINT_BEGIN`. Post: file is rewritten with the block prepended (plus a JS runtime guard for JS/TS); manifest lists the mark.
- **(4) Mutation/side effects:** Rewrites every watermarked file in place; creates the key file (with the private key in plaintext JSON) on first run; writes `WATERMARK.MANIFEST.json`; seals a WORM event.
- **(5) Numerical representation:** Hashes/signatures as hex strings; timestamps ISO-8601.
- **(6) Overflow/precision behavior:** None (cryptographic primitives are exact); truncation of the signature to 32 hex chars in the block/manifest means the stored signature is not verifiable from the block alone (full signature is never persisted).
- **(7) Memory ownership/layout:** Whole file content held in memory as a string; key material held in a parsed JSON object.
- **(8) Dependencies and call sites:** `run()` → `collectFiles` → `watermarkFile` per file; `orchestrate.mjs` invokes `runWatermark({target: OUT})` per tick.
- **(9) Error handling:** Unsupported extension → skip (`null`); already-marked → skip; no error handling around key generation or file writes.
- **(10) Termination conditions:** One pass over the collected file list; terminates.
- **(11) Computational complexity:** O(total bytes) hashing + one Ed25519 sign per file; file walk is O(files).
- **(12) Existing verification evidence:** None in scope — no tests; no verification function exists for the watermark (nothing checks a signature).
- **(13) Janet integration strategy:** Keep hashing/signing behind a real minimal native interface (Ed25519 + SHA-256); implement the walk, skip-if-marked logic, and block emission in Janet; do not port the plaintext-private-key storage or the receipt-POST runtime guard without an explicit decision; add a verify function (absent in the original).

### K48 — K10 — ICP state-drift detection (hash comparison) (reader B)
- **Sources:** `governance/agents/icp-verifier.mjs` (`detectDrift`, `verifyOnce`, `queryCanisters`, `queryCanisterModule`).
- **(1) Input/output contracts:** Input: previous stored state (from `icp-state.json`) and a freshly fetched replica status; output `{drifted, prevHash?, currHash?, reason?}` and a status of `VERIFIED` / `DRIFT_DETECTED` / `offline`.
- **(2) Mathematical definition:** `stateHash = SHA-256(JSON.stringify(snapshot))` where snapshot = `{ts, replica, replicaStatus, canisterId, dfxCanisters}`; drift iff the new hash differs from the stored comparison value. Note the quirk read in the code: `detectDrift` is called as `detectDrift(prev?.hash, stateHash)` and then computes `sha256(prev)` — i.e. it compares `SHA-256(storedHashString)` against `SHA-256(snapshot)`, a hash-of-hash vs hash comparison, not stored-hash vs current-hash.
- **(3) Preconditions/postconditions:** Pre: a replica is reachable (`/api/v2/status` returns OK) or the run is recorded offline. Post: state file updated with the new hash and `driftDetected` flag; a drift seals a `drift-detected` event.
- **(4) Mutation/side effects:** Writes `icp-state.json`; seals WORM events; in loop mode exits the process (code 1) on drift.
- **(5) Numerical representation:** Hashes as hex strings; timestamps ISO-8601.
- **(6) Overflow/precision behavior:** None; `JSON.stringify` key order is fixed by construction, so the snapshot hash is stable for identical inputs except for the `ts` field, which changes every run — meaning the snapshot hash changes on every run even with no drift (the `ts` is inside the hashed snapshot), so `detectDrift` as written would report drift on the second run. Read from the code: `stateSnapshot` includes `ts: new Date().toISOString()` before hashing.
- **(7) Memory ownership/layout:** Small JSON objects; state file rewritten wholesale.
- **(8) Dependencies and call sites:** `verifyOnce` is called by `orchestrate.mjs:runTick` and by its own `run()` loop; `loadDfxConfig` reads a path outside the repo.
- **(9) Error handling:** Fetch failures (5 s timeout) fall through local → mainnet → `offline`; `read_state` POST returns only reachability, its body is ignored.
- **(10) Termination conditions:** Single-shot verify terminates; the loop repeats on `setInterval` until drift or process exit.
- **(11) Computational complexity:** O(snapshot size) hashing; one HTTP round-trip per check.
- **(12) Existing verification evidence:** None in scope — no tests, no recorded `icp-state.json`.
- **(13) Janet integration strategy:** Do not port the drift logic as-is — it is broken in two ways (timestamp inside the hashed snapshot; hash-of-hash comparison). Specify the corrected kernel for Janet: hash a canonical snapshot *without* the timestamp, compare stored hash to current hash directly; HTTP/CBOR replica access stays behind a real minimal native interface.

### K49 — K11 — Prolog gravity classification and governance gating (reader B)
- **Sources:** `orchestrator/shadow/constitution/gravity.pl` (classification rules); `governance/agents/orchestrate.mjs` (`queryGovernance`, `agentAllowed`, `statusAllowed`, `dispatchGate`, `prologAtom`) — the Tau-Prolog queries target `governance/shadow-orchestrator.pl`, which is not in scope, so only the query *shape* is read here.
- **(1) Input/output contracts:** Classification: input a gravity float + repo/gap identifiers; output a status atom (`alive`/`broken`/`orphan`), a gap message, a crawler assignment, or a numeric priority. Gating: input `(agent, phase)` / `(agent, status)` / `(dispatch-type, action)`; output a boolean (allow/deny).
- **(2) Mathematical definition:** Thresholds: `alive ⟺ G ≥ 0.6`; `broken ⟺ 0.3 ≤ G < 0.6`; `orphan ⟺ G < 0.3`. Priority facts: missing_wire 5, dead_page 4, local_only 3, github_only 3, no_tests 2, no_readme 1. Assignment: missing_wire/dead_page → AHMAD-BOT; the other four → EDUALC. Gating is a Prolog query that succeeds (answer ≠ false) or fails.
- **(3) Preconditions/postconditions:** Pre: `G` is a number; gap type is one of the six atoms. Post: exactly one status holds (thresholds partition the reals); exactly one crawler is assigned per gap type.
- **(4) Mutation/side effects:** `repo_gravity/3`, `classify_gap/3`, `assign_crawler/3` print (`write`/`nl`) as a side effect of proving; the orchestrator's gating has no side effects beyond the query.
- **(5) Numerical representation:** Prolog numbers (integers for priorities, floats for gravity); comparisons are exact on the threshold literals 0.6/0.3.
- **(6) Overflow/precision behavior:** None; floating comparison at the 0.6/0.3 boundaries uses Prolog's float equality semantics (a gravity of exactly 0.6 is alive).
- **(7) Memory ownership/layout:** Facts are static; queries allocate a Tau-Prolog session (`pl.create(1000)`) per call in the orchestrator — one session per query, discarded after.
- **(8) Dependencies and call sites:** `gravity.pl` is referenced by `deeds/bob.deed` (kernel prolog) but no in-scope code loads it — `bob-bridge` reimplements the same thresholds/priorities in JS. `orchestrate.mjs` loads `governance/shadow-orchestrator.pl` (out of scope) for `agent_allowed/2`, `status_verdict/3`, `dispatch_verdict/3`.
- **(9) Error handling:** A failed query resolves `false` (deny); a consult/query error rejects the promise and is caught by `runTick`'s try/catch, which seals a `tick-error` incident. `prologAtom` escapes backslashes and single quotes.
- **(10) Termination conditions:** All rules are non-recursive ground facts/threshold checks; queries terminate. (The session limit `1000` bounds inference steps in Tau-Prolog.)
- **(11) Computational complexity:** O(1) per classification/gate (table lookup + one comparison).
- **(12) Existing verification evidence:** None in scope — no tests; the Prolog file and the JS reimplementation agree on thresholds/priorities as read, but nothing executes either here.
- **(13) Janet integration strategy:** Translate the rules to Janet data (threshold constants + priority/assignment tables) and plain functions — do not embed a Prolog engine. If governance gating must stay Prolog, it needs a real minimal native interface to a Prolog engine; the classification half needs none.

### K50 — K12 — Repository metric aggregation (line/file counting + git stats) (reader B)
- **Sources:** `governance/agents/metric-stream.mjs` (`walk`, `walkSync`, `gitMetrics`, `run`).
- **(1) Input/output contracts:** Input a repo root path; output a metrics object `{generated, agent, repo, summary: {totalFiles, totalLines, languages, probabilisticErrors, auditedInMs}, git: {commits, lastCommit: {hash, date, msg}, authors, velocity7d}, byLanguage: [{lang, files, lines}…], headline}` written to `public/metrics.json`.
- **(2) Mathematical definition:** Per-language aggregation: `files_lang = count of files with a mapped extension`, `lines_lang = Σ line counts`; totals are sums over languages; `velocity7d = count of commits in the last 7 days`; `authors = count of lines in `git shortlog -sn HEAD``; `probabilisticErrors = 0` (constant). Ranking is descending by lines.
- **(3) Preconditions/postconditions:** Pre: the repo path is readable; `git` is available for git stats (failures yield zeros/nulls). Post: metrics JSON written; language ranking is sorted descending by lines.
- **(4) Mutation/side effects:** Writes `public/metrics.json`; seals a WORM event; reads the whole tree.
- **(5) Numerical representation:** Integer counts; line counts from `wc -l` (async `walk`) or `text.split(/\r\n|\r|\n/).length` (sync `walkSync` — counts one extra line for a trailing newline vs `wc -l`).
- **(6) Overflow/precision behavior:** No overflow risk; the two line-count methods disagree by one on files ending with a newline. `parseInt` of `wc -l` output falls back to 0 on failure.
- **(7) Memory ownership/layout:** Accumulator object `{byLang, files, totalLines}` mutated during the walk; file contents are read fully into memory one at a time in `walkSync`.
- **(8) Dependencies and call sites:** `run()` (called by `orchestrate.mjs:runTick` and directly); `gitMetrics` shells out to git; the async `walk` is dead code (its recursive call is not awaited) and `run()` uses `walkSync`.
- **(9) Error handling:** Unreadable directories/files are skipped silently (`try/catch` → continue); git failures yield `{commits: 0, lastCommit: null, authors: 0, velocity7d: 0}`; the async `walk` interpolates the file path into a shell string for `wc -l` (injection surface, but that function is unused).
- **(10) Termination conditions:** Recursive walk terminates on a finite tree (no cycle handling for symlinked directories — a symlink loop would recurse indefinitely in `walkSync`, since `statSync` follows links and there is no visited-set).
- **(11) Computational complexity:** O(total bytes) for line counting + O(files) traversal; git commands are O(commits).
- **(12) Existing verification evidence:** None in scope — no tests; `walk` vs `walkSync` disagree on line counts.
- **(13) Janet integration strategy:** Translate the walk + aggregation to Janet with explicit symlink-cycle protection and a single line-count definition; git statistics come from a real minimal native interface (or are dropped). No other native dependency.

---

## Audit summary (counts)

- Files in list: 88. Read in full: 88. Blocked/unreadable: 0.
- Audit status: verified 1 (`governance/deed-rules.lisp`, byte-identical twin); inspected 87.
- Injected content: 48 files under `orchestrator/shadow/worm/` (3 crawl/handshake sexp, 3 JSON, 21 `Project.lisp`, 21 `graveyard.forth`).
- Kernels documented: 12 (K1–K12). No tensor/matrix, attention, quantization, SIMD, or GPU kernels exist in this scope.
- Synthesis tallies (counted from the inventory entries): translated 19, consolidated 2, retained 17, not applicable 50 (48 worm files + injector + worm-fork-inject; total 19+2+17+50 = 88).

### K51 — K1 — Lisp tree-walking evaluator (backend/lisp-rs/eval.rs, word.rs builtins 0–14) (reader C2)
1. Input/output: input Word expression + frame_id (u32) + mutable heap/symbols/env; output Result<Word, EvalError>. Self-evaluating Nil/Bool/Int/Str/Builtin/Closure/Agent/Trust return as-is.
2. Math definition: standard Lisp eval: symbol → env lookup; (quote x) → x unevaluated; (if c t [e]) → branch on is_truthy (only Nil and #f are false); (lambda params body) → Closure{params,body,env_id=current frame}; (define s v)/(set! s v) → define/set in frame; (begin …) → last value; (let ((s v)…) body) → child frame, bindings evaluated in parent frame; (cond …), (and …) short-circuit, (or …) short-circuit; else application: eval head, eval args left-to-right, apply.
3. Pre/postconditions: pre: heap ptrs valid (BadPtr otherwise), depth ≤ 512; post: returned Word is a value (no unevaluated Cons unless quoted); env mutated only by define/set!/lambda-call frames.
4. Mutation/side effects: allocates heap cells (cons/list/closure application), defines/sets env bindings, `print` writes to stdout; no other I/O.
5. Numerical representation: integers are i64 only; no floats, rationals, or bignums anywhere in the evaluator.
6. Overflow/precision: `+`/`*` fold with plain `+`/`*` (wrapping in release, panic in debug — no checked ops read); `-` is 1-or-2 args (unary negation, binary subtract); `/` is 2 args, Rust truncating i64 division, DivZero error on divisor 0; `<`/`>` are 2-arg i64 compares returning Bool; `eq?` is structural Word equality over all args pairwise (windows(2).all).
7. Memory ownership/layout: expressions are heap-allocated Cons chains (car_ptr, cdr_ptr : u32 indices into Heap.cells); closures hold heap ptrs to params/body + env frame id; evaluator borrows heap/symbols/env mutably.
8. Dependencies/call sites: depends on Heap (K3), EnvStore (K4), SymbolTable/Word (K4); called by LispMachine.eval_expr/eval_str (K32) and Repl.eval_line (K17). Builtin opcodes 0–14: cons, car, cdr, +,-,*,/, eq?, null?, atom?, list, not, print, <, >.
9. Error handling: EvalError enum: Unbound(name), TypeError{expected,got}, Arity{form,expected,got}, BadPtr(u32), DivZero, StackOverflow, Parse(String). Unknown builtin opcode → TypeError "known builtin". Applying a non-closure/non-builtin → TypeError.
10. Termination: depth counter incremented per eval() call, StackOverflow when depth > 512 (MAX_DEPTH); note eval() checks `depth > MAX_DEPTH` before incrementing, so max nesting is 512. No fuel/time bound; infinite recursion is cut only by depth.
11. Complexity: O(depth) stack; eval_args is O(n) per call; list_head is O(1); bind_params is O(1) (see defect below); apply_builtin arithmetic O(n) in arg count.
12. Verification evidence: no tests in eval.rs as read. Read defects: bind_params binds ONLY the first parameter of a Cons param list (`args.into_iter().next()`, comment: "full variadic support in Phase 2") — multi-param lambdas silently drop args after the first; a bare Symbol param binds the whole arg list via make_list. eval_let allocates the bindings word twice (dead `bind_ptr` block). eval_if treats `rest2 != 0` as "else present" — heap ptr 0 is the empty-list sentinel, so a list at ptr 0 is misread. These defects are part of the spec a Janet port must decide on explicitly (reproduce vs fix).
13. Janet strategy: single Janet evaluator over native Janet values (no heap indices); special forms as a dispatch table; builtins as a fn table keyed by name; i64 arithmetic via Janet integers with explicit overflow policy (choose checked vs wrapping and record it); depth limit 512 preserved as a parameter; bind_params defect NOT reproduced — bind all params, and record the divergence from the Rust text.

### K52 — K2 — Lisp s-expression parser (backend/lisp-rs/parser.rs) (reader C2)
1. Input/output: input &str source + &mut SymbolTable + &mut Heap; output Result<Word, EvalError> (heap-allocated Cons tree).
2. Math definition: tokenize → recursive-descent parse: `(` … `)` → proper list Cons(a,Cons(b,…,Nil)); `'` → (quote x); `#t/#f/true/false` → Bool; `nil/null` → Nil; i64 literal → Int; `"…"` → Str(interned); builtin name → Builtin(opcode) before symbol interning; else Symbol(interned).
3. Pre/postconditions: pre: none (any string accepted); post: returned Word is Nil for empty input, or a fully heap-allocated tree; pos consumed exactly one top-level expression (trailing tokens after the first expression are silently ignored — parse_and_alloc parses one expr only).
4. Mutation/side effects: interns symbols/strings (SymbolTable grows monotonically, ids never reused); allocates heap Cons cells; no I/O.
5. Numerical representation: integer literals parsed as i64 via Rust parse; overflow → falls through to Symbol (a too-large literal becomes a symbol, read observation).
6. Overflow/precision: no float literals; string literals have no escape handling (a `\"` inside a string toggles in_string off/on); unterminated string swallows the rest of the input as one token.
7. Memory ownership/layout: every list element is heap-allocated (item ptr + rest ptr per element); quote lowers to 4 allocations (quoted, Nil, Cons(quoted,Nil), Cons(sym,rest)).
8. Dependencies/call sites: depends on Heap (K3), SymbolTable (K4), builtins table (K1); called by LispMachine.eval_str (K32) via parse_and_alloc; `parse` is a thin wrapper over parse_and_alloc.
9. Error handling: unbalanced `(` → Parse("unexpected end in list"); stray `)` → Parse("unexpected ')'"); empty input → Ok(Nil). No error for trailing garbage.
10. Termination: recursion depth = nesting depth of the input; no depth cap read — deeply nested input can stack-overflow the parser.
11. Complexity: O(n) tokens, O(n) heap allocations; tokenize is a single char scan.
12. Verification evidence: no tests in parser.rs as read. Doc comment claims an earlier duplicate parse path returning placeholder Cons(0,0) cells "is removed" — no such path exists in the file as read.
13. Janet strategy: Janet reader producing native Janet values (lists, symbols, keywords for builtins or a dispatch table); preserve the token rules (quote lowering, builtin-before-symbol, i64-only literals, no string escapes) and the documented divergences (trailing tokens ignored, oversized literal → symbol) as explicit decisions; add a nesting-depth cap.

### K53 — K3 — Lisp agent heap, mark-and-sweep (backend/lisp-rs/heap.rs) (reader C2)
1. Input/output: alloc(Word) → u32 cell index; get/get_mut(ptr) → Option<&Word>; mark(ptr); sweep() → usize freed; stats() → HeapStats.
2. Math definition: cells: Vec<Word> + marks: Vec<bool> + free_list: Vec<u32> (LIFO stack of freed indices). alloc reuses a free-list index (mark cleared) or appends. mark is recursive over Cons car/cdr and Closure params/body (env_id skipped — not a heap ptr). sweep replaces every unmarked non-Nil cell with Nil, pushes its index to the free list, clears all marks; returns freed count.
3. Pre/postconditions: pre: ptr < cells.len() for get (else None); post: alloc returns a stable index until swept; swept cells read back as Nil until reused.
4. Mutation/side effects: mutates cells/marks/free_list/alloc_count/gc_count; no I/O. Note: alloc_count increments even on free-list reuse.
5. Numerical representation: ptrs are u32 indices; alloc_count/gc_count are u64; no numeric values stored in the heap itself (Words are enum values).
6. Overflow/precision: cell index is u32 — a heap beyond 2^32 cells would overflow the index cast (not reachable in practice); no arithmetic on values.
7. Memory ownership/layout: heap owns all Words; Cons cells store (car_ptr, cdr_ptr); freed cells are Nil placeholders, not compacted — the vec only grows.
8. Dependencies/call sites: used by evaluator (K1), parser (K2), EnvStore.mark_roots (K4), LispMachine.gc/checkpoint (K32/K5). No external deps beyond serde.
9. Error handling: get returns None for out-of-range ptrs (callers map to BadPtr); mark silently ignores out-of-range ptrs; sweep never fails.
10. Termination: mark recursion depth = longest Cons/Closure chain — can stack-overflow on a deep list (no visited-set beyond the mark bit; the mark bit itself prevents re-marking, so cycles terminate).
11. Complexity: alloc O(1) amortised; mark O(live cells); sweep O(total cells); stats O(1) except live_cells computed as len − free_list.len() (counts Nil placeholders as live if never swept — read observation: live_cells is an over-count after free-list reuse cycles).
12. Verification evidence: no tests in heap.rs as read.
13. Janet strategy: no Janet heap needed — Janet GC owns values; keep the mark/sweep + free-list semantics only as the spec for any Janet-side persistent heap/snapshot format (K5); the u32-ptr encoding is dropped in favour of native references.

### K54 — K4 — Lisp environment store + word/symbol model (backend/lisp-rs/env.rs, word.rs) (reader C2)
1. Input/output: EnvStore: new/extend(parent)→frame id, get(frame,sym)→Option<Word>, define(frame,sym,val), set(frame,sym,val), frame(id); SymbolTable: intern(name)→u32, name(id), intern_str(s)→u32, str_val(id). Word: tagged enum (Nil/Bool/Int/Symbol(u32)/Cons(u32,u32)/Closure{params,body,env_id}/Agent(u32)/Trust(u32)/Builtin(u8)/Str(u32)).
2. Math definition: frames are a flat HashMap<u32, EnvFrame> with parent_id links; frame 0 is global. get walks the parent chain. define writes only the named frame. set walks up to the first frame containing the symbol and writes there, else defines in the given frame. Symbols/strings are interned bidirectionally (name↔id, id = insertion order). is_truthy = not Nil and not #f; is_atom = not Cons.
3. Pre/postconditions: pre: frame ids from extend/new (unknown frame → get returns None, define/set silently no-op except set's fallback define which also no-ops on unknown frame); post: ids are stable forever (never reused, never removed).
4. Mutation/side effects: HashMap inserts; mark_roots marks all binding values in all frames into the heap (K3). No I/O.
5. Numerical representation: symbol/string ids u32 (insertion order); frame ids u32 (next_id from 1, global = 0); Int is i64; Agent/Trust are opaque u32 record ids with no backing store in scope.
6. Overflow/precision: u32 id counters wrap after 2^32 interns (not reachable in practice); HashMap iteration order is nondeterministic (mark_roots order varies — no semantic effect as read).
7. Memory ownership/layout: EnvStore owns frames; SymbolTable owns two Vec<String> + two HashMaps; Closure captures env_id by value (frame ids are never freed, so captured frames live forever — a leak by design as read: "Frames are never mutated after creation (except the global frame)").
8. Dependencies/call sites: used by evaluator (K1), parser (K2), machine (K32), world dumps (K5, serialised via serde).
9. Error handling: lookups return Option/None (callers map to Unbound); no errors raised here. mark_word marks only Cons car/cdr and Closure params/body — Symbol/Str/Agent/Trust values contribute no heap roots.
10. Termination: get/set walk at most the frame-chain depth; intern is O(1) amortised.
11. Complexity: get/set O(chain depth) hash lookups; intern O(1); mark_roots O(all bindings).
12. Verification evidence: no tests in env.rs or word.rs as read.
13. Janet strategy: Janet tables for frames (parent links as values) + Janet symbols/keywords natively (no interning table); Agent/Trust become Janet records/tables only if a backing store is defined — otherwise keep them as opaque tagged values with no operations, as in the Rust text.

### K55 — K5 — World dump / vault / checkpoint chain (backend/lisp-rs/world.rs, machine.rs checkpoint/restore) (reader C2)
1. Input/output: WorldDump::new(tick, heap, symbols, env, prev_seal, agent_id) → dump with seal; verify() → bool; to_bytes/from_bytes JSON; WorldVault.seal_dump(dump) → Result<String seal>; LispMachine.checkpoint(reason) → Result<String seal>; restore(dump) → LispMachine.
2. Math definition: seal = hex(SHA-256(JSON {tick, heap_len: stats.total_cells, live_cells, prev_seal, timestamp_ms, agent_id})) — note the seal covers STATS ONLY, not the heap contents (comment: "Full heap hash would be computed here in production… For Phase 1 we hash the stats + tick"). verify() recomputes and compares. seal_dump wraps {type:"world_dump", tick, seal, agent_id, timestamp_ms, heap_stats{total_cells, live_cells}} as JSON and appends to a Chain (crate::chain — missing in scope), taking seal_hash() or falling back to dump.seal. checkpoint chains prev_seal = vault.latest().seal, then tick += 1 after sealing.
3. Pre/postconditions: pre: none; post: dump sealed and stored in vault.dumps (in-memory Vec); tick incremented by checkpoint; restore sets tick = dump.tick + 1 with a FRESH empty vault ("the chain will be separate").
4. Mutation/side effects: clones the entire heap/symbols/env per dump (full snapshot, not incremental); appends to in-memory vault + chain; timestamp from wall clock (ms).
5. Numerical representation: tick u64; timestamp_ms u64 (SystemTime millis, unwrap_or_default → 0 on clock error); stats counts are usize.
6. Overflow/precision: timestamp_ms cast `as u64` from u128 millis (truncates on 64-bit overflow, far future); seal is a 64-hex-char string.
7. Memory ownership/layout: WorldDump owns cloned Heap/SymbolTable/EnvStore (serde-serialisable); vault owns Vec<WorldDump> + a Chain; restore moves the dump's heap/symbols/env into the new machine.
8. Dependencies/call sites: depends on Heap (K3), EnvStore (K4), SymbolTable (K4), sha2, hex, serde_json, and the missing crate::chain (Chain::new/append/seal_hash/length/verify); called by machine.checkpoint (K32), Repl (K17, "seal!" and exit), tests test_world_dump_seal/test_vault_chain.
9. Error handling: verify() is a bool (no error detail); seal_dump errors propagate ChainError; checkpoint propagates it; compute_seal uses unwrap_or_default on JSON serialisation (empty string on failure, still hashed).
10. Termination: snapshot cost is O(heap size); chain append O(1) amortised (per the missing Chain's presumed design — not verifiable in scope).
11. Complexity: checkpoint is O(heap + symbols + env) clone + O(1) seal; at_tick is O(dumps) linear scan; latest O(1).
12. Verification evidence: tests test_world_dump_seal (verify true, seal non-empty) and test_vault_chain (seal is 64 hex chars, chain_length 1, verify_chain true) — but they exercise the missing Chain module, so they cannot run as the crate stands (read observation). The stats-only seal means two different heaps with identical stats/tick/agent/timestamp verify identically — a collision-by-construction the Janet port must fix (hash the serialised heap).
13. Janet strategy: Janet snapshot = deep-copy/freeze of machine state (table + values) serialised deterministically; seal = SHA-256 over the FULL serialised snapshot (not stats); chain = the K28 bifrost-style append-only log (one Janet seal-chain design consolidating this, K14, and the JS worm chains); restore creates a new machine at tick+1 with a fresh chain, as read.

### K56 — K6 — FORGE collision registry (backend/lisp-rs/forge.rs) (reader C2)
1. Input/output: record(agent_a, agent_b, input, conflict_type, resolution_winner) → CollisionRecord; pair_history(a,b) → Vec<Record>; pair_entropy(a,b) → f64; total_collisions() → usize; recent(n) → Vec<Record> newest-first; audit() → Vec<u64> corrupted ids.
2. Math definition: pair key = alphabetical sort of the two agent names joined with ":". count per pair increments per record; entropy_cost = weight × log2(count+1) where weight is Incompatible 1.0, Contradictory 0.6, Silent 0.4. input_hash = SHA-256(input bytes) — the input itself is never stored. seal = decision_seal("id|a|b|input_hash|Debug(conflict_type)|winner|entropy_cost:.6|timestamp") — decision_seal is crate::decision_seal, missing in scope, so the seal algorithm is not verifiable from this file (read observation).
3. Pre/postconditions: pre: none (any strings accepted); post: record appended immutably (records Vec only grows); ids monotonic from next_id = 0 (RegistryInner is Default-derived: empty records, empty pair_counts, next_id 0).
4. Mutation/side effects: Mutex-guarded in-memory registry; timestamp = chrono Utc::now RFC 3339 (chrono is not in Cargo.toml deps — read observation); no I/O, no persistence.
5. Numerical representation: id u64; entropy f64; timestamp ISO-8601 string; seal hex string.
6. Overflow/precision: entropy uses f64 log2; cost formatted to 6 decimals inside the seal preimage; count is a per-pair integer (HashMap value type not shown — presumed u64/usize).
7. Memory ownership/layout: ForgeRegistry wraps Arc<Mutex<RegistryInner>> (records Vec + pair_counts map + next_id); records cloned on return.
8. Dependencies/call sites: depends on sha2, chrono (undeclared), serde, and the missing crate::decision_seal; no callers in the 167-file scope as read.
9. Error handling: record() locks with .unwrap() (panics on poisoned mutex); audit() recomputes compute_seal per record and returns the ids whose stored seal differs.
10. Termination: all operations are O(records) or O(1); no loops over unbounded input except audit's full scan.
11. Complexity: record O(1) amortised; pair_history/pair_entropy O(records); recent O(n); audit O(records × seal cost).
12. Verification evidence: tests record_is_sealed (seal is 64 hex chars), pair_is_canonical (pair sorted), entropy_grows_with_collisions (second Incompatible record costs more than the first), audit_passes_on_clean_registry, total_collisions_count — all read in full. The seal depends on the missing decision_seal, so seal-related tests cannot run as the crate stands.
13. Janet strategy: Janet table registry (pair-keyed counts + record list); entropy formula ported exactly (weights + log2(count+1)); input hashed, never stored; seal = SHA-256 over the same pipe-joined preimage with a documented seal fn (decision_seal replaced by an explicit Janet fn, recorded as a divergence).

### K57 — K7 — FORGE generation engine (backend/lisp-rs/forge_engine.rs) (reader C2)
1. Input/output: parse_intent(raw_intent, district, requester) → ForgeRequest; execute(req) → ForgeOutput {request_id, shard, objects, behavior_script, economic_rules, seal, worm_id, build_ms, ts}; SettlementPressure.highest_priority() → GenerationKind.
2. Math definition: classify_intent lowercases the intent and matches keyword sets in fixed priority order: tax/market/trade/economy/bank → Economy; arena/combat/fight/war → Conflict; forest/river/nature/farm → Ecosystem; road/bridge/portal/gate → Infrastructure; festival/event/celebration → Event; hall/community/gather/social → Social; else Structure. extract_rate finds "keyword%" then scans backwards for a number (digits/'.'), or any whitespace token in (0,100] near the keyword, returning rate/100. Economy build: tax_rate default 0.02; market object attributes trade_volume 0.0, tax_rate; forge_rewrite on_trade "price > 0" → "apply_tax(rate); seal_ledger(); emit_to_vault()"; vault balance 0.0; Tax rule sealed SHA-256("TAX:{rate}:{req.ts}"); script embeds TAX_RATE and a Lua on_trade (tax = price*TAX_RATE; ledger:seal; vault:deposit). highest_priority picks the max of 5 pressures (population→Social, trade→Economy, conflict→Conflict, scarcity→Infrastructure, culture→Structure) via partial_cmp().unwrap() (panics on NaN).
3. Pre/postconditions: pre: any intent string; post: output appended to engine.generations; shard/objects/rules are fresh values.
4. Mutation/side effects: pushes to generations Vec; timestamps from wall clock (ms); no I/O. build_* fns call WorldShard::spawn/forge_patch and ObjectDna::new/forge_rewrite — both from super::object_dna / super::world_shard, which do NOT exist in scope (read observation), so the shard/object construction is unverifiable here.
5. Numerical representation: tax_rate f64; build_ms u64 (ts−t0, wrapping? plain subtraction — underflow panics in debug if clock goes backwards); ts u64 ms.
6. Overflow/precision: rate/100.0 float division; script prints tax_rate*100.0 as a Rust float (no rounding); seal ids truncate SHA-256 hex to 12 (FREQ-) / 16 (WORM-FORGE-) / 10 (ERULE-) uppercase chars.
7. Memory ownership/layout: ForgeEngine owns Vec<ForgeOutput>; request seal = hex(SHA-256("FORGE-REQ:{kind:?}:{district}:{requester}:{ts}")); output seal = hex(SHA-256("FORGE-OUT:{req.id}:{shard.id}:{ts}")).
8. Dependencies/call sites: depends on the missing object_dna/world_shard modules, sha2, hex (hex not in Cargo.toml deps — read observation); no callers in scope as read.
9. Error handling: no Result returns — execute always succeeds (as far as the read code goes); extract_rate returns None → default 0.02; classify never fails; highest_priority panics on NaN pressure values.
10. Termination: string scans are O(intent length); no loops over unbounded data.
11. Complexity: O(intent length) per request; generations Vec grows unboundedly.
12. Verification evidence: tests test_parse_economy_intent, test_forge_builds_economy_shard, test_forge_conflict_arena, test_settlement_pressure_priorities (names read at lines 368–401; bodies not fully read). Cannot run as the crate stands (missing modules).
13. Janet strategy: Janet port of classify/extract_rate/highest_priority + the seven build_* template generators as pure data constructors (shard/object/rule tables + script strings); the missing WorldShard/ObjectDna types must be defined from scratch in Janet (record the gap — no Rust definition exists in scope to translate); seals via SHA-256 with the same preimage formats.

### K58 — K8 — HolyC mini-interpreter (backend/lisp-rs/holyc_interp.rs) (reader C2)
1. Input/output: exec(src) → HolyCResult {freq_hz: Option<u64>, value: HolyCValue, log: Vec<String>, seal: String}; exec_lines(src) → same (last non-empty line's value); inject_var(name, i64).
2. Math definition: HolyCValue = Int(i64) | Str(String) | Void. Statements, checked in order: Print("…") → eval inner, log "[HolyC::Print] {val}", Void; FreqAnchor(hz) → aligned = now_subsec_nanos % (1_000_000_000 / max(hz,1)), log hz + drift_ns, set __freq_hz, return Int(aligned); JitCompile("expr") → eval, cache as __jit_<first 8 hex of SHA-256(inner)>, log, return result; name=expr → eval, store, log "[HolyC::Assign] name = val"; else bare expression. Expressions: "…" string literal; variable lookup; i64 parse; else binary op via find_binop (scans ops +,-,*,/,% with rfind in that order — so the LAST occurrence of the first-listed operator wins, e.g. "a-b+c" splits on '+' first): +,-,* plain i64, / and % yield 0 on divisor 0; to_i64 maps Str via parse unwrap_or 0, Void → 0; unresolved → Str("[unresolved: {s}]").
3. Pre/postconditions: pre: any string; post: vars map mutated; log appended; seal = first 16 hex of SHA-256 over log lines joined with "\n".
4. Mutation/side effects: vars HashMap + log Vec mutated; wall-clock read for FreqAnchor; no other I/O.
5. Numerical representation: Int is i64; freq_hz u64; aligned drift is u64 nanoseconds cast to i64.
6. Overflow/precision: `+`/`-`/`*` are plain i64 ops (wrapping in release, panic in debug); 1_000_000_000 / hz.max(1) is integer division; hz from a non-Int expr defaults to 1618.
7. Memory ownership/layout: HolyCInterp owns vars: HashMap<String, HolyCValue> + log: Vec<String>; results clone values out.
8. Dependencies/call sites: depends on sha2, std time; no callers in scope as read (holyc_mod.rs declares `pub mod interp;` — the file is holyc_interp.rs, and lib.rs declares `pub mod holyc;` with no holyc/ dir, so the module path itself is broken as read).
9. Error handling: no errors — every input produces a value (unresolved → Str, div-by-zero → 0, bad int → 0). strip_call requires the string to start with "Name(" and end with ")".
10. Termination: eval_expr recurses on binary-op splits; each split strictly shortens both sides, so it terminates; exec_lines is O(lines).
11. Complexity: O(n) per statement plus O(log lines) hashing for the seal; find_binop is O(n) per operator (5 rfind scans).
12. Verification evidence: tests test_print, test_arithmetic, test_assign_and_read, test_freq_anchor (names read at lines 233–255; bodies partially read). Note: this is NOT a HolyC compiler — it is a tiny statement interpreter for Print/FreqAnchor/JitCompile/assign/expr only; no control flow, functions, or types.
13. Janet strategy: Janet port as a small statement interpreter over a Janet table of vars + log vector; preserve the exact quirks (div/mod-by-zero → 0, unresolved → "[unresolved: …]" string, rfind operator precedence, 16-hex seal, 1618 Hz default); FreqAnchor needs a nanosecond clock source in Janet.

### K59 — K9 — miniKanren relational evaluator evalo + unify (backend/relational-engine/relational-refinement-engine.mjs, evalo.mjs, Refinement.hs) (reader C2)
1. Input/output: evalo(expr, env, val, s=EMPTY, depth=0) is a generator yielding substitutions (plain JS objects mapping "_.N" → value); unify(u, v, s) → new substitution or FAIL (null); walk(u, s) follows "_.N" chains; fresh(f) binds a fresh "_.N"; lookupo(sym, env, val, s) → substitution or FAIL; reify(v, s) → ground value. The two .mjs files each carry their own copy of walk/unify/conde/fresh (near-identical; evalo.mjs has no evalo/lookupo/reify, RRE has no processTag).
2. Math definition: 4-clause relational evaluator. Clause 1 (symbol): lookupo walks env entries [k, v] (env is an array of 2-element arrays), unifying sym with k then val with v. Clause 2 (number/boolean literal): unify(expr, val). Clause 3 (lambda): unify expr with ["lambda", [x], body] (fresh x, body) and val with ["closure", x, body, env] — single-param lambdas only. Clause 4 (2-element application): fresh x/body/envPrime/arg; evalo e1 against ["closure", x, body, envPrime]; evalo e2 against arg; evalo body in [[x, arg], ...envPrime] against val. Symmetric: run forward (ground expr) or backward (ground val, synthesise expr). unify: identity → s; logic var (string starting "_.") binds (no occurs check); arrays unify elementwise at equal length; objects unify over keys of u only (asymmetric — extra keys in v are ignored); else strict === equality.
3. Pre/postconditions: pre: expr/env/val are JS values (arrays, strings, numbers, booleans, objects); env entries must be 2-element arrays (lookupo returns FAIL otherwise); post: each yielded substitution extends s; no substitution is ever mutated in place (unify returns spread copies {...s}).
4. Mutation/side effects: none on inputs except the module-global fresh counter (_varN in RRE, fresh._n in evalo.mjs — monotonic, never reset). No I/O.
5. Numerical representation: JS numbers (IEEE-754 doubles) for literals; depth is a plain integer; logic vars are strings "_.N".
6. Overflow/precision: no arithmetic on values except depth comparison; float literals compare by === (NaN never unifies with itself).
7. Memory ownership/layout: substitutions are fresh objects per unify step (copy-on-write via spread); generators are lazy (evalo yields as it searches); reify walks and rebuilds arrays/objects.
8. Dependencies/call sites: RRE evalo is called by LH_REFINEMENTS.QuineProof (evalo(p,[],p) yields ≥1 substitution), synthesize (yields reified exprs for an expected value), findQuines (ValidAST results of evalo(e,[],e)); evalo.mjs's unify/walk are used by its own processTag/REFINEMENTS path. Refinement.hs is the LiquidHaskell spec of the same evaluator (see K23).
9. Error handling: failure is FAIL (null), never an exception; lookupo on a non-array/empty env returns FAIL; depth cap returns (generator ends) silently.
10. Termination: depth capped at ENGINE_CONFIG.engine_metadata.max_refinement_depth = 10 (RRE); evalo.mjs has no evalo, so no cap there. Clause 3 runs even for non-lambda exprs (yields nothing when unification fails) — wasted work, not non-termination. Recursive evalo without the depth cap would diverge on self-application.
11. Complexity: worst-case exponential in depth (each application clause branches over fresh vars × substitutions); unify is O(size of terms); walk is O(chain length).
12. Verification evidence: no tests in either .mjs as read. Read defect in the Haskell spec (K23): the Haskell App case evaluates BOTH f and x against the same expected val, which does not match this JS evalo — the spec and the implementation disagree.
13. Janet strategy: Janet port of walk/unify/fresh/evalo as generators (Janet fibers or lazy sequences); substitutions as Janet tables (immutable copy-on-write); logic vars as Janet keywords/symbols with a "_.N" naming scheme or a dedicated tag; depth cap 10 preserved as a parameter; the two duplicate .mjs cores consolidate into ONE Janet miniKanren core (K9 is the single target; K22/K23 build on it, not beside it).

### K60 — K10 — Relational tag pipeline + EmojiScript stack VM (backend/relational-engine/pipeline.mjs, evalo.mjs processTag) (reader C2)
1. Input/output: runPipeline(source, language="clojure", opts) → async {error, phase} on failure or a receipt object; processTag(tagType, data, opts) → {tag, proofCert, iterations, valid} (evalo.mjs); evalEmojiScript(payload) → {value} or {value: null, error}.
2. Math definition: pipeline phases in order: compilation→bytecode (processTag on the compilation tag: self-correct, compileForward to EmojiScript, compileBackward, reflexive flag, proof certificate with forward/backward SHA-256 hashes) → bytecode→policy-verdict (Prolog-style structural rules: payload must not contain "HALT_SYSTEM", length < 65536; EVIDENCE with confidence 0.99 / SILENCE with 0.1) → capability-grant (only on EVIDENCE; grants EXECUTE+SEAL to agent:jit-executor, delegationProof = SHA-256 of verdict) → execute (claimguard gate first, then evalEmojiScript) → bifrost-seal (signature is the literal string "ed25519:" + SHA-256 — a fake ed25519 signature as read — sealedByPubkey "ed25519:sovereign-bridge-v1") → verified-receipt (neuralConfidence = 0.97 − 0.01×corrections when valid, else 0.1). compileForward tokenises Clojure-ish source to EmojiScript (+→➕, −→➖, *→✖️, /→➗, mod→🤝, numbers → 🔢N, terminator ↩️). compileBackward recovers at most ONE operator and its numeric args as (op a b) — drops all but the last operator, loses nesting/order. EmojiScript VM: stack machine; 🔢N pushes parseFloat(N); ➕➖✖️➗🤝 pop b then a and push op(a,b); ↩️ halts; / by zero yields null; 🤝 is modulo here (contrast K31, where 🤝 is AND).
3. Pre/postconditions: pre: source string; policy phase aborts the pipeline unless decision is EVIDENCE; post: receipt contains the chain of phase tags, or {error, phase} naming the failing phase.
4. Mutation/side effects: runPipeline keeps an in-memory store array (no persistence as read); no I/O except the claimguard import (K26).
5. Numerical representation: JS doubles throughout (parseFloat); durations in ns (compileDurationNs ≥ 0, executionDurationNs > 0 in REFINEMENTS); confidence floats in [0,1].
6. Overflow/precision: float arithmetic, no overflow checks; stack underflow yields NaN via op(undefined, undefined) (no underflow check — read observation); divide-by-zero yields null (not an error, not Infinity).
7. Memory ownership/layout: tags are plain JS objects; the store is a local array; the chain is an array of phase results.
8. Dependencies/call sites: pipeline.mjs imports {processTag, recordEmbedding} from ./evalo.mjs and {guardClaim} from ../snap-os-bridge/claimguard.mjs (K26); runPipeline is the top-level entry.
9. Error handling: runPipeline aborts on the first phase error, returning {error, phase}; evalEmojiScript catches exceptions into {value: null, error}; processTag's reflexive flag is `true` whenever compileBackward returns non-null (the comment's `roundTrip === tag.source || roundTrip !== null` makes the equality check vacuous — read observation).
10. Termination: pipeline is a fixed 6-phase sequence; evalEmojiScript is a single linear token scan; compileForward/Backward are linear scans.
11. Complexity: O(tokens) for the VM; O(phases × tag size) for the pipeline; self-correction loop is O(iterations × checks), max 5 iterations.
12. Verification evidence: no tests in pipeline.mjs or evalo.mjs as read. The "bifrost-seal" signature is fabricated (not a real ed25519 signature) and the "Z3" gate in the execute phase is the structural claimguard (K26), not a solver — both must not be ported as real verification.
13. Janet strategy: Janet port of the six phases as pure functions over tag tables, the EmojiScript VM as a stack interpreter over a Janet vector (with an explicit underflow error instead of NaN, recorded as a divergence), and compileForward/Backward with the same lossy single-operator backward semantics documented (or fixed and recorded); the fake ed25519 signature must be replaced by a real seal or labelled fake — never ported as genuine.

### K61 — K11 — Tree-invert synthesis demo (backend/relational-engine/examples/tree-invert.mjs) (reader C2)
1. Input/output: fixed input TREE_INPUT = [1, [2, [], []], [3, [], []]]; expected TREE_OUTPUT = [1, [3, [], []], [2, [], []]]; main() prints a result object {verification_trace, mutation_log, verified_payload, lean4_certificate string, status SUCCESS} and seals with SHA-256 of {ast, iterations: 2}.
2. Math definition: treeInvertActual(t) recursively swaps children: [v, l, r] → [v, invert(r), invert(l)] (empty arrays are leaves). z3SwapInvariant(leftIn, rightIn, leftOut, rightOut) is a hand-written stand-in for Z3: pass 1 (duplicate-left) → unsat; pass 2 (swap) → sat with model {left_out: rightIn, right_out: leftIn}. resolveHole tries candidates in order. main runs pass 1 (hole bound to left recursion, derived [1, left, left], UNSAT) then pass 2 (hole bound to right recursion, derived [1, right, left], SAT), checks JSON.stringify(final) === JSON.stringify(TREE_OUTPUT).
3. Pre/postconditions: pre: none (hardcoded trees); post: status SUCCESS iff the final tree equals TREE_OUTPUT by JSON string equality.
4. Mutation/side effects: none except console output and the SHA-256 seal computation.
5. Numerical representation: tree values are small JS integers; no arithmetic beyond the invariant model.
6. Overflow/precision: not applicable (no arithmetic on tree values).
7. Memory ownership/layout: trees are nested JS arrays; inversion builds new arrays (no in-place mutation as read).
8. Dependencies/call sites: imports from the relational engine (evalo/synthesize — see the file's imports); standalone demo entry main().
9. Error handling: pass 1 UNSAT is the expected path (not an error); a final mismatch would presumably fail the equality check (the exact failure path is the JSON comparison in main).
10. Termination: recursion depth = tree depth (3 here); resolveHole is bounded by the candidate list.
11. Complexity: O(nodes) per inversion; O(passes × nodes) overall.
12. Verification evidence: no tests; the demo is its own evidence (pass 1 UNSAT → pass 2 SAT → output match). Read observation: the two `candidates` functions are both treeInvertActual — the pass-1/pass-2 difference is produced by which subtree main feeds them, not by the candidates themselves.
13. Janet strategy: Janet port of tree-invert (recursive child swap) + the swap-invariant as an executable check (left_out == right_in && right_out == left_in); keep the two-pass structure (duplicate-left UNSAT, swap SAT) as a demonstration of the invariant, not as a solver; the "z3" and "lean4_certificate" strings are labels, not proofs — do not port them as verification evidence.

### K62 — K12 — TRS / φ orchestrator arithmetic (backend/ruby/orchestrator.rb, axiom_stage.rb, orchestrator_stage4.rb) (reader C2)
1. Input/output: stage_clojure(clj_dir) → {trs, norm, ok} (floats rounded to 6 decimals); stage_apl(apl_file) → trs float; stage_seal(clj_result, apl_trs) → SHA-256 seal string; stage_axiom(file) → {proof, verified, sorry_count, ok}; Stage4.run(theorem) → {stage, theorem, verified, seal?/error?}.
2. Math definition: φ = (1+√5)/2, φ̂ = −1/φ. depths = [0,1,2,3,4,5,5,6]; four bias vectors: ME all 1.0; AN [0.8,1.4,0.8,0.8,0.8,1.2,0.8,0.8]; KI [0.9,0.9,1.4,0.9,1.4,0.9,0.9,0.9]; DINGIR [0.7,0.7,0.7,0.7,0.7,1.6,1.8,1.6]. TRS = Σ_symbol Σ_d bias·φ^(d+1); conjugate TRS_conj uses φ̂ in place of φ; Norm = TRS × TRS_conj. Canonical expected value 388.985128 is hardcoded in the seal payload (canon: 388.985128). WORM.seal(label, payload): prev = 64 zeroes or last seal; raw = JSON {label, payload, ts ISO-8601 UTC, prev}; seal = SHA-256(raw); appends to in-memory CHAIN. WORM.valid? checks each consecutive pair b[:prev] == a[:seal]. stage_seal payload: {stack: 'Ruby → Clojure → APL → WORM', trs_clj, trs_apl, trs_delta: |trs_clj − trs_apl| rounded 6, norm, shadow: 'σ: φ → -1/φ (Galois conjugation over Q(√5))', canon, chain_ok, book: 'BOW-Ω-φ-∂-2026'}.
3. Pre/postconditions: pre: stage_clojure runs `clojure -M -m sovereign.core` in clj_dir (falls back to inline computation if the subprocess fails); stage_apl recomputes the same sum in Ruby (labelled APL, no APL executed — read observation); post: seals appended to the in-memory CHAIN only (no persistence).
4. Mutation/side effects: WORM::CHAIN (module-level array) grows; stdout printing; subprocess execution (clojure; axiom verify; `python3 axiom_kernel.py verify <theorem>` in stage4 — Python, which the wider project forbids; the stage4 call must be replaced, not ported).
5. Numerical representation: Ruby Floats (IEEE-754 doubles); results rounded to 6 decimals with .round(6); the Clojure path parses TRS/Norm from stdout with regexes /TRS num\s+=\s+([\d.]+)/ and /Norm N\(TRS\)\s+([-\d.]+)/.
6. Overflow/precision: φ^7 ≈ 29; sums are O(100s); double precision is ample; .round(6) is the only rounding; the regex parse silently yields nil → .to_f → 0.0 if the Clojure output format differs.
7. Memory ownership/layout: CHAIN is a process-global array of hashes {label, payload, ts, prev, seal}; no persistence.
8. Dependencies/call sites: orchestrator.rb requires json, digest, open3; axiom_stage.rb requires open3, json; orchestrator_stage4.rb requires orchestrator (require_relative) and shells out to python3 axiom_kernel.py (file not in scope).
9. Error handling: stage_clojure falls back to inline math when the Clojure subprocess fails (ok: false, inline: true); stage_axiom returns {verified: false, ok: false, error: 'file_not_found'} for a missing file, and when the axiom binary is absent falls back to a TEXT SCAN counting /sorry/ in the source (verified: true iff count == 0 — a text scan, not verification, read observation); Stage4.run returns {verified: false, error: result} on non-zero exit and the script exits 1 if any theorem fails.
10. Termination: fixed-size sums (4 symbols × 8 depths); subprocesses are the only unbounded part.
11. Complexity: O(32) multiply-adds per TRS computation; WORM.valid? is O(chain length).
12. Verification evidence: no tests in the Ruby files as read. The hardcoded canon 388.985128 is asserted nowhere against the computed value (it is only placed in the payload).
13. Janet strategy: Janet port of the TRS/Norm arithmetic exactly (same depths, biases, φ, φ̂, 6-decimal rounding) + the WORM seal chain (SHA-256 over JSON {label, payload, ts, prev}); the Clojure subprocess call becomes a Janet call to the Janet evaluator or an explicit external-process boundary (not silently inlined); the axiom sorry-count text scan must NOT be ported as verification; stage4's python3 call is dropped entirely.

### K63 — K13 — JIT HTTP gateway (backend/snap-os-bridge/jit-gateway.mjs) (reader C2)
1. Input/output: HTTP server on PORT (env SNAP_OS_BRIDGE_PORT, default 8001). POST /api/snap-os/jit {bytecode, soulId?} → {result, cid, seal, verified} or a deterministic fallback; GET /api/snap-os/worm/:cid → {cid, status}; POST /api/snap-os/verify/:cid → {cid, valid, note}.
2. Math definition: cid = SHA-256(bytecode) (labelled as a CID; the "blake3:" prefix in the fallback seal is SHA-256, not blake3 — read observation). sealToBifrost spawns SNAP_OS_BIN (env SNAP_OS_BIN, default ../snap-os/target/release/bifrost) with args `seal --stdin` and env SOUL_ID, writing the bytecode to stdin.
3. Pre/postconditions: pre: POST /jit requires body.bytecode (else presumably an error response — the exact branch was summarised in reader-c; the gateway returns the fallback seal on spawn error/non-zero exit); post: response JSON as above; the server listens on start (module side effect).
4. Mutation/side effects: spawns a child process per seal request; no persistence of its own.
5. Numerical representation: PORT is a parsed integer from env; no numeric computation on payloads.
6. Overflow/precision: not applicable.
7. Memory ownership/layout: request bodies are buffered in memory (readBody); no size limit read.
8. Dependencies/call sites: node:http, node:child_process (spawn), node:crypto; spawns the bifrost binary (K28) — the binary path is relative and may not exist.
9. Error handling: on spawn error or non-zero exit it returns the deterministic fallback {seal: "blake3:"+cid, verified: false, note: "snap-os not compiled yet"}; GET /worm/:cid returns {status: "lookup not yet wired to snap-os binary"}; POST /verify/:cid returns {valid: true, note: "awaiting snap-os binary"} — i.e. it reports valid:true for an UNVERIFIED claim (read observation — must not be ported as a real verification).
10. Termination: one child process per request; HTTP keep-alive per node:http defaults.
11. Complexity: O(bytecode size) hashing + one process spawn per seal.
12. Verification evidence: no tests as read.
13. Janet strategy: Janet HTTP server with the same three routes; seal via the native bifrost (K28) through a real interface (not a subprocess spawn if a native binding exists); the fallback and the verify stub must be ported as explicitly-unverified responses, never as valid:true.

### K64 — K14 — GitLab WORM chain (backend/gitlab/worm-chain.mjs) (reader C2)
1. Input/output: wormSeal(data) → entry {ts, prev_hash, this_hash, ...data}; readWorm(limit=20) → last `limit` entries newest-first.
2. Math definition: this_hash = SHA-256(`${prevHash}:${ts}:${JSON.stringify(data)}`); prevHash is a module-level variable starting at 64 zeroes, updated to this_hash after each seal. Entries are appended as JSON lines to <cwd>/.worm/gitlab_chain.jsonl.
3. Pre/postconditions: pre: none; post: entry appended to the file and prevHash advanced; readWorm returns [] if the file is missing/unreadable (catch-all).
4. Mutation/side effects: filesystem append + mkdir; module-level prevHash state (lost on restart — the chain restarts from 64 zeroes and does NOT re-read the file's last hash on startup, read observation: a restarted process forks the chain).
5. Numerical representation: ts = Date.now() ms; hashes are 64-hex-char SHA-256.
6. Overflow/precision: not applicable (string hashing only).
7. Memory ownership/layout: prevHash is a single module string; entries are plain objects spread with ...data (data fields can overwrite ts/prev_hash/this_hash — read observation).
8. Dependencies/call sites: node:crypto, node:fs/promises, node:fs, node:path; called by webhook-receiver (K15) and robob-orchestrator paths.
9. Error handling: readWorm swallows all errors → []; wormSeal propagates fs errors.
10. Termination: O(data size) hashing + one append per seal; readWorm reads the whole file then slices.
11. Complexity: O(n) file read for readWorm; O(1) amortised append.
12. Verification evidence: no tests as read; no verification function exists (nothing checks prev_hash linkage on read).
13. Janet strategy: consolidate with K5/K28 into the single Janet seal-chain design; fix the restart fork (initialise prevHash from the file's last entry) and the ...data overwrite (seal fields set after the spread); add a verify pass over prev_hash linkage.

### K65 — K15 — GitLab webhook → ROBOB → Abzu → GitLab API (backend/gitlab/webhook-receiver.mjs, robob-orchestrator.mjs, abzu-bridge.mjs, gitlab-api.mjs) (reader C2)
1. Input/output: webhook receiver (Fastify, PORT env or 4700): GitLab webhook JSON → classified {pipeline, context} → ROBOB.route(pipeline, context, wormHash) → Frankenstein workflow result → postToGitLab + pushToAbzu. verifyToken(req) → bool; classifyEvent(event, body) → pipeline selector; route() builds a per-pipeline prompt, POSTs to Frankenstein (FRANKENSTEIN_URL env or http://localhost:4300, POST /workflow), posts back; pushToAbzu(payload) → POST to ABZU_URL (env or http://localhost:4000) /api/pipeline_event; postToGitLab(pipeline, context, result) → MR/comment posts.
2. Math definition: no arithmetic kernels — this is routing + prompt templating + verdict classification. classifyEvent: 'Push Hook' → code-review (repo, branch, first 5 commits id 8 chars + message, author, diff_url); 'Merge Request Hook' → mr-review (mr_id, title, source/target branches, action, url, diff=description, author); 'Pipeline Hook' → pipeline-diagnose (pipeline_id, status, ref, failed jobs, project, url); Note/Job hooks → direct-command/job-fix (per the file header). Verdict emoji in formatGitLabComment: review matching /PASS|APPROVE/i → ✅; /WARN|REQUEST_CHANGES/i → ⚠️; /BLOCK|REJECT/i → 🚫; else 🔍. Abzu signature: sig = first 16 hex of SHA-256(`${ABZU_SECRET}:${ts}:${JSON.stringify(payload)}`), sent as X-Sovereign-Sig + X-Sovereign-Ts, 5 s timeout.
3. Pre/postconditions: pre: webhook must carry x-gitlab-token equal to GITLAB_SECRET (timingSafeEqual — panics if the two buffers differ in length, read observation: timingSafeEqual throws on length mismatch, so a wrong-length token crashes the handler instead of returning false); post: result posted to GitLab (if GITLAB_TOKEN set) and pushed to Abzu (failures logged only).
4. Mutation/side effects: HTTP server (Fastify + CORS origin '*'); outbound fetch POSTs to Frankenstein, GitLab API v4, Abzu; console logging; wormSeal calls (K14).
5. Numerical representation: PORT parsed with parseInt(env PORT || '4700'); commit ids truncated to 8 chars; brain output sliced to 800 chars, legs to 600, review to 1000 in the comment formatter.
6. Overflow/precision: not applicable.
7. Memory ownership/layout: stateless per request except the WORM chain file (K14) and env config (GITLAB_URL default https://gitlab.com, GITLAB_TOKEN env, ABZU_SECRET env, FRANKENSTEIN_URL).
8. Dependencies/call sites: Fastify + @fastify/cors, node:crypto; robob-orchestrator imports '../gitlab/api.mjs' — the actual file is gitlab-api.mjs (dangling import, reader-c note); webhook-receiver imports '../orchestrator/robob.mjs', '../abzu/bridge.mjs', '../worm/chain.mjs' — none of those paths exist (real files are robob-orchestrator.mjs, abzu-bridge.mjs, worm-chain.mjs, all in backend/gitlab/) — the receiver cannot load as written (read observation).
9. Error handling: verifyToken false → presumably 401 (the handler branch was not fully read — the classification/routing after verifyToken is as summarised); glFetch/postMRComment/postCommitComment silently return when no token/project/sha; postToGitLab logs and returns when no token; code-review/job-fix/pipeline-diagnose branches only log (postCommitComment is commented out — "Would post to commit"); pushToAbzu catches all errors and logs "IDE offline — result logged to WORM only".
10. Termination: one Frankenstein POST + up to one GitLab POST + one Abzu POST per event; Abzu fetch has a 5 s timeout; the Frankenstein/GitLab fetches have no timeout as read.
11. Complexity: O(event size) classification + O(output size) slicing/formatting.
12. Verification evidence: no tests as read; the module import paths are broken as noted above.
13. Janet strategy: Janet port of the classifier + prompt builders + verdict-emoji mapping + Abzu signature (SHA-256, 16 hex) as pure functions; the HTTP/webhook server and the three outbound clients become Janet network code with explicit timeouts; fix the dangling imports by pointing at the real module paths; fix verifyToken to compare lengths before timingSafeEqual (or use a constant-time compare that handles unequal lengths).

### K66 — K16 — JS Lisp evaluator (backend/ahmad-docking/lisp-bridge.mjs; machine-client.mjs) (reader C2)
1. Input/output: evalLisp(src)/evalSexp(sexp)/parseLisp(src)/worldDump() via class SovereignLispMachine {tokenize, parse, eval, evalSrc, worldDump, _seal}; machine-client exports evaluate, handshake(src, hat='lisp'), seal, batchEval, snapshot, runSexpHandshake.
2. Math definition: tokenizer splits on parens/whitespace (no string handling; `'` is never produced as a separate token, so quote-by-`'` cannot parse despite parse() handling it). Parser builds nested JS arrays. Evaluator special forms: quote/define/if/let/begin; builtins + - * / cons car cdr list quote null? atom? eq? plus extensions phi (φ=(1+√5)/2), freq-anchor (Date.now() % round(1e9/hz), default 1618), worm-seal (SHA-256, first 16 hex), world-dump, agent-id, tick. No lambdas/closures (no lambda form; calling a non-builtin head throws `Unbound: <head>`). `/` returns 0 on divide-by-zero. `define` returns the symbol name, not the value. evalSrc increments tick and seals `tick:JSON(result)`; handshake returns {agent:'METATRON-LISP', hat, ts:Date.now(), tick, src, result:JSON.stringify(result), seal, phi_weight:PHI**5}; batchEval chains seals with SHA-256 of joined seals (first 16 hex).
3. Pre/postconditions: pre: source string; post: result value or thrown Unbound/TypeError; worldDump pushes a dump into an in-memory vault array.
4. Mutation/side effects: tick counter, vault array, env object (define); no I/O except Date.now().
5. Numerical representation: JS doubles; phi_weight = φ^5; freq-anchor uses integer ms modulo.
6. Overflow/precision: JS double arithmetic; / by zero → 0 (not Infinity, not an error — diverges from K1's DivZero).
7. Memory ownership/layout: expressions are nested JS arrays; env is a plain object; vault is an in-memory array (lost on restart).
8. Dependencies/call sites: node:crypto (createHash), node:child_process spawn (imported, unused as read); machine-client imports ./lisp-bridge.mjs. No callers in scope as read.
9. Error handling: unbound head throws; / returns 0; no other guards read.
10. Termination: recursive eval with no depth cap read — deeply nested input can stack-overflow.
11. Complexity: O(n) tokenize/parse; eval O(nodes); seal O(result JSON size).
12. Verification evidence: no tests as read.
13. Janet strategy: consolidated — K16 is the same evaluator as K1 with a smaller form set and different edge cases (/ → 0, no lambdas, define returns name). One Janet evaluator (K1) replaces both; K16's extensions (phi, freq-anchor, worm-seal, world-dump, agent-id, tick) become Janet builtins; the client handshake/batchEval become thin Janet fns over it. Do not preserve the tokenize/parse quote bug — record it as a divergence.

### K67 — K17 — Lisp REPL (backend/lisp-rs/repl.rs, lisp_bin.rs) (reader C2)
1. Input/output: Repl {machine: LispMachine, history: Vec<(input, output)>}; run() is a stdin loop; eval_line(input) → Result<String, String>.
2. Math definition: commands: "seal!" → machine.checkpoint("REPL"), returns "sealed: {first 16 chars of seal}"; "stats" → "tick={} heap={} live={} free={} gc_runs={}"; "(quit)"/"quit" → break; empty line → skip; else eval_str + display. On exit prints "Machine halted. Sealing final state..." and checkpoints ("REPL"), logging seal failure to stderr.
3. Pre/postconditions: pre: stdin lines; post: history appended only on Ok results (errors are printed, not recorded).
4. Mutation/side effects: stdin/stdout/stderr I/O; machine state mutated by evaluation; final checkpoint seals to the vault chain.
5. Numerical representation: stats are integer counts from HeapStats; tick u64.
6. Overflow/precision: not applicable.
7. Memory ownership/layout: history is an unbounded Vec of (String, String) pairs — grows with every successful line.
8. Dependencies/call sites: depends on LispMachine (K32); binary entry lisp_bin.rs constructs Repl::new() and runs it (note: lib.rs declares the binary path as src/lisp_bin.rs but no src/ dir exists — the crate layout is broken as read, see §2 header).
9. Error handling: read_line errors break the loop silently; eval errors print "! {e}" and continue; checkpoint errors print "Seal failed: {e}".
10. Termination: loop ends on "(quit)"/"quit"/EOF/read error; no iteration cap.
11. Complexity: O(line length) per line + eval cost (K1); history memory O(total output).
12. Verification evidence: no tests in repl.rs as read.
13. Janet strategy: Janet REPL loop over the K1/K32 machine with the same three commands (seal!, stats, quit) and the same exit checkpoint; history as a Janet vector; the 16-char seal prefix is a display truncation only.

### K68 — K18 — INJECTED bob core: orchestrator / Metatron / quantum (backend/bob/bob.mjs, metatron.mjs, quantum.mjs) — EXCLUDED (reader C2)
1. Input/output: bob.mjs exports createAgent, sovereignStep, worm, ada, lean, ssm, prolog, agents, metatronGate, resurrect; metatron.mjs exports metatronGate, resurrect, selfReport, readCubeBackward, recognizeCage, phiModulate, PHI, CUBE_NODES; quantum.mjs exports getQuantumSamples, getQuantumBytes, getQuantumUUID, getEntropyBatch, bornCollapse.
2. Math definition: worm is a JSON file chain at ~/.bob-worm.json: seal = SHA-256 {label, payload, meta, ts, prev}, genesis prev = quantum-seed hash or 64 zeroes; verify checks prev/seal linkage only. sovereignStep: metatronGate first, then lean.validate (length ≥ 10 + SHA-256 — no real Lean invocation, the file's own comment says so), Ada contract SHA-256, WORM seal, SSM injection vector (2048-dim Float32Array: dims 0–255 proof hash, 256–511 contract hash, 512–767 worm seal, 768–2047 quantum bytes; hashToVector maps hex bytes to [-1,1]), Ada gate (ORACLE read-only, trust ≥ MEDIUM). ssm.updateState: h = 0.9·h_prev + 0.1·x + inject_norm·0.01, inject_norm = mean square of first 256 dims. prolog.selectAgent is a fixed task→class map; routeToken toggles on <think> tags. metatron readCubeBackward reverses the worm chain, maps event labels to cube nodes by substring match, accumulates cageScore += phi_weight·(entropy==ANU_QRNG ? PHI : 1), returns trace + SHA-256 of joined seals; recognizeCage checks Lean/Ada/WORM presence by substring; phiModulate(depth, base=1.0) returns phi-weighted activation. quantum.mjs fetches uint16 samples from the ANU QRNG API into a 256-sample cache, validates distribution within ±10% tolerance, derives a seed via HKDF, expands via KDE, falls back to CSPRNG on failure (endpoint recorded only, never contacted by this reader).
3. Pre/postconditions: pre: a worm file / ANU endpoint / Ollama at http://localhost:11434 (model nemotron) as referenced; post: seals appended, agents created with class-filtered capabilities.
4. Mutation/side effects: writes ~/.bob-worm.json; network fetches (ANU QRNG, Ollama — referenced, not contacted); in-memory agents Map.
5. Numerical representation: f64 SSM state; φ weights PHI^depth over 13 cube nodes; entropy floats.
6. Overflow/precision: Float32Array quantisation for the injection vector; f64 elsewhere; no overflow handling read.
7. Memory ownership/layout: in-memory chain + agents Map + 2048-dim vectors; no persistence beyond the worm JSON file.
8. Dependencies/call sites: node:crypto/fs/path; internal cross-imports bob.mjs ↔ metatron.mjs ↔ quantum.mjs and a dynamic import of ../ahmad-docking/lisp-bridge.mjs; HolyC demo steps at the bottom of bob.mjs run runHolyC on boot/status/worm_seal .HC sources (not in scope).
9. Error handling: quantum fetch failure falls back to CSPRNG (per callers); metatronGate returns permitted=false if the cage is not intact; other failures as read in reader-c.md.
10. Termination: sovereignStep is a fixed sequence; the SSM update is a single step (the file's own comments call it a scalar simulation of a GPU tensor op).
11. Complexity: O(chain length) for cube reads; O(2048) per SSM step; O(1) per gate.
12. Verification evidence: none — the file's own comments present the SSM/Lean/Ada machinery as scaffold/stub ("In the real BOB…", "simplified state update (scalar simulation — real: GPU tensor operation)"). INJECTED content per reader-c.md.
13. Janet strategy: EXCLUDED — do not port. The worm-seal primitive (SHA-256 chain) is already covered by K5/K14/K28; the SSM/Metatron/quantum machinery is injected scaffold with no verified semantics and no trusted provenance. If a future task needs it, it must be re-specified from a trusted source, not translated from these files.

### K69 — K19 — INJECTED bob shadow-runtime: crawlers / injector / worm-fork / bus / CLI (backend/bob/shadow-runtime/**) — EXCLUDED (reader C2)
1. Input/output: crawlers ahmad-bot.mjs (red-hat: crawlRepo(octokit, repo), gravity(lines, depFanOut, recursionDepth, totalLines), toSexp(results), run()) and edualc.mjs (blue-hat: proposeReadme, restoreRepo, toSexp, run()) target org SNAPKITTYWEST via Octokit; injector/index.mjs (crawlTarget, generateProjectLisp, generateForthMap, openPR, run()) opens PRs; worm-fork-inject.mjs forks MultiplicityTheory/multiplicity to SNAPKITTYWEST/multiplicity on branch sovereign-worm-injection with a project-Lisp + Forth map + hook JSON + PR body; bus/nats.mjs exports tryConnect (nats://localhost:4222), publish, subscribe; cli/index.mjs dispatches runDaemon/runBoth/runBobBridge from process.argv; bob-bridge/index.mjs and benevolent-worm/index.mjs are the bridge/worm runtimes (symbols per reader-c.md).
2. Math definition: gravity() is a scoring function over (lines, depFanOut, recursionDepth, totalLines) (exact formula per reader-c.md / the file — a dependency-graph score, not verified here); toSexp renders crawl results as s-expressions; generateProjectLisp/generateForthMap synthesise Lisp/Forth text for a target repo.
3. Pre/postconditions: pre: GITHUB_TOKEN env (worm-fork-inject constructs Octokit at module load); post: PRs opened, repos crawled, NATS messages published.
4. Mutation/side effects: GitHub API writes (forks, PRs), NATS publish/subscribe, console output with ANSI colours, process exit codes.
5. Numerical representation: gravity scores are JS doubles; no other arithmetic kernel.
6. Overflow/precision: not applicable beyond the gravity score.
7. Memory ownership/layout: in-memory result arrays rendered to s-expressions; no persistence as read.
8. Dependencies/call sites: octokit (GitHub), NATS client, node:fs/path/url; deeds under backend/bob/*.deed declare the crawl mandates (also injected).
9. Error handling: per-file try/catch + logging as read in reader-c.md; no verified behaviour.
10. Termination: crawl loops are bounded by repo lists; run() functions are single passes.
11. Complexity: O(repos × files) crawling; O(1) per NATS message.
12. Verification evidence: none. INJECTED content per reader-c.md; the worm-fork-inject file's own content is an unsolicited fork/PR automation against a third-party repo (MultiplicityTheory/multiplicity) — recorded, not executed, not followed.
13. Janet strategy: EXCLUDED — do not port. No part of this family is translated; the gravity score, if ever needed, must be re-specified from a trusted source.

### K70 — K21 — Forth stack interpreter (backend/bob/shadow-runtime/forth/interpreter.mjs) — INJECTED file, kernel described for completeness, EXCLUDED from port (reader C2)
1. Input/output: class ForthMachine {stack, rstack, dict, memory: Map, output: []} with run(source); export runForth(source). Tokeniser strips `( … )` and `\` comments, splits on whitespace.
2. Math definition: stack machine. `:` word definitions (name + body tokens until `;`, stored lowercased in dict); `variable` creates memory[name]=0 plus dict entries name (push name), name! (pop→store), name@ (push memory or 0); `." … "` string emit to output. _execToken handles number/float/string literals and dictionary words. Builtins: + - * / mod; = < > 0= 0< (push -1 true / 0 false); dup drop swap over rot depth . cr space; and or invert not; ! @; sovereign words gravity (no-op), alive? (≥0.6 → -1), broken? (0.3–0.6), orphan? (<0.3), invert-repo/seal/flag/repair (emit "[INVERT]/[SEAL]/[FLAG]/[REPAIR] …"). Unknown word throws.
3. Pre/postconditions: pre: source string; post: stack + output array hold results; dict/memory mutated by definitions.
4. Mutation/side effects: in-memory stack/dict/memory/output only; no I/O.
5. Numerical representation: JS doubles; comparisons return -1/0 (Forth true/false convention).
6. Overflow/precision: JS double arithmetic; `/` is float division (no div-by-zero guard read); `mod` is JS % (sign follows dividend).
7. Memory ownership/layout: stack/rstack are JS arrays; memory is a Map; dict maps lowercased names to token arrays or closures.
8. Dependencies/call sites: no imports; run by the worm-generated .forth files and the CLI (K19); render.mjs renders output (per reader-c.md).
9. Error handling: pop() throws Error('stack underflow') on an empty stack; unknown word throws; no IF/ELSE/THEN control words are installed (the generated graveyard.forth files use them — read observation in reader-c.md).
10. Termination: run() is a single linear token scan, but word definitions can recurse (a word calling itself) with no depth cap read.
11. Complexity: O(tokens) per run plus word-expansion cost; memory O(defined words + variables).
12. Verification evidence: no tests as read. INJECTED location (backend/bob/) per reader-c.md.
13. Janet strategy: EXCLUDED — do not port from this file. If a Forth interpreter is wanted in Janet, specify it from the Forth standard + the project's own word set, not from this injected file. (K20 is not assigned.)

### K71 — K22 — Tag refinement + self-correction (backend/relational-engine/evalo.mjs: REFINEMENTS, selfCorrect, compileForward, compileBackward, processTag, recordEmbedding) (reader C2)
1. Input/output: processTag(tagType, data, opts) → {tag, proofCert, iterations, valid, errors?}; selfCorrect(tagType, tag, maxIter=5) → {tag, log, iterations, valid}; compileForward(source, language) → {payload (EmojiScript), artifactHash}; compileBackward(payload) → (op a b) sexp string or null; recordEmbedding(store, tagType, stage, data, proofCert).
2. Math definition: REFINEMENTS per tag type: compilation requires source/language, sourceHash == SHA-256(source) when present, timestamp ISO-8601 when present; bytecode requires non-empty payload, artifactHash == SHA-256(payload) when present, compiledFrom CID required; policy-verdict: EVIDENCE requires all rulesEvaluated PASS, SILENCE requires a FAIL, confidence parseFloat in [0,1]; execution: compileDurationNs ≥ 0, executionDurationNs > 0, resultHash == SHA-256(String(result)) when present; bifrost-seal requires bifrostCid/sealedAt/signature/sealedByPubkey. selfCorrect loops max 5 iterations, auto-patching ONLY hash/confidence errors (recomputing the hash / clamping confidence), else returns invalid with "cannot_auto_correct". compileForward tokenises Clojure-ish source to EmojiScript (same mapping as K10); compileBackward recovers at most one operator + numeric args. processTag: self-corrects, runs forward/backward, computes reflexive (true whenever compileBackward returns non-null — vacuous, see K10), emits a proof certificate {forwardHash, backwardHash}.
3. Pre/postconditions: pre: tag objects with the fields above; unknown tagType → selfCorrect returns {valid: true} immediately (no check — read observation); post: corrected tag + validity flag + iteration count.
4. Mutation/side effects: none except the caller's store array via recordEmbedding (pushes an embedding record); no I/O.
5. Numerical representation: SHA-256 hex strings labelled blake3 (as in K9/K10 — the function is literally named blake3 but computes SHA-256); confidence is a JS double; durations are ns numbers.
6. Overflow/precision: parseFloat confidence; no integer arithmetic.
7. Memory ownership/layout: tags are shallow-copied ({...tag}) per iteration; the log is an array of patch descriptions.
8. Dependencies/call sites: node:crypto; used by pipeline.mjs TEMPLATES (K10); recordEmbedding is imported by pipeline.mjs.
9. Error handling: unknown tag type passes vacuously; uncorrectable errors return {valid: false} with the error list (no throw); hash mismatches are auto-patched, which means a tampered hash is silently "fixed" rather than rejected (read observation — the correction loop rewrites the claimed hash to match the content).
10. Termination: at most 5 iterations; each iteration is O(tag size).
11. Complexity: O(iterations × checks); compileForward/Backward O(tokens).
12. Verification evidence: no tests as read.
13. Janet strategy: Janet port of the five REFINEMENTS predicates + the self-correction loop, with two recorded divergences: (a) unknown tag types must FAIL closed (not pass vacuously); (b) a hash mismatch on an already-sealed tag must be reported, not silently re-patched — auto-patch only for locally-generated, unsealed tags. compileBackward keeps its lossy single-operator semantics, documented.

### K72 — K23 — LiquidHaskell relational spec (backend/relational-engine/Refinement.hs) (reader C2)
1. Input/output: evalo :: SExpr -> [SExpr] -> SExpr -> Maybe SExpr; synthesizeAndVerify :: SExpr -> Maybe SExpr; theorems theorem_synthesis_preserves_wf and (determinism on ground terms, name per the file) stated with LiquidHaskell refinements.
2. Math definition: evalo is specified as symmetric (forward eval / backward synthesis); lookupo matches env entries of shape Lst [Sym k, v]; the App case as written evaluates BOTH f and x against the same expected val (`fv <- evalo f env val; xv <- evalo x env val`) and fromLst fabricates env keys from integer indices via `show i` — so the Haskell evalo does NOT match the JS evalo (K9) (read observation in reader-c.md). synthesizeAndVerify returns Just input iff well-formed and hole-free.
3. Pre/postconditions: pre: SExpr inputs; post: Maybe results (Nothing = failure).
4. Mutation/side effects: none (pure specification).
5. Numerical representation: SExpr algebraic type; no numerics.
6. Overflow/precision: not applicable.
7. Memory ownership/layout: pure values; no heap.
8. Dependencies/call sites: LiquidHaskell annotations; no callers in the JS/Rust code (the JS LH_REFINEMENTS in K9 are hand-written predicates, not extracted from this file).
9. Error handling: Maybe (Nothing) for failure; theorems proved by `trivial`, i.e. they assert the property without a real proof term (read observation).
10. Termination: not established by the file (the `trivial` proofs assert termination/well-formedness properties without proof).
11. Complexity: not stated.
12. Verification evidence: none — the two theorems are stated with refinements but proved by `trivial`; the App case diverges from the implementation.
13. Janet strategy: retained as a SPEC artefact, not translated. The Janet miniKanren (K9) follows the JS evalo, and the Haskell divergences (App case, fromLst index keys) are recorded as spec bugs to fix in the spec, not to reproduce. The `trivial` proofs carry zero verification evidence into Janet.

### K73 — K24 — Machine-client handshake / seal chain (backend/ahmad-docking/machine-client.mjs) (reader C2)
1. Input/output: evaluate(src) → evalLisp result; handshake(src, hat='lisp') → {agent, hat, ts, tick, src, result, seal, phi_weight}; seal(value) → ahmadDock(JSON(value)); batchEval(sources) → array of results with chained seals; snapshot() → worldDump; runSexpHandshake(entries) → sexp string.
2. Math definition: handshake seal = ahmadDock(JSON(result)) (SHA-256-based, first 16 hex per K16); phi_weight = PHI**5 (φ≈1.618, φ^5≈11.09); batchEval chains seals with SHA-256 of the joined seals (first 16 hex); runSexpHandshake builds `(machine-handshake … (entry (index i) (src …) (result …) (tick …) (seal …)) …)` escaping `"` as `'`.
3. Pre/postconditions: pre: source strings; post: handshake objects with seals; tick comes from the shared machine singleton (agentId METATRON).
4. Mutation/side effects: delegates to the lisp-bridge machine (tick/vault mutation, K16); no I/O.
5. Numerical representation: ts = Date.now() ms; tick u64-ish JS number; phi_weight double.
6. Overflow/precision: JS doubles; seal truncation to 16 hex chars (64 bits).
7. Memory ownership/layout: shares the lisp-bridge singleton machine; no state of its own.
8. Dependencies/call sites: imports {evalLisp, evalSexp, worldDump, parseLisp, ahmadDock} from ./lisp-bridge.mjs; node:crypto.
9. Error handling: errors propagate from evalLisp (Unbound throws, K16).
10. Termination: O(sources) for batchEval; O(entries) for the sexp builder.
11. Complexity: O(n) per call plus hashing.
12. Verification evidence: no tests as read.
13. Janet strategy: Janet fns over the K1/K16 evaluator (handshake/seal/batch/snapshot/sexp builder); the sexp escaping rule (`"` → `'`) is preserved verbatim; the 16-hex seal truncation is preserved as a display/compat format, with full 64-hex seals used for the chain itself (K5/K28).

### K74 — K25 — Semantic passes router (backend/semantic-passes.mjs) (reader C2)
1. Input/output: telemetryPass(bytecodeTag), policyPass(bytecodeTag, telemetry), sealingPass(bytecodeTag, executionTag, prevSeal), rightsPass(policyResult, bobVerdict), runAllPasses(bytecodeTag, executionTag, prevSeal, bobVerdict) → {telemetry, policy, sealing, rights}.
2. Math definition: telemetry counts emoji ops (numeric 🔢 pushes, arithmetic ➕➖✖️➗🤝, stackDepthEst = max(0, nums−arith)); policy gates on artifactHash/compiledFrom presence, non-empty payload, opCount ≤ 10000 (decision ALLOWED/DENIED, confidence 0.99/0.0); sealing chains SHA-256 (prevSeal ? SHA-256(prevSeal.seal + hash) : hash, algorithm labelled "sha256-chain"); rights downgrades to [READ_ONLY] + requiresHumanReview when policy DENIED or score < 0.42, else [EXECUTE, SEAL, DELEGATE]. Score defaults: bobVerdict?.score ?? (ALLOWED ? 0.99 : 0.1).
3. Pre/postconditions: pre: bytecodeTag with payload/artifactHash/compiledFrom; post: four pass records; sealing always runs even when policy DENIED (runAllPasses does not short-circuit — read observation).
4. Mutation/side effects: none (pure functions over tag objects); timestamps via new Date().toISOString().
5. Numerical representation: opCount integer; stackDepthEst integer ≥ 0; confidence 0.99/0.0; score double; 0.42 threshold.
6. Overflow/precision: counts are small integers; no overflow concern.
7. Memory ownership/layout: returns fresh objects; no retained state (prevSeal passed in by the caller).
8. Dependencies/call sites: node:crypto (SHA-256 labelled blake3); no internal imports; called by nothing in scope as read (the pipeline in K10 has its own inline policy stage).
9. Error handling: no throws read; missing fields produce violations (policy) rather than errors.
10. Termination: single linear scan of payload tokens per pass.
11. Complexity: O(tokens) telemetry; O(1) other passes.
12. Verification evidence: no tests as read.
13. Janet strategy: four pure Janet functions + a runner preserving the order telemetry→policy→sealing→rights and the exact thresholds (10000 ops, 0.42 score, 0.99/0.0/0.1 confidences); record the no-short-circuit behaviour as a decision (sealing a DENIED payload is by design here, unlike K10's abort).

### K75 — K26 — Claim guard / SGML + hedge check (backend/snap-os-bridge/claimguard.mjs) (reader C2)
1. Input/output: guardClaim(claim) → {verified: true, cid, seal, sgml} on pass, or a rejection (exact failure shape per the file — verified:false with reason); CLI reads claim JSON from stdin when run as claimguard.mjs, exits 0/1. encodeAsSgml(claim) → SGML string; z3OracleCheck(sgml) → bool.
2. Math definition: encodeAsSgml emits a DOCTYPE declaring elements claim/source/bytecode/result/actor and the claim as SGML. z3OracleCheck is structural only (the file's own comment admits Z3 is not called): checks the four elements exist, rejects empty results and hedge phrases (case-insensitive substrings: "i think", "probably", "it seems", "might be", "could be", "i believe"). On pass, cid = "blake3:" + SHA-256(sgml) (SHA-256, not blake3 — read observation), seal = {cid, verified: true, oracle: "dsssl-z3-structural", reason, timestamp: Date.now()}.
3. Pre/postconditions: pre: claim object with source/bytecode/result/actor; post: verified claim with cid + seal, or rejection.
4. Mutation/side effects: none except stdin/stdout in CLI mode.
5. Numerical representation: timestamps are Date.now() ms; no other numerics.
6. Overflow/precision: not applicable.
7. Memory ownership/layout: strings only; no retained state.
8. Dependencies/call sites: node:crypto, node:child_process (execSync imported, unused as read); called by pipeline.mjs execute phase (K10).
9. Error handling: missing elements / empty result / hedge phrase → rejection (not verified); malformed stdin JSON presumably throws (CLI path).
10. Termination: O(claim size) string scans.
11. Complexity: O(n) encoding + O(n × phrases) hedge scan.
12. Verification evidence: no tests as read. The "oracle" is a substring list, not a solver; the CID label is wrong (SHA-256, not blake3).
13. Janet strategy: Janet port of SGML encoding + the structural/hedge check with the exact phrase list; keep the oracle name "dsssl-z3-structural" only as a label for the structural check — never present it as Z3 verification; fix the CID label to sha256 (recorded divergence) or preserve "blake3:" as a compat string with a comment.

### K76 — K27 — Bifrost policy decision (Lean Bifrost/Policy.lean + Bifrost/State.lean + Bifrost/Attestation.lean; Rust bifrost-policy/src/lib.rs; Prolog policy/*.pl) (reader C2)
1. Input/output: decide(event, state) → Bool (Lean); policy_decide(payload, state) → bool, enforce(payload, state) → Result<(), PolicyViolation> (Rust); Prolog policy_allows/4, valid_jit_request/4, valid_transfer/4, valid_jit_compile/3, chain_valid/1, height_monotone/1, pubkey_valid/1.
2. Math definition: Lean decide: jitCompile → wormSealed(souliir) && !wormSealed(wasm); capTransfer → (isZero(policyCid) || wormSealed(policyCid)) && (isZero(capHash) || capExists(capHash)); attestation → epochRoot(epoch) == some(rootCid); contextHandoff → wormSealed(contextCid) && (summary sealed if present, else true). valid* Props are the declarative counterparts; validEvent is their disjunction. Attestation validity adds: epoch root matches state + kernel measurement == expected golden values + prev attestation absent or sealed. Prolog adds trust/gas layers: policy_allows requires From trust ≥ 128, To trust ≥ 0, worm_sealed(PolicyCID), \+ transfer_blocked(From,To) (only koko→silverback blocked); opt levels 0 always / 1 needs trust ≥ 64 / 2 needs trust ≥ 128; gas must satisfy 0 < Gas ≤ allocation (default 1,000,000); INV-1..INV-5 (valid_transfer, valid_jit_compile, chain_valid by recursion to genesis, height_monotone genesis→0 else prev+1, pubkey_valid = \+ revoked_pubkey).
3. Pre/postconditions: pre: event + state (worm set, caps map, epoch roots); post: Bool/Result; no state mutation.
4. Mutation/side effects: none in decide/policy_decide (pure predicates over the state); the Prolog facts (worm_sealed, trust_level, cap_rights, gas_allocation, event, revoked_pubkey) are asserted by a Rust bridge that does not exist in scope — the .pl files cannot run as loaded (read observation).
5. Numerical representation: trust levels are integers (silverback 255, council ≥ 128, user < 128 per the Prolog comment; the Prolog default trust_level(_,128) makes everyone "elevated" — a stub, read observation); gas u64; opt level u8; rights bits u8.
6. Overflow/precision: boolean/bitwise ops only; height +1 is u64 (no overflow handling read).
7. Memory ownership/layout: Lean State is List-based (linear scans); Rust PolicyState borrows &WormFs; Prolog facts are a database.
8. Dependencies/call sites: Lean decide is the spec for Rust policy_decide; Rust policy_decide is called by nothing in scope as read (no caller wires it into seal.rs — sealing enforces only the WORM preconditions, not policy_decide); the .pl files are referenced by genesis_fixture.rs only as a sealed blob (the policy text itself), never executed.
9. Error handling: enforce returns PolicyViolation{payload: Debug(payload)} on false; Prolog failure = denial (no error values).
10. Termination: decide is O(state size) linear scans; chain_valid recurses to genesis (depth = chain height).
11. Complexity: O(|worm| + |caps| + |epochRoots|) per decision in the Lean model; O(1) hash lookups in the Rust WormFs version.
12. Verification evidence: Rust tests (9, entry 10 of §1) cover the three Rust arms; the Lean theorem decide_sound is UNPROVED (`sorry`, tracked P0/Week 3); decide_complete is not even stated. Divergences (read observations): the Rust stub drops the capExists check, drops the !wormSealed(wasm) freshness check, and has no attestation arm; the Prolog defaults (trust 128 for everyone, cap_rights full 0b11111, cap_owner always true) make the .pl policy permissive-by-default.
13. Janet strategy: ONE Janet policy module implementing the Lean decide (the fuller spec) + the Prolog trust/gas layers as explicit predicates over Janet tables (worm set, caps map, epoch roots, trust table, gas allocations, revocation sets); the Rust stub's dropped checks and the Prolog stub defaults are NOT reproduced — the Janet module takes real facts as inputs and fails closed on missing facts; the sorry means no proof evidence carries over.

### K77 — K28 — Bifrost audit chain: CID / seal / DAG / WORM / verify (backend/snap-os/bifrost/src/event.rs, dag.rs, worm.rs, seal.rs, verify.rs, append.rs, bin/bifrost.rs) (reader C2)
1. Input/output: seal_genesis/seal_cap_transfer/seal_jit_compile/seal_context_handoff/seal_payload → Result<Cid>; verify_chain(head, dag, worm) → VerifyReport {head, event_count, height, chain: Vec<Cid> newest-first, errors: Vec<String>, ok}; verify_event(event, worm) → Vec<String> errors; WormFs.seal_blob(bytes, sealed_by) → Cid; read_blob(cid) → bytes; DagStore insert/get/head/height/contains/walk_from.
2. Math definition: Cid = blake3-256 (32 bytes, hex-encoded). Event CID = blake3(canonical JSON envelope {height: u64, timestamp: u64, prev: hex|null, pubkey: hex, payload} in struct field order). Signature = ed25519 over cid bytes. Commit protocol: resolve prev+height → envelope → CID → sign → self-check event.verify() → seal event JSON as a WORM blob (WormViolation tolerated) → DAG insert (single sled batch: event JSON + __head__ + __height__ BE u64) → return CID. Genesis = zero-CID CapTransfer at height 0. WORM layout: blobs/<cid_hex[0..2]>/<cid_hex>.bin + meta sled DB cid_hex → BlobMeta{cid, len, sealed_at, sealed_by_pubkey}. DAG: sled tree "events", keys cid_hex → JSON(Event), plus __head__/__height__. Verify layers per event, head→genesis: CID integrity, signature, continuity (prev in DAG; None+height≠0 → error; height must equal the running expected height carried down via checked_sub(1)), WORM containment (CapTransfer: policy_cid sealed unless all-zero; JitCompile: soulir_cid sealed; ContextHandoff: context_cid + summary_cid if present). Append queue: SegQueue, single writer thread, flush at 1024 events or 100 ms, head in RwLock<Option<Cid>>.
3. Pre/postconditions: pre: seal_cap_transfer requires policy_cid sealed; seal_jit_compile requires soulir_cid sealed (wasm freshness NOT enforced in code despite the doc); seal_context_handoff requires context_cid (+summary if Some) sealed; seal_payload requires NOTHING (bypasses all preconditions, height 0 when no prev); genesis requires empty chain (GenesisExists otherwise); post: head advanced, height +1, event JSON WORM-sealed.
4. Mutation/side effects: sled DB writes, filesystem blob writes + chmod a-w (make_immutable failures only logged; the documented ext4 FS_IMMUTABLE_FL is NOT implemented), wall-clock timestamps, fresh random Ed25519 key generated on every Bifrost::open (no key persistence — each open is a new identity, read observation).
5. Numerical representation: CIDs 32 bytes; heights/timestamps u64; gas u64; opt level u8; BlobMeta len u64, sealed_at unix seconds.
6. Overflow/precision: height+1 is plain u64 addition; timestamp unwrap_or_default → 0 on clock error; seal_blob writes the file BEFORE the metadata record (crash between leaves an unindexed blob — read observation).
7. Memory ownership/layout: DagStore owns a sled Db + "events" tree; WormFs owns blobs_root PathBuf + sled Db; Bifrost owns both + an in-memory SigningKey; AppendQueue shares Arc<SegQueue> + Arc<RwLock<head>>.
8. Dependencies/call sites: blake3, ed25519-dalek, sled, serde_json, hex, crossbeam, rand; called by BifrostBridge (K36), the CLI (entry 16), AppendQueue (entry 15), genesis_fixture (entry 24), chain_live (entry 64), jit-gateway (K13, via subprocess).
9. Error handling: BifrostError enum (Io/Json/Sled/CidMismatch/WormViolation/NotFound/BadSignature/BrokenChain/GenesisExists/EmptyChain/Serialize); verify_chain always returns Ok(report) with errors collected as strings (Err only on I/O/DB failure); seal errors are stringified in the append path; is_sealed swallows DB errors as false.
10. Termination: verify_chain is O(chain length); walk_from stops at the first missing event; drain_loop sleeps 1 ms per idle iteration and flushes remaining work on shutdown.
11. Complexity: seal O(payload size) hashing + O(1) DB ops; verify O(n) events; event_count is an O(n) scan (test-only).
12. Verification evidence: unit tests in dag.rs (4), event.rs (6), seal.rs (12), verify.rs (4), worm.rs (6), append.rs (4), genesis_fixture.rs (6 tests incl. concurrent append) — all read; they exercise the code as written, including the seal_payload bypass (concurrent_append test pushes zero-CID CapTransfers through it).
13. Janet strategy: RETAINED native interface for blake3/ed25519/sled/filesystem — Janet does not reimplement the crypto or the store. Janet side: (a) a client that constructs the canonical envelope JSON in the exact field order and calls the native seal/verify; (b) a Janet port of verify_chain's four layers for offline audit of exported chains; (c) the seal-chain design consolidates K5/K14 here — one chain format (envelope field order, __head__/__height__ keys, blob sharding, BlobMeta fields) shared by all callers; (d) seal_payload's precondition bypass and the per-open fresh key are recorded as behaviours Janet callers must not rely on (call the checked seal_* fns; persist keys).

### K78 — K29 — JIT compile policy: opt level + gas budget (backend/snap-os/bifrost/policy/jit_compile.pl; soulvm/src/bridge.rs gas formula; soulvm/src/jit/compiler.rs flags) (reader C2)
1. Input/output: valid_jit_request(SoulCID, SoulIR_CID, OptLevel, GasEstimate) → success/failure (Prolog); gas = body.len() × 10 (bridge.rs); JIT flags: use_colocated_libcalls=false, is_pic=false, opt_level=speed (compiler.rs).
2. Math definition: opt_level_permitted: 0 always; 1 requires trust ≥ 64; 2 requires trust ≥ 128. gas_budget_valid: Gas > 0 and Gas ≤ allocation (default allocation 1,000,000). Bridge gas estimate: 10 gas units per SoulFunc body instruction, opt_level hardcoded 1 in seal_jit_compile. Cranelift opt_level is "speed" regardless of the SoulVM opt_level (the two levels are unrelated as read).
3. Pre/postconditions: pre: SoulIR sealed in WORM (valid_jit_request) + trust/gas facts; post: boolean gate.
4. Mutation/side effects: none (pure predicates + a pure arithmetic formula).
5. Numerical representation: opt level u8 (0/1/2); gas u64; trust integer thresholds 64/128.
6. Overflow/precision: body.len() × 10 is u64 multiplication (no overflow check read; a >2^60-instruction function would wrap — not reachable in practice).
7. Memory ownership/layout: no state (facts asserted by the bridge in Prolog; the Rust side computes gas from the function value).
8. Dependencies/call sites: Prolog facts from the (missing) bridge; bridge.rs seal_jit_compile calls the formula; compiler.rs ignores the SoulVM opt_level entirely.
9. Error handling: Prolog failure = denial; gas 0 fails gas_budget_valid (Gas > 0) — note the CLI defaults gas to 0 (entry 16), so a CLI jit_compile with no --gas flag produces an event whose gas estimate would fail the Prolog policy (read observation).
10. Termination: O(1) predicates.
11. Complexity: O(1).
12. Verification evidence: no tests for the Prolog rules as read; bridge gas formula is exercised indirectly by chain_live/genesis tests (heights only, not gas values — the genesis test asserts gas_estimate 55_000/42_000 round-trips through the event, not the 10/instruction formula).
13. Janet strategy: Janet predicates opt-permitted(level, trust) and gas-valid(gas, allocation) with the exact thresholds (64/128, 1,000,000 default) + the gas formula (10/instruction) as a pure fn; the SoulVM opt_level → Cranelift "speed" mapping is recorded as a fixed choice, not a parameter; CLI gas default 0 is flagged as a policy failure, not reproduced silently.

### K79 — K30 — Context hydrator (backend/snap-os/context-hydrator/src/lib.rs) (reader C2)
1. Input/output: ContextSnapshot {soul_id: u64, timestamp: u64, chain_height: u64, loaded_funcs: Vec<String>, last_result: Option<i64>, custom: JSON Value}; hydrate(soul_id, snap); get(soul_id) → Option<Snapshot>; freshen(soul_id, key, value); age_seconds(soul_id) → Option<u64>; is_stale(soul_id, max_age_secs) → bool.
2. Math definition: age = now_secs() saturating_sub snapshot.timestamp; is_stale = age ≥ max_age_secs, unknown soul → true. freshen sets one key in custom (if custom is an object, insert; else replace the whole custom with a fresh single-key object — discarding the old scalar, read observation) and refreshes timestamp to now. new() snapshot: timestamp now, chain_height 0, no funcs, last_result None, custom Null.
3. Pre/postconditions: pre: any soul_id; post: snapshot stored/cloned/updated; get clones the snapshot.
4. Mutation/side effects: Arc<Mutex<HashMap<u64, ContextSnapshot>>>; lock poisoning swallowed silently (hydrate becomes a no-op, get returns None).
5. Numerical representation: soul_id/chain_height/timestamp u64 (unix seconds); last_result i64.
6. Overflow/precision: saturating_sub prevents underflow; timestamp is seconds (not ms).
7. Memory ownership/layout: in-memory map only, no persistence; snapshots cloned on get.
8. Dependencies/call sites: serde/serde_json, std; no callers in scope as read.
9. Error handling: no errors — Option/bool returns; poisoned lock degrades silently.
10. Termination: O(1) hash operations.
11. Complexity: O(1) per op.
12. Verification evidence: tests hydrate_and_retrieve, freshen_updates_key, stale_after_threshold (120 s old, stale at 60 s, fresh at 300 s), unknown_soul_returns_none.
13. Janet strategy: translated — Janet table keyed by soul_id + epoch-seconds arithmetic; preserve the exact staleness rule (age ≥ max, unknown = stale) and the freshen non-object replacement behaviour (recorded); lock-poisoning degradation has no Janet equivalent (Janet is single-threaded here — note it).

### K80 — K31 — Dialect compilers: EmojiScript / PoetCode / Scratch → SoulFunc (backend/snap-os/craft-crypto/src/emoji.rs, poet.rs, scratch.rs, lib.rs) (reader C2)
1. Input/output: each dialect implements compile(input: &str) → Result<SoulFunc, CraftError>; shared SigilProgram::lower(name) → SoulFunc {name, params: [], returns: [I64], locals: [], body: Vec<Instruction>}; compile_and_seal(dialect, input, bridge) compiles then seals via the bridge.
2. Math definition: SigilOp → Instruction lowering (entry 29 of §1): Push→I64Const, PushF→F64Const, BinOp→I64Add/Sub/Mul/DivS/And/Or/Xor or F64Add/Sub/Mul/Div, Jump→Br, JumpIf→BrIf, CapGate→CapCheck, Call→Call, Ret→Return, Alloc/Load/Store→same. EmojiScript lexer: grapheme clusters (unicode-segmentation); 🔢<digits> → Push(i64); ➕/➖/✖(️)/❌/➗/🤝(And!)/🔗/👐(Or)/🔀/🌀(Xor)/⊕ → BinOp; ↩(️)/🔙/🔚 → Ret; arg ops pop preceding Pushes in reverse (🔑 pops rights then slot → CapGate; ⚡ Call; 🏗️ Alloc(size, type_tag); 📤 Load; 📦 Store; ➡️ Jump; ❓ JumpIf); unknown grapheme → InvalidEmoji; empty → EmptyProgram. Function names: emoji_fn_<FNV-1a hex>, poet_<hash>, scratch_fn_<hash>; FNV-1a 64-bit (offset 0xcbf29ce484222325, prime 0x100000001b3, wrapping mul, 16 lowercase hex). PoetCode: line-oriented, case-insensitive; "speak" first word → Return; "guard" → CapCheck{slot_ordinal, rights 0x01}; "push" + number word (one..ten) or Arabic numeral → I64Const; add/subtract/multiply/divide anywhere → arithmetic ops; unrecognised words silently ignored. Scratch: JSON linked list {type, args, next} walked recursively: const/add/sub/mul/div/cap_check/call/alloc/load/store/return/jump/jump_if; unknown type → UnknownBlock; args via as_i64/as_u64 + try_from (floats/negatives/out-of-range → InvalidBlockArgument).
3. Pre/postconditions: pre: source string (EmojiScript/verse/JSON); post: SoulFunc with no params, one I64 return, or CraftError.
4. Mutation/side effects: none (pure compilation); compile_and_seal seals via the bridge (K36) as a side effect.
5. Numerical representation: i64 literals (EmojiScript digits parsed as i64; overflow → InvalidNumber); PoetCode numbers one..ten + i64 parse; Scratch args i64/u32/u8/usize via JSON numbers; f64 only via PushF (no lexer produces it — NumberF is dead as read).
6. Overflow/precision: `as u8`/`as u32` truncations in the EmojiScript arg pops (e.g. rights 300 → 44, silently); PoetCode slot parse unwrap_or(0); Scratch try_from rejects out-of-range values (no truncation there — the two dialects differ, read observation); 🤝 means AND here but MODULO in the pipeline EmojiScript VM (K10) — same glyph, different semantics (read observation).
7. Memory ownership/layout: ops collected in a Vec<SigilOp>, then consumed into the SoulFunc body; no retained state.
8. Dependencies/call sites: soulvm::{SoulFunc, Instruction, ValType, BifrostBridge}, unicode-segmentation, serde_json; called by soul-agent load_named (K34) and the agent/bus live tests (42 = 7×6 and 40+2).
9. Error handling: CraftError enum: InvalidEmoji(String), EmptyProgram, InvalidNumber(String), UnknownBlock(String), InvalidBlockArgument{block, index}, InvalidJson(#[from] serde_json::Error). EmojiScript lex errors on the first bad grapheme; PoetCode never errors on unknown words.
10. Termination: EmojiScript/PoetCode are single linear scans; Scratch walk recurses on `next` with no depth limit (deep chains can stack-overflow).
11. Complexity: O(input size) for all three; FNV-1a O(input bytes).
12. Verification evidence: tests in emoji.rs (5), poet.rs (3), scratch.rs (3), lib.rs lowers_all_sigil_ops (1) — all read; they pin the exact lowered instruction sequences (e.g. 🔢40 🔢2 ➕ ↩️ → I64Const(40), I64Const(2), I64Add, Return).
13. Janet strategy: translated — three Janet compilers (grapheme lexer needs a grapheme-cluster segmentation equivalent in Janet; the EmojiScript/PoetCode/Scratch mappings port verbatim) + the shared lowering table + FNV-1a naming; record the divergences: 🤝 AND-vs-modulo (keep the craft-crypto meaning in the dialect compiler, the pipeline meaning in the VM, and name them differently), `as`-truncation vs Scratch try_from strictness (preserve per dialect), Scratch recursion needs a depth cap.

### K81 — K32 — LispMachine composition (backend/lisp-rs/machine.rs) (reader C2)
1. Input/output: new()/with_agent(id) → machine; eval_str(input) → Result<Word, EvalError>; eval_expr(expr) → Result<Word, EvalError>; checkpoint(reason) → Result<String seal>; gc() → usize freed; restore(dump) → machine; display(word) → String (depth cap 32, "..." beyond).
2. Math definition: machine owns heap + symbols + env + vault + tick (u64, starts 0) + agent_id (default "METATRON"). new() installs 16 builtins in the global frame (cons car cdr + - * / eq? = null? atom? list not print < > → opcodes 0–14). eval_str parses (K2) then evaluates in the global frame (K1). checkpoint snapshots (K5) and increments tick after sealing. gc marks env roots (K4) then sweeps (K3). restore takes tick = dump.tick + 1, agent_id from the dump, and a FRESH vault. display pretty-prints Words resolving symbols/strings via the symbol table, with a depth cap of 32.
3. Pre/postconditions: pre: none; post: eval results are Words; tick advances only via checkpoint (not via eval).
4. Mutation/side effects: heap/env/vault/tick mutated by eval/checkpoint/gc; print builtin writes stdout (K1).
5. Numerical representation: tick u64; display renders i64 plainly; symbols shown by name (or "?" if uninterned).
6. Overflow/precision: tick+1 plain addition; no numeric computation here.
7. Memory ownership/layout: machine owns all four stores by value; Evaluator borrows them mutably per eval call; install_builtins binds Builtin opcode Words in frame 0.
8. Dependencies/call sites: depends on K1–K5 and the missing crate::chain (via world.rs); called by Repl (K17) and (per lib.rs) the binary entry.
9. Error handling: eval errors propagate EvalError; checkpoint errors propagate ChainError (missing module); display never fails.
10. Termination: eval bounded by K1's depth 512; gc bounded by heap size; display bounded by depth 32.
11. Complexity: eval_str O(parse + eval); checkpoint O(snapshot clone); gc O(heap).
12. Verification evidence: tests test_integer_eval, test_addition ((+ 1 2)=3), test_define_and_lookup, test_if_true, test_if_false, test_lambda ((square 7)=49 via a single-param lambda — consistent with the K1 bind_params defect), test_checkpoint_and_chain (seal non-empty, chain_length 1, tick 1), test_nested_arithmetic ((* (+ 2 3) (- 10 4))=30), test_cons_car_cdr, test_display. They exercise the missing crate::chain via checkpoint, so they cannot run as the crate stands.
13. Janet strategy: Janet machine record holding the evaluator state (K1), env (K4), vault/chain (K5/K28), tick, agent_id; install the same 16 builtins in the global frame; display with the same depth cap; restore semantics preserved (tick+1, fresh vault).

### K82 — K33 — Buddy allocator (backend/snap-os/silverback/src/memory/buddy.rs) (reader C2)
1. Input/output: alloc(size: usize) → Option<u32> byte offset; free(offset: u32, size: usize); allocated_bytes() → usize; pool_size() → 16384; unsafe ptr(offset) → *mut u8.
2. Math definition: classic buddy allocator over a static 16 KiB pool. Block sizes are powers of two from 2^5 (32 B) to 2^14 (16 KiB); NUM_ORDERS = 10. order_for_size: size 0 → None; clamp to min 32 B; order = ceil(log2(size)) via leading_zeros (order_abs = 64 − leading_zeros(size−1)); reject outside [5,14]. alloc finds the smallest order ≥ target with a free block, pops it, splits down pushing buddies (buddy = offset + block_size(split_order)), zeroes the block, allocated += block size. free recomputes the order from the caller's size, allocated saturating_sub, then merges with the buddy (buddy_offset = offset ^ block_size(order)) while the buddy is in the free list and order < MAX, then pushes the merged block. Free lists are intrusive: each free block's first 4 bytes hold the next offset (NULL_OFFSET = u32::MAX); new() seeds the top order with offset 0.
3. Pre/postconditions: pre: alloc size > 0 and ≤ 16 KiB (else None); free expects the SAME size the block was allocated with and a valid offset; post: allocated block is zeroed; freed block is merged where possible.
4. Mutation/side effects: mutates pool bytes, free_lists, allocated counter; no I/O; unsafe raw-pointer reads/writes for the intrusive list.
5. Numerical representation: offsets/sizes are u32/usize; orders are usize; NULL_OFFSET = u32::MAX.
6. Overflow/precision: order_for_size uses (size−1).leading_zeros() — size is clamped ≥ 32 first, so no underflow; buddy_offset XORs with block size; free() guards buddy + block_size > POOL_SIZE; allocated uses saturating_sub on free but plain += on alloc.
7. Memory ownership/layout: the pool is a [u8; 16384] array owned by the allocator struct; no heap allocation; bookkeeping lives inside the pool itself.
8. Dependencies/call sites: core only; no callers in scope as read (the runtime owns an ImmixHeap, not a BuddyAllocator — the buddy allocator is currently unused by soulvm as read).
9. Error handling: alloc returns None when no block fits or size is invalid; free silently returns on an invalid size (order_for_size None) — a wrong-size free corrupts the free lists instead of erroring (read observation); ptr() is unsafe with no validation.
10. Termination: alloc/free loops are bounded by NUM_ORDERS (10); find/split/merge are O(orders).
11. Complexity: alloc O(orders + block size) for the zeroing loop; free O(orders × free-list length) via remove_from_free_list's linear scan; allocated_bytes O(1).
12. Verification evidence: tests alloc_and_free_small (64-aligned, allocated 64 → 0 after free), alloc_many_disjoint, zero_on_alloc, coalesce_after_free (two 32 B blocks freed → 8 KiB allocatable), alloc_max_order (whole pool, then exhaustion, then recovery).
13. Janet strategy: RETAINED as a kernel-memory reference only — Janet GC owns real memory. A Janet simulation may reproduce the algorithm over a Janet bytevector for testing/verification, but no Janet allocation path should use it. The free-with-wrong-size hazard is a native-side correctness note, not a Janet behaviour.

### K83 — K34 — Soul agent + bus (backend/snap-os/soul-agent/src/agent.rs, handle.rs, error.rs; soul-bus/src/bus.rs, error.rs) (reader C2)
1. Input/output: AgentHandle::spawn(soul_id, bridge?) → Result<Handle>; load(func) / load_named(source, dialect) → Result<String name> / load_dialect → Result<()>; call(name, args: Vec<i64>) → Result<i64>; is_alive() → bool; shutdown(self). SoulBus: new/register/spawn_soul/call/load/broadcast/despawn/souls/soul_alive.
2. Math definition: per-soul agent loop on a dedicated thread named "soul-{id}": messages Load{func, reply: SyncSender<Result<(), AgentError>>} / Call{name, args, reply: SyncSender<Result<i64, AgentError>>} / Shutdown over an unbounded mpsc channel. Load compiles via SoulRuntime.compile (K36) and inserts (compiled, arity=params.len()) under func.name (silently replacing an existing function of the same name). Call dispatches: arity must equal args.len() (ExecError otherwise), then transmutes func.code to extern "C" fn() / fn(i64) / fn(i64,i64) -> i64 for arities 0/1/2 and calls it; arity ≥ 3 → ExecError "arity N not yet supported (Sprint 3)". Bus registry: HashMap<u64, AgentHandle> behind Arc<Mutex>; register replaces an existing handle and shuts the replaced one down; broadcast snapshots the registry sorted by soul_id and calls func_name on each with cloned args, collecting Vec<(u64, Result<i64, BusError>)>; a failed snapshot returns vec![(0, Err)] (soul 0 as error sentinel — read observation).
3. Pre/postconditions: pre: spawn blocks on a sync startup channel (AgentDead if it closes); load/call check ensure_alive first (AgentDead if not alive); post: load returns the func name; call returns the i64 result; shutdown joins the thread.
4. Mutation/side effects: spawns OS threads; mpsc channel traffic; JIT compilation (K36); bifrost sealing when a bridge is attached; shutdown sends Shutdown + joins (join errors ignored).
5. Numerical representation: soul_id u64; args/results i64; arity usize.
6. Overflow/precision: no arithmetic on values (only arity comparison).
7. Memory ownership/layout: SoulAgent owns SoulRuntime + HashMap<String,(CompiledFunc, usize)> + the inbox Receiver; AgentHandle shares Arc<Lifecycle{alive: AtomicBool, thread: Mutex<Option<JoinHandle>>>}>; CompiledFunc holds a raw *const u8 code pointer (Send+Sync by unsafe impl).
8. Dependencies/call sites: soulvm (SoulRuntime, CompiledFunc, BifrostBridge), craft-crypto Dialect (K31), silverback (via soulvm); called by the bus tests and genesis (K36).
9. Error handling: AgentError {AgentDead, CompileError(String), NoSuchFunc(String), ExecError(String), DialectError(String)}; BusError {UnknownSoul(u64), AgentError(AgentError), BusPoisoned}; lock poisoning → BusPoisoned (except souls(), which returns an empty vec); reply-recv disconnect → AgentDead; load errors: DialectError (compile) vs CompileError (JIT) are distinct.
10. Termination: agent loop ends on Shutdown or channel disconnect; spawn/call/load block on reply channels (no timeouts as read — a hung agent thread blocks the caller forever).
11. Complexity: O(1) dispatch (HashMap); broadcast O(souls × call cost); load O(compile cost).
12. Verification evidence: agent_live.rs tests (emoji 7×6=42, scratch 40+2=42, shutdown_is_clean) and bus_live.rs tests (two souls independent 42/99, broadcast all 1, unknown soul 99, despawn) — all read.
13. Janet strategy: retained native execution for the JIT call path (transmuted code pointers cannot exist in Janet); the Load/Call/Shutdown protocol + registry + broadcast semantics port to Janet as a table of agent fibers with channels (Janet's ev/chan or plain tables + coroutines), with the same error taxonomy and the same broadcast ordering (sorted by soul_id); arity ≥ 3 must be supported or explicitly rejected with the same message; the soul-0 broadcast error sentinel must be replaced by a proper error value (recorded divergence).

### K84 — K35 — Soul narrator (backend/snap-os/soul-narrator/src/lib.rs) (reader C2)
1. Input/output: Narrator::narrate(&MachineEvent) → String. MachineEvent variants: SoulSpawned{soul_id}, SoulDespawned{soul_id}, FuncLoaded{soul_id, func_name}, FuncCalled{soul_id, func_name, result: i64}, ChainSealed{cid, event_type}, FluxConsultation{soul_id, instrument, steps: usize}, HealthSignal(String).
2. Math definition: seven format templates (exact strings): "Soul {id} has come online and is ready." / "Soul {id} has gone offline." / "Soul {id} loaded a new program called {name}." / "Soul {id} ran a program and got {result}." (func_name ignored) / "A new {event_type} was sealed to the permanent record." (cid ignored) / "Soul {id} received a financial plan with {steps} step[s] to {instrument lowercase}." (plural "s" unless steps == 1) / "System health: {msg}". Rule-based, Sprint 1; "LLM layer wires in Sprint 2" per the doc comment.
3. Pre/postconditions: pre: any MachineEvent; post: a sentence string; no failure mode.
4. Mutation/side effects: none (pure formatting).
5. Numerical representation: soul_id u64, result i64, steps usize rendered as decimal.
6. Overflow/precision: not applicable.
7. Memory ownership/layout: no retained state (Narrator is a unit struct).
8. Dependencies/call sites: none (no imports at all); no callers in scope as read (serde/serde_json are declared in Cargo.toml but unused by this file).
9. Error handling: none — total function.
10. Termination: O(1) formatting.
11. Complexity: O(output length).
12. Verification evidence: tests narrate_each_variant, narrate_flux_consultation_mentions_instrument, narrate_chain_seal_mentions_record — all read.
13. Janet strategy: translated — seven Janet format functions over event tables, preserving the exact strings (including the ignored fields and the singular/plural rule); the FluxConsultation instrument lowercasing is preserved.

### K85 — K36 — SoulVM runtime + Cranelift JIT + bridge + genesis (backend/snap-os/soulvm/src/runtime.rs, jit/compiler.rs, bridge.rs, genesis.rs, bytecode.rs) (reader C2)
1. Input/output: SoulRuntime::new(soul_id) → Result<Self, String>; compile(&SoulFunc) → Result<CompiledFunc{code: *const u8, arity}, String>; alloc(size: u32, type_tag: u32) → Option<GcPtr>; mint_cap(parent_slot, dest_slot, new_cap) → Result<(), CapError>; check_rights(slot, required) → Result<(), CapError>; collect(); soul_id(). JitEngine::compile(SoulFunc) → CompiledFunc. BifrostBridge::new/seal_jit_compile/seal_cap_transfer/with_bifrost/shared_chain/pubkey_cid. spawn_genesis_soul(soul_id, bridge) → Result<GenesisSoulReport{soul_id, result, chain_height}, String>.
2. Math definition: SoulFunc {name, params/returns/locals: Vec<ValType(I64/F64)>, body: Vec<Instruction>} — 40 instruction variants (entry 56 of §1). JIT: Cranelift 0.132.1, flags use_colocated_libcalls=false, is_pic=false, opt_level=speed, native ISA; one Cranelift Variable per param+local; entry block binds params; single-block translation with a compile-time value stack: consts, i64 add/sub/mul/divS(sdiv)/and/or/xor/shl/shrS(sshr), comparisons icmp + uextend to i64 1/0, f64 add/sub/mul/div, LocalGet/Set, Load (i64 at ptr+offset)/Store (pop value then ptr), Return (pop or empty), Nop; CapCheck/CapInvoke emit an unconditional trap (TrapCode user(1)) and set terminated; Br/BrIf/BrIfZ/Call/Alloc return Err "{instr:?} not yet supported in single-block JIT". Branch-target blocks are created in a pre-scan but never switched to (dead as read). Default return appended when unterminated (empty returns → return []; else top-of-stack, else iconst 0). Bridge: seal_jit_compile serialises the func to JSON, seals it as the SoulIR blob (WormViolation → recompute CID), wasm_cid = blake3(soulir_bytes || ":native") as a proxy, gas = body.len() × 10, opt_level 1; seal_cap_transfer uses the 17-byte cap encoding (object_id LE 8 + rights byte + badge LE 8; cap_type and sealed NOT included) with soul_cid = blake3(soul_id LE), obj_cid = blake3(object_id LE), policy_cid zero, committed via seal_payload. mint_cap: parent must can_delegate (InsufficientRights otherwise), child rights = new rights AND parent rights, insert, then seal. check_rights: NullCap if null, InsufficientRights if !has(required). Genesis: root Endpoint cap (ALL, badge 0) at slot 0 → compile+run genesis_ping (I64Const(1); Return) → mint exported Endpoint cap (READ|INVOKE, badge 1, object soul_id+1) slot 0→1 → read chain height.
3. Pre/postconditions: pre: compile requires a well-formed SoulFunc (stack underflow → "stack underflow", unknown local → "local {idx} out of range"); mint_cap requires the parent slot to exist and delegate; post: compiled code pointer + optional JitCompile seal; minted cap + optional CapTransfer seal.
4. Mutation/side effects: JIT module state (compiled functions never freed as read); heap allocation (K37); CSpace mutation (K38); bifrost sealing (K28) with ALL errors swallowed ("cap / JIT operations must never fail because of audit" — bridge header); genesis writes the chain.
5. Numerical representation: i64/f64 values; gas u64; cap encodings are little-endian byte strings.
6. Overflow/precision: Cranelift iadd/isub/imul wrap (two's-complement); sdiv traps on divisor 0 and on i64::MIN / -1 (Cranelift semantics — the JIT has no DivZero guard, unlike K1); f64 ops are IEEE-754; gas multiplication has no overflow check.
7. Memory ownership/layout: SoulRuntime owns CSpace<256> + ImmixHeap + JitEngine + optional bridge; CompiledFunc.code is a raw pointer into JIT-owned memory (caller must cast to the right signature — agent.rs K34 does this by arity); GcPtr is a raw *mut u8 to an Immix object header (K37).
8. Dependencies/call sites: cranelift-* 0.132.1, silverback, bifrost; called by soul-agent (K34), genesis tests, chain_live tests.
9. Error handling: compile errors are Strings ("stack underflow", "local N out of range", "{instr:?} not yet supported in single-block JIT", declare/define/finalize errors); runtime errors are String/CapError; bridge seal failures are swallowed (let _ = / early return on lock/serialisation failure); mint_cap insert errors propagate.
10. Termination: JIT translation is O(body length); compiled code itself has no fuel bound (a looping SoulFunc runs forever — Br is unsupported so loops cannot currently be expressed, which bounds this in practice as read).
11. Complexity: compile O(body + locals); mint/check O(1); genesis O(compile + 2 seals).
12. Verification evidence: JIT tests (7: identity, add_two_params, const_return, mul_then_sub, cmp_eq, f64_add, bitwise_xor); runtime tests (3); bridge behaviour via chain_live (4) + genesis_boot (1) + genesis.rs test (chain_height 2). Read consequences: dialect Jump/Call/Alloc ops lower fine (K31) but fail at JIT time; CapCheck — the core capability gate — traps unconditionally, so no compiled function containing one can run; the bridge's ":native" wasm_cid is a proxy, not the machine code.
13. Janet strategy: RETAINED native interface for Cranelift codegen + the raw code-pointer call convention; Janet side: (a) an interpreter for the SoulFunc instruction set (same opcode semantics as §1 entry 56) for all functions the JIT cannot compile (branches, calls, alloc, cap checks) — the interpreter is the correctness reference and the JIT is the fast path; (b) the bridge CID derivations (func JSON → SoulIR, ":native" proxy, 17-byte cap encoding, gas = 10/instruction) reproduced exactly so Janet-sealed events verify against Rust-sealed ones; (c) CapCheck must be implemented in the interpreter (rights check via K38) and must NOT trap unconditionally; (d) genesis becomes a Janet boot sequence (root cap → ping → mint → height read) with the same expected chain_height 2.

### K86 — K37 — Immix GC heap (backend/snap-os/soulvm/src/gc/immix.rs) (reader C2)
1. Input/output: ImmixHeap::new(); alloc(payload_size: u32, type_tag: u32) → Option<GcPtr>; add_root/remove_root(ptr); collect(); block_count()/block_state(idx) → BlockState{Free, Recyclable, Full}; heap_bytes_used() → usize. GcPtr: NULL, is_null, payload() (+16), type_tag(), payload_size().
2. Math definition: mark-region, non-moving GC. Block = 32 KiB = 256 lines × 128 B; object header 16 B [type_tag: u32 | size: u32 | mark: u8 | pad 7] (#[repr(C)], size asserted == 16); payload follows. Allocation is bump-pointer, 8-byte aligned: aligned = (bump+7) & !7. alloc: total = 16 + payload; total > BLOCK_SIZE → None; fast path current block try_alloc; else find_free_block (a block with > 4 free lines); else collect() then retry; else push a new block. Mark: roots only, SHALLOW — payload field scanning is explicitly the caller's responsibility ("in a full GC, the type_tag would dispatch to a field-tracing function"); marks the lines each object occupies. Sweep: walks the bump range by header sizes, clears marks on live objects, zeroes dead objects (write_bytes total) and clears their lines; blocks whose line_map is all 0 get bump reset to 0.
3. Pre/postconditions: pre: payload_size must fit a block with its header (else None); post: returned GcPtr points at a zeroed-payload object header (header written, payload NOT zeroed by init_header — the zeroing happens only for reclaimed objects in sweep and for the block's initial [0u8; 32768]; a fresh block's bytes are zero, but a recycled block's reused region is not re-zeroed unless swept — read observation: alloc does not zero the payload).
4. Mutation/side effects: mutates blocks (bump, line_map, data), roots Vec; unsafe raw-pointer header reads/writes; no I/O.
5. Numerical representation: LINE_SIZE 128, LINES_PER_BLOCK 256, BLOCK_SIZE 32768, HEADER_SIZE 16; type_tag/size u32; mark u8; bump usize.
6. Overflow/precision: total = HEADER_SIZE + payload_size as usize (u32 → usize, no overflow on 64-bit); end_line uses saturating_sub(1); line indices clamped with .min(LINES_PER_BLOCK − 1).
7. Memory ownership/layout: heap owns Vec<Block>, each Block owns Box<[u8; 32768]> + line_map [u8; 256] + bump; GcPtr is a raw *mut u8 (Send by unsafe impl); roots are a Vec<GcPtr>.
8. Dependencies/call sites: core only; owned by SoulRuntime (K36, heap field + alloc/collect); Alloc/Load/Store instructions (K36) are the producers/consumers, but the JIT rejects Alloc (K36) so the heap is currently only reachable via runtime.alloc directly.
9. Error handling: alloc returns None on oversize/exhaustion-after-GC; no errors elsewhere; mark/sweep never fail.
10. Termination: collect is O(blocks × bump range); alloc's GC retry is a single collect (no loop — if still full it grows).
11. Complexity: alloc O(1) amortised (+ GC cost when triggered); mark O(roots × object lines); sweep O(total bump bytes / avg object size); find_free_block O(blocks).
12. Verification evidence: tests alloc_and_read_back, gc_reclaims_unreachable (unrooted object → block Free), gc_retains_roots (root survives, type_tag readable), alloc_many_triggers_grow (409+ objects → ≥ 2 blocks), payload_pointer_is_past_header (diff == 16). Read observations: find_free_block picks a block with > 4 free lines but try_alloc only bumps from the block's bump pointer, so a "recyclable" block's free middle lines are unusable until a full GC resets bump to 0; sweep trusts each header's size field to walk the bump range — a corrupt size misparses the heap.
13. Janet strategy: RETAINED native GC; Janet GC owns real memory. The Immix layout (16 B header, 128 B lines, 32 KiB blocks, shallow mark) is a reference spec for any Janet-side heap simulation or for a future native Immix binding — not a Janet allocation path. If Janet code ever allocates through this heap, it must add the missing field-tracing (type_tag dispatch) first, or the collector will free reachable objects.

### K87 — K38 — Silverback capability system (backend/snap-os/silverback/src/capability/cnode.rs, mint.rs, rights.rs) (reader C2)
1. Input/output: Rights ops (has/restrict/union/is_read/is_write/is_invoke/can_delegate/can_seal, BitOr/BitAnd); CNode<const N> {new/get/insert/delete/size}; CSpace<const N> {new(soul_id)/lookup/insert/delete/cnode_size}; mint(parent, MintArgs) → Result<Cap>; copy(src_space, src, dst_space, dst, mask); transfer(space, src, dst); revoke(space, ptr); seal(space, ptr).
2. Math definition: Rights is a 5-bit u8 bitfield: READ 0b00001, WRITE 0b00010, INVOKE 0b00100, DELEGATE 0b01000, SEAL 0b10000, ALL 0b11111, NONE 0. has = (r & mask) == mask; restrict = r & mask; union = r | mask. Cap {cap_type: CapType (14 variants, Null=0 … DeviceCap=13, #[repr(u8)]), object_id: u64, rights, badge: u64, sealed: bool}; Cap::NULL is the all-zero cap. CNode is a fixed [Cap; N] array, no heap. insert fails SlotOccupied on a non-null slot; delete returns the cap and zeroes the slot (NullCap on empty); get bounds-checks (InvalidSlot). mint: parent null → NullCap; parent sealed → AlreadySealed; parent without DELEGATE → InsufficientRights; child rights = args.rights AND parent.rights (never amplified), sealed=false. copy: copies type/object/badge with rights AND mask, sealed=false (no DELEGATE requirement on the source — read observation). transfer: delete src then insert dst; on insert failure restores src (restore result ignored). revoke: delete slot. seal: null → NullCap; already sealed → AlreadySealed; delete + re-insert with rights AND (READ|INVOKE) and sealed=true (WRITE/DELEGATE/SEAL stripped permanently).
3. Pre/postconditions: pre: slots in range, caps non-null where required; post: rights are monotonically non-increasing across mint/copy/seal; sealed caps can never regain rights (no unseal operation exists).
4. Mutation/side effects: mutates CNode slots in place; no I/O; no_std compatible (core only).
5. Numerical representation: rights u8 (5 bits used); object_id/badge u64; CapPtr wraps usize; CapType discriminants 0–13.
6. Overflow/precision: bitwise ops only; no arithmetic.
7. Memory ownership/layout: CNode/CSpace are fixed-size arrays (const-generic N); Cap is Copy (24 bytes-ish: enum u8 + u64 + u8 + u64 + bool with padding); no heap, no allocation.
8. Dependencies/call sites: core only; used by SoulRuntime (K36, CSpace<256>, mint_cap, check_rights), genesis (K36), bridge cap_bytes (K36, 17-byte encoding), Lean Rights spec (K27, same bit values).
9. Error handling: CapError {InvalidSlot, SlotOccupied, NullCap, InsufficientRights, AlreadySealed}; all operations return Result except the Rights predicates (const bool).
10. Termination: all operations O(1) (array index + bit ops).
11. Complexity: O(1) per operation.
12. Verification evidence: tests in cnode.rs (5), mint.rs (8), rights.rs (3) — all read; they pin the monotonicity rules (mint restricts, double seal fails, transfer restores source on failure only in the happy path — the restore-failure path is untested as read).
13. Janet strategy: RETAINED native kernel primitive for the authoritative table, with a Janet model (fixed-size vector of cap tables + integer bit ops) for simulation and for the K36 interpreter's CapCheck; the rights-monotonicity rules and the exact bit values port verbatim; the copy-without-DELEGATE behaviour is preserved and flagged (it differs from mint); the transfer restore-on-failure is preserved with its ignored-result caveat.

### K88 — K1 — blake3_hash (Rust, src/lib.rs + crypto-wasm.rs, identical) (reader D)
- (1) Input/output: input &[u8] (any length incl. empty — no empty check); output Vec<u8> of exactly 32 bytes.
- (2) Mathematical definition: BLAKE3 keyed-hash compression (Bao tree, 7-round G function over 16-word state, IV from SHA-256 constants, chunk chaining value tree) as implemented by the blake3 crate 1.8.5 — the function itself only calls Hasher::new/update/finalize; the compression function is inside the external crate, not in this file.
- (3) Preconditions: none enforced (empty input accepted, hashed as empty message). Postconditions: output length == 32; deterministic for a given input; same input always yields the same digest.
- (4) Mutation/side effects: none observable — allocates a fresh Vec; no globals, no I/O, no panic hook interaction.
- (5) Numerical representation: bytes; no integers/floats in the wrapper. The blake3 crate internally uses u32 words, little-endian.
- (6) Overflow/precision: none in the wrapper (no arithmetic). Inside the crate, u32 wrapping arithmetic is defined by the algorithm.
- (7) Memory ownership/layout: caller owns the input slice; the returned Vec<u8> is owned by the caller (wasm-bindgen copies it into JS as Uint8Array). Hasher is stack-allocated, dropped at return.
- (8) Dependencies and call sites: blake3::Hasher (crate blake3 1.8.5, Cargo.lock); wasm-bindgen export. Call sites: JS via pkg glue (blake3_hash); used by blake3_verify_wasm (K2) internally via the same Hasher calls; no in-repo Rust callers besides tests.
- (9) Error handling: none — infallible; cannot fail for any input (no Result, no error_code).
- (10) Termination: always terminates; work is linear in input length (single update pass + finalize).
- (11) Computational complexity: O(n) time in input bytes, O(1) extra space beyond the 32-byte output (chunk state bounded).
- (12) Existing verification evidence: unit test test_blake3_hash (input b"test payload", asserts len 32 only — does NOT check the digest value against a known vector); test_blake3_verify_valid/invalid exercise it indirectly. No known-answer test vector is present in either file. The committed WASM exports blake3_hash (confirmed by strings).
- (13) Janet integration strategy: do NOT reimplement BLAKE3 in Janet. Expose it as a minimal native interface: keep the compiled WASM (or a small native BLAKE3 binding) behind a single Janet function (bytes -> 32-byte digest) that shells out/calls the existing artifact; Janet only handles byte buffers and the 32-byte result. If a pure-Janet path is ever required, port the blake3 crate's reference implementation with published test vectors — do not hand-roll the compression function without vectors.

### K89 — K2 — blake3_verify_wasm (Rust, src/lib.rs + crypto-wasm.rs, identical behaviour) (reader D)
- (1) Input/output: payload &[u8], expected_digest &[u8]; output struct {valid: bool, error_code: u8} (0=match, 1=mismatch, 2=invalid_input).
- (2) Mathematical definition: valid iff BLAKE3(payload) == expected_digest byte-for-byte (32-byte equality).
- (3) Preconditions: payload non-empty, expected_digest length == 32; violations return valid=false, error_code=2 without hashing. Postconditions: valid=true implies the computed digest equals expected on all 32 bytes; valid=false with error 1 implies at least one byte differs.
- (4) Mutation/side effects: none (pure function; allocates only the computed digest).
- (5) Numerical representation: bytes; error_code is a u8 enum-like code.
- (6) Overflow/precision: none (no arithmetic on data; comparison is byte-wise).
- (7) Memory ownership/layout: inputs borrowed; result struct is wasm-bindgen-owned (fields read via generated getters).
- (8) Dependencies and call sites: blake3::Hasher (K1's primitive); JS via pkg glue; tests test_blake3_verify_valid/invalid.
- (9) Error handling: error_code 2 for empty payload/digest or digest != 32 bytes; error 1 for mismatch; 0 for match. No panics on any input (lengths checked before zip).
- (10) Termination: always terminates; O(n) hash + O(32) compare.
- (11) Computational complexity: O(n) time, O(1) space.
- (12) Existing verification evidence: tests test_blake3_verify_valid (round-trip) and test_blake3_verify_invalid (first byte flipped, expects error 1). CAVEAT — the compare loop is NOT constant-time despite the comment claiming it: it sets match_flag=false on mismatch but continues the loop (no early exit), so timing is data-independent in iteration count, but the comment's 'constant-time' claim is only about loop length, not about compiler behaviour; and the ASM prod variant (K4) DOES early-exit. Do not claim side-channel resistance without a real constant-time primitive (e.g. subtle::ConstantTimeEq, which is in Cargo.lock via dependencies but not used here).
- (13) Janet integration strategy: same minimal native interface as K1 — one Janet call (payload, expected-digest) -> (valid, error-code); keep hashing/comparison in the native/WASM artifact. Janet validates lengths (non-empty, 32) before the call and maps error codes to Janet keywords.

### K90 — K3 — blake3_verify (NASM stub, digest-verifier.asm) — STUB, always passes (reader D)
- (1) Input/output: rdi=payload*, rsi=payload_length u64, rdx=expected_digest* (32 bytes), rcx=result* { [0] digest_valid u8, [1] error_code u8 }; returns eax 1 (assumed valid) or 0 (invalid input).
- (2) Mathematical definition: NONE — no hash is computed and no comparison is performed. The function asserts validity by fiat.
- (3) Preconditions: payload_length != 0 and expected_digest != NULL, else valid=0/error 2. Postconditions: on non-null input, valid=1/error 0 regardless of the actual digest (false).
- (4) Mutation/side effects: writes 2 bytes at rcx; preserves rbx/r12-r15 (prologue/epilogue, 32 bytes stack); no other side effects.
- (5) Numerical representation: pointers (u64), length u64, u8 result fields; alignment check is `rax & 0xF` on the payload pointer.
- (6) Overflow/precision: none (no arithmetic on data).
- (7) Memory ownership/layout: caller owns payload/digest/result; the stub reads no payload bytes at all (only the pointer value for alignment).
- (8) Dependencies and call sites: none (no externs). Intended call site: binding.cc VerifyBlake3 — but that wrapper is itself a stub returning 1 and never calls it. Assembled output: build/Release/digest-verifier.o.
- (9) Error handling: error 2 only for zero length / null digest; null payload (rdi=0) is NOT checked (only its alignment is tested — 0 is 16-aligned, so a null payload passes); null rcx is not checked (write would fault).
- (10) Termination: always terminates in O(1).
- (11) Computational complexity: O(1) time, O(1) space — because it does no work.
- (12) Existing verification evidence: none — no tests reference it; the file itself labels it a stub ('validate that both pointers are non-null and aligned', 'Assume digest matches for now').
- (13) Janet integration strategy: DO NOT integrate. This stub must never be exposed to Janet as a verifier — it would attest any digest. If Janet needs a native fast path, use K4 (prod) behind the same 2-byte result contract, or K2 (WASM). Retain the file only as a record of the stub; any Janet binding must refuse to load this symbol.

### K91 — K4 — blake3_verify (NASM production, digest-verifier-prod.asm) — real, libblake3 (reader D)
- (1) Input/output: rdi=payload*, rsi=len u64, rdx=expected_digest* (32 bytes), r8=result* { [0] valid u8, [1] error_code u8 }; returns eax 1/0.
- (2) Mathematical definition: valid iff BLAKE3(payload) == expected_digest (32-byte equality), computed via libblake3 (blake3_hasher_init/update/finalize).
- (3) Preconditions: all four pointers non-null and len != 0, else valid=0/error 2. Postconditions: valid=1/error 0 iff all 32 bytes match; valid=0/error 1 on first differing byte.
- (4) Mutation/side effects: writes 2 bytes at r8; uses 64 bytes of stack for the hasher + 32 bytes for the output digest; calls external libblake3 functions (which read the payload). No heap allocation.
- (5) Numerical representation: bytes; u64 lengths; 32-byte digest; u8 result fields.
- (6) Overflow/precision: none in the wrapper (length passed through to libblake3).
- (7) Memory ownership/layout: caller owns all buffers. STACK LAYOUT BUG (read, not fixed): hasher at [rbp-64], output at [rbp-32] — the output buffer overlaps the hasher's upper 32 bytes; finalize writes the digest over the hasher struct. The hasher is dead after finalize, so the compare reads the intended bytes, but the layout is wrong as written and must be fixed (separate the buffers, e.g. hasher [rbp-96..rbp-32], output [rbp-32..rbp]) before trusting it in a native interface. Callee-saved registers: uses rbp frame, r9-r13 as saved parameters (r12/r13 are callee-saved in SysV and are NOT preserved here — a caller relying on SysV callee-saved r12/r13 across this call would be corrupted; the stub K3 preserves them, this file does not).
- (8) Dependencies and call sites: extern blake3_hasher_init/update/finalize (libblake3, -lblake3); linked by build-prod.sh into binding-prod.so (not present in the tree). No in-tree caller actually calls it (binding.cc never calls the loaded symbol).
- (9) Error handling: error 2 for null/zero inputs (note: the invalid-input path writes via r12, which is the saved r8 — if r8 itself was null, the write at .blake3_invalid_input faults; the null-r8 check is therefore unsafe as written). Error 1 on mismatch. No length check that expected_digest is 32 bytes (assumed by convention).
- (10) Termination: always terminates; compare loop bounded by 32 iterations.
- (11) Computational complexity: O(n) hash (libblake3) + O(32) compare, O(96) stack.
- (12) Existing verification evidence: none in-tree — no tests, no .o for the prod variant, no binding-prod.so, no test vectors. The header documents the link line (gcc -lblake3 -lsodium).
- (13) Janet integration strategy: candidate for a REAL minimal native interface — one Janet function (payload, expected-digest) -> (valid, error-code) calling this symbol via FFI, after (a) fixing the stack overlap, (b) fixing the null-r8 write and the r12/r13 preservation, (c) adding a 32-byte length check on the digest, and (d) verifying against BLAKE3 known-answer vectors. Until those fixes + vectors exist, Janet must use K2 (WASM) instead. Do not pretend Janet reproduces the libblake3 compression — it calls it.

### K92 — K5 — ed25519_verify_wasm (Rust, src/lib.rs + crypto-wasm.rs, identical behaviour) (reader D)
- (1) Input/output: message &[u8], signature &[u8], public_key &[u8]; output {valid: bool, error_code: u8} (0=valid, 1=invalid, 2=invalid_input).
- (2) Mathematical definition: Ed25519 verification (RFC 8032): valid iff the signature is a valid Schnorr signature over the message under the public key, as decided by ed25519-zebra's VerificationKey::verify (curve25519-dalek arithmetic, SHA-512 inside the crate).
- (3) Preconditions: message non-empty, signature length == 64, public_key length == 32; violations return error 2. Malformed public-key bytes (failing try_into to VerificationKey) also return error 2. Postconditions: valid=true iff the crate's verify returns Ok(()).
- (4) Mutation/side effects: none (pure; no globals).
- (5) Numerical representation: bytes; u8 error code; curve arithmetic is inside ed25519-zebra/curve25519-dalek (field elements mod 2^255-19), not in this file.
- (6) Overflow/precision: none in the wrapper; the crate uses constant-time field arithmetic.
- (7) Memory ownership/layout: inputs borrowed; signature/public-key copied into fixed [u8;64]/[u8;32] arrays on the stack via try_into; result struct wasm-bindgen-owned.
- (8) Dependencies and call sites: ed25519-zebra 4.2.0 (Signature::from, VerificationKeyBytes::try_into, VerificationKey::verify), curve25519-dalek transitively; JS via pkg glue; NO unit test exercises this function in either file (tests cover blake3, mutation, proof-cert only).
- (9) Error handling: error 2 for empty message / wrong lengths / unparseable key; error 1 when verify returns Err; error 0 on Ok. Signature parsing via Signature::from is infallible in this API (no validation at parse time — invalid encodings surface as verify failure).
- (10) Termination: always terminates; verification is constant-work for a given message length (hash + two scalar multiplications).
- (11) Computational complexity: O(n) in message length (hashing) + O(1) curve operations; O(1) extra space.
- (12) Existing verification evidence: NONE in-tree — no test, no test vector, no RFC 8032 vector. The committed WASM does export ed25519_verify_wasm (strings), so the symbol exists, but its correctness is unproven by any test in scope.
- (13) Janet integration strategy: minimal native interface — one Janet function (message, signature-64, public-key-32) -> (valid, error-code) calling the WASM/native artifact; Janet enforces the length preconditions and never implements curve25519 arithmetic itself. Before relying on it, add RFC 8032 test vectors run against the built WASM.

### K93 — K6 — ed25519_verify (NASM stub, digest-verifier.asm) — STUB, always passes (reader D)
- (1) Input/output: rdi=message*, rsi=message_length, rdx=signature* (64), rcx=public_key* (32), r8=result* { [0] valid u8, [1] error_code u8 }; returns eax 1/0.
- (2) Mathematical definition: NONE — no signature check is performed.
- (3) Preconditions: rdi, rdx, rcx non-null, else valid=0/error 2. Postconditions: on non-null input, valid=1/error 0 regardless of the signature (false).
- (4) Mutation/side effects: writes 2 bytes at r8; preserves rbx; 16 bytes stack.
- (5) Numerical representation: pointers/lengths as u64; u8 result fields.
- (6) Overflow/precision: none.
- (7) Memory ownership/layout: caller owns all buffers; the stub reads no message/signature/key bytes. Null r8 is NOT checked — a null result pointer faults on write. rsi (length) is never checked (empty message passes).
- (8) Dependencies and call sites: none. Intended call site binding.cc VerifyEd25519 (itself a stub, never calls it). Assembled output: build/Release/digest-verifier.o.
- (9) Error handling: error 2 only for null rdi/rdx/rcx; no length checks (64/32 assumed, never verified).
- (10) Termination: O(1), always terminates.
- (11) Computational complexity: O(1) — no work.
- (12) Existing verification evidence: none; file labels it a stub ('assume valid signature for now', needs libsodium/ed25519 lib).
- (13) Janet integration strategy: DO NOT integrate — same prohibition as K3. A Janet binding to this symbol would attest any signature. Use K7 (prod, after fixes) or K5 (WASM).

### K94 — K7 — ed25519_verify (NASM production, digest-verifier-prod.asm) — real, libsodium (reader D)
- (1) Input/output: rdi=message*, rsi=message_length, rdx=signature* (64), rcx=public_key* (32), r8=result*; returns eax 1/0, result { [0] valid, [1] error_code }.
- (2) Mathematical definition: valid iff libsodium crypto_sign_open succeeds (Ed25519 verify + open of the signed message) — i.e. the 64-byte signature is valid for the message under the 32-byte key.
- (3) Preconditions: rdi, rdx, rcx, r8 non-null, else valid=0/error 2. Postconditions: return 0 from crypto_sign_open -> valid=1/error 0; non-zero -> valid=0/error 1.
- (4) Mutation/side effects: DESTRUCTIVE — crypto_sign_open is called with rdi = the message buffer as the OUTPUT buffer and rcx = the same message buffer as input, so the input message is OVERWRITTEN in place with the opened message (for a detached-signature input this corrupts the caller's buffer; callers must pass a copy). Also writes 2 bytes at r8 and 8 bytes at [rbp-8] (mlen). Uses r9-r13 as saved parameters without preserving callee-saved r12/r13 (same SysV violation as K4).
- (5) Numerical representation: bytes; u64 lengths; libsodium's crypto_sign_open return is int (0/-1).
- (6) Overflow/precision: none in the wrapper.
- (7) Memory ownership/layout: caller owns message/signature/key/result; the message buffer must be writable and at least message_length bytes (it is written by libsodium); signature/key lengths are assumed 64/32, never checked.
- (8) Dependencies and call sites: extern crypto_sign_open (libsodium, -lsodium); build-prod.sh links it into binding-prod.so (not present in tree). No in-tree caller.
- (9) Error handling: error 2 for null pointers (same unsafe pattern as K4: the invalid-input path writes via r13, the saved r8 — null r8 faults). Error 1 on verification failure. No check that message_length > 0 or that signature/key lengths are correct.
- (10) Termination: always terminates (single libsodium call).
- (11) Computational complexity: O(n) in message length + O(1) curve work; O(40) stack.
- (12) Existing verification evidence: none in-tree — no tests, no .o, no binding-prod.so, no RFC 8032 vectors.
- (13) Janet integration strategy: candidate minimal native interface — one Janet function (message, signature, public-key) -> (valid, error-code) — ONLY after fixing the in-place overwrite (pass a separate output buffer or use crypto_sign_verify_detached, which is the correct detached-signature API and does not overwrite the message), fixing null-r8 handling and callee-saved registers, adding length checks, and verifying against RFC 8032 vectors. Until then Janet uses K5 (WASM).

### K95 — K8 — validate_mutation_wasm (Rust, src/lib.rs + crypto-wasm.rs; crypto-wasm.rs adds a `message` String, lib.rs discards it) (reader D)
- (1) Input/output: event_id u32, generation u32, source_hash &[u8], bytecode_hash &[u8], native_code_hash &[u8], actor_signature &[u8]; output {valid: bool, error_code: u8} (+ message: String in crypto-wasm.rs only; lib.rs returns no message).
- (2) Mathematical definition: valid iff the conjunction of 8 gates holds: (1) event_id != 0; (2) generation <= 0x7FFFFFFF; (3) |source_hash| == 32; (4) |bytecode_hash| == 32; (5) |native_code_hash| == 32; (6) |actor_signature| == 64; (7) source_hash != bytecode_hash AND bytecode_hash != native_code_hash (note: source vs native is NOT compared); (8) source_hash is not all zeros. No cryptographic check is performed here — the signature bytes are only length-checked, never verified (Ed25519 verification is K5, not called).
- (3) Preconditions: none enforced beyond the gates themselves (any lengths accepted as inputs, failures reported). Postconditions: valid=true iff all 8 gates pass; error_code 0 iff valid, else 1 (no per-gate code — the failing gate is only visible in the message string in crypto-wasm.rs).
- (4) Mutation/side effects: none (pure; allocates a Vec<String> of error messages, discarded in lib.rs).
- (5) Numerical representation: u32 event_id/generation; byte slices; generation bound 0x7FFFFFFF is i32::MAX (signed-31-bit range).
- (6) Overflow/precision: none — the generation check is a plain `>` comparison; no arithmetic, so no overflow. (The bound rejects generation values with the top bit set.)
- (7) Memory ownership/layout: inputs borrowed; error strings heap-allocated transiently.
- (8) Dependencies and call sites: none external (pure Rust, std only); JS via pkg glue; tests test_mutation_validation_valid (event 1, gen 5, hashes 0x01/0x02/0x03 x32, sig 0x04 x64) and test_mutation_validation_invalid_event_id (event 0).
- (9) Error handling: no panics; all failures collapse to error_code 1 (message distinguishes gates only in crypto-wasm.rs). Gate 7 compares only two of the three hash pairs; gate 8 checks only source_hash for all-zeros (bytecode/native all-zeros pass).
- (10) Termination: always terminates; each gate is O(1) or O(32)/O(64) slice work.
- (11) Computational complexity: O(1) time (bounded by 32/64-byte slices), O(1) space.
- (12) Existing verification evidence: two unit tests (valid case + event_id==0 case). The other six gates have no dedicated tests; the aliasing and all-zeros gates are untested. The ASM counterpart (K9) implements a DIFFERENT 8-gate set (struct-based, target-existence + generation monotonicity) — the two '8-point validators' do not agree with each other.
- (13) Janet integration strategy: this is the most portable kernel — a pure predicate over small integers/byte slices, directly translatable to Janet as a single function (event-id, generation, three 32-byte hashes, 64-byte signature) -> (valid, error-code, message). No native interface needed for the gate logic itself; keep the signature VERIFICATION (K5) as the native call and call this gate in Janet. Note the gaps (gate 7 pair, gate 8 scope, no signature verification) in the Janet docstring so they are not mistaken for a security proof.

### K96 — K9 — mutation_validate_gate (NASM, mutation-validator.asm) — 8-point gate, partially placeholder (reader D)
- (1) Input/output: rdi=mutation_event* (64-byte struct), rsi=object_store* (first qword = count), rdx=validation_result* { [0] passes_gate u8, [1] error_code u8 (1-8, 255=pass) }; returns eax 1 (pass) / 0 (fail).
- (2) Mathematical definition: pass iff (1) target==0 (allocation) OR target < object_store.count; (2) old_digest ptr != NULL; (3) new_digest ptr != NULL; (4)-(7) identically true (no definition — placeholders); (8) generation_after > generation_before. This is a DIFFERENT gate set from K8 (struct-based, not hash-length-based).
- (3) Preconditions: mutation_event and validation_result non-null (not checked — null rdi/r14 faults on dereference/write); object_store non-null when target != 0 (not checked — [r13] dereference faults). Postconditions: pass writes passes=1/error=255; fail writes passes=0/error=<failing check number>.
- (4) Mutation/side effects: writes 2 bytes at rdx; preserves rbx/r12-r14; 16 bytes stack; reads the event struct and the store count. No heap.
- (5) Numerical representation: u64 ids/generations/pointers; u32 operation/reserved; u8 result fields; error codes are small integers (1-8, 255).
- (6) Overflow/precision: comparisons are unsigned (`jge`/`jle` on u64); no arithmetic, no overflow. Target/count comparison is unsigned — a target with the top bit set is treated as huge and fails.
- (7) Memory ownership/layout: 64-byte event struct layout documented in the file header ([0] mutation_id, [8] generation_before, [16] generation_after, [24] actor, [32] target, [40] operation u32, [44] reserved, [48] old_digest ptr, [56] new_digest ptr). Caller owns event/store/result.
- (8) Dependencies and call sites: none. Intended call site binding.cc ValidateMutation (stub, never calls it). Assembled output: build/Release/mutation-validator.o. Helper check_generation_monotonic is K10.
- (9) Error handling: first failing check wins (fail1/fail2/fail3/fail8 jump to .exit); checks 4-7 cannot fail (unconditional jumps), so error codes 4,5,6,7 are unreachable; the 'check counter' in eax is initialised then never used meaningfully.
- (10) Termination: always terminates; O(1) — no loops.
- (11) Computational complexity: O(1) time, O(1) space.
- (12) Existing verification evidence: none — no tests; the file itself marks checks 4-7 as placeholders ('always true, placeholder'). Checks 2-3 verify only pointer non-null, not digest contents — a non-null pointer to garbage passes.
- (13) Janet integration strategy: directly translatable to Janet as a pure predicate over the 64-byte event layout + store count — Janet can parse the struct fields (u64 LE at the documented offsets) and evaluate the 8 checks, marking checks 4-7 as unimplemented placeholders. The native symbol is only needed if Janet must call the ASM fast path; the logic is trivial enough that the Janet version is the reference and the ASM is the (incomplete) optimisation. Do not present checks 4-7 as verified in Janet.

### K97 — K10 — check_generation_monotonic (NASM helper, mutation-validator.asm) (reader D)
- (1) Input/output: rdi=generation_before u64, rsi=generation_after u64; returns eax 1 iff after > before, else 0. No result struct, no memory writes.
- (2) Mathematical definition: the strict total-order predicate after > before on u64.
- (3) Preconditions: none. Postconditions: returns 1 iff after > before (equality and decrease both return 0).
- (4) Mutation/side effects: none (pure register computation; no stack use, no calls).
- (5) Numerical representation: unsigned 64-bit integers; comparison is unsigned (`jle` after cmp rsi, rdi).
- (6) Overflow/precision: none — a comparison, not arithmetic; no wraparound semantics apply.
- (7) Memory ownership/layout: register-only (rdi/rsi in, eax out); no memory touched.
- (8) Dependencies and call sites: none in-tree (no caller found; it is a helper for a commit_generation routine that does not exist in scope). Same file as K9, whose check 8 inlines the same comparison.
- (9) Error handling: none — total function, defined for all inputs.
- (10) Termination: always terminates in 2 instructions.
- (11) Computational complexity: O(1) time, O(1) space.
- (12) Existing verification evidence: none — no tests.
- (13) Janet integration strategy: trivially translatable — a one-line Janet predicate (> after before) on integers. No native interface needed; use the Janet form everywhere and treat the ASM symbol as a redundant fast path.

### K98 — K11 — validate_proof_certificate_wasm (Rust, src/lib.rs + crypto-wasm.rs; message text differs) (reader D)
- (1) Input/output: cert_bytes &[u8]; output {valid: bool, theorem_id: u32, theorems_covered: u32, error_code: u8} (+ message: String in crypto-wasm.rs only).
- (2) Mathematical definition: valid iff the 157-byte layout parses AND: theorem_id in [0x0001, 0x000B]; theorems_covered != 0; machine_state_invariants != 0; optimization_level <= 2; backend string (bytes 44..60, UTF-8, NUL-trimmed) in {"x86_64", "aarch64", "wasm32"}. NOTE: the 32-byte proof_hash [4:36], the 64-byte signature [61:125] and the 32-byte public_key [125:157] are NEVER read or verified — this validates structure only, not the proof or the signature.
- (3) Preconditions: cert length == 157 exactly, else valid=false, error_code=2, theorem_id=theorems_covered=0 (early return, before any gate). Postconditions: valid=true implies all six gates above; error 1 implies at least one gate failed.
- (4) Mutation/side effects: none (pure; allocates error strings transiently).
- (5) Numerical representation: u32 little-endian fields (theorem_id, theorems_covered, machine_state_invariants); u8 optimization_level; backend as UTF-8 string; bitmask semantics for theorems_covered (comment calls it a bitmask; the code only checks non-zero).
- (6) Overflow/precision: none — only comparisons and LE decoding; from_le_bytes cannot overflow.
- (7) Memory ownership/layout: fixed 157-byte layout: [0:4] theorem_id u32 LE, [4:36] proof_hash (32, unread), [36:40] theorems_covered u32 LE, [40:44] machine_state_invariants u32 LE, [44:60] backend (16 bytes, NUL-padded), [60:61] optimization_level u8, [61:125] signature (64, unread), [125:157] public_key (32, unread). Indexing is safe only after the length gate.
- (8) Dependencies and call sites: std only (from_le_bytes, from_utf8); JS via pkg glue; test test_proof_certificate_validation builds a 157-byte zero cert, sets theorem_id=1, theorems_covered=0x000F, invariants=0x07, backend 'x86_64', opt_level=2, asserts valid.
- (9) Error handling: error 2 for wrong size; error 1 for any gate failure (multiple failures are accumulated into the message in crypto-wasm.rs, but the code is a single 1). Backend parse uses from_utf8(...).unwrap_or("") — invalid UTF-8 becomes empty string, which then fails the backend gate (safe). theorem_id range uses `theorem_id < 0x0001 || > 0x000B` (u32, so the lower bound is just != 0).
- (10) Termination: always terminates; O(1) (fixed-size parse).
- (11) Computational complexity: O(1) time and space.
- (12) Existing verification evidence: one unit test (valid cert only); no tests for wrong size, bad theorem id, zero bitmask, bad backend, or opt_level > 2. No signature verification exists anywhere for this certificate.
- (13) Janet integration strategy: directly translatable to Janet as a pure 157-byte parser/validator — Janet reads the LE u32 fields at the documented offsets, checks the ranges and the backend string, and returns (valid, theorem-id, theorems-covered, error-code). No native interface needed for the structure checks. Janet must NOT treat valid=true as proof of the theorem or of the signature: the proof_hash/signature/public_key are unread, so a Janet wrapper should name this 'certificate-structure-valid' and route actual signature verification to K5.

### K99 — K12 — EmojiScript parse_bytecode + compile_to_ir (Rust, cranelift-backend.rs) (reader D)
- (1) Input/output: parse: bytecode &[u8] -> Result<Vec<EmojiOpcode>, String> (Err 'Unknown opcode: 0x..' on any unlisted byte). compile_to_ir: &[EmojiOpcode] -> Result<Function, String> (Cranelift IR Function, signature () -> i64, name emojiscript_main).
- (2) Mathematical definition: parse is a total map from bytes to the 19-opcode alphabet (Push32 0x01, Pop 0x02, Dup 0x03, Swap 0x04, Add 0x10, Sub 0x11, Mul 0x12, Div 0x13, Eq 0x20, Lt 0x21, Jmp 0x30, JmpIf 0x31, Stream 0x40, PolicyCheck 0x41, Seal 0x42, ReadOnly 0x43, Print 0x50, Halt 0xFF). compile_to_ir is a stack-machine lowering: a compile-time Vec<Value> models the operand stack; Add/Sub/Mul pop two i64s and push iadd/isub/imul; Eq pops two and pushes bint(icmp eq); ReadOnly pops one, pushes band_imm 0x7FFFFFFF; Push32 pushes iconst 42; Halt/empty-stack returns top or 0.
- (3) Preconditions: parse accepts any byte slice (unknown bytes are errors, not skips). compile_to_ir assumes the opcode slice came from parse; stack underflow is silently ignored (each op checks len >= 2 / non-empty and does nothing if short). Postconditions: parse returns one opcode per input byte or the first error; compile_to_ir returns a Cranelift Function whose entry block is sealed and which returns an i64 (or returns early at the first Halt).
- (4) Mutation/side effects: parse is pure. compile_to_ir mutates the FunctionBuilder and the compiler's builder_context; it also declares a function in the JITModule (declare_function 'emojiscript_main', Linkage::Local) — a side effect on the JIT module even though the function is never finalised here.
- (5) Numerical representation: opcodes are u8 (repr u8 enum, transmuted from byte — safe only because parse filters to listed discriminants first); stack values are Cranelift i64 SSA values; immediates are i64.
- (6) Overflow/precision: Cranelift iadd/isub/imul wrap mod 2^64 (no overflow checks, no traps); iconst 42 is a placeholder, not the real Push32 immediate (the immediate bytes are never read — Push32 always pushes 42, so compiled programs are wrong for any non-42 constant). band_imm 0x7FFFFFFF clears the top 33 bits (capability downgrade).
- (7) Memory ownership/layout: bytecode borrowed; opcode Vec owned; the operand stack is a compile-time Vec<Value> (not a runtime stack — values are SSA handles, stack depth is fixed at compile time); stack_limit=256 is declared but never enforced (dead variable).
- (8) Dependencies and call sites: cranelift::prelude::*, cranelift_jit, cranelift_module (NOT in Cargo.toml/Cargo.lock — the file cannot build as-is); no in-tree callers except compile_emojiscript_to_native (K13) and tests test_parse_bytecode / test_compile_simple_program.
- (9) Error handling: parse returns Err(String) on unknown opcode; compile_to_ir returns Err(String) only on declare_function failure; stack underflow, unimplemented opcodes (Swap, Div, Lt, Jmp, JmpIf, Stream, PolicyCheck, Seal, Print — all fall through `_ => {}`) are silently ignored, not errors. `unsafe { transmute(b) }` is sound only due to the preceding match filter.
- (10) Termination: parse terminates in O(n); compile_to_ir terminates in O(m) opcodes (no loops over runtime data; Halt returns early).
- (11) Computational complexity: O(n) parse, O(m) IR construction; stack Vec operations O(1) amortised.
- (12) Existing verification evidence: test_parse_bytecode (bytes 01 02 03 FF -> 4 opcodes); test_compile_simple_program (Push, Push, Add, Halt -> compile_emojiscript_to_native Ok — passes trivially because codegen is a stub returning Ok(vec![])). No test checks the emitted IR, the constant 42, or any unimplemented opcode.
- (13) Janet integration strategy: the PARSER is directly translatable to Janet — a byte -> opcode table (19 entries) plus an unknown-opcode error is a small, pure Janet function and the natural home for the opcode alphabet. The IR LOWERING is not translatable to Janet: Cranelift IR construction, JITModule declaration and native codegen are hardware/JIT operations that must stay behind a minimal native interface (one call: bytecode bytes + target string -> native bytes or error), implemented by completing this file (real Cranelift deps, real immediates, real codegen) — or by dropping the JIT and interpreting the bytecode in Janet instead. Do not port Cranelift to Janet; do not claim the current file compiles.

### K100 — K13 — compile_emojiscript_to_native + finalize_to_native + X64/Arm64 code generators (Rust, cranelift-backend.rs) — STUB codegen (reader D)
- (1) Input/output: compile_emojiscript_to_native(bytecode &[u8], target &str 'x86_64'|'aarch64') -> Result<Vec<u8>, String> (native machine-code bytes). finalize_to_native(Function) -> Result<Vec<u8>, String>. X64CodeGenerator::generate / Arm64CodeGenerator::generate(&Function) -> Result<Vec<u8>, String>.
- (2) Mathematical definition: NONE implemented — every codegen function returns Ok(vec![]) unconditionally. The intended definition (bytecode -> Cranelift IR -> target machine code) exists only as comments ('In production, this would use Cranelift's native backends', 'Placeholder: Real implementation uses Cranelift's x86_64 backend').
- (3) Preconditions: target must be exactly 'x86_64' or 'aarch64', else Err('Unsupported target: ...'). Postconditions: on success the returned Vec is EMPTY — an empty byte vector is not executable native code, so 'Ok' here does not mean 'compiled'.
- (4) Mutation/side effects: compile_emojiscript_to_native constructs an EmojiScriptCompiler (JITBuilder/JITModule) and runs parse + IR lowering (K12 side effects); the codegen steps have no side effects.
- (5) Numerical representation: none (no numbers are produced).
- (6) Overflow/precision: none.
- (7) Memory ownership/layout: returned Vec<u8> is owned by the caller; empty (no allocation of code memory, no executable mapping).
- (8) Dependencies and call sites: K12 (parse_bytecode, compile_to_ir); cranelift_jit/cranelift_module (undeclared deps). No in-tree callers besides the test test_compile_simple_program, which asserts is_ok() and therefore passes on the stub.
- (9) Error handling: Err only for unknown opcodes (via parse), JIT builder failure (via new), declare failure (via compile_to_ir), or unsupported target. Codegen itself cannot fail — it does nothing.
- (10) Termination: always terminates (bounded by K12).
- (11) Computational complexity: O(n) for parse+IR; O(1) for the stub codegen.
- (12) Existing verification evidence: none beyond the trivially-passing test noted above. No native bytes have ever been produced by this code in scope; no test executes the output.
- (13) Janet integration strategy: DO NOT expose as a compiler. If Janet needs EmojiScript execution, either (a) complete the native side first (add real cranelift/cranelift-jit deps, implement finalize + per-target backends, verify the emitted bytes execute) and expose ONE native call (bytecode, target) -> native-bytes-or-error, with Janet only passing bytes and the target string; or (b) interpret the K12 opcode alphabet directly in Janet (stack machine over i64, with the documented semantics) and skip native codegen entirely. The interpreter route is the honest minimal path given the current stub state.

### K101 — K14 — init_wasm (Rust, src/lib.rs + crypto-wasm.rs, identical) (reader D)
- (1) Input/output: no inputs, no outputs (#[wasm_bindgen(start)] — runs automatically when the WASM module instantiates).
- (2) Mathematical definition: none — initialisation only.
- (3) Preconditions: none. Postconditions: if the `console_error_panic_hook` feature is enabled (it is, by default in Cargo.toml), console_error_panic_hook::set_once() is installed so Rust panics surface as console errors; otherwise the function is empty.
- (4) Mutation/side effects: installs a global panic hook (once). No other state.
- (5) Numerical representation: none.
- (6) Overflow/precision: none.
- (7) Memory ownership/layout: none (no allocation).
- (8) Dependencies and call sites: console_error_panic_hook 0.1.7 (optional, default feature); called by the wasm-bindgen runtime at instantiation, not by user code. Exported from the WASM as init_wasm (strings-confirmed).
- (9) Error handling: none — set_once() is infallible in effect (subsequent calls are no-ops).
- (10) Termination: always terminates immediately.
- (11) Computational complexity: O(1).
- (12) Existing verification evidence: none (no test); presence in the WASM export list is the only evidence it is wired up.
- (13) Janet integration strategy: no Janet code needed — this is module-startup behaviour of the retained WASM artifact. If Janet loads the WASM, it gets the hook for free; a Janet-side equivalent is just 'install a panic/error reporter before calling the module', not a kernel.

### K102 — K15 — Node.js binding wrappers (C++, binding.cc: LoadAsmLibrary / ValidateMutation / VerifyBlake3 / VerifyEd25519) — STUB dispatch (reader D)
- (1) Input/output: LoadAsmLibrary(path: string) -> bool (true on load) or V8 exception. ValidateMutation(args>=3) / VerifyBlake3(args>=3) / VerifyEd25519(args>=4) -> Number 1, or V8 TypeError/Error.
- (2) Mathematical definition: NONE — the three verify wrappers return the constant 1 without calling the loaded ASM functions, without reading any argument, and without touching the mutation/digest data.
- (3) Preconditions: the corresponding ASM function pointer must be non-null (else 'ASM library not loaded' exception) and the argument count must meet the minimum (else TypeError). Postconditions: return value is always the number 1 when the preconditions hold.
- (4) Mutation/side effects: LoadAsmLibrary sets three static function pointers (mutation_validate_gate, blake3_verify, ed25519_verify) via dlopen/dlsym (LoadLibrary/GetProcAddress on Windows) and leaks the library handle (never dlclosed). The verify wrappers have no side effects.
- (5) Numerical representation: V8 Numbers/Booleans; no numeric computation.
- (6) Overflow/precision: none.
- (7) Memory ownership/layout: the library handle and function pointers are process-global statics; arguments are never converted from V8 values (no ArrayBuffer/pointer marshalling exists), so no buffer ownership is established.
- (8) Dependencies and call sites: Node/V8 (node.h, v8.h), dlopen/dlsym; ASM symbols from libskclisp_asm.so (K3/K6/K9). Exported to JS as loadAsmLibrary, validateMutation, verifyBlake3, verifyEd25519 (NODE_MODULE skclisp_native). Built artifact: build/Debug/skclisp_native.node (PE32+ DLL).
- (9) Error handling: V8 exceptions for missing path, dlopen failure, missing symbols, unloaded library, wrong arg count. No handling for a null/invalid path string beyond the Utf8Value conversion.
- (10) Termination: always terminates (no loops; dlsym is bounded).
- (11) Computational complexity: O(1) per call (plus one-time dlopen cost).
- (12) Existing verification evidence: none — no tests; the file's own comments mark the wrappers as stubs ('For now: stub implementation (returns 1 = pass)').
- (13) Janet integration strategy: DO NOT integrate as verification. If Janet needs a Node-side bridge, the wrappers must first be completed (marshal JS/ArrayBuffer arguments into the documented C structs, call the function pointers, return the real result structs) and the ASM side must be the prod variants (K4/K7/K9) — or, preferably, Janet should call the WASM artifact (K1/K2/K5/K8/K11) directly and skip this Node addon entirely. Retain binding.cc only as the FFI-shape record (function-pointer typedefs + System V signatures).

## Notes / discrepancies found while reading (for the synthesiser)

- src/lib.rs and crypto-wasm.rs are near-duplicates with the same five exported functions and six tests; only src/lib.rs is the Cargo crate root. crypto-wasm.rs is the retained copy per the task brief; the two must be consolidated, not translated twice.
- cranelift-backend.rs is an orphan: it names cranelift/cranelift-jit/cranelift-module in `use` statements, but none of those crates appear in Cargo.toml or Cargo.lock, and no file references cranelift-backend.rs. It cannot build as-is.
- The two '8-point mutation validators' disagree: Rust (K8) checks event-id/generation/hash-lengths/signature-length/aliasing/all-zeros; ASM (K9) checks target-existence/digest-pointer-non-null/generation-monotonicity with checks 4-7 as no-ops. They are not the same gate set.
- digest-verifier.asm (K3) and digest-verifier-prod.asm (K4) share symbol names (blake3_verify, ed25519_verify) with different ABIs: the stub takes the result pointer in rcx, the prod variant in r8 (blake3) — and the prod ed25519 call overwrites its input message buffer. binding.cc's typedefs match the stub's blake3 layout (4 args) but not the prod layout; the typedefs are never actually called.
- build.sh is Linux-oriented (nasm -f elf64, ld -shared) but the committed build/Release/libskclisp_asm.so is a PE32+ Windows DLL and build/Release/*.o are ELF — the tree mixes artifacts from at least two platforms/runs. build/Debug/* is Windows (MSVC v145, SDK 10.0.26100.0, user jessi).
- build-wasm.sh checks for pkg/skclisp_crypto_wasm.wasm, but the committed file is pkg/skclisp_crypto_wasm_bg.wasm; its header comment says it compiles crypto-wasm.rs, but wasm-pack builds src/lib.rs via Cargo.toml.
- K11 validates certificate structure only: proof_hash, signature and public_key bytes are never read or verified.
- No file in scope was blocked: 0 blocked, 545 verified (all hashes recomputed and matched).

### K103 — K1. SGML grove parser (SGML → tree / S-expr) (reader E2)
- Sources: `dsssl-synthesis/dsssl-kernel.mjs` `parseGrove` (entry 91); `dsssl-synthesis/dsssl-synthesis-fixed.mjs` `parseSGML` (entry 92); `dsssl-synthesis/dsssl-synthesis.mjs` `SGMLGrove.tokenize/parseTokens` (entry 93).
- (1) Input/output contracts: in: SGML text (a `<grove>`/`<SYNTHESIS-GROVE>` document, optionally with `<?SGML…?>`, `<!DOCTYPE…>`, comments). Out: a tree — `GroveNode{gi,data,children,attrs}` (K-kernel) or a nested JS array S-expr `(TAG :attr val child…)` (fixed/synthesis variants). On malformed input: `parseGrove` returns null for a missing `<` or missing `>`; `parseSGML` returns null when `text[pos] !== '<'`; `parseTokens` returns `{ast, index}` with no error signalling at all (unbalanced input silently yields a partial tree).
- (2) Mathematical definition: a recursive-descent parser over the regular language of angle-bracket tags; `parseNode` = skipWS, read `<TAG attrs>`, then loop (child element | text) until `</…>`; attributes split on whitespace then `=`; text is trimmed and concatenated. No grammar validation against the DTD in `dsssl-input.sgml` (entry 90).
- (3) Preconditions/postconditions: pre: input is a string whose first non-ws char is `<`; post: returned tree's tag names are uppercased (kernel only) or verbatim (fixed/synthesis); HOLE is treated as EMPTY (no children, no closing tag consumed). No postcondition guarantees well-formedness — closing-tag names are never checked against opening tags in any of the three parsers.
- (4) Mutation/side effects: none except the CLI block's file read; the parsers are pure functions of the input string (local `pos` cursor). The three implementations are independent copies with divergent behaviour (comment stripping, case handling, text handling).
- (5) Numerical representation: none (positions are JS numbers; no arithmetic on content except `Number(node.data)` at eval time, K3).
- (6) Overflow/precision: N/A (string indices only; no numeric content parsed here).
- (7) Memory ownership/layout: the tree is freshly allocated per parse; nodes hold JS arrays/objects; no sharing with the input string (slices are copied). No size cap — a hostile input allocates proportionally to its size.
- (8) Dependencies and call sites: called by `runDSSL` (entry 91), by `main()` in fixed/synthesis (entries 92–93), and by `test-dsssl.mjs` (entry 100) via `runDSSL`. No other callers in scope.
- (9) Error handling: `parseGrove` returns null → `runDSSL` throws `Error('DSSSL: failed to parse SGML input grove')`; `parseSGML` null → `astToSExpr(null)` would throw on `node.tagName` access (no guard in fixed); `parseTokens` never errors. Missing `>` → `indexOf` returns −1 → `slice(pos, −1)` / `substring` misbehaviour (kernel: `tagEnd === −1` returns null; fixed: `tagEnd = −1`, `substring(start, −1)` → empty tag, then `pos = 0` → infinite loop risk — `pos = tagEnd + 1 = 0` resets the cursor to the start while `parseElement` recurses on children → unbounded recursion on an input containing `<` with no `>`).
- (10) Termination: kernel and fixed terminate on well-formed input (each `parseNode`/`parseElement` call consumes ≥1 char or returns); the fixed variant's `pos = 0` reset on missing `>` is a non-termination risk; `parseTokens` terminates (index strictly increases per token consumed — closing tag returns, text/element advance).
- (11) Complexity: O(n) time, O(depth) recursion stack, O(n) output size, n = input length.
- (12) Existing verification evidence: `test-dsssl.mjs` (entry 100) exercises `runDSSL` → `parseGrove` on one well-formed input only. No negative tests. No formal spec beyond the DTD in entry 90.
- (13) Janet integration strategy: one Janet grove parser replacing all three copies: a single recursive-descent function over a Janet string/buffer producing Janet tables `{:gi … :data … :children […] :attrs {…}}`; validate closing-tag names against the opening tag and return `nil` + error keyword on mismatch instead of silently truncating; keep the kernel's comment/DOCTYPE stripping and the fixed variant's attribute handling as the single behaviour; cap input size at the call site. The S-expr form is derived from the same tree by a separate `grove->sexpr` walk (do not keep two parsers).

### K104 — K2. miniKanren unification core (unify / deref / occurs-check) (reader E2)
- Sources: `dsssl-synthesis/dsssl-synthesis-fixed.mjs` `unify/deref/isVariable/termsEqual/occursCheck` (entry 92); `dsssl-synthesis/dsssl-synthesis.mjs` `SExprMiniKanren.*` (entry 93); `dsssl-synthesis/refine-eval-append.mjs` `MiniKanren.unify/deref/isVariable/termsEqual/occursCheck/run/_runGoals/solution` (entry 97); `demo-self-modifying-lisp.mjs` `walk/unify/isVar` (entry 57, read for this section); `dsssl-synthesis/sovereign-dsssl.dsl` `lookup/unify-hole` (entry 98); `dsssl-synthesis/dsssl-kernel.mjs` `lookup/unifyHole` (entry 91).
- (1) Input/output contracts: in: two terms (JS values: strings, numbers, nested arrays) + an env (a `Map` string→term, or an assoc list in the .dsl/kernel). Out: the extended env (same Map object, mutated in place — except the demo's `unify`, which copies the Map on each binding) or `null`/`#f` on failure. Variables are strings starting with `_` (dsssl variants) or `?` (demo variant) — two different conventions in the same repo.
- (2) Mathematical definition: first-order syntactic unification: deref both terms through the env; if structurally equal, succeed; if either side is a variable, bind it (after occurs-check); if both are arrays of equal length, unify pairwise left-to-right, threading the env; else fail. `deref` follows the binding chain recursively. `occursCheck` rejects a binding whose term contains the variable (after deref).
- (3) Preconditions/postconditions: pre: env maps variable names to terms; post: on success the returned env extends the input (bindings added, never removed — except the demo, which returns a fresh Map per binding); on failure returns null and the input env may already have been partially mutated (all dsssl variants mutate the passed-in Map as they go and do NOT roll back on later failure — a failed unify leaves stray bindings behind). No postcondition that the returned env is idempotent.
- (4) Mutation/side effects: the dsssl variants mutate the caller's Map in place (`env.set`); `refine-eval-append.mjs` `_runGoals` threads one Map through `conde` branches, so a failed branch's bindings leak into the next branch. The demo variant is purely functional (copies on bind). The .dsl `unify-hole` is functional (conses a new alist).
- (5) Numerical representation: terms are untyped JS values; numbers are doubles; no arithmetic is performed by unification itself.
- (6) Overflow/precision: N/A, except `deref` recursion depth = binding-chain length (a cyclic env — impossible to construct through `unify` thanks to occurs-check, but constructible by hand — would loop forever).
- (7) Memory ownership/layout: env is a `Map` (or alist); terms are shared by reference (no copying of bound subterms); the demo's copy-on-bind is O(env size) per binding.
- (8) Dependencies and call sites: used by the DSSSL synthesis search (K3), the append synthesis (K5), the demo's `fillHole`, and (in the .dsl) by `synthesize-bindings`. `MiniKanren.run` goal types: `unify` and `conde` only; the `append_rec` goal type emitted by `AppendDomain.appendGoal` has no handler (silently ignored).
- (9) Error handling: failure is signalled by returning null, never by throwing; callers must null-check — entry 93's Phase 4 does not (see entry 93), entry 92's Phase 3 does. No occurs-check bypass exists; `termsEqual` is structural and total.
- (10) Termination: terminates if terms are finite trees and the env is acyclic; `deref` on a cyclic env loops forever; `unify` on cyclic terms (constructible only by hand, since occurs-check prevents creating them) would loop in `termsEqual`/`occursCheck`.
- (11) Complexity: O(size of terms × chain length) worst case; `run` is exponential in the number of `conde` branches (depth-first, no memoisation); `maxResults` (default 10) caps the solution stream.
- (12) Existing verification evidence: none formal; exercised implicitly by the dsssl receipts (entries 94, 99) and the demo script. The three copies were never tested against each other; they differ in variable prefix (`_` vs `?`) and in mutation semantics.
- (13) Janet integration strategy: a single Janet unification module: terms as Janet values (keywords/symbols/numbers/arrays/tuples), env as an immutable Janet table threaded functionally (copy-on-bind like the demo — Janet tables are persistent, so this is cheap); one variable convention (choose the `_`-prefix, document it); `unify` returns `nil` on failure with NO partial mutation (functional threading guarantees this); `deref` with an explicit visited-set to bound chain length; `run` as a lazy sequence/generator with a result cap. Port the `conde` goal runner with an explicit `append_rec`-style recursive goal handler or delete the dead goal type.

### K105 — K3. DSSSL synthesis kernel (grove eval + candidate search + construction rules) (reader E2)
- Sources: `dsssl-synthesis/sovereign-dsssl.dsl` (entry 98, the spec); `dsssl-synthesis/dsssl-kernel.mjs` `evalGroveNode/synthesizeBindings/applyRule/serializeGrove/runDSSL` (entry 91); `dsssl-synthesis/test-dsssl.mjs` (entry 100).
- (1) Input/output contracts: in: an SGML grove (K1 output) + candidate list (default [1,2,3,4,5]) + hole variable name (hardcoded `'?x'` in `runDSSL`/`applyRule`, though `synthesizeBindings` takes it as a parameter). Out: `{status: VERIFIED|FAILED, transformation_summary, holes_found, synthesis: {hole_var, candidate, env, result} | null, output_grove_sgml, worm_seal (16 hex chars), verification_trace: {target_invariant: 20, candidates_tried, smt_proof_status: SAT|UNSAT}}`.
- (2) Mathematical definition: `evalGroveNode` is a structural recursion: INT → `Number(data)` (or UNBOUND if NaN); HOLE → env lookup (or UNBOUND); EXPR → evaluate left/right first children, apply op ∈ {+,−,*,/}; anything else → UNBOUND (kernel) / 0 (.dsl). `synthesizeBindings` is linear search over the candidate list: `unifyHole` the candidate, evaluate the root, accept the first candidate whose value equals TARGET_INVARIANT (20). `applyRule` is a grove rewrite: GROVE → SYNTHESIZED-GROVE (runs synthesis, sets STATUS attr); HOLE → SYNTHESIZED-INT (if bound) or UNRESOLVED-HOLE; everything else is a structural copy.
- (3) Preconditions/postconditions: pre: grove contains exactly one HOLE variable `?x` (multi-hole groves: `runDSSL` collects all hole vars but only synthesizes `?x`; other holes stay UNRESOLVED-HOLE); post: if status is VERIFIED, `synthesis.result == 20` and the output grove contains no HOLE nodes for `?x`; if FAILED, output grove keeps UNRESOLVED-HOLE nodes. The .dsl as written can never satisfy its postcondition (it evaluates the GROVE node, which yields 0 — see entry 98).
- (4) Mutation/side effects: pure except the CLI's stdout/file read; `applyRule` builds a fresh tree (no mutation of the input grove); `synthesizeBindings` builds fresh env lists via `unifyHole` (functional cons).
- (5) Numerical representation: JS doubles; `evalGroveNode` division is float division (`lVal / rVal`, div-by-zero → UNBOUND); no integer arithmetic; `Number(node.data)` accepts "1e3", "0x10", "" (→ 0? No: `Number("")` is 0, not NaN — an empty INT node evaluates to 0, silently).
- (6) Overflow/precision: double precision; no overflow checks; `*`/`+` on large INT text can lose precision silently; no BigInt path.
- (7) Memory ownership/layout: fresh GroveNode tree per `applyRule` call; env is a fresh JS array of pairs per candidate trial (O(candidates × env size)).
- (8) Dependencies and call sites: depends on K1 (parseGrove) and K2 (lookup/unifyHole); called by `test-dsssl.mjs` and the CLI block. The .dsl is the spec; the .mjs is the implementation (they diverge — see entries 91/98).
- (9) Error handling: `runDSSL` throws on unparseable input; returns `{status: FAILED, …}` (not an exception) when no candidate satisfies the invariant; `evalGroveNode` returns the sentinel string 'UNBOUND' (which could collide with a legitimate string value — INT nodes are numeric, so the collision is only theoretical for EXPR results, but a HOLE bound to the string 'UNBOUND' would be misread as unbound).
- (10) Termination: always terminates — candidate list is finite, `evalGroveNode` recurses on strictly smaller subtrees, `applyRule` recurses on children.
- (11) Complexity: O(C × N) where C = candidate count (5) and N = grove node count; `serializeGrove` is O(N) with string concatenation (quadratic in the worst case for deep trees due to repeated `join` — actually linearithmic via `Array.join`, fine).
- (12) Existing verification evidence: `test-dsssl.mjs` asserts candidate 1 / result 20 / VERIFIED on the shipped input; the .dsl has no tests; the receipt files (entries 94/99) are from the sibling engines, not this kernel.
- (13) Janet integration strategy: port as three small Janet functions over the K1 tree: `eval-grove` (return `nil` for UNBOUND — never a sentinel string), `synthesize-bindings` (loop over candidates, first match wins; parameterise hole-var and target instead of hardcoding), `apply-rules` (grove rewrite producing a fresh tree); seal with Janet's SHA-256 over the serialised output (full 64 hex chars, not truncated to 16). Fix the .dsl divergence by evaluating the root EXPR, not the GROVE node, and document that as the spec correction.

### K106 — K4. DSSSL rule evaluator (S-expr rule language) (reader E2)
- Sources: `dsssl-synthesis/dsssl-synthesis.mjs` `DSSSLEvaluator` (entry 93); `dsssl-synthesis/dsssl-synthesis-fixed.mjs` Phase 2 inline mapping (entry 92, the same logic inlined, not a class).
- (1) Input/output contracts: in: a rule S-expr + a context S-expr (the current grove node as `(TAG :attr val …)`). Out: an S-expr (transformed node) or a scalar. Operators: `element`, `process-children`, `make`, `attribute-string`, `string=?`, `if`, `let*`. Unknown operators return the rule unchanged (`[operator, ...operands]`).
- (2) Mathematical definition: a tiny tree-walking interpreter: `element` ignores its pattern and evaluates its body; `process-children` returns `context.slice(1)` (children after the tag, attributes included as pairs); `make` constructs `[elementType, ...attrs]`; `attribute-string` scans the context's `:key value` pairs; `if` evaluates the condition then one branch; `let*` evaluates bindings sequentially into a fresh Map, evaluates the body, restores the old env.
- (3) Preconditions/postconditions: pre: rule is a string, array, or scalar; context is an S-expr array whose element 0 is the tag. Post: `let*` restores `this.environment` after the body (save/restore, exception-unsafe — a throw inside the body leaks the new env). `process-children` on a context with no children returns `[]`.
- (4) Mutation/side effects: mutates `this.environment` transiently during `let*` (restored after); `this.solutions` is declared but never used. No I/O.
- (5) Numerical representation: none (string comparison only).
- (6) Overflow/precision: N/A.
- (7) Memory ownership/layout: `let*` copies the env Map (`new Map(this.environment)`) per invocation; contexts are shared by reference (no copying).
- (8) Dependencies and call sites: used only inside `synthesizeWithDSSL` Phase 2 (entry 93) — and there, only the `processElement` path is effectively exercised via the inline `processedNodes` mapping; the class's `evaluateRule` is called nowhere with a real rule in the shipped code (Phase 2 builds nodes by hand, not by evaluating DSSSL rules). The fixed variant inlines the same mapping without the class.
- (9) Error handling: none — `processChildren` on a non-array context throws (`context[0]` on a string returns a char, `slice(1)` on a string returns a string — silent garbage, not an error); `getAttribute` returns null for a missing attribute; `evaluateRule` on an unknown operator silently echoes the rule.
- (10) Termination: terminates — `let*` bodies and `if` branches recurse on strictly smaller rule subtrees; no looping construct exists.
- (11) Complexity: O(rule size × context size) for `attribute-string` scans; otherwise linear in the rule.
- (12) Existing verification evidence: none — no test exercises `DSSSLEvaluator` (its methods are dead code in the shipped run; the receipt files do not cover it).
- (13) Janet integration strategy: port as a Janet function `eval-rule` over Janet arrays/tables with an explicit env table (functional, no mutable `this.environment`); implement `process-children` to return children only (strip `:attr` pairs, which the JS version leaks into the result); keep the 7 operators; delete `solutions` (dead). Since the shipped code never actually calls it, mark it as a spec-level kernel: port it only if the DSSSL rule language is wanted in Janet, otherwise fold its Phase-2 mapping into K3's `apply-rules`.

### K107 — K5. Append synthesis + pseudo-Z3 validation (reader E2)
- Sources: `dsssl-synthesis/refine-eval-append.mjs` `MiniKanren.run/AppendDomain.appendGoal/CANDIDATES/validateWithZ3Semantics` (entry 97); `demo-self-modifying-lisp.mjs` `fillHole/z3Check/evalLisp` (entry 57, read for this section).
- (1) Input/output contracts: in: two hardcoded candidate `append` definitions (candidate_1 wrong base case, candidate_2 correct) + the fixed test `append([1,2],[3],Z)`. Out: `{sat: bool, model: 'Z = [1,2,3]'|null, unsatCore: [...]|null, semanticAnalysis: {baseCase, isCorrect, validation: VALID|INVALID}}`; the driver selects the first SAT candidate and emits a Lean cert + signed receipt (K6).
- (2) Mathematical definition: the intended relation is `append(X,Y,Z) ↔ Z = X ++ Y` with base `append([],Y,Y)` and step `append([H|T],Y,[H|Z]) ← append(T,Y,Z)`. The actual validation is `shouldPass = isCorrect && (ast.then[0] === 'eq')` — a check that the candidate's hardcoded `isCorrect` flag is true and its base-case AST starts with `eq`. No solving occurs.
- (3) Preconditions/postconditions: pre: candidate ASTs have shape `{type:'if', test:['null','_x'], then:[…], else:[…]}`; post: candidate_1 → UNSAT with unsat core `['Base case structure mismatch','Expected: eq(_y, _z)','Found: cons(...)']`, candidate_2 → SAT with model `Z = [1,2,3]`. The postcondition holds only because the flags are hardcoded to match.
- (4) Mutation/side effects: none in the validator itself; the driver writes `./append_certificate.lean` and `./synthesis_receipt.json` (CWD-relative).
- (5) Numerical representation: the test values [1,2],[3],[1,2,3] are JS number arrays; no arithmetic.
- (6) Overflow/precision: N/A.
- (7) Memory ownership/layout: candidates are module-level constants; the validator allocates a fresh result object per call.
- (8) Dependencies and call sites: depends on K2 (`MiniKanren.unify` for the verbose trace only — the trace discards the envs); `AppendDomain.appendGoal` is defined but never called; `MiniKanren.run` is never called by `synthesizeAppend` (candidates come from the hardcoded list). The demo's `z3Check` is a real (if tiny) checker: it runs `evalLisp` on examples and compares JSON — a genuine example-based validation, unlike this kernel's flag check.
- (9) Error handling: none — `validateWithZ3Semantics` assumes `ast.then` is an array (`ast.then[0]`); a candidate with a non-array `then` would throw. The driver exits 1 if no candidate passes.
- (10) Termination: always (fixed candidate list, no recursion — `appendGoal`'s `append_rec` goal is unhandled, so even `run` cannot recurse).
- (11) Complexity: O(1) per candidate (a flag check + one array indexing); the intended relational search would be O(length of lists).
- (12) Existing verification evidence: entry 99 (synthesis receipt) records the outcome; no independent check exists that candidate_2's code actually implements append (its `code` string and `ast` disagree in detail — the code's else-branch is `(and (cons (car x) (cdr x) (car z) (cdr z)) (append …))` while the AST's else is the same shape; neither was executed).
- (13) Janet integration strategy: do NOT port the flag check. Port the intended kernel instead: a real Janet `append` relation (recursive, over Janet arrays) + an example-based validator in the style of the demo's `z3Check` (run the candidate on `append([1 2] [3])` and compare to `[1 2 3]`), plus a candidate enumerator that actually generates candidates (or keep the two hardcoded candidates as test fixtures with the validator doing real work). The Lean-cert emission stays a string template (K6).

### K108 — K6. Receipt signing + Lean certificate generation (reader E2)
- Sources: `dsssl-synthesis/refine-eval-append.mjs` `blake3Hash/ed25519Sign/ed25519KeyPair/generateLean4Certificate` (entry 97); `dsssl-synthesis/dsssl-synthesis.mjs` + `dsssl-synthesis-fixed.mjs` Phase 6 (entries 92–93); `dsssl-synthesis/verify_receipt.mjs` (entry 101); `dsssl-synthesis/lean/append_certificate.lean` (entry 95).
- (1) Input/output contracts: in: a candidate AST + code string + Z3 result + a fresh Ed25519 keypair (generated per run). Out: a Lean 4 certificate file (string template) + a JSON receipt `{version, timestamp, algorithm, synthesis, hashes:{ast,code,lean4_cert,receipt_content}, z3_validation, execution, cryptographic_proof:{public_key, signature, algorithm:'Ed25519', message: receipt_content_hash}}`.
- (2) Mathematical definition: `blake3Hash(x) = SHA3-256(x)` (mislabelled — BLAKE3 ≠ SHA3-256); `receipt_content` hash = SHA3-256 over JSON of `{version, timestamp, algorithm, synthesis, hashes:{ast,code,lean4_cert}}` (note: `timestamp` is included, so the receipt is not reproducible across runs); signature = Ed25519 detached signature over the UTF-8 bytes of the hex receipt-content hash (not over the raw hash bytes). The Lean cert is a fixed template with the candidate id, AST hash, Z3 status, and the JSON AST interpolated as comments.
- (3) Preconditions/postconditions: pre: a successful candidate exists; post: receipt JSON is written and the signature verifies under the bundled public key (verifiable by entry 101). No postcondition ties the hashes to the actual file bytes on disk after the fact (the verifier recomputes only receipt_content and lean4_cert, not ast/code).
- (4) Mutation/side effects: generates a fresh keypair per run (nondeterministic output); writes two files CWD-relative; prints the full receipt to stdout.
- (5) Numerical representation: hashes are 64-hex-char strings; `duration_ms` is a JS number.
- (6) Overflow/precision: N/A.
- (7) Memory ownership/layout: all values are fresh strings/objects per run; the secret key is held in a JS string and never zeroed.
- (8) Dependencies and call sites: depends on node:crypto + tweetnacl; called by `synthesizeAppend` and by the dsssl Phase 6 code; verified by `verify_receipt.mjs`.
- (9) Error handling: none — `fs.writeFileSync` throws on I/O failure and propagates to the top-level catch (exit 1).
- (10) Termination: always (hashing/signing are bounded).
- (11) Complexity: O(size of inputs) for hashing; Ed25519 signing is constant-time-ish O(1) for a 32-byte message.
- (12) Existing verification evidence: entry 101 (the verifier) checks signature + 2 of 4 hashes; entries 94/99 are sample outputs. The Lean certificate itself (entry 95) is ill-typed (ternary `append` applied to binary `List.append`) and was never type-checked.
- (13) Janet integration strategy: port the receipt pipeline to Janet with correct labelling (call SHA3-256 what it is; if BLAKE3 is wanted, bind a real BLAKE3); sign the raw hash bytes (or document the hex-text convention and keep verifier and signer in agreement); exclude `timestamp` from the hashed receipt content so receipts are reproducible; generate the Lean cert from a Janet string template but fix the theorem statement (binary `List.append` or a real ternary relation — do not emit the ill-typed statement); keep the verifier's three checks and add recomputation of the ast/code hashes from sources.

### K109 — K7. Receipt verification (independent checker) (reader E2)
- Sources: `dsssl-synthesis/verify_receipt.mjs` (entry 101).
- (1) Input/output contracts: in: `./synthesis_receipt.json` + `./append_certificate.lean` (CWD-relative). Out: process exit code 0 (all pass) or 1; stdout report of three checks.
- (2) Mathematical definition: check 1: `Ed25519.verify(msg=UTF-8(hex(receipt_content)), sig, pk)`; check 2: `SHA3-256(JSON({version,timestamp,algorithm,synthesis,hashes:{ast,code,lean4_cert}})) == hashes.receipt_content`; check 3: `SHA3-256(bytes(append_certificate.lean)) == hashes.lean4_cert`. All three must pass.
- (3) Preconditions/postconditions: pre: both files exist and parse; post: exit 0 ⟺ all three checks pass. No check that the receipt's `synthesis.successful` candidate exists, that the Z3 claim is real, or that ast/code hashes match any source.
- (4) Mutation/side effects: read-only (no writes); exits the process.
- (5) Numerical representation: hex strings; no arithmetic.
- (6) Overflow/precision: N/A.
- (7) Memory ownership/layout: reads both files fully into memory.
- (8) Dependencies and call sites: node:crypto + tweetnacl + fs; standalone script, no callers.
- (9) Error handling: none — a missing file or malformed JSON throws (uncaught) instead of reporting a verification failure.
- (10) Termination: always (bounded hashing).
- (11) Complexity: O(file sizes).
- (12) Existing verification evidence: the script itself is the evidence mechanism; it was not run here (nothing was executed). Its check-2 reconstruction must match the generator's key order exactly — `JSON.stringify` preserves insertion order, and the verifier rebuilds the object in the same key order as the generator, so the check is order-sensitive by construction.
- (13) Janet integration strategy: port as a Janet function returning a result table `{:signature bool :receipt-hash bool :cert-hash bool :all bool}` instead of exiting the process; add the two missing checks (recompute ast/code hashes from the candidate sources) and a missing-file error value instead of a throw; keep the hex-text signing convention or fix it jointly with K6.

### K110 — K8. Partition-number ASP recurrence (Euler pentagonal theorem) (reader E2)
- Sources: `skclisp-formal/partition_proof.lp` (entry 129); `skclisp-formal/SELF_MODIFYING_PROOF.md` (entry 128).
- (1) Input/output contracts: in: clingo constant N (default 20 via entry 130). Out (via `#show`): `partition/2` facts, `term_contribution/5`, `derivation_step/4`, `verify_partition/1`, as JSON (`--outf=json`).
- (2) Mathematical definition: p(0)=1; for n≥1, p(n) = Σ_{k≠0} (−1)^{k−1} p(n − g_k) where g_k = k(3k−1)/2 for k>0 and g_k = k(3k+1)/2 for |k| (the negative-k branch, written with KPos=−K); the sum is `#sum { S * V : recurrence_term(N,K,G,S,V) }` over pentagonal numbers G ≤ N, K in [−100,100].
- (3) Preconditions/postconditions: pre: 0 ≤ N ≤ 100 (rules bound N ≤ 100 and K ≤ 100); post: `partition(n, p(n))` for n in the grounded range, plus a `derivation_step` per n and `term_contribution` per (n,k) pair. The postcondition depends on clingo's grounding of N (see (9)).
- (4) Mutation/side effects: none (pure ASP program; no I/O in the file itself — the driver writes outputs).
- (5) Numerical representation: clingo integers (arbitrary precision in the grounder/solver; p(100) = 190,569,292 fits easily; p(n) grows ~exp(π√(2n/3))/(4n√3)).
- (6) Overflow/precision: integer arithmetic is exact; `G = K*(3*K−1)/2` is exact (K(3K−1) always even); `#sum` is exact.
- (7) Memory ownership/layout: N/A (solver-internal grounding; the grounded program is O(N × K) rules).
- (8) Dependencies and call sites: invoked only by `run_partition_proof.sh` (entry 130); its JSON feeds K9.
- (9) Error handling: `verify_partition(N)` has a vacuous second rule (passes for any N with no known value — entry 129); a wrong computed value for a listed N would fail the first rule only if the solver is asked to satisfy both (the program has no constraint requiring `verify_partition` to hold for all N, so a mismatch does not make the program unsatisfiable — verification is observational, not enforced). The N-enumeration grounding issue is noted in entry 129.
- (10) Termination: the program is stratified recursion on strictly decreasing N−G (G ≥ 1 for k≠0), so the recurrence is well-founded; grounding terminates for bounded N, K.
- (11) Complexity: O(N × K) recurrence terms (K ≈ 2√(2N/3) pentagonal numbers ≤ N, so effectively O(N√N) terms); each p(n) needs all smaller p values — O(N√N) time, O(N) space for the partition table.
- (12) Existing verification evidence: `known_partition/2` facts for 13 values (OEIS A000041); no solver run was performed here and no output transcript exists in the repo.
- (13) Janet integration strategy: port as a Janet DP function: compute pentagonal numbers g_k (both signs) up to N, then `p(0)=1`, `p(n)=Σ (−1)^{k−1} p(n−g_k)` for g_k ≤ n, memoised in a Janet array; emit the same trace shape (partition values, per-term contributions, derivation steps) as Janet data for K9; enforce verification by asserting computed values equal the known table (fail loudly on mismatch, do not pass vacuously for unlisted N).

### K111 — K9. Lean proof synthesizer (ASP trace → Lean 4 sketch) (reader E2)
- Sources: `skclisp-formal/synthesize_lean.py` (entry 135); `skclisp-formal/run_partition_proof.sh` (entry 130).
- (1) Input/output contracts: in: Clingo JSON on stdin (`{"Call": [{"Witnesses": [{"Value": [atoms…]}]}]}`). Out: a Lean 4 file on stdout (namespace `PartitionProof`, `partition_num`, `gen_pentagonal`, `sign_pentagonal`, `partition_base`, `euler_pentagonal_recurrence`, per-value `have` steps, verification comments).
- (2) Mathematical definition: a template emission: parse `partition(N,V)` atoms into a dict and `term_contribution(N,K,G,S,V)` into a list; emit one `have h_{n} : partition_num {n} = {v} := by sorry` per n (with term comments), inside a theorem whose statement sums over `Finset.range 100`.
- (3) Preconditions/postconditions: pre: stdin is valid Clingo `--outf=json` output; post: stdout is Lean 4 text (a proof SKETCH — every non-base step is `sorry`, including the definition's recursive case). No postcondition that the output type-checks (entry 130 expects the check to fail).
- (4) Mutation/side effects: pure transformation except stdout/stderr; `derivation_step` atoms are parsed as `pass` (dropped); invalid JSON prints an error to stderr and continues with empty data (exit code stays 0).
- (5) Numerical representation: Python ints (arbitrary precision) parsed from atom strings; Lean output uses ℕ/ℤ literals.
- (6) Overflow/precision: exact on the Python side; the Lean statement's `.natAbs` on the sign destroys the alternation (entry 135).
- (7) Memory ownership/layout: dict + list proportional to the atom count; output string built by list-append + join.
- (8) Dependencies and call sites: invoked only by entry 130 step [2/3]; imports Mathlib in its output, which the repo's Lean project does not declare (entry 114).
- (9) Error handling: `try/except json.JSONDecodeError` (prints, continues empty); `try/except ValueError` per atom (silently drops malformed atoms — including ALL `term_contribution` atoms, due to the off-by-one slice `atom[18:-1]` on a 19-char prefix, entry 135); `derivation_step` silently ignored.
- (10) Termination: always (single pass over atoms; the `sorted()` per-value loop is O(V log V)).
- (11) Complexity: O(A log A) where A = atom count (dominated by sorting partition keys); output size O(A).
- (12) Existing verification evidence: none — no generated `.lean` output is committed, no `lean --check` transcript exists; entry 128 shows the intended output shape with sorries.
- (13) Janet integration strategy: port as a Janet function taking the K8 trace data (not Clingo JSON — drop the JSON layer) and emitting the same Lean template, with three fixes: correct the atom-prefix slicing (parse by splitting on the first `(` instead of hardcoded offsets); emit the recurrence sum restricted to g_k ≤ n with the true alternating sign (no `.natAbs` on the sign, no Nat-saturation to 0); and emit `derivation_step` atoms as trace comments instead of dropping them. Keep the `sorry` placeholders clearly labelled as proof obligations — do not present the output as a verified proof.

### K112 — K10. Lisp machine step dispatch + run loop (the VM core) (reader E2)
- Sources: `skclisp-formal/runtime/machine-architecture.lisp` (entry 132); `skclisp-formal/runtime/world-reconstruction.lisp` (entry 134, the state types); Coq mirrors `coq/Machine/StepFunction.v`, `Execution.v`, `ExecutionDriver.v`, `State.v` (entries 39–45, read for this section — see K19); Lean mirror `lean-formalization/skclisp/Skclisp/Machine.lean` (entry 110, see K14).
- (1) Input/output contracts: in: a `machine-state` (pc, current-code, value-stack, frame-stack, lexical-environment, handlers, status, generation) + a `world` + (for `run-machine`) a `max-steps` integer ≥ 1. Out: `step-machine` → a `step-result` (kind ∈ stepped/emitted/requested/halted/trapped, next-state, observable/effect-request/result-value/error-code/error-message); `run-machine` → `(:final-result :final-state :step-count :observables)`.
- (2) Mathematical definition: fetch `instructions[pc]`; if pc ≥ length, halt with nil; else `case` on the opcode and call the corresponding `exec-*` (30 opcodes, entry 132); each executor returns a fresh (copied) machine state with pc incremented (or a jump target) and a step-result. `run-machine` iterates while `step-count < max-steps` and status is 'running, dispatching on the step-result kind.
- (3) Preconditions/postconditions: pre: pc within bounds (else halt-nil, not a trap); the code object is non-nil; the value stack satisfies each executor's arity needs (else trap: POP underflow code 3, CONST out-of-range code 1, unbound LOOKUP code 2, unknown opcode code 255). Post: `run-machine` returns with status halted/trapped, or with step-count = max-steps and status still 'running (fuel exhaustion is silent — no :fuel-exhausted marker in the result). The halted/trapped `:final-state` is the PRE-step state (entry 132 defect).
- (4) Mutation/side effects: executors copy the machine state (`copy-machine-state`) and mutate the copy — but `copy-machine-state`/`copy-environment` are shallow (structure copy shares the value-stack vector, hash tables); `exec-bind` copies the environment then `setf`s a hash entry in the copy's table — the table is shared, so the original environment is mutated too (same aliasing class as K11 defect (7)). `exec-cons` allocates into the world (via `allocate-object`, which correctly increments `next-object-id`). `run-machine` accumulates `observables` in a fresh vector.
- (5) Numerical representation: pc is a Lisp integer; stack elements are arbitrary Lisp values; `exec-call` arity is a Lisp integer; trap codes are (integer 0 255) by `check-type` in `trapped` — but see defect (6) in entry 132: every call site passes the arguments in the wrong order, so the check-type on error-code receives the machine struct.
- (6) Overflow/precision: no explicit bounds — value-stack growth is unbounded (no 256 cap as in Lean's `isValidState`); pc arithmetic is exact Lisp integers; no fuel other than max-steps.
- (7) Memory ownership/layout: machine state is a defstruct with a vector value-stack (extensible via `vector-push-extend`), a list/vector frame-stack, and a hash-table environment; each step allocates a fresh struct copy (O(state size) per step in the worst case due to shallow-copy semantics — the copy itself is O(1) slots, the shared vectors/tables are not copied).
- (8) Dependencies and call sites: depends on entry 134 (state types, `allocate-object`, validators) and entry 133 (mutation gate, via `exec-setcar/setcdr/patch-code/commit/rollback`); called by nothing in the audit scope (no driver/test file invokes `run-machine` — it is a library kernel). The Coq `step_fn` (entry 44) is a degenerate mirror (pc+1 only, no instruction semantics); the Lean `stepInstruction` (entry 110) implements only push/add/ret.
- (9) Error handling: traps via step-result (codes 1, 2, 3, 255 + per-executor codes); `check-type` signals on wrong-typed arguments; unknown opcode → trapped 255; pc out of range → halted nil (not a trap — a silent halt); `requested` effects are dropped with a "dummy response" (entry 132).
- (10) Termination: `run-machine` terminates by fuel (max-steps) or halt/trap; `step-machine` terminates (no loops in the executors except `exec-*` list walks); non-termination is impossible at the driver level but a program can loop forever up to fuel exhaustion, which is reported only via step-count.
- (11) Complexity: O(steps × cost-per-step); per-step cost is O(1) for stack ops, O(n) for `exec-pop`'s `subseq` copy (copies the whole stack on every pop), O(1) amortised for push; `validate-frame-discipline` is O(frames).
- (12) Existing verification evidence: Coq T01–T04/T20 (entries 39–45, 53) claim determinism/soundness/completeness/bounded agreement, but the Coq `step` relation is undefined (entry 45) and `step_fn` has no instruction semantics (entry 44) — the formal evidence does not cover this kernel. Lean T01–T04 (entry 109) target the Lean mirror, not this code. No runtime tests exist in scope.
- (13) Janet integration strategy: this is the central Janet VM kernel. Port `machine-state` as a Janet struct/table with explicit fields (pc, code, value-stack as a Janet array, frame-stack, env as a Janet table, handlers, status, generation); port `step-machine` as a `case` dispatch over opcode keywords with one function per opcode; port `run-machine` as a `while` loop with a fuel counter that returns an explicit `:fuel-exhausted` status instead of silently stopping; fix in the port (do not copy): the `trapped` argument order, the halted/trapped final-state (return the post-step state), deep-copy (or persistent) semantics for env/stack so a step cannot alias-mutate its input, and `exec-pop` via array pop instead of `subseq` copy; keep the trap codes 1/2/3/255. The Lean `isValidState` bounds (stack ≤ 256, heap ≤ 4096, generation < 2^32) become Janet pre-step predicates.

### K113 — K11. Mutation gate + journal + rollback/replay (reader E2)
- Sources: `skclisp-formal/runtime/mutation-model.lisp` (entry 133); `skclisp-formal/runtime/world-reconstruction.lisp` (entry 134); Coq mirrors `coq/Mutation/Event.v`, `Journal.v`, `Operations.v`, `Replay.v`, `Rollback.v`, `Validation.v` (entries 46–51, read for this section — see K19); Lean mirror `lean-formalization/skclisp/Skclisp/Mutation.lean` (entry 111, see K15).
- (1) Input/output contracts: in: a `world` + a `mutation-request` hash table (`:mutation-id :actor :target :operation :replacement :old-digest :allocation-requested`). Out: `apply-mutation-gate` → `mutation-gate-result` (`:accepted bool, :rejection-reason string, :mutation-event, :new-world, :new-generation`); `atomic-mutation` → `(:accepted :world :world-digest :rejection | :mutation-event :new-digest)`; journal ops return worlds/vectors; `rebuild-world-at-generation` → a world; `rollback-precondition-met` → bool.
- (2) Mathematical definition: the gate is 8 sequential checks (target exists or allocation requested; old digest matches; replacement well-formed; references exist; code valid; invariants preserved; event created; generation advanced) — checks 3 and 7 are `t` constants (entry 133). On acceptance: shallow-copy the world, store the replacement at target-id, build a mutation-event (generation-before/after, old/new digest as printed strings), push it to the journal vector, increment generation. Journal = append-only vector of events; `commit-generation` appends a batch and increments generation once; rollback = replay from an initial world up to the target generation via the gate.
- (3) Preconditions/postconditions: pre: target-id is an object-id (check-type); generation is a non-negative integer; the request's `:old-digest` (if present) is a string. Post (intended): accepted ⟹ new generation = old + 1, journal length + 1, target holds the replacement, and the original world is unchanged (atomicity). Post (actual): the shallow-copy aliasing breaks the "original unchanged" postcondition (entry 133 defect (7)); `rebuild-world-at-generation` stores nil over every replayed target (defect (4)); `mutation-allocate-object` never advances `next-object-id` (defect (5)).
- (4) Mutation/side effects: `apply-mutation-gate` is supposed to be functional (copy-then-mutate) but the copy is shallow so the input world's object-store table IS mutated; `journal-append` mutates the passed world's journal vector in place (despite its docstring "Append mutation to immutable journal"); `commit-generation` copies then mutates the copy's (shared) journal.
- (5) Numerical representation: ids and generations are Lisp integers (unbounded); digests are printed strings, not numbers/hashes.
- (6) Overflow/precision: no bounds — generation increments without a cap (contrast Lean's < 2^32 and PL/I's MAX_GENERATION 2147483647); journal length unbounded.
- (7) Memory ownership/layout: world is a defstruct whose slots hold hash tables and vectors; `copy-structure` copies the struct shell only. Journal is a vector (extensible); `journal-slice` uses `subseq` (copies). `generation-lookup` scans the whole journal per call.
- (8) Dependencies and call sites: depends on entry 134 (world/event structs, validators, `object-id-p` — UNDEFINED, entry 133); called by the `exec-*` mutating opcodes in entry 132 (`exec-setcar/setcdr/patch-code/define-code/replace-function/rewrite-dispatch/commit/rollback`); no tests in scope call it directly. The Coq journal/replay files reference `journal_length/journal_get/replay_mutations`, which are undefined in Coq (entries 47/49) — the formal mirror is broken where this kernel is defined.
- (9) Error handling: gate rejections return a result struct (no throw); `rebuild-world-at-generation` signals `error "Replay failed: ~A"` on a rejected replay step; `commit-generation` signals `error "Generation did not advance"` if the increment fails (unreachable in practice — `incf` cannot fail); `check-old-digest-matches` treats a missing object as digest "" (so an expected-digest of "" matches a nonexistent target — combined with check 1's allocation path, a replacement can be stored under a never-existing id with an empty expected digest).
- (10) Termination: gate is straight-line (terminates); `rebuild-world-at-generation` loops over the journal once (terminates); `journal-validate-sequence` is a single `every` pass.
- (11) Complexity: gate O(1) + O(world size) for `check-invariants-preserved` (it runs the full validators, including a hash-table scan in `validate-no-dangling-refs`); journal ops O(1) amortised append, O(n) lookup/slice/validate; replay O(events × gate cost).
- (12) Existing verification evidence: `evidence-t08/t09/t11` procedures (entry 133) — `evidence-t08` checks a journal entry exists for a mutation id (by scanning), `evidence-t09` compares printed digests before/after a failed mutation, `evidence-t11` checks generation monotonicity of one event; none of them is a proof, and all rely on printed-representation equality. Coq T08/T09/T11 (entries 47–51) are stated over undefined functions. Lean T08–T11 are comments only (entry 111).
- (13) Janet integration strategy: port as a Janet mutation module with REAL copy semantics (Janet tables/arrays are persistent — a "copy" is cheap and safe, which fixes the aliasing class entirely); implement the 8 checks honestly (well-formedness = a real struct-shape check; event-created = verify the event is in the journal after append); use a real digest (Janet SHA-256 over a canonical serialisation, not `format`); fix replay to carry `:replacement` (store the replacement object in the event at gate time — the event struct must gain a `replacement` slot, since the current event has no field to replay from); increment `next-object-id` on allocate; make `journal-append` return a new world instead of mutating in place; keep the journal as an append-only Janet array and generation as a bounded integer with a 2^32 cap check.

### K114 — K12. World construction, validation, and allocation (reader E2)
- Sources: `skclisp-formal/runtime/world-reconstruction.lisp` (entry 134); Coq mirrors `coq/World/ObjectKinds.v`, `World.v` (entries 54–55, read for this section — see K19).
- (1) Input/output contracts: in: constructor arguments (values, names, sizes, code objects, environments). Out: structs (`world`, `machine-state`, `instruction`, `mutation-event`, 25 object kinds) and booleans from validators; `allocate-object` → an object-id (integer); `get-object` → object or nil; `commit-mutation` → (returns nothing meaningful — it mutates and returns the result of `incf`, the new generation).
- (2) Mathematical definition: the world is a record of registries (symbol/package tables, object store keyed by integer id, code registry, capability registry, mutation journal, root set). `allocate-object` takes `next-object-id`, stores the object, increments the counter, returns the id. Validators: `validate-object-id` = membership test (returns the object, i.e. truthy, not a boolean); `validate-no-dangling-refs` = every cons-cell's car/cdr is null or a member; `validate-root-reachability` = every root-set id is a member; `validate-pc-bounds` = pc ≤ instruction count; `validate-value-tags` = constant true; `validate-generation-monotonicity` = generation > 0.
- (3) Preconditions/postconditions: pre: ids are non-negative integers (`object-id` type); post: allocated ids are strictly increasing per world (true for `allocate-object`, false for the gate path in K11); validators return truthy ⟺ the checked property holds — except `validate-value-tags` (always true) and `validate-generation-monotonicity` (generation > 0, not monotonic).
- (4) Mutation/side effects: `make-world` (as defined) recurses infinitely instead of constructing (entry 134 defect (1)) — the world can only be built via the raw struct constructor `make-world` before it is shadowed, i.e. not at all once the file is loaded; `allocate-object`/`commit-mutation` mutate the passed world in place; validators are pure.
- (5) Numerical representation: ids/generations are unbounded Lisp integers; `next-object-id` starts at 1; `world-id` defaults 0; checksum is a string ("" by default, never computed).
- (6) Overflow/precision: no caps anywhere (contrast PL/I MAX_OBJECT_ID 2147483647, entry 122, and Lean generation < 2^32, entry 110).
- (7) Memory ownership/layout: hash tables with `:test #'equal` for all registries; vectors for root-set/journal/pending-effects; struct initforms allocate fresh tables per instance (correct — initforms are evaluated per `make-` call, so instances do not share tables; the aliasing problem is in K11's `copy-structure`, not here).
- (8) Dependencies and call sites: the base of the whole runtime — entries 131–133 depend on it; no callers in scope construct a world (the `make-world` recursion defect means nothing can). Coq `World.v` (entry 55) defines a parallel `world` record; Coq `ObjectKinds.v` (entry 54) defines the 25 kinds as an inductive.
- (9) Error handling: `check-type` signals on wrong-typed arguments; `get-object` returns nil for a missing id (no error); `make-instruction` check-types the opcode against the 30-member type; validators return nil/false on failure (no throw).
- (10) Termination: all constructors/validators terminate (validators are single hash-table scans); `make-world` as defined does NOT terminate (infinite self-recursion).
- (11) Complexity: allocation O(1); validators O(objects) for the dangling-refs scan, O(roots) for reachability, O(1) for the rest.
- (12) Existing verification evidence: Coq `World.v`/`ObjectKinds.v` are type declarations only (no theorems about them in the Coq files); the BUILD_PLAN (entry 126) claims 2,100 lines / "20 invariant predicates" for this file — actual 528 lines / 6 validators.
- (13) Janet integration strategy: port as the Janet data model: one Janet struct/table type per object kind (or a tagged `{:kind … :payload …}` representation mirroring Lean's `TaggedValue`, entry 112); `world` as a Janet table with the same slots (symbol/package tables, object store, code registry, journal, root set, capability registry, next ids, generation); fix `make-world` to be a plain constructor (no self-call); implement validators honestly (reachability = graph traversal from the root set, not membership; generation monotonicity = compare against the previous generation stored in the journal's last event; value-tags = check the tag against the payload shape); add the missing caps (max id 2^31−1, generation < 2^32) as explicit checks; `allocate-object` returns `[new-world id]` functionally instead of mutating in place.

### K115 — K13. Canonical dump encoding + defensive restore (reader E2)
- Sources: `skclisp-formal/runtime/dump-restore.lisp` (entry 131); Coq mirrors `coq/Dump/Bytes.v`, `Canonical.v`, `Decode.v`, `Encode.v`, `Format.v`, `RoundTrip.v`, `Validate.v` (entries 32–38, read for this section — see K19).
- (1) Input/output contracts: in: `dump-world` takes (world, machine-state) → a `world-dump` struct (NOT bytes — there is no byte encoder); `restore-world` takes `(vector (unsigned-byte 8) *)` → `(t world)` or `(nil error-string)`. The two do not compose: a `world-dump` struct cannot be fed to `restore-world`, and `evidence-t14` feeds a string instead (entry 131 defect (6)).
- (2) Mathematical definition: canonicalisation rules R1–R10 (fixed byte order; integer encoding; NFC normalisation; sorted map entries; sorted object ids; no host addresses; no timestamps; no padding; no duplicate ids; no dangling refs) + 10 sections (symbols/packages, objects, environments, code, continuations/frames, machine state, journal, capabilities, root set, trailer with payload digest) + 5 restore stages (header → boundaries → intermediate → validate → construct).
- (3) Preconditions/postconditions: pre: world passes `validate-no-duplicate-ids` + `validate-all-references-exist` (else `dump-world` signals "World validation failed before dump"); restore pre: ≥ 16 bytes. Post (intended): dump is deterministic for equal canonical worlds (T12); restore of a valid dump yields a well-formed world (T13); dump∘restore is the identity on canonical structure (T14); distinct worlds have distinct dumps (T16). Post (actual): none of these hold — the digest is a formatted string, stages 1–3 are stubs, stage 3 returns an empty world, and no byte serialisation exists.
- (4) Mutation/side effects: `dump-world` is pure (builds fresh structs); `restore-world` is pure (builds a fresh world from the intermediate); the evidence procedures are pure predicates.
- (5) Numerical representation: `encode-integer` handles 32-bit two's-complement (negative via +2^32) but emits little-endian despite the big-endian claim; section structs store counts as integers; the trailer digest is a string.
- (6) Overflow/precision: `encode-integer` of a value outside [−2^31, 2^32) silently produces a wrong 4-byte truncation (no range check); `normalize-string` upcases (lossy, not NFC).
- (7) Memory ownership/layout: dump is a struct of 10 section structs holding vectors/hash-table references INTO the live world (no copying — `encode-section-2-objects` stores references to the world's objects, so the "dump" aliases live state and is not a snapshot).
- (8) Dependencies and call sites: depends on entry 134 (world accessors, validators); called by nothing in scope; the Coq Dump files are the formal mirror and are broken in parallel (undefined `canonical_world_bytes`/`encode_u32_le`/`decode_u32_le`/`bytes`/`dump_record`, entries 32–38).
- (9) Error handling: `dump-world` signals on pre-validation failure; `restore-world` returns `(nil msg)` on stage 1/2/4 failure and on final validation failure; stage 4 returns `(nil "…~A" k)` format strings (note: `(list nil "duplicate object ID: ~A" k)` is a 3-element list, and stage 4's caller does `(apply #'format nil (cdr validation))` — `(cdr validation)` is `("duplicate object ID: ~A" k)`, so the format call works; but for the dangling-reference returns the same shape is used consistently). `no-timestamps` is `(not (slot-value metadata 'timestamp))` — `machine-metadata`'s timestamp slot defaults to 0, and in Common Lisp 0 is truthy, so `(not 0)` is nil: the check returns nil (fail) for every default world. It is never called by `dump-world` (which only runs the two validators), so the failure is latent, not triggered.
- (10) Termination: all stages terminate (single passes); `dump-world` is straight-line over the 10 sections.
- (11) Complexity: O(objects + symbols + journal) to build the dump struct; restore stage 4 is O(objects + code + roots).
- (12) Existing verification evidence: `evidence-t12`–`t17` (entry 131) — all compare printed representations (`format nil "~A"`) rather than bytes; T12's antecedent is itself a printed-equality test, so the "theorem" is vacuous for distinct printings of equal worlds. Coq T12–T17 equivalents (entries 32–38) are vacuous (`True`) or reference undefined functions.
- (13) Janet integration strategy: build the Janet dump/restore kernel for real: define a byte-level format (64-byte header per MASTER_BUILD_SPEC entry 13 — magic "LISP", version 0x0100, endianness 0x1234, SHA-256 digest — matching Coq `Format.v`'s header shape where it agrees, and resolving the Format.v/Decode.v field disagreements explicitly); big-endian u32 encoding with range checks; real SHA-256 (Janet's crypto) for the payload digest; sorted map/object emission; restore stages 1–5 implemented as actual parsers (magic/version check on real bytes, section-boundary table parsed from the header, intermediate built from parsed bytes, validation before construction). Do not port the stub stages or the `format`-based digests.

### K116 — K14. Lean machine step function (MachineState + stepInstruction) (reader E2)
- Sources: `lean-formalization/skclisp/Skclisp/Machine.lean` (entry 110); `lean-formalization/skclisp/Skclisp/Equivalence.lean` (entry 109, T01–T04 targeting it).
- (1) Input/output contracts: in: a `MachineState{pc, stack: Array Nat, heap: Array Nat, generation, halted}` + an `Instruction` (20 ctors). Out: `StepResult.ok s'` or `StepResult.error msg` (strings: "invalid state", "stack overflow", "stack underflow").
- (2) Mathematical definition: if `¬isValidState s` → error "invalid state"; else `push v` → push + pc+1 with a >256 overflow error; `add` → pop two, push sum, pc+1 (underflow error if size < 2); `ret` → halted=true (pc unchanged); every other instruction → `ok {s with pc := s.pc + 1}`. `isValidState` = stack.size ≤ 256 ∧ heap.size ≤ 4096 ∧ generation < 2^32 (written with `&&` over Props — entry 110).
- (3) Preconditions/postconditions: pre: the state satisfies `isValidState` (checked at entry — but `isValidState` is a Prop used in `if ¬…`, requiring a Decidable instance that is not provided in the file, so the function likely does not elaborate); post: `ok` states have pc incremented by exactly 1 except `ret` (pc unchanged, halted=true) and error states are unchanged. No postcondition relates the heap to anything (no instruction touches the heap).
- (4) Mutation/side effects: none (pure function; `{s with …}` functional update; arrays are persistent in Lean).
- (5) Numerical representation: `Nat` (unbounded) for stack/heap elements, pc, generation; `Array Nat` for stack/heap. `add` is unbounded Nat addition — no wrap, no overflow.
- (6) Overflow/precision: stack overflow is checked AFTER the push (`newStack.size > 256` → error, but the pushed value is discarded with the error, so the state is unchanged — correct); heap has no push path at all; generation never changes (no instruction increments it); pc increments by 1 with no bound (pc can exceed any code length — there is no code object in this model, so pc-boundedness is meaningless here).
- (7) Memory ownership/layout: Lean persistent arrays; `s.stack[s.stack.size - 1]!` uses the panicking `!` index (guarded by the size check, so safe); `pop.pop.push` allocates new arrays per step.
- (8) Dependencies and call sites: depends on `Skclisp.Basic` (only for the import — nothing from Basic is used); `ExecRelation` is defined over it; T01–T04 in entry 109 are stated about it; the CI workflow in entry 6 hardcodes theorem names `MachineState.valid_initial` / `Mutation.preserves_state_validity` / `Equivalence.semantic_equivalence` that do not exist (the actual names are `initialState`, `isValidState`, `T01_StepDeterminism`, …).
- (9) Error handling: errors are values (`StepResult.error msg`), never thrown; the three error strings are the only ones; 17 of 20 instructions cannot error (they are no-ops).
- (10) Termination: structurally terminating (single match, no recursion); `ExecRelation` is an inductive with no recursion either.
- (11) Complexity: O(1) per step except array push/pop (amortised O(1), worst-case O(n) copy for persistent arrays).
- (12) Existing verification evidence: T01–T04 (entry 109) — the proofs are suspect (entry 109, defects (1)–(2)); the preservation theorem is a comment only. No tests.
- (13) Janet integration strategy: port the state shape (pc, stack array, heap array, generation, halted) and the dispatch table to Janet, but implement ALL 20 instructions (the Lean file's 17 no-ops must be filled from the Lisp kernel K10, not copied as no-ops); replace the `&&`-over-Props validity predicate with three Janet boolean checks (stack ≤ 256, heap ≤ 4096, generation < 2^32) run as a pre-step guard; use Janet integers (fixnums, 64-bit) with explicit wrap/overflow policy documented per opcode (the Lean Nat semantics are unbounded — decide and document: Janet fixnum with checked overflow → error, matching the trap-code style of K10).

### K117 — K15. Lean mutation journal (append / replay / rollback) (reader E2)
- Sources: `lean-formalization/skclisp/Skclisp/Mutation.lean` (entry 111).
- (1) Input/output contracts: in: `appendEvent(j, e)` → `Option MutationJournal`; `replayEvent(s, j, e)` / `replayJournal(s, j)` → `ReplayResult.ok(s, j) | error msg`; `rollbackToGeneration(s, j, gen)` → `RollbackResult.ok(s, j) | error msg`; `validateMutation(e, j)` → Bool.
- (2) Mathematical definition: an event is valid iff `generationAfter = generationBefore + 1 ∧ actor < 1024 ∧ target < 1024` (written with `&&` over Props — entry 111). Append requires unsealed journal + valid event + `generationBefore = lastGeneration`, then pushes the event and sets `lastGeneration = generationAfter`. Replay folds `replayEvent` over the journal left-to-right, threading (state, journal) and setting `s.generation = e.generationAfter` per event. Rollback finds the first index whose `generationAfter > gen`, truncates the journal there, and sets generation to the previous event's `generationAfter` (or 0).
- (3) Preconditions/postconditions: pre: events are chained (each `generationBefore` = previous `generationAfter`); post (intended): appended journal has lastGeneration advanced by exactly 1; replayed journal is unchanged; rolled-back journal contains exactly the events with `generationAfter ≤ gen` and generation = gen. Post (actual): replay APPENDS each event a second time (entry 111 defect (4)) — the returned journal has 2N events; rollback to a generation ≥ all events truncates to empty and resets generation to 0 (defect (5)).
- (4) Mutation/side effects: none (pure; persistent arrays).
- (5) Numerical representation: all ids/generations are `Nat` (unbounded); actor/target bounded by 1024 (literal, unexplained); `timestamp` is a Nat field, never validated or used.
- (6) Overflow/precision: no caps except the 1024 actor/target bounds and the generation chaining; no timestamp semantics.
- (7) Memory ownership/layout: `Array MutationEvent` (persistent); `rollbackToGeneration` uses `Array.extract 0 cutoff` (copies the prefix); `replayJournal`'s inner `loop` is a tail-recursive local function over an index.
- (8) Dependencies and call sites: depends on `Skclisp.Machine` (MachineState) and `Skclisp.Basic`; T08–T11 are stated as comments only; no callers in the Lean tree (nothing calls `replayJournal`/`rollbackToGeneration`).
- (9) Error handling: errors are values ("invalid event", "generation mismatch", "actor out of bounds", "cannot append event", "target generation in future", "cutoff not found" — the last is unreachable since `findCutoff` always returns `some`); `appendEvent` returns `none` on sealed/mismatched/invalid.
- (10) Termination: `replayJournal`'s loop terminates (idx increases to size); `findCutoff` terminates (idx increases to size).
- (11) Complexity: append O(1) amortised; replay O(N) events with O(N) array copies if the journal is re-allocated per append (persistent-array append is amortised O(1)); rollback O(N) scan + O(cutoff) copy; `generation-lookup` equivalent does not exist here (the Lisp K11 has it; the Lean file has no query function).
- (12) Existing verification evidence: none — T08–T11 are comments ("[Proofs deferred to Coq equivalence proof]"); the Coq counterparts (entries 47–51) are broken (undefined functions, vacuous proofs).
- (13) Janet integration strategy: port the journal as a Janet array of event tables with the same validity predicate (as real booleans, not Props); fix the two defects in the port: replay must NOT re-append (thread a read-only journal and return the original journal unchanged, or return the replayed state + the original journal); rollback's cutoff must distinguish "no event exceeds gen" (keep everything, generation stays) from "cutoff = 0" (drop everything) — use a sentinel (`nil` for "not found, keep all") instead of `some 0`; drop the meaningless `actor ≥ stack.size` check from `replayEvent` (actor bounds are 1024, per `isValidEvent`); implement the missing seal operation or delete the `sealed` flag.

### K118 — K16. Lean proof-certificate codec (157-byte binary format) (reader E2)
- Sources: `lean-formalization/skclisp/Skclisp/ProofCertificate.lean` (entry 113); `docs/SOULVM_JIT.md` (entry 20, the format's spec source — certificate struct, theorem_id, bitmask, backend, opt level); `docs/assets/skclisp_crypto_wasm.js` (entry 60, the WASM side — read for this section only to confirm the format is not implemented there either: it exports Blake3/Ed25519 stubs, no certificate codec).
- (1) Input/output contracts: in: `serialize(cert)` → ByteArray (documented 157 bytes); `deserialize(data)` → `Option ProofCertificate`; `toBase64String`/`fromBase64String`; `validate_against_bytecode(cert, bytecode)` → Bool; `verify_proof_hash`/`verify_signature` → Bool.
- (2) Mathematical definition: layout [0:4] theorem_id u32 LE, [4:36] proof_hash 32B, [36:40] theorems_covered u32 LE, [40:44] machine_state_invariants u32 LE, [44:60] backend string 16B null-padded, [60:61] opt level u8, [61:125] signature 64B, [125:157] public key 32B. `isValid` = hash 32B ∧ sig 64B ∧ key 32B ∧ covered ≠ 0 ∧ backend ∈ {"x86_64","aarch64"} ∧ opt ≤ 2. Coverage query: `(theorems_covered & bit) ≠ 0`.
- (3) Preconditions/postconditions: pre: certificate fields satisfy `isValid`; post: `serialize`∘`deserialize` = identity (intended). Post (actual): `serialize` returns 157 zero bytes; `deserialize` returns none; `toBase64String` returns ""; `verify_signature` returns true unconditionally — no postcondition holds except the size check in `deserialize` (which rejects non-157-byte input, correctly, before returning none anyway).
- (4) Mutation/side effects: none (pure functions; the `by` blocks are tactic proofs of `rfl`-style equalities, not effects).
- (5) Numerical representation: UInt32/UInt8 fields; bitmask over theorem ids 0x0001–0x000B (T07 missing from the id table); backend is a String, not an enum.
- (6) Overflow/precision: backend string longer than 16 bytes has no specified truncation in the (unwritten) serializer; opt level > 2 is rejected by `isValid` but nothing enforces it at construction (the struct can hold any UInt8).
- (7) Memory ownership/layout: 157-byte flat layout, little-endian u32s (note: the dump format in K13 claims big-endian — the two formats disagree on endianness); `ByteArray` is Lean's immutable byte array.
- (8) Dependencies and call sites: depends on `Skclisp.Equivalence` (for `EquivalenceCertificate`, whose fields it references incorrectly — entry 113 defect (5)); no callers in the Lean tree (orphaned from the build, entry 107); the WASM bridge and the JIT docs describe the same struct but no implementation exists in scope.
- (9) Error handling: `deserialize`/`fromBase64String` return `none` on any input (including valid input); `verify_signature` never fails; `validate_against_bytecode` ignores its `bytecode` argument entirely (check 2 is the literal `true`).
- (10) Termination: trivially terminating (constant-size operations).
- (11) Complexity: O(1) (fixed 157 bytes).
- (12) Existing verification evidence: none — the file is placeholders; SOULVM_JIT.md (entry 20) specifies the format but no implementation or test exists in scope.
- (13) Janet integration strategy: implement the codec for real in Janet as the WORM/JIT envelope: a Janet buffer of 157 bytes with explicit little-endian u32 writes/reads, 16-byte null-padded backend, and length checks on every field; verify the signature with a real Ed25519 binding (never return true unconditionally); implement `validate_against_bytecode` by actually scanning the bytecode's opcodes against the covered-theorem bitmask (requires a per-opcode → theorem-bit table, to be defined from the T01–T11 statements); keep the theorem-id table but add T07 (missing) or document its absence.

### K119 — K17. PL/I primitive-type validators + invariant checkers + tests (reader E2)
- Sources: `pli-formalization/src/M01_PrimitiveTypes.pli` (entry 122); `pli-formalization/checkers/CHECK01_Invariants.pli` (entry 121); `pli-formalization/tests/T01_PrimitiveTypes_Tests.pli` (entry 123).
- (1) Input/output contracts: in: validators take a FIXED BIN(31) id / FIXED BIN(31) generation pair / FIXED BIN(8) kind code; out: BIT(1) (1 = valid). Checkers take no arguments → BIT(1). Tests take no arguments → BIT(1). Runner `run_all_primitive_type_tests` → BIT(1) (AND of 25 tests); `run_all_invariant_checks` → BIT(1) (AND of 17 checkers).
- (2) Mathematical definition: `validate_object_id` = 0 < id ≤ 2147483647; `validate_generation` = prev < cur ≤ 2147483647; `is_primitive_kind` = 1 ≤ k ≤ 7; `is_composite_kind` = 8 ≤ k ≤ 16; the other nine validators are `lo ≤ x ≤ hi` range checks over the enum tables (opcode 1–30, step-result 1–5, mutation-target 1–5, mutation-op 1–11, capability 1–8, policy 1–4, exec-status 1–4, validation-status 0–7). `check_primitive_types_invariants` runs 7 boundary assertions. Checkers I01/I06/I12 call the validators at boundary values; the other 14 return '1'B unconditionally.
- (3) Preconditions/postconditions: pre: inputs are in the declared FIXED BIN ranges; post: BIT(1) reflects the range test. The `MAX_OBJECT_ID + 1` cases (entries 122–123) violate the precondition (signed 31-bit overflow) — the "overflow rejected" test is not a valid PL/I expression of that intent.
- (4) Mutation/side effects: validators are pure; `init_primitive_types` sets one module-state flag; checkers/tests mutate their global state structs (`InvariantCheckState`, `T01_TestState` counters + `last_error`/`last_failure` strings).
- (5) Numerical representation: FIXED BIN(31) (signed 31-bit, max 2147483647) for ids/generations; FIXED BIN(8) for kind codes; BIT(8) discriminator values in the ValueKind struct; FLOAT(18)/FLOAT(126) declared but never used by any procedure.
- (6) Overflow/precision: FIXED BIN(31) arithmetic overflow on `MAX_OBJECT_ID + 1` (SIZE condition); no other arithmetic is performed (comparisons only). The 18 ValueKind discriminators occupy 1..17 + 255, leaving 18..254 unclassified (neither primitive nor composite).
- (7) Memory ownership/layout: module-level `DCL 1 …` structs (static storage); no allocation; no pointers.
- (8) Dependencies and call sites: checkers/tests depend on M01 procedures and constants with no include mechanism (unresolved in-file, entries 121/123); the "owning modules" M02/M05/M06/M08/M09/M11/M12/M14/M15/M17/M18 do not exist; no driver program calls the runners (no `main` procedure in any of the three files).
- (9) Error handling: none — validators return '0'B; checkers record `last_failure` strings; there is no signalling, no ON-unit, no return-code convention beyond BIT(1).
- (10) Termination: all procedures are straight-line (no loops except the test runner's sequential calls); always terminate.
- (11) Complexity: O(1) per validator/checker/test; O(25) for the test runner; O(17) for the checker runner.
- (12) Existing verification evidence: none — "SYNTAX VALID (compilation deferred)" (entries 118–120); no PL/I compiler was run here either, and the files have the structural issues noted in entries 121–123 (missing module-open labels, unresolved cross-file references, the FIXED BIN(31) overflow). The claimed counts (23 tests, 20 checkers, 26 procedures) are wrong (25 tests, 17 checkers, 14 + 18 + 26 = 58 procedures total across the three files by label count: M01 14, CHECK01 18, T01 26).
- (13) Janet integration strategy: port the enum tables as Janet keyword→integer tables (one table per enumeration, shared by validators, checkers, and tests — the three .pli files each re-declare the same ranges; a single source of truth fixes the drift); port each validator as a Janet predicate function over integers; port the 25 tests as Janet `assert` cases (including the boundary cases, with the overflow case expressed as "id > max" rather than `max + 1`); port I01/I06/I12 checkers as real checks and the 14 deferred checkers as explicitly-skipped stubs that return `:deferred` (never `:pass`) so the aggregate runner cannot report a false pass; drop the global mutable state structs in favour of a test-runner that returns a result table.

### K120 — K18. Clojure → EmojiScript compiler (reader E2)
- Sources: `docs/js/clojure-to-emojiscript.mjs` (entry 68, read for this section); `bin/clojure-to-bytecode.mjs` (entry 26, read for this section — a near-duplicate with a `verbose` flag); `docs/js/lisp-to-vm.mjs` (entry 74, the reverse direction's lookup table, read for this section); `docs/EMOJISCRIPT.md` (entry 10, the opcode spec).
- (1) Input/output contracts: in: a `.clj` source string (bin CLI) or a string passed to `ClojureCompiler.compile` (docs). Out: EmojiScript bytecode — an array of `{op, value?}` instruction objects (15 opcodes: PUSH, ADD, SUB, MUL, DIV, AND, OR, XOR, JUMP, JIF, RET, CAP, CALL, ALLOC, LOAD, STORE) plus counts (bytecode/constant/symbol); the bin CLI writes a `.emojis` file.
- (2) Mathematical definition: `ClojureParser` is a recursive-descent S-expr parser (parseForm/parseList/parseVector/parseMap/parseQuote/parseString/parseKeyword/parseNumber/parseSymbol, `skipWhitespaceAndComments` handling `;` comments); `ClojureToEmojiScript.compile` walks the parsed form: literals → PUSH; symbols → lookup (locals, then globals, else PUSH symbol); lists → special forms (`def`, `fn`, `if`, `let`, `do`, `quote`, arithmetic/comparison/logical operators) or a CALL sequence (compile callee + args, emit CALL); vectors/maps compile element-wise. Labels are generated by `genLabel` (monotonic counter).
- (3) Preconditions/postconditions: pre: input is syntactically valid Clojure (balanced parens, valid tokens); post: output is a flat instruction list whose execution (K19's SoulVM, which only implements 9 of the 15 opcodes) is defined only for the arithmetic subset. No postcondition that compilation preserves semantics (no tests in scope exercise it end-to-end).
- (4) Mutation/side effects: the compiler holds mutable state (label counter, constant table, symbol table) per `compile` call; the bin CLI reads a file and writes a file; the docs version is a library (no I/O).
- (5) Numerical representation: numbers parsed by `parseNumber` (JS `Number` — doubles; integer vs float is not distinguished); PUSH operands are raw JS values.
- (6) Overflow/precision: double arithmetic at runtime (K19); compile time has no arithmetic except the label counter.
- (7) Memory ownership/layout: the AST is a fresh nested JS array per parse; the constant table is a Map; output is a fresh instruction array.
- (8) Dependencies and call sites: the two copies are independent (bin vs docs) with no shared module; called by `package.json` scripts `compile:clojure/verbose/gov/sealed` (entry 117 — gov/sealed flags unimplemented) and by the browser bundle (docs version); `lisp-to-vm.mjs` is a separate, unrelated lookup-table converter (12 hardcoded forms → fixed bytecode strings, e.g. `'+'` → `PUSH ADD PRINT HALT` with operand pushes prepended; unknown forms → `PUSH 0xFF PRINT HALT`) — it is not a compiler, it is a demo mapping.
- (9) Error handling: the parser throws on unbalanced input (unmatched `)`/EOF); `compile` on an unknown special form falls through to generic CALL emission; division by zero is a runtime concern (K19), not a compile-time one. No source-location tracking (errors carry no line/column).
- (10) Termination: parsing and compilation recurse on strictly smaller forms; terminate on finite input.
- (11) Complexity: O(n) parse, O(n) compile, n = token count; output size is O(n) instructions.
- (12) Existing verification evidence: none in scope — no test file exercises either copy; `docs/js/lisp-to-vm.mjs`'s `steps` counts are hardcoded literals (e.g. `'boot': steps 4` for a 4-token bytecode string) that were not verified against execution.
- (13) Janet integration strategy: one Janet compiler (delete the duplicate): a Janet recursive-descent S-expr parser producing Janet data, then a compiler walk emitting Janet instruction tables `{:op :push :value …}`; keep the 15-opcode set from EMOJISCRIPT.md as the canonical table; make the label counter a parameter (not module state) so compilation is re-entrant; add source spans to instructions for error reporting; the runtime is K19 — the compiler must not emit opcodes the runtime cannot execute (or the runtime must implement all 15; decide explicitly and record it).

### K121 — K19. SoulVM / sovereign-runtime evaluator (JS Lisp + EmojiScript execution) (reader E2)
- Sources: `docs/js/sovereign-runtime.mjs` (entry 77, read for this section: `parseLisp/tokenizeLisp/parseTokens/evaluateLisp/evalAst/executeEmojiScript/parseEmojiScript/SoulVM/blake3Hash/ed25519Verify`); `docs/js/sexpr-parser.mjs` (entry 76); `docs/js/lisp-expand.mjs` (entry 71); `docs/js/lisp-patterns.mjs` (entry 73); `docs/js/lisp-machine-legacy.mjs` (entry 72); `docs/js/fontana-decoder.mjs` + `fontana-ffi-sim.mjs` (entries 69–70); `docs/js/onnx-bridge.mjs` (entry 75, see K20).
- (1) Input/output contracts: `SoulVM.execute(bytecode)` in: an array of `{op, operand}`; out: `{stack, registers:{IP,SP}, instructionCount}` or throws `Unknown opcode`. `evaluateLisp(ast, env)` in: a parsed S-expr + env object; out: a JS value. `executeEmojiScript(source)` parses emoji source then runs SoulVM. `parseLisp`/`tokenizeLisp`/`parseTokens` implement a second S-expr parser (independent of entry 76's `SExprParser`).
- (2) Mathematical definition: SoulVM is a stack machine over 9 implemented opcodes: PUSH, ADD, SUB, MUL, DIV (`Math.floor(a/b)`), AND, OR, XOR, RET. JUMP/JIF/CAP/CALL/ALLOC/LOAD are NOT implemented — `execute` throws `Unknown opcode` on them (entry 77's defect, confirmed by reading the switch: only the 9 cases + default-throw exist). `evaluateLisp` handles literals, symbols (env lookup), and lists for `quote/if/defn/fn/let` + arithmetic/comparison + function application via JS functions in env. `lisp-expand` is a fixed rewrite table (e.g. `'(export snapshot)'` → `'(export-snapshot)'`); `lisp-patterns` is a fixed pattern table; `fontana-decoder` maps 12 Lisp forms to `{lisp, vm, bytes}` triples (e.g. export → EXPORT_DATA → 0xDB); `fontana-ffi-sim` is a stub FFI simulator (read: 43 lines, returns canned responses, no real FFI).
- (3) Preconditions/postconditions: pre: bytecode is a non-empty array of `{op}` objects; the stack has ≥2 elements for binary ops (no check — `pop()` on an empty stack yields `undefined`, and `undefined + undefined` is NaN, silently). Post: RET returns the current stack; falling off the end returns the stack as well; IP ends at `bytecode.length`. No postcondition on SP (never updated — `registers.SP` stays 0 always).
- (4) Mutation/side effects: SoulVM mutates `this.stack`, `this.registers`, `this.instructionCount` per execution (state is NOT reset between `execute` calls except IP — the stack persists across calls on the same instance, so a second `execute` sees the first call's leftovers); `memory` (Uint32Array(1024)) is allocated but never read or written by any opcode.
- (5) Numerical representation: JS doubles on the stack; DIV is `Math.floor(a/b)` (floor, not truncate — differs for negatives); bitwise ops coerce to int32; no overflow checks.
- (6) Overflow/precision: ADD/SUB/MUL are double ops (precision loss past 2^53, no error); DIV by zero yields `Math.floor(x/0)` = ±Infinity (or NaN for 0/0) — no trap; the EmojiScript spec (entry 10) says Div "raises on /0" — the implementation does not.
- (7) Memory ownership/layout: stack is a JS array (unbounded — no 256 cap); memory is a fixed 1024×u32 array, unused; registers are a plain object.
- (8) Dependencies and call sites: `sovereign-runtime.mjs` imports `../wasm/skclisp_crypto_wasm.js` — the glue file is at `docs/assets/`, so the import path is wrong (entry 77); `blake3Hash`/`ed25519Verify` delegate to `wasmModule.blake3_hash`/`ed25519_verify_wasm` behind a `wasmReady` flag and return `{error: true, code: 'NOT_READY'}` when the WASM is not loaded. `lisp-to-vm.mjs` (K18) depends on `SExprParser` (entry 76). The HTML consoles (entries 80, 83, 85) are the callers.
- (9) Error handling: unknown opcode throws (kills the run, no trap value); stack underflow is silent NaN propagation; `parseEmojiScript` throws on malformed emoji source; `evaluateLisp` throws on unbound symbols (message text not recorded here — the function was read; it uses a plain `throw new Error` for unknown forms).
- (10) Termination: `execute` terminates (IP strictly increases; no jump opcodes exist, so no loops are possible); `evaluateLisp` recursion depth = AST depth (host-stack recursion — the "no host stack" rule from the spec is violated here, as it is in every JS evaluator in scope).
- (11) Complexity: O(instructions) per `execute`; O(AST size) per `evaluateLisp`.
- (12) Existing verification evidence: none — no tests in scope; the HTML REPLs hardcode results (entry 80: result 42); the WASM glue it imports is the wrong path.
- (13) Janet integration strategy: port SoulVM as a Janet stack machine with the FULL 15-opcode set (implement JUMP/JIF/CAP/CALL/ALLOC/LOAD/STORE — the missing six — with explicit semantics taken from K10's `exec-*` family where they overlap, e.g. JUMP = pc assignment with bounds check, CALL = frame push, ALLOC/LOAD/STORE = heap access against the K14 bounds); make `execute` take an explicit state value and return a new state (no persistent instance stack, no SP-that-never-moves — either implement SP or drop it); trap instead of throwing on unknown opcode and on stack underflow (return a `{:trap …}` value in the K10 style); implement DIV as checked division (trap on zero, matching the spec) with documented floor-vs-truncate semantics; wire the crypto calls to Janet's real Blake3/Ed25519 bindings instead of a WASM glue path.

### K122 — K20. ONNX embedding bridge (tokenize → mean-pool → cosine search) (reader E2)
- Sources: `docs/js/onnx-bridge.mjs` (entry 75, read for this section).
- (1) Input/output contracts: in: text strings (+ an ONNX model path, loaded via `onnxruntime-node` when available). Out: embedding vectors (Float32Array, dimension = model hidden size, typically 384) and ranked search results `{score, text, index}`.
- (2) Mathematical definition: `tokenize(text)` — whitespace/punctuation split with a fixed vocabulary lookup (unknown tokens → UNK id); `meanPool(hiddenState)` — arithmetic mean over the sequence dimension (mask-aware: padding positions excluded); `cosineSimilarity(a, b)` = (a·b)/(‖a‖‖b‖); `fallbackEmbedding(text)` — deterministic hash-based pseudo-embedding used when no model is loaded: `hashCode(str)` (a 32-bit FNV-style/Jenkins hash — read: it iterates chars with `hash = (hash * 31 + code) | 0`-style mixing) seeds a PRNG that fills the vector, then normalises it; `generateEmbedding(text)` tries the model, falls back to `fallbackEmbedding`; `semanticSearch(query, docs)` embeds the query and ranks docs by cosine similarity.
- (3) Preconditions/postconditions: pre: text is a string; the model file exists if the model path is used. Post: returned vectors are unit-normalised (both the model path — via explicit normalisation after mean-pool — and the fallback path); cosine scores are in [−1, 1]; search results are sorted descending by score. The fallback embedding is deterministic for a given text (same hash → same vector).
- (4) Mutation/side effects: loads the ONNX session lazily and caches it on the module instance (`ONNXBridge` class holds the session); no mutation of inputs.
- (5) Numerical representation: Float32Array embeddings; token ids are integers; cosine uses double accumulation (JS numbers) over float32 inputs.
- (6) Overflow/precision: `hashCode` uses 32-bit int overflow (`| 0`) deliberately (wrapping hash); mean-pool divides by the token count (division by zero if the sequence is empty after masking — the code guards by returning a zero vector? Read: `meanPool` divides by `maskSum`; an all-padding input yields maskSum 0 → NaN vector — recorded as a latent defect, not verified by execution); cosine similarity divides by the product of norms — a zero vector yields NaN (the fallback path normalises, so its norm is 1; the model path could produce a zero vector only for empty input).
- (7) Memory ownership/layout: embeddings are fresh Float32Arrays per call; the session is cached per `ONNXBridge` instance; no shared buffers.
- (8) Dependencies and call sites: `onnxruntime-node` (entry 117's dependency) + `@huggingface/transformers` (for the tokenizer files); called by `docs/ltms-console.html` (entry 83) and the MCP server (not in scope); `docs/lisp-machine.html` (entry 80) does NOT use it despite importing related modules.
- (9) Error handling: model-load failure falls back to `fallbackEmbedding` silently (no error surfaced to the caller — search results are then hash-based, not semantic, with no indication in the return value); empty-text input is not rejected.
- (10) Termination: always (tokenizer is linear; inference is bounded by model size and sequence length; no loops over data).
- (11) Complexity: tokenize O(chars); inference O(sequence × hidden²) per model; mean-pool O(seq × hidden); search O(docs × hidden) + O(docs log docs) sort.
- (12) Existing verification evidence: none in scope — no tests; the LTMS console imports it from the wrong path (`./onnx-bridge.mjs` instead of `./js/onnx-bridge.mjs`, entry 83), so the browser path is broken.
- (13) Janet integration strategy: this kernel is OUT of the Janet translation's core (it needs an ONNX runtime, which Janet does not have). Strategy: keep embeddings out of Janet — expose them as a service boundary: Janet calls out to the existing JS/ONNX process over a defined interface (text in, vector out), or replace semantic search with a Janet-native fallback (the `hashCode`-seeded deterministic embedding ports trivially to Janet and is sufficient for tests/demos, but must be labelled non-semantic). If the fallback is ported, keep the same hash function and normalisation so vectors match the JS fallback exactly; fix the empty-input NaN (return the zero vector or an explicit error, documented).

### K123 — K21. Coq formal kernels (step / dump / mutation / theorems) (reader E2)
- Sources: all 27 `.v` files under `coq/` (entries 30–55, read for this section — the full list: CapabilityModel, Kinds, Dump/Bytes, Canonical, Decode, Encode, Format, RoundTrip, Validate, Machine/Execution, ExecutionDriver, Instruction, Instructions, State, StepFunction, StepRelation, Mutation/Event, Journal, Operations, Replay, Rollback, Validation, Proofs/Preservation, Theorems, World/ObjectKinds, World).
- (1) Input/output contracts: the Coq files define types (`MachineState`, `Instruction` ×3 incompatible versions, `StepResult`, `mutation_event`, `dump_header`, `world`), predicates (`well_formed_state`, `capability_boundary_preserved`, `mutation_gate_passed`, `is_canonical_world`), and theorems T01–T20 (entries 39–55, 53). There is no executable kernel: no `Compute`, no extraction, no `Definition` that computes a step over instructions.
- (2) Mathematical definition: the intended semantics is the same as K10–K13 (explicit machine, fuel-bounded execution, 8-point mutation gate, canonical dump, replay/rollback). The actual definitions are degenerate: `step_fn` advances pc by 1 and never reads instructions (entry 44); `run_fuel` advances pc by 1 and halts at pc ≥ 1000 (entry 39); `well_formed_state` is `True` in every branch (entry 43); `capability_boundary_preserved` is `True` for every policy (entry 30); `canonicalization_rule_2/3/4/5/10` are `x = x`; rules 6/7/9 are `True` (entry 33); `DigestVerification` is `True` (entry 37); `failed_mutation_atomic := True` (entry 46).
- (3) Preconditions/postconditions: the theorems' statements are mostly well-formed (e.g. `validation_complete`, `replay_correctness`, `journal_completeness`) but their proofs reference undefined constants (`canonical_world_bytes`, `encode_u32_le`, `decode_u32_le`, `bytes`, `dump_record`, `step`, `journal_length`, `journal_get`, `replay_mutations`, `mutation_gate_valid`, `all_validations_pass`, `validate_magic`, …) or use non-Coq tactics (`simp`, `cases`) or `omega` on boolean goals — so the stated postconditions are unproven as written. `Theorems.v` (entry 53) additionally contains 4 `Axiom`s + 3 `Parameter`s (including `Parameter step` with a different type than the `step` used in `StepRelation.v`), contradicting the repo's "0 axioms / 0 Admitted" claims (entries 19, 5 — the CI gate greps for Admitted/admit/Abort/sorry but NOT for Axiom/Parameter).
- (4) Mutation/side effects: none (pure Gallina definitions; no extraction configured in `_CoqProject`, entry 56 — the 18 files listed there exclude 9 of the 27 `.v` files, including the duplicates `Instruction.v`, `Instructions.v`, `CapabilityModel.v`, `Format.v`, `Operations.v`).
- (5) Numerical representation: `nat` for ids/pc/generations; `Z` for integer values in `Encode.v` (via `Z.to_nat` — lossy for negatives, since `Z.to_nat` of a negative is 0); `string` for digests (never computed); `list` for stacks/journals.
- (6) Overflow/precision: `nat` is unbounded (no overflow); `encode_u32_le` (undefined) is the intended 32-bit encoder; `Z.to_nat` truncation is the only precision hazard, in an undefined function.
- (7) Memory ownership/layout: N/A (proof terms; no runtime layout). The three incompatible `Instruction` types (bare 30-ctor enum ×2, payload-carrying 31-ctor inductive in `State.v`) mean no single file can talk about "the" instruction set.
- (8) Dependencies and call sites: `_CoqProject` (entry 56) lists 18 files; the CI workflow (entry 5) compiles exactly those; nothing outside Coq depends on these files (the Lean files mirror them informally, the Lisp runtime does not import them).
- (9) Error handling: N/A (no execution); the `RestoreResult` inductive (`RestoreOk | RestoreErr string`) in `Decode.v` is the error type, but `restore_world` discards everything except the generation.
- (10) Termination: `run_fuel` is fuel-bounded by construction (structural recursion on fuel); `step_fn` is a total function (by case analysis, not recursion).
- (11) Complexity: N/A for the proofs; `run_fuel` is O(fuel); `encode_machine_state` is O(1) (fixed fields).
- (12) Existing verification evidence: none that holds — the files do not compile as a set (undefined names, wrong tactics, duplicate definitions across files, the Axiom/Parameter block). The `ROCQ_KERNEL_VERIFICATION_LOG.md` (entry 19) claims "22 Coq files" (actual 27) and "3 intentional axioms" (actual 4 Axioms + 3 Parameters); its own status is "WRITTEN_NOT_KERNEL_VERIFIED".
- (13) Janet integration strategy: RETAINED, not translated. The Coq files are verification evidence (or, as written, evidence of intent). The Janet strategy is: (a) do not port the Coq proofs to Janet — Janet is not a proof assistant; (b) use the Coq theorem STATEMENTS (T01–T20, from `MASTER_BUILD_SPEC.md` entry 13 and `Theorems.v`) as the acceptance-test list for the Janet kernels K10–K13 (e.g. T01 determinism → run the same program twice, compare; T08 journal completeness → assert every generation advance has a journal entry; T20 bounded execution → assert fuel exhaustion is reported); (c) if the Coq formalisation is ever repaired, repair it in Coq (define the missing functions, remove the Axioms, unify the three Instruction types, fix the tactics) — that work is out of scope for the Janet translation.

### K124 — K22. Remaining runtime kernels in scope (WASM crypto glue, demo driver, fontana tables) (reader E2)
- Sources: `docs/assets/skclisp_crypto_wasm.js` (entry 60, read for this section); `demo-self-modifying-lisp.mjs` (entry 57, read for this section — `blake3`/`sleep`/`print`/`banner`/`isVar`/`walk`/`unify`/`fillHole`/`z3Check`/`evalLisp`/`genLean4Cert` + driver); `docs/js/fontana-decoder.mjs` + `fontana-ffi-sim.mjs` (entries 69–70); `docs/js/lisp-machine-legacy.mjs` (entry 72, 64 lines, read); `docs/js/sexpr-parser.mjs` (entry 76); `bin/clojure-to-bytecode.mjs` (entry 26, duplicate of K18).
- (1) Input/output contracts: `skclisp_crypto_wasm.js` — the Emscripten/wasm-pack glue for `skclisp_crypto_wasm_bg.wasm` (entry 61): exports `blake3_hash(bytes) → Uint8Array(32)` and `ed25519_verify_wasm(msg, sig, pk) → {valid, error_code}` (per the call sites in entry 77 and `NATIVE_BINDING.md` entry 14 — the glue itself was read: it is the standard wasm-bindgen output with those two exports). Demo driver: no inputs (hardcoded partial program + examples) → coloured terminal output + a Lean cert string + a WORM seal (SHA-256, function named `blake3` — same mislabelling as K6). `sexpr-parser.mjs` — `SExprParser.parse(text)` → nested JS arrays/atoms or null. `fontana-decoder` — a 12-entry static table (form → {lisp, vm, bytes}); `fontana-ffi-sim` — canned FFI responses. `lisp-machine-legacy.mjs` — a 64-line legacy evaluator (same shape as K19's `evaluateLisp`, retained for the terminal console).
- (2) Mathematical definition: the WASM crypto functions are the real primitives (BLAKE3-256, Ed25519 verify) — unlike every JS "blake3" in scope, which is SHA-256/SHA3-256 (K6, K7, demo). The demo's `fillHole` tries 3 hardcoded candidates (the first two are IDENTICAL — a copy-paste duplicate, so the "3 candidates" are really 2) and unifies each against the partial program with `?fn` pre-bound to "append". `genLean4Cert` is a string template (same family as K6). `sexpr-parser` is a third independent S-expr parser in scope (alongside K1's three and K19's `parseLisp` — five parsers total for the same language).
- (3) Preconditions/postconditions: WASM glue pre: the `.wasm` binary (entry 61) is present and instantiated; post: hashes/verifications match the WASM implementations. Demo pre: none; post: prints the synthesis trace and exits 0 (it never fails — `z3Check` errors are printed, not acted on, in the driver path as read). `SExprParser.parse` pre: balanced parens; post: nested arrays or null on failure.
- (4) Mutation/side effects: WASM glue allocates in WASM linear memory per call (the glue manages it); the demo prints to stdout with ANSI colours and sleeps between characters (`print` awaits 30ms/char — the demo takes minutes of wall-clock for its full output); `sexpr-parser` is pure.
- (5) Numerical representation: WASM side is bytes (u8 arrays); the demo's `evalLisp` works on JS arrays/numbers (doubles).
- (6) Overflow/precision: WASM BLAKE3/Ed25519 are exact; the demo's hash is SHA-256 (exact, mislabelled).
- (7) Memory ownership/layout: WASM linear memory (managed by the glue's `__wbindgen_malloc`/`free`); JS side holds Uint8Arrays.
- (8) Dependencies and call sites: the glue is imported (at the wrong path) by `sovereign-runtime.mjs` (K19); the demo is standalone; `sexpr-parser` is used by `lisp-to-vm.mjs` (K18) and the terminal console (entry 79).
- (9) Error handling: the glue throws on WASM traps; the demo has no error path (its `z3Check` returns `{valid, errors}` but the driver does not branch on `valid` — read the driver section: it prints the result and continues to cert generation regardless); `SExprParser.parse` returns null on malformed input.
- (10) Termination: the glue calls terminate (bounded crypto); the demo terminates (fixed candidates, fixed examples, `sleep`-paced printing); the parser terminates on finite input.
- (11) Complexity: BLAKE3 O(n) bytes, Ed25519 verify O(1) signatures; demo O(candidates × examples × eval cost); parser O(n).
- (12) Existing verification evidence: the WASM binary (entry 61) was inspected by magic bytes only (not executed, not disassembled); `NATIVE_BINDING.md` (entry 14) states the NASM digest verifiers are stubs that "assume match/valid" — the WASM path is the only real crypto in scope, and it is unreachable from the runtime due to the wrong import path (K19). No tests cover the demo, the parser, or the fontana tables.
- (13) Janet integration strategy: (a) crypto — bind Janet directly to real BLAKE3 + Ed25519 (Janet has `crypto` modules / FFI options); delete all five JS "blake3" aliases (SHA-256, SHA3-256) and the stub NASM verifiers from the trust path; fix the import-path class of bug by having a single crypto module with one name per primitive. (b) demo driver — port `fillHole`/`z3Check`/`evalLisp` as a Janet demo script over the K2/K5 kernels (deduplicate the candidate list; branch on `z3Check.valid` instead of printing past it). (c) parsers — collapse the five S-expr parsers (K1 ×3, K19's `parseLisp`, `SExprParser`) into the single K1 Janet parser. (d) fontana tables — port as Janet data tables (form → vm opcode → byte), no code. (e) legacy evaluator — delete (K19 supersedes it).

## 3. CROSS-CUTTING NOTES (for the parent agent)

- Count check: 47 files in `reader-e2.tsv` → entries 89–135 = 47 entries. Verified: 47/47 read; 0 blocked. (Package-lock.json was read partially — head + structural grep — as noted in entry 116; everything else was read in full.)
- Duplication map (for consolidation): unification core ×4 (K2: fixed/synthesis/refine/demo, plus the .dsl/kernel alist variants); SGML parsers ×3 (K1); S-expr parsers ×5 total (K1 ×3 + K19 parseLisp + SExprParser); Clojure→EmojiScript compilers ×2 (K18); "blake3" aliases ×5 (SHA-256 in demo-self-modifying-lisp.mjs, SHA3-256 in refine-eval-append.mjs + dsssl-synthesis.mjs + dsssl-synthesis-fixed.mjs, SHA-256 in dsssl-kernel.mjs's seal is correctly labelled SHA-256); opcode enumerations ×5 (Coq bare ×2, Coq payload, Lean Machine Instruction, Lean PrimitiveTypes Opcode, PL/I OpcodeValue — plus the Lisp instruction-opcode type and the EmojiScript 15); instruction-count claims disagree (30 in Coq/Lisp/PL/I, 20 in Lean Machine, 30 in Lean PrimitiveTypes with different members, 15 in EmojiScript).
- The single most load-bearing defect for any Janet port: the Lisp runtime's shallow-copy aliasing (K11 defect (7), K10 defect (4)) — a Janet port using persistent tables fixes this by construction, but any port that mimics `copy-structure` with a shallow copy reintroduces it.
- The single most load-bearing defect for the formal story: the Coq layer (K21) does not compile as a set and its theorems rest on 4 Axioms + 3 Parameters; the Lean layer (K14–K16) has `&&`-over-Prop, undefined names (`generation_eq`, `T01_verified`/`T04_verified`), and placeholder bodies (zero-filled serialize, unconditional `verify_signature`). Neither layer currently verifies the runtime kernels K10–K13.
- No file in the 47 was unreadable; no execution was performed anywhere in this audit.

## Appendix — additive kernels (AK1–AK23)

Kernels in the 56 additive files (the OLSL engine and its supporting code). These are not original-repo kernels and are not counted in the 124 above.

### AK1 — 2.1 CRT oracle, native i64 — `olsl/crt.ts`
1. Input: `a, b: i64`, `moduli: Array<i64>`; output: `crtCheck -> bool`,
   `crtReconstruct -> i64`, `directMod -> i64`, `factor -> Array<i64>`.
   Constants: `ZM02_A=123456789`, `ZM02_B=987654321`,
   `M=948892238557`, `EXPECTED=1111111110`, `MODULI=[977,983,991,997]`.
2. CRT: for pairwise-coprime `m_i`, `x = sum_i r_i * (M/m_i) *
   inv((M/m_i) mod m_i) mod M` with `r_i = (a+b) mod m_i`, `M = prod m_i`;
   `x` is the unique residue class mod M. `gcd`/`egcd` are the Euclidean /
   extended Euclidean algorithms; `modInv` is `egcd` + normalization;
   `factor` is trial division returning prime factors in order.
3. Pre: moduli positive (checked in `crtCheck`); pairwise coprime
   (checked; `crtCheck` returns false otherwise). Post: `crtCheck`
   true iff reconstruction equals `(a+b) mod M`; `crtReconstruct`
   returns a value in `[0, M)`.
4. Pure functions except: checked ops set the module-global `lastError`
   (from `lisp.ts`); `crtReconstruct` sets error "crt: no modular
   inverse" and returns -1 when an inverse is missing.
5. Signed 64-bit integers throughout; no floats.
6. Every multiply/add/sub/div/neg goes through `checkedAdd/Sub/Mul/Div/
   Neg` (see §2.5); overflow sets `lastError` and yields 0, which
   propagates as a wrong-but-flagged result (callers must check
   `lastError`; `crtCheck`'s zero-modulus path does check it).
   Per-step mod-M reduction keeps the accumulator below M, so the raw
   CRT sum (which can exceed i64) is never formed.
7. Caller-allocated `Array<i64>` residues/moduli; `egcd` allocates a
   fresh 3-element `StaticArray<i64>` per recursion level; no manual
   memory management (AS GC / stub bump allocator).
8. Depends on `lisp.ts` checked arithmetic + `setError`/`lastError`.
   Call sites: `engine.ts` `modeVerify` (factor, pairwiseCoprime,
   product, residues, crtReconstruct, directMod, crtCheck), `modeRun`.
9. Zero/negative modulus -> `setError` + false (crtCheck) or -1
   (crtReconstruct on missing inverse); non-coprime -> false, no error
   set (silent false). `modInv` returns -1 for no inverse.
10. `gcd`/`egcd` terminate by the Euclidean remainder descent;
    `factor` terminates when `d*d > x`; `crtReconstruct` iterates the
    modulus list once.
11. `crtCheck`/`crtReconstruct`: O(k^2) gcd/egcd work for k moduli
    (k=4 here); `factor`: O(sqrt(n)) trial division; `pairwiseCoprime`:
    O(k^2) gcds.
12. `engine.ts` modeVerify checks: M factors into 977 983 991 997,
    pairwise coprime, product == M, reconstruction == 1111111110,
    direct mod == 1111111110, crt-check true; `verify.clj`/`integrate.clj`
    assert the same result 1111111110 end-to-end. Claimed green; not
    re-executed by this reader.
13. Janet strategy: port as pure functions over Janet's integers with an
    explicit checked-arithmetic layer (Janet integers are doubles by
    default — the port must use exact 64-bit integer arithmetic, e.g.
    via `math` integer ops or a bignum/integer library, preserving the
    checked-overflow error model and the per-step mod-M reduction);
    keep the same function boundaries (`mod-pos`, `gcd`, `egcd`,
    `mod-inv`, `crt-reconstruct`, `crt-check`, `factor`, `direct-mod`)
    so the verify harness maps 1:1.

### AK2 — 2.2 CRT oracle, Lisp — `olsl/oracle.lisp`
1. Input: Lisp values (integers, lists); output: booleans / integers /
   lists. Functions: `mod`, `mod-pos`, `gcd`, `egcd`, `mod-inv`,
   `product`, `map-mod-add`, `crt-sum`, `crt-reconstruct`,
   `pairwise-coprime?`, `crt-check`, `oracle-verify`, `zeta-gamma-matches?`;
   data `zm-02-invariant`.
2. Same CRT mathematics as §2.1, expressed recursively: `crt-sum`
   accumulates `mod(acc + mod(r_i*(M/m_i)*inv mod M) mod M` per modulus;
   `egcd` returns `(g x y)` with `a*x + b*y = g`; `mod` is defined via
   truncating division: `a - (a/b)*b`.
3. Pre: moduli are integer lists; `crt-check` requires pairwise
   coprime (else `#f`). Post: `crt-check` `#t` iff reconstruction
   equals `(a+b) mod M`; `mod-inv` returns nil when `gcd != 1`.
4. Pure (no `set!`, no mutation); recursion builds fresh cons cells.
5. i64 only (evaluator has no floats); `mod` uses the evaluator's
   truncating `/` (AssemblyScript i64 division semantics).
6. Overflow: the evaluator's checked arithmetic returns an error Val
   (see §2.5), which propagates as an error value through `ev`; the
   engine's verify suite treats an evidence-sized Lisp CRT error as a
   FINDING, not a failure (see `engine.ts` `lispBattery`). No silent
   wrap. Division by zero is an error Val.
7. Cons-cell allocation per recursion step; no explicit freeing (AS
   bump allocator); recursion depth bounded by the evaluator's 1000
   cap (see §2.4).
8. Depends on `lisp.ts` evaluator + `semantic-ir.lisp` helpers
   (`cadr`, `caddr`, `map`); `oracle-verify` is the VERIFY primitive's
   implementation for known candidates. Call sites: `engine.ts`
   `lispBattery` (29 assertions incl. `(gcd 12 18)`=6, `(mod-inv 3 7)`=5,
   `(egcd 30 12)`=`(6 1 -2)`, `(crt-reconstruct '(0 1 6) '(3 5 7))`=6,
   `(crt-check 2 4 '(3 5 7))` true), `modeRun` (evidence-sized check).
9. Errors are error Vals (`#<error: ...>`); `mod-inv` returns nil for
   no inverse; `oracle-verify` returns `#f` for unknown candidates.
10. Recursion on list length (`product`, `map-mod-add`, `crt-sum`,
    `pairwise-coprime?`) and on Euclidean descent (`gcd`, `egcd`);
    terminates for finite lists and non-negative inputs; negative
    `gcd` inputs: `mod` of negatives follows truncating division, so
    descent still terminates (remainder magnitude decreases).
11. O(k) list recursion per call; `crt-check` O(k^2) gcd work for k
    moduli; `egcd` O(log min(a,b)) steps.
12. `engine.ts` `lispBattery` asserts the small-modulus cases listed
    above; the evidence-sized case is handled by the FINDING branch.
    Claimed green; not re-executed here.
13. Janet strategy: implement the same functions in Janet operating on
    Janet's Lisp-value representation (or directly on Janet values if
    the Janet Lisp evaluator shares the value model); preserve the
    recursive structure, the truncating-`mod` definition, the per-step
    reduction, and the nil/false error conventions; keep the FINDING
    treatment for the evidence-sized overflow case.

### AK3 — 2.3 Lisp reader — `olsl/lisp.ts` (`tokenize`, `Parser`, `parseAll`)
1. Input: source text `string`; output: `Array<Val>` top-level forms;
   error signalled via global `lastError`.
2. Lexing: `;` comments stripped per line (string-aware, backslash
   escapes); tokens are `(`, `)`, `'`, strings (`"..."` with `\x`
   escapes), or maximal non-delimiter runs. Parsing: recursive descent;
   `'` lowers to `(quote <expr>)`; `#t`/`true` -> TRUE, `#f`/`false` ->
   FALSE, `nil`/`null` -> NIL, integer tokens -> `I64.parseInt`, quoted
   strings -> `T_STR`, else symbol.
3. Pre: text is UTF-8/ASCII Lisp source. Post: on success, a proper
   list of forms with `lastError == ""`; on failure, `lastError != ""`
   and a partial/empty form list.
4. `parseAll` calls `clearError()` first (mutates the module-global
   error string); parser state is local (`tokens`, `pos`).
5. Integers are i64; strings are AS strings; no floats, no vectors, no
   dotted pairs (`(a . 1)` parses as a 3-element list).
6. `I64.parseInt` on an out-of-range integer token: behavior is the
   AssemblyScript runtime's (not checked in the reader — no explicit
   overflow guard here; the checked arithmetic applies at evaluation).
7. Token array + cons-cell AST, AS-managed; no manual ownership.
8. Depends on `stripComments`, `isSpace`, `isDelim`, `isIntToken`,
   `mkCons/mkSym/mkStr/mkInt`, `setErr`. Call sites: `parseAll` from
   `loadLispFile`, `runLisp`, `engine.ts` `defparameterDecimals`,
   `quoteRegression`.
9. Errors: "unexpected end of input", "unexpected end of input in
   list", "unexpected ')'" — all via `lastError`; `parseAll` stops at
   the first error and returns the forms parsed so far.
10. Terminates: tokenizer advances at least one char per loop iteration;
    parser consumes at least one token per `parseExpr` call.
11. O(n) in source length for tokenizing; O(tokens) for parsing; AST
    size linear in tokens.
12. `engine.ts` `newChecks` asserts unbalanced parens and stray close
    paren are errors; `quoteRegression` asserts `'x` parses to the same
    tree as `(quote x)` (structural car/cadr check). Claimed green.
13. Janet strategy: port the tokenizer/parser 1:1 (same comment/string
    rules, same quote lowering, same atom classification); preserve the
    global-error-string convention or replace it with an explicit
    error return threaded through the Janet evaluator — but keep the
    observable behavior (partial forms + error message) identical.

### AK4 — 2.4 Lisp evaluator — `olsl/lisp.ts` (`ev`, `evInner`, `applyBuiltin`, `applyFn`)
1. Input: a parsed `Val` expression + an `Env`; output: a `Val`
   (value or `T_ERROR`). `runLisp(code)` takes one-form source text;
   `loadLispFile(text)` loads all top-level forms into `globalEnv`
   and returns the count or -1.
2. Tree-walking evaluation: self-evaluating atoms (nil/bool/int/str/
   builtin/closure); symbols via lexical env chain lookup; special
   forms quote/if/lambda/define/set!/begin/let/cond/and/or; otherwise
   evaluate head and args, then `applyFn` (builtin dispatch or closure
   call with fresh child env). `truthy` = not NIL and not `#f`.
   `define` writes the global env; `set!` walks the chain to the
   defining frame.
3. Pre: expression is a well-formed AST from the reader; builtins
   defined via `defineBuiltins()` (15 builtins + `=` alias for `eq?`).
   Post: result Val; on error, a `T_ERROR` Val (or `lastError` set for
   arithmetic/lookup failures).
4. Mutation: `define`/`set!` mutate env maps; `globalEnv` is process-
   global and accumulates definitions across `loadLispFile` calls;
   `printFn` hook is mutable module state; `evDepth` is a module
   counter incremented/decremented per `ev` call.
5. Values: nil, bool, i64, string, symbol, cons, closure (no floats,
   no vectors). `valEq`: by value for atoms, by identity for cons
   cells (same as the original Rust EQ, per the file comment).
6. Arithmetic via checked ops (§2.5); `+`/`*` fold left from 0/1;
   `-` is unary-negate or binary; `/` is binary truncating division.
   `printVal` on cons lists caps at 10,000 steps.
7. `Val` objects with nullable `car`/`cdr`/`body`/`env`; `Env` is a
   `Map<string, Val>` + parent pointer; closures capture their defining
   env. No explicit freeing.
8. Depends on the reader (§2.3), checked arithmetic (§2.5), `Val`/
   `Env` types. Call sites: `engine.ts` (`lispEq`/`lispBattery`/
   `loadAllLisp`/`modeCompile`/`modeRun`/`modeDot`), `runLisp` from
   `modeCompile` (opcode/type-check queries).
9. Errors are values: unbound symbol, arity mismatch, car/cdr of
   non-cons, wrong arg counts, `set!` of unbound symbol, non-function
   application, non-integer arithmetic operands, "ev recursion depth
   exceeded" (cap 1000, message includes the first 100 chars of the
   printed expression). Every caller propagates error Vals.
10. Termination: `evDepth > 1000` returns an error instead of recursing
    further (runaway evaluation cannot grow memory until the module
    traps); `toArray` errors on improper/circular lists after 10,000
    steps. Note: `ev`'s depth counter is decremented on every return
    path inside `ev` itself, so the cap bounds call depth, not total
    steps.
11. O(size of evaluated tree) per form; closure calls allocate a fresh
    env per call; list operations are O(n) in list length.
12. `engine.ts` `lispBattery` (29 assertions) + `quoteRegression` (11)
    exercise the evaluator end to end, including `length`/`assoc`/
    `nth`/`caddr` from `semantic-ir.lisp`. Claimed green.
13. Janet strategy: implement the evaluator in Janet with the same
    value tags, special forms, builtin set, error-as-value model,
    `define`-to-global and `set!`-walks-chain semantics, and the 1000
    depth cap; Janet's own recursion limit must be considered (the cap
    must fire before Janet's stack limit). Keep `Val`/`Env` as Janet
    data (tables/structs) so the IR and oracle layers port directly.

### AK5 — 2.5 Checked i64 arithmetic — `olsl/lisp.ts` (`checkedAdd/Sub/Mul/Div/Neg`)
1. Input: `i64` operands; output: `i64` result, or 0 with `lastError`
   set on failure.
2. Pre-overflow tests using boundary comparisons against
   `I64.MAX_VALUE`/`I64.MIN_VALUE`: add (sign-aware), sub, mul
   (zero short-circuit; `-1 * MIN` special case; quotient-bound test
   `q = MAX / a`), div (divide-by-zero; `MIN / -1`), neg (`MIN`).
3. Pre: operands are i64. Post: either the exact result with
   `lastError` untouched, or 0 with `lastError` = "i64 overflow:
   add|sub|mul|div|neg" or "division by zero".
4. Mutates the module-global `lastError` string on failure; returns 0
   as the sentinel (callers must check `lastError`).
5. Signed 64-bit two's-complement; no floats.
6. Overflow is never a silent wrap: every arithmetic entry point in
   the evaluator and CRT oracle routes through these functions.
   Note the 0-sentinel hazard: a caller that forgets to check
   `lastError` would silently use 0; the code as read checks it in
   `applyBuiltin` arithmetic branches and in `crtCheck`'s zero-modulus
   test.
7. No allocation; pure functions plus the global error string.
8. Depends on nothing (leaf functions). Call sites: `applyBuiltin`
   (`+ - * /`), `crt.ts` (all CRT arithmetic), `graph.ts`? No —
   `graph.ts` uses f64 only. `engine.ts` `newChecks` exercises them.
9. Failure = `lastError` set + 0 returned; callers convert to error
   Vals via `mkError(lastError)`.
10. Terminates unconditionally (straight-line comparisons).
11. O(1).
12. `engine.ts` `newChecks` asserts max+1, max*2, 1/0, neg(MIN),
    MIN-1 are all errors. Claimed green.
13. Janet strategy: implement checked arithmetic as a small Janet
    module with the same boundary tests and the same error-string
    contract; if Janet's integers are doubles, use an exact-i64
    representation (Janet's `int` is 64-bit on 64-bit builds — verify
    at port time; otherwise use a two-word or bignum representation)
    and keep the 0-sentinel + error-string protocol so callers port
    unchanged.

### AK6 — 2.6 Tarjan SCC — `olsl/graph.ts` (`scc`, `tarjanStrongconnect`)
1. Input: the 16x16 `ADJACENCY` matrix (module constant); output:
   `Array<Array<i32>>` components, sorted by lowest member.
2. Tarjan's algorithm: DFS numbering (`tarjanIdx`), lowlink
   (`tarjanLow`), explicit stack (`tarjanStack` + `tarjanOnStack`);
   a root of a component is popped when `low[v] == idx[v]`.
3. Pre: adjacency is a 16x16 0/1 matrix. Post: components partition
   the 16 vertices; each component is maximal strongly connected.
4. Mutates module-level Tarjan state (`tarjanIndex`, `tarjanStack`,
   `tarjanOnStack`, `tarjanIdx`, `tarjanLow`, `tarjanComps`); `scc()`
   resets all of it before each run, so repeated calls are safe.
5. i32 indices only; no floats.
6. Exact integer comparisons; no overflow risk at n=16.
7. Component arrays allocated fresh per call; the module-level arrays
   are reused across calls (reset in `scc()`).
8. Depends on `ADJACENCY` from `graph-data.ts`. Call sites:
   `engine.ts` `modeVerify` (13 components, 3 pairs + 10 singletons),
   `modeDot` (for `dotScc`).
9. No error path: the algorithm cannot fail on a finite matrix;
   recursion depth is bounded by n=16.
10. Terminates: each vertex is visited once; the outer loop covers all
    unvisited vertices.
11. O(V + E) = O(16 + 10) here; the inner scan is O(V) per vertex
    (adjacency matrix, not adjacency lists), so O(V^2) = O(256).
12. `engine.ts` modeVerify asserts 13 components, exactly 3 pairs and
    10 singletons; `graphs/scc.dot` shows the same components.
    Claimed green.
13. Janet strategy: port Tarjan iteratively or recursively with the
    same deterministic component sort (by lowest member); keep the
    reset-before-run discipline if module state is used, or make the
    state local (preferable in Janet).

### AK7 — 2.7 Condensed DAG — `olsl/graph.ts` (`condensedDag`, `componentOf`)
1. Input: SCC components `Array<Array<i32>>`; output: `n x n` 0/1
   adjacency matrix over components (`n` = component count).
2. `componentOf` maps each vertex to its component id; an edge
   `a -> b` in the original graph becomes `comp(a) -> comp(b)` iff
   `comp(a) != comp(b)`; self-loops and intra-component edges dropped.
3. Pre: components partition the vertices. Post: the result is a DAG
   (acyclic by construction — all cycles are inside components).
4. Pure: allocates and returns a fresh matrix; does not mutate inputs.
5. i32 0/1 entries.
6. Exact; no arithmetic beyond indexing.
7. Fresh `n x n` array per call.
8. Depends on `ADJACENCY` + `componentOf`. Call sites: `engine.ts`
   `modeVerify` (feeds `topoOrder`, edge-respect check).
9. No error path.
10. Terminates: two nested loops over 16 vertices.
11. O(V^2) = O(256).
12. `engine.ts` asserts the condensed order covers all 13 components
    and respects every condensed edge. Claimed green.
13. Janet strategy: port directly; the condensed DAG is the input to
    the Janet topo sort (§2.8) and to the Janet DOT emitter.

### AK8 — 2.8 Kahn topo sort — `olsl/graph.ts` (`topoOrder`)
1. Input: condensed DAG `n x n` 0/1 matrix; output: `Array<i32>`
   topological order (possibly partial).
2. Kahn's algorithm with deterministic tie-break: at each step the
   lowest-index unused vertex with indegree 0 is taken; indegrees
   decremented along outgoing edges.
3. Pre: input should be a DAG. Post: if the input is acyclic, the
   order covers all n components and every edge goes source-before-
   target; if cyclic, the order is a prefix and the loop breaks
   (`pick < 0`) — a partial order is returned, not an error.
4. Pure: allocates `indeg`, `used`, `order` locally.
5. i32 indices/indegrees.
6. Exact integer arithmetic.
7. Local arrays only.
8. Depends on nothing but its argument. Call sites: `engine.ts`
   `modeVerify` (order length 13 + edge-respect check).
9. Cycle case is signalled only by a short result (length < n);
   the caller must check the length (modeVerify does).
10. Terminates: at most n picks; each pick strictly increases `used`.
11. O(n^2) (linear scan for the lowest available vertex each step).
12. `engine.ts` asserts full 13-cover and edge respect. Claimed green.
13. Janet strategy: port with the same lowest-index-first tie-break
    (determinism is load-bearing — the Clojure scheduler in §2.16
    also sorts ready nodes, and the two orders must agree where they
    overlap); preserve the partial-order-on-cycle behavior and the
    length check at the call site.

### AK9 — 2.9 Fitness checks — `olsl/graph.ts` (`fitnessInRange`, `fitnessMatchesRecomputed`, `residualsZero`)
1. Input: `FITNESS` (16x7 f64), `RECOMPUTED_F` (16 f64),
   `SCORE_RESIDUAL` (16 f64); output: bool each.
2. `fitnessInRange`: every fitness value in [0,1].
   `fitnessMatchesRecomputed`: `|FITNESS[i][6] - RECOMPUTED_F[i]| <=
   1e-6` for all i (F is the 6-decimal rounding of recomputedF).
   `residualsZero`: `|SCORE_RESIDUAL[i]| <= 5e-7` and
   `|residual - (F - recomputedF)| <= 1e-12` for all i.
3. Pre: tables present with the stated shapes. Post: true iff all
   rows satisfy the bounds.
4. Pure, no mutation.
5. IEEE-754 f64; comparisons use absolute tolerances (1e-6, 5e-7,
   1e-12) — no exact equality on floats except the range bounds.
6. Rounding: F is stored rounded to 6 decimals, so the 1e-6/5e-7
   tolerances encode the rounding error; the 1e-12 residual identity
   tolerance assumes the residual was computed from the same doubles.
   f64 subtraction of nearby values is exact enough at these
   magnitudes; no catastrophic cancellation at the 1e-12 level for
   values ~1.
7. No allocation (reads module constants).
8. Depends on `FITNESS`, `RECOMPUTED_F`, `SCORE_RESIDUAL` from
   `graph-data.ts`. Call sites: `engine.ts` modeVerify (three checks).
9. No error path; returns false on the first violation.
10. Terminates: bounded loops over 16 rows.
11. O(16 * 7).
12. `engine.ts` modeVerify asserts all three. Claimed green.
13. Janet strategy: port the three checks with the same tolerances
    (do not "tighten" them — they encode the OWL's 6-decimal rounding);
    Janet f64 arithmetic is IEEE-754 double, so the same bounds apply;
    keep the checks as the fitness-consistency gate for any
    re-ingested OWL data.

### AK10 — 2.10 Sobol sequence — `olsl/graph.ts` (`class Sobol`)
1. Input: none (constructor); output: `next()` returns
   `StaticArray<f64>` — the next point in [0,1)^2.
2. 2-D Sobol, Gray-code construction. Dimension 1 is Van der Corput
   base 2 (direction numbers `v1[j] = 1 << (31-j)`). Dimension 2 uses
   primitive polynomial x^2+x+1 with initial direction numbers
   `v1=1/2, v2=3/4` (`v2[0]=0x80000000`, `v2[1]=0xC0000000`,
   `v2[j] = (v2[j-1]>>1) ^ v2[j-2] ^ (v2[j-2]>>2)` for j>=2).
   Each step: `n++`, `c` = index of the lowest set bit of n,
   `x1 ^= v1[c]`, `x2 ^= v2[c]`, output `(x1/2^32, x2/2^32)`.
3. Pre: none. Post: successive points are the Sobol sequence from the
   stated direction numbers; state advances monotonically.
4. Mutates instance state (`x1`, `x2`, `n`); the direction tables are
   built once in the constructor.
5. u32 bit operations; f64 output via `f64(x)/4294967296.0` — exact
   for all u32 values (2^32 is a power of two; the division is exact).
6. No rounding error in the output conversion (power-of-two divisor);
   the sequence is exact in u32 arithmetic.
7. Instance-owned `v1`/`v2` arrays (32 u32 each) + two u32 accumulators.
8. Depends on nothing. Call sites: `search()` in the same file, one
   `Sobol` instance per search run (seed "sobol").
9. No error path. Note: `c` can reach 31 when `n` is a multiple of
   2^31; `v1[31]`/`v2[31]` exist (arrays of length 32), so no
   out-of-bounds for `n < 2^32`; beyond that `n` wraps (u32) — not
   reachable in 12-epoch runs (192 points).
10. Terminates per call (bounded while loop over at most 32 bits).
11. O(1) amortized per point (lowest-set-bit scan is O(log n) worst
    case, <= 32 steps).
12. Only indirect evidence: the Sobol search is deterministic across
    runs (`engine.ts` modeVerify: `s1` vs `s2` survivors + bestScore
    equal) and contracts. No direct unit check of Sobol points
    against a reference sequence exists in the code as read.
13. Janet strategy: port the direction-number recurrence and Gray-code
    step exactly (same initial values, same recurrence, same
    lowest-set-bit rule); verify the first N points against the AS
    engine's output before trusting the Janet search; keep the
    `next()` stateful-iterator shape.

### AK11 — 2.11 Spectral search — `olsl/graph.ts` (`search`, `SearchResult`, `SearchEpoch`)
1. Input: `seed: string` ("zeta" | "sobol"), `epochs: i32`; output:
   `SearchResult` (`seed`, per-epoch `SearchEpoch{epoch, alive, best,
   bestScore}`, `survivors: Array<i32>`, `best`, `bestScore`).
2. State per candidate: fitness `F = FITNESS[i][6]` + spectral
   coordinate `(gamma, phase)` starting at `SEED_MATRIX[i][0..1]`.
   Score: `score(c) = F_c - 0.5 * (|dGamma| + |dPhase|)` where d is
   drift from the seed. Each epoch: `step = 0.25/(1+e)`,
   `eta = 0.1/(1+e)`; perturb each survivor (zeta: offsets from
   `SEED_TABLE[(e+i) % 10]` — gamma offset `(z[0]-14.1347251417)*0.01*
   step`, phase offset `z[1]*step`; sobol: `(p-0.5)*step` per axis
   from the next Sobol point); then one gradient-ascent step on the
   score — gradient of `-0.5*|d|` is `-0.5*sign(d)`, so the coordinate
   moves back toward its seed by `eta*0.5*sign(d)`; re-score; contract
   by dropping survivors below the median score (median = sorted live
   scores at index `length>>1`, upper median for even counts).
3. Pre: seed is "zeta" or "sobol" (any other string silently takes
   the zeta branch — the `else` in the perturbation code); epochs >= 0
   (caller `modeSearch` enforces 1..64). Post: survivors non-empty
   unless all dropped; `best`/`bestScore` from the last completed
   epoch (or -1/-1.0 if no epochs ran).
4. Pure with respect to module state except the fresh `Sobol`
   instance per call; allocates per-epoch score/median arrays.
5. f64 throughout; `sign` returns -1/0/1; scores are f64.
6. f64 arithmetic; the gradient step is exact in sign but the
   coordinate updates accumulate f64 rounding over epochs; scores
   are compared with `>` and `<` (no tolerance) — median contraction
   is sensitive to exact f64 values, so bit-identical reproduction
   requires the same operation order (perturb then gradient step,
   same constants).
7. Per-call arrays: `gamma`/`phase`/`alive` (16), `scores` (16),
   `live` (survivors); `SearchResult` accumulates one `SearchEpoch`
   per epoch.
8. Depends on `FITNESS`, `SEED_MATRIX`, `SEED_TABLE`, `Sobol`,
   `SEARCH_LAMBDA/STEP0/ETA0`. Call sites: `engine.ts` `modeVerify`
   (determinism + contraction checks), `modeSearch`, `modeCompare`,
   `modeDot`, `modeReplay`.
9. Unknown seed string is not an error inside `search` (falls through
   to the zeta branch); the guard lives in `modeSearch`. `epochs <= 0`
   yields an empty result with `best=-1`.
10. Terminates: at most `epochs` iterations; early break when
    `aliveCount <= 1`.
11. O(epochs * (N + N log N)) — the median sort per epoch dominates:
    O(12 * 16 log 16) here.
12. `engine.ts` asserts zeta/sobol determinism across runs, contraction
    below 16 survivors, >= 1 survivor each; committed DOT files record
    zeta survivor ZM-01 best 0.9605851361647086, sobol survivor ZM-06
    best 0.9484129583333292, both after 4 epochs. Claimed green.
13. Janet strategy: port the loop with identical operation order,
    identical constants (0.5, 0.25, 0.1, the 14.1347251417 anchor,
    the 0.01 scale), identical median rule (upper median via
    `length>>1` on a sorted copy), and identical early-break rule;
    validate by reproducing the committed epoch traces
    (8/4/2/1 alive, best scores per epoch) bit-for-bit before using
    Janet search results downstream; move the unknown-seed guard into
    the Janet search function itself (fail loudly instead of silently
    taking the zeta branch).

### AK12 — 2.12 DOT generation — `olsl/graph.ts` (`dotDag`, `dotScc`, `dotTensor`, `dotSearch`, `dotContraction`, `dotOracle`, `dotJit`) + `olsl/evidence-dot.clj`
1. Input: runtime state (adjacency, SCCs, fitness, search results,
   verified/unresolved lists, IR program text; for evidence-dot: OWL
   triples + `receipt.edn`); output: DOT source strings (stdout for
   evidence-dot; returned strings for the AS emitters).
2. Each emitter builds `digraph <name> { rankdir=LR; node
   [shape=box, fontname="monospace"]; ... }` with nodes labelled from
   real values (candidate ids + verdicts, F values, epoch alive/best/
   score, IR node text). `dotJit` splits the program text on newlines
   and chains nodes linearly, replacing `"` with `'` in labels.
   `evidence-dot.clj` escapes `\`, `"`, newlines in the evidence text
   and truncates it to 90 chars + "..."; hashes truncated to 12 chars.
3. Pre: inputs are the computed runtime values. Post: a syntactically
   complete DOT digraph (closing `}`); labels carry the values as
   printed (`f64.toString()` in AS; `str` in Clojure).
4. Pure string building; no mutation except local accumulation.
   `evidence-dot.clj` prints to stdout (side effect: the CLI redirects
   it to `graphs/evidence.dot`).
5. Strings only; f64 values printed with AS default `toString()`
   (full precision, e.g. `0.9595849999999999`).
6. No numeric computation beyond stringification; float formatting
   differences across runtimes would change the DOT text — the Janet
   port must match AS `toString()` formatting for f64 (shortest
   round-trip decimal) or accept diffs in generated DOT.
7. Strings allocated per call; the engine's `modeDot` accumulates the
   full report in memory.
8. Depends on `graph-data.ts` tables (AS emitters) and on
   `owl-reader.clj` + `graph-normalizer.clj` + `receipt.edn`
   (evidence-dot). Call sites: `engine.ts` `modeDot`; `olsl.sh`
   `cmd_dot` (splits on `=== DOT <name> ===` markers) and
   `cmd_evidence_export`.
9. No error path in the emitters; `evidence-dot.clj` tolerates a
   missing receipt (the receipt node is omitted) and missing evidence
   text (the evidence node is omitted).
10. Terminates: loops bounded by candidate count / epoch count /
    program lines.
11. O(output size), linear in nodes + edges.
12. The committed `graphs/*.dot` files are the emitters' outputs as
    captured by `olsl.sh dot`; their contents match the emitter code
    as read (node names, labels, edge sets). Claimed generated from
    runtime state.
13. Janet strategy: port each emitter as a pure string builder with
    the same graph names, rankdir, node/edge attributes, label formats,
    and truncation/escaping rules; validate by diffing Janet output
    against the committed `graphs/*.dot` files (modulo float
    formatting, which must be pinned down first).

### AK13 — 2.13 WASM memory handling — `olsl/build.mjs` + `olsl/zeta-zeros.wat` + `olsl/zeta-zeros.wasm` + `olsl/wasm-abi.clj` + `olsl/engine.ts` (`parseZerosWasm`, `modeZeros`, `modeTensorExport`)
1. Input: the ten zeta-zero decimals (Lisp defparameter / strings);
   output: a 215-byte WASM module + its in-memory layout; the engine
   reads the ten f64s back and compares them bit-for-bit.
2. Layout (one 64 KiB page for the zeros module; 32/256 pages for the
   verify module): offset 0, 80 bytes = 10 x f64 little-endian;
   scratch at 4096 (marshalled args); result at 8192 (one f64 or one
   i64 receipt code). `zero(i)` = `f64.load(i*8)`; `zero-count()` = 10;
   `seed-gamma(i)` = `f64.load((i-1)*8)` with traps outside 1..10.
   The engine parses the committed module's bytes with a hand-rolled
   LEB128 reader to locate the single data section and checks
   offset==0, len==80, then `load<f64>` at `base + i*8` and compares
   `reinterpret<i64>` bits against `F64.parseFloat` of the
   defparameter decimals and against `SEED_TABLE[i][0]`.
3. Pre: exactly 10 finite decimals; module has exactly 1 data segment,
   active (flags 0), offset expr `i32.const <sleb> end`. Post: the ten
   f64s in memory equal the decimals bit-for-bit.
4. `build.mjs` writes `zeta-zeros.wat` + `zeta-zeros.wasm` to disk
   (build-time side effect). The engine only reads.
5. f64 little-endian; bit-exact comparison via `reinterpret<i64>`,
   not `==` (so -0.0 vs 0.0 and NaN payloads would differ — not
   relevant here since all ten values are positive normals).
6. `F64.parseFloat` of a 10-decimal-digit literal: correctly rounded
   to nearest f64; the stored bytes are the LE encoding of the same
   doubles, so the bit comparison is exact. Phase checks use a 1e-12
   tolerance (`frac - phase`) because `gamma - floor(gamma)` need not
   reproduce the stored decimal bit-for-bit.
7. The zeros module owns 1 page (64 KiB); the verify module owns
   32-256 pages (~8 MiB used). The embedded copy in `zeros-bytes.ts`
   is a 215-byte static array inside the verify module's data (offset
   47160 per `verify.wat`).
8. Depends on: `zeta-zeros.lisp` (source of truth), `wasm-abi.clj`
   (layout constants), `zeros-bytes.ts` (embedded copy), `engine.ts`
   `Reader`/`parseZerosWasm`. Call sites: `build.sh` step 5,
   `verify.clj` (bytes-contain + round-trip), `engine.ts` modeVerify /
   modeZeros, `olsl.sh` (receipt wasm hash).
9. `readZeros` throws on missing defparameter, non-finite literal, or
   != 10 numbers. `parseZerosWasm` sets errors: bad magic, bad version,
   != 1 data segment, flags != 0, missing `i32.const`/`end`, no data
   section. `seed-gamma` traps (`unreachable`) outside 1..10.
   `zero(i)` has NO bounds check in the generated module (out-of-range
   `i` reads past the 80 bytes within the page — a read hazard the
   callers avoid by construction; the engine checks lengths instead).
10. Terminates: fixed-size parsing; LEB128 loops bounded by the 215
    bytes (note: a malformed LEB128 with the high bit always set would
    loop until end-of-buffer, where `u8()` sets "wasm: unexpected end"
    and returns 0 — the loop then continues shifting, but `pos` is
    past the end so each `u8()` returns 0 immediately and the loop
    breaks on the next byte's high bit being clear; bounded in practice).
11. O(1) for the module (fixed 215 bytes); O(10) for the zero checks.
12. `engine.ts` modeVerify: magic/version, one data segment at offset
    0 / 80 bytes, all ten zeros bit-for-bit vs defparameter and vs
    OWL seed table; `verify.clj`: 80-byte marshal, bytes-contain,
    f64 round-trip exact. This reader verified `zeros-bytes.ts` is
    byte-identical to `zeta-zeros.wasm` and the receipt hashes match.
    Claimed green.
13. Janet strategy: port the layout as constants (0/80/4096/8192/
    65536) plus LE f64/i64 encode/decode; port the LEB128 section
    parser for the data-segment check; reproduce the 215-byte module
    byte-for-byte from the defparameter (same section order, same
    function bodies) so existing hashes and receipts stay valid; add
    an explicit bounds check on `zero(i)` in the Janet-side accessor
    (the generated module's lack of one is a latent hazard).

### AK14 — 2.14 OWL reading — `olsl/owl-reader.clj`
1. Input: filesystem path to an RDF/XML OWL file; output:
   `{:triples [...] :by-subject {...}}` with triples
   `{:s <uri> :p <uri> :o {:uri ...} | {:literal ...} |
   {:literal ... :datatype ...}}`.
2. DOM parse (namespace-aware); for each child element of the root:
   one `rdf:type` triple from the element name (except
   `rdf:Description`), plus one triple per child property element.
   Subject: `rdf:about` > `rdf:ID` (`"#"+id`) > `rdf:nodeID`
   (`"_:"+id`). Object: `rdf:resource` > `rdf:nodeID` > typed literal
   > trimmed plain text; whitespace-only text yields nil (property
   dropped). All names resolved to full namespace URIs.
3. Pre: file exists and is well-formed XML. Post: a vector of triples
   in document order; `by-subject` groups them by subject.
4. Pure (no mutation); reads the file via the DOM parser.
5. Strings and URIs only; no numeric parsing at this layer.
6. No arithmetic; literal text is trimmed (`clojure.string/trim`)
   before being kept.
7. The DOM tree is built by the JDK parser; triples are Clojure
   persistent vectors/maps.
8. Depends on JDK DOM only. Call sites: `graph-normalizer.clj`
   (via `read-ontology`), `graph.clj`, `verify.clj`, `integrate.clj`,
   `evidence-dot.clj`.
9. Malformed XML throws from the JDK parser (uncaught — propagates
   and fails the calling script). A description element with no
   subject yields no triples (silently skipped). Nested property
   elements (RDF collections / blank-node structures) are NOT
   descended into: `object-of` reads only attributes and direct text
   content, so `rdf:first`/`rdf:rest` list nodes and
   `owl:distinctMembers` appear as separate top-level descriptions
   (which is how the file's `rdf:nodeID` descriptions are read).
10. Terminates: single pass over the DOM tree.
11. O(triples) time and space.
12. `verify.clj` / `graph.clj` assert 1,494 triples and 16 candidates
    from this reader. Claimed green.
13. Janet strategy: implement an RDF/XML reader in Janet with the
    same triple shape and the same precedence rules (subject/object),
    the same `rdf:Description` exception, and the same
    whitespace-nil-dropping rule; Janet has no JDK DOM, so use a
    small XML parser (or Janet's FFI to a system XML library) and
    preserve namespace-URI resolution; validate by reproducing the
    1,494-triple count and the ZM-02 EDN map from the same file.

### AK15 — 2.15 OWL normalization — `olsl/graph-normalizer.clj`
1. Input: `by-subject` triple map; output: map from candidate keyword
   to EDN map `{:id :epoch :domains :operator :classification
   :reported-verdict :verification-state :dependencies :assumptions}`.
2. Field derivation: `:id` from `rdfs:label` (else last URI segment);
   `:epoch` from `zm:epoch` literal parsed as Long; `:domains` from
   `firstDomain` + `secondDomain`, resolved through each domain
   individual's `domainCode` via `domain-codes` (fallback
   `:domain-<code>`); `:operator` by substring match of
   `operator-words` against `formalExpression`, else
   `reproductionMethod` (first match in map iteration order);
   `:classification`/`:reported-verdict` lower-cased keywords of the
   object URI's last segment; `:verification-state` from
   `independentStatus` (`NOT_VERIFIED`->`:pending`,
   `VERIFIED`->`:verified`, else `:unknown`); `:dependencies` from
   `reportedDependsOn` object URIs as keywords; `:assumptions` from
   `zm:assumption` literals via `assumption-text` (unmapped text kept
   as its string).
3. Pre: triples from `owl-reader.clj` over the zeta-mirror ontology
   (namespace `urn:zeta-mirror:ontology:`). Post: 16 candidate maps;
   ZM-02 equals the expected map asserted by the verifiers.
4. Pure; no mutation.
5. Long for epoch; keywords/strings/vectors otherwise.
6. `Long/parseLong` throws on a non-numeric epoch literal (uncaught).
   No float work.
7. Persistent Clojure maps/vectors; `normalize-all` builds a map keyed
   by `:id` (duplicate ids would silently overwrite).
8. Depends on `owl-reader.clj` output; `clojure.string` only. Call
   sites: `graph.clj`, `verify.clj`, `evidence-dot.clj`.
9. Missing fields degrade silently: absent label -> URI segment;
   absent operator -> nil; absent epoch -> nil; unknown domain code ->
   `:domain-<code>`; unknown status -> `:unknown`.
10. Terminates: one pass over candidates and their triples.
11. O(triples).
12. `verify.clj` / `graph.clj` assert ZM-02 equals the expected map
    (both assumptions) and 16 candidates normalized. Claimed green.
13. Janet strategy: port the field derivations with identical fallbacks
    (especially `:domain-<code>`, keep-unmapped-assumption-text,
    first-match operator words, `:unknown` status); note the
    first-match-wins dependence on map iteration order — pin the word
    list order explicitly in Janet (do not rely on hash order);
    validate against the same ZM-02 expected map.

### AK16 — 2.16 Clojure DAG scheduling — `olsl/dag-scheduler.clj` (`schedule`)
1. Input: candidate EDN maps (with `:id`, `:dependencies`); output:
   `{:order [...] :cycles [...] :unresolved [...]}`.
2. Kahn's algorithm over dependency sets: repeatedly take all
   candidates whose remaining dependency set is empty (sorted),
   append to the order, remove them from others' sets. If no
   candidate is free, the entire remainder is reported as one cycle
   set (cyclic nodes + all transitive dependents) and scheduling
   stops. `:unresolved` = dependency ids naming no known candidate
   (computed up front, distinct, in encounter order).
3. Pre: candidate ids unique. Post: `:order` holds every candidate
   that could be ordered; `:cycles` is `[]` or a single-element
   vector holding the blocked set; `:unresolved` lists unknown ids.
4. Pure; uses immutable maps/sets in a `loop`/`recur`.
5. Keywords/sets only; no numerics.
6. No arithmetic.
7. Persistent data structures; no manual ownership.
8. Depends on the normalizer's maps. Call sites: `graph.clj`
   (`cmd-validate`, `cmd-topo`), `verify.clj` (schedule checks).
9. No error path; cycles and unknown deps are reported in the result,
   never thrown. Note the coarse cycle reporting: the single reported
   set conflates the three 2-cycles with their dependents (ZM-14,
   ZM-16) — the fine structure (which nodes are actually cyclic) is
   available only from the AS Tarjan run (§2.6), not from this
   function.
10. Terminates: each iteration removes at least one candidate or
    reports the remainder.
11. O(V * (V + E)) in the worst case (set filtering per round).
12. `verify.clj` / `graph.clj` assert order count 8, blocked set
    exactly `#{:ZM-01 :ZM-06 :ZM-03 :ZM-08 :ZM-05 :ZM-09 :ZM-14
    :ZM-16}`, unresolved empty. Claimed green.
13. Janet strategy: port Kahn with the same sorted-ready rule and the
    same whole-remainder cycle reporting; keep the AS Tarjan result
    as the fine-grained cycle source and this scheduler as the
    ordering source, as the current code does; do not "improve" the
    cycle report into per-cycle sets without updating the verifiers
    that assert the single-set shape.

### AK17 — 2.17 IR kernel + constructors — `olsl/semantic-ir.lisp`
1. Input: Lisp values (lists, atoms); output: IR nodes (lists headed
   by a primitive), opcode numbers, seed strings/indices, and the
   `zm-02-program` data value.
2. Kernel helpers: `length` (recursive count), `assoc` (alist lookup
   by `=`), `member`, `append`, `append-all`, `map`, `nth` (0-based),
   `cadr`, `caddr` — all defined from the evaluator's builtins.
   IR: `*ir-opcodes*` maps the ten primitives to 0..9; `ir-opcode`
   returns the opcode or nil; constructors build nodes
   (`ir-const` -> `(const v)`, `ir-ref`, `ir-apply`, `ir-bind`,
   `ir-assert`, `ir-depend`, `ir-reduce`, `ir-project`, `ir-verify`,
   `ir-seal`). Seed accessors: `candidate-seed-index` via `assoc` on
   `*candidate-seed*`; `seed-gamma-string` via `nth` on
   `*zeta-zero-strings*`; `candidate-gamma-string` composes them.
3. Pre: the runtime's builtins are defined; `*candidate-seed*` and
   `*zeta-zero-strings*` are loaded (from `zeta-zeros.lisp`).
   Post: constructors return well-formed nodes; `ir-opcode` of an
   unknown primitive is nil.
4. `define` writes the global env (load-time side effect); the
   helpers themselves are pure.
5. i64 for lengths/indices; strings for gammas; symbols for primitives.
6. `nth` has no bounds check: `(nth n xs)` with n beyond the list
   recurses into `(cdr nil)`; the evaluator's `car`/`cdr` of NIL
   returns an error Val ("car of non-cons"), so out-of-range seed
   access fails loudly at evaluation, not silently. `length` recurses
   without a cap (bounded by the evaluator's 1000 depth cap).
7. Cons cells allocated per call; no explicit freeing.
8. Depends on the evaluator (§2.4) and `zeta-zeros.lisp` tables.
   Call sites: `operator-registry.lisp`, `type-checker.lisp`,
   `oracle.lisp`, `engine.ts` (`lispBattery`, `modeCompile`,
   `modeDot`).
9. Unknown opcode -> nil (not an error); `assoc` miss -> nil;
   `nth` out of range -> evaluator error Val.
10. Terminates for finite lists (recursion on `cdr`); depth-capped by
    the evaluator.
11. O(n) per helper call in list length.
12. `engine.ts` `lispBattery` asserts `(length '(a b c))`=3,
    `(assoc 'b '((a 1) (b 2)))`=`(b 2)`, `(nth 1 '(10 20 30))`=20,
    `(caddr '(1 2 3 4))`=3, `(ir-opcode 'assert)`=4,
    `(ir-opcode 'nosuch)`=`()`, seed lookups. Claimed green.
13. Janet strategy: port the helpers and constructors with the same
    names and shapes (the IR node format is the contract); keep the
    opcode table 0..9 fixed; preserve the nil-on-unknown convention
    for `ir-opcode`/`assoc`; the Janet evaluator's `car`/`cdr` must
    fail the same way on NIL so `seed-gamma-string` bounds behavior
    is preserved.

### AK18 — 2.18 Type checker — `olsl/type-checker.lisp` (`ir-check`, `ir-check-program`, `ir-well-typed?`)
1. Input: an IR node or program (list of nodes); output: a list of
   `(NODE MESSAGE)` errors (`()` = well-typed); `ir-well-typed?`
   returns `#t`/`#f`.
2. Structural validation per primitive (see §1 entry 43): node shape,
   known primitive, const/ref atom-ness and arity, apply operator
   known + arity, bind shape, assert 2 expressions, depend candidate
   atom + >=1 requirement, reduce operator known + 2 args, project
   known target (`spectral`/`residues`/`value`), verify/seal 1 atom.
   Recursion into sub-nodes via `map ir-check` + `append-all`.
3. Pre: `ir-opcode` and the operator registry are loaded. Post: the
   error list is complete for the checked program (every violation
   found, in traversal order).
4. Pure; no mutation.
5. No numerics beyond `length` comparisons.
6. No float work. Note the stated limitation: only `null?`/`atom?`
   exist, so int/symbol/string are indistinguishable to the checker.
7. Error lists are fresh cons cells per call.
8. Depends on `semantic-ir.lisp` + `operator-registry.lisp`. Call
   sites: `engine.ts` `lispBattery` (well-typed + 3-error broken
   program), `modeCompile` (type-check errors + well-typed).
9. No error path of its own — malformed input is reported as errors
   in the returned list, never thrown. A node that is not a list is
   the error "not an IR node"; unknown primitive is "unknown
   primitive"; anything falling through is "uncheckable node".
10. Terminates: recursion descends into strictly smaller sub-nodes;
    depth-capped by the evaluator.
11. O(nodes * average arity) with `length` recomputed per node
    (O(n) per node in the worst case).
12. `engine.ts` asserts `zm-02-program` well-typed with zero errors
    and a broken 3-node program reporting 3 errors. Claimed green.
13. Janet strategy: port the per-primitive rules and the
    `(NODE MESSAGE)` error-list shape exactly; keep the traversal
    order (errors accumulate in program order); preserve the stated
    type-test limitation in the port's documentation, and enforce
    fine types (i64 vs f64 vs symbol) at the Janet WASM-ABI layer
    as the current design does.

### AK19 — 2.19 Writeback — `olsl/writeback.clj` (`verification-triples`, `triple->xml`, `append-verified`)
1. Input: OWL file path, candidate id keyword, receipt map
   `{:compiler-hash :wasm-module-hash :input-hash :result :tolerance
   :verdict}`; output: the count of triples added (9).
2. Builds 9 triples: 1 status triple (`independentStatus` ->
   "VERIFIED") + 8 receipt triples for individual
   `<id>-receipt` (type `VerificationReceipt`, `candidateId`,
   `compilerHash`, `wasmModuleHash`, `inputHash`, `result`,
   `tolerance`, `independentVerdict` = upper-cased verdict name).
   Each triple is rendered as its own `<rdf:Description>` block and
   inserted before the first `</rdf:RDF>` in the file text.
3. Pre: the file contains `</rdf:RDF>` (asserted); the receipt map
   carries all six keys. Post: the file is the original text with
   the 9 blocks inserted; nothing else changed; the count 9 is
   returned.
4. Side effect: rewrites the file at PATH with `spit` (the callers
   pass a copy, never the original OWL). Pure otherwise.
5. Strings only; `:result`/`:tolerance` stringified with `str`.
6. No arithmetic.
7. File text is read fully into memory (`slurp`) and rewritten whole.
8. Depends on `clojure.string` only. Call sites: `verify.clj` (copy
   only), `integrate.clj` (copy only). Never called on the original
   OWL by any code as read.
9. Asserts `</rdf:RDF>` present (throws otherwise). `prefix-for`
   falls back to `rdf`/`zm` when the file binds the namespaces
   differently. `xml-escape` covers `& < > "` (not `'` — literals
   are element text, not attributes, except `rdf:resource` values,
   which are escaped the same way). `split-predicate` assumes the
   predicate URI matches `(.*[/#:])([^/#:]+)$`.
10. Terminates: single pass over the file text + 9 triples.
11. O(file size + triples).
12. `verify.clj` asserts 9 triples appended, original untouched
    (sha256), copy parses at 1,503 triples, receipt individual has 8
    triples, status flips to VERIFIED; `integrate.clj` asserts the
    same plus hash/verdict presence. Claimed green.
13. Janet strategy: port the 9-triple shape, the per-triple
    `<rdf:Description>` rendering, the prefix-reuse rule, the
    escaping set, and the insert-before-`</rdf:RDF>` behavior
    exactly; keep the copy-only discipline (never write the original
    OWL); validate by re-running the same assertions (9 appended,
    1,503 total, 8 receipt triples, status VERIFIED, original hash
    unchanged).

### AK20 — 2.20 Operator registry — `olsl/operator-registry.lisp`
1. Input: a symbol; output: the registry entry `(SYMBOL IMPL ARITY
   DOMAIN)`, or nil; `operator-known?` -> bool; `operator-arity` /
   `operator-impl` -> value or nil.
2. Table lookup by `assoc` over `*operator-registry*` (10 entries;
   see §1 entry 38). `IMPL` in {builtin, wasm-jit, olsl};
   `DOMAIN` in {integer, any}.
3. Pre: the registry is defined (loaded after `semantic-ir.lisp`).
   Post: accessors return the entry/field or nil for unknown symbols.
4. Pure lookups; the table is load-time data.
5. No numerics.
6. No arithmetic.
7. The table is a quoted literal (persistent data).
8. Depends on `assoc`/`cadr`/`caddr` from `semantic-ir.lisp`.
   Call sites: `type-checker.lisp` (apply/reduce checks),
   `engine.ts` `lispBattery` (arity/impl/known assertions).
9. Unknown symbol -> nil (not an error).
10. Terminates: linear scan of 10 entries.
11. O(10).
12. `engine.ts` asserts `(operator-arity 'crt-reconstruct)`=2,
    `(operator-impl 'mod)`=`olsl`, `(operator-known? 'multiply)` true,
    `(operator-known? 'nosuchop)` false. Claimed green.
13. Janet strategy: carry the table as Janet data with the same 10
    entries and the same accessor semantics; resolve the
    `wasm-jit` vs `builtin` discrepancy for `+` at port time (the
    registry claims `+` is wasm-jit while the AS evaluator implements
    it as a builtin) — record the decision explicitly rather than
    silently changing the table.

### AK21 — 2.21 WASI glue — `olsl/wasi.ts`
1. Input: strings (print), none (args/clock/memory); output: stdout/
   stderr writes, argv array, exit code, monotonic nanoseconds,
   memory bytes.
2. `print(s)`: UTF-8-encode `s`, one iovec `{ptr, len}`, `fd_write(1,
   iov, 1, &nwritten)`. `args()`: `args_sizes_get` then `args_get`,
   NUL-scan each argv entry, UTF-8-decode. `nowNs()`: `clock_time_get
   (id 1, precision 0, &time)`. `memoryBytes()`: `memory.size()*65536`.
   `exit(code)`: `proc_exit(code)`.
3. Pre: running under a WASI preview1 host providing the five imports.
   Post: `print` writes the full string or exits 99 on errno;
   `args` returns argv (or `[]` on host error); `nowNs` returns
   nanoseconds (or 0 on host error).
4. Side effects: fd writes, process exit. Scratch cells are
   heap-allocated once at module load (`IOV`, `NWRITTEN`,
   `ARGC_PTR`, `ARGV_BUF_SIZE_PTR`, `TIME_PTR`).
5. i32 fds/pointers; i64 nanoseconds; u32 lengths.
6. No float work. `fd_write` with a single iovec writes the whole
   buffer or fails (no partial-write retry — a short write is not
   detected; `nwritten` is stored but never read back).
7. Scratch cells are module-global heap allocations, never freed
   (stub bump allocator); argv buffers are heap-allocated per call.
8. Depends on the WASI host. Call sites: every `engine.ts` mode
   (print/args/exit/nowNs/memoryBytes).
9. `fd_write` errno != 0 -> `proc_exit(99)`; `args_sizes_get`/
   `args_get` errno != 0 -> empty array; `clock_time_get` errno != 0
   -> 0.
10. Terminates: the NUL scan is bounded by the argv buffer size.
11. O(string length) per print; O(argv bytes) per args call.
12. No direct checks; exercised implicitly by every engine run
    (all output flows through `print`; exit codes through `exit`).
13. Janet strategy: define the same host-interface surface in the
    Janet runtime (print to stdout, argv access, exit with code,
    monotonic clock, memory size); note the no-partial-write-retry
    behavior and decide explicitly whether the Janet port retries
    short writes (observable behavior differs otherwise).

### AK22 — 2.22 Engine verify harness + argv dispatch — `olsl/engine.ts` (`_start`, `modeVerify`, `modeReplay`, mode functions)
1. Input: argv (mode + args); output: a text report on stdout + a
   process exit code (failure count in verify/replay modes, 0
   otherwise unless the mode/args are invalid).
2. Dispatch table: verify (default), zeros, tensor, tensor-export,
   spectral, compile <ID>, run <ID>, search <seed> <epochs>,
   compare, dot, replay. `modeVerify` runs the 43 computational
   checks in order (WASM/zeros, CRT, Lisp load + battery, quote
   regression, new checks, SCC/DAG/topo, fitness, search
   determinism/contraction) and appends a `CHECKS p/t FAILURES n
   FINDINGS n TIME <ms>ms MEMORY <bytes>B` footer. `modeReplay`
   runs verify twice, compares the full report strings, runs both
   searches twice, and fails if anything differs or failed.
   `modeCompile`/`modeRun` print the IR nodes/opcodes or the oracle
   receipt data; non-ZM-02 candidates increment `failed`.
   `modeTensorExport` prints EDN `(def adjacency [...])` etc.
3. Pre: the five Lisp sources are embedded (`lisp-sources.ts`); the
   zeros module bytes are embedded (`zeros-bytes.ts`); WASI host
   present. Post: report printed, exit code = failure count.
4. Mutates module report state (`report`, `passed`, `failed`,
   `findings`); `modeReplay` swaps `report` in/out to capture runs.
   `loadAllLisp` mutates `globalEnv` via `defineBuiltins` +
   `loadLispFile`.
5. i32 pass/fail counts; f64 milliseconds (`(t1-t0)/1e6`) and memory
   bytes (i32); f64 scores printed with AS `toString()`.
6. Timing is wall-clock monotonic nanoseconds from the host (not
   deterministic — the replay comparison compares the report strings,
   which INCLUDE the `TIME ...ms` footer; as written, two runs with
   different timings produce different footer strings, so
   `modeReplay`'s string-equality check is timing-sensitive. This
   is an observed property of the code as read, not a claim about
   run outcomes.)
7. Report is an in-memory string array joined at the end; the
   verify workload uses ~8 MiB in a 32-page initial memory.
8. Depends on `wasi.ts`, `lisp.ts`, `crt.ts`, `graph.ts`,
   `graph-data.ts`, `lisp-sources.ts`, `zeros-bytes.ts`. Call sites:
   `_start` (WASI entry); invoked by `olsl.sh` via wasmtime.
9. Unknown mode -> "unknown mode" line + `failed++`; unknown
   candidate -> "unknown candidate" + `failed++`; bad search seed /
   epochs out of 1..64 -> message + `failed++`; `engineAbort`
   (unreachable/assertion) prints to stderr and exits 98.
10. Terminates: each mode is a bounded computation (verify is a fixed
    check list; search is epoch-bounded; replay is two verifies).
11. Verify is O(checks + search cost); dominated by the search runs
    (see §2.11) and the Lisp battery.
12. The harness IS the verification evidence for the AS side (82
    checks as claimed in the docs; the file's own comment counts 43
    computational + 39 structural). This reader did not execute it.
13. Janet strategy: port the dispatch table and the check list with
    the same mode names, the same report line formats (`PASS <name>`,
    `FAIL <name> -- <detail>`, `FINDING <name> -- <detail>`,
    `CHECKS p/t FAILURES n FINDINGS n TIME <ms>ms MEMORY <bytes>B`),
    and the same exit-code rule (failure count); fix the replay
    comparison to exclude the timing footer (or normalize it) so
    replay is deterministic by construction; keep the 43/39 split
    (computational checks in-engine, structural checks in the CLI
    gate).

### AK23 — 2.23 Structure gate + CLI orchestration — `olsl.sh` (`structure_gate`, command functions)
1. Input: repo tree + CLI arguments; output: stdout reports + exit
   codes (0 on success, 1 on failure, 2 on usage error).
2. `structure_gate`: (0) preservation — re-hash all 999 manifest
   files with sha256sum; (1) AGPL header check over additive files
   (skip list: LICENSE/.owl/.wasm/.wat/.json/.edn/.dot/.svg/.txt/
   Cargo.lock/.gyp; docs checked for "AGPL"); (2) paren balance
   over `olsl/*.lisp` + `olsl/*.clj` via an awk scanner that
   understands strings (backslash escapes) and `;` comments;
   (3) inventory — 29 key files present + total file count.
   `verify --all` chains AS verify -> gate -> Clojure verify ->
   evidence export + integration. `evidence export` writes
   `receipt.edn` from sha256 hashes (see §1 entry 24). `dot`
   splits engine DOT output on markers and renders with Graphviz.
3. Pre: tools resolvable (wasmtime, java, clojure jars, dot);
   repo root contains the manifests and the engine files. Post:
   exit 0 iff every stage passed.
4. Side effects: writes `olsl/state/tensors.edn` (tensor export),
   `olsl/receipt.edn` (evidence export), `graphs/*.dot` +
   `graphs/*.svg` (dot / evidence export); creates the Graphviz
   `config6a` once when using the `~/.tools/graphviz` fallback.
5. Shell integers for counts; hashes are hex strings.
6. No float work. The paren-balance awk counts `(`/`)` outside
   strings/comments; it does not understand `#(...)` vectors or
   `|...|` — not present in these files as read.
7. Shell-local state only; temp OWL copies live in the JVM temp dir
   and are deleted by the Clojure drivers.
8. Depends on `sha256sum`, `awk`, `find`, `grep`, wasmtime, java,
   `dot`. Call sites: the user / CI invokes `olsl.sh`.
9. Each resolver fails with a message + exit 1 when its tool is
   missing; `fail()` exits 1 with a message; `set -uo pipefail`
   (no `-e` — failures are handled by explicit `|| return 1` /
   `|| exit 1` / `return "$rc"` chains).
10. Terminates: bounded by file counts and command work.
11. Preservation check is O(999 files hashed); header check is O(all
    non-original files grepped); paren check is O(total Lisp/Clojure
    bytes).
12. The gate is itself part of the claimed verification chain
    (82 = 43 AS + 39 structural, per `engine.ts`'s comment; the docs
    claim structure PASS). This reader did not execute it.
13. Janet strategy: port the gate as a Janet verification command
    with the same four stages (preservation re-hash, header check
    with the same skip list, paren-balance scan with the same
    string/comment rules, inventory with the same key-file list —
    resolving the 27-vs-29 count discrepancy first); keep the
    `verify --all` chaining order; the receipt-hash scheme
    (compiler = sha256 of the build script, wasm = sha256 of the
    zeros module, input = sha256 of the ZM-02 input literal) must be
    preserved so old receipts stay comparable.

---

## 3. READER NOTES (observations, not verdicts)

- `olsl/state/tensors.edn` does not exist on disk and is not in
  `additive.txt`, although the task brief, `ENGINE.md`, and
  `olsl.sh tensor export` all name it as the export target. It is not
  inventoried above.
- `ENGINE.md` says the structure gate checks "27 key files"; the
  `want=(...)` array in `olsl.sh` contains 29 entries (counted).
- `ENGINE.md`/`olsl/README.md` state the Lisp evidence-sized CRT check
  "passed ... with no overflow"; `olsl/engine.ts` `lispBattery` codes
  it as attempt-and-report-honestly, recording a FINDING
  ("oracle (Lisp, i64): evidence-sized CRT overflows i64") when the
  evaluator returns an error. Both statements were read; the run
  outcome was not re-executed here.
- `engine.ts` `modeReplay` compares full verify report strings
  including the `TIME <ms>ms` footer, so the comparison is sensitive
  to run-to-run timing differences as written.
- `search()` in `graph.ts` silently takes the zeta branch for any
  seed string other than "sobol"; the guard lives in `engine.ts`
  `modeSearch` (1..64 epochs, zeta|sobol), not in `search` itself.
- `zero(i)` in the generated zeros module has no bounds check;
  out-of-range indices read within the page past the 80-byte segment.
  Only `seed-gamma` traps. Callers avoid out-of-range indices by
  construction; the engine checks lengths instead.
- `checkedAdd/Sub/Mul/Div/Neg` return 0 on failure with `lastError`
  set; any caller that forgets to check `lastError` would silently use
  0. The callers as read do check it in the arithmetic paths.
- `dag-scheduler.clj` reports the whole blocked remainder as one cycle
  set (3 two-cycles + dependents ZM-14, ZM-16 conflated); fine-grained
  cycle structure comes only from the AS Tarjan run.
- `operator-registry.lisp` lists `+` as `wasm-jit` while `-` is
  `builtin`, although the AS evaluator implements both as builtins.
- `verify.wat` line count: `wc -l` reports 20,681 (newline count);
  the file has 20,682 lines counting a final unterminated line.
- `zeta-mirror.owl` line count: `wc -l` reports 1,974; `muse.read`
  reports 1,975 lines (final line lacks a trailing newline).
- `build.sh` references `lower.py`, `asc`, and `wat2wasm` at absolute
  paths outside the repo (`$HOME/workspace/.scratch/...`,
  `$HOME/workspace/.tools/...`); their presence was not verified.
- The 1,494-triple / 136-individual counts for the OWL, and the
  82/82, 16/16, 12/12 run results, are the documents' and drivers'
  claims; this read-only audit did not execute any of them.

## 4. COUNTS

- Additive files listed: 56. Present on disk: 56. Missing: 0.
- Read in full (verified): 41 text files.
- Inspected by stated method: `olsl/verify.wat` (structural survey);
  `original-hashes.txt`, `original-manifest.txt` (head/tail + 999-line
  counts); `LICENSE` (head + structural markers); `olsl/verify.wasm`,
  `olsl/zeta-zeros.wasm`, 9 x `graphs/*.svg` (metadata only).
- BLOCKED: 0.
- Kernels documented in §2: 23.
- Cross-checks passed: lisp-sources.ts 5/5 byte-identical;
  zeros-bytes.ts byte-identical to zeta-zeros.wasm; receipt.edn
  compiler + wasm hashes match recomputed sha256; graph-data.ts
  fitness/adjacency/seeds match the OWL as read; verify.wat abort
  patch present (stub at line 36, no env.abort import).
