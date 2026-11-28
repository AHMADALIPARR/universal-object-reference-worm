# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# qlb-demo-chain.janet -- QLB Part 5 ledger binding demo.
#
# Builds the QLB payload records (ATS2 tensor layer artifact, LCF
# contraction-assoc theorem + oracle) and appends them to a
# DEMO/SCRATCH chain only, via the EXISTING ledger API
# (uorw/canonical.janet + uorw/ledger.janet). NOTHING is appended
# to the production chain (uorw/ledger): this script only READS the
# production chain (verify + head digest) to prove it is untouched.
#
# Run from the repo root:
#   rm -rf /tmp/qlb-demo-ledger
#   ~/workspace/.tools/janet-src/build/janet uorw/qlb-demo-chain.janet
# Output is the verification log; also writes uorw/qlb-payloads.jdn.
# The scratch chain lives in /tmp and is not part of the repo.

(import ./ledger :as ledger)
(import ./canonical :as can)
(import ./replay :as replay)
(import ../worm/worm_sha256 :as crypto)

(def demo-dir "/tmp/qlb-demo-ledger")
(def prod-dir "uorw/ledger")
(def payloads-path "uorw/qlb-payloads.jdn")

(defn file-sha256 [path]
  (crypto/sha256 (slurp path)))

(defn file-bytes [path]
  (length (slurp path)))

(defn prod-state []
  # Read-only production-chain state: record count, head, and the
  # SHA-256 of chain.bin itself.
  (let [v (ledger/verify-chain prod-dir)]
    {:objects (get v :objects)
     :head (get v :head)
     :verified (get v :verified)
     :chain-file-sha256 (file-sha256 (string prod-dir "/chain.bin"))}))

