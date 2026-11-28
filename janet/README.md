# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/ — Native Janet Synthesis

Additive native Janet implementation of the computational
kernels found in the 999 original bridge files. The originals
are preserved byte-identical and are never modified; this
tree is a separate, additive synthesis that translates their
actual computation into Janet, one kernel at a time, with a
reference equivalence test for every translated function.

## Method (T6–T7)

For each kernel, the audit (`audit/kernels.md`) gives the
13-point analysis: contracts, math, pre/postconditions,
mutation, numerical representation, overflow behavior,
memory, dependencies, errors, termination, complexity,
existing verification, and the Janet integration strategy
(point 13). The synthesis follows point 13 and records, for
every translated function: original file + symbol, contract,
Janet implementation, I/O representation, invariants,
dependencies, reference comparison, and verification results.

No harness merely references missing computation. No
placeholders. Hardware-specific kernels are noted for real
minimal native interfaces; Janet is not claimed to reproduce
hardware instructions. Formal-verification implementations
(Coq/Lean) stay as-is; their contracts are integrated where
appropriate.

## Kernel status

| Kernel | Original | Janet | Tests |
| --- | --- | --- | --- |
| K1 — Lisp machine evaluator | `clojure/ahmad_lisp_machine.clj` (141 lines) | `lisp-machine.janet` | 37/37 in `test.janet` |
| K2 — Fibonacci φ-power / TRS | `clojure/sovereign/resonance.clj` (125 lines) | `resonance.janet` | 36/36 in `test-resonance.janet` |
| K3 — Paragraph-aware chunker | `src/doomsun/solarium/chunking.cljs` | `chunking.janet` | 13/13 in `test-chunking.janet` |
| K4 — Chunk overlap dedup | `dashboard/views/documents.cljs` + `random.cljs` | `dedup.janet` | 17/17 in `test-dedup.janet` |
| K5 — SHA-1 UUID-v5-style IDs | `src/doomsun/solarium/util.cljs` | `uuid-v5.janet` + `sha1.janet` | 16/16 in `test-sha1.janet` |
| K6 — SHA-256 digest helpers | `mcp/util.cljs` + `dump/serializer.cljs` + `dump/restore.cljs` | `sha256-digest.janet` | 10/10 in `test-sha256.janet` |
| K7 — Embedding mean-pool + L2-normalize | `embedding/pipeline.cljs` + `embedding/model.cljs` | `embedding.janet` | 19/19 in `test-embedding.janet` |
| K8 — ONNX MiniLM embedding, 384-dim | `knowledge/embedding.cljs` | `onnx-embedding.janet` | 13/13 in `test-onnx-embedding.janet` |
| K9 — Cosine vector search (Qdrant) | `knowledge/qdrant.cljs` + `qdrant/points.cljs` | `qdrant-search.janet` | 25/25 in `test-qdrant-search.janet` |
| K10–K124 | see `audit/kernels.md` | not yet translated | — |

K1 is the flagship: the Lisp machine is the kernel that
powered the bridge. K2 is the φ-power / TRS arithmetic. K3
is the paragraph-aware text chunker. K4 is the chunk overlap
dedup. K5 is the SHA-1 UUID. K6 is the SHA-256 digest
helpers. K7 is the embedding mean-pool + L2-normalize. K8 is
the ONNX MiniLM embedding. K9 is the cosine vector search.
The remaining 115 kernels are mapped in the audit and
translated in the same pattern, one file per kernel family,
each with its own equivalence tests.

## K1 — Lisp machine evaluator
Original: `clojure/ahmad_lisp_machine.clj` — `evaluate`,
`parse`, `tokenize`, `make-machine`, `machine-eval!`,
`world-seal`, plus the symtab (`make-symtab`, `intern!`,
`sym-name`) and env (`make-env`, `extend-env!`, `bind!`,
`lookup`).

