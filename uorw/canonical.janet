# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# canonical.janet -- canonical payload serialization for UORW v1.
#
# The canonical form is the byte-level identity of a record
# payload. Two payload tables with the same entries produce
# the same bytes, regardless of insertion order; any change
# to a key or a value changes the bytes. Timestamps are NOT
# part of the payload (they are recorded separately from
# artifact identity), so importing the same artifact twice
# does not change its content address.
#
# Canonical form (deterministic, explicit endianness):
#   A table is serialized as its entries sorted by key
#   (keys normalized to their string form), each entry as:
#     u32be key-length || key UTF-8 bytes
#     || u32be value-length || value bytes
#   Values encode by type:
#     nil      -> zero-length value
#     boolean  -> 1 byte (0 or 1)
#     integer  -> i64be (8 bytes, two's complement)
#                (a double that is integral, or an int/s64)
#     double   -> IEEE-754 f64be (8 bytes)
#                (finite normal doubles only; subnormal,
#                infinite, and NaN doubles are rejected)
#     string   -> UTF-8 bytes
#     keyword  -> its name string as UTF-8 bytes
#     buffer   -> raw bytes
#     table/struct -> recursively canonicalized bytes
#     tuple/array  -> u32be element-count, then per element:
#                     u32be element-byte-length || element bytes
#                     (each element encoded as a value)
#   A keyword key and a string key with the same text
#   normalize to the same key; payloads use keyword keys.
#   A nil-valued table key is ABSENT: Janet drops nil
#   values from tables/structs at construction, so
#   {:a 1 :b nil} is {:a 1} and the two canonicalize
#   identically (nil = absent for keys). A nil inside a
#   tuple/array IS serialized, as a zero-length element
#   (arrays hold nil), so [1 nil] differs from [1].
#   Producers should omit optional keys when absent;
#   the search payload's :tensor-hash/:corpus-hash are
#   simply absent when there is no tensor or corpus.
#
# The payload digest is SHA-256 over these bytes, via the
# repo's native worm_sha256 module (FIPS 180-4, zero
# external libraries). Nothing here is a stub: every
# byte is computed from the payload.

(import ../worm/worm_sha256 :as crypto)

(def hex-digits "0123456789abcdef")

(defn- plain-num [x]
  # buffer/push-byte wants a plain number, not int/s64
  # (bitwise ops return int/s64). Convert via string.
  (if (= (type x) :number) x (scan-number (string x))))

(defn- push-u32be [buf n]
  # n is a non-negative integer < 2^32.
  (let [v (int/s64 n)]
    (for i 0 4
      (buffer/push-byte buf (plain-num (band (brshift v (* (- 3 i) 8)) 255)))))
  buf)

(defn- push-i64be [buf n]
  # n is an integer (integral double or int/s64),
  # two's complement big-endian.
  (let [v (if (= (type n) :core/s64) n (int/s64 n))]
    (for i 0 8
      (buffer/push-byte buf (plain-num (band (brshift v (* (- 7 i) 8)) 255)))))
  buf)

(defn- f64-bits [x]
  # The IEEE 754 binary64 bits of a double, as int/s64.
  # Exact for normal numbers: scaling by powers of two is
  # exact, and the mantissa integer is < 2^52, exactly
  # representable. Zero and negatives are handled.
  # Subnormal, infinite, and NaN doubles are rejected
  # (they have no stable place in a canonical payload).
  (when (or (= x math/inf) (= x (- math/inf)) (not= x x))
    (error "cannot canonicalize non-finite double"))
  (when (and (not= x 0.0) (< (math/abs x) 2.2250738585072014e-308))
    (error "cannot canonicalize subnormal double"))
  (cond (= x 0.0) (int/s64 0)
        (< x 0.0) (bor (f64-bits (- x)) (blshift (int/s64 1) 63))
        (do (var v x)
            (var e 0)
            (while (>= v 2.0) (set v (/ v 2.0)) (++ e))
            (while (< v 1.0) (set v (* v 2.0)) (-- e))
            (let [m (math/floor (+ (* (- v 1.0) 4503599627370496.0) 0.5))]
              (bor (blshift (int/s64 (+ e 1023)) 52) (int/s64 m))))))

(defn- push-f64be [buf x]
  (let [bits (f64-bits x)]
    (for i 0 8
      (buffer/push-byte buf (plain-num (band (brshift bits (* (- 7 i) 8)) 255)))))
  buf)

(defn- hex-char [n]
  (string/slice hex-digits n (+ n 1)))

