# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# ledger.janet -- UORW v1 append-only ledger.
#
# Layout:
#   <dir>/chain.bin          one JDN record per line
#   <dir>/objects/           reserved for artifact payloads
#   <dir>/checkpoints/       <head-hex>.jdn checkpoint files
#
# The ledger is append-only: init-ledger refuses to
# overwrite an existing chain.bin, and records are only
# ever appended. A new genesis means a new ledger
# directory; patching a chain in place would break
# cryptographic continuity.
#
# JDN record format (one S-expression per line, in the
# existing repo JDN style):
#   {:version 1 :sequence N :kind "search"
#    :prev-hash "..." :payload-hash "..."
#    :entry-hash "..." :payload {...}}

(import ./uorw :as u)
(import ./canonical :as can)

(defn- chain-path [dir] (string dir "/chain.bin"))
(defn- objects-dir [dir] (string dir "/objects"))
(defn- checkpoints-dir [dir] (string dir "/checkpoints"))

(defn- mkdir-p [path]
  # Create a directory if it does not already exist.
  (when (nil? (os/stat path))
    (os/mkdir path)))

(defn value->jdn [v]
  # Serialize one value to JDN text. Doubles are the
  # critical case: Janet's %q prints only 15 significant
  # digits, which does NOT round-trip every double
  # (0.9484129583333292 prints as 0.948412958333329 and
  # parses back to a different double, breaking the
  # payload-hash on replay). %.17g round-trips every
  # IEEE-754 double exactly. A double that formats as a
  # bare integer (12.0 -> "12") gets ".0" appended so it
  # parses back as a double, not an int.
  (cond
    (nil? v) "nil"
    (boolean? v) (if v "true" "false")
    (keyword? v) (string/format "%q" v)
    (string? v) (string/format "%q" v)
    (int? v) (string v)
    (number? v)
    (let [s (string/format "%.17g" v)]
      (if (and (not (string/find "." s)) (not (string/find "e" s)) (not (string/find "E" s)))
        (string s ".0")
        s))
    (dictionary? v)
    (string "{" (string/join (map (fn [[k val]] (string (value->jdn k) " " (value->jdn val))) (pairs v)) " ") "}")
    (indexed? v)
    (string "[" (string/join (map value->jdn v) " ") "]")
    (string/format "%q" v)))

(defn- write-record-line [out record]
  (file/write out (string (value->jdn record) "\n")))

(defn init-ledger [dir]
  # Create dir, dir/objects/, dir/checkpoints/, and write
  # the genesis record to dir/chain.bin. Refuses to
  # overwrite an existing chain.bin, and refuses to
  # re-initialize a directory that already exists and is
  # non-empty but has no chain.bin: that state means the
  # chain was deleted or moved, and silently rebuilding
  # it would destroy the append-only history. Returns
  # the genesis record.
  (let [cp (chain-path dir)]
    (when (os/stat cp)
      (error (string "chain already exists, refusing to overwrite: " cp)))
    (let [[ok names] (protect (os/dir dir))]
      (when (and ok (> (length names) 0))
        (error (string "directory exists and is non-empty but has no chain.bin; refusing to rebuild a possibly deleted ledger: " dir))))
    (mkdir-p dir)
    (mkdir-p (objects-dir dir))
    (mkdir-p (checkpoints-dir dir))
    (let [gen (u/genesis-record)
          out (file/open cp :wb)]
      (when (nil? out)
        (error (string "cannot open chain for writing: " cp)))
      (write-record-line out gen)
      (file/flush out)
      (file/close out)
      gen)))

(defn read-chain [dir]
  # The list of records in sequence order.
  (let [raw (string/trim (slurp (chain-path dir)))
        lines (if (= raw "") @[] (string/split "\n" raw))]
    (map parse lines)))

(defn verify-chain [dir]
  # Checks: sequences are 0..N-1 in order with no
  # duplicates, every prev-hash links to the previous
  # entry-hash, every record's hashes recompute.
  # Returns {:objects N :head <hex> :verified bool
  # :failures [{:sequence N :reason "..."} ...]}.
  # Any failure lists the sequence and the reason.
  (let [chain (read-chain dir)
        cid (u/chain-id)
        failures @[]
        expected-seq 0
        expected-prev u/zero-hash]
    (var sq expected-seq)
    (var prev expected-prev)
    (each rec chain
      (let [s (get rec :sequence)]
        (when (not= s sq)
          (array/push failures {:sequence s :reason "sequence out of order or duplicate"}))
        (when (not= (get rec :prev-hash) prev)
          (array/push failures {:sequence s :reason "prev-hash does not link to previous entry-hash"}))
        (when (not (u/verify-record rec cid))
          (array/push failures {:sequence s :reason "record hash mismatch"}))
        (set prev (get rec :entry-hash))
        (++ sq)))
    {:objects (length chain)
     :head (if (> (length chain) 0) (get (last chain) :entry-hash) u/zero-hash)
     :verified (= (length failures) 0)
     :failures (tuple ;failures)}))

