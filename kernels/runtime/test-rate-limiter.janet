# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-rate-limiter.janet — reference
# equivalence tests for K10 (token-bucket rate limiter).
#
# References:
#  R1 — the original ClojureScript (knowledge/store.cljs:
#       check-rate-limit!): capacity 10, refill 10/sec,
#       consume 1 per call, throw "Rate limit exceeded"
#       with retry-after 0.1 when refilled < 1; state
#       unchanged on throw; audit K10.
#  R2 — the arithmetic: refilled = min(10, tokens +
#       elapsed_s * 10); all token counts are doubles.
#
# The clock is injected (D1): every check is driven by an
# explicit now-ms, so the refill math is verified exactly
# with no wall-clock dependence.
#
# Run: janet test-rate-limiter.janet   (from kernels/runtime/).

(import ./rate-limiter :as rl)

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
    (if (and (not ok) (string? res) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- fresh state (R1) ---
  (let [lim (rl/make-rate-limiter 1000000)]
    (check "fresh-tokens" (get lim :tokens) 10)
    (check "fresh-capacity" (get lim :capacity) 10)
    (check "fresh-last-refill" (get lim :last-refill) 1000000))
  # --- ten rapid successes, then the throw (R1, R2) ---
  (let [lim (rl/make-rate-limiter 5000)]
    (var oks 0)
    (for i 0 10
      (when (rl/check-rate-limit! lim 5000) (++ oks)))
    (check "ten-rapid-ok" oks 10)
    (check "drained-tokens" (get lim :tokens) 0)
    (check-err "eleventh-throws"
               (fn [] (rl/check-rate-limit! lim 5000))
               "Rate limit exceeded")
    # state unchanged on throw (R1, D4)
    (check "throw-tokens-unchanged" (get lim :tokens) 0)
    (check "throw-last-refill-unchanged" (get lim :last-refill) 5000)
    # +100 ms refills exactly 1 token (R2)
    (check "refill-100ms-ok" (rl/check-rate-limit! lim 5100) true)
    (check "refill-100ms-tokens" (get lim :tokens) 0)
    # +1000 ms refills to the cap of 10, then consumes 1 (R2)
    (check "refill-1000ms-ok" (rl/check-rate-limit! lim 6100) true)
    (check "refill-1000ms-tokens" (get lim :tokens) 9))
  # --- partial refill keeps the float (R2, D3) ---
  (let [lim (rl/make-rate-limiter 0)]
    (put lim :tokens 5)
    (check "partial-refill-ok" (rl/check-rate-limit! lim 250) true)
    (check-close "partial-refill-tokens" (get lim :tokens) 6.5 1e-12))
  # --- retry-after constant (R1, D2) ---
  (check "retry-after" rl/retry-after 0.1)
  (check "capacity-const" rl/rate-limit-capacity 10)
  (check "refill-rate-const" rl/refill-per-second 10)
  # --- clock-injected variant (D1) ---
  (let [now @[7000]
        clock (fn [] (get now 0))
        lim (rl/make-rate-limiter 7000)]
    (check "clock-ok" (rl/check-rate-limit-with-clock! lim clock) true)
    (put now 0 7050)
    (check "clock-50ms-refill" (rl/check-rate-limit-with-clock! lim clock) true)
    (check "clock-tokens" (get lim :tokens) 8.5))
  # --- clock running backwards drains by the same arithmetic (D3) ---
  (let [lim (rl/make-rate-limiter 10000)]
    (check-err "backwards-clock-throws"
               (fn [] (rl/check-rate-limit! lim 5000))
               "Rate limit exceeded"))
  (print (string "CHECKS " (+ passed failed) "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
