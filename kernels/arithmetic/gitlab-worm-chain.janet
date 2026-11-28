# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-chain accepts iff the first entry's prev-hash is the 64-zero genesis, every later entry's prev-hash equals its predecessor's this-hash, and every this-hash equals SHA-256("prev:ts:json(data)").

# kernels/arithmetic/gitlab-worm-chain.janet — K64: GitLab
# WORM chain.
#
# Native Janet synthesis of:
#   backend/gitlab/worm-chain.mjs
#     (wormSeal, readWorm; module-level prevHash, JSONL
#      append to .worm/gitlab_chain.jsonl)
#
# The chain state is caller-owned (a table with :prev-hash,
# :entries, and an optional :append-fn); the original keeps
# it in module-level state. File I/O is the caller's job:
# worm-seal! calls :append-fn with the JSON line when one
# is set, and chain-restore rebuilds state from parsed
# entries. Nothing here touches the filesystem.
#
# Deviations from the original (each documented):
#  D1. Seal fields are set AFTER the data spread. The
#      original builds {ts, prev_hash, this_hash, ...data},
#      so a data field named ts/prev_hash/this_hash
#      OVERWRITES the seal fields (audit K64 point 7). The
#      Janet entry sets the seal fields last, so a hostile
#      or colliding data field can never forge the chain.
#  D2. The restart fork is fixed (audit K64 point 13):
#      chain-restore initialises :prev-hash from the last
#      restored entry's :this-hash instead of restarting
#      from 64 zeroes. A fresh chain still starts at the
#      64-zero genesis.
#  D3. verify-chain is NEW (the original has no
#      verification function): it checks consecutive
#      prev_hash linkage, recomputes every this_hash from
#      "prev:ts:json(data)", and checks the first entry's
#      prev_hash against genesis. It returns {:valid bool
#      :errors [...]} and never throws.
#  D4. Timestamps are injected (worm-seal! takes an
#      optional ts-ms; the default is wall-clock ms). The
#      original calls Date.now() directly.
#  D5. JSON key order is sorted alphabetically (Janet
#      struct iteration order is unspecified); JS
#      JSON.stringify preserves insertion order. Hashes
#      are therefore self-consistent within Janet but may
#      differ from a Node run on the same data object when
#      it has more than one key.
#  D6. OVERLAP with K41 (worm-seal, translated by another
#      batch in parallel): both implement a SHA-256 seal
#      chain, but the two chains are NOT the same design —
#      K41 seals {label, payload, ts, prev} JSON objects
#      for the OLSL WORM, while this chain seals
#      "prev:ts:json(data)" lines for GitLab webhooks and
#      carries its own read/verify semantics. This file
#      implements its own chain independently and does NOT
#      import K41. Consolidation (if wanted) needs an
#      equivalence proof on shared vectors first; the two
#      hash inputs differ, so they are not interchangeable
#      as written. Flagged here for the coordinator.
#  D7. read-worm with limit <= 0 returns an empty tuple
#      (JS slice(-0) is slice(0), i.e. the whole file —
#      the Janet behaviour is the sane one; the limit is
#      documented as a count).

(import ../../worm/worm_sha256 :as crypto)

(def genesis-prev (string/repeat "0" 64))
(def default-read-limit 20)

# --- JSON encoding (JS JSON.stringify for the value shapes
#     this chain seals; keys sorted, D5) ---

(defn json-escape [s]
  (let [out @""]
    (each c (string/bytes s)
      (cond
        (= c 34) (buffer/push-string out "\\\"")
        (= c 92) (buffer/push-string out "\\\\")
        (= c 10) (buffer/push-string out "\\n")
        (= c 13) (buffer/push-string out "\\r")
        (= c 9) (buffer/push-string out "\\t")
        (= c 8) (buffer/push-string out "\\b")
        (= c 12) (buffer/push-string out "\\f")
        (< c 32) (buffer/push-string out (string/format "\\u%04x" c))
        (buffer/push-byte out c)))
    (string out)))

(defn json-encode [v]
  (cond
    (nil? v) "null"
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (string? v) (string "\"" (json-escape v) "\"")
    (or (array? v) (tuple? v))
    (string "[" (string/join (map json-encode v) ",") "]")
    (or (struct? v) (table? v))
    (let [ks (sorted (map string (keys v)))]
      (string "{" (string/join
                     (map (fn [k] (string "\"" (json-escape k) "\":"
                                          (json-encode (get v (keyword k)))))
                          ks)
                     ",") "}"))
    :else (error (string "json-encode: unsupported value " (type v)))))

(defn default-now-ms [] (math/floor (* 1000 (os/time))))

# --- Chain state ---

(defn chain-new [&opt append-fn]
  @{:prev-hash genesis-prev :entries @[] :append-fn append-fn})

# Rebuild a chain from already-parsed entries (D2).
(defn chain-restore [entries &opt append-fn]
  (let [arr (array ;entries)
        prev (if (empty? arr)
               genesis-prev
               ((last arr) :this-hash))]
    @{:prev-hash prev :entries arr :append-fn append-fn}))

(defn entry-json [entry] (json-encode entry))

# --- Seal + read (original: wormSeal / readWorm) ---

(defn worm-seal! [chain data &opt ts-ms]
  (default ts-ms (default-now-ms))
  (let [prev (chain :prev-hash)
        this-hash (crypto/sha256
                    (string prev ":" ts-ms ":" (json-encode data)))
        # D1: seal fields last — data can never overwrite them.
        entry (struct ;(kvs data)
                      :ts ts-ms :prev-hash prev :this-hash this-hash)]
    (array/push (chain :entries) entry)
    (put chain :prev-hash this-hash)
    (when (chain :append-fn)
      ((chain :append-fn) (string (entry-json entry) "\n")))
    entry))

(defn read-worm [chain &opt limit]
  (default limit default-read-limit)
  (if (<= limit 0)
    []
    (let [entries (chain :entries)
          n (length entries)
          start (max 0 (- n limit))]
      (tuple ;(reverse (array/slice entries start))))))

# --- Verification (NEW, D3) ---

(defn verify-chain [entries]
  (let [errors @[]]
    (var prev genesis-prev)
    (var idx 0)
    (each entry entries
      (let [t @{}]
        (each [k v] (pairs entry)
          (when (not (or (= k :ts) (= k :prev-hash) (= k :this-hash)))
            (put t k v)))
        (let [recomputed (crypto/sha256
                           (string (entry :prev-hash) ":" (entry :ts) ":"
                                   (json-encode (struct ;(kvs t)))))]
          (when (not= (entry :prev-hash) prev)
            (array/push errors (string "entry " idx ": prev_hash linkage broken")))
          (when (not= (entry :this-hash) recomputed)
            (array/push errors (string "entry " idx ": this_hash mismatch")))))
      (set prev (entry :this-hash))
      (++ idx))
    {:valid (empty? errors) :errors (tuple ;errors)}))
