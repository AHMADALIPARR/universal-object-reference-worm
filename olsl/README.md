<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# OWL-LISP Semantic Lowering Bridge (OLSL)

The OWL ontology becomes the knowledge substrate. Lisp becomes the
computational representation. Clojure manages graph state and
orchestration, while your existing JIT compiles admitted computational
expressions.

The bridge lowers a candidate from the ontology into a typed IR
program, type-checks it, compiles the admitted expressions through
the JIT into WASM, runs the independent oracle over the result, and
writes the verification back into the OWL as new evidence. The
original verdict is never rewritten.

## Pipeline

```
zeta-mirror.owl
  -> owl-reader.clj        RDF triples (JDK DOM parser, no dependencies)
  -> graph-normalizer.clj  immutable EDN candidate maps
  -> dag-scheduler.clj     dependency order; cycles reported, not hidden
  -> semantic-bridge       (this directory, semantic-ir.lisp)
                           mathematical expressions -> typed S-expressions
  -> operator-registry.lisp  symbols -> runtime functions
  -> type-checker.lisp    types, dimensions, operator arity
  -> wasm-abi.clj         marshal arguments and results (f64 / i64)
  -> oracle.lisp          evaluate mathematical invariants
  -> writeback.clj        append verified results to the OWL graph
```

## Files

| File | Purpose |
| --- | --- |
| `owl-reader.clj` | Deserialize RDF triples and ontology relationships |
| `graph-normalizer.clj` | Convert RDF into immutable EDN structures |
| `dag-scheduler.clj` | Resolve dependency ordering and composite vertices |
| `semantic-ir.lisp` | The typed IR: ten primitives, node constructors, kernel helpers |
| `zeta-zeros.lisp` | The spectral seeds: the ten zeta zeros (canonical definition + string table + candidate/seed index) |
| `operator-registry.lisp` | Map mathematical symbols to existing runtime functions |
| `type-checker.lisp` | Validate types, dimensions and operator arity |
| `wasm-abi.clj` | Marshal arguments and results across the WASM boundary |
| `oracle.lisp` | Evaluate mathematical invariants (CRT, gcd, pairwise-coprime) |
| `writeback.clj` | Append verified results to the OWL graph |
| `zeta-zeros.wat` | The zeta zeros in WASM linear memory (generated) |
| `zeta-zeros.wasm` | The compiled module (generated) |
| `build.mjs` | Build `.wat` + `.wasm` from the defparameter (single source of truth) |
| `verify.mjs` | Verify everything by execution (see below) |

Load order for the Lisp files: `zeta-zeros.lisp`,
`semantic-ir.lisp`, `operator-registry.lisp`, `type-checker.lisp`,
`oracle.lisp`.

## The IR

One primitive per node. A node is a list headed by the primitive.

| Primitive | Purpose | Opcode |
| --- | --- | --- |
| CONST | Numeric and symbolic constants | 0 |
| REF | Reference an ontology entity | 1 |
| APPLY | Apply a registered mathematical operator | 2 |
| BIND | Create a typed binding | 3 |
| ASSERT | Check an invariant | 4 |
| DEPEND | Declare graph dependencies | 5 |
| REDUCE | Aggregate numerical values | 6 |
| PROJECT | Project numerical representations | 7 |
| VERIFY | Invoke an independent oracle | 8 |
| SEAL | Record an immutable result receipt | 9 |

## Worked example: ZM-02

Gemini's Chinese remainder theorem candidate. The OWL stores the
mathematical assertion; Clojure converts it into a structured
representation:

```clojure
{:id :ZM-02
 :epoch 12
 :domains [:number-theory :semiconductor]
 :operator :crt
 :classification :isomorphism
 :reported-verdict :admit
 :verification-state :pending
 :dependencies []
 :assumptions [:pairwise-coprime]}
```

The Lisp bridge lowers it into typed S-expressions:

```lisp
(candidate ZM-02
  (requires
    (pairwise-coprime moduli))

  (define M
    (reduce multiply moduli))

  (define residues
    (map-mod-add a b moduli))

  (assert-equal
    (crt-reconstruct residues moduli)
    (mod (+ a b) M)))
```

