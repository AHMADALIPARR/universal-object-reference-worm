#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; clifford.rkt -- Real Clifford algebras Cl(p,q).
;; BOTT-GALOIS SYMBOLIC TENSOR KERNEL, component 1-2 (part 2).
;;
;; A multivector is an exact association list blade -> rational
;; coefficient. A blade is a sorted list of generator indices, a subset
;; of {0 .. n-1} where n = p + q; the grade of a blade is its length.
;; All arithmetic is exact (rationals only, no floats anywhere).
;;
;; Graded geometric product (e_i are the generators):
;;   e_i^2 = +1 for i < p, -1 for i >= p
;;   e_i * e_j = -e_j * e_i for i /= j
;;   product of blades: the symmetric-difference blade, with sign
;;   (-1)^(number of swaps needed to sort the concatenation) times the
;;   product of e_i^2 over the generators common to both blades.
;;
;; Bott periodicity: the Morita class of Cl(p,q) depends only on
;; s = (p - q) mod 8, with matrix size fixed by dim Cl(p,q) = 2^(p+q):
;;   s=0 R, s=1 R+R, s=2 R, s=3 C, s=4 H, s=5 H+H, s=6 H, s=7 C
;; (matrix size m satisfies m^2 * dim(K) [* 2 if a direct sum] = 2^n).
;; Hence Cl(p+8,q) has the same Morita class as Cl(p,q): period 8.
;; The negative-signature duals Cl(0,q) fall out of the same table with
;; s = (-q) mod 8: C, H, H+H, M2(H), M4(C), M8(R), M8(R)+M8(R), M16(R).

(provide (struct-out CliffordSig)
         Blade Multivector
         clifford-signature clifford-generator
         clifford-zero clifford-one
         clifford-add clifford-neg clifford-scale clifford-mul
         blade-product blade-grade make-blade
         mv-canonical mv=?
         scalar-part grade-part
         grade-involution reversion clifford-conjugation
         bott-class clifford-morita-class clifford-period-shift
         clifford-product-cost)

(define-type Blade (Listof Natural))
(define-type Multivector (Listof (Pairof Blade Exact-Rational)))

