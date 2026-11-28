#lang racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; QLB Part 2 QASM generator: builds the three OpenQASM 3 circuits from
;; the canonical lemma table (qlb-data.rkt / lattice/qlb-lemmas.rkt).
;;
;; Circuits (27 qubits: addr[7] + data[19] + flag[1]):
;;   qrom.qasm   -- address prep + QROM lookup + measure
;;   oracle.qasm -- address prep + QROM + mask-matching oracle + QROM-dagger
;;                  + measure (phase marking only; amplitudes unchanged)
;;   grover.qasm -- address prep + 7 Grover iterations
;;                  (QROM + oracle + QROM-dagger + diffusion) + final QROM
;;                  + measure
;;
;; Address preparation is an EXACT uniform superposition over the valid
;; ordinals 0..92 only (recursive interval split with controlled-Ry;
;; see prep-gates-for). Padding ordinals 93..127 have exactly zero
;; amplitude at every step (diffusion reflects about the prepared state
;; A|0>, not about the full-register uniform state, so padding stays 0).
;;
;; QROM: for each ordinal a and each set bit j of its 19-bit data word,
;;   X-wrap on addr bits that are 0 in a; ctrl(7) @ x addr..., data[j];
;;   X-wrap again. QROM-dagger is the same gate list reversed (every gate
;;   is self-inverse except Ry, which the QROM does not use).
;;
;; Oracle (required mask 33 = bits 0 + 5): ccx data[0], data[5], flag;
;;   z flag; ccx data[0], data[5], flag. The flag ancilla is set iff the
;;   stored mask contains both required bits, the Z flips the phase of
;;   exactly that branch, and the second ccx returns the flag to |0>.
;;
;; Diffusion: prep-dagger, reflect-about-|0> (X^7, ctrl(6) @ z, X^7),
;;   prep. I.e. D = A (2|0><0| - I) A-dagger, amplitude amplification
;;   with the range-prep unitary A as the state preparation.
;;
;; QASM uses genuine OpenQASM 3.0: `OPENQASM 3.0;`, `include
;; "stdgates.inc";`, and the `ctrl(k) @` gate modifier for
;; multi-controlled gates (k >= 2); single-control gates use the
;; stdgates names ch / cry / cx / cz, and ccx for two-control X.
;; Gate counts and depth below are measured from the emitted gate lists
;; (the simulator independently re-measures them from the .qasm files).

(require "qlb-data.rkt")

(provide prep-gates-for
         qrom-gates
         oracle-gates
         diffusion-gates
         render-circuit
         gate-counts
         circuit-depth
         qref-index
         (struct-out gate)
         grover-iteration-count)

