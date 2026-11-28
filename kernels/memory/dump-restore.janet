# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: decode(encode(v)) = v for every supported value, and restore-world(dump-world(w)) reproduces w structurally, with dump bytes deterministic (no timestamps or host addresses).

# kernels/memory/dump-restore.janet — K115: Canonical dump
# encoding + defensive restore.
#
# Native Janet synthesis of the original:
#   skclisp-formal/runtime/dump-restore.lisp (502 lines)
#     encode-integer / normalize-string / canonical-map-entries /
#     canonical-object-order / no-host-addresses-allowed /
#     no-timestamps / canonical-no-padding /
#     validate-no-duplicate-ids / validate-all-references-exist /
#     encode-section-1..10 / dump-world /
#     restore-stage-1..5 / restore-world / verify-digest /
#     evidence-t12..t17
# See audit/kernels.md K115.
#
# Contracts:
#   (dump-world world machine) -> byte string (Janet string).
#     64-byte header + 80-byte section table + 10 section
#     payloads, all big-endian (R1). Sections 1..10 follow
#     the original's section structs.
#   (restore-world bytes) -> [true world] or [false message].
#     Five defensive stages, mirroring the original's stage
#     names and return shape.
#   (verify-digest payload expected-digest) -> bool (T17).
#
# Byte format (defined here — see D1):
#   Header, 64 bytes:
#     [0:4]   magic "LISP"
#     [4:8]   format version u32 BE = 0x0100
#     [8:12]  endianness marker u32 BE = 0x1234
#     [12:44] payload digest, 32 raw bytes: SHA-256 of the
#             concatenation of all ten section payloads
#     [44:48] section count u32 BE = 10
#     [48:64] reserved, 16 zero bytes (R8: no padding)
#   Section table, 80 bytes, at offset 64:
#     10 entries x (offset u32 BE, length u32 BE), absolute
#     offsets from the start of the byte string. The first
#     payload starts at offset 144; entries are contiguous
#     and in order.
#   Section payloads: each section struct encoded with the
#     generic value codec below.
#
# Value codec (tags, big-endian):
#   0x00 nil
#   0x01 boolean (1 byte: 0/1)
#   0x02 integer, 8-byte signed big-endian (D2)
#   0x03 string: u32 BE length + UTF-8 bytes
#   0x04 keyword: u32 BE length + name bytes (no colon)
#   0x05 tuple: u32 BE count + elements
#   0x06 array: u32 BE count + elements
#   0x07 struct: u32 BE count + [key value] pairs,
#        keys sorted by their canonical encoding (R4)
#   0x08 double: u32 BE length + "%.17g" decimal bytes
#        (17 significant digits round-trip a double exactly)
#   0x09 table: same layout as 0x07, but decodes as a
#        mutable table (structs and tables are distinct
#        values in Janet and must round-trip distinctly)
#
# Translation notes (deviations from the original, each
# documented):
#  D1. BYTE FORMAT DEFINED HERE. The original defines no
#      byte layout at all: dump-world returns a struct and
#      restore-world's stages never read the bytes they
#      are given — stage 1 returns constant valid, stage 2
#      returns fixed offsets [0 100 500 ... 7000], stage 3
#      returns an EMPTY untrusted world. The Janet byte
#      format above (64-byte header + section table +
#      payloads) is the spec to implement against.
#  D2. encode-integer is FIXED-WIDTH 8-byte signed
#      big-endian. The original uses 4-byte two's
#      complement with a 1-byte form for zero, which wraps
#      values outside +/-2^31 and makes zero ambiguous in
#      length. The codec's integers round-trip exactly
#      over the full int/s64 range.
#  D3. normalize-string is ported AS WRITTEN (ascii
#      upcase) but, exactly as in the original, no encoder
#      calls it — it is dead code there too. It is kept as
#      a function and tested directly, not applied.
#  D4. no-timestamps is REAL. The original checks
#      (not timestamp), which fails for EVERY default world
#      because the metadata timestamp slot defaults to 0
#      and 0 is truthy in Common Lisp. The Janet version
#      accepts timestamp 0 as "no timestamp" and rejects
#      any nonzero timestamp. (Never called by dump-world
#      in the original either — a latent defect, noted.)
#  D5. no-host-addresses-allowed / canonical-no-padding
#      are real in the Janet sense: Janet data holds no
#      host addresses, so the check walks the value and
#      rejects anything that is not plain data; the
#      padding check verifies the header's 16 reserved
#      bytes are zero.
#  D6. DIGESTS ARE REAL SHA-256 (K6). The section-10
#      payload-digest is the hex SHA-256 of the S1..S9
#      payload bytes (the original's "DUMP-DIGEST-<gen>-
#      <count>" format string); the trailer-digest is the
#      hex SHA-256 of the canonical S10-without-
#      trailer-digest (the original's "TRAILER-<digest>"
#      format string); the header carries the raw 32-byte
#      SHA-256 of all ten payloads. verify-digest compares
#      real SHA-256.
#  D7. Section 3 is REAL. The original hardcodes
#      root-environment-id 0 and never sets the
#      environment count (stays 0). The Janet version
#      collects the :environment objects from the store
#      (sorted by oid) and sets the root id to the global
#      environment's oid when it is in the store, else 0.
#  D8. Section 5 continuations are REAL. The original
#      never collects them (count stays 0). The Janet
#      version collects :continuation objects from the
#      store; frames come from the machine, as written.
#  D9. Section 6 environment-id stays 0: the live lexical
#      environment has no object id, exactly as the
#      original leaves it — documented, not invented.
#  D10. RESTORE STAGES ARE REAL. Stage 1 reads the header
#       fields, stage 2 reads the section table and checks
#       contiguity and bounds, stage 3 decodes every
#       section payload into the untrusted representation,
#       stage 4 runs the original's four checks plus the
#       three digest checks, stage 5 builds the world.
#       The original's stage 1/2/3 are stubs and its
#       restore can NEVER succeed: its final validation
#       calls the original's generation-monotonicity,
#       which requires generation > 0, on a fresh
#       generation-0 world.
#  D11. Stage 5 also restores generation and the three
#       next-ids from the trailer. The original's stage 5
#       sets only the six registries, dropping generation
#       and counters.
#  D12. Final validation uses K114's real validators:
#       reachability is a BFS requiring EVERY stored object
#       to be reachable from the root set, not the
#       original's membership check. A world with
#       unreachable objects dumps fine but fails to
#       restore — restore is deliberately stricter.
#  D13. K21/K22 DIFFERENCES (same dump/restore family,
#       different reader — see the test for the proofs):
#       K115 has 10 sections (K21 has 9; the S10 trailer
#       is extra); K115's wire form is BYTES (K21's is a
#       struct value); K115's S3 is the environment graph
#       collected from the object store (K21's section 3 is
#       the world's :environment-chain as stored); K115's
#       S5/S6 carry the live machine state (K21's sections
#       5 and 6 are both the world's :machine-state); the
#       digests are over different encodings (raw section
#       bytes vs canonical strings) so the hex values
#       differ by construction. The round-trip property
#       agrees: restore(dump(w)) == w on the dumped fields.

