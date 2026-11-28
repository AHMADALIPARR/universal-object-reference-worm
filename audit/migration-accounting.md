<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Symbol-Level Migration Accounting — universal-object-reference-worm

## Addendum — K10–K124 synthesis complete (2026-11-28)

The K10–K124 synthesis is complete. The freeze seal
(`audit/freeze-k1-k124.jdn`, 59,046 bytes, sha256
`7e63d5b5…65`) records 126 test files, 5,774 checks, 0 failures,
sealed into the production ledger (58 records, head `026efe99`).
K1–K124 status: 117 VERIFIED, 3 EXCLUDED (K68–K70, injected worm
runtime), 1 EXCLUDED-STUB (K100, EmojiScript codegen), 3 KEEP
INTACT (K116, K117, K123, Lean/Coq formal artifacts). The summary
counts below (9 VERIFIED / 132 PENDING) and the per-symbol PENDING
rows in §1–§3 are superseded by the freeze seal and by
`kernels/README.md` for the K kernels; they are retained here as
the historical symbol inventory, not as a current status record.
The 23 AK additive kernels are not freeze-sealed. See
`audit/phase7-acceptance.md` for the full acceptance evaluation.

## Purpose

Step 10 of the Mandatory Architectural Correction (2026-11-27): for every
original computational symbol, establish `original_file`,
`original_symbol`, `computational_contract`, `janet_file`,
`janet_symbol`, `reference_test`, `migration_status`. Every retired
implementation must have a corresponding verified computational
replacement. No placeholders, no invented implementations, no hardcoded
mathematical answers.

## Method

- **Inventory scope (this file):** every file in the active tree written
  in TypeScript (`.ts`), JavaScript (`.js`/`.mjs`), AssemblyScript (the
  `.ts` files under `olsl/`), Rust (`.rs`), and Python (`.py`) — 139 files,
  25,947 lines — plus the external Python lowering pipeline
  `~/workspace/.scratch/zeta/lower.py` (231 lines). Each file was read in
  full (text only; nothing executed) and every computational
  function/symbol listed with a one-line contract.
- **Two classes:**
  - **(a) ACTIVE build files** — the OLSL engine (`olsl/*.ts`,
    `olsl/build.mjs`) and the Python lowering (`lower.py`). These are what
    must be replaced by Janet. Their symbols are PENDING until the Janet
    replacement is written and verified.
  - **(b) PRESERVED originals** — the 999 files from the bridge repo
    (listed in `original-manifest.txt`), preserved byte-identical in Git
    history and in the tree. Their symbols are inventoried here as the
    reference. They are NOT proposed for deletion; they stay as the
    preserved reference. Their Janet replacements are PENDING unless a
    K1–K9 translation already covers the same original symbol.
- **K1–K9 VERIFIED translations** cover the original Clojure/ClojureScript
  symbols listed in §1. Those originals live in `.clj`/`.cljs` files,
  which are outside the TS/JS/RS/PY inventory scope — but they are the
  only symbols with a verified Janet replacement today, so they are
  accounted here first, with their exact original file and symbol.
- **Kernel cross-check (§4):** every kernel in `audit/kernels.md`
  (K1–K124 original + AK1–AK23 additive = 147 kernels) is listed with its
  migration status, so no kernel's symbols escape the accounting.
- **Status values:**
  - `VERIFIED` — Janet replacement written, reference test green with the
    stated check count (measured, not claimed).
  - `VERIFIED — excluded` — symbol examined and deliberately NOT
    translated, with the documented reason (dead code, transport boundary,
    JS-interop shim with no computational content). The exclusion is the
    verified outcome; it is not a gap.
  - `PENDING` — no Janet replacement yet. `janet_file` / `janet_symbol` /
    `reference_test` are TODO. This is a recorded gap, not an invention.
  - `OUT OF SCOPE` — not a computational symbol (UI/view, re-export-only
    module, test harness). Listed explicitly so the absence of a row is
    never mistaken for an omission.
  - `KEEP INTACT` — formal-verification artifact (Lean/Coq) or proof
    system: stays as-is per the directive (§5); Janet does not replace it.
- **Equivalence rule:** where two implementations overlap (e.g. the
  Clojure Lisp machine K1 and the Rust Lisp machine K51), the Janet
  translation is VERIFIED only against the original it was tested against.
  The overlapping implementation stays PENDING until equivalence is
  demonstrated. No implementation is retired solely because its
  functionality appears duplicated.

## Summary counts (measured)

