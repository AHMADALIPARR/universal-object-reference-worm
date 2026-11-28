#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Tests for lattice/fock.rkt: lazy Bott-periodic Fock-space tensors.
;; Real runnable tests; exit 0 only when every check passes.

(require "fock.rkt")

(define passes : Natural 0)
(define failures : Natural 0)
(define (check [name : String] [ok? : Boolean])
  (if ok?
      (set! passes (add1 passes))
      (begin
        (set! failures (add1 failures))
        (printf "FAIL: ~a~n" name))))

;; in-range yields Integer; the Fock API takes Natural, so assert once here.
(: nat (-> Integer Natural))
(define (nat x) (assert x natural?))

;; One basis state: single term, coefficient 1.
(: basis-state (-> Natural FockState))
(define (basis-state m) (list (cons m 1)))

;; Canonical anticommutator {a_i, a†_j} applied to a state:
;; a_i then a†_j, plus a†_j then a_i.
(: anticomm-create-annihilate (-> Natural Natural FockState FockState))
(define (anticomm-create-annihilate i j s)
  (fock-add (fock-create j (fock-annihilate i s))
            (fock-annihilate i (fock-create j s))))

;; --- 1. Canonical anticommutation relations, 4 modes, every basis state ---
(for* ([i (in-range 4)] [j (in-range 4)] [m (in-range 16)])
  (define s (basis-state (nat m)))
  (define ac (anticomm-create-annihilate (nat i) (nat j) s))
  (if (= i j)
      (check (format "{a_~a, a†_~a} = 1 on mask ~a" i j m)
             (equal? ac s))
      (check (format "{a_~a, a†_~a} = 0 on mask ~a" i j m)
             (fock-zero? ac))))
(for* ([i (in-range 4)] [j (in-range 4)] [m (in-range 16)])
  (define s (basis-state (nat m)))
  ;; {a_i, a_j} = a_i a_j + a_j a_i (the two orders cancel by sign).
  (check (format "{a_~a, a_~a} = 0 on mask ~a" i j m)
         (fock-zero?
          (fock-add (fock-annihilate (nat i) (fock-annihilate (nat j) s))
                    (fock-annihilate (nat j) (fock-annihilate (nat i) s)))))
  ;; {a†_i, a†_j} = a†_i a†_j + a†_j a†_i (likewise).
  (check (format "{a†_~a, a†_~a} = 0 on mask ~a" i j m)
         (fock-zero?
          (fock-add (fock-create (nat i) (fock-create (nat j) s))
                    (fock-create (nat j) (fock-create (nat i) s))))))

;; --- 2. Creation / annihilation on wrongly-occupied modes is zero ---
(check "create on occupied mode -> zero"
       (fock-zero? (fock-create 0 (basis-state 1))))
(check "annihilate on empty mode -> zero"
       (fock-zero? (fock-annihilate 1 (basis-state 1))))
(check "create then annihilate returns the state"
       (equal? (fock-annihilate 2 (fock-create 2 (basis-state 1)))
               (basis-state 1)))
(check "double create -> zero" (fock-zero? (fock-create 0 (fock-create 0 fock-vacuum))))
(check "double annihilate -> zero"
       (fock-zero? (fock-annihilate 0 (fock-annihilate 0 (basis-state 1)))))

;; Fermionic sign: create-2 on |0001> picks up -1 (one occupied mode below 2).
(check "sign: a†_2 |0001> = -|0101>"
       (equal? (fock-create 2 (basis-state 1)) (list (cons 5 -1))))
;; create-1 on |0101> : bit 0 occupied below 1 -> -|0111>.
(check "sign: a†_1 |0101> = -|0111>"
       (equal? (fock-create 1 (basis-state 5)) (list (cons 7 -1))))

;; --- 3. Number operator eigenvalues are 0/1 ---
(for* ([i (in-range 4)] [m (in-range 16)])
  (define s (basis-state (nat m)))
  (define bit (arithmetic-shift 1 (nat i)))
  (if (not (zero? (bitwise-and m bit)))
      (check (format "n_~a eigenvalue 1 on mask ~a" i m)
             (equal? (fock-number-op (nat i) s) s))
      (check (format "n_~a eigenvalue 0 on mask ~a" i m)
             (fock-zero? (fock-number-op (nat i) s)))))

;; --- 4. Sparse-state inner products (exact rational, orthonormal basis) ---
(check "<e_5|e_5> = 1"
       (= (fock-inner-product (basis-state 5) (basis-state 5)) 1))
(check "<e_5|e_6> = 0"
       (= (fock-inner-product (basis-state 5) (basis-state 6)) 0))
(check "<vac|vac> = 1"
       (= (fock-inner-product fock-vacuum fock-vacuum) 1))
(define superposition : FockState (list (cons 0 1/2) (cons 1 1/2) (cons 3 -1/3)))
(check "superposition norm^2 = 1/4+1/4+1/9 = 11/18"
       (= (fock-inner-product superposition superposition) 11/18))