(import ../memory/world-construction :as wc)
(import ../memory/world-serializer :as ser)
(import ../../janet/sha256-digest :as digest)

# --- small helpers ----------------------------------------------------------

(defn- int-like? [x]
  # Broader than K114's int-like? (which uses int?, a
  # 32-bit check): a whole-valued double up to 2^32-1 must
  # also count, since u32 fields hold it. math/floor
  # rejects int/s64, so that case is checked first.
  (or (= (type x) :core/s64)
      (and (number? x) (= x (math/floor x)))))

(defn- need [bytes pos n]
  # Bounds check for a read of n bytes at pos.
  (when (> (+ pos n) (length bytes))
    (error "decode: truncated input")))

(defn- u32-range-check [n what]
  (when (or (not (int-like? n)) (< n 0) (> n 4294967295))
    (error (string what ": value out of range 0..2^32-1"))))

# --- big-endian integer encoding --------------------------------------------

(defn encode-u32 [n]
  # 4-byte big-endian unsigned. Plain-int arithmetic only:
  # the divisors are powers of two, so every step is exact.
  (u32-range-check n "encode-u32")
  (let [buf @""]
    (each i (range 4)
      (buffer/push-byte
        buf (mod (math/floor (/ n (math/pow 2 (* 8 (- 3 i))))) 256)))
    (string buf)))

