<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# QLB Part 2 — QROM lookup, mask-matching oracle, Grover search: measured results

QLB Part 2 worker (QROM + OpenQASM 3 + simulation + resources).
All numbers below are MEASURED from the generated circuits by the
simulator run, or computed from the table in the same run. Nothing
here is claimed from a run that did not happen.

## 0. Table source and addressing decision

- Table source: Part 1's authoritative canonical table
  `lattice/qlb-lemmas.rkt` (loaded at run time, not copied):
  **N = 93 lemmas** (`qlb-lemma-count` = 93; QLB-001..QLB-093).
  It contains the 60 rows of `audit/lexlean-invariants.md` plus 33
  rows found in Part 1's pass (QLB-061..QLB-093), including the 7
  manifest source modules (QLB-083..QLB-089) and the LCF-model rows
  (QLB-090..QLB-093). `audit/qlb-extraction.md` (cited in the table
  header) did not exist yet when this part ran; the table file's own
  header comment documents its field conventions and was used instead.
- **Addressing (deviation from Part 1's `address` field, stated
  explicitly):** Part 1's `address` is the FCA concept-index (lectic
  index of the lemma's own object-concept). It is NOT unique per row:
  93 lemmas share only 29 distinct concept-indices (range 7..41). A
  QROM needs one address per stored row, so the **QROM address is the
  row ordinal 0..92** (7 qubits; this is also what the task's
  `n = ceil(log2(N))` formula requires). The canonical concept-index
  is carried IN the payload (data bits 6..11), so the lookup still
  returns it: ordinal -> data word. No lemma identity is lost.
- **Mask honesty:** mask bits are RECORDED associations only. Only 3
  of 93 rows carry a nonzero mask: QLB-090 = 33 (bits 0+5),
  QLB-091 = 4 (bit 2), QLB-092 = 32 (bit 5). The other 90 rows carry
  mask 0, meaning "no 6-bit tensor invariant recorded for this row in
  the seed corpus", NOT "this lemma has no invariants". A bit is
  EARNED (certified) only when `lcf-thm` is present (4 rows:
  QLB-090..QLB-093, all theorems about the Boyer-Moore applicative
  MODEL in `lisp/uor_lcf_kernel.lisp`, not about absent Rust source).
  Hologram / UOR-Matmul / UOR-R4 rows are kind (b) documented claim
  (Ahmad confirmed 2026-11-28 ~02:17 PST: the manifest is the spec,
  the repos are claims); no Rust source for them exists on this host
  and none is claimed to have been extracted.

## 1. Registers (27 qubits total)

| Register | Qubits | Contents |
| --- | --- | --- |
| `addr` | 7 | Row ordinal 0..92. Padding ordinals 93..127 (35 of them) carry no row. |
| `data` | 19 | 6-bit invariant mask + compact lemma payload (see below). |
| `flag` | 1 | Oracle phase-marking ancilla. Set iff the stored mask contains the required bits; returned to \|0> by the oracle. |
| **Total** | **27** | |

Payload (data register, 19 bits; bit 0 least significant):

| Bits | Field | Encoding |
| --- | --- | --- |
| 0..5 | invariant mask | 0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving, 4 group-equivariant, 5 contraction-assoc |
| 6..11 | concept-index | Part 1 canonical address (7..41) |
| 12..14 | kind code | a=0, b=1, c=2, d=3, e=4, undetermined=5 |
| 15..17 | repo code | lexlean=0, lexlean-mcp=1, prismpm=2, compression=3, hologram=4, uor-matmul=5, uor-r4=6 |
| 18 | lcf-certified flag | 1 iff `lcf-thm` is present |

Example (the match): ordinal 89 = QLB-090, uor-matmul-e8 certified
op, data word **432737** = mask 33 + concept 41<<6 + kind b(1)<<12 +
repo uor-matmul(5)<<15 + lcf(1)<<18. Verified by direct read of the
table in the run.

## 2. Query and Grover derivation (from the actual match count)

- Required mask: **33** = bits 0 + 5 (linearity + contraction-assoc),
  the manifest's `req-exact-contraction` (`lattice/compiler_manifest.rkt`).
  Oracle matches a row iff `(mask & 33) == 33`.