(defn bytes->hex [buf]
  # A buffer of raw bytes -> lowercase hex string.
  (let [out @[]]
    (each b buf
      (array/push out (hex-char (math/floor (/ b 16))))
      (array/push out (hex-char (mod b 16))))
    (string/join out "")))

(defn- hex-val [ch]
  # One hex character -> its value 0-15. Errors on anything else.
  (let [i (string/find ch hex-digits)]
    (when (nil? i) (error (string "invalid hex character: " ch)))
    i))

(defn hex->bytes [hex]
  # A lowercase (or uppercase) hex string -> a buffer of raw bytes.
  (let [h (string/ascii-lower hex)]
    (when (not= (mod (length h) 2) 0)
      (error "hex string must have even length"))
    (let [out (buffer/new (/ (length h) 2))]
      (for i 0 (/ (length h) 2)
        (let [hi (hex-val (string/slice h (* i 2) (+ (* i 2) 1)))
              lo (hex-val (string/slice h (+ (* i 2) 1) (+ (* i 2) 2)))]
          (buffer/push-byte out (+ (* hi 16) lo))))
      out)))

# Forward declaration: canonical-bytes, value-bytes, and
# canonical-seq are mutually recursive. (This Janet has no
# `declare`; use a var + set, per the K1 lesson.)
(var canonical-bytes nil)
(var canonical-seq nil)

(defn- value-bytes [v]
  # The canonical bytes of a single value (no length prefix).
  (let [out (buffer/new 16)]
    (case (type v)
      :nil out
      :boolean (do (buffer/push-byte out (if v 1 0)) out)
      :number (do (if (int? v) (push-i64be out v) (push-f64be out v)) out)
      :core/s64 (do (push-i64be out v) out)
      :string (do (buffer/push out v) out)
      :keyword (do (buffer/push out (keyword v)) out)
      :buffer (do (buffer/push out v) out)
      :struct (do (buffer/push out (canonical-bytes v)) out)
      :table (do (buffer/push out (canonical-bytes v)) out)
      :tuple (do (buffer/push out (canonical-seq v)) out)
      :array (do (buffer/push out (canonical-seq v)) out)
      (error (string "cannot canonicalize value of type " (type v))))))

(set canonical-seq
  (fn [xs]
  # u32be element-count, then per element: u32be length || bytes.
  (let [out (buffer/new 16)]
    (push-u32be out (length xs))
    (each x xs
      (let [b (value-bytes x)]
        (push-u32be out (length b))
        (buffer/push out b)))
    out)))

(set canonical-bytes
  (fn [record-table]
  # The canonical bytes of a payload table. Keys sorted
  # alphabetically by their string form; each entry is
  # u32be key-length || key bytes || u32be value-length
  # || value bytes. Deterministic: the same entries in
  # any insertion order produce identical bytes.
  (let [out (buffer/new 64)
        ents (sorted (pairs record-table)
                     (fn [a b] (< (string (get a 0)) (string (get b 0)))))]
    (each [k v] ents
      (let [ks (string k)
            vb (value-bytes v)]
        (push-u32be out (length ks))
        (buffer/push out ks)
        (push-u32be out (length vb))
        (buffer/push out vb)))
    out)))

(defn payload-digest [payload-table]
  # P_i = SHA-256 over the canonical payload bytes, as a
  # 64-char lowercase hex string.
  (crypto/sha256 (canonical-bytes payload-table)))

# --- payload schemas: required keys per opcode ---
# Optional keys (e.g. :tensor-hash and :corpus-hash on
# :search) are NOT listed here; they are simply absent
# from the payload when there is no tensor or corpus
# (Janet drops nil-valued keys, so omitting them is the
# stable form). A missing required key is an error.

(def payload-schemas
  {:genesis [:chain :version :record-types]
   :artifact [:ref :oid :bytes]
   :theorem [:name :type :file :line :file-sha256]
   :lemma [:name :type :dependencies]
   :embedding [:model :dim :tensor-hash :shape]
   :search [:candidate :epoch :seed-index :objective :oracle-state]
   :oracle [:proposition :proof-term :verdict :receipt-hash]
   :graph [:owl-sha256 :triples :candidates]
   :wasm [:module-sha256 :bytes :abi]
   :checkpoint [:head :objects]
   :rejection [:candidate :reason :counterexample]})

(defn validate-payload [kind payload]
  # kind is a keyword (:search, :oracle, ...). Errors when
  # a required key is missing or nil. Returns true.
  (let [req (get payload-schemas kind)]
    (when (nil? req)
      (error (string "unknown payload kind: " kind)))
    (each k req
      (when (nil? (get payload k))
        (error (string "payload for " kind " is missing required key: " k))))
    true))