Janet: `lisp-machine.janet`. Values are tagged structs, the
same shape as the original's word maps: `{:tag :int :val
<s64>}`, `{:tag :bool :val true}`, `{:tag :nil}`, `{:tag
:sym :id <int>}`, `{:tag :cons :car :cdr}`. Integers are
Janet `int/s64` (exact 64-bit, not doubles).

### Deviations from the original (each documented in-code)

- **D1 — depth guard.** The original has no fuel limit;
  deeply nested input can stack-overflow (audit K1 point
  10). The evaluator and parser carry a depth counter
  (max 1000) and error past it.
- **D2 — checked integer arithmetic.** The original uses
  unchecked JVM longs (overflow wraps silently, audit K1
  point 6). `checked-add`/`checked-sub`/`checked-mul` error
  on overflow instead.
- **D3 — quote shorthand.** The original parser has NO `'`
  form; `(quote x)` is the only quotation. The OLSL
  AssemblyScript engine (`olsl/lisp.ts`) lowers `'` to
  `(quote x)`, and its 11-check quote regression passes
  through that path. This Janet parser lowers `'` the same
  way, so the Janet machine matches the repo's live Lisp.
- **D4 — world-seal.** The original seals with Clojure's
  `hash` (a JVM-specific value, not portable). The Janet
  seal is the SHA-256 (via the repo's own `worm_sha256`
  native module) of `"tick:agent"`. The format differs; the
  property (a deterministic digest of tick + agent) is the
  same.
- **D5 — heap dropped.** The heap (`halloc!`/`hget`) is dead
  code in the evaluator path (audit K1 point 4: allocated
  but never used by `evaluate`). It is NOT translated. The
  symtab and env are translated faithfully.
- **D6 — builtin self-evaluation (a real bug found in the
  original).** The original evaluates the car of every call,
  so an unbound builtin symbol throws `"Unbound: +"` and NO
  call could ever run — the env starts empty and the
  original never pre-binds the builtins (audit K1 point 12:
  no tests cover this file, so the bug was never caught). A
  builtin name that is unbound evaluates to itself (the
  symbol word), so the call dispatch works. A non-builtin
  unbound symbol still throws `"Unbound: ..."`. This matches
  the OLSL AssemblyScript engine's behavior.

### Janet gotchas found while translating (recorded so the
next kernel doesn't re-discover them)

- `->` threads as the FIRST argument; `->>` threads as the
  LAST. The tokenizer needs `->>`.
- `case` does not take a list of alternatives as one clause
  (`(:nil :bool :int)` calls `:nil` as a function). Use
  `cond` or separate clauses.
- `[...] `is a tuple; `@[...]` is an array. `array/concat`
  needs arrays.
- `|` short-fn with `%` is unreliable when the body is a
  nested call; use explicit `(fn [a] ...)` lambdas.
- Janet PEG `capture` around a repetition only captures the
  FIRST iteration. Integer detection is done on raw bytes
  (`int-token?`), not a PEG capture.
- Janet's `<`/`>` miscompare `int/s64` against a DOUBLE
  literal `0` at the i64 extremes (`(< i64-min 0)` is false,
  though `(compare i64-min 0)` is `-1`). All sign checks in
  the checked arithmetic compare against `(int/s64 0)`.
- `break` inside `if-let` does not propagate the value out
  of a `while` loop (returns nil). `lookup` uses an explicit
  result var and plain `if`.

## Run the tests

```
cd janet
janet test.janet
```

Needs the `worm_sha256.so` native module in `../worm/`
(the import in `lisp-machine.janet` resolves it) and the
Janet binary (here `~/workspace/.tools/janet-src/build/janet`).

Current result: **CHECKS 37/37 FAILURES 0** — arithmetic
(n-ary `+`/`-`/`*`, empty-arg edges, nesting, negative
literals), structure (`cons`/`car`/`cdr`/`list`/`quote`,
dotted-pair printing), quote shorthand (the 5 AS-engine
regression forms), the R2 battery values, errors (`Unbound:`,
`Unknown:` via a bound variable, unbalanced input), overflow
(`+`/`-`/`*` at the i64 extremes), the depth guard, and
`world-seal` determinism (tick advances, agent, 64-char hex).

## K2 — Fibonacci φ-power / TRS exact arithmetic

Original: `clojure/sovereign/resonance.clj` — `fib`,
`phi-power-exact`, `phi-weight-exact`, `phi-weight-num`,
`symbol-sum-exact`, `trs-exact`, `galois-conjugate`,
`trs-norm`, `evaluate`, `report`.

