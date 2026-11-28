#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Ganter's NextClosure in Typed Racket, extending the 60-bit FxVector
;; representation to enumerate every formal concept (extent, intent) in
;; canonical lectic order with zero hash-table allocations.
;; Part of the lattice as the computational foundation of the invariant
;; search (see lattice.rkt).

(require racket/fixnum)

(provide all-concepts next-concept close-intent intent-up extent-down subset-bitset?
         close-intent! WORD-MASK
         (struct-out Concept))

(define BITS-PER-WORD : Natural 60)
(define WORD-MASK : Fixnum (fxior (fxlshift 1 59) (fx- (fxlshift 1 59) 1)))

(struct Concept
  ([extent : (Listof Natural)]
   [intent : FxVector])
  #:transparent)

;; -------------------------------------------------------------------
;; Bitset Helpers (60-bit non-negative Fixnum words)
;; -------------------------------------------------------------------

(: words-for (-> Natural Natural))
(define (words-for m)
  (assert (quotient (+ m (sub1 BITS-PER-WORD)) BITS-PER-WORD) natural?))

(: last-word-mask (-> Natural Fixnum))
(define (last-word-mask m)
  (define rem (remainder m BITS-PER-WORD))
  (if (zero? rem)
      WORD-MASK
      (fx- (fxlshift 1 rem) 1)))

(: make-full-intent (-> Natural FxVector))
(define (make-full-intent m)
  (define w (words-for m))
  (define bs (make-fxvector w WORD-MASK))
  (when (> w 0)
    (fxvector-set! bs (sub1 w) (last-word-mask m)))
  bs)

(: bit-set? (-> FxVector Natural Boolean))
(define (bit-set? bs j)
  (define w (quotient j BITS-PER-WORD))
  (define b (remainder j BITS-PER-WORD))
  (not (fx= 0 (fxand (fxvector-ref bs w) (fxlshift 1 b)))))

(: subset-bitset? (-> FxVector FxVector Boolean))
(define (subset-bitset? sub sup)
  (for/and : Boolean ([i (in-range (fxvector-length sub))])
    (define wi (fxvector-ref sub i))
    (fx= (fxand wi (fxvector-ref sup i)) wi)))

;; -------------------------------------------------------------------
;; Galois Operators: B↓, A↑, and Attribute Closure B↓↑
;; -------------------------------------------------------------------

(: extent-down (-> FxVector (Vectorof FxVector) (Listof Natural)))
(define (extent-down intent-bs attr-rows)
  (for/list : (Listof Natural)
    ([g (in-range (vector-length attr-rows))]
     #:when (subset-bitset? intent-bs (vector-ref attr-rows g)))
    (assert g natural?)))

(: intent-up (-> (Listof Natural) (Vectorof FxVector) Natural FxVector))
(define (intent-up issue-indices attr-rows m)
  (define acc (make-full-intent m))
  (define w (fxvector-length acc))
  (for ([g (in-list issue-indices)])
    (define row (vector-ref attr-rows g))
    (for ([i (in-range w)])
      (fxvector-set! acc i (fxand (fxvector-ref acc i)
                                  (fxvector-ref row i)))))
  acc)

(: close-intent (-> FxVector (Vectorof FxVector) Natural
                    (Values (Listof Natural) FxVector)))
(define (close-intent bs attr-rows m)
  (define ext (extent-down bs attr-rows))
  (define int (intent-up ext attr-rows m))
  (values ext int))

;; -------------------------------------------------------------------
;; Ganter's NextClosure (Lectic Order A <_j B)
;; -------------------------------------------------------------------

(: lectic-candidate (-> FxVector Natural Natural FxVector))
(define (lectic-candidate A j m)
  ;; Computes (A ∩ {0, ..., j-1}) ∪ {j}
  (define w-len (words-for m))
  (define w-j   (quotient j BITS-PER-WORD))
  (define b-j   (remainder j BITS-PER-WORD))
  (define cand  (make-fxvector w-len 0))
  (for ([i (in-range w-j)])
    (fxvector-set! cand i (fxvector-ref A i)))
  (define low-mask (fx- (fxlshift 1 b-j) 1))
  (fxvector-set! cand w-j
                 (fxior (fxand (fxvector-ref A w-j) low-mask)
                        (fxlshift 1 b-j)))
  cand)

(: lectic-valid? (-> FxVector FxVector Natural Boolean))
(define (lectic-valid? cand B j)
  ;; Valid iff B adds no attribute < j beyond what is already in cand
  (define w-j (quotient j BITS-PER-WORD))
  (define b-j (remainder j BITS-PER-WORD))
  (define prefix-eq?
    (for/and : Boolean ([i (in-range w-j)])
      (fx= (fxvector-ref cand i) (fxvector-ref B i))))
  (and prefix-eq?
       (let ([low-mask (fx- (fxlshift 1 b-j) 1)])
         (fx= (fxand (fxvector-ref cand w-j) low-mask)
              (fxand (fxvector-ref B w-j) low-mask)))))

(: next-concept (-> FxVector (Vectorof FxVector) Natural (Option Concept)))
(define (next-concept A attr-rows m)
  (let loop : (Option Concept) ([j : Integer (sub1 m)])
    (cond
      [(< j 0) #f]
      [(bit-set? A j) (loop (sub1 j))]
      [else
       (define cand (lectic-candidate A j m))
       (define-values (ext B) (close-intent cand attr-rows m))
       (if (lectic-valid? cand B j)
           (Concept ext B)
           (loop (sub1 j)))])))

(: all-concepts (-> (Vectorof FxVector) Natural (Listof Concept)))
(define (all-concepts attr-rows m)
  (define empty-bs (make-fxvector (words-for m) 0))
  (define-values (top-ext top-int) (close-intent empty-bs attr-rows m))
  (define top (Concept top-ext top-int))
  (let loop : (Listof Concept) ([curr : Concept top]
                                [acc  : (Listof Concept) (list top)])
    (define nxt (next-concept (Concept-intent curr) attr-rows m))
    (if nxt
        (loop nxt (cons nxt acc))
        (reverse acc))))

;; -------------------------------------------------------------------
;; Fused Zero-Allocation Closure B↓↑ Over a Flat G * W Arena
;; -------------------------------------------------------------------
;; Flat arena: row g, word k lives at (+ (* g W) k). Fuses extent-down
;; and intent-up into a single pass over the borrowed arena: every
;; candidate, closure, and Jaccard score stays in stack FxVector arrays
;; and registers, with zero heap allocations. Mutates out-B in place.
;; (Racket counterpart of close_intent_mmap in lexlean-ats.dats.)

(: close-intent! (-> FxVector Natural Natural FxVector FxVector Void))
(define (close-intent! arena G W cand out-B)
  ;; 1. Reset out-B to all 1s (60-bit mask)
  (for ([k (in-range W)])
    (fxvector-set! out-B k WORD-MASK))
  ;; 2. Single sequential scan over G rows: test subset, then fold AND in place
  (for ([g (in-range G)])
    (define base (* g W))
    (define subset?
      (for/and : Boolean ([k (in-range W)])
        (define ck (fxvector-ref cand k))
        (define rk (fxvector-ref arena (+ base k)))
        (fx= (fxand ck rk) ck)))
    (when subset?
      (for ([k (in-range W)])
        (fxvector-set! out-B k
                       (fxand (fxvector-ref out-B k)
                              (fxvector-ref arena (+ base k))))))))
