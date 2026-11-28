# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# worm.janet — Universal Object Reference Worm (UORW): Janet
# control plane for the append-only provenance chain.
#
# Every entry binds a canonical object reference to its exact
# byte payload and prior chain digest:
#   :oid  — content-addressed digest ("sha256:<hex>") derived
#           from the raw bytes; identity comes from content,
#           not a mutable path.
#   :ref  — repository-relative canonical path, kept as a
#           reference label so renames/moves are visible.
#   :seq, :prev, :block-hash — strictly monotonic sequence
#           index (0, 1, 2...), previous block hash, and the
#           current block hash sealing :seq, :prev, :oid,
#           :ref, :kind, and :bytes.
#   :status — explicit :verified vs :quarantined
#           classification. Only :verified objects are sealed.
#
# The hashing primitive is the C11 native module worm_sha256
# (FIPS 180-4 SHA-256, zero external libraries). Everything
# else — manifest filtering, quarantine policy, chain sealing,
# chain verification — is pure Janet. No shell glue, no Rust,
# no Node.
#
# Quarantine corrections (measured, not assumed): the
# as-written prefix list would have sealed 42 worm-injected
# files from backend/bob/worm/meta-repos/ (verified by running
# collect-refs against both lists). The list below adds
# backend/bob/, native/target/, native/build/, docs/,
# .github/, and narrows orchestrator/shadow/ to
# orchestrator/shadow/worm/ so the genuine orchestrator files
# (PROVENANCE.md, constitution/, deeds/) are sealed.
# The sealed set is the tree-walk over the computational
# extensions: 123 objects (118 originals + 5 OLSL engine
# .lisp files). The 55 docs/data files in the 173-file
# manifest are not UORW objects; they remain attested by the
# earlier ledger.jdn chain (same directory, historical).
#
# Ledger record format (JDN, one S-expression per line,
# fixed key order):
#   {:seq 0 :prev "000...0" :oid "sha256:a3f1..."
#    :ref "src/..." :kind :cljs :bytes 4096
#    :status :verified :block-hash "9c82..."}
# block-hash = SHA-256 over:
#   u64le(seq) || prev(hex) || oid || u32le(len(ref))
#   || ref || kind-string || u64le(bytes)
# where prev is the 64-char hex of the previous block-hash
# and oid is the "sha256:<hex>" string. Genesis prev is
# 64 zeros.

(import ./worm_sha256 :as crypto)

(def genesis-hash (string/repeat "0" 64))

(def allowed-exts
  {".cljs" :cljs ".coq" :coq ".v" :coq ".lean" :lean
   ".lisp" :lisp ".forth" :forth ".fth" :forth
   ".pl" :perl ".hs" :hs ".rb" :rb})

(def quarantined-prefixes
  ["orchestrator/shadow/worm/" "backend/bob/"
   "native/target/" "native/build/"
   "docs/" ".github/" "target/" "build/" "dist/" ".git/"])

(defn quarantined? [rel-path]
  (some |(string/has-prefix? $ rel-path) quarantined-prefixes))

(defn object-kind [rel-path]
  (let [parts (string/split "." rel-path)
        ext (when (> (length parts) 1) (string "." (last parts)))]
    (when ext (get allowed-exts ext))))

(defn u64-le [n]
  (let [buf (buffer/new 8)]
    (for i 0 8
      (buffer/push-byte buf (band (brshift n (* i 8)) 0xff)))
    buf))

(defn u32-le [n]
  (let [buf (buffer/new 4)]
    (for i 0 4
      (buffer/push-byte buf (band (brshift n (* i 8)) 0xff)))
    buf))

(defn make-oid [data]
  (string "sha256:" (crypto/sha256 data)))

(defn seal-block [idx prev oid ref kind size]
  (let [payload (buffer/new 256)]
    (buffer/push payload (u64-le idx))
    (buffer/push payload prev)
    (buffer/push payload oid)
    (buffer/push payload (u32-le (length ref)))
    (buffer/push payload ref)
    (buffer/push payload (string kind))
    (buffer/push payload (u64-le size))
    (crypto/sha256 payload)))