Janet: `resonance.janet`. `fib` returns exact `int/s64`;
the φ-power coefficients are exact ints; the TRS sums and
evaluations are doubles (matching the original, whose bias
vectors are doubles).

### Deviations from the original (each documented in-code)

- **D1 — fib guard.** The original `fib` loops forever for
  n < 0 (audit K2 point 3). The Janet `fib` errors for n < 0.
- **D2 — phi-power-exact for n = 0.** The original calls
  `(fib (dec 0))` = `(fib -1)`, which hangs (D1). φ^0 = 1 =
  0φ + 1, so the Janet version returns `{:phi-coef 0 :const
  1}` for n = 0.
- **D3 — coefficients are doubles.** The audit (K2 point 5)
  says "exact integers for coefficients", but the bias
  vectors are doubles, so `(* bias fib-coef)` is a double in
  Clojure too. The Janet version uses doubles for the TRS
  sums (matching the original's actual behavior) and ints
  only inside `fib`.
- **D4 — sicmutils literal dropped.** `PHI` is required but
  never used in any computation (audit K2 point 8).
- **D5 — canon literal.** The printed "TRS canon =
  388.985128" is a literal in the original, not computed
  (audit K2 point 6). It is carried as a documented constant
  (`trs-canon-literal`). Measured: the computed TRS value is
  388.985128, so the literal DOES match the computed value
  to 6 decimal places — the audit's concern does not
  materialize here.
- **D6 — fib overflow.** The original uses unchecked long
  addition (overflows past F(92) — audit K2 point 6). The
  Janet `fib` errors on overflow. The loop invariant (a =
  F(k-1), b = F(k), return b when k == n) never computes
  F(n+1), so `fib(92)` — the largest Fibonacci that fits in
  i64 — does not trip the check on a value it never uses.

### Janet gotchas (in addition to the K1 list)

- Janet does NOT auto-promote numbers: mixing `int/s64`
  with a double converts the DOUBLE to `int/s64` (and errors
  for non-integers like φ). The float pipeline converts exact
  `int/s64` coefficients to doubles explicitly via
  `to-double` (`scan-number` of the string form). The
  conversion is exact for the fib values actually used
  (depths 0–6 give F ≤ 13).
- `:as` in a function-parameter destructuring map does not
  bind the whole value as expected; `trs-norm` takes the
  whole map and destructures it inside with `let`.

### Verification (36/36 in `test-resonance.janet`)

`fib` values 0–92 (including F(92) =
7540113804746346429), the negative-n and overflow errors,
the φ-power exact pairs, the numeric identity
`evaluate(phi-power-exact(n)) == φ^n` for n = 0..20, the TRS
as the sum of the four symbols, each symbol sum against
direct φ powers, the norm identity N(Aφ+B) = -A² + AB + B²,
and the Galois conjugate. The canon literal is compared to
the computed TRS value and recorded (match = YES).

## K3 — Paragraph-aware text chunker with overlap

Original: `src/doomsun/solarium/chunking.cljs` —
`chunk-text`, `split-sentences`, `split-paragraphs`,
`prefix-document-chunks`, `prefix-query`.

Janet: `chunking.janet`. Returns tuples (immutable vectors),
matching the original's vector return type; the work is done
in mutable arrays and converted with `(tuple ;arr)` at the
return points.

### Deviations from the original (each documented in-code)

- **D1 — no regex.** The original splits sentences on the
  regex `(?<=[.!?])\s+` (a lookbehind) and paragraphs on
  `\n\n+`. Janet's `string/split` takes a literal separator,
  so both splitters are explicit scans with identical split
  points.
- **D2 — byte lengths.** The original counts JS string length
  (UTF-16 code units — audit K3 point 5). Janet strings are
  UTF-8, so `(length s)` is the byte count. For ASCII text
  the two agree; for non-ASCII a chunk boundary can fall at
  a different character. The tests use ASCII, where the
  behavior is identical.
- **D3 — soft-max preserved.** A single sentence longer than
  max is force-included whole (audit K3 point 6).

### A real bug caught by the tests

The sentence-split sub-loop flushed the current chunk by
clearing `cur` BEFORE pushing it — so the first chunks came
out as empty strings (`("" "" "Another sentence here.")`).
The original evaluates `(str/trim cur)` before the recur
rebinds it. The Janet version now pushes `cur` before
clearing it. This is the same class of bug as the K1
evaluate-the-car issue: argument-evaluation order matters
when a binding is rebound.

### Verification (13/13 in `test-chunking.janet`)

Short text, exact-max, empty text, defaults, sentence
splitting (max 20, overlap 5), the force-included long
sentence, the two-paragraph overlap carry (chunk 2 starts
with the carried `"here."`), two paragraphs that fit in one
chunk, the two splitters directly, and the two prefix
helpers. The overlap content is asserted explicitly — the
original's own tests never assert it (audit K3 point 12).

## K4 — Chunk overlap dedup / longest suffix-prefix join

Original: `src/doomsun/solarium/dashboard/views/documents.cljs`
(`find-overlap`, `deduplicate-chunks`) and
`src/doomsun/solarium/dashboard/views/random.cljs`
(`deduplicate-chunks`, overlap loop inlined).

Janet: `dedup.janet`.

### Deviations from the original (each documented in-code)

- **D1 — consolidated.** The two copies are identical in
  logic (audit K4 point 2); the Janet tree keeps ONE
  `find-overlap` and ONE `deduplicate-chunks` (audit K4
  point 13).
- **D2 — byte lengths.** As in K3: the original counts JS
  string length (UTF-16 code units); Janet counts UTF-8
  bytes. ASCII text agrees.
- **D3 — empty input returns nil**, matching both originals
  (`(first chunks)` of an empty vector is nil — audit K4
  point 3).

### Verification (17/17 in `test-dedup.janet`)

`find-overlap` on full/partial/one/no overlap, empty inputs,
shorter-a/b, repeated characters; `deduplicate-chunks` on
empty/one/two/three chunks; the K3 overlap carry rejoined
(`"Para one here."` + `"here. Para two here."` → `"Para one
here. Para two here."`); and the largest-overlap property
(`"abcabc"` + `"abcabd"` → overlap 3, join `"abcabcabd"`).

## K5 — SHA-1 deterministic UUID-v5-style IDs

Original: `src/doomsun/solarium/util.cljs` (`uuid-v5`).

Janet: `uuid-v5.janet` + `sha1.janet` (the SHA-1 itself,
since Janet's crypto module has no sha1).

### Deviations from the original (each documented in-code)

- **D1 — native SHA-1.** `sha1.janet` is a pure-Janet FIPS
  180-1 implementation (padding, 80 rounds, 5 state words),
  verified against the standard test vectors. Janet has no
  `int/u32` type, so all arithmetic is `int/s64` with an
  explicit 32-bit mask.
- **D2 — not RFC 4122 v5.** The original says so itself: no
  namespace, no variant bits, the version nibble is forced
  to 5. The Janet version keeps the exact same layout and
  the same non-RFC status.

### Janet gotchas (in addition to the K1–K3 lists)

- `brshift` on a DOUBLE wraps the shift mod 32 (`(brshift
  24 32)` returns 24). The 64-bit length encoding must use
  `int/s64` for the shift. `buffer/push-byte` wants a plain
  number, not an `int/s64`, so the byte is converted back
  via `scan-number` of its string form.
- `;` is NOT a comment in Janet — it is the splice operator.
  Comments use `#`. A `;` at the end of a line inside a form
  is parsed as a splice and breaks compilation (seen in
  chunking.janet and test-sha1.janet).

### Verification (16/16 in `test-sha1.janet`)

The four FIPS 180-1 vectors (empty, "abc", the 56-byte
vector, the fox), a multi-block message (1000 'a's, expected
value from the system `sha1sum` oracle), the uuid-v5 layout
recomputed from the hash, three explicit oracle values
(`"doc1:0"`, `"doc1:1"`, `"my-doc:42"` — hashes from
`sha1sum`), determinism, difference across indices, and the
8-4-4-4-12 format with the version nibble 5.

## REPL

```
janet lisp-machine.janet
```

Starts the machine REPL (`lambda> `). `(quit)` exits.

## K6 — SHA-256 digest helpers

Original: `src/snapkitty/lisp/mcp/util.cljs` (`sha256`),
`src/snapkitty/lisp/dump/serializer.cljs`
(`compute-payload-digest`), `src/snapkitty/lisp/dump/restore.cljs`
(`stage-4-verify-integrity`).

Janet: `sha256-digest.janet`.

### Deviations from the original (each documented in-code)

- **D1 — SHA-256 from the repo's own native module.**
  This Janet build has no `crypto` module, so there is no
  built-in sha256. The hash comes from `worm/worm_sha256.so`
  — the same module the UORW chain uses. It is the repo's
  own module, not an external dependency.
- **D2 — the round-trip is BROKEN as written (audit K6 point
  12), and the Janet version does not hide it.** The
  serializer hashes the CONCATENATION of the nine sections,
  `(str s1 s2 ... s9)`. The restore hashes the
  stringification of the sections VECTOR, `(str sections)`,
  which prints with brackets and separators. Those are
  different strings, so the digests can never match. The
  functions are translated faithfully; a caller that wants
  the round-trip to verify must use the SAME payload
  encoding on both sides. The test asserts the mismatch
  explicitly (both digests are computed, and they differ),
  rather than pretending the round-trip works.

### Verification (10/10 in `test-sha256.janet`)

The three FIPS 180-4 vectors (empty, "abc", the 56-byte
vector), `compute-payload-digest` equal to `sha256` of the
payload, stage-4 verify on match and on mismatch (throws
"Stage 4: Digest mismatch"), the two encodings differing,
the two digests differing, the restore-style verify of a
serializer digest failing as it must, and the same-encoding
verify passing.

## K7 — Embedding invocation: mean-pool + L2-normalize

Original: `src/doomsun/solarium/embedding/pipeline.cljs`
(`embed-texts`, `embed-single`) and
`src/doomsun/solarium/embedding/model.cljs` (`get-pipeline`).

Janet: `embedding.janet`.

### Deviations from the original (each documented in-code)

- **D1 — the transformer is NOT reimplemented in Janet
  (audit K7 point 13).** The mean-pool + L2-normalize math
  runs inside `@huggingface/transformers` in the original;
  the Janet version keeps that boundary as a NATIVE
  INTERFACE: the embedding runtime is injected as a function
  (text -> sequence of token-embedding vectors), and this
  module applies the mean-pool + normalize contract to its
  output. No model is downloaded, no transformer is
  reimplemented, and no fake embedding is substituted.
- **D2 — mean-pool + L2-normalize are implemented here as
  pure functions** (`mean-pool`, `l2-normalize`) and tested
  directly. This is the contract the pipeline fulfills: one
  768-dim unit-norm vector per input text.
- **D3 — the lazy singleton (pipeline-atom) is a runtime
  concern, not a computation.** The Janet `embed-texts` /
  `embed-single` take the runtime as an argument, so the
  caching policy lives with the caller. No global mutable
  pipeline atom is created here.
- **D4 — fp32 vs double.** The original requests fp32 dtype
  and converts the output to JS doubles via `.tolist` (audit
  K7 point 5). Janet numbers are doubles throughout, so the
  mean-pool and normalize run in double precision. The
  unit-norm and cosine-similarity properties are exact in
  either precision; the values agree to fp32 tolerance.

### Verification (19/19 in `test-embedding.janet`)

Mean-pool on 2x2, 3x3, single, and empty inputs; L2 norm
and normalize (including the 3-4-5 triangle and the zero
vector guard); cosine similarity (orthogonal, self, 45°);
and `embed-one` / `embed-texts` against a stub runtime that
returns fixed token embeddings — verifying the contract (one
768-dim unit-norm vector per text, correct mean-pooled
values), not a model.

## K8 — ONNX MiniLM embedding, 384-dim

Original: `src/snapkitty/lisp/knowledge/embedding.cljs`
(`embed`, `load-model!`, `verify-model-sha256`).

Janet: `onnx-embedding.janet`.

### Deviations from the original (each documented in-code)

- **D1 — CORRECTED CONTRACT.** The original `embed` returns
  the raw `last_hidden_state` (a nested tensor: sequence x
  hidden), NOT a single 384-dim vector — but the Qdrant
  collection schema claims 384-dim vectors (audit K8 point
  5). Those do not match. The Janet interface specifies the
  contract the original SHOULD have had: tokenizer +
  mean-pool + fixed-dim output. `embed` mean-pools the
  last_hidden_state over the sequence dimension and returns
  one fixed-dim vector. The dimension is part of the contract
  and is checked.
- **D2 — verify-model-sha256 is ACTUALLY CALLED.** In the
  original it exists but is never invoked, so a corrupt model
  is not detected (audit K8 point 9) — and `load-model!`'s
  docstring claims verification it never performs. The Janet
  `load-model!` verifies the model SHA-256 before creating
  the session, and throws "Model SHA-256 mismatch" on
  failure.
- **D3 — the 384 vs 768 schema conflict is recorded, not
  resolved silently (audit K8 point 13).** The Solarium side
  (K7) uses 768-dim vectors; this MiniLM side uses 384-dim.
  They are different models with different dimensions and
  must NOT be mixed in one collection. The Janet interface
  carries the dimension explicitly (`minilm-dim` 384,
  `solarium-dim` 768) so a caller cannot silently mix them.
- **D4 — the ONNX runtime is a native interface, like K7.**
  The session is injected (a function that runs the model and
  returns last_hidden_state); no ONNX runtime is
  reimplemented in Janet. The model file is read through the
  injected file reader so the hash can be verified.

### Verification (13/13 in `test-onnx-embedding.janet`)

SHA-256 verification on match and mismatch; `load-model!`
creates the session after a good hash and does NOT create
one after a bad hash (the original never verified at all);
`embed` mean-pools the last_hidden_state to one fixed-dim
vector, rejects a dimension mismatch, and rejects an empty
hidden state; and the 384/768 dimensions are carried
explicitly and differ.

## K9 — Cosine vector search (Qdrant)

Original: `src/snapkitty/lisp/knowledge/qdrant.cljs`
(`http-request`, `ensure-collection!`, `upsert-point!`,
`search-points`, `delete-point!`) and
`src/doomsun/solarium/qdrant/points.cljs` (`search`,
`scroll`).

Janet: `qdrant-search.janet`.

### Deviations from the original (each documented in-code)

- **D1 — vector search stays in Qdrant (audit K9 point 13).**
  Janet needs only the HTTP client and the exact
  request/response shapes. The HTTP transport is injected (a
  function taking url/headers/body and returning {:ok bool
  :status int :json any}), so no HTTP library is
  reimplemented here.
- **D2 — the cosine math is implemented here as a pure
  function** (`cosine-similarity`) for local ranking and
  verification. Qdrant computes cosine server-side; the
  client-side copy lets the caller verify a returned ranking
  and re-rank locally. Scores are doubles in [-1, 1].
- **D3 — the dimension contract is checked.** The query
  vector dimension must match the collection (384 snapkitty,
  768 Solarium — audit K9 point 3). `search-points` throws
  "dimension mismatch" before any request is sent.
- **D4 — the two sides' request shapes are kept distinct.**
  The snapkitty side posts {:vector :limit (or 10) :filter}
  and returns the whole response; the Solarium side posts
  {:vector :limit :with_payload true} (+ :filter) and returns
  (:result resp). Both shapes are preserved exactly, not
  merged.
- **D5 — error mapping is preserved.** A non-ok HTTP
  response throws "Qdrant error: <status>" with the status in
  the error value (snapkitty side).

### Janet gotchas (in addition to the K1–K8 lists)

- `merge` returns a TABLE, not a struct — a struct literal
  must be written out when the result is compared with `=`
  against a struct. `sorted-by` returns an ARRAY; wrap in
  `(tuple ;...)` to return the tuple the original's vector
  corresponds to.

### Verification (25/25 in `test-qdrant-search.janet`)

Cosine similarity (identical, orthogonal, opposite, scaled,
45°, zero vector); the exact request bodies for both sides
(search, search with default limit, Solarium with and
without filter, collection 384 and 768, upsert, delete);
re-ranking by score descending; and `search-points` against
a stub fetch — the URL, api-key header, and body are
asserted, the response is returned, a dimension mismatch is
caught before any request is sent, and a non-ok response
throws "Qdrant error: 404".