(check "superposition vs e_0 = 1/2"
       (= (fock-inner-product superposition (basis-state 0)) 1/2))
(check "inner product with zero state = 0"
       (= (fock-inner-product superposition '()) 0))
(check "sparse add merges coefficients"
       (equal? (fock-add (list (cons 2 1/2)) (list (cons 2 1/2) (cons 5 1)))
               (list (cons 2 1) (cons 5 1))))
(check "sparse add cancels to zero"
       (fock-zero? (fock-add (list (cons 2 1)) (list (cons 2 -1)))))

;; --- 5. Lazy basis generation: first 5 masks of n=12, no full materialization ---
(define first5 (fock-basis-take 12 5))
(check "first 5 masks of n=12 are 0 1 2 3 4" (equal? first5 (list 0 1 2 3 4)))
(check "mask 100 of n=12 sequence is 100 (lazy random access)"
       (= (fock-basis-ref 12 100) 100))
(check "fock-dim 0 = 1" (= (fock-dim 0) 1))
(check "fock-dim 4 = 16" (= (fock-dim 4) 16))
(check "fock-dim 12 = 4096" (= (fock-dim 12) 4096))

;; --- 6. Bott period-8 class equality ---
(define bott-table : (Listof Symbol)
  (list 'R 'R+R '|M2(R)| '|M2(C)| '|M2(H)| '|M2(H)+M2(H)| '|M4(H)| '|M8(C)|))
(for ([n (in-range 16)])
  (check (format "bott-fock-class ~a = ~a" n (list-ref bott-table (modulo n 8)))
         (eq? (bott-fock-class (nat n)) (list-ref bott-table (modulo n 8)))))
(for ([n (in-range 8)])
  (check (format "period 8: class ~a = class ~a" n (+ n 8))
         (eq? (bott-fock-class (nat n)) (bott-fock-class (nat (+ n 8))))))

;; --- 7. (n+8) factorization: dimension check + mask split/reconstruction ---
(for ([n (in-range 6)])
  (check (format "2^(~a+8) = 2^~a * 256" n n)
         (fock-period-dim-check (nat n)))
  (check (format "2^(~a+8) = 2^~a * 256 (direct)" n n)
         (= (fock-dim (nat (+ n 8))) (* (fock-dim (nat n)) 256))))
;; Split/reconstruct a sample (n+8)-mode mask for n=4: mask 2730 = 0b101010101010.
(define split (fock-period-shift 4 2730))
(check "period-shift low 4 bits of 2730 = 10"
       (= (FockSplit-low split) 10))
(check "period-shift high 8 bits of 2730 = 170"
       (= (FockSplit-high split) 170))
(check "period-shift reconstructs the mask"
       (= (bitwise-ior (FockSplit-low split)
                       (arithmetic-shift (FockSplit-high split) 4))
          2730))
(check "period-shift of the vacuum mask is (0, 0)"
       (equal? (fock-period-shift 4 0) (FockSplit 0 0)))

;; --- 8. BENCHMARK BM4: 4-mode Fock space ---
;; Sequence: create-0, create-2, annihilate-0, create-1, annihilate-2
;; applied to the vacuum. Hand trace:
;;   |0000> -c0-> |0001> -c2-> -|0101> -a0-> -|0100>
;;   -c1-> -|0110> -a2-> +|0010>   (sign -1 from occupied mode 1 below 2)
(define bm4-ops : (Listof FockOp)
  (list (fock-create-op 0) (fock-create-op 2) (fock-annihilate-op 0)
        (fock-create-op 1) (fock-annihilate-op 2)))
(define-values (bm4-final bm4-touched bm4-opcount)
  (fock-apply-sequence/traced bm4-ops fock-vacuum))
(check "BM4 final state = |0010> with coefficient +1"
       (equal? bm4-final (list (cons 2 1))))
(check "BM4 op count = 5" (= bm4-opcount 5))
(check "BM4 terms touched = 5 (one sparse term per op)"
       (= bm4-touched 5))
(printf "BM4: sequence create-0 create-2 annihilate-0 create-1 annihilate-2 on vacuum~n")
(printf "BM4: final sparse state = ~a~n" bm4-final)
(printf "BM4: basis terms touched = ~a, operation count = ~a~n"
        bm4-touched bm4-opcount)
;; Time to generate the first 100 basis masks of n=12 lazily.
(define t0 (current-inexact-milliseconds))
(define first100 (fock-basis-take 12 100))
(define t1 (current-inexact-milliseconds))
(check "first 100 masks of n=12 are 0..99"
       (equal? first100 (for/list : (Listof Natural) ([k (in-range 100)])
                          (assert k natural?))))
(printf "BM4: first 100 basis masks of n=12 (lazy) in ~a ms~n" (- t1 t0))

(printf "fock tests: ~a passed, ~a failed~n" passes failures)
(exit (if (zero? failures) 0 1))
