#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; QLB canonical lemma table (Part 1: extraction + FCA + Racket lattice).
;; One row per extracted object: the 60 rows of audit/lexlean-invariants.md
;; (QLB-001..QLB-060, carried verbatim, same file/line/kind) plus 33 new
;; rows found in this pass (QLB-061..QLB-093, see audit/qlb-extraction.md).
;;
;; Field conventions (see audit/qlb-extraction.md §1):
;;   repo  = the system the object concerns (not necessarily where the
;;           record was read); file = where the record was actually read.
;;   revision = pinned SHA, "working-tree" (Ahmad's in-repo reference
;;           files), "manifest-record" (lattice/compiler_manifest.rkt
;;           SourceModule records), or "lcf-model" (the LCF Boyer-Moore
;;           applicative model in lisp/uor_lcf_kernel.lisp).
;;   kind  = (a) implemented behavior, (b) documented claim,
;;           (c) proposed milestone, (d) measured result,
;;           (e) kernel-verified proposition, undetermined.
;;   mask  = the 6 invariant bits (0 linearity, 1 symmetry,
;;           2 rank-preserving, 3 norm-preserving, 4 group-equivariant,
;;           5 contraction-assoc). A bit in mask is a RECORDED association
;;           only. A bit is EARNED (certified) only when lcf-thm is present:
;;           the Racket mask comparison establishes COMPATIBILITY between
;;           registered invariant sets; the LCF thm is the SEMANTIC PROOF
;;           that an implementation actually preserves those invariants.
;;           A certified FCA bit is earned ONLY by an LCF thm, never by a
;;           mask alone.
;;   lcf-thm = the LCF theorem (symbol) minting the certified bits, or #f.
;;           Only four rows carry one, and all four are theorems about the
;;           Boyer-Moore applicative MODEL, not about absent Rust source.
;;   concept-index / address: canonical address = the lectic index of the
;;           lemma's own object-concept (closure of its FCA row); address
;;           equals concept-index. Verified by lattice/qlb.rkt, which
;;           recomputes both and fails if the stored values differ.
;; Hologram / UOR-Matmul / UOR-R4 rows (QLB-083..QLB-092): Ahmad confirmed
;; 2026-11-28 ~02:17 PST that the manifest is the authoritative spec source
;; for those three; the repos themselves are CLAIMS, so these rows are kind
;; (b) documented claim, never (a). No Rust source for them exists on this
;; host and none is claimed to have been extracted.

(provide qlb-lemmas qlb-lemma-count
         (struct-out qlb-lemma))

