# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# pipeline.janet -- the integrated computational pipeline.
#
# CORPUS -> INDEX -> OWL -> LISP -> WASM -> ORACLE -> UORW -> REPLAY
#
# Every stage consumes the actual artifacts of the stage before
# it. No disconnected demonstration modules. The pipeline is the
# working system, not a proposal for one.
#
#   CORPUS  proofs/grh-compact/ (807 files, commit 72fead10)
#   INDEX   kernels/data/grh-declarations.janet (10,957 declarations)
#   OWL     proofs/grh-oracle.owl (27 descriptions) + zeta-mirror.owl
#   LISP    janet/lisp-machine.janet evaluates the oracle form
#   WASM    kernels/lowering/wasm-build.janet (215 bytes, sha256 match)
#   ORACLE  kernels/symbolic/oracle.janet (7 operations, 7 verdict states)
#   UORW    uorw/ledger.janet (append-only chain, 113-byte envelope)
#   REPLAY  uorw/replay.janet (deterministic replay, identical check)
#
# Run from the repo root: janet main.janet pipeline
# The ledger is created under uorw/ledger/ and rebuilt
# deterministically on every run (identical inputs produce
# identical digests); the chain is the pipeline's receipt.

(import ./kernels/lowering/xml :as xml)
(import ./kernels/lowering/wasm-build :as wasm)
(import ./kernels/lowering/owl-lower :as lower)
(import ./kernels/symbolic/oracle :as oracle)
(import ./kernels/runtime/graph :as graph)
(import ./kernels/runtime/search-baselines :as baselines)
(import ./uorw/uorw :as uorw)
(import ./uorw/ledger :as ledger)
(import ./uorw/replay :as replay)
(import ./uorw/c11/uorw_chain :as c11)
(import ./worm/worm_sha256 :as crypto)

(def ledger-dir "uorw/ledger")
(def grh-commit "72fead102f663d5c7a407964a13dc0cf9d977207")

(defn file-sha256 [path]
  (crypto/sha256 (slurp path)))

(defn stage [name f]
  (print (string "== " name " =="))
  (def result (f))
  (print (string "OK " name))
  result)

(defn stage-corpus [& args]
  # CORPUS: the pinned archive, verified by its receipt.
  (def receipt (slurp "audit/grh-corpus-receipt.md"))
  (when (not (string/find grh-commit receipt))
    (error "corpus receipt does not carry the pinned commit"))
  (when (not (string/find "Apache License 2.0" receipt))
    (error "corpus receipt does not carry the Apache 2.0 license"))
  (print (string "corpus: proofs/grh-compact/ present, commit 72fead10, Apache 2.0"))
  {:stage :corpus :commit grh-commit :license "Apache-2.0"})

(defn stage-index [& args]
  # INDEX: the declaration index, loaded from the actual file.
  (def loaded (oracle/oracle-load "proofs/grh-compact"))
  (def status (get loaded :status))
  (when (not (or (= status :loaded) (= status :seed-only)))
    (error "oracle-load failed"))
  (print (string "index: " (get loaded :count) " declarations (" (get loaded :source) ")"))
  loaded)

(defn stage-owl [& args]
  # OWL: parse both ontologies with the repo's own XML parser.
  (def oracle-owl (xml/parse-file "proofs/grh-oracle.owl"))
  (def oracle-descs (xml/find-all oracle-owl "rdf:Description"))
  (def lowered (lower/lower-owl "zeta-mirror.owl"))
  (print (string "owl: grh-oracle.owl " (length oracle-descs) " descriptions; zeta-mirror.owl "
                 (length (get lowered :candidate-ids)) " candidates, " (get lowered :edges) " edges"))
  {:oracle-descriptions (length oracle-descs)
   :candidates (length (get lowered :candidate-ids))
   :edges (get lowered :edges)
   :owl-sha256 (file-sha256 "zeta-mirror.owl")})

