# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Every vault dump's prev-seal equals its predecessor's seal, and vault-verify-chain holds iff every seal recomputes and the links match.

# kernels/memory/world-dump.janet — K55: World dump / vault /
# checkpoint chain.
#
# Native Janet synthesis of the originals:
#   backend/lisp-rs/world.rs (181 lines)
#     WorldDump / WorldVault
#   backend/lisp-rs/machine.rs checkpoint/restore/gc
#     (checkpoint / restore / gc)
# See audit/kernels.md K55.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed. The Rust
# tests in world.rs / machine.rs exercise the missing
# crate::chain module, so they cannot run as the crate
# stands (audit K55 point 12); the Janet chain below is
# defined explicitly instead (D3).
#
# Model: a machine state is a table
#   {:tick <int> :heap <K53 heap> :symbols <K54 symtab>
#    :env <K54 env store> :agent-id <string>
#    :vault <vault table>}
# A dump is an immutable struct holding a deep snapshot
# (cells, symbols, env frames as plain data) plus stats,
# seal, prev-seal, timestamp and agent id.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. THE SEAL COVERS THE FULL SNAPSHOT, not stats only.
#      Rust compute_seal hashes ONLY {tick, heap_len,
#      live_cells, prev_seal, timestamp_ms, agent_id} —
#      the comment admits "Full heap hash would be
#      computed here in production… For Phase 1 we hash
#      the stats + tick". Two different heaps with
#      identical stats/tick/agent/timestamp therefore
#      verify identically — a collision by construction
#      (audit K55 point 12). The Janet seal is the
#      SHA-256 of the canonical encoding (K21) of the
#      FULL snapshot (cells + symbols + env) plus tick,
#      prev-seal, timestamp and agent id. The tests prove
#      two same-stats heaps seal differently.
#  D2. The chain is defined here. Rust WorldVault wraps
#      crate::chain::Chain (missing in scope: Chain::new/
#      append/seal_hash/length/verify are unverifiable).
#      The Janet vault keeps an append-only chain of
#      {:payload :seal :prev} entries where seal =
#      SHA-256(canonical({:payload :prev})) and the first
#      prev is 64 zeroes — the same genesis convention
#      as the Ruby WORM seal (K62) and the UORW chain.
#  D3. Timestamps are injected. Rust reads the wall
#      clock (SystemTime millis, unwrap_or_default -> 0).
#      make-world-dump / checkpoint! take an optional
#      timestamp-ms (default: (os/time) * 1000); the
#      tests pass fixed timestamps so seals are
#      deterministic.
#  D4. Restore creates a new machine at tick+1 with a
#      FRESH empty vault ("the chain will be separate"),
#      exactly as machine.rs restore does.
#  D5. checkpoint chains prev_seal = latest dump's seal,
#      then tick += 1 AFTER sealing, and the agent id is
#      formatted "<agent> (<reason>)", exactly as
#      machine.rs checkpoint does.
#  D6. Relationship to K21/K22 (not a silent duplicate):
#      the seal payload is encoded with K21's pinned
#      `canonical` encoding, and the seal verifies through
#      K22's stage-4-verify-integrity (same digest
#      function by construction). The snapshot itself is
#      the Rust WorldDump shape (heap + symbols + env),
#      which K21/K22 do not model — K21 serializes a
#      nine-section CLJS world, K22 restores it. The
#      tests prove the overlap (shared canonical encoding
#      + shared digest) and the difference (full-snapshot
#      seal vs nine-section dump).

(import ./lisp-heap :as heap)
(import ../symbolic/lisp-word :as w)
(import ./world-serializer :as ser)
(import ../../janet/sha256-digest :as digest)

(defn make-vault []
  @{:dumps @[] :chain @[]})

(defn make-machine-state [&opt agent]
  (default agent "METATRON")
  @{:tick 0
    :heap (heap/make-heap)
    :symbols (w/make-symbol-table)
    :env (w/make-env-store)
    :agent-id agent
    :vault (make-vault)})

# --- Snapshots (plain data, canonical-encodable) ---
(defn- heap-snapshot [h]
  {:cells (tuple ;(h :cells))
   :free-list (tuple ;(h :free-list))
   :alloc-count (h :alloc-count)
   :gc-count (h :gc-count)})

(defn- symbols-snapshot [tbl]
  {:by-id (tuple ;(tbl :by-id))
   :str-by-id (tuple ;(tbl :str-by-id))})

(defn- env-snapshot [store]
  (let [frames @{}]
    (each [fid frame] (pairs (store :frames))
      (put frames fid
           {:parent (frame :parent)
            :bindings (table/to-struct (frame :bindings))}))
    {:frames (table/to-struct frames)
     :next (store :next)}))

(defn- snapshot-data [h symbols env]
  {:heap (heap-snapshot h)
   :symbols (symbols-snapshot symbols)
   :env (env-snapshot env)})

(defn- rebuild-heap [snap]
  (let [h (heap/make-heap)]
    (put h :cells (array ;((snap :heap) :cells)))
    (put h :marks (array/new-filled
                    (length ((snap :heap) :cells)) false))
    (put h :free-list (array ;((snap :heap) :free-list)))
    (put h :alloc-count ((snap :heap) :alloc-count))
    (put h :gc-count ((snap :heap) :gc-count))
    h))