(defn decode-u32 [bytes pos]
  # -> [value new-pos]. Bounds-checked.
  (need bytes pos 4)
  (var acc 0)
  (each i (range 4)
    (set acc (+ (* acc 256) (get bytes (+ pos i)))))
  [acc (+ pos 4)])

(defn encode-i64 [v]
  # 8-byte big-endian signed two's complement (D2). Byte
  # extraction uses the K5 pattern: int/s64 bit ops, then
  # string/scan-number back to a plain int for push-byte.
  (when (not (int-like? v))
    (error "encode-i64: not an integer"))
  (let [s64 (int/s64 v)
        buf @""]
    (each i (range 8)
      (buffer/push-byte
        buf (scan-number
              (string (band (brshift s64 (int/s64 (* 8 (- 7 i))))
                            (int/s64 0xFF))))))
    (string buf)))

(defn decode-i64 [bytes pos]
  # -> [value new-pos]. Assembles as int/s64 (wraps mod 2^64,
  # so the sign comes out right), then converts back to a
  # plain int when the value survives the round trip.
  (need bytes pos 8)
  (var acc (int/s64 0))
  (each i (range 8)
    (set acc (bor (blshift acc (int/s64 8))
                  (int/s64 (get bytes (+ pos i))))))
  (let [n (scan-number (string acc))]
    # Only convert back to a plain int when the double is
    # exactly representable (within +/-2^53) and survives
    # the round trip; otherwise keep the int/s64.
    [(if (and (number? n)
              (> n -9007199254740992) (< n 9007199254740992)
              (= (int/s64 n) acc))
       n acc)
     (+ pos 8)]))

(defn hex->bytes [hex]
  # 64-char lowercase hex -> 32-byte raw string.
  (when (not= (length hex) 64)
    (error "hex->bytes: expected 64 hex characters"))
  (let [buf @""]
    (each i (range 0 64 2)
      (buffer/push-byte buf (scan-number (string/slice hex i (+ i 2)) 16)))
    (string buf)))

# --- value codec --------------------------------------------------------------

(def value-tags
  {:nil 0 :bool 1 :int 2 :string 3 :keyword 4
   :tuple 5 :array 6 :struct 7 :double 8 :table 9})

(defn- struct-without [s k]
  # Structs drop nil-valued keys, so the (struct ;(kvs s)
  # k nil) splice idiom does NOT remove k — the nil pair is
  # ignored and the earlier value survives. Filter it out.
  (let [pairs @[]]
    (eachp [kk vv] s
      (when (not= kk k)
        (array/push pairs kk)
        (array/push pairs vv)))
    (struct ;pairs)))

(defn encode-value [v]
  # Encode one value to bytes (returned as a string).
  (let [buf @""]
    (cond
      (nil? v)
      (buffer/push-byte buf 0)

      (boolean? v)
      (do (buffer/push-byte buf 1)
          (buffer/push-byte buf (if v 1 0)))

      (int-like? v)
      (do (buffer/push-byte buf 2)
          (buffer/push-string buf (encode-i64 v)))

      (number? v)
      (let [s (string/format "%.17g" v)]
        (buffer/push-byte buf 8)
        (buffer/push-string buf (encode-u32 (length s)))
        (buffer/push-string buf s))

      (string? v)
      (do (buffer/push-byte buf 3)
          (buffer/push-string buf (encode-u32 (length v)))
          (buffer/push-string buf v))

      (keyword? v)
      (let [s (string v)]
        (buffer/push-byte buf 4)
        (buffer/push-string buf (encode-u32 (length s)))
        (buffer/push-string buf s))

      (tuple? v)
      (do (buffer/push-byte buf 5)
          (buffer/push-string buf (encode-u32 (length v)))
          (each item v (buffer/push-string buf (encode-value item))))

      (array? v)
      (do (buffer/push-byte buf 6)
          (buffer/push-string buf (encode-u32 (length v)))
          (each item v (buffer/push-string buf (encode-value item))))

      (struct? v)
      (let [entries (sorted (map (fn [k] [(ser/canonical k) k]) (keys v)))]
        (buffer/push-byte buf 7)
        (buffer/push-string buf (encode-u32 (length entries)))
        (each [ck k] entries
          (buffer/push-string buf (encode-value k))
          (buffer/push-string buf (encode-value (get v k)))))

      (table? v)
      (let [entries (sorted (map (fn [k] [(ser/canonical k) k]) (keys v)))]
        (buffer/push-byte buf 9)
        (buffer/push-string buf (encode-u32 (length entries)))
        (each [ck k] entries
          (buffer/push-string buf (encode-value k))
          (buffer/push-string buf (encode-value (get v k)))))

      (error (string "encode-value: unsupported type " (type v))))
    (string buf)))

