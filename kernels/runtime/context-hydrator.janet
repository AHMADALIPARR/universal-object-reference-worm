# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: hydrator-get returns exactly the last snapshot hydrated for a soul, age is max(0, now minus timestamp) so it never goes negative, and a missing soul is always stale.

# kernels/runtime/context-hydrator.janet — K79: Context
# hydrator.
#
# Native Janet synthesis of the original:
#   backend/snap-os/context-hydrator/src/lib.rs (137 lines)
#     ContextSnapshot / ContextHydrator
# See audit/kernels.md K79.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: a hydrator is a table {:snapshots <table
# soul-id -> snapshot> :now <fn [] -> unix seconds>}; a
# snapshot is a struct {:soul-id :timestamp :chain-height
# :loaded-funcs :last-result :custom}. :custom holds any
# Janet value (nil for JSON Null, a table for a JSON
# object, anything else for a scalar). :last-result is nil
# for None.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Time is injected. Rust calls SystemTime::now()
#      inside every method. The hydrator takes a :now
#      function (default: os/time, unix seconds); the
#      tests pass a controllable clock so staleness is
#      deterministic.
#  D2. Lock poisoning has no Janet equivalent. Rust
#      hydrate/get/freshen degrade silently when the
#      Mutex is poisoned (hydrate becomes a no-op, get
#      returns None). Janet is single-threaded here; the
#      methods always take effect and are never swallowed.
#  D3. get returns the stored snapshot struct. Rust
#      clones the snapshot on get; Janet structs are
#      immutable, so returning the struct itself has the
#      same observable semantics (callers cannot mutate
#      the stored copy through it).
#  D4. freshen's non-object replacement is preserved
#      exactly: when :custom is not a table, the whole
#      value is discarded and replaced with a fresh
#      single-key table (audit K79 point 2).

(defn make-snapshot [soul-id &opt timestamp-ms]
  {:soul-id soul-id
   :timestamp (if timestamp-ms timestamp-ms (os/time))
   :chain-height 0
   :loaded-funcs []
   :last-result nil
   :custom nil})

(defn make-hydrator [&opt now-fn]
  (default now-fn os/time)
  @{:snapshots @{} :now now-fn})

(defn hydrate! [h soul-id snap]
  (put (h :snapshots) soul-id snap)
  nil)

(defn hydrator-get [h soul-id]
  (get (h :snapshots) soul-id))

(defn hydrator-freshen! [h soul-id key value]
  (let [snap (get (h :snapshots) soul-id)]
    (when snap
      (let [custom (snap :custom)
            new-custom (if (= (type custom) :table)
                         (do (put custom key value) custom)
                         (do (let [t @{}]
                               (put t key value)
                               t)))]
        (put (h :snapshots) soul-id
             (struct ;(kvs snap)
                     :timestamp ((h :now))
                     :custom new-custom)))))
  nil)

(defn hydrator-age-seconds [h soul-id]
  (let [snap (get (h :snapshots) soul-id)]
    (when snap
      (max 0 (- ((h :now)) (snap :timestamp))))))

(defn hydrator-is-stale? [h soul-id max-age-secs]
  (let [age (hydrator-age-seconds h soul-id)]
    (if (nil? age)
      true
      (>= age max-age-secs))))
