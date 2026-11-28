# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Every record's seal is SHA-256 of its preimage, so forge-audit returns exactly the ids whose records were tampered with.

# kernels/memory/forge-registry.janet — K56: FORGE
# collision registry.
#
# Native Janet synthesis of the original:
#   backend/lisp-rs/forge.rs (262 lines)
#     ForgeRegistry / CollisionRecord / ConflictType
# See audit/kernels.md K56.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed. The Rust tests
# in forge.rs cannot run as the crate stands: the seal
# depends on the missing crate::decision_seal, and the
# chrono dependency is not declared in Cargo.toml (audit
# K56 points 2, 4, 12).
#
# Model: a registry is a table
#   {:records @[<record struct>] :pair-counts @{}
#    :next-id <int> :now <fn -> string>}
# A record is an immutable struct
#   {:id :agent-pair [<a> <b>] :input-hash :conflict-type
#    :resolution-winner :entropy-cost :timestamp :seal}
# with :conflict-type one of :incompatible
# :contradictory :silent.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. decision_seal is DEFINED here. Rust calls
#      crate::decision_seal(&with_ts), which does not
#      exist in scope, so the seal algorithm is not
#      verifiable from the file (audit K56 point 2). The
#      Janet seal is the plain SHA-256 (via the repo's
#      own worm_sha256 module) of the exact preimage the
#      Rust code builds:
#        "id|a|b|input_hash|Debug(conflict_type)|winner|
#         entropy:.6|timestamp"
#      with Debug(conflict_type) = "Incompatible" /
#      "Contradictory" / "Silent" and entropy formatted
#      to 6 decimals. Any caller that needs byte-identical
#      seals with a future decision_seal must swap this
#      one function; the preimage format is the contract.
#  D2. Timestamps are injected. Rust uses chrono
#      Utc::now().to_rfc3339() (chrono is not even in
#      Cargo.toml). The registry takes a :now function
#      returning a timestamp string (default: the
#      seconds-since-epoch string); the tests pass fixed
#      timestamps so seals are deterministic. The
#      timestamp is part of the seal preimage, exactly as
#      in Rust ("Mix in timestamp to prevent replay").
#  D3. Entropy formula ported exactly: the per-pair count
#      is incremented FIRST, then
#      entropy_cost = weight * log2(count + 1), with
#      weights Incompatible 1.0, Contradictory 0.6,
#      Silent 0.4. The first Incompatible record for a
#      pair costs 1.0 * log2(2) = 1.0; the second costs
#      1.0 * log2(3).
#  D4. The input itself is NEVER stored — only its
#      SHA-256 hex (input_hash), exactly as in Rust.
#  D5. No mutex: the Rust registry wraps Arc<Mutex<..>>
#      and record() unwraps the lock (panics on a
#      poisoned mutex). Janet is single-threaded here;
#      the registry table is caller-owned and there is no
#      lock to poison.
#  D6. audit() returns the ids whose stored seal differs
#      from the recomputed seal. Records are immutable
#      structs, so the tests tamper through
#      tamper-record! (an explicit test-only mutation
#      that replaces one record), mirroring a corrupted
#      stored seal.

(import ../../worm/worm_sha256 :as crypto)

(def conflict-weights
  {:incompatible 1.0 :contradictory 0.6 :silent 0.4})

(defn conflict-debug-name [ctype]
  (cond
    (= ctype :incompatible) "Incompatible"
    (= ctype :contradictory) "Contradictory"
    (= ctype :silent) "Silent"
    (error (string "unknown conflict type: " ctype))))

(defn make-forge-registry [&opt now-fn]
  (default now-fn (fn [] (string (os/time))))
  @{:records @[] :pair-counts @{} :next-id 0 :now now-fn})

(defn pair-key [agent-a agent-b]
  # Canonical pair key — always alphabetical so
  # (A,B) == (B,A) (Rust: pair.sort() then "a:b").
  (let [[a b] (sorted [agent-a agent-b])]
    (string a ":" b)))

(defn sorted-pair [agent-a agent-b]
  (tuple ;(sorted [agent-a agent-b])))

(defn compute-seal [id agent-pair input-hash conflict-type
                    resolution-winner entropy-cost timestamp]
  # D1: the Rust preimage, SHA-256 sealed here.
  (crypto/sha256
    (string id "|" (get agent-pair 0) "|" (get agent-pair 1)
            "|" input-hash "|"
            (conflict-debug-name conflict-type) "|"
            resolution-winner "|"
            (string/format "%.6f" entropy-cost)
            "|" timestamp)))

(defn forge-record [reg agent-a agent-b input conflict-type
                    resolution-winner]
  (let [pair (sorted-pair agent-a agent-b)
        key (pair-key agent-a agent-b)
        count (+ (or (get-in reg [:pair-counts key]) 0) 1)]
    (put-in reg [:pair-counts key] count)
    (let [weight (or (get conflict-weights conflict-type)
                     (error (string "unknown conflict type: "
                                    conflict-type)))
          entropy-cost (* weight (math/log2 (+ count 1)))
          id (reg :next-id)
          input-hash (crypto/sha256 input)
          timestamp ((reg :now))
          seal (compute-seal id pair input-hash conflict-type
                             resolution-winner entropy-cost timestamp)
          rec {:id id
               :agent-pair pair
               :input-hash input-hash
               :conflict-type conflict-type
               :resolution-winner resolution-winner
               :entropy-cost entropy-cost
               :timestamp timestamp
               :seal seal}]
      (put reg :next-id (+ id 1))
      (array/push (reg :records) rec)
      rec)))

(defn pair-history [reg agent-a agent-b]
  (let [pair (sorted-pair agent-a agent-b)]
    (tuple ;(filter (fn [r] (= (r :agent-pair) pair))
                    (reg :records)))))

(defn pair-entropy [reg agent-a agent-b]
  # Cumulative entropy cost for a pair (sum of the
  # records' entropy_cost values).
  (var total 0.0)
  (each r (pair-history reg agent-a agent-b)
    (set total (+ total (r :entropy-cost))))
  total)

(defn total-collisions [reg]
  (length (reg :records)))

(defn recent [reg n]
  # Last N records, newest first.
  (tuple ;(take n (reverse (reg :records)))))

(defn forge-audit [reg]
  # Verify every record's seal; return the list of
  # corrupted ids.
  (let [bad @[]]
    (each r (reg :records)
      (let [expect (compute-seal (r :id) (r :agent-pair)
                                 (r :input-hash) (r :conflict-type)
                                 (r :resolution-winner)
                                 (r :entropy-cost) (r :timestamp))]
        (when (not= expect (r :seal))
          (array/push bad (r :id)))))
    (tuple ;bad)))

(defn tamper-record! [reg id f]
  # Test-only mutation: replace the record with the
  # given id by (f record). Lets the tests prove audit()
  # detects a corrupted stored seal (D6).
  (each i (range (length (reg :records)))
    (when (= ((get (reg :records) i) :id) id)
      (put-in reg [:records i] (f (get (reg :records) i))))))
