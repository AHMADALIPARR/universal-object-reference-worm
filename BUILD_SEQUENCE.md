<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Build sequence

The actual, reproducible build sequence for the
universal-object-reference-worm computational engine. Every
step below was run in this tree; nothing here is marked
complete from description.

## Tools

Runtime (needed to run the engine and the CLI):

| Tool | Version / location | Used by |
| --- | --- | --- |
| wasmtime | 51.0.0 (`~/.tools/wasmtime/wasmtime`, or on PATH) | Running `olsl/verify.wasm` |
| Java JRE | Temurin 21.0.13.1 (`~/.tools/java/`, or on PATH) | Clojure drivers |
| Clojure | 1.11.1 + spec.alpha + core.specs.alpha (`~/.tools/clojure/`, or `/usr/share/java/clojure.jar`) | Graph ingestion, scheduling, evidence |
| Graphviz `dot` | 2.43.0 (`~/.tools/graphviz/`, or on PATH) | `olsl.sh dot` and `evidence export` only |
| Janet | 1.43.1 (`~/.tools/janet-src/build/janet`, or on PATH) | UORW gate, `janet/` tests |

Build-time only (needed to rebuild the engine from source,
not to run it):

| Tool | Version / location | Used by |
| --- | --- | --- |
| node | v24 | `olsl/build.mjs` (zeros rebuild) |
| AssemblyScript `asc` | 0.27.35 (npm, `~/.scratch/zeta-as/`) | `engine.ts` → `verify.wat` |
| wabt `wat2wasm` | 1.0.42 (`~/.tools/wabt/bin/wat2wasm`) | `verify.wat` → `verify.wasm` |
| python3 | stdlib only, no PyPI | `lower.py` (step 1) and the `.wat` patch (step 3) |

The Python and Node build-time dependencies are **in
progress, not gone**: the lowering pipeline is being replaced
by a native Janet implementation, and the zeros rebuild by
Janet as well. Until that lands, a fresh clone cannot rebuild
the engine without `lower.py`, which lives outside the repo
at `~/workspace/.scratch/zeta/lower.py` (231 lines, Python
stdlib only — no rdflib, no PyPI). Do not claim otherwise.

No cargo/rustc on this host; Rust is not built. No `npm
install` in the repo; `asc` lives in scratch.

## The build

One command runs the whole sequence:

```bash
./build.sh
```

It runs, in order:

### Step 1 — lower: OWL + Lisp + zeros → `olsl/*.ts`

```bash
python3 "$HOME/workspace/.scratch/zeta/lower.py"
```

Reads `zeta-mirror.owl` (RDF/XML, Python stdlib
`xml.etree`), the five `olsl/*.lisp` files, and the committed
`zeta-zeros.wasm`, and emits three generated TypeScript data
files the engine compiles in:

- `olsl/graph-data.ts` — candidate IDs, reported verdicts,
  statuses, adjacency 16×16, fitness 16×7, recomputedF,
  scoreResidual, seed matrix 16×4, seed table 10×3.
- `olsl/lisp-sources.ts` — the five Lisp files, verbatim, as
  string constants.
- `olsl/zeros-bytes.ts` — the committed 215-byte
  `zeta-zeros.wasm` as a byte array.

Produces: the three generated files. Verified by: the
engine's own checks (see below) — the generated adjacency,
fitness, and seed tables are asserted against the OWL's
values at verify time. Re-run after any OWL change, then
recompile the engine.

### Step 2 — asc: `engine.ts` → `verify.wat`

```bash
cd olsl
asc engine.ts --outFile verify.wasm --textFile verify.wat \
  --initialMemory 32 --maximumMemory 256 --runtime stub --optimize
```

Compiles the AssemblyScript engine (`engine.ts`, `lisp.ts`,
`crt.ts`, `graph.ts`, `wasi.ts`) to WASM text. The memory
flags are required: the stub runtime is a bump allocator
that never frees, and the full verify workload needs ~8 MB.
With a smaller maximum the run traps in the allocator.

Produces: `olsl/verify.wat` (and a raw `olsl/verify.wasm`,
replaced in step 4).

### Step 3 — patch: `env.abort` import → local stub

A python3 heredoc (inside `build.sh`) performs a mechanical,
exact-string edit of `verify.wat`: it deletes the single
`env.abort` import line (asserted to match exactly once) and
inserts a local stub after the last import that calls
`proc_exit(98)`. AssemblyScript imports `env.abort` for fatal
runtime errors, but wasmtime does not provide it. Abort is
only reached on a fatal runtime error; a passing run never
calls it.

Produces: the patched `olsl/verify.wat`. Verified by: the
assertion inside the patch (exactly 1 abort import found),
and the engine run in step 5.

### Step 4 — wat2wasm: `verify.wat` → `verify.wasm`

```bash
wat2wasm verify.wat -o verify.wasm
```