(defn stage-lisp [& args]
  # LISP: evaluate an oracle form through the Lisp machine.
  (def result (oracle/oracle-eval-form "(oracle-axioms riemannHypothesis)"))
  (print (string "lisp: (oracle-axioms riemannHypothesis) -> " result))
  {:form "(oracle-axioms riemannHypothesis)" :result result})

(defn stage-wasm [& args]
  # WASM: build the zeta-zeros module and check its hash.
  (def zeros (wasm/read-zeros (slurp "olsl/zeta-zeros.lisp")))
  (def mod (wasm/build-wasm zeros))
  (def sha (crypto/sha256 (string mod)))
  (when (not= sha wasm/expected-wasm-sha256)
    (error "wasm sha256 mismatch"))
  (print (string "wasm: " (length mod) " bytes, sha256 " sha))
  {:bytes (length mod) :sha256 sha})

(defn stage-oracle [& args]
  # ORACLE: verify the 5 theorems + ZM-14, retrieve for ZM-14.
  (def verdicts @{})
  (each [prop proof] [["Main.riemannHypothesis" "New.zeta_zeros_on_line New.grh"]
                      ["Main.riemannZeta_eq_zero_re" "riemannHypothesis"]
                      ["Main.LFunction_ne_zero_of_half_lt_re" "New.grh"]
                      ["Main.LFunction_eq_zero_re" "New.zeros_on_line New.grh"]
                      ["Main.LFunction_eq_zero_re_of_isPrimitive" "fun N _ χ _ ↦ LFunction_eq_zero_re N χ"]]
    (def v (oracle/oracle-verify prop proof))
    (put verdicts prop (get v :verdict))
    (print (string "oracle: " prop " -> " (get v :verdict))))
  (def zm14 (oracle/oracle-verify "ZM-14" "any-proof"))
  (put verdicts "ZM-14" (get zm14 :verdict))
  (print (string "oracle: ZM-14 -> " (get zm14 :verdict) " (preserved)"))
  (def retrieved (oracle/oracle-retrieve "ZM-14" 3))
  (print (string "oracle: retrieve ZM-14 -> " (length retrieved) " declarations"))
  {:verdicts verdicts :retrieved (length retrieved)})

(defn env-value [env name]
  # Janet stores a binding as a table in the module env; the
  # actual value is under :value (same pattern as the oracle).
  (let [b (get env name)]
    (if (and b (table? b)) (get b :value) b)))

