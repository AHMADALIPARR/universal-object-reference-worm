#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Tensor FCA: formal concept analysis over tensor expressions /
;; contraction operations, with the compiler-manifest invariants as
;; FCA attributes. Formal context (G, M, I):
;;   objects G (8): dense-matmul, sparse-matmul, clifford-mul-Cl30,
;;     clifford-mul-Cl41, fock-create, fock-annihilate, outer-product,
;;     permute.
;;   attributes M (9): the 6 invariants from compiler_manifest.rkt
;;     (0 linearity, 1 symmetry, 2 rank-preserving, 3 norm-preserving,
;;      4 group-equivariant, 5 contraction-assoc) PLUS 3 shape/grade
;;     attributes (6 fixed-grade, 7 grade-mixed, 8 rank-le-2).
;; Rows are single-word FxVectors under the 60-bit word conventions of
;; next-closure.rkt; all Galois / NextClosure / Hasse work is reused
;; from next-closure.rkt and hasse.rkt, never reimplemented here.
;;
;; NOTE (dependency): lattice/tensor-expr.rkt and lattice/clifford.rkt
;; did not exist when this file was written (sibling agents own them),
;; so the minimal tensor-signature record TensorOpSig is defined here
;; locally. When tensor-expr.rkt lands, unify TensorOpSig with its
;; TensorSig / tensor-expression record and delete the local copy.

(require racket/fixnum)
(require "next-closure.rkt")
(require (prefix-in lat: "lattice.rkt"))

(provide TENSOR-M TENSOR-G
         tensor-object-names tensor-attr-names
         tensor-context-rows tensor-all-concepts tensor-concepts-vector
         tensor-signatures
         (struct-out TensorOpSig)
         concept-meet concept-join concept-of
         invariant-closed? attribute-set-closed?
         intent->attr-names extent->object-names
         concept-equal? bitset-or bitset-and fxvector-equal? attr-bitset)

;; -------------------------------------------------------------------
;; 1. Context: objects, attributes, rows
;; -------------------------------------------------------------------

(define TENSOR-M : Natural 9)
(define TENSOR-G : Natural 8)

(define tensor-object-names : (Listof Symbol)
  '(dense-matmul sparse-matmul
    clifford-mul-Cl30 clifford-mul-Cl41
    fock-create fock-annihilate
    outer-product permute))

(define tensor-attr-names : (Listof Symbol)
  '(linearity symmetry rank-preserving norm-preserving
    group-equivariant contraction-assoc
    fixed-grade grade-mixed rank-le-2))

;; Attribute bit positions: 0 linearity, 1 symmetry, 2 rank-preserving,
;; 3 norm-preserving, 4 group-equivariant, 5 contraction-assoc,
;; 6 fixed-grade, 7 grade-mixed, 8 rank-le-2.
(: attr-bitset (-> (Listof Natural) FxVector))
(define (attr-bitset attrs)
  (define bs (make-fxvector 1 0))
  (for ([a (in-list attrs)])
    (fxvector-set! bs 0 (fxior (fxvector-ref bs 0) (fxlshift 1 a))))
  bs)