- Classical exhaustive lookup (same run, independent of any circuit):
  matches = ordinals **(89)** only. **M = 1 of N = 93.**
  (QLB-091 mask 4 and QLB-092 mask 32 do not contain bit 0, so they do
  not match; all other rows have mask 0.)
- sin^2(theta) = M/N = 1/93 = 0.010752688172043012;
  **theta = asin(sqrt(1/93)) = 0.10388190810277721 rad**.
- k_opt = round(pi/(4 theta) - 1/2) = round(7.0587...) = **7 iterations**.
- Predicted P(success after 7 iters) = sin^2(15 theta) =
  **0.999842061100267**; predicted P(each unmarked ordinal) =
  (1 - 0.999842061100267)/92 = **1.7167271710112437e-6**.

## 3. Circuit construction (what the .qasm files contain)

All three files are genuine OpenQASM 3.0 (`OPENQASM 3.0;`, `include
"stdgates.inc";`, `qubit`/`bit` declarations matching the counts
above). Multi-controlled gates use the OpenQASM 3 `ctrl(k) @`
modifier (k >= 2); single-control gates use the stdgates names
`ch`/`cry`/`cx`/`cz`, and two-control X is `ccx`.

- **Address preparation** (all three circuits): exact uniform
  superposition over valid ordinals 0..92 ONLY, by a recursive
  interval split with controlled-Ry rotations (angles
  2*acos(sqrt(L/(L+R))) at each straddling split; 4 Ry + 15
  controlled-H + X-wraps = 73 gates). Padding ordinals 93..127 have
  exactly zero amplitude. Diffusion reflects about the PREPARED state
  (D = A (2|0><0| - I) A-dagger, A = prep unitary), NOT about the
  full-register uniform state, so padding stays zero through all 7
  Grover iterations (measured: 3.08e-33 total padding probability,
  i.e. float zero; see §5).
- **QROM lookup** (one application): for each ordinal `a` and each
  set bit `j` of its 19-bit data word: X-wrap on the address bits
  that are 0 in `a`, then `ctrl(7) @ x addr[0..6], data[j]`, then
  X-wrap again. 421 set bits over the 93 rows, so one lookup =
  **421 ctrl(7)@x + 726 X = 1,147 gates, depth 606**.
  QROM-dagger is the same gate list reversed (every gate used is
  self-inverse).
- **Mask-matching oracle**: `ccx data[0], data[5], flag; z flag;
  ccx data[0], data[5], flag;` — the flag is set iff the stored mask
  contains both required bits, the Z flips the phase of exactly that
  branch, and the second ccx returns the flag to |0>.
- **Diffusion** (per iteration): prep-dagger + reflect-about-|0>
  (`x` on all 7 address qubits, `ctrl(6) @ z`, `x` again) + prep =
  161 gates.
- **grover.qasm**: prep + 7 x (QROM + oracle + QROM-dagger +
  diffusion) + final QROM + measure.

## 4. Measured resource table

Counts and depth were measured TWICE independently and agree exactly:
once by the generator from its emitted gate lists, once by the
simulator re-parsing the `.qasm` files. Gate-count keys are
`(base . ncontrols)`: `x.0` = plain X (address X-wraps),
`x.7` = `ctrl(7) @ x` (QROM writes), `x.2` = `ccx` (oracle),
`z.6` = `ctrl(6) @ z` (diffusion MCZ), `h.1` = `ch`,
`ry.2`/`ry.3`/`ry.4` = `ctrl(2/3/4) @ ry`, `h.3`/`h.4`/`h.5` =
`ctrl(3/4/5) @ h`.

| Circuit | Gates | Depth | Toffoli est. | Qubits |
| --- | --- | --- | --- | --- |
| `qrom.qasm` | 1,220 | 660 | 4,631 | 27 |
| `oracle.qasm` | 2,370 | 1,266 | 9,264 | 27 |
| `grover.qasm` | 18,426 | 9,921 | 69,556 | 27 |

Gate counts by type (simulator re-parse):

- `qrom.qasm`: ry.0: 1, x.0: 780, h.1: 6, ry.2: 1, h.3: 4, ry.3: 1,
  h.4: 3, ry.4: 1, h.5: 2, x.7: 421. Total 1,220.
