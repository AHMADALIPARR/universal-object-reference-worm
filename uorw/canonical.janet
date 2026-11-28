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
# Each record must carry a content address AND enough
# information to resolve or reconstruct the object it
# commits to. The computational replay
# (uorw/replay.janet) consumes exactly these fields; it
# does not re-read source files independently.
#
# Mapping from the object-type commitment to the record
# kinds that carry it:
#   Lisp expression (canonical AST + environment)
#     -> :oracle with :method "lisp-eval": :form is the
#        source text, :ast the canonical AST string,
#        :result the evaluation output, :environment
#        the fresh-machine environment summary.
#   JIT instruction (opcode, operands, compiler identity)
#     -> :wasm: :compiler carries the compiler identity
#        (module path + sha256); :module-hex carries the
#        compiled instruction bytes; :abi names the ABI.
#        There is no separate JIT stage in this runtime,
#        so no new kind is invented for it.
#   WASM module (binary, ABI, memory layout)
#     -> :wasm: :module-hex is the binary, :abi the ABI,
#        :memory-layout the offsets and page size.
#   Tensor (shape, dtype, actual data)
#     -> :graph: the tensor arrays are the actual data,
#        :tensor-shapes the shapes, :tensor-dtype the
#        dtypes. :search records carry the derived
#        scalar results, not tensors.
#   OWL node (identifier, properties, dependencies)
#     -> :graph: :owl-ref/:owl-sha256 identify the
#        ontology, :triples/:candidates count it,
#        :candidate-ids the node identifiers; the
#        dependency graph is :adjacency.
#   Lean theorem (statement, proof reference, dependencies)
#     -> :theorem: :name/:type are the statement,
#        :proof-reference the recorded proof term,
#        :dependencies the declarations it rests on,
#        :file/:line/:file-sha256 its content address.
#   State mutation (previous state, operation, resulting state)
#     -> :checkpoint: :head/:objects are the state
#        before the checkpoint, :operation the run,
#        :state-digest the resulting state digest,
#        :prev-run the previous run's checkpoint.
#   Oracle receipt (inputs, method, result, verification scope)
#     -> :oracle: :proposition/:proof-term are the
#        inputs, :method the method, :verdict the
#        result, :scope the verification scope, and
#        :receipt-hash the sealed receipt.

(def payload-schemas
  {:genesis [:chain :version :record-types]
   :artifact [:ref :oid :bytes]
   :theorem [:name :type :file :line :file-sha256 :dependencies :proof-reference]
   :lemma [:name :type :dependencies]
   :embedding [:model :dim :tensor-hash :shape]
   :search [:candidate :epoch :seed-index :objective :oracle-state
            :seed :epochs :candidate-set-digest :mode :best-score :survivors]
   :oracle [:proposition :proof-term :verdict :receipt-hash :method :scope]
   :graph [:owl-sha256 :owl-ref :triples :candidates :candidate-ids
           :adjacency :fitness :recomputed-f :score-residual
           :seed-matrix :seed-table :tensor-shapes :tensor-dtype]
   :wasm [:module-sha256 :bytes :abi :memory-layout :compiler
          :module-hex :invocation-vectors :expected-outputs]
   :checkpoint [:head :objects :chain-id :prev-run :state-digest :operation]
   :rejection [:candidate :reason :counterexample]})

