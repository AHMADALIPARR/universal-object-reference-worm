# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-partition-numbers.janet — reference
# equivalence tests for K110 (partition-numbers.janet).
#
# References:
#  R1 — skclisp-formal/partition_proof.lp:
#       partition/2, gen_pentagonal/2, sign_term/2,
#       recurrence_term/5, term_contribution/5,
#       derivation_step/4, known_partition/2 (13
#       values, OEIS A000041).
#  R2 — OEIS A000041: p(0..10) = 1,1,2,3,5,7,11,15,
#       22,30,42; p(50) = 204226; p(100) = 190569292.
#       All values are COMPUTED by the recurrence
#       here, then asserted equal — none is hardcoded
#       as the implementation.
#  R3 — audit/kernels.md K110 points 2, 9, 12, 13.
#
# Run: janet test-partition-numbers.janet
#      (from kernels/arithmetic/).

(import ./partition-numbers :as p)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- R1: the signs (D1) ---
  (check "sign +1" (p/sign-for-k 1) 1)
  (check "sign -1" (p/sign-for-k -1) 1)
  (check "sign +2" (p/sign-for-k 2) -1)
  (check "sign -2" (p/sign-for-k -2) -1)
  (check "sign +3" (p/sign-for-k 3) 1)
  (check "sign -3" (p/sign-for-k -3) 1)
  (check "lp sign -1 is inverted" (p/sign-for-k-lp -1) -1)
  (check "lp sign -2 is inverted" (p/sign-for-k-lp -2) 1)

  # --- R1: pentagonal terms ---
  (check "terms n=0" (p/pentagonal-terms 0) @[])
  (check "terms n=1" (p/pentagonal-terms 1)
         @[{:k 1 :g 1 :sign 1}])
  (check "terms n=10" (p/pentagonal-terms 10)
         @[{:k 1 :g 1 :sign 1}
           {:k -1 :g 2 :sign 1}
           {:k 2 :g 5 :sign -1}
           {:k -2 :g 7 :sign -1}])

  # --- R2: p(0..10), computed by the recurrence ---
  (let [trace (p/compute-partitions 10)]
    (check "p(0..10)"
           (trace :values)
           @[(int/s64 1) (int/s64 1) (int/s64 2) (int/s64 3)
             (int/s64 5) (int/s64 7) (int/s64 11) (int/s64 15)
             (int/s64 22) (int/s64 30) (int/s64 42)])
    (check "terms for n=5"
           (filter (fn [t] (= (t :n) 5)) (trace :terms))
           @[{:n 5 :k 1 :g 1 :sign 1 :v (int/s64 5)}
             {:n 5 :k -1 :g 2 :sign 1 :v (int/s64 3)}
             {:n 5 :k 2 :g 5 :sign -1 :v (int/s64 1)}])
    (check "terms for n=10"
           (filter (fn [t] (= (t :n) 10)) (trace :terms))
           @[{:n 10 :k 1 :g 1 :sign 1 :v (int/s64 30)}
             {:n 10 :k -1 :g 2 :sign 1 :v (int/s64 22)}
             {:n 10 :k 2 :g 5 :sign -1 :v (int/s64 7)}
             {:n 10 :k -2 :g 7 :sign -1 :v (int/s64 3)}])
    (check "steps count" (length (trace :steps)) 11)
    (check "base step" (get (trace :steps) 0)
           {:kind "base_case" :desc "p(0) = 1" :n 0 :v (int/s64 1)})
    (check "step n=10" (get (trace :steps) 10)
           {:kind "recurrence"
            :desc "p(10) computed from pentagonal terms"
            :n 10 :v (int/s64 42)}))

  # --- R2: larger values, computed ---
  (check "p(15)" (p/partition 15) (int/s64 176))
  (check "p(20)" (p/partition 20) (int/s64 627))
  (check "p(50)" (p/partition 50) (int/s64 204226))
  (check "p(100)" (p/partition 100) (int/s64 190569292))

  # --- R1/D3: verification against the known table ---
  (let [trace (p/compute-partitions 20)
        checked (p/verify-known trace)]
    (check "verify-known count" (length checked) 13)
    (check "verify-known all ok"
           (all (fn [r] (r :ok)) checked) true)
    (check "verify-known-all" (p/verify-known-all trace) true)
    (check "verify-known p(20) entry"
           (get checked 12)
           {:n 20 :computed (int/s64 627)
            :expected (int/s64 627) :ok true}))
  (check "verify-known-all short trace fails"
         (p/verify-known-all (p/compute-partitions 5)) false)

  # --- D1: the .lp's inverted signs do NOT compute
  #     partition numbers (p(2) = 0, p(3) = -1) ---
  (let [lp-trace (p/compute-partitions 10 p/sign-for-k-lp)]
    (check "lp p(2) is 0" (get (lp-trace :values) 2) (int/s64 0))
    (check "lp p(3) is -1" (get (lp-trace :values) 3) (int/s64 -1))
    (check "lp verify-known-all fails"
           (p/verify-known-all lp-trace) false))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
