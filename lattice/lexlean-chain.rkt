#lang typed/racket

;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

(require racket/fixnum
         racket/flonum
         racket/set)

;; LexLean lattice chain (zero-allocation fused closure): inductive
;; constraints + flat G*W FxVector arena + fused close-intent! (extent
;; down + intent up in one sequential scan, zero intermediate list or
;; vector allocations) + Ganter's NextClosure + Hasse covers +
;; contradiction pruning + Jaccard kernel + spectral power iteration.
;; Consolidates lattice.rkt, next-closure.rkt and hasse.rkt into one
;; runnable chain. The three modules remain the library.

;; ===================================================================
;; 1. Inductive Constraints (Closed Sum Types + Occurrence Typing)
;; ===================================================================

(define-type RegId (U 'OB-01 'SM-23 'SP-07))

(struct SpecMet   ([section : String]) #:transparent)
(struct OpenIssue ()                   #:transparent)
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
    [else (error 'classify-inductive "unreachable: claim/build pair exhausted")]))

;; ===================================================================
;; 2. Flat G*W FxVector Arena & 60-Bit Word Helpers
;; ===================================================================

(define BITS-PER-WORD : Natural 60)
;; 2^60 - 1, built without a literal (the #x0FFF... literal types as
;; Positive-Integer) and without (fxlshift 1 60) (overflows fixnums).
(define WORD-MASK : Fixnum (fxior (fxlshift 1 59) (fx- (fxlshift 1 59) 1)))

;; popcount via a fixnum shift loop (Racket 8.10 has no bitwise-bit-count).
(: popcount (-> Fixnum Natural))
(define (popcount x)
  (let loop : Natural ([n : Fixnum x] [c : Natural 0])
    (if (fx= n 0)
        c
        (loop (fxrshift n 1) (if (fx= (fxand n 1) 0) c (add1 c))))))

(: words-for (-> Natural Natural))
(define (words-for m)
  (assert (quotient (+ m (sub1 BITS-PER-WORD)) BITS-PER-WORD) natural?))

(: last-word-mask (-> Natural Fixnum))
(define (last-word-mask m)
  (define rem (remainder m BITS-PER-WORD))
  (if (zero? rem)
      WORD-MASK
      (fx- (fxlshift 1 rem) 1)))

(: reset-full-intent! (-> FxVector Natural Natural Void))
(define (reset-full-intent! bs W m)
  (for ([k (in-range W)])
    (fxvector-set! bs k WORD-MASK))
  (when (> W 0)
    (fxvector-set! bs (sub1 W) (last-word-mask m))))

(: bitset-copy! (-> FxVector FxVector Natural Void))
(define (bitset-copy! dst src W)
  (for ([k (in-range W)])
    (fxvector-set! dst k (fxvector-ref src k))))

(: bitset-set! (-> FxVector Natural Void))
(define (bitset-set! bs j)
  (define w (quotient j BITS-PER-WORD))
  (define b (remainder j BITS-PER-WORD))
  (fxvector-set! bs w (fxior (fxvector-ref bs w) (fxlshift 1 b))))

(: make-bitset-from-indices (-> Natural (Listof Natural) FxVector))
(define (make-bitset-from-indices m idxs)
  (define bs (make-fxvector (words-for m) 0))
  (for ([j (in-list idxs)])
    (bitset-set! bs j))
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

(: bitset->indices (-> FxVector Natural (Listof Natural)))
(define (bitset->indices bs m)
  (for/list : (Listof Natural)
    ([j (in-range m)]
     #:when (bit-set? bs (assert j natural?)))
    (assert j natural?)))

;; ===================================================================
;; 3. Zero-Allocation Fused Closure & Ganter's NextClosure
;; ===================================================================

(struct Concept
  ([extent : (Listof Natural)]
   [intent : FxVector])
  #:transparent)

(: close-intent! (-> FxVector Natural Natural Natural FxVector FxVector Void))
(define (close-intent! arena G W m cand out-B)
  ;; Fuses extent_down + intent_up into one sequential scan over `arena`
  ;; with zero intermediate list or vector allocations.
  (reset-full-intent! out-B W m)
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

(: extent-down-arena (-> FxVector Natural Natural FxVector (Listof Natural)))
(define (extent-down-arena arena G W intent-bs)
  (for/list : (Listof Natural)
    ([g (in-range G)]
     #:when
     (let ([base (* g W)])
       (for/and : Boolean ([k (in-range W)])
         (define ik (fxvector-ref intent-bs k))
         (fx= (fxand ik (fxvector-ref arena (+ base k))) ik))))
    (assert g natural?)))

(: lectic-cand! (-> FxVector Natural Natural FxVector Void))
(define (lectic-cand! A j W cand)
  (define w-j (quotient j BITS-PER-WORD))
  (define b-j (remainder j BITS-PER-WORD))
  (define low-mask (fx- (fxlshift 1 b-j) 1))
  (for ([k (in-range W)])
    (cond
      [(< k w-j) (fxvector-set! cand k (fxvector-ref A k))]
      [(= k w-j) (fxvector-set! cand k
                                (fxior (fxand (fxvector-ref A k) low-mask)
                                       (fxlshift 1 b-j)))]
      [else      (fxvector-set! cand k 0)])))

(: lectic-valid? (-> FxVector FxVector Natural Boolean))
(define (lectic-valid? cand B j)
  (define w-j (quotient j BITS-PER-WORD))
  (define b-j (remainder j BITS-PER-WORD))
  (define prefix-eq?
    (for/and : Boolean ([i (in-range w-j)])
      (fx= (fxvector-ref cand i) (fxvector-ref B i))))
  (and prefix-eq?
       (let ([low-mask (fx- (fxlshift 1 b-j) 1)])
         (fx= (fxand (fxvector-ref cand w-j) low-mask)
              (fxand (fxvector-ref B w-j) low-mask)))))

(: next-intent! (-> FxVector Natural Natural Natural
                    FxVector FxVector FxVector Boolean))
(define (next-intent! arena G W m A cand B)
  ;; Advances A in place to the next closed intent; returns #f at ⊥ = M.
  (let loop : Boolean ([j : Integer (sub1 m)])
    (cond
      [(< j 0) #f]
      [(bit-set? A (assert j natural?)) (loop (sub1 j))]
      [else
       (lectic-cand! A (assert j natural?) W cand)
       (close-intent! arena G W m cand B)
       (if (lectic-valid? cand B (assert j natural?))
           (begin (bitset-copy! A B W) #t)
           (loop (sub1 j)))])))

(: all-concepts-arena (-> FxVector Natural Natural (Vectorof Concept)))
(define (all-concepts-arena arena G m)
  (define W    (words-for m))
  (define A    (make-fxvector W 0))
  (define cand (make-fxvector W 0))
  (define B    (make-fxvector W 0))
  ;; Start at top concept ⊤ = ∅↓↑
  (close-intent! arena G W m cand A)
  (define top-int (fxvector-copy A))
  (define top     (Concept (extent-down-arena arena G W top-int) top-int))
  (define lst
    (let loop : (Listof Concept) ([acc : (Listof Concept) (list top)])
      (if (next-intent! arena G W m A cand B)
          (let* ([int-copy (fxvector-copy A)]
                 [ext      (extent-down-arena arena G W int-copy)])
            (loop (cons (Concept ext int-copy) acc)))
          (reverse acc))))
  (list->vector lst))

;; ===================================================================
;; 4. Hasse Cover-Edge Extraction & Contradiction Pruning
;; ===================================================================

(struct CoverEdge
  ([parent : Natural]
   [child  : Natural])
  #:transparent)

(struct ContradictionRule
  ([name             : Symbol]
   [forbidden-intent : FxVector])
  #:transparent)

(struct LatticePartition
  ([valid      : (Listof Natural)]
   [bot-trash  : (Listof Natural)]
   [edges      : (Listof CoverEdge)]
   [violations : (Listof (Pair Natural Symbol))])
  #:transparent)

(: hasse-covers (-> (Vectorof Concept) (Listof CoverEdge)))
(define (hasse-covers concepts)
  (define n (vector-length concepts))
  (for/fold ([edges : (Listof CoverEdge) '()])
            ([i (in-range 1 n)])
    (define int-i (Concept-intent (vector-ref concepts i)))
    (define ancestors : (Listof Natural)
      (for/list : (Listof Natural)
        ([j (in-range i)]
         #:when (subset-bitset? (Concept-intent (vector-ref concepts j)) int-i))
        (assert j natural?)))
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
  (define-values (valid trash viols)
    (for/fold ([valid : (Listof Natural) '()]
               [trash : (Listof Natural) '()]
               [viols : (Listof (Pair Natural Symbol)) '()])
              ([i (in-range n)])
      (define v (concept-violation (vector-ref concepts i) rules))
      (if v
          (values valid (cons (assert i natural?) trash) (cons (cons (assert i natural?) v) viols))
          (values (cons (assert i natural?) valid) trash viols))))
  (define trash-set : (Setof Natural) (list->set trash))
  (define clean-edges : (Listof CoverEdge)
    (filter (λ ([e : CoverEdge])
              (not (or (set-member? trash-set (CoverEdge-parent e))
                       (set-member? trash-set (CoverEdge-child e)))))
            edges))
  (LatticePartition (reverse valid) (reverse trash) clean-edges (reverse viols)))

(: boundary-contradictions (-> (Vectorof Concept)
                               (Listof CoverEdge)
                               FxVector
                               (Listof ContradictionRule)
                               (Listof CoverEdge)))
(define (boundary-contradictions concepts edges spec-mask rules)
  (filter
   (λ ([e : CoverEdge])
     (define p (vector-ref concepts (CoverEdge-parent e)))
     (define c (vector-ref concepts (CoverEdge-child e)))
     (and (subset-bitset? spec-mask (Concept-intent p))
          (not (concept-violation p rules))
          (and (concept-violation c rules) #t)))
   edges))

;; ===================================================================
;; 5. Sparse Jaccard-Lattice Kernel & Spectral Power Iteration
;; ===================================================================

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

;; ===================================================================
;; 6. Sample LexLean Pipeline Run (Flat G*W Arena)
;; ===================================================================

(define ATTRS : (Vectorof Symbol)
  '#(OB-01 SM-23 SP-07 SPEC-30.4-MET HOST-BIN-PASSED SBOM-FAILED))

(define M : Natural (vector-length ATTRS))

(: atom->attr-indices (-> RawAtom (Listof Natural)))
(define (atom->attr-indices a)
  (define reg-idx : Natural
    (case (RawAtom-reg a)
      [(OB-01) 0]
      [(SM-23) 1]
      [(SP-07) 2]))
  (define claim-idxs : (Listof Natural)
    (if (SpecMet? (RawAtom-claim a)) '(3) '()))
  (define build-idxs : (Listof Natural)
    (if (BuildPassed? (RawAtom-build a)) '(4) '(5)))
  (cons reg-idx (append claim-idxs build-idxs)))

(: build-arena (-> (Listof RawAtom) Natural FxVector))
(define (build-arena atoms m)
  (define W     (words-for m))
  (define G     (length atoms))
  (define arena (make-fxvector (* G W) 0))
  (for ([a (in-list atoms)]
        [g (in-range G)])
    (define base (* g W))
    (for ([j (in-list (atom->attr-indices a))])
      (define w (quotient j BITS-PER-WORD))
      (define b (remainder j BITS-PER-WORD))
      (fxvector-set! arena (+ base w)
                     (fxior (fxvector-ref arena (+ base w))
                            (fxlshift 1 b)))))
  arena)

(define sample-atoms : (Listof RawAtom)
  (list
   (RawAtom 0 'OB-01 (SpecMet "30.4") (BuildPassed #x1a2b3c))
   (RawAtom 1 'SM-23 (SpecMet "30.4") (BuildPassed #x4d5e6f))
   (RawAtom 2 'OB-01 (SpecMet "30.4") (BuildFailed 'SBOM-FAILED))
   (RawAtom 3 'SP-07 (OpenIssue)      (BuildFailed 'SBOM-FAILED))
   (RawAtom 4 'SM-23 (OpenIssue)      (BuildPassed #x789abc))
   (RawAtom 5 'SP-07 (SpecMet "30.4") (BuildFailed 'SBOM-FAILED))))

;; Step 1: Static inductive classification
(printf "=== 1. Inductive Classification ===\n")
(for ([a (in-list sample-atoms)])
  (define res (classify-inductive a))
  (printf "Issue ~a (~a) -> ~a\n"
          (RawAtom-id a)
          (RawAtom-reg a)
          (cond [(VerifiedIssue? res) 'VerifiedIssue]
                [(TrackedIssue? res)  'TrackedIssue]
                [(BotTrash? res)      'BotTrash])))

;; Step 2: Build flat G*W arena & enumerate formal concepts via NextClosure
(define G : Natural (length sample-atoms))
(define arena : FxVector (build-arena sample-atoms M))
(define concepts : (Vectorof Concept) (all-concepts-arena arena G M))

(printf "\n=== 2. Formal Concepts (~a total) ===\n" (vector-length concepts))
(for ([i (in-range (vector-length concepts))])
  (define c (vector-ref concepts i))
  (define attr-names
    (map (λ ([idx : Natural]) (vector-ref ATTRS idx))
         (bitset->indices (Concept-intent c) M)))
  (printf "C~a: extent=~a intent=~a\n" i (Concept-extent c) attr-names))

;; Step 3: Hasse cover edges & contradiction pruning
(define edges : (Listof CoverEdge)
  (hasse-covers concepts))

(define rules : (Listof ContradictionRule)
  (list (ContradictionRule 'spec-30.4-vs-sbom-fail
                           (make-bitset-from-indices M '(3 5)))))

(define part : LatticePartition
  (prune-contradictions concepts edges rules))

(define spec-mask : FxVector (make-bitset-from-indices M '(3)))
(define boundary : (Listof CoverEdge)
  (boundary-contradictions concepts edges spec-mask rules))

(printf "\n=== 3. Contradiction Pruning & Boundary Edges ===\n")
(printf "Valid concepts: ~a\n" (LatticePartition-valid part))
(printf "Bot-trash concepts: ~a\n" (LatticePartition-bot-trash part))
(printf "Violations: ~a\n" (LatticePartition-violations part))
(printf "Boundary edges (clean SPEC -> failed child): ~a\n" boundary)

;; Step 4: Spectral power iteration over valid concept intents
(define valid-intents : (Vectorof FxVector)
  (list->vector
   (for/list : (Listof FxVector) ([idx (in-list (LatticePartition-valid part))])
     (Concept-intent (vector-ref concepts idx)))))

(define spectrum : FlVector
  (power-iter-top valid-intents #:iters 25))

(printf "\n=== 4. Dominant Kernel Eigenvector (Valid Sub-Lattice) ===\n")
(for ([k (in-range (flvector-length spectrum))])
  (printf "Node C~a weight: ~a\n"
          (list-ref (LatticePartition-valid part) (assert k natural?))
          (flvector-ref spectrum k)))
