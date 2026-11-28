#lang racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; QLB Part 2 shared data: the canonical lemma table (Part 1,
;; lattice/qlb-lemmas.rkt, 93 rows) plus the QROM payload encoding.
;;
;; ADDRESSING (read this before reusing the table):
;;   Part 1's `address` field is the FCA concept-index (lectic index of
;;   the lemma's own object-concept). It is NOT unique per row: 93 lemmas
;;   share only 29 distinct concept-indices (range 7..41). A QROM needs
;;   one address per stored row, so the QROM address is the ROW ORDINAL
;;   0..92 (7 qubits, N = 93, padding ordinals 93..127 carry no row).
;;   The canonical concept-index is carried IN the payload (data bits
;;   6..11), so the lookup still returns it: ordinal -> data word.
;;
;; MASK HONESTY:
;;   mask bits are RECORDED associations only. A bit is EARNED
;;   (certified) only when lcf-thm is present. Only 3 of 93 rows carry
;;   a nonzero mask (QLB-090 = 33, QLB-091 = 4, QLB-092 = 32); the other
;;   90 rows carry mask 0, meaning "no 6-bit tensor invariant recorded
;;   for this row in the seed corpus", NOT "this lemma has no invariants".
;;   The Racket mask comparison establishes COMPATIBILITY between
;;   registered invariant sets; the LCF thm is the SEMANTIC PROOF.
;;   Hologram / UOR-Matmul / UOR-R4 rows are kind (b) documented claim
;;   (Ahmad confirmed 2026-11-28 ~02:17 PST: the manifest is the spec,
;;   the repos are claims); no Rust source for them exists on this host
;;   and none is claimed to have been extracted.
;;
;; PAYLOAD (data register, 19 bits; bit 0 is the least significant):
;;   bits  0..5 : 6-bit invariant mask (0 linearity, 1 symmetry,
;;                 2 rank-preserving, 3 norm-preserving,
;;                 4 group-equivariant, 5 contraction-assoc)
;;   bits  6..11: concept-index (Part 1 canonical address, 7..41)
;;   bits 12..14: kind code (a=0, b=1, c=2, d=3, e=4, undetermined=5)
;;   bits 15..17: repo code (lexlean=0, lexlean-mcp=1, prismpm=2,
;;                 compression=3, hologram=4, uor-matmul=5, uor-r4=6)
;;   bit  18    : lcf-certified flag (1 iff lcf-thm is present)
;;
;; REGISTERS (27 qubits total):
;;   addr[7]  row ordinal 0..92 (padding 93..127, zero amplitude)
;;   data[19] mask + payload as above
;;   flag[1]  oracle phase-marking ancilla (returns to |0>)

(require "../lattice/qlb-lemmas.rkt")

(provide qlb-n
         qlb-naddr-bits
         qlb-npad
         qlb-required-mask
         qlb-lemma-at
         qlb-kind-code
         qlb-repo-code
         qlb-data-word
         qlb-data-word-mask
         qlb-data-word-concept
         qlb-data-word-kind
         qlb-data-word-repo
         qlb-data-word-lcf?
         qlb-match?
         qlb-classical-matches
         qlb-grover-theta
         qlb-grover-iterations
         qlb-grover-predicted-success
         qlb-lemmas
         qlb-lemma-count
         (struct-out qlb-lemma))

(define qlb-n (length qlb-lemmas))            ; 93
(define qlb-naddr-bits 7)                     ; ceil(log2 93) = 7
(define qlb-npad (- (expt 2 qlb-naddr-bits) qlb-n)) ; 128 - 93 = 35
(define qlb-required-mask 33)                 ; bits 0 + 5 (linearity +
                                               ; contraction-assoc), the
                                               ; manifest req-exact-contraction

(define (qlb-lemma-at ordinal)
  (list-ref qlb-lemmas ordinal))

(define (qlb-kind-code kind)
  (case kind
    [(a) 0] [(b) 1] [(c) 2] [(d) 3] [(e) 4]
    [(undetermined) 5]
    [else (error 'qlb-kind-code "unknown kind ~a" kind)]))

(define (qlb-repo-code repo)
  (case repo
    [(lexlean) 0] [(lexlean-mcp) 1] [(prismpm) 2] [(compression) 3]
    [(hologram) 4] [(uor-matmul) 5] [(uor-r4) 6]
    [else (error 'qlb-repo-code "unknown repo ~a" repo)]))

;; The 19-bit data word stored at a row ordinal.
(define (qlb-data-word lemma)
  (bitwise-ior
   (qlb-lemma-mask lemma)
   (arithmetic-shift (qlb-lemma-concept-index lemma) 6)
   (arithmetic-shift (qlb-kind-code (qlb-lemma-kind lemma)) 12)
   (arithmetic-shift (qlb-repo-code (qlb-lemma-repo lemma)) 15)
   (if (qlb-lemma-lcf-thm lemma)
       (arithmetic-shift 1 18)
       0)))

(define (qlb-data-word-mask w) (bitwise-and w 63))
(define (qlb-data-word-concept w) (bitwise-and (arithmetic-shift w -6) 63))
(define (qlb-data-word-kind w) (bitwise-and (arithmetic-shift w -12) 7))
(define (qlb-data-word-repo w) (bitwise-and (arithmetic-shift w -15) 7))
(define (qlb-data-word-lcf? w) (not (zero? (bitwise-and (arithmetic-shift w -18) 1))))

;; Mask-matching predicate: stored mask contains every required bit.
(define (qlb-match? lemma)
  (= (bitwise-and (qlb-lemma-mask lemma) qlb-required-mask)
     qlb-required-mask))

;; Classical exhaustive lookup (independent of any quantum circuit):
;; scan every ordinal, keep the rows whose mask contains the required bits.
(define qlb-classical-matches
  (for/list ([i (in-range qlb-n)]
             [lemma (in-list qlb-lemmas)]
             #:when (qlb-match? lemma))
    i))

;; Grover derivation for the actual match count M over N rows.
;;   sin^2(theta) = M / N;  k_opt = round(pi / (4 theta) - 1/2);
;;   P_success(k) = sin^2((2k+1) theta).
(define qlb-grover-theta
  (asin (sqrt (/ (length qlb-classical-matches) qlb-n))))

(define qlb-grover-iterations
  (inexact->exact
   (round (- (/ pi (* 4 qlb-grover-theta)) 1/2))))

(define (qlb-grover-predicted-success [k qlb-grover-iterations])
  (let ([s (sin (* (+ (* 2 k) 1) qlb-grover-theta))])
    (* s s)))