- `oracle.qasm`: ry.0: 1, x.0: 1,506, z.0: 1, h.1: 6, ry.2: 1,
  x.2: 2, h.3: 4, ry.3: 1, h.4: 3, ry.4: 1, h.5: 2, x.7: 842.
  Total 2,370.
- `grover.qasm`: ry.0: 15, x.0: 11,798, z.0: 7, h.1: 90, ry.2: 15,
  x.2: 14, h.3: 60, ry.3: 15, h.4: 45, ry.4: 15, h.5: 30, z.6: 7,
  x.7: 6,315. Total 18,426.

Lookup construction cost (per QROM application): 421 multi-controlled
X + 726 X-wrap gates, depth 606. Toffoli-level estimate (DERIVED
accounting, not a separately simulated circuit): each `ctrl(7) @ x` =
11 Toffolis with 5 reusable workspace ancillas (2k-3 for k controls);
each `ctrl(6) @ z` = H + `ctrl(7) @ x` + H = 11 Toffolis; each `ccx` =
1 Toffoli. So one lookup = 421 x 11 = **4,631 Toffolis**;
`grover.qasm` total = 6,315 x 11 + 7 x 11 + 14 = **69,556 Toffolis**.
Controlled single-qubit gates (`ch`/`cry`/`ctrl(k) @ h|ry`) decompose
to O(k) two-qubit gates each and are NOT included in the Toffoli
total. The 5 workspace ancillas are a decomposition-level
requirement only; the simulated register has 27 qubits (7 + 19 + 1).

Ancilla usage: 1 flag ancilla in the simulated register (oracle
phase-marking; see §5 for the measured return to |0>). No other
ancilla is used in the circuits.

## 5. Measured simulation results

Simulator: `qlb/simulator.rkt` (Racket), an exact (non-sampling)
state-vector simulator that PARSES the `.qasm` files and executes
their gate sequences. It stores only nonzero amplitudes (sparse
state vector). This is exact, not an approximation: every gate in
these circuits maps the support to at most 96 basis states, because
the data register is always a deterministic function of the address
register (one data pattern per address; the flag is transiently
entangled only inside the oracle). Measured maximum support sizes:
qrom 93, oracle 93, grover 96 basis states. Measurement is reported
as the EXACT final-state distribution (probabilities from the state
vector, no shots, no sampling noise). All probabilities below are
from the runs; total probability is 1.0 to float rounding
(0.9999999999999991 / 0.999999999999999 / 0.9999999999999865).

### qrom.qasm (prep + QROM + measure) — exit 0, 0.08 s sparse run

- P(addr = a) = 1/93 = 0.010752688172043 for every valid ordinal a;
  max |P(addr=a) - 1/93| = **1.214306433183765e-17**.
- Padding ordinals 93..127: total probability **0.0** exactly.
- QROM data check: max |P(addr=a) - P(addr=a, data=d(a))| = **0.0**;
  total probability on (address, wrong-data) pairs = **0**; on
  (padding-address, nonzero-data) pairs = **0**. The lookup returns
  exactly the table's data word for every address.
- Flag ancilla: P(flag=1) = **0.0** (unused in this circuit).
- Match-set probability (no amplification): P(89) = 1/93, the uniform
  baseline, as expected.

### oracle.qasm (prep + QROM + oracle + QROM-dagger + measure) — exit 0, 0.11 s sparse run

- Address distribution UNCHANGED by the oracle (phase marking only):
  P(addr = a) = 1/93 each; max |P(addr=a) - 1/93| =
  **1.214306433183765e-17**.
- QROM-dagger uncompute check: P(data = 0) = **0.999999999999999**
  (expected 1.0; difference is float rounding).
- Flag ancilla: P(flag=1) = **0.0**; P(flag=0) = 1.0. The ancilla
  returns to |0> exactly.
- Padding ordinals 93..127: total probability **0.0** exactly.

### grover.qasm (7 iterations + final QROM + measure) — exit 0, 1.46 s sparse run

- **P(ordinal 89) = 0.9998420611002559**, predicted
  sin^2(15 theta) = 0.999842061100267. Difference **1.1e-14**.