(defn decode-value [bytes pos]
  # -> [value new-pos]. Every read is bounds-checked.
  (need bytes pos 1)
  (let [tag (get bytes pos)
        p (+ pos 1)]
    (cond
      (= tag 0) [nil p]

      (= tag 1)
      (do (need bytes p 1)
          [(not= (get bytes p) 0) (+ p 1)])

      (= tag 2)
      (decode-i64 bytes p)

      (= tag 3)
      (let [[n p2] (decode-u32 bytes p)]
        (need bytes p2 n)
        [(string/slice bytes p2 (+ p2 n)) (+ p2 n)])

      (= tag 4)
      (let [[n p2] (decode-u32 bytes p)]
        (need bytes p2 n)
        [(keyword (string/slice bytes p2 (+ p2 n))) (+ p2 n)])

      (= tag 5)
      (let [[n p2] (decode-u32 bytes p)
            items @[]]
        (var pos2 p2)
        (each _ (range n)
          (let [[item np] (decode-value bytes pos2)]
            (array/push items item)
            (set pos2 np)))
        [(tuple ;items) pos2])

      (= tag 6)
      (let [[n p2] (decode-u32 bytes p)
            items @[]]
        (var pos2 p2)
        (each _ (range n)
          (let [[item np] (decode-value bytes pos2)]
            (array/push items item)
            (set pos2 np)))
        [(array ;items) pos2])

      (= tag 7)
      (let [[n p2] (decode-u32 bytes p)
            pairs @[]]
        (var pos2 p2)
        (each _ (range n)
          (let [[k np] (decode-value bytes pos2)
                [v np2] (decode-value bytes np)]
            (array/push pairs k)
            (array/push pairs v)
            (set pos2 np2)))
        [(struct ;pairs) pos2])

      (= tag 9)
      (let [[n p2] (decode-u32 bytes p)
            tbl @{}]
        (var pos2 p2)
        (each _ (range n)
          (let [[k np] (decode-value bytes pos2)
                [v np2] (decode-value bytes np)]
            (put tbl k v)
            (set pos2 np2)))
        [(table ;(kvs tbl)) pos2])

      (= tag 8)
      (let [[n p2] (decode-u32 bytes p)]
        (need bytes p2 n)
        [(scan-number (string/slice bytes p2 (+ p2 n))) (+ p2 n)])

      (error (string "decode-value: unknown tag " tag)))))

# --- Part 1: canonicalization rules (R1-R10) ---------------------------------

(def byte-order :big-endian)

(defn encode-integer [n]
  # R2: canonical integer encoding (D2: fixed 8-byte BE).
  (encode-i64 n))

(defn normalize-string [s]
  # R3: normalize textual values. As written, this is just
  # upcase for determinism (D3: no encoder calls it).
  (when (not (string? s))
    (error "normalize-string: not a string"))
  (string/ascii-upper s))

(defn canonical-map-entries [ht]
  # R4: map entries sorted by canonical serialized key.
  (when (not (or (struct? ht) (table? ht)))
    (error "canonical-map-entries: not a table"))
  (let [entries (sorted (map (fn [k] [(ser/canonical k) k]) (keys ht)))]
    (tuple ;(map (fn [[ck k]] [k (get ht k)]) entries))))

(defn canonical-object-order [world]
  # R5: object ids sorted ascending.
  (tuple ;(sorted (keys (world :object-store)))))

(defn no-host-addresses-allowed [value]
  # R6: no host memory addresses. Janet data holds none, so
  # the check walks the value and rejects anything that is
  # not plain data (D5).
  (cond
    (or (nil? value) (boolean? value) (int-like? value)
        (number? value) (string? value) (keyword? value)
        (symbol? value))
    true
    (or (tuple? value) (array? value))
    (all (fn [item] (no-host-addresses-allowed item)) value)
    (or (struct? value) (table? value))
    (all (fn [k] (and (no-host-addresses-allowed k)
                      (no-host-addresses-allowed (get value k))))
         (keys value))
    false))

