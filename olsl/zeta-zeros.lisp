;; Copyright (C) 2026 AHMADALIPARR
;; SPDX-License-Identifier: AGPL-3.0-only

;; zeta-zeros.lisp -- the spectral seeds. DATA ONLY: this file defines
;; no functions, so it loads before the IR kernel (semantic-ir.lisp).
;;
;; The ten values are the imaginary parts of the first ten non-trivial
;; zeros of the Riemann zeta function, as given. They are the gamma of
;; the ten SpectralSeed individuals in zeta-mirror.owl: seedIndex is
;; 1-based, so seed-N has gamma = zeros[N - 1].
;;
;; seed-01 gamma 14.1347251417 phase 0.1347251417 angleRad 0.8465030308
;; seed-02 gamma 21.0220396388 phase 0.0220396388 angleRad 0.1384791347
;; seed-03 gamma 25.0108575801 phase 0.0108575801 angleRad 0.0682201878
;; seed-04 gamma 30.4248761259 phase 0.4248761259 angleRad 2.6695754316
;; seed-05 gamma 32.9350615877 phase 0.9350615877 angleRad 5.8751652291
;; seed-06 gamma 37.5861781588 phase 0.5861781588 angleRad 3.6830659948
;; seed-07 gamma 40.9187190121 phase 0.9187190121 angleRad 5.7724817983
;; seed-08 gamma 43.3270732809 phase 0.3270732809 angleRad 2.0550620329
;; seed-09 gamma 48.0051508812 phase 0.0051508812 angleRad 0.0323639411
;; seed-10 gamma 49.7738324777 phase 0.7738324777 angleRad 4.8621328541
;;
;; Runtime note: the Lisp evaluator has no float type and no vectors
;; (its values are nil, bool, i64, string, symbol, cons, closure), so
;; the canonical definition below is NOT evaluable by the runtime --
;; it is the typed definition the WAT builder reads. The f64 values
;; live in WASM linear memory (zeta-zeros.wasm, offset 0, 10 x f64),
;; and the Lisp side holds the exact decimals as strings plus the
;; 1-based seed indices. A gamma is fetched by index, never by
;; re-typing a float.

(defparameter *zeta-zeros*
  #(14.1347251417d0
    21.0220396388d0
    25.0108575801d0
    30.4248761259d0
    32.9350615877d0
    37.5861781588d0
    40.9187190121d0
    43.3270732809d0
    48.0051508812d0
    49.7738324777d0))

;; The ten gammas as exact decimal strings, in seed order. Strings are
;; exact; the runtime has no float to round them.
(define *zeta-zero-strings*
  '("14.1347251417"
    "21.0220396388"
    "25.0108575801"
    "30.4248761259"
    "32.9350615877"
    "37.5861781588"
    "40.9187190121"
    "43.3270732809"
    "48.0051508812"
    "49.7738324777"))

;; Candidate -> spectral seed index, read off zeta-mirror.owl
;; (hasSpectralSeed). 1-based, matching the OWL seedIndex.
(define *candidate-seed*
  '((zm-01 1) (zm-02 2) (zm-03 3) (zm-04 4) (zm-05 5)
    (zm-06 6) (zm-07 7) (zm-08 8) (zm-09 9) (zm-10 10)
    (zm-11 1) (zm-12 2) (zm-13 3) (zm-14 4) (zm-15 5)
    (zm-16 6)))
