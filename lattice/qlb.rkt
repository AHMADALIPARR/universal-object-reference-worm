#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; QLB Part 1: FCA context, formal concepts, Hasse edges, and canonical
;; lemma addresses over the QLB lemma table (lattice/qlb-lemmas.rkt).
;; Reuses lattice.rkt (Galois closure / popcount), next-closure.rkt
;; (Ganter NextClosure, close-intent) and hasse.rkt (hasse-covers) — no
;; code is copied from them and none of them is edited here.
;;
;; Formal context (G, M, I):
;;   G = the 93 qlb-lemmas (objects: lemmas / theorems / operators /
;;       manifest records).
;;   M = 19 attributes: the 6 invariant bits (0 linearity, 1 symmetry,
;;       2 rank-preserving, 3 norm-preserving, 4 group-equivariant,
;;       5 contraction-assoc) + 6 evidence-kind attributes (6 kind-a,
;;       7 kind-b, 8 kind-c, 9 kind-d, 10 kind-e, 11 kind-undetermined)
;;       + 7 source-repo attributes (12 lexlean, 13 prismpm,
;;       14 lexlean-mcp, 15 compression, 16 hologram, 17 uor-matmul,
;;       18 uor-r4). Every object carries exactly one kind attribute and
;;       exactly one repo attribute, plus the invariant bits of its mask.
;;   A row's invariant bits are RECORDED associations only. The Racket
;;   mask comparison establishes COMPATIBILITY between registered
;;   invariant sets; the LCF thm (qlb-lemma-lcf-thm) is the SEMANTIC
;;   PROOF. A certified FCA bit is earned ONLY by an LCF thm, never by a
;;   mask alone — this module never treats a mask bit as a proof.
;;
;; Canonical address: a lemma's address is the lectic index of its own
;; object-concept — the formal concept whose intent is the Galois closure
;; of the lemma's attribute row (computed with close-intent from
;; next-closure.rkt). Address = concept-index. The stored values in
;; qlb-lemmas.rkt are rechecked here (qlb-stored-index-mismatches) and
;; `racket lattice/qlb.rkt` exits non-zero while any stored value differs
;; from the recomputation.
;;
;; The QLB lattice extension itself is the novel implementation built
;; from the manifest specs (Ahmad, 2026-11-28 ~02:17 PST): the manifest
;; is the authoritative spec source for the claimed Hologram / UOR-Matmul
;; / UOR-R4 systems, and this lattice — not a mirror of those repos — is
;; the real system built from those specs.

(require racket/fixnum)
(require "qlb-lemmas.rkt")
(require "next-closure.rkt")
(require "hasse.rkt")
(require (prefix-in lat: "lattice.rkt"))

(provide QLB-M qlb-attr-names qlb-context-rows
         qlb-concepts qlb-concepts-vector qlb-hasse-edges
         qlb-lemma-row qlb-object-concept-index qlb-lemma-computed-address
         qlb-address-table qlb-stored-index-mismatches
         qlb-counts-by-kind qlb-counts-by-repo
         fxvector-equal?)

;; -------------------------------------------------------------------
;; 1. Attributes
;; -------------------------------------------------------------------

(define QLB-M : Natural 19)

(define qlb-attr-names : (Listof Symbol)
  '(linearity symmetry rank-preserving norm-preserving
    group-equivariant contraction-assoc
    kind-a kind-b kind-c kind-d kind-e kind-undetermined
    repo-lexlean repo-prismpm repo-lexlean-mcp repo-compression
    repo-hologram repo-uor-matmul repo-uor-r4))