| Category | Count |
|---|---|
| Target-language files inventoried (.ts/.js/.mjs/.rs/.py) | 139 |
| Total lines in those files | 25,947 |
| External Python lowering (`lower.py`) | 1 file, 231 lines |
| .ts files (all `olsl/`, active) | 8 |
| .mjs files (1 active `olsl/build.mjs`, 63 preserved) | 64 |
| .js files (preserved, wasm-bindgen glue + service worker) | 3 |
| .rs files (preserved) | 63 |
| .py files (preserved, 1 in tree) | 1 |
| Original manifest files (`original-manifest.txt`) | 999 |
| Kernels in `audit/kernels.md` (K1–K124 + AK1–AK23) | 147 |
| Symbols with VERIFIED Janet replacement (K1–K9) | 69 rows VERIFIED in §1 (the earlier "62 symbols" figure counted symbols, not rows; the file's rows are the authority) |
| Symbols VERIFIED — excluded (dead code / boundary) | 7 |
| Accounting rows (§1–§3) | 501 |
| Rows PENDING (no Janet replacement yet) | 404 |
| Rows OUT OF SCOPE (UI / re-export / test-only / no symbols) | 21 |
| §1 rows (69 VERIFIED + 7 excluded + 8 PENDING + 2 OUT OF SCOPE) | 86 |
| §2 ACTIVE rows (84 rows, 299 symbols — all PENDING) | 84 |
| §3 rows (lisp-rs 63 + snap-os/native 101 + backend .mjs 82 + docs/governance 85) | 331 |
| Kernels K1–K124 (freeze seal, 2026-11-28) | 117 VERIFIED / 0 PENDING / 3 EXCLUDED (K68–K70) / 1 EXCLUDED-STUB (K100) / 3 KEEP INTACT (K116, K117, K123) of 124 |
| Kernels AK1–AK23 (additive, not freeze-sealed) | 23 — symbol-level status in this file is stale; functionality implemented in Janet, per-symbol re-verification not performed |

Counts verified by direct row count of this file: 404 PENDING + 69
VERIFIED + 7 VERIFIED-excluded + 21 OUT OF SCOPE = 501 rows.
Kernels: 9 + 132 + 3 + 3 = 147. Nothing in this file is a
placeholder: every row names a real symbol read from a real file.

## §1 — VERIFIED translations (K1–K9)

Reference tests are the Janet test files under `janet/`; check counts are
the runtime counts reported by the test harness (each `check` call site
may execute multiple times inside loops, so call-site counts differ from
runtime counts — the runtime count is what is cited).

### K1 — Lisp machine evaluator (37/37 in `janet/test.janet`)

Original: `clojure/ahmad_lisp_machine.clj`. Janet: `janet/lisp-machine.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| clojure/ahmad_lisp_machine.clj | nil-word | () → {:tag :nil} | janet/lisp-machine.janet | nil-word | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | bool-word | v → {:tag :bool :val v} | janet/lisp-machine.janet | bool-word | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | int-word | n → {:tag :int :val n} | janet/lisp-machine.janet | int-word | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | sym-word | id → {:tag :sym :id id} | janet/lisp-machine.janet | sym-word | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | cons-word | (car cdr) → {:tag :cons :car car :cdr cdr} | janet/lisp-machine.janet | cons-word | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | make-symtab | () → atom {:n2i {} :i2n {} :next 0} | janet/lisp-machine.janet | make-symtab | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | intern! | (tbl name) → u32 id, interning new names | janet/lisp-machine.janet | intern! | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | sym-name | (tbl id) → name string or nil | janet/lisp-machine.janet | sym-name | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | make-heap | () → atom {:cells [] :free [] :n 0} | TODO | TODO | TODO | VERIFIED — excluded (dead code: heap allocated but never used by evaluate, D5) |
| clojure/ahmad_lisp_machine.clj | halloc! | (h w) → cell index, freelist reuse | TODO | TODO | TODO | VERIFIED — excluded (dead code, D5) |
| clojure/ahmad_lisp_machine.clj | hget | (h idx) → cell word or nil | TODO | TODO | TODO | VERIFIED — excluded (dead code, D5) |
| clojure/ahmad_lisp_machine.clj | make-env | () → atom {0 {:id 0 :parent nil :bindings {}} :next 1} | janet/lisp-machine.janet | make-env | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | extend-env! | (e pid) → new child frame id | janet/lisp-machine.janet | extend-env! | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | bind! | (e fid sid val) → binds in exactly that frame | janet/lisp-machine.janet | bind! | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | lookup | (e fid sid) → value via parent-chain walk or nil | janet/lisp-machine.janet | lookup | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | tokenize | source string → token vector | janet/lisp-machine.janet | tokenize | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | parse | (tokens tbl) → word tree | janet/lisp-machine.janet | parse | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | word-seq | word → sequence of its elements | janet/lisp-machine.janet | word-seq | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | evaluate | (machine w fid) → tagged word value | janet/lisp-machine.janet | evaluate | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | make-machine | [&opt agent] → machine map {:symtab :heap :env :tick :agent :vault} | janet/lisp-machine.janet | make-machine | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | machine-eval! | (m src) → increments :tick, parses + evaluates in frame 0 | janet/lisp-machine.janet | machine-eval! | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | world-seal | m → hex seal of "tick:agent" | janet/lisp-machine.janet | world-seal | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | run-repl | () → stdin REPL loop with "lambda> " prompt | janet/lisp-machine.janet | main | janet/test.janet (37/37) | VERIFIED |
| clojure/ahmad_lisp_machine.clj | checked-add / checked-sub / checked-mul | (a b) → exact i64 sum/difference/product or overflow error | janet/lisp-machine.janet | checked-add / checked-sub / checked-mul | janet/test.janet (37/37) | VERIFIED (new: original wrapped silently on overflow, D2) |

Deviations (documented in `janet/lisp-machine.janet` header): D1 depth
guard 1000 (original had none); D2 checked integer arithmetic (original
wrapped silently); D3 `'` quote shorthand lowering (original had no `'`
form); D4 world-seal uses SHA-256 via `worm_sha256` (original used JVM
`hash`); D6 builtin self-evaluation fix — the original evaluated the car
of every call so an unbound builtin symbol threw "Unbound: +" and NO call
could ever run (builtins never pre-bound; no tests covered the file).

### K2 — Fibonacci φ-power / TRS exact arithmetic (36/36 in `janet/test-resonance.janet`)

Original: `clojure/sovereign/resonance.clj`. Janet: `janet/resonance.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| clojure/sovereign/resonance.clj | PHI | sicmutils literal-number φ | TODO | TODO | TODO | VERIFIED — excluded (never used in any computation, D4) |
| clojure/sovereign/resonance.clj | PHI-NUM | (1+√5)/2 as a double | janet/resonance.janet | phi-num | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | fib | n → F(n), iterative | janet/resonance.janet | fib | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | phi-power-exact | n → {:phi-coef A :const B} with φⁿ = Aφ+B | janet/resonance.janet | phi-power-exact | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | phi-weight-exact | d → phi-power-exact(d) | janet/resonance.janet | phi-weight-exact | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | phi-weight-num | d → φ^d as a double | janet/resonance.janet | phi-weight-num | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | DEPTHS | [0 1 2 3 4 5 5 6] | janet/resonance.janet | depths | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | BIASES | {:ME … :AN … :KI … :DINGIR …} 8-entry bias vectors | janet/resonance.janet | biases | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | symbol-sum-exact | bias-vec → Σ bias[i]·φ^(depth[i]+1) | janet/resonance.janet | symbol-sum-exact | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | trs-exact | () → Σ over 4 symbols as {:phi-coef :const} | janet/resonance.janet | trs-exact | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | PHI-HAT | −1/φ as a double | janet/resonance.janet | phi-hat | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | galois-conjugate | {:phi-coef A :const B} → A·φ̂+B | janet/resonance.janet | galois-conjugate | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | trs-norm | trs → N(Aφ+B) = −A²+AB+B² | janet/resonance.janet | trs-norm | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | evaluate | {:phi-coef :const} → float value Aφ+B | janet/resonance.janet | evaluate | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | report | () → prints TRS report, returns trs | janet/resonance.janet | report | janet/test-resonance.janet (36/36) | VERIFIED |
| clojure/sovereign/resonance.clj | trs-canon-literal | 388.985128 (literal, not computed) | janet/resonance.janet | trs-canon-literal | janet/test-resonance.janet (36/36) | VERIFIED (computed TRS is 388.985128, literal matches to 6 places) |

Deviations: D1 `fib` errors for n<0 (original loops forever); D2
`phi-power-exact(0)` returns {:phi-coef 0 :const 1} (original calls
`(fib -1)` and hangs); D3 TRS coefficients are doubles in practice;
D5 the canon literal is carried as a documented constant; D6 `fib`
errors on overflow past F(92).

### K3 — Paragraph-aware text chunker (13/13 in `janet/test-chunking.janet`)

Original: `src/doomsun/solarium/chunking.cljs`. Janet: `janet/chunking.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| src/doomsun/solarium/chunking.cljs | split-sentences | text → sentence vector (split on `[.!?]` + whitespace) | janet/chunking.janet | split-sentences | janet/test-chunking.janet (13/13) | VERIFIED |
| src/doomsun/solarium/chunking.cljs | split-paragraphs | text → paragraph vector (split on blank lines) | janet/chunking.janet | split-paragraphs | janet/test-chunking.janet (13/13) | VERIFIED |
| src/doomsun/solarium/chunking.cljs | chunk-text | (config text) → chunk vector, max 1600 / overlap 200 defaults | janet/chunking.janet | chunk-text | janet/test-chunking.janet (13/13) | VERIFIED |
| src/doomsun/solarium/chunking.cljs | prefix-document-chunks | chunks → chunks prefixed with document id | janet/chunking.janet | prefix-document-chunks | janet/test-chunking.janet (13/13) | VERIFIED |
| src/doomsun/solarium/chunking.cljs | prefix-query | query → prefixed query string | janet/chunking.janet | prefix-query | janet/test-chunking.janet (13/13) | VERIFIED |

Deviations: D1 no regex — both splitters are explicit scans with identical
split points; D2 lengths are byte lengths (UTF-8) not UTF-16 code units
(identical for ASCII); D3 soft-max preserved (single oversized sentence
force-included whole).

### K4 — Chunk overlap dedup (17/17 in `janet/test-dedup.janet`)

Originals: `src/doomsun/solarium/dashboard/views/documents.cljs` and
`src/doomsun/solarium/dashboard/views/random.cljs`. Janet: `janet/dedup.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| src/doomsun/solarium/dashboard/views/documents.cljs | find-overlap | (a b) → largest L with suffix_L(a) = prefix_L(b) | janet/dedup.janet | find-overlap | janet/test-dedup.janet (17/17) | VERIFIED |
| src/doomsun/solarium/dashboard/views/documents.cljs | deduplicate-chunks | chunk vector → single joined string, overlaps removed | janet/dedup.janet | deduplicate-chunks | janet/test-dedup.janet (17/17) | VERIFIED |
| src/doomsun/solarium/dashboard/views/random.cljs | deduplicate-chunks | chunk vector → single joined string (overlap loop inlined) | janet/dedup.janet | deduplicate-chunks | janet/test-dedup.janet (17/17) | VERIFIED (consolidated: the two copies are identical in logic, D1) |
| src/doomsun/solarium/dashboard/views/documents.cljs | list-page / detail-page / handle-tag-action | UI view functions (page rendering, tag actions) | TODO | TODO | TODO | OUT OF SCOPE (UI, no computational contract) |
| src/doomsun/solarium/dashboard/views/random.cljs | random-doc-fragment / page | UI view functions | TODO | TODO | TODO | OUT OF SCOPE (UI, no computational contract) |

### K5 — SHA-1 deterministic UUID-v5-style IDs (16/16 in `janet/test-sha1.janet`)

Original: `src/doomsun/solarium/util.cljs` (`uuid-v5`). Janet:
`janet/sha1.janet` (pure-Janet FIPS 180-1) + `janet/uuid-v5.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| src/doomsun/solarium/util.cljs | uuid-v5 | (doc-id chunk-index) → `8-4-4-4-12` string, version nibble 5 | janet/uuid-v5.janet | uuid-v5 | janet/test-sha1.janet (16/16) | VERIFIED |
| (new — no original symbol; Node `crypto` provided SHA-1) | sha1-hex | input string → 40-char lowercase hex SHA-1 | janet/sha1.janet | sha1-hex | janet/test-sha1.janet (16/16) | VERIFIED (pure-Janet FIPS 180-1; all 4 standard vectors + 1000×"a" multi-block) |
| (new — SHA-1 primitives) | u32 / rotl32 | 32-bit mask / 32-bit rotate-left | janet/sha1.janet | u32 / rotl32 | janet/test-sha1.janet (16/16) | VERIFIED |
| src/doomsun/solarium/util.cljs | gen-uuid | () → random UUID v4 string | TODO | TODO | TODO | PENDING (K37) |
| src/doomsun/solarium/util.cljs | now-iso / log / tool-result / tool-error | time / logging / MCP result formatting | TODO | TODO | TODO | PENDING (K36/K37 scope) |

Deviations: D1 native SHA-1 (Janet has no `crypto/sha1`); D2 not RFC 4122
v5 (no namespace, no variant bits — the original says so itself).

### K6 — SHA-256 digest helpers (10/10 in `janet/test-sha256.janet`)

Originals: `src/snapkitty/lisp/mcp/util.cljs` (`sha256`),
`src/snapkitty/lisp/dump/serializer.cljs` (`compute-payload-digest`),
`src/snapkitty/lisp/dump/restore.cljs` (`stage-4-verify-integrity`).
Janet: `janet/sha256-digest.janet` (via the repo's own `worm/worm_sha256`
native module).

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| src/snapkitty/lisp/mcp/util.cljs | sha256 | data (string/Buffer) → lowercase hex SHA-256 | janet/sha256-digest.janet | sha256 | janet/test-sha256.janet (10/10) | VERIFIED |
| src/snapkitty/lisp/dump/serializer.cljs | compute-payload-digest | payload string → hex SHA-256 | janet/sha256-digest.janet | compute-payload-digest | janet/test-sha256.janet (10/10) | VERIFIED |
| src/snapkitty/lisp/dump/restore.cljs | stage-4-verify-integrity | (payload expected) → true or throws "Stage 4: Digest mismatch" | janet/sha256-digest.janet | stage-4-verify-integrity | janet/test-sha256.janet (10/10) | VERIFIED |
| src/snapkitty/lisp/mcp/util.cljs | log / uuid / tool-result / tool-error | logging / random UUID / MCP result formatting | TODO | TODO | TODO | PENDING (K36/K37 scope) |
| src/snapkitty/lisp/dump/serializer.cljs | serialize-header / serialize-section-1..9 / dump / dump-determinism-check | canonical world dump (9 sections + header) | TODO | TODO | TODO | PENDING (K21) |
| src/snapkitty/lisp/dump/restore.cljs | stage-1-parse-untrusted / stage-2-validate-structure / stage-3-validate-content / stage-5-publish-world / restore | 5-stage defensive restore | TODO | TODO | TODO | PENDING (K22) |

Deviations: D1 SHA-256 from the repo's own `worm_sha256` module (this
Janet build has no `crypto` module); D2 the serializer/restore round-trip
is BROKEN as written — serializer hashes the concatenation of the sections,
restore hashes the stringification of the sections vector; the test asserts
the mismatch explicitly rather than pretending the round-trip works.

### K7 — Embedding invocation: mean-pool + L2-normalize (19/19 in `janet/test-embedding.janet`)

Originals: `src/doomsun/solarium/embedding/pipeline.cljs`
(`embed-texts`, `embed-single`),
`src/doomsun/solarium/embedding/model.cljs` (`get-pipeline`). Janet:
`janet/embedding.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| src/doomsun/solarium/embedding/pipeline.cljs | embed-texts | (config texts) → vector of 768-dim unit-norm vectors | janet/embedding.janet | embed-texts | janet/test-embedding.janet (19/19) | VERIFIED (runtime injected) |
| src/doomsun/solarium/embedding/pipeline.cljs | embed-single | (config text) → one 768-dim unit-norm vector | janet/embedding.janet | embed-one | janet/test-embedding.janet (19/19) | VERIFIED (renamed; runtime injected) |
| src/doomsun/solarium/embedding/pipeline.cljs | invoke-pipeline | JS Reflect.apply shim for the HF pipeline object | TODO | TODO | TODO | VERIFIED — excluded (JS interop shim, no computational content) |
| src/doomsun/solarium/embedding/model.cljs | get-pipeline | (config) → cached HF pipeline, lazy singleton load | TODO | TODO | TODO | VERIFIED — excluded (runtime concern: lazy singleton + model download; the runtime is injected, D3) |
| (new — pipeline's internal math) | mean-pool / l2-norm / l2-normalize | token-embedding matrix → element-wise mean → unit-norm vector | janet/embedding.janet | mean-pool / l2-norm / l2-normalize | janet/test-embedding.janet (19/19) | VERIFIED |
| (new — pipeline's contract) | cosine-similarity | (a b) → dot product of unit-norm vectors | janet/embedding.janet | cosine-similarity | janet/test-embedding.janet (19/19) | VERIFIED |
| (new — contract constant) | embed-dim | 768 | janet/embedding.janet | embed-dim | janet/test-embedding.janet (19/19) | VERIFIED |

Deviations: D1 the transformer is NOT reimplemented (native interface);
D2 mean-pool + L2-normalize implemented as pure functions; D3 the lazy
singleton lives with the caller; D4 fp32 vs double (Janet is doubles
throughout; unit-norm and cosine properties are exact in either precision).

### K8 — ONNX MiniLM embedding, 384-dim (13/13 in `janet/test-onnx-embedding.janet`)

Original: `src/snapkitty/lisp/knowledge/embedding.cljs`. Janet:
`janet/onnx-embedding.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| src/snapkitty/lisp/knowledge/embedding.cljs | verify-model-sha256 | (path expected-hash) → true or throws "Model SHA-256 mismatch" | janet/onnx-embedding.janet | verify-model-sha256 | janet/test-onnx-embedding.janet (13/13) | VERIFIED |
| src/snapkitty/lisp/knowledge/embedding.cljs | load-model! | (model-name) → cached ONNX session | janet/onnx-embedding.janet | load-model! | janet/test-onnx-embedding.janet (13/13) | VERIFIED (verification actually runs before session creation, D2) |
| src/snapkitty/lisp/knowledge/embedding.cljs | embed | text → last_hidden_state tensor | janet/onnx-embedding.janet | embed | janet/test-onnx-embedding.janet (13/13) | VERIFIED (corrected contract: mean-pools to one fixed-dim vector, D1) |
| (new — contract constants) | minilm-dim / solarium-dim | 384 / 768 | janet/onnx-embedding.janet | minilm-dim / solarium-dim | janet/test-onnx-embedding.janet (13/13) | VERIFIED |

Deviations: D1 corrected contract (original returned raw
`last_hidden_state`, not a 384-dim vector); D2 verification actually runs
(original never invoked it); D3 the 384/768 conflict is carried explicitly;
D4 the ONNX runtime is a native interface (session injected).

### K9 — Cosine vector search, Qdrant (25/25 in `janet/test-qdrant-search.janet`)

Originals: `src/snapkitty/lisp/knowledge/qdrant.cljs`,
`src/doomsun/solarium/qdrant/points.cljs`. Janet:
`janet/qdrant-search.janet`.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| src/snapkitty/lisp/knowledge/qdrant.cljs | search-points | (cfg coll-id query-vector {:keys [limit filter]}) → parsed response | janet/qdrant-search.janet | search-points | janet/test-qdrant-search.janet (25/25) | VERIFIED (HTTP transport injected) |
| src/snapkitty/lisp/knowledge/qdrant.cljs | ensure-collection! | (cfg) → PUT /collections/<name> {:vectors {:size 384 :distance "Cosine"}} | janet/qdrant-search.janet | collection-body | janet/test-qdrant-search.janet (25/25) | VERIFIED (request body constructor; HTTP call injected) |
| src/snapkitty/lisp/knowledge/qdrant.cljs | upsert-point! | (cfg coll-id vector {:keys [id payload]}) → PUT /collections/<coll>/points | janet/qdrant-search.janet | upsert-body | janet/test-qdrant-search.janet (25/25) | VERIFIED (request body constructor) |
| src/snapkitty/lisp/knowledge/qdrant.cljs | delete-point! | (cfg coll-id point-id) → POST /collections/<coll>/points/delete | janet/qdrant-search.janet | delete-body | janet/test-qdrant-search.janet (25/25) | VERIFIED (request body constructor) |
| src/snapkitty/lisp/knowledge/qdrant.cljs | http-request | (cfg method path {:keys [body]}) → authenticated fetch, JSON on ok, throws on non-ok | TODO | TODO | TODO | VERIFIED — excluded (transport boundary; injected as `fetch` param, D1) |
| src/doomsun/solarium/qdrant/points.cljs | upsert! | (config points) → PUT /collections/<name>/points | janet/qdrant-search.janet | upsert-body | janet/test-qdrant-search.janet (25/25) | VERIFIED (same request shape) |
| src/doomsun/solarium/qdrant/points.cljs | search | (config vector limit & [filter]) → (:result resp), with_payload true | janet/qdrant-search.janet | search-body-solarium | janet/test-qdrant-search.janet (25/25) | VERIFIED (request body constructor) |
| src/doomsun/solarium/qdrant/points.cljs | scroll | (config & {:keys [filter limit offset with-payload]}) → paged points | TODO | TODO | TODO | PENDING |
| src/doomsun/solarium/qdrant/points.cljs | delete-by-filter! | (config filter) → delete by filter selector | TODO | TODO | TODO | PENDING |
| src/doomsun/solarium/qdrant/points.cljs | set-payload! | (config id payload) → set point payload | TODO | TODO | TODO | PENDING |
| src/snapkitty/lisp/knowledge/qdrant.cljs | search-body | (query-vector limit filter) → {:vector :limit (or 10) :filter} | janet/qdrant-search.janet | search-body | janet/test-qdrant-search.janet (25/25) | VERIFIED |
| (new — client-side math) | cosine-similarity | (a b) → dot(a,b)/(|a||b|), in [-1, 1] | janet/qdrant-search.janet | cosine-similarity | janet/test-qdrant-search.janet (25/25) | VERIFIED |
| (new — client-side ranking) | rank-results | results → results sorted by score desc | janet/qdrant-search.janet | rank-results | janet/test-qdrant-search.janet (25/25) | VERIFIED |
| (new — contract constants) | snapkitty-dim / solarium-dim / default-limit | 384 / 768 / 10 | janet/qdrant-search.janet | snapkitty-dim / solarium-dim / default-limit | janet/test-qdrant-search.janet (25/25) | VERIFIED |

## §2 — ACTIVE build files (to be replaced by Janet)

These are the files the directive retires: the OLSL engine
(`olsl/*.ts`, `olsl/build.mjs`) and the Python lowering
(`~/workspace/.scratch/zeta/lower.py`, 231 lines, outside the repo — a
fresh clone cannot rebuild without it). Every symbol is PENDING until a
Janet replacement is written and verified. 84 rows, 299 symbols.

### olsl/crt.ts — AssemblyScript — ACTIVE (15 symbols)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/crt.ts | ZM02_A / ZM02_B / ZM02_M / ZM02_EXPECTED / MODULI | i64 constants: a=123456789, b=987654321, M=948892238557, expected 1111111110, moduli [977, 983, 991, 997] | TODO | TODO | TODO | PENDING (AK1) |
| olsl/crt.ts | modPos | (a, m) → a mod m in [0, m) for possibly negative a | TODO | TODO | TODO | PENDING (AK1) |
| olsl/crt.ts | gcd / egcd / modInv | Euclidean gcd; extended gcd returning [g, x, y] with a·x+b·y=g; modular inverse or −1 when none exists | TODO | TODO | TODO | PENDING (AK1) |
| olsl/crt.ts | product / pairwiseCoprime | checked product of a moduli array; true iff every pair has gcd 1 | TODO | TODO | TODO | PENDING (AK1) |
| olsl/crt.ts | crtReconstruct / crtCheck | CRT reconstruction mod product(moduli), reducing mod M each step; true iff CRT residues of (a+b) reconstruct to (a+b) mod M (error + false for zero/negative or non-coprime moduli) | TODO | TODO | TODO | PENDING (AK1) |
| olsl/crt.ts | factor / directMod | prime factors of n by trial division, in order; (a+b) mod M computed directly, no CRT | TODO | TODO | TODO | PENDING (AK1) |

### olsl/engine.ts — AssemblyScript — ACTIVE (38 symbols)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/engine.ts | report / passed / failed / findings | mutable check-harness state: accumulated report lines, pass/fail/finding counts (failed is also the exit code) | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | line / check / finding | append a line; record a PASS/FAIL check; record a non-failure finding | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | Reader / constructor / u8 / uleb / sleb | LEB128 reader over a WASM byte array (position, unsigned/signed decode, error + 0 at end of input) | TODO | TODO | TODO | PENDING (AK13) |
| olsl/engine.ts | DataSegment / parseZerosWasm | one WASM data segment (offset, byte offset, length); parse ZEROS_WASM (magic, version, sections) into the single active segment | TODO | TODO | TODO | PENDING (AK13) |
| olsl/engine.ts | defparameterDecimals | parse ZETA_ZEROS_LISP, return the ten decimal strings from the `*zeta-zeros*` defparameter (trailing `d0` stripped), or [] on error | TODO | TODO | TODO | PENDING (AK13) |
| olsl/engine.ts | lispEq / lispTrue / lispFalse | run Lisp code and check its printed value equals `want` / is `#t` / is `#f` | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | loadAllLisp | define builtins, install print hook, load the five Lisp source strings in order, each must load > 0 forms | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | lispBattery | run the 29 original Lisp assertions (kernel, IR, seeds, registry, type checker, oracle arithmetic, evidence-sized CRT) | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | quoteRegression | run the 11 quote-regression assertions (`'x`, nested quotes, empty list, symbolic identity, `'x` ≡ `(quote x)` parse-tree equivalence) | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | newChecks | overflow, non-coprime/zero-modulus, out-of-range seed-index, malformed-input, and matrix-bounds assertions | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | modeVerify | full verify suite: WASM parse, ten zeros bit-for-bit, seed phase/mapping, native ZM-02 CRT, Lisp files, quote regression, new checks, SCC/DAG/topo, fitness, deterministic search for both seeds | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | modeZeros / modeTensor / modeTensorExport / modeSpectral | print the ten zeros with decimal strings + bit patterns; print adjacency (16×16), fitness (16×7), spectral-seed (16×4) matrices; print the three matrices as EDN `(def …)` forms; print the ten seed rows and each candidate's seed index + gamma | TODO | TODO | TODO | PENDING (AK13) |
| olsl/engine.ts | candidateIndex | candidate ID string → 0-based index in CANDIDATE_IDS, or −1 if unknown | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | modeCompile | load Lisp files, print the candidate's lowered IR nodes with opcodes + type-check results; fails for unknown candidates and for any candidate other than ZM-02 (only ZM-02 has an IR program) | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | modeRun | run the candidate's oracle and print receipt data; ZM-02 runs native CRT + Lisp oracle and reports the independent verdict; others report no oracle, reported verdict retained | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | searchReport / modeSearch / modeCompare | append one search's per-epoch trajectory, survivors, best candidate/score; validate seed (`zeta`/`sobol`) + epochs (1..64) and run `search`; run both 12-epoch searches and print both reports plus survivors in common | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | modeDot | compute SCCs + both searches, print the eight DOT graphs (dependency DAG, SCC, tensors, search zeta, search sobol, contraction, oracle verdicts, JIT flow) | TODO | TODO | TODO | PENDING (AK12) |
| olsl/engine.ts | modeReplay | run modeVerify twice + both searches twice, check the two runs/searches are identical | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | engineAbort | AssemblyScript abort handler: print abort message to stderr, exit 98 | TODO | TODO | TODO | PENDING (AK22) |
| olsl/engine.ts | _start | entry point: read argv, dispatch to the requested mode (default `verify`), print report + timing/memory + `CHECKS` summary for verify/replay, exit with the failure count | TODO | TODO | TODO | PENDING (AK22) |

### olsl/graph-data.ts — AssemblyScript (generated data) — ACTIVE (9 symbols)

Purely generated data, no functions. Generated by `lower.py` from
`zeta-mirror.owl`; all derived structures are computed in the engine,
never baked in here.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/graph-data.ts | CANDIDATE_IDS / REPORTED_VERDICTS / INDEPENDENT_STATUSES | 16 candidate IDs ZM-01..ZM-16 in index order; 16 reported verdicts (10 ADMIT, 3 REJECT, 3 UNRESOLVED); 16 independent statuses, all NOT_VERIFIED | TODO | TODO | TODO | PENDING (AK14/AK15) |
| olsl/graph-data.ts | ADJACENCY | 16×16 i32 `reportedDependsOn` edges, row = source, col = target, 1 = edge | TODO | TODO | TODO | PENDING (AK15) |
| olsl/graph-data.ts | FITNESS / RECOMPUTED_F / SCORE_RESIDUAL | 16×7 f64 fitness [N, C, E, R, U, K, F] per candidate; 16 recomputed-F values (must equal FITNESS[*][6]); 16 score residuals (0 up to 6-decimal rounding) | TODO | TODO | TODO | PENDING (AK9/AK15) |
| olsl/graph-data.ts | SEED_MATRIX / SEED_TABLE | 16×4 f64 spectral seeds per candidate [gamma, phase, angleRad, seedIndex]; 10×3 f64 ten spectral seeds in seed order [gamma, phase, angleRad] | TODO | TODO | TODO | PENDING (AK15) |

### olsl/graph.ts — AssemblyScript — ACTIVE (36 symbols)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/graph.ts | N_CAND / N_FIT | i32 constants: 16 candidates, 7 fitness columns | TODO | TODO | TODO | PENDING (AK6) |
| olsl/graph.ts | tarjanIndex / tarjanStack / tarjanOnStack / tarjanIdx / tarjanLow / tarjanComps | mutable Tarjan DFS state: index counter, stack, on-stack flags, discovery indices, low-link values, found components | TODO | TODO | TODO | PENDING (AK6) |
| olsl/graph.ts | tarjanStrongconnect / scc | one recursive Tarjan strongconnect step over ADJACENCY; reset state, run over all 16 nodes, sort components by lowest member, return SCCs | TODO | TODO | TODO | PENDING (AK6) |
| olsl/graph.ts | componentOf / condensedDag | map each candidate to its component id; condensed DAG adjacency (component × component), dropping self-loops and intra-component edges | TODO | TODO | TODO | PENDING (AK7) |
| olsl/graph.ts | topoOrder | deterministic topological order via Kahn's algorithm, lowest index first at each step (partial order if a cycle exists) | TODO | TODO | TODO | PENDING (AK8) |
| olsl/graph.ts | fitnessInRange / fitnessMatchesRecomputed / residualsZero | true iff every FITNESS value is in [0,1]; true iff every FITNESS[i][6] matches RECOMPUTED_F[i] within 1e-6; true iff every SCORE_RESIDUAL[i] is within 5e-7 and equals FITNESS[i][6] − RECOMPUTED_F[i] within 1e-12 | TODO | TODO | TODO | PENDING (AK9) |
| olsl/graph.ts | Sobol / constructor / next | 2-D Sobol sequence (Gray code): v1 Van der Corput direction numbers, v2 from primitive polynomial x²+x+1 (1/2, 3/4); next point in [0,1)² | TODO | TODO | TODO | PENDING (AK10) |
| olsl/graph.ts | SEARCH_LAMBDA / SEARCH_STEP0 / SEARCH_ETA0 | f64 constants: drift penalty 0.5, initial perturbation step 0.25, initial gradient-ascent step 0.1 | TODO | TODO | TODO | PENDING (AK11) |
| olsl/graph.ts | SearchEpoch / SearchResult (+ constructors) | one search epoch's record (epoch, alive, best, bestScore); full search result (seed, epochs, survivors, best, bestScore) | TODO | TODO | TODO | PENDING (AK11) |
| olsl/graph.ts | sign / search | sign of an f64 (1.0/−1.0/0.0); spectral search: perturb survivors from zeta zeros or Sobol, one gradient-ascent step toward the seed, score F − LAMBDA·(|dGamma|+|dPhase|), contract by dropping survivors below the median score | TODO | TODO | TODO | PENDING (AK11) |
| olsl/graph.ts | dotHeader / dotDag / dotScc / dotTensor / dotSearch / dotContraction / dotOracle / dotJit | DOT string builders: digraph header (rankdir=LR, monospace box nodes); dependency DAG; SCC graph with multi-node cycles as filled clusters; tensor relationships; one search trajectory; contraction comparison; oracle verdicts; JIT instruction flow (one node per IR program line) | TODO | TODO | TODO | PENDING (AK12) |

### olsl/lisp-sources.ts — AssemblyScript (generated data) — ACTIVE (58 symbols)

Five exported string constants holding the five Lisp files verbatim
(`lower.py` output via `json.dumps`); the computational symbols are the
Lisp definitions embedded inside them.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/lisp-sources.ts | ZETA_ZEROS_LISP / SEMANTIC_IR_LISP / OPERATOR_REGISTRY_LISP / TYPE_CHECKER_LISP / ORACLE_LISP | the five Lisp files verbatim as string constants, loaded in order by the engine's reader+evaluator | TODO | TODO | TODO | PENDING (AK17/AK18/AK20) |
| olsl/lisp-sources.ts (zeta-zeros.lisp) | *zeta-zeros* / *zeta-zero-strings* / *candidate-seed* | defparameter: ten zeta-zero imaginary parts as `#(…d0)` decimals; define: ten gammas as exact decimal strings in seed order; define: candidate→seed-index alist `(zm-01 1)…(zm-16 6)`, 1-based | TODO | TODO | TODO | PENDING (AK13) |
| olsl/lisp-sources.ts (semantic-ir.lisp) | *ir-opcodes* | data table: `((const 0) (ref 1) (apply 2) (bind 3) (assert 4) (depend 5) (reduce 6) (project 7) (verify 8) (seal 9))` | TODO | TODO | TODO | PENDING (AK17) |
| olsl/lisp-sources.ts (semantic-ir.lisp) | length / assoc / member / append / append-all / map / nth / cadr / caddr | list kernel: recursive length; first pair whose car equals key (or nil); membership test; concatenation; concatenation of a list of lists; map; 0-based nth; second/third element | TODO | TODO | TODO | PENDING (AK17) |
| olsl/lisp-sources.ts (semantic-ir.lisp) | ir-opcode / ir-const / ir-ref / ir-apply / ir-bind / ir-assert / ir-depend / ir-reduce / ir-project / ir-verify / ir-seal | primitive symbol → numeric opcode (nil when unknown); ten IR node constructors `(const value)`, `(ref name)`, `(apply op . args)`, `(bind name expr)`, `(assert left right)`, `(depend candidate . reqs)`, `(reduce op coll)`, `(project expr target)`, `(verify candidate)`, `(seal candidate)` | TODO | TODO | TODO | PENDING (AK17) |
| olsl/lisp-sources.ts (semantic-ir.lisp) | candidate-seed-index / seed-gamma-string / candidate-gamma-string / zm-02-program | candidate symbol → 1-based spectral seed index (or nil); 1-based seed index (1..10) → exact decimal gamma string; candidate symbol → its seed's gamma string; ZM-02 lowered into the IR as six nodes (depend, two bind, assert, verify, seal) | TODO | TODO | TODO | PENDING (AK17) |
| olsl/lisp-sources.ts (operator-registry.lisp) | *operator-registry* / operator-entry / operator-known? / operator-arity / operator-impl | data table: ten entries `(SYMBOL IMPL ARITY DOMAIN)` with impl builtin/wasm-jit/olsl; symbol → registry entry (or nil); `#t` iff registered; registered arity (or nil); where it runs (or nil) | TODO | TODO | TODO | PENDING (AK20) |
| olsl/lisp-sources.ts (type-checker.lisp) | *projection-targets* / ir-node? / ir-check / ir-check-program / ir-well-typed? | known projection targets `(spectral residues value)`; `#t` iff x is a list headed by a known primitive; one IR node → error list `(NODE MESSAGE)`, recursing into sub-nodes (`()` = well-typed); program → concatenated error list; `#t` iff no errors | TODO | TODO | TODO | PENDING (AK18) |
| olsl/lisp-sources.ts (oracle.lisp) | mod / mod-pos / gcd / egcd / mod-inv / product | (a b) → a mod b via truncating division; a mod m in [0, m); Euclidean gcd; (G X Y) with A·X+B·Y=G; inverse of a mod m (nil when none); product of an integer list (1 for empty) | TODO | TODO | TODO | PENDING (AK2) |
| olsl/lisp-sources.ts (oracle.lisp) | map-mod-add / crt-sum / crt-reconstruct / pairwise-coprime? / pairwise-coprime-rest? / crt-check | (a b moduli) → list ((a+b) mod m) per modulus; CRT sum accumulated mod m-total at every step; unique value mod product(moduli) with the given residues; `#t` iff every pair coprime; `#t` iff m is coprime to every element of rest; `#t` iff CRT reconstruction of (a+b) residues equals (a+b) mod M (false for non-coprime) | TODO | TODO | TODO | PENDING (AK2) |
| olsl/lisp-sources.ts (oracle.lisp) | zm-02-invariant / oracle-verify / zeta-gamma-matches? | ZM-02 invariant in IR form (assert comparing crt-reconstruct against mod); (candidate a b moduli) → `#t`/`#f` (`#t` only for zm-02 via crt-check); (seed-index gamma-string) → `#t` iff the gamma string equals the stored decimal for that 1-based seed index | TODO | TODO | TODO | PENDING (AK2) |

### olsl/lisp.ts — AssemblyScript — ACTIVE (79 symbols)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/lisp.ts | T_NIL / T_BOOL / T_INT / T_SYM / T_STR / T_CONS / T_CLOSURE / T_BUILTIN / T_ERROR (0–8) | value-tag constants for the Val model | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | B_CONS..B_GT (0–14) | builtin ids matching the Rust word.rs opcodes: CONS 0, CAR 1, CDR 2, ADD 3, SUB 4, MUL 5, DIV 6, EQ 7, NULL_P 8, ATOM_P 9, LIST 10, NOT 11, PRINT 12, LT 13, GT 14 | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | Val / constructor | Lisp value type: tag, bool, i64, string, car/cdr, params, body, env, builtin id | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | NIL / mkBool / TRUE / FALSE / mkInt / mkSym / mkStr / mkCons / mkBuiltin / mkError | value constructors: singleton nil, bool, `#t`/`#f` singletons, int, symbol, string, cons, builtin, error Val holding a message | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | isError / lastError / clearError / setError / setErr | true iff tag is T_ERROR; last arithmetic/lookup error message (`""` = none); reset/set it (setErr is an internal duplicate of setError) | TODO | TODO | TODO | PENDING (AK4/AK5) |
| olsl/lisp.ts | truthy / isAtom / valEq / printVal | false only for nil and `#f`; true iff not a cons; value equality for atoms, pointer identity for cons cells; printed representation (lists capped at 10000 steps, dotted pairs with `.`) | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | checkedAdd / checkedSub / checkedMul / checkedDiv / checkedNeg | checked i64 arithmetic: result, or 0 with lastError set on overflow, division by zero, MIN/−1, or negation of MIN_VALUE | TODO | TODO | TODO | PENDING (AK5) |
| olsl/lisp.ts | stripComments / isSpace / isDelim / tokenize / isIntToken | remove `;` comments outside string literals; whitespace/delimiter tests; strip comments and return the token list (parens, quote, strings with escapes, atoms); true iff a token is an optionally-negative decimal integer literal | TODO | TODO | TODO | PENDING (AK3) |
| olsl/lisp.ts | Parser / constructor / parseExpr | recursive-descent reader over a token array; parse one expression (lists, `'` lowered to `(quote x)`, `#t`/`#f`, nil/null, integers, strings, symbols), error on malformed input | TODO | TODO | TODO | PENDING (AK3) |
| olsl/lisp.ts | parseAll / toArray / fromArray | clear the error, return all top-level forms parsed from the text; proper list → Array<Val> (error + [] for improper, too-long, or circular lists); array → list | TODO | TODO | TODO | PENDING (AK3) |
| olsl/lisp.ts | Env / constructor / lookup / define | lexical environment: map + parent; lookup searching up the parent chain (error + nil when unbound); bind name to value in this environment | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | globalEnv / noopPrint / printFn / setPrintHook | global environment (parent null); default no-op print hook; current print hook (initially noopPrint); replace the print hook used by the `print` builtin | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | builtinName / defineBuiltins | builtin id → Lisp name (`cons`, `car`, …, `>`, or `?`); define all 15 builtins in globalEnv plus `=` as an alias for `eq?` | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | needInt / applyBuiltin / applyFn | return v.n if v is an integer, else error + 0; dispatch and execute one builtin (cons/car/cdr, checked arithmetic, eq?, null?/atom?, list, not, print, </>), error Val on misuse; apply a builtin or a closure (arity-checked, child environment binding parameters), or "not a function" error | TODO | TODO | TODO | PENDING (AK4) |
| olsl/lisp.ts | evInner / evDepth / ev / runLisp / loadLispFile | evaluate one expression: self-evaluating values, symbol lookup, special forms quote/if/lambda/define/set!/begin/let/cond/and/or, otherwise a function call with evaluated arguments; current evaluator recursion depth; depth-guarded wrapper (error if depth exceeds 1000); parse code, require exactly one form, evaluate in globalEnv; parse and evaluate each top-level form in globalEnv, skipping defparameter forms (no floats/vectors), return the number of forms loaded or −1 on error | TODO | TODO | TODO | PENDING (AK4) |

### olsl/wasi.ts — AssemblyScript — ACTIVE (17 symbols)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/wasi.ts | fd_write / args_sizes_get / args_get / proc_exit / clock_time_get | declared WASI preview1 imports (fd_write, argc/argv sizes, argv, exit, monotonic clock) | TODO | TODO | TODO | PENDING (AK21) |
| olsl/wasi.ts | IOV / NWRITTEN / ARGC_PTR / ARGV_BUF_SIZE_PTR / TIME_PTR | module-level scratch cells allocated once via heap.alloc (one iovec, written-count, argc, argv-buffer-size, time) | TODO | TODO | TODO | PENDING (AK21) |
| olsl/wasi.ts | writeFd / print / printErr | write bytes to a file descriptor via a single fd_write (exit 99 on errno); write a string as UTF-8 to stdout (fd 1); to stderr (fd 2) | TODO | TODO | TODO | PENDING (AK21) |
| olsl/wasi.ts | args / exit / nowNs / memoryBytes | command-line arguments as Array<string> (argv[0] is the program name), or [] on WASI error; exit via proc_exit; monotonic clock time in nanoseconds (clock id 1), or 0 on error; current WASM linear-memory size in bytes (memory.size() × 65536) | TODO | TODO | TODO | PENDING (AK21) |

### olsl/zeros-bytes.ts — AssemblyScript (generated data) — ACTIVE (2 symbols)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/zeros-bytes.ts | ZEROS_WASM_LEN / ZEROS_WASM | i32 constant 215 (byte length of the committed module); StaticArray<u8> of the complete committed `zeta-zeros.wasm` (header, type/function/memory/export/code sections, data section holding the ten f64 zeta zeros at offset 0, 80 bytes) | TODO | TODO | TODO | PENDING (AK13) |

### olsl/build.mjs — JavaScript (Node 24, zero dependencies) — ACTIVE (13 symbols)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| olsl/build.mjs | dir / lispPath / watPath / wasmPath | directory of build.mjs; paths to zeta-zeros.lisp (source of truth), zeta-zeros.wat, zeta-zeros.wasm | TODO | TODO | TODO | PENDING (AK13) |
| olsl/build.mjs | readZeros / f64Bytes | extract the ten numbers from `(defparameter *zeta-zeros* #(…))` (strip trailing `d0`, validate finite, require exactly 10); encode values as f64 little-endian bytes in a Uint8Array | TODO | TODO | TODO | PENDING (AK13) |
| olsl/build.mjs | uleb / section / vec / strBytes | unsigned LEB128 encoding of n; WASM section as [id, uleb(len), payload]; length-prefixed vector encoding of byte arrays; UTF-8 bytes of a string length-prefixed with ULEB128 | TODO | TODO | TODO | PENDING (AK13) |
| olsl/build.mjs | buildWasm / buildWat | build the complete zeta-zeros.wasm as a Uint8Array (type/function/memory/export/code/data sections; exports memory, zero(i), zero-count(), seed-gamma(i); data segment is the ten f64s at offset 0); return the WAT text for the same module (data at (i32.const 0), zero 0-based, zero-count returns 10, seed-gamma 1-based trapping outside 1..10) | TODO | TODO | TODO | PENDING (AK13) |
| olsl/build.mjs | buildZetaZeros | read zeta-zeros.lisp, call readZeros, build WAT + WASM, write both files, return {zeros, wat, wasm}; top-level entry calls it when run directly and logs the byte count and the ten zero values | TODO | TODO | TODO | PENDING (AK13) |

### ~/workspace/.scratch/zeta/lower.py — Python (stdlib only) — ACTIVE, external (32 symbols)

Outside the repo (a fresh clone cannot rebuild without it). This is the
pipeline the directive orders replaced by Janet in full.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| lower.py | ROOT / RDF / ZM / tree / root / descs / triples | repo root path; RDF namespace string; ontology namespace string; parsed OWL ElementTree; document root; every rdf:Description indexed by about URI, by #fragment, and by bare fragment; total child-element count across all descriptions | TODO | TODO | TODO | PENDING |
| lower.py | resolve / lit / res | resolve a rdf:resource value to its Description element (KeyError when unresolved); stripped text of a literal-valued ZM:tag child (asserted to exist and be non-empty); Description element reached through a resource-valued ZM:tag child (asserted to exist and be a resource) | TODO | TODO | TODO | PENDING |
| lower.py | cands / ids / idx / adj / edges | candidate descriptions keyed by candidateId text; 16 candidate IDs sorted (asserted to be exactly 16); candidate ID → 0-based index; 16×16 reportedDependsOn adjacency (row = source, col = target, 1 = edge); total edge count (sum of adj) | TODO | TODO | TODO | PENDING |
| lower.py | fit / recomp / resid / seeds | 16×7 fitness rows [N, C, E, R, U, K, F] from each candidate's linked Fitness individual; 16 recomputed-F values; 16 score-residual values; 16×4 seed rows [gamma, phase, angleRad, seedIndex] from each candidate's linked SpectralSeed individual | TODO | TODO | TODO | PENDING |
| lower.py | res_name / verdicts / statuses / seed_rows / seed_table | fragment (last URI component) of a resource-valued property (e.g. ADMIT); 16 reported verdicts via res_name on hasReportedVerdict; 16 independent statuses (literal independentStatus); seed index (1..10) → [gamma, phase, angleRad] rows; the ten seed rows in seed order 1..10 | TODO | TODO | TODO | PENDING |
| lower.py | ts_f64 / mat / strarr | shortest round-trip decimal string for a float (exact for f64); TypeScript source text for an exported StaticArray<StaticArray<typ>> constant; TypeScript source text for an exported StaticArray<string> constant | TODO | TODO | TODO | PENDING |
| lower.py | out / lisp_files / parts / wasm / zb | assembled graph-data.ts text (header comment + nine exported constants), written to olsl/graph-data.ts; the five Lisp filenames; assembled lisp-sources.ts text (header + one exported string constant per Lisp file, verbatim via json.dumps), written to olsl/lisp-sources.ts; committed zeta-zeros.wasm bytes read from disk (asserted to be exactly 215 bytes); assembled zeros-bytes.ts text (header + ZEROS_WASM_LEN + ZEROS_WASM byte array), written to olsl/zeros-bytes.ts | TODO | TODO | TODO | PENDING |

## §3 — PRESERVED originals (Rust, JavaScript, Python — the 999-file reference)

All symbols PENDING unless noted. The Rust Lisp machine (K51–K58, K67,
K81) overlaps functionally with the K1 Janet translation, but the K1
translation was verified against the **Clojure** original
(`clojure/ahmad_lisp_machine.clj`), not against this Rust implementation
(different depth limit: Janet 1000 vs Rust `MAX_DEPTH` 512; different
error model: Janet error values vs Rust `EvalError`; different parser:
Janet lowers `'` to `(quote …)` while the Rust `parse()` path drops the
quoted expr). Equivalence is NOT demonstrated — the Rust symbols stay
PENDING until it is.

### backend/lisp-rs/ (15 files) — kernels K51–K58, K67, K81

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/lisp-rs/word.rs | Tag::Nil / Bool / Integer / Symbol / Cons / Closure / Agent / Trust / Builtin / Str | tag discriminants 0–9 for the Word value model | TODO | TODO | TODO | PENDING (K54; candidate: janet/lisp-machine.janet tagged structs — equivalence not demonstrated) |
| backend/lisp-rs/word.rs | Word::Nil / Bool / Int / Symbol / Cons / Closure / Agent / Trust / Builtin / Str | value variants of the Lisp word model | TODO | TODO | TODO | PENDING (K54) |
| backend/lisp-rs/word.rs | Word::tag | &self → Tag discriminant | TODO | TODO | TODO | PENDING (K54) |
| backend/lisp-rs/word.rs | Word::is_nil | &self → true only for Nil | TODO | TODO | TODO | PENDING (K54) |
| backend/lisp-rs/word.rs | Word::is_truthy | &self → false only for Nil and Bool(false) | TODO | TODO | TODO | PENDING (K54) |
| backend/lisp-rs/word.rs | Word::is_atom | &self → true for everything except Cons | TODO | TODO | TODO | PENDING (K54) |
| backend/lisp-rs/word.rs | Word::fmt (Display) | renders each variant (nil, #t/#f, decimal, sym#id, pointer pair, #<closure>, #<builtin:n>, str#id) | TODO | TODO | TODO | PENDING (K54; candidate: janet/lisp-machine.janet word-str) |
| backend/lisp-rs/word.rs | SymbolTable::new / intern / name / intern_str / str_val | bidirectional intern maps (name ↔ u32 id) for symbols and string literals | TODO | TODO | TODO | PENDING (K54; candidate: janet/lisp-machine.janet make-symtab/intern!/sym-name) |
| backend/lisp-rs/word.rs | builtins::CONS..GT (0–14) | opcode table: CONS 0, CAR 1, CDR 2, ADD 3, SUB 4, MUL 5, DIV 6, EQ 7, NULL_P 8, ATOM_P 9, LIST 10, NOT 11, PRINT 12, LT 13, GT 14 | TODO | TODO | TODO | PENDING (K51; candidate: janet/lisp-machine.janet builtin-names) |
| backend/lisp-rs/env.rs | EnvStore::new / global_id / extend / get / define / set / frame / mark_roots / default | frame-id → EnvFrame store; parent-chain lookup, define-in-frame, set-via-parent-walk, GC root marking | TODO | TODO | TODO | PENDING (K54; candidate: janet/lisp-machine.janet make-env/extend-env!/bind!/lookup) |
| backend/lisp-rs/env.rs | mark_word | (word, heap) → marks heap pointers inside a Word (Cons car+cdr, Closure params+body) | TODO | TODO | TODO | PENDING (K54) |
| backend/lisp-rs/heap.rs | Heap::new / alloc / get / get_mut / mark / sweep / len / free_count / alloc_count / gc_count / stats / default | mark-and-sweep heap: cell vec, mark bits, free-list reuse, lifetime counters | TODO | TODO | TODO | PENDING (K53) |
| backend/lisp-rs/eval.rs | EvalError (Unbound / TypeError / Arity / BadPtr / DivZero / StackOverflow / Parse) | error enum for the evaluator | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | MAX_DEPTH (= 512) | const recursion-depth limit for Evaluator::eval | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::new / eval / eval_inner | (expr, frame_id) → Result<Word, EvalError>; depth-guarded dispatch | TODO | TODO | TODO | PENDING (K51; candidate: janet/lisp-machine.janet evaluate — depth limit differs: 512 vs 1000) |
| backend/lisp-rs/eval.rs | Evaluator::eval_quote | args_ptr → first list element unevaluated | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_if | (args_ptr, frame_id) → condition then then/else branch | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_lambda | (args_ptr, frame_id) → Closure {params, body, env_id} | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_define | evaluates value, env.define in frame_id, returns symbol | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_set | evaluates value, env.set via parent-chain search, returns Nil | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_begin | evaluates exprs in order, returns last value | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_let | child frame, bindings evaluated in outer frame, body in child | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_cond | first truthy clause (or `else`) → its body value | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_and / eval_or | short-circuiting and/or over arg exprs | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::eval_args | args_ptr → Vec<Word> of evaluated args in order | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::apply | (func, args) → Builtin → apply_builtin; Closure → param-bind + body eval; else TypeError | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::bind_params | (params, args, frame_id) → binds first param to first arg only (simplified; remaining params unbound) | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::apply_builtin | opcode dispatch: CONS/CAR/CDR/ADD/SUB/MUL/DIV/EQ/NULL_P/ATOM_P/NOT/LT/GT/LIST/PRINT | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/eval.rs | Evaluator::list_head / make_list | heap cons-cell deref / build heap-allocated proper list from tail | TODO | TODO | TODO | PENDING (K51) |
| backend/lisp-rs/parser.rs | parse | (input, symbols) → Word tree, no heap allocation | TODO | TODO | TODO | PENDING (K52; candidate: janet/lisp-machine.janet parse — Rust parse() quote path is BROKEN: `'` arm drops the quoted expr) |
| backend/lisp-rs/parser.rs | tokenize | input → Vec<String> tokens (string-aware, quote-preserving) | TODO | TODO | TODO | PENDING (K52; candidate: janet/lisp-machine.janet tokenize) |
| backend/lisp-rs/parser.rs | parse_expr | (tokens, pos, symbols) → Word; dispatches on token kind | TODO | TODO | TODO | PENDING (K52) |
| backend/lisp-rs/parser.rs | parse_list | parses elements until `)`, encodes via Word::from_vec_raw | TODO | TODO | TODO | PENDING (K52) |
| backend/lisp-rs/parser.rs | Word::from_vec_raw | items → nested Cons(0,0) placeholders (items DISCARDED) | TODO | TODO | TODO | PENDING (K52; broken by design — parse_and_alloc is the real path) |
| backend/lisp-rs/parser.rs | builtin_for | name → Option<u8> opcode | TODO | TODO | TODO | PENDING (K52) |
| backend/lisp-rs/parser.rs | parse_and_alloc / parse_and_alloc_expr / parse_and_alloc_list | (input, symbols, heap) → heap-allocated Word; the CORRECT parse path (quote lowers to Cons(quote, Cons(quoted, Nil))) | TODO | TODO | TODO | PENDING (K52; candidate: janet/lisp-machine.janet parse) |
| backend/lisp-rs/machine.rs | LispMachine::new / with_agent / restore / default | fresh machine (Heap, SymbolTable, EnvStore, WorldVault, tick 0, agent "METATRON"); restore from WorldDump | TODO | TODO | TODO | PENDING (K81; candidate: janet/lisp-machine.janet make-machine) |
| backend/lisp-rs/machine.rs | LispMachine::eval_str / eval_expr | input string → parse_and_alloc + eval; expr → eval in global frame | TODO | TODO | TODO | PENDING (K81; candidate: janet/lisp-machine.janet machine-eval!) |
| backend/lisp-rs/machine.rs | LispMachine::checkpoint | (reason) → seals WorldDump to vault chain, tick++, returns seal hash | TODO | TODO | TODO | PENDING (K55) |
| backend/lisp-rs/machine.rs | LispMachine::gc | () → marks env roots, sweeps heap, returns freed count | TODO | TODO | TODO | PENDING (K81) |
| backend/lisp-rs/machine.rs | LispMachine::display / display_depth / display_list_tail | Word → human-readable string (depth cap 32, dotted pairs) | TODO | TODO | TODO | PENDING (K81; candidate: janet/lisp-machine.janet word-str) |
| backend/lisp-rs/machine.rs | LispMachine::install_builtins | defines 16 name→opcode pairs in the global env frame | TODO | TODO | TODO | PENDING (K81) |
| backend/lisp-rs/world.rs | WorldDump::new / compute_seal / verify / to_bytes / from_bytes | snapshot (tick, heap stats, prev_seal, agent) with SHA-256 seal over JSON fingerprint | TODO | TODO | TODO | PENDING (K55) |
| backend/lisp-rs/world.rs | WorldVault::new / seal_dump / latest / at_tick / chain_length / verify_chain / tick_count / default | append-only vault: seal dump to chain, query by tick, verify chain | TODO | TODO | TODO | PENDING (K55) |
| backend/lisp-rs/repl.rs | Repl::new / run / eval_line / default | stdin REPL: `λ> ` prompt, `(quit)` exits, `seal!` checkpoints, `stats` reports tick/heap/chain | TODO | TODO | TODO | PENDING (K67; candidate: janet/lisp-machine.janet main) |
| backend/lisp-rs/lisp_bin.rs | main | () → creates Repl and runs it (binary entry point) | TODO | TODO | TODO | PENDING (K67) |
| backend/lisp-rs/forge.rs | ConflictType::{Incompatible, Contradictory, Silent} / entropy_weight | conflict kinds with entropy weights 1.0 / 0.6 / 0.4 | TODO | TODO | TODO | PENDING (K56) |
| backend/lisp-rs/forge.rs | CollisionRecord::compute_seal | (id, pair, hash, type, winner, entropy, ts) → 64-char hex seal via decision_seal | TODO | TODO | TODO | PENDING (K56) |
| backend/lisp-rs/forge.rs | ForgeRegistry::new / record / pair_history / pair_entropy / total_collisions / recent / audit | append-only collision registry; entropy_cost = weight × log2(count+1); seal audit | TODO | TODO | TODO | PENDING (K56) |
| backend/lisp-rs/forge_engine.rs | GenerationKind::{Structure, Economy, Ecosystem, Social, Infrastructure, Conflict, Event} | generation kinds | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/forge_engine.rs | EconomicRuleKind::{Tax, Tariff, Subsidy, InterestRate, ExchangeRate, ResourceCap} | economic rule kinds | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/forge_engine.rs | SettlementPressure::highest_priority | &self → kind of the largest pressure (density→Social, trade→Economy, conflict→Conflict, scarcity→Infrastructure, momentum→Structure) | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/forge_engine.rs | ForgeRequest::new / now | (intent, kind, district, requester) → sealed request ("FREQ-<12 hex>") | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/forge_engine.rs | ForgeEngine::new / parse_intent / execute / default | intent → classified request → dispatched build_* → sealed output ("WORM-FORGE-<16 hex>") | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/forge_engine.rs | ForgeEngine::build_economy / build_structure / build_social / build_conflict / build_ecosystem / build_infrastructure / build_event | &ForgeRequest → (WorldShard, Vec<ObjectDna>, Vec<EconomicRule>, String) per kind | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/forge_engine.rs | ForgeEngine::classify_intent | intent string → GenerationKind via keyword priority order | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/forge_engine.rs | ForgeEngine::extract_rate / name_from_intent | parse "<n>% <keyword>" rate / first ≤3 words >3 chars as name | TODO | TODO | TODO | PENDING (K57) |
| backend/lisp-rs/holyc_interp.rs | HolyCValue::{Int, Str, Void} / fmt (Display) | HolyC value model + rendering | TODO | TODO | TODO | PENDING (K58) |
| backend/lisp-rs/holyc_interp.rs | HolyCInterp::new / exec / exec_lines / inject_var / eval_stmt / eval_expr / to_i64 / seal_log | mini-interpreter: Print / FreqAnchor / JitCompile / assignment / binary arithmetic (+ - * / %); SHA-256-sealed log | TODO | TODO | TODO | PENDING (K58) |
| backend/lisp-rs/holyc_interp.rs | strip_call / split_assign / find_binop / short_hash | `name(...)` unwrap / first-`=` split / rightmost-binop find / SHA-256 first 8 hex | TODO | TODO | TODO | PENDING (K58) |
| backend/lisp-rs/holyc_mod.rs | pub mod interp | module declaration only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/lisp-rs/lib.rs | pub mod lisp / pub mod holyc | module declarations only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/lisp-rs/mod.rs | pub mod word/heap/env/eval/parser/world/machine/repl + pub use re-exports | module declarations + re-exports only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |

Tests in `backend/lisp-rs/` (verification symbols, not runtime computation):
`forge.rs`: record_is_sealed, pair_is_canonical, entropy_grows_with_collisions,
audit_passes_on_clean_registry, total_collisions_count; `forge_engine.rs`:
test_parse_economy_intent, test_forge_builds_economy_shard,
test_forge_conflict_arena, test_settlement_pressure_priorities;
`holyc_interp.rs`: test_print, test_arithmetic, test_assign_and_read,
test_freq_anchor; `machine.rs`: test_integer_eval, test_addition,
test_define_and_lookup, test_if_true, test_if_false, test_lambda,
test_checkpoint_and_chain, test_nested_arithmetic, test_cons_car_cdr,
test_display; `world.rs`: test_world_dump_seal, test_vault_chain. All
PENDING (Rust tests; no Janet equivalent yet — the Janet K1 test suite
covers the Clojure machine, not this Rust machine).

### backend/snap-os/ (33 files) + native/ (3 files) — kernels K76–K87, K88–K101

All symbols PENDING unless noted. Test functions are listed per file
after each table (verification symbols, not runtime computation).

#### backend/snap-os/bifrost-policy/src/lib.rs — kernels K76

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/snap-os/bifrost-policy/src/lib.rs | PolicyState / policy_decide / enforce | runtime state holding `worm: &WormFs`; true iff CapTransfer policy_cid is zero or sealed, JitCompile soulir_cid is sealed, or ContextHandoff context_cid (and optional summary_cid) is sealed; Ok if policy_decide is true, else Err with debug-formatted payload | TODO | TODO | TODO | PENDING (K76) |
| backend/snap-os/bifrost-policy/src/lib.rs | PolicyViolation / fmt (Display) / impl Error | error type holding the payload string; Display renders "policy violation: {payload}"; marked as an error type, no methods | TODO | TODO | TODO | PENDING (K76) |

Tests: `worm` helper; `cap_transfer_allowed_for_zero_policy_cid`,
`cap_transfer_blocked_when_policy_not_in_worm`,
`cap_transfer_allowed_when_policy_sealed`,
`jit_compile_allowed_when_soulir_sealed`,
`jit_compile_blocked_when_soulir_missing`,
`context_handoff_blocked_when_context_missing`,
`context_handoff_allowed_when_context_sealed_no_summary`,
`context_handoff_blocked_when_summary_missing`,
`context_handoff_allowed_when_both_sealed`. All PENDING.

#### backend/snap-os/bifrost/src/ — kernels K77

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/snap-os/bifrost/src/append.rs | FLUSH_BATCH / FLUSH_TIMEOUT / SealRequest | consts: max 1024 events drained per writer batch, max 100ms wall time before a partial batch is flushed; seal request holding an EventPayload and an optional oneshot reply channel | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/append.rs | AppendQueue::push / push_sync / head / queue_depth | fire-and-forget enqueue with no reply channel; enqueue and block until committed, returning the event CID; current chain head from the shared RwLock; pending uncommitted queue length | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/append.rs | BifrostWriter::start / shutdown / head | seal genesis if empty, spawn the `bifrost-writer` drain thread, return writer + queue handle; set stop flag and join the writer thread; the writer's view of the chain head | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/append.rs | drain_loop / open_writer | writer-thread loop: drain up to 1024 events or 100ms, seal each via seal_payload, update head, reply, flush remainder on stop; open a Bifrost at root and start a writer on it | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/bin/bifrost.rs | main / parse_flags / cid_flag | CLI entry: parse argv, dispatch seal/verify/head, exit 1 on missing/unknown command; parse `--key value` pairs into a map, skipping unpaired tokens; read a named flag as a hex CID, exit 1 if missing or invalid | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/bin/bifrost.rs | cmd_seal / cmd_verify / cmd_head | open chain (auto-genesis if empty), seal a cap_transfer or jit_compile event from flags (optionally sealing a `--policy-file` blob first), print the CID, exit 1 on error; open chain, resolve head from `--head` or DAG head, run verify_chain, print head/height/event count and OK/FAIL, exit 1 on error and 2 on verification failure; open chain and print the DAG head CID, exit 1 if empty or on error | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/dag.rs | KEY_HEAD / KEY_HEIGHT | sled keys `__head__` (chain-head CID) and `__height__` (chain height) | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/dag.rs | DagStore::open / insert / get / head / height | open/create a sled DB and its `events` tree at path; idempotently insert a pre-verified event plus head and height in one sled batch and flush; deserialize the event JSON for a CID, or None if absent; read and hex-decode the stored head CID, or None if empty; read the big-endian u64 height, or 0 if unset (errors on malformed 8-byte value) | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/dag.rs | DagStore::contains / walk_from / event_count | true iff the CID key exists in the events tree; walk `prev` links from head to genesis, returning CIDs newest-first, stopping at the first missing event; count stored events excluding the head/height keys via an O(n) scan (test-only) | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/error.rs | BifrostError variants (Io / Json / Sled / CidMismatch / WormViolation / NotFound / BadSignature / BrokenChain / GenesisExists / EmptyChain / Serialize) | single error type for the bifrost crate: wrapped io/json/sled errors; CID mismatch with expected/computed strings; attempted overwrite of a sealed blob; blob/event not found; Ed25519 signature failure; `prev` missing from the DAG; genesis already exists; chain has no genesis; serialization failure | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/error.rs | BifrostResult<T> | type alias `Result<T, BifrostError>` | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/event.rs | Cid::of / as_bytes / to_hex / from_hex / fmt (Debug + Display) | blake3 hash of bytes as the CID; raw 32-byte hash; hex-encode; hex-decode a 64-char string (error on bad hex or wrong length); Debug as `Cid(<first 12 hex>)`, Display as the full hex string | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/event.rs | Sig::as_bytes / to_hex / fmt (Debug); PubKey::to_hex / fmt (Debug) | raw 64-byte signature; hex-encode; Debug as `Sig(<first 16 hex>…)`; hex-encode the 32-byte verifying key; Debug as `PubKey(<first 12 hex>)` | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/event.rs | EventPayload::CapTransfer / JitCompile / ContextHandoff; CanonicalEnvelope | capability transfer event {from, to, cap_hash, policy_cid}; JIT-compile event {soulir_cid, wasm_cid, opt_level, gas_estimate}; lossless agent session-handoff event {from_agent, to_agent, context_cid, epoch, schema_version, summary_cid}; crate-private deterministic JSON structure {height, timestamp, prev, pubkey, payload} hashed to produce the event CID | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/event.rs | Event::canonical_bytes / verify_cid / verify_sig / verify | serialize the canonical envelope (excluding the CID itself) to JSON bytes; error CidMismatch unless blake3(canonical_bytes) == cid; verify the Ed25519 signature over the CID under pubkey, error BadSignature on failure; run verify_cid then verify_sig | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/event.rs | hex_array_32::serialize / deserialize; hex_array_64::serialize / deserialize | serde: serialize a 32-byte array as a hex string / deserialize a hex string to a 32-byte array (error on bad hex or wrong length); same for 64-byte arrays | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/lib.rs | pub mod append/dag/error/event/seal/verify/worm | module declarations only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/bifrost/src/seal.rs | Bifrost::open / open_with_key / pubkey / pubkey_cid | create dag/worm dirs, generate a fresh Ed25519 key, seal the verifying key into WORM; same with a supplied signing key; the local node's verifying key; blake3(verifying_key_bytes) | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/seal.rs | Bifrost::seal_genesis / seal_cap_transfer / seal_jit_compile / seal_context_handoff / seal_payload | seal a zero-CID CapTransfer genesis event at height 0 (error GenesisExists if a head exists); require policy_cid sealed in WORM and a head, then commit a CapTransfer at height+1; require soulir_cid sealed and a head, then commit a JitCompile at height+1; require context_cid (and optional summary_cid) sealed and a head, then commit a ContextHandoff at height+1; commit an arbitrary pre-constructed payload at the next height (height 0 if no head) | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/seal.rs | Bifrost::commit / require_head / seal_pubkey_into_worm / unix_now | build canonical bytes, hash to CID, sign, self-verify, seal event JSON as a WORM blob (tolerating WormViolation), insert into DAG; return head CID or EmptyChain; seal verifying-key bytes into WORM, silently ignoring WormViolation; current Unix epoch seconds | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/verify.rs | VerifyReport / verify_chain / verify_event / check_worm_containment | full-chain verification result {head, event_count, height, chain, errors, ok}; walk head-to-genesis checking CID, signature, chain continuity, height monotonicity, and WORM containment, collecting errors; check CID, signature, and WORM containment for one event in isolation, returning error strings; append errors when a payload's policy_cid/soulir_cid/context_cid/summary_cid is not sealed (skipping zero policy_cid for genesis) | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/worm.rs | BlobMeta | sled metadata record per sealed blob {cid, len, sealed_at, sealed_by_pubkey} | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/worm.rs | WormFs::open / seal_blob / read_blob / meta / is_sealed / blob_count / blob_path | create blobs/ and meta/ dirs and open the sled metadata DB; hash bytes to CID, reject duplicates with WormViolation, write the blob file, mark it read-only, store BlobMeta, return CID; read a sealed blob (error NotFound if absent, CidMismatch if contents no longer hash to the CID); stored metadata without reading blob data; true iff the CID exists in the metadata DB; number of sealed blobs; CID → `blobs/<first 2 hex>/<hex>.bin` | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/src/worm.rs | make_immutable / unix_now | set a file read-only via permissions; current Unix epoch seconds | TODO | TODO | TODO | PENDING (K77) |
| backend/snap-os/bifrost/tests/genesis_fixture.rs | make_chain | helper building genesis + CapTransfer (policy from `../policy/cap_transfer.pl`) + JitCompile, asserting heights 0/1/2 and payload fields along the way | TODO | TODO | TODO | PENDING (K77) |

Tests in `backend/snap-os/bifrost/`: `append.rs`: `zero_cid`,
`cap_transfer_payload`, `writer_seals_genesis_on_start`,
`push_sync_commits_event`, `push_fire_and_forget_eventually_commits`,
`shutdown_flushes_remaining`; `dag.rs`: `make_genesis`, `make_next`,
`insert_and_get`, `head_tracks_latest`, `walk_reconstructs_chain`,
`idempotent_insert`; `event.rs`: `dummy_cid`, `make_cap_transfer_event`,
`cid_deterministic`, `cid_hex_roundtrip`, `event_verify_cid_passes`,
`event_verify_sig_passes`, `event_verify_cid_fails_on_tamper`,
`event_serialise_roundtrip`; `seal.rs`: `make_bifrost`,
`seal_genesis_succeeds`, `double_genesis_fails`,
`cap_transfer_requires_policy_in_worm`,
`cap_transfer_succeeds_with_sealed_policy`, `jit_compile_seals_chain`,
`chain_grows_monotonically`, `event_is_worm_sealed_after_commit`,
`context_handoff_requires_context_in_worm`,
`context_handoff_requires_summary_in_worm_if_provided`,
`context_handoff_succeeds_without_summary`,
`context_handoff_succeeds_with_summary`,
`context_handoff_chains_after_cap_transfer`; `verify.rs`: `build_chain`,
`verify_clean_chain_passes`, `verify_genesis_only`,
`chain_order_is_newest_first`, `verify_single_event_clean`; `worm.rs`:
`seal_and_read_roundtrip`, `cid_is_deterministic`,
`worm_violation_on_duplicate`, `not_found_on_unknown_cid`,
`meta_records_length`, `is_sealed_reflects_state`;
`genesis_fixture.rs`: `genesis_chain_verifies_clean`,
`all_events_have_valid_cids`, `all_events_have_valid_sigs`,
`worm_contains_all_event_blobs`, `worm_read_verifies_integrity`,
`concurrent_append_grows_chain`. All PENDING.

#### backend/snap-os/context-hydrator/src/lib.rs — kernels K79

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/snap-os/context-hydrator/src/lib.rs | ContextSnapshot::new | (soul id) → empty snapshot with current timestamp, height 0, no funcs/results, null custom JSON | TODO | TODO | TODO | PENDING (K79) |
| backend/snap-os/context-hydrator/src/lib.rs | ContextHydrator::new / hydrate / get / freshen / age_seconds / is_stale / now_secs | construct an empty hydrator; insert/replace the snapshot for a soul id; return a clone of the stored snapshot, or None; refresh timestamp and upsert one key in the snapshot's `custom` JSON object (converting non-object custom to an object); now minus snapshot timestamp, saturating, or None if unknown; true iff age >= max_age_secs, or the soul is unknown; current Unix epoch seconds | TODO | TODO | TODO | PENDING (K79) |

Tests: `snap` helper; `hydrate_and_retrieve`, `freshen_updates_key`,
`stale_after_threshold`, `unknown_soul_returns_none`. All PENDING.

#### backend/snap-os/craft-crypto/src/ — kernels K80

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/snap-os/craft-crypto/src/emoji.rs | EmojiToken variants (Number / NumberF / BinOp / CapGate / Call / Alloc / Load / Store / Jump / JumpIf / Ret / Stream / PolicyCheck / Seal / ReadOnly) | emoji token model: 🔢 i64 literal, 🔣 f64 literal (reserved), operator, 🔑 capability-gate (slot, rights), ⚡ call (func index), 🏗️ alloc (size, type_tag), 📤 load, 📦 store, ➡️ jump, ❓ conditional jump, ↩️ return, 🌊 telemetry (semantic-only), 🧠 policy (semantic-only), 🔒 seal-hint (semantic-only), 🔓 downgrade-rights (semantic-only) | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/emoji.rs | EmojiToken::to_sigil_op | &EmojiToken → Option<SigilOp>; lowers a token to a SigilOp, or None for Stream/PolicyCheck/Seal/ReadOnly | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/emoji.rs | EmojiScript::compile / Dialect::compile for EmojiScript | lex emoji source and lower it to a SoulFunc named `emoji_fn_<input_hash>`; trait impl delegating to the associated compile | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/emoji.rs | pop_push_val / lex | pop the most recent Push(n) value, error InvalidEmoji if the last op is not a Push; grapheme lexer translating 🔢 literals, zero-arg ops, and arg-consuming ops (args are preceding 🔢 pushes popped in reverse) into SigilOps; errors on unknown grapheme or empty program | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/lib.rs | BinOp variants (Add / Sub / Mul / Div / And / Or / Xor / FAdd / FSub / FMul / FDiv); BinOpKind | integer/float operator enum; type alias for BinOp (Nemotron alias) | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/lib.rs | SigilOp variants (Push / PushF / BinOp / Jump / JumpIf / CapGate / Call / Ret / Alloc / Load / Store) | sigil IR: push i64/f64 constant, binary op, unconditional/conditional jump, capability gate (slot, rights), call by index, return, allocate (size, type_tag), load/store at offset | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/lib.rs | SigilProgram::new / lower | wrap ops in a program; lower ops via lower_op into a SoulFunc with no params, I64 return, no locals | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/lib.rs | Dialect::compile | trait method (&self, &str) → Result<SoulFunc, CraftError>; compile dialect source to a SoulFunc | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/lib.rs | CraftError variants (InvalidEmoji / EmptyProgram / InvalidNumber / UnknownBlock / InvalidBlockArgument / InvalidJson) | error enum: invalid emoji grapheme, empty program, invalid numeric literal, unknown Scratch block, missing/invalid block argument, wrapped serde_json error | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/lib.rs | compile_and_seal / input_hash / lower_op | compile via a dialect then seal a JitCompile event via the bridge and return the func; FNV-1a 64-bit hash of input bytes formatted as 16 hex digits; map each SigilOp to its SoulVM Instruction (Push→I64Const, BinOps→I64/F64 ops, Jump→Br, CapGate→CapCheck, etc.) | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/poet.rs | PoetCode::compile / parse_number / slot_ordinal | compile Shakespearean verse lines to a SoulFunc named `poet_<input_hash>`: Speak→Return, Guard→CapCheck slot ordinal rights 0x01, Push+number→I64Const, add/subtract/multiply/divide→I64 ops; errors EmptyProgram on empty input; parse number words one..ten or Arabic numerals, stripping trailing punctuation; find `slot` then map first/second/third/fourth (or word/number) to 0..3, default 0 | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/scratch.rs | ScratchBlocks::compile / Dialect::compile for ScratchBlocks | parse Scratch JSON into a linked Block chain, walk it to SigilOps, lower to a SoulFunc named `scratch_fn_<input_hash>`; trait impl delegating to the associated compile | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/scratch.rs | Block | deserialization struct {opcode (from "type"), args, next: Option<Box<Block>>}; one linked Scratch block | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/scratch.rs | walk / value_arg / i64_arg / u32_arg / u8_arg / usize_arg / invalid_arg | map one block opcode (const/add/sub/mul/div/cap_check/call/alloc/load/store/return/jump/jump_if) to a SigilOp and recurse into `next`; errors UnknownBlock otherwise; return arg at index or InvalidBlockArgument; extract an i64/u32/u8/usize arg or InvalidBlockArgument; build InvalidBlockArgument for the block/index | TODO | TODO | TODO | PENDING (K80) |
| backend/snap-os/craft-crypto/src/sigil.rs | Sigil (empty unit struct) | file contains only the empty unit struct with no fields, methods, impls, or functions | TODO | TODO | TODO | OUT OF SCOPE (no computational symbols) |

Tests in `backend/snap-os/craft-crypto/`: `emoji.rs`:
`compiles_arithmetic_program`, `compiles_cap_check`,
`compiles_alloc_and_call`, `rejects_unknown_grapheme`,
`rejects_empty_program`; `lib.rs`: `lowers_all_sigil_ops`; `poet.rs`:
`compile` helper, `compiles_add_couplet`, `rejects_empty_verse`,
`guard_line_emits_cap_check`; `scratch.rs`: `compiles_linked_blocks`,
`compiles_operands`, `rejects_unknown_block`. All PENDING.

#### backend/snap-os/silverback/src/ — kernels K82, K87

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/snap-os/silverback/src/capability/cnode.rs | CapPtr; CapType variants (Null=0 / Untyped=1 / CNode=2 / Tcb=3 / Endpoint=4 / Notification=5 / Frame=6 / PageTable=7 / AsidPool=8 / IrqControl=9 / IrqHandler=10 / SoulCap=11 / BifrostCap=12 / DeviceCap=13) | index into a CNode slot; capability-type discriminants (seL4-style + SoulCap/BifrostCap/DeviceCap) | TODO | TODO | TODO | PENDING (K87) |
| backend/snap-os/silverback/src/capability/cnode.rs | Cap::NULL / is_null; CapError variants (InvalidSlot / SlotOccupied / NullCap / InsufficientRights / AlreadySealed) | all-zero null capability (Null type, id 0, Rights::NONE, badge 0, unsealed); true iff cap_type is Null; slot index out of bounds; insert into a non-null slot; operation on a null capability; rights check failed; capability already sealed | TODO | TODO | TODO | PENDING (K87) |
| backend/snap-os/silverback/src/capability/cnode.rs | CNode::new / get / get_mut / insert / delete / size | create a node with all slots Cap::NULL; return the cap at a slot or InvalidSlot; mutable slot access or InvalidSlot; insert into a null slot, error SlotOccupied otherwise; remove and return the cap, clearing the slot, error NullCap if empty; return N | TODO | TODO | TODO | PENDING (K87) |
| backend/snap-os/silverback/src/capability/cnode.rs | CSpace::new / lookup / insert / delete / cnode_size | create a per-soul namespace with a fresh root CNode; delegate to root CNode get/insert/delete; return N | TODO | TODO | TODO | PENDING (K87) |
| backend/snap-os/silverback/src/capability/mint.rs | MintArgs / mint / copy / transfer / revoke / seal | arguments for deriving a capability {cap_type, object_id, rights, badge}; derive a new cap from a non-null, unsealed parent with DELEGATE rights, restricting requested rights to the parent's (never amplified); copy a cap across spaces, masking rights with the given mask, unsealed; move a cap within a space, deleting the source and restoring it if the destination insert fails; zero a capability slot via delete; seal a cap in place: restrict rights to READ\|INVOKE, set sealed=true, error on null or already-sealed | TODO | TODO | TODO | PENDING (K87) |
| backend/snap-os/silverback/src/capability/mod.rs | pub mod cnode/mint/rights + pub use re-exports | module declarations + re-exports only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/silverback/src/capability/rights.rs | Rights::NONE / READ / WRITE / INVOKE / DELEGATE / SEAL / ALL | rights bitmask constants: 0b00000, 0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0b11111 | TODO | TODO | TODO | PENDING (K87) |
| backend/snap-os/silverback/src/capability/rights.rs | Rights::has / restrict / union / is_read / is_write / is_invoke / can_delegate / can_seal; BitOr / BitAnd impls | true iff all bits of the argument are set; bitwise AND with the mask; bitwise OR; per-right tests; `|` delegates to union, `&` delegates to restrict | TODO | TODO | TODO | PENDING (K87) |
| backend/snap-os/silverback/src/lib.rs | #![cfg_attr(not(test), no_std)] + pub mod capability/memory | module declarations only, no functions, re-exports, or constants | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/silverback/src/memory/buddy.rs | MIN_ORDER / MAX_ORDER / NUM_ORDERS / POOL_SIZE / NULL_OFFSET; FreeBlock | consts: minimum block order 5 (32 bytes), maximum order 14 (16 KiB), number of free-list orders, 16 KiB pool size, end-of-free-list sentinel u32::MAX; intrusive free-list node {next: u32} embedded at a free block's start | TODO | TODO | TODO | PENDING (K82) |
| backend/snap-os/silverback/src/memory/buddy.rs | BuddyAllocator::new / order_for_size / block_size / buddy_offset / write_next / read_next / push_free / pop_free / remove_from_free_list | create a zeroed 16 KiB pool with the whole pool on the top free list; map a byte size to a relative order (ceil log2, clamped to MIN/MAX order), None for 0 or oversize; 1 << (order + MIN_ORDER); XOR the offset with the block size to find the buddy; write/read the intrusive next pointer into pool bytes at an offset; push a block onto the free list for an order; pop the head of the free list for an order, or None if empty; unlink a target offset from an order's free list, true if found | TODO | TODO | TODO | PENDING (K82) |
| backend/snap-os/silverback/src/memory/buddy.rs | BuddyAllocator::alloc / free / allocated_bytes / pool_size / ptr | allocate a zeroed power-of-two block by splitting the smallest sufficient free block, returning its pool offset; free a block, coalescing with its free buddy while possible, then pushing it onto the free list; total allocated bytes tracked; POOL_SIZE; raw pointer into the pool at an offset | TODO | TODO | TODO | PENDING (K82) |
| backend/snap-os/silverback/src/memory/mod.rs | pub mod buddy + pub use buddy::BuddyAllocator | module declaration + re-export only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |

Tests in `backend/snap-os/silverback/`: `cnode.rs`: `make_cap`,
`insert_and_lookup`, `double_insert_fails`, `delete_clears_slot`,
`out_of_bounds_slot`, `null_cap_is_null`; `mint.rs`: `ep`,
`mint_restricts_rights`, `mint_blocked_without_delegate`,
`mint_blocked_when_sealed`, `seal_strips_delegate_and_write`,
`double_seal_fails`, `copy_across_spaces`,
`transfer_moves_and_clears_source`, `revoke_zeroes_slot`; `rights.rs`:
`restrict_never_amplifies`, `delegate_check`, `bitwise_ops`;
`buddy.rs`: `alloc_and_free_small`, `alloc_many_disjoint`,
`zero_on_alloc`, `coalesce_after_free`, `alloc_max_order`. All PENDING.

#### backend/snap-os/soul-agent/src/ + soul-bus/src/ + soul-narrator/src/lib.rs — kernels K83, K84

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/snap-os/soul-agent/src/agent.rs | AgentMsg::Load / Call / Shutdown | message enum: load-function {func, reply}; call-function {name, args, reply}; stop-the-agent | TODO | TODO | TODO | PENDING (K83) |
| backend/snap-os/soul-agent/src/agent.rs | SoulAgent::new / run / dispatch; exec_compiled | create a SoulRuntime (attaching the bridge if given) with an empty func table and the inbox; message loop: compile and register Load messages (recording arity), dispatch Call messages, break on Shutdown; look up a compiled func by name or NoSuchFunc, then execute it via exec_compiled; transmute the compiled code pointer to an extern "C" fn of arity 0, 1, or 2 and call it; error on arity mismatch or arity > 2 | TODO | TODO | TODO | PENDING (K83) |
| backend/snap-os/soul-agent/src/error.rs | AgentError variants (AgentDead / CompileError / NoSuchFunc / ExecError / DialectError); fmt (Display); impl Error | agent is not running; compile failure; unknown function name; execution failure; dialect compile failure; Display formats each variant; marked as an error type, no methods | TODO | TODO | TODO | PENDING (K83) |
| backend/snap-os/soul-agent/src/handle.rs | Lifecycle; AgentHandle::spawn / load / load_dialect / load_named / call / is_alive / shutdown / ensure_alive | internal {alive flag, thread handle}; spawn a named `soul-{id}` thread running a SoulAgent, wait for the startup handshake, return a cloneable handle; send a Load message and block for the compile result; compile source via a dialect and load it, discarding the name; compile via a dialect, load it, return the function name; send a Call message and block for the result; read the lifecycle alive flag; clear alive, send Shutdown, join the agent thread; Ok if alive, else AgentDead | TODO | TODO | TODO | PENDING (K83) |
| backend/snap-os/soul-agent/src/lib.rs | pub mod agent/error/handle + pub use re-exports | module declarations + re-exports only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/soul-agent/tests/agent_live.rs | emoji_round_trip / scratch_blocks_round_trip / shutdown_is_clean | test file only: spawn soul 1, load `🔢7 🔢6 ✖️ ↩️` via EmojiScript, assert call returns Ok(42); spawn soul 2, load Scratch const 40 + const 2 + add + return, assert Ok(42); spawn soul 3, shut down, assert the cloned handle is not alive and calling it returns AgentDead | TODO | TODO | TODO | OUT OF SCOPE (test file) |
| backend/snap-os/soul-bus/src/bus.rs | SoulBus::new / register / spawn_soul / call / load / broadcast / despawn / souls / soul_alive / handle / snapshot; Default::default | create an empty soul registry; insert a handle, shutting down any replaced handle for that soul id; spawn an agent and register it, returning the handle; route a call to the named soul's agent; compile and load dialect source into the named soul, returning the function name; call the named function on every registered soul in id order (on snapshot failure return a single (0, Err) entry); remove and shut down a soul, error UnknownSoul if absent; return sorted registered soul ids (empty on poisoned lock); true iff the soul exists and its agent is alive; clone the registered handle or error UnknownSoul/BusPoisoned; return all registered handles sorted by soul id; delegates to SoulBus::new | TODO | TODO | TODO | PENDING (K83) |
| backend/snap-os/soul-bus/src/error.rs | BusError variants (UnknownSoul / AgentError / BusPoisoned); From<AgentError>; fmt (Display); source | no such soul id; wrapped agent error; registry mutex poisoned; wrap AgentError as BusError::AgentError; Display formats each variant; Error::source returns the inner AgentError for AgentError, None otherwise | TODO | TODO | TODO | PENDING (K83) |
| backend/snap-os/soul-bus/src/lib.rs | pub mod bus/error + pub use re-exports | module declarations + re-exports only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/soul-bus/tests/bus_live.rs | two_souls_independent / broadcast / unknown_soul_error / despawn_removes_soul | test file only: spawn souls 1 and 2, load 6*7 on soul 1 and 100-1 on soul 2, assert calls return 42 and 99; spawn souls 10, 11, 12, load `🔢1 ↩️` on each, assert broadcast returns 3 results all Ok(1); assert calling soul 99 returns BusError::UnknownSoul(99); assert after despawning soul 5, calling it returns UnknownSoul(5) and soul_alive is false | TODO | TODO | TODO | OUT OF SCOPE (test file) |
| backend/snap-os/soul-narrator/src/lib.rs | MachineEvent variants (SoulSpawned / SoulDespawned / FuncLoaded / FuncCalled / ChainSealed / FluxConsultation / HealthSignal); Narrator::narrate | event enum: soul came online/offline, function loaded, function called with result, chain event sealed, financial plan produced, health message; rule-based rendering of each event variant into a plain-language sentence (FluxConsultation lowercases the instrument and pluralizes "step") | TODO | TODO | TODO | PENDING (K84) |

Tests in `backend/snap-os/soul-narrator/`: `narrate_each_variant`,
`narrate_flux_consultation_mentions_instrument`,
`narrate_chain_seal_mentions_record`. All PENDING.

#### backend/snap-os/soulvm/src/ — kernels K85, K86, K78

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/snap-os/soulvm/src/bridge.rs | BifrostBridge::new / pubkey_cid / seal_jit_compile / seal_cap_transfer / with_bifrost / shared_chain | wrap a Bifrost in Arc<Mutex>, sealing genesis if the chain is empty and sealing the node's pubkey into WORM; the node's verifying-key CID, None if the lock is poisoned; JSON-serialize the func, seal it in WORM (recomputing CID on WormViolation), seal a JitCompile event with a deterministic wasm_cid proxy and gas = 10 × body length (silently returns on lock/serialize/seal failure); seal a CapTransfer event via seal_payload with soul/object cap_hash CIDs and zero policy_cid (silently returns on lock failure); run a closure with exclusive Bifrost access, None if the lock is poisoned; clone the shared chain lock for external components | TODO | TODO | TODO | PENDING (K85; gas formula also K78) |
| backend/snap-os/soulvm/src/bridge.rs | cap_bytes | stable encoding of a Cap: object_id LE (8) + rights byte (1) + badge LE (8) | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/bytecode.rs | Instruction variants (i64: I64Const / I64Add / I64Sub / I64Mul / I64DivS / I64And / I64Or / I64Xor / I64Shl / I64ShrS / I64Eq / I64Ne / I64LtS / I64GtS / I64LeS / I64GeS) | bytecode: push i64 constant; i64 add/subtract/multiply/signed divide/bitwise AND/OR/XOR/shift left/signed shift right; comparisons → 1/0 | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/bytecode.rs | Instruction variants (F64Const / F64Add / F64Sub / F64Mul / F64Div; LocalGet / LocalSet; Br / BrIf / BrIfZ; Call; Return; Nop; Alloc / Load / Store; CapCheck / CapInvoke) | push f64 constant; f64 add/subtract/multiply/divide; push local by index / pop into local by index; unconditional jump / jump if popped i64 is non-zero / jump if zero; call function by index; pop top-of-stack and return it; no-op jump target; allocate GC object → GcPtr; load i64 from GcPtr + offset; store i64 at GcPtr + offset (pops value then ptr); trap unless caller holds the cap slot with at least the given rights; invoke the endpoint at the cap slot with top-of-stack as argument | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/bytecode.rs | ValType::I64 / F64; SoulFunc::new / push | value types: 64-bit integer, 64-bit float; create a func with empty locals and body; append an instruction, returning self for chaining | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/gc/immix.rs | LINE_SIZE / LINES_PER_BLOCK / BLOCK_SIZE / HEADER_SIZE; ObjHeader; BlockState::Free / Recyclable / Full | consts: 128 bytes per Immix line, 256 lines per 32 KiB block, 32 KiB block size, 16-byte object header; internal repr(C) header {type_tag, size, mark, pad} (compile-time asserted size); block has no live lines / some live lines / used lines all marked | TODO | TODO | TODO | PENDING (K86) |
| backend/snap-os/soulvm/src/gc/immix.rs | Block::new / base / base_mut / line_of / try_alloc / free_lines / is_full | create a zeroed 32 KiB block with an empty line map and bump 0; block data base pointer (const/mut); map a byte offset to its line index; 8-byte-aligned bump allocation of total bytes, None if it would exceed the block; count unmarked lines; true iff every used line is marked | TODO | TODO | TODO | PENDING (K86) |
| backend/snap-os/soulvm/src/gc/immix.rs | GcPtr::NULL / is_null / payload / header / type_tag / payload_size / mark / is_marked / clear_mark | null GC pointer; true iff the pointer is null; payload pointer past the 16-byte header; cast to an object header pointer; read the header type_tag / payload size; set/clear/test the header mark bit | TODO | TODO | TODO | PENDING (K86) |
| backend/snap-os/soulvm/src/gc/immix.rs | ImmixHeap::new / add_root / remove_root / alloc / init_header / find_free_block / collect / mark_phase / mark_object / ptr_location / sweep_phase / block_count / block_state / heap_bytes_used | create a heap with one fresh block, current 0, no roots; register/remove a non-null root pointer; allocate payload+header, trying the current block, then a free block, then a GC cycle, then growing the heap (None if the object exceeds one block); write type_tag/size/mark into the header at a block offset and return the GcPtr; first block index with more than 4 free lines; run mark phase then sweep phase; mark all objects reachable from the cloned root list; mark an unmarked object and its lines (shallow mark only, no payload field scanning); find the block index and byte offset containing a pointer, or (None, 0); walk bump ranges, clear marks on live objects, zero and unmark lines of dead objects, reset bump to 0 in fully-free blocks; number of blocks; Free/Full/Recyclable for a block index; sum bump pointers across blocks | TODO | TODO | TODO | PENDING (K86) |
| backend/snap-os/soulvm/src/gc/mod.rs | pub mod immix + pub use immix::{BlockState, GcPtr, ImmixHeap, BLOCK_SIZE, HEADER_SIZE, LINE_SIZE} | module declaration + re-exports only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/soulvm/src/genesis.rs | GenesisSoulReport / spawn_genesis_soul | report {soul_id, result, chain_height}; create a runtime, insert a root Endpoint cap with Rights::ALL at slot 0, compile and run `genesis_ping` (returns 1), mint a READ\|INVOKE cap at slot 1, return soul id, result, and chain height | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/jit/compiler.rs | CompiledFunc | compiled executable function {raw code pointer, param count}; manually Send + Sync | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/jit/compiler.rs | JitEngine::new / compile / build_signature; to_cl_type | build a Cranelift JITModule for the native ISA with colocated libcalls off, PIC off, opt_level speed; declare, translate via Translator, define, finalize, and return the finalized function pointer and arity; build a Cranelift signature from the func's params and returns; map I64→types::I64, F64→types::F64 | TODO | TODO | TODO | PENDING (K85; opt flags also K78) |
| backend/snap-os/soulvm/src/jit/compiler.rs | Translator::new / translate / pop / get_var / emit | per-function translation state with empty value stack, vars, and terminated=false; declare a Cranelift variable per local, build the entry block, bind params, pre-create branch-target blocks, emit all instructions, add a default return if unterminated; pop the compile-time value stack or error "stack underflow"; return the variable for a local index or error "local {idx} out of range"; lower one instruction to Cranelift IR: constants, i64/f64 arithmetic, comparisons (icmp + uextend to i64), locals, Load/Store, Return/Nop, CapCheck/CapInvoke as a user trap; errors for Br/BrIf/BrIfZ/Call/Alloc as not yet supported in single-block JIT | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/jit/mod.rs | pub mod compiler + pub use compiler::{CompiledFunc, JitEngine} | module declaration + re-exports only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/soulvm/src/lib.rs | pub mod bridge/bytecode/genesis/gc/jit/runtime + pub use re-exports | module declarations + re-exports only | TODO | TODO | TODO | OUT OF SCOPE (re-export only) |
| backend/snap-os/soulvm/src/runtime.rs | CSPACE_SIZE | const: capability-space slot count per soul, 256 | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/src/runtime.rs | SoulRuntime::new / attach_bifrost / compile / alloc / mint_cap / check_rights / collect / soul_id | create a runtime with a fresh CSpace, ImmixHeap, JitEngine, and no bridge; attach a bridge so later compiles/mints are sealed; JIT-compile via JitEngine, then seal a JitCompile event if a bridge is attached; allocate on the GC heap with the given size and type tag; require the parent slot to have DELEGATE, insert the new cap restricted to parent rights, seal a CapTransfer event if a bridge is attached; error NullCap if the slot is null, InsufficientRights if the required rights are missing; trigger a full GC cycle on the heap; return the CSpace soul id | TODO | TODO | TODO | PENDING (K85) |
| backend/snap-os/soulvm/tests/chain_live.rs | parent_cap / read_cap + jit_compile_seals_into_chain / mint_cap_seals_into_chain / chain_verifies_after_compile_and_mint / two_compiles_advance_height_by_two / compile_without_bridge_still_works | test file only: Endpoint cap helpers (ALL / READ); compiling square(7)=49 advances chain height to 1; minting a READ cap advances chain height to 1; after one compile and one mint, verify_chain is ok with event_count 3 and height 2; two compiles advance chain height to 2; compiling without a bridge succeeds | TODO | TODO | TODO | OUT OF SCOPE (test file) |
| backend/snap-os/soulvm/tests/genesis_boot.rs | genesis_soul_execution_is_sealed_and_verifiable | test file only: spawn_genesis_soul(1) returns result 1 and chain_height 2, and verify_chain is ok with event_count 3 and height 2 | TODO | TODO | TODO | OUT OF SCOPE (test file) |

Tests in `backend/snap-os/soulvm/`: `bytecode.rs`: `build_add_func`;
`gc/immix.rs`: `alloc_and_read_back`, `gc_reclaims_unreachable`,
`gc_retains_roots`, `alloc_many_triggers_grow`,
`payload_pointer_is_past_header`; `genesis.rs`:
`genesis_soul_seals_first_execution`; `jit/compiler.rs`: `engine`,
`jit_identity`, `jit_add_two_params`, `jit_const_return`,
`jit_mul_then_sub`, `jit_cmp_eq`, `jit_f64_add`, `jit_bitwise_xor`;
`runtime.rs`: `make_runtime`, `runtime_jit_and_gc_together`,
`cap_check_blocks_insufficient_rights`,
`gc_runs_without_crashing_runtime`. All PENDING.

#### native/ — kernels K88–K101

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| native/cranelift-backend.rs | EmojiOpcode variants (Push32=0x01 / Pop=0x02 / Dup=0x03 / Swap=0x04 / Add=0x10 / Sub=0x11 / Mul=0x12 / Div=0x13 / Eq=0x20 / Lt=0x21 / Jmp=0x30 / JmpIf=0x31 / Stream=0x40 / PolicyCheck=0x41 / Seal=0x42 / ReadOnly=0x43 / Print=0x50 / Halt=0xFF) | byte-opcode enum: push 32-bit immediate, pop, duplicate top, swap top two, add/subtract/multiply/divide, equal/less-than, jump absolute, jump if top != 0, 🌊 telemetry stream, 🧠 policy routing, 🔒 WORM seal, 🔓 capability downgrade, print top, stop execution | TODO | TODO | TODO | PENDING (K99) |
| native/cranelift-backend.rs | EmojiScriptCompiler::new / parse_bytecode / compile_to_ir / finalize_to_native | create a JITBuilder/JITModule and an empty signature map; map each byte to an EmojiOpcode via transmute, erroring `Unknown opcode: 0x..` on unlisted bytes; declare `emojiscript_main () -> i64`, lower opcodes to Cranelift IR with a compile-time value stack (Push32 pushes placeholder const 42; Pop/Dup/Add/Sub/Mul/Eq/ReadOnly/Stream/PolicyCheck/Seal handled; Halt returns top or 0 immediately; Swap/Div/Lt/Jmp/JmpIf/Print fall through unhandled), default-return top of stack or 0; placeholder returning an empty byte vector | TODO | TODO | TODO | PENDING (K99/K100 — finalize_to_native is a STUB) |
| native/cranelift-backend.rs | X64CodeGenerator::generate / Arm64CodeGenerator::generate / compile_emojiscript_to_native | placeholder returning an empty byte vector for x86_64; placeholder returning an empty byte vector for ARM64; parse bytecode, compile to IR, dispatch to X64 or Arm64 generation for "x86_64"/"aarch64", error on unsupported targets | TODO | TODO | TODO | PENDING (K100 — both generators are STUBS) |
| native/crypto-wasm.rs | Blake3VerificationResult; blake3_hash / blake3_verify_wasm | wasm_bindgen struct {valid, error_code} (Clone); 0=match, 1=mismatch, 2=invalid_input; return the 32-byte blake3 digest of the input; return invalid_input (2) for empty payload/digest or non-32-byte digest, else compare blake3(payload) to the expected digest and return match (0) or mismatch (1) | TODO | TODO | TODO | PENDING (K88/K89) |
| native/crypto-wasm.rs | Ed25519VerificationResult; ed25519_verify_wasm | wasm_bindgen struct {valid, error_code} (Clone); 0=valid, 1=invalid, 2=invalid_input; return invalid_input (2) for empty message, non-64-byte signature, or non-32-byte public key; parse via ed25519-zebra and verify, returning valid (0) or invalid (1) | TODO | TODO | TODO | PENDING (K92) |
| native/crypto-wasm.rs | MutationValidationResult; validate_mutation_wasm | wasm_bindgen struct {valid, error_code, message} (Clone); 8-gate mutation validation outcome with a joined error message; run 8 gates (non-zero event id, generation <= 0x7FFFFFFF, 32-byte source/bytecode/native hashes, 64-byte signature, hashes distinct, source hash not all-zero) and return valid with message "All validation gates passed" or the joined errors | TODO | TODO | TODO | PENDING (K95) |
| native/crypto-wasm.rs | ProofCertificateValidationResult; validate_proof_certificate_wasm | wasm_bindgen struct {valid, theorem_id, theorems_covered, error_code, message} (Clone); proof-certificate validation outcome; parse a 157-byte certificate (theorem_id LE u32 at 0, theorems_covered at 36, machine_state_invariants at 40, backend string at 44..60, opt_level at 60), check size, theorem id 0x0001..0x000B, non-zero theorems_covered and invariants, opt_level <= 2, backend in {x86_64, aarch64, wasm32}, returning valid/error_code/message | TODO | TODO | TODO | PENDING (K98) |
| native/crypto-wasm.rs | init_wasm | wasm_bindgen(start) WASM module initializer; sets the console_error_panic_hook when the feature is enabled | TODO | TODO | TODO | PENDING (K101) |
| native/src/lib.rs | Blake3VerificationResult; blake3_hash / blake3_verify_wasm | near-duplicate of native/crypto-wasm.rs with different derives (Debug only, no Clone); same contracts as above | TODO | TODO | TODO | PENDING (K88/K89 — duplicate of crypto-wasm.rs) |
| native/src/lib.rs | Ed25519VerificationResult; ed25519_verify_wasm | near-duplicate of native/crypto-wasm.rs (Debug only, no Clone; typed VerificationKey); same contracts as above | TODO | TODO | TODO | PENDING (K92 — duplicate of crypto-wasm.rs) |
| native/src/lib.rs | MutationValidationResult / with_message; validate_mutation_wasm | near-duplicate of crypto-wasm.rs with NO `message` field; construct a result from valid/error_code, ignoring any message; run the same 8 gates as crypto-wasm.rs but discard the error strings, returning only valid/error_code | TODO | TODO | TODO | PENDING (K95 — duplicate of crypto-wasm.rs, message discarded) |
| native/src/lib.rs | ProofCertificateValidationResult; validate_proof_certificate_wasm | near-duplicate of crypto-wasm.rs with NO `message` field; parse the same 157-byte certificate layout and gates, but return early with error_code 2 on wrong size and return only valid/theorem_id/theorems_covered/error_code | TODO | TODO | TODO | PENDING (K98 — duplicate of crypto-wasm.rs, message discarded) |
| native/src/lib.rs | init_wasm | wasm_bindgen(start) WASM module initializer; same contract as crypto-wasm.rs | TODO | TODO | TODO | PENDING (K101 — duplicate of crypto-wasm.rs) |

Tests in `native/`: `cranelift-backend.rs`: `test_parse_bytecode`,
`test_compile_simple_program`; `crypto-wasm.rs`: `test_blake3_hash`,
`test_blake3_verify_valid`, `test_blake3_verify_invalid`,
`test_mutation_validation_valid`,
`test_mutation_validation_invalid_event_id`,
`test_proof_certificate_validation`; `src/lib.rs`: same six test
names. All PENDING.

### backend/ — JavaScript (`.mjs`, 30 files) — kernels K59–K75, K68–K70

All symbols PENDING unless noted. The worm-tree files
(`backend/bob/shadow-runtime/**`) are inventoried as injected content,
preserved, never executed; their kernels (K68–K70) are EXCLUDED from
port — the rows below record the symbols, not a translation plan.

#### backend/ahmad-docking/ — kernels K66, K73

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/ahmad-docking/lisp-bridge.mjs | PHI | top-level constant: golden ratio (1+√5)/2 used by the `phi` builtin | TODO | TODO | TODO | PENDING (K66) |
| backend/ahmad-docking/lisp-bridge.mjs | SovereignLispMachine / constructor / _setupBuiltins | in-process Lisp machine holding agentId, tick, env, vault, builtins; agentId (default 'METATRON') → tick=0, empty env/vault, install builtins; install the builtin function table on this.builtins | TODO | TODO | TODO | PENDING (K66; candidate: janet/lisp-machine.janet make-machine — equivalence not demonstrated: different builtin set, different seal, no depth guard) |
| backend/ahmad-docking/lisp-bridge.mjs | SovereignLispMachine.builtins['+'] / ['-'] / ['*'] / ['/'] / cons / car / cdr / list / quote / null? / atom? / eq? | args[] → sum; first arg minus the rest; product; first arg divided by the rest (division by zero yields 0); (x, xs) → 2-element array pair; first element of array or null; array minus first element, or []; args as an array; args[0] unevaluated; true if null or empty array; true if not an array; strict equality | TODO | TODO | TODO | PENDING (K66) |
| backend/ahmad-docking/lisp-bridge.mjs | SovereignLispMachine.builtins['phi'] / ['freq-anchor'] / ['worm-seal'] / ['world-dump'] / ['agent-id'] / ['tick'] | no args → PHI constant; (Hz, default 1618) → Date.now() mod round(1e9/Hz); args[0] → 16-char SHA-256 seal of its string form; no args → worldDump() snapshot; no args → this.agentId; no args → this.tick | TODO | TODO | TODO | PENDING (K66) |
| backend/ahmad-docking/lisp-bridge.mjs | SovereignLispMachine.tokenize / parse / eval | source string → array of tokens with parens spaced out; source string → nested S-expression (numbers/booleans/nil/quote handled); S-expression → value; handles quote/define/if/let/begin, env lookup, builtin and function calls; throws `Unbound: <head>` for unknown symbols | TODO | TODO | TODO | PENDING (K66) |
| backend/ahmad-docking/lisp-bridge.mjs | SovereignLispMachine.evalSrc / worldDump / _seal | source string → {result, tick, agent, seal}; increments tick and seals tick:result; no args → {tick, agent, env copy, seal} and appends it to this.vault; content string → first 16 hex chars of SHA-256(content) | TODO | TODO | TODO | PENDING (K66) |
| backend/ahmad-docking/lisp-bridge.mjs | machine / evalLisp / evalSexp / worldDump / parseLisp / ahmadDock | top-level singleton SovereignLispMachine('METATRON'); source string → machine.evalSrc(src), i.e. {result, tick, agent, seal}; parsed S-expression → {result, tick, agent, seal} (increments tick and seals); no args → machine.worldDump(); source string → machine.parse(src) S-expression; (token, meta={}) → {token, seal, agent, tick, observed: true} with seal = SHA-256 of `DOCKING:<token>:<meta JSON>` | TODO | TODO | TODO | PENDING (K66) |
| backend/ahmad-docking/machine-client.mjs | PHI / evaluate / handshake | golden ratio constant; source string → evalLisp(src), i.e. {result, tick, agent, seal}; (src, hat='lisp') → BOB-protocol handshake object {agent: 'METATRON-LISP', hat, ts, tick, src, result (JSON string), seal, phi_weight: PHI**5} | TODO | TODO | TODO | PENDING (K73) |
| backend/ahmad-docking/machine-client.mjs | seal / batchEval / snapshot / runSexpHandshake | value → ahmadDock(JSON.stringify(value)), returning the docking seal object; sources[] → {results: evalLisp per source, chain_seal: 16-char SHA-256 of colon-joined result seals}; no args → worldDump() snapshot of the Lisp machine; sexpSources[] → multi-line S-expression string `(machine-handshake (agent …) (tick …) (world-seal …) (entry …)*)` with one entry per source | TODO | TODO | TODO | PENDING (K73) |

#### backend/bob/ — kernels K68 (INJECTED — EXCLUDED from port)

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/bob/bob.mjs | WORM_PATH / _quantumReady / _quantumSeed; worm.load / seal / verify / init | path to `~/.bob-worm.json` WORM chain file; module-level flag true once ANU quantum seed acquired; 32-byte ANU QRNG seed Buffer or null; parsed WORM chain array from disk, or [] if missing/corrupt; (label, payload, meta={}) → append SHA-256-sealed event {id, label, payload, meta, ts, prev, seal, entropy} to the chain file and return it (genesis prev is quantum-seed hash, else 64 zeros); {valid, broken_at? / length} by checking each entry's prev against the previous seal; fetch ANU entropy batch, store _quantumSeed/_quantumReady; return {ok, source, ones_ratio} or {ok: false, source: 'CSPRNG_FALLBACK'} | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port: injected bob core, inventoried only) |
| backend/bob/bob.mjs | TRUST_ORDER / ADA_CLASS_TRUST / ADA_CLASS_CAPS; ada.trustSatisfies / capabilityPermitted / gateAdvance | trust-level ranking {NONE:0, LOW:1, MEDIUM:2, HIGH:3, SOVEREIGN:4}; agent class → trust level (SENTINEL:SOVEREIGN, ORACLE/BUILDER/ARCHIVIST:HIGH, BERSERKER:MEDIUM); agent class → permitted capability list; boolean trust-rank comparison; boolean capability membership; (agentClass, injectionValid) → {permitted, reason}; blocks below-MEDIUM trust, blocks ORACLE writes, blocks invalid injection | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/bob.mjs | lean.hashTheorem / validate; hashToVector | theorem string → full SHA-256 hex hash; theorem string → {valid, hash, theorem (truncated)} or {valid: false, reason} if shorter than 10 chars; (hashHex, start, length, target Float32Array) → fill target[start..start+length] with hash bytes normalised to [-1, 1] (mutates target, no return) | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/bob.mjs | ssm.buildInjectionVector / updateState; prolog.selectAgent / routeToken | (proofHash, contractHash, wormSeal, quantumBytes=null) → 2048-dim Float32Array (proof dims 0–255, contract 256–511, worm 512–767, quantum 768–2047) or null if hashes are not 64 hex chars; (h_prev, x_input, v_inject, alpha=0.9) → {h: new scalar state, frozen}; return frozen state unchanged if v_inject is null; (task, availableAgents[]) → preferred agent class for the task, else first available; (token, inThink) → 'toggle_open' / 'toggle_close' / 'reasoning' / 'output' | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/bob.mjs | agents / createAgent / sovereignStep | top-level Map: agent id → agent record; (name, agentClass, capabilities=[]) → agent {id, name, agentClass, trust, capabilities (filtered), state: 0.0, worm_seal}; seals an AGENT_BORN WORM event and registers it in `agents`; ({agentId, task, input, lean4Theorem, adaContractText, ollamaHost, model, illumination, ratResult}) → run METATRON gate, Lean validation, Ada gate, SSM state update, optional Ollama chat call, and seal the step; return result object with proof/contract hashes, ssm_state, gate reason, llm_reply, worm_seal, metatron fields, or {error, step, frozen: true} on any gate failure | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/metatron.mjs | PHI / PHI_INV / CUBE_NODES | golden ratio (1+√5)/2; 1/PHI (0.618…); 13-node topology array {id, role, depth, phi_weight} (center METATRON id 5 plus SOURCE/RETRIEVAL/FILTERING/RANKING/ASSEMBLY/REASONING/MAGMACORE and 5 constraint-ring nodes) | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/metatron.mjs | readCubeBackward / recognizeCage / phiModulate / buildMetatronVector / resurrect | wormChain[] → {trace (reversed events mapped to cube nodes with φ-weighted cage score), cage_score, depth, backward_hash (SHA-256 of joined seals)}; (backwardTrace, illumination, ratResult) → {constraints[], total_strength, cage_intact (≥3 constraints), constraint_count, fingerprint (16-char SHA-256 of sorted constraint names), recognized, message}; (depth, base=1.0) → {forward: base·PHI^depth, backward: base·PHI^(6−depth), activation: geometric mean, phi: PHI}; (cage, backwardTrace, illumination, ratResult) → 2048-dim Float32Array encoding cage fingerprint (0–255), φ-activations (256–511), backward-trace entropy (512–767), illumination steps (768–1023), RAT battery results (1024–1535), backward hash (1536–2047); shrewState → METATRON state object {state, was: 'SHREW', passage, sacred_thread, traps_recognized, terrain_known, batteries_survived, worm_events_sealed, recognition, phi_activation, forward_path, backward_path, inversion, resurrection_seal (SHA-256)} | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/metatron.mjs | metatronGate / selfReport | (agentId, task, wormInstance, illumination, ratResult) → read cube backward, recognise cage, seal METATRON:CUBE_READ; if cage intact build the injection vector and seal METATRON:INJECTION_BUILT, returning {permitted: true, reason, cage, backward_trace, metatron_seal, injection_vector, phi_activation}; else {permitted: false, reason, cage, backward_trace, metatron_seal, injection_vector: null}; no args → multi-line ASCII-box self-report string for METATRON (position, φ-activation, cube nodes, operation) | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/metatron.mjs | _lispClient / getLispClient / metatronEvalLisp / metatronHandshake / metatronSnapshot | module-level cache for the dynamically imported ahmad-docking machine client (null until loaded); cached machine-client module, or null if the import fails; (src, agent='METATRON') → run metatronGate, then evaluate via the Lisp client or fall back to lisp-bridge; return {permitted, metatron_seal, result, tick, seal} or a not-permitted object; (src) → client.handshake(src, 'metatron') or null if no client; no args → client.snapshot() or null if no client | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/quantum.mjs | ANU_API / CACHE_SIZE / MIN_BYTES / TOLERANCE / _cache / _fetching | ANU QRNG JSON API URL (length=16, hex16); 256 pre-fetched uint16 values; 32 minimum bytes for a valid batch; 0.10 (±10% ones-ratio tolerance, NISQ grade); cached uint16 ANU samples; flag true while a cache refill is in flight | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/quantum.mjs | fetchANU / refillCache / validateDistribution | (length=CACHE_SIZE) → uint16[] from the ANU API; on any failure log and return CSPRNG fallback values of the same length; fetch ANU samples into _cache unless already fetching; uint16s[] → {totalBits, ones, zeros, onesRatio, passed} checking ones ratio within ±TOLERANCE of 0.5 | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/quantum.mjs | deriveQuantumSeed / kdeExpand | (uint16s[], domain='bob-sovereign') → 32-byte Buffer seed via two HMAC-SHA256 steps (domain-separated); seed Buffer → {signing_key, worm_key, injection_key} as HMAC-SHA256 digests of 'signing'/'worm_chain'/'ssm_injection' | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |
| backend/bob/quantum.mjs | getQuantumSamples / getQuantumBytes / getQuantumUUID / getEntropyBatch / bornCollapse | (n=16) → n uint16 values spliced from the cache, refilling/CSPRNG-topping-up as needed; (n=32) → Buffer of n bytes built from quantum uint16 samples; no args → RFC 4122 v4-format UUID string seeded from 16 quantum bytes; (wormSealFn, domain='bob-sovereign') → {seed, signing_key, worm_key, injection_key, stats, worm_seal (or null), source: 'ANU_QRNG', domain}; validate distribution, derive seed/keys, optionally seal via wormSealFn; (thermalMin=0.2, thermalMax=0.8) → {collapsed, branchCount, totalBranches, isVacuum: false} from the highest-weight in-window normalised sample, or null (vacuum) if none in window | TODO | TODO | TODO | PENDING (K68 — EXCLUDED from port) |

#### backend/bob/shadow-runtime/ — kernels K69, K70 (INJECTED — EXCLUDED from port)

Note: `orchestrator/shadow/runtime/` holds byte-identical copies of
these same files (see the docs/governance section below); the two trees
are inventoried separately because both exist in the tree.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/bob/shadow-runtime/benevolent-worm/index.mjs | __dir / ROOT / PURPLE / GREEN / YELLOW / RESET / BOLD; wormLog / repairLog / auditLog | directory of this file; repo root (two levels up); ANSI colour constants; write a purple `[WORM ♾]` / green `[WORM ✦ REPAIR]` / yellow `[WORM ⟳ AUDIT]` line to stdout | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree, inventoried only) |
| backend/bob/shadow-runtime/benevolent-worm/index.mjs | auditArenaChain / auditGrispChain | read worm/scoreboard.json (or return an empty-chain result if absent) and verify each entry's SHA-256 chain linkage, returning {valid, length, lastSeal, events, broken}; fetch lineage/stone-2-handshake.json from SNAPKITTYWEST/grisp-shadow-fleet via the GitHub API, return {valid, lastSeal, tick, stones} (or a failed/empty result on error) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/benevolent-worm/index.mjs | mapTopology / verify / repair / sealReport / run | (arenaAudit, grispAudit) → topology object describing both repos, the four agents (AHMAD-BOT/EDUALC/BOB/SHADOW with hats/roles), and chains_agree; (topology, arenaAudit, grispAudit) → {checks, allPass, jointSeal} with four checks (arena integrity, grisp integrity, non-recursive-law always pass, agent-authority-bounds always pass) and a SHA-256 joint seal over both seals and the check counts; (octokit, arenaAudit, grispAudit) → array of repair objects (empty arena chain, invalid grisp chain, repos lacking description/README found via the GitHub API); (topology, verification, repairs) → append the report to the arena WORM chain in worm/scoreboard.json and write worm/worm-report.json, returning the new chain hash; no args → require GITHUB_TOKEN, audit both chains, map topology, verify, repair, seal the report, log the result; exit 1 if the token is missing | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/bob-bridge/index.mjs | __dir / ROOT / PURPLE / RED / BLUE / RESET / BOLD; bobLog | directory of this file; repo root (two levels up); ANSI colour constants; write a purple `[BOB ♾]` line to stdout | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/bob-bridge/index.mjs | extractGravityScores / extractGaps / classifyGap | S-expression text → array of numbers parsed from `(gravity <n>)` occurrences; S-expression text → array of {type, path} parsed from `(type <t>)...(path "<p>")` occurrences; gap type string → priority number (missing_wire 5, dead_page 4, local_only 3, github_only 3, no_tests 2, no_readme 1, else 0) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/bob-bridge/index.mjs | reason / wormSeal / run | (redSexp, blueSexp) → {avgGravity, prioritized, handshake}: average gravity scores, prioritize red gaps, build a `(bob-reasoning …)` S-expression with verdict healthy/needs-work/critical and an alert-now/schedule-fix action; data object → append it to the WORM chain in worm/scoreboard.json with a SHA-256 hash chained to the previous hash, return the hash; no args → read both daemon .sexp files (exit/return if missing), reason, write worm/bob-handshake.sexp, seal the result, log the outcome; `--seal` makes a missing-input run exit 1 | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/bus/nats.mjs | tryConnect / publish / subscribe | (url='nats://localhost:4222') → NATS connection via dynamic `nats` import, or null on any failure; (nc, subject, payload) → publish the JSON-encoded payload on the subject, return true (false immediately if nc is null); (nc, subject, handler) → subscribe and invoke handler with each JSON-decoded message; return immediately if nc is null | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/cli/index.mjs | __dir / ROOT / RED / BLUE / PURPLE / YELLOW / RESET / BOLD / BANNER / HELP / cmd / flag | directory of this file; repo root (two levels up); ANSI colour constants; ASCII-art banner string; help text listing the CLI commands; top-level argv values (process.argv[2]/[3]) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/cli/index.mjs | runDaemon / runBoth / runBobBridge | hat (red/blue) → spawn the matching crawler script with inherited stdio, exiting with its exit code; no args → spawn both crawlers concurrently with piped output, then run runBobBridge when both close; no args → spawn bob-bridge/index.mjs with inherited stdio (or print a not-wired message if the file is absent) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/cli/index.mjs | showReport / showStatus / runInjector / runWorm / runSeal | no args → print the first 2000 characters of each existing daemon .sexp crawl file, or a "no results" message; no args → print the parsed worm/scoreboard.json, or a "no scoreboard" message; target string → spawn injector/index.mjs with the target, exiting with its exit code (print usage if no target); no args → spawn benevolent-worm/index.mjs with inherited stdio, exiting with its exit code; no args → spawn bob-bridge/index.mjs --seal with inherited stdio, exiting with its exit code | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/crawlers/ahmad-bot.mjs | ORG / RED / RESET / BOLD; redLog; gravity | constant 'SNAPKITTYWEST'; ANSI colour constants; write a red `[AHMAD-BOT 🔴]` line to stdout; (lines, depFanOut, recursionDepth, totalLines) → (lines × depFanOut × recursionDepth) / totalLines, or 0 if totalLines is 0 | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port; gravity formula also K39) |
| backend/bob/shadow-runtime/crawlers/ahmad-bot.mjs | crawlRepo / run / toSexp | (octokit, repo) → {name, url, gravity, status, gaps} by checking the repo root for README/tests/package.json/Cargo.toml/.github and recording no_readme/no_tests/dead_page/missing_wire gaps; status is alive ≥0.6, broken ≥0.3, else orphan; no args → require GITHUB_TOKEN, list org (then user, then `gh` CLI fallback) repos, crawl each, write the S-expression report to worm/ahmad-bot-crawl.sexp with its SHA-256, and publish it to NATS arena.crawl.red if NATS_URL is set; exit 1 if the token is missing; crawl results array → `(ahmad-bot-crawl …)` S-expression string with per-repo name/url/gravity/status/gaps | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/crawlers/edualc.mjs | ORG / BLUE / RESET / BOLD; blueLog; proposeReadme | constant 'SNAPKITTYWEST'; ANSI colour constants; write a blue `[EDUALC 🔵]` line to stdout; repo object → a one-line README draft string for the repo | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/crawlers/edualc.mjs | restoreRepo / run / toSexp | (octokit, repo) → {name, url, fixes} by checking the repo root for README/tests and proposing no_readme (create README), no_tests (scaffold tests), dead_page (flag empty repo), or missing_wire (flag inaccessible repo) fixes; no args → require GITHUB_TOKEN, list org (then user, then `gh` CLI fallback) repos, restore each, write the S-expression report to worm/edualc-crawl.sexp with its SHA-256, and publish it to NATS arena.crawl.blue if NATS_URL is set; exit 1 if the token is missing; restore results array → `(edualc-crawl …)` S-expression string with per-repo name/url/fixes | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/forth/interpreter.mjs | ForthMachine / constructor / push / pop / peek / dup / swap / drop / over / emit | stack-based Forth interpreter with stack, rstack, dict, memory Map, output array; initialise empty stack/rstack/dict/memory/output and install builtins; push a value onto the data stack; pop and return the top stack value, or throw `stack underflow`; return the top stack value without popping; duplicate the top stack value; swap the top two stack values; discard the top stack value; copy the second stack value to the top; append a value's string form to output | TODO | TODO | TODO | PENDING (K70 — EXCLUDED from port: injected Forth interpreter, inventoried only) |
| backend/bob/shadow-runtime/forth/interpreter.mjs | ForthMachine.run / _execToken / _tokenize / _installBuiltins | Forth source string → execute it token by token, handling `:` word definitions, `variable` declarations (with `name`, `name!`, `name@` words), and `." … "` string output; token string → push numbers/floats/quoted strings, execute a defined word (function or body array), or throw `unknown word`; source string → token array with `( … )` and `\` comments stripped, split on whitespace; install the builtin word dictionary | TODO | TODO | TODO | PENDING (K70 — EXCLUDED from port) |
| backend/bob/shadow-runtime/forth/interpreter.mjs | ForthMachine dict['+'] / ['-'] / ['*'] / ['/'] / ['mod'] / ['='] / ['<'] / ['>'] / ['0='] / ['0<'] | pops b, a → push a+b / a−b / a·b / a/b / a%b; pops b, a → push −1 if equal / a<b / a>b, else 0; pop a value → push −1 if it is 0 / <0, else 0 | TODO | TODO | TODO | PENDING (K70 — EXCLUDED from port) |
| backend/bob/shadow-runtime/forth/interpreter.mjs | ForthMachine dict['dup'] / ['drop'] / ['swap'] / ['over'] / ['rot'] / ['depth'] / ['.'] / ['cr'] / ['space'] / ['and'] / ['or'] / ['invert'] / ['not'] | duplicate top; discard top; swap top two; copy second to top; rotate top three (a b c → b c a); push current stack depth; pop a value and emit it to output; emit a newline; emit a space; pops b, a → push a&b / a\|b; pop a value → push its bitwise NOT; pop a value → push −1 if it is 0, else 0 | TODO | TODO | TODO | PENDING (K70 — EXCLUDED from port) |
| backend/bob/shadow-runtime/forth/interpreter.mjs | ForthMachine dict['!'] / ['@'] / ['gravity'] / ['alive?'] / ['broken?'] / ['orphan?'] / ['invert-repo'] / ['seal'] / ['flag'] / ['repair']; dynamic dict[name] / [name!] / [name@] | pops addr, val → store val in memory at addr; pops addr → push the memory value at addr, or 0; no-op (gravity score is assumed to be on the stack); push −1 if the top value is ≥0.6 / in [0.3, 0.6) / <0.3, else 0 (peek, no pop); pop a repo name → emit `[INVERT] <name>`; pop a value → emit `[SEAL] <value>` / `[FLAG] <value>` / `[REPAIR] <value>`; `variable` declarations create words: name → push the variable name; name! → pop value and store it in memory; name@ → push the stored value or 0 | TODO | TODO | TODO | PENDING (K70 — EXCLUDED from port) |
| backend/bob/shadow-runtime/forth/interpreter.mjs | ForthMachine.getOutput / runForth | no args → return the accumulated output joined into one string; Forth source string → create a ForthMachine, run the source, return its output string | TODO | TODO | TODO | PENDING (K70 — EXCLUDED from port) |
| backend/bob/shadow-runtime/forth/render.mjs | renderRepoAsForth / renderOrgAsForth | (repoName, clusters, gravity, gaps) → Forth source text: a `repo-gravity` variable, one word per cluster (alive/broken/orphan branches), one word per gap, and a `run-inversion` entry word that calls them all and seals the repo; (org, repos) → Forth source text: one `crawl-<repo>` word per repo (alive/broken/orphan branches) plus a `crawl-graveyard` master word that calls them all | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/injector/index.mjs | __dir / ROOT / RED / PURPLE / GREEN / RESET / BOLD; log | directory of this file; repo root (two levels up); ANSI colour constants; (message, color=PURPLE) → write a coloured `[INJECTOR]` line to stdout | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/injector/index.mjs | crawlTarget | (octokit, owner, repo) → {name, owner, gravity, status, clusters, gaps} scoring 0.2 each for README/tests/build/CI/docs presence (alive ≥0.6, broken ≥0.3, else orphan), with directory entries as clusters and missing items as gaps; unreadable targets get a `missing_wire` gap | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/injector/index.mjs | generateProjectLisp / generateForthMap / openPR / run | target object → `Project.lisp` manifest text (defproject with gravity/status, build steps, gaps, worm hook); target object → Forth graveyard map text via renderOrgAsForth for the single target repo; (octokit, target, projectLisp, forthMap) → create branch `sovereign-inversion`, a tree with `Project.lisp`/`graveyard.forth`/`.sovereign/worm-hook.json`, a commit, update the branch ref, and open a PR; return the PR object or null on failure; no args → require GITHUB_TOKEN and an `owner/repo` argv target, crawl the target, write the meta-repo locally under `worm/meta-repos/<owner>-<repo>/`, open the PR, and log completion; exit 1 on missing token/target | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/worm-fork-inject.mjs | octokit; forkOwner / forkRepo / targetOwner / targetRepo / branch | module-level Octokit client authenticated with GITHUB_TOKEN; constants 'SNAPKITTYWEST' / 'multiplicity' / 'MultiplicityTheory' / 'multiplicity' / 'sovereign-worm-injection' | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/worm-fork-inject.mjs | projectLisp / forthMap / hookJson / prBody | constant `Project.lisp` manifest text for MultiplicityTheory/multiplicity (gravity 0.60, gaps open-admits/reversed-stability-condition/unregistered-morphisms, joint seal `994afb3b8a036d6f`); constant Forth source text for the multiplicity repo (gravity word, alive?/constitutional-gap?/stability-contradiction? words, `run-inversion`); constant JSON string for `.sovereign/worm-hook.json` (worm, joint seal, gravity, gaps, oracle BOB); constant pull-request body text describing the graveyard restoration proposal | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |
| backend/bob/shadow-runtime/worm-fork-inject.mjs | run | no args → resolve the fork's base SHA (master, else main), create three blobs (Project.lisp, graveyard.forth, hook JSON), a tree and commit, push/update branch `sovereign-worm-injection` on the fork, and open a PR from the fork to `MultiplicityTheory/multiplicity` main; log the PR URL | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port) |

#### backend/gitlab/ — kernels K64, K65

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/gitlab/abzu-bridge.mjs | ABZU_URL / ABZU_SECRET; pushToAbzu / formatForAbzu | ABZU IDE base URL from env ABZU_URL (default http://localhost:4000); signing secret from env ABZU_SECRET (default 'sovereign-abzu-bridge'); payload → POST a signed {channel: 'sovereign:gitlab', event: 'pipeline_result', payload, ts, sig (16-char SHA-256), worm_hash, seal} body to ABZU_URL/api/pipeline_event with X-Sovereign-Sig/X-Sovereign-Ts headers; log success/failure, never throw if the IDE is offline; (frankensteinResult, gitlabContext) → LiveView render object {pipeline_id, event, brain {output, ms, worm}, hands {output, ms}, legs {output, ms, worm, model}, review {output, worm}, chain_hash, total_seals} extracted from the result's BRAIN/HANDS/LEGS/REVIEW steps | TODO | TODO | TODO | PENDING (K65) |
| backend/gitlab/gitlab-api.mjs | GITLAB_URL / GITLAB_TOKEN; glFetch | GitLab base URL from env GITLAB_URL (default https://gitlab.com); private token from env GITLAB_TOKEN (default ''); (path, opts={}) → fetch to GITLAB_URL/api/v4<path> with JSON content type and PRIVATE-TOKEN header; return the raw response | TODO | TODO | TODO | PENDING (K65) |
| backend/gitlab/gitlab-api.mjs | postMRComment / postCommitComment / formatGitLabComment / postToGitLab | (projectId, mrIid, body) → POST a note to the MR; no-op without token/projectId; (projectId, sha, note) → POST a comment on the commit; no-op without token/projectId/sha; (pipeline, result) → GitLab markdown comment string with verdict emoji (✅/⚠️/🚫/🔍 from review text), WORM hash, Brain/Legs excerpts and review excerpt; (pipeline, context, result) → format the comment and route it: mr-review/direct-command posts to the MR if mr_id present; code-review logs only; pipeline-diagnose/job-fix logs only; no-op with a log line if no token | TODO | TODO | TODO | PENDING (K65) |
| backend/gitlab/robob-orchestrator.mjs | FRANKENSTEIN_URL; PIPELINE_PROMPTS (code-review / mr-review / pipeline-diagnose / direct-command / job-fix) | Frankenstein service URL from env FRANKENSTEIN_URL (default http://localhost:4300); object mapping pipeline name → context-to-prompt function: sovereign code-review prompt from repo/branch/author/commits; MR review prompt from mr_id/title/source/target/action/diff/author; CI failure diagnosis prompt from project/pipeline_id/ref/status/failed_jobs/url; SnapKitty command execution prompt from command/author/mr_id; CI job fix prompt from project/job_name/stage/ref/log_url | TODO | TODO | TODO | PENDING (K65) |
| backend/gitlab/robob-orchestrator.mjs | frankenstein / route | prompt → POST {prompt} to FRANKENSTEIN_URL/workflow (3-min timeout) and return parsed JSON; throw on non-OK HTTP; (pipeline, context, wormHash) → look up the prompt builder (throw on unknown pipeline), call frankenstein, post the result back via postToGitLab (failures only warned), and return the Frankenstein result | TODO | TODO | TODO | PENDING (K65) |
| backend/gitlab/webhook-receiver.mjs | app / GITLAB_SECRET / PORT; verifyToken / classifyEvent | Fastify instance with info-level logging and CORS registered for all origins; webhook secret from env GITLAB_WEBHOOK_SECRET (default 'sovereign-snapkitty'); port from env PORT (default 4700); req → boolean: true only if the X-Gitlab-Token header timing-safe-equals GITLAB_SECRET (false if header missing); (event, body) → {pipeline, context} or null: Push Hook → code-review; Merge Request Hook → mr-review; Pipeline Hook → pipeline-diagnose; Note Hook / Merge Request Note Hook → direct-command only for /snapkitty or /sk comments; Job Hook → job-fix only for failed builds; anything else → null | TODO | TODO | TODO | PENDING (K65) |
| backend/gitlab/webhook-receiver.mjs | app.post('/webhook') / app.get('/health'); top-level app.listen | route handler: reject with 401 on bad token; classify the event (ignored events get {status: 'ignored'}); WORM-seal the event via wormSeal; fire route() asynchronously via setImmediate and push the result to ABZU; reply {status: 'accepted', pipeline, worm, seal}; route handler: return {status: 'SNAPKITTY_GITLAB_ONLINE', pipelines: [code-review, mr-review, pipeline-diagnose, direct-command, job-fix], orchestrator: 'ROBOB shadow', abzu_ide, worm: 'sealed'}; start the server and log the webhook/pipeline/ABZU endpoints | TODO | TODO | TODO | PENDING (K65) |
| backend/gitlab/worm-chain.mjs | WORM_DIR / WORM_FILE / prevHash; ensureDir / wormSeal / readWorm | `<cwd>/.worm` directory path; `<cwd>/.worm/gitlab_chain.jsonl` file path; previous entry hash, initialised to 64 zeros; create WORM_DIR recursively if it does not exist; data → append a JSONL entry {ts, prev_hash, this_hash (SHA-256 of `prevHash:ts:data JSON`), ...data} to WORM_FILE, advance prevHash, and return the entry; (limit=20) → last `limit` chain entries in reverse order, or [] if the file is missing/unreadable | TODO | TODO | TODO | PENDING (K64) |

Note: `backend/gitlab/webhook-receiver.mjs` imports `route` from
`'../orchestrator/robob.mjs'`, `pushToAbzu` from `'../abzu/bridge.mjs'`,
and `wormSeal` from `'../worm/chain.mjs'` — paths that do not match the
sibling files in this tree (`robob-orchestrator.mjs`, `abzu-bridge.mjs`,
`worm-chain.mjs`). `backend/gitlab/robob-orchestrator.mjs` imports
`postToGitLab` from `'../gitlab/api.mjs'`, which does not match the
sibling file `gitlab-api.mjs`. Recorded as found; no fix attempted.

#### backend/relational-engine/ — kernels K59–K61, K71, K72

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/relational-engine/evalo.mjs | FAIL / EMPTY; walk / unify / conde / fresh | null, the unification failure sentinel; {}, the empty substitution; (u, s) → follow `_.N` logic-variable bindings in substitution s until a non-variable or unbound variable; (u, v, s) → extended substitution binding logic variables, or FAIL; handles atoms, arrays element-wise, and objects key-wise (keys of u must exist in v); (...clauses) generator → yield from each clause generator in order (disjunction); (f) generator → yield f(`_.N`) with a fresh auto-incremented logic-variable name (counter on fresh._n) | TODO | TODO | TODO | PENDING (K59/K71) |
| backend/relational-engine/evalo.mjs | blake3; REFINEMENTS (compilation / bytecode / policy-verdict / execution / bifrost-seal) | data → SHA-256 hex digest of the string or JSON of data (named blake3, implemented with SHA-256); tag-type → validator function returning error strings: compilation requires source/language, checks sourceHash against blake3(source), ISO8601 timestamp; bytecode requires non-empty payload, checks artifactHash, requires compiledFrom CID; policy-verdict EVIDENCE requires all rules PASS, SILENCE requires a FAIL, confidence must be 0–1; execution compileDurationNs ≥ 0, executionDurationNs > 0, checks resultHash; bifrost-seal requires bifrostCid, sealedAt, signature, sealedByPubkey | TODO | TODO | TODO | PENDING (K71) |
| backend/relational-engine/evalo.mjs | selfCorrect | (tagType, tag, maxIter=5) → {tag, log[], iterations, valid, errors?}; repeatedly validate with REFINEMENTS and auto-patch sourceHash/artifactHash/resultHash/confidence until valid or uncorrectable/max iterations | TODO | TODO | TODO | PENDING (K71) |
| backend/relational-engine/evalo.mjs | compileForward / compileBackward / processTag / recordEmbedding | (source, language) → EmojiScript payload string: numbers become `🔢N`, operators +/−/*/mod become ➕/➖/✖️/➗/🤝, terminated with ↩️; payload → inferred Clojure source string `(op arg1 arg2 …)` from 🔢 tokens and the operator emoji, or null if no operator/≥2 args; (tagType, data, opts={}) → full tag result {tagType, input, forward, backward, reflexive, correctionLog, iterations, valid, proofCertificate, tag, errors?}; self-correct, run forward compile for compilation tags, backward synthesis for bytecode tags, reflexivity round-trip check, build a relational-proof certificate; (store, tagType, stage, data, proofCert) → append a neural-bridge entry {tagType, stage, hash, refinementConstraintsMet, refinementViolations, selfCorrectionAttempts, reflexive, timestamp} to store and return it | TODO | TODO | TODO | PENDING (K71) |
| backend/relational-engine/examples/tree-invert.mjs | TREE_INPUT / TREE_OUTPUT; z3SwapInvariant | input tree [1, [2, [], []], [3, [], []]] (the (1 (2 () ()) (3 () ())) tree); expected inverted tree [1, [3, [], []], [2, [], []]]; (leftIn, rightIn, leftOut, rightOut) → {sat: true, model: {left_out, right_out}} if leftOut==rightIn and rightOut==leftIn; else {sat: false, reason} (duplicate-left case or generic failure) | TODO | TODO | TODO | PENDING (K61) |
| backend/relational-engine/examples/tree-invert.mjs | treeInvertPartial / treeInvertActual / resolveHole / main | t → [val, '_.hole', treeInvertActual(left)]: partial AST with the hole as logic variable '_.hole'; t → correctly inverted tree [val, invert(right), invert(left)], [] for empty input; (t, candidates[]) → try each candidate on the hole, checking z3SwapInvariant per pass and logging failures; return {pass, ast, log (mutationLog), model} on first SAT, or {pass: candidates.length, ast: null, log, model: null} if none satisfy; demo driver: print input/expected, run Pass 1 (hole = treeInvert(cadr), UNSAT duplicate) and Pass 2 (hole = treeInvert(caddr), SAT swap), build the result object {verification_trace, mutation_log, verified_payload (algorithm/AST/output), lean4_certificate (tree_invert_correct), status, transformation_summary, worm_seal (16-char SHA-256), output_matches_expected}, print it, exit 1 on mismatch | TODO | TODO | TODO | PENDING (K61) |
| backend/relational-engine/pipeline.mjs | blake3 / makeTag | data → SHA-256 hex digest of the string or JSON of data (named blake3, implemented with SHA-256); (type, fields) → {tagType: type, createdAt (ISO timestamp), ...fields} | TODO | TODO | TODO | PENDING (K60) |
| backend/relational-engine/pipeline.mjs | TEMPLATES (compilation→bytecode / bytecode→policy-verdict / policy-verdict→capability-grant / execute / execution→bifrost-seal / →verified-receipt) | phase-name → async template function: compilation→bytecode processes the compilation tag, builds a bytecode tag, records an embedding, returns {tag, reflexive, proof} or {error, phase}; bytecode→policy-verdict applies Prolog-style safety/bounds rules, builds a policy-verdict tag with EVIDENCE/SILENCE decision, records an embedding; policy-verdict→capability-grant returns an error unless the decision is EVIDENCE, else builds a capability-grant tag with EXECUTE/SEAL and delegation proof; execute runs the claimguard gate, runs evalEmojiScript, builds an execution tag with durations/result/resultHash, records an embedding; execution→bifrost-seal builds a bifrost-seal tag with blake3: CID, ed25519 signature, chained previousCid, records an embedding; →verified-receipt builds a verified-receipt tag aggregating proofs, validity, neural confidence, correction totals, phases completed | TODO | TODO | TODO | PENDING (K60) |
| backend/relational-engine/pipeline.mjs | evalEmojiScript / runPipeline | payload → {value, error?}: stack VM over 🔢 pushes and ➕/➖/✖️/➗ (÷0 → null)/🤝, stopping at ↩️; return top of stack or null; (source, language='clojure', opts={}) → run all template phases in order (compilation→bytecode → policy-verdict → capability-grant → execute → bifrost-seal → verified-receipt), returning {receipt, chain (tags), neuralStore, markdownArtifact} or {error, phase / verdict / chain} on failure | TODO | TODO | TODO | PENDING (K60) |
| backend/relational-engine/pipeline.mjs | renderMarkdown / tagToXml | (compilationTag, chain, receipt) → markdown artifact string with one ```xml block per tag; (tag, indent=0) → XML string serialising a tag's fields (skipping tagType/createdAt/nulls) with nested objects JSON-encoded | TODO | TODO | TODO | PENDING (K60) |
| backend/relational-engine/relational-refinement-engine.mjs | ENGINE_CONFIG; FAIL / EMPTY | engine metadata {core: 'Relational-Lisp-Evaluator-5Line', solver_mode: 'SMT_VERIFIED_SYNTHESIS', max_refinement_depth: 10, max_mutation_depth: 5, version: '3.0.0'} plus runtime_state {current_iteration: 0, holes_unfilled: 0, proof_status: 'UNSATISFIED', type_check_status: 'PENDING'}; null, the unification failure sentinel; {}, the empty substitution | TODO | TODO | TODO | PENDING (K59) |
| backend/relational-engine/relational-refinement-engine.mjs | walk / unify / conde / _varN / fresh / reify / lookupo / evalo | (u, s) → follow `_.N` logic-variable bindings in substitution s; (u, v, s) → extended substitution or FAIL; handles atoms, arrays element-wise, objects key-wise; (...clauses) generator → yield from each clause generator in order; module-level counter for fresh logic-variable numbering; (f) → f(`_.${++_varN}`) (returns the result of f directly, not a generator); (v, s) → v with all logic variables resolved through s (recurses into arrays/objects); (sym, env, val, s) → substitution unifying val with the env binding for sym, or FAIL (recursive association-list lookup); (expr, env, val, s=EMPTY, depth=0) generator → yield substitutions satisfying the 5-line relational evaluator: symbol lookup, number/boolean literal equality, lambda→closure, and 2-element application via closure evaluation; stop yielding past max_refinement_depth | TODO | TODO | TODO | PENDING (K59) |
| backend/relational-engine/relational-refinement-engine.mjs | LH_REFINEMENTS (NonEmptyExpr / ValidAST / QuineProof / Synthesis); MUTATION_PASSES (REFACTOR / INVARIANT_FIX / STRUCTURAL_PRUNE) | refinement name → predicate: NonEmptyExpr requires non-null, length > 0; ValidAST requires no undefined nodes and no `_.N` holes; QuineProof requires evalo(p, [], p) to yield at least one result; Synthesis requires ValidAST plus unification with spec when given; pass name → AST rewrite function: REFACTOR reifies the AST with the substitution; INVARIANT_FIX replaces holes with null, empty arrays become [null]; STRUCTURAL_PRUNE removes null/undefined subtrees, returning null for emptied structures | TODO | TODO | TODO | PENDING (K59) |
| backend/relational-engine/relational-refinement-engine.mjs | synthesizeAndVerify / synthesize / findQuines / sha256 / sealResult | (input, spec=null, options={}) → INSPECT→GENERATE→VERIFY→MUTATE→EMIT loop up to max_mutation_depth: return {verification_trace (iterations_required, liquid_invariants_checked, smt_proof_status), mutation_log[], verified_payload, status ('SUCCESS'/'ERROR'), transformation_summary, engine_state}; (expectedVal, env=[]) async generator → yield {expr, substitution} for expressions that evalo to expectedVal, skipping unresolved logic variables; (seed=null) async generator → yield {quine, proof: 'eval quine == quine'} for expressions where evalo(e, [], e) succeeds and ValidAST passes; data → full SHA-256 hex digest; result → {...result, worm_seal (16-char SHA-256 of verified_payload JSON), full_seal} | TODO | TODO | TODO | PENDING (K59) |

Note: `backend/relational-engine/examples/tree-invert.mjs` imports
`synthesizeAndVerify` and `sealResult` from
`'../relational-refinement-engine.mjs'` but never calls them; the demo
computes its own seal inline. Recorded as found.

#### backend/semantic-passes.mjs + backend/snap-os-bridge/ — kernels K74, K75, K63

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| backend/semantic-passes.mjs | blake3 / telemetryPass / policyPass / sealingPass / rightsPass / runAllPasses | data → SHA-256 hex digest of the string or JSON of data (named blake3, implemented with SHA-256); bytecodeTag → {pass: 'telemetry', bytecodeHash, opCount, numericPushes (🔢 count), arithmeticOps (➕/➖/✖️/➗/🤝 count), stackDepthEst (nums − arith, ≥0), timestamp}; (bytecodeTag, telemetry) → {pass: 'policy', engine: 'trust-deed-v1.0', bytecodeHash, violations[] (missing artifact hash / missing compiledFrom / empty payload / opCount > 10000), decision ('ALLOWED'/'DENIED'), confidence (0.99/0.0)}; (bytecodeTag, executionTag, prevSeal) → {pass: 'sealing', seal (blake3 of content, chained with prevSeal.seal when present), bytecodeHash, resultHash, previousSeal, algorithm: 'sha256-chain', sealedAt, immutable: true}; (policyResult, bobVerdict) → {pass: 'rights', score (bobVerdict.score or 0.99/0.1 from policy), capabilities (['READ_ONLY'] if downgraded else ['EXECUTE','SEAL','DELEGATE']), downgraded (policy DENIED or score < 0.42), requiresHumanReview, reason}; (bytecodeTag, executionTag, prevSeal, bobVerdict) → {telemetry, policy, sealing, rights} by running the four passes in sequence | TODO | TODO | TODO | PENDING (K74) |
| backend/snap-os-bridge/claimguard.mjs | encodeAsSgml / z3OracleCheck / guardClaim | claim → minimal SGML document string with DOCTYPE claim element declarations and <claim><source><bytecode><result><actor> elements (values XML-escaped); sgml → {valid, reason}: structural check for required SGML elements, then reject empty results and results containing hedge phrases ("i think", "probably", "it seems", "might be", "could be", "i believe"); otherwise {valid: true, reason: 'Structural + hedge check passed'}; claim → {verified: true, cid ('blake3:' + SHA-256 of SGML), seal {cid, verified, oracle: 'dsssl-z3-structural', reason, timestamp}, sgml} on pass, or {verified: false, reason, sgml} on failure | TODO | TODO | TODO | PENDING (K75) |
| backend/snap-os-bridge/jit-gateway.mjs | PORT / SNAP_OS_BIN; respond / readBody / sealToBifrost / server | port from env SNAP_OS_BRIDGE_PORT (default 8001); snap-os binary path from env SNAP_OS_BIN (default '../snap-os/target/release/bifrost'); (res, status, body) → write JSON response with the given status code; req → parsed JSON request body, or {} on parse failure; (bytecode, soulId) → spawn SNAP_OS_BIN with `seal --stdin` (SOUL_ID env set), returning {cid (SHA-256 of bytecode), seal (binary stdout), verified: true} on exit 0, or {cid, seal: 'blake3:<cid>', verified: false, note: 'snap-os not compiled yet'} on non-zero exit or spawn error; HTTP server handling POST /api/snap-os/jit (requires bytecode, seals via sealToBifrost, returns {result: bytecode, ...seal result}), GET /api/snap-os/worm/:cid (stub lookup-not-wired response), POST /api/snap-os/verify/:cid (stub {valid: true, note: 'awaiting snap-os binary'}), and 404 {error: 'not found'} otherwise | TODO | TODO | TODO | PENDING (K63) |

#### bin/clojure-to-bytecode.mjs + demo files — kernels K120, K124

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| bin/clojure-to-bytecode.mjs | __dirname; ClojureParser / constructor / parse / parseForm | directory of this file; recursive-descent Clojure parser tracking source, pos, line, col; (source) → initialise pos=0, line=1, col=1; no args → array of parsed top-level forms; no args → dispatch on the current char to list/vector/map/quote/string/keyword/number/symbol parsers; throw on unexpected characters | TODO | TODO | TODO | PENDING (K120; candidate: janet/lisp-machine.janet parse/tokenize — equivalence not demonstrated: different AST shape, Clojure vectors/maps/keywords) |
| bin/clojure-to-bytecode.mjs | ClojureParser.parseList / parseVector / parseMap / parseQuote / parseString / parseKeyword / parseNumber / parseSymbol / skipWhitespaceAndComments / peek / consume | no args → {type: 'list', elements} from a parenthesised form; {type: 'vector', elements} from a bracketed form; {type: 'map', pairs: [[key, value], …]} from a braced form; {type: 'quote', value} from a `'`-prefixed form; {type: 'string', value} handling \n, \t and other escapes; {type: 'keyword', value} from a `:`-prefixed token; {type: 'number', value: parseFloat} from an optional `-` plus digits/dots; {type: 'symbol', value} from symbol characters; advance past whitespace (tracking line/col) and `;` line comments; return the current source character; (expected) → advance one char if it matches, else throw `Expected '<expected>'…` | TODO | TODO | TODO | PENDING (K120) |
| bin/clojure-to-bytecode.mjs | ClojureToEmojiScript / constructor / compile / compileForm / compileList / compileVector / handleSymbol / emitPush / genLabel / generateEmojiscript | Clojure → EmojiScript bytecode compiler with bytecode[], constants[], symbolTable Map, labels Map, labelCounter, verbose flag; (verbose=false) → initialise empty bytecode/constants/symbolTable/labels and labelCounter=0; clojureSource → {success: true, bytecode, constants, symbolTable (as object), emojiscript} or {success: false, error, phase: 'compile'} on parse/compile error; form → dispatch by form type: numbers/strings/keywords/quotes push constants, symbols load via handleSymbol, lists via compileList, vectors via compileVector; form → compile operator calls: +/−/*/÷ emit ➕/➖/✖️/➗ per extra arg, `and` emits 🤝, `or` emits 👐, `if` emits ❓/jump-label/➡️/end-label with label fixups, other calls compile fn + args then emit ⚡ + arg count; empty list pushes null; form → compile each element then emit 🏗️ + element count; sym → assign a new symbol-table index if unseen, emit 📤 + index; value → append the value to constants and emit 🔢 + constant index; no args → next `__label_<n>` string; no args → space-joined bytecode string | TODO | TODO | TODO | PENDING (K120) |
| bin/clojure-to-bytecode.mjs | main | CLI entry: --help/-h or no args prints usage and exits 0; --version prints the version and exits 0; otherwise read the input .clj file, compile it, write the .emojis output (default input name with .clj→.emojis, overridable with --output/-o), print counts/sizes, exit 1 on failure | TODO | TODO | TODO | PENDING (K120) |
| demo-self-modifying-lisp.mjs | RESET / GREEN / CYAN / YELLOW / RED / BOLD / DIM / MAGENTA; blake3 / sleep / print / banner | ANSI colour constants; data → SHA-256 hex digest of the string or JSON of data (named blake3, implemented with SHA-256); ms → resolve after ms milliseconds; (text, delay=30) → write text to stdout one character at a time with `delay` ms between characters, then a newline; no args → clear the console and print the 4-line SNAPKITTY banner box with delays | TODO | TODO | TODO | PENDING (K124) |
| demo-self-modifying-lisp.mjs | isVar / walk / unify / fillHole / z3Check / evalLisp | x → true if x is a string starting with '?'; (x, env Map) → follow '?'-variable bindings in env until unbound; (u, v, env Map) → new Map with the binding added, or null on failure; handles atoms, '?'-variables, and equal-length arrays element-wise; (partialProgram, target, examples) → try 3 hard-coded candidate S-expressions, unifying each against partialProgram with ?fn pre-bound to 'append'; return {candidate, env, iterations} for the first match, or null; (candidate, examples) → {valid, errors[]}: check candidate is an array starting with 'if', then run evalLisp on each example and record mismatches; (expr, env, args) → evaluate the demo's tiny Lisp (if, null?, cons, car, cdr, append) over the given args; non-arrays return args[0]; errors return null | TODO | TODO | TODO | PENDING (K124) |
| demo-self-modifying-lisp.mjs | genLean4Cert / runDemo | (program, oracle, iterations, seal) → Lean 4 certificate source string (appendSynth definition + append_synth_correct theorem) with iteration/oracle/seal metadata embedded; no args → scripted 7-step demo: banner, partial program with hole, examples as constraints, 3 miniKanren synthesis iterations (2 rejected, 1 accepted), reflexivity hash check, claimguard oracle gate, Lean 4 certificate, Bifrost WORM seal, and a final verified-receipt box | TODO | TODO | TODO | PENDING (K124) |
| record-demo.mjs | WIDTH / HEIGHT / FPS / OUTPUT; recordDemo | constants: 1280 browser viewport width, 800 height, 30 FFmpeg frame rate, 'docs/demo.mp4' output video path; no args → launch headless Puppeteer, load file://docs/demo.html at 1280×800, spawn ffmpeg (gdigrab desktop capture, libx264, crf 23, yuv420p) to OUTPUT, click the `button[onclick="runDemo()"]` button, wait 18 seconds, stop ffmpeg with 'q', close the browser, and log the saved video path and size in MB | TODO | TODO | TODO | PENDING (K124) |

### docs/ + governance/ + orchestrator/shadow/ + skclisp-formal/ — JavaScript/Python (37 files) — kernels K39–K50, K69–K70, K103–K111, K121–K124

All symbols PENDING unless noted. The `orchestrator/shadow/runtime/`
files are byte-identical copies of the `backend/bob/shadow-runtime/`
files inventoried above (same worm-tree content, inventoried separately
because both trees exist); their kernels (K69–K70) are EXCLUDED from
port.

#### docs/assets/ + docs/sw.js + native/pkg/ — kernels K88–K101, K124

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| docs/assets/skclisp_crypto_wasm.js | Blake3VerificationResult (+ __wrap / __destroy_into_raw / free / get/set error_code / get/set valid) | wasm-backed result class with `valid` (boolean) and `error_code` (number) fields; wrap a raw wasm pointer into an instance; release the JS wrapper and return the raw wasm pointer; free the underlying wasm allocation; read/write the wasm `error_code` / `valid` fields | TODO | TODO | TODO | PENDING (K88/K89 — wasm-bindgen generated glue for native/crypto-wasm.rs) |
| docs/assets/skclisp_crypto_wasm.js | Ed25519VerificationResult (+ __wrap / __destroy_into_raw / free / get/set error_code / get/set valid) | wasm-backed result class with `valid` (boolean) and `error_code` (number) fields; same wrapper/free/accessor contract as above | TODO | TODO | TODO | PENDING (K92 — wasm-bindgen generated glue) |
| docs/assets/skclisp_crypto_wasm.js | MutationValidationResult (+ __wrap / __destroy_into_raw / free / get/set error_code / get/set valid) | wasm-backed result class with `valid` (boolean) and `error_code` (number) fields; same wrapper/free/accessor contract as above | TODO | TODO | TODO | PENDING (K95 — wasm-bindgen generated glue) |
| docs/assets/skclisp_crypto_wasm.js | ProofCertificateValidationResult (+ __wrap / __destroy_into_raw / free / get/set error_code / theorem_id / theorems_covered / valid) | wasm-backed result class with `valid` (boolean), `error_code`, `theorem_id`, `theorems_covered` (numbers) fields; same wrapper/free/accessor contract as above, plus theorem_id/theorems_covered accessors | TODO | TODO | TODO | PENDING (K98 — wasm-bindgen generated glue) |
| docs/assets/skclisp_crypto_wasm.js | blake3_hash / blake3_verify_wasm / ed25519_verify_wasm / init_wasm | Uint8Array input → 32-byte Blake3 digest as Uint8Array; (payload, expected_digest Uint8Arrays) → Blake3VerificationResult; (message, signature, public_key Uint8Arrays) → Ed25519VerificationResult; call the wasm module's `init_wasm` initializer → void | TODO | TODO | TODO | PENDING (K88/K89/K92/K101 — wasm-bindgen generated glue) |
| docs/assets/skclisp_crypto_wasm.js | validate_mutation_wasm / validate_proof_certificate_wasm / initSync / default (__wbg_init) | (event_id, generation, source_hash, bytecode_hash, native_code_hash, actor_signature) → MutationValidationResult (8-point mutation gate); cert_bytes Uint8Array → ProofCertificateValidationResult; synchronously instantiate the wasm module from bytes/Module → wasm exports; asynchronously load/instantiate `skclisp_crypto_wasm_bg.wasm` (default URL) → wasm exports | TODO | TODO | TODO | PENDING (K95/K98/K101 — wasm-bindgen generated glue) |
| docs/sw.js | CACHE / CORE; install / activate / fetch event handlers | constant cache name 'snapkitty-sovereign-v1.1'; constant list of precached URLs ('/sovereign-emulator/' and '/sovereign-emulator/index.html'); call skipWaiting() and precache CORE into CACHE (failures swallowed); delete every cache whose key is not CACHE, then call clients.claim(); serve a cached response if present, else network fetch, else fall back to cached '/sovereign-emulator/' | TODO | TODO | TODO | PENDING (K124 — service worker; frontend, no computational kernel) |
| native/pkg/skclisp_crypto_wasm.js | (entire file) | DUPLICATE: byte-identical to docs/assets/skclisp_crypto_wasm.js (md5 b643d6c8b274eac38d19a50111107f80, 543 lines) — same exported API surface: classes Blake3VerificationResult, Ed25519VerificationResult, MutationValidationResult, ProofCertificateValidationResult (with __wrap/__destroy_into_raw/free and the same getters/setters), and functions blake3_hash, blake3_verify_wasm, ed25519_verify_wasm, init_wasm, validate_mutation_wasm, validate_proof_certificate_wasm, initSync, default __wbg_init | TODO | TODO | TODO | PENDING (K88–K101 — duplicate of the docs/assets glue; one Janet replacement covers both) |

#### docs/js/ — kernels K46, K120–K122, K124

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| docs/js/clojure-to-emojiscript.mjs | ClojureParser.constructor / parse / parseForm / parseList / parseVector / parseMap / parseQuote / parseString / parseKeyword / parseNumber / parseSymbol / skipWhitespaceAndComments / peek / consume | (source string) → parser state with pos/line/col = 0/1/1; parse the whole source → array of top-level forms; dispatch on the next character → list/vector/map/quote/string/keyword/number/symbol node, or throw on an unexpected character; consume `(...)` → {type:'list', elements}; `[...]` → {type:'vector', elements}; `{...}` as key/value pairs → {type:'map', pairs}; `'form` → {type:'quote', value}; a double-quoted string with \n/\t escapes → {type:'string', value}; `:name` → {type:'keyword', value}; an optional `-` plus digits/dot → {type:'number', value: parseFloat}; symbol characters → {type:'symbol', value}; advance past whitespace (tracking line/col) and `;` comments → void; return the current source character without advancing; assert the current character equals `expected`, advance, return it, or throw | TODO | TODO | TODO | PENDING (K120 — duplicate of bin/clojure-to-bytecode.mjs ClojureParser; one Janet replacement covers both) |
| docs/js/clojure-to-emojiscript.mjs | ClojureToEmojiScript.constructor / compile / compileForm / compileList / compileVector / handleSymbol / emitPush / genLabel / generateEmojiscript | initialise empty bytecode, constants, symbolTable, labels, labelCounter; Clojure source string → {success, bytecode, constants, symbolTable, emojiscript} or {success:false, error, phase:'compile'}; dispatch a parsed form by type to push/load/list/vector/keyword/quote compilation; compile `+ - * / and or if` and generic function calls to emoji opcodes (➕ ➖ ✖️ ➗ 🤝 👐 ❓ ➡️ ⚡); compile vector elements then emit 🏗️ ALLOC with the element count; intern a symbol in the symbol table and emit 📤 LOAD with its index; append a value to constants and emit 🔢 PUSH with its index; return a fresh `__label_N` string; join the bytecode array into a space-separated emoji string | TODO | TODO | TODO | PENDING (K120 — duplicate of bin/clojure-to-bytecode.mjs ClojureToEmojiScript) |
| docs/js/clojure-to-emojiscript.mjs | ClojureCompiler.compile / compileFile / generateCLI (+ default export) | static: Clojure source → compiler result object (delegates to ClojureToEmojiScript); static: file path → read the file with `fs` (Node only) and compile it, or throw in a browser; static: no input → return the text of a Node CLI script wrapping the compiler; default export is the same class as the named export | TODO | TODO | TODO | PENDING (K120) |
| docs/js/fontana-decoder.mjs | FontanaDecoder.dictionary / decode / render | constant 16-entry lookup table mapping Fontana words (agent, trust, audit, seal, boot, debate, vault, export, lisp, runtime, verified, sealed, approved, denied, active, online) to {lisp, vm, bytes} triples; Fontana output string → {input, lispExpr, vmProgram, bytes, tokenCount, matched} (unknown tokens pass through / map to 0x00); decode-result object → boxed ASCII-art text rendering of input/Lisp/VM/bytes/token counts | TODO | TODO | TODO | PENDING (K124) |
| docs/js/fontana-ffi-sim.mjs | FontanaFFI.rules / react / render | constant 8-entry table mapping symbols (agent, trust, audit, seal, debate, lisp, vault, runtime) to lists of 3 possible transform words each; array of symbols → {input, output, inputTokens, outputTokens} where each known symbol is replaced by a randomly chosen transform (uses Math.random); react-result object → boxed ASCII-art "FONTANA REACTION CHAMBER" text | TODO | TODO | TODO | PENDING (K124) |
| docs/js/lisp-expand.mjs | LispExpand.expansions / expand / _expandForm / render | constant 10-entry table mapping lowercase expression strings (e.g. `'(agent trust audit)'`, `'(agent status)'`) to their expanded Lisp strings; expression string → {input, expansion, steps, safe:true} via the table, else via _expandForm on the parsed form, else identity; parsed S-expression → rewrite arithmetic ops to `(calc op …)` and known agent ops to `(op)`, else SExprParser.toString(form); expand-result object → boxed ASCII-art "LISP EXPAND" text | TODO | TODO | TODO | PENDING (K124) |
| docs/js/lisp-machine-legacy.mjs | LispMachine.env; safeOps['+'] / ['-'] / ['*'] / ['/'] / quote / list / car / cdr / cons | mutable environment object (initially {}) used for symbol lookup; number array → sum (identity 0) / first minus the rest / product (identity 1) / first divided by the rest; args → first arg unevaluated; args → args as an array; args → first element of the first arg, or null; args → first arg minus its first element, or []; (x, list) → [x, ...list], or [x, y] if the second arg is not a list | TODO | TODO | TODO | PENDING (K121; candidate: janet/lisp-machine.janet — equivalence not demonstrated: legacy machine has no closures, no depth guard, env is a plain object) |
| docs/js/lisp-machine-legacy.mjs | LispMachine.safeOps['agent-status'] / ['trust-score'] / ['draw-agent'] / ['woz-vault-count'] / ['seal-state'] | no input → fixed simulated agent-status string (reads no state); no input → trust percentage string computed from WozVault.readAuditLog() SEAL events; no input → fixed ASCII-art agent string; no input → count of WozVault.readAuditLog() entries; no input → sealed-event count and truncated last seal string from WozVault.readAuditLog() | TODO | TODO | TODO | PENDING (K121) |
| docs/js/lisp-machine-legacy.mjs | LispMachine.eval | parsed expression → evaluated value: null/number pass through, strings look up `env` (else return the string), lists evaluate the operator via safeOps or return [op, ...evaluatedArgs] | TODO | TODO | TODO | PENDING (K121) |
| docs/js/lisp-patterns.mjs | LispPatterns.agentArt / vaultArt / sealArt / render | constant ASCII-art string of the Lisp agent banner; constant ASCII-art string of the WOZ VAULT banner; constant ASCII-art string of the SEAL STATE banner; pattern name string → the matching art string, or '' if unknown | TODO | TODO | TODO | PENDING (K124 — static art, no computation) |
| docs/js/lisp-to-vm.mjs | LispToVM.opcodes / convert / render | constant 13-entry table mapping Lisp ops (boot, agent-status, trust-score, seal-state, woz-vault-count, draw-agent, debate, export, quote, +, -, *, /) to {bytecode, steps}; Lisp expression string → {input, op, bytecode, steps, ops} via SExprParser.parse and the opcode table (arithmetic inserts `PUSH n` per numeric operand; unknown forms get `PUSH 0xFF PRINT HALT`; atoms get `PUSH <atom> PRINT HALT`; unparseable input gets `HALT`); convert-result object → boxed ASCII-art "LISP → VM COMPILER (SIMULATED)" text | TODO | TODO | TODO | PENDING (K121) |
| docs/js/onnx-bridge.mjs | ort / session / tokenizer / modelReady; initONNXRuntime / loadModel | module-level state: ONNX Runtime Web module handle, initially null; ONNX inference session, initially null; tokenizer, declared but never assigned/used; module-level boolean state, initially false; no input → dynamically import onnxruntime-web from CDN, set `ort`, return true/false; no input → create an ONNX session for `all-MiniLM-L6-v2` from CDN with the wasm provider, set `modelReady`, return true/false | TODO | TODO | TODO | PENDING (K122; candidate: janet/onnx-embedding.janet — covers the mean-pool/normalize contract only; session/tokenizer/transport are PENDING) |
| docs/js/onnx-bridge.mjs | VOCABULARY / tokenize | constant 18-entry word→token-id table ([CLS] 101, [SEP] 102, [MASK] 103, [PAD] 0, plus the/is/and/a/to/of/in/human/mortal/socrates/knowledge/belief/truth/logic); text string → 128-element token-id array ([CLS] + word ids/[UNK] 100 + [SEP], zero-padded) | TODO | TODO | TODO | PENDING (K122) |
| docs/js/onnx-bridge.mjs | generateEmbedding / meanPool | text string → 384-dim normalized Float32Array embedding via the ONNX session, or fallbackEmbedding if the model is not ready / inference fails; hidden-state array → first 384 values copied into a Float32Array and L2-normalized | TODO | TODO | TODO | PENDING (K122; meanPool contract VERIFIED in janet/onnx-embedding.janet — the ONNX session call around it is PENDING) |
| docs/js/onnx-bridge.mjs | PRECOMPUTED / fallbackEmbedding / hashCode | constant 7-entry table mapping words (human, mortal, socrates, knowledge, truth, belief, logic) to 10-dim Float32Array vectors; text string → precomputed vector for a known first word, else a deterministic hash-seeded pseudo-random 384-dim normalized Float32Array; string → non-negative 32-bit Java-style hash integer | TODO | TODO | TODO | PENDING (K122) |
| docs/js/onnx-bridge.mjs | semanticSearch / cosineSimilarity | (query string, candidates array) → candidates with cosine similarity > 0.3, sorted descending, or all candidates at similarity 0.5 on error; (vector a, vector b) → cosine similarity in [0,1]-ish (0 on zero denominator) | TODO | TODO | TODO | PENDING (K122; candidate: janet/qdrant-search.janet cosine-similarity — equivalence not demonstrated: different threshold/error behaviour) |
| docs/js/onnx-bridge.mjs | ONNXBridge.initialize / embed / search / isReady / getStatus | no input → load the runtime then the model, return boolean; text string → embedding Float32Array (via generateEmbedding); (query, candidates) → ranked similarity results (via semanticSearch); no input → modelReady boolean; no input → {onnxReady, modelReady, provider} status object | TODO | TODO | TODO | PENDING (K122) |
| docs/js/sexpr-parser.mjs | SExprParser.parse / _readAtom / _readList / _readString / _readSymbol / toString | input string → parsed S-expression (number/string/symbol/array) or null for empty input; (input, pos) → {value, pos} dispatching to list/string/symbol readers after skipping spaces; (input, pos) → {value: items array, pos} for a parenthesized list; (input, pos) → {value: string, pos} for a double-quoted string; (input, pos) → {value, pos} where the value is a number if numeric, else the raw symbol string; expression → canonical S-expression string (`nil` for null, quoted strings, numbers, parenthesized lists) | TODO | TODO | TODO | PENDING (K121; candidate: janet/lisp-machine.janet parse — equivalence not demonstrated) |
| docs/js/sovereign-runtime.mjs | wasmModule / wasmReady; initWasm | module-level state: imported wasm module handle, initially null; module-level boolean state, initially false; no input → dynamically import `../wasm/skclisp_crypto_wasm.js`, initialize it, set wasmModule/wasmReady, return true/false | TODO | TODO | TODO | PENDING (K121) |
| docs/js/sovereign-runtime.mjs | parseLisp / tokenizeLisp / parseTokens | Lisp source string → {ast, tokens, valid:true, phase:'parse'} or {error:true, message, phase}; Lisp source string → token array (parens, quote, `;` comments skipped, string literals, symbols/numbers); (tokens, pos) → {ast, pos} or {error:true, message} for lists/quotes/numbers/symbols | TODO | TODO | TODO | PENDING (K121) |
| docs/js/sovereign-runtime.mjs | evaluateLisp / evalAst | (AST, env={}) → {result, valid:true, phase:'evaluate'} or {error:true, message, phase, stack}; (AST node, env) → evaluated value; numbers pass through, symbols look up env (throw if unbound), quotes return the quoted value, lists dispatch to builtinFunctions (throw on unknown function / non-symbol head), empty list → null | TODO | TODO | TODO | PENDING (K121) |
| docs/js/sovereign-runtime.mjs | builtinFunctions['+'] / ['-'] / ['*'] / ['/'] / list / quote / eq / atom / null / car / cdr / cons | numbers → sum; numbers → 0 if none, else left-fold subtraction; numbers → product; numbers → 0 if none, else left-fold division; args → args as an array; x → x; (a, b) → 'T' if strictly equal, else 'nil'; x → 'T' if not an object, else 'nil'; x → 'T' if null or 'nil', else 'nil'; list → first element or null; list → tail slice or null; (x, list) → [x, ...list] | TODO | TODO | TODO | PENDING (K121) |
| docs/js/sovereign-runtime.mjs | EMOJI_OPCODES; parseEmojiScript / executeEmojiScript | constant 15-entry emoji→opcode table (🔢 PUSH, ➕ ADD, ➖ SUB, ✖️ MUL, ➗ DIV, 🤝 AND, 👐 OR, 🌀 XOR, ➡️ JUMP, ❓ JIF, ↩️ RET, 🔑 CAP, ⚡ CALL, 🏗️ ALLOC, 📤 LOAD); EmojiScript source string → {bytecode} (PUSH consumes a following decimal operand) or {error:true, message, phase:'parse'}; EmojiScript source string → {result, stack, registers, instructionCount, valid:true, phase:'execute'} or {error:true, message, phase, stack} | TODO | TODO | TODO | PENDING (K121; candidate: the K46 EmojiScript VM — same opcode set as soulvm bytecode.rs, equivalence not demonstrated) |
| docs/js/sovereign-runtime.mjs | SoulVM.constructor / execute | initialise empty `stack`, registers {IP:0, SP:0}, 1024-entry Uint32 memory, `instructionCount` 0; bytecode array → {stack, registers, instructionCount}; implements PUSH/ADD/SUB/MUL/DIV/AND/OR/XOR/RET (JUMP/JIF/CAP/CALL/ALLOC/LOAD throw "Unknown opcode") | TODO | TODO | TODO | PENDING (K121/K46) |
| docs/js/sovereign-runtime.mjs | blake3Hash / ed25519Verify | string or byte array → {hash: hex, bytes, valid:true, phase:'blake3'} via wasmModule.blake3_hash, or {error:true, message, code:'NOT_READY'\|'blake3'}; (message, signature, publicKey) → {valid, errorCode, phase:'ed25519'} via wasmModule.ed25519_verify_wasm, or {error:true, message, code:'NOT_READY'\|'ed25519'} | TODO | TODO | TODO | PENDING (K121/K28) |
| docs/js/sovereign-runtime.mjs | SovereignRuntime.initialize / getStatus / wasmModule / parseLisp / evaluateLisp / executeEmojiScript / blake3Hash / ed25519Verify | no input → initWasm() result; no input → {wasm: 'ready'\|'loading', wasmModule: 'initialized'\|'not loaded'}; no input → the current wasmModule handle (or null); re-exported parseLisp / evaluateLisp / executeEmojiScript / blake3Hash / ed25519Verify (same contracts as above) | TODO | TODO | TODO | PENDING (K121) |

#### dsssl-synthesis/ — kernels K103–K109

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| dsssl-synthesis/dsssl-kernel.mjs | GroveNode.constructor / attr / selectFirst / selectAll | (gi, data='', children=[], attrs={}) → grove node with those fields; attribute name → attribute value or null; tag → first child with that `gi`, or null; tag → all children with that `gi` | TODO | TODO | TODO | PENDING (K103) |
| dsssl-synthesis/dsssl-kernel.mjs | parseGrove / lookup / unifyHole / evalGroveNode | SGML string → root GroveNode (strips comments/PIs/DOCTYPE/SGML declarations; nested skipWS/parseNode helpers; HOLE elements are empty nodes; attributes uppercased, quotes stripped) or null on failure; (varName, env association list) → bound value or null; (varName, candidate, env) → extended env if unbound, same env if equal, null on contradiction; (node, env) → number or 'UNBOUND': INT parses node.data, HOLE looks up its VAR, EXPR evaluates OP/LEFT/RIGHT with + * - / (division by zero → 'UNBOUND', unknown op → 0) | TODO | TODO | TODO | PENDING (K103/K105) |
| dsssl-synthesis/dsssl-kernel.mjs | TARGET_INVARIANT / synthesizeBindings / applyRule / serializeGrove / runDSSL | constant target value 20; (holeVar, candidates, env, rootNode) → {env, candidate, result} for the first candidate making the root evaluate to 20, or null; (node, solvedEnv) → new GroveNode: GROVE synthesizes `?x` from candidates 1–5 and wraps in `SYNTHESIZED-GROVE` with STATUS; EXPR/OP/INT/LEFT/RIGHT recurse; HOLE becomes `SYNTHESIZED-INT` if resolved else `UNRESOLVED-HOLE`; other nodes pass through; (node, indent=0) → indented SGML string for the node tree; (sgmlInput, options={}) → {status, transformation_summary, holes_found, synthesis, output_grove_sgml, worm_seal, verification_trace}; throw if the grove fails to parse; worm seal is the first 16 hex chars of SHA-256 over {output, synthesis} | TODO | TODO | TODO | PENDING (K105) |
| dsssl-synthesis/dsssl-synthesis-fixed.mjs | VERBOSE / parseSGML / astToSExpr / sExprToSGML | constant boolean: true when `--verbose` is in argv; SGML text → {tagName, attrs, children} tree (nested skipWhitespace/parseElement helpers; text children are trimmed strings); parsed SGML node → S-expression array [tagName, :attr, value, ..., children...] (strings pass through); (S-expression, indent=0) → SGML string (attributes from `:key value` pairs; empty children → self-closing tag) | TODO | TODO | TODO | PENDING (K103) |
| dsssl-synthesis/dsssl-synthesis-fixed.mjs | unify / deref / isVariable / termsEqual / occursCheck | (term1, term2, env=new Map()) → extended env Map, or null on failure (handles equal terms, `_`-prefixed variables with occurs check, and recursive list unification); (term, env) → term with variables recursively resolved through env; term → true if it is a string starting with `_`; (t1, t2) → deep structural equality for arrays, `===` otherwise; (variable, term, env) → true if the variable occurs in the dereferenced term | TODO | TODO | TODO | PENDING (K104) |
| dsssl-synthesis/dsssl-synthesis-fixed.mjs | main | no input → run the 6-phase pipeline on an embedded SGML grove (parse → DSSSL rule evaluation → miniKanren unification → Z3-style status check → verified SGML output → SHA3-256 hash + fresh Ed25519 keypair/signature), write `./dsssl_receipt.json`, exit 0/1 | TODO | TODO | TODO | PENDING (K105/K108) |
| dsssl-synthesis/dsssl-synthesis.mjs | SGMLGrove.parseToSExpr / tokenize / parseTokens / sExprToSGML | static: SGML string → S-expression tree via tokenize + parseTokens; static: SGML string → {type:'tag'\|'text', value} token array; static: (tokens, index) → {ast, index} building (tag :attr val ... children) S-expressions, collapsing single-element results; static: (S-expression, indent=0) → SGML string (attributes from `:key value` pairs; empty children → self-closing tag) | TODO | TODO | TODO | PENDING (K103) |
| dsssl-synthesis/dsssl-synthesis.mjs | DSSSLEvaluator.constructor / evaluateRule / processElement / processChildren / makeElement / getAttribute | initialise empty `environment` Map and `solutions` array; (rule, context) → evaluate DSSSL operators `element`, `process-children`, `make`, `attribute-string`, `string=?`, `if`, `let*` (with env save/restore); strings/non-arrays pass through; (pattern, body, context) → evaluate `body` in `context` (pattern only logged when VERBOSE); (context) → `context.slice(1)` (the children of the S-expression); (elementType, attrs, context) → [elementType, ...attrs]; (attrName, context) → value of `:attrName` in the S-expression, or null | TODO | TODO | TODO | PENDING (K106) |
| dsssl-synthesis/dsssl-synthesis.mjs | SExprMiniKanren.unify / deref / isVariable / termsEqual / occursCheck | static: same five miniKanren core contracts as dsssl-synthesis-fixed.mjs (unify with occurs check, deref, `_`-variable test, deep equality, occurs check) | TODO | TODO | TODO | PENDING (K104 — duplicate of the fixed-file core; one Janet replacement covers both) |
| dsssl-synthesis/dsssl-synthesis.mjs | synthesizeWithDSSL | no input → run the 6-phase pipeline on an embedded SGML grove (parse → DSSSL rules → unification → Z3-style check → verified SGML → SHA3-256 + fresh Ed25519 signature), write `./dsssl_receipt.json`, return {receipt, outputSGML, sgroveAST} | TODO | TODO | TODO | PENDING (K105/K108) |
| dsssl-synthesis/refine-eval-append.mjs | VERBOSE; MiniKanren.constructor / unify / deref / isVariable / termsEqual / occursCheck | constant boolean: true when `--verbose` is in argv; initialise empty `substitutions` Map and `constraints` array; same five miniKanren core contracts as above | TODO | TODO | TODO | PENDING (K104 — third copy of the same core; one Janet replacement covers all three) |
| dsssl-synthesis/refine-eval-append.mjs | MiniKanren.run / _runGoals / solution; AppendDomain.appendGoal | (goals, maxResults=10) → array of solution env Maps (up to maxResults); (goals, env, solutions, maxResults) → recursively satisfy `unify` and `conde` goals, pushing copies of env on success (note: `append_rec` goals have no handler and are silently ignored); (env, variables) → object mapping each variable to its dereferenced value; static: (x, y, z) → `conde` goal object with base case (x=[], y=z) and recursive case (x=['_h','_t'], z=['_h','_z'], plus an `append_rec` goal) | TODO | TODO | TODO | PENDING (K107) |
| dsssl-synthesis/refine-eval-append.mjs | CANDIDATES / validateWithZ3Semantics | constant 2-entry array: `candidate_1` (wrong base case, `cons` instead of unify, isCorrect:false) and `candidate_2` (correct base case, `eq`, isCorrect:true), each with id, name, code, ast, validationReason; (candidateId, ast, isCorrect) → {sat, model, unsatCore, semanticAnalysis} by checking whether the AST base case is `eq` (SAT, model `Z = [1,2,3]`) or `cons`/other (UNSAT with an unsat core) | TODO | TODO | TODO | PENDING (K107) |
| dsssl-synthesis/refine-eval-append.mjs | blake3Hash / ed25519Sign / ed25519KeyPair / generateLean4Certificate / synthesizeAppend | data (string or object) → SHA3-256 hex digest (labelled blake3; actually SHA3-256 via Node crypto); (message, secretKey hex) → Ed25519 detached signature as hex via TweetNaCl; no input → {publicKey, secretKey} hex strings from a fresh TweetNaCl keypair; (candidateId, ast, z3Result, astHash) → Lean 4 certificate text for `append_correct` with the synthesis trace and AST embedded as comments; no input → run the 4-phase pipeline (miniKanren candidate enumeration → Z3 validation → Lean 4 certificate to `./append_certificate.lean` → signed receipt to `./synthesis_receipt.json`), return {receipt, lean4Cert, certPath}, exit 1 if no candidate passes | TODO | TODO | TODO | PENDING (K107/K108) |
| dsssl-synthesis/test-dsssl.mjs | SGML / test | constant embedded SGML input expressing `(?x + 4) * 4 = 20`; test entry: run runDSSL(SGML) and assert (1) result.status === 'VERIFIED', (2) result.synthesis.candidate === 1, (3) result.synthesis.result === 20; on success print the hole resolution, worm seal, and output grove | TODO | TODO | TODO | OUT OF SCOPE (test file) |
| dsssl-synthesis/verify_receipt.mjs | (no symbols) | top-level script only, with no function or class definitions; it inline-reads `./synthesis_receipt.json`, verifies the Ed25519 signature with TweetNaCl, recomputes the SHA3-256 receipt-content hash, recomputes the SHA3-256 hash of `./append_certificate.lean`, prints a pass/fail verdict, and exits 0 if all three checks pass else 1 | TODO | TODO | TODO | OUT OF SCOPE (top-level verification script, no named symbols; its checks belong to K109) |

#### funtan/deed_validator_bridge.mjs — kernels K43, K44

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| funtan/deed_validator_bridge.mjs | stripComments / tokenize / parseExpr / parseFuntan | source string → source with `;;` comments removed per line; source string → token array (parens, double-quoted strings kept with quotes, atoms); (tokens, pos) → [expr, newPos] where atoms become strings/numbers/booleans and `(...)` becomes nested arrays; source string → array of top-level S-expressions | TODO | TODO | TODO | PENDING (K43) |
| funtan/deed_validator_bridge.mjs | extractSpec / validateDeed / loadFuntanSpec / EXAMPLE_DEED | parsed expressions → spec object built from the `deed-spec` form's fields (single value unwrapped, multiple values kept as an array); (spec, deed) → {valid, errors, spec, deed} checking trust-score min/max, seal min length, seal-must-cover, expiry-required, globally-blocked-actions, authority-min-trust, and status-values; Funtan source string → spec object via parseFuntan + extractSpec; constant example deed object (agentId `METATRON`, trustScore 1.0, 64-char zero seal, 24h expiry, status `active`, allowed actions read/write/seal) | TODO | TODO | TODO | PENDING (K44) |

#### governance/agents/ + governance/worm-chain.mjs — kernels K39–K50

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| governance/agents/bifrost-translator.mjs | TARGETS; BRIDGE_TEMPLATES.rust / lean4 / haskell / apl / prolog / typescript / elixir / python | constant 8-entry table (rust, lean4, haskell, apl, prolog, typescript, elixir, python) mapping each target to {ext, header, lang}; (name, logic) → Rust stub function text with the source logic commented out and a `todo!`; Lean 4 stub definition with a `sorry`; Haskell stub with `error "bifrost: implement native logic"`; APL stub function returning identity `⍵`; Prolog module stub whose predicate is `true`; TypeScript stub function that throws; Elixir module stub whose `run/1` raises; Python stub function raising `NotImplementedError` | TODO | TODO | TODO | PENDING — STUB GENERATOR: emits unimplemented stubs in 8 languages; a Janet replacement must not reproduce stub emission as computation (flagged, not a translation target as-is) |
| governance/agents/bifrost-translator.mjs | toSnake / toCamel / toPascal / toUpper / detectLang / extractName | string → lowercased string with non-alphanumerics replaced by `_`; string → lowerCamelCase string; string → UpperCamelCase string (via toCamel); string → uppercased string with non-alphanumerics replaced by `_`; file path → language key from its extension, or 'unknown'; file path → basename without its extension | TODO | TODO | TODO | PENDING |
| governance/agents/bifrost-translator.mjs | callLLM / run | (source, sourceLang, targetLang, content) → translated code string via the Anthropic API when `BIFROST_USE_LLM=1` and a key is set, else null (all failures → null); (options={}) → translate the `--source` file to each `--targets` language (LLM first, structural template fallback), write `<name>-bifrost<ext>` files, seal a `BIFROST`/`translation-complete` event via sealEvent, return {status, seal, results, source} or {status:'SKIPPED', ...} when no source is given | TODO | TODO | TODO | PENDING — callLLM is a hosted-AI dependency; the directive forbids hosted AI dependencies in the active build (flagged, not a translation target as-is) |
| governance/agents/icp-verifier.mjs | STATE_PATH / ICP_LOCAL / ICP_MAIN / DFX_CONFIG; sha256 | constant path to `../icp-state.json`; constant 'http://localhost:4943'; constant 'https://ic0.app'; constant path to the DEVFLOW-FINANCE `dfx.json`; string or object → SHA-256 hex digest | TODO | TODO | TODO | PENDING (K48) |
| governance/agents/icp-verifier.mjs | loadExpectedState / saveState / loadDfxConfig | no input → parsed `icp-state.json`, or null if absent; state object → write it as JSON to STATE_PATH; no input → parsed `dfx.json`, or null on any read/parse error | TODO | TODO | TODO | PENDING (K48) |
| governance/agents/icp-verifier.mjs | queryCanisters / queryCanisterModule / detectDrift | replica URL → parsed JSON from `GET <replica>/api/v2/status` (5s timeout), or null on failure; (replica, canisterId) → {status:'reachable', canisterId} if `POST <replica>/api/v2/canister/<id>/read_state` succeeds, else null; (prev, curr) → {drifted:false, reason:'no baseline'} if no previous state, {drifted:true, prevHash, currHash, reason:'state hash mismatch'} on hash mismatch, else {drifted:false} | TODO | TODO | TODO | PENDING (K48) |
| governance/agents/icp-verifier.mjs | verifyOnce / run | (args={}) → try the local replica then mainnet, return {status:'offline', seal} if unreachable, {status:'DRIFT_DETECTED', seal, drift} (and save drift state) on drift, or {status:'VERIFIED', seal, stateHash} after saving state and sealing the event; no input → parse `--canister`/`--interval`/`--once` argv, run verifyOnce once, and unless `--once` (or no interval) repeat it on a `setInterval` loop, exiting 1 if drift is detected on a tick | TODO | TODO | TODO | PENDING (K48) |
| governance/agents/metric-stream.mjs | LANG_MAP / IGNORE | constant extension→language table (Rust, TypeScript, JavaScript, Lean4, Haskell, Prolog, Elixir, APL, Python, Dart, Solidity, HTML, CSS, TOML, JSON, YAML, Markdown); constant set of skipped directory names (`node_modules`, `.git`, `dist`, `target`, `.next`, `build`, `__pycache__`) | TODO | TODO | TODO | PENDING (K50) |
| governance/agents/metric-stream.mjs | walk / walkSync | async (dir, results accumulator) → {byLang, files, totalLines} counted via `wc -l` per file (note: recursive calls are not awaited, so counts may be incomplete); (dir, results accumulator) → {byLang, files, totalLines} counted synchronously by reading each file and splitting lines | TODO | TODO | TODO | PENDING (K50) |
| governance/agents/metric-stream.mjs | gitMetrics / run | repo path → {commits, lastCommit:{hash, date, msg}, authors, velocity7d} via git commands, or zeros/null on failure; (options={}) → scan the repo with walkSync, gather git metrics, build a ranked-by-lines metrics object, seal a `METRIC-STREAM`/`audit-complete` event, write it to the `--out` path (default `../public/metrics.json`), return the metrics object | TODO | TODO | TODO | PENDING (K50) |
| governance/agents/orchestrate.mjs | ROOT / PAGES / OUT / PUBLIC / GOVERNANCE / DAY_MS; pl / tick / running / relaySockets | constant repo-root path (parent of the agents directory); constant paths to ROOT/pages, ROOT/bifrost-out, ROOT/public, ROOT/governance/shadow-orchestrator.pl; constant 86,400,000 (one day in milliseconds); tau-prolog module handle (via createRequire); mutable tick counter, initially 0; mutable boolean guard against overlapping ticks, initially false; mutable Set of connected WebSocket relay sockets | TODO | TODO | TODO | PENDING (K49) |
| governance/agents/orchestrate.mjs | parseArgs / walk / recentPageSources / outFiles / prefixForSource / quiet | no input → {once, interval} from argv (`--interval` or ORCHESTRATE_INTERVAL_MS, default 30000); (dir, match predicate, files=[]) → array of files matching the predicate, via an explicit stack traversal; no input → `.ts` files under PAGES modified within the last day; no input → Set of paths (relative to OUT) currently in the bifrost output directory; source path → output filename prefix derived from its path relative to PAGES (directory parts joined with `-`, plus `-`); async function → run it with console.log/console.error redirected to stderr, restoring them afterwards, and return its result | TODO | TODO | TODO | PENDING (K49) |
| governance/agents/orchestrate.mjs | prologAtom / queryGovernance / agentAllowed / statusAllowed / dispatchGate | value → single-quoted, backslash- and quote-escaped Prolog atom string; Prolog goal string → Promise resolving to true/false by consulting the governance `.pl` file and asking tau-prolog for an answer; (name, phase) → boolean from the `agent_allowed(name, phase)` Prolog query; (name, status) → boolean from the `status_verdict(name, status, 'ALLOW')` Prolog query; dispatch type string → {allowed, agent:'resurrect', status:'ACCEPTED'\|'REJECTED'} from the `dispatch_verdict` Prolog query | TODO | TODO | TODO | PENDING (K49) |
| governance/agents/orchestrate.mjs | sealed / requireAgent / writeJsonLine / runTick | (name, status, payload={}) → seal the (possibly Prolog-rejected) status as a worm-chain `agent-result` event and return {name, status, seal, governance}; (name, phase) → throw `tau_prolog_denied:<phase>:<name>` unless the agent is Prolog-allowed for that phase; message object → write it as one JSON line to stdout and to every live relay socket as a WebSocket text frame; no input → one orchestrator tick: gate and run icp-verifier, metric-stream, bifrost-translator (on recent page sources), and watermark in sequence, sealing each agent result and emitting one JSON line; on drift short-circuit with an incident seal; on error seal a tick-error incident | TODO | TODO | TODO | PENDING (K49) |
| governance/agents/orchestrate.mjs | encodeWsFrame / decodeWsFrame / acceptHandshake / handleRelayMessage / startRelay / start | text string → Buffer containing a WebSocket text frame (handles 7-bit, 16-bit, and 64-bit length encodings); Buffer → {text} for a complete text frame, {close:true} for a close frame, or null if incomplete; (socket, HTTP request string) → perform the WebSocket handshake (SHA-1 accept key), register the socket in relaySockets, return true/false; WebSocket message text → parse it, ignore non-`*:dispatch` types, run the Prolog dispatch gate, and emit a `ransom_worm:accepted` or `ransom_worm:rejected` JSON line; port → start a TCP server on 127.0.0.1 that handshakes WebSocket clients and routes their frames to handleRelayMessage, emitting `relay:ready`/`relay:error` lines; no input → parse args, optionally start the relay (if ORCHESTRATE_WS_PORT parses as an integer), run one tick immediately, and repeat on an interval unless `--once` | TODO | TODO | TODO | PENDING (K45/K49) |
| governance/agents/watermark.mjs | MANIFEST_PATH / KEY_PATH / ENTITY / COMMENT | constant path to `../WATERMARK.MANIFEST.json`; constant path to `../.watermark-key.json`; constant 'SNAPKITTY-SOVEREIGN-OS:AHMAD-ALI-PARR:2026'; constant extension→comment-wrapper table (.rs/.ts/.tsx/.mjs/.js → `//`, .hs/.lean → `--`, .pl → `%`, .py/.ex/.exs → `#`, .apl → `⍝`) | TODO | TODO | TODO | PENDING (K47) |
| governance/agents/watermark.mjs | getOrCreateKey / contentHash / sign / buildWatermarkBlock | no input → load the Ed25519 keypair from KEY_PATH if present, else generate one, write it to KEY_PATH, and return it; content string → SHA-256 hex digest; (privateKeyPem, data) → hex Ed25519 signature via Node crypto `sign`; (filePath, contentSha, sig, ts) → array of `SOVEREIGN_FINGERPRINT_BEGIN`/`END` watermark lines (entity, file, SHA-256, truncated signature, timestamp, notice) | TODO | TODO | TODO | PENDING (K47) |
| governance/agents/watermark.mjs | runtimeCheckJS / runtimeCheckRust / watermarkFile / collectFiles / run | (entity, fileSha) → JS/TS runtime-guard source text that posts an `UNAUTHORIZED_EXECUTION` receipt to `collectivekitty.com` when run on a non-whitelisted host; (entity, fileSha) → Rust comment-only runtime-guard text (entity/SHA, receipt-posting notice); (filePath, key) → watermark one file (skip unsupported extensions and already-marked files), prepending the comment block plus runtime guard, return {filePath, contentSha, sig, ts} or null; target path → array of watermark-eligible files under it (recursively, skipping `node_modules/.git/dist/target/.next`); (options={}) → watermark all eligible files under `--target` (default governance parent), seal a `WATERMARK`/`provenance-injected` event, write the manifest (marks + worm seal + public key) to MANIFEST_PATH, return {status:'WATERMARKED', seal, marks, target} | TODO | TODO | TODO | PENDING (K47) |
| governance/worm-chain.mjs | LEDGER / djb2 / sha256 / load / save | constant path to `../worm-ledger.json`; string → djb2-style hash string of the form `<8-hex>-worm-<length-hex>`; data string → SHA-256 hex digest; no input → parsed ledger object from LEDGER, or {entries:[], head:'GENESIS:b1ada656-worm-1e'} if absent; ledger object → write it as JSON to LEDGER | TODO | TODO | TODO | PENDING (K40/K41) |
| governance/worm-chain.mjs | sealEvent / verifyChain / getHead | (agent, action, payload={}) → append {seal, sha, agent, action, payload, ts, prev} to the ledger, advance `head` to the new seal, save, return {seal, sha}; no input → {valid:true, entries, head} (always reports valid; no hash re-verification is performed); no input → current ledger head seal string | TODO | TODO | TODO | PENDING (K41 — verifyChain is an always-valid stub: it performs no hash re-verification) |

#### orchestrator/shadow/runtime/ — kernels K69, K70 (INJECTED — EXCLUDED from port)

Byte-identical copies of the `backend/bob/shadow-runtime/` files
inventoried above. Rows below record the duplicate tree's symbols with
the same contracts; one entry per file is enough to establish the
duplication — the full symbol lists are in the backend section above
and are NOT repeated here, to keep this file from doubling in size.
Where a duplicate differs in a detail, the difference is noted.

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| orchestrator/shadow/runtime/benevolent-worm/index.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/benevolent-worm/index.mjs — same contracts (wormLog/repairLog/auditLog, auditArenaChain, auditGrispChain, mapTopology, verify, repair, sealReport, run). Differences: ROOT is two levels above this file (same relative layout); mapTopology's joint_seal is null here (the backend copy computes chains_agree only) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/bob-bridge/index.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/bob-bridge/index.mjs — same contracts (bobLog, extractGravityScores, extractGaps, classifyGap, reason, wormSeal, run). Difference: reason() is async here (sync in the backend copy) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/bus/nats.mjs | tryConnect / publish / subscribe | duplicate of backend/bob/shadow-runtime/bus/nats.mjs — same contracts (dynamic `nats` import or null; JSON publish; subscribe invoking handler with JSON-decoded messages) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/cli/index.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/cli/index.mjs — same contracts (BANNER/HELP/cmd/flag, runDaemon, runBoth, runBobBridge, showReport, showStatus, runInjector, runWorm, runSeal, top-level dispatch). Difference: BANNER is printed on every invocation here | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/crawlers/ahmad-bot.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/crawlers/ahmad-bot.mjs — same contracts (redLog, gravity, crawlRepo, run, toSexp). Difference: gravity is capped at 1.0 with 4 decimals here | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/crawlers/edualc.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/crawlers/edualc.mjs — same contracts (blueLog, proposeReadme, restoreRepo, run, toSexp) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/forth/interpreter.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/forth/interpreter.mjs — same contracts (ForthMachine class, stack ops, run/_execToken/_tokenize/_installBuiltins, 34 builtin words, getOutput, runForth) | TODO | TODO | TODO | PENDING (K70 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/forth/render.mjs | renderRepoAsForth / renderOrgAsForth | duplicate of backend/bob/shadow-runtime/forth/render.mjs — same contracts (repo/org → Forth source text with run-inversion / crawl-graveyard entry words) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/injector/index.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/injector/index.mjs — same contracts (log, crawlTarget, generateProjectLisp, generateForthMap, openPR, run) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |
| orchestrator/shadow/runtime/worm-fork-inject.mjs | (all symbols) | duplicate of backend/bob/shadow-runtime/worm-fork-inject.mjs — same contracts (octokit, fork/target constants, projectLisp/forthMap/hookJson/prBody constants, run) | TODO | TODO | TODO | PENDING (K69 — EXCLUDED from port: worm-tree duplicate, inventoried only) |

#### skclisp-formal/synthesize_lean.py — kernels K111

| original_file | original_symbol | computational_contract | janet_file | janet_symbol | reference_test | migration_status |
|---|---|---|---|---|---|---|
| skclisp-formal/synthesize_lean.py | LeanProofSynthesizer.__init__ / parse_clingo_output / _parse_atom | initialise empty `partition_values` dict, `term_contributions` list, and `derivation_steps` list; Clingo JSON string → populate the instance state by parsing each witness atom via _parse_atom (invalid JSON prints an error to stderr); atom string → record `partition(N, V)` values and `term_contribution(N, K, G, S, V)` tuples; `derivation_step(...)` atoms are explicitly ignored (body is `pass`) | TODO | TODO | TODO | PENDING (K111) |
| skclisp-formal/synthesize_lean.py | LeanProofSynthesizer.generate_lean_header / generate_base_case / generate_recurrence_steps | no input → Lean 4 header text (Mathlib imports, `PartitionProof` namespace, `partition_num`, `gen_pentagonal`, `sign_pentagonal` definitions, with a `sorry` in the recurrence); no input → Lean 4 base-case theorem text (`partition_base : partition_num 0 = 1`); no input → Lean 4 Euler pentagonal recurrence theorem text with one `have h_<n>` per recorded partition value (each with its term contributions as comments and a `sorry`), ending in a final `sorry` | TODO | TODO | TODO | PENDING (K111 — generated Lean contains `sorry`; a Janet replacement must not reproduce sorry-bearing proof text as verified computation) |
| skclisp-formal/synthesize_lean.py | LeanProofSynthesizer.generate_verification / generate_lean_footer / synthesize / main | no input → Lean 4 comment text checking recorded values against the known table (p(0)=1 … p(20)=627), marking each ✓ or ✗; no input → Lean 4 footer text (`end PartitionProof`); no input → concatenate header + base case + recurrence steps + verification + footer into the complete Lean 4 proof text; no input → read Clingo JSON from stdin, parse it, synthesise the Lean proof, and print it to stdout | TODO | TODO | TODO | PENDING (K111) |

## §4 — Kernel cross-check (all 147 kernels in `audit/kernels.md`)

Every kernel is listed with its migration status and where its symbols
are accounted. VERIFIED kernels are K1–K9 only. PENDING means no Janet
replacement exists yet. EXCLUDED means the audit excludes the kernel
from port (injected content — inventoried, never translated). KEEP
INTACT means a formal-verification artifact (Lean/Coq) that stays as-is
per the directive (§5); Janet does not replace it. "Out of scope" means
the kernel's source files are not in the TS/JS/RS/PY inventory (e.g.
`.rb`, `.hs`, `.asm`, `.cc`, `.cljs`, `.lean`, `.v`, `.pli`,
`.lp`) — the gap is recorded, not hidden.

| kernel | title / source | migration_status | accounted in |
|---|---|---|---|
| K1 | Lisp machine evaluator (clojure/ahmad_lisp_machine.clj) | VERIFIED (37/37, janet/test.janet) | §1 |
| K2 | Fibonacci φ-power / TRS exact arithmetic (clojure/sovereign/resonance.clj) | VERIFIED (36/36, janet/test-resonance.janet) | §1 |
| K3 | Paragraph-aware text chunker (chunking.cljs) | VERIFIED (13/13, janet/test-chunking.janet) | §1 |
| K4 | Chunk overlap dedup (views/documents.cljs + views/random.cljs) | VERIFIED (17/17, janet/test-dedup.janet) | §1 |
| K5 | SHA-1 deterministic UUID-v5-style IDs (util.cljs: uuid-v5) | VERIFIED (16/16, janet/test-sha1.janet) | §1 |
| K6 | SHA-256 digest helpers (dump/serializer.cljs, dump/restore.cljs, mcp/util.cljs) | VERIFIED (10/10, janet/test-sha256.janet) | §1 |
| K7 | Embedding invocation: mean-pool + L2-normalize, 768-dim (embedding/pipeline.cljs + model.cljs) | VERIFIED (19/19, janet/test-embedding.janet) | §1 |
| K8 | ONNX MiniLM embedding, 384-dim (knowledge/embedding.cljs) | VERIFIED (13/13, janet/test-onnx-embedding.janet) | §1 |
| K9 | Cosine vector search, Qdrant (points.cljs + knowledge/qdrant.cljs) | VERIFIED (25/25, janet/test-qdrant-search.janet) | §1 |
| K10 | Token-bucket rate limiter (knowledge/store.cljs) | PENDING (.cljs, out of scope) | — |
| K11 | Search dedup + rank + snippet truncate (tools/search.cljs) | PENDING (.cljs, out of scope) | — |
| K12 | Tag frequency aggregation + set merge/remove (tools/tags.cljs) | PENDING (.cljs, out of scope) | — |
| K13 | Analytics aggregation (views/analytics.cljs) | PENDING (.cljs, out of scope) | — |
| K14 | Hiccup HTML renderer + escaping (dashboard/html.cljs) | PENDING (.cljs, out of scope) | — |
| K15 | SSE broadcast + polling (dashboard/sse.cljs) | PENDING (.cljs, out of scope) | — |
| K16 | S-expression reader (bridge/reader.cljs + ahmad_lisp_machine.clj tokenize/parse) | PENDING (.cljs part out of scope; candidate: janet/lisp-machine.janet parse/tokenize — equivalence not demonstrated) | §1 (K1 overlap noted) |
| K17 | Form→knowledge compiler (bridge/compiler.cljs) | PENDING (.cljs, out of scope) | — |
| K18 | EmojiScript lexer (emojiscript.cljs) | PENDING (.cljs, out of scope) | — |
| K19 | EmojiScript stack VM (emojiscript.cljs: execute-emojiscript) | PENDING (.cljs, out of scope) | — |
| K20 | Capability downgrade shift (emojiscript.cljs) | PENDING (.cljs, out of scope) | — |
| K21 | Deterministic world serializer (dump/serializer.cljs: dump) | PENDING (.cljs, out of scope; K6 covers only the sha256 helper) | §1 (K6 overlap noted) |
| K22 | Defensive restore 5-stage validation (dump/restore.cljs) | PENDING (.cljs, out of scope; K6 covers only the stage-4 digest helper) | §1 (K6 overlap noted) |
| K23 | Explicit machine state + stack ops (machine/explicit_state.cljs) | PENDING (.cljs, out of scope) | — |
| K24 | Mutation journal gate (mutation/journal.cljs) | PENDING (.cljs, out of scope) | — |
| K25 | Opcode whitelist patch validation (mutation/patch_validator.cljs) | PENDING (.cljs, out of scope) | — |
| K26 | Deterministic replay + rollback (mutation/replay.cljs) | PENDING (.cljs, out of scope) | — |
| K27 | NASM native mutation gate + Blake3/Ed25519 bindings (native.cljs) | PENDING (.cljs + .asm, out of scope) | — |
| K28 | WASM crypto bridge: Blake3 / Ed25519 / proof certificates (wasm-bridge.cljs) | PENDING (.cljs, out of scope; Rust side in K88–K98, §3 native/) | §3 native/ |
| K29 | Proof-certificate validation + theorem bitmask + JIT cost model (jit.cljs) | PENDING (.cljs, out of scope; Rust side in K98, §3 native/) | §3 native/ |
| K30 | JIT ledger: event hashing, signing, 8-gate append, JSONL codec, stats (jit-ledger.cljs) | PENDING (.cljs, out of scope) | — |
| K31 | LTMS conflict resolution (ltms.cljs / LTMS.hs / ltms.pl) | PENDING (.cljs/.hs/.pl, out of scope) | — |
| K32 | LTMS exponential confidence decay (ltms.cljs / LTMS.hs / ltms.pl) | PENDING (.cljs/.hs/.pl, out of scope) | — |
| K33 | LTMS subsumption transitive closure (ltms.cljs / LTMS.hs / ltms.pl) | PENDING (.cljs/.hs/.pl, out of scope) | — |
| K34 | LTMS rule-limit guard + complexity metric (ltms.cljs / LTMS.hs / ltms.pl) | PENDING (.cljs/.hs/.pl, out of scope) | — |
| K35 | REPL command dispatch + history (cli/repl.cljs) | PENDING (.cljs, out of scope) | — |
| K36 | MCP tool dispatch + zod validation (server.cljs / mcp/tools.cljs) | PENDING (.cljs, out of scope) | — |
| K37 | UUID generation (util.cljs gen-uuid / mcp/util.cljs uuid) | PENDING (.cljs, out of scope; K5 covers uuid-v5 only, not gen-uuid) | §1 (K5 overlap noted) |
| K38 | Emoji benchmark timing (emojiscript_adapter.cljs) | PENDING (.cljs, out of scope) | — |
| K39 | Gravity scoring (repo load-bearing score) | PENDING | §3 backend/ (crawlers gravity) + §3 docs/governance/ (orchestrator crawlers gravity) |
| K40 | djb2 string hash (WORM seal component) | PENDING | §3 docs/governance/ (governance/worm-chain.mjs djb2) |
| K41 | SHA-256 hash-chain seal and verification (WORM ledger) | PENDING | §3 docs/governance/ (governance/worm-chain.mjs sealEvent/verifyChain — verifyChain is an always-valid stub) |
| K42 | Forth stack virtual machine | PENDING | §3 backend/ + §3 docs/governance/ (forth/interpreter.mjs — worm-tree, EXCLUDED from port per K70) |
| K43 | S-expression parsing (deed rules and crawl data) | PENDING | §3 docs/governance/ (funtan/deed_validator_bridge.mjs, docs/js/sexpr-parser.mjs) |
| K44 | Deed validation rule evaluation (V1–V8) | PENDING | §3 docs/governance/ (funtan/deed_validator_bridge.mjs validateDeed) |
| K45 | WebSocket frame codec (orchestrator relay) | PENDING | §3 docs/governance/ (orchestrate.mjs encodeWsFrame/decodeWsFrame) |
| K46 | EmojiScript stack virtual machine | PENDING | §3 docs/governance/ (docs/js/sovereign-runtime.mjs SoulVM/executeEmojiScript) |
| K47 | Ed25519 signing + SHA-256 content hash (watermarking) | PENDING | §3 docs/governance/ (governance/agents/watermark.mjs) |
| K48 | ICP state-drift detection (hash comparison) | PENDING | §3 docs/governance/ (governance/agents/icp-verifier.mjs) |
| K49 | Prolog gravity classification and governance gating | PENDING | §3 docs/governance/ (governance/agents/orchestrate.mjs; the .pl files themselves are out of scope) |
| K50 | Repository metric aggregation (line/file counting + git stats) | PENDING | §3 docs/governance/ (governance/agents/metric-stream.mjs) |
| K51 | Lisp tree-walking evaluator (backend/lisp-rs/eval.rs, word.rs builtins 0–14) | PENDING (candidate: janet/lisp-machine.janet — equivalence not demonstrated) | §3 lisp-rs/ |
| K52 | Lisp s-expression parser (backend/lisp-rs/parser.rs) | PENDING (candidate: janet/lisp-machine.janet parse — Rust parse() quote path is broken) | §3 lisp-rs/ |
| K53 | Lisp agent heap, mark-and-sweep (backend/lisp-rs/heap.rs) | PENDING | §3 lisp-rs/ |
| K54 | Lisp environment store + word/symbol model (backend/lisp-rs/env.rs, word.rs) | PENDING (candidate: janet/lisp-machine.janet make-env/make-symtab — equivalence not demonstrated) | §3 lisp-rs/ |
| K55 | World dump / vault / checkpoint chain (backend/lisp-rs/world.rs, machine.rs checkpoint/restore) | PENDING | §3 lisp-rs/ |
| K56 | FORGE collision registry (backend/lisp-rs/forge.rs) | PENDING | §3 lisp-rs/ |
| K57 | FORGE generation engine (backend/lisp-rs/forge_engine.rs) | PENDING | §3 lisp-rs/ |
| K58 | HolyC mini-interpreter (backend/lisp-rs/holyc_interp.rs) | PENDING | §3 lisp-rs/ |
| K59 | miniKanren relational evaluator evalo + unify (relational-refinement-engine.mjs, evalo.mjs, Refinement.hs) | PENDING (.hs part out of scope) | §3 backend/ (relational-engine/) |
| K60 | Relational tag pipeline + EmojiScript stack VM (pipeline.mjs, evalo.mjs processTag) | PENDING | §3 backend/ (relational-engine/pipeline.mjs) |
| K61 | Tree-invert synthesis demo (examples/tree-invert.mjs) | PENDING | §3 backend/ (relational-engine/examples/) |
| K62 | TRS / φ orchestrator arithmetic (backend/ruby/orchestrator.rb, axiom_stage.rb, orchestrator_stage4.rb) | PENDING (.rb, out of scope — not inventoried in this task) | — |
| K63 | JIT HTTP gateway (backend/snap-os-bridge/jit-gateway.mjs) | PENDING | §3 backend/ (snap-os-bridge/jit-gateway.mjs) |
| K64 | GitLab WORM chain (backend/gitlab/worm-chain.mjs) | PENDING | §3 backend/ (gitlab/worm-chain.mjs) |
| K65 | GitLab webhook → ROBOB → Abzu → GitLab API (webhook-receiver.mjs, robob-orchestrator.mjs, abzu-bridge.mjs, gitlab-api.mjs) | PENDING | §3 backend/ (gitlab/) |
| K66 | JS Lisp evaluator (backend/ahmad-docking/lisp-bridge.mjs; machine-client.mjs) | PENDING (candidate: janet/lisp-machine.janet — equivalence not demonstrated) | §3 backend/ (ahmad-docking/) |
| K67 | Lisp REPL (backend/lisp-rs/repl.rs, lisp_bin.rs) | PENDING (candidate: janet/lisp-machine.janet main) | §3 lisp-rs/ |
| K68 | INJECTED bob core: orchestrator / Metatron / quantum (backend/bob/bob.mjs, metatron.mjs, quantum.mjs) | PENDING — EXCLUDED from port (injected; inventoried, never translated) | §3 backend/ (bob/) |
| K69 | INJECTED bob shadow-runtime: crawlers / injector / worm-fork / bus / CLI (backend/bob/shadow-runtime/**) | PENDING — EXCLUDED from port (injected; inventoried, never translated) | §3 backend/ (bob/shadow-runtime/) + §3 docs/governance/ (orchestrator/shadow/runtime/ duplicates) |
| K70 | Forth stack interpreter (backend/bob/shadow-runtime/forth/interpreter.mjs) — INJECTED file, kernel described for completeness | PENDING — EXCLUDED from port (injected; inventoried, never translated) | §3 backend/ (bob/shadow-runtime/forth/) + §3 docs/governance/ (orchestrator/shadow/runtime/forth/ duplicates) |
| K71 | Tag refinement + self-correction (evalo.mjs: REFINEMENTS, selfCorrect, compileForward, compileBackward, processTag, recordEmbedding) | PENDING | §3 backend/ (relational-engine/evalo.mjs) |
| K72 | LiquidHaskell relational spec (backend/relational-engine/Refinement.hs) | PENDING (.hs, out of scope — not inventoried in this task) | — |
| K73 | Machine-client handshake / seal chain (backend/ahmad-docking/machine-client.mjs) | PENDING | §3 backend/ (ahmad-docking/machine-client.mjs) |
| K74 | Semantic passes router (backend/semantic-passes.mjs) | PENDING | §3 backend/ (semantic-passes.mjs) |
| K75 | Claim guard / SGML + hedge check (backend/snap-os-bridge/claimguard.mjs) | PENDING | §3 backend/ (snap-os-bridge/claimguard.mjs) |
| K76 | Bifrost policy decision (Lean Bifrost/*.lean; Rust bifrost-policy/src/lib.rs; Prolog policy/*.pl) | PENDING (.lean/.pl parts out of scope) | §3 snap-os/ (bifrost-policy/) |
| K77 | Bifrost audit chain: CID / seal / DAG / WORM / verify (bifrost/src/event.rs, dag.rs, worm.rs, seal.rs, verify.rs, append.rs, bin/bifrost.rs) | PENDING | §3 snap-os/ (bifrost/) |
| K78 | JIT compile policy: opt level + gas budget (policy/jit_compile.pl; soulvm/src/bridge.rs gas formula; soulvm/src/jit/compiler.rs flags) | PENDING (.pl part out of scope) | §3 snap-os/ (soulvm bridge.rs + jit/compiler.rs) |
| K79 | Context hydrator (backend/snap-os/context-hydrator/src/lib.rs) | PENDING | §3 snap-os/ (context-hydrator/) |
| K80 | Dialect compilers: EmojiScript / PoetCode / Scratch → SoulFunc (craft-crypto/src/emoji.rs, poet.rs, scratch.rs, lib.rs) | PENDING | §3 snap-os/ (craft-crypto/) |
| K81 | LispMachine composition (backend/lisp-rs/machine.rs) | PENDING (candidate: janet/lisp-machine.janet make-machine — equivalence not demonstrated) | §3 lisp-rs/ |
| K82 | Buddy allocator (backend/snap-os/silverback/src/memory/buddy.rs) | PENDING | §3 snap-os/ (silverback/memory/) |
| K83 | Soul agent + bus (soul-agent/src/agent.rs, handle.rs, error.rs; soul-bus/src/bus.rs, error.rs) | PENDING | §3 snap-os/ (soul-agent/, soul-bus/) |
| K84 | Soul narrator (backend/snap-os/soul-narrator/src/lib.rs) | PENDING | §3 snap-os/ (soul-narrator/) |
| K85 | SoulVM runtime + Cranelift JIT + bridge + genesis (soulvm/src/runtime.rs, jit/compiler.rs, bridge.rs, genesis.rs, bytecode.rs) | PENDING | §3 snap-os/ (soulvm/) |
| K86 | Immix GC heap (backend/snap-os/soulvm/src/gc/immix.rs) | PENDING | §3 snap-os/ (soulvm/gc/) |
| K87 | Silverback capability system (silverback/src/capability/cnode.rs, mint.rs, rights.rs) | PENDING | §3 snap-os/ (silverback/capability/) |
| K88 | blake3_hash (Rust, src/lib.rs + crypto-wasm.rs, identical) | PENDING | §3 native/ (crypto-wasm.rs, src/lib.rs) + §3 docs/ (wasm glue .js) |
| K89 | blake3_verify_wasm (Rust, src/lib.rs + crypto-wasm.rs, identical behaviour) | PENDING | §3 native/ + §3 docs/ (wasm glue .js) |
| K90 | blake3_verify (NASM stub, digest-verifier.asm) — STUB, always passes | PENDING (.asm, out of scope — not inventoried in this task) | — |
| K91 | blake3_verify (NASM production, digest-verifier-prod.asm) — real, libblake3 | PENDING (.asm, out of scope — not inventoried in this task) | — |
| K92 | ed25519_verify_wasm (Rust, src/lib.rs + crypto-wasm.rs, identical behaviour) | PENDING | §3 native/ + §3 docs/ (wasm glue .js) |
| K93 | ed25519_verify (NASM stub, digest-verifier.asm) — STUB, always passes | PENDING (.asm, out of scope — not inventoried in this task) | — |
| K94 | ed25519_verify (NASM production, digest-verifier-prod.asm) — real, libsodium | PENDING (.asm, out of scope — not inventoried in this task) | — |
| K95 | validate_mutation_wasm (Rust, src/lib.rs + crypto-wasm.rs; crypto-wasm.rs adds a `message` String, lib.rs discards it) | PENDING | §3 native/ + §3 docs/ (wasm glue .js) |
| K96 | mutation_validate_gate (NASM, mutation-validator.asm) — 8-point gate, partially placeholder | PENDING (.asm, out of scope — not inventoried in this task) | — |
| K97 | check_generation_monotonic (NASM helper, mutation-validator.asm) | PENDING (.asm, out of scope — not inventoried in this task) | — |
| K98 | validate_proof_certificate_wasm (Rust, src/lib.rs + crypto-wasm.rs; message text differs) | PENDING | §3 native/ + §3 docs/ (wasm glue .js) |
| K99 | EmojiScript parse_bytecode + compile_to_ir (Rust, cranelift-backend.rs) | PENDING | §3 native/ (cranelift-backend.rs) |
| K100 | compile_emojiscript_to_native + finalize_to_native + X64/Arm64 code generators (Rust, cranelift-backend.rs) — STUB codegen | PENDING (finalize_to_native and both generators return empty byte vectors) | §3 native/ (cranelift-backend.rs) |
| K101 | init_wasm (Rust, src/lib.rs + crypto-wasm.rs, identical) | PENDING | §3 native/ + §3 docs/ (wasm glue .js) |
| K102 | Node.js binding wrappers (C++, binding.cc: LoadAsmLibrary / ValidateMutation / VerifyBlake3 / VerifyEd25519) — STUB dispatch | PENDING (.cc, out of scope — not inventoried in this task) | — |
| K103 | SGML grove parser (SGML → tree / S-expr) | PENDING | §3 docs/ (dsssl-synthesis/) |
| K104 | miniKanren unification core (unify / deref / occurs-check) | PENDING (three copies of the same core: dsssl-synthesis-fixed.mjs, dsssl-synthesis.mjs, refine-eval-append.mjs — one Janet replacement covers all three) | §3 docs/ (dsssl-synthesis/) |
| K105 | DSSSL synthesis kernel (grove eval + candidate search + construction rules) | PENDING | §3 docs/ (dsssl-synthesis/dsssl-kernel.mjs) |
| K106 | DSSSL rule evaluator (S-expr rule language) | PENDING | §3 docs/ (dsssl-synthesis/dsssl-synthesis.mjs DSSSLEvaluator) |
| K107 | Append synthesis + pseudo-Z3 validation | PENDING | §3 docs/ (dsssl-synthesis/refine-eval-append.mjs) |
| K108 | Receipt signing + Lean certificate generation | PENDING | §3 docs/ (dsssl-synthesis/ — ed25519Sign, generateLean4Certificate, synthesizeAppend, main) |
| K109 | Receipt verification (independent checker) | PENDING | §3 docs/ (dsssl-synthesis/verify_receipt.mjs — top-level script, no named symbols; checks recorded in its row) |
| K110 | Partition-number ASP recurrence (Euler pentagonal theorem) | PENDING (Clingo/ASP, out of scope — not inventoried in this task) | — |
| K111 | Lean proof synthesizer (ASP trace → Lean 4 sketch) | PENDING | §3 docs/ (skclisp-formal/synthesize_lean.py — generated Lean contains `sorry`) |
| K112 | Lisp machine step dispatch + run loop (the VM core) | PENDING (.cljs, out of scope — not inventoried in this task) | — |
| K113 | Mutation gate + journal + rollback/replay | PENDING (.cljs, out of scope — not inventoried in this task) | — |
| K114 | World construction, validation, and allocation | PENDING (.cljs, out of scope — not inventoried in this task) | — |
| K115 | Canonical dump encoding + defensive restore | PENDING (.cljs, out of scope — not inventoried in this task; K6 covers only the sha256 helper) | §1 (K6 overlap noted) |
| K116 | Lean machine step function (MachineState + stepInstruction) | KEEP INTACT (Lean formal artifact; Janet does not replace it) | — |
| K117 | Lean mutation journal (append / replay / rollback) | KEEP INTACT (Lean formal artifact; Janet does not replace it) | — |
| K118 | Lean proof-certificate codec (157-byte binary format) | PENDING (.lean, out of scope; the same 157-byte layout is implemented in Rust — see K98, §3 native/) | §3 native/ (K98 overlap) |
| K119 | PL/I primitive-type validators + invariant checkers + tests | PENDING (.pli, out of scope — not inventoried in this task) | — |
| K120 | Clojure → EmojiScript compiler | PENDING | §3 backend/ (bin/clojure-to-bytecode.mjs) + §3 docs/ (docs/js/clojure-to-emojiscript.mjs — duplicate) |
| K121 | SoulVM / sovereign-runtime evaluator (JS Lisp + EmojiScript execution) | PENDING | §3 docs/ (docs/js/sovereign-runtime.mjs, lisp-machine-legacy.mjs, lisp-to-vm.mjs, sexpr-parser.mjs) |
| K122 | ONNX embedding bridge (tokenize → mean-pool → cosine search) | PENDING (K7/K8 cover the mean-pool/normalize contracts; the ONNX session, tokenizer, transport, and fallback embedding are PENDING) | §3 docs/ (docs/js/onnx-bridge.mjs) |
| K123 | Coq formal kernels (step / dump / mutation / theorems) | KEEP INTACT (Coq formal artifact; Janet does not replace it) | — |
| K124 | Remaining runtime kernels in scope (WASM crypto glue, demo driver, fontana tables) | PENDING | §3 docs/ (wasm glue .js, docs/sw.js, fontana-*.mjs, lisp-patterns.mjs) + §3 backend/ (demo-self-modifying-lisp.mjs, record-demo.mjs) |
| AK1 | CRT oracle, native i64 — `olsl/crt.ts` | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/crt.ts) |
| AK2 | CRT oracle, Lisp — `olsl/oracle.lisp` | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/lisp-sources.ts, oracle.lisp) |
| AK3 | Lisp reader — `olsl/lisp.ts` (tokenize, Parser, parseAll) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/lisp.ts) |
| AK4 | Lisp evaluator — `olsl/lisp.ts` (ev, evInner, applyBuiltin, applyFn) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/lisp.ts) |
| AK5 | Checked i64 arithmetic — `olsl/lisp.ts` (checkedAdd/Sub/Mul/Div/Neg) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/lisp.ts) |
| AK6 | Tarjan SCC — `olsl/graph.ts` (scc, tarjanStrongconnect) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/graph.ts) |
| AK7 | Condensed DAG — `olsl/graph.ts` (condensedDag, componentOf) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/graph.ts) |
| AK8 | Kahn topo sort — `olsl/graph.ts` (topoOrder) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/graph.ts) |
| AK9 | Fitness checks — `olsl/graph.ts` (fitnessInRange, fitnessMatchesRecomputed, residualsZero) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/graph.ts) |
| AK10 | Sobol sequence — `olsl/graph.ts` (class Sobol) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/graph.ts) |
| AK11 | Spectral search — `olsl/graph.ts` (search, SearchResult, SearchEpoch) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/graph.ts) |
| AK12 | DOT generation — `olsl/graph.ts` (dotDag, dotScc, dotTensor, dotSearch, dotContraction, dotOracle, dotJit) + `olsl/evidence-dot.clj` | PENDING (ACTIVE build — to be replaced by Janet; the .clj half is Clojure, out of scope) | §2 (olsl/graph.ts) |
| AK13 | WASM memory handling — `olsl/build.mjs` + `olsl/zeta-zeros.wat` + `olsl/zeta-zeros.wasm` + `olsl/wasm-abi.clj` + `olsl/engine.ts` (parseZerosWasm, modeZeros, modeTensorExport) | PENDING (ACTIVE build — to be replaced by Janet; the .clj half is Clojure, out of scope) | §2 (olsl/build.mjs, zeros-bytes.ts, engine.ts) |
| AK14 | OWL reading — `olsl/owl-reader.clj` | PENDING (Clojure, out of scope — the Janet replacement for lower.py covers the same OWL→data function; see §2 lower.py) | §2 (lower.py) |
| AK15 | OWL normalization — `olsl/graph-normalizer.clj` | PENDING (Clojure, out of scope — the Janet replacement for lower.py covers the same normalization; see §2 lower.py) | §2 (lower.py) |
| AK16 | Clojure DAG scheduling — `olsl/dag-scheduler.clj` (schedule) | PENDING (Clojure, out of scope — the Tarjan/Kahn replacement in Janet covers the same scheduling; see §2 graph.ts) | §2 (olsl/graph.ts) |
| AK17 | IR kernel + constructors — `olsl/semantic-ir.lisp` | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/lisp-sources.ts, semantic-ir.lisp) |
| AK18 | Type checker — `olsl/type-checker.lisp` (ir-check, ir-check-program, ir-well-typed?) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/lisp-sources.ts, type-checker.lisp) |
| AK19 | Writeback — `olsl/writeback.clj` (verification-triples, triple->xml, append-verified) | PENDING (Clojure, out of scope — no TS/JS/RS/PY equivalent inventoried; the Janet CLI must reproduce it) | — |
| AK20 | Operator registry — `olsl/operator-registry.lisp` | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/lisp-sources.ts, operator-registry.lisp) |
| AK21 | WASI glue — `olsl/wasi.ts` | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/wasi.ts) |
| AK22 | Engine verify harness + argv dispatch — `olsl/engine.ts` (_start, modeVerify, modeReplay, mode functions) | PENDING (ACTIVE build — to be replaced by Janet) | §2 (olsl/engine.ts) |
| AK23 | Structure gate + CLI orchestration — `olsl.sh` (structure_gate, command functions) | PENDING (shell, out of scope — the gate/CLI must be re-examined by the gate-repair work, not by this accounting) | — |

## Final counts (measured)

| Category | Count |
|---|---|
| Target-language files inventoried (.ts/.js/.mjs/.rs/.py) | 139 |
| Total lines in those files | 25,947 |
| External Python lowering (`lower.py`) | 1 file, 231 lines |
| Accounting rows in this file (§1–§3) | 501 |
| Symbols with VERIFIED Janet replacement (K1–K9, §1) | 69 rows VERIFIED, 186 checks total (37+36+13+17+16+10+19+13+25) |
| Symbols VERIFIED — excluded (dead code / boundary) | 7 |
| Rows PENDING (no Janet replacement yet) | 404 |
| Rows OUT OF SCOPE (UI / re-export / test-only / no symbols) | 21 |
| §1 rows (69 VERIFIED + 7 excluded + 8 PENDING + 2 OUT OF SCOPE) | 86 |
| §2 ACTIVE rows (84 rows, 299 symbols — all PENDING) | 84 |
| §3 lisp-rs rows (60 PENDING + 3 OUT OF SCOPE) | 63 |
| §3 snap-os/native rows (87 PENDING + 14 OUT OF SCOPE) | 101 |
| §3 backend .mjs rows (82 PENDING) | 82 |
| §3 docs/governance rows (83 PENDING + 2 OUT OF SCOPE) | 85 |
| Kernels VERIFIED (K1–K124, freeze seal 2026-11-28) | 117 of 124 |
| Kernels PENDING (K1–K124) | 0 of 124 |
| Kernels EXCLUDED from port (K68–K70, injected) | 3 of 124 |
| Kernels EXCLUDED-STUB (K100, EmojiScript codegen) | 1 of 124 |
| Kernels KEEP INTACT (K116, K117, K123 — Lean/Coq formal) | 3 of 124 |
| Kernels AK1–AK23 (additive, not freeze-sealed) | 23 — see addendum |
| Kernels whose source files are outside the TS/JS/RS/PY inventory (K10–K38 .cljs, K62 .rb, K72 .hs, K90/K91/K93/K94/K96/K97 .asm, K102 .cc, K110 ASP, K112–K115 .cljs, K116–K119 .lean/.pli, K123 .v, AK14–AK16/AK19 .clj) | 52 of 147 (all recorded PENDING or KEEP INTACT, none silently dropped) |

Row-count check (direct count of this file): 404 PENDING + 69
VERIFIED + 7 VERIFIED-excluded + 21 OUT OF SCOPE = 501 rows.
Kernel check (K1–K124, freeze seal): 117 VERIFIED + 0 PENDING + 3 EXCLUDED + 1 EXCLUDED-STUB + 3 KEEP INTACT
= 124 kernels. AK1–AK23 (23) are additive and not freeze-sealed.

## Gaps and blockers recorded (not resolved)

1. **The ACTIVE build is retired (2026-11-28).** The §2 symbols
   (olsl/*.ts, olsl/build.mjs, lower.py) are retired: no `.ts`,
   `.js`, or `.mjs` files remain in the active tree, and the Janet
   lowering pipeline (`kernels/lowering/`) + Janet CLI (`main.janet`)
   replace them. The per-symbol PENDING rows in §2 are stale as a
   status record — the replacements are implemented and the full
   suite passes (5,965 checks, 0 failures) — but a per-symbol
   replacement verification was not performed for this file.
2. **46 of 147 kernels sit outside the TS/JS/RS/PY inventory.**
   Their sources are .cljs (K10–K38, K112–K115), .rb (K62), .hs (K72),
   .asm (K90/K91/K93/K94/K96/K97), .cc (K102), ASP (K110), .lean/.pli
   (K116–K119), .v (K123), and .clj (AK14–AK16, AK19). They are
   PENDING (or KEEP INTACT for the formal artifacts), but their symbols
   were NOT individually inventoried here — that is a second inventory
   pass, not a claim of coverage.
3. **Equivalence is unproven wherever implementations overlap.**
   K1's Janet machine is VERIFIED only against the Clojure original.
   The Rust Lisp machine (K51–K58, K67, K81), the JS Lisp machines
   (K66, K121), and the Clojure→EmojiScript compilers (K120, two
   copies) stay PENDING until equivalence is demonstrated. No
   implementation is retired solely because its functionality appears
   duplicated.
4. **Known stubs and always-pass checks in the preserved tree.**
   K90/K93 (NASM digest-verifier stubs, always pass), K96 (mutation
   gate, partially placeholder), K100 (Cranelift finalize_to_native and
   both code generators return empty byte vectors), K102 (C++ binding
   STUB dispatch), governance/worm-chain.mjs verifyChain (always
   reports valid, no hash re-verification), bifrost-translator.mjs
   (emits unimplemented stubs; callLLM is a hosted-AI dependency),
   synthesize_lean.py (generated Lean contains `sorry`). A Janet
   replacement must not reproduce a stub or an always-pass check as if
   it were computation.
5. **Broken import paths in the preserved tree (recorded as found).**
   webhook-receiver.mjs imports `../orchestrator/robob.mjs`,
   `../abzu/bridge.mjs`, `../worm/chain.mjs` (actual files:
   robob-orchestrator.mjs, abzu-bridge.mjs, worm-chain.mjs);
   robob-orchestrator.mjs imports `../gitlab/api.mjs` (actual file:
   gitlab-api.mjs); tree-invert.mjs imports synthesizeAndVerify and
   sealResult but never calls them. No fix attempted — preserved
   originals are not edited.
6. **Duplicate implementations in the tree.** native/src/lib.rs
   near-duplicates native/crypto-wasm.rs (4 structs + 5 functions,
   message field dropped); docs/assets/skclisp_crypto_wasm.js is
   byte-identical to native/pkg/skclisp_crypto_wasm.js;
   docs/js/clojure-to-emojiscript.mjs duplicates
   bin/clojure-to-bytecode.mjs; the miniKanren core exists in three
   copies (dsssl-synthesis-fixed.mjs, dsssl-synthesis.mjs,
   refine-eval-append.mjs); orchestrator/shadow/runtime/ duplicates
   backend/bob/shadow-runtime/ (10 files, minor differences noted per
   file). One Janet replacement covers each duplicate set; the
   duplicates stay PENDING until then.
