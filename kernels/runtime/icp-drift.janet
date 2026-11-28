# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: detect-drift reports drifted exactly when a stored baseline hash differs from the current hash, with no baseline meaning no drift, and identical snapshots always hash identically.

# kernels/runtime/icp-drift.janet — K48: ICP state-drift
# detection (hash comparison).
#
# Native Janet synthesis of the original:
#   governance/agents/icp-verifier.mjs (detectDrift,
#     verifyOnce, queryCanisters, queryCanisterModule)
# See audit/kernels.md K48.
#
# Contracts: input a previous stored state hash and a
# freshly built state snapshot; output {:drifted
# :prev-hash? :curr-hash? :reason?} and a status of
# VERIFIED / DRIFT_DETECTED / offline.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. CORRECTED kernel (audit K48 point 13). The
#      original's drift logic is broken in two ways and
#      is NOT ported as-is:
#      (a) the hashed snapshot INCLUDES `ts`
#          (new Date().toISOString()), so the snapshot
#          hash changes on EVERY run even with no drift —
#          `detectDrift` as written reports drift on the
#          second run. The Janet `make-snapshot` has NO
#          timestamp field; the hash covers replica,
#          replica-status, canister-id and dfx-canisters
#          only.
#      (b) `detectDrift` is called as
#          detectDrift(prev?.hash, stateHash) and then
#          computes sha256(prev) vs sha256(curr) — a
#          hash-of-hash vs hash comparison, not stored-hash
#          vs current-hash. The Janet `detect-drift`
#          compares the stored hash to the current hash
#          DIRECTLY. The original shape is kept as
#          `detect-drift-original` (faithful, clearly
#          named) so the two behaviours can be compared in
#          the tests — it is not the default.
#      Note on (b): the hash-of-hash alone does not
#      false-positive (SHA-256 is deterministic, so equal
#      inputs still compare equal); it is redundant and
#      obscures the comparison. The ts-in-snapshot (a) is
#      the actual false-positive bug, demonstrated in the
#      tests.
#  D2. The hash function is INJECTED (hash-fn takes the
#      canonical JSON string and returns a hex digest).
#      The drift logic is real; HTTP/CBOR replica access
#      (queryCanisters / queryCanisterModule, 5 s timeout,
#      local → mainnet fallback) stays behind a native
#      interface — the caller supplies the fetched replica
#      status (or nil for unreachable) to `verify-state`.
#  D3. Canonical encoding: snapshots encode with struct
#      keys SORTED (via the K41 JSON encoder), so the hash
#      is stable for identical inputs regardless of
#      construction order.
#  D4. No file I/O in this kernel. The original reads and
#      rewrites icp-state.json and seals WORM events; the
#      state is a caller-owned value, and sealing is the
#      caller's job.

(import ../arithmetic/worm-seal :as seal)

(defn make-snapshot [replica replica-status canister-id dfx-canisters]
  # The state snapshot WITHOUT a timestamp (D1a).
  {:replica replica
   :replica-status replica-status
   :canister-id canister-id
   :dfx-canisters dfx-canisters})

(defn snapshot-with-ts [snapshot ts]
  # The ORIGINAL's snapshot shape (ts included) — kept
  # only to demonstrate the false-positive bug (D1a).
  (merge snapshot {:ts ts}))

(defn snapshot-hash [snapshot hash-fn]
  (hash-fn (seal/json-encode snapshot)))

(defn detect-drift [prev-hash curr-hash]
  # Direct stored-hash vs current-hash comparison (D1b).
  (cond
    (nil? prev-hash)
    {:drifted false :reason "no baseline"}
    (= prev-hash curr-hash)
    {:drifted false}
    {:drifted true :prev-hash prev-hash :curr-hash curr-hash
     :reason "state hash mismatch"}))

(defn detect-drift-original [prev curr hash-fn]
  # The original detectDrift, faithfully: hashes BOTH
  # arguments again and compares (D1b). Kept for
  # comparison only — do not use for drift decisions.
  (if (nil? prev)
    {:drifted false :reason "no baseline"}
    (let [prev-hash (hash-fn prev)
          curr-hash (hash-fn curr)]
      (if (not= prev-hash curr-hash)
        {:drifted true :prev-hash prev-hash :curr-hash curr-hash
         :reason "state hash mismatch"}
        {:drifted false}))))

(defn new-state [state-hash snapshot last-verified drift-detected]
  {:hash state-hash
   :snapshot snapshot
   :last-verified last-verified
   :drift-detected drift-detected})

(defn verify-state [prev-state snapshot hash-fn]
  # Pure single-shot verify (verifyOnce minus the network
  # and the file/seal side effects, D2/D4). prev-state is
  # nil or a state struct (its :hash is the stored hash);
  # snapshot is nil when no replica is reachable.
  # Returns {:status :state-hash? :drift?}.
  (if (nil? snapshot)
    {:status :offline}
    (let [curr-hash (snapshot-hash snapshot hash-fn)
          drift (detect-drift (if (nil? prev-state) nil (prev-state :hash))
                              curr-hash)]
      (if (drift :drifted)
        {:status :DRIFT_DETECTED :state-hash curr-hash :drift drift}
        {:status :VERIFIED :state-hash curr-hash :drift drift}))))