;; Row assignments (modelling decisions, one row per object):
;;   dense-matmul      {0,2,5,8}  linear, rank-preserving, assoc, rank<=2
;;   sparse-matmul     {0,5,8}    linear, assoc, rank<=2 (sparsity breaks
;;                                rank preservation)
;;   clifford-mul-Cl30 {0,3,4,5,7} linear, norm-preserving, equivariant,
;;                                assoc, grade-mixed (Clifford product
;;                                mixes grades)
;;   clifford-mul-Cl41 {0,1,3,4,5,7} as Cl30 plus symmetry under the
;;                                conformal grade involution / reversion
;;   fock-create       {0,2,6}    linear, rank-preserving, fixed-grade
;;                                (grade k -> k+1 deterministically)
;;   fock-annihilate   {0,6}      linear, fixed-grade (k -> k-1)
;;   outer-product     {0,6,8}    linear, fixed-grade (grades add),
;;                                rank<=2
;;   permute           {0,1,2,3,4,5,6,8} index permutation preserves
;;                                every invariant except grade-mixing
(define tensor-context-rows : (Vectorof FxVector)
  (vector (attr-bitset '(0 2 5 8))       ; dense-matmul      = 293
          (attr-bitset '(0 5 8))         ; sparse-matmul     = 289
          (attr-bitset '(0 3 4 5 7))     ; clifford-mul-Cl30 = 185
          (attr-bitset '(0 1 3 4 5 7))   ; clifford-mul-Cl41 = 187
          (attr-bitset '(0 2 6))         ; fock-create       = 69
          (attr-bitset '(0 6))           ; fock-annihilate   = 65
          (attr-bitset '(0 6 8))         ; outer-product     = 321
          (attr-bitset '(0 1 2 3 4 5 6 8)))) ; permute        = 383

;; -------------------------------------------------------------------
;; 2. Minimal tensor-signature record (local; see NOTE above)
;; -------------------------------------------------------------------

(struct TensorOpSig
  ([name       : Symbol]
   [invariants : Fixnum]   ; bits 0..5, the compiler-manifest invariants
   [grade      : Symbol])  ; 'fixed-grade | 'grade-mixed | 'rank-le-2-shape
  #:transparent)

(define tensor-signatures : (Listof TensorOpSig)
  (list
   (TensorOpSig 'dense-matmul       (fxvector-ref (vector-ref tensor-context-rows 0) 0) 'rank-le-2-shape)
   (TensorOpSig 'sparse-matmul      (fxvector-ref (vector-ref tensor-context-rows 1) 0) 'rank-le-2-shape)
   (TensorOpSig 'clifford-mul-Cl30  (fxvector-ref (vector-ref tensor-context-rows 2) 0) 'grade-mixed)
   (TensorOpSig 'clifford-mul-Cl41  (fxvector-ref (vector-ref tensor-context-rows 3) 0) 'grade-mixed)
   (TensorOpSig 'fock-create        (fxvector-ref (vector-ref tensor-context-rows 4) 0) 'fixed-grade)
   (TensorOpSig 'fock-annihilate    (fxvector-ref (vector-ref tensor-context-rows 5) 0) 'fixed-grade)
   (TensorOpSig 'outer-product      (fxvector-ref (vector-ref tensor-context-rows 6) 0) 'fixed-grade)
   (TensorOpSig 'permute            (fxvector-ref (vector-ref tensor-context-rows 7) 0) 'fixed-grade)))

;; -------------------------------------------------------------------
;; 3. Bitset helpers (single-word FxVectors; m = 9 < 60)
;; -------------------------------------------------------------------

(: bitset-or (-> FxVector FxVector FxVector))
(define (bitset-or a b)
  (define w (fxvector-length a))
  (define out (make-fxvector w 0))
  (for ([i (in-range w)])
    (fxvector-set! out i (fxior (fxvector-ref a i) (fxvector-ref b i))))
  out)

(: bitset-and (-> FxVector FxVector FxVector))
(define (bitset-and a b)
  (define w (fxvector-length a))
  (define out (make-fxvector w 0))
  (for ([i (in-range w)])
    (fxvector-set! out i (fxand (fxvector-ref a i) (fxvector-ref b i))))
  out)

(: fxvector-equal? (-> FxVector FxVector Boolean))
(define (fxvector-equal? a b)
  (and (= (fxvector-length a) (fxvector-length b))
       (for/and : Boolean ([i (in-range (fxvector-length a))])
         (fx= (fxvector-ref a i) (fxvector-ref b i)))))

(: concept-equal? (-> Concept Concept Boolean))
(define (concept-equal? c1 c2)
  (and (equal? (Concept-extent c1) (Concept-extent c2))
       (fxvector-equal? (Concept-intent c1) (Concept-intent c2))))

;; -------------------------------------------------------------------
;; 4. All formal concepts of the tensor context
;; -------------------------------------------------------------------

(define tensor-all-concepts : (Listof Concept)
  (all-concepts tensor-context-rows TENSOR-M))

(define tensor-concepts-vector : (Vectorof Concept)
  (list->vector tensor-all-concepts))

;; -------------------------------------------------------------------
;; 5. Concept meet / join via the Galois operators
;;    meet: intent = closure of union of intents,
;;          extent = intersection of extents
;;          (close-intent of the union gives exactly that: its extent
;;           is the objects carrying every union attribute)
;;    join: intent = intersection of intents,
;;          extent = closure of union of extents
;;          (close-intent of the intersection gives exactly that)
;; -------------------------------------------------------------------

(: concept-meet (-> Concept Concept (Vectorof FxVector) Natural Concept))
(define (concept-meet c1 c2 rows m)
  (define-values (ext int)
    (close-intent (bitset-or (Concept-intent c1) (Concept-intent c2)) rows m))
  (Concept ext int))

(: concept-join (-> Concept Concept (Vectorof FxVector) Natural Concept))
(define (concept-join c1 c2 rows m)
  (define-values (ext int)
    (close-intent (bitset-and (Concept-intent c1) (Concept-intent c2)) rows m))
  (Concept ext int))

;; -------------------------------------------------------------------
;; 6. Concept generated by an object set; invariant closure
;; -------------------------------------------------------------------

(: concept-of (-> (Listof Natural) (Vectorof FxVector) Natural Concept))
(define (concept-of objs rows m)
  (define-values (ext int)
    (close-intent (intent-up objs rows m) rows m))
  (Concept ext int))

;; A tensor family (object set) is invariant-closed iff its intent is
;; a closed concept intent. intent-up always returns a closed intent
;; (A↑ = A↑↓↑), so this is a consistency check on the Galois operators
;; rather than a filter: it holds for every object set by construction.
(: invariant-closed? (-> (Listof Natural) (Vectorof FxVector) Natural Boolean))
(define (invariant-closed? objs rows m)
  (define int (intent-up objs rows m))
  (define-values (_ext closed) (close-intent int rows m))
  (fxvector-equal? int closed))

;; The non-trivial form: an arbitrary attribute set is closed iff
;; closing it changes nothing (e.g. {symmetry} alone is NOT closed:
;; its closure is {linearity, symmetry, norm-preserving,
;; group-equivariant, contraction-assoc}).
(: attribute-set-closed? (-> FxVector (Vectorof FxVector) Natural Boolean))
(define (attribute-set-closed? attrs rows m)
  (define-values (_ext closed) (close-intent attrs rows m))
  (fxvector-equal? attrs closed))

;; -------------------------------------------------------------------
;; 7. Pretty-printing helpers
;; -------------------------------------------------------------------

(: bit-set? (-> FxVector Natural Boolean))
(define (bit-set? bs j)
  (not (fx= 0 (fxand (fxvector-ref bs 0) (fxlshift 1 j)))))

(: intent->attr-names (-> FxVector (Listof Symbol)))
(define (intent->attr-names intent)
  (for/list : (Listof Symbol)
    ([j (in-range TENSOR-M)]
     #:when (bit-set? intent (assert j natural?)))
    (list-ref tensor-attr-names j)))

(: extent->object-names (-> (Listof Natural) (Listof Symbol)))
(define (extent->object-names extent)
  (for/list : (Listof Symbol) ([g (in-list extent)])
    (list-ref tensor-object-names g)))

;; Keep the lattice.rkt popcount import live (intent sizes in reports).
(: intent-size (-> FxVector Natural))
(define (intent-size intent)
  (lat:popcount (fxvector-ref intent 0)))