(defn no-timestamps [metadata]
  # R7: no real timestamps (D4). Timestamp 0 means "no
  # timestamp"; any nonzero timestamp is rejected.
  (and (or (struct? metadata) (table? metadata))
       (= (get metadata :timestamp 0) 0)))

(defn canonical-no-padding [bytes]
  # R8: no uninitialized padding bytes. The only padding in
  # the format is the header's 16 reserved bytes — they
  # must be zero (D5).
  (when (or (not (string? bytes)) (< (length bytes) 64))
    (error "canonical-no-padding: dump too short for a header"))
  (var ok true)
  (each i (range 48 64)
    (when (not= (get bytes i) 0)
      (set ok false)))
  ok)

(defn validate-no-duplicate-ids [world]
  # R9: ObjectId uniqueness. Janet tables cannot hold a
  # duplicate key, so this verifies the store is a table
  # with integer keys and that the sorted id list has no
  # repeats.
  (let [store (world :object-store)
        ids (canonical-object-order world)]
    (and (or (struct? store) (table? store))
         (all int-like? (keys store))
         (= (length ids) (length (keys store))))))

(defn validate-all-references-exist [world]
  # R10: no dangling references (delegates to K114).
  (wc/validate-no-dangling-refs world))

# --- Part 2: the 10 dump sections ----------------------------------------------

(def dump-magic "SKCLSP")
(def dump-format-version "1.0.0")

(defn encode-section-1-symbols-packages [world]
  # Symbols + packages, sorted by canonical key (R4).
  {:magic dump-magic
   :format-version dump-format-version
   :endianness :big-endian
   :symbol-count (length (world :symbol-table))
   :symbols (canonical-map-entries (world :symbol-table))
   :package-count (length (world :package-table))
   :packages (canonical-map-entries (world :package-table))})

(defn encode-section-2-objects [world]
  # Object store, sorted by ObjectId (R5).
  (let [oids (canonical-object-order world)]
    {:object-count (length oids)
     :objects (tuple ;(map (fn [oid] [oid (wc/get-object world oid)]) oids))}))

(defn- env-objects-in-store [world]
  # [oid env] pairs for :environment objects, sorted by oid.
  (let [pairs @[]]
    (eachp [oid obj] (world :object-store)
      (when (= (get obj :kind) :environment)
        (array/push pairs [oid obj])))
    (tuple ;(sorted-by (fn [p] (first p)) pairs))))

(defn encode-section-3-environments [world]
  # Environment graph (D7: real, not the original's 0/0).
  (let [envs (env-objects-in-store world)]
    (var root-id 0)
    (each [oid env] envs
      (when (deep= env (world :global-environment))
        (set root-id oid)))
    {:root-environment-id root-id
     :environment-count (length envs)
     :environments envs}))

(defn encode-section-4-code [world]
  # Code registry, sorted by canonical key (R4).
  {:code-count (length (world :code-registry))
   :code-objects (canonical-map-entries (world :code-registry))})

(defn- continuation-objects-in-store [world]
  (let [pairs @[]]
    (eachp [oid obj] (world :object-store)
      (when (= (get obj :kind) :continuation)
        (array/push pairs [oid obj])))
    (tuple ;(sorted-by (fn [p] (first p)) pairs))))

(defn encode-section-5-continuations-frames [world machine]
  # Continuations from the store (D8: real), frames from the
  # machine, as written.
  (let [conts (continuation-objects-in-store world)
        frames (tuple ;(machine :frame-stack))]
    {:continuation-count (length conts)
     :frame-count (length frames)
     :continuations conts
     :frames frames}))

(defn encode-section-6-machine-state [machine]
  # pc, value stack, status, trap reason. The environment
  # id stays 0 (D9: the live env has no object id).
  {:program-counter (machine :program-counter)
   :value-stack-count (length (machine :value-stack))
   :value-stack (tuple ;(machine :value-stack))
   :environment-id 0
   :status (machine :status)
   :trap-reason (machine :trap-reason)})

(defn encode-section-7-journal [world]
  {:mutation-count (length (world :mutation-journal))
   :mutations (tuple ;(world :mutation-journal))})

