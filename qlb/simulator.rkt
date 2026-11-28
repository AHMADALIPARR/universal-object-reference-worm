#lang racket
; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; QLB Part 2 exact state-vector simulator (Racket).
;;
;; Executes the gate sequence of the generated OpenQASM 3 circuits
;; (qrom.qasm, oracle.qasm, grover.qasm) by PARSING the .qasm files --
;; the circuits are not hardcoded here. Measurement is reported as the
;; EXACT final-state distribution (probabilities computed from the state
;; vector, no sampling, no shot noise).
;;
;; SPARSE exact state vector: the state is a hash from basis index to
;; (inexact) complex amplitude, storing only nonzero amplitudes. This is
;; exact, not an approximation: every gate in these circuits maps the
;; support to at most 256 basis states, because the data register is
;; always a deterministic function of the address register (one data
;; pattern per address; the flag ancilla is transiently entangled only
;; inside the oracle). The run reports the measured maximum support
;; size; the claim is checked, not assumed. A dense reference engine
;; (full 2^n vector) is included and cross-checked against the sparse
;; engine on small circuits in --self-test mode.
;;
;; Supported QASM subset (everything the generator emits):
;;   OPENQASM 3.0; / include "stdgates.inc"; / qubit[n] / bit[n]
;;   h, x, z, ry(a), ch, cry(a), cx, cz, ccx, ctrl(k) @ h/x/z/ry(a)
;;   out[i] = measure q[i];
;;
;; Usage:
;;   racket simulator.rkt <circuit.qasm>   -- run a circuit, print report
;;   racket simulator.rkt --self-test      -- unit tests (sparse vs dense
;;                                            vs analytic values), exit code
;;                                            0 iff all pass

(require "qlb-data.rkt")
(require "generate-qasm.rkt") ; for prep-gates-for in the self-test;
                              ; its file-writing code is in (module+ main)
                              ; and does not run on require

