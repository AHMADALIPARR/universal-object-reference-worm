#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; test-provenance.rkt — tests for lattice/provenance.rkt (component 10).
;; Serializes 5 artifacts (2 tensor expressions, 2 contraction results,
;; 1 proof artifact), checks exact canonical strings, checks
;; determinism (serialize twice, strings equal), checks the generic
;; serializer rules (lower-case symbols, lowest-terms rationals,
;; decimal integers, single-space/no-trailing-space layout), and
;; writes the 5 canonical strings to canonical-artifacts.txt
;; (one "<kind>\t<canonical>" line per artifact) for
;; lattice/provenance.janet to hash.
;;
;; Run from the lattice directory (or anywhere; paths are resolved
;; relative to this file):
;;   racket test-provenance.rkt
;; Exit 0 only if all checks pass.

(require racket/string racket/runtime-path)
(require "provenance.rkt")

(define-runtime-path here ".")

(define failures : Natural 0)
(define (check [name : String] [ok? : Boolean])
  (unless ok?
    (set! failures (add1 failures))
    (printf "FAIL: ~a~n" name)))

;; ------------------------------------------------------------------
;; The 5 artifacts
;; ------------------------------------------------------------------

(define tensor-a
  (TensorExpr 'uor-matmul-e8 '(64 1024) 2 33))
(define tensor-b
  (TensorExpr 'hologram-lut-gelu '(64 4096) 1 3))
(define tensor-c
  (TensorExpr 'contracted-e8 '(64 4096) 2 33))
(define tensor-d
  (TensorExpr 'fused-gelu '(64 4096) 1 3))

(define contract-1
  (ContractionResult tensor-a tensor-b 1 0 tensor-c))
(define contract-2
  (ContractionResult tensor-b tensor-b 0 0 tensor-d))

(define proof-1
  (ProofArtifact 'contraction-assoc
                 "forall T : V1 x V2 -> V3, contract is associative"
                 'isabelle
                 'proved))

;; ------------------------------------------------------------------
;; 1. Exact canonical strings
;; ------------------------------------------------------------------

(define canon-a (canonical-tensor tensor-a))
(define canon-b (canonical-tensor tensor-b))
(define canon-c1 (canonical-contraction-result contract-1))
(define canon-c2 (canonical-contraction-result contract-2))
(define canon-p1 (canonical-proof-artifact proof-1))

(check "tensor-a canonical"
       (equal? canon-a "(tensor uor-matmul-e8 (64 1024) 2 33)"))
(check "tensor-b canonical"
       (equal? canon-b "(tensor hologram-lut-gelu (64 4096) 1 3)"))
(check "contract-1 canonical"
       (equal? canon-c1
               "(contract (tensor uor-matmul-e8 (64 1024) 2 33) (tensor hologram-lut-gelu (64 4096) 1 3) 1 0 (tensor contracted-e8 (64 4096) 2 33))"))
(check "contract-2 canonical"
       (equal? canon-c2
               "(contract (tensor hologram-lut-gelu (64 4096) 1 3) (tensor hologram-lut-gelu (64 4096) 1 3) 0 0 (tensor fused-gelu (64 4096) 1 3))"))
(check "proof-1 canonical"
       (equal? canon-p1
               "(proof contraction-assoc \"forall T : V1 x V2 -> V3, contract is associative\" isabelle proved)"))

;; ------------------------------------------------------------------
;; 2. Determinism: serialize twice, strings equal
;; ------------------------------------------------------------------

(check "tensor-a deterministic"
       (equal? canon-a (canonical-tensor tensor-a)))
(check "tensor-b deterministic"
       (equal? canon-b (canonical-tensor tensor-b)))
(check "contract-1 deterministic"
       (equal? canon-c1 (canonical-contraction-result contract-1)))
(check "contract-2 deterministic"
       (equal? canon-c2 (canonical-contraction-result contract-2)))
(check "proof-1 deterministic"
       (equal? canon-p1 (canonical-proof-artifact proof-1)))

;; ------------------------------------------------------------------
;; 3. Generic serializer rules
;; ------------------------------------------------------------------

(check "symbol lower-cased"
       (equal? (canonical-sexp 'FOO-Bar) "foo-bar"))
(check "integer decimal"
       (equal? (canonical-sexp -7) "-7"))
(check "rational lowest terms (6/4 -> 3/2)"
       (equal? (canonical-sexp 6/4) "3/2"))
(check "rational lowest terms (10/4 -> 5/2)"
       (equal? (canonical-sexp 10/4) "5/2"))
(check "nested list, single spaces, no trailing space"
       (equal? (canonical-sexp '(A (B 1/2) "x"))
               "(a (b 1/2) \"x\")"))
(check "empty list"
       (equal? (canonical-sexp '()) "()"))
(check "no trailing space in any canonical string"
       (for/and : Boolean ([s (in-list (list canon-a canon-b canon-c1 canon-c2 canon-p1))])
         (and (not (string-suffix? s " "))
              (not (string-prefix? s " "))
              (not (string-contains? s "  ")))))

;; ------------------------------------------------------------------
;; 4. Emit the input file for provenance.janet
;;    One "<kind>\t<canonical>" line per artifact, in order.
;; ------------------------------------------------------------------

(define artifacts-path (build-path here "canonical-artifacts.txt"))
(call-with-output-file artifacts-path
  #:exists 'truncate
  (lambda ([out : Output-Port])
    (for ([line (in-list (list (string-append "tensor-expr\t" canon-a)
                               (string-append "tensor-expr\t" canon-b)
                               (string-append "contraction\t" canon-c1)
                               (string-append "contraction\t" canon-c2)
                               (string-append "proof\t" canon-p1)))])
      (displayln line out))))

(printf "wrote ~a~n" artifacts-path)
(for ([s (in-list (list canon-a canon-b canon-c1 canon-c2 canon-p1))])
  (printf "  ~a~n" s))

(printf "provenance: ~a failures~n" failures)
(exit (if (zero? failures) 0 1))
