#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Tests for tensor-fca.rkt: the concept lattice of the tensor
;; contraction context is verified BY COMPUTATION — lattice laws
;; (idempotent / commutative / associative / absorptive meet and join)
;; over all enumerated concepts, Galois closure of every concept,
;; top/bottom concepts, and Hasse cover consistency with the
;; meet/join partial order.

(require racket/fixnum)
(require "next-closure.rkt")
(require "hasse.rkt")
(require "tensor-fca.rkt")

(define failures : Natural 0)
(define passes : Natural 0)
(define (check [name : String] [ok? : Boolean])
  (if ok?
      (begin (set! passes (add1 passes))
             (printf "PASS: ~a~n" name))
      (begin (set! failures (add1 failures))
             (printf "FAIL: ~a~n" name))))

(define rows tensor-context-rows)
(define m TENSOR-M)
(define concepts : (Vectorof Concept) tensor-concepts-vector)
(define n (vector-length concepts))
(define concept-list (vector->list concepts))

;; Concept lookup by intent, for the meet/join-closure checks.
(: find-concept (-> Concept (Option Natural)))
(define (find-concept c)
  (for/or : (Option Natural) ([i (in-range n)])
    (and (concept-equal? c (vector-ref concepts (assert i natural?)))
         (assert i natural?))))

;; --- 1. Enumeration -------------------------------------------------
(printf "concepts: ~a~n" n)
(check "at least one concept" (> n 0))
(check "every concept is in the enumeration (find-concept)"
       (andmap (λ ([c : Concept]) (and (find-concept c) #t)) concept-list))

;; --- 2. Every concept is Galois-closed ------------------------------
;; close-intent(intent) must return the same extent and intent.
(define (galois-closed? [c : Concept])
  (define-values (ext int) (close-intent (Concept-intent c) rows m))
  (and (equal? ext (Concept-extent c))
       (fxvector-equal? int (Concept-intent c))))
(check "every concept extent/intent is Galois-closed (close-intent idempotent)"
       (andmap galois-closed? concept-list))

;; --- 3. Lattice laws on ALL pairs / triples ------------------------
;; meet/join stay inside the enumerated set (closure under the ops).
(check "meet of any two concepts is an enumerated concept"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (and (find-concept (concept-meet c1 c2 rows m)) #t))))
(check "join of any two concepts is an enumerated concept"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (and (find-concept (concept-join c1 c2 rows m)) #t))))

;; Idempotent.
(check "meet idempotent (c ^ c = c)"
       (andmap (λ ([c : Concept]) (concept-equal? (concept-meet c c rows m) c))
               concept-list))
(check "join idempotent (c v c = c)"
       (andmap (λ ([c : Concept]) (concept-equal? (concept-join c c rows m) c))
               concept-list))

;; Commutative.
(check "meet commutative"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (concept-equal? (concept-meet c1 c2 rows m)
                           (concept-meet c2 c1 rows m)))))
(check "join commutative"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (concept-equal? (concept-join c1 c2 rows m)
                           (concept-join c2 c1 rows m)))))

;; Associative (all triples).
(check "meet associative"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (for/and : Boolean ([c3 (in-list concept-list)])
             (concept-equal? (concept-meet (concept-meet c1 c2 rows m) c3 rows m)
                             (concept-meet c1 (concept-meet c2 c3 rows m) rows m))))))
(check "join associative"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (for/and : Boolean ([c3 (in-list concept-list)])
             (concept-equal? (concept-join (concept-join c1 c2 rows m) c3 rows m)
                             (concept-join c1 (concept-join c2 c3 rows m) rows m))))))

;; Absorptive: c v (c ^ d) = c and c ^ (c v d) = c.
(check "absorption: c v (c ^ d) = c"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (concept-equal? (concept-join c1 (concept-meet c1 c2 rows m) rows m) c1))))
(check "absorption: c ^ (c v d) = c"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (concept-equal? (concept-meet c1 (concept-join c1 c2 rows m) rows m) c1))))

;; Meet/join agree with the extent/intent definitions directly.
(define (meet-def-ok? [c1 : Concept] [c2 : Concept])
  (define mt (concept-meet c1 c2 rows m))
  (define union-int (bitset-or (Concept-intent c1) (Concept-intent c2)))
  (define-values (_e closed-union) (close-intent union-int rows m))
  (and (fxvector-equal? (Concept-intent mt) closed-union)
       (equal? (Concept-extent mt)
               (filter (λ ([g : Natural])
                         (and (member g (Concept-extent c1))
                              (member g (Concept-extent c2))
                              #t))
                       (Concept-extent c1)))))
(check "meet intent = closure of union, extent = intersection"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (meet-def-ok? c1 c2))))
(define (join-def-ok? [c1 : Concept] [c2 : Concept])
  (define jn (concept-join c1 c2 rows m))
  (fxvector-equal? (Concept-intent jn)
                   (bitset-and (Concept-intent c1) (Concept-intent c2))))
(check "join intent = intersection of intents"
       (for/and : Boolean ([c1 (in-list concept-list)])
         (for/and : Boolean ([c2 (in-list concept-list)])
           (join-def-ok? c1 c2))))

