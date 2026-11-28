# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# uorw.janet -- UORW v1 record lifecycle (Janet control plane).
#
# This is the NEW event chain. It does NOT replace the
# existing worm/uorw.jdn object-reference chain, which
# stays as-is. The v1 chain records proof artifacts,
# spectral-search iterations, and independent verification
# receipts in one ordered history, with a different hash
# formula (the 113-byte envelope below, NOT the old
# block-hash formula).
#
# Hash mathematics (the spec, implemented exactly):
#   Payload digest: P_i = SHA256(B_i), B_i the canonical
#   payload bytes (see canonical.janet).
#   Entry digest: H_i = SHA256(D || C || I_i || K_i
#   || H_{i-1} || P_i), a 113-byte envelope:
#     D  = "UORWv001" (8 bytes, domain separator)
#     C  = chain id (32 bytes)
#     I_i = big-endian sequence number (8 bytes)
#     K_i = record opcode (1 byte)
#     H_{i-1} = previous entry digest (32 bytes)
#     P_i = payload digest (32 bytes)
#   Genesis: the previous digest is 32 zero bytes.
#   Chain id: SHA-256 of the UTF-8 bytes
#   "universal-object-reference-worm:uorw-v1".
#
# The record's :kind is stored as the opcode NAME string
# (e.g. "search"), matching the ledger JDN style; the
# integer opcode is used only inside the envelope.
# Janet owns the record lifecycle; C11 owns the byte-level
# hashing contract. The envelope hash has a single
# integration point: the dynamic var entry-hash-fn,
# defaulting to the pure-Janet reference implementation
# below. (set-entry-hash-fn! f) swaps in the C11 binding
# (uorw/c11/uorw_chain.so) when it lands; the chain does
# NOT depend on the .so existing. A later step cross-checks
# C11 against this reference implementation.

(import ./canonical :as can)
(import ../worm/worm_sha256 :as crypto)

(def domain-separator "UORWv001")
(def chain-id-seed "universal-object-reference-worm:uorw-v1")
(def zero-hash (string/repeat "0" 64))

(defn chain-id []
  # The 32-byte chain id: SHA-256 of the seed string.
  (can/hex->bytes (crypto/sha256 chain-id-seed)))

(defn chain-id-hex []
  # The chain id as a 64-char hex string.
  (crypto/sha256 chain-id-seed))

(def kind-names
  ["genesis" "artifact" "theorem" "lemma" "embedding"
   "search" "oracle" "graph" "wasm" "checkpoint" "rejection"])

(defn kind-name [k]
  # Opcode integer (0-10) -> name string.
  (when (or (< k 0) (> k 10) (not (int? k)))
    (error (string "kind out of range: " k)))
  (get kind-names k))

(defn kind-code [name]
  # Opcode name string -> integer (0-10). Errors on unknown names.
  (let [i (index-of name kind-names)]
    (when (nil? i)
      (error (string "unknown kind name: " name)))
    i))

(defn- plain-num [x]
  (if (= (type x) :number) x (scan-number (string x))))

(defn- entry-hash-janet [chain-id-bytes sequence kind prev-bytes payload-digest-bytes]
  # The pure-Janet reference envelope implementation.
  # Builds the exact 113-byte envelope and SHA-256s it.
  (when (or (< kind 0) (> kind 10))
    (error (string "kind out of range: " kind)))
  (when (not= (length chain-id-bytes) 32)
    (error "chain id must be 32 bytes"))
  (when (not= (length prev-bytes) 32)
    (error "previous digest must be 32 bytes"))
  (when (not= (length payload-digest-bytes) 32)
    (error "payload digest must be 32 bytes"))
  (let [buf (buffer/new 113)]
    (buffer/push buf domain-separator)
    (buffer/push buf chain-id-bytes)
    (let [v (int/s64 sequence)]
      (for i 0 8
        (buffer/push-byte buf (plain-num (band (brshift v (* (- 7 i) 8)) 255)))))
    (buffer/push-byte buf kind)
    (buffer/push buf prev-bytes)
    (buffer/push buf payload-digest-bytes)
    (when (not= (length buf) 113)
      (error (string "envelope is not 113 bytes: " (length buf))))
    (crypto/sha256 buf)))

# The integration point: defaults to the pure-Janet
# reference implementation. Swap in the C11 binding with
# (set-entry-hash-fn! f) once uorw/c11/uorw_chain.so lands.
# The replacement must take the same five arguments
# (chain-id-bytes sequence kind prev-bytes payload-digest-bytes)
# and return a 64-char hex string.
(var entry-hash-fn nil)
(set entry-hash-fn entry-hash-janet)

(defn entry-hash [chain-id-bytes sequence kind prev-bytes payload-digest-bytes]
  (entry-hash-fn chain-id-bytes sequence kind prev-bytes payload-digest-bytes))

(defn set-entry-hash-fn! [f]
  (set entry-hash-fn f))

(defn make-record [sequence kind previous payload-table]
  # sequence: integer (>= 0). kind: opcode integer 0-10.
  # previous: the previous entry-hash hex string, or nil
  # for genesis (prev becomes 64 zeros). payload-table:
  # the payload; validated against the schema for kind.
  # Returns {:version 1 :sequence N :kind <name-string>
  # :prev-hash <hex> :payload-hash <hex> :entry-hash <hex>
  # :payload <the payload table>}.
  (when (or (< kind 0) (> kind 10) (not (int? kind)))
    (error (string "kind out of range: " kind)))
  (when (or (< sequence 0) (not (int? sequence)))
    (error (string "sequence out of range: " sequence)))
  (can/validate-payload (keyword (kind-name kind)) payload-table)
  (let [prev-hex (if (nil? previous) zero-hash previous)
        prev-bytes (can/hex->bytes prev-hex)
        pd-hex (can/payload-digest payload-table)
        pd-bytes (can/hex->bytes pd-hex)
        eh (entry-hash (chain-id) sequence kind prev-bytes pd-bytes)]
    {:version 1
     :sequence sequence
     :kind (kind-name kind)
     :prev-hash prev-hex
     :payload-hash pd-hex
     :entry-hash eh
     :payload payload-table}))

(defn genesis-record []
  # Sequence 0, kind 0, prev 64 zeros. The genesis payload
  # carries the chain identity and the record-type table.
  (make-record 0 0 nil
               {:chain "universal-object-reference-worm"
                :version 1
                :record-types ["genesis" "artifact" "theorem" "lemma"
                               "embedding" "search" "oracle" "graph"
                               "wasm" "checkpoint" "rejection"]}))

(defn verify-record [record chain-id-bytes]
  # Recompute the payload digest from the record's payload
  # and the entry hash from the envelope; compare both to
  # the record's stored hashes. Returns true/false; any
  # malformed record (bad kind, bad hex, missing fields)
  # is false, never an error.
  (let [res (protect
              (let [kind (kind-code (get record :kind))
                    pd (can/payload-digest (get record :payload))
                    eh (entry-hash chain-id-bytes
                                   (get record :sequence)
                                   kind
                                   (can/hex->bytes (get record :prev-hash))
                                   (can/hex->bytes pd))]
                (and (= pd (get record :payload-hash))
                     (= eh (get record :entry-hash)))))]
    (if (get res 0) (get res 1) false)))
