#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Smoke test for the Hasse diagram cover-edge extraction and
;; contradiction pruning. Same 3-object contranominal scale as
;; test-lattice.rkt (Boolean lattice B3: 8 concepts, 12 cover edges).

(require racket/fixnum)
(require "next-closure.rkt")
(require "hasse.rkt")

(define failures : Natural 0)
(define (check [name : String] [ok? : Boolean])
  (unless ok?
    (set! failures (add1 failures))
    (printf "FAIL: ~a~n" name)))

;; --- Contranominal scale: g0={m0,m1}=3, g1={m1,m2}=6, g2={m0,m2}=5 ---
(define attr-rows : (Vectorof FxVector)
  (vector (fxvector 3) (fxvector 6) (fxvector 5)))
(define concepts-vec : (Vectorof Concept)
  (list->vector (all-concepts attr-rows 3)))
(check "all-concepts count = 8" (= (vector-length concepts-vec) 8))

;; --- 1. Hasse covers: B3 has 12 cover edges ---
(define edges (hasse-covers concepts-vec))
(check "hasse-covers count = 12" (= (length edges) 12))

;; Every edge is a strict cover: parent intent ⊂ child intent, parent index < child.
(define (edge-ok? [e : CoverEdge])
  (define p-int (Concept-intent (vector-ref concepts-vec (CoverEdge-parent e))))
  (define c-int (Concept-intent (vector-ref concepts-vec (CoverEdge-child e))))
  (and (< (CoverEdge-parent e) (CoverEdge-child e))
       (subset-bitset? p-int c-int)
       (not (fx= (fxvector-ref p-int 0) (fxvector-ref c-int 0)))))
(check "all edges are strict covers (parent < child, intent grows)"
       (andmap edge-ok? edges))

;; No duplicate edges.
(define edge-pairs (map (λ ([e : CoverEdge])
                         (cons (CoverEdge-parent e) (CoverEdge-child e)))
                       edges))
(check "no duplicate cover edges"
       (= (length edge-pairs) (set-count (list->set edge-pairs))))

;; --- 2. Prune: forbid any intent containing m0 (bit 0) ---
(define rules : (Listof ContradictionRule)
  (list (ContradictionRule 'spec-met+build-failed (fxvector 1))))
(define part (prune-contradictions concepts-vec edges rules))
;; Intents containing m0: {m0}, {m0,m1}, {m0,m2}, {m0,m1,m2} = 4 trash.
(check "prune valid = 4" (= (length (LatticePartition-valid part)) 4))
(check "prune bot-trash = 4" (= (length (LatticePartition-bot-trash part)) 4))
(check "prune violations = 4" (= (length (LatticePartition-violations part)) 4))
;; Clean edges among valid intents ({}, {m1}, {m2}, {m1,m2}): 4 edges.
(check "prune clean-edges = 4" (= (length (LatticePartition-edges part)) 4))
;; No clean edge touches a trash concept.
(define trash-set (list->set (LatticePartition-bot-trash part)))
(check "no clean edge touches trash"
       (andmap (λ ([e : CoverEdge])
                 (and (not (set-member? trash-set (CoverEdge-parent e)))
                      (not (set-member? trash-set (CoverEdge-child e)))))
               (LatticePartition-edges part)))

;; --- 3. Boundary: parent holds m1 (bit 1) cleanly, child trips the m0 rule ---
(define spec-mask (fxvector 2))
(define boundary (boundary-contradictions concepts-vec edges spec-mask rules))
;; {m1} -> {m0,m1} and {m1,m2} -> {m0,m1,m2} = 2 edges.
(check "boundary-contradictions count = 2" (= (length boundary) 2))
(check "every boundary edge's child violates the rule"
       (andmap (λ ([e : CoverEdge])
                 (and (concept-violation
                       (vector-ref concepts-vec (CoverEdge-child e)) rules)
                      #t))
               boundary))
(check "every boundary edge's parent is clean"
       (andmap (λ ([e : CoverEdge])
                 (not (concept-violation
                       (vector-ref concepts-vec (CoverEdge-parent e)) rules)))
               boundary))

(printf "hasse smoke: ~a failures~n" failures)
(exit (if (zero? failures) 0 1))
