# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# worm.janet — Universal Object Reference Worm: Janet control plane
# for the append-only provenance chain.
#
# The hashing primitive is the C11 native module worm_sha256
# (FIPS 180-4 SHA-256, zero external libraries). Everything else —
# manifest filtering, quarantine policy, chain sealing, chain
# verification — is pure Janet. No shell glue, no Rust, no Node.
#
# The chain seals exactly the files in the canonical manifest
# (worm/manifest.txt, LC_ALL=C sorted, 173 verified source files).
# The manifest is the deterministic input: seal-chain reads it
# rather than walking the tree, so the same manifest seals the
# same chain on any machine. collect-files (below) is the
# tree-walk used to generate and audit the manifest.
#
# Ledger record format (JDN, one S-expression per line, fixed
# key order):
#   {:seq 0 :prev "000...0" :path "src/..." :lang :cljs
#    :bytes 4096 :file-hash "a3f1..." :block-hash "9c82..."}
# block-hash = SHA-256 over:
#   prev(hex) || u64le(seq) || u32le(len(path)) || path
#   || u64le(bytes) || file-hash(hex)
# where prev and file-hash are the 64-char hex strings stored in
# the ledger. Genesis prev is 64 zeros.

(import ./worm_sha256 :as crypto)

(def genesis-hash (string/repeat "0" 64))

# Language tags, by file extension. Covers every extension in
# the canonical manifest. Files with no extension map to
# :unknown (coq/_CoqProject, lean-toolchain).
(def allowed-exts
  {".cljs" :cljs ".v" :coq ".lean" :lean
   ".lisp" :lisp ".forth" :forth ".fth" :forth
   ".pl" :perl ".hs" :hs ".rb" :rb
   ".md" :md ".txt" :txt ".edn" :edn ".deed" :deed
   ".pli" :pli ".sgml" :sgml ".json" :json ".yml" :yml
   ".xml" :xml ".toml" :toml ".sh" :sh ".sexp" :sexp
   ".lp" :lp ".dsl" :dsl ".dtd" :dtd ".gitignore" :gitignore})

# Quarantined prefixes. A path under one of these is never
# sealed. Note the worm prefix is orchestrator/shadow/worm/,
# not orchestrator/shadow/ — the genuine orchestrator files
# (PROVENANCE.md, constitution/, deeds/) are verified and in
# the manifest.
(def quarantined-prefixes
  ["orchestrator/shadow/worm/" "backend/bob/"
   "native/target/" "native/build/"
   "docs/" ".github/" "target/" "build/" ".git/"])

(defn quarantined? [rel-path]
  (some |(string/has-prefix? $ rel-path) quarantined-prefixes))

(defn allowed-lang [rel-path]
  (let [parts (string/split "." rel-path)
        ext (string "." (last parts))]
    (if (and (= (length parts) 1) (not (string/find "." rel-path)))
      :unknown
      (get allowed-exts ext :unknown))))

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

(defn compute-block-hash [idx prev path size file-hash]
  (let [payload (buffer/new 256)]
    (buffer/push payload prev)
    (buffer/push payload (u64-le idx))
    (buffer/push payload (u32-le (length path)))
    (buffer/push payload path)
    (buffer/push payload (u64-le size))
    (buffer/push payload file-hash)
    (crypto/sha256 payload)))

(defn collect-files [root &opt prefix out]
  (default prefix "")
  (default out @[])
  (each entry (sort (os/dir root))
    (let [full (string root "/" entry)
          rel (if (= prefix "") entry (string prefix "/" entry))
          stat (os/stat full)]
      (when (and stat (not (quarantined? rel)))
        (case (stat :mode)
          :directory (collect-files full rel out)
          :file (when (not= (allowed-lang rel) :unknown)
                  (array/push out rel))))))
  out)

(defn read-manifest [manifest-path]
  (let [text (string/trim (slurp manifest-path))]
    (if (= text "")
      @[]
      (filter |(not= $ "") (string/split "\n" text)))))

(defn seal-chain [root manifest-path ledger-path]
  # WORM: never overwrite a sealed ledger. A new genesis means a
  # new ledger path; patching a chain in place would break
  # cryptographic continuity.
  (when (os/stat ledger-path)
    (error (string "ledger already exists, refusing to overwrite: " ledger-path)))
  (let [files (read-manifest manifest-path)
        out (file/open ledger-path :wb)]
    (when (nil? out)
      (error (string "cannot open ledger for writing: " ledger-path)))
    (var prev genesis-hash)
    (var idx 0)
    (each rel files
      (when (quarantined? rel)
        (error (string "quarantined path in manifest, refusing to seal: " rel)))
      (let [full (string root "/" rel)
            data (slurp full)]
        (when (nil? data)
          (error (string "cannot read manifest file: " full)))
        (let [fhash (crypto/sha256 data)
              bhash (compute-block-hash idx prev rel (length data) fhash)
              rec (string/format
                    "{:seq %d :prev %q :path %q :lang %q :bytes %d :file-hash %q :block-hash %q}\n"
                    idx prev rel (allowed-lang rel) (length data) fhash bhash)]
          (file/write out rec)
          (set prev bhash)
          (++ idx))))
    (file/flush out)
    (file/close out)
    {:count idx :head prev}))

(defn verify-chain [root ledger-path]
  (let [lines (string/split "\n" (string/trim (slurp ledger-path)))]
    (var expected-prev genesis-hash)
    (var expected-seq 0)
    (each line lines
      (when (not= line "")
        (let [rec (parse line)
              data (slurp (string root "/" (rec :path)))
              fhash (crypto/sha256 data)
              bhash (compute-block-hash expected-seq expected-prev (rec :path) (length data) fhash)]
          (assert (= (rec :seq) expected-seq) "Sequence break")
          (assert (= (rec :prev) expected-prev) "Broken chain link")
          (assert (= (rec :file-hash) fhash) (string "File tampered: " (rec :path)))
          (assert (= (rec :block-hash) bhash) (string "Block tampered: " (rec :path)))
          (set expected-prev bhash)
          (++ expected-seq))))
    {:verified true :blocks expected-seq :head expected-prev}))

(defn main [& args]
  # args[0] is the script name; the command is args[1].
  (def cmd (get args 1))
  (cond
    (= cmd "build")
    (let [root (get args 2 ".")
          manifest (get args 3 "manifest.txt")
          ledger (get args 4 "ledger.jdn")]
      (pp (seal-chain root manifest ledger)))
    (= cmd "verify")
    (let [root (get args 2 ".")
          ledger (get args 3 "ledger.jdn")]
      (pp (verify-chain root ledger)))
    (= cmd "collect")
    (let [root (get args 2 ".")]
      (each rel (collect-files root) (print rel)))
    (do
      (print "usage: janet worm.janet build <root> <manifest> <ledger>")
      (print "       janet worm.janet verify <root> <ledger>")
      (print "       janet worm.janet collect <root>")
      (os/exit 1))))
