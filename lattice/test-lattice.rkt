#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; Smoke test for the lattice computational foundation.
;; Small 3-object contranominal scale (each object misses exactly one
;; attribute): 8 formal concepts, Galois closure, Jaccard, power iteration.

;; lattice.rkt and next-closure.rkt both provide intent-up/extent-down
;; (separate implementations); import only what the test needs from each.
(require racket/fixnum racket/flonum)
(require "lattice.rkt")
(require (only-in "next-closure.rkt" all-concepts Concept Concept-intent close-intent!))

(define failures : Natural 0)
(define (check [name : String] [ok? : Boolean])
  (unless ok?
    (set! failures (add1 failures))
    (printf "FAIL: ~a~n" name)))

;; --- 1. classify-inductive: all three routes ---
(define v1 (classify-inductive (RawAtom 1 'OB-01 (SpecMet "s1") (BuildPassed 12345))))
(check "spec-met+passed -> VerifiedIssue" (VerifiedIssue? v1))
(define v2 (classify-inductive (RawAtom 2 'SM-23 (OpenIssue) (BuildFailed 'sbom))))
(check "open -> TrackedIssue" (TrackedIssue? v2))
(define v3 (classify-inductive (RawAtom 3 'SP-07 (SpecMet "s3") (BuildFailed 'sbom))))
(check "spec-met+failed -> BotTrash" (BotTrash? v3))
(define v4 (classify-inductive (RawAtom 4 'OB-01 (OpenIssue) (BuildPassed 999))))
(check "open+passed -> TrackedIssue" (TrackedIssue? v4))

;; --- 2. Galois closure on the contranominal scale ---
;; g0={m0,m1}=3, g1={m1,m2}=6, g2={m0,m2}=5 (3 attributes, 1 word)
(define attr-rows : (Vectorof FxVector)
  (vector (fxvector 3) (fxvector 6) (fxvector 5)))
(define-values (ext int) (galois-close (list 0) attr-rows 1))
(check "galois-close({g0}) extent = (0)" (equal? ext (list 0)))
(check "galois-close({g0}) intent = {m0,m1}" (fx= (fxvector-ref int 0) 3))
(define-values (ext-all int-all) (galois-close (list 0 1 2) attr-rows 1))
(check "galois-close(all) intent empty" (fx= (fxvector-ref int-all 0) 0))

;; --- 3. NextClosure: 8 concepts for the 3-element contranominal scale ---
(define concepts (all-concepts attr-rows 3))
(check "all-concepts count = 8" (= (length concepts) 8))
(define intents (map (lambda ([c : Concept]) (fxvector-ref (Concept-intent c) 0)) concepts))
(check "top concept intent 0 present" (if (member 0 intents) #t #f))
(check "bottom concept intent 7 present" (if (member 7 intents) #t #f))

;; --- 4. Jaccard + power iteration over closed intents ---
(define a (fxvector 3))
(define b (fxvector 3))
(define c (fxvector 6))
(check "jaccard identical = 1.0" (fl= (lattice-jaccard a b) 1.0))
(check "jaccard {0,1} vs {1,2} = 1/3" (fl= (lattice-jaccard a c) (/ 1.0 3.0)))
(define nodes : (Vectorof FxVector)
  (list->vector (map Concept-intent concepts)))
(define top-vec (power-iter-top nodes #:iters 25))
(check "power-iter-top length = 8" (= (flvector-length top-vec) 8))
(check "power-iter-top all non-negative"
       (for/and : Boolean ([i (in-range (flvector-length top-vec))])
         (fl>= (flvector-ref top-vec i) 0.0)))

;; --- 5. Fused close-intent! (flat G*W arena) agrees with close-intent ---
;; Flat arena for the same contranominal scale: rows g0=3, g1=6, g2=5 (W=1).
(define arena : FxVector (fxvector 3 6 5))
(define out-B : FxVector (make-fxvector 1 0))
(define cand : FxVector (fxvector 3))  ; intent {m0,m1}
(close-intent! arena 3 1 cand out-B)
(check "close-intent! {m0,m1} -> {m0,m1}" (fx= (fxvector-ref out-B 0) 3))
(define cand-all : FxVector (fxvector 0))  ; empty intent
(close-intent! arena 3 1 cand-all out-B)
(check "close-intent! {} -> {} (top intent)" (fx= (fxvector-ref out-B 0) 0))
(define cand-full : FxVector (fxvector 7))  ; intent {m0,m1,m2}
(close-intent! arena 3 1 cand-full out-B)
;; No row contains {m0,m1,m2}, so nothing is ANDed in and out-B stays the
;; full 60-bit WORD-MASK; the closure intent masked to the 3 attributes is 7.
(check "close-intent! {m0,m1,m2} low 3 bits = 7 (bottom intent)"
       (fx= (fxand (fxvector-ref out-B 0) 7) 7))

(printf "lattice smoke: ~a failures~n" failures)
(exit (if (zero? failures) 0 1))