(: qlb-kind-index (-> Symbol Natural))
(define (qlb-kind-index k)
  (case k
    [(a) 0] [(b) 1] [(c) 2] [(d) 3] [(e) 4] [(undetermined) 5]
    [else (error 'qlb-kind-index "unknown kind ~a" k)]))

(: qlb-repo-index (-> Symbol Natural))
(define (qlb-repo-index r)
  (case r
    [(lexlean) 0] [(prismpm) 1] [(lexlean-mcp) 2] [(compression) 3]
    [(hologram) 4] [(uor-matmul) 5] [(uor-r4) 6]
    [else (error 'qlb-repo-index "unknown repo ~a" r)]))

;; -------------------------------------------------------------------
;; 2. Context rows: one single-word FxVector per lemma
;; -------------------------------------------------------------------

(: qlb-lemma-row (-> qlb-lemma FxVector))
(define (qlb-lemma-row lem)
  (define bs (make-fxvector 1 0))
  (define (set-bit! [j : Natural])
    (fxvector-set! bs 0 (fxior (fxvector-ref bs 0) (fxlshift 1 j))))
  ;; Invariant bits 0..5, straight from the lemma mask.
  (for ([b (in-range 6)]
        #:when (not (fx= 0 (fxand (qlb-lemma-mask lem) (fxlshift 1 b)))))
    (set-bit! (assert b natural?)))
  ;; Exactly one kind attribute (6..11) and one repo attribute (12..18).
  (set-bit! (+ 6 (qlb-kind-index (qlb-lemma-kind lem))))
  (set-bit! (+ 12 (qlb-repo-index (qlb-lemma-repo lem))))
  bs)

(define qlb-context-rows : (Vectorof FxVector)
  (list->vector (map qlb-lemma-row qlb-lemmas)))

;; -------------------------------------------------------------------
;; 3. Formal concepts (NextClosure, lectic order) + Hasse covers
;; -------------------------------------------------------------------

(define qlb-concepts : (Listof Concept)
  (all-concepts qlb-context-rows QLB-M))

(define qlb-concepts-vector : (Vectorof Concept)
  (list->vector qlb-concepts))

(define qlb-hasse-edges : (Listof CoverEdge)
  (hasse-covers qlb-concepts-vector))

;; -------------------------------------------------------------------
;; 4. Canonical addresses: object-concept index per lemma
;; -------------------------------------------------------------------

(: fxvector-equal? (-> FxVector FxVector Boolean))
(define (fxvector-equal? a b)
  (and (= (fxvector-length a) (fxvector-length b))
       (for/and : Boolean ([i (in-range (fxvector-length a))])
         (fx= (fxvector-ref a i) (fxvector-ref b i)))))

(: qlb-object-concept-index (-> Natural Natural))
(define (qlb-object-concept-index g)
  (define row (vector-ref qlb-context-rows g))
  (define-values (_ext closed-intent) (close-intent row qlb-context-rows QLB-M))
  (let loop : Natural ([i : Natural 0] [cs : (Listof Concept) qlb-concepts])
    (cond
      [(null? cs) (error 'qlb-object-concept-index
                         "no concept with the closed intent of object ~a" g)]
      [(fxvector-equal? (Concept-intent (car cs)) closed-intent) i]
      [else (loop (add1 i) (cdr cs))])))

(: qlb-lemma-computed-address (-> qlb-lemma Natural))
(define (qlb-lemma-computed-address lem)
  (define g (let loop : Natural ([i : Natural 0] [ls : (Listof qlb-lemma) qlb-lemmas])
              (cond
                [(null? ls) (error 'qlb-lemma-computed-address "lemma ~a not in table"
                                   (qlb-lemma-id lem))]
                [(eq? (qlb-lemma-id (car ls)) (qlb-lemma-id lem)) i]
                [else (loop (add1 i) (cdr ls))])))
  (qlb-object-concept-index g))

(: qlb-address-table (-> (Listof (List Symbol Natural Natural))))
(define (qlb-address-table)
  (for/list : (Listof (List Symbol Natural Natural))
    ([lem (in-list qlb-lemmas)]
     [g (in-naturals)])
    (define ci (qlb-object-concept-index (assert g natural?)))
    (list (qlb-lemma-id lem) ci ci)))

;; Stored values in qlb-lemmas.rkt must equal the recomputation.
;; Returns the ids whose stored concept-index or address differs.
(: qlb-stored-index-mismatches (-> (Listof Symbol)))
(define (qlb-stored-index-mismatches)
  (for/list : (Listof Symbol)
    ([lem (in-list qlb-lemmas)]
     [g (in-naturals)]
     #:when (let ([ci (qlb-object-concept-index (assert g natural?))])
              (or (not (= (qlb-lemma-concept-index lem) ci))
                  (not (= (qlb-lemma-address lem) ci)))))
    (qlb-lemma-id lem)))

;; -------------------------------------------------------------------
;; 5. Counts by kind and by repo (for the extraction manifest)
;; -------------------------------------------------------------------

(: qlb-counts-by-kind (-> (Listof (List Symbol Natural))))
(define (qlb-counts-by-kind)
  (for/list : (Listof (List Symbol Natural))
    ([k (in-list '(a b c d e undetermined))])
    (list k (length (filter (λ ([l : qlb-lemma]) (eq? (qlb-lemma-kind l) k))
                            qlb-lemmas)))))

(: qlb-counts-by-repo (-> (Listof (List Symbol Natural))))
(define (qlb-counts-by-repo)
  (for/list : (Listof (List Symbol Natural))
    ([r (in-list '(lexlean prismpm lexlean-mcp compression hologram uor-matmul uor-r4))])
    (list r (length (filter (λ ([l : qlb-lemma]) (eq? (qlb-lemma-repo l) r))
                            qlb-lemmas)))))

;; -------------------------------------------------------------------
;; 6. Report (module+ main: runs under `racket lattice/qlb.rkt` only)
;; -------------------------------------------------------------------

(module+ main
  (printf "=== QLB FCA context ===~n")
  (printf "objects (G) = ~a lemmas~n" qlb-lemma-count)
  (printf "attributes (M) = ~a~n" QLB-M)
  (printf "concepts = ~a~n" (length qlb-concepts))
  (printf "hasse edges = ~a~n" (length qlb-hasse-edges))
  (printf "counts by kind: ~a~n" (qlb-counts-by-kind))
  (printf "counts by repo: ~a~n" (qlb-counts-by-repo))
  (printf "lemmas with an LCF thm: ~a~n"
          (map qlb-lemma-id
               (filter (λ ([l : qlb-lemma]) (qlb-lemma-lcf-thm l)) qlb-lemmas)))
  (printf "=== Canonical lemma address table (id concept-index address) ===~n")
  (for ([row (in-list (qlb-address-table))])
    (printf "~a ~a ~a~n" (first row) (second row) (third row)))
  (define bad (qlb-stored-index-mismatches))
  (if (null? bad)
      (printf "stored concept-index/address values: all match recomputation~n")
      (begin
        (printf "STORED-INDEX-MISMATCH: ~a~n" bad)
        (exit 1))))
