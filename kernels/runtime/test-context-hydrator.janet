# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-context-hydrator.janet — reference
# equivalence tests for K79 (context hydrator).
#
# References:
#  R1 — backend/snap-os/context-hydrator/src/lib.rs tests:
#       hydrate_and_retrieve, freshen_updates_key,
#       stale_after_threshold, unknown_soul_returns_none.
#  R2 — audit K79 point 2: freshen on a non-object
#       :custom replaces the whole value; saturating age.
#
# Run: janet test-context-hydrator.janet (from kernels/runtime/).

(import ./context-hydrator :as hyd)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn make-clock [t]
  (let [cell @{:t t}]
    (fn [] (cell :t))))

(defn snap [soul-id ts]
  {:soul-id soul-id
   :timestamp ts
   :chain-height 5
   :loaded-funcs ["emoji_fn_abc"]
   :last-result 42
   :custom @{"role" "architect"}})

(defn main [& args]
  # --- R1: hydrate and retrieve ---
  (let [clock (make-clock 1000)
        h (hyd/make-hydrator clock)]
    (hyd/hydrate! h 1 (snap 1 1000))
    (let [got (hyd/hydrator-get h 1)]
      (check "hydrate-soul-id" (got :soul-id) 1)
      (check "hydrate-chain-height" (got :chain-height) 5)
      (check "hydrate-last-result" (got :last-result) 42)
      (check "hydrate-loaded-funcs" (got :loaded-funcs) ["emoji_fn_abc"])
      (check "hydrate-custom-role" (get (got :custom) "role") "architect")))

  # --- R1: freshen updates key, preserves others ---
  (let [clock (make-clock 1000)
        h (hyd/make-hydrator clock)]
    (hyd/hydrate! h 2 (snap 2 900))
    (hyd/hydrator-freshen! h 2 "status" "active")
    (let [got (hyd/hydrator-get h 2)]
      (check "freshen-new-key" (get (got :custom) "status") "active")
      (check "freshen-keeps-role" (get (got :custom) "role") "architect")
      (check "freshen-refreshes-timestamp" (got :timestamp) 1000)))

  # --- R1: stale after threshold ---
  (let [clock (make-clock 1000)
        h (hyd/make-hydrator clock)]
    (hyd/hydrate! h 3 (snap 3 880)) # 120 s old
    (check "stale-at-60" (hyd/hydrator-is-stale? h 3 60) true)
    (check "fresh-at-300" (hyd/hydrator-is-stale? h 3 300) false)
    (check "age-seconds" (hyd/hydrator-age-seconds h 3) 120)
    (check "stale-at-exact-age" (hyd/hydrator-is-stale? h 3 120) true))

  # --- R1: unknown soul ---
  (let [h (hyd/make-hydrator (make-clock 1000))]
    (check "unknown-get-none" (hyd/hydrator-get h 99) nil)
    (check "unknown-is-stale" (hyd/hydrator-is-stale? h 99 0) true)
    (check "unknown-age-none" (hyd/hydrator-age-seconds h 99) nil)
    # freshen on an unknown soul is a silent no-op.
    (hyd/hydrator-freshen! h 99 "x" 1)
    (check "freshen-unknown-noop" (hyd/hydrator-get h 99) nil))

  # --- R2: freshen on a non-object :custom replaces it ---
  (let [h (hyd/make-hydrator (make-clock 500))]
    (hyd/hydrate! h 4 {:soul-id 4 :timestamp 100 :chain-height 0
                       :loaded-funcs [] :last-result nil
                       :custom "a scalar"})
    (hyd/hydrator-freshen! h 4 "k" "v")
    (let [got (hyd/hydrator-get h 4)]
      (check "freshen-scalar-replaced" (get (got :custom) "k") "v")
      (check "freshen-scalar-only-key"
             (length (got :custom)) 1)))
  (let [h (hyd/make-hydrator (make-clock 500))]
    (hyd/hydrate! h 5 {:soul-id 5 :timestamp 100 :chain-height 0
                       :loaded-funcs [] :last-result nil :custom nil})
    (hyd/hydrator-freshen! h 5 "k" 7)
    (check "freshen-null-replaced"
           (get ((hyd/hydrator-get h 5) :custom) "k") 7))

  # --- saturating age: a future timestamp ages 0 ---
  (let [h (hyd/make-hydrator (make-clock 100))]
    (hyd/hydrate! h 6 (snap 6 900))
    (check "future-age-saturates" (hyd/hydrator-age-seconds h 6) 0)
    (check "future-not-stale" (hyd/hydrator-is-stale? h 6 60) false))

  # --- make-snapshot defaults (D1) ---
  (let [s (hyd/make-snapshot 7 12345)]
    (check "new-timestamp" (s :timestamp) 12345)
    (check "new-chain-height" (s :chain-height) 0)
    (check "new-funcs" (s :loaded-funcs) [])
    (check "new-last-result" (s :last-result) nil)
    (check "new-custom" (s :custom) nil))

  # --- hydrate replaces an existing snapshot ---
  (let [h (hyd/make-hydrator (make-clock 1000))]
    (hyd/hydrate! h 8 (snap 8 1000))
    (hyd/hydrate! h 8 (snap 8 999))
    (check "hydrate-replaces" ((hyd/hydrator-get h 8) :timestamp) 999))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