- Each unmarked ordinal: P ≈ 1.716727171012e-6 (e.g. ordinal 81:
  1.7167271710123074e-6; ordinal 77: 1.7167271710121933e-6), predicted
  1.7167271710112437e-6.
- Top address = **89**; classical match set = **(89)**; sets equal.
- QROM data check: max |P(addr=a) - P(addr=a, data=d(a))| = **0.0**;
  wrong-data probability **0**; (padding, nonzero-data) probability **0**.
  The measured data word at ordinal 89 is 432737 = the table's word.
- Flag ancilla: P(flag=1) = **0.0**; P(flag=0) = 1.0.
- Padding ordinals 93..127: total probability **3.0814879110195774e-33**
  (float zero).

## 6. Classical-vs-quantum comparison (exact numbers)

| | Classical exhaustive lookup | Quantum (Grover, 7 iters) |
| --- | --- | --- |
| Match set | {ordinal 89} (QLB-090, uor-matmul-e8, mask 33, LCF thm `contraction-assoc`) | {ordinal 89} — identical set |
| P(returning the match) | 1.0 (scan finds it deterministically) | 0.9998420611002559 |
| P(missing the match) | 0.0 | 0.0001579388997441, spread over the 92 unmarked ordinals at ~1.7e-6 each |
| Work | 93 mask comparisons (6-bit AND + compare each) | 18,426 gates, depth 9,921, 27 qubits, Toffoli est. 69,556 |

Agreement: the quantum top address equals the classical match set
exactly; the measured match probability agrees with the analytic
Grover prediction to 1.1e-14; every unmarked ordinal's measured
probability agrees with prediction to ~1e-18.

**No quantum advantage is claimed — the opposite is measured.** At
this scale the classical lookup (93 six-bit comparisons) is vastly
cheaper than the quantum circuit (18,426 gates over 27 qubits, depth
9,921, plus state preparation and uncomputation). Grover's quadratic
speedup is asymptotic and does not pay at N = 93 with a QROM that
costs 4,631 Toffolis per lookup; the lookup construction dominates
the circuit. This is a correctness and resource-accounting exercise,
not a performance claim.

## 7. How the simulator was validated

`racket simulator.rkt --self-test` — exit 0, **25/25 checks PASS**:
Bell state (P(00)=P(11)=1/2), Ry(pi)|0> = |1>, Toffoli truth table
(all 8 inputs), controlled-Ry (control 0 and 1), range-prep over
[0,5) in 3 qubits (uniform 1/5, padding zero), small Grover N=4 M=1
(1 iteration -> P(marked)=1 exactly), and a parser round-trip check
(`qrom.qasm` re-parses to 27 qubits, 1,220 gates, depth 660,
421 `ctrl(7) @ x`). Every check compares the sparse engine against
an independent dense reference engine (full 2^n vector) and against
analytic values, to < 1e-12. Two real bugs were caught by the
self-test before any circuit run: (a) the sparse unitary
implementation dropped pairs whose bit-0 member was an exact zero
(fixed by iterating over pair representatives); (b) the QASM comment
stripper kept comment text (fixed by stripping `//` comments
line-by-line before splitting statements).

## 8. Commands run (exact commands, exit codes)

All run from `~/workspace/zeta-mirror/qlb/` unless noted. Racket 8.10
(`racket --version` -> `Welcome to Racket v8.10 [cs]`).

1. `racket generate-qasm.rkt` -> exit 0 (~7 s). Wrote `qrom.qasm`
   (1,220 gates, depth 660), `oracle.qasm` (2,370 gates, depth 1,266),
   `grover.qasm` (18,426 gates, depth 9,921); printed the Grover
   derivation (theta = 0.10388190810277721, k = 7, predicted success
   0.999842061100267).
2. `racket simulator.rkt --self-test` -> exit 0, ALL PASS (25/25).
3. `racket simulator.rkt qrom.qasm` -> exit 0 (sparse run 0.08 s).
4. `racket simulator.rkt oracle.qasm` -> exit 0 (sparse run 0.11 s).
5. `racket simulator.rkt grover.qasm` -> exit 0 (sparse run 1.46 s).
   (One earlier grover run crashed at the END of reporting — after
   the simulation itself had produced the correct numbers — because
   the data check indexed the table with padding ordinals 93..127;
   fixed by guarding the check to valid ordinals and re-ran clean.)