# --- lexlean invariant-lattice mapping extension (opt-in) ---
# The extracted LEXLEAN SYMBOLIC INVARIANT LATTICE rows
# (audit/lexlean-invariants.md, 60 rows) need fields the
# base schemas do not carry: the source revision, the
# manifest kind-status, the assumptions, and the
# unresolved obligations. Extra keys are already
# permitted by validate-payload (it checks required
# presence only, never rejects extras) and already
# serialize into the canonical digest, so no new kind,
# no new opcode, and no serialization change is needed.
# What this extension adds is the enforced contract:
# a payload that opts in with :mapping
# "lexlean-invariant-lattice" MUST carry every key in
# lexlean-mapping-keys, and :kind-status must be one of
# the six manifest labels. Payloads without :mapping
# are unaffected: every existing record and every
# existing append path validates exactly as before.
# The validator enforces presence and vocabulary only.
# It cannot verify that a claim is truly kernel-verified;
# the anti-promotion rule lives in the mapping document
# (audit/lexlean-uorw-mapping.md): only a manifest kind
# (e) row may carry "e-kernel-verified". A tested or
# declared proposition recorded as "e-kernel-verified"
# is a producer error the validator cannot detect, so
# producers must check the manifest row, not the
# validator output.
# :invariant-id is one manifest row id ("R-08") or an
# array of row ids when one record carries several rows
# (one :artifact per reference file carries R-01..R-04).
# :assumptions and :obligations are arrays of strings;
# :obligations may be empty ([]) when no unresolved
# obligation is known. :source-revision is the pinned
# commit hash, or "50bd20f+untracked" for Ahmad's
# working-tree reference files. Alloy model-checking
# scope bounds ride in the existing :oracle :scope as
# "alloy: <exact bounds>"; no Alloy rows exist in the
# extraction, so no :scope-bounds key is added.
# :verdict NEVER carries the manifest kind: it stays in
# the existing oracle vocabulary (:source-indexed,
# :unresolved, ...). The manifest kind lives only in
# :kind-status, so the two vocabularies cannot be
# confused into a promotion.

(def lexlean-mapping "lexlean-invariant-lattice")

(def lexlean-mapping-keys
  [:invariant-id :kind-status :source-repo :source-revision
   :assumptions :obligations])

(def lexlean-kind-statuses
  ["a-implemented" "b-documented-claim" "c-proposed-milestone"
   "d-measured-result" "e-kernel-verified" "undetermined"])

(defn validate-lexlean-payload [kind payload]
  # Enforces the lexlean mapping contract for opted-in
  # payloads only. Returns true. Errors on a missing key,
  # a kind-status outside the manifest vocabulary, a
  # non-string :invariant-id element, or a non-array
  # :assumptions/:obligations. Any kind may opt in.
  (when (= (get payload :mapping) lexlean-mapping)
    (each k lexlean-mapping-keys
      (when (nil? (get payload k))
        (error (string "lexlean payload for " kind
                       " is missing required key: " k))))
    (when (nil? (index-of (get payload :kind-status) lexlean-kind-statuses))
      (error (string "lexlean payload for " kind
                     " has kind-status outside the manifest vocabulary: "
                     (get payload :kind-status))))
    (let [iid (get payload :invariant-id)]
      (when (not (or (string? iid)
                     (and (indexed? iid)
                          (all string? iid))))
        (error (string "lexlean payload for " kind
                       " :invariant-id must be a string or an array of strings"))))
    (each k [:assumptions :obligations]
      (when (not (indexed? (get payload k)))
        (error (string "lexlean payload for " kind
                       " :" k " must be an array of strings")))))
  true)

(defn validate-payload [kind payload]
  # kind is a keyword (:search, :oracle, ...). Errors when
  # a required key is missing or nil. Returns true.
  # Conditional: an :oracle record with :method
  # "lisp-eval" must also carry the Lisp commitment
  # (:form :ast :result :environment).
  (let [req (get payload-schemas kind)]
    (when (nil? req)
      (error (string "unknown payload kind: " kind)))
    (each k req
      (when (nil? (get payload k))
        (error (string "payload for " kind " is missing required key: " k))))
    (when (and (= kind :oracle) (= (get payload :method) "lisp-eval"))
      (each k [:form :ast :result :environment]
        (when (nil? (get payload k))
          (error (string "lisp-eval oracle payload is missing required key: " k)))))
    (validate-lexlean-payload kind payload)
    true))