;; ------------------------------------------------------------------
;; Gate representation. A gate is (gate base angle controls target):
;;   base     'h | 'x | 'z | 'ry
;;   angle    radians for 'ry, #f otherwise
;;   controls list of qubit refs (control-on-1); target a qubit ref.
;; A qubit ref is (cons 'addr i) | (cons 'data i) | (cons 'flag 0).
;; ------------------------------------------------------------------
(struct gate (base angle controls target) #:transparent)

(define (addr-ref i) (cons 'addr i))
(define (data-ref i) (cons 'data i))
(define flag-ref (cons 'flag 0))

(define (qref-index q)
  (match q
    [(cons 'addr i) i]
    [(cons 'data i) (+ 7 i)]
    [(cons 'flag 0) 26]
    [_ (error 'qref-index "bad qubit ref ~a" q)]))

(define (qref-string q)
  (match q
    [(cons 'addr i) (format "addr[~a]" i)]
    [(cons 'data i) (format "data[~a]" i)]
    [(cons 'flag 0) "flag[0]"]
    [_ (error 'qref-string "bad qubit ref ~a" q)]))

;; Emit a controlled gate whose controls carry explicit 0/1 values:
;; controls is a list of (qref . value). Control-on-0 is realised with
;; the standard X-wrap around the control-on-1 gate.
(define (emit-controlled base angle controls target)
  (define zeros (filter (lambda (cv) (zero? (cdr cv))) controls))
  (define wrap
    (for/list ([cv (in-list zeros)])
      (gate 'x #f '() (car cv))))
  (define core
    (gate base angle (map car controls) target))
  (append wrap (list core) wrap))

;; ------------------------------------------------------------------
;; Exact uniform range preparation over [0, n) in nbits address qubits.
;; Recursive interval split (see header). Returns the expanded gate list.
;; ------------------------------------------------------------------
(define (prep-gates-for n nbits)
  (define (rec lo hi k controls)
    (define size (- hi lo))
    (cond
      [(= size 1)
       ;; Single address: set the remaining k bits to lo's low k bits.
       (append*
        (for/list ([j (in-range k)]
                   #:when (bitwise-bit-set? lo j))
          (emit-controlled 'x #f controls (addr-ref j))))]
      [(= size (expt 2 k))
       ;; Full block: Hadamard on every remaining bit.
       (append*
        (for/list ([j (in-range k)])
          (emit-controlled 'h #f controls (addr-ref j))))]
      [else
       (define base (- lo (modulo lo (expt 2 k))))
       (define mid (+ base (expt 2 (- k 1))))
       (cond
         [(<= hi mid)
          (rec lo hi (- k 1) (cons (cons (addr-ref (- k 1)) 0) controls))]
         [(>= lo mid)
          (append (emit-controlled 'x #f controls (addr-ref (- k 1)))
                  (rec lo hi (- k 1) (cons (cons (addr-ref (- k 1)) 1) controls)))]
         [else
          (define L (- mid lo))
          (define R (- hi mid))
          (define theta (* 2 (acos (sqrt (/ L (+ L R))))))
          (append (emit-controlled 'ry theta controls (addr-ref (- k 1)))
                  (rec lo mid (- k 1) (cons (cons (addr-ref (- k 1)) 0) controls))
                  (rec mid hi (- k 1) (cons (cons (addr-ref (- k 1)) 1) controls)))])]))
  (rec 0 n nbits '()))

(define prep-gates (prep-gates-for qlb-n qlb-naddr-bits))

;; Inverse prep: reverse order, Ry angles negated (H/X/Z self-inverse).
(define (invert-gates gates)
  (for/list ([g (in-list (reverse gates))])
    (if (eq? (gate-base g) 'ry)
        (gate 'ry (- (gate-angle g)) (gate-controls g) (gate-target g))
        g)))

(define prep-dagger-gates (invert-gates prep-gates))

;; ------------------------------------------------------------------
;; QROM lookup for the full table. One multi-controlled X per set bit.
;; ------------------------------------------------------------------
(define (qrom-gates)
  (append*
   (for/list ([a (in-range qlb-n)])
     (define w (qlb-data-word (qlb-lemma-at a)))
     (define wrap
       (for/list ([j (in-range qlb-naddr-bits)]
                  #:when (zero? (bitwise-bit-field a j (+ j 1))))
         (gate 'x #f '() (addr-ref j))))
     (define writes
       (for/list ([j (in-range 19)]
                  #:when (bitwise-bit-set? w j))
         (gate 'x #f (for/list ([k (in-range qlb-naddr-bits)]) (addr-ref k))
               (data-ref j))))
     (append wrap writes wrap))))

(define qrom-dagger-gates (invert-gates (qrom-gates)))

;; ------------------------------------------------------------------
;; Mask-matching oracle for the required mask (33 = bits 0 + 5).
;; ------------------------------------------------------------------
(define (oracle-gates)
  (list (gate 'x #f (list (data-ref 0) (data-ref 5)) flag-ref)
        (gate 'z #f '() flag-ref)
        (gate 'x #f (list (data-ref 0) (data-ref 5)) flag-ref)))

;; ------------------------------------------------------------------
;; Diffusion D = A (2|0><0| - I) A-dagger.
;; ------------------------------------------------------------------
(define (reflect-zero-gates)
  (append (for/list ([j (in-range qlb-naddr-bits)]) (gate 'x #f '() (addr-ref j)))
          (list (gate 'z #f
                      (for/list ([j (in-range 1 qlb-naddr-bits)]) (addr-ref j))
                      (addr-ref 0)))
          (for/list ([j (in-range qlb-naddr-bits)]) (gate 'x #f '() (addr-ref j)))))

(define (diffusion-gates)
  (append prep-dagger-gates (reflect-zero-gates) prep-gates))

;; ------------------------------------------------------------------
;; Grover iteration count (derived from the actual match count).
;; ------------------------------------------------------------------
(define grover-iteration-count qlb-grover-iterations) ; 7 for M=1, N=93

;; ------------------------------------------------------------------
;; Rendering to OpenQASM 3 text.
;; ------------------------------------------------------------------
(define (render-gate g)
  (define base (gate-base g))
  (define ctrls (gate-controls g))
  (define tgt (gate-target g))
  (define k (length ctrls))
  (define angle (gate-angle g))
  (define (ctrl-prefix)
    (format "ctrl(~a) @ " k))
  (cond
    [(eq? base 'x)
     (cond [(= k 0) (format "x ~a;" (qref-string tgt))]
           [(= k 1) (format "cx ~a, ~a;" (qref-string (first ctrls)) (qref-string tgt))]
           [(= k 2) (format "ccx ~a, ~a, ~a;"
                            (qref-string (first ctrls)) (qref-string (second ctrls))
                            (qref-string tgt))]
           [else (format "~ax ~a, ~a;"
                         (ctrl-prefix)
                         (string-join (map qref-string ctrls) ", ")
                         (qref-string tgt))])]
    [(eq? base 'h)
     (cond [(= k 0) (format "h ~a;" (qref-string tgt))]
           [(= k 1) (format "ch ~a, ~a;" (qref-string (first ctrls)) (qref-string tgt))]
           [else (format "~ah ~a, ~a;"
                         (ctrl-prefix)
                         (string-join (map qref-string ctrls) ", ")
                         (qref-string tgt))])]
    [(eq? base 'z)
     (cond [(= k 0) (format "z ~a;" (qref-string tgt))]
           [(= k 1) (format "cz ~a, ~a;" (qref-string (first ctrls)) (qref-string tgt))]
           [else (format "~az ~a, ~a;"
                         (ctrl-prefix)
                         (string-join (map qref-string ctrls) ", ")
                         (qref-string tgt))])]
    [(eq? base 'ry)
     (cond [(= k 0) (format "ry(~a) ~a;" angle (qref-string tgt))]
           [(= k 1) (format "cry(~a) ~a, ~a;" angle
                            (qref-string (first ctrls)) (qref-string tgt))]
           [else (format "~ary(~a) ~a, ~a;"
                         (ctrl-prefix) angle
                         (string-join (map qref-string ctrls) ", ")
                         (qref-string tgt))])]
    [else (error 'render-gate "unknown base ~a" base)]))

(define (render-circuit gates header-comment)
  (string-append
   "// Copyright (C) 2026 AHMADALIPARR\n"
   "// SPDX-License-Identifier: AGPL-3.0-only\n"
   "OPENQASM 3.0;\n"
   "include \"stdgates.inc\";\n"
   header-comment
   "qubit[7] addr;\n"
   "qubit[19] data;\n"
   "qubit[1] flag;\n"
   "bit[7] addr_out;\n"
   "bit[19] data_out;\n"
   "bit[1] flag_out;\n"
   (string-join (map render-gate gates) "\n")
   "\n"
   (string-join
    (append (for/list ([j (in-range 7)])
              (format "addr_out[~a] = measure addr[~a];" j j))
            (for/list ([j (in-range 19)])
              (format "data_out[~a] = measure data[~a];" j j))
            (list "flag_out[0] = measure flag[0];"))
    "\n")
   "\n"))

;; ------------------------------------------------------------------
;; Resource accounting over an emitted gate list.
;;   counts: hash (base . ncontrols) -> count
;;   depth:  greedy ASAP layering (a gate occupies all its qubits)
;; ------------------------------------------------------------------
(define (gate-counts gates)
  (define h (make-hash))
  (for ([g (in-list gates)])
    (define key (cons (gate-base g) (length (gate-controls g))))
    (hash-update! h key add1 0))
  h)

(define (circuit-depth gates)
  (define layer (make-vector 27 0))
  (for ([g (in-list gates)])
    (define involved
      (map qref-index (cons (gate-target g) (gate-controls g))))
    (define L (+ 1 (apply max (map (lambda (q) (vector-ref layer q)) involved))))
    (for ([q (in-list involved)]) (vector-set! layer q L)))
  (apply max (vector->list layer)))

;; Toffoli-level decomposition estimate (derived accounting, NOT a
;; separately simulated circuit): each ctrl(7) @ x = 11 Toffolis with 5
;; reusable workspace ancillas (2k-3 for k controls); each ctrl(6) @ z =
;; H + ctrl(7) @ x + H = 11 Toffolis; each ccx = 1 Toffoli. Controlled
;; single-qubit gates (ch/cry/ctrl(k) @ h/ry) decompose to O(k)
;; two-qubit gates each and are NOT included in the Toffoli total.
(define (toffoli-estimate counts)
  (+ (hash-ref counts '(x . 2) 0)                 ; ccx
     (* 11 (hash-ref counts '(x . 7) 0))          ; ctrl(7) @ x
     (* 11 (hash-ref counts '(z . 6) 0))))        ; ctrl(6) @ z

(define (print-counts label counts)
  (printf "~a gate counts (base . ncontrols):\n" label)
  (for ([k (in-list (sort (hash-keys counts)
                          (lambda (a b)
                            (or (< (cdr a) (cdr b))
                                (and (= (cdr a) (cdr b))
                                     (string<? (symbol->string (car a))
                                               (symbol->string (car b))))))))])
    (printf "  ~a.~a: ~a\n" (car k) (cdr k) (hash-ref counts k)))
  (printf "  TOTAL gates: ~a\n" (apply + (hash-values counts)))
  (printf "  Toffoli estimate (ccx + 11*mcx7 + 11*mcz6): ~a\n"
          (toffoli-estimate counts)))

;; ------------------------------------------------------------------
;; Build the three circuits and write the .qasm files.
;; ------------------------------------------------------------------
(define (build-and-write!)
  (define here (path-only (path->complete-path (find-system-path 'run-file))))
  (define qrom (qrom-gates))
  (define oracle (oracle-gates))
  (define diffusion (diffusion-gates))
  (define qrom-circuit
    (append prep-gates qrom))
  (define oracle-circuit
    (append prep-gates qrom oracle qrom-dagger-gates))
  (define grover-circuit
    (append prep-gates
            (append*
             (for/list ([i (in-range grover-iteration-count)])
               (append qrom oracle qrom-dagger-gates diffusion)))
            qrom))
  (define (write-circuit path gates header)
    (call-with-output-file path #:exists 'truncate
      (lambda (out) (display (render-circuit gates header) out)))
    (printf "wrote ~a (~a gates, depth ~a)\n"
            path (length gates) (circuit-depth gates)))
  (write-circuit (build-path here "qrom.qasm") qrom-circuit
                 (string-append
                  "// QLB Part 2: QROM lookup. Address prep (uniform over\n"
                  "// ordinals 0..92 only) + QROM lookup + measure.\n"
                  "// 27 qubits: addr[7] + data[19] + flag[1].\n"))
  (write-circuit (build-path here "oracle.qasm") oracle-circuit
                 (string-append
                  "// QLB Part 2: mask-matching oracle (required mask 33).\n"
                  "// prep + QROM + oracle (ccx-z-ccx on data[0], data[5],\n"
                  "// flag) + QROM-dagger + measure. The oracle marks phase\n"
                  "// only; address amplitudes are unchanged (uniform 1/93).\n"))
  (write-circuit (build-path here "grover.qasm") grover-circuit
                 (string-append
                  "// QLB Part 2: full Grover search for required mask 33.\n"
                  "// prep + 7 x (QROM + oracle + QROM-dagger + diffusion)\n"
                  "// + final QROM + measure. M=1 match (QLB-090, ordinal 89).\n"))
  (printf "\n=== QLB Part 2 resource accounting (generator) ===\n")
  (printf "N lemmas: ~a; address bits: ~a; padding ordinals: ~a\n"
          qlb-n qlb-naddr-bits qlb-npad)
  (printf "data bits: 19 (mask 6 + concept 6 + kind 3 + repo 3 + lcf 1)\n")
  (printf "total qubits: 27 (addr 7 + data 19 + flag 1)\n")
  (printf "required mask: ~a; classical matches (ordinals): ~a\n"
          qlb-required-mask qlb-classical-matches)
  (printf "Grover: sin^2(theta) = M/N = ~a/~a = ~a\n"
          (length qlb-classical-matches) qlb-n
          (exact->inexact (/ (length qlb-classical-matches) qlb-n)))
  (printf "  theta = asin(sqrt(M/N)) = ~a rad\n" qlb-grover-theta)
  (printf "  k_opt = round(pi/(4 theta) - 1/2) = ~a\n" grover-iteration-count)
  (printf "  predicted P(success after ~a iters) = sin^2(~a theta) = ~a\n"
          grover-iteration-count (+ (* 2 grover-iteration-count) 1)
          (qlb-grover-predicted-success))
  (printf "  predicted P(marked ordinal) = ~a; P(each unmarked) = ~a\n"
          (qlb-grover-predicted-success)
          (/ (- 1 (qlb-grover-predicted-success)) (- qlb-n 1)))
  (printf "\n-- one QROM application --\n")
  (print-counts "QROM" (gate-counts qrom))
  (printf "  depth: ~a\n" (circuit-depth qrom))
  (printf "\n-- qrom.qasm --\n")
  (print-counts "qrom.qasm" (gate-counts qrom-circuit))
  (printf "  depth: ~a\n" (circuit-depth qrom-circuit))
  (printf "\n-- oracle.qasm --\n")
  (print-counts "oracle.qasm" (gate-counts oracle-circuit))
  (printf "  depth: ~a\n" (circuit-depth oracle-circuit))
  (printf "\n-- grover.qasm --\n")
  (print-counts "grover.qasm" (gate-counts grover-circuit))
  (printf "  depth: ~a\n" (circuit-depth grover-circuit))
  (printf "  workspace ancillas at Toffoli level: 5 reusable (not simulated)\n"))

(module+ main
  (build-and-write!))