## 9. What is proved vs source-level vs unverified

- PROVED (by execution): the three circuits, as generated from the
  93-row table, do what §3 says — uniform prep over 0..92 with zero
  padding, exact QROM data return, phase-only oracle with flag
  returned to |0>, 7-iteration Grover concentrating 0.99984206 on
  ordinal 89, matching the classical match set and the analytic
  prediction to ~1e-14. The simulator itself is validated against an
  independent dense engine on small circuits (25/25).
- SOURCE-LEVEL (recorded, not re-proved here): the lemma rows, kinds,
  revisions, masks, and LCF theorems are Part 1's table and the
  underlying sources (`audit/lexlean-invariants.md`,
  `lattice/compiler_manifest.rkt`, `lisp/uor_lcf_kernel.lisp`); this
  part takes the table as given and loads it at run time. The
  "certified" status of the matched mask bits rests on the LCF thm
  `contraction-assoc` over the Boyer-Moore model, not on the mask
  comparison — the mask only establishes compatibility.
- UNVERIFIED / NOT DONE: the `.qasm` files were NOT run on real
  quantum hardware or on an external QASM toolchain (no Qiskit or
  other QASM tool is installed here); their validity as OpenQASM 3.0
  rests on the generator's construction plus the simulator's parser
  accepting them, not on an independent parser. The Toffoli counts
  and the 5 workspace ancillas are DERIVED decomposition accounting,
  not a separately simulated circuit. No noise model was simulated
  (exact state vector only). Nothing was pushed.

## 10. Files created (new files only, in `qlb/`)

| File | Lines | SHA-256 |
| --- | --- | --- |
| `qlb/qlb-data.rkt` | 133 | 0e8804d28c5571d320135a6579ea31b041869e18d13a5f315e8e559f627b3408 |
| `qlb/generate-qasm.rkt` | 376 | 74373a8fc3fbe98c960927712b31d9703e6ee39ea561fcc152dfd71242395fc7 |
| `qlb/qrom.qasm` | 1,260 | 633bc489f225113ddb08e83dc6d0486507b1d429ef7a39142c0a42ecb3493e5a |
| `qlb/oracle.qasm` | 2,411 | 8b31d706c466a4886b094ee53b39597331b66483bf1efe50efd5ca8923572924 |
| `qlb/grover.qasm` | 18,466 | 1d709224a770b7d2d9662af54b27a5603b102269108c81812a41948fc9575494 |
| `qlb/simulator.rkt` | 554 | a8eb581bbfc64c36e67dc37116d88fb12c3be4de90a4068d2c2fd06be171d202 |
| `qlb/simulation-results.md` | 338 | — (self-describing file: its own hash changes on any edit; verify with `sha256sum qlb/simulation-results.md`) |

Nothing was pushed. `.github/workflows/`, the 999 preserved
originals, the freeze seal, and `uorw-contracts.pl` were not touched.
Quarantined runtime code (K68–K70) was not touched. Zero Python
anywhere in this part (Racket only).

## 11. Open items for the parent

- Part 1's `audit/qlb-extraction.md` did not exist when this part
  ran; if it lands with different conventions, the table load is
  unaffected (this part requires `lattice/qlb-lemmas.rkt` directly),
  but §0's citation should be re-checked.
- The QROM address is the row ordinal, not Part 1's concept-index
  (see §0). If a later part wants the QROM keyed by concept-index
  (29 distinct addresses, 5 address qubits), that is a different
  circuit: it needs a rule for colliding rows (OR of masks + a
  combined payload) and a new Grover analysis over 29 addresses.
- The `.qasm` files have not been checked with an independent
  OpenQASM 3 parser/hardware backend; that verification is still open.
- The Toffoli-level decomposition (69,556 Toffolis, 5 workspace
  ancillas) is derived accounting; an explicitly decomposed circuit
  was deliberately not generated (it would be ~70k `ccx` gates and
  the workspace ancillas would raise the simulated register to 32
  qubits — still simulatable sparsely, if a later part wants it
  measured rather than derived).