Produces: `olsl/verify.wasm`, the engine the CLI runs under
wasmtime.

### Step 5 — zeros: rebuild and compare

```bash
node build.mjs
```

`olsl/build.mjs` reads the `*zeta-zeros*` defparameter out of
`olsl/zeta-zeros.lisp` (the single source of truth), encodes
the ten numbers as f64 little-endian into WASM linear memory
at offset 0 (10 × f64 = 80 bytes), and writes
`zeta-zeros.wat` + `zeta-zeros.wasm`. The rebuild must be
byte-identical to the committed module (sha256
`79387f5e...`); `build.mjs` asserts the comparison and the
build fails if it differs.

Produces: `olsl/zeta-zeros.wat`, `olsl/zeta-zeros.wasm`.
Verified by: the byte-identity assertion. On success the
script prints `build OK`.

## What each step produces

| Step | Input | Output | Verified by |
| --- | --- | --- | --- |
| 1 lower | `zeta-mirror.owl`, `olsl/*.lisp`, `zeta-zeros.wasm` | `olsl/graph-data.ts`, `olsl/lisp-sources.ts`, `olsl/zeros-bytes.ts` | Engine checks at verify time |
| 2 asc | `olsl/*.ts` | `olsl/verify.wat` (+ raw `.wasm`) | Compiles clean; memory flags required |
| 3 patch | `olsl/verify.wat` | Patched `olsl/verify.wat` | Exactly-1-match assertion |
| 4 wat2wasm | `olsl/verify.wat` | `olsl/verify.wasm` | Assembles; engine runs on it |
| 5 zeros | `olsl/zeta-zeros.lisp` | `olsl/zeta-zeros.wat`, `olsl/zeta-zeros.wasm` | Byte-identical to committed module |

## The CLI

`olsl.sh` (at the root) resolves its tools from PATH first,
then the known local installs under `~/.tools`. It exits 1
with a plain message naming the missing tool.

```bash
./olsl.sh build                          # rebuild the engine
./olsl.sh ingest zeta-mirror.owl         # 1,494 triples, 16 candidates
./olsl.sh graph validate | topo | inspect <ID>
./olsl.sh tensor inspect | export
./olsl.sh compile <ID> | run <ID>        # ZM-02 only; others exit 1
./olsl.sh verify [--all]
./olsl.sh spectral inspect
./olsl.sh search --seed zeta|sobol --epochs N
./olsl.sh compare | evidence export | replay | dot
```

`compile` and `run` exit 1 for candidates with no IR program
or oracle (only ZM-02 has either). `verify` without `--all`
runs the engine checks only.

## Verification

```bash
./olsl.sh verify --all
```

Runs, in order:

1. **AssemblyScript engine** (`wasmtime olsl/verify.wasm
   verify`): 82 checks — WASM magic/version and the data
   segment, all ten zeros bit-for-bit against the
   defparameter, phase == fractional part of gamma, the
   candidate→seed mapping, the native i64 CRT (M factors into
   977 983 991 997; pairwise coprime; product == M;
   reconstruction == 1111111110; direct mod == 1111111110),
   the 5 Lisp file loads, the 29 original Lisp battery
   assertions, the 11 quote-regression checks, the overflow /
   non-coprime / zero-modulus / bounds assertions, the 13-SCC
   and condensed-DAG checks, the fitness rounding checks,
   and the deterministic search checks. Exit code = failure
   count. Measured: **82/82, 0 failures**, ~20–60 ms,
   8,388,608 B.
2. **Structure gate** (inside `olsl.sh`): all 999 original
   files preserved byte-identical (SHA-256 against
   `original-hashes.txt`); AGPL headers on the additive files
   (the 999 originals are exempt — they carry no AGPL);
   paren balance on every `olsl/*.lisp` and `*.clj` by a real
   character scan (strings and `;` comments understood) —
   the gate counts real parentheses since the `close` →
   `nclose` awk fix (`close` is a built-in awk function name;
   gawk rejected it, which made the old check a fake PASS on
   empty counts); all 29 key files present; the UORW chain
   verified (123 objects); the Janet synthesis tests green.
   Any failure stops the run with a nonzero exit — the gate
   fails closed.
3. **Clojure verify** (`olsl/verify.clj`): 16/16, exit 0.
4. **Integration** (`olsl.sh evidence export` path): 12/12,
   exit 0 — the AS `run ZM-02` result is written to
   `olsl/receipt.edn` (compiler hash, WASM module hash,
   input hash, result 1111111110, tolerance 0, verdict PASS)
   and `integrate.clj` appends it to a copy of the OWL and
   proves it landed (9 triples: 1 status + 8 receipt; copy
   parses at 1,503 triples; status flips to VERIFIED; the
   original OWL is untouched).

