;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

;; semantic-ir.lisp -- the typed semantic IR.
;;
;; An IR node is a list whose first element is one of the ten primitives.
;; Every node is a typed S-expression; the type-checker (type-checker.lisp)
;; validates a program before the JIT compiles it.
;;
;; This file also holds the IR kernel: the list helpers the other Lisp
;; files use. The runtime's own surface is small -- special forms
;; quote if lambda define set! begin let cond and or, and builtins
;; cons car cdr + - * / eq? = null? atom? list not print < > -- so the
;; helpers below are defined here from those, and nothing in this bridge
;; calls a function the runtime does not have. Load order:
;; zeta-zeros.lisp, semantic-ir.lisp, operator-registry.lisp,
;; type-checker.lisp, oracle.lisp.

;; --- kernel helpers (defined from the runtime's own builtins) ---

(define length
  (lambda (xs)
    (if (null? xs) 0 (+ 1 (length (cdr xs))))))

(define assoc
  (lambda (key alist)
    (cond ((null? alist) nil)
          ((= (car (car alist)) key) (car alist))
          (else (assoc key (cdr alist))))))

(define member
  (lambda (x xs)
    (cond ((null? xs) nil)
          ((= (car xs) x) #t)
          (else (member x (cdr xs))))))

(define append
  (lambda (xs ys)
    (if (null? xs) ys (cons (car xs) (append (cdr xs) ys)))))

(define append-all
  (lambda (xss)
    (if (null? xss)
        '()
        (append (car xss) (append-all (cdr xss))))))

(define map
  (lambda (f xs)
    (if (null? xs) '() (cons (f (car xs)) (map f (cdr xs))))))

(define nth
  (lambda (n xs)
    (if (= n 0) (car xs) (nth (- n 1) (cdr xs)))))

(define cadr
  (lambda (xs) (car (cdr xs))))

(define caddr
  (lambda (xs) (car (cdr (cdr xs)))))

;; --- the IR ---

;; Primitive opcode table, in the order the primitives were specified.
;; CONST 0 REF 1 APPLY 2 BIND 3 ASSERT 4 DEPEND 5 REDUCE 6 PROJECT 7
;; VERIFY 8 SEAL 9.
(define *ir-opcodes*
  '((const 0) (ref 1) (apply 2) (bind 3) (assert 4)
    (depend 5) (reduce 6) (project 7) (verify 8) (seal 9)))

;; (ir-opcode OP) -- numeric opcode of primitive OP, or nil when unknown.
(define ir-opcode
  (lambda (op)
    (let ((entry (assoc op *ir-opcodes*)))
      (if (null? entry) nil (cadr entry)))))

;; Node constructors. A node is (PRIMITIVE arg ...).
(define ir-const
  (lambda (value) (list 'const value)))
(define ir-ref
  (lambda (name) (list 'ref name)))
(define ir-apply
  (lambda (op args) (cons 'apply (cons op args))))
(define ir-bind
  (lambda (name expr) (list 'bind name expr)))
(define ir-assert
  (lambda (left right) (list 'assert left right)))
(define ir-depend
  (lambda (candidate reqs) (cons 'depend (cons candidate reqs))))
(define ir-reduce
  (lambda (op coll) (list 'reduce op coll)))
(define ir-project
  (lambda (expr target) (list 'project expr target)))
(define ir-verify
  (lambda (candidate) (list 'verify candidate)))
(define ir-seal
  (lambda (candidate) (list 'seal candidate)))

;; Node grammar, one line per primitive.
;;
;; (const VALUE)              VALUE is a number, string or symbol (an atom)
;; (ref NAME)                 NAME names an ontology entity or binding
;; (apply OP EXPR ...)        OP is a registered operator (operator-registry.lisp)
;; (bind NAME EXPR)           typed binding of NAME to the value of EXPR
;; (assert EXPR EXPR)         the two expressions must evaluate equal
;; (depend CANDIDATE REQ ...) CANDIDATE's requirements: (ref ...) nodes
;; (reduce OP EXPR)           fold the collection EXPR with operator OP
;; (project EXPR TARGET)      project EXPR into TARGET (spectral | residues | value)
;; (verify CANDIDATE)         invoke the independent oracle on CANDIDATE
;; (seal CANDIDATE)           record the immutable result receipt for CANDIDATE

;; (candidate-seed-index C) -- the 1-based spectral seed index of
;; candidate C, from the table in zeta-zeros.lisp.
(define candidate-seed-index
  (lambda (c)
    (let ((entry (assoc c *candidate-seed*)))
      (if (null? entry) nil (cadr entry)))))

;; (seed-gamma-string N) -- the exact decimal gamma of seed-N as a
;; string, N in 1..10. Strings, because the runtime has no floats.
(define seed-gamma-string
  (lambda (n)
    (nth (- n 1) *zeta-zero-strings*)))

;; (candidate-gamma-string C) -- the exact decimal gamma of the
;; spectral seed of candidate C.
(define candidate-gamma-string
  (lambda (c)
    (seed-gamma-string (candidate-seed-index c))))

;; ZM-02, lowered into the IR. The source form is the bridge illustration:
;;
;;   (candidate ZM-02
;;     (requires (pairwise-coprime moduli))
;;     (define M (reduce multiply moduli))
;;     (define residues (map-mod-add a b moduli))
;;     (assert-equal (crt-reconstruct residues moduli)
;;                   (mod (+ a b) M)))
;;
;; M is the product of the pairwise-coprime moduli. The assertion is the
;; Chinese remainder theorem: reconstruction from the residues equals
;; (a + b) mod M. The OWL evidence for ZM-02 pins the numbers:
;; a = 123456789, b = 987654321, M = 948892238557,
;; (a + b) mod M = 1111111110.
(define zm-02-program
  '((depend zm-02 (ref pairwise-coprime) (ref moduli))
    (bind m (reduce multiply (ref moduli)))
    (bind residues (apply map-mod-add (ref a) (ref b) (ref moduli)))
    (assert (apply crt-reconstruct (ref residues) (ref moduli))
            (apply mod (apply + (ref a) (ref b)) (ref m)))
    (verify zm-02)
    (seal zm-02)))
