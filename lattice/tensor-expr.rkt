#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; tensor-expr.rkt -- Symbolic tensor expression language.
;; BOTT-GALOIS SYMBOLIC TENSOR KERNEL, component 1-2 (part 1).
;;
;; Expressions (S-expressions, mirrored by the structs below):
;;   (tensor name shape grade)   leaf; shape is a list of dims, grade is
;;                               a Natural (the tensor's rank) or 'mixed
;;                               (a heterogeneous-rank sum)
;;   (contract A B i j)          contract index i of A with index j of B;
;;                               the two dims must be equal
;;   (outer A B)                 outer (tensor) product
;;   (permute A perm)            permute the indices of A by perm
;;   (add A B)                   elementwise sum (shapes must agree)
;;   (scale c A)                 scalar multiple, c an exact rational
;;
;; Grade arithmetic: grade = rank for a leaf; contract drops two ranks
;; (grade-A + grade-B - 2); outer adds ranks; permute/scale keep the
;; grade; add keeps the grade only when both operands agree, else 'mixed.
;; A grade is 'mixed exactly when the expression can denote tensors of
;; different ranks.
;;
;; The 6-bit invariant mask (expr-invariants) uses the bit positions of
;; compiler_manifest.rkt: 0 linearity, 1 symmetry, 2 rank-preserving,
;; 3 norm-preserving, 4 group-equivariant, 5 contraction-assoc.
;; Structural rules (documented approximations, computed from the
;; expression alone):
;;   0 linearity: every constructor is (multi)linear, so always set.
;;   1 symmetry: a leaf is symmetric iff it has rank >= 2 and all dims
;;      equal; composites require it of every child.
;;   2 rank-preserving: leaf/add/permute/scale preserve rank; a contract
;;      preserves rank iff the result rank equals both operand ranks
;;      (e.g. matmul 2x2 -> 2); an outer product preserves rank iff one
;;      operand is a scalar.
;;   3 norm-preserving: leaf/permute preserve the norm; scale preserves
;;      it iff |c| = 1; contract/outer/add do not in general.
;;   4 group-equivariant: propagated by AND, except a permute is
;;      equivariant only for the identity permutation (a nontrivial
;;      permutation is equivariant only under the permuted action).
;;   5 contraction-assoc: propagated by AND, and a contract node also
;;      requires its contracted dims to match (exact sums are
;;      schedule-independent only when the contraction is well-typed).
;;
;; tensor-shape assumes a well-formed expression and raises an error
;; otherwise; expr-type-check is the total version, returning a
;; TensorTypeError value instead of raising.

(require racket/fixnum)
(require "compiler_manifest.rkt")

(provide (struct-out TensorLeaf)
         (struct-out Contract)
         (struct-out Outer)
         (struct-out Permute)
         (struct-out Add)
         (struct-out Scale)
         (struct-out TensorTypeError)
         Expr Grade
         tensor-shape tensor-grade
         expr-well-formed? expr-type-check expr-error-message
         expr->sexp sexp->expr expr-invariants
         expr-cost expr-tensor-sig)

(define-type Grade (U Natural 'mixed))
(define-type Expr (U TensorLeaf Contract Outer Permute Add Scale))

(struct TensorLeaf ([name : Symbol] [shape : (Listof Natural)] [grade : Grade])
  #:transparent)
(struct Contract ([a : Expr] [b : Expr] [i : Natural] [j : Natural])
  #:transparent)
(struct Outer ([a : Expr] [b : Expr]) #:transparent)
(struct Permute ([a : Expr] [perm : (Listof Natural)]) #:transparent)
(struct Add ([a : Expr] [b : Expr]) #:transparent)
(struct Scale ([c : Exact-Rational] [a : Expr]) #:transparent)

;; A type error as a value (never raised by expr-type-check).
(struct TensorTypeError ([message : String]) #:transparent)

;; -------------------------------------------------------------------
;; Small shape helpers
;; -------------------------------------------------------------------

(: remove-index (-> (Listof Natural) Natural (Listof Natural)))
(define (remove-index xs k)
  (cond [(null? xs) '()]
        [(zero? k) (cdr xs)]
        [else (cons (car xs) (remove-index (cdr xs) (sub1 k)))]))

(: permute-shape (-> (Listof Natural) (Listof Natural) (Listof Natural)))
(define (permute-shape sh perm)
  (map (lambda ([k : Natural]) (list-ref sh k)) perm))

(: shape-product (-> (Listof Natural) Natural))
(define (shape-product sh)
  (for/fold ([acc : Natural 1]) ([d (in-list sh)]) (* acc d)))

;; A checked shape as a (Listof Positive-Integer) for TensorSig fields.
(: shape->positive (-> (Listof Natural) (Listof Positive-Integer)))
(define (shape->positive sh)
  (for/list : (Listof Positive-Integer)
    ([d (in-list sh)] #:when (positive? d))
    (cast d Positive-Integer)))

;; Collapse a type-check result to a shape or #f.
(: shape-or-false (-> (U (Listof Natural) TensorTypeError)
                      (U (Listof Natural) #f)))
(define (shape-or-false r)
  (if (TensorTypeError? r) #f r))

;; -------------------------------------------------------------------
;; Shape and grade
;; -------------------------------------------------------------------

(: tensor-shape (-> Expr (Listof Natural)))
(define (tensor-shape e)
  (cond
    [(TensorLeaf? e) (TensorLeaf-shape e)]
    [(Contract? e)
     (define sa (tensor-shape (Contract-a e)))
     (define sb (tensor-shape (Contract-b e)))
     (define i (Contract-i e))
     (define j (Contract-j e))
     (if (and (< i (length sa)) (< j (length sb))
              (= (list-ref sa i) (list-ref sb j)))
         (append (remove-index sa i) (remove-index sb j))
         (error 'tensor-shape
                "contract: index out of range or contracted dims differ: ~a"
                (expr->sexp e)))]
    [(Outer? e)
     (append (tensor-shape (Outer-a e)) (tensor-shape (Outer-b e)))]
    [(Permute? e)
     (permute-shape (tensor-shape (Permute-a e)) (Permute-perm e))]
    [(Add? e) (tensor-shape (Add-a e))]
    [(Scale? e) (tensor-shape (Scale-a e))]
    [else (error 'tensor-shape "unreachable")]))

(: tensor-grade (-> Expr Grade))
(define (tensor-grade e)
  (cond
    [(TensorLeaf? e) (TensorLeaf-grade e)]
    [(Contract? e)
     (define ga (tensor-grade (Contract-a e)))
     (define gb (tensor-grade (Contract-b e)))
     (cond [(and (natural? ga) (natural? gb))
            (define s (- (+ ga gb) 2))
            (if (>= s 0) (assert s natural?) 'mixed)]
           [else 'mixed])]
    [(Outer? e)
     (define ga (tensor-grade (Outer-a e)))
     (define gb (tensor-grade (Outer-b e)))
     (if (and (natural? ga) (natural? gb))
         (+ ga gb)
         'mixed)]
    [(Permute? e) (tensor-grade (Permute-a e))]
    [(Add? e)
     (define ga (tensor-grade (Add-a e)))
     (define gb (tensor-grade (Add-b e)))
     (if (equal? ga gb) ga 'mixed)]
    [(Scale? e) (tensor-grade (Scale-a e))]
    [else (error 'tensor-grade "unreachable")]))

;; -------------------------------------------------------------------
;; Well-formedness
;; -------------------------------------------------------------------

(: contract-indices-ok? (-> Contract Boolean))
(define (contract-indices-ok? e)
  (define sa (tensor-shape (Contract-a e)))
  (define sb (tensor-shape (Contract-b e)))
  (and (< (Contract-i e) (length sa))
       (< (Contract-j e) (length sb))
       (= (list-ref sa (Contract-i e)) (list-ref sb (Contract-j e)))))

(: contract-grade-ok? (-> Contract Boolean))
(define (contract-grade-ok? e)
  (define ga (tensor-grade (Contract-a e)))
  (define gb (tensor-grade (Contract-b e)))
  (or (eq? ga 'mixed)
      (eq? gb 'mixed)
      (>= (+ (assert ga natural?) (assert gb natural?)) 2)))

(: valid-perm? (-> (Listof Natural) Natural Boolean))
(define (valid-perm? perm rank)
  (and (= (length perm) rank)
       (andmap (lambda ([k : Natural]) (< k rank)) perm)
       (= (length (remove-duplicates perm)) rank)))

(: add-grades-ok? (-> Add Boolean))
(define (add-grades-ok? e)
  (define ga (tensor-grade (Add-a e)))
  (define gb (tensor-grade (Add-b e)))
  (or (equal? ga gb) (eq? ga 'mixed) (eq? gb 'mixed)))

(: expr-well-formed? (-> Expr Boolean))
(define (expr-well-formed? e)
  (cond
    [(TensorLeaf? e)
     (and (andmap positive? (TensorLeaf-shape e))
          (or (eq? (TensorLeaf-grade e) 'mixed)
              (= (assert (TensorLeaf-grade e) natural?)
                 (length (TensorLeaf-shape e)))))]
    [(Contract? e)
     (and (expr-well-formed? (Contract-a e))
          (expr-well-formed? (Contract-b e))
          (contract-indices-ok? e)
          (contract-grade-ok? e))]
    [(Outer? e)
     (and (expr-well-formed? (Outer-a e))
          (expr-well-formed? (Outer-b e)))]
    [(Permute? e)
     (and (expr-well-formed? (Permute-a e))
          (valid-perm? (Permute-perm e)
                       (length (tensor-shape (Permute-a e)))))]
    [(Add? e)
     (and (expr-well-formed? (Add-a e))
          (expr-well-formed? (Add-b e))
          (equal? (tensor-shape (Add-a e)) (tensor-shape (Add-b e)))
          (add-grades-ok? e))]
    [(Scale? e) (expr-well-formed? (Scale-a e))]
    [else (error 'expr-well-formed? "unreachable")]))

;; First well-formedness failure, as a message. Only called on an
;; expression expr-well-formed? already rejected (or a subexpression).
(: expr-error-message (-> Expr String))
(define (expr-error-message e)
  (cond
    [(TensorLeaf? e)
     (cond [(not (andmap positive? (TensorLeaf-shape e)))
            "tensor leaf has a non-positive dimension"]
           [(and (natural? (TensorLeaf-grade e))
                 (not (= (assert (TensorLeaf-grade e) natural?)
                         (length (TensorLeaf-shape e)))))
            "tensor leaf grade does not equal its rank"]
           [else "tensor leaf is ill-formed"])]
    [(Contract? e)
     (cond [(not (expr-well-formed? (Contract-a e)))
            (expr-error-message (Contract-a e))]
           [(not (expr-well-formed? (Contract-b e)))
            (expr-error-message (Contract-b e))]
           [(not (contract-indices-ok? e))
            "contract: index out of range or contracted dims differ"]
           [(not (contract-grade-ok? e))
            "contract: grades incompatible (sum of grades < 2)"]
           [else "contract is ill-formed"])]
    [(Outer? e)
     (cond [(not (expr-well-formed? (Outer-a e)))
            (expr-error-message (Outer-a e))]
           [(not (expr-well-formed? (Outer-b e)))
            (expr-error-message (Outer-b e))]
           [else "outer is ill-formed"])]
    [(Permute? e)
     (cond [(not (expr-well-formed? (Permute-a e)))
            (expr-error-message (Permute-a e))]
           [(not (valid-perm? (Permute-perm e)
                              (length (tensor-shape (Permute-a e)))))
            "permute: permutation is not a permutation of the index range"]
           [else "permute is ill-formed"])]
    [(Add? e)
     (cond [(not (expr-well-formed? (Add-a e)))
            (expr-error-message (Add-a e))]
           [(not (expr-well-formed? (Add-b e)))
            (expr-error-message (Add-b e))]
           [(not (equal? (tensor-shape (Add-a e)) (tensor-shape (Add-b e))))
            "add: operand shapes differ"]
           [(not (add-grades-ok? e))
            "add: operand grades differ and neither is mixed"]
           [else "add is ill-formed"])]
    [(Scale? e)
     (if (expr-well-formed? (Scale-a e))
         "scale is ill-formed"
         (expr-error-message (Scale-a e)))]
    [else (error 'expr-error-message "unreachable")]))

;; Total shape check: the result shape, or a TensorTypeError value.
(: expr-type-check (-> Expr (U (Listof Natural) TensorTypeError)))
(define (expr-type-check e)
  (if (expr-well-formed? e)
      (tensor-shape e)
      (TensorTypeError (expr-error-message e))))

;; -------------------------------------------------------------------
;; S-expression conversion (round-trip: sexp->expr . expr->sexp = id)
;; -------------------------------------------------------------------

(: expr->sexp (-> Expr Sexp))
(define (expr->sexp e)
  (cond
    [(TensorLeaf? e)
     (list 'tensor (TensorLeaf-name e)
           (TensorLeaf-shape e) (TensorLeaf-grade e))]
    [(Contract? e)
     (list 'contract (expr->sexp (Contract-a e))
           (expr->sexp (Contract-b e))
           (Contract-i e) (Contract-j e))]
    [(Outer? e)
     (list 'outer (expr->sexp (Outer-a e)) (expr->sexp (Outer-b e)))]
    [(Permute? e)
     (list 'permute (expr->sexp (Permute-a e)) (Permute-perm e))]
    [(Add? e)
     (list 'add (expr->sexp (Add-a e)) (expr->sexp (Add-b e)))]
    [(Scale? e)
     (list 'scale (Scale-c e) (expr->sexp (Scale-a e)))]
    [else (error 'expr->sexp "unreachable")]))

(: sexp->symbol (-> Any Symbol))
(define (sexp->symbol s)
  (if (symbol? s) s (error 'sexp->symbol "expected a symbol: ~a" s)))

(: sexp->natural (-> Any Natural))
(define (sexp->natural s)
  (if (exact-nonnegative-integer? s)
      (assert s natural?)
      (error 'sexp->natural "expected a natural: ~a" s)))

(: sexp->shape (-> Any (Listof Natural)))
(define (sexp->shape s)
  (cond [(list? s)
         (for/list : (Listof Natural) ([d (in-list s)])
           (sexp->natural d))]
        [else (error 'sexp->shape "expected a list of naturals: ~a" s)]))

(: sexp->grade (-> Any Grade))
(define (sexp->grade g)
  (cond [(eq? g 'mixed) 'mixed]
        [(exact-nonnegative-integer? g) (assert g natural?)]
        [else (error 'sexp->grade "expected a grade: ~a" g)]))

(: sexp->rational (-> Any Exact-Rational))
(define (sexp->rational c)
  (cond [(and (rational? c) (exact? c)) (cast c Exact-Rational)]
        [else (error 'sexp->rational "expected an exact rational: ~a" c)]))

;; Length of an s-expression list (0 when not a list). Needed because
;; pair? refines an s-expression to a Pairof whose tail is Any, which
;; length rejects.
(: sexp-length (-> Any Natural))
(define (sexp-length s)
  (cond [(list? s) (length s)]
        [else 0]))

(: sexp->expr (-> Any Expr))
(define (sexp->expr s)
  (cond
    [(and (pair? s) (eq? (car s) 'tensor) (= (sexp-length s) 4))
     (define lst (cast s (Listof Any)))
     (TensorLeaf (sexp->symbol (list-ref lst 1))
                 (sexp->shape (list-ref lst 2))
                 (sexp->grade (list-ref lst 3)))]
    [(and (pair? s) (eq? (car s) 'contract) (= (sexp-length s) 5))
     (define lst (cast s (Listof Any)))
     (Contract (sexp->expr (list-ref lst 1))
               (sexp->expr (list-ref lst 2))
               (sexp->natural (list-ref lst 3))
               (sexp->natural (list-ref lst 4)))]
    [(and (pair? s) (eq? (car s) 'outer) (= (sexp-length s) 3))
     (define lst (cast s (Listof Any)))
     (Outer (sexp->expr (list-ref lst 1)) (sexp->expr (list-ref lst 2)))]
    [(and (pair? s) (eq? (car s) 'permute) (= (sexp-length s) 3))
     (define lst (cast s (Listof Any)))
     (Permute (sexp->expr (list-ref lst 1)) (sexp->shape (list-ref lst 2)))]
    [(and (pair? s) (eq? (car s) 'add) (= (sexp-length s) 3))
     (define lst (cast s (Listof Any)))
     (Add (sexp->expr (list-ref lst 1)) (sexp->expr (list-ref lst 2)))]
    [(and (pair? s) (eq? (car s) 'scale) (= (sexp-length s) 3))
     (define lst (cast s (Listof Any)))
     (Scale (sexp->rational (list-ref lst 1)) (sexp->expr (list-ref lst 2)))]
    [else (error 'sexp->expr "malformed tensor sexp: ~a" s)]))

;; -------------------------------------------------------------------
;; 6-bit invariant mask (compiler_manifest.rkt bit positions)
;; -------------------------------------------------------------------

(: has-inv? (-> Fixnum Natural Boolean))
(define (has-inv? m b)
  (not (fx= (fxand m (fxlshift 1 b)) 0)))

(: leaf-symmetric? (-> TensorLeaf Boolean))
(define (leaf-symmetric? e)
  (define sh (TensorLeaf-shape e))
  (and (>= (length sh) 2)
       (andmap (lambda ([d : Natural]) (= d (car sh))) sh)))

(: identity-perm? (-> (Listof Natural) Boolean))
(define (identity-perm? p)
  (for/and : Boolean ([x (in-list p)] [k (in-naturals)]) (= x k)))

;; This contract node's own dims match (ignoring deeper failures).
(: contract-dims-match? (-> Contract Boolean))
(define (contract-dims-match? e)
  (define ra (shape-or-false (expr-type-check (Contract-a e))))
  (define rb (shape-or-false (expr-type-check (Contract-b e))))
  (cond [(and ra rb)
         (and (< (Contract-i e) (length ra))
              (< (Contract-j e) (length rb))
              (= (list-ref ra (Contract-i e))
                 (list-ref rb (Contract-j e))))]
        [else #f]))

(: contract-rank-preserving? (-> Contract Boolean))
(define (contract-rank-preserving? e)
  (define ra (shape-or-false (expr-type-check (Contract-a e))))
  (define rb (shape-or-false (expr-type-check (Contract-b e))))
  (define rc (shape-or-false (expr-type-check e)))
  (cond [(and ra rb rc)
         (and (= (length rc) (length ra))
              (= (length rc) (length rb)))]
        [else #f]))

(: outer-rank-preserving? (-> Outer Boolean))
(define (outer-rank-preserving? e)
  (define ra (shape-or-false (expr-type-check (Outer-a e))))
  (define rb (shape-or-false (expr-type-check (Outer-b e))))
  (cond [(and ra rb)
         (or (zero? (length ra)) (zero? (length rb)))]
        [else #f]))

(: expr-invariants (-> Expr Fixnum))
(define (expr-invariants e)
  (cond
    [(TensorLeaf? e)
     (inv-mask (append (list INV-LINEARITY INV-RANK-PRESERVING
                             INV-NORM-PRESERVING INV-EQUIVARIANT
                             INV-CONTRACTION-ASSOC)
                       (if (leaf-symmetric? e) (list INV-SYMMETRY) '())))]
    [(Contract? e)
     (define both (fxand (expr-invariants (Contract-a e))
                         (expr-invariants (Contract-b e))))
     (inv-mask (append (if (has-inv? both INV-LINEARITY)
                           (list INV-LINEARITY) '())
                       (if (has-inv? both INV-SYMMETRY)
                           (list INV-SYMMETRY) '())
                       (if (contract-rank-preserving? e)
                           (list INV-RANK-PRESERVING) '())
                       (if (has-inv? both INV-EQUIVARIANT)
                           (list INV-EQUIVARIANT) '())
                       (if (and (has-inv? both INV-CONTRACTION-ASSOC)
                                (contract-dims-match? e))
                           (list INV-CONTRACTION-ASSOC) '())))]
    [(Outer? e)
     (define both (fxand (expr-invariants (Outer-a e))
                         (expr-invariants (Outer-b e))))
     (inv-mask (append (if (has-inv? both INV-LINEARITY)
                           (list INV-LINEARITY) '())
                       (if (has-inv? both INV-SYMMETRY)
                           (list INV-SYMMETRY) '())
                       (if (outer-rank-preserving? e)
                           (list INV-RANK-PRESERVING) '())
                       (if (has-inv? both INV-EQUIVARIANT)
                           (list INV-EQUIVARIANT) '())
                       (if (has-inv? both INV-CONTRACTION-ASSOC)
                           (list INV-CONTRACTION-ASSOC) '())))]
    [(Permute? e)
     (define m (expr-invariants (Permute-a e)))
     (inv-mask (append (if (has-inv? m INV-LINEARITY)
                           (list INV-LINEARITY) '())
                       (if (has-inv? m INV-SYMMETRY)
                           (list INV-SYMMETRY) '())
                       (if (has-inv? m INV-RANK-PRESERVING)
                           (list INV-RANK-PRESERVING) '())
                       (if (has-inv? m INV-NORM-PRESERVING)
                           (list INV-NORM-PRESERVING) '())
                       (if (and (has-inv? m INV-EQUIVARIANT)
                                (identity-perm? (Permute-perm e)))
                           (list INV-EQUIVARIANT) '())
                       (if (has-inv? m INV-CONTRACTION-ASSOC)
                           (list INV-CONTRACTION-ASSOC) '())))]
    [(Add? e)
     (define both (fxand (expr-invariants (Add-a e))
                         (expr-invariants (Add-b e))))
     (inv-mask (append (if (has-inv? both INV-LINEARITY)
                           (list INV-LINEARITY) '())
                       (if (has-inv? both INV-SYMMETRY)
                           (list INV-SYMMETRY) '())
                       (if (has-inv? both INV-RANK-PRESERVING)
                           (list INV-RANK-PRESERVING) '())
                       (if (has-inv? both INV-EQUIVARIANT)
                           (list INV-EQUIVARIANT) '())
                       (if (has-inv? both INV-CONTRACTION-ASSOC)
                           (list INV-CONTRACTION-ASSOC) '())))]
    [(Scale? e)
     (define m (expr-invariants (Scale-a e)))
     (inv-mask (append (if (has-inv? m INV-LINEARITY)
                           (list INV-LINEARITY) '())
                       (if (has-inv? m INV-SYMMETRY)
                           (list INV-SYMMETRY) '())
                       (if (has-inv? m INV-RANK-PRESERVING)
                           (list INV-RANK-PRESERVING) '())
                       (if (and (has-inv? m INV-NORM-PRESERVING)
                                (= (abs (Scale-c e)) 1))
                           (list INV-NORM-PRESERVING) '())
                       (if (has-inv? m INV-EQUIVARIANT)
                           (list INV-EQUIVARIANT) '())
                       (if (has-inv? m INV-CONTRACTION-ASSOC)
                           (list INV-CONTRACTION-ASSOC) '())))]
    [else (error 'expr-invariants "unreachable")]))

;; -------------------------------------------------------------------
;; Symbolic operation counts: (values scalar-multiplications
;; scalar-additions). Cost model: a contract over a dim of size k with
;; an output of N entries costs N*k multiplications and N*(k-1)
;; additions; an outer product costs one multiplication per output
;; entry; an add costs one addition per entry; a scale costs one
;; multiplication per entry; a permute costs nothing; a leaf costs
;; nothing. Ill-formed subexpressions contribute only their children's
;; cost (their own node cost is 0).
;; -------------------------------------------------------------------

(: expr-cost (-> Expr (Values Natural Natural)))
(define (expr-cost e)
  (cond
    [(TensorLeaf? e) (values 0 0)]
    [(Contract? e)
     (define-values (ma aa) (expr-cost (Contract-a e)))
     (define-values (mb ab) (expr-cost (Contract-b e)))
     (define rc (shape-or-false (expr-type-check e)))
     (define ra (shape-or-false (expr-type-check (Contract-a e))))
     (define-values (m0 a0)
       (cond [(and rc ra (< (Contract-i e) (length ra)))
              (define k (list-ref ra (Contract-i e)))
              (define out (shape-product rc))
              (values (* out k)
                      (* out (if (zero? k) 0 (sub1 k))))]
             [else (values 0 0)]))
     (values (+ ma mb m0) (+ aa ab a0))]
    [(Outer? e)
     (define-values (ma aa) (expr-cost (Outer-a e)))
     (define-values (mb ab) (expr-cost (Outer-b e)))
     (define rc (shape-or-false (expr-type-check e)))
     (define m0 (if rc (shape-product rc) 0))
     (values (+ ma mb m0) (+ aa ab))]
    [(Permute? e) (expr-cost (Permute-a e))]
    [(Add? e)
     (define-values (ma aa) (expr-cost (Add-a e)))
     (define-values (mb ab) (expr-cost (Add-b e)))
     (define rc (shape-or-false (expr-type-check e)))
     (define a0 (if rc (shape-product rc) 0))
     (values (+ ma mb) (+ aa ab a0))]
    [(Scale? e)
     (define-values (m a) (expr-cost (Scale-a e)))
     (define rc (shape-or-false (expr-type-check e)))
     (define m0 (if rc (shape-product rc) 0))
     (values (+ m m0) a)]
    [else (error 'expr-cost "unreachable")]))

;; -------------------------------------------------------------------
;; Bridge to the compiler manifest: the TensorSig of an expression,
;; so verify-contraction-rewrite can certify a rewrite of it.
;; For a contract, v1/v2 are the operand shapes and v3 the result
;; shape; for any other expression v1/v2 are empty and v3 is its shape.
;; -------------------------------------------------------------------

(: expr-tensor-sig (-> Expr Symbol TensorSig))
(define (expr-tensor-sig e name)
  (cond
    [(Contract? e)
     (define sa (shape-or-false (expr-type-check (Contract-a e))))
     (define sb (shape-or-false (expr-type-check (Contract-b e))))
     (define sc (shape-or-false (expr-type-check e)))
     (TensorSig name
                (if sa (shape->positive sa) '())
                (if sb (shape->positive sb) '())
                (if sc (shape->positive sc) '())
                (expr-invariants e))]
    [else
     (define sc (shape-or-false (expr-type-check e)))
     (TensorSig name '() '()
                (if sc (shape->positive sc) '())
                (expr-invariants e))]))
