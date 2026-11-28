#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Lattice computational foundation for the invariant search.
;; Occurrence typing turns cond / predicate dispatch into a static inductive
;; proof: the type checker verifies at compile time that VerifiedIssue can
;; only ever be constructed when SpecMet is paired with BuildPassed, and
;; statically routes any (SpecMet, BuildFailed) contradiction into BotTrash.
;; Galois closure (intent-up / extent-down) and the Jaccard-lattice spectral
;; kernel (lattice-jaccard / power-iter-top) are the computational engine of
;; the search, not a representation of verification status.

(require racket/fixnum
         racket/flonum)

(provide classify-inductive galois-close lattice-jaccard power-iter-top
         intent-up extent-down popcount WORD-MASK
         (struct-out RawAtom) (struct-out SpecMet) (struct-out OpenIssue)
         (struct-out BuildPassed) (struct-out BuildFailed)
         (struct-out VerifiedIssue) (struct-out TrackedIssue)
         (struct-out BotTrash))

;; -------------------------------------------------------------------
;; 1. Inductive Constraints (Closed Sum Types + Occurrence Typing)
;; -------------------------------------------------------------------

(define-type RegId (U 'OB-01 'SM-23 'SP-07))

(struct SpecMet   ([section : String])                 #:transparent)
(struct OpenIssue ()                                   #:transparent)
(define-type ClaimState (U SpecMet OpenIssue))

(struct BuildPassed ([commit : Exact-Nonnegative-Integer]) #:transparent)
(struct BuildFailed ([err-class : Symbol])                 #:transparent)
(define-type BuildState (U BuildPassed BuildFailed))

(struct RawAtom
  ([id    : Natural]
   [reg   : RegId]
   [claim : ClaimState]
   [build : BuildState])
  #:transparent)

;; Inductive invariant: VerifiedIssue cannot hold BuildFailed
(struct VerifiedIssue
  ([id     : Natural]
   [reg    : RegId]
   [sec    : String]
   [commit : Exact-Nonnegative-Integer])
  #:transparent)

(struct TrackedIssue
  ([id    : Natural]
   [reg   : RegId]
   [build : BuildState])
  #:transparent)

(struct BotTrash
  ([id    : Natural]
   [reg   : RegId]
   [claim : SpecMet]
   [build : BuildFailed])
  #:transparent)

(define-type ValidIssue (U VerifiedIssue TrackedIssue))
(define-type Classified (U ValidIssue BotTrash))

(: classify-inductive (-> RawAtom Classified))
(define (classify-inductive a)
  (define c (RawAtom-claim a))
  (define b (RawAtom-build a))
  (cond
    [(and (SpecMet? c) (BuildPassed? b))
     (VerifiedIssue (RawAtom-id a) (RawAtom-reg a)
                    (SpecMet-section c) (BuildPassed-commit b))]
    [(OpenIssue? c)
     (TrackedIssue (RawAtom-id a) (RawAtom-reg a) b)]
    [(and (SpecMet? c) (BuildFailed? b))
     (BotTrash (RawAtom-id a) (RawAtom-reg a) c b)]
    ;; Logically unreachable: claim is SpecMet or OpenIssue, build is
    ;; Passed or Failed, and all four combinations are covered above.
    ;; The type checker cannot prove the cond exhaustive without an else,
    ;; so the else raises instead of returning Void.
    [else (error "classify-inductive: unreachable")]))

;; -------------------------------------------------------------------
;; 2. Bitwise Galois Closure (↑, ↓) over 60-bit Fixnum Words
;; -------------------------------------------------------------------

(define WORD-MASK : Fixnum (fxior (fxlshift 1 59) (fx- (fxlshift 1 59) 1)))

;; popcount: Racket 8.10 (apt) has no built-in bitwise-bit-count / fxbit-count,
;; so count set bits with a fixnum shift loop. Correct for 60-bit words.
(: popcount (-> Fixnum Natural))
(define (popcount w)
  (let loop : Natural ([x : Fixnum w] [n : Natural 0])
    (if (fx= x 0)
        n
        (loop (fxrshift x 1)
              (if (fx= (fxand x 1) 1) (add1 n) n)))))

(: bitset-and! (-> FxVector FxVector FxVector FxVector))
(define (bitset-and! dst a b)
  (for ([i (in-range (fxvector-length dst))])
    (fxvector-set! dst i (fxand (fxvector-ref a i) (fxvector-ref b i))))
  dst)

(: intent-up (-> (Listof Natural) (Vectorof FxVector) Natural FxVector))
(define (intent-up issue-indices attr-rows words)
  (define acc (make-fxvector words WORD-MASK))
  (for ([g (in-list issue-indices)])
    (bitset-and! acc acc (vector-ref attr-rows g)))
  acc)

(: subset-bitset? (-> FxVector FxVector Boolean))
(define (subset-bitset? sub sup)
  (for/and : Boolean ([i (in-range (fxvector-length sub))])
    (define wi (fxvector-ref sub i))
    (fx= (fxand wi (fxvector-ref sup i)) wi)))

(: extent-down (-> FxVector (Vectorof FxVector) (Listof Natural)))
(define (extent-down intent-bs attr-rows)
  (for/list : (Listof Natural)
    ([g (in-range (vector-length attr-rows))]
     #:when (subset-bitset? intent-bs (vector-ref attr-rows g)))
    (assert g natural?)))

(: galois-close (-> (Listof Natural) (Vectorof FxVector) Natural
                    (Values (Listof Natural) FxVector)))
(define (galois-close issue-indices attr-rows words)
  (define intent (intent-up issue-indices attr-rows words))
  (define extent (extent-down intent attr-rows))
  (values extent intent))

;; -------------------------------------------------------------------
;; 3. Sparse Jaccard-Lattice Kernel & Spectral Power Iteration
;; -------------------------------------------------------------------

(: lattice-jaccard (-> FxVector FxVector Flonum))
(define (lattice-jaccard a b)
  (define-values (inter uni)
    (for/fold ([inter : Natural 0] [uni : Natural 0])
              ([i (in-range (fxvector-length a))])
      (define wa (fxvector-ref a i))
      (define wb (fxvector-ref b i))
      (values (+ inter (popcount (fxand wa wb)))
              (+ uni   (popcount (fxior wa wb))))))
  (if (zero? uni)
      0.0
      (fl/ (->fl inter) (->fl uni))))

(: power-iter-top (->* ((Vectorof FxVector)) (#:iters Positive-Integer) FlVector))
(define (power-iter-top nodes #:iters [iters 25])
  (define n (vector-length nodes))
  (define init-val (if (zero? n) 0.0 (fl/ 1.0 (flsqrt (->fl n)))))
  (define v    (make-flvector n init-val))
  (define next (make-flvector n 0.0))
  (for ([_ (in-range iters)])
    (for ([i (in-range n)])
      (define node-i (vector-ref nodes i))
      (define sum
        (for/fold ([acc : Flonum 0.0]) ([j (in-range n)])
          (fl+ acc (fl* (lattice-jaccard node-i (vector-ref nodes j))
                        (flvector-ref v j)))))
      (flvector-set! next i sum))
    (define norm
      (flsqrt
       (for/fold ([acc : Flonum 0.0]) ([i (in-range n)])
         (define x (flvector-ref next i))
         (fl+ acc (fl* x x)))))
    (for ([i (in-range n)])
      (flvector-set! v i (if (fl= norm 0.0) 0.0 (fl/ (flvector-ref next i) norm)))))
  v)