(defn- rebuild-symbols [snap]
  (let [tbl (w/make-symbol-table)
        by-id ((snap :symbols) :by-id)
        str-by-id ((snap :symbols) :str-by-id)]
    (put tbl :by-id (array ;by-id))
    (each [i name] (pairs by-id)
      (put-in tbl [:by-name name] i))
    (put tbl :str-by-id (array ;str-by-id))
    (each [i s] (pairs str-by-id)
      (put-in tbl [:str-by-name s] i))
    tbl))

(defn- rebuild-env [snap]
  (let [store (w/make-env-store)]
    (put store :frames @{})
    (each [fid frame] (pairs ((snap :env) :frames))
      (put-in store [:frames fid]
              @{:id fid :parent (frame :parent)
                :bindings (table ;(kvs (frame :bindings)))}))
    (put store :next ((snap :env) :next))
    store))

# --- Seal (D1: full snapshot, canonical encoding) ---
(defn seal-payload [tick snapshot prev-seal timestamp-ms agent-id]
  (ser/canonical
    {:tick tick :snapshot snapshot :prev-seal prev-seal
     :timestamp-ms timestamp-ms :agent-id agent-id}))

(defn compute-seal [tick snapshot prev-seal timestamp-ms agent-id]
  (digest/compute-payload-digest
    (seal-payload tick snapshot prev-seal timestamp-ms agent-id)))

(defn make-world-dump [tick h symbols env prev-seal agent-id
                       &opt timestamp-ms]
  (default timestamp-ms (* (os/time) 1000))
  (let [snap (snapshot-data h symbols env)
        stats (heap/heap-stats h)
        seal (compute-seal tick snap prev-seal timestamp-ms agent-id)]
    {:tick tick
     :snapshot snap
     :stats stats
     :seal seal
     :prev-seal prev-seal
     :timestamp-ms timestamp-ms
     :agent-id agent-id}))

(defn dump-verify [dump]
  (= (dump :seal)
     (compute-seal (dump :tick) (dump :snapshot)
                   (dump :prev-seal) (dump :timestamp-ms)
                   (dump :agent-id))))

# --- Vault + chain (D2) ---
(defn- chain-prev [vault]
  (if (empty? (vault :chain))
    (string/repeat "0" 64)
    ((last (vault :chain)) :seal)))

(defn vault-seal-dump! [vault dump]
  # Original: seal_dump wraps {type, tick, seal,
  # agent_id, timestamp_ms, heap_stats} as JSON and
  # appends to the Chain, taking seal_hash() or falling
  # back to dump.seal. Here the chain seal is defined
  # explicitly (D2) and is always returned.
  (let [payload (ser/canonical
                  {:type "world_dump"
                   :tick (dump :tick)
                   :seal (dump :seal)
                   :agent-id (dump :agent-id)
                   :timestamp-ms (dump :timestamp-ms)
                   :heap-stats
                   {:total-cells ((dump :stats) :total-cells)
                    :live-cells ((dump :stats) :live-cells)}})
        prev (chain-prev vault)
        seal (digest/compute-payload-digest
               (ser/canonical {:payload payload :prev prev}))]
    (array/push (vault :chain) {:payload payload :seal seal :prev prev})
    (array/push (vault :dumps) dump)
    seal))

(defn vault-latest [vault]
  (last (vault :dumps)))

(defn vault-at-tick [vault tick]
  (var found nil)
  (each d (vault :dumps)
    (when (= (d :tick) tick) (set found d)))
  found)

(defn vault-chain-length [vault]
  (length (vault :chain)))

(defn vault-verify-chain [vault]
  # Every entry recomputes, and every prev links to the
  # previous seal (genesis prev is 64 zeroes).
  (var prev (string/repeat "0" 64))
  (var ok true)
  (each entry (vault :chain)
    (let [expect (digest/compute-payload-digest
                   (ser/canonical {:payload (entry :payload)
                                   :prev (entry :prev)}))]
      (when (or (not= expect (entry :seal))
                (not= (entry :prev) prev))
        (set ok false))
      (set prev (entry :seal))))
  ok)

(defn vault-tick-count [vault]
  (length (vault :dumps)))

# --- Checkpoint / restore (machine.rs) ---
(defn checkpoint! [machine reason &opt timestamp-ms]
  # D5: prev_seal = latest dump's seal; agent id is
  # "<agent> (<reason>)"; tick += 1 AFTER sealing.
  (let [vault (machine :vault)
        latest (vault-latest vault)
        prev-seal (if latest (latest :seal) nil)
        dump (make-world-dump
               (machine :tick)
               (machine :heap) (machine :symbols) (machine :env)
               prev-seal
               (string (machine :agent-id) " (" reason ")")
               timestamp-ms)
        seal (vault-seal-dump! vault dump)]
    (put machine :tick (+ (machine :tick) 1))
    seal))

(defn restore-machine [dump]
  # D4: tick = dump.tick + 1, fresh empty vault.
  (let [snap (dump :snapshot)]
    @{:tick (+ (dump :tick) 1)
      :heap (rebuild-heap snap)
      :symbols (rebuild-symbols snap)
      :env (rebuild-env snap)
      :agent-id (dump :agent-id)
      :vault (make-vault)}))

(defn machine-gc [machine]
  # Original: LispMachine::gc — mark all env roots,
  # sweep unreachable cells.
  (w/env-mark-roots
    (machine :env)
    (fn [ptr] (heap/heap-mark (machine :heap) ptr)))
  (heap/heap-sweep (machine :heap)))
