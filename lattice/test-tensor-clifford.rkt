#lang racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; test-tensor-clifford.rkt -- Runnable tests for tensor-expr.rkt and
;; clifford.rkt (BOTT-GALOIS SYMBOLIC TENSOR KERNEL, component 1-2).
;; Exit 0 iff every check passes. Run from lattice/:
;;   racket test-tensor-clifford.rkt
;; All Clifford arithmetic is exact (rationals); no floats are used.

(require "tensor-expr.rkt"
         "clifford.rkt"
         "compiler_manifest.rkt")

(define passed 0)
(define failed 0)

(define (check name ok?)
  (if ok?
      (begin (set! passed (add1 passed))
             (printf "PASS: ~a\n" name))
      (begin (set! failed (add1 failed))
             (printf "FAIL: ~a\n" name))))

(define (raises? thunk)
  (with-handlers ([exn:fail? (lambda (e) #t)])
    (thunk)
    #f))

(define (has-bit? m b)
  (not (zero? (bitwise-and m (arithmetic-shift 1 b)))))

;; -------------------------------------------------------------------
;; Benchmark fixtures (exact shapes from the task)
;; -------------------------------------------------------------------

(define A (TensorLeaf 'A '(64 1024) 2))
(define B (TensorLeaf 'B '(1024 4096) 2))
(define BM1 (Contract A B 1 0))            ; BM1 matmul 64x1024 @ 1024x4096

(define T1 (TensorLeaf 'T1 '(8 8 8) 3))
(define T2 (TensorLeaf 'T2 '(8 8) 2))
(define T3 (TensorLeaf 'T3 '(8) 1))
(define BM2 (Contract (Contract T1 T2 2 0) T3 2 0)) ; BM2 contraction chain

(define sig41 (clifford-signature 4 1))
(define blade-a (list (cons '(0 1) 1)))    ; BM3: grade-2 blades in Cl(4,1)
(define blade-b (list (cons '(2 3) 1)))

;; -------------------------------------------------------------------
;; 1. Shape checking: valid and invalid contracts
;; -------------------------------------------------------------------

(check "BM1 matmul is well-formed" (expr-well-formed? BM1))
(check "BM1 matmul shape is (64 4096)"
       (equal? (tensor-shape BM1) '(64 4096)))
(check "BM1 matmul type-check returns its shape"
       (equal? (expr-type-check BM1) '(64 4096)))

(define bad-dim (Contract A (TensorLeaf 'C '(512 4096) 2) 1 0))
(check "contract with mismatched dims is not well-formed"
       (not (expr-well-formed? bad-dim)))
(check "contract with mismatched dims is a type error value"
       (TensorTypeError? (expr-type-check bad-dim)))

(define bad-idx (Contract A B 5 0))
(check "contract with out-of-range index is not well-formed"
       (not (expr-well-formed? bad-idx)))
(check "contract with out-of-range index is a type error value"
       (TensorTypeError? (expr-type-check bad-idx)))
(check "type error value carries a message"
       (let ([e (expr-type-check bad-idx)])
         (and (TensorTypeError? e)
              (string-contains? (TensorTypeError-message e) "contract"))))

(check "outer concatenates shapes"
       (equal? (tensor-shape (Outer A B)) '(64 1024 1024 4096)))
(check "permute reorders shape"
       (equal? (tensor-shape (Permute A '(1 0))) '(1024 64)))
(check "permute with a non-permutation is not well-formed"
       (not (expr-well-formed? (Permute A '(0 0)))))
(check "permute with an out-of-range index is not well-formed"
       (not (expr-well-formed? (Permute A '(0 2)))))
(check "add of different shapes is not well-formed"
       (not (expr-well-formed? (Add A T1))))
(check "leaf with a zero dimension is not well-formed"
       (not (expr-well-formed? (TensorLeaf 'z '(3 0) 2))))
(check "leaf with grade /= rank is not well-formed"
       (not (expr-well-formed? (TensorLeaf 'g '(3 3) 1))))

;; -------------------------------------------------------------------
;; 2. Grade computation
;; -------------------------------------------------------------------

(check "BM1 matmul grade is 2" (equal? (tensor-grade BM1) 2))
(check "BM2 chain grade is 2" (equal? (tensor-grade BM2) 2))
(check "BM2 chain shape is (8 8)" (equal? (tensor-shape BM2) '(8 8)))
(check "outer grade adds" (equal? (tensor-grade (Outer A B)) 4))
(check "permute grade is preserved"
       (equal? (tensor-grade (Permute A '(1 0))) 2))
(check "add grade is preserved" (equal? (tensor-grade (Add A A)) 2))
(check "add of different ranks is mixed grade"
       (equal? (tensor-grade (Add A T1)) 'mixed))
(check "scale grade is preserved"
       (equal? (tensor-grade (Scale 1/2 A)) 2))
(check "scalar leaf grade is 0"
       (equal? (tensor-grade (TensorLeaf 's '() 0)) 0))
(check "mixed leaf grade stays mixed"
       (equal? (tensor-grade (TensorLeaf 'm '(2 3) 'mixed)) 'mixed))
(check "contract with a mixed operand is mixed grade"
       (equal? (tensor-grade
                (Contract (TensorLeaf 'm '(2 3) 'mixed) B 1 0))
               'mixed))

;; -------------------------------------------------------------------
;; 3. S-expression round-trip
;; -------------------------------------------------------------------

(define round-trip-exprs
  (list BM1 BM2 (Outer A B) (Permute A '(1 0)) (Add A A)
        (Scale 1/2 BM1) (Scale -3/7 (TensorLeaf 'x '(3 3) 2))
        (TensorLeaf 's '() 0)))
(for ([e (in-list round-trip-exprs)] [k (in-naturals)])
  (check (format "sexp round-trip ~a" k)
         (equal? (sexp->expr (expr->sexp e)) e)))
(check "expr->sexp of BM1 is the expected form"
       (equal? (expr->sexp BM1)
               '(contract (tensor A (64 1024) 2)
                          (tensor B (1024 4096) 2) 1 0)))
(check "sexp->expr rejects a malformed sexp"
       (raises? (lambda () (sexp->expr '(tensor x (1 2))))))
(check "sexp->expr rejects an inexact scale coefficient"
       (raises? (lambda () (sexp->expr '(scale 0.5 (tensor x (2) 1))))))

;; -------------------------------------------------------------------
;; 4. Invariant mask (6 bits, compiler_manifest.rkt positions)
;; -------------------------------------------------------------------

(check "BM1 mask is 53 (linearity, rank-preserving, equivariant, assoc)"
       (= (expr-invariants BM1) 53))
(check "BM1 mask has linearity" (has-bit? (expr-invariants BM1) 0))
(check "BM1 mask has contraction-assoc" (has-bit? (expr-invariants BM1) 5))
(check "BM1 mask has no symmetry" (not (has-bit? (expr-invariants BM1) 1)))
(check "BM1 mask has no norm-preserving"
       (not (has-bit? (expr-invariants BM1) 3)))
(check "leaf with equal dims is symmetric"
       (has-bit? (expr-invariants (TensorLeaf 's '(3 3) 2)) 1))
(check "leaf with unequal dims is not symmetric"
       (not (has-bit? (expr-invariants A) 1)))
(check "permute is rank-preserving"
       (has-bit? (expr-invariants (Permute A '(1 0))) 2))
(check "non-identity permute loses group-equivariance"
       (not (has-bit? (expr-invariants (Permute A '(1 0))) 4)))
(check "identity permute keeps group-equivariance"
       (has-bit? (expr-invariants (Permute A '(0 1))) 4))
(check "scale by 1/2 is not norm-preserving"
       (not (has-bit? (expr-invariants (Scale 1/2 A)) 3)))
(check "scale by -1 is norm-preserving"
       (has-bit? (expr-invariants (Scale -1 A)) 3))
(check "ill-formed contract loses contraction-assoc"
       (not (has-bit? (expr-invariants bad-dim) 5)))

;; -------------------------------------------------------------------
;; 5. Clifford identities, computed exactly (Cl(3,0) Euclidean)
;; -------------------------------------------------------------------

(define eucl (clifford-signature 3 0))
(define (e sig i) (clifford-generator sig i))

(for ([i (in-range 3)])
  (check (format "e~a^2 = +1 in Cl(3,0)" i)
         (mv=? (clifford-mul eucl (e eucl i) (e eucl i)) clifford-one)))
(check "e4^2 = -1 in Cl(4,1)"
       (mv=? (clifford-mul sig41 (e sig41 4) (e sig41 4))
             (clifford-neg clifford-one)))
(check "e0^2 = +1 in Cl(4,1)"
       (mv=? (clifford-mul sig41 (e sig41 0) (e sig41 0)) clifford-one))

(for* ([i (in-range 3)] [j (in-range 3)] #:when (< i j))
  (check (format "e~a*e~a + e~a*e~a = 0" i j j i)
         (mv=? (clifford-add (clifford-mul eucl (e eucl i) (e eucl j))
                             (clifford-mul eucl (e eucl j) (e eucl i)))
               clifford-zero)))

(for* ([i (in-range 3)] [j (in-range 3)] #:when (< i j))
  (define bij (clifford-mul eucl (e eucl i) (e eucl j)))
  (check (format "(e~a*e~a)^2 = -1 in Cl(3,0)" i j)
         (mv=? (clifford-mul eucl bij bij) (clifford-neg clifford-one))))

;; Fixed small multivectors in Cl(3,0) for associativity / involutions.
(define m1 (list (cons '() 1) (cons '(0) 2) (cons '(1 2) -1)))
(define m2 (list (cons '(1) 1) (cons '(0 1 2) 1/2)))
(define m3 (list (cons '(0 1) -1) (cons '(2) 3)))

(check "associativity (m1*m2)*m3 = m1*(m2*m3)"
       (mv=? (clifford-mul eucl (clifford-mul eucl m1 m2) m3)
             (clifford-mul eucl m1 (clifford-mul eucl m2 m3))))
(check "associativity (m2*m3)*m1 = m2*(m3*m1)"
       (mv=? (clifford-mul eucl (clifford-mul eucl m2 m3) m1)
             (clifford-mul eucl m2 (clifford-mul eucl m3 m1))))
(check "grade involution is an automorphism"
       (mv=? (grade-involution (clifford-mul eucl m1 m2))
             (clifford-mul eucl (grade-involution m1)
                             (grade-involution m2))))
(check "grade involution is an involution"
       (mv=? (grade-involution (grade-involution m1)) m1))
(check "reversion is an anti-automorphism"
       (mv=? (reversion (clifford-mul eucl m1 m2))
             (clifford-mul eucl (reversion m2) (reversion m1))))
(check "reversion of a grade-2 blade flips its sign"
       (mv=? (reversion (list (cons '(0 1) 1)))
             (list (cons '(0 1) -1))))
(check "Clifford conjugation of e0 is -e0"
       (mv=? (clifford-conjugation (e eucl 0))
             (clifford-neg (e eucl 0))))
(check "Clifford conjugation of e0*e1 is -e0*e1"
       (mv=? (clifford-conjugation (clifford-mul eucl (e eucl 0) (e eucl 1)))
             (clifford-neg (clifford-mul eucl (e eucl 0) (e eucl 1)))))
(check "scalar part of (e0*e1)^2 is -1"
       (equal? (scalar-part
                (clifford-mul eucl
                              (clifford-mul eucl (e eucl 0) (e eucl 1))
                              (clifford-mul eucl (e eucl 0) (e eucl 1))))
               -1))
(check "grade-2 part of m1 is -e1*e2"
       (mv=? (grade-part m1 2) (list (cons '(1 2) -1))))
(check "scalar part of m1 is 1" (equal? (scalar-part m1) 1))
(check "grade-0 part of m2 is 0" (equal? (scalar-part m2) 0))
(check "generator out of range raises"
       (raises? (lambda () (clifford-generator eucl 3))))
(check "blade product of (0 1) and (2 3) is (0 1 2 3) with sign +1"
       (mv=? (clifford-mul sig41 blade-a blade-b)
             (list (cons '(0 1 2 3) 1))))

;; -------------------------------------------------------------------
;; 6. Bott periodicity (period 8)
;; -------------------------------------------------------------------

(define expected-pos
  (map string->symbol
       '("R" "R+R" "M2(R)" "M2(C)" "M2(H)"
         "M2(H)+M2(H)" "M4(H)" "M8(C)" "M16(R)")))
(for ([p (in-range 9)] [want (in-list expected-pos)])
  (check (format "bott-class Cl(~a,0) = ~a" p want)
         (eq? (bott-class p 0) want)))

(define expected-neg
  (map string->symbol
       '("R" "C" "H" "H+H" "M2(H)" "M4(C)"
         "M8(R)" "M8(R)+M8(R)" "M16(R)")))
(for ([q (in-range 9)] [want (in-list expected-neg)])
  (check (format "bott-class Cl(0,~a) = ~a" q want)
         (eq? (bott-class 0 q) want)))

(define expected-morita-pos
  (map string->symbol '("R" "R+R" "R" "C" "H" "H+H" "H" "C" "R")))
(for ([p (in-range 9)] [want (in-list expected-morita-pos)])
  (check (format "morita-class Cl(~a,0) = ~a" p want)
         (eq? (clifford-morita-class p 0) want)))
(define expected-morita-neg
  (map string->symbol '("R" "C" "H" "H+H" "H" "C" "R" "R+R" "R")))
(for ([q (in-range 9)] [want (in-list expected-morita-neg)])
  (check (format "morita-class Cl(0,~a) = ~a" q want)
         (eq? (clifford-morita-class 0 q) want)))

(for* ([p (in-range 9)] [q (in-range 4)])
  (check (format "period shift: Cl(~a+8,~a) Morita class = Cl(~a,~a) class" p q p q)
         (and (clifford-period-shift p q)
              (eq? (clifford-morita-class (+ p 8) q)
                   (clifford-morita-class p q)))))
(check "bott-class Cl(9,0) = M16(R)+M16(R)"
       (eq? (bott-class 9 0) (string->symbol "M16(R)+M16(R)")))
(check "bott-class Cl(4,4) = M16(R)"
       (eq? (bott-class 4 4) (string->symbol "M16(R)")))

;; -------------------------------------------------------------------
;; 7. Manifest gate: verify-contraction-rewrite certification
;; -------------------------------------------------------------------

(define req-exact (inv-mask (list INV-LINEARITY INV-CONTRACTION-ASSOC)))
(define sig1 (expr-tensor-sig BM1 'bm1-matmul))
(define sig2 (expr-tensor-sig BM2 'bm2-chain))
(check "BM1 TensorSig v1 shape" (equal? (TensorSig-v1-shape sig1) '(64 1024)))
(check "BM1 TensorSig v2 shape" (equal? (TensorSig-v2-shape sig1) '(1024 4096)))
(check "BM1 TensorSig v3 shape" (equal? (TensorSig-v3-shape sig1) '(64 4096)))
(check "BM1 TensorSig invariants are its mask"
       (= (TensorSig-invariants sig1) (expr-invariants BM1)))
(check "BM2 TensorSig v3 shape" (equal? (TensorSig-v3-shape sig2) '(8 8)))

(define res-cert (verify-contraction-rewrite sig1 sig2 req-exact))
(check "manifest gate CERTIFIES BM1 -> BM2 rewrite"
       (CertifiedRewrite? res-cert))
(check "certified rewrite preserves the required mask"
       (and (CertifiedRewrite? res-cert)
            (= (bitwise-and (CertifiedRewrite-preserved res-cert) req-exact)
               req-exact)))

(define sig-approx
  (TensorSig 'classical-sgemm '(64 1024) '(1024 4096) '(64 4096)
             (inv-mask (list INV-LINEARITY))))
(define res-rej (verify-contraction-rewrite sig1 sig-approx req-exact))
(check "manifest gate REJECTS rewrite losing contraction-assoc"
       (RejectedRewrite? res-rej))
(check "rejected rewrite reports the lost invariant mask 32"
       (and (RejectedRewrite? res-rej)
            (= (RejectedRewrite-lost-inv res-rej) 32)))

;; -------------------------------------------------------------------
;; 8. Benchmark operation counts (symbolic evaluator)
;; -------------------------------------------------------------------

(define-values (bm1-muls bm1-adds) (expr-cost BM1))
(check "BM1 matmul multiplications = 268435456" (= bm1-muls 268435456))
(check "BM1 matmul additions = 268173312" (= bm1-adds 268173312))

(define-values (bm2-muls bm2-adds) (expr-cost BM2))
(check "BM2 chain multiplications = 4608" (= bm2-muls 4608))
(check "BM2 chain additions = 4032" (= bm2-adds 4032))

(define-values (bm3-muls bm3-adds)
  (clifford-product-cost sig41 blade-a blade-b))
(check "BM3 Clifford blade multiplications = 1" (= bm3-muls 1))
(check "BM3 Clifford blade additions = 0" (= bm3-adds 0))

;; Dense grade-2 multivectors in Cl(4,1): 10 blades each, 100 pairs,
;; 16 distinct result blades (1 scalar + 10 grade-2 + 5 grade-4).
(define (all-grade2-blades n)
  (for*/list ([i (in-range n)] [j (in-range n)] #:when (< i j))
    (cons (list i j) 1)))
(define g2a (all-grade2-blades 5))
(define g2b (all-grade2-blades 5))
(define-values (dense-muls dense-adds)
  (clifford-product-cost sig41 g2a g2b))
(check "dense grade-2 Cl(4,1) multiplications = 100" (= dense-muls 100))
(check "dense grade-2 Cl(4,1) additions = 84" (= dense-adds 84))

;; -------------------------------------------------------------------
;; Report
;; -------------------------------------------------------------------

(printf "\n=== BENCHMARKS (symbolic operation counts) ===\n")
(printf "BM1 matmul 64x1024 @ 1024x4096:            ~a muls, ~a adds\n"
        bm1-muls bm1-adds)
(printf "BM2 contraction chain 8x8x8 x 8x8 x 8:    ~a muls, ~a adds\n"
        bm2-muls bm2-adds)
(printf "BM3 Clifford grade-2 blades in Cl(4,1):   ~a muls, ~a adds\n"
        bm3-muls bm3-adds)
(printf "BM3 dense grade-2 multivectors Cl(4,1):   ~a muls, ~a adds\n"
        dense-muls dense-adds)
(printf "\nTOTAL: ~a passed, ~a failed\n" passed failed)
(exit (if (zero? failed) 0 1))
