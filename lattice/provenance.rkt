#lang typed/racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; provenance.rkt — BOTT-GALOIS SYMBOLIC TENSOR KERNEL, component 10.
;; Canonical serialization for tensor expressions, contraction results,
;; and proof artifacts. The canonical string is the exact input to
;; hashing (see lattice/provenance.janet); it must be byte-stable.
;;
;; Canonical form rules (implemented exactly, no exceptions):
;;   * expressions serialize as S-expressions;
;;   * symbols are lower-cased;
;;   * integers are decimal;
;;   * rationals are num/den in lowest terms (Racket rationals are
;;     always stored reduced, so numerator/denominator are already
;;     lowest terms);
;;   * strings serialize double-quoted with \ and " escaped;
;;   * lists serialize in fixed order:
;;       tensor fields:   name shape grade invmask
;;       contract fields: left right left-idx right-idx result
;;       proof fields:    theorem-id statement prover result
;;   * no whitespace variation: single spaces between elements,
;;     no trailing space, no leading space.
;; Every function here is total over its declared input type and
;; deterministic: the same input always yields the same string.
;;
;; Sibling components tensor-expr.rkt, clifford.rkt, fock.rkt and
;; tensor-fca.rkt do not exist yet (2026-11-28); the TensorExpr /
;; ContractionResult / ProofArtifact shapes below are the canonical
;; forms defined by this component for them to share.

(provide (struct-out TensorExpr)
         (struct-out ContractionResult)
         (struct-out ProofArtifact)
         canonical-sexp
         canonical-tensor
         canonical-contraction-result
         canonical-proof-artifact)

;; ------------------------------------------------------------------
;; Structured artifacts (fixed field order — see header)
;; ------------------------------------------------------------------

(struct TensorExpr
  ([name    : Symbol]
   [shape   : (Listof Natural)]
   [grade   : Natural]
   [invmask : Natural])
  #:transparent)

(struct ContractionResult
  ([left     : TensorExpr]
   [right    : TensorExpr]
   [left-idx : Natural]
   [right-idx : Natural]
   [result   : TensorExpr])
  #:transparent)

(struct ProofArtifact
  ([theorem-id : Symbol]
   [statement  : String]
   [prover     : Symbol]
   [result     : Symbol])
  #:transparent)

;; ------------------------------------------------------------------
;; String escaping (canonical quoted strings)
;; ------------------------------------------------------------------

(: escape-canonical-string (-> String String))
(define (escape-canonical-string s)
  ;; Backslash first, so later insertions are not re-escaped.
  (define s1 (string-replace s "\\" "\\\\"))
  (define s2 (string-replace s1 "\"" "\\\""))
  (define s3 (string-replace s2 "\n" "\\n"))
  (define s4 (string-replace s3 "\t" "\\t"))
  s4)

;; ------------------------------------------------------------------
;; Generic canonical S-expression serializer
;; ------------------------------------------------------------------

(: canonical-sexp (-> Sexp String))
(define (canonical-sexp v)
  (cond
    [(symbol? v) (string-downcase (symbol->string v))]
    [(exact-integer? v) (number->string v)]
    [(rational? v)
     ;; Racket rationals are stored in lowest terms.
     (string-append (number->string (numerator v))
                    "/"
                    (number->string (denominator v)))]
    [(real? v) (number->string v)]
    [(string? v) (string-append "\"" (escape-canonical-string v) "\"")]
    [(boolean? v) (if v "#t" "#f")]
    [(null? v) "()"]
    [(pair? v)
     ;; Proper lists join elements with single spaces; an improper
     ;; tail (not reachable from a well-formed S-expression, but
     ;; total over Sexp) serializes dotted.
     (let loop ([p : Sexp v] [acc : (Listof String) '()])
       (cond
         [(null? p)
          (string-append "(" (string-join (reverse acc) " ") ")")]
         [(pair? p)
          (loop (cdr p) (cons (canonical-sexp (car p)) acc))]
         [else
          (string-append "(" (string-join (reverse acc) " ")
                         " . " (canonical-sexp p) ")")]))]
    [else (error 'canonical-sexp "unsupported S-expression value: ~a" v)]))

;; ------------------------------------------------------------------
;; Artifact serializers (fixed field order)
;; ------------------------------------------------------------------

(: canonical-tensor (-> TensorExpr String))
(define (canonical-tensor t)
  ;; (tensor <name> <shape> <grade> <invmask>)
  (string-append "(tensor "
                 (canonical-sexp (TensorExpr-name t))
                 " "
                 (canonical-sexp (TensorExpr-shape t))
                 " "
                 (number->string (TensorExpr-grade t))
                 " "
                 (number->string (TensorExpr-invmask t))
                 ")"))

(: canonical-contraction-result (-> ContractionResult String))
(define (canonical-contraction-result c)
  ;; (contract <left> <right> <left-idx> <right-idx> <result>)
  (string-append "(contract "
                 (canonical-tensor (ContractionResult-left c))
                 " "
                 (canonical-tensor (ContractionResult-right c))
                 " "
                 (number->string (ContractionResult-left-idx c))
                 " "
                 (number->string (ContractionResult-right-idx c))
                 " "
                 (canonical-tensor (ContractionResult-result c))
                 ")"))

(: canonical-proof-artifact (-> ProofArtifact String))
(define (canonical-proof-artifact p)
  ;; (proof <theorem-id> "<statement>" <prover> <result>)
  (string-append "(proof "
                 (canonical-sexp (ProofArtifact-theorem-id p))
                 " "
                 (canonical-sexp (ProofArtifact-statement p))
                 " "
                 (canonical-sexp (ProofArtifact-prover p))
                 " "
                 (canonical-sexp (ProofArtifact-result p))
                 ")"))
