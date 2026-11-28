# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A chain verifies iff every entry's seal/sha recomputes from its fields and its :prev equals the previous entry's seal (genesis head for entry 0) - append-only predecessor continuity.

# kernels/arithmetic/worm-seal.janet — K41: SHA-256 hash-chain
# seal and verification (WORM ledger).
#
# Native Janet synthesis of the originals:
#   governance/worm-chain.mjs (sealEvent, sha256, verifyChain,
#     load, getHead)
#   orchestrator/shadow/runtime/bob-bridge/index.mjs (wormSeal)
#   orchestrator/shadow/runtime/benevolent-worm/index.mjs
#     (auditArenaChain, verify, sealReport)
# See audit/kernels.md K41.
#
# Relationship to worm/worm.janet (UORW chain): this kernel
# is the LEDGER seal/verify logic from its own sources
# above — the djb2 + SHA-256 event seal and the hash-chain
# audit. It does NOT re-implement UORW (the
# object-reference chain in worm/worm.janet, with its
# block-hash over seq/prev/oid/ref/kind/bytes); the two
# chains are different structures that happen to share the
# SHA-256 module. Do not confuse them.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. SHA-256 is real, from the repo's own native module
#      (import ../../worm/worm_sha256 :as crypto); the
#      djb2 seal comes from K40 (./djb2). Janet has no
#      built-in SHA-256.
#  D2. JSON key-order discipline is explicit. The originals
#      rely on JS JSON.stringify insertion order
#      ({...data, prev} — data keys first, prev last).
#      Janet structs/tables have no insertion order, so
#      seal inputs are ORDERED PAIR ARRAYS [[key value] ...]
#      and `encode-object` writes them in that order.
#      Payload values that are structs encode with keys
#      SORTED alphabetically (deterministic, documented);
#      seal and verify use the same encoder, so a chain
#      sealed here verifies here.
#  D3. verifyChain is GENUINE here. The original
#      `verifyChain` in governance/worm-chain.mjs always
#      returns valid — a stub, not a verifier. It is NOT
#      ported; `verify-governance-chain` and
#      `audit-arena-chain` recompute every hash and report
#      the first broken index.
#  D4. No file I/O in this kernel. The originals load/save
#      the whole ledger JSON file on every seal and rewrite
#      it wholesale. The chain is a caller-owned table
#      {:entries @[...] :head <string>}; persistence is the
#      caller's job.
#  D5. Timestamps are caller-supplied (strings or ints),
#      never read from a clock here — the originals call
#      Date.now() / new Date().toISOString() inside the
#      seal, which would make seals unreproducible in a
#      test. `seal-governance-event` takes `ts` as an
#      argument.
#  D6. The two hardcoded `pass: true` checks in
#      benevolent-worm `verify` are not verification and
#      are not ported. `joint-seal` ports only the joint
#      SHA-256 over {arena_seal, grisp_seal, ts,
#      checks_passed, checks_total}.

(import ./djb2 :as djb2)
(import ../../worm/worm_sha256 :as crypto)

(def genesis-head "GENESIS:b1ada656-worm-1e")
(def arena-genesis "ARENA_GENESIS")
(def bob-genesis (string/repeat "0" 64))

# --- minimal JSON encoder (ordered pairs, D2) ---
(defn- json-escape [s]
  (let [buf @""]
    (each b (string/bytes s)
      (cond
        (= b 34) (buffer/push-string buf "\\\"")
        (= b 92) (buffer/push-string buf "\\\\")
        (= b 10) (buffer/push-string buf "\\n")
        (= b 13) (buffer/push-string buf "\\r")
        (= b 9) (buffer/push-string buf "\\t")
        (< b 32) (buffer/push-string buf (string/format "\\u%04x" b))
        (buffer/push-byte buf b)))
    (string buf)))

(defn json-encode [v]
  (cond
    (nil? v) "null"
    (= v true) "true"
    (= v false) "false"
    (string? v) (string "\"" (json-escape v) "\"")
    (or (int? v) (= (type v) :core/s64)) (string v)
    (number? v) (string v)
    (or (tuple? v) (array? v))
    (string "[" (string/join (map json-encode v) ",") "]")
    (or (struct? v) (table? v))
    (let [ks (sorted (keys v))]
      (string "{" (string/join
                    (map (fn [k] (string (json-encode (string k)) ":"
                                         (json-encode (get v k)))) ks)
                    ",") "}"))
    (error (string "worm-seal: cannot JSON-encode " (type v)))))

(defn encode-object [pairs]
  # pairs: array/tuple of [key value] in seal order.
  (string "{" (string/join
                (map (fn [[k v]] (string (json-encode (string k)) ":"
                                         (json-encode v))) pairs)
                ",") "}"))

