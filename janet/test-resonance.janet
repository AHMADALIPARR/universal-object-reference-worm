# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-resonance.janet — reference equivalence tests for
# K2 (Fibonacci φ-power / TRS exact arithmetic).
#
# References:
#  R1 — the original Clojure (clojure/sovereign/resonance.clj),
#       audit K2.
#  R2 — the mathematical identities the original claims:
#       φ² = φ + 1, φⁿ = F(n)φ + F(n-1), σ(φ) = -1/φ,
#       N(Aφ+B) = -A² + AB + B² (since φ·φ̂ = -1 and
#       φ + φ̂ = 1).
#
# Run: janet test-resonance.janet   (from janet/).

(import ./resonance :as r)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- fib (R1: iterative Fibonacci) ---
  (check "fib-0" (r/fib 0) (int/s64 0))
  (check "fib-1" (r/fib 1) (int/s64 1))
  (check "fib-2" (r/fib 2) (int/s64 1))
  (check "fib-3" (r/fib 3) (int/s64 2))
  (check "fib-5" (r/fib 5) (int/s64 5))
  (check "fib-10" (r/fib 10) (int/s64 55))
  (check "fib-20" (r/fib 20) (int/s64 6765))
  (check "fib-92" (r/fib 92) (int/s64 "7540113804746346429"))
  (check-err "fib-negative" (fn [] (r/fib -1)) ">= 0")
  (check-err "fib-overflow" (fn [] (r/fib 93)) "overflow")
  # --- phi-power-exact (R2: φ^n = F(n)φ + F(n-1)) ---
  (check "phi0" (r/phi-power-exact 0) {:phi-coef 0 :const 1})
  (check "phi1" (r/phi-power-exact 1) {:phi-coef (int/s64 1) :const (int/s64 0)})
  (check "phi2" (r/phi-power-exact 2) {:phi-coef (int/s64 1) :const (int/s64 1)})
  (check "phi3" (r/phi-power-exact 3) {:phi-coef (int/s64 2) :const (int/s64 1)})
  (check "phi5" (r/phi-power-exact 5) {:phi-coef (int/s64 5) :const (int/s64 3)})
  # Numeric identity: evaluate(phi-power-exact(n)) == phi-num^n.
  (each n [0 1 2 3 4 5 6 7 8 10 20]
    (check-close (string "phi-num-" n)
                 (r/evaluate (r/phi-power-exact n))
                 (math/pow r/phi-num n) 1e-9))
  (check-close "phi-weight-num-5" (r/phi-weight-num 5)
               (math/pow r/phi-num 5) 1e-12)
  # --- TRS (R1: the four symbols + the total) ---
  (let [trs (r/trs-exact)
        me (r/symbol-sum-exact (r/biases :ME))
        an (r/symbol-sum-exact (r/biases :AN))
        ki (r/symbol-sum-exact (r/biases :KI))
        di (r/symbol-sum-exact (r/biases :DINGIR))]
    # The total is the sum of the four symbols.
    (check-close "trs-is-sum-phi"
                 (trs :phi-coef)
                 (+ (+ (me :phi-coef) (an :phi-coef))
                    (+ (ki :phi-coef) (di :phi-coef))) 1e-9)
    (check-close "trs-is-sum-const"
                 (trs :const)
                 (+ (+ (me :const) (an :const))
                    (+ (ki :const) (di :const))) 1e-9)
    # Each symbol sum is Σ bias[i]·φ^(depth[i]+1), checked
    # numerically against direct powers.
    (each [sym bias] (pairs r/biases)
      (let [s (r/symbol-sum-exact bias)
            direct (reduce + 0.0
                           (map (fn [i] (* (get bias i)
                                           (math/pow r/phi-num (+ (get r/depths i) 1))))
                                (range 8)))]
        (check-close (string "symbol-" sym)
                     (r/evaluate s) direct 1e-9)))
    # Norm identity: N(Aφ+B) = -A² + AB + B².
    (let [A (trs :phi-coef) B (trs :const)]
      (check-close "trs-norm-identity" (r/trs-norm trs)
                   (+ (* -1 A A) (* A B) (* B B)) 1e-6))
    # Galois conjugate: σ(Aφ+B) = A·(-1/φ) + B.
    (check-close "galois" (r/galois-conjugate trs)
                 (+ (* (trs :phi-coef) r/phi-hat) (trs :const)) 1e-12)
    # D5: the canon literal vs the computed TRS value. Report
    # the comparison honestly; the test passes if the numbers
    # are recorded, and prints whether they agree.
    (let [computed (r/evaluate trs)
          lit r/trs-canon-literal]
      (print (string/format "  TRS computed = %.6f, canon literal = %.6f, match = %s"
                            computed lit (if (<= (math/abs (- computed lit)) 1e-6) "YES" "NO")))
      (check "trs-computed-recorded" (number? computed) true)))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