(defn main [& args]
  (print "=== QLB Part 5 ledger binding demo (SCRATCH chain only) ===")
  (let [before (prod-state)]
    (print (string "production chain BEFORE: " (get before :objects)
                   " records, head " (get before :head)
                   ", verified " (get before :verified)))
    (print (string "production chain.bin sha256 BEFORE: "
                   (get before :chain-file-sha256)))
    (print "")

    # --- payload 1: ATS2 tensor layer artifact -------------------
    (let [ats-path "lattice/lexlean-ats.dats"
          ats-sha (file-sha256 ats-path)
          ats-bytes (file-bytes ats-path)
          ats-payload {:ref ats-path
                       :oid (string "sha256:" ats-sha)
                       :bytes ats-bytes}
          # --- payload 2: LCF contraction-assoc theorem ---------
          lcf-path "lisp/uor_lcf_kernel.lisp"
          lcf-sha (file-sha256 lcf-path)
          thm-payload {:name "contraction-assoc uor-matmul-e8"
                       :type "(contraction-assoc UOR-MATMUL-E8)"
                       :file lcf-path
                       :line 111
                       :file-sha256 lcf-sha
                       :dependencies ["sum-append-assoc rust-exact-accum"
                                      "homomorphic-wrap 32"]
                       :proof-reference "lisp/uor_lcf_kernel.lisp:rule-contraction-assoc"}
          # --- payload 3: LCF demo oracle -----------------------
          # Receipt = SHA-256 of the live SBCL demo output
          # (audit/qlb-lcf-demo.log, SBCL 2.2.9 exit 0).
          demo-log "audit/qlb-lcf-demo.log"
          demo-sha (file-sha256 demo-log)
          oracle-payload {:proposition "(contraction-assoc UOR-MATMUL-E8)"
                          :proof-term "lisp/uor_lcf_kernel.lisp:rule-contraction-assoc"
                          :verdict :source-indexed
                          :receipt-hash (string "sha256:" demo-sha)
                          :method "lcf-kernel-sbcl-demo"
                          :scope "run-uor-lcf-demo live (SBCL 2.2.9 exit 0): ax-sum-append-assoc + ax-ring-homomorphism 32 -> rule-contraction-assoc; FCA #b100001"}
          # --- payloads 4+: :artifact for every landed QLB file --
          # (Parts 1-4 landed while this demo was being built; each
          # file is bound by its sha256sum digest + byte count.
          # The QROM table encoding is qlb/qlb-data.rkt: the 19-bit
          # data words for the 93 rows; no separate image file exists.)
          artifact-payload (fn [path]
                             {:ref path
                              :oid (string "sha256:" (file-sha256 path))
                              :bytes (file-bytes path)})
          landed-artifacts ["lattice/qlb-lemmas.rkt"
                            "audit/qlb-extraction.md"
                            "lattice/qlb.rkt"
                            "lattice/test-qlb.rkt"
                            "qlb/qlb-data.rkt"
                            "qlb/generate-qasm.rkt"
                            "qlb/qrom.qasm"
                            "qlb/oracle.qasm"
                            "qlb/grover.qasm"
                            "qlb/simulator.rkt"
                            "proofs/formal/lean/QLBCircuit.lean"
                            "proofs/formal/coq/QLBCircuit.v"
                            "qlb/simulation-results.md"
                            "kernels/symbolic/qlb-search.pi"
                            "proofs/grh-graph/qlb-compose.pl"
                            "proofs/formal/alloy/qlb-composition.als"
                            "proofs/formal/alloy/qlb-RESULTS.md"]
          appends (array ;(array [1 ats-payload] [2 thm-payload] [6 oracle-payload])
                         ;(map (fn [p] [1 (artifact-payload p)]) landed-artifacts))]
      # --- scratch chain ----------------------------------------
      (when (os/stat demo-dir)
        (error (string "scratch dir already exists, remove it first: " demo-dir)))
      (let [gen (ledger/init-ledger demo-dir)]
        (print (string "scratch chain initialised at " demo-dir
                       " (genesis " (get gen :entry-hash) ")")))
      (each [kind payload] appends
        (let [r (ledger/append-record-if-new demo-dir kind payload)]
          (print (string "append kind=" kind
                         " appended=" (get r :appended)
                         " seq=" (get (get r :record) :sequence)
                         " payload-hash=" (get (get r :record) :payload-hash)
                         " entry-hash=" (get (get r :record) :entry-hash)))))
      # --- dedup proof: re-append the artifact payload ---------
      (let [r (ledger/append-record-if-new demo-dir 1 ats-payload)]
        (print (string "re-append artifact payload: appended=" (get r :appended)
                       " (dedup: same (kind, payload-hash) already present)")))
      # --- verify + checkpoint + replay -------------------------
      (let [v (ledger/verify-chain demo-dir)]
        (print (string "scratch verify: " (get v :objects) " records, head "
                       (get v :head) ", verified " (get v :verified)))
        (when (not (get v :verified))
          (each f (get v :failures)
            (print (string "  seq " (get f :sequence) ": " (get f :reason))))
          (os/exit 1)))
      (let [cp (ledger/checkpoint demo-dir)]
        (print (string "scratch checkpoint: head " (get cp :head)
                       " (" (get cp :objects) " records)")))
      (let [r (replay/replay demo-dir)]
        (print (string "scratch replay: " (get r :objects)
                       " records, identical " (get r :identical)))
        (when (not (get r :identical))
          (each m (get r :mismatches)
            (print (string "  seq " (get m :sequence) ": " (get m :reason))))
          (os/exit 1)))
      # --- write uorw/qlb-payloads.jdn ---------------------------
      (let [chain (ledger/read-chain demo-dir)
            lines @["# Copyright (C) 2026 AHMADALIPARR"
                    "# SPDX-License-Identifier: AGPL-3.0-only"
                    "# uorw/qlb-payloads.jdn -- QLB Part 5 ledger payload records."
                    "#"
                    "# PRODUCTION: NOTHING in this file was appended to the"
                    "# production chain (uorw/ledger). These records were"
                    "# appended ONLY to the demo/scratch chain at"
                    "# /tmp/qlb-demo-ledger, via the existing ledger API"
                    "# (append-record-if-new). The production chain head is"
                    "# unchanged; see audit/qlb-demo-chain.log."
                    "#"
                    "# Each record line below is one demo-chain record:"
                    "# {:kind <name> :sequence <n> :payload-hash <hex>"
                    "#  :entry-hash <hex> :payload {...}}."
                    "# :payload-hash is the canonical payload digest"
                    "# (SHA-256 over canonical.janet bytes, worm_sha256)."
                    "# :file-sha256 / :oid values are plain sha256sum digests"
                    "# of the artifact files on disk at demo time."
                    "#"
                    "# Full propositions + proof evidence are preserved in"
                    "# the records: proposition text, proof reference,"
                    "# source digest, and kind. See audit/qlb-report.md."
                    ""]
            _ (each rec chain
                (when (> (get rec :sequence) 0)
                  (array/push lines
                    (string "{:kind " (ledger/value->jdn (get rec :kind))
                            " :sequence " (get rec :sequence)
                            " :payload-hash " (ledger/value->jdn (get rec :payload-hash))
                            " :entry-hash " (ledger/value->jdn (get rec :entry-hash))
                            " :payload " (ledger/value->jdn (get rec :payload)) "}"))))
            _ (array/push lines "")
            _ (array/push lines "# --- PENDING: none ---")
            _ (array/push lines "# All expected QLB artifacts are bound above.")
            _ (array/push lines "# (QLBCircuit.v and simulation-results.md landed")
            _ (array/push lines "# after the first demo run and are bound as")
            _ (array/push lines "# sequences 19 and 20.)")]
        (spit payloads-path (string/join lines "\n"))
        (print (string "wrote " payloads-path " ("
                       (length (slurp payloads-path)) " bytes)"))))
    (let [after (prod-state)]
      (print "")
      (print (string "production chain AFTER: " (get after :objects)
                     " records, head " (get after :head)
                     ", verified " (get after :verified)))
      (print (string "production chain.bin sha256 AFTER: "
                     (get after :chain-file-sha256)))
      (print (string "production unchanged: "
                     (and (= (get before :head) (get after :head))
                          (= (get before :chain-file-sha256)
                             (get after :chain-file-sha256))))))))

# (Janet's run-main calls `main` automatically; do NOT add an
# explicit (main) call — it would run the demo twice.)