(struct qlb-lemma
  ([id            : Symbol]
   [name          : String]
   [repo          : Symbol]   ; lexlean | prismpm | lexlean-mcp | compression
                              ; | hologram | uor-matmul | uor-r4
   [file          : String]
   [line          : (U Natural False)]
   [revision      : String]
   [kind          : Symbol]   ; a | b | c | d | e | undetermined
   [mask          : Fixnum]   ; 0..63, the 6 invariant bits
   [lcf-thm       : (U Symbol False)]
   [concept-index : Natural]  ; lectic order, computed by lattice/qlb.rkt
   [address       : Natural]) ; canonical QROM address = concept-index
  #:transparent)

(define LEXLEAN-REV : String "8d3ab0a55a3d4ac6357403c03760e79c5d22f64a")
(define PRISM-REV : String "93f5640c6014c9a4700ec5f5c0069b3f6e50d444")
(define MCP-REV : String "bea7b6dc4cac540b653e13e995b0ddcc320e0b55")
(define COMP-REV : String "f3587217f2a6ee41ee096a0573f18f38221957a8")

(define qlb-lemmas : (Listof qlb-lemma)
  (list
   ;; --- Prior 60 rows, carried verbatim from audit/lexlean-invariants.md ---
   (qlb-lemma 'QLB-001 "R-01 lattice.rkt inductive constraints (RegId/ClaimState/BuildState/VerifiedIssue/BotTrash)" 'lexlean "lattice/lattice.rkt" 21 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-002 "R-02 classify-inductive dispatch (SpecMet+Passed->Verified, Open->Tracked, SpecMet+Failed->BotTrash)" 'lexlean "lattice/lattice.rkt" 62 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-003 "R-03 bitwise Galois closure over 60-bit FxVector words (WORD-MASK/intent-up/extent-down/galois-close)" 'lexlean "lattice/lattice.rkt" 79 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-004 "R-04 sparse Jaccard-lattice kernel + spectral power iteration (25 iters)" 'lexlean "lattice/lattice.rkt" 119 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-005 "R-05 NextClosure bitset base (Concept/words-for/last-word-mask/make-full-intent/bit-set?)" 'lexlean "lattice/next-closure.rkt" 16 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-006 "R-06 Galois operators + NextClosure (close-intent/all-concepts, lectic order)" 'lexlean "lattice/next-closure.rkt" 61 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-007 "R-07 Common Lisp reference primitives (issue-atom/classify/galois-close c(A)=(A up) down)" 'lexlean "~/workspace/.scratch/zeta/lexlean-lisp-primitives.lisp" 8 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-008 "R-08 Lean indexed inductive ValidIssue (RegId -> ClaimState -> BuildState -> Type), classify to .error" 'lexlean "proofs/formal/lean/LatticeIssue.lean" 9 "working-tree" 'a 0 #f 37 37)
   (qlb-lemma 'QLB-009 "R-09 typecheck status of lattice.rkt and next-closure.rkt (UNVERIFIED at extraction time)" 'lexlean "" #f "working-tree" 'undetermined 0 #f 9 9)
   (qlb-lemma 'QLB-010 "L-01 named-root LCNF extraction (lcnf.rs, Lean.Compiler.LCNF.toDecl, base phase only)" 'lexlean "crates/lexlean/src/production/lcnf.rs" 1 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-011 "L-02 LCNF conformance renderer + registry (lcnf_adapter/lcnf_extract/lcnf_registry.rs)" 'lexlean "crates/conformance/src/lcnf_adapter.rs" #f LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-012 "L-03 LCNF tooling project + closed registry (Extract.lex.tex 15031 lines, registry.json 9408 lines)" 'lexlean "language/lcnf-1.2/tooling/lean-toolchain" 1 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-013 "L-04 normative LCNF boundary SPEC 22.10 (adapter is only Lean run; LEAN-LCNF-4-32-2 external authority)" 'lexlean "SPEC.md" 10472 LEXLEAN-REV 'b 0 #f 31 31)
   (qlb-lemma 'QLB-014 "L-05 lexlean verify (pinned Lean 4.32.2, leanchecker replay, #print axioms audit, attestation)" 'lexlean "README.md" 59 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-015 "L-06 conformance contract SPEC 1 (8 conditions for conformance)" 'lexlean "SPEC.md" 14 LEXLEAN-REV 'b 0 #f 31 31)
   (qlb-lemma 'QLB-016 "L-07 conformance registry model/ids.toml (519 ids, SPEC 31 byte-for-byte)" 'lexlean "model/ids.toml" #f LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-017 "L-08 measured conformance_rp_20 passed in 16s (WSL2), 30 runtime build files identical" 'lexlean "VERIFICATION.md" 56 LEXLEAN-REV 'd 0 #f 18 18)
   (qlb-lemma 'QLB-018 "L-09 measured compilation run 41.22s (helper tests without Lean work)" 'lexlean "VERIFICATION.md" 223 LEXLEAN-REV 'd 0 #f 18 18)
   (qlb-lemma 'QLB-019 "L-10 version honesty (0.1.0 initial, 1.0.0 first full-spec release; cargo xtask release-check)" 'lexlean "README.md" #f LEXLEAN-REV 'b 0 #f 31 31)
   (qlb-lemma 'QLB-020 "L-11 release 1.0.0 satisfying complete specification (just release refused until 1.0.0)" 'lexlean "VERIFICATION.md" 31 LEXLEAN-REV 'c 0 #f 23 23)
   (qlb-lemma 'QLB-021 "L-12 wasm-prover splitUnchanged: inductive family never split, kernel verdict reuse only if identical" 'lexlean "lean/wasm-prover/driver/Elab.lean" 129 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-022 "L-13 every 31 conformance ID at level build, lexlean verify attestation, recomputed by conformance_vr_14" 'lexlean "VERIFICATION.md" 33 LEXLEAN-REV 'e 0 #f 13 13)
   (qlb-lemma 'QLB-023 "L-14 pinned Lean toolchain leanprover/lean4:v4.32.2" 'lexlean "lean-toolchain" 1 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-024 "L-15 compiler crate layout (api/artifact/backend/calculus/elaborate/grammar/ir/lexicon/production/verify/gnaf/surface/source)" 'lexlean "crates/lexlean/src/" #f LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-025 "L-16 checked examples under pinned toolchain (README claim; examples/ not inspected)" 'lexlean "README.md" #f LEXLEAN-REV 'b 0 #f 31 31)
   (qlb-lemma 'QLB-026 "M-01 one capability built: Unicode 17.0.0 NFC decision (#25), NF-01..NF-15, path admission" 'lexlean-mcp "README.md" 27 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-027 "M-02 AC-07 fixture register FX-01..FX-08: 298 negative fixtures, 285 reach a tool" 'lexlean-mcp "README.md" 30 MCP-REV 'd 0 #f 16 16)
   (qlb-lemma 'QLB-028 "M-03 engine tools TL-01..TL-09, tool result byte-equal to lexlean CLI stdout (command_result_json)" 'lexlean-mcp "TOOLS.md" 3 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-029 "M-04 observability model OB-01..OB-10 modeled; nothing emitted, no alert fires yet" 'lexlean-mcp "README.md" 33 MCP-REV 'b 0 #f 29 29)
   (qlb-lemma 'QLB-030 "M-05 not built yet: store, host adapter, gateway binary, stdio/MCP Apps/remote deployment" 'lexlean-mcp "README.md" 39 MCP-REV 'c 0 #f 21 21)
   (qlb-lemma 'QLB-031 "M-06 one threat-model measurement executed: R5 path escape (#14), NF-09/NF-12/DL-01..DL-04, SM-01" 'lexlean-mcp "README.md" 63 MCP-REV 'd 0 #f 16 16)
   (qlb-lemma 'QLB-032 "M-07 two quality-model measures executed (#15): Q2 33 public functions, Q8 86 diagnostic codes" 'lexlean-mcp "README.md" 67 MCP-REV 'd 0 #f 16 16)
   (qlb-lemma 'QLB-033 "M-08 lexlean verify accepts product model with exact axiom policy on every declaration" 'lexlean-mcp "README.md" 48 MCP-REV 'e 0 #f 12 12)
   (qlb-lemma 'QLB-034 "M-09 pinned LexLean lexlean.lock (language 1.2, lean_toolchain v4.32.1)" 'lexlean-mcp "lexlean.lock" 1 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-035 "M-10 pinned SDK prismpm.lock 0.3.0; just vv and prismpm check pass on it" 'lexlean-mcp "prismpm.lock" #f MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-036 "M-11 conformance register from model/ids.toml (252 ids); CONFORMANCE.md @generated" 'lexlean-mcp "CONFORMANCE.md" 1 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-037 "M-12 honesty levels some-true/build/open semantics" 'lexlean-mcp "CONFORMANCE.md" 10 MCP-REV 'b 0 #f 29 29)
   (qlb-lemma 'QLB-038 "M-13 implemented crates (nfc-oracle/nfc-tables/quality-map/negative-fixtures/conformance/model/build-id)" 'lexlean-mcp "crates/" #f MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-039 "M-14 v0.1.0 tracked in #20 with upstream dependencies (LexLean/PrismPM/UOR template/MCP)" 'lexlean-mcp "README.md" 74 MCP-REV 'c 0 #f 21 21)
   (qlb-lemma 'QLB-040 "P-01 EX-01 lean4-prod exports compilable LCNF from LexLean-generated Lean modules (level build)" 'prismpm "SPEC.md" 4629 PRISM-REV 'b 0 #f 30 30)
   (qlb-lemma 'QLB-041 "P-02 model pipeline (.lex.tex graph -> snapshot+Lean -> checks -> named verified roots -> generators)" 'prismpm "README.md" #f PRISM-REV 'b 0 #f 30 30)
   (qlb-lemma 'QLB-042 "P-03 v0.4.0 production SDK release acceptance INCOMPLETE (six obligations mandatory)" 'prismpm "RELEASE-STATUS.md" 3 PRISM-REV 'c 0 #f 22 22)
   (qlb-lemma 'QLB-043 "P-04 measured PR #48 first just vv passed all 15 gates (rev 08861e3); second run cancelled at 6h limit" 'prismpm "RELEASE-STATUS.md" 11 PRISM-REV 'd 0 #f 17 17)
   (qlb-lemma 'QLB-044 "P-05 measured guest/binary-profile branch: HO-49/HO-50 6 passed each, lib 168 passed, npm 142/264/86" 'prismpm "VERIFICATION.md" 4 PRISM-REV 'd 0 #f 17 17)
   (qlb-lemma 'QLB-045 "P-06 verification requirements VR-01..VR-12 SPEC 8 (kernel/leanchecker/empty-axiom audit)" 'prismpm "SPEC.md" 4639 PRISM-REV 'b 0 #f 30 30)
   (qlb-lemma 'QLB-046 "P-07 pinned LexLean lexlean.lock (language 1.2, lean_toolchain v4.32.2, compiler_semantics 4b3ed237...)" 'prismpm "lexlean.lock" 1 PRISM-REV 'a 0 #f 36 36)
   (qlb-lemma 'QLB-047 "P-08 implemented workspace crates (conformance/model/prismpm) and SDK npm packages" 'prismpm "crates/" #f PRISM-REV 'a 0 #f 36 36)
   (qlb-lemma 'QLB-048 "P-09 SPEC.md:1361 cites LCNF adapter path language/lcnf-1.2/tooling/src absent from tree (discrepancy)" 'prismpm "SPEC.md" 1361 PRISM-REV 'undetermined 0 #f 8 8)
   (qlb-lemma 'QLB-049 "P-10 Foundry/Browser profile/crates.io publication still open (PP2011 closed; publication deferred)" 'prismpm "RELEASE-STATUS.md" 17 PRISM-REV 'c 0 #f 22 22)
   (qlb-lemma 'QLB-050 "C-01 shipped product: uorc CLI, uorc Rust library, WASM client on GitHub Pages" 'compression "README.md" 17 COMP-REV 'a 0 #f 34 34)
   (qlb-lemma 'QLB-051 "C-02 encoder behavior: per-frame context-mixing coder portfolio, reference frames, raw archive fallback" 'compression "README.md" 17 COMP-REV 'a 0 #f 34 34)
   (qlb-lemma 'QLB-052 "C-03 coding rules are LexLean definitions exported to certified Rust; native ports byte-identical" 'compression "README.md" 17 COMP-REV 'b 0 #f 28 28)
   (qlb-lemma 'QLB-053 "C-04 ULEB128 axiom policy: computational entry points empty axioms; proofs carry exact kernel-audited subset" 'compression "UORC-VARINT.md" 10 COMP-REV 'e 0 #f 11 11)
   (qlb-lemma 'QLB-054 "C-05 ULEB128 codec: shortest ULEB128, at most 10 bytes, u64 domain, per-byte error order" 'compression "UORC-VARINT.md" 12 COMP-REV 'a 0 #f 34 34)
   (qlb-lemma 'QLB-055 "C-06 evidence classification: 11 evidence kinds with levels and research dispositions" 'compression "README.md" #f COMP-REV 'b 0 #f 28 28)
   (qlb-lemma 'QLB-056 "C-07 research dispositions UC-PERF-01 measured_target_unmet, UC-REC-01 not_measured" 'compression "README.md" 65 COMP-REV 'd 0 #f 15 15)
   (qlb-lemma 'QLB-057 "C-08 external record acceptance only when external authority accepts; record status open" 'compression "README.md" #f COMP-REV 'c 0 #f 20 20)
   (qlb-lemma 'QLB-058 "C-09 pinned LexLean lexlean.lock v4.32.1; lexlean.pin.json c06c769c (branch claude/export-parallel-store-2)" 'compression "lexlean.lock" 1 COMP-REV 'a 0 #f 34 34)
   (qlb-lemma 'QLB-059 "C-10 implemented crates (conformance/engine/figures/frontier/model/uorc/uorc-wasm); LexLean src/Uorc" 'compression "crates/" #f COMP-REV 'a 0 #f 34 34)
   (qlb-lemma 'QLB-060 "C-11 benchmark numbers (ratios, timings) for UC-PERF-01 not found in inspected text" 'compression "" #f COMP-REV 'undetermined 0 #f 7 7)
   ;; --- 33 new rows found in this pass (audit/qlb-extraction.md) ---
   (qlb-lemma 'QLB-061 "X-01 kindOf: declaration-kind classifier (axiom/def/theorem/opaque/quot/inductive/ctor/rec)" 'lexlean "lean/wasm-prover/driver/Elab.lean" 10 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-062 "X-02 axiomsOf: axiom collection via collectAxioms, sorted by name" 'lexlean "lean/wasm-prover/driver/Elab.lean" 16 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-063 "X-03 one: elaborate module, write .olean, replay every added declaration into fresh kernel env" 'lexlean "lean/wasm-prover/driver/Elab.lean" 21 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-064 "X-04 checkStored: stored-result check, replay constants into fresh kernel env over imports" 'lexlean "lean/wasm-prover/driver/Elab.lean" 55 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-065 "X-05 Resident structure: keys/snaps/bases/verdicts/accepted hash maps for kernel verdicts" 'lexlean "lean/wasm-prover/driver/Elab.lean" 103 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-066 "X-06 kernelAdd: opaque extern lean_environment_add, unchecked kernel-environment insert" 'lexlean "lean/wasm-prover/driver/Elab.lean" 113 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-067 "X-07 sameConst: declaration identity incl. inductive numParams/numIndices/ctors, ctor induct/cidx" 'lexlean "lean/wasm-prover/driver/Elab.lean" 117 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-068 "X-08 SymList main: extern symbol table for Init/Std/Lean (boxed + mangled + export names)" 'lexlean "lean/wasm-prover/driver/SymList.lean" 10 LEXLEAN-REV 'a 0 #f 37 37)
   (qlb-lemma 'QLB-069 "X-09 int_tensor closed schema: int8..uint64, nonempty shape at most 16 extents, row-major, W.decoded theorem" 'lexlean "SPEC.md" 3451 LEXLEAN-REV 'b 0 #f 31 31)
   (qlb-lemma 'QLB-070 "X-10 tensorMatches decoder + generated sound/complete theorems C.<predicate>_sound/complete, E.<theorem>" 'lexlean "SPEC.md" 3726 LEXLEAN-REV 'b 0 #f 31 31)
   (qlb-lemma 'QLB-071 "X-11 canonical Holo contract (README 3): exports byte-identical kernel.ir/roots.json/coverage.json" 'prismpm "README.md" 310 PRISM-REV 'b 0 #f 30 30)
   (qlb-lemma 'QLB-072 "X-12 vendored lean4-prod upstream (vendor/lean4-prod, ADR 006)" 'prismpm "vendor/lean4-prod" #f PRISM-REV 'a 0 #f 36 36)
   (qlb-lemma 'QLB-073 "X-13 stdlib LexLean sources: 115 .lex.tex files under stdlib/src (Foundation incl. Holo/Browser)" 'prismpm "stdlib/src" #f PRISM-REV 'a 0 #f 36 36)
   (qlb-lemma 'QLB-074 "X-14 prod-ir parses entire LCNF file; prod-codegen generates byte-identical Rust twice" 'prismpm "SPEC.md" 1193 PRISM-REV 'b 0 #f 30 30)
   (qlb-lemma 'QLB-075 "X-15 strict binary Hologram v4 fat archive, validated/executed with pinned Hologram Live oracle" 'prismpm "README.md" 106 PRISM-REV 'b 0 #f 30 30)
   (qlb-lemma 'QLB-076 "X-16 Admission Refusal inductive (lexlean-mcp Admission.lex.tex)" 'lexlean-mcp "src/Admission.lex.tex" 9 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-077 "X-17 Admission Verdict inductive (Admitted | Refused Refusal)" 'lexlean-mcp "src/Admission.lex.tex" 28 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-078 "X-18 Admission andTrue theorem ((x && true) = x), proof by cases" 'lexlean-mcp "src/Admission.lex.tex" 52 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-079 "X-19 Nfc theorem family: 38 theorem{ in Nfc.lex.tex, first decomposedLetterIsNotNfc" 'lexlean-mcp "src/Nfc.lex.tex" 528 MCP-REV 'a 0 #f 35 35)
   (qlb-lemma 'QLB-080 "X-20 Uorc Claims first theorem (Claims.lex.tex, 53 theorem{ in file)" 'compression "src/Uorc/Claims.lex.tex" 197 COMP-REV 'a 0 #f 34 34)
   (qlb-lemma 'QLB-081 "X-21 Uorc Performance first theorem (Performance.lex.tex, 64 theorem{ in file)" 'compression "src/Uorc/Performance.lex.tex" 76 COMP-REV 'a 0 #f 34 34)
   (qlb-lemma 'QLB-082 "X-22 claim-disposition evidence: 48 closed theorem cases, empty axiom allowances, locked SDK kernel-verifies graph" 'compression "docs/governance/claim-disposition-evidence.md" 12 COMP-REV 'e 0 #f 11 11)
   (qlb-lemma 'QLB-083 "H-01 hologram source module 1 (claimed): frontends txt/py/ts/rs, tensor-extraction stage" 'hologram "lattice/compiler_manifest.rkt" 34 "manifest-record" 'b 0 #f 27 27)
   (qlb-lemma 'QLB-084 "H-02 hologram source module 2 (claimed): hologram-graph + hologram-ops, dag-ir-and-fusion stage" 'hologram "lattice/compiler_manifest.rkt" 38 "manifest-record" 'b 0 #f 27 27)
   (qlb-lemma 'QLB-085 "H-03 hologram source module 3 (claimed): hologram-archive (.holo + BLAKE3 kappa), content-addressing" 'hologram "lattice/compiler_manifest.rkt" 42 "manifest-record" 'b 0 #f 27 27)
   (qlb-lemma 'QLB-086 "H-04 uor-matmul source module 1 (claimed): uor-matmul-core + codec (E8), exact-coded-contraction" 'uor-matmul "lattice/compiler_manifest.rkt" 46 "manifest-record" 'b 0 #f 26 26)
   (qlb-lemma 'QLB-087 "H-05 uor-matmul source module 2 (claimed): uor-matmul-gemm + kernels, simd-table-kernels" 'uor-matmul "lattice/compiler_manifest.rkt" 50 "manifest-record" 'b 0 #f 26 26)
   (qlb-lemma 'QLB-088 "H-06 uor-r4 source module (claimed): uor-r4-core bott_fock.rs, clifford-fock-contraction" 'uor-r4 "lattice/compiler_manifest.rkt" 54 "manifest-record" 'b 0 #f 25 25)
   (qlb-lemma 'QLB-089 "H-07 prismpm manifest record: lean4-prod LCNF named-root exporter, proof-carrying-lowering" 'prismpm "lattice/compiler_manifest.rkt" 58 "manifest-record" 'b 0 #f 30 30)
   (qlb-lemma 'QLB-090 "H-08 uor-matmul-e8 certified op (claimed Rust op; LCF thm over Boyer-Moore model): mask 33" 'uor-matmul "lattice/compiler_manifest.rkt" 126 "lcf-model" 'b 33 'contraction-assoc 41 41)
   (qlb-lemma 'QLB-091 "H-09 hologram-lut-u8 certified op (claimed Rust op; LCF thm over 256-entry LUT model): mask 4" 'hologram "lattice/compiler_manifest.rkt" 130 "lcf-model" 'b 4 'bit-exact-lut 40 40)
   (qlb-lemma 'QLB-092 "H-10 ax-sum-append-assoc: LCF thm, exact accumulation associative over partitions (model of uor-matmul)" 'uor-matmul "lisp/uor_lcf_kernel.lisp" 91 "lcf-model" 'a 32 'sum-append-assoc 39 39)
   (qlb-lemma 'QLB-093 "H-11 ax-ring-homomorphism: LCF thm, modulo-2^w wrapping homomorphism (model of uor-matmul codec)" 'uor-matmul "lisp/uor_lcf_kernel.lisp" 96 "lcf-model" 'a 0 'homomorphic-wrap 33 33)))

(define qlb-lemma-count : Natural (length qlb-lemmas))