(defn append-record [dir kind payload-table]
  # Append-only: read the head, build the next record
  # (sequence = head+1, prev = head entry-hash), append
  # it to chain.bin, return the record. The chain is
  # verified green BEFORE appending, and the continuity
  # check (prev == current tip hash, sequence == tip+1)
  # is asserted explicitly. The payload is validated
  # against the schema for kind by make-record; a missing
  # required key is an error and nothing is appended.
  # There is no truncation, rewrite, or delete path for
  # chain.bin anywhere in this module.
  (let [v (verify-chain dir)]
    (when (not (get v :verified))
      (error (string "cannot append: chain verification failed: "
                     (get (get v :failures 0) :reason))))
    (let [chain (read-chain dir)
          head-rec (if (> (length chain) 0) (last chain) nil)
          sq (if head-rec (+ (get head-rec :sequence) 1) 0)
          prev (if head-rec (get head-rec :entry-hash) nil)]
      (when head-rec
        (when (not= prev (get v :head))
          (error "continuity failure: prev does not equal the verified chain tip"))
        (when (not= sq (length chain))
          (error "continuity failure: sequence is not tip+1")))
      (let [rec (u/make-record sq kind prev payload-table)
            out (file/open (chain-path dir) :ab)]
        (when (nil? out)
          (error (string "cannot open chain for appending: " (chain-path dir))))
        (write-record-line out rec)
        (file/flush out)
        (file/close out)
        rec))))

(defn- kind-name-str [kind]
  # The record kind as a name string, accepting a
  # numeric opcode, a keyword, or the name itself.
  (cond (keyword? kind) (string kind)
        (int? kind) (u/kind-name kind)
        (string? kind) kind
        (error (string "bad kind: " kind))))

(defn record-present? [dir kind payload-table]
  # True when the chain already holds a record with this
  # kind and the same payload hash. The payload hash is
  # the content identity: two records with the same
  # (kind, payload-hash) are the same computation.
  (let [ph (can/payload-digest payload-table)
        kname (kind-name-str kind)
        chain (read-chain dir)]
    (some (fn [rec]
            (and (= (get rec :kind) kname)
                 (= (get rec :payload-hash) ph)))
          chain)))

(defn append-record-if-new [dir kind payload-table]
  # Append-only deduplication: append the record only
  # when no record with the same (kind, payload-hash) is
  # already in the chain. Returns {:appended bool
  # :record <record or the existing record>}. A repeat
  # run appends nothing and reports it, so the head is
  # unchanged.
  (if (record-present? dir kind payload-table)
    {:appended false :record nil}
    {:appended true :record (append-record dir kind payload-table)}))

(defn head [dir]
  # The last record, or nil for an empty chain.
  (let [chain (read-chain dir)]
    (if (> (length chain) 0) (last chain) nil)))

(defn trace [dir candidate]
  # All records whose payload has :candidate equal to the
  # given candidate id, in sequence order. Rejected
  # hypotheses are permanent research artifacts: a
  # :rejection record for a candidate is returned here
  # alongside its :search and :oracle records.
  (filter (fn [rec] (= (get (get rec :payload) :candidate) candidate))
          (read-chain dir)))

(defn checkpoint [dir &opt state-digest prev-run operation]
  # Write dir/checkpoints/<head-hex>.jdn containing
  # {:head <hex> :objects N :chain-id <hex>} plus, when
  # the caller supplies them, the run commitment
  # :state-digest (the state digest this run computed),
  # :prev-run (the previous run's checkpoint entry-hash,
  # or 64 zeros for the first run), and :operation.
  # The checkpoint file carries the same commitment as
  # the :checkpoint record appended to the chain, so an
  # anchored checkpoint file and the chain agree.
  # External anchoring (publishing or signing the
  # checkpoint to detect wholesale history replacement or
  # truncation) is out of scope here: a hash chain provides
  # tamper evidence, not write-once storage. The checkpoint
  # file is the commitment that would be anchored.
  (let [chain (read-chain dir)
        head-rec (last chain)
        head-hex (get head-rec :entry-hash)
        n (length chain)
        cid-hex (u/chain-id-hex)
        cp @{:head head-hex :objects n :chain-id cid-hex}
        _ (do (when state-digest (put cp :state-digest state-digest))
              (when prev-run (put cp :prev-run prev-run))
              (when operation (put cp :operation operation)))
        path (string (checkpoints-dir dir) "/" head-hex ".jdn")
        out (file/open path :wb)]
    (when (nil? out)
      (error (string "cannot open checkpoint for writing: " path)))
    (file/write out (string (value->jdn cp) "\n"))
    (file/flush out)
    (file/close out)
    cp))