;; --- 4. Top and bottom ----------------------------------------------
;; Top: the concept whose extent is all objects. Bottom: the concept
;; with the smallest extent (reported as found, not assumed).
(define all-objs : (Listof Natural) '(0 1 2 3 4 5 6 7))
(define top-concept (concept-of all-objs rows m))
(check "top concept extent = all 8 objects"
       (equal? (Concept-extent top-concept) all-objs))
(check "top concept is enumerated"
       (and (find-concept top-concept) #t))
(define bottom-concept
  (for/fold ([best : Concept (vector-ref concepts 0)])
            ([c (in-list (cdr concept-list))])
    (if (< (length (Concept-extent c)) (length (Concept-extent best)))
        c
        best)))
(printf "top extent: ~a~n" (extent->object-names (Concept-extent top-concept)))
(printf "top intent: ~a~n" (intent->attr-names (Concept-intent top-concept)))
(printf "bottom extent: ~a~n" (extent->object-names (Concept-extent bottom-concept)))
(printf "bottom intent: ~a~n" (intent->attr-names (Concept-intent bottom-concept)))
(check "bottom concept is enumerated"
       (and (find-concept bottom-concept) #t))
(check "bottom extent is empty"
       (null? (Concept-extent bottom-concept)))
(check "bottom intent is the full attribute set (all 9 attributes)"
       (= (length (intent->attr-names (Concept-intent bottom-concept))) 9))
;; Top is the join of everything, bottom the meet of everything.
(define join-all
  (for/fold ([acc : Concept (vector-ref concepts 0)])
            ([c (in-list (cdr concept-list))])
    (concept-join acc c rows m)))
(define meet-all
  (for/fold ([acc : Concept (vector-ref concepts 0)])
            ([c (in-list (cdr concept-list))])
    (concept-meet acc c rows m)))
(check "join of all concepts = top" (concept-equal? join-all top-concept))
(check "meet of all concepts = bottom" (concept-equal? meet-all bottom-concept))

;; --- 5. concept-of / invariant-closed? ------------------------------
(check "concept-of all objects = top"
       (concept-equal? (concept-of all-objs rows m) top-concept))
(check "concept-of singleton contains that object"
       (for/and : Boolean ([g (in-range TENSOR-G)])
         (and (member (assert g natural?) (Concept-extent (concept-of (list (assert g natural?)) rows m))) #t)))
(check "every object family is invariant-closed (intent-up is closed)"
       (for/and : Boolean ([g (in-range TENSOR-G)])
         (invariant-closed? (list (assert g natural?)) rows m)))
(check "invariant-closed? holds for the full family"
       (invariant-closed? all-objs rows m))
;; Attribute-set closure: {linearity} is closed (every object is linear,
;; common intent of all objects is exactly {linearity}).
(check "{linearity} alone is a closed attribute set"
       (attribute-set-closed? (attr-bitset '(0)) rows m))
;; {symmetry} is NOT closed: only Cl41 + permute carry it, and their
;; common intent is {linearity, symmetry, norm-preserving,
;; group-equivariant, contraction-assoc}.
(check "{symmetry} alone is NOT a closed attribute set"
       (not (attribute-set-closed? (attr-bitset '(1)) rows m)))
(define-values (sym-ext sym-closed) (close-intent (attr-bitset '(1)) rows m))
(check "closure of {symmetry} has extent {clifford-mul-Cl41, permute}"
       (equal? (extent->object-names sym-ext) '(clifford-mul-Cl41 permute)))
(check "closure of {symmetry} = {linearity symmetry norm-preserving group-equivariant contraction-assoc}"
       (equal? (intent->attr-names sym-closed)
               '(linearity symmetry norm-preserving group-equivariant contraction-assoc)))

;; --- 6. Hasse covers consistent with the meet/join order ------------
(define edges (hasse-covers concepts))
(printf "hasse edges: ~a~n" (length edges))
(check "at least one Hasse edge" (> (length edges) 0))
;; Every edge: parent intent strictly inside child intent, and no
;; concept strictly between (cover, not just order).
(define (cover-ok? [e : CoverEdge])
  (define p (vector-ref concepts (CoverEdge-parent e)))
  (define c (vector-ref concepts (CoverEdge-child e)))
  (define p-int (Concept-intent p))
  (define c-int (Concept-intent c))
  (and (subset-bitset? p-int c-int)
       (not (fxvector-equal? p-int c-int))
       ;; No concept strictly between parent and child.
       (not (ormap (λ ([k : Concept])
                     (define k-int (Concept-intent k))
                     (and (subset-bitset? p-int k-int)
                          (not (fxvector-equal? p-int k-int))
                          (subset-bitset? k-int c-int)
                          (not (fxvector-equal? k-int c-int))))
                   concept-list))
       ;; Order agrees with meet/join: in the extent-inclusion order
       ;; the parent (larger extent, smaller intent) is the GREATER
       ;; element, so meet(parent, child) = child, join = parent.
       (concept-equal? (concept-meet p c rows m) c)
       (concept-equal? (concept-join p c rows m) p)))
(check "every Hasse edge is a strict cover with no concept between, agreeing with meet/join"
       (andmap cover-ok? edges))
;; No duplicate edges.
(define edge-pairs (map (λ ([e : CoverEdge])
                         (cons (CoverEdge-parent e) (CoverEdge-child e)))
                       edges))
(check "no duplicate Hasse edges"
       (= (length edge-pairs) (set-count (list->set edge-pairs))))
;; Every comparable pair is connected by a chain of cover edges
;; (transitive closure of edges covers the order): check the converse
;; direction — every cover edge's endpoints are comparable, already
;; shown above; here check edge count is sane vs. concept count.
(check "hasse edge count < concept count squared"
       (< (length edges) (* n n)))

(printf "tensor-fca: ~a passes, ~a failures; concepts=~a edges=~a~n"
        passes failures n (length edges))
(exit (if (zero? failures) 0 1))