(defn collect-refs [root &opt prefix out]
  (default prefix "")
  (default out @[])
  (each entry (sort (os/dir root))
    (let [full (string root "/" entry)
          rel (if (= prefix "") entry (string prefix "/" entry))
          stat (os/stat full)]
      (when (and stat (not (quarantined? rel)))
        (case (stat :mode)
          :directory (collect-refs full rel out)
          :file (let [kind (object-kind rel)]
                  (when kind
                    (array/push out {:ref rel :kind kind})))))))
  out)

(defn seal-uorw [root ledger-path]
  # WORM: never overwrite a sealed ledger. A new genesis means
  # a new ledger path; patching a chain in place would break
  # cryptographic continuity.
  (when (os/stat ledger-path)
    (error (string "ledger already exists, refusing to overwrite: " ledger-path)))
  (let [refs (collect-refs root)
        out (file/open ledger-path :wb)]
    (when (nil? out)
      (error (string "cannot open ledger for writing: " ledger-path)))
    (var prev genesis-hash)
    (var idx 0)
    (each item refs
      (let [ref (item :ref)
            kind (item :kind)
            data (slurp (string root "/" ref))
            size (length data)
            oid (make-oid data)
            bhash (seal-block idx prev oid ref kind size)
            rec (string/format
                  "{:seq %d :prev %q :oid %q :ref %q :kind %q :bytes %d :status %q :block-hash %q}\n"
                  idx prev oid ref kind size :verified bhash)]
        (file/write out rec)
        (set prev bhash)
        (++ idx)))
    (file/flush out)
    (file/close out)
    {:repo "universal-object-reference-worm" :sealed idx :head prev}))

(defn verify-uorw [root ledger-path]
  (let [raw (string/trim (slurp ledger-path))
        lines (if (= raw "") @[] (string/split "\n" raw))]
    (var expected-prev genesis-hash)
    (var expected-seq 0)
    (each line lines
      (let [rec (parse line)
            ref (rec :ref)
            kind (rec :kind)
            data (slurp (string root "/" ref))
            size (length data)
            oid (make-oid data)
            bhash (seal-block expected-seq expected-prev oid ref kind size)]
        (assert (not (quarantined? ref)) (string "Quarantined ref in chain: " ref))
        (assert (= (rec :status) :verified) (string "Object not verified: " ref))
        (assert (= (rec :seq) expected-seq) "Sequence mismatch")
        (assert (= (rec :prev) expected-prev) "Previous hash mismatch")
        (assert (= (rec :bytes) size) (string "Byte length mismatch: " ref))
        (assert (= (rec :oid) oid) (string "OID content digest mismatch: " ref))
        (assert (= (rec :block-hash) bhash) (string "Block hash mismatch: " ref))
        (set expected-prev bhash)
        (++ expected-seq)))
    {:repo "universal-object-reference-worm"
     :verified true
     :objects expected-seq
     :head expected-prev}))

(defn main [& args]
  # args[0] is the script name; the command is args[1].
  (def cmd (get args 1))
  (cond
    (= cmd "seal")
    (let [root (get args 2 ".")
          ledger (get args 3 "uorw.jdn")]
      (pp (seal-uorw root ledger)))
    (= cmd "verify")
    (let [root (get args 2 ".")
          ledger (get args 3 "uorw.jdn")]
      (pp (verify-uorw root ledger)))
    (= cmd "collect")
    (let [root (get args 2 ".")]
      (each item (collect-refs root) (print (item :ref) " " (item :kind))))
    (do
      (print "usage: janet worm.janet seal <root> <ledger>")
      (print "       janet worm.janet verify <root> <ledger>")
      (print "       janet worm.janet collect <root>")
      (os/exit 1))))
