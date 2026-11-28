#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

(require racket/fixnum)

;; Exported so sibling lattice components (tensor-expr.rkt and later)
;; can reuse the contraction-rewrite gate instead of copying it.
;; The standalone run behaviour of this file is unchanged.
(provide verify-contraction-rewrite inv-mask
         INV-LINEARITY INV-SYMMETRY INV-RANK-PRESERVING
         INV-NORM-PRESERVING INV-EQUIVARIANT INV-CONTRACTION-ASSOC
         (struct-out TensorSig)
         (struct-out CertifiedRewrite)
         (struct-out RejectedRewrite))

;; ===================================================================
;; Geometric Proof-Carrying Tensor Compiler Manifest
;; Connects isolated Hologram / UOR-Matmul / UOR-R4 / PrismPM sources
;; to the Typed Racket FCA lattice & inductive-invariant verifier.
;; ===================================================================

(define-type RepoId (U 'hologram 'uor-matmul 'uor-r4 'prismpm))

(struct SourceModule
  ([repo       : RepoId]
   [path       : String]
   [stage      : Symbol]
   [bench-cmd  : String])
  #:transparent)

(define isolated-tensor-sources : (Listof SourceModule)
  (list
   (SourceModule 'hologram
                 "crates/hologram-compiler (source frontends: txt/py/ts/rs)"
                 'tensor-extraction
                 "cargo bench -p hologram-bench --bench source_lowering")
   (SourceModule 'hologram
                 "crates/hologram-graph + crates/hologram-ops"
                 'dag-ir-and-fusion
                 "cargo bench -p hologram-bench --bench fusion")
   (SourceModule 'hologram
                 "crates/hologram-archive (.holo + BLAKE3 kappa)"
                 'content-addressing
                 "cargo bench -p hologram-bench --bench content_reuse")
   (SourceModule 'uor-matmul
                 "crates/uor-matmul-core + crates/uor-matmul-codec (E8)"
                 'exact-coded-contraction
                 "just bench")
   (SourceModule 'uor-matmul
                 "crates/uor-matmul-gemm + crates/uor-matmul-kernels"
                 'simd-table-kernels
                 "just vv")
   (SourceModule 'uor-r4
                 "uor-r4-core/src/transformerless/bott_fock.rs"
                 'clifford-fock-contraction
                 "cargo test -p uor-r4-core")
   (SourceModule 'prismpm
                 "lean4-prod LCNF named-root exporter"
                 'proof-carrying-lowering
                 "just vv")))

;; ===================================================================
;; Algebraic Invariant Bitmask I(T) for T : V1 ⊗ V2 -> V3
;; ===================================================================

;; Invariant indices (6-bit subset of the 60-bit FxVector word):
;;   0 = linearity
;;   1 = symmetry
;;   2 = rank-preserving
;;   3 = norm-preserving
;;   4 = group-equivariant  (T(rho_in(g)x) = rho_out(g)T(x))
;;   5 = contraction-assoc  (exact sum / schedule-independent)

(define INV-LINEARITY        : Natural 0)
(define INV-SYMMETRY         : Natural 1)
(define INV-RANK-PRESERVING  : Natural 2)
(define INV-NORM-PRESERVING  : Natural 3)
(define INV-EQUIVARIANT      : Natural 4)
(define INV-CONTRACTION-ASSOC : Natural 5)

(: inv-mask (-> (Listof Natural) Fixnum))
(define (inv-mask bits)
  (for/fold ([m : Fixnum 0]) ([b (in-list bits)])
    (fxior m (fxlshift 1 b))))

(struct TensorSig
  ([name       : Symbol]
   [v1-shape   : (Listof Positive-Integer)]
   [v2-shape   : (Listof Positive-Integer)]
   [v3-shape   : (Listof Positive-Integer)]
   [invariants : Fixnum])
  #:transparent)

(struct CertifiedRewrite
  ([op-a       : TensorSig]
   [op-b       : TensorSig]
   [preserved  : Fixnum])
  #:transparent)

(struct RejectedRewrite
  ([op-a       : TensorSig]
   [op-b       : TensorSig]
   [lost-inv   : Fixnum])
  #:transparent)

(define-type RewriteCheck (U CertifiedRewrite RejectedRewrite))

;; Inductive gate: a contraction path rewrite is admissible iff the
;; meet (fxand) of invariants preserves all required target invariants.
(: verify-contraction-rewrite (-> TensorSig TensorSig Fixnum RewriteCheck))
(define (verify-contraction-rewrite a b required-inv)
  (define shared (fxand (TensorSig-invariants a)
                        (TensorSig-invariants b)))
  (if (fx= (fxand shared required-inv) required-inv)
      (CertifiedRewrite a b shared)
      (RejectedRewrite a b (fxand required-inv (fxnot shared)))))

;; ===================================================================
;; Sample Manifest Verification
;; ===================================================================

(define req-exact-contraction : Fixnum
  (inv-mask (list INV-LINEARITY INV-CONTRACTION-ASSOC)))

(define op-uor-matmul : TensorSig
  (TensorSig 'uor-matmul-e8 '(64 1024) '(1024 4096) '(64 4096)
             (inv-mask (list INV-LINEARITY INV-CONTRACTION-ASSOC))))

(define op-hologram-lut : TensorSig
  (TensorSig 'hologram-lut-gelu '(64 4096) '(1 1) '(64 4096)
             (inv-mask (list INV-RANK-PRESERVING))))

(define op-approx-float : TensorSig
  (TensorSig 'classical-sgemm '(64 1024) '(1024 4096) '(64 4096)
             (inv-mask (list INV-LINEARITY)))) ; Lacks schedule-independent exactness

(printf "=== Isolated Tensor Extraction & Contraction Sources ===\n")
(for ([m (in-list isolated-tensor-sources)])
  (printf "[~a] ~a | stage=~a | bench: ~a\n"
          (SourceModule-repo m)
          (SourceModule-path m)
          (SourceModule-stage m)
          (SourceModule-bench-cmd m)))

(printf "\n=== Contraction Rewrite Checks (Required: Linearity + Exact Associativity) ===\n")
(for ([pair (in-list (list (cons op-uor-matmul op-uor-matmul)
                           (cons op-uor-matmul op-approx-float)))])
  (define res (verify-contraction-rewrite (car pair) (cdr pair) req-exact-contraction))
  (cond
    [(CertifiedRewrite? res)
     (printf "CERTIFIED: ~a -> ~a (shared mask=~a)\n"
             (TensorSig-name (CertifiedRewrite-op-a res))
             (TensorSig-name (CertifiedRewrite-op-b res))
             (CertifiedRewrite-preserved res))]
    [(RejectedRewrite? res)
     (printf "REJECTED (-> ⊥): ~a -> ~a (lost invariant mask=~a)\n"
             (TensorSig-name (RejectedRewrite-op-a res))
             (TensorSig-name (RejectedRewrite-op-b res))
             (RejectedRewrite-lost-inv res))]))