Current measured state (2026-11-27, this tree): the engine
is 82/82, the Janet synthesis is 186/186, preservation is
999/999, the UORW chain verifies, and the paren gate counts
real parentheses. `verify --all` exits 1 at present because
the structure gate fails on one missing AGPL header in
`audit/migration-accounting.md`, a file created by other
in-flight work. The Clojure (16/16) and integration (12/12)
stages run after the gate and did not execute in that run;
they were last measured green at the 50bd20f9 verification.

## The nine OLSL items (verified)

- [x] RDF-to-EDN adapter — `olsl/owl-reader.clj` +
  `olsl/graph-normalizer.clj`, executed under Clojure 1.11.1:
  1494 triples, ZM-02 normalizes to the expected EDN map
  (verify.clj 16/16).
- [x] Typed semantic IR — `olsl/semantic-ir.lisp`, 10
  primitives, ZM-02 program well-typed (engine 82/82).
- [x] Lisp operator registry —
  `olsl/operator-registry.lisp`, lookups verified (engine
  82/82).
- [x] DAG scheduling and composite-component evaluation —
  `olsl/dag-scheduler.clj`, executed: 8 order cleanly, the 3
  cycles block 8 (cycles + dependents), no unresolved deps
  (verify.clj 16/16).
- [x] WASM argument marshalling — `olsl/wasm-abi.clj` +
  `zeta-zeros.wasm`, zeros read back exact from linear
  memory.
- [x] Independent oracle integration — end-to-end driver
  `olsl.sh evidence export`: the AS native i64 oracle runs
  (verdict PASS, receipt.edn with compiler/wasm/input
  hashes) and `integrate.clj` appends it to a copy and proves
  it landed (12/12, original OWL untouched).
- [x] Spectral tensor projection — 10 zeta zeros in WASM
  linear memory at offset 0 + PROJECT primitive, verified.
- [x] OWL evidence writeback — `olsl/writeback.clj`,
  executed: 9 triples appended on a copy (original
  untouched), copy parses at 1503 triples, receipt has 8
  triples, status flips to VERIFIED (verify.clj 16/16).
- [x] Deterministic replay tests — `olsl.sh replay`: verify +
  both searches, twice, identical output (82/82).

The ZM-02 CRT invariant is proved with the OWL's own
numbers: M = 977 x 983 x 991 x 997, (a+b) mod M = 1111111110
== CRT reconstruction.

## Headless engine (2026-11-27)

The bridge was migrated to a headless computational engine
with a native CLI. The AssemblyScript engine (`olsl/engine.ts`,
`lisp.ts`, `crt.ts`, `graph.ts`, `wasi.ts`) runs the 82-check
verification harness, the Lisp reader/evaluator, the
independent i64 CRT oracle, Tarjan SCC, condensed DAG, Kahn
topo, fitness checks, the Sobol sequence, the spectral
search, and the 8 DOT generators as compiled WASM under
wasmtime. No JavaScript runs at runtime; the only JavaScript
left in the tree is `olsl/build.mjs`, build-time only.

Lisp quotation is verified in the AssemblyScript evaluator:
`'x`, `'(1 2 3)`, `'(a (b c))`, `(quote (a b c))`, `''x`,
`'()` all lower to the equivalent explicit `quote` AST (11
regression checks inside the 82). The bridge's Rust parser is
preserved byte-identical as an original file; its dead path
drops the quoted expression, and that is the original's
behavior — quotation is verified in the evaluator, not by
patching the original.

The frontend (`index.html`, `template.html`, `graph.json`)
and GitHub Pages stay removed — those were never part of the
original bridge. The full original bridge repository (999
files) is preserved byte-identical in this tree
(`original-manifest.txt`, `original-hashes.txt`), and the
engine is the additive layer on top of it.

## Verification standard

Each verification carries the candidate ID, compiler hash,
WASM module hash, input hash, numerical results, tolerance,
and independent verdict. The original verdict remains intact
through verification.

## Known gaps (in progress, not claims)

- The lowering pipeline (`lower.py`, step 1) and the `.wat`
  patch (step 3) still run Python, and the zeros rebuild
  (step 5) still runs Node. A native Janet lowering pipeline
  is being built to replace them; until it lands, a fresh
  clone cannot rebuild without the external `lower.py`.
- `native/build.sh`, `native/build-wasm.sh`, and
  `native/build-prod.sh` still sit under `native/`; shell
  entry points are not yet all at the root.
- `kernels/` (arithmetic, algebra, symbolic, constraints,
  transforms, memory, runtime, lowering) exists as the
  architectural target but contains no modules yet. The real
  computation today lives in `janet/` (K1–K9, 186 checks) and
  `olsl/`.
- The `verify --all` gate currently fails on one missing
  AGPL header in `audit/migration-accounting.md` (other
  in-flight work). The gate fails closed, which is the
  correct behavior; the header belongs on that file.