(defn encode-section-8-capabilities [world]
  {:capability-count (length (world :capability-registry))
   :capabilities (canonical-map-entries (world :capability-registry))})

(defn encode-section-9-root-set [world]
  {:root-count (length (world :root-set))
   :root-set (tuple ;(world :root-set))})

(defn encode-section-10-trailer [world payload-digest trailer-digest]
  {:world-generation (world :generation)
   :next-object-id (world :next-object-id)
   :next-code-id (world :next-code-id)
   :next-mutation-id (world :next-mutation-id)
   :payload-digest payload-digest
   :trailer-digest trailer-digest
   :format-version dump-format-version})

# --- Part 3: dump ---------------------------------------------------------------

(def header-magic "LISP")
(def header-version 256) # 0x0100
(def header-endianness 0x1234)
(def header-size 64)
(def section-count 10)
(def section-table-size 80)
(def first-payload-offset 144)

(defn dump-world [world machine]
  # Serialize the complete world to canonical bytes
  # (Invariant I15: deterministic dump).
  (when (not (and (validate-no-duplicate-ids world)
                  (validate-all-references-exist world)))
    (error "World validation failed before dump"))
  (let [s1 (encode-section-1-symbols-packages world)
        s2 (encode-section-2-objects world)
        s3 (encode-section-3-environments world)
        s4 (encode-section-4-code world)
        s5 (encode-section-5-continuations-frames world machine)
        s6 (encode-section-6-machine-state machine)
        s7 (encode-section-7-journal world)
        s8 (encode-section-8-capabilities world)
        s9 (encode-section-9-root-set world)
        e1 (encode-value s1)
        e2 (encode-value s2)
        e3 (encode-value s3)
        e4 (encode-value s4)
        e5 (encode-value s5)
        e6 (encode-value s6)
        e7 (encode-value s7)
        e8 (encode-value s8)
        e9 (encode-value s9)
        # D6: real SHA-256 digests. The S1..S9 digest goes in
        # the trailer; the header digest covers all ten.
        digest-9 (digest/sha256 (string e1 e2 e3 e4 e5 e6 e7 e8 e9))
        s10-base (encode-section-10-trailer world digest-9 nil)
        trailer-digest (digest/sha256 (ser/canonical s10-base))
        s10 (encode-section-10-trailer world digest-9 trailer-digest)
        e10 (encode-value s10)
        payloads [e1 e2 e3 e4 e5 e6 e7 e8 e9 e10]
        payload (string ;payloads)
        header-digest (hex->bytes (digest/sha256 payload))
        header (string header-magic
                       (encode-u32 header-version)
                       (encode-u32 header-endianness)
                       header-digest
                       (encode-u32 section-count)
                       (string (buffer/new-filled 16 0)))
        table-buf @""]
    (var offset first-payload-offset)
    (each payload-bytes payloads
      (buffer/push-string table-buf (encode-u32 offset))
      (buffer/push-string table-buf (encode-u32 (length payload-bytes)))
      (set offset (+ offset (length payload-bytes))))
    (string header (string table-buf) payload)))

# --- Part 4: defensive restore (5 stages) ----------------------------------------

(defn restore-stage-1-parse-header [bytes]
  # Stage 1: verify magic and format version — REALLY reads
  # the header (D10), unlike the original's constant valid.
  (if (or (not (string? bytes)) (< (length bytes) first-payload-offset))
    {:valid false :error "dump too short" :magic "" :format-version ""}
    (let [magic (string/slice bytes 0 4)
          [version _] (decode-u32 bytes 4)
          [endianness _] (decode-u32 bytes 8)
          digest-bytes (string/slice bytes 12 44)
          [count _] (decode-u32 bytes 44)]
      (cond
        (not= magic header-magic)
        {:valid false :error "invalid magic" :magic magic :format-version ""}
        (not= version header-version)
        {:valid false :error "unsupported version" :magic magic :format-version version}
        (not= endianness header-endianness)
        {:valid false :error "unsupported endianness" :magic magic :format-version version}
        (not= count section-count)
        {:valid false :error "wrong section count" :magic magic :format-version version}
        {:valid true :error "" :magic magic :format-version version
         :endianness endianness :payload-digest digest-bytes
         :section-count count}))))

