#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Lazy Bott-periodic Fock-space tensor representations.
;; Component 3 of the BOTT-GALOIS SYMBOLIC TENSOR KERNEL.
;;
;; A basis state of n fermionic modes is an occupation bitmask (Natural):
;; bit i = mode i occupied. No 2^n x 2^n matrix is ever built: operators
;; are lazy functions/structs over occupation bitsets, and a Fock state
;; is a sparse exact association list (mask -> Exact-Rational coefficient).
;; The zero vector is the empty list, never a dense zero vector.
;;
;; DEPENDENCY NOTE: lattice/clifford.rkt does not exist yet (a sibling
;; agent is writing it). This module is deliberately self-contained: it
;; defines no blade type of its own and imports nothing from clifford.rkt.
;; The Bott period-8 Morita classes are plain Symbols from the standard
;; Cl(n,0) table; when clifford.rkt lands, a follow-up may map these
;; symbols onto its blade/algebra representation, but nothing here blocks
;; on it.
;;
;; Bitset convention follows lattice.rkt (FxVector 60-bit words): here a
;; single Natural bitmask holds the occupation numbers, bit i = mode i.
;; NOTE: racket/stream is untyped under typed/racket, so the lazy basis
;; enumeration below is a Sequenceof built on in-range, not a Streamof.

(provide (struct-out FockOp) (struct-out FockSplit) FockState
         fock-vacuum fock-create fock-annihilate fock-number-op
         fock-apply-op fock-apply-sequence fock-apply-sequence/traced
         fock-add fock-zero? fock-inner-product
         fock-basis-states fock-basis-take fock-basis-ref fock-dim
         bott-fock-class fock-period-shift fock-period-dim-check
         fock-create-op fock-annihilate-op fock-popcount fock-sign)

;; -------------------------------------------------------------------
;; Types
;; -------------------------------------------------------------------

;; Sparse exact Fock state: occupation bitmask -> rational coefficient.
;; Terms with coefficient 0 are never stored; the zero vector is '().
(define-type FockState (Listof (Pairof Natural Exact-Rational)))

