# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: dump is a deterministic function of the world: equal worlds produce equal dumps and equal SHA-256 payload digests.

# kernels/memory/world-serializer.janet — K21: Deterministic
# world serializer.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/dump/serializer.cljs (86 lines)
#     dump / serialize-header / serialize-section-1..9 /
#     compute-payload-digest / dump-determinism-check
# See audit/kernels.md K21.
#
# Contracts: (dump world) with world keys :generation
# :root-set :object-store :code-registry :mutation-journal
# :symbol-table :environment-chain :machine-state
# :capability-registry -> {:header {...} :sections [s1..s9]}
# with :payload-length and :payload-digest (SHA-256 hex) in
# the header. Sections 1-2 are sorted by first element;
# the payload is the concatenation of the canonical
# encodings of all nine sections.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. PINNED canonical encoding. The original's payload is
#      the Clojure `str` of the nine sections — a
#      ClojureScript printer form with no Janet equivalent
#      (audit K21 point 13). The Janet payload is the
#      concatenation of `canonical` encodings, defined here
#      and shared with K22: nil -> "nil", booleans ->
#      "true"/"false", numbers -> decimal string, strings ->
#      double-quoted with \\ \" \n \t \r escapes, keywords
#      -> ":name", symbols -> name, tuples/arrays ->
#      "[a, b]", structs/tables -> "{:k v, ...}" with keys
#      sorted by their canonical form. This encoding is
#      the spec to implement against, not a byte-for-byte
#      reproduction of CLJS `str`.
#  D2. Section 6 duplicates section 5, exactly as the
#      original does: both are (:machine-state world).
#      The duplication is preserved, not "fixed".
#  D3. Missing world keys count as 0 / nil, as in the
#      original (ClojureScript (count nil) is 0). Sections
#      1-2 of a missing table are empty; sections 3-9 of a
#      missing key are nil.
#  D4. The digest is computed with janet/sha256-digest.janet
#      (K6's compute-payload-digest, the repo's own
#      worm_sha256 module) — the same helper K22 reuses
#      for stage 4, so the two sides share one digest
#      function by construction.

(import ../../janet/sha256-digest :as digest)

# --- canonical encoding (D1) ---
(defn- escape-string [s]
  (let [buf @""]
    (each b (string/bytes s)
      (cond
        (= b 92) (buffer/push-string buf "\\\\")
        (= b 34) (buffer/push-string buf "\\\"")
        (= b 10) (buffer/push-string buf "\\n")
        (= b 9) (buffer/push-string buf "\\t")
        (= b 13) (buffer/push-string buf "\\r")
        (buffer/push-byte buf b)))
    (string buf)))

(defn canonical [v]
  (cond
    (nil? v) "nil"
    (boolean? v) (if v "true" "false")
    (or (number? v) (= (type v) :core/s64)) (string v)
    (string? v) (string "\"" (escape-string v) "\"")
    (keyword? v) (string ":" v)
    (symbol? v) (string v)
    (or (tuple? v) (array? v))
    (string "[" (string/join (map canonical v) ", ") "]")
    (or (struct? v) (table? v))
    (let [entries (sorted (map (fn [k] [(canonical k) k]) (keys v)))]
      (string "{"
              (string/join
                (map (fn [[ck k]] (string ck " " (canonical (get v k)))) entries)
                ", ")
              "}"))
    (string v)))

# --- sorting (sections 1-2: sorted by first element) ---
(defn- sort-pairs [pairs]
  (if (nil? pairs)
    []
    (tuple ;(sorted-by (fn [p] (canonical (first p))) pairs))))

(defn- count-of [v]
  (if (nil? v) 0 (length v)))

# --- header (original: serialize-header) ---
(defn serialize-header [world]
  {:magic "LISP"
   :format-version 0x0100
   :endianness-marker 0x1234
   :word-size-policy 64
   :character-encoding 0
   :world-generation (get world :generation)
   :root-count (count-of (get world :root-set))
   :object-count (count-of (get world :object-store))
   :code-object-count (count-of (get world :code-registry))
   :mutation-count (count-of (get world :mutation-journal))
   :payload-length 0
   :payload-digest ""})

# --- sections (original: serialize-section-1..9) ---
(defn serialize-section-1 [world]
  (sort-pairs (get world :symbol-table)))
(defn serialize-section-2 [world]
  (sort-pairs (get world :object-store)))
(defn serialize-section-3 [world]
  (get world :environment-chain))
(defn serialize-section-4 [world]
  (get world :code-registry))
(defn serialize-section-5 [world]
  (get world :machine-state))
(defn serialize-section-6 [world]
  (get world :machine-state))
(defn serialize-section-7 [world]
  (get world :mutation-journal))
(defn serialize-section-8 [world]
  (get world :capability-registry))
(defn serialize-section-9 [world]
  (get world :root-set))

(defn sections-payload [sections]
  # The payload: concatenation of the canonical encodings
  # of the nine sections, in order. Shared with K22.
  (string ;(map canonical sections)))

(defn dump [world]
  (let [header (serialize-header world)
        sections [(serialize-section-1 world)
                  (serialize-section-2 world)
                  (serialize-section-3 world)
                  (serialize-section-4 world)
                  (serialize-section-5 world)
                  (serialize-section-6 world)
                  (serialize-section-7 world)
                  (serialize-section-8 world)
                  (serialize-section-9 world)]
        payload (sections-payload sections)
        dgst (digest/compute-payload-digest payload)]
    {:header (struct ;(kvs header)
                     :payload-length (length payload)
                     :payload-digest dgst)
     :sections sections}))

(defn dump-determinism-check [w1 w2]
  (= (dump w1) (dump w2)))
