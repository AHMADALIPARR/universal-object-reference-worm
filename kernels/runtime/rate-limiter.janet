# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: 0 <= tokens <= capacity at all times; refill is monotone in elapsed time and a failed rate-limited call leaves the limiter unchanged.

# kernels/runtime/rate-limiter.janet — K10 token-bucket rate limiter.
#
# Original: src/snapkitty/lisp/knowledge/store.cljs —
#   check-rate-limit! (audit K10).
#
# The original keeps one global atom
#   {:capacity 10 :tokens 10 :last-refill <now-ms>}
# and, on each call, refills tokens at 10/second, consumes
# one token, and returns true — or throws
# "Rate limit exceeded" with {:retry-after 0.1} when the
# refilled token count is below 1. Only upsert! is
# rate-limited (search/delete are not).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Time is injected, not read. The original calls
#      (js/Date.now) itself. Here the clock is a parameter:
#      check-rate-limit! takes now-ms directly, and
#      check-rate-limit-with-clock! takes a zero-argument
#      clock function returning ms. The state is a plain
#      table the caller owns (the original's global atom is
#      a wiring concern, not a computation).
#  D2. The throw carries the retry-after as a named
#      constant (retry-after 0.1) instead of an ex-info
#      data map — Janet errors carry a single value, and
#      the error string is "Rate limit exceeded", matching
#      the original message exactly.
#  D3. Float tokens are preserved: elapsed is a double
#      (ms / 1000), refill is tokens + elapsed * 10, and
#      the token count stays a double (dec on a double).
#      Refill is capped at capacity with min, exactly as
#      written; there is no clamp on negative elapsed, so
#      a clock that runs backwards drains tokens the same
#      way the original's arithmetic would.
#  D4. State is unchanged on throw: the original only
#      swaps the atom on the success branch, and this
#      version only mutates the table on the success branch.

(def rate-limit-capacity 10)
(def refill-per-second 10)
(def retry-after 0.1)

(defn make-rate-limiter
  "Fresh limiter: full bucket (10 tokens) refilled at now-ms."
  [now-ms]
  @{:capacity rate-limit-capacity
    :tokens rate-limit-capacity
    :last-refill now-ms})

(defn check-rate-limit!
  "Refill limiter from now-ms, consume one token, return true.
   Throws \"Rate limit exceeded\" when fewer than 1 token is
   available; the limiter is left unchanged in that case."
  [limiter now-ms]
  (let [tokens (get limiter :tokens)
        capacity (get limiter :capacity)
        last-refill (get limiter :last-refill)
        elapsed (/ (- now-ms last-refill) 1000)
        refilled (min capacity (+ tokens (* elapsed refill-per-second)))]
    (if (< refilled 1)
      (error "Rate limit exceeded")
      (do
        (put limiter :tokens (- refilled 1))
        (put limiter :last-refill now-ms)
        true))))

(defn check-rate-limit-with-clock!
  "check-rate-limit! with the current time read from clock-fn,
   a zero-argument function returning ms (the injected clock)."
  [limiter clock-fn]
  (check-rate-limit! limiter (clock-fn)))
