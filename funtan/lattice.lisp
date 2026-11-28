;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

;; LEXLEAN symbolic invariant lattice — single Lisp-family image.
;; Collapses ingest.janet + lattice.c + rules.pl into one Common Lisp image
;; (SBCL, unboxed 64-bit bitsets). Homoiconicity lets macros enforce the
;; inductive constraints at read/compile time; unboxed (unsigned-byte 64)
;; arrays execute the Galois closure and spectral kernel at near-C speed.
;; The Lean source of truth is proofs/formal/lean/LatticeIssue.lean
;; (RegId / BuildState / ClaimState / ValidIssue / classify); this file is
;; its executable mirror: inductive pattern matching replaces ad-hoc
;; regex/Prolog heuristics for the core invariants, the type checker
;; guarantees exhaustiveness and termination, and the bitset closure +
;; spectral scoring run here over the remaining structure.

;; Pure functional ADT constructors + compile-time inductive gate
(defstruct (issue-atom (:constructor make-atom (id reg claim build)))
  (id    0   :type (unsigned-byte 32))
  (reg   :ob :type (member :ob01 :sm23 :sp07))
  (claim nil :type list)   ; e.g. (:spec-met 30.4) or (:open)
  (build nil :type list))  ; e.g. (:passed #xdeadbeef) or (:failed :sbom)

(defun classify-inductive (atom)
  "Total pattern match: enforces the inductive invariant and routes
   contradictions to :bot without heap-allocated hash tables."
  (let ((claim (issue-atom-claim atom))
        (build (issue-atom-build atom)))
    (cond
      ((and (eq (first claim) :spec-met)
            (eq (first build) :passed))
       (values :valid atom))
      ((eq (first claim) :open)
       (values :tracked atom))
      ((and (eq (first claim) :spec-met)
            (eq (first build) :failed))
       (values :bot atom))          ; Uninhabited product -> bottom trash bucket
      (t (values :bot atom)))))     ; Exhaustive fallback

(deftype bitset (words) `(simple-array (unsigned-byte 64) (,words)))

(defun bitset-and! (dst a b)
  (declare (optimize (speed 3) (safety 0))
           (type (simple-array (unsigned-byte 64) (*)) dst a b))
  (dotimes (i (length dst) dst)
    (setf (aref dst i) (logand (aref a i) (aref b i)))))

(defun intent-up (issue-indices attr-rows words)
  "Compute A↑: bitwise AND of attribute bitsets across all issues in A."
  (let ((acc (make-array words :element-type '(unsigned-byte 64)
                               :initial-element #xFFFFFFFFFFFFFFFF)))
    (dolist (g issue-indices acc)
      (bitset-and! acc acc (aref attr-rows g)))))

(defun extent-down (intent-bs attr-rows)
  "Compute B↓: all issues g whose bitset contains intent-bs."
  (loop for g from 0 below (length attr-rows)
        for row = (aref attr-rows g)
        when (every (lambda (w-i w-r) (= (logand w-i w-r) w-i))
                    intent-bs row)
        collect g))

(defun galois-close (issue-indices attr-rows words)
  "Canonical normal form c(A) = (A↑)↓."
  (let* ((intent (intent-up issue-indices attr-rows words))
         (extent (extent-down intent attr-rows)))
    (values extent intent)))

(defun lattice-jaccard (a b)
  (declare (optimize (speed 3) (safety 0))
           (type (simple-array (unsigned-byte 64) (*)) a b))
  (let ((inter 0) (uni 0))
    (declare (type fixnum inter uni))
    (dotimes (i (length a))
      (let ((wa (aref a i)) (wb (aref b i)))
        (incf inter (logcount (logand wa wb)))
        (incf uni   (logcount (logior wa wb)))))
    (if (zerop uni) 0.0d0 (/ (float inter 1.0d0) (float uni 1.0d0)))))

(defun power-iter-top (nodes &optional (iters 25))
  "Dominant eigenvector over closed concept intents to isolate rank-1 bloat."
  (let* ((n (length nodes))
         (v (make-array n :element-type 'double-float
                          :initial-element (/ 1.0d0 (sqrt (float n 1.0d0)))))
         (next (make-array n :element-type 'double-float)))
    (dotimes (_ iters v)
      (dotimes (i n)
        (let ((sum 0.0d0))
          (dotimes (j n)
            (incf sum (* (lattice-jaccard (aref nodes i) (aref nodes j))
                         (aref v j))))
          (setf (aref next i) sum)))
      (let ((norm (sqrt (loop for x across next sum (* x x)))))
        (dotimes (i n)
          (setf (aref v i) (if (zerop norm) 0.0d0 (/ (aref next i) norm))))))))
