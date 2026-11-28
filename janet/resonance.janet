# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: phi^n = F(n)*phi + F(n-1) for all n >= 0; N(A*phi + B) = -A^2 + A*B + B^2.

# janet/resonance.janet — K2: Fibonacci φ-power / TRS exact
# arithmetic.
#
# Native Janet synthesis of the original Clojure:
#   clojure/sovereign/resonance.clj (125 lines)
#   (Symbolic TRS — Total Resonance Sum over Q(√5).)
# See audit/kernels.md K2 and janet/README.md for the
# per-function record (original file + symbol, contract,
# I/O representation, invariants, dependencies, reference
# comparison, verification results).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. fib guard: the original `fib` loops forever for n < 0
#      (the loop counter k never equals a negative n — audit
#      K2 point 3). The Janet `fib` errors for n < 0.
#  D2. phi-power-exact for n = 0: the original calls
#      (fib (dec 0)) = (fib -1), which hangs (D1). φ^0 = 1
#      = 0φ + 1, so the Janet version returns {:phi-coef 0
#      :const 1} for n = 0. For n >= 1 it matches the
#      original exactly: {:phi-coef (fib n) :const (fib (n-1))}.
#  D3. Coefficients are doubles, not exact integers. The
#      audit (K2 point 5) says "exact integers for
#      coefficients", but the bias vectors are doubles, so
#      (* bias fib-coef) is a double in Clojure too. The
#      Janet version uses doubles for phi-coef/const
#      throughout (matching the original's actual behavior),
#      and ints only inside `fib`.
#  D4. The sicmutils literal PHI is dropped: it is required
#      but never used in any computation (audit K2 point 8).
#      PHI-NUM (the double golden ratio) is the only φ used.
#  D5. The printed "TRS canon = 388.985128" is a literal in
#      the original, not computed (audit K2 point 6 — it can
#      disagree with the computed value). It is carried here
#      as a documented constant (trs-canon-literal), not as a
#      computed claim. The test asserts the COMPUTED trs value
#      and reports whether the literal matches it.
#  D6. fib overflow: `fib` uses unchecked long addition in
#      the original (overflows past F(92) — audit K2 point 6).
#      The Janet `fib` uses int/s64 and errors on overflow
#      (checked addition, same helper shape as lisp-machine).

# --- Numeric boundary (Janet mixed-type arithmetic) ---
# Janet does NOT auto-promote: mixing int/s64 with a double
# converts the DOUBLE to int/s64 (and errors for non-integers
# like φ). So the float pipeline converts exact int/s64
# coefficients to doubles explicitly. The conversion is exact
# for the fib values actually used here (depths 0–6 give
# F ≤ 13); a large fib value would lose precision as a double,
# which is inherent to the float evaluation path (the original
# does the same double arithmetic in Clojure).
(defn to-double [x] (scan-number (string x)))

(def phi-num (/ (+ 1 (math/sqrt 5)) 2))
(def phi-hat (- (/ 1.0 phi-num)))
(def depths [0 1 2 3 4 5 5 6])
(def biases
  {:ME [1.0 1.0 1.0 1.0 1.0 1.0 1.0 1.0]
   :AN [0.8 1.4 0.8 0.8 0.8 1.2 0.8 0.8]
   :KI [0.9 0.9 1.4 0.9 1.4 0.9 0.9 0.9]
   :DINGIR [0.7 0.7 0.7 0.7 0.7 1.6 1.8 1.6]})
(def trs-canon-literal 388.985128)

# --- fib (original: fib) ---
# Iterative Fibonacci. D1: errors for n < 0. D6: checked
# int/s64 addition (errors past F(92) instead of wrapping).
# Invariant: a = F(k-1), b = F(k); advance until k == n and
# return b. The loop never computes F(n+1), so fib(92) — the
# largest Fibonacci that fits in i64 — does not trip the
# overflow check on a value it never uses.
(defn fib [n]
  (when (< n 0) (error "fib: n must be >= 0"))
  (if (= n 0)
    (int/s64 0)
    (do
      (var a (int/s64 0))
      (var b (int/s64 1))
      (var k 1)
      (while (< k n)
        (let [nxt (+ a b)]
          (when (< nxt a) (error "fib: overflow past F(92)"))
          (set a b)
          (set b nxt)
          (++ k)))
      b)))