;; ------------------------------------------------------------------
;; Parsed circuit representation
;; ------------------------------------------------------------------
(struct pcirc (nqubits gates measures reg-map) #:transparent)
;; gates: list of (sgate base angle controls target)
;;   base 'h | 'x | 'z | 'ry; angle #f or number (radians)
;;   controls: list of global qubit indices (control-on-1)
;; measures: list of global qubit indices, in measure-statement order
;; reg-map: hash register-name -> (base-index . size)
(struct sgate (base angle controls target) #:transparent)

(define (parse-qref s reg-map)
  (define m (regexp-match #rx"^([A-Za-z_][A-Za-z0-9_]*)\\[([0-9]+)\\]$" s))
  (unless m (error 'parse-qasm "bad qubit ref ~a" s))
  (define base/size (hash-ref reg-map (string->symbol (second m))
                              (lambda () (error 'parse-qasm "unknown register ~a" (second m)))))
  (define idx (string->number (third m)))
  (when (>= idx (cdr base/size)) (error 'parse-qasm "index out of range ~a" s))
  (+ (car base/size) idx))

(define (parse-qrefs s reg-map)
  (map (lambda (piece) (parse-qref (string-trim piece) reg-map))
       (string-split s ",")))

(define (parse-qasm path)
  ;; Strip // comments line-by-line FIRST (before splitting on ";",
  ;; because a comment block contains no ";" and would otherwise be
  ;; glued to the following declaration).
  (define text
    (string-join
     (for/list ([line (in-list (string-split (file->string path) "\n"))])
       (match (regexp-match-positions #rx"//" line)
         [#f line]
         [(list (cons start _)) (substring line 0 start)]))
     "\n"))
  (define nqubits (box 0))
  (define reg-map (make-hash))
  (define gates '())
  (define measures '())
  (define (add-gate! g) (set! gates (cons g gates)))
  (for ([raw-stmt (in-list (string-split text ";"))])
    (define stmt (string-trim raw-stmt))
    (when (non-empty-string? stmt)
      (cond
        [(or (string-prefix? stmt "OPENQASM") (string-prefix? stmt "include"))
         (void)]
        [(regexp-match #rx"^qubit\\[([0-9]+)\\] ([A-Za-z_][A-Za-z0-9_]*)$" stmt)
         => (lambda (m)
              (define size (string->number (second m)))
              (hash-set! reg-map (string->symbol (third m))
                         (cons (unbox nqubits) size))
              (set-box! nqubits (+ (unbox nqubits) size)))]
        [(regexp-match #rx"^bit\\[[0-9]+\\] [A-Za-z_][A-Za-z0-9_]*$" stmt)
         (void)] ; classical bits: tracked via measure order only
        [(regexp-match #rx"^[A-Za-z_][A-Za-z0-9_]*\\[[0-9]+\\] = measure ([A-Za-z_][A-Za-z0-9_]*)\\[([0-9]+)\\]$" stmt)
         => (lambda (m)
              (set! measures
                    (append measures
                            (list (parse-qref (format "~a[~a]" (second m) (third m))
                                              reg-map)))))]
        [else (add-gate! (parse-gate stmt reg-map))])))
  (pcirc (unbox nqubits) (reverse gates) measures reg-map))

(define (parse-gate stmt reg-map)
  (define (angle-of s) (string->number s))
  (cond
    ;; ctrl(k) @ ry(a) c..., t;   and   ctrl @ ry(a) c, t;
    [(regexp-match #rx"^ctrl\\(([0-9]+)\\) @ ry\\(([^)]+)\\) (.+)$" stmt)
     => (lambda (m)
          (define qs (parse-qrefs (fourth m) reg-map))
          (sgate 'ry (angle-of (third m)) (drop-right qs 1) (last qs)))]
    [(regexp-match #rx"^ctrl @ ry\\(([^)]+)\\) (.+)$" stmt)
     => (lambda (m)
          (define qs (parse-qrefs (third m) reg-map))
          (sgate 'ry (angle-of (second m)) (drop-right qs 1) (last qs)))]
    ;; ctrl(k) @ h|x|z  c..., t;
    [(regexp-match #rx"^ctrl\\(([0-9]+)\\) @ (h|x|z) (.+)$" stmt)
     => (lambda (m)
          (define qs (parse-qrefs (fourth m) reg-map))
          (sgate (string->symbol (third m)) #f (drop-right qs 1) (last qs)))]
    [(regexp-match #rx"^ctrl @ (h|x|z) (.+)$" stmt)
     => (lambda (m)
          (define qs (parse-qrefs (third m) reg-map))
          (sgate (string->symbol (second m)) #f (drop-right qs 1) (last qs)))]
    ;; cry(a) c, t;
    [(regexp-match #rx"^cry\\(([^)]+)\\) (.+)$" stmt)
     => (lambda (m)
          (define qs (parse-qrefs (third m) reg-map))
          (unless (= (length qs) 2) (error 'parse-qasm "cry needs 2 qubits: ~a" stmt))
          (sgate 'ry (angle-of (second m)) (list (first qs)) (second qs)))]
    ;; ch|cx|cz c, t;
    [(regexp-match #rx"^(ch|cx|cz) (.+)$" stmt)
     => (lambda (m)
          (define qs (parse-qrefs (third m) reg-map))
          (unless (= (length qs) 2) (error 'parse-qasm "2-qubit gate needs 2 qubits: ~a" stmt))
          (sgate (case (string->symbol (second m))
                   [(ch) 'h] [(cx) 'x] [(cz) 'z])
                 #f (list (first qs)) (second qs)))]
    ;; ccx c1, c2, t;
    [(regexp-match #rx"^ccx (.+)$" stmt)
     => (lambda (m)
          (define qs (parse-qrefs (second m) reg-map))
          (unless (= (length qs) 3) (error 'parse-qasm "ccx needs 3 qubits: ~a" stmt))
          (sgate 'x #f (list (first qs) (second qs)) (third qs)))]
    ;; ry(a) q;
    [(regexp-match #rx"^ry\\(([^)]+)\\) (.+)$" stmt)
     => (lambda (m)
          (sgate 'ry (angle-of (second m)) '()
                 (parse-qref (string-trim (third m)) reg-map)))]
    ;; h|x|z q;
    [(regexp-match #rx"^(h|x|z) (.+)$" stmt)
     => (lambda (m)
          (sgate (string->symbol (second m)) #f '()
                 (parse-qref (string-trim (third m)) reg-map)))]
    [else (error 'parse-qasm "cannot parse gate statement: ~a" stmt)]))

;; ------------------------------------------------------------------
;; Resource accounting, re-measured from the parsed circuit.
;; ------------------------------------------------------------------
(define (parsed-gate-counts circ)
  (define h (make-hash))
  (for ([g (in-list (pcirc-gates circ))])
    (hash-update! h (cons (sgate-base g) (length (sgate-controls g))) add1 0))
  h)

(define (parsed-depth circ)
  (define layer (make-vector (pcirc-nqubits circ) 0))
  (for ([g (in-list (pcirc-gates circ))])
    (define involved (cons (sgate-target g) (sgate-controls g)))
    (define L (+ 1 (apply max (map (lambda (q) (vector-ref layer q)) involved))))
    (for ([q (in-list involved)]) (vector-set! layer q L)))
  (apply max (vector->list layer)))

(define (toffoli-estimate counts)
  (+ (hash-ref counts '(x . 2) 0)
     (* 11 (hash-ref counts '(x . 7) 0))
     (* 11 (hash-ref counts '(z . 6) 0))))

;; ------------------------------------------------------------------
;; Sparse exact state-vector engine.
;; State: hash basis-index (exact integer) -> complex amplitude.
;; ------------------------------------------------------------------
(define (sparse-initial) (let ([h (make-hash)]) (hash-set! h 0 1+0i) h))

(define (controls-satisfied? idx controls)
  (for/and ([c (in-list controls)]) (bitwise-bit-set? idx c)))

(define (unitary-matrix base angle)
  (case base
    [(h) (let ([s (/ 1 (sqrt 2))]) (values s s s (- s)))]
    [(ry) (let ([c (cos (/ angle 2))] [s (sin (/ angle 2))])
            (values c (- s) s c))]
    [else (error 'unitary-matrix "not a unitary base: ~a" base)]))

(define (sparse-apply-unitary state g)
  (define-values (a b c d)
    (unitary-matrix (sgate-base g) (sgate-angle g)))
  (define t (sgate-target g))
  (define tmask (arithmetic-shift 1 t))
  ;; Iterate over PAIR representatives (target bit cleared), not over
  ;; entries: a pair whose bit-0 member was dropped as an exact zero
  ;; must still be processed, or its bit-1 amplitude would be lost.
  (define reps (mutable-set))
  (for ([(idx _) (in-hash state)])
    (set-add! reps (bitwise-and idx (bitwise-not tmask))))
  (define new (make-hash))
  (for ([rep (in-set reps)])
    (define partner (bitwise-ior rep tmask))
    (cond
      [(not (controls-satisfied? rep (sgate-controls g)))
       ;; Identity on this pair: copy whichever members exist.
       (when (hash-has-key? state rep)
         (hash-set! new rep (hash-ref state rep)))
       (when (hash-has-key? state partner)
         (hash-set! new partner (hash-ref state partner)))]
      [else
       (define amp0 (hash-ref state rep 0+0i))
       (define amp1 (hash-ref state partner 0+0i))
       (define new0 (+ (* a amp0) (* b amp1)))
       (define new1 (+ (* c amp0) (* d amp1)))
       (when (not (zero? new0)) (hash-set! new rep new0))
       (when (not (zero? new1)) (hash-set! new partner new1))]))
  new)

(define (sparse-apply-perm state g)
  (define tmask (arithmetic-shift 1 (sgate-target g)))
  (define new (make-hash))
  (for ([(idx amp) (in-hash state)])
    (hash-set! new
               (if (controls-satisfied? idx (sgate-controls g))
                   (bitwise-xor idx tmask)
                   idx)
               amp))
  new)

(define (sparse-apply-diag state g)
  (define t (sgate-target g))
  (for ([(idx amp) (in-hash state)])
    (when (and (controls-satisfied? idx (sgate-controls g))
               (bitwise-bit-set? idx t))
      (hash-set! state idx (- amp))))
  state)

(define (sparse-apply-gate state g)
  (case (sgate-base g)
    [(h ry) (sparse-apply-unitary state g)]
    [(x) (sparse-apply-perm state g)]
    [(z) (sparse-apply-diag state g)]))

(define (sparse-run circ)
  (define state (sparse-initial))
  (define max-support 1)
  (for ([g (in-list (pcirc-gates circ))])
    (set! state (sparse-apply-gate state g))
    (set! max-support (max max-support (hash-count state))))
  (values state max-support))

;; ------------------------------------------------------------------
;; Dense reference engine (self-test only, nqubits <= 10).
;; Full 2^n vector of complex amplitudes, independent implementation.
;; ------------------------------------------------------------------
(define (dense-run circ)
  (define n (pcirc-nqubits circ))
  (define N (expt 2 n))
  (define state (make-vector N 0+0i))
  (vector-set! state 0 1+0i)
  (for ([g (in-list (pcirc-gates circ))])
    (define t (sgate-target g))
    (define tmask (arithmetic-shift 1 t))
    (case (sgate-base g)
      [(h ry)
       (define-values (a b c d)
         (unitary-matrix (sgate-base g) (sgate-angle g)))
       (define new (vector-copy state))
       (for ([i (in-range N)]
             #:when (and (not (bitwise-bit-set? i t))
                         (controls-satisfied? i (sgate-controls g))))
         (define j (bitwise-ior i tmask))
         (define amp0 (vector-ref state i))
         (define amp1 (vector-ref state j))
         (vector-set! new i (+ (* a amp0) (* b amp1)))
         (vector-set! new j (+ (* c amp0) (* d amp1))))
       (set! state new)]
      [(x)
       (define new (make-vector N 0+0i))
       (for ([i (in-range N)])
         (vector-set! new
                      (if (controls-satisfied? i (sgate-controls g))
                          (bitwise-xor i tmask)
                          i)
                      (vector-ref state i)))
       (set! state new)]
      [(z)
       (for ([i (in-range N)]
             #:when (and (controls-satisfied? i (sgate-controls g))
                         (bitwise-bit-set? i t)))
         (vector-set! state i (- (vector-ref state i))))]))
  state)

(define (sparse->dense state n)
  (define v (make-vector (expt 2 n) 0+0i))
  (for ([(idx amp) (in-hash state)]) (vector-set! v idx amp))
  v)

(define (max-abs-diff v1 v2)
  (apply max
         (for/list ([i (in-range (vector-length v1))])
           (magnitude (- (vector-ref v1 i) (vector-ref v2 i))))))

;; ------------------------------------------------------------------
;; Measurement: exact marginals from the final state.
;; ------------------------------------------------------------------
(define (prob amp) (let ([m (magnitude amp)]) (* m m)))

(define (measure-marginals state circ)
  ;; Returns (values addr-dist data-dist flag-p0 flag-p1 total-prob):
  ;;   addr-dist: hash ordinal -> prob (address register, low 7 qubits)
  ;;   data-dist: hash data-word -> prob
  ;;   joint:     hash (addr . data) -> prob
  (define reg-map (pcirc-reg-map circ))
  (define addr-base (car (hash-ref reg-map 'addr)))
  (define data-base (car (hash-ref reg-map 'data)))
  (define flag-qubit (car (hash-ref reg-map 'flag)))
  (define addr-dist (make-hash))
  (define data-dist (make-hash))
  (define joint (make-hash))
  (define flag-p1 0.0)
  (define total 0.0)
  (for ([(idx amp) (in-hash state)])
    (define p (prob amp))
    (set! total (+ total p))
    (define addr-val (bitwise-bit-field idx addr-base (+ addr-base 7)))
    (define data-val (bitwise-bit-field idx data-base (+ data-base 19)))
    (hash-update! addr-dist addr-val (lambda (v) (+ v p)) 0.0)
    (hash-update! data-dist data-val (lambda (v) (+ v p)) 0.0)
    (hash-update! joint (cons addr-val data-val) (lambda (v) (+ v p)) 0.0)
    (when (bitwise-bit-set? idx flag-qubit)
      (set! flag-p1 (+ flag-p1 p))))
  (values addr-dist data-dist joint flag-p1 total))

;; ------------------------------------------------------------------
;; Circuit report.
;; ------------------------------------------------------------------
(define (run-circuit-file path)
  (define circ (parse-qasm path))
  (unless (= (pcirc-nqubits circ) 27)
    (error 'simulator "expected 27 qubits, parsed ~a in ~a"
           (pcirc-nqubits circ) path))
  (define t0 (current-inexact-milliseconds))
  (define-values (state max-support) (sparse-run circ))
  (define elapsed (/ (- (current-inexact-milliseconds) t0) 1000.0))
  (define-values (addr-dist data-dist joint flag-p1 total)
    (measure-marginals state circ))
  (define counts (parsed-gate-counts circ))
  (printf "=== simulator run: ~a ===\n" path)
  (printf "qubits: ~a (addr 7 + data 19 + flag 1)\n" (pcirc-nqubits circ))
  (printf "gates: ~a; depth: ~a; Toffoli estimate: ~a\n"
          (length (pcirc-gates circ)) (parsed-depth circ) (toffoli-estimate counts))
  (printf "gate counts (base . ncontrols): ~a\n"
          (sort (hash->list counts)
                (lambda (a b)
                  (or (< (cdar a) (cdar b))
                      (and (= (cdar a) (cdar b))
                           (string<? (symbol->string (caar a))
                                     (symbol->string (caar b))))))))
  (printf "sparse run: ~a s wall; max support: ~a basis states; total prob: ~a\n"
          elapsed max-support total)
  (printf "flag ancilla: P(flag=1) = ~a; P(flag=0) = ~a\n" flag-p1 (- 1 flag-p1))
  ;; Padding: ordinals 93..127.
  (define padding-prob
    (apply + (for/list ([a (in-range qlb-n 128)])
               (hash-ref addr-dist a 0.0))))
  (printf "padding ordinals 93..127: total prob = ~a\n" padding-prob)
  ;; Top addresses.
  (define top-addrs
    (take (sort (hash->list addr-dist) > #:key cdr) (min 5 (hash-count addr-dist))))
  (printf "top-5 address probabilities (ordinal -> P):\n")
  (for ([kv (in-list top-addrs)])
    (define a (car kv))
    (printf "  ordinal ~a (~a, concept ~a, mask ~a): P = ~a; P(addr,data=d(~a)) = ~a\n"
            a (qlb-lemma-id (qlb-lemma-at a))
            (qlb-lemma-concept-index (qlb-lemma-at a))
            (qlb-lemma-mask (qlb-lemma-at a))
            (cdr kv) a
            (hash-ref joint (cons a (qlb-data-word (qlb-lemma-at a))) 0.0)))
  ;; QROM data-correctness. qrom.qasm and grover.qasm end with a QROM
  ;; (data loaded at measurement): for every valid ordinal,
  ;; P(addr=a, data=d(a)) must equal P(addr=a) and no other data value
  ;; may appear at that address. oracle.qasm ends with QROM-dagger
  ;; (data uncomputed): the correct check there is P(data=0) = 1.
  (define oracle? (regexp-match? #rx"oracle" path))
  (if oracle?
      (printf "QROM-dagger uncompute check: P(data=0) = ~a (expected 1.0)\n"
              (hash-ref data-dist 0 0.0))
      (let ([worst-data-err
             (apply max
                    (for/list ([a (in-range qlb-n)])
                      (abs (- (hash-ref addr-dist a 0.0)
                              (hash-ref joint (cons a (qlb-data-word (qlb-lemma-at a))) 0.0)))))]
            [bad-data-prob
             ;; Only valid ordinals index the table; padding addresses
             ;; (93..127) are checked separately below.
             (apply + (for/list ([(k v) (in-hash joint)]
                                 #:when (and (< (car k) qlb-n)
                                             (not (= (cdr k) (qlb-data-word (qlb-lemma-at (car k)))))))
                        v))]
            [padding-bad-data-prob
             (apply + (for/list ([(k v) (in-hash joint)]
                                 #:when (and (>= (car k) qlb-n)
                                             (not (zero? (cdr k)))))
                        v))])
        (printf "QROM data check: max |P(addr=a) - P(addr=a,data=d(a))| = ~a\n" worst-data-err)
        (printf "QROM data check: total prob on (addr, wrong-data) pairs = ~a\n" bad-data-prob)
        (printf "QROM data check: total prob on (padding-addr, nonzero-data) pairs = ~a\n"
                padding-bad-data-prob)))
  ;; Classical comparison. For the Grover circuit the match set must
  ;; concentrate; for qrom/oracle (no amplification) the match
  ;; probability is the uniform baseline M/N = 1/93.
  (define matches qlb-classical-matches)
  (define quantum-match-prob
    (apply + (map (lambda (a) (hash-ref addr-dist a 0.0)) matches)))
  (define grover? (regexp-match? #rx"grover" path))
  (printf "classical exhaustive lookup: matches (ordinals) = ~a (M=~a of N=~a)\n"
          matches (length matches) qlb-n)
  (if grover?
      (begin
        (printf "quantum P(match set) = ~a; predicted sin^2((2k+1)theta) = ~a\n"
                quantum-match-prob (qlb-grover-predicted-success))
        (printf "quantum-vs-classical: top address = ~a; classical match set = ~a; sets equal: ~a\n"
                (car (first top-addrs)) matches
                (equal? (list (car (first top-addrs))) matches))
        (printf "quantum P(marked ordinal 89) = ~a; classical P(match) = 1.0 (exhaustive scan finds it)\n"
                (hash-ref addr-dist 89 0.0)))
      (printf "quantum P(match set) = ~a; uniform baseline M/N = ~a (no amplification in this circuit)\n"
              quantum-match-prob (exact->inexact (/ (length matches) qlb-n))))
  ;; Uniformity check (qrom/oracle only: after Grover amplification the
  ;; distribution is deliberately non-uniform, so this line is omitted
  ;; for grover.qasm).
  (unless grover?
    (define uniform-dev
      (apply max
             (for/list ([a (in-range qlb-n)])
               (abs (- (hash-ref addr-dist a 0.0) (/ 1 qlb-n))))))
    (printf "max |P(addr=a) - 1/93| over valid ordinals = ~a\n" uniform-dev))
  (void))

;; ------------------------------------------------------------------
;; Self-test: sparse vs dense vs analytic values on small circuits.
;; ------------------------------------------------------------------
(define (check name cond)
  (printf "  ~a: ~a\n" name (if cond "PASS" "FAIL"))
  (unless cond (set! self-test-failed #t)))

(define self-test-failed #f)

(define (make-circ nqubits gates)
  (pcirc nqubits gates '() (make-hash)))

(define (self-test)
  (printf "=== simulator self-test (sparse vs dense vs analytic) ===\n")
  ;; 1. Bell state: h0; cx 0,1 -> P(00)=P(11)=1/2.
  (let* ([circ (make-circ 2 (list (sgate 'h #f '() 0) (sgate 'x #f '(0) 1)))]
         [sparse (sparse->dense (let-values ([(s _) (sparse-run circ)]) s) 2)]
         [dense (dense-run circ)])
    (check "bell sparse==dense" (< (max-abs-diff sparse dense) 1e-12))
    (check "bell P(00)=1/2" (< (abs (- (prob (vector-ref sparse 0)) 1/2)) 1e-12))
    (check "bell P(11)=1/2" (< (abs (- (prob (vector-ref sparse 3)) 1/2)) 1e-12))
    (check "bell P(01)=P(10)=0"
           (and (< (prob (vector-ref sparse 1)) 1e-12)
                (< (prob (vector-ref sparse 2)) 1e-12))))
  ;; 2. Ry(pi) on |0> -> |1>.
  (let* ([circ (make-circ 1 (list (sgate 'ry pi '() 0)))]
         [sparse (sparse->dense (let-values ([(s _) (sparse-run circ)]) s) 1)]
         [dense (dense-run circ)])
    (check "ry(pi) sparse==dense" (< (max-abs-diff sparse dense) 1e-12))
    (check "ry(pi)|0> = |1>" (< (abs (- (prob (vector-ref sparse 1)) 1)) 1e-12)))
  ;; 3. Toffoli truth table: all 8 inputs.
  (for ([input (in-range 8)])
    (define prep
      (for/list ([q (in-range 3)] #:when (bitwise-bit-set? input q))
        (sgate 'x #f '() q)))
    (define circ (make-circ 3 (append prep (list (sgate 'x #f '(0 1) 2)))))
    (define sparse (sparse->dense (let-values ([(s _) (sparse-run circ)]) s) 3))
    (define dense (dense-run circ))
    ;; ccx flips bit 2 iff bits 0 and 1 are both set.
    (define expected (if (and (bitwise-bit-set? input 0)
                              (bitwise-bit-set? input 1))
                         (bitwise-xor input 4)
                         input))
    (check (format "toffoli input ~a -> ~a, sparse==dense" input expected)
           (and (< (max-abs-diff sparse dense) 1e-12)
                (< (abs (- (prob (vector-ref sparse expected)) 1)) 1e-12))))
  ;; 4. Controlled-Ry: cry(pi) with control |1> flips target; control |0> leaves it.
  (for ([ctrl (in-list '(0 1))])
    (define prep (if (= ctrl 1) (list (sgate 'x #f '() 0)) '()))
    (define circ (make-circ 2 (append prep (list (sgate 'ry pi '(0) 1)))))
    (define sparse (sparse->dense (let-values ([(s _) (sparse-run circ)]) s) 2))
    (define dense (dense-run circ))
    (check (format "cry(pi) ctrl=~a sparse==dense, P(target=~a)=1" ctrl ctrl)
           (and (< (max-abs-diff sparse dense) 1e-12)
                (< (abs (- (prob (vector-ref sparse (if (= ctrl 1) 3 0))) 1)) 1e-12))))
  ;; 5. Range prep over [0,5) in 3 qubits (generator's emitter):
  ;;    uniform 1/5 on 0..4, zero on 5..7. The generator emits `gate`
  ;;    structs with symbolic qubit refs; convert to `sgate` globals.
  (define (gate->sgate g)
    (sgate (gate-base g) (gate-angle g)
           (map qref-index (gate-controls g))
           (qref-index (gate-target g))))
  (let* ([gates (map gate->sgate (prep-gates-for 5 3))]
         [circ (make-circ 3 gates)]
         [sparse (sparse->dense (let-values ([(s _) (sparse-run circ)]) s) 3)]
         [dense (dense-run circ)])
    (check "prep[0,5) sparse==dense" (< (max-abs-diff sparse dense) 1e-12))
    (check "prep[0,5) uniform 1/5"
           (for/and ([a (in-range 5)])
             (< (abs (- (prob (vector-ref sparse a)) 1/5)) 1e-12)))
    (check "prep[0,5) padding zero"
           (for/and ([a (in-range 5 8)])
             (< (prob (vector-ref sparse a)) 1e-12))))
  ;; 6. Small Grover, N=4, M=1 (marked |11>), 1 iteration -> P(3)=1 exactly.
  ;;    theta = asin(1/2) = pi/6; P = sin^2(3 theta) = sin^2(pi/2) = 1.
  (let* ([h0 (sgate 'h #f '() 0)] [h1 (sgate 'h #f '() 1)]
         [x0 (sgate 'x #f '() 0)] [x1 (sgate 'x #f '() 1)]
         [cz (sgate 'z #f '(0) 1)]
         [gates (list h0 h1 cz h0 h1 x0 x1 cz x0 x1 h0 h1)]
         [circ (make-circ 2 gates)]
         [sparse (sparse->dense (let-values ([(s _) (sparse-run circ)]) s) 2)]
         [dense (dense-run circ)])
    (check "grover N=4 sparse==dense" (< (max-abs-diff sparse dense) 1e-12))
    (check "grover N=4 P(marked 3)=1" (< (abs (- (prob (vector-ref sparse 3)) 1)) 1e-12)))
  ;; 7. Parser round-trip: the generated qrom.qasm parses to the same
  ;;    gate counts the generator reported (1220 gates, depth 660).
  (let* ([here (path-only (path->complete-path (find-system-path 'run-file)))]
         [circ (parse-qasm (build-path here "qrom.qasm"))]
         [counts (parsed-gate-counts circ)])
    (check "qrom.qasm parses to 27 qubits" (= (pcirc-nqubits circ) 27))
    (check "qrom.qasm parses to 1220 gates" (= (length (pcirc-gates circ)) 1220))
    (check "qrom.qasm depth 660" (= (parsed-depth circ) 660))
    (check "qrom.qasm 421 ctrl(7)@x" (= (hash-ref counts '(x . 7) 0) 421)))
  (printf "self-test: ~a\n" (if self-test-failed "FAILURES PRESENT" "ALL PASS"))
  (if self-test-failed 1 0))

;; ------------------------------------------------------------------
;; Entry point.
;; ------------------------------------------------------------------
(module+ main
  (define args (current-command-line-arguments))
  (cond
    [(and (= (vector-length args) 1) (equal? (vector-ref args 0) "--self-test"))
     (exit (self-test))]
    [(= (vector-length args) 1)
     (run-circuit-file (vector-ref args 0))]
    [else
     (eprintf "usage: racket simulator.rkt <circuit.qasm> | --self-test\n")
     (exit 2)]))