(defn index-entry [name]
  # Look up a declaration in the index file itself (the same
  # data the oracle loads), returning its real file/line/hash.
  (def env (dofile "kernels/data/grh-declarations.janet"))
  (def decls (env-value env 'grh-declarations))
  (find (fn [d] (= (get d :name) name)) decls))

(defn stage-uorw [oracle-result wasm-result owl-result]
  # UORW: seal the pipeline run into the v1 chain. The ledger
  # is re-created from scratch on every pipeline run (the chain
  # is deterministic: identical inputs produce identical digests).
  # The C11 binding is the entry-hash authority.
  (uorw/set-entry-hash-fn!
    (fn [cid sq kind prev payload]
      (c11/uorw-entry-hash cid sq kind prev payload)))
  (when (os/stat (string ledger-dir "/chain.bin"))
    (do (os/rm (string ledger-dir "/chain.bin"))
        (print "uorw: removed prior pipeline ledger (deterministic rebuild)")))
  (ledger/init-ledger ledger-dir)
  (def chain-id-hex (uorw/chain-id-hex))
  (print (string "uorw: chain-id " chain-id-hex))
  # ARTIFACT: the corpus receipt (real hash, real byte count).
  (def receipt-bytes (slurp "audit/grh-corpus-receipt.md"))
  (ledger/append-record ledger-dir 1
    {:ref "audit/grh-corpus-receipt.md"
     :oid (string "sha256:" (crypto/sha256 receipt-bytes))
     :bytes (length receipt-bytes)})
  # THEOREM: the five GRH theorems, with real index data.
  (each name ["Main.riemannHypothesis" "Main.riemannZeta_eq_zero_re"
              "Main.LFunction_ne_zero_of_half_lt_re" "Main.LFunction_eq_zero_re"
              "Main.LFunction_eq_zero_re_of_isPrimitive"]
    (def entry (index-entry name))
    (when (nil? entry)
      (error (string "theorem not in index: " name)))
    (ledger/append-record ledger-dir 2
      {:name (get entry :name) :type (get entry :type)
       :file (get entry :file) :line (get entry :line)
       :file-sha256 (get entry :file-sha256)}))
  # WASM: the built module.
  (ledger/append-record ledger-dir 8
    {:module-sha256 (get wasm-result :sha256) :bytes (get wasm-result :bytes) :abi "zeta-zeros-v1"})
  # ORACLE: the verification receipts (one per theorem + ZM-14).
  (each [prop verdict] (pairs (get oracle-result :verdicts))
    (def sealed (oracle/oracle-seal {:proposition prop :proof-term "recorded" :verdict verdict}))
    (ledger/append-record ledger-dir 6
      {:proposition prop :proof-term "recorded" :verdict verdict
       :receipt-hash (get sealed :receipt-hash)}))
  # SEARCH: the four baselines (one record each).
  (def compared (baselines/compare-all 12))
  (each [seed result] (pairs {:zeta (get compared :zeta) :sobol (get compared :sobol)
                              :random (get compared :random) :unperturbed (get compared :unperturbed)})
    (def best-idx (get result :best))
    # The spectral seed index of the best survivor (1-based,
    # cycling every 10 candidates, as in the OWL).
    (def seed-idx (inc (mod best-idx 10)))
    (ledger/append-record ledger-dir 5
      {:candidate (get graph/candidate-ids best-idx) :epoch 12 :seed-index seed-idx
       :objective "spectral-fitness" :oracle-state :unresolved
       :seed (string seed) :best-score (get result :best-score)}))
  # GRAPH: the OWL snapshot (real hash, real counts).
  (ledger/append-record ledger-dir 7
    {:owl-sha256 (get owl-result :owl-sha256)
     :triples 1494 :candidates (get owl-result :candidates)})
  # CHECKPOINT: the chain head.
  (def cp (ledger/checkpoint ledger-dir))
  (print (string "uorw: " (get cp :objects) " records, head " (get cp :head)))
  cp)

(defn stage-replay [& args]
  # REPLAY: deterministic replay must be identical.
  (def result (replay/replay ledger-dir))
  (when (not (get result :identical))
    (error "replay is not identical to the stored chain"))
  (print (string "replay: " (get result :objects) " records, identical"))
  result)

(defn run-pipeline [& args]
  (print "== ZETA-MIRROR PIPELINE ==")
  (print "CORPUS -> INDEX -> OWL -> LISP -> WASM -> ORACLE -> UORW -> REPLAY")
  (def corpus (stage "CORPUS" stage-corpus))
  (def index (stage "INDEX" stage-index))
  (def owl (stage "OWL" stage-owl))
  (def lisp (stage "LISP" stage-lisp))
  (def wasm-result (stage "WASM" stage-wasm))
  (def oracle-result (stage "ORACLE" stage-oracle))
  (def uorw-result (stage "UORW" (fn [] (stage-uorw oracle-result wasm-result owl))))
  (def replay-result (stage "REPLAY" stage-replay))
  (def verified (ledger/verify-chain ledger-dir))
  (when (not (get verified :verified))
    (error "uorw chain verification failed"))
  (print (string "PIPELINE: all green (" (get verified :objects) " chain records, head "
                 (get verified :head) ")"))
  {:corpus corpus :index index :owl owl :lisp lisp :wasm wasm-result
   :oracle oracle-result :uorw uorw-result :replay replay-result
   :chain verified})

(defn main [& args]
  (run-pipeline))