In IR form (`zm-02-program` in `semantic-ir.lisp`), the same program
with the ten primitives. The OWL evidence pins the numbers:
`a = 123456789`, `b = 987654321`, `M = 948892238557`,
`(a + b) mod M = 1111111110`. `verify.mjs` factors `M`, rebuilds the
residues, reconstructs by CRT, and compares.

## WASM linear memory

One 64 KiB page. f64 little-endian throughout.

| Offset | Size | Contents |
| --- | --- | --- |
| 0 | 80 | the zeta zeros: 10 x f64 (`zeta-zeros.lisp`) |
| 4096 | ... | scratch: marshalled arguments (i64 moduli, f64 operands) |
| 8192 | ... | result: one f64, or one i64 receipt code |

The module exports `memory`, `zero(i)` (0-based f64), `zero-count()`
(10), and `seed-gamma(i)` (1-based seed index, traps outside 1..10).
The scratch/result split (4096 / 8192) is the same layout the foundry
wasm-agpl bridge uses.

## Verification standard

Each verification carries the candidate ID, compiler hash, WASM
module hash, input hash, numerical results, tolerance, and
independent verdict. The original verdict remains intact through
verification. A SEAL receipt individual in the OWL carries exactly
those fields (`writeback.clj`).

## Verification

```sh
node build.mjs    # rebuild zeta-zeros.wat + zeta-zeros.wasm from the defparameter
node verify.mjs   # run every check; exit 0 only when all pass
```

`verify.mjs` rebuilds the WASM and compares it byte-for-byte with the
committed module, instantiates the module and reads the ten zeros back
out of linear memory, factors `M` and runs the ZM-02 CRT invariant
with BigInt, checks the seed mapping, executes the five Lisp files in
a mini evaluator that implements exactly the bridge runtime's
confirmed surface, and checks parens, headers, and the file inventory.

## Runtime limits found while building this

These are findings about the bridge runtime, recorded here instead of
worked around in silence:

- **No floats, no vectors in the Lisp runtime.** Its values are nil,
  bool, i64, string, symbol, cons, closure. The `defparameter`
  with `d0` doubles is the canonical typed definition and the single
  source of truth for the WAT builder, but it is not evaluable by the
  runtime. The f64 zeros live in WASM linear memory, as directed,
  and the Lisp side holds the exact decimals as strings plus the
  1-based seed indices.
- **Quote is simplified in the bridge parser**
  (`backend/lisp-rs/parser.rs`, the `'` arm: it parses the quoted
  expression and drops it, returning the bare symbol `quote`). The
  OLSL files use `quote` for all data tables, so they need a working
  quote; the fix belongs in the parser, not in these files.
  `verify.mjs` implements proper quote and verifies the logic under
  it.
- **No dotted pairs.** The parser accumulates list items and has no
  `.` handling, so `(a . 1)` is a three-element list, not a pair.
  The tables here use two-element lists (`(const 0)`, `(zm-02 2)`).
- **Type tests are `null?` and `atom?` only.** The checker can tell
  a list from an atom but cannot tell an integer from a symbol from a
  string. Fine types (i64 vs f64 vs symbol) are enforced in the
  Clojure EDN and at the WASM ABI, where they exist.
- **i64 only, and it held.** The Lisp oracle covers i64-sized moduli.
  The CRT sum reduces mod M at every step, and the evidence-sized
  check passed in the Lisp oracle itself: M factors as
  977 x 983 x 991 x 997, and `crt-check` on the evidence numbers
  returned true with no overflow. The BigInt check in `verify.mjs`
  agrees independently.
- **The `.clj` files have not been executed.** There is no Clojure
  runtime on this host (no `clojure`, `bb`, or `lein`; Java 21 is
  present). They are real implementations using only `clojure.core`
  and the JDK (`javax.xml`), verified structurally by `verify.mjs`.
- **The three dependency cycles are reported, not hidden**
  (`dag-scheduler.clj`): ZM-01 <-> ZM-06, ZM-03 <-> ZM-08,
  ZM-05 <-> ZM-09.
