;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

;; oracle.lisp -- evaluate mathematical invariants.
;;
;; The oracle runs the candidate's invariant in pure Lisp, using only
;; the runtime's confirmed builtins (cons car cdr + - * / = < null?
;; atom? list, and the special forms). The arithmetic is i64: the
;; runtime has no floats, so the f64 spectral values stay in WASM
;; linear memory and the oracle works on the integer side -- moduli,
;; residues, counts. A failure is a failure, recorded as such; the
;; oracle never overrides a verdict.
;;
;; The CRT check below is the ZM-02 invariant, executed: reconstruction
;; from the residues of (a + b) over pairwise-coprime moduli equals
;; (a + b) mod M. The OWL evidence pins a = 123456789, b = 987654321,
;; M = 948892238557, (a + b) mod M = 1111111110.

;; (mod A B) -- A mod B for integers, via truncating division.
(define mod
  (lambda (a b)
    (- a (* (/ a b) b))))

;; (mod-pos A M) -- A mod M in [0, M), for possibly negative A.
(define mod-pos
  (lambda (a m)
    (let ((r (mod a m)))
      (if (< r 0) (+ r m) r))))

;; (gcd A B) -- Euclidean algorithm.
(define gcd
  (lambda (a b)
    (if (= b 0) a (gcd b (mod a b)))))

;; (egcd A B) -- (G X Y) with G = gcd(A, B) and A*X + B*Y = G.
(define egcd
  (lambda (a b)
    (if (= b 0)
        (list a 1 0)
        (let ((rec (egcd b (mod a b))))
          (list (car rec)
                (caddr rec)
                (- (cadr rec) (* (/ a b) (caddr rec))))))))

;; (mod-inv A M) -- the inverse of A mod M, or nil when there is none.
(define mod-inv
  (lambda (a m)
    (let ((rec (egcd a m)))
      (if (= (car rec) 1)
          (mod-pos (cadr rec) m)
          nil))))

;; (product XS) -- the product of an integer list.
(define product
  (lambda (xs)
    (if (null? xs) 1 (* (car xs) (product (cdr xs))))))

;; (map-mod-add A B MODULI) -- ((A + B) mod m) for each modulus m.
(define map-mod-add
  (lambda (a b moduli)
    (if (null? moduli)
        '()
        (cons (mod (+ a b) (car moduli))
              (map-mod-add a b (cdr moduli))))))

;; (crt-sum RESIDUES MODULI M-TOTAL ACC) -- the CRT sum, one term per
;; modulus: r_i * (M / m_i) * inv((M / m_i) mod m_i), accumulated mod
;; M-TOTAL at every step so the accumulator stays below M-TOTAL. (The
;; raw sum can exceed i64 for large moduli; the reduced sum is
;; congruent to it, so the reconstruction is unchanged.)
(define crt-sum
  (lambda (residues moduli m-total acc)
    (if (null? residues)
        acc
        (let ((mi (car moduli)))
          (crt-sum (cdr residues)
                   (cdr moduli)
                   m-total
                   (mod (+ acc
                           (mod (* (mod (* (car residues) (/ m-total mi)) m-total)
                                  (mod-inv (mod (/ m-total mi) mi) mi))
                                m-total))
                        m-total))))))

;; (crt-reconstruct RESIDUES MODULI) -- the CRT reconstruction: the
;; unique value mod (product MODULI) with the given residues.
(define crt-reconstruct
  (lambda (residues moduli)
    (let ((m-total (product moduli)))
      (mod (crt-sum residues moduli m-total 0) m-total))))

;; (pairwise-coprime? MODULI) -- true when every pair is coprime.
(define pairwise-coprime?
  (lambda (moduli)
    (if (null? moduli)
        #t
        (if (pairwise-coprime-rest? (car moduli) (cdr moduli))
            (pairwise-coprime? (cdr moduli))
            #f))))

(define pairwise-coprime-rest?
  (lambda (m rest)
    (if (null? rest)
        #t
        (if (= (gcd m (car rest)) 1)
            (pairwise-coprime-rest? m (cdr rest))
            #f))))

;; (crt-check A B MODULI) -- the ZM-02 invariant as a boolean: CRT
;; reconstruction of the residues of (A + B) equals (A + B) mod M,
;; with M the product of the moduli. Requires pairwise-coprime moduli.
(define crt-check
  (lambda (a b moduli)
    (if (pairwise-coprime? moduli)
        (let ((m (product moduli)))
          (= (crt-reconstruct (map-mod-add a b moduli) moduli)
             (mod (+ a b) m)))
        #f)))

;; ZM-02 invariant, in IR form (data, for the type-checker and the JIT).
(define zm-02-invariant
  '(assert (apply crt-reconstruct
                 (apply map-mod-add (ref a) (ref b) (ref moduli))
                 (ref moduli))
           (apply mod (apply + (ref a) (ref b)) (ref m))))

;; (oracle-verify CANDIDATE A B MODULI) -- run the candidate's
;; invariant and return #t or #f. This is the VERIFY primitive's
;; implementation for the candidates the oracle knows.
(define oracle-verify
  (lambda (candidate a b moduli)
    (cond ((= candidate 'zm-02) (crt-check a b moduli))
          (else #f))))

;; (zeta-gamma-matches? SEED-INDEX GAMMA-STRING) -- true when the
;; gamma string equals the stored decimal for 1-based SEED-INDEX.
;; Guards the spectral seeds against drift between the OWL and the
;; string table.
(define zeta-gamma-matches?
  (lambda (seed-index gamma-string)
    (= gamma-string (seed-gamma-string seed-index))))