# --- phi-power-exact (original: phi-power-exact) ---
# φ^n = F(n)φ + F(n-1). D2: n = 0 returns 0φ + 1.
(defn phi-power-exact [n]
  (if (= n 0)
    {:phi-coef 0 :const 1}
    {:phi-coef (fib n) :const (fib (- n 1))}))

(defn phi-weight-exact [d] (phi-power-exact d))
(defn phi-weight-num [d] (math/pow phi-num d))

# --- symbol-sum-exact (original: symbol-sum-exact) ---
# Sum over the 8 (depth, bias) pairs: Σ bias[i]·φ^(depth[i]+1).
# D3: coefficients are doubles (biases are doubles). The int
# fib coefficients are converted at the float boundary.
(defn symbol-sum-exact [bias-vec]
  (var phi-coef 0.0)
  (var const 0.0)
  (each [d b] (map (fn [i] [(get depths i) (get bias-vec i)])
                   (range (length depths)))
    (let [w (phi-weight-exact (+ d 1))]
      (set phi-coef (+ phi-coef (* b (to-double (w :phi-coef)))))
      (set const (+ const (* b (to-double (w :const)))))))
  {:phi-coef phi-coef :const const})

# --- trs-exact (original: trs-exact) ---
(defn trs-exact []
  (var phi-coef 0.0)
  (var const 0.0)
  (each [_sym bias] (pairs biases)
    (let [s (symbol-sum-exact bias)]
      (set phi-coef (+ phi-coef (s :phi-coef)))
      (set const (+ const (s :const)))))
  {:phi-coef phi-coef :const const})

# --- galois-conjugate (original: galois-conjugate) ---
# σ(Aφ + B) = A·(-1/φ) + B, evaluated numerically.
(defn galois-conjugate [{:phi-coef pc :const c}]
  (+ (* (to-double pc) phi-hat) (to-double c)))

# --- trs-norm (original: trs-norm) ---
# N(Aφ + B) = (Aφ + B)(Aφ̂ + B).
(defn trs-norm [trs]
  (let [{:phi-coef pc :const c} trs
        trs-num (+ (* (to-double pc) phi-num) (to-double c))
        trs-conj (galois-conjugate trs)]
    (* trs-num trs-conj)))

# --- evaluate (original: evaluate) ---
(defn evaluate [{:phi-coef pc :const c}]
  (+ (* (to-double pc) phi-num) (to-double c)))

# --- report (original: report) ---
# Prints the same report. D5: the canon line is the documented
# literal, printed as such (not claimed as computed).
(defn report []
  (let [me (symbol-sum-exact (biases :ME))
        an (symbol-sum-exact (biases :AN))
        ki (symbol-sum-exact (biases :KI))
        di (symbol-sum-exact (biases :DINGIR))
        trs (trs-exact)]
    (print "SOVEREIGN RESONANCE — Symbolic TRS over Q(sqrt(5))")
    (print "BOW-Ω-φ-∂-2026")
    (each [sym exact] [[:ME me] [:AN an] [:KI ki] [:DINGIR di]]
      (print (string/format "  %8s  = %sφ + %s  ≈ %.6f"
                            (string sym) (exact :phi-coef)
                            (exact :const) (evaluate exact))))
    (print (string/format "  TRS exact  = %sφ + %s"
                          (trs :phi-coef) (trs :const)))
    (print (string/format "  TRS num    = %.6f" (evaluate trs)))
    (print (string/format "  TRS canon  = %.6f (literal, not computed)"
                          trs-canon-literal))
    (print (string/format "  Shadow σ(TRS) = %.6f" (galois-conjugate trs)))
    (print (string/format "  Norm N(TRS)   = %.6f" (trs-norm trs)))
    trs))

(defn main [& args] (report))
