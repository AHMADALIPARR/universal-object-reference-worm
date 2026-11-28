# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: p(0) = 1 and for n >= 1, p(n) = sum over k != 0 with g_k <= n of (-1)^(k+1) * p(n - g_k), where g_k = k(3k-1)/2 for k = 1,-1,2,-2,... (generalised pentagonal numbers 1,2,5,7,12,15,...).

# kernels/arithmetic/partition-numbers.janet — K110:
# Partition-number ASP recurrence (Euler pentagonal
# theorem).
#
# Native Janet synthesis of the original:
#   skclisp-formal/partition_proof.lp
#     partition/2, gen_pentagonal/2, sign_term/2,
#     recurrence_term/5, partition_sum/2,
#     derivation_step/4, term_contribution/5,
#     known_partition/2, verify_partition/1
#   skclisp-formal/SELF_MODIFYING_PROOF.md (entry 128)
# See audit/kernels.md K110.
#
# Mathematical definition (Euler pentagonal theorem):
# p(0) = 1; for n >= 1,
#   p(n) = sum over k != 0, g_k <= n of
#          (-1)^(k+1) * p(n - g_k)
# where g_k = k(3k-1)/2 for k = 1,-1,2,-2,...
# (generalised pentagonal numbers 1,2,5,7,12,15,...)
# with signs +,+,-,-,+,+,-,-,... The sum is computed
# by dynamic programming, memoised in an array.
#
# Model: partition values are int/s64 (exact 64-bit
# integers). The trace is {:values [...] :terms [...]
# :steps [...]}: :values is the p(0..N) table,
# :terms is one {:n :k :g :sign :v} entry per
# (n, k) pair with v = p(n - g), :steps is one
# derivation step per n (base_case for 0,
# recurrence for n >= 1).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. REAL FINDING — THE .lp's NEGATIVE-k SIGN RULE
#      IS INVERTED, and the program as written does
#      NOT compute partition numbers. Its sign_term
#      for K < 0 says: |K| even -> +1, |K| odd -> -1.
#      The Euler sign is (-1)^(k+1), which for k = -m
#      equals (-1)^(m+1) — the SAME as for k = +m:
#      +1 when |k| is odd, -1 when |k| is even. The
#      .lp gives k = -1 the sign -1 (correct: +1) and
#      k = -2 the sign +1 (correct: -1). Consequence,
#      computed here: under the .lp's rule p(2) =
#      p(1) - p(0) = 0 (true: 2) and p(3) =
#      p(2) - p(1) = -1 (true: 3) — negative partition
#      numbers. The audit (K110 point 12) notes no
#      solver run was ever performed, so the defect
#      was never caught. This module implements the
#      CORRECT Euler signs (sign-for-k); the .lp's
#      rule is kept as sign-for-k-lp so the defect is
#      demonstrated, not hidden. The test asserts
#      both: correct signs give the OEIS table,
#      .lp signs give p(2) = 0, p(3) = -1.
#  D2. Values are int/s64 (exact), not clingo's
#      arbitrary-precision integers: exact while p(n)
#      fits in i64 (p(100) = 190,569,292 is far
#      inside); past 2^63 - 1 the accumulation would
#      wrap. The Python/ASP side has no such bound.
#  D3. Verification is ENFORCED, not observational
#      (audit K110 point 13): verify-known compares
#      every known value and reports ok false on ANY
#      mismatch or any missing n. The .lp's second
#      verify_partition rule passes vacuously for any
#      N with no known value (audit K110 point 9) and
#      the program has no constraint requiring the
#      verification to hold — a wrong value would not
#      make it unsatisfiable. Here a wrong value is a
#      failed check, not a silent pass.
#  D4. The N-enumeration grounding issue (audit K110
#      point 9) does not apply: compute-partitions
#      takes N as an argument and computes p(0..N)
#      directly.

(defn sign-for-k [k]
  # The correct Euler sign (-1)^(k+1): +1 when |k| is
  # odd, -1 when |k| is even (D1). k != 0.
  (if (= (% (if (< k 0) (- k) k) 2) 1) 1 -1))

(defn sign-for-k-lp [k]
  # The .lp's sign_term as written (D1): for k > 0 the
  # same as the correct rule; for k < 0 INVERTED
  # (|k| even -> +1, |k| odd -> -1). Kept only to
  # demonstrate the defect.
  (if (> k 0)
    (if (= (% k 2) 1) 1 -1)
    (if (= (% (- k) 2) 0) 1 -1)))

(defn pentagonal-terms [n &opt sign-fn]
  # All (k, g, sign) with g <= n, in increasing g
  # order: k = 1,-1,2,-2,... gives g = 1,2,5,7,12,15,...
  (default sign-fn sign-for-k)
  (let [out @[]]
    (var m 1)
    (var done false)
    (while (not done)
      (let [g1 (div (* m (- (* 3 m) 1)) 2)
            g2 (div (* m (+ (* 3 m) 1)) 2)]
        (if (> g1 n)
          (set done true)
          (do (array/push out {:k m :g g1 :sign (sign-fn m)})
              (when (<= g2 n)
                (array/push out {:k (- m) :g g2 :sign (sign-fn (- m))}))
              (++ m)))))
    out))

(defn compute-partitions [n-max &opt sign-fn]
  # p(0..n-max) by the pentagonal recurrence, with the
  # per-term trace (K9's input shape). sign-fn defaults
  # to the correct Euler signs (D1).
  (default sign-fn sign-for-k)
  (let [values @[(int/s64 1)]
        terms @[]
        steps @[{:kind "base_case" :desc "p(0) = 1" :n 0 :v (int/s64 1)}]]
    (var n 1)
    (while (<= n n-max)
      (let [ts (pentagonal-terms n sign-fn)]
        (var sum (int/s64 0))
        (each t ts
          (let [v (get values (- n (t :g)))]
            (array/push terms {:n n :k (t :k) :g (t :g)
                               :sign (t :sign) :v v})
            (set sum (+ sum (* (int/s64 (t :sign)) v)))))
        (array/push values sum)
        (array/push steps {:kind "recurrence"
                           :desc (string "p(" n ") computed from pentagonal terms")
                           :n n :v sum}))
      (++ n))
    {:values values :terms terms :steps steps}))

(defn partition [n]
  # p(n) on its own.
  (get ((compute-partitions n) :values) n))

(def known-partitions
  # The .lp's known_partition/2 facts (OEIS A000041).
  {0 (int/s64 1) 1 (int/s64 1) 2 (int/s64 2) 3 (int/s64 3)
   4 (int/s64 5) 5 (int/s64 7) 6 (int/s64 11) 7 (int/s64 15)
   8 (int/s64 22) 9 (int/s64 30) 10 (int/s64 42)
   15 (int/s64 176) 20 (int/s64 627)})

(defn verify-known [trace]
  # Compare every known value against the computed
  # table (D3). Returns an array of {:n :computed
  # :expected :ok}; a known n past the computed range
  # reports :computed nil and :ok false.
  (let [values (trace :values)
        out @[]]
    (each n (sorted (keys known-partitions))
      (let [expected (get known-partitions n)
            computed (if (< n (length values)) (get values n) nil)]
        (array/push out {:n n :computed computed
                         :expected expected
                         :ok (= computed expected)})))
    out))

(defn verify-known-all [trace]
  # True only when every known value matches (D3).
  (all (fn [r] (r :ok)) (verify-known trace)))
