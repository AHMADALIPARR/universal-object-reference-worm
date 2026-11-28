; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only
; SMT-LIB2 check script emitted by uorw-compose.pl
; Asserts the NEGATION of the proposition; UNSAT means it
; holds for this instance. NOT A FORMAL PROOF.
(set-logic QF_NRA)
(declare-const s5 Real)
(assert (= (* s5 s5) 5))
(assert (> s5 0))
(assert (not (= (+ (* (/ (+ 1 s5) 2) (* (/ (+ 1 s5) 2) (/ (+ 1 s5) 2))) (* (/ (- 1 s5) 2) (* (/ (- 1 s5) 2) (/ (- 1 s5) 2)))) 4)))
(check-sat)
(get-value (s5))
