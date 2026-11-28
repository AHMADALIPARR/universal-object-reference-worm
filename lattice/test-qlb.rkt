#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Tests for the QLB Part 1 lattice extension (lattice/qlb.rkt).
;; Verifies the canonical lemma table, the FCA context, the concept
;; lattice, the Hasse edges, and the stored canonical addresses — all
;; by recomputation, never by trusting the stored values.
;; Exits 0 only when every check passes.

(require racket/fixnum)
(require "qlb-lemmas.rkt")
(require "qlb.rkt")
(require "next-closure.rkt")
(require "hasse.rkt")
(require (prefix-in lat: "lattice.rkt"))

(define failures : Natural 0)
(define (check [name : String] [ok? : Boolean])
  (unless ok?
    (set! failures (add1 failures))
    (printf "FAIL: ~a~n" name)))

;; --- 1. Table shape ---
(check "qlb-lemma-count = 93 (60 prior + 33 new)"
       (= qlb-lemma-count 93))
(check "qlb-lemmas length = 93" (= (length qlb-lemmas) 93))
(define ids (map qlb-lemma-id qlb-lemmas))
(check "all ids unique"
       (= (length ids) (length (remove-duplicates ids))))
(check "all masks in 0..63"
       (andmap (λ ([l : qlb-lemma])
                 (and (>= (qlb-lemma-mask l) 0) (<= (qlb-lemma-mask l) 63)))
               qlb-lemmas))
(check "all kinds in {a b c d e undetermined}"
       (andmap (λ ([l : qlb-lemma])
                 (if (member (qlb-lemma-kind l)
                             '(a b c d e undetermined)) #t #f))
               qlb-lemmas))
(check "all repos in the 7-repo enum"
       (andmap (λ ([l : qlb-lemma])
                 (if (member (qlb-lemma-repo l)
                             '(lexlean prismpm lexlean-mcp compression
                               hologram uor-matmul uor-r4)) #t #f))
               qlb-lemmas))
(check "counts by kind sum to 93"
       (= (apply + (map (λ ([p : (List Symbol Natural)]) (second p))
                        (qlb-counts-by-kind))) 93))
(check "counts by kind = ((a 47) (b 25) (c 6) (d 8) (e 4) (undetermined 3))"
       (equal? (qlb-counts-by-kind)
               '((a 47) (b 25) (c 6) (d 8) (e 4) (undetermined 3))))
(check "counts by repo sum to 93"
       (= (apply + (map (λ ([p : (List Symbol Natural)]) (second p))
                        (qlb-counts-by-repo))) 93))

;; --- 2. LCF distinction: only the four model theorems carry an lcf-thm ---
(define with-thm (filter (λ ([l : qlb-lemma]) (qlb-lemma-lcf-thm l)) qlb-lemmas))
(check "exactly 4 lemmas carry an LCF thm" (= (length with-thm) 4))
(check "LCF thm ids are QLB-090..QLB-093"
       (equal? (map qlb-lemma-id with-thm)
               '(QLB-090 QLB-091 QLB-092 QLB-093)))
(check "uor-matmul-e8 mask = 33 (linearity + contraction-assoc)"
       (= (qlb-lemma-mask (list-ref qlb-lemmas 89)) 33))
(check "hologram-lut-u8 mask = 4 (rank-preserving)"
       (= (qlb-lemma-mask (list-ref qlb-lemmas 90)) 4))
(check "ax-sum-append-assoc mask = 32 (contraction-assoc)"
       (= (qlb-lemma-mask (list-ref qlb-lemmas 91)) 32))
(check "every other lemma has lcf-thm #f"
       (andmap (λ ([l : qlb-lemma]) (not (qlb-lemma-lcf-thm l)))
               (append (take qlb-lemmas 89) (drop qlb-lemmas 93))))
(check "Hologram/UOR-Matmul/UOR-R4 manifest rows are kind (b), never (a)"
       (andmap (λ ([l : qlb-lemma]) (eq? (qlb-lemma-kind l) 'b))
               (take (drop qlb-lemmas 82) 7)))

;; --- 3. FCA context: 93 objects, 19 attributes ---
(check "context rows = 93" (= (vector-length qlb-context-rows) 93))
(check "concepts = 43" (= (length qlb-concepts) 43))
(check "hasse edges = 93" (= (length qlb-hasse-edges) 93))
;; Top concept (lectic index 0): empty intent, extent = all objects.
(check "top concept intent empty"
       (fx= (fxvector-ref (Concept-intent (list-ref qlb-concepts 0)) 0) 0))
(check "top concept extent = all 93 objects"
       (= (length (Concept-extent (list-ref qlb-concepts 0))) 93))
;; Every object-concept contains its object and closes its row.
(check "every lemma lies in its object-concept extent"
       (andmap (λ ([g : Natural])
                 (if (member g (Concept-extent
                                (list-ref qlb-concepts
                                          (qlb-object-concept-index g)))) #t #f))
               (range 93)))
(check "every object-concept intent is a superset of its row"
       (andmap (λ ([g : Natural])
                 (subset-bitset? (vector-ref qlb-context-rows g)
                                 (Concept-intent
                                  (list-ref qlb-concepts
                                            (qlb-object-concept-index g)))))
               (range 93)))
;; Galois closure (lattice.rkt) agrees with NextClosure on a sample row.
(define-values (ext int) (lat:galois-close (list 89) qlb-context-rows 1))
(check "lattice.rkt galois-close({QLB-090}) extent contains 89"
       (if (member 89 ext) #t #f))
(check "lattice.rkt galois-close intent = QLB-090 row closure"
       (fxvector-equal?
        int
        (Concept-intent (list-ref qlb-concepts (qlb-object-concept-index 89)))))

;; --- 4. Hasse edges are strict covers, parent < child, no duplicates ---
(define (edge-ok? [e : CoverEdge])
  (define p-int (Concept-intent (vector-ref qlb-concepts-vector (CoverEdge-parent e))))
  (define c-int (Concept-intent (vector-ref qlb-concepts-vector (CoverEdge-child e))))
  (and (< (CoverEdge-parent e) (CoverEdge-child e))
       (subset-bitset? p-int c-int)
       (not (fxvector-equal? p-int c-int))))
(check "all Hasse edges are strict covers" (andmap edge-ok? qlb-hasse-edges))
(check "no duplicate Hasse edges"
       (= (length qlb-hasse-edges)
          (length (remove-duplicates qlb-hasse-edges))))

;; --- 5. Stored canonical addresses match recomputation ---
(check "no stored concept-index/address mismatches"
       (null? (qlb-stored-index-mismatches)))
(check "address table has 93 rows, address = concept-index"
       (and (= (length (qlb-address-table)) 93)
            (andmap (λ ([r : (List Symbol Natural Natural)])
                      (= (second r) (third r)))
                    (qlb-address-table))))
(check "address table ids match the lemma table in order"
       (equal? (map (λ ([r : (List Symbol Natural Natural)]) (first r))
                    (qlb-address-table)) ids))

(printf "test-qlb: ~a failure(s) / 93 lemmas, 43 concepts, 93 Hasse edges~n"
        failures)
(exit (if (zero? failures) 0 1))