(defn restore-stage-2-section-boundaries [bytes]
  # Stage 2: locate all 10 section boundaries from the
  # table — REALLY reads them (D10), unlike the original's
  # fixed offsets. Boundaries must be contiguous, in order,
  # in bounds, and end exactly at the end of the dump.
  (let [total (length bytes)
        entries @[]]
    (var offset first-payload-offset)
    (var ok true)
    (var err "")
    (each i (range section-count)
      (let [pos (+ header-size (* i 8))
            [off _] (decode-u32 bytes pos)
            [len _] (decode-u32 bytes (+ pos 4))]
        (cond
          (not= off offset)
          (do (set ok false)
              (set err "section boundaries not contiguous"))
          (> (+ off len) total)
          (do (set ok false)
              (set err "section boundary out of range"))
          (do (array/push entries [off len])
              (set offset (+ off len))))))
    (when (and ok (not= offset total))
      (set ok false)
      (set err "trailing bytes after last section"))
    {:valid ok :error err :section-offsets (tuple ;entries)}))

(defn restore-stage-3-parse-intermediate [bytes offsets]
  # Stage 3: parse all sections into the intermediate
  # untrusted representation (no validation here).
  (let [sections @[]]
    (each [off len] offsets
      (let [[value end-pos] (decode-value bytes off)]
        (when (not (or (struct? value) (table? value)))
          (error "stage 3: section is not a struct"))
        (when (not= end-pos (+ off len))
          (error "stage 3: section payload has trailing bytes"))
        (array/push sections value)))
    (let [[s1 s2 s3 s4 s5 s6 s7 s8 s9 s10] sections]
      {:symbols (get s1 :symbols)
       :packages (get s1 :packages)
       :objects (get s2 :objects)
       :code-objs (get s4 :code-objects)
       :mutations (get s7 :mutations)
       :root-set (get s9 :root-set)
       :machine s6
       :environments (get s3 :environments)
       :frames (get s5 :frames)
       :continuations (get s5 :continuations)
       :trailer s10
       :generation (get s10 :world-generation)
       :next-object-id (get s10 :next-object-id)
       :next-code-id (get s10 :next-code-id)
       :next-mutation-id (get s10 :next-mutation-id)
       :sections sections})))

(defn- object-id-set [objects]
  # objects is a list of [oid obj] pairs -> set table.
  (let [s @{}]
    (each [oid _] objects (put s oid true))
    s))

(defn restore-stage-4-validate [intermediate header bytes offsets]
  # Stage 4: exhaustive validation of the intermediate
  # structure — the original's four checks, real, plus the
  # three digest checks (D6, D10). Returns [true] or
  # [false message], mirroring the original's shape. The
  # verdict var carries the first failure out (Janet has no
  # early return from a function body).
  (let [objects (intermediate :objects)
        ids (object-id-set objects)]
    (var verdict [true])
    # Check 1: no duplicate object ids.
    (when (not= (length objects) (length (keys ids)))
      (set verdict [false "duplicate object ID"]))
    # Check 2: no dangling references in cons cells.
    (when (first verdict)
      (each [oid obj] objects
        (when (= (get obj :kind) :cons)
          (each v [(get obj :car) (get obj :cdr)]
            (when (and (int-like? v) (nil? (get ids v)))
              (set verdict [false (string "dangling reference in "
                                          (if (= v (get obj :car)) "CAR" "CDR"))]))))))
    # Check 3: no invalid opcodes in code objects.
    (when (first verdict)
      (each [id code-obj] (intermediate :code-objs)
        (when (= (get code-obj :kind) :code-object)
          (each instr (get code-obj :instructions)
            (when (not (wc/instruction-opcode? (get instr :opcode)))
              (set verdict [false "invalid opcode"]))))))
    # Check 4: root set points to existing objects.
    (when (first verdict)
      (each root-id (intermediate :root-set)
        (when (nil? (get ids root-id))
          (set verdict [false "dangling root object"]))))
    # Digest checks (D6): S1..S9 digest vs the trailer,
    # trailer digest vs the canonical trailer, header
    # digest vs the full payload.
    (when (first verdict)
      (let [payload-9 (string ;(map (fn [[off len]]
                                      (string/slice bytes off (+ off len)))
                                    (slice offsets 0 9)))
            payload-all (string ;(map (fn [[off len]]
                                        (string/slice bytes off (+ off len)))
                                      offsets))
            trailer (intermediate :trailer)]
        (cond
          (not= (digest/sha256 payload-9) (get trailer :payload-digest))
          (set verdict [false "payload digest mismatch"])
          (not= (digest/sha256 (ser/canonical
                                 (struct-without trailer :trailer-digest)))
                (get trailer :trailer-digest))
          (set verdict [false "trailer digest mismatch"])
          (not= (hex->bytes (digest/sha256 payload-all))
                (get header :payload-digest))
          (set verdict [false "header digest mismatch"]))))
    verdict))