(defn sha256 [data]
  (crypto/sha256 data))

# --- governance chain (worm-chain.mjs) ---
(defn governance-content [agent action payload ts prev]
  # JSON.stringify({agent, action, payload, ts, prev}) —
  # insertion order is the seal contract.
  (encode-object [["agent" agent] ["action" action]
                  ["payload" payload] ["ts" ts] ["prev" prev]]))

(defn seal-governance-event [agent action payload ts prev]
  # Returns the entry the original appends to the ledger.
  (let [content (governance-content agent action payload ts prev)]
    @{:seal (djb2/djb2 content)
      :sha (sha256 content)
      :agent agent :action action :payload payload
      :ts ts :prev prev}))

(defn new-governance-chain []
  @{:entries @[] :head genesis-head})

(defn append-governance! [chain agent action payload ts]
  # Seals one event onto the chain, advances the head to
  # the new entry's seal, returns the entry.
  (let [entry (seal-governance-event agent action payload ts (chain :head))]
    (array/push (chain :entries) entry)
    (put chain :head (entry :seal))
    entry))

(defn verify-governance-chain [chain]
  # Genuine recomputation (D3): every entry's seal and sha
  # are recomputed from its fields plus the running prev
  # (genesis head for entry 0, previous seal after that),
  # and the prev linkage is checked. Returns
  # {:valid :length :last-seal :broken} where :broken is
  # nil or {:index :expected-seal :got-seal} (or the
  # equivalent :expected-sha/:got-sha / :expected-prev).
  (let [entries (chain :entries)]
    (var prev genesis-head)
    (var broken nil)
    (var i 0)
    (while (and (< i (length entries)) (nil? broken))
      (let [entry (get entries i)
            content (governance-content (entry :agent) (entry :action)
                                        (entry :payload) (entry :ts) prev)
            want-seal (djb2/djb2 content)
            want-sha (sha256 content)]
        (cond
          (not= (entry :prev) prev)
          (set broken {:index i :expected-prev prev :got-prev (entry :prev)})
          (not= (entry :seal) want-seal)
          (set broken {:index i :expected-seal want-seal :got-seal (entry :seal)})
          (not= (entry :sha) want-sha)
          (set broken {:index i :expected-sha want-sha :got-sha (entry :sha)})
          (set prev (entry :seal))))
      (++ i))
    {:valid (nil? broken)
     :length (length entries)
     :last-seal prev
     :broken broken}))

# --- BOB arena chain (bob-bridge wormSeal + benevolent-worm
#     auditArenaChain) ---
(defn bob-content [data-pairs prev]
  # JSON.stringify({...data, prev}) — data keys first, prev
  # last (D2).
  (encode-object (tuple ;data-pairs ["prev" prev])))

(defn bob-seal [data-pairs prev ts]
  # Returns the entry BOB appends to scoreboard.json:
  # {:hash :ts :data} where :data is the ordered pairs.
  {:hash (sha256 (bob-content data-pairs prev))
   :ts ts
   :data data-pairs})

(defn audit-arena-chain [entries &opt genesis]
  # The benevolent-worm audit, recomputed (D3): prev starts
  # at ARENA_GENESIS; each entry's hash must equal
  # SHA-256(JSON {...data, prev}). Returns
  # {:valid :length :last-seal :broken} with :broken nil or
  # {:index :expected :got}.
  # NOTE: the two originals disagree on the genesis prev —
  # bob-bridge seals its first entry from 64 zeroes, the
  # audit starts from ARENA_GENESIS (audit K41 point 2).
  # The genesis is therefore a parameter (default
  # ARENA_GENESIS); a BOB-sealed chain is audited with
  # bob-genesis.
  (default genesis arena-genesis)
  (var prev genesis)
  (var broken nil)
  (var i 0)
  (while (and (< i (length entries)) (nil? broken))
    (let [entry (get entries i)
          want (sha256 (bob-content (entry :data) prev))]
      (if (not= (entry :hash) want)
        (set broken {:index i :expected want :got (entry :hash)})
        (set prev (entry :hash))))
    (++ i))
  {:valid (nil? broken)
   :length (length entries)
   :last-seal prev
   :broken broken})

(defn joint-seal [arena-seal grisp-seal ts checks-passed checks-total]
  # SHA-256 over {arena_seal, grisp_seal, ts,
  # checks_passed, checks_total} (benevolent-worm verify).
  (sha256 (encode-object [["arena_seal" arena-seal]
                          ["grisp_seal" grisp-seal]
                          ["ts" ts]
                          ["checks_passed" checks-passed]
                          ["checks_total" checks-total]])))
