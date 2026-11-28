;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

;; Smoke test for funtan/lattice.lisp — run with: sbcl --non-interactive --load test-lattice.lisp
(load "funtan/lattice.lisp")

(defvar *failures* 0)
(defun check (name got expected)
  (if (equal got expected)
      (format t "PASS ~a => ~a~%" name got)
      (progn (incf *failures*)
             (format t "FAIL ~a => got ~a expected ~a~%" name got expected))))

;; --- classify-inductive ---
;; valid: spec-met + passed
(multiple-value-bind (tag atom)
    (classify-inductive (make-atom 1 :ob01 '(:spec-met 30.4) '(:passed #xdeadbeef)))
  (declare (ignore atom))
  (check "classify valid (spec-met+passed)" tag :valid))
;; tracked: open claim, any build
(multiple-value-bind (tag atom)
    (classify-inductive (make-atom 2 :sm23 '(:open) '(:failed :sbom)))
  (declare (ignore atom))
  (check "classify tracked (open+failed)" tag :tracked))
;; bot: spec-met + failed (contradiction)
(multiple-value-bind (tag atom)
    (classify-inductive (make-atom 3 :sp07 '(:spec-met 12) '(:failed :sbom)))
  (declare (ignore atom))
  (check "classify bot (spec-met+failed)" tag :bot))

;; --- Galois closure on a tiny 3-issue, 1-word context ---
;; attr-rows: issue 0 has attrs {0,1}, issue 1 has {1,2}, issue 2 has {0,2}
;; bit 0 = attr 0, bit 1 = attr 1, bit 2 = attr 2
(let* ((words 1)
       (attr-rows (vector (make-array 1 :element-type '(unsigned-byte 64) :initial-element #b011)
                          (make-array 1 :element-type '(unsigned-byte 64) :initial-element #b110)
                          (make-array 1 :element-type '(unsigned-byte 64) :initial-element #b101))))
  ;; A = {0,1}: intent = {1} (bit 1), extent = {0,1}
  (multiple-value-bind (extent intent)
      (galois-close '(0 1) attr-rows words)
    (check "galois-close {0,1} extent" extent '(0 1))
    (check "galois-close {0,1} intent bits" (aref intent 0) 2))
  ;; A = {0}: intent = {0,1}, extent = {0}
  (multiple-value-bind (extent intent)
      (galois-close '(0) attr-rows words)
    (check "galois-close {0} extent" extent '(0))
    (check "galois-close {0} intent bits" (aref intent 0) 3))
  ;; A = {0,1,2}: intent = {} (no common attr), extent = {0,1,2}
  (multiple-value-bind (extent intent)
      (galois-close '(0 1 2) attr-rows words)
    (check "galois-close {0,1,2} extent" extent '(0 1 2))
    (check "galois-close {0,1,2} intent bits" (aref intent 0) 0)))

;; --- Jaccard + power iteration ---
(let ((a (make-array 1 :element-type '(unsigned-byte 64) :initial-element #b011))
      (b (make-array 1 :element-type '(unsigned-byte 64) :initial-element #b110)))
  ;; |a&b| = 1 (bit 1), |a|b| = 3 (bits 0,1,2) => 1/3
  (check "lattice-jaccard" (lattice-jaccard a b) (/ 1.0d0 3.0d0))
  (check "lattice-jaccard self" (lattice-jaccard a a) 1.0d0))
;; power iteration on 2 identical nodes: dominant eigenvector is uniform (1/sqrt 2 each)
(let* ((row (make-array 1 :element-type '(unsigned-byte 64) :initial-element #b111))
       (nodes (vector row row))
       (v (power-iter-top nodes 25)))
  (check "power-iter uniform v0" (round (aref v 0) 0.001) (round (/ 1.0d0 (sqrt 2.0d0)) 0.001))
  (check "power-iter uniform v1" (round (aref v 1) 0.001) (round (/ 1.0d0 (sqrt 2.0d0)) 0.001)))

(format t "~%CHECKS DONE, FAILURES: ~a~%" *failures*)
(sb-ext:exit :code (if (zerop *failures*) 0 1))