(defn restore-stage-5-construct [intermediate]
  # Stage 5: build the trusted world from the validated
  # intermediate (D11: generation and counters restored too).
  (let [world (wc/make-world)
        to-table (fn [pairs]
                   (let [t @{}]
                     (each [k v] pairs (put t k v))
                     t))]
    (put world :symbol-table (to-table (intermediate :symbols)))
    (put world :package-table (to-table (intermediate :packages)))
    (put world :object-store (to-table (intermediate :objects)))
    (put world :code-registry (to-table (intermediate :code-objs)))
    (put world :mutation-journal (array ;(intermediate :mutations)))
    (put world :root-set (array ;(intermediate :root-set)))
    (put world :capability-registry
         (to-table (get (get (intermediate :sections) 7) :capabilities)))
    (put world :generation (intermediate :generation))
    (put world :next-object-id (intermediate :next-object-id))
    (put world :next-code-id (intermediate :next-code-id))
    (put world :next-mutation-id (intermediate :next-mutation-id))
    world))

(defn restore-world [bytes]
  # Restore a world from dump bytes through the 5-stage
  # defensive validation (Invariants I13-I16). Returns
  # [true world] or [false message], mirroring the original.
  (let [stage-1 (restore-stage-1-parse-header bytes)]
    (if (not (stage-1 :valid))
      [false (stage-1 :error)]
      (let [stage-2 (restore-stage-2-section-boundaries bytes)]
        (if (not (stage-2 :valid))
          [false (stage-2 :error)]
          (try
            (let [intermediate (restore-stage-3-parse-intermediate
                                 bytes (stage-2 :section-offsets))
                  validation (restore-stage-4-validate
                               intermediate stage-1 bytes
                               (stage-2 :section-offsets))]
              (if (not (first validation))
                [false (get validation 1)]
                (let [world (restore-stage-5-construct intermediate)]
                  (if (and (wc/validate-no-dangling-refs world)
                           (wc/validate-root-reachability world)
                           (wc/validate-generation-monotonicity world))
                    [true world]
                    [false "restored world failed final validation"]))))
            ([e] [false (string e)])))))))

# --- Part 5: digest verification (T17) ------------------------------------------

(defn verify-digest [payload expected-digest]
  # Real SHA-256 (D6), not the original's format string.
  (when (not (string? expected-digest))
    (error "verify-digest: expected-digest must be a string"))
  (= (digest/sha256 payload) expected-digest))

# --- Part 6: round-trip evidence (T12, T14-T17) ----------------------------------

(defn evidence-t12-dump-determinism [dump1 dump2 world1 world2]
  # T12: identical canonical worlds produce identical dumps.
  (if (= (ser/canonical world1) (ser/canonical world2))
    (= dump1 dump2)
    true))

(defn evidence-t14-structural-round-trip [world machine]
  # T14: dump then restore preserves canonical structure.
  # The restored world is dumped again with the SAME machine
  # (the machine state in S5/S6 is informational — restore
  # returns a world, not a machine, exactly as the original
  # does) and the two byte strings must be identical.
  (let [dump1 (dump-world world machine)
        [ok restored] (restore-world dump1)]
    (if (not ok)
      false
      (= dump1 (dump-world restored machine)))))

(defn evidence-t15-observational-equivalence [world machine]
  # T15: restored world produces the same observable
  # behavior — same world structure = same behavior.
  (evidence-t14-structural-round-trip world machine))

(defn evidence-t16-injection [dump1 dump2 world1 world2]
  # T16: distinct canonical worlds have distinct dumps.
  (if (not= (ser/canonical world1) (ser/canonical world2))
    (not= dump1 dump2)
    true))

(defn evidence-t17-digest-verification [payload digest]
  # T17: a verified digest corresponds to the exact payload.
  (verify-digest payload digest))