(struct CliffordSig ([p : Natural] [q : Natural] [n : Natural])
  #:transparent)

;; -------------------------------------------------------------------
;; Blades
;; -------------------------------------------------------------------

;; Build a blade from generator indices (sorted, deduplicated).
(: make-blade (-> (Listof Natural) Blade))
(define (make-blade xs)
  (remove-duplicates (sort xs <)))

(: blade-grade (-> Blade Natural))
(define (blade-grade b)
  (length b))

;; Lexicographic order on blades (shorter first when a prefix).
(: blade<? (-> Blade Blade Boolean))
(define (blade<? a b)
  (cond [(null? a) (not (null? b))]
        [(null? b) #f]
        [(< (car a) (car b)) #t]
        [(> (car a) (car b)) #f]
        [else (blade<? (cdr a) (cdr b))]))

;; Symmetric difference of two sorted blades, still sorted.
(: blade-symdiff (-> Blade Blade Blade))
(define (blade-symdiff a b)
  (cond [(null? a) b]
        [(null? b) a]
        [(= (car a) (car b)) (blade-symdiff (cdr a) (cdr b))]
        [(< (car a) (car b)) (cons (car a) (blade-symdiff (cdr a) b))]
        [else (cons (car b) (blade-symdiff a (cdr b)))]))

;; Product of two blades: (symmetric-difference blade . sign), where
;; sign = (-1)^(swaps to sort a ++ b) * prod_{i in a /\ b} e_i^2.
(: blade-product (-> CliffordSig Blade Blade (Pairof Blade Exact-Rational)))
(define (blade-product sig a b)
  (define swaps
    (for/sum : Natural ([x (in-list a)])
      (for/sum : Natural ([y (in-list b)] #:when (> x y)) 1)))
  (define common
    (filter (lambda ([x : Natural]) (if (member x b) #t #f)) a))
  (define sq-sign
    (for/product : Integer ([x (in-list common)])
      (if (< x (CliffordSig-p sig)) 1 -1)))
  (define sign : Exact-Rational
    (* (if (even? swaps) 1 -1) sq-sign))
  (cons (blade-symdiff a b) sign))

;; -------------------------------------------------------------------
;; Multivectors: canonical form is sorted by blade<? with like blades
;; combined and zero coefficients dropped.
;; -------------------------------------------------------------------

(: mv-canonical (-> Multivector Multivector))
(define (mv-canonical mv)
  (define acc
    (for/fold : Multivector ([acc : Multivector '()]) ([t (in-list mv)])
      (define b (car t))
      (define c (cdr t))
      (define old (assoc b acc))
      (cond [old
             (define s (+ (cdr old) c))
             (define without
               (filter (lambda ([u : (Pairof Blade Exact-Rational)])
                         (not (equal? (car u) b)))
                       acc))
             (if (zero? s) without (cons (cons b s) without))]
            [(zero? c) acc]
            [else (cons t acc)])))
  (sort acc (lambda ([x : (Pairof Blade Exact-Rational)]
                    [y : (Pairof Blade Exact-Rational)])
              (blade<? (car x) (car y)))))

;; Exact equality of multivectors (up to canonical form).
(: mv=? (-> Multivector Multivector Boolean))
(define (mv=? x y)
  (equal? (mv-canonical x) (mv-canonical y)))

;; -------------------------------------------------------------------
;; Algebra
;; -------------------------------------------------------------------

(: clifford-signature (-> Natural Natural CliffordSig))
(define (clifford-signature p q)
  (CliffordSig p q (+ p q)))

(define clifford-zero : Multivector '())

(define clifford-one : Multivector (list (cons (ann '() Blade) 1)))

(: clifford-generator (-> CliffordSig Natural Multivector))
(define (clifford-generator sig i)
  (if (< i (CliffordSig-n sig))
      (list (cons (list i) 1))
      (error 'clifford-generator
             "generator index ~a out of range for Cl(~a,~a)"
             i (CliffordSig-p sig) (CliffordSig-q sig))))

(: clifford-add (-> Multivector Multivector Multivector))
(define (clifford-add x y)
  (mv-canonical (append x y)))

(: clifford-neg (-> Multivector Multivector))
(define (clifford-neg x)
  (map (lambda ([t : (Pairof Blade Exact-Rational)])
         (cons (car t) (- (cdr t))))
       x))

(: clifford-scale (-> Exact-Rational Multivector Multivector))
(define (clifford-scale c x)
  (if (zero? c)
      '()
      (mv-canonical
       (map (lambda ([t : (Pairof Blade Exact-Rational)])
              (cons (car t) (* c (cdr t))))
            x))))

(: clifford-mul (-> CliffordSig Multivector Multivector Multivector))
(define (clifford-mul sig x y)
  (mv-canonical
   (for*/list : Multivector ([tx (in-list x)] [ty (in-list y)])
     (define bp (blade-product sig (car tx) (car ty)))
     (cons (car bp) (* (cdr bp) (cdr tx) (cdr ty))))))

;; -------------------------------------------------------------------
;; Involutions and projections
;; -------------------------------------------------------------------

;; Grade involution: (-1)^grade on each blade. An automorphism:
;; (a*b)^ = a^ * b^.
(: grade-involution (-> Multivector Multivector))
(define (grade-involution mv)
  (map (lambda ([t : (Pairof Blade Exact-Rational)])
         (cons (car t)
               (if (even? (length (car t))) (cdr t) (- (cdr t)))))
       mv))

;; Reversion: reverse the order of the generators in each blade;
;; a grade-k blade picks up (-1)^(k(k-1)/2). An anti-automorphism:
;; (a*b)~ = b~ * a~.
(: reversion (-> Multivector Multivector))
(define (reversion mv)
  (map (lambda ([t : (Pairof Blade Exact-Rational)])
         (define k (length (car t)))
         (define flips (quotient (* k (- k 1)) 2))
         (cons (car t)
               (if (even? flips) (cdr t) (- (cdr t)))))
       mv))

;; Clifford conjugation: grade involution after reversion.
(: clifford-conjugation (-> Multivector Multivector))
(define (clifford-conjugation mv)
  (grade-involution (reversion mv)))

;; Coefficient of the empty blade (the scalar part), else 0.
(: scalar-part (-> Multivector Exact-Rational))
(define (scalar-part mv)
  (define t (assoc '() mv))
  (if t (cdr t) 0))

;; All terms of exactly grade k.
(: grade-part (-> Multivector Natural Multivector))
(define (grade-part mv k)
  (filter (lambda ([t : (Pairof Blade Exact-Rational)])
            (= (length (car t)) k))
          mv))

;; Bott periodicity: Morita class of Cl(p,q)
;; -------------------------------------------------------------------
;; Two levels, kept distinct on purpose:
;;   * bott-class returns the algebra itself, WITH matrix size, as in
;;     the period-8 table (Cl(0,0)=R, Cl(2,0)=M2(R), Cl(8,0)=M16(R)).
;;   * clifford-morita-class returns the Morita class: the underlying
;;     division algebra and whether the algebra splits, with matrix
;;     size forgotten ('R, 'R+R, 'C, 'H, 'H+H). Two algebras in the
;;     same Morita class differ only by a matrix factor M_m(-).
;; The Morita class depends only on s = (p - q) mod 8, with matrix
;; size fixed by dim Cl(p,q) = 2^(p+q):
;;   s=0 R, s=1 R+R, s=2 R, s=3 C, s=4 H, s=5 H+H, s=6 H, s=7 C
;; Hence Cl(p+8,q) has the same Morita class as Cl(p,q): period 8.
;; The negative-signature duals Cl(0,q) fall out of the same table
;; with s = (-q) mod 8: C, H, H+H, M2(H), M4(C), M8(R), M8(R)+M8(R),
;; M16(R).
;; -------------------------------------------------------------------

(: pow2 (-> Integer Natural))
(define (pow2 e)
  (if (< e 0)
      (error 'pow2 "negative exponent: ~a" e)
      (for/fold ([m : Natural 1]) ([_ (in-range e)]) (* m 2))))

;; Shared period-8 table: (values division-algebra splits? log2-size).
(: bott-table (-> Natural Natural (Values Symbol Boolean Natural)))
(define (bott-table p q)
  (define n (+ p q))
  (define s (modulo (- p q) 8))
  (cond [(= s 0) (values 'R #f (pow2 (quotient n 2)))]
        [(= s 1) (values 'R #t (pow2 (quotient (- n 1) 2)))]
        [(= s 2) (values 'R #f (pow2 (quotient n 2)))]
        [(= s 3) (values 'C #f (pow2 (quotient (- n 1) 2)))]
        [(= s 4) (values 'H #f (pow2 (quotient (- n 2) 2)))]
        [(= s 5) (values 'H #t (pow2 (quotient (- n 3) 2)))]
        [(= s 6) (values 'H #f (pow2 (quotient (- n 2) 2)))]
        [(= s 7) (values 'C #f (pow2 (quotient (- n 1) 2)))]
        [else (error 'bott-table "unreachable")]))

;; Morita class of Cl(p,q) as a symbol: 'R, 'C, 'H, 'R+R, 'H+H.
(: clifford-morita-class (-> Natural Natural Symbol))
(define (clifford-morita-class p q)
  (define-values (k sum? _m) (bott-table p q))
  (if sum? (string->symbol (format "~a+~a" k k)) k))

;; Algebra of Cl(p,q) as a symbol: 'R, 'C, 'H, 'R+R, 'H+H,
;; 'M2(R), 'M2(C), 'M2(H), 'M2(H)+M2(H), 'M4(H), 'M8(C), 'M16(R), ...
(: bott-class (-> Natural Natural Symbol))
(define (bott-class p q)
  (define n (+ p q))
  (define-values (k sum? m) (bott-table p q))
  (define dim-k (cond [(eq? k 'R) 1] [(eq? k 'C) 2] [else 4]))
  ;; Dimension self-check: m^2 * dim(K) [* 2 if a direct sum] = 2^n.
  (unless (= (* (* m m) dim-k (if sum? 2 1)) (pow2 n))
    (error 'bott-class "internal dimension mismatch for Cl(~a,~a)" p q))
  (cond [(and (= m 1) (not sum?)) k]
        [(and (= m 1) sum?) (string->symbol (format "~a+~a" k k))]
        [sum? (string->symbol (format "M~a(~a)+M~a(~a)" m k m k))]
        [else (string->symbol (format "M~a(~a)" m k))]))

;; Bott periodicity, period 8: Cl(p+8,q) is Morita equivalent to Cl(p,q),
;; i.e. both have the same Morita class (the matrix sizes differ by a
;; factor of 16: Cl(p+8,q) = Cl(p,q) (x) M16(R) up to Morita equivalence).
(: clifford-period-shift (-> Natural Natural Boolean))
(define (clifford-period-shift p q)
  (equal? (clifford-morita-class (+ p 8) q) (clifford-morita-class p q)))

;; -------------------------------------------------------------------
;; Symbolic operation counts for a geometric product: (values
;; scalar-multiplications scalar-additions). One coefficient
;; multiplication per pair of terms; combining the terms that land on
;; the same blade costs (count - 1) additions per blade, i.e.
;; total-pairs minus distinct result blades.
;; -------------------------------------------------------------------

(: clifford-product-cost
   (-> CliffordSig Multivector Multivector (Values Natural Natural)))
(define (clifford-product-cost sig x y)
  (define pairs (* (length x) (length y)))
  (define blades
    (remove-duplicates
     (for*/list : (Listof Blade) ([tx (in-list x)] [ty (in-list y)])
       (car (blade-product sig (car tx) (car ty))))))
  (values pairs (assert (- pairs (length blades)) natural?)))
