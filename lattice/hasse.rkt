#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Hasse diagram cover-edge extraction and contradiction pruning over the
;; formal concept lattice. Extends the Concept vector from all-concepts:
;; lectic order bounds the cover search (every upper cover of concept i
;; has index j < i), contradictions prune downward-closed into the ⊥ trash
;; partition, and boundary-contradictions mines the exact edges where a
;; clean SPEC claim fractures into a BuildFailed child.
;; Part of the lattice as the computational foundation of the invariant
;; search (see lattice.rkt, next-closure.rkt).

(require racket/fixnum)
(require "next-closure.rkt")

(provide hasse-covers concept-violation prune-contradictions
         boundary-contradictions
         (struct-out CoverEdge) (struct-out ContradictionRule)
         (struct-out LatticePartition))

;; Assumes `Concept`, `subset-bitset?`, and `fxvector-length` from the previous module.

(struct CoverEdge
  ([parent : Natural]   ; Upper concept (smaller intent, larger extent)
   [child  : Natural])  ; Lower concept (larger intent, smaller extent)
  #:transparent)

(struct ContradictionRule
  ([name             : Symbol]
   [forbidden-intent : FxVector]) ; e.g. bitmask(SPEC_30_4_MET) | bitmask(SBOM_FAILED)
  #:transparent)

(struct LatticePartition
  ([valid      : (Listof Natural)]
   [bot-trash  : (Listof Natural)]
   [edges      : (Listof CoverEdge)]
   [violations : (Listof (Pair Natural Symbol))])
  #:transparent)

;; -------------------------------------------------------------------
;; 1. Hasse Diagram Cover-Edge Extraction (Lectic-Ordered Concepts)
;; -------------------------------------------------------------------

(: hasse-covers (-> (Vectorof Concept) (Listof CoverEdge)))
(define (hasse-covers concepts)
  ;; Since concepts are in lectic order of intents, any strict upper
  ;; cover of concept i (I_j ⊂ I_i) must satisfy j < i.
  (define n (vector-length concepts))
  (for/fold ([edges : (Listof CoverEdge) '()])
            ([i (in-range 1 n)])
    (define int-i (Concept-intent (vector-ref concepts i)))
    ;; All strict ancestors j < i where I_j ⊂ I_i
    (define ancestors : (Listof Natural)
      (for/list : (Listof Natural)
        ([j (in-range i)]
         #:when (subset-bitset? (Concept-intent (vector-ref concepts j)) int-i))
        (assert j natural?)))
    ;; Keep only maximal strict ancestors (no intermediate k with I_j ⊂ I_k ⊂ I_i)
    (define covers : (Listof Natural)
      (for/list : (Listof Natural)
        ([j (in-list ancestors)]
         #:unless
         (let ([int-j (Concept-intent (vector-ref concepts j))])
           (ormap (λ ([k : Natural])
                    (and (not (= j k))
                         (subset-bitset? int-j
                                         (Concept-intent (vector-ref concepts k)))))
                  ancestors)))
        j))
    (append (for/list : (Listof CoverEdge) ([p (in-list covers)])
              (CoverEdge p (assert i natural?)))
            edges)))

;; -------------------------------------------------------------------
;; 2. Contradiction-Pruning Queries (Downward-Closed ⊥ Partition)
;; -------------------------------------------------------------------

(: concept-violation (-> Concept (Listof ContradictionRule) (Option Symbol)))
(define (concept-violation c rules)
  (define intent (Concept-intent c))
  (for/or : (Option Symbol) ([r (in-list rules)])
    (and (subset-bitset? (ContradictionRule-forbidden-intent r) intent)
         (ContradictionRule-name r))))

(: prune-contradictions (-> (Vectorof Concept)
                            (Listof CoverEdge)
                            (Listof ContradictionRule)
                            LatticePartition))
(define (prune-contradictions concepts edges rules)
  (define n (vector-length concepts))
  ;; Because contradictions are downward-closed in intent (I_j ⊆ I_i),
  ;; any concept violating a rule routes itself and all its descendants to ⊥.
  (define-values (valid trash viols)
    (for/fold ([valid : (Listof Natural) '()]
               [trash : (Listof Natural) '()]
               [viols : (Listof (Pair Natural Symbol)) '()])
              ([i (in-range n)])
      (define v (concept-violation (vector-ref concepts i) rules))
      (if v
          (values valid (cons (assert i natural?) trash)
                  (cons (cons (assert i natural?) v) viols))
          (values (cons (assert i natural?) valid) trash viols))))
  (define trash-set : (Setof Natural) (list->set trash))
  (define clean-edges : (Listof CoverEdge)
    (filter (λ ([e : CoverEdge])
              (not (or (set-member? trash-set (CoverEdge-parent e))
                       (set-member? trash-set (CoverEdge-child e)))))
            edges))
  (LatticePartition (reverse valid) (reverse trash) clean-edges (reverse viols)))

;; -------------------------------------------------------------------
;; 3. Hasse Query: Find Valid Spec Claims Whose Immediate Child Fails
;; -------------------------------------------------------------------

(: boundary-contradictions (-> (Vectorof Concept)
                               (Listof CoverEdge)
                               FxVector
                               (Listof ContradictionRule)
                               (Listof CoverEdge)))
(define (boundary-contradictions concepts edges spec-mask rules)
  ;; Returns cover edges (parent -> child) where `parent` holds `spec-mask`
  ;; cleanly, but `child` trips a ContradictionRule (drops into ⊥).
  (filter
   (λ ([e : CoverEdge])
     (define p (vector-ref concepts (CoverEdge-parent e)))
     (define c (vector-ref concepts (CoverEdge-child e)))
     (and (subset-bitset? spec-mask (Concept-intent p))
          (not (concept-violation p rules))
          (and (concept-violation c rules) #t)))
   edges))
