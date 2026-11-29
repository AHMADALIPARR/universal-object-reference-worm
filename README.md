<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Universal Object Reference Worm

## Symbolic Mathematics, Proof-Directed Program Synthesis, Formal Concept Lattices and Quantum-Addressable Knowledge

[![License: AGPL-3.0](https://img.shields.io/badge/License-AGPL--3.0-blue.svg)](LICENSE)
[![License: Parr Source License](https://img.shields.io/badge/License-Parr--No%20AI%20Training-blue.svg)](LICENSE-PARR)
[![Lean proofs](https://github.com/AHMADALIPARR/universal-object-reference-worm/actions/workflows/verify-lean-proofs.yml/badge.svg)](https://github.com/AHMADALIPARR/universal-object-reference-worm/actions/workflows/verify-lean-proofs.yml)
[![Coq kernel verification](https://github.com/AHMADALIPARR/universal-object-reference-worm/actions/workflows/rocq_kernel_verification.yml/badge.svg)](https://github.com/AHMADALIPARR/universal-object-reference-worm/actions/workflows/rocq_kernel_verification.yml)

A computational system that turns mathematical knowledge into checked, content-addressed evidence. An OWL ontology of candidate propositions is lowered into a typed semantic intermediate representation, evaluated by a frozen substrate of 124 mathematical kernels, organized by a formal concept lattice, composed under machine-checked contracts, and verified by three independent proof kernels (Lean 4, Coq/Rocq, Isabelle/HOL). Every result is sealed into a content-addressed ledger whose replay is deterministic. A quantum-addressable lemma index (QLB) provides reversible QROM lookup over the same lattice, simulated exactly and measured against exhaustive classical lookup.

## The 60-second version

**Thesis.** UORW turns mathematical knowledge into checked, content-addressed evidence. An OWL ontology of 16 candidate propositions (ZM-01–ZM-16) and an imported Lean corpus of the Generalized Riemann Hypothesis are lowered into a typed semantic representation, evaluated by 124 frozen mathematical kernels, organized by a formal concept lattice, composed under machine-checked contracts, and verified by three independent proof kernels (Lean 4, Coq/Rocq, Isabelle/HOL). Every result is sealed into a content-addressed ledger whose replay is deterministic. A quantum-addressable lemma index (QLB) gives reversible QROM lookup over the same lattice, simulated exactly and measured against exhaustive classical lookup.

**What it is not.** Not a vector database — similarity ranks candidates but never admits one; only a proof kernel does. Not an LLM inference engine — nothing is generated and then trusted; every synthesis carries its derivation. Not a theorem database — it computes. Not a general-purpose compiler — it synthesizes proof-directed programs from contracts. Not an AGI, not a physical quantum computer, not a universally verified compiler. The Riemann hypothesis is not solved here.

| Stage | What it does | Key numbers |
|---|---|---|
| Knowledge sources | OWL ontology + imported GRH Lean corpus | 1,494 triples, ZM-01–16; 807 files, 10,957 declarations |
| Semantic lowering (OLSL) | OWL → typed IR → WASM | 10 opcodes; 215-byte WASM, sha256-verified read-back |
| K1–K124 substrate | Frozen mathematical kernels | 124 kernels; 126 tests, 5,774 checks, 0 failures |
| Formal concept lattice | Galois closure, NextClosure, Hasse | Typed Racket; 43 QLB concepts, 93 Hasse edges |
| Contracts | Machine-checked invariants | 115 contracts; 2 kernel-verified (K66, K112) |
| Composition | Relational synthesis (Prolog + Picat) | Trace identity composed; Hilbert–Pólya stays a conjecture |
| Quantum Lemma Brain | Reversible QROM + Grover | 93 lemmas; 27 qubits; 18,426 gates, depth 9,921 |
| Proof kernels | Lean 4, Coq/Rocq, Isabelle/HOL | 34 receipts; Isabelle 14 of 19 spec IDs proved |
| Ledger | Content-addressed hash chain | 63 records, head `5aae6ad2`; deterministic replay |

**Status.** Isabelle UORW session green (build 9, exit 0, 1:53). Lean CI green. K1–K124 substrate 5,774 checks, 0 failures, freeze seal current (63 records, head `5aae6ad2`). Full `./verify.sh` exit 0 (all 5 stages green). Embeddings resolved (`REFERENCE_COMPARE=PASS`). Open: Z3 checker. Coq CI false positive fixed in workflow, CI re-run pending. No blanket production claim. The full proof stack follows below.

```mermaid
flowchart TB
    OWL["OWL ontology<br/>zeta-mirror.owl<br/>1,494 triples, ZM-01..16"]
    GRH["GRH corpus<br/>proofs/grh-compact/<br/>807 Lean files, 10,957 declarations"]
    OLSL["OLSL semantic lowering<br/>olsl/<br/>typed IR, 10 opcodes"]
    KERNELS["K1–K124 substrate<br/>kernels/ + janet/<br/>126 tests, 5,774 checks"]
    LATTICE["Formal concept lattice<br/>lattice/<br/>Typed Racket, NextClosure, Hasse"]
    CONTRACTS["Contracts<br/>proofs/grh-graph/uorw-contracts.pl<br/>115 contracts, 2 kernel-verified"]
    COMPOSE["Relational composition<br/>proofs/grh-graph/uorw-compose.pl<br/>Prolog + Picat"]
    QLB["Quantum Lemma Brain<br/>qlb/<br/>QROM, 27 qubits, Grover"]
    LEAN["Lean 4.34.1<br/>proofs/formal/lean/<br/>7 files, 34 receipts"]
    COQ["Coq 8.18.0<br/>proofs/formal/coq/<br/>kernel-checked CRT"]
    ISA["Isabelle2026<br/>isabelle/<br/>UORW session, 14 spec IDs"]
    LEDGER["UORW ledger<br/>uorw/ledger/<br/>63 records, head 5aae6ad2"]
    OWL --> OLSL
    GRH --> OLSL
    OLSL --> KERNELS
    KERNELS --> LATTICE
    LATTICE --> CONTRACTS
    CONTRACTS --> COMPOSE
    COMPOSE --> LEAN
    COMPOSE --> COQ
    COMPOSE --> ISA
    LATTICE --> QLB
    QLB --> LEAN
    QLB --> COQ
    LEAN --> LEDGER
    COQ --> LEDGER
    ISA --> LEDGER
```

## Contents

- [1. Executive technical abstract](#1-executive-technical-abstract)
- [2. Repository metrics and evidence](#2-repository-metrics-and-evidence)
- [3. System architecture](#3-system-architecture)
- [4. Mathematical foundations](#4-mathematical-foundations)
- [5. K1–K124 kernel catalog](#5-k1k124-kernel-catalog)
- [6. ZETA-MIRROR candidate catalog](#6-zeta-mirror-candidate-catalog)
- [7. The imported GRH mathematical corpus](#7-the-imported-grh-mathematical-corpus)
- [8. Racket formal concept lattice](#8-racket-formal-concept-lattice)
- [9. Common Lisp LCF proof kernel](#9-common-lisp-lcf-proof-kernel)
- [10. Quantum Lemma Brain](#10-quantum-lemma-brain)
- [11. Functional-logic synthesis](#11-functional-logic-synthesis)
- [12. Formal verification architecture](#12-formal-verification-architecture)
- [13. Proof receipt catalog](#13-proof-receipt-catalog)
- [14. OLSL semantic lowering](#14-olsl-semantic-lowering)
- [15. UORW canonical ledger](#15-uorw-canonical-ledger)
- [16. Repository navigation](#16-repository-navigation)
- [17. Build and reproducibility](#17-build-and-reproducibility)
- [18. Benchmarks and computational results](#18-benchmarks-and-computational-results)
- [19. Verification status and research boundaries](#19-verification-status-and-research-boundaries)
- [20. Historical preservation and attribution](#20-historical-preservation-and-attribution)
- [21. License and citation](#21-license-and-citation)

---

## 1. Executive technical abstract

The Universal Object Reference Worm (UORW) is a system for turning mathematical knowledge into checked, content-addressed evidence. It starts from two knowledge sources: an OWL ontology (`zeta-mirror.owl`, 1,494 triples) carrying 16 candidate propositions (ZM-01 through ZM-16) about the Riemann hypothesis and related mathematics, and an imported Lean corpus of the Generalized Riemann Hypothesis (`proofs/grh-compact/`, 807 files, 10,957 declarations). Neither source is taken on trust. The ontology is lowered into a typed semantic intermediate representation (OLSL), and the corpus is indexed declaration by declaration, with every dependency extracted as a source-level fact. What the system knows, it knows because a computation ran and a proof kernel checked it.

The mathematical purpose is narrow and explicit: to decide, for each candidate proposition, what is established, what is merely tested, and what remains open — and to keep those three states from ever being confused. A proposition is **kernel-verified** only when a proof kernel (Lean 4, Coq/Rocq, or Isabelle/HOL) has checked it and a receipt exists. It is **tested** when a computation has exercised it and passed. It is **declared** when it is stated but unproven. The system enforces this three-way distinction at every layer: in the contract file (`proofs/grh-graph/uorw-contracts.pl`), in the composition engine, in the quantum lemma index, and in the ledger. A tested proposition can never be used as a premise for a kernel-verified derivation. That rule is not a convention; it is implemented in the code that gates every composition.

Symbolic computation and formal theorem proving play different roles here, and the architecture keeps them separate. Symbolic computation — the Janet kernels, the Racket lattice, the Prolog composition engine, the Picat search — explores, composes, and ranks. It produces candidate derivations, counterexamples, and measurements. Formal theorem proving — Lean, Coq, Isabelle — checks. A derivation that the symbolic side composes is a conjecture until a proof kernel accepts it and a receipt is written. The receipt is the only bridge between the two sides, and it carries the proposition, the proof artifact, the toolchain, the source digest, the axiom dependencies, and the kernel result. Nothing crosses without one.

The K1–K124 substrate is the computational foundation: 124 numbered kernels, implemented in Janet, covering arithmetic, parsing, symbolic evaluation, relational logic, transformations, search, lowering, runtime semantics, and provenance. Each kernel carries a single-line mathematical invariant, recorded as a structured ISO Prolog contract. The substrate is frozen: 126 test files, 5,774 checks, 0 failures, sealed into the ledger (`audit/freeze-k1-k124.jdn`). The freeze is a snapshot, not a living claim — the seal file records 5,774 checks, 0 failures, sealed into the ledger (63 records, head `5aae6ad2`).

Formal Concept Analysis organizes everything the system knows. Objects (lemmas, candidates, kernels) and attributes (invariant bits, evidence kinds, source repositories) form a formal context; Galois closure computes the concepts; NextClosure enumerates them in lectic order; the Hasse diagram gives the concept hierarchy. The lattice is not a visualization. It is the computational foundation of the invariant search: the Racket implementation is typed, so an inadmissible evidence state is unrepresentable, and a contradictory classification is routed to an uninhabited type rather than to a value.

Contract-directed deductive synthesis is the program-construction discipline. Each kernel's contract states its precondition, postcondition, state dependencies, and resource effects. Two kernels compose only when the first's postcondition implies the second's precondition and their shared-state interference obligations are discharged. The synthesis engine (K111, `kernels/lowering/lean-synthesizer.janet`) generates both a program and its derivation, and the derivation returns to the graph as a new contract. Component correctness, composition correctness, and artifact refinement are three separate obligations, and the system does not conflate them.

Quantum-addressable lemma retrieval (QLB) indexes the same lattice in a reversible quantum read-only memory. 93 lemma records become 93 QROM addresses; a 7-bit address register, a 19-bit data word, and a flag register give 27 qubits. A Grover search over the invariant mask concentrates amplitude on the matching lemma. The circuits are real OpenQASM 3, simulated exactly by a sparse state-vector engine written in Racket, and measured against exhaustive classical lookup. The measurement is the opposite of a quantum advantage claim: classical lookup is 93 six-bit comparisons; the Grover circuit is 18,426 gates at depth 9,921. The QROM construction dominates, and the report says so.

Content-addressed evidence and deterministic replay close the loop. Every artifact is identified by its SHA-256. The ledger is a hash chain: each record carries its predecessor's digest, and replay re-derives the chain from genesis. The 113-byte binary envelope fixes the record layout exactly. A record is not evidence because it is in the ledger; it is evidence because its payload hash, its source digest, and its proof receipt all agree.

What differentiates this system from a conventional vector database is that similarity is never a verdict: embeddings rank candidates, but only a proof kernel admits them. What differentiates it from an LLM inference engine is that nothing is generated and then trusted — every synthesis carries its derivation, and every derivation is checked or labelled unproven. What differentiates it from a theorem database is that it computes: the kernels execute, the lattice closes, the search ranks, the simulator measures. What differentiates it from a general-purpose compiler is that it does not compile arbitrary programs; it synthesizes proof-directed programs from contracts, and it refuses to synthesize from a merely tested premise.

This system is not an AGI, not a physical quantum computer, and not a universally verified compiler. The quantum circuits are simulated. The Grover success-probability bound is a labelled conjecture in Lean and Coq, not a theorem. The Riemann hypothesis is not solved here; ZM-14 (Hilbert–Pólya) and ZM-16 remain unresolved, and the system says so.

---

## 2. Repository metrics and evidence

All counts are derived from remote main `4fe1ad13` (1,653 blobs). Historical freeze results are distinguished from current build results. Source presence is never counted as proof completion.

| Metric | Value | Source |
|---|---|---|
| Total tracked files (blobs) | 1,653 | remote main `4fe1ad13` |
| Imported GRH corpus files | 807 | `proofs/grh-compact/` |
| Maintained Janet source files | 271 | `.janet` files on main |
| Lean source files | 1,022 | 796 GRH + 201 `lean-formalization/lean2m2/` + 9 `lean-formalization/skclisp/` + 16 elsewhere |
| Modula-2 source files | 57 | 29 `.mod` + 24 `.def` (`m2-workstation/`) + 2 `.mod` + 1 `.def` + 1 `.jov` (`worm-modula2/`) |
| Maintained kernel modules (K1–K124) | 124 | `kernels/` + `janet/` |
| Test suites (freeze inventory) | 126 files | `audit/freeze-k1-k124.jdn` |
| Assertion checks, freeze seal | 5,774, 0 failures | `audit/freeze-k1-k124.jdn` |
| Assertion checks, current build | 5,774, 0 failures | measured; K111 test 24 → 36 |
| Formal theorem declarations (spec IDs) | 19 | `audit/formal-spec.md` |
| Lean spec IDs kernel-verified | 16 of 19 | `audit/formal-catalog.md` |
| Proof receipts | 34, ok=34 bad=0 | `proofs/formal/receipts/` |
| Alloy models | 1 (QLB) | `proofs/formal/alloy/` |
| Alloy bounded counterexamples | 3 (QLB) | `proofs/formal/alloy/qlb-RESULTS.md` |
| FCA objects / attributes / concepts / Hasse edges (QLB) | 93 / 19 / 43 / 93 | `audit/qlb-report.md` |
| QROM table size / quantum registers | 93 rows / 27 qubits (addr 7 + data 19 + flag 1) | `qlb/` |
| Ledger records / chain head | 63 / `5aae6ad2…` | `uorw/ledger/`, verified true |
| Preserved original files | 999, byte-identical | branch `preserved/original-bridge` |

The 999 preserved originals live on branch `preserved/original-bridge`, not in the active tree. The active tree holds the migrated Janet implementations, the formal artifacts, the imported GRH corpus, and the generated evidence. Section 20 gives the preservation inventory.

---

## 3. System architecture

### 3.1 Pipeline

```mermaid
flowchart LR
    A["OWL + GRH corpus<br/>knowledge sources"] --> B["Typed semantic IR<br/>OLSL, 10 opcodes"]
    B --> C["Symbolic computation<br/>K1–K124 kernels"]
    C --> D["Invariant lattice<br/>FCA, Galois closure"]
    D --> E["Relational composition<br/>Prolog + Picat"]
    E --> F["Proof-directed synthesis<br/>contracts + K111"]
    F --> G["Formal proof checking<br/>Lean / Coq / Isabelle"]
    G --> H["Computational artifacts<br/>circuits, code, data"]
    H --> I["Canonical evidence<br/>SHA-256, receipts"]
    I --> J["UORW replay<br/>deterministic reconstruction"]
```

| Transition | Input | Output | Mathematical responsibility | Source |
|---|---|---|---|---|
| Ontology ingestion | `zeta-mirror.owl` (1,494 triples) | Typed OWL individuals | Parse RDF, extract candidates, verdicts, dependencies | `olsl/owl-reader.clj`, `olsl/graph.clj` |
| Corpus indexing | `proofs/grh-compact/` (807 Lean files) | 10,957 declaration records, 70,573 edges | Declaration extraction, dependency graph, seed closure | `kernels/data/grh-theorem-data.janet`, `proofs/grh-graph/gen-graph.janet` |
| Semantic lowering | OWL individuals + declarations | Typed IR (10 opcodes) | Type-check, normalize, assign canonical addresses | `olsl/semantic-ir.lisp`, `olsl/type-checker.lisp` |
| Symbolic computation | Typed IR | Evaluated values, norms, closures | Execute kernels K1–K124 under their invariants | `kernels/`, `janet/`, `main.janet` |
| Invariant lattice | Kernel results + contracts | Formal concepts, Hasse diagram | Galois closure, NextClosure enumeration, concept order | `lattice/lattice.rkt`, `lattice/next-closure.rkt`, `lattice/hasse.rkt` |
| Relational composition | Concepts + contracts | Candidate derivations | Unification, resolution, anti-unification, synthesis | `proofs/grh-graph/uorw-compose.pl`, `proofs/grh-graph/theorem-graph.pl` |
| Proof-directed synthesis | Contracts + derivation | Program + derivation | Hoare composition, refinement propositions, K111 Lean sketch | `kernels/lowering/lean-synthesizer.janet` |
| Formal proof checking | Derivation + sketch | Kernel verdict + receipt | Lean/Coq/Isabelle kernel check, axiom audit | `proofs/formal/lean/`, `proofs/formal/coq/`, `isabelle/` |
| Artifact generation | Verified program | Circuits, code, data | QASM generation, WASM lowering, native compilation | `qlb/generate-qasm.rkt`, `olsl/`, `lattice/lexlean-ats.dats` |
| Canonical evidence | Artifacts + receipts | SHA-256 digests, payload records | Content addressing, receipt binding | `uorw/canonical.janet`, `uorw/qlb-payloads.jdn` |
| Ledger replay | Payload records | Verified chain, identical replay | Append preservation, predecessor continuity, replay | `uorw/ledger.janet`, `uorw/replay.janet` |

### 3.2 Trust boundaries

```mermaid
flowchart TB
    subgraph SYM["Symbolic reasoning — explores, composes, ranks"]
        K["K1–K124 kernels"]
        L["Racket lattice"]
        P["Prolog + Picat"]
    end
    subgraph KERNEL["External proof kernels — check, never generate"]
        LEAN["Lean 4.34.1"]
        COQ["Coq 8.18.0"]
        ISA["Isabelle2026"]
    end
    subgraph ART["Compiled artifacts — execute, never prove"]
        QASM["OpenQASM 3 circuits"]
        WASM["WASM modules"]
        C11["C11 envelopes"]
    end
    subgraph LED["Ledger identity — addresses, never verifies"]
        SHA["SHA-256 digests"]
        CHAIN["Hash chain"]
    end
    SYM -->|"derivation + sketch"| KERNEL
    KERNEL -->|"receipt"| ART
    KERNEL -->|"receipt"| LED
    ART -->|"artifact hash"| LED
    SYM -->|"candidate"| KERNEL
```

Four trust boundaries, each enforced in code:

- **Symbolic reasoning → proof kernels.** The symbolic side may propose any derivation. It may not mark anything verified. Only a proof kernel's exit code plus a receipt moves a proposition to `kernel_verified`. The contract gate (`proofs/grh-graph/uorw-contracts.pl`) refuses tested or declared premises at composition time.
- **Proof kernels → compiled artifacts.** A kernel verdict authorizes an artifact's *claim*, not its execution. The QASM circuits, WASM modules, and C11 envelopes are executed by their own runtimes; their correctness as computations is measured by simulation and testing, not by the proof kernel.
- **Compiled artifacts → ledger identity.** An artifact's SHA-256 identifies it. It does not prove it correct. The ledger records the digest, the source digest, and the receipt together; a digest alone proves nothing about semantics.
- **Ledger identity → replay.** Replay re-derives the chain from genesis and checks every predecessor digest. It verifies the chain's integrity. It does not re-execute the computations; computational replay is a separate, stronger check with its own obligations.

---

---

## 4. Mathematical foundations

### 4.1 ZETA-MIRROR objective

The ZETA-MIRROR corpus is a fixed set of 16 candidate propositions, ZM-01 through ZM-16, each carrying a fitness vector and a historical oracle verdict. The candidate set never grows: the search re-ranks the fixed set under perturbation; it discovers nothing. The fitness matrix is 16×7, stored in `kernels/data/graph-data.janet`, with columns labelled N, C, E, R, U, K, F. The seventh column, F, is the candidate fitness. The stored F is the 6-decimal rounding of a recomputed value; the two agree to within $10^{-6}$, with rounding residuals bounded by $5 \times 10^{-7}$ (`kernels/runtime/graph.janet`, checks `fitness-matches-recomputed`, `residuals-zero`).

$$F = (0.96896,\ 0.955491,\ 0.946635,\ 0.949011,\ 0.951783,\ 0.961564,\ 0.947888,\ 0.953263,\ 0.950674,\ 0.950776,\ 0.23,\ 0.2205,\ 0.23,\ 0.707735,\ 0.716079,\ 0.710526)$$

in candidate order ZM-01 through ZM-16. The top fitness is ZM-01 at 0.96896; the rejected candidates ZM-11, ZM-12, ZM-13 sit at 0.23, 0.2205, 0.23; the unresolved ZM-14, ZM-15, ZM-16 sit at 0.707735, 0.716079, 0.710526.

Each candidate carries a spectral coordinate $(\gamma, \phi)$ seeded from the first ten non-trivial zeta zeros. The seed table (`kernels/data/graph-data.janet`, `seed-table`) is:

$$\gamma_1 = 14.1347251417,\ \gamma_2 = 21.0220396388,\ \gamma_3 = 25.0108575801,\ \gamma_4 = 30.4248761259,\ \gamma_5 = 32.9350615877$$
$$\gamma_6 = 37.5861781588,\ \gamma_7 = 40.9187190121,\ \gamma_8 = 43.3270732809,\ \gamma_9 = 48.0051508812,\ \gamma_{10} = 49.7738324777$$

The search (`kernels/runtime/graph.janet`, `search`, and `kernels/runtime/search-baselines.janet`) scores a candidate by its fitness penalized by drift from its seed:

$$\mathrm{score}(c) = F_c - \lambda \cdot (|\Delta\gamma| + |\Delta\phi|), \qquad \lambda = 0.5$$

Each epoch perturbs every surviving coordinate by a deterministic offset, then takes one gradient-ascent step on the score (the gradient of $-\lambda|\Delta|$ is $-\lambda\,\mathrm{sign}(\Delta)$, pulling the coordinate back toward its seed), with a step size that decays per epoch: $\mathrm{step} = 0.25/(1+e)$, $\eta = 0.1/(1+e)$. Then the search contracts: candidates below the median score are dropped. The perturbation offsets come from one of three seeds: `zeta` (the zeta zeros), `sobol` (a 2-D Sobol sequence, Van der Corput in base 2 with primitive polynomial $x^2 + x + 1$), or `random`. Twelve epochs are run. Measured best scores over 12 epochs: zeta seed, ZM-01 at 0.9605851361647086; sobol seed, ZM-06 at 0.9484129583333292; random seed, ZM-06 at 0.958571230962725; unperturbed, ZM-01 at 0.96896. Zero survivors are common to all seeds.

The independent mathematical oracle is the GRH corpus interlock (Section 7): the 10 zeta zeros live in WASM linear memory at offset 0 (`olsl/zeta-zeros.wasm`, 215 bytes, SHA-256 `79387f5e…`), read back byte-identical from the Janet lowering, and the ZM-02 CRT identity is proved in Lean, Coq, and Isabelle. The oracle's historical verdicts (ADMIT 10, REJECT 3, UNRESOLVED 3) are data, not conclusions: the formal verification layer re-establishes each candidate independently (Section 6).

### 4.2 Exact arithmetic

All arithmetic in the computational substrate is exact. No floating-point value ever enters a proof obligation.

**Chinese remainder theorem.** For pairwise coprime moduli $m_1, m_2, m_3, m_4$, the ring $\mathbb{Z}/M\mathbb{Z}$ with $M = m_1 m_2 m_3 m_4$ is isomorphic to the product $\prod \mathbb{Z}/m_i\mathbb{Z}$. The ZM-02 instance uses $m = (977, 983, 991, 997)$:

$$M = 977 \times 983 \times 991 \times 997 = 948{,}892{,}238{,}557$$

and the evaluated identity $(a + b) \bmod M = 1{,}111{,}111{,}110$ equals the CRT reconstruction of the component sums. Proved in Lean (`proofs/formal/lean/ZMCandidates.lean`: `zm02_M`, `zm02_pairwise_coprime`, `zm02_reconstruction`, `zm02_congruences`), in Coq over $\mathbb{Z}$ (`proofs/formal/coq/KernelCheckNew.v`, 7 theorems), and in Isabelle (`isabelle/UORW_Oracle.thy`, ORACLE-001/002). See `kernels/arithmetic/` and `main.janet` command `crt`.

**Modula-2 CRT verification backend.** A native, independently implemented Modula-2 backend (`kernels/arithmetic/modula2/`, GNU Modula-2 gm2 13.3.0, ISO dialect) reconstructs the same ZM-02 identity by two independent algorithms and cross-checks it against the Janet oracle, the Coq theorems, the Isabelle oracle and the Lean theorems. Algorithm A is the classical reconstruction (partial products and modular inverses, every intermediate reduced modulo $M$ at each step); Algorithm B is the incremental / Garner-style reconstruction (successive pairwise CRT combines, no partial products, no precomputed inverses). Both produce $1{,}111{,}111{,}110$. The backend reuses the existing m2lib for all primitive arithmetic (`NatArith` checked add/mul, `NumberTheory` `Gcd`/`AddMod`/`MulMod` — overflow-safe binary multiplication — `Coprime`, `ModArith` `ExtGcd`/`Inverse`/`Crt`); it adds only the CRT-specific modules (`ExactInteger`, `ModularArithmetic`, `CRT`, `CRTCertificate`), the drivers (`CRTVerify`, `CRTTests`) and the Janet differential script (`crt-m2-diff.janet`). Integer-width guarantees: `LONGCARD` is unsigned 64-bit; each modulus is $1 \le m_i \le 2^{32}-1$ and the product is built only by checked multiply, so $M < 2^{64}$ by construction (ZM-02: $M < 2^{40}$). No `REAL`/`LONGREAL`, no floating-point conversion, no silent overflow, no hardcoded inverses, no division by zero. Negative and boundary tests: 4706 checks, 0 failures (non-coprime, zero/unit moduli, signed `ExtGcd`, invalid inverses, corrupted residues and certificates, overflow boundaries, zero and $M-1$ reconstruction, residue round-trips, permutation invariance, exhaustive reconstruction for moduli $[3,5,7,11]$ over all $1155$ values). The backend also computes the canonical CRT idempotents $e_i = M_i u_i \bmod M$ ($[342844380973, 778033717474, 362896224433, 414010154235]$ for ZM-02) and the residue-ring operators $P_i(x) = e_i x \bmod M$, verifying idempotence, orthogonality, partition of unity, component selection and reconstruction at runtime (all products overflow-safe `MulMod`; `e_i^2` overflows 64-bit, so direct multiplication is never used on idempotent products). Verify with `make verify` in `kernels/arithmetic/modula2/`; the repository gate (`verify.sh` check 9) runs it fail-closed. The formal obligations CRT-M2-001..014 are registered in `audit/formal-catalog.md` as runtime-tested, not formally proved; the general-theorem discharge (arbitrary pairwise-coprime moduli, not only the ZM-02 fixture) is open work.

**Modular arithmetic.** Residues are reduced modulo $2^w$ for word width $w$; the ATS2 tensor layer (`lattice/lexlean-ats.dats`) proves exactness modulo $2^{64}$ for its kernel arithmetic, not arbitrary precision. The LCF kernel's Boyer-Moore model (`lisp/uor_lcf_kernel.lisp`) encodes wrap as `rust-encode-wrap` modulo $2^w$.

**Rational arithmetic.** The resonance engine works over $\mathbb{Q}(\sqrt{5})$ (`clojure/sovereign/qsqrt5/symbolic.clj`). For $x = a + b\sqrt{5}$ with $a, b \in \mathbb{Q}$:

$$N(x) = a^2 - 5b^2, \qquad \mathrm{tr}(x) = 2a, \qquad x^{-1} = \frac{a - b\sqrt{5}}{N(x)} \quad (N(x) \neq 0)$$

Galois conjugation is $\sigma(\sqrt{5}) = -\sqrt{5}$. The SMT encoding (`clojure/sovereign/qsqrt5/z3.clj`) declares $s_5^2 = 5$ with $s_5 > 0$ and encodes $x = x_a + x_b \cdot s_5$ with declared components, so conjugation substitutes $s_5 \mapsto -s_5$.

**Golden ratio identities.** With $\varphi = (1 + \sqrt{5})/2$:

$$\varphi^2 = \varphi + 1, \qquad \varphi^n = F_n \varphi + F_{n-1}$$

where $F_n$ is the $n$-th Fibonacci number. The Z3 checker verifies these as unsat smoke tests at depths 0 through 6 before any conjugation or norm check runs (`kernels/symbolic/z3-check.janet`). The resonance engine's TRS canonical value is approximately $388.985128$ (`clojure/sovereign/resonance.clj`, depths $[0, 1, 2, 3, 4, 5, 5, 6]$, $\varphi$-weights $\varphi^d$).

### 4.3 Formal Concept Analysis

A **formal context** is a triple $K = (G, M, I)$ where $G$ is a set of objects, $M$ is a set of attributes, and $I \subseteq G \times M$ is the incidence relation: $(g, m) \in I$ means object $g$ has attribute $m$. In this system the objects are lemmas, candidates, and kernels; the attributes are invariant bits, evidence kinds, and source repositories.

The **derivation operators** are, for $A \subseteq G$ and $B \subseteq M$:

$$A' = \{ m \in M \mid \forall g \in A : (g, m) \in I \}, \qquad B' = \{ g \in G \mid \forall m \in B : (g, m) \in I \}$$

They form a **Galois connection**: $A \subseteq B' \iff B \subseteq A'$. The double derivation $A \mapsto A''$ is a **closure operator**: extensive ($A \subseteq A''$), monotone ($A_1 \subseteq A_2 \Rightarrow A_1'' \subseteq A_2''$), and idempotent ($A'''' = A''$). A set $A$ is **closed** when $A = A''$.

A **formal concept** is a pair $(A, B)$ with $A' = B$ and $B' = A$; $A$ is the extent, $B$ the intent. The **concept order** is $(A_1, B_1) \leq (A_2, B_2) \iff A_1 \subseteq A_2 \iff B_2 \subseteq B_1$. Concepts form a complete lattice with meet and join:

$$(A_1, B_1) \wedge (A_2, B_2) = (A_1 \cap A_2,\ (B_1 \cup B_2)'')$$
$$(A_1, B_1) \vee (A_2, B_2) = ((A_1 \cup A_2)'',\ B_1 \cap B_2)$$

**NextClosure** (Ganter) enumerates all concepts in lectic order: from a closed set $A$ and an attribute $m$, the next closed set is the closure of $A \oplus m$ (the lectic successor), skipping any set already enumerated. The implementation (`lattice/next-closure.rkt`) uses a fused `close-intent!` over a flat $G \times W$ fixnum arena: it resets the output intent to the full word mask, then in a single sequential scan tests each row for the subset condition and AND-folds matching rows in place, with zero heap allocation.

**Bitset representation.** Intents are bitsets packed into 60-bit words. The word mask is $2^{60} - 1 = 1152921504606846975$ (`lattice/lattice.rkt`, `WORD-MASK`), keeping every word a non-negative fixnum on Racket 8.10 (whose `most-positive-fixnum` is $2^{60} - 1$). Galois closure is bitwise AND over the rows; the intent of a concept is the AND of its extent's rows.

**Hasse diagram.** The cover relation is extracted in one lectic-bounded pass (`lattice/hasse.rkt`, `hasse-covers`): an edge $C_1 \to C_2$ exists when $C_1 < C_2$ and no concept lies strictly between them. The QLB lattice has 43 concepts and 93 Hasse edges (`proofs/formal/lexlean-lattice.svg` is the lattice diagram for the LexLean extraction; `qlb/` holds the QLB Hasse diagram). Boundary contradictions are the edges that cross from valid concepts into the contradiction partition (`boundary-contradictions`).

### 4.4 Contract composition

Each kernel carries a contract: a precondition $P$, a postcondition $Q$, state dependencies, and resource effects (`proofs/grh-graph/uorw-contracts.pl`, 115 `contract/4` facts). Two kernels compose under the **Hoare composition principle**:

$$\{P_A\}\ A\ \{Q_A\}, \qquad Q_A \Rightarrow P_B, \qquad \{P_B\}\ B\ \{Q_B\} \quad \vdash \quad \{P_A\}\ A;B\ \{Q_B\}$$

The middle implication is the compatibility obligation: the first kernel's postcondition must imply the second's precondition. The engine derives 61 `compatible/3` facts from the contracts and the real import/call graph — never from a declared compatibility list.

**Shared-state effects.** When two kernels touch the same state (world, machine, journal, heap, vault, machine environment, cspace, forge registry, forge engine), composition requires an interference obligation. The engine derives 21 `interference_obligation/3` facts. A composition is correct only when every compatibility implication holds **and** no interference obligation is violated; the composition predicate is a single conjunction of both checks, so neither can be bypassed.

**Refinement obligations.** A synthesized artifact refines a specification only when an `artifact_spec/2` fact exists linking them; without it, refinement is false, never assumed. Synthesized artifacts are recorded as `declared`, not premise-usable, until re-recorded as `kernel_verified`.

**Three knowledge kinds.** Every contract carries a status:

| Status | Meaning |
|---|---|
| `kernel_verified` | Established mathematical foundation within its proved scope. 2 contracts: K66, K112. |
| `tested` | Empirically supported constraint. 113 contracts. |
| `declared` | Outstanding proof obligation. 0 contracts. |

Only `kernel_verified` invariants may seed a proof (`uc_seed_contract_foundations/0` seeds exactly K66 and K112); a guard blocks marking tested or declared invariants as kernel-checked. A composition of merely tested kernels is a tested composition, never a verified one — the Picat model proves this directly: `verified_composition([k110, k111]) = false` even though a compatible chain exists with no interference, because both are merely tested; `verified_composition([k112]) = true`.

### 4.5 Symbolic lattice

The symbolic lattice is an **inductive evidence family** (`proofs/formal/lean/LatticeIssue.lean`): a claim's state is the pair of its specification state and its build state. The admissible states are:

- `VerifiedIssue`: specification met and build passed.
- `TrackedIssue`: specification open and any build state.
- `BotTrash`: specification met and build failed — a **contradiction**.

The contradictory pair (specification met, build failed) is **uninhabited**: no constructor produces it, and the classifier routes it to the empty type $\bot$. In Typed Racket (`lattice/lattice.rkt`, `classify-inductive`) the same routing is static: occurrence typing makes `VerifiedIssue` constructible only when `SpecMet` is paired with `BuildPassed`. In ATS2 (`lattice/lexlean-ats.dats`) the `dataprop VALID_ISSUE` has no constructor for $(1, 0)$, and `absurd_bot` is a proof function from the empty case.

A contradictory evidence classification is not a disproved mathematical proposition. The classification says: *this evidence cannot coexist* — a claim cannot be both specification-met and build-failed. A disproved proposition is different: it is a theorem whose negation has been proved (for example, ZM-10's original $N \geq 3f + 1$ bound, refuted in Lean with an explicit counterexample; ZM-01's unrestricted injectivity, refuted, with the positive-orthant version proved). The lattice routes contradictions to $\bot$; the proof kernels refute propositions with counterexamples. The two mechanisms are kept separate.

### 4.6 Tensor geometry

The tensor layer present in this revision is the **compiler manifest** (`lattice/compiler_manifest.rkt`) and the **ATS2 tensor layer** (`lattice/lexlean-ats.dats`, §5), checked by the **Lisp LCF kernel** (`lisp/uor_lcf_kernel.lisp`).

**Tensor-expression structures.** The manifest records 7 isolated tensor sources as `SourceModule` structs (hologram compiler/graph/ops/archive, uor-matmul core/codec E8/kernels/gemm, uor-r4 bott_fock, prismpm lean4-prod LCNF exporter), each with a bench command and a 6-bit invariant mask. A `TensorSig` is a typed signature $T : V_1 \otimes V_2 \to V_3$. A `CertifiedRewrite` is a rewrite whose invariant mask covers the required mask; a `RejectedRewrite` is one that loses an invariant and is routed to $\bot$.

**Contraction masks.** The 6-bit invariant mask $I(T)$ for a contraction $T : V_1 \otimes V_2 \to V_3$ is:

| Bit | Invariant |
|---|---|
| 0 | linearity |
| 1 | symmetry |
| 2 | rank-preserving |
| 3 | norm-preserving |
| 4 | group-equivariant |
| 5 | contraction-associative |

The manifest gate (`verify-contraction-rewrite`) is the inductive meet: the bitwise AND of the source and target invariant masks must cover the required mask. Measured: `uor-matmul-e8 -> uor-matmul-e8` is CERTIFIED with shared mask 33 (bits 0 and 5); `uor-matmul-e8 -> classical-sgemm` is REJECTED to $\bot$ with lost mask 32 (bit 5, contraction-associativity) — exactly the schedule-independent exactness that a floating-point approximation lacks.

**Exact contraction versus floating-point approximation.** Exact contraction is associative: $(A \otimes B) \otimes C = A \otimes (B \otimes C)$ as an identity over the integers, checked by the LCF kernel as the theorem `CONTRACTION-ASSOC` for `UOR-MATMUL-E8`. Floating-point contraction is not associative: rounding at each step makes the result depend on the contraction order, so a float implementation loses bit 5 and is rejected by the gate. The ATS2 layer proves the same property at the type level: the shared dimension is the same static index `k`, so a dimension mismatch (512 ≠ 1024) is rejected at compile time, and the kernel arithmetic is exact modulo $2^{64}$.

**Clifford identities and Bott periodicity.** These appear in this revision only as manifest records — documented claims about claimed sources (hologram, uor-matmul, uor-r4 `bott_fock.rs`, prismpm), kind (b) in the extraction taxonomy, never as extracted source or implemented algebra. No Clifford algebra and no Bott-periodic Fock space is implemented in the tree at this revision. The BOTT-GALOIS delivery (tensor core, Clifford, Fock, FCA, Picat, Prolog, Coq, Alloy, C11) is not integrated: its files are not present in the inspected revision. Do not treat the manifest rows as implementations.

---

---

## 5. K1–K124 kernel catalog

The computational substrate is 124 numbered kernels, all implemented in Janet except the three formal artifacts (K116, K117, K123). Each kernel carries a single-line mathematical invariant, recorded as a structured ISO Prolog contract in `proofs/grh-graph/uorw-contracts.pl` (115 contracts; the 9 excluded kernels carry none). Check counts are from the freeze seal (`audit/freeze-k1-k124.jdn`, 5,774 checks, 0 failures), re-sealed after the convergence work; the seal total includes the K111 test, which grew from 24 to 36 checks. Excluded and quarantined kernels are listed, not omitted.

### 5.1 Core (`janet/`)

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K1 | Lisp machine evaluator | Janet | S-expression evaluation over tagged words | `deterministic_evaluation` | `janet/lisp-machine.janet` | `janet/test.janet` (37) |
| K2 | Fibonacci φ-power / TRS exact arithmetic | Janet | φⁿ = F(n)φ + F(n−1) over Q(√5) | `phi_power_identity` | `janet/resonance.janet` | `janet/test.janet` (36) |
| K3 | Paragraph-aware text chunker with overlap | Janet | Overlap-carrying segmentation | `overlap_carry` | `janet/chunking.janet` | `janet/test.janet` (13) |
| K4 | Chunk overlap dedup / longest suffix-prefix join | Janet | Longest suffix-prefix overlap, once | `longest_suffix_prefix_overlap_once` | `janet/dedup.janet` | `janet/test.janet` (17) |
| K5 | SHA-1 deterministic UUID-v5-style IDs | Janet | SHA-1 name-based identifiers | `sha1_deterministic` | `janet/sha1.janet` | `janet/test.janet` (16) |
| K6 | SHA-256 digest helpers | Janet | SHA-256 digest (round-trip broken as written) | `sha256_deterministic` | `janet/sha256-digest.janet` | `janet/test.janet` (10) |
| K7 | Embedding invocation: mean-pool + L2-normalize | Janet | Mean-pool, unit-norm vectors | `unit_norm_vectors` | `janet/embedding.janet` | `janet/test.janet` (19) |
| K8 | ONNX MiniLM embedding, 384-dim | Janet | Fixed-dim mean-pooled embedding, hash-verified | `mean_pooled_fixed_dim_hash_verified` | `janet/onnx-embedding.janet` | `janet/test.janet` (13) |
| K9 | Cosine vector search, Qdrant | Janet | Cosine similarity identities | `cosine_similarity_identities` | `janet/qdrant-search.janet` | `janet/test.janet` (25) |

### 5.2 Arithmetic (`kernels/arithmetic/`)

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K39 | Gravity scoring | Janet | Gravity formula, threshold partition | `gravity_formula_threshold_partition` | `kernels/arithmetic/gravity-score.janet` | `kernels/arithmetic/test-gravity-score.janet` (35) |
| K40 | djb2 string hash | Janet | djb2, initial value 5381 | `djb2_deterministic_h0_5381` | `kernels/arithmetic/djb2.janet` | `kernels/arithmetic/test-djb2.janet` (16) |
| K41 | SHA-256 hash-chain seal + verify | Janet | Hash-chain seal, recompute verification | `chain_verifies_iff_seals_recompute` | `kernels/arithmetic/worm-seal.janet` | `kernels/arithmetic/test-worm-seal.janet` (37) |
| K47 | Ed25519 signing + SHA-256 watermark | Janet | Signature verification equation | `verify_mark_iff_signature_verifies` | `kernels/arithmetic/ed25519-watermark.janet` | `kernels/arithmetic/test-ed25519-watermark.janet` (48) |
| K49 | Prolog gravity classification + gating | Janet | Classification agreeing with K39 | `classify_agrees_with_k39` | `kernels/arithmetic/prolog-gravity.janet` | `kernels/arithmetic/test-prolog-gravity.janet` (65) |
| K64 | GitLab WORM chain | Janet | Chain verification, genesis linkage | `verify_chain_genesis_linkage` | `kernels/arithmetic/gitlab-worm-chain.janet` | `kernels/arithmetic/test-gitlab-worm-chain.janet` (31) |
| K88 | BLAKE3 hash (pure Janet) | Janet | BLAKE3, deterministic 32-byte output | `blake3_pure_deterministic_32_bytes` | `kernels/arithmetic/blake3.janet` | `kernels/arithmetic/test-blake3.janet` (26) |
| K89 | BLAKE3 verify (WASM wrapper) | Janet | Verification iff BLAKE3 match | `valid_iff_blake3_match` | `kernels/arithmetic/blake3-verify.janet` | `kernels/arithmetic/test-blake3-verify.janet` (11) |
| K90 | BLAKE3 verify (NASM stub) | Janet | Stub model of the always-pass verifier | `verify_stub_real_verification` | `kernels/arithmetic/blake3-verify-stub.janet` | `kernels/arithmetic/test-blake3-verify-stub.janet` (13) |
| K91 | BLAKE3 verify (NASM production) | Janet | Verification with early exit | `valid_iff_blake3_match_early_exit` | `kernels/arithmetic/blake3-verify-prod.janet` | `kernels/arithmetic/test-blake3-verify-prod.janet` (14) |
| K92 | Ed25519 verify (pure Janet) | Janet | RFC 8032 verification equation | `rfc8032_verification_equation` | `kernels/arithmetic/ed25519-verify.janet` | `kernels/arithmetic/test-ed25519-verify.janet` (21) |
| K93 | Ed25519 verify (NASM stub) | Janet | Stub model of the always-pass verifier | `verify_stub_real_verification` | `kernels/arithmetic/ed25519-verify-stub.janet` | `kernels/arithmetic/test-ed25519-verify-stub.janet` (13) |
| K94 | Ed25519 verify (NASM production) | Janet | RFC 8032 verification, immutable input | `rfc8032_verification_immutable_input` | `kernels/arithmetic/ed25519-verify-prod.janet` | `kernels/arithmetic/test-ed25519-verify-prod.janet` (14) |
| K95 | Mutation validation gate (8-point, WASM) | Janet | 8-gate validation | `valid_iff_8_gates` | `kernels/arithmetic/validate-mutation.janet` | `kernels/arithmetic/test-validate-mutation.janet` (20) |
| K98 | Proof certificate validation (WASM) | Janet | Certificate valid iff 157 bytes and gates pass | `cert_valid_iff_157_bytes_gates` | `kernels/arithmetic/proof-cert-wasm.janet` | `kernels/arithmetic/test-proof-cert-wasm.janet` (28) |
| K99 | EmojiScript parse + compile to IR | Janet | SSA ids sequential, stack top | `ssa_ids_sequential_stack_top` | `kernels/arithmetic/emojiscript-ir.janet` | `kernels/arithmetic/test-emojiscript-ir.janet` (29) |
| K100 | EmojiScript native codegen | Janet | — (stub; original returns empty placeholders) | — (excluded-stub) | `kernels/arithmetic/emojiscript-codegen.janet` | `kernels/arithmetic/test-emojiscript-codegen.janet` (15) |
| K101 | WASM module initialization | Janet | Module initialization | — (plumbing, no invariant) | `kernels/arithmetic/init-wasm.janet` | `kernels/arithmetic/test-init-wasm.janet` (6) |
| K102 | Node.js binding wrappers | Janet | Binding wrappers | — (plumbing, no invariant) | `kernels/arithmetic/binding-wrappers.janet` | `kernels/arithmetic/test-binding-wrappers.janet` (32) |
| K110 | Partition-number ASP recurrence (Euler pentagonal) | Janet | Euler pentagonal recurrence | `partition_euler_recurrence` | `kernels/arithmetic/partition-numbers.janet` | `kernels/arithmetic/test-partition-numbers.janet` (29) |
| K122 | ONNX embedding bridge | Janet | L2-normalized cosine dot product | `l2_normalized_cosine_dot` | `kernels/arithmetic/onnx-bridge.janet` | `kernels/arithmetic/test-onnx-bridge.janet` (55) |

### 5.3 Symbolic evaluation (`kernels/symbolic/`)

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K16 | S-expression reader | Janet | Structure-preserving parse | `structure_preserving_parse` | `kernels/symbolic/sexp-reader.janet` | `kernels/symbolic/test-sexp-reader.janet` (33) |
| K18 | EmojiScript lexer | Janet | Deterministic arity-exact lexing | `deterministic_arity_exact_lexing` | `kernels/symbolic/emojiscript-lexer.janet` | `kernels/symbolic/test-emojiscript-lexer.janet` (40) |
| K19 | EmojiScript stack VM | Janet | Balanced stack, return halts | `balanced_stack_ret_halts` | `kernels/symbolic/emojiscript-vm.janet` | `kernels/symbolic/test-emojiscript-vm.janet` (50) |
| K20 | Capability downgrade shift | Janet | Monotone non-negative downgrade | `monotone_nonnegative_downgrade` | `kernels/symbolic/capability-downgrade.janet` | `kernels/symbolic/test-capability-downgrade.janet` (15) |
| K42 | Forth stack VM | Janet | Balanced stack, underflow errors | `balanced_stack_underflow_errors` | `kernels/symbolic/forth-vm.janet` | `kernels/symbolic/test-forth-vm.janet` (63) |
| K43 | S-expression parsing | Janet | Structure-preserving parse | `structure_preserving_parse` | `kernels/symbolic/deed-sexp.janet` | `kernels/symbolic/test-deed-sexp.janet` (45) |
| K46 | EmojiScript stack VM (orchestrator) | Janet | Balanced stack, floor division | `balanced_stack_floor_division` | `kernels/symbolic/emojiscript-vm-orch.janet` | `kernels/symbolic/test-emojiscript-vm-orch.janet` (56) |
| K51 | Lisp tree-walking evaluator (Rust machine) | Janet | Lexical scoping, deterministic evaluation | `lexical_scoping_deterministic_eval` | `kernels/symbolic/lisp-machine-rs.janet` | `kernels/symbolic/test-lisp-machine-rs.janet` (107) |
| K52 | Lisp s-expression parser, live `parse_and_alloc` path | Janet | Proper heap cons chain | `proper_heap_cons_chain` | `kernels/symbolic/lisp-parser-rs.janet` | `kernels/symbolic/test-lisp-parser-rs.janet` (59) |
| K54 | Lisp environment store + word/symbol model | Janet | Lexical scoping, interning bijection | `lexical_scoping_interning_bijection` | `kernels/symbolic/lisp-word.janet` | `kernels/symbolic/test-lisp-word.janet` (49) |
| K58 | HolyC mini-interpreter | Janet | Sequential deterministic execution | `sequential_deterministic_execution` | `kernels/symbolic/holyc-interp.janet` | `kernels/symbolic/test-holyc-interp.janet` (42) |
| K59 | miniKanren relational evaluator evalo + unify | Janet | Relational semantics (no occurs check) | `evalo_relational_semantics` | `kernels/symbolic/minikanren.janet` | `kernels/symbolic/test-minikanren.janet` (76) |
| K60 | Relational tag pipeline + EmojiScript stack VM | Janet | Hash-chained five-phase pipeline | `hash_chained_five_phase_pipeline` | `kernels/symbolic/relational-pipeline.janet` | `kernels/symbolic/test-relational-pipeline.janet` (143) |
| K61 | Tree-invert synthesis demo | Janet | Inversion involution | `inversion_involution` | `kernels/symbolic/tree-invert.janet` | `kernels/symbolic/test-tree-invert.janet` (41) |
| K66 | JS Lisp evaluator | Janet | Reference integrity of evaluation | `reference_integrity_of_evaluation` | `kernels/symbolic/lisp-bridge-js.janet` | `kernels/symbolic/test-lisp-bridge-js.janet` (94) |
| K67 | Lisp REPL | Janet | History exactly successful evaluations | `history_exactly_successful_evaluations` | `kernels/symbolic/lisp-repl.janet` | `kernels/symbolic/test-lisp-repl.janet` (25) |
| K81 | LispMachine composition | Janet | Checkpoint/restore identity (Lisp core only) | `checkpoint_restore_identity` | `kernels/symbolic/lisp-machine-compose.janet` | `kernels/symbolic/test-lisp-machine-compose.janet` (44) |
| K103 | SGML grove parser | Janet | Grove–S-expression round trip | `grove_sexpr_round_trip` | `kernels/symbolic/sgml-grove.janet` | `kernels/symbolic/test-sgml-grove.janet` (39) |
| K104 | miniKanren unification core | Janet | Sound unification with occurs check | `sound_unification_occurs_check` | `kernels/symbolic/minikanren-unify.janet` | `kernels/symbolic/test-minikanren-unify.janet` (51) |
| K112 | Lisp machine step dispatch + run loop | Janet | Deterministic total step function | `deterministic_total_step_function` | `kernels/symbolic/lisp-step-dispatch.janet` | `kernels/symbolic/test-lisp-step-dispatch.janet` (117) |
| K121 | SoulVM / sovereign-runtime evaluator | Janet | Deterministic evaluation, car/cdr | `deterministic_eval_car_cdr` | `kernels/symbolic/soulvm-evaluator.janet` | `kernels/symbolic/test-soulvm-evaluator.janet` (142) |

K66 and K112 are the only `kernel_verified` contracts in the substrate. K66's proof is `proof(ref_001, resolve_cons_other, UORWMachine.lean, resolve_cons_other.jdn)`; K112's is `proof(det_001, step_deterministic, UORWMachine.lean, step_deterministic.jdn)`. All other contracts are `tested`.

### 5.4 Memory and state (`kernels/memory/`)

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K21 | Deterministic world serializer | Janet | Deterministic dump | `deterministic_dump` | `kernels/memory/world-serializer.janet` | `kernels/memory/test-world-serializer.janet` (44) |
| K22 | Defensive restore, 5 stages | Janet | Round-trip restore of dump | `roundtrip_restore_dump` | `kernels/memory/world-restore.janet` | `kernels/memory/test-world-restore.janet` (31) |
| K23 | Explicit machine state + stack ops | Janet | LIFO stacks | `lifo_stacks` | `kernels/memory/explicit-state.janet` | `kernels/memory/test-explicit-state.janet` (29) |
| K24 | Mutation journal gate | Janet | Append-only journal, increasing ids | `append_only_journal_increasing_ids` | `kernels/memory/mutation-journal.janet` | `kernels/memory/test-mutation-journal.janet` (26) |
| K25 | Opcode whitelist patch validation | Janet | Patch applies iff whitelisted | `patch_applies_iff_whitelisted` | `kernels/memory/patch-validator.janet` | `kernels/memory/test-patch-validator.janet` (21) |
| K26 | Deterministic replay + rollback | Janet | Replay reproduces exact state | `replay_reproduces_exact_state` | `kernels/memory/replay.janet` | `kernels/memory/test-replay.janet` (16) |
| K27 | NASM mutation gate + Blake3/Ed25519 | Janet | Gate passes iff 8 checks | `gate_passes_iff_8_checks` | `kernels/memory/native-mutation-gate.janet` | `kernels/memory/test-native-mutation-gate.janet` (48) |
| K28 | WASM crypto bridge | Janet | Compiled iff certificate, BLAKE3, Ed25519 | `compiled_iff_cert_blake3_ed25519` | `kernels/memory/wasm-crypto-bridge.janet` | `kernels/memory/test-wasm-crypto-bridge.janet` (30) |
| K53 | Lisp agent heap, mark-and-sweep | Janet | Sweep frees unmarked only | `sweep_frees_unmarked_only` | `kernels/memory/lisp-heap.janet` | `kernels/memory/test-lisp-heap.janet` (40) |
| K55 | World dump / vault / checkpoint chain | Janet | Seal chain links | `seal_chain_links` | `kernels/memory/world-dump.janet` | `kernels/memory/test-world-dump.janet` (42) |
| K56 | FORGE collision registry | Janet | Record seal, SHA-256 preimage | `record_seal_sha256_preimage` | `kernels/memory/forge-registry.janet` | `kernels/memory/test-forge-registry.janet` (27) |
| K57 | FORGE generation engine | Janet | One generation per request | `one_generation_per_request` | `kernels/memory/forge-engine.janet` | `kernels/memory/test-forge-engine.janet` (78) |
| K73 | Machine-client handshake / seal chain | Janet | Chain seal, deterministic order | `chain_seal_deterministic_order` | `kernels/memory/machine-handshake.janet` | `kernels/memory/test-machine-handshake.janet` (30) |
| K82 | Buddy allocator | Janet | Disjoint aligned buddies coalesce | `disjoint_aligned_buddies_coalesce` | `kernels/memory/buddy-alloc.janet` | `kernels/memory/test-buddy-alloc.janet` (46) |
| K86 | Immix GC heap | Janet | Collection reclaims unmarked only | `collection_reclaims_unmarked_only` | `kernels/memory/immix-gc.janet` | `kernels/memory/test-immix-gc.janet` (33) |
| K87 | Silverback capability system | Janet | Rights never amplify | `rights_never_amplify` | `kernels/memory/capability-system.janet` | `kernels/memory/test-capability-system.janet` (51) |
| K96 | Mutation validation gate (NASM, 8-point) | Janet | Pass iff checks 1, 2, 3, 8 | `pass_iff_checks_1_2_3_8` | `kernels/memory/mutation-validate-gate.janet` | `kernels/memory/test-mutation-validate-gate.janet` (18) |
| K97 | Generation monotonicity helper | Janet | True iff after greater than before, signed | `true_iff_after_gt_before_signed` | `kernels/memory/generation-monotonic.janet` | `kernels/memory/test-generation-monotonic.janet` (10) |
| K113 | Mutation gate + journal + rollback/replay | Janet | Accepted advances by 1, rejected unchanged | `accepted_advances_1_rejected_unchanged` | `kernels/memory/mutation-gate-journal.janet` | `kernels/memory/test-mutation-gate-journal.janet` (107) |
| K114 | World construction, validation, allocation | Janet | Fresh ids increasing, get returns stored | `fresh_ids_increasing_get_returns_stored` | `kernels/memory/world-construction.janet` | `kernels/memory/test-world-construction.janet` (92) |
| K115 | Canonical dump encoding + defensive restore | Janet | Decode–encode identity, restore reproduces | `decode_encode_identity_restore_reproduces` | `kernels/memory/dump-restore.janet` | `kernels/memory/test-dump-restore.janet` (161) |

### 5.5 Constraints and proofs (`kernels/constraints/`)

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K29 | Proof-cert validation + bitmask + cost model | Janet | Accepts only when verified | `validate_proof_cert_accepts_only_when_verified` | `kernels/constraints/proof-cert.janet` | `kernels/constraints/test-proof-cert.janet` (54) |
| K30 | JIT ledger: hashing, signing, 8-gate append, JSONL, stats | Janet | Append increments generation by 1 | `append_increments_generation_by_1` | `kernels/constraints/jit-ledger.janet` | `kernels/constraints/test-jit-ledger.janet` (95) |
| K31 | LTMS conflict resolution | Janet | Highest priority, then confidence | `highest_priority_then_confidence` | `kernels/constraints/ltms-conflict.janet` | `kernels/constraints/test-ltms-conflict.janet` (25) |
| K32 | LTMS exponential confidence decay | Janet | Exponential confidence decay | `confidence_decay_exp` | `kernels/constraints/ltms-decay.janet` | `kernels/constraints/test-ltms-decay.janet` (27) |
| K33 | LTMS subsumption transitive closure | Janet | Transitive closure of ancestors | `transitive_closure_ancestors` | `kernels/constraints/ltms-subsumption.janet` | `kernels/constraints/test-ltms-subsumption.janet` (27) |
| K34 | LTMS rule-limit guard + complexity | Janet | Maximum 80 rules | `max_80_rules` | `kernels/constraints/ltms-rule-limit.janet` | `kernels/constraints/test-ltms-rule-limit.janet` (41) |
| K76 | Bifrost policy decision | Janet | Decide valid, event agree | `decide_valid_event_agree` | `kernels/constraints/bifrost-policy.janet` | `kernels/constraints/test-bifrost-policy.janet` (89) |
| K77 | Bifrost audit chain: CID / seal / DAG / WORM / verify | Janet | Event CID SHA-256, sealed, never overwritten | `event_cid_sha256_sealed_never_overwritten` | `kernels/constraints/bifrost-audit.janet` | `kernels/constraints/test-bifrost-audit.janet` (86) |
| K78 | JIT compile policy: opt level + gas budget | Janet | Valid only if sealed, permitted, gas | `jit_valid_only_if_sealed_permitted_gas` | `kernels/constraints/jit-compile-policy.janet` | `kernels/constraints/test-jit-compile-policy.janet` (43) |
| K118 | Lean proof-certificate codec (157-byte) | Janet | Deserialize–serialize identity | `deserialize_serialize_identity` | `kernels/constraints/proof-cert-codec.janet` | `kernels/constraints/test-proof-cert-codec.janet` (114) |
| K119 | PL/I primitive-type validators + invariant checkers | Janet | Object ids 1 to max, generations increasing | `object_ids_1_to_max_generations_increasing` | `kernels/constraints/pli-validators.janet` | `kernels/constraints/test-pli-validators.janet` (172) |

### 5.6 Runtime (`kernels/runtime/`)

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K10 | Token-bucket rate limiter | Janet | Tokens bounded 0 to capacity | `tokens_bounded_0_to_capacity` | `kernels/runtime/rate-limiter.janet` | `kernels/runtime/test-rate-limiter.janet` (21) |
| K11 | Search dedup + rank + snippet truncate | Janet | Dedup by doc id, sorted descending | `dedup_by_doc_id_sorted_desc` | `kernels/runtime/search-dedup.janet` | `kernels/runtime/test-search-dedup.janet` (20) |
| K13 | Analytics aggregation | Janet | Docs by date, sum matches | `docs_by_date_sum_matches` | `kernels/runtime/analytics.janet` | `kernels/runtime/test-analytics.janet` (15) |
| K15 | SSE broadcast + polling | Janet | One identical frame per live client | `one_identical_frame_per_live_client` | `kernels/runtime/sse.janet` | `kernels/runtime/test-sse.janet` (29) |
| K35 | REPL command dispatch + history | Janet | History exactly parsed commands | `history_exactly_parsed_commands` | `kernels/runtime/repl-dispatch.janet` | `kernels/runtime/test-repl-dispatch.janet` (48) |
| K36 | MCP tool dispatch + zod validation | Janet | Handler only on validated params | `handler_only_on_validated_params` | `kernels/runtime/mcp-dispatch.janet` | `kernels/runtime/test-mcp-dispatch.janet` (50) |
| K37 | UUID v4 generation | Janet | RFC 4122 v4 shape | `rfc4122_v4_shape` | `kernels/runtime/uuid-gen.janet` | `kernels/runtime/test-uuid-gen.janet` (24) |
| K38 | Emoji benchmark timing | Janet | Timing arithmetic exact | `timing_arithmetic_exact` | `kernels/runtime/emoji-bench.janet` | `kernels/runtime/test-emoji-bench.janet` (24) |
| K45 | WebSocket frame codec | Janet | Round-trip identity, exact consumption | `roundtrip_identity_exact_consumption` | `kernels/runtime/websocket-codec.janet` | `kernels/runtime/test-websocket-codec.janet` (46) |
| K48 | ICP state-drift detection | Janet | Drift iff hash mismatch | `drift_iff_hash_mismatch` | `kernels/runtime/icp-drift.janet` | `kernels/runtime/test-icp-drift.janet` (25) |
| K50 | Repository metric aggregation | Janet | Totals equal sum, ranking deterministic | `totals_equal_sum_ranking_deterministic` | `kernels/runtime/repo-metrics.janet` | `kernels/runtime/test-repo-metrics.janet` (43) |
| K63 | JIT HTTP gateway | Janet | Verify never valid (gateway rejects unverified) | `verify_never_valid` | `kernels/runtime/jit-gateway.janet` | `kernels/runtime/test-jit-gateway.janet` (18) |
| K65 | GitLab webhook → ROBOB → Abzu → GitLab API | Janet | Token equality exact | `token_equality_exact` | `kernels/runtime/gitlab-webhook.janet` | `kernels/runtime/test-gitlab-webhook.janet` (68) |
| K74 | Semantic passes router | Janet | Fixed pass order, allowed iff no violations | `fixed_pass_order_allowed_iff_no_violations` | `kernels/runtime/semantic-passes.janet` | `kernels/runtime/test-semantic-passes.janet` (34) |
| K79 | Context hydrator | Janet | Get returns last hydrated, age non-negative | `get_returns_last_hydrated_age_nonneg` | `kernels/runtime/context-hydrator.janet` | `kernels/runtime/test-context-hydrator.janet` (27) |
| K80 | Dialect compilers: EmojiScript / PoetCode / Scratch → SoulFunc | Janet | Sigil maps one-to-one in order | `sigil_maps_one_to_one_in_order` | `kernels/runtime/dialect-compilers.janet` | `kernels/runtime/test-dialect-compilers.janet` (78) |
| K83 | Soul agent + bus | Janet | Shutdown irreversible, broadcast one per soul | `shutdown_irreversible_broadcast_one_per_soul` | `kernels/runtime/soul-agent.janet` | `kernels/runtime/test-soul-agent.janet` (34) |
| K84 | Soul narrator | Janet | Total deterministic on seven kinds | `total_deterministic_on_seven_kinds` | `kernels/runtime/soul-narrator.janet` | `kernels/runtime/test-soul-narrator.janet` (19) |
| K85 | SoulVM runtime + Cranelift JIT + bridge + genesis | Janet | Rights subset, gas 10 per instruction | `rights_subset_gas_10_per_instruction` | `kernels/runtime/soulvm-runtime.janet` | `kernels/runtime/test-soulvm-runtime.janet` (70) |
| K124 | Remaining runtime kernels | Janet | BLAKE3 verify valid iff match | `blake3_verify_valid_iff_match` | `kernels/runtime/remaining-runtime.janet` | `kernels/runtime/test-remaining-runtime.janet` (135) |

### 5.7 Transforms (`kernels/transforms/`)

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K12 | Tag frequency aggregation + set merge/remove | Janet | Merge tags distinct, first occurrence | `merge_tags_distinct_first_occurrence` | `kernels/transforms/tags.janet` | `kernels/transforms/test-tags.janet` (22) |
| K14 | Hiccup HTML renderer + escaping | Janet | Escape `&` first, void no close | `escape_amp_first_void_no_close` | `kernels/transforms/hiccup.janet` | `kernels/transforms/test-hiccup.janet` (28) |
| K17 | Form→knowledge compiler | Janet | Compile maps form structurally | `compile_maps_form_structurally` | `kernels/transforms/form-compiler.janet` | `kernels/transforms/test-form-compiler.janet` (19) |
| K71 | Tag refinement + self-correction | Janet | Self-correct valid only when resolved | `self_correct_valid_only_when_resolved` | `kernels/transforms/tag-refinement.janet` | `kernels/transforms/test-tag-refinement.janet` (93) |
| K75 | Claim guard / SGML + hedge check | Janet | Verified only when SGML complete | `verified_only_when_sgml_complete` | `kernels/transforms/claimguard.janet` | `kernels/transforms/test-claimguard.janet` (33) |
| K105 | DSSSL synthesis kernel | Janet | First candidate binding to target | `first_candidate_binding_to_target` | `kernels/transforms/dsssl-synthesis.janet` | `kernels/transforms/test-dsssl-synthesis.janet` (39) |
| K106 | DSSSL rule evaluator | Janet | Evaluation rule preserves context | `eval_rule_preserves_context` | `kernels/transforms/dsssl-rules.janet` | `kernels/transforms/test-dsssl-rules.janet` (31) |
| K107 | Append synthesis + pseudo-Z3 validation | Janet | Append laws satisfied iff all examples | `append_laws_sat_iff_all_examples` | `kernels/transforms/append-synthesis.janet` | `kernels/transforms/test-append-synthesis.janet` (39) |
| K120 | Clojure → EmojiScript compiler | Janet | Labels resolved, link replaces indices | `labels_resolved_link_replaces_indices` | `kernels/transforms/clojure-emojiscript.janet` | `kernels/transforms/test-clojure-emojiscript.janet` (84) |

### 5.8 Algebra and lowering

| ID | Kernel | Language | Mathematical operation | Invariant | Source | Test evidence |
|---|---|---|---|---|---|---|
| K44 | Deed validation V1–V8 | Janet | Valid iff V1–V8 pass | `valid_iff_v1_v8_pass` | `kernels/algebra/deed-validation.janet` | `kernels/algebra/test-deed-validation.janet` (63) |
| K62 | TRS / φ orchestrator arithmetic | Janet | TRS sum, φ conjugate norm | `trs_sum_phi_conjugate_norm` | `kernels/algebra/trs-ruby.janet` | `kernels/algebra/test-trs-ruby.janet` (88) |
| K72 | LiquidHaskell relational spec | Janet | Synthesize returns input only when well-formed | `synthesize_returns_input_only_when_wellformed` | `kernels/algebra/liquid-haskell.janet` | `kernels/algebra/test-liquid-haskell.janet` (70) |
| K108 | Receipt signing + Lean certificate generation | Janet | Receipt hash, timestamp excluded | `receipt_hash_timestamp_excluded` | `kernels/lowering/receipt-signing.janet` | `kernels/lowering/test-receipt-signing.janet` (33) |
| K109 | Receipt verification | Janet | All true iff five checks | `all_true_iff_five_checks` | `kernels/lowering/receipt-verification.janet` | `kernels/lowering/test-receipt-verification.janet` (15) |
| K111 | Lean proof synthesizer (ASP trace → Lean 4 sketch) | Janet | No sorry, standard axioms only | `no_sorry_standard_axioms_only` | `kernels/lowering/lean-synthesizer.janet` | `kernels/lowering/test-lean-synthesizer.janet` (36) |

### 5.9 Excluded and keep-intact

| ID | Classification | Detail |
|---|---|---|
| K68, K69, K70 | Excluded | Injected worm runtime. Inventoried, never translated, never executed. Quarantined on branch `preserved/original-bridge`; excluded from the active runtime. No source in the active tree. |
| K100 | Excluded-stub | EmojiScript native codegen. The original returns empty placeholder vectors. Kept as a stub; not a verified code generator. |
| K116, K117, K123 | Keep-intact | Lean / Coq formal artifacts. Kept intact per directive; Janet does not replace them. No Janet module, no Janet test. |
| K64 vs K41 | Undecided | Seal-chain consolidation (K64 GitLab WORM chain vs K41 SHA-256 hash-chain seal) needs an equivalence decision. Both verified independently; do not consolidate without evidence. |

### 5.10 How kernels compose

Representative kernels compose into complete computations through the contract gate. A proof certificate flows through K29 (validation) → K118 (157-byte codec) → K108 (signing) → K109 (verification): each step's postcondition implies the next step's precondition, and the chain is checked by `uc_composition_correct/1` in `proofs/grh-graph/uorw-compose.pl`. A Lisp program flows through K52 (parse) → K51 (evaluate) → K112 (step dispatch) → K81 (composition): K112's `deterministic_total_step_function` is one of the two kernel-verified contracts, so a composition rooted at K112 can seed a proof. A partition-number derivation flows through K110 (Euler recurrence) → K111 (Lean sketch): K111 refuses `:declared` sources and emits `partition_num_refines_euler`, citing the proved `partition_num_eq_partSum`, never the K110 contract as proved. The composition engine verifies `[k110, k111]` as a correct (tested) composition and correctly rejects the reversed `[k111, k110]` and the incompatible `[k88, k89, k124]`.

---

## 6. ZETA-MIRROR candidate catalog

The ontology (`zeta-mirror.owl`) carries 1,494 RDF triples, 136 individuals, and 16 candidates. Its dependency graph has 13 strongly connected components and the condensed DAG topological order $[0, 1, 3, 4, 5, 7, 8, 9, 10, 11, 12, 2, 6]$. Three dependency cycles are recorded: ZM-01↔ZM-06, ZM-03↔ZM-08, ZM-05↔ZM-09. The historical oracle verdicts are ADMIT 10, REJECT 3, UNRESOLVED 3. The table distinguishes those verdicts from the independently established results in the last two columns: a historical ADMIT is a claim, not a proof, and a historical REJECT is a claim, not a refutation. Current evidence is what the proof kernels have established.

| Candidate | Mathematical domain | Proposition | Computed result | Historical verdict | Current evidence | Proof source |
|---|---|---|---|---|---|---|
| ZM-01 | Information geometry / Quantum mechanics | Fisher–Rao metric $ds^2_{FR}(p) = \sum_i (dp_i)^2/p_i = 4\,ds^2_{S^{n-1}}(x)$ | F = 0.96896 (top fitness); unrestricted injectivity false | ADMIT | Positive-orthant injectivity proved; unrestricted injectivity refuted (`zm01_notInjective`, no axioms) | `proofs/formal/lean/ZMCandidates.lean` (`zm01_positiveInjective`, `zm01_notInjective`), receipt |
| ZM-02 | Number theory / Semiconductor architecture | CRT: $\mathbb{Z}/M\mathbb{Z} \cong \prod \mathbb{Z}/m_i\mathbb{Z}$ for coprime $m_i$ | M = 948,892,238,557; (a+b) mod M = 1,111,111,110; inverses 353, 806, 379, 435 | ADMIT | **Kernel-verified** (Lean + Coq + Isabelle) | `proofs/formal/lean/ProofCertificateFixed.lean` (`zm02_reconstruction`, no axioms); `proofs/formal/coq/KernelCheckNew.v` (7 theorems, 7 receipts); `isabelle/UORW_Oracle.thy` (ORACLE-001/002) |
| ZM-03 | Spectral graph theory / Statistical mechanics | Mixing time $t_{mix}(\epsilon) \leq \frac{1}{1-\lambda_2(P)} \ln\frac{1}{\epsilon\,\pi_{min}}$ | Spectral bound evaluated; no kernel proof | ADMIT | Unverified (needs Real/measure/graph theory) | — |
| ZM-04 | Category theory / Functional programming | Kleisli composition associative: $(f \mathbin{>\!\!=>} g) \mathbin{>\!\!=>} h = f \mathbin{>\!\!=>} (g \mathbin{>\!\!=>} h)$ | Composition evaluated | ADMIT | Unverified; supporting lemma `comp_assoc_supporting` only | — |
| ZM-05 | Tensor algebra / Emergent computational systems | Von Neumann entropy $S_{vN}(\rho_A) \leq \ln(\chi_{bond})$ for rank-$\chi$ MPS | Entropy bound evaluated | ADMIT | Unverified (needs Real/measure/graph theory) | — |
| ZM-06 | Aerospace engineering / Information geometry | SLERP interpolation on the sphere | SLERP evaluated; F = 0.961564 | ADMIT | Unverified (needs Real/measure/graph theory) | — |
| ZM-07 | Computational physics / Formal verification | Symplectic shear $\det(D\Phi_{dt}) = 1$; energy error $O(dt^2)$ | Shear determinants = 1 | ADMIT | Shear product proved; $O(dt^2)$ energy error unverified | `proofs/formal/lean/ZMCandidates.lean` (`zm07_shear_product`), receipt |
| ZM-08 | Cryptography / Spectral graph theory | Ramanujan bound $\|\lambda_i(A)\| \leq 2\sqrt{d-1}$ | Eigenvalue bound evaluated | ADMIT | Unverified (needs Real/measure/graph theory) | — |
| ZM-09 | Civilian tactical logistics / Spectral graph theory | Max-flow min-cut | Flow/cut equality evaluated | ADMIT | Unverified (needs Real/measure/graph theory) | — |
| ZM-10 | Formal verification / Distributed intelligence | Quorum intersection $N \geq 3f+1 \Rightarrow \|Q_1 \cap Q_2\| \geq f+1$ | Corrected quorum: N = 3f+1 | ADMIT | Corrected version proved; original $N \geq 3f+1$ refuted with explicit counterexample | `proofs/formal/lean/ZMCandidates.lean` (`zm10_corrected`, `zm10_counterexample`, `zm10_original_false`), receipt |
| ZM-11 | Number theory / Proof-of-work optimization | $\Pr[\mathrm{SHA256}(\gamma_k \mathbin{\Vert} \mathrm{nonce}) < T] \neq T/2^{256}$ | Count proved | REJECT | Count proved (`zm11_count`) | `proofs/formal/lean/ZMCandidates.lean` (`zm11_count`), receipt |
| ZM-12 | Quantum mechanics / Authorized cryptocurrency mining | $T_{quantum} = O(\log N)$ for unstructured search | $\log_2/\sqrt{\ }$ separation proved | REJECT | Separation proved; full BBBV unverified | `proofs/formal/lean/ZMCandidates.lean` (`zm12_separation`, no axioms), receipt |
| ZM-13 | Mathematical puzzles / Tensor algebra | $\mathrm{rank}(T) = \max\,\mathrm{slice\_rank}(T)$ for all 3-tensors | Strassen slice-rank 4 vs rank 7 | REJECT | Conditional refutation proved | `proofs/formal/lean/ZMCandidates.lean` (`zm13_refutation`), receipt |
| ZM-14 | Number theory / Quantum mechanics | Hilbert–Pólya: $\mathrm{Spec}(H_\zeta) = \{\gamma_k : \zeta(\tfrac12 + i\gamma_k) = 0\}$, $H_\zeta = H_\zeta^*$ | No operator manufactured | UNRESOLVED | **Unresolved.** No theorem claimed; no imported RH theorem asserted to prove its existence | — |
| ZM-15 | Cryptography / Formal verification | $(P \neq NP) \Rightarrow \exists$ one-way function $f$ | Contrapositive proved | UNRESOLVED | Contrapositive proved (`zm15_contrapositive`, no axioms); claimed direction $P \neq NP \Rightarrow$ OWF unresolved | `proofs/formal/lean/ZMCandidates.lean` (`zm15_contrapositive`), receipt |
| ZM-16 | Emergent computational systems / Distributed intelligence | Exists $p_c(G)$ separating consensus vs fragmentation under adversarial drift | Threshold not established | UNRESOLVED | **Unresolved.** No theorem claimed | — |

Unresolved hypotheses remain unresolved. ZM-14 (Hilbert–Pólya) and ZM-16 have no theorem claimed for them anywhere in the repository, and the system does not present the Riemann hypothesis as solved. ZM-15's claimed direction (P≠NP implies a one-way function) is unresolved; only its contrapositive is proved. The composition engine treats ZM-14 as the prime synthesis target and ZM-11/12/13 as refuted, never as premises.

---

## 7. The imported GRH mathematical corpus

The imported corpus is `proofs/grh-compact/`, 807 Lean source files, pinned at upstream revision `72fead102f663d5c7a407964a13dc0cf9d977207`, preserved as-is under its original Apache 2.0 license. It is an import, not a proof: the corpus pins Lean v4.35.0 (not installed) and Mathlib revision `56a00585` (not fetched), and building it needs roughly 24 GB of RAM against a host with about 7 GB. It is **unverified by kernel** in this repository. What the system does with it is index it.

**Declaration indexing.** `kernels/data/grh-theorem-data.janet` (14,021,132 bytes) holds 10,957 declaration records. The name-keyed graph has 10,933 unique declaration identifiers (10,957 records collapse to 10,933 unique theorem IDs; 24 duplicate names, whose distinct declaration locations are preserved). Declaration kinds: lemma 7,088; definition 2,131; theorem 14; abbrev 779; instance 694; class 86; structure 162; inductive 3. Proof styles: term 6,926; tactic 3,768; none 263. Axiom mentions across the corpus: `Quot.sound` 5, `propext` 1, `Classical.choice` 0, `sorry` 0.

**Dependency extraction.** `proofs/grh-graph/gen-graph.janet` extracts 70,573 dependency edges (70,563 non-self `depends_on` edges plus 9 self-references), with 157,817 unresolved references. This is **source-level** dependency extraction: it reads the names a declaration's source text references. It is not elaborated proof-kernel dependency: the kernel's elaborated dependency graph (which declarations a proof term actually depends on after elaboration) is a different object, and it is not computed here. The distinction is recorded in `proofs/grh-graph/REPORT.md` and matters for any claim about what a theorem depends on.

**Graph representation and retrieval.** The graph is stored as ISO Prolog facts (`proofs/grh-graph/theorem-graph.pl`, 9,793,615 bytes, loads under SWI-Prolog exit 0), a DOT file (`proofs/grh-graph/theorem-graph.dot`, 7,344,591 bytes), and a subgraph (`proofs/grh-graph/theorem-graph-subgraph.dot`, 82 nodes). Per-seed closures from the GRH seeds are [8596, 8597, 8594, 8596, 8598]; their union is 8,603. Dependency depth: maximum 20, mean 10.716. Tarjan SCCs: 9,214, of which 2 are nontrivial; the largest SCC has 1,738 nodes (the GRH core). The seed `Main.riemannHypothesis` depends on `New.Main.New.grh` and `New.Main.New.zeta_zeros_on_line`; the name `RiemannHypothesis` is not defined in the corpus and correctly stays unresolved.

**Theorem-constrained reduction.** The unconstrained corpus (10,957 declarations) reduces to 6,858 survivors under the theorem constraint (branching 6.4429 → 5.0357). Interlocked with the ZETA-MIRROR oracle (10,973 combined), the reduction is 6,868 survivors, 3 open, 4,102 pruned. This is a measurable reduction in the search space, not a proof of anything about the Riemann hypothesis. The honest statement, recorded in `proofs/grh-graph/REPORT.md`: actual mathematical relationships, traversal, measurable reduction, and 7 kernel-verified arithmetic identities — but no new formally proved theorem about Hilbert–Pólya, spectral correspondence, or trace identities. Those candidates carry hypotheses, references, unresolved obligations, numerical evidence, and centrality ranks only.

**Attribution and licensing.** The corpus is an imported mathematical corpus, preserved as-is. Its upstream license is Apache 2.0. It is distinct from the repository's own AGPL-3.0-only code: the GRH corpus files carry their original Apache 2.0 attribution and are exempt from the AGPL header gate. Imported mathematical statements are not independently kernel-checked proofs; the only kernel-checked results about the corpus are the 7 arithmetic identities and the declaration-index checks (68/68 independent checks on the extraction).

---

## 8. Racket formal concept lattice

The lattice is implemented in Typed Racket (Racket 8.10) under `lattice/`. It is the computational foundation of the invariant search, not a visualization layer: the type checker guarantees exhaustiveness of the classification and termination of the closure, and the bitset representation keeps every word a non-negative fixnum. Twelve files are maintained on main:

| File | Lines | What it is |
|---|---|---|
| `lattice/lattice.rkt` | 174 | Inductive constraints, bitwise Galois closure, sparse Jaccard similarity, spectral power iteration. Defines `WORD-MASK` ($2^{60}-1$), `classify-inductive`, `popcount`, `words-for`, `extent-down`. Exports the classification and closure primitives. |
| `lattice/next-closure.rkt` | 172 | Ganter's NextClosure enumeration in lectic order, plus the fused `close-intent!`: a flat $G \times W$ fixnum arena, single sequential scan, zero heap allocation. Exports `close-intent!` and `WORD-MASK`. |
| `lattice/hasse.rkt` | 131 | Cover-edge extraction (`hasse-covers`, lectic-bounded one-pass), `CoverEdge`/`ContradictionRule`/`LatticePartition` structs, `concept-violation`, `prune-contradictions`, `boundary-contradictions`. |
| `lattice/lexlean-chain.rkt` | 483 | The full chain in a single file: classification, closure, concepts, Hasse edges, spectral weights, with a zero-allocation `next-intent!` reusing pre-allocated buffers. |
| `lattice/compiler_manifest.rkt` | 160 | Geometric proof-carrying tensor compiler manifest: 7 isolated tensor sources as `SourceModule` structs, 6-bit invariant masks, `TensorSig`, `CertifiedRewrite`/`RejectedRewrite`, and `verify-contraction-rewrite`, the inductive meet gate. |
| `lattice/lexlean-ats.dats` | 621 | ATS2 dependent-typed lattice + tensor layer (see below). Compiles with `patscc` exit 0. |
| `lattice/qlb-lemmas.rkt` | 163 | The authoritative canonical QLB lemma table: 93 rows (QLB-001..QLB-093), each with kind, source repository, revision, invariant mask, and LCF theorem reference where present. |
| `lattice/qlb.rkt` | 207 | QLB lattice operations: FCA context over the 93 lemmas, concept enumeration, Hasse edges, spectral ranking. |
| `lattice/test-lattice.rkt` | 80 | Smoke tests for the lattice and the fused `close-intent!`. Exit 0, 0 failures. |
| `lattice/test-hasse.rkt` | 83 | Tests for cover extraction, contradiction pruning, boundary edges. Exit 0, 0 failures. |
| `lattice/test-qlb.rkt` | 133 | Tests for the QLB lattice: 93 lemmas, 43 concepts, 93 Hasse edges. Exit 0, 0 failures. |
| `lattice/lexlean-ats-tensor-bad.dats` | 30 | Negative test: a tensor contraction with mismatched dimensions (512 ≠ 1024). Correctly rejected by `patscc`. |

**Exported interfaces.** `lattice.rkt` exports `classify-inductive` (claim → `VerifiedIssue` | `TrackedIssue` | `BotTrash`), `WORD-MASK`, `popcount`, the Galois closure operators, Jaccard similarity, and the spectral power iteration. `next-closure.rkt` exports `close-intent!` (arena, G, W, candidate intent → closed intent, in place) and `next-closure` (lectic enumeration). `hasse.rkt` exports `hasse-covers`, `concept-violation`, `prune-contradictions`, and `boundary-contradictions`. `lexlean-chain.rkt` exports the full chain as a single callable pipeline. `compiler_manifest.rkt` exports `verify-contraction-rewrite` and the source-module table. `qlb.rkt` exports the QLB concept lattice and Hasse edges over the 93-row table.

**The invariant mask representation.** A lemma's invariant mask is a 6-bit word (Section 4.6): bit 0 linearity, bit 1 symmetry, bit 2 rank-preserving, bit 3 norm-preserving, bit 4 group-equivariant, bit 5 contraction-associative. Only 3 of the 93 QLB rows carry a nonzero mask: QLB-090 = 33 (bits 0+5), QLB-091 = 4 (bit 2), QLB-092 = 32 (bit 5). The other 90 rows carry mask 0, meaning "no 6-bit tensor invariant recorded for this row in the seed corpus", not "this lemma has no invariants".

**Registered compatibility versus semantic proof.** A mask comparison establishes *compatibility* between registered invariant sets: two operations can compose when their masks' meet covers the required mask. It does not prove that either operation preserves its invariants. A certified FCA bit is earned only by an LCF theorem (`lisp/uor_lcf_kernel.lisp`): 4 rows (QLB-090..QLB-093) carry an `lcf-thm`, and those theorems are about the Boyer-Moore applicative model, not about external tensor implementations. The mask is the gate; the theorem is the proof.

**The Hasse diagram.** The lattice diagram for the LexLean extraction is `proofs/formal/lexlean-lattice.svg`. The QLB Hasse diagram (43 concepts, 93 edges) is generated by `lattice/qlb.rkt` and `lattice/hasse.rkt` from the 93-row table.

**ATS2.** `lattice/lexlean-ats.dats` (621 lines) is the dependent-typed counterpart: `dataprop VALID_ISSUE` with the $(1,0)$ case uninhabited, `prfun absurd_bot`, proof erasure to zero bytes, linear views `absview`/`array_v` over a memory-mapped buffer, and the tensor layer with compile-time dimensions (`mat_sig (r, c)`), the e8 instance $(64 \times 1024) \times (1024 \times 4096) \to (64 \times 4096)$, linear buffer ownership, and the exact-arithmetic contract. `patscc` exit 0. The negative test `lattice/lexlean-ats-tensor-bad.dats` (512 ≠ 1024) is correctly rejected.

---

## 9. Common Lisp LCF proof kernel

`lisp/uor_lcf_kernel.lisp` is a Common Lisp implementation of a Milner-style LCF theorem kernel (SBCL 2.2.9, exit 0). It is the trust boundary between a mask comparison and a proof.

**Applicative model.** The kernel models the Boyer-Moore applicative computation: `rust-exact-accum` (exact accumulation) and `rust-encode-wrap` (encoding modulo $2^w$) describe the arithmetic of the tensor implementations as total functions over words. The model is applicative — no state, no mutation — so its properties are equations, and equations are what the kernel proves.

**Theorem representation.** A theorem is an abstract type `thm`. The constructor `%make-thm` is **not exported**: the only way to obtain a `thm` is through the kernel's inference rules. This is the Milner soundness boundary — code outside the kernel cannot forge a theorem, because it cannot call the constructor.

**Inference rules.** The kernel provides the standard LCF rules (assumption, modus ponens, generalization, instantiation, and the definitional equalities of the applicative model), an Automath telescope checker for dependent contexts, and a certified FCA lowering that maps a proved theorem to its invariant-mask bits. Each rule returns a `thm` only when its premises are `thm`s, so every theorem carries its full derivation.

**Theorem construction and proof provenance.** A theorem is constructed by applying rules; its provenance is the derivation tree, recorded with the theorem. The kernel records which rules were used and which axioms (if any) were assumed, so a theorem's trust basis is inspectable.

**Implemented theorem results.** The kernel proves, over the Boyer-Moore applicative model:

| Theorem | Proposition |
|---|---|
| `CONTRACTION-ASSOC` (UOR-MATMUL-E8) | Tensor contraction is associative: $(A \otimes B) \otimes C = A \otimes (B \otimes C)$ over the exact e8 arithmetic. FCA mask 33 (bits 0 and 5). |
| `BIT-EXACT-LUT` (HOLOGRAM-LUT-U8, 256) | The 256-entry lookup table is bit-exact: the table value at each index equals the specified function value. FCA mask 4 (bit 2). |

Demo (SBCL exit 0): `UOR-MATMUL-E8 -> FCA #b100001 (33)`, `HOLOGRAM-LUT-U8 -> #b000100 (4)`; `e8 -> e8 :CERTIFIED`, `e8 -> lut :BOT-TRASH` (lost `#b100001`).

**Trust boundary.** The kernel proves theorems **about the mathematical model** (the Boyer-Moore applicative functions). It does not prove theorems about external tensor implementations: the Hologram, UOR-Matmul, and UOR-R4 sources are not present in this repository, so no theorem here is a theorem about their code. The LCF theorems are the semantic proof that *the model* preserves the invariants; the Racket mask comparison is the compatibility check that *the registered sets* agree. A certified FCA bit is earned only by an LCF theorem, never by a mask alone.

---

## 10. Quantum Lemma Brain

The Quantum Lemma Brain (QLB) is a quantum-addressable index over the same lattice the rest of the system uses. It takes the 93-row lemma table, builds a formal concept lattice over it, assigns each row a reversible QROM address, and answers invariant-mask queries by Grover amplitude amplification. Everything is simulated exactly; nothing runs on quantum hardware.

### 10.1 Pipeline

```mermaid
flowchart LR
    EXTRACT["Extracted records<br/>audit/qlb-extraction.md<br/>93 lemma rows, 19 attributes"] --> FCA["FCA concepts<br/>lattice/qlb.rkt<br/>43 concepts, 93 Hasse edges"]
    FCA --> ADDR["Canonical addresses<br/>row ordinal 0..92<br/>7 address qubits"]
    ADDR --> QROM["QROM<br/>qlb/qrom.qasm<br/>1,220 gates"]
    QROM --> ORACLE["Mask oracle<br/>qlb/oracle.qasm<br/>2,370 gates"]
    ORACLE --> GROVER["Grover search<br/>qlb/grover.qasm<br/>7 iterations, 18,426 gates"]
    GROVER --> SIM["Exact simulation<br/>qlb/simulator.rkt<br/>sparse state vector"]
    SIM --> LEAN["Lean + Coq<br/>QLBCircuit.lean/.v<br/>QROM design properties"]
```

**Extraction.** Part 1 (`audit/qlb-extraction.md`, `lattice/qlb-lemmas.rkt`) records 93 lemma rows: 60 rows from the invariant extraction plus 33 rows found in the QLB pass (QLB-061..QLB-093), including the 7 manifest source modules (QLB-083..QLB-089) and the LCF-model rows (QLB-090..QLB-093). Each row carries a kind, a source repository, a revision, a 6-bit invariant mask, and an LCF theorem reference where present. The five kinds are: (a) implemented behavior, (b) documented claim, (c) proposed milestone, (d) measured result, (e) kernel-verified proposition; a sixth code, undetermined, marks rows whose kind could not be established. There are 19 FCA attributes.

**FCA concepts.** `lattice/qlb.rkt` builds the formal context over the 93 rows and 19 attributes: 43 concepts, 93 Hasse edges (`lattice/test-qlb.rkt` exit 0, 0 failures).

**Row ordinal versus concept index.** The QROM address is the **row ordinal** 0..92 (7 qubits), not the FCA concept index. The concept index is not unique per row: 93 lemmas share only 29 distinct concept indices (range 7..41). A QROM needs one address per stored row, so the ordinal is the address, and the canonical concept index is carried *in* the payload (data bits 6..11). The lookup still returns it: ordinal → data word. No lemma identity is lost.

### 10.2 Reversible lookup operator

The QROM implements the reversible lookup

$$U_L |i\rangle |y\rangle = |i\rangle |y \oplus L_i\rangle$$

where $|i\rangle$ is the 7-bit address register, $|y\rangle$ is the 19-bit data register, and $L_i$ is the 19-bit data word stored at ordinal $i$. The operator is its own inverse ($U_L^2 = I$), so the lookup is uncomputed by applying it again (QROM-dagger).

**Registers (27 qubits total).**

| Register | Qubits | Contents |
|---|---|---|
| `addr` | 7 | Row ordinal 0..92. Padding ordinals 93..127 carry no row. |
| `data` | 19 | 6-bit invariant mask + compact lemma payload (below). |
| `flag` | 1 | Oracle phase-marking ancilla. Set iff the stored mask contains the required bits; returned to $\|0\rangle$ by the oracle. |

**Data word (19 bits, bit 0 least significant).**

| Bits | Field | Encoding |
|---|---|---|
| 0..5 | invariant mask | 0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving, 4 group-equivariant, 5 contraction-assoc |
| 6..11 | concept-index | Canonical FCA address (7..41) |
| 12..14 | kind code | a=0, b=1, c=2, d=3, e=4, undetermined=5 |
| 15..17 | repo code | lexlean=0, lexlean-mcp=1, prismpm=2, compression=3, hologram=4, uor-matmul=5, uor-r4=6 |
| 18 | lcf-certified flag | 1 iff an `lcf-thm` is present |

Example: ordinal 89 = QLB-090 (uor-matmul-e8 certified op), data word **432737** = mask 33 + concept $41 \ll 6$ + kind b(1) $\ll 12$ + repo uor-matmul(5) $\ll 15$ + lcf(1) $\ll 18$.

**Invariant predicate and phase oracle.** The required mask is 33 = bits 0 + 5 (linearity + contraction-associativity), the manifest's `req-exact-contraction`. The oracle matches a row iff $(\mathrm{mask} \mathbin{\&} 33) = 33$. It is implemented as `ccx data[0], data[5], flag; z flag; ccx data[0], data[5], flag;` — the flag is set iff the stored mask contains both required bits, the Z flips the phase of exactly that branch, and the second `ccx` returns the flag to $|0\rangle$.

### 10.3 Circuit resources

All three circuits are genuine OpenQASM 3.0 (`OPENQASM 3.0;`, `include "stdgates.inc";`). Counts and depth were measured twice independently (once by the generator from its emitted gate lists, once by the simulator re-parsing the `.qasm` files) and agree exactly.

| Circuit | Gates | Depth | Toffoli estimate | Qubits | Source |
|---|---|---|---|---|---|
| `qlb/qrom.qasm` | 1,220 | 660 | 4,631 | 27 | `qlb/qrom.qasm` |
| `qlb/oracle.qasm` | 2,370 | 1,266 | 9,264 | 27 | `qlb/oracle.qasm` |
| `qlb/grover.qasm` | 18,426 | 9,921 | 69,556 | 27 | `qlb/grover.qasm` |

**QROM construction.** One lookup is 421 `ctrl(7) @ x` + 726 X-wrap gates = 1,147 gates, depth 606. There are 421 set bits over the 93 rows' 19-bit data words. Address preparation is an exact uniform superposition over valid ordinals 0..92 only, by recursive interval split with controlled-Ry rotations (73 gates); padding ordinals 93..127 have exactly zero amplitude. Diffusion reflects about the *prepared* state ($D = A(2|0\rangle\langle0| - I)A^\dagger$), not about the full-register uniform state, so padding stays zero through all 7 Grover iterations (measured total padding probability $3.08 \times 10^{-33}$, i.e. float zero). Diffusion per iteration is 161 gates. `grover.qasm` is prep + 7 × (QROM + oracle + QROM-dagger + diffusion) + final QROM + measure.

**Toffoli accounting (derived, not separately simulated).** Each `ctrl(7) @ x` = 11 Toffolis with 5 reusable workspace ancillas ($2k-3$ for $k$ controls); each `ctrl(6) @ z` = 11 Toffolis; each `ccx` = 1 Toffoli. One lookup = $421 \times 11 = 4{,}631$ Toffolis; `grover.qasm` total = $6{,}315 \times 11 + 7 \times 11 + 14 = 69{,}556$ Toffolis. The 5 workspace ancillas are a decomposition-level requirement only; the simulated register has 27 qubits.

**Ancillary uncomputation.** The flag ancilla is returned to $|0\rangle$ exactly (measured $P(\mathrm{flag}=1) = 0.0$). QROM-dagger uncompute check: $P(\mathrm{data}=0) = 0.999999999999999$ (expected 1.0; the difference is float rounding). The Alloy model confirms uncomputation is not free: a lookup that does not explicitly zero its ancillae leaves them non-zero, and a non-zero ancilla is a failed lookup.

### 10.4 Grover search and measurement

Classical exhaustive lookup (same run, independent of any circuit): matches = ordinals **(89)** only. **M = 1 of N = 93.** (QLB-091 mask 4 and QLB-092 mask 32 do not contain bit 0, so they do not match; all other rows have mask 0.)

$$\sin^2\theta = M/N = 1/93 = 0.010752688172043012, \qquad \theta = \arcsin\sqrt{1/93} = 0.10388190810277721\ \mathrm{rad}$$

$$k_{opt} = \mathrm{round}\left(\frac{\pi}{4\theta} - \frac12\right) = \mathrm{round}(7.0587\ldots) = 7\ \mathrm{iterations}$$

Predicted $P(\text{success after 7 iterations}) = \sin^2(15\theta) = 0.999842061100267$. Predicted $P(\text{each unmarked ordinal}) = (1 - 0.999842061100267)/92 = 1.7167271710112437 \times 10^{-6}$.

**Measured** (`qlb/simulator.rkt`, exact sparse state-vector simulator, exit 0, 1.46 s for the Grover run):

| Quantity | Measured | Predicted | Difference |
|---|---|---|---|
| P(ordinal 89) | 0.9998420611002559 | 0.999842061100267 | $1.1 \times 10^{-14}$ |
| P(each unmarked ordinal) | ≈ 1.716727171012e-6 | 1.7167271710112437e-6 | ~$1 \times 10^{-18}$ |
| Top address | 89 | 89 | — |
| Padding ordinals 93..127 total probability | $3.08 \times 10^{-33}$ | 0 | float zero |
| Flag ancilla P(flag=1) | 0.0 | 0 | — |
| QROM data check | max deviation 0.0; wrong-data probability 0 | 0 | — |

The simulator is validated by `racket simulator.rkt --self-test` (exit 0, 25/25 checks PASS): Bell state, Ry(π)|0⟩ = |1⟩, Toffoli truth table (all 8 inputs), controlled-Ry, range preparation over [0,5) in 3 qubits, small Grover N=4 M=1 (1 iteration → P(marked) = 1 exactly), and a parser round-trip. Every check compares the sparse engine against an independent dense reference engine and against analytic values, to $< 10^{-12}$.

**Circuit diagram** (structure of `qlb/grover.qasm`):

```
addr[0..6]  ──[ prep: uniform over 0..92 ]──┬──[ QROM ]──[ oracle ]──[ QROM† ]──[ diffusion ]── ×7 ──[ QROM ]── measure
data[0..18] ──[      |0>                  ]──┴──[ QROM ]──[ oracle ]──[ QROM† ]──[           ]────── ×7 ──[ QROM ]── measure
flag        ──[      |0>                  ]─────[        ]──[ ccx,z,ccx ]──[        ]──────────────── ×7 ──[      ]── (returns |0>)
```

Each Grover iteration is QROM (load $L_i$ into `data`), oracle (phase-flip the matching branch via `flag`), QROM-dagger (uncompute `data` to $|0\rangle$), diffusion (reflect about the prepared state). The final QROM loads the data word for the measured address.

### 10.5 Classical versus simulated quantum lookup

| | Classical exhaustive lookup | Quantum (Grover, 7 iterations) |
|---|---|---|
| Match set | {ordinal 89} (QLB-090, uor-matmul-e8, mask 33, LCF thm `contraction-assoc`) | {ordinal 89} — identical set |
| P(returning the match) | 1.0 (scan finds it deterministically) | 0.9998420611002559 |
| P(missing the match) | 0.0 | 0.0001579388997441, spread over the 92 unmarked ordinals at ~1.7e-6 each |
| Work | 93 mask comparisons (6-bit AND + compare each) | 18,426 gates, depth 9,921, 27 qubits, Toffoli estimate 69,556 |

**No quantum advantage is claimed — the opposite is measured.** At this scale the classical lookup (93 six-bit comparisons) is vastly cheaper than the quantum circuit. Grover's quadratic speedup is asymptotic and does not pay at N = 93 with a QROM that costs 4,631 Toffolis per lookup; the lookup construction dominates the circuit. This is a correctness and resource-accounting exercise, not a performance claim. The quantum result is a high-probability retrieval; the classical result is exact.

**Formal status.** Lean `proofs/formal/lean/QLBCircuit.lean` (exit 0, no sorry) proves generic QROM-design properties: the lookup correctness (`lookup_correct`, no axioms) and the Grover iteration count as the integer square root of N/M. Coq `proofs/formal/coq/QLBCircuit.v` (exit 0, zero axioms, 10× "Closed under the global context") proves the same design properties. The Grover success-probability bound (`groverSuccessBound`) is a **labelled conjecture** in both files: proving it needs real analysis of the Grover rotation (sin/cos over ℝ), which is not available without Mathlib. Do not cite these files as proving the Grover success probability. Picat and Prolog agree exactly (2 success + 4 rejected). Alloy gives 8 verdicts (SAT a, b, c + ShowComposition; UNSAT d, e, f, g), re-run exit 0. A gate-level conformance check between the landed `.qasm` circuits and the Lean generic QROM formalization has not yet been done.

---

## 11. Functional-logic synthesis

### 11.1 ISO Prolog theorem graph

The theorem graph (`proofs/grh-graph/theorem-graph.pl`, 9,793,615 bytes) is the GRH corpus as ISO Prolog facts: `depends_on/2` edges, declaration kinds, seed closures, and SCC membership. It loads under SWI-Prolog 9.0.4, exit 0. Relational traversal is by Horn clauses: transitive closure, prerequisite resolution, and cycle detection (Tarjan SCCs) are all derived from the facts, not stored. The graph is read-only for the composition engine: `proofs/grh-graph/uorw-compose.pl` consults it and never modifies it.

The embeddings (`proofs/grh-graph/uorw-embeddings.pl`) are a deterministic sparse embedding over the same graph: lexical features 0..255, structural features 256..511, hash $h \leftarrow (131 \cdot h + \mathrm{code}) \bmod 65521$, seed 17 for coordinate, seed 37 for sign, input `"namespace:token"` with `u:`/`b:` prefixes, sparse signed vectors, cosine similarity, `ue_rank` over pools, and cycle-safe BFS closure that keeps cyclic nodes present. It embeds the 16 ZM candidates and keeps the original ZETA-MIRROR metadata separate from the lexical vectors.

The embedding status is stated factually: `REFERENCE_COMPARE=PASS`. The reference comparison was failing on 5 of 16 candidates (ZM-01, ZM-05, ZM-06, ZM-11, ZM-13), each a pure sign flip on a single coordinate. Resolution (Option 1, generator authoritative, 2026-11-29): the reference violated the token-pure sign rule (seed-37 hash parity), proven by the witness `u:in` (+2 in 7 candidates, −2 in ZM-01); no rule inside the settled parameters could produce those flips. An independent Janet derivation from the frozen mathematical specification (`audit/embedding-generator-freeze.md`) reproduced the generator exactly on 1870/1870 coordinates across all 16 candidates, and the golden reference was regenerated (version 2, SHA-256 `bbd3f51f…`; the original is preserved unchanged as forensic evidence at `proofs/grh-graph/forensic/uorw-embeddings-reference.pl`). The sign rule (seeds 17 and 37, modulus 65521, even-positive/odd-negative parity) is settled and is not changed. The encoding fix (`:- encoding(utf8).` as line 4 of `proofs/grh-graph/uorw-embeddings.pl`) is applied. The embeddings rank candidates; they never admit them.

### 11.2 The composition engine

`proofs/grh-graph/uorw-compose.pl` (1,076 lines) implements relational composition over the graph and the contracts:

- **Unification** (`uc_unify`) with occurs check — `X = f(X)` is rejected.
- **Capture-avoiding substitution** (`uc_subst`) — substitution renames bound variables.
- **Bidirectional resolution** (`uc_resolve`) over `lit(pos/neg, Atom)` clauses.
- **Anti-unification** (`uc_anti_unify`) — least general generalization.
- **Bounded equational rewriting** (`uc_rewrite`).
- **Abduction** (`uc_abduce`) — given a goal and a theory, find the missing premises.
- **Grammar-based synthesis** (`uc_synthesize`) over sorts `expr`/`prop`/`op`/`set`.
- **Novelty checking** (`uc_novel`) — a composed proposition is novel only if it is not already in the graph.
- **Retrieval** via `ue_rank` — heuristics only, never part of a derivation tree.
- **Status tracking** (`uc_prop_status`) — every proposition is `unchecked`, `z3-checked`, or `kernel-checked`.
- **Recursive reuse** (`uc_proved/1`) — kernel-checked propositions are reusable premises.
- **Emission** — SMT-LIB2 (`uc_to_smt`, `uc_write_smt`) and Lean/Coq/Isabelle skeletons (`uc_to_formal`).

The engine consults `proofs/grh-graph/uorw-contracts.pl` (line 66). `uc_seed_contract_foundations/0` seeds only the kernel-verified invariants into `uc_proved/1`. `uc_premise_allowed/2` is true only for kernel-verified premises. A guard blocks marking tested or declared invariants as kernel-checked. `uc_record_synthesis` records synthesized artifacts as `declared`. `uc_refines/2` is false without an `artifact_spec/2`.

### 11.3 Generated derivation traces

`uc_demo` (MaxDepth=4, MaxNodes=200, seeded from ZM-14, closure [ZM-03, ZM-08, ZM-14]) produces three derivations:

- **trace_identity — COMPOSED.** Nodes 1, 0 open hypotheses. $\mathrm{Tr}(\varphi^C) = \mathrm{fib}(C) + 2\cdot\mathrm{fib}(C-1)$. Confirmed NOVEL. SMT written to `uc-trace-phi3.smt2`. Z3 on the emitted SMT (trace identity, n=3) returns `unsat` — the identity holds for that instance. That is not a formal proof; the status stays `unchecked`.
- **hilbert_polya_rh — CONJECTURE.** Nodes 4. Open hypotheses: $[\mathrm{hilbert}(h_\zeta), \mathrm{selfadj}(h_\zeta), \mathrm{eq}(\mathrm{spec}(h_\zeta), \mathrm{set}(A, \mathrm{zeta\_zero}(\rho(A))))]$. The third hypothesis stays a flat open hypothesis instead of a nested ZM-14 derivation; the derivation is still correct and honest as a conjecture.
- **cubic_ramanujan — CONJECTURE.** Nodes 4. Open hypotheses: $[\mathrm{connected}(g_3), \mathrm{nonbipartite}(g_3), \mathrm{regular}(g_3, 3)]$.

### 11.4 Picat

Picat (`kernels/symbolic/qlb-search.pi`, 323 lines) composes retrieved lemmas, by canonical address, into candidate mathematical derivations, under contract compatibility and the LCF-thm-as-premise rule. Pattern matching, tabling, and constraint solving drive the composition: the search space is contracted through established invariants, so a branch that violates a kernel-verified invariant is pruned before it is explored.

The rule, stated in the file: a lemma is usable as a **premise** in a derivation only if it carries an LCF theorem or is `kernel_verified`; tested and declared lemmas are usable as **constraints**, never as premises. The file works from the 2 LCF-certified operations in `lisp/uor_lcf_kernel.lisp` (the `CONTRACTION-ASSOC` theorem earning FCA bits `#b100001` = 33, and the `BIT-EXACT-LUT` theorem earning `#b000100` = 4), the 2 kernel-verified contracts in `proofs/grh-graph/uorw-contracts.pl` (k66 `ref_001`, k112 `det_001`, with Lean receipts), and tested contracts (k110, k111, k51, k52, k114) plus kind-(a) implemented rows, usable as constraints only. Masks for the two LCF operations are LCF-earned; masks for contract and corpus lemmas are seed-corpus-assigned claim masks, never LCF-earned. A mask alone earns nothing.

Picat and Prolog agree exactly on the QLB composition (2 success + 4 rejected, `audit/qlb-report.md`). The Alloy model (`proofs/formal/alloy/qlb-composition.als`) is the bounded counterexample search over the same composition discipline.

### 11.5 Four distinct operations

Retrieval, hypothesis generation, deductive derivation, and kernel-checked proof are four different operations, and the system does not confuse them. **Retrieval** (`ue_rank`, QROM lookup) finds candidates. **Hypothesis generation** (abduction, grammar synthesis) proposes propositions with open hypotheses. **Deductive derivation** (resolution, rewriting, composition) closes a proposition from premises, recording every step. **Kernel-checked proof** is the only operation that moves a proposition to `kernel_verified`, and it happens in Lean, Coq, or Isabelle — never in Prolog or Picat.

---

## 12. Formal verification architecture

### 12.1 Lean 4

Lean 4.34.1 (core + Std, no Mathlib). Seven files under `proofs/formal/lean/`, all compiling exit 0, no `sorry`. The CI workflow (`.github/workflows/verify-lean-proofs.yml`) kernel-checks each file with a real per-file exit code and fails on `sorry` (excluding comment-only matches); run 46129623297 completed SUCCESS.

| File | Contents | Spec IDs | Evidence |
|---|---|---|---|
| `proofs/formal/lean/ProofCertificateFixed.lean` | Proof certificates, ZM-02 CRT reconstruction | APPEND-001/002, PREV-001, ORACLE-001 | `zm02_reconstruction`, no axioms; SHA `657c0160…` |
| `proofs/formal/lean/SpectralOracle.lean` | Spectral oracle, search bounds | SPECTRAL-001..004 | SHA `7768da64…` |
| `proofs/formal/lean/ZMCandidates.lean` | ZM-01..16 candidate theorems and refutations | — | `zm01_positiveInjective`, `zm01_notInjective`, `zm07_shear_product`, `zm10_corrected`, `zm10_counterexample`, `zm11_count`, `zm12_separation`, `zm13_refutation`, `zm15_contrapositive`; SHA `34ad4042…` |
| `proofs/formal/lean/UORWMachine.lean` | UORW machine, determinism, resolve | DET-001, REF-001, QUAR-001, LINEAGE-001 | `step_deterministic`, `resolve_cons_other`; SHA `1a376cb8…` |
| `proofs/formal/lean/LatticeIssue.lean` | Inductive evidence family (Section 4.5) | — | `ValidIssue`, `classify`; no `simp`, no `by decide`; SHA `012c7017…` |
| `proofs/formal/lean/PartitionSynthesized.lean` | K110-generated partition synthesis | — | Generated by K111; compiles exit 0 |
| `proofs/formal/lean/QLBCircuit.lean` | QROM design properties, Grover iteration count | — | `lookup_correct`, no axioms; `groverSuccessBound` is a labelled conjecture |

16 of 19 spec IDs are kernel-verified in Lean. Axioms are standard only (`propext`, `Classical.choice`, `Quot.sound`); no `sorryAx`. The Lean UORW machine theorems take the hash as an explicit parameter: they hold for any hash function and prove nothing about the actual SHA-256. Integers are modeled as sign byte + u32be magnitude ($|i| < 2^{32}$), not i64be; f64be is unmodeled; key-sort order-independence is unproven.

### 12.2 Coq / Rocq

Coq 8.18.0. The currently checked modules compile exit 0 with `coqc -R. Formal` in dependency order. The four large historical Coq files (`TheoremsFixed.v`, `SpectralOracle.v`, `ZMCandidates.v`, `UORWMachine.v`) do **not** compile as written (type errors, unary-nat OOM); their 141 Qed-closed theorems are source-level only, and the binding table's Coq "PROVED" column is withdrawn for them as written. They are historical proof scripts, not currently checked modules.

| File | Contents | Evidence |
|---|---|---|
| `proofs/formal/coq/KernelCheckNew.v` | ZM-02 CRT over ℤ | Exit 0; 7 theorems, 7 receipts; SHA `3b314a68…` |
| `proofs/formal/coq/LexleanLattice.v` | Inductive lattice kernel: status lattice, promotion-freedom, NextClosure | Exit 0; `Print Assumptions` over key theorems: "Closed under the global context" |
| `proofs/formal/coq/QLBCircuit.v` | QROM design properties | Exit 0; zero axioms (10× "Closed under the global context"); `groverSuccessBound` is a labelled conjecture |

Promotion-freedom is proved, not assumed: `sjoin`/`smeet` are weakest-link (min), so `sjoin Tested KernelVerified = Tested`, and `status_combine_promotion_free` holds. `valid_issue_specMet_failed_empty` proves the (SpecMet, BuildFailed) pair uninhabitable. Arithmetic is binary ℤ throughout; no unary `nat` is used in the checked modules. Racket's L2 normalization is not representable in ℚ (no square root), so the Coq iteration is the L1-normalized variant, labelled as such.

### 12.3 Isabelle / HOL

Isabelle2026, session **UORW**, build 9, exit 0, 1:53 elapsed, 1 thread. All 8 theories at 100%: Canon 87.5s, Pipeline 2.4s, Machine 2.6s, Oracle 2.4s, Quarantine 8.1s, Search 0.7s, UORW 1.2s. Receipt `isabelle/receipt.json` (4,182 bytes, session UORW, exit_code 0, 14 spec IDs, per-theory SHA-256 all verified to match). Zero `sorry`/`oops`/`axiomatization`/`axiom` as proof commands; axioms are standard HOL only.

| Theory | Contents |
|---|---|
| `isabelle/UORW_Chain.thy` | Chain semantics: validity, append, predecessor continuity, genesis |
| `isabelle/UORW_Canon.thy` | Canonical representation and normalization |
| `isabelle/UORW_Pipeline.thy` | Pipeline stages, quarantine, lineage |
| `isabelle/UORW_Machine.thy` | Machine execution relation, determinism |
| `isabelle/UORW_Oracle.thy` | Oracle interface, ZM-02 numerical content, receipt check |
| `isabelle/UORW_Quarantine.thy` | Quarantine invariants, sealed set |
| `isabelle/UORW_Search.thy` | Spectral search, 12-epoch bounded recursion |
| `isabelle/UORW.thy` | Session root: chain invariants, genesis reconstruction |

**Proved (14):** APPEND-001/002 (`uorw_chain_invariants`), PREV-001, QUAR-001 (`uorw_pipeline_quarantine`), LINEAGE-001, DET-001 (`uorw_machine_invariants`), GENESIS-001 (`uorw_genesis_reconstruction`, abstract-fold level: replaying the committed transitions from genesis reproduces the committed final state; ADMIT exactly when the replayed state equals the committed state), REPLAY-002, SPECTRAL-001..004 (`uorw_canon_search`), ORACLE-001 (`uorw_oracle_interface`), ORACLE-002 (`uorw_receipt_check` — six-field receipt binding: digest, toolchain, verified + exit 0, standard axioms, proposition, receipt-hash).

**Unverified (5):** CANON-001/002/003, REF-001, REPLAY-001. The canonical half is blocked on a `decVal` unfolding issue (`rw [decVal]` fails, `show` times out on definitional equality); loop round-trips are proved, composition is not. The receipt (`isabelle/receipt.json`) is validated against the source identities: each theory's stored SHA-256 equals the SHA-256 of the committed `.thy` file, recomputed and matched for all 8 theories. Build with `isabelle/build.sh`.

### 12.4 Alloy

Alloy 6.2.0 (jar `~/workspace/.tools/alloy/org.alloytools.alloy.dist.jar`, 21,062,377 bytes, SHA-256 `6b8c1cb5…`). Bounded model checking: results are valid within the stated scope, never universal theorems. SAT means a counterexample or instance was found within the scope; UNSAT means no counterexample was found within that scope only.

The maintained model is `proofs/formal/alloy/qlb-composition.als` (QLB lemma composition), with results in `proofs/formal/alloy/qlb-RESULTS.md`. Scope: 4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell, 4 Addr, 3 Thm, 6 Inv, 4 Int (bitwidth 4, i.e. −8..7). The 6 `Inv` atoms are exact (Linearity, Symmetry, RankPreserving, NormPreserving, Equivariant, ContractionAssoc); the 4 `Addr` atoms are exact enough for the `AddrUnique` fact. All 8 commands run exit 0:

| # | Check | Verdict | Meaning |
|---|---|---|---|
| 00 | CertifiedStepsButBadComposition | SAT | A composition of certified steps can still be a bad composition — step certification does not imply composition correctness. |
| 01 | LookupMaskMatches | SAT | A lookup whose mask matches the query exists. |
| 02 | AncillaUncomputed | SAT | Ancilla cells left non-zero after lookup (values 7, −7, −8). Uncomputation is not free — a lookup that does not explicitly zero its ancillae leaves them non-zero, and a non-zero ancilla is a failed lookup. |
| 03 | NoVerifiedWithTestedPremise | UNSAT | No verified derivation uses a tested premise, within scope. |
| 04 | NoVerifiedWithDeclaredPremise | UNSAT | No verified derivation uses a declared premise, within scope. |
| 05 | VerifiedNeedsCompat | UNSAT | Every verified derivation satisfies compatibility, within scope. |
| 06 | VerifiedNeedsMaskCover | UNSAT | Every verified derivation satisfies mask cover, within scope. |
| 07 | ShowComposition (run) | SAT | A composition instance exists. |

The four UNSAT results are the bounded-scope confirmation of the composition discipline: a verified derivation cannot rest on a tested or declared premise, and it must satisfy compatibility and mask cover. The three SAT counterexamples are the discipline's sharp edges: certified steps do not make a certified composition, and an uncomputed ancilla fails the lookup. Re-run with the command in `proofs/formal/alloy/qlb-RESULTS.md` (Java Temurin JRE 21, SAT4J solver).

### 12.5 ATS2

ATS2 (post-iats 0.4.2, `patscc`/`patsopt`). `lattice/lexlean-ats.dats` (621 lines) compiles exit 0. Dependent indexing gives compile-time dimensions: `mat_sig (r, c)` indexes a matrix by its shape, and the e8 instance is $(64 \times 1024) \times (1024 \times 4096) \to (64 \times 4096)$. The shared dimension is the same static index `k`, so a mismatch is rejected at compile time — the negative test `lattice/lexlean-ats-tensor-bad.dats` (512 ≠ 1024) is correctly rejected. Resource constraints are proved at the type level: linear buffer ownership (`!` borrows in `tensor_matmul`, consuming-and-returning proofs in `tensor_matmul_owned`), memory bounds (e8 words 4,521,984, ops 268,435,456, gated by `tensor_within_budget`), and exact arithmetic (kernel arithmetic exact modulo $2^{64}$, not arbitrary precision). The exact-arithmetic contract pairs the two LCF theorems (`CONTRACT_ASSOC_CERT`); `LCF_THM` is an `absprop` with no constructors, so ATS checks it and only the LCF kernel can mint it. The C-compatible kernel uses `read_u64`/`write_u64` helpers with an out-buffer and void return (the C backend cannot return `@[uint64][W]` by value).

---

## 13. Proof receipt catalog

### 13.1 Receipt schema

A receipt is a JSON record in `proofs/formal/receipts/` with the following fields:

| Field | Meaning |
|---|---|
| `proposition` | The proposition identity (spec ID and theorem name) |
| `proof_artifact` | Reference to the proof file and theorem |
| `toolchain` | Toolchain name and version (e.g. Lean 4.34.1, Coq 8.18.0, Isabelle2026) |
| `source_digest` | SHA-256 of the proof source file at check time |
| `axiom_dependencies` | Axioms the proof depends on (standard only: `propext`, `Classical.choice`, `Quot.sound`) |
| `kernel_result` | The kernel's exit code and output (exit 0 required) |
| `receipt_identity` | The receipt's own hash, computed over the blanked hash field (the literal self-hash is unsatisfiable, so receipts use the blanked-hash convention) |

A receipt is verified by recomputing the blanked hash and comparing it to the stored hash, and by checking that `:source-digest` equals the actual proof file's SHA-256. **34 receipts, ok=34, bad=0** (27 Lean + 7 Coq), verified independently (`audit/formal-catalog.md`). A receipt is evidence that a kernel checked a specific source at a specific digest. If the source changes, the digest changes, and the receipt is stale until re-run. Stale receipts and source mismatches are listed separately below.

### 13.2 Inventory

| Receipt set | Count | Source |
|---|---|---|
| Lean receipts (27) | 27 | `proofs/formal/receipts/` (Lean) — `ProofCertificateFixed.lean`, `SpectralOracle.lean`, `ZMCandidates.lean`, `UORWMachine.lean` |
| Coq receipts (7) | 7 | `proofs/formal/receipts/` (Coq) — `KernelCheckNew.v`, ZM-02 CRT over ℤ |
| Isabelle receipt | 1 | `isabelle/receipt.json` (session UORW, build 9, 14 spec IDs, per-theory SHA-256) |
| QLB payload receipts | 20 records | `uorw/qlb-payloads.jdn` (payloads SHA `cb585c20`, 8,141 bytes) |
| Freeze seal | 1 | `audit/freeze-k1-k124.jdn` (SHA-256 `ae8b797f…`, 58,782 bytes) |

### 13.3 Stale receipts and source mismatches

An existing receipt is not a newly reproduced proof. The following are recorded separately:

- **Freeze seal (current).** `audit/freeze-k1-k124.jdn` records 5,774 checks, 0 failures, re-sealed after the convergence work (ledger 63 records, head `5aae6ad2`). The freeze command (`janet main.janet freeze`) fails closed on the count mismatch, as designed.
- **Coq four-file receipts (withdrawn).** The binding table's Coq "PROVED" column for `TheoremsFixed.v`, `SpectralOracle.v`, `ZMCandidates.v`, and `UORWMachine.v` is withdrawn: the files do not compile as written. Their 141 Qed-closed theorems are source-level only.
- **Isabelle receipt (current).** `isabelle/receipt.json` is current for build 9 (4fe1ad13): all 8 per-theory SHA-256 values match the committed `.thy` files.
- **Lean receipts (current).** All 27 Lean receipts verify against the current Lean sources (ok=34, bad=0 across Lean + Coq).

---

## 14. OLSL semantic lowering

OLSL (OWL–LISP Semantic Lowering) is the pipeline that turns OWL knowledge into computational representations. The maintained implementation is Janet (`main.janet` commands `ingest`, `graph`, `lower`, `wasm`, `verify`, `compare`, `replay`, `dot`) with a Lisp semantic IR (`olsl/semantic-ir.lisp`, `olsl/type-checker.lisp`) and Clojure readers (`olsl/owl-reader.clj`, `olsl/graph.clj`, `olsl/verify.clj`). The retired JavaScript and AssemblyScript build path (`olsl/build.mjs`, the old AssemblyScript engine) is not maintained; the Janet implementation is authoritative.

### 14.1 Instruction set and typed IR

The typed IR has 10 primitives, opcodes 0–9 (`olsl/semantic-ir.lisp`, `*ir-opcodes*`):

| Opcode | Primitive | Meaning |
|---|---|---|
| 0 | CONST | A constant value (number, string, symbol) |
| 1 | REF | A reference to a named individual or declaration |
| 2 | APPLY | Function application |
| 3 | BIND | Variable binding |
| 4 | ASSERT | An assertion (proposition to be checked) |
| 5 | DEPEND | A dependency edge between two nodes |
| 6 | REDUCE | A reduction step (evaluation) |
| 7 | PROJECT | A projection (field or component extraction) |
| 8 | VERIFY | A verification obligation |
| 9 | SEAL | A seal: attach a receipt and content-address the result |

The type checker (`olsl/type-checker.lisp`) rejects any IR node whose head is not a symbol in the opcode table, and checks that each node's operands have the types its opcode requires. An ill-typed IR program is rejected before any lowering runs.

### 14.2 Pipeline

**Ontology ingestion.** `olsl/owl-reader.clj` parses `zeta-mirror.owl` (1,494 triples) into typed individuals: 16 candidates with their fitness vectors, verdicts, and dependency edges, plus 136 individuals. `olsl/graph.clj` normalizes the graph (SCC condensation, topological order) and `olsl/graph-normalizer.clj` canonicalizes node identities.

**Graph extraction.** `olsl/dag-scheduler.clj` schedules the dependency DAG; `olsl/evidence-dot.clj` emits DOT for the evidence graph; `olsl/integrate.clj` interlocks the OWL graph with the GRH corpus graph (Section 7).

**Numerical constants.** The 10 zeta zeros are lowered into WASM linear memory at offset 0 (`olsl/zeta-zeros.lisp` → `olsl/zeta-zeros.wat` → `olsl/zeta-zeros.wasm`, 215 bytes, SHA-256 `79387f5eda6f501eaf3a720f5f2a479106881d8951f82836dd8b0d1edb2d93e2`). Read-back is byte-identical from the Janet lowering (`main.janet` command `wasm`).

**WASM generation and read-back checks.** `olsl/wasm-abi.clj` defines the WASM ABI (memory layout, exported functions). The generated module is read back and compared byte-for-byte against the Janet lowering; any mismatch fails the check. `olsl/verify.clj` runs 16/16 verification checks and the integration suite runs 12/12.

**Writeback.** `olsl/writeback.clj` writes SEAL receipts back into the ontology: a SEAL receipt individual is added carrying the verification result, so the ontology records what was checked and what was not. Writeback verdicts are uppercase PASS.

### 14.3 Source-to-IR-to-artifact example

From the repository, the ZM-02 CRT identity:

```
source:  zeta-mirror.owl, ZM-02, formal_expression
         "Z / (prod m_i) Z ~= prod (Z / m_i Z) for gcd(m_i, m_j) = 1"
IR:      (ASSERT (APPLY CRT (CONST (977 983 991 997))))
         (VERIFY (DEPEND ZM-02 CRT-RECONSTRUCTION))
         (SEAL (CONST 948892238557) (CONST 1111111110))
artifact: proofs/formal/lean/ProofCertificateFixed.lean (zm02_reconstruction)
          proofs/formal/coq/KernelCheckNew.v (zm02_crt_reconstruction_Z, 7 theorems)
          isabelle/UORW_Oracle.thy (ORACLE-001/002)
receipt: proofs/formal/receipts/ (Lean + Coq), isabelle/receipt.json
```

The same lowering path carries the 10 zeta zeros from the OWL's spectral seeds into `olsl/zeta-zeros.wasm` and the 16 candidates' fitness vectors into `kernels/data/graph-data.janet`.

---

## 15. UORW canonical ledger

The ledger is a content-addressed hash chain. Every artifact is identified by its SHA-256; every record carries its predecessor's digest; replay re-derives the chain from genesis. The implementation is `uorw/ledger.janet` (lifecycle), `uorw/canonical.janet` (serialization and payload schemas), `uorw/replay.janet` (replay), and `uorw/c11/` (the C11 byte-level hashing contract).

### 15.1 The 113-byte binary envelope

Every record is hashed as a fixed 113-byte envelope, big-endian where numeric (`uorw/c11/chain.h`, `UORW_ENVELOPE_SIZE` = 113):

| Field | Offset | Size | Contents |
|---|---|---|---|
| Domain separator | 0 | 8 | `"UORWv001"` |
| Chain identifier | 8 | 32 | Chain id (32 bytes) |
| Sequence number | 40 | 8 | Big-endian u64 |
| Record kind | 48 | 1 | Opcode 0x00–0x0A |
| Previous digest | 49 | 32 | Previous entry digest (zeros at genesis) |
| Payload digest | 81 | 32 | Canonical payload digest |

```
offset:  0        8                                  40       48 49
         ├────────┼──────────────────────────────────┼────────┼──┼──────────────────────────────────┼──────────────────────────────────┤
         │UORWv001│ chain identifier (32 bytes)      │ seq u64│op│ previous digest (32 bytes)     │ payload digest (32 bytes)      │
         └────────┴──────────────────────────────────┴────────┴──┴──────────────────────────────────┴──────────────────────────────────┘
         8 bytes              32 bytes                   8 bytes 1B             32 bytes                           32 bytes
```

### 15.2 The eleven record kinds

| Opcode | Kind | Required payload keys (`uorw/canonical.janet`, `payload-schemas`) |
|---|---|---|
| 0x00 | `:genesis` | `:chain`, `:version`, `:record-types` |
| 0x01 | `:artifact` | `:ref`, `:oid`, `:bytes` |
| 0x02 | `:theorem` | `:name`, `:type`, `:file`, `:line`, `:file-sha256`, `:dependencies`, `:proof-reference` |
| 0x03 | `:lemma` | `:name`, `:type`, `:dependencies` |
| 0x04 | `:embedding` | `:model`, `:dim`, `:tensor-hash`, `:shape` |
| 0x05 | `:search` | `:candidate`, `:epoch`, `:seed-index`, `:objective`, `:oracle-state`, `:seed`, `:epochs`, `:candidate-set-digest`, `:mode`, `:best-score`, `:survivors` |
| 0x06 | `:oracle` | `:proposition`, `:proof-term`, `:verdict`, `:receipt-hash`, `:method`, `:scope` |
| 0x07 | `:graph` | `:owl-sha256`, `:owl-ref`, `:triples`, `:candidates`, `:candidate-ids`, `:adjacency`, `:fitness`, `:recomputed-f`, `:score-residual`, `:seed-matrix`, `:seed-table`, `:tensor-shapes`, `:tensor-dtype` |
| 0x08 | `:wasm` | `:module-sha256`, `:bytes`, `:abi`, `:memory-layout`, `:compiler`, `:module-hex`, `:invocation-vectors`, `:expected-outputs` |
| 0x09 | `:checkpoint` | `:head`, `:objects`, `:chain-id`, `:prev-run`, `:state-digest`, `:operation` |
| 0x0A | `:rejection` | `:candidate`, `:reason`, `:counterexample` |

### 15.3 SHA-256 recurrence

Let $P_i$ be the canonical payload bytes of record $i$ and $H_i$ its entry hash. The recurrence is:

$$P_i = \mathrm{SHA256}(\mathrm{canonical\_bytes}(\mathrm{payload}_i))$$
$$H_i = \mathrm{SHA256}(\mathrm{envelope}(\mathrm{chain\_id}, i, \mathrm{opcode}_i, H_{i-1}, P_i))$$

with $H_{-1} = 0^{256}$ (zeros at genesis). The payload digest $P_i$ is the SHA-256 over the canonical payload bytes. The entry hash $H_i$ is the SHA-256 over the 113-byte envelope. The chain head is $H_{62}$ for the 63-record production chain (`5aae6ad2…`).

### 15.4 Genesis, append, continuity, checkpoint, resolution, replay

**Genesis.** A new ledger starts with a `:genesis` record carrying the chain id, the version, and the record types. A new genesis means a new ledger (`uorw/ledger.janet`). The production chain's genesis is `e9a7da23…` (worm chain) and the v1 chain id is `ceb3619f…`.

**Append preservation.** An append is admitted exactly when its sequence is tip+1 and its `prev-hash` is the tip hash (`uorw/ledger.janet`, `append-record-if-new`). Duplicates are refused. Every `prev-hash` links to the previous entry hash; verification walks the chain and fails on the first broken link.

**Predecessor continuity.** Verification checks, for every record, that `:prev-hash` equals the previous record's `:entry-hash`, starting from the zero hash at genesis. The production chain (63 records) verifies true.

**Checkpoint identity.** A `:checkpoint` record carries `:head` (the entry hash at checkpoint time), `:objects` (the object count), `:chain-id`, `:prev-run` (the previous run's checkpoint), `:state-digest`, and `:operation`. The freeze checkpoint (seq 53) carries `:head` = `6f239a5e…`, `:objects` 53, `:prev-run` `c9914e2d…`, `:state-digest` = the freeze SHA `ae8b797f…`, `:operation` `freeze-k1-k124`. Checkpoint files live in `uorw/ledger/checkpoints/`, named by their head hash.

**Artifact resolution.** An `:artifact` record carries `:ref` (a reference), `:oid` (a `sha256:` content address), and `:bytes`. Resolution is by content address: the artifact is the bytes whose SHA-256 equals the `:oid`. The freeze artifact (seq 52) carries `:oid` `sha256:ae8b797f…` and `:bytes` 58782.

**Deterministic reconstruction.** Replay (`uorw/replay.janet`) re-derives the chain from genesis and checks every predecessor digest; a replay that reproduces the committed head is identical. The production chain replays 63 records, identical, true. Hash-chain replay is record integrity, not re-execution: it does not re-run the computations. Computational replay (rebuilding the state from genesis in an empty workspace, `janet main.janet reconstruct`) is a separate, stronger check with its own obligations — it returns ADMIT or REJECT.

### 15.5 Canonical normalization rules

Canonical serialization (`uorw/canonical.janet`, `canonical-bytes`) is deterministic: keys are sorted alphabetically by their string form; each entry is u32be key-length, key bytes, u32be value-length, value bytes. The same entries in any insertion order produce identical bytes. Sequences are u32be element-count, then per element u32be length and bytes. Doubles use `%.17g` (Janet's `%q` does not round-trip doubles). The payload validator checks required presence only and never rejects extra keys; extra keys serialize into the canonical digest.

No SHA-256 injectivity is assumed, and artifact hashes alone do not prove semantic correctness. A record is evidence because its payload hash, its source digest, and its proof receipt all agree — not because a hash exists.

---

## 16. Repository navigation

Every tracked file is accounted for by subsystem. Counts are from remote main `4fe1ad13` (1,653 blobs). The large imported GRH corpus is linked by inventory, not dumped file by file.

```
universal-object-reference-worm/
├── README.md                     # this document
├── LICENSE                       # AGPL-3.0 (canonical, 661 lines)
├── LICENSE-PARR                  # Parr Source License — No AI Training v1.0 (110 lines)
├── .gitignore                    # ignored paths
├── .gitattributes                # Git attributes
├── main.janet                    # Janet CLI: verify, crt, graph, compare, lower, wasm,
│                                 #   oracle, uorw, pipeline, reconstruct, dot, freeze, help
├── build.sh                      # the only maintained build entry point (Janet)
├── verify.sh                     # fail-closed verification (5 stages)
├── pipeline.janet                # integrated pipeline
├── dot.janet                     # Graphviz DOT generation
├── zeta-mirror.owl               # ZETA-MIRROR ontology (1,494 triples, ZM-01..16)
├── original-manifest.txt         # 999 preserved originals (paths)
├── original-hashes.txt           # 999 preserved originals (SHA-256)
├── BUILD_SEQUENCE.md             # build sequence (additive)
├── ENGINE.md                     # engine documentation (additive)
├── SOVEREIGN_KNOWLEDGE_ENGINE.md # historical engine document (additive)
├── NOTICE.md                     # notices (additive)
├── SECURITY.md                   # security policy (additive)
├── audit/                        # 24 files: specs, bindings, catalog, freeze seal, QLB reports, embedding freeze
├── backend/                      # 8 files: Bifrost Lean policy (snap-os)
├── clojure/                      # 5 files: Lisp machine, resonance, Q(√5)
├── coq/                          # 28 files: original Coq sources (Capability, Dump, Machine,
│                                 #   Mutation, Proofs, World) + Qlam/LinearLemmas.v (102 lemmas)
├── dsssl-synthesis/              # 2 files: DSSSL input + Lean append certificate
├── funtan/                       # 4 files: deed-spec, language spec, lattice, test
├── graphs/                       # 22 files: 11 DOT + 11 SVG (dependency DAG, SCC, search, chain)
├── isabelle/                     # 15 files: UORW session (8 theories, receipt, build.sh)
├── janet/                        # 20 files: core Janet modules + tests (K1–K9)
├── kernels/                      # 244 files: K1–K124 modules, tests, data, lowering
├── lattice/                      # 33 files: Typed Racket lattice, ATS2, QLB table, tests, LexLean lattice
├── lean-formalization/           # 243 files: lean2m2/ (228, UniversalWord, Parr license) + skclisp/ (15, incl. WordDialectBridge wired into Skclisp.lean)
├── lisp/                         # 1 file: uor_lcf_kernel.lisp (LCF kernel)
├── m2-workstation/               # 115 files: Lean 4 → Modula-2 pipeline (m2lib 390 procs, MathIR v20, AGPL)
├── olsl/                         # 18 files: OWL–LISP semantic lowering (Janet + Lisp + Clojure)
├── pli-formalization/            # 6 files: PL/I primitive-type formalization
├── proofs/                       # 895 files: formal proofs, GRH corpus, GRH graph, receipts
│   ├── formal/                   # 69 files: Lean (7), Coq (7 + 5 .aux), Alloy (2), receipts (35)
│   ├── grh-compact/              # 807 files: imported GRH Lean corpus (Apache 2.0)
│   ├── grh-graph/                # 18 files: theorem graph, contracts, embeddings, composition, forensic
│   └── grh-oracle.owl            # GRH oracle ontology
├── qlb/                          # 7 files: QROM, oracle, Grover QASM, simulator, results
├── skclisp-formal/               # 9 files: skclisp formal artifacts + runtime Lisp
├── tests/                        # 2 files: gate negative test, pipeline replay test
├── uorw/                         # 28 files: canonical ledger, C11 envelope, replay, payloads
├── worm/                         # 9 files: worm chain (injected content, preserved, never executed)
└── worm-modula2/                 # 6 files: WORM crypto (Modula-2 + JOVIAL, FSL-1.1)
```

| Subsystem | Files | Contents |
|---|---|---|
| `proofs/grh-compact/` | 807 | Imported GRH Lean corpus (Apache 2.0, pinned `72fead10…`) |
| `proofs/grh-graph/` | 18 | Theorem graph, contracts, embeddings, composition, reports, forensic |
| `proofs/grh-oracle.owl` | 1 | GRH oracle ontology |
| `kernels/` | 244 | K1–K124 modules and tests, `data/` (GRH + graph data), `lowering/` (OWL/WASM/Lean synthesis) |
| `proofs/formal/` | 69 | Lean 7, Coq 7 (+ 5 `.aux`), Alloy 2, receipts 35, `lexlean-lattice.svg` |
| `coq/` | 28 | Original Coq sources (not the checked kernel modules) + `Qlam/LinearLemmas.v` (102 lemmas) |
| `uorw/` | 28 | Ledger, canonical serialization, C11 envelope, replay, QLB payloads/demo chain |
| `graphs/` | 22 | 11 DOT + 11 SVG from runtime state |
| `janet/` | 20 | Core Janet modules (K1–K9) and their tests |
| `olsl/` | 18 | OLSL lowering (Janet, Lisp IR, Clojure readers, WASM) |
| `audit/` | 24 | Formal spec/bindings/catalog, freeze seal, QLB reports, inventories, embedding freeze |
| `isabelle/` | 15 | UORW session: 8 theories, `build.sh`, `receipt.json`, `LEAN_TO_ISABELLE.md` |
| `lean-formalization/` | 243 | `lean2m2/` (228, UniversalWord, Parr license) + `skclisp/` (15, incl. WordDialectBridge wired into `Skclisp.lean`) |
| `m2-workstation/` | 115 | Lean 4 → Modula-2 pipeline: `lean-m2/m2lib/` (390 procs, 14 modules, incl. ModArith `Crt`), MathIR v20 generator, tools, corpus lock |
| `lattice/` | 33 | Typed Racket lattice, ATS2, QLB table, tests, LexLean lattice |
| `worm/` | 9 | Worm chain (injected content, preserved, never executed) |
| `skclisp-formal/` | 9 | skclisp formal artifacts, runtime Lisp, partition proof |
| `backend/` | 8 | Bifrost Lean policy |
| `qlb/` | 7 | QROM/oracle/Grover QASM, generator, simulator, results |
| `pli-formalization/` | 6 | PL/I primitive-type formalization |
| `worm-modula2/` | 6 | WORM crypto: `src/WORMCrypto.def/.mod` + `WORMDemo.mod` (Modula-2), `jovial/WORMJOV.jov` (JOVIAL J73/J3); FSL-1.1 |
| `clojure/` | 5 | Lisp machine, resonance (TRS over Q(√5)), Q(√5) symbolic + Z3 |
| `funtan/` | 4 | Deed-spec, language spec, lattice, test |
| `.github/` | 3 | Lean + Coq CI workflows, repo config |
| `tests/` | 2 | Gate negative test, pipeline replay test |
| `dsssl-synthesis/` | 2 | DSSSL input, Lean append certificate |
| `lisp/` | 1 | LCF kernel |
| Root files | 18 | README, LICENSE, LICENSE-PARR, `.gitignore`, `.gitattributes`, `main.janet`, `build.sh`, `verify.sh`, `pipeline.janet`, `dot.janet`, `zeta-mirror.owl`, manifests, NOTICE, SECURITY, 3 additive docs |

---

## 17. Build and reproducibility

### 17.1 Required runtime dependencies

| Dependency | Version | Purpose | Location |
|---|---|---|---|
| Janet | 1.43.1 | The root build and runtime (the only maintained build) | `~/workspace/.tools/janet-src/build/janet` |
| Racket | 8.10 | Typed Racket lattice, QLB simulator and QASM generator | `/usr/bin/racket` |
| SBCL | 2.2.9 | Common Lisp LCF kernel | system |
| SWI-Prolog | 9.0.4 | Theorem graph, contracts, composition engine | `/usr/bin/swipl` |
| Z3 | 4.8.12 | Symbolic invariant checker (`kernels/symbolic/z3-check.janet`) | `/usr/bin/z3` |

### 17.2 Formal verification dependencies

| Dependency | Version | Purpose |
|---|---|---|
| Lean | 4.34.1 | `proofs/formal/lean/` (7 files, exit 0) |
| Coq / Rocq | 8.18.0 | `proofs/formal/coq/` checked modules (exit 0) |
| Isabelle | 2026 | `isabelle/` UORW session (build 9, exit 0) |
| Alloy | 6.2.0 | `proofs/formal/alloy/qlb-composition.als` |
| ATS2 | 0.4.2 (`patscc`/`patsopt`) | `lattice/lexlean-ats.dats` (exit 0) |
| Picat | 3.3 | `kernels/symbolic/qlb-search.pi` |

### 17.3 Quantum simulation tools

| Dependency | Version | Purpose |
|---|---|---|
| Racket | 8.10 | `qlb/simulator.rkt` (exact sparse state-vector simulator), `qlb/generate-qasm.rkt` |

### 17.4 Operating system and toolchain

Linux (x86_64). The root build is Janet-based: `./build.sh` runs three steps, all Janet, no Python, no Node, no TypeScript: (1) lower the OWL ontology to `kernels/data/graph-data.janet` (`kernels/lowering/owl-lower.janet`); (2) build the zeta-zeros WASM module (`kernels/lowering/wasm-build.janet`, 215 bytes, SHA-256 `79387f5e…`); (3) run the lowering test suite (`kernels/lowering/test-lowering.janet`). The old AssemblyScript/Python/Node build is retired; `native/` scripts are preserved originals, never invoked by the build.

### 17.5 Commands

```bash
./build.sh                  # build: OWL lowering + WASM + lowering tests
./verify.sh                 # fail-closed verification, 5 stages (see below)
janet main.janet verify     # Janet runtime verification (baseline results)
janet main.janet crt        # ZM-02 CRT oracle
janet main.janet graph      # SCCs, topo order, search
janet main.janet compare    # four search baselines (zeta, sobol, random, unperturbed)
janet main.janet lower      # OWL lowering
janet main.janet wasm       # build the zeta-zeros WASM
janet main.janet oracle <sub>  # Lisp oracle (ingest, retrieve, dependencies, verify, axioms, typecheck, seal)
janet main.janet uorw <sub>    # chain lifecycle (init, verify, replay, head, trace, checkpoint)
janet main.janet pipeline   # CORPUS -> INDEX -> OWL -> LISP -> WASM -> ORACLE -> UORW -> REPLAY
janet main.janet reconstruct # rebuild state from genesis in an empty workspace (ADMIT/REJECT)
janet main.janet dot        # Graphviz DOT + SVG from runtime state (graphs/)
janet main.janet freeze     # seal the K1–K124 substrate into the UORW chain
```

`./verify.sh` has 5 stages, every stage must pass, any failure exits nonzero: (1) Janet runtime verification (`main.janet verify`); (2) structure gate — preservation 999/999 (Git reference), AGPL headers, real paren counts, key-file inventory, UORW chain, deterministic Janet test discovery (every `test-*.janet` plus `janet/test.janet`, no hardcoded list), kernel inventory derived from the discovered tests, and G01 dependency closure (no executable reference to retired files); (3) integrated pipeline (CORPUS → INDEX → OWL → LISP → WASM → ORACLE → UORW → REPLAY); (4) negative gate tests (deliberately malformed input must produce nonzero exit); (5) Isabelle2026 formal gate — the UORW session must be checked by the Isabelle kernel, fail-closed when `isabelle` is not on PATH.

### 17.6 Historical dependencies no longer required

Node, npm, Cargo, Rust, AssemblyScript, and Python are not required by the maintained build. The retired JavaScript/AssemblyScript build path (`olsl/build.mjs`, the old AssemblyScript engine) and the Rust crates (`backend/lisp-rs/`, `native/`) are preserved byte-identical on branch `preserved/original-bridge` and are not invoked by any maintained entry point. No retired Node, npm, or Cargo instructions are restored here.

---

## 18. Benchmarks and computational results

Every number below is a measured result from an executed run, with its source. External published benchmarks are separated from locally reproduced measurements.

### 18.1 Exact arithmetic

| Workload | Result | Source |
|---|---|---|
| ZM-02 CRT reconstruction | M = 948,892,238,557; (a+b) mod M = 1,111,111,110; inverses 353, 806, 379, 435 | `main.janet crt`; Lean `zm02_reconstruction`; Coq `KernelCheckNew.v` (7 theorems) |
| Golden-ratio identities (Z3, depths 0–6) | φ² = φ + 1 and φⁿ = F(n)φ + F(n−1) verified as unsat smoke tests | `kernels/symbolic/z3-check.janet` |
| TRS canonical value | ≈ 388.985128 | `clojure/sovereign/resonance.clj` |
| ATS2 e8 tensor contraction | 4,521,984 words; 268,435,456 ops; exact mod 2⁶⁴ | `lattice/lexlean-ats.dats` (`patscc` exit 0) |
| K1–K124 substrate | 126 test files, 5,774 checks, 0 failures | `audit/freeze-k1-k124.jdn` (sealed, current) |

### 18.2 Graph traversal

| Workload | Result | Source |
|---|---|---|
| GRH dependency extraction | 70,573 edges (70,563 non-self + 9 self-references); 157,817 unresolved refs | `proofs/grh-graph/REPORT.md` |
| Seed closures | [8596, 8597, 8594, 8596, 8598]; union 8,603 | `proofs/grh-graph/REPORT.md` |
| Dependency depth | Maximum 20, mean 10.716 | `proofs/grh-graph/REPORT.md` |
| Tarjan SCCs | 9,214 total; 2 nontrivial; largest 1,738 (GRH core) | `proofs/grh-graph/REPORT.md` |
| Theorem-constrained reduction | 10,957 → 6,858 survivors (branching 6.4429 → 5.0357); interlocked 10,973 → 6,868 survivors, 3 open, 4,102 pruned | `proofs/grh-graph/REPORT.md` |
| ZETA-MIRROR dependency graph | 13 SCCs; topo order [0 1 3 4 5 7 8 9 10 11 12 2 6] | `zeta-mirror.owl`, `kernels/runtime/graph.janet` |

### 18.3 FCA enumeration

| Workload | Result | Source |
|---|---|---|
| QLB lattice | 93 objects, 19 attributes, 43 concepts, 93 Hasse edges | `lattice/qlb.rkt`, `lattice/test-qlb.rkt` (exit 0) |
| Racket lattice smoke test | 8 concepts on the contranominal scale; 0 failures | `lattice/test-lattice.rkt` (exit 0) |
| Hasse cover extraction | 4 boundary edges on the 6-classification chain (9→13, 12→13, 10→11, 3→4) | `lattice/test-hasse.rkt` (exit 0) |
| Spectral weights (chain) | C5 0.478, C0 ~0 | `lattice/lexlean-chain.rkt` (exit 0) |

### 18.4 WASM lowering

| Workload | Result | Source |
|---|---|---|
| Zeta-zeros WASM module | 215 bytes; SHA-256 `79387f5eda6f501eaf3a720f5f2a479106881d8951f82836dd8b0d1edb2d93e2`; read back byte-identical from the Janet lowering | `olsl/zeta-zeros.wasm`, `main.janet wasm` |
| OLSL verification | 16/16 checks; integration 12/12 | `olsl/verify.clj` |
| GRH declaration indexing | 68/68 independent checks; corpus untouched | `kernels/data/grh-theorem-data.janet` |

### 18.5 QROM resources

| Workload | Result | Source |
|---|---|---|
| `qlb/qrom.qasm` | 1,220 gates, depth 660, 4,631 Toffolis (derived) | `qlb/simulation-results.md` |
| `qlb/oracle.qasm` | 2,370 gates, depth 1,266, 9,264 Toffolis (derived) | `qlb/simulation-results.md` |
| `qlb/grover.qasm` | 18,426 gates, depth 9,921, 69,556 Toffolis (derived) | `qlb/simulation-results.md` |
| Grover simulation | P(ordinal 89) = 0.9998420611002559 (predicted 0.999842061100267, diff 1.1e-14); 1.46 s sparse run | `qlb/simulator.rkt` |
| Simulator self-test | 25/25 checks PASS | `racket simulator.rkt --self-test` (exit 0) |
| Classical vs quantum | 93 six-bit comparisons (exact, P=1.0) vs 18,426 gates (P=0.99984) | `qlb/simulation-results.md` §6 |

### 18.6 Symbolic synthesis

| Workload | Result | Source |
|---|---|---|
| Composition demo (`uc_demo`) | trace_identity COMPOSED (nodes 1, 0 open hypotheses, NOVEL); hilbert_polya_rh CONJECTURE (nodes 4); cubic_ramanujan CONJECTURE (nodes 4) | `proofs/grh-graph/uorw-compose.pl` |
| Trace identity Z3 check (n=3) | `unsat` (holds for that instance; not a formal proof) | `proofs/grh-graph/uc-trace-phi3.smt2` |
| Contract composition | `[k110, k111]` passes; reversed `[k111, k110]` fails; `[k88, k89, k124]` fails; `[k88, k124]`, `[k40, k41, k48]`, `[k16, k17]`, `[k52, k51]` pass | `proofs/grh-graph/uorw-compose.pl` |
| K111 Lean synthesis | Generated Lean for n=0..3 compiles under Lean 4.34.1 exit 0, standard axioms only, no sorryAx; test 36/36 | `kernels/lowering/lean-synthesizer.janet` |
| Search baselines (12 epochs) | zeta ZM-01 0.9605851361647086; sobol ZM-06 0.9484129583333292; random ZM-06 0.958571230962725; unperturbed ZM-01 0.96896; 0 survivors in common | `kernels/runtime/search-baselines.janet` |

### 18.7 Formal proof checking

| Workload | Result | Source |
|---|---|---|
| Isabelle UORW session (build 9) | Exit 0, 1:53 elapsed, 1 thread; 8 theories at 100% (Canon 87.5s, Pipeline 2.4s, Machine 2.6s, Oracle 2.4s, Quarantine 8.1s, Search 0.7s, UORW 1.2s) | `isabelle/receipt.json` |
| Lean CI | Run 46129623297 SUCCESS (all 6 Lean files then present compiled in CI) | `.github/workflows/verify-lean-proofs.yml` |
| Coq CI | Run 46129744647 SUCCESS (workflow PATH fix); latest run 46130549751 FAILED (false positive, see §19) | `.github/workflows/rocq_kernel_verification.yml` |
| Lean local | 7 files, all exit 0, no sorry | `proofs/formal/lean/` |
| Coq local | 3 checked modules exit 0, zero axioms | `proofs/formal/coq/` |
| Receipts | 34 receipts, ok=34 bad=0 | `proofs/formal/receipts/` |

### 18.8 External published benchmarks

No external published benchmark is reproduced in this repository. The tensor benchmark numbers cited in the compiler manifest's source records (Hologram, UOR-Matmul, UOR-R4) are documented claims from claimed sources, not locally measured results: no Hologram, UOR-Matmul, or UOR-R4 source exists on this host, and no `just bench` or `cargo bench` run has been performed here. The manifest (`lattice/compiler_manifest.rkt`) is the authoritative spec; the repos are claims. When source locations are provided, the benchmarks will be run for real and reported as locally reproduced measurements.

### 18.9 LexLean comparison (measured)

A measured comparison against `R4-Laboratories/lexlean` (formerly
`UOR-Foundation/LexLean`; principal author Alex Flom; Apache-2.0), at main
`8d3ab0a5`, versus this repo at main `3aad0ac`. Every number is a
recomputation from the GitHub API and the git histories — a full recount
over the 1,714 non-merge commits for LexLean (629 merges counted as 0),
not a cached stats endpoint. Full table: `audit/lexlean-benchmark.md`.

| repo | commits | additions | deletions | net kept | churn |
|---|---:|---:|---:|---:|---:|
| LexLean | 1,714 non-merge* | 152,268,634 | 143,386,403 | 8,882,231 | **33.29** |
| this repo | 55 | 645,951 | 162,616 | 483,335 | **1.67** |

\* 1,714 non-merge commits; 2,343 total including 629 merges counted as 0.
LexLean deletes 94.17 of every 100 lines it adds; this repo deletes 25.18.
Of LexLean's additions, 90.2% are doc/fixture/CI and 2.4% are source/proof
(7.3% unbucketed, 162 commits past the 3,000-file pagination ceiling); of
this repo's, 88.4% are source/proof. LexLean's most-touched file is
`SPEC.md` at 513 touches (top five are all Markdown, 1,878 touches);
this repo's is `isabelle/UORW_Canon.thy` at 9. LexLean has 3 of 60
extracted invariants kernel-verified; this repo's freeze seal is 5,774
checks, 0 failures.

---

## 19. Verification status and research boundaries

Current status at remote main `4fe1ad13`. No blanket production claim is made: the acceptance criteria are a green full `./verify.sh` run, a current freeze seal, and all delivered work verified and pushed. Those are not all met.

| Component | Status | Evidence |
|---|---|---|
| K1–K124 substrate | Verified | 126 test files, 5,774 checks, 0 failures |
| Typed Racket lattice | Verified | All modules exit 0 (Racket 8.10) |
| ATS2 lattice + tensor layer | Verified | `patscc` exit 0; negative test correctly rejected |
| Lisp LCF kernel | Verified | SBCL 2.2.9 exit 0 |
| Lean (7 files) | Verified | All exit 0, no sorry; CI run 46129623297 SUCCESS |
| Coq (3 checked modules) | Verified | All exit 0, zero axioms |
| Isabelle UORW session (build 9) | Verified | Exit 0, 1:53; 14 of 19 spec IDs proved |
| QLB | Verified | All parts measured; simulator 25/25; Lean/Coq exit 0 |
| UORW ledger | Verified | 63 records, head `5aae6ad2…`, verified true; replay identical true |
| OLSL lowering | Verified | 16/16 checks; integration 12/12; WASM read-back byte-identical |
| GRH declaration index | Verified | 68/68 independent checks |
| 34 formal receipts | Verified | ok=34, bad=0 |
| Freeze seal | Sealed | Records 5,774 checks, 0 failures; ledger 63 records, head `5aae6ad2…` |
| Full `./verify.sh` | Verified | Last full run finished exit=0 (all 5 stages green: Janet, structure gate, pipeline, negative gate 6/6, Isabelle2026 UORW session verified) |
| Z3 checker | Open | 95 PASS / 2 FAIL, does not complete at CHAIN-02 (hangs); the 11 Q(√5) identities remain `:z3-pending` |
| Embeddings | Resolved | `REFERENCE_COMPARE=PASS` (0 of 16 candidates mismatch, 0 diff coords; golden reference v2, SHA-256 `bbd3f51f…`; independent Janet derivation 1870/1870) |
| Coq CI | Fixed in workflow, CI re-run pending | The forbidden-term grep in `rocq_kernel_verification.yml` is anchored to line start; it no longer matches the `No Admitted, no admit, no Abort, no Axiom` header comments in `LexleanLattice.v` line 21 and four other files. Verified locally: grep exit 1 (no matches) over `proofs/formal/coq/`. The old unanchored grep matched 8 comment lines (the false positive in run 46130549751). CI has not re-run since the fix. |
| Production chain computational ADMIT | Open | Does not computationally ADMIT (pre-existing step-6 digest mismatch `6dc6c486…` ≠ `ae8b797f…`); hash-chain verify passes |
| Isabelle CANON-001/002/003, REF-001, REPLAY-001 | Unverified | Canonical half blocked on `decVal` unfolding; loop round-trips proved, composition not |
| Grover success-probability bound | Conjecture | Labelled conjecture in Lean and Coq (needs real analysis, no Mathlib) |
| QASM conformance | Open | `.qasm` files not checked with an independent OpenQASM 3 parser; no gate-level conformance check against the Lean QROM formalization |
| GRH corpus | Unverified by kernel | Needs Lean v4.35.0 + Mathlib + ~24 GB RAM; host has ~7 GB |
| ZM-03/04/05/06/08/09 | Unverified | Need Real/measure/graph theory |
| ZM-14, ZM-16 | Unresolved | No theorem claimed |
| ZM-15 (claimed direction) | Unresolved | Only the contrapositive is proved |
| Coq 4 large files | Do not compile | `TheoremsFixed.v`, `SpectralOracle.v`, `ZMCandidates.v`, `UORWMachine.v`; source-level only |
| K64 vs K41 consolidation | Undecided | Needs an equivalence decision; do not consolidate without evidence |
| K100 | Excluded-stub | Original returns empty placeholders |
| K68–K70 | Excluded | Injected worm runtime, quarantined, never executed |

---

## 20. Historical preservation and attribution

**The 999-file preservation inventory.** The original bridge repository (999 files) is preserved byte-identical on branch `preserved/original-bridge` (at `50bd20f`), with a path manifest (`original-manifest.txt`) and a SHA-256 manifest (`original-hashes.txt`) at the repository root. Preservation is verified by hash: 999/999 present, 999/999 SHA-256 match, 0 missing, 0 mismatches. The active tree need not contain all 999 files; the branch is the recovery source. Never edit a manifest-listed original in place — repairs go to new files with provenance. Suspected malicious files are preserved without running them.

**Six provenances.** Every file in the tree is one of:

| Provenance | Description | License |
|---|---|---|
| Original sources | The 999 preserved bridge files (branch `preserved/original-bridge`) | As originally licensed; the preserved originals carry no AGPL headers and are exempt from the header gate |
| Migrated computational implementations | The Janet kernels (K1–K124), the Racket lattice, the LCF kernel, the OLSL lowering, the ledger | AGPL-3.0-only (root LICENSE + headers) |
| Generated artifacts | `uorw-embeddings-out.pl`, `uc-trace-phi3.smt2`, the QASM circuits, the WASM module, DOT/SVG diagrams, `uorw/ledger/*` | Generated data; exempt from the header gate where applicable |
| Imported mathematical corpora | `proofs/grh-compact/` (807 Lean files) | Apache 2.0, preserved as-is |
| Imported library | `lean-formalization/lean2m2/` (UniversalWord, 201 Lean files) | Parr Source License — No AI Training v1.0, preserved as-is; its own `License` file stays intact |
| Imported library | `m2-workstation/` (Lean 4 → Modula-2 pipeline, 115 files: m2lib 390 procs + MathIR v20 + tools) | AGPL-3.0-only, preserved as-is; its own `LICENSE` stays intact; `Crt` in `ModArith` (non-coprime moduli) matches the UORW CRT kernel (`kernels/arithmetic/crt.janet`, moduli 977·983·991·997) |
| Imported library | `worm-modula2/` (WORM crypto, 6 files: Modula-2 + JOVIAL) | Functional Source License v1.1 (FSL-1.1), preserved as-is; its own `LICENSE` stays intact; exempt from the AGPL header gate |

**Author attribution.** The repository is authored by AHMADALIPARR. The HolyC core in `vm-abi/` (in the sibling monorepo) and the HolyC mini-interpreter (K58, `kernels/symbolic/holyc-interp.janet`) are his code, written in HolyC, a programming language. The `uorw/ledger/*` generated data and the `proofs/grh-compact/` corpus are attributed to their respective sources as documented in Section 7 and above. No retired code is reintroduced to make historical documentation examples work.

---

## 21. License and citation

**License.** This repository is dual-licensed under the GNU Affero General Public License v3.0 only OR the Parr Source License — No AI Training, Version 1.0. The canonical AGPL-3.0-only text is at [LICENSE](LICENSE) (661 lines); the Parr license text is at [LICENSE-PARR](LICENSE-PARR) (110 lines). You may use, copy, modify, and redistribute the repository under either license. Every file that can take one carries an AGPL-3.0-only header (`Copyright (C) 2026 AHMADALIPARR`, `SPDX-License-Identifier: AGPL-3.0-only`). The only exceptions are the preserved originals (no headers, exempt), the imported GRH corpus (Apache 2.0, preserved as-is), the imported Lean2M2 library (`lean-formalization/lean2m2/`, Parr Source License, preserved as-is), the imported worm-modula2 library (`worm-modula2/`, Functional Source License v1.1, preserved as-is; its files carry no AGPL header by design), and generated data (`uorw/ledger/*`, exempt).

**Citation.** To cite this repository:

```
Universal Object Reference Worm. AHMADALIPARR, 2026.
https://github.com/AHMADALIPARR/universal-object-reference-worm
```

**Mathematical references.** The system builds on: the Riemann hypothesis and the Generalized Riemann Hypothesis (the imported corpus, `proofs/grh-compact/`); the Chinese remainder theorem (ZM-02); Formal Concept Analysis (Ganter & Wille, *Formal Concept Analysis*, 1999) for the lattice, Galois closure, and NextClosure; the Boyer-Moore applicative model for the LCF kernel; Hoare logic for contract composition; and Grover's algorithm with QROM for the quantum lemma index. No publications, affiliations, or contributors are invented here; the references above are the established literature the implementation draws on, not claims of authorship.

**Upstream attribution.** The GRH corpus (`proofs/grh-compact/`) is an imported Lean corpus, pinned at `72fead102f663d5c7a407964a13dc0cf9d977207`, under Apache 2.0. The Z3 checker design draws on the z3test extraction blueprint (Microsoft, MIT) — the blueprint only; no z3test file is placed in the tree. The Isabelle session, Lean proofs, and Coq proofs in this repository are original work.

**Documentation.** The primary references inside the repository are: `audit/formal-spec.md` (19 spec IDs), `audit/formal-bindings.md` (proof bindings), `audit/formal-catalog.md` (complete catalog, 34 receipts), `audit/freeze-k1-k124.jdn` (freeze seal), `audit/qlb-report.md` (QLB), `audit/qlb-extraction.md` (QLB lemma table), `proofs/grh-graph/REPORT.md` (GRH graph and oracle), `isabelle/LEAN_TO_ISABELLE.md` (Lean-to-Isabelle bindings), `isabelle/receipt.json` (Isabelle session receipt), `qlb/simulation-results.md` (QROM and Grover measurements), and `ENGINE.md` / `BUILD_SEQUENCE.md` (additive engine documentation).