;; One fermionic operator: creation or annihilation on a single mode.
(struct FockOp
  ([kind : (U 'create 'annihilate)]
   [mode : Natural])
  #:transparent)

;; Split of an (n+8)-mode occupation mask into an n-mode mask and the
;; remaining 8-mode mask (Bott period shift).
(struct FockSplit
  ([low  : Natural]   ; n-mode mask: low n bits
   [high : Natural])  ; 8-mode mask: bits n .. n+7, shifted down
  #:transparent)

(: fock-create-op (-> Natural FockOp))
(define (fock-create-op i) (FockOp 'create i))

(: fock-annihilate-op (-> Natural FockOp))
(define (fock-annihilate-op i) (FockOp 'annihilate i))

;; -------------------------------------------------------------------
;; Bit helpers (no bitwise-bit-count in Racket 8.10: shift loop)
;; -------------------------------------------------------------------

;; Number of set bits in a Natural, by a shift loop.
(: fock-popcount (-> Natural Natural))
(define (fock-popcount w)
  (let loop : Natural ([x : Natural w] [n : Natural 0])
    (if (zero? x)
        n
        (loop (assert (arithmetic-shift x -1) natural?)
              (if (odd? x) (add1 n) n)))))

;; Fermionic sign (-1)^(number of occupied modes below mode i) for a
;; state with occupation mask m: parity of the popcount of m below bit i.
(: fock-sign (-> Natural Natural Exact-Rational))
(define (fock-sign m i)
  (define below
    (assert (bitwise-and m (sub1 (arithmetic-shift 1 i))) natural?))
  (if (even? (fock-popcount below)) 1 -1))

;; -------------------------------------------------------------------
;; States
;; -------------------------------------------------------------------

;; The vacuum: no mode occupied, coefficient 1.
(define fock-vacuum : FockState (list (cons 0 1)))

(: fock-zero? (-> FockState Boolean))
(define (fock-zero? s) (null? s))

;; Exact sum of two sparse states; zero coefficients are dropped.
(: fock-add (-> FockState FockState FockState))
(define (fock-add a b)
  (for/fold ([acc : FockState b]) ([t (in-list a)])
    (define m (car t))
    (define c (cdr t))
    (define hit (assoc m acc))
    (cond
      [(not hit) (cons (cons m c) acc)]
      [else
       (define nc (+ c (cdr hit)))
       (define rest (filter (lambda ([p : (Pairof Natural Exact-Rational)])
                              (not (= (car p) m)))
                            acc))
       (if (zero? nc) rest (cons (cons m nc) rest))])))

;; -------------------------------------------------------------------
;; Creation / annihilation (lazy, sparse, exact signs)
;; -------------------------------------------------------------------

;; a†_i: flip bit i 0 -> 1 with the fermionic sign; a term with bit i
;; already set is annihilated (dropped), never kept as a zero term.
(: fock-create (-> Natural FockState FockState))
(define (fock-create i s)
  (define bit (arithmetic-shift 1 i))
  (for/list : FockState
    ([t (in-list s)]
     #:when (zero? (bitwise-and (car t) bit)))
    (cons (assert (bitwise-ior (car t) bit) natural?)
          (* (cdr t) (fock-sign (car t) i)))))

;; a_i: flip bit i 1 -> 0 with the fermionic sign; a term with bit i
;; clear is annihilated (dropped).
(: fock-annihilate (-> Natural FockState FockState))
(define (fock-annihilate i s)
  (define bit (arithmetic-shift 1 i))
  (for/list : FockState
    ([t (in-list s)]
     #:when (not (zero? (bitwise-and (car t) bit))))
    (cons (assert (bitwise-xor (car t) bit) natural?)
          (* (cdr t) (fock-sign (car t) i)))))

;; Number operator n_i = a†_i a_i: keeps exactly the terms with mode i
;; occupied (eigenvalue 1), drops the rest (eigenvalue 0).
(: fock-number-op (-> Natural FockState FockState))
(define (fock-number-op i s)
  (define bit (arithmetic-shift 1 i))
  (filter (lambda ([t : (Pairof Natural Exact-Rational)])
            (not (zero? (bitwise-and (car t) bit))))
          s))

(: fock-apply-op (-> FockOp FockState FockState))
(define (fock-apply-op op s)
  (cond
    [(eq? (FockOp-kind op) 'create) (fock-create (FockOp-mode op) s)]
    [(eq? (FockOp-kind op) 'annihilate) (fock-annihilate (FockOp-mode op) s)]
    [else (error "fock-apply-op: unreachable")]))

;; Apply a list of operators left to right, threading signs exactly.
(: fock-apply-sequence (-> (Listof FockOp) FockState FockState))
(define (fock-apply-sequence ops s)
  (for/fold ([acc : FockState s]) ([op (in-list ops)])
    (fock-apply-op op acc)))

;; Same, additionally reporting the total number of sparse terms touched
;; (sum of the input-state lengths over the ops) and the op count.
(: fock-apply-sequence/traced
   (-> (Listof FockOp) FockState (Values FockState Natural Natural)))
(define (fock-apply-sequence/traced ops s)
  (define-values (final touched)
    (for/fold ([acc : FockState s] [touched : Natural 0])
              ([op (in-list ops)])
      (values (fock-apply-op op acc) (+ touched (length acc)))))
  (values final touched (length ops)))

;; -------------------------------------------------------------------
;; Exact inner product (occupation basis is orthonormal)
;; -------------------------------------------------------------------

(: fock-inner-product (-> FockState FockState Exact-Rational))
(define (fock-inner-product a b)
  (for/fold ([acc : Exact-Rational 0]) ([t (in-list a)])
    (define hit (assoc (car t) b))
    (if hit
        (+ acc (* (cdr t) (cdr hit)))
        acc)))

;; -------------------------------------------------------------------
;; Lazy basis generation and dimension (never materialized)
;; -------------------------------------------------------------------

;; dim of the n-mode Fock space: 2^n, computed, not materialized.
(: fock-dim (-> Natural Natural))
(define (fock-dim n)
  (assert (expt 2 n) natural?))

;; The 2^n occupation bitmasks as a lazy sequence: in-range produces each
;; mask on demand, so taking the first k elements touches only k masks,
;; never all 2^n. (racket/stream is untyped under typed/racket, so the
;; lazy enumeration is a Sequenceof, not a Streamof.)
(: fock-basis-states (-> Natural (Sequenceof Natural)))
(define (fock-basis-states n)
  (in-range (fock-dim n)))

;; First k basis masks, computing only k elements (bounded by k, never
;; by 2^n). A for/list with #:break over the sequence does not typecheck
;; in Typed Racket 8.10 (the annotated form elaborates to Any), so the
;; bound is enforced by plain recursion instead.
(: fock-basis-take (-> Natural Natural (Listof Natural)))
(define (fock-basis-take n k)
  (define limit (min k (fock-dim n)))
  (let loop : (Listof Natural) ([i : Natural 0] [acc : (Listof Natural) '()])
    (if (>= i limit)
        (reverse acc)
        (loop (add1 i) (cons i acc)))))

;; The idx-th basis mask (0-based), reached by walking the lazy sequence.
(: fock-basis-ref (-> Natural Natural Natural))
(define (fock-basis-ref n idx)
  (list-ref (fock-basis-take n (add1 idx)) idx))

;; -------------------------------------------------------------------
;; Bott periodicity (real Clifford algebras Cl(n,0), period 8)
;; -------------------------------------------------------------------

;; Morita class of Cl(n,0), by n mod 8:
;;   0 R, 1 R+R, 2 M2(R), 3 M2(C), 4 M2(H), 5 M2(H)+M2(H), 6 M4(H), 7 M8(C)
(: bott-fock-class (-> Natural Symbol))
(define (bott-fock-class n)
  (list-ref (list 'R 'R+R '|M2(R)| '|M2(C)| '|M2(H)| '|M2(H)+M2(H)| '|M4(H)| '|M8(C)|)
            (modulo n 8)))

;; Split an (n+8)-mode occupation mask into the low n-mode mask and the
;; high 8-mode mask. The Fock representation for n+8 modes factors as
;; (n-mode Fock) tensor (8-mode Fock); the Bott side of the statement is
;; that Cl(8,0) is M16(R), i.e. the 8-mode factor carries a 16-dim matrix
;; (real) representation. The exact dimension identity checked here is
;; 2^(n+8) = 2^n * 256, since the 8-mode Fock space itself is 256-dim.
(: fock-period-shift (-> Natural Natural FockSplit))
(define (fock-period-shift n mask)
  (FockSplit (assert (bitwise-and mask (sub1 (fock-dim n))) natural?)
             (assert (arithmetic-shift mask (- n)) natural?)))

;; 2^(n+8) = 2^n * 256, by arithmetic.
(: fock-period-dim-check (-> Natural Boolean))
(define (fock-period-dim-check n)
  (= (fock-dim (+ n 8)) (* (fock-dim n) 256)))
