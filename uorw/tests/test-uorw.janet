# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# test-uorw.janet -- reference tests for the UORW v1 chain core.
#
# References:
#   R1 -- the user's UORW v1 spec: 113-byte envelope
#         (D "UORWv001" || C chain id || I big-endian
#         sequence || K opcode || H_{i-1} || P_i),
#         opcodes 0x00-0x0A, genesis prev 32 zero bytes.
#   R2 -- worm/worm.janet: the JDN record style and the
#         seal/verify pattern of the existing object chain
#         (this v1 chain uses its own envelope, NOT the
#         old block-hash formula).
#
# Every hash here is computed from actual bytes. Nothing
# is hardcoded except the spec's own constants (the domain
# separator, the chain-id seed, the opcode table) and the
# assertion targets (the expected values the spec fixes).
#
# Run: janet test-uorw.janet   (from uorw/tests/).

(import ../canonical :as can)
(import ../uorw :as u)
(import ../ledger :as led)
(import ../replay :as rep)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- chain id ---
  (check "chain-id is 32 bytes" (length (u/chain-id)) 32)
  (check "chain-id deterministic" (u/chain-id-hex) (u/chain-id-hex))
  (check "chain-id-hex is 64 chars" (length (u/chain-id-hex)) 64)
  # The chain id is SHA-256 of the seed string; verify the
  # hex form matches the raw bytes.
  (check "chain-id hex matches bytes"
         (u/chain-id-hex) (can/bytes->hex (u/chain-id)))

  # --- canonical bytes ---
  # Buffers compare by identity in Janet, so compare the
  # string form of the canonical bytes (strings compare
  # by value).
  (let [cb-str (fn [t] (string (can/canonical-bytes t)))
        a {:candidate "ZM-14" :epoch 12 :seed-index 4}
        b {:seed-index 4 :epoch 12 :candidate "ZM-14"}]
    (check "canonical-bytes deterministic"
           (cb-str a) (cb-str a))
    (check "canonical-bytes key-order independent"
           (cb-str a) (cb-str b))
    (check "canonical-bytes changes when a value changes"
           (= (cb-str a)
              (cb-str {:candidate "ZM-15" :epoch 12 :seed-index 4}))
           false))
  # Janet drops nil-valued table keys at construction, so
  # a nil-valued key IS an absent key (nil = absent for
  # keys). A nil inside an array is serialized as a
  # zero-length element, so [1 nil] differs from [1].
  (check "nil-valued key is absent (Janet drops it)"
         (= (string (can/canonical-bytes {:a 1 :b nil}))
            (string (can/canonical-bytes {:a 1})))
         true)
  (check "nil inside an array is a zero-length element"
         (= (string (can/canonical-bytes {:a [1 nil]}))
            (string (can/canonical-bytes {:a [1]})))
         false)
  # hex helpers round-trip.
  (check "hex->bytes->hex round-trip"
         (can/bytes->hex (can/hex->bytes "00ff10ab")) "00ff10ab")
  (check-err "hex->bytes rejects odd length"
             (fn [] (can/hex->bytes "abc")) "even length")
  (check-err "hex->bytes rejects bad character"
             (fn [] (can/hex->bytes "zz")) "invalid hex")

  # --- payload digest ---
  (let [p {:candidate "ZM-14" :epoch 12}
        d1 (can/payload-digest p)
        d2 (can/payload-digest p)
        d3 (can/payload-digest {:candidate "ZM-14" :epoch 13})]
    (check "payload-digest deterministic" d1 d2)
    (check "payload-digest is 64 hex chars" (length d1) 64)
    (check "payload-digest changes when a value changes" (= d1 d3) false))

  # --- kind table ---
  (each [i name] (pairs u/kind-names)
    (check (string "kind-name " i) (u/kind-name i) name)
    (check (string "kind-code " name) (u/kind-code name) i))
  (check-err "kind-code rejects unknown name"
             (fn [] (u/kind-code "bogus")) "unknown kind name")
  (check-err "kind-name rejects 11"
             (fn [] (u/kind-name 11)) "out of range")

  # --- make-record: the user's example search payload ---
  (let [search-payload {:candidate "ZM-14" :epoch 12 :seed-index 4
                        :objective "spectral-fitness"
                        :tensor-hash nil :corpus-hash nil
                        :oracle-state :unresolved
                        :seed "zeta" :epochs 12
                        :candidate-set-digest (crypto/sha256 (can/canonical-bytes ["ZM-14"]))
                        :mode "perturbation-ranking"
                        :best-score 0.96
                        :survivors ["ZM-14"]}
        rec (u/make-record 7 5 (string/repeat "0" 64) search-payload)]
    (check "make-record sequence" (get rec :sequence) 7)
    (check "make-record kind name" (get rec :kind) "search")
    (check "make-record version" (get rec :version) 1)
    (check "make-record entry-hash is 64 hex chars"
           (length (get rec :entry-hash)) 64)
    (check "make-record payload-hash is 64 hex chars"
           (length (get rec :payload-hash)) 64)
    (check "make-record payload preserved"
           (get (get rec :payload) :candidate) "ZM-14")
    (check "verify-record passes for a good record"
           (u/verify-record rec (u/chain-id)) true)
    # Tamper the payload after creation.
    (let [tampered (merge rec {:payload (merge (get rec :payload)
                                               {:candidate "ZM-99"})})]
      (check "verify-record fails on payload tamper"
             (u/verify-record tampered (u/chain-id)) false))
    # Tamper the entry hash.
    (let [tampered (merge rec {:entry-hash (string/repeat "0" 64)})]
      (check "verify-record fails on entry-hash tamper"
             (u/verify-record tampered (u/chain-id)) false))
    # Tamper the prev hash.
    (let [tampered (merge rec {:prev-hash (string/repeat "1" 64)})]
      (check "verify-record fails on prev-hash tamper"
             (u/verify-record tampered (u/chain-id)) false)))
  (check-err "make-record rejects kind 11"
             (fn [] (u/make-record 0 11 nil {:candidate "ZM-14"}))
             "out of range")
  (check-err "make-record rejects missing required key"
             (fn [] (u/make-record 0 5 nil {:candidate "ZM-14"}))
             "missing required key")
  (check-err "validate-payload rejects unknown kind"
             (fn [] (can/validate-payload :bogus {})) "unknown payload kind")

  # --- genesis ---
  (let [gen (u/genesis-record)]
    (check "genesis sequence" (get gen :sequence) 0)
    (check "genesis kind" (get gen :kind) "genesis")
    (check "genesis prev is 64 zeros" (get gen :prev-hash)
           (string/repeat "0" 64))
    (check "genesis verifies" (u/verify-record gen (u/chain-id)) true)
    (print (string "genesis entry-hash: " (get gen :entry-hash))))

  # --- ledger ---
  (let [tmp (string (or (os/getenv "TMPDIR") "/tmp") "/uorw-test-" (os/getpid))
        gen (led/init-ledger tmp)]
    (check "init-ledger returns genesis" (get gen :sequence) 0)
    (check-err "init-ledger refuses to overwrite"
               (fn [] (led/init-ledger tmp)) "refusing to overwrite")
    (let [art (led/append-record tmp 1 {:ref "proofs/grh-compact/src/Main.lean"
                                        :oid (string "sha256:" (crypto/sha256 "test artifact bytes"))
                                        :bytes 13})
          srch (led/append-record tmp 5 {:candidate "ZM-14" :epoch 12
                                         :seed-index 4 :objective "spectral-fitness"
                                         :tensor-hash nil :corpus-hash nil
                                         :oracle-state :unresolved
                                         :seed "zeta" :epochs 12
                                         :candidate-set-digest (crypto/sha256 (can/canonical-bytes ["ZM-14"]))
                                         :mode "perturbation-ranking"
                                         :best-score 0.96
                                         :survivors ["ZM-14"]})
          orc (led/append-record tmp 6 {:proposition "riemannHypothesis"
                                        :proof-term "New.zeta_zeros_on_line New.grh"
                                        :verdict :unresolved
                                        :receipt-hash (string "sha256:" (crypto/sha256 "riemannHypothesis:New.zeta_zeros_on_line New.grh:unresolved"))
                                        :method "source-index-lookup"
                                        :scope "source-level"})]
      (check "append artifact sequence" (get art :sequence) 1)
      (check "append search sequence" (get srch :sequence) 2)
      (check "append oracle sequence" (get orc :sequence) 3)
      (check "append search links to artifact"
             (get srch :prev-hash) (get art :entry-hash))
      (let [chain (led/read-chain tmp)]
        (check "read-chain has 4 records" (length chain) 4)
        (check "read-chain first is genesis" (get (get chain 0) :kind) "genesis")
        (check "read-chain round-trips payload"
               (get (get (get chain 2) :payload) :candidate) "ZM-14"))
      (let [v (led/verify-chain tmp)]
        (check "verify-chain green" (get v :verified) true)
        (check "verify-chain objects" (get v :objects) 4)
        (check "verify-chain head" (get v :head) (get orc :entry-hash))
        (check "verify-chain no failures" (length (get v :failures)) 0))
      (check "head is the oracle record"
             (get (led/head tmp) :entry-hash) (get orc :entry-hash))
      (let [tr (led/trace tmp "ZM-14")]
        (check "trace finds 1 record for ZM-14" (length tr) 1)
        (check "trace finds the search record"
               (get (get tr 0) :kind) "search"))
      (check "trace finds nothing for unknown candidate"
             (length (led/trace tmp "ZM-99")) 0)
      # Rejection: a failed candidate is a permanent artifact.
      (let [rej (led/append-record tmp 10 {:candidate "ZM-14"
                                           :reason "no valid proof available"
                                           :counterexample "counterexample pending"})]
        (check "rejection appends" (get rej :sequence) 4)
        (check "rejection kind" (get rej :kind) "rejection")
        (check "verify-chain still green after rejection"
               (get (led/verify-chain tmp) :verified) true)
        (check "trace finds search + rejection for ZM-14"
               (length (led/trace tmp "ZM-14")) 2))
      # Checkpoint.
      (let [cp (led/checkpoint tmp)
            cpath (string tmp "/checkpoints/" (get cp :head) ".jdn")]
        (check "checkpoint head matches chain head"
               (get cp :head) (get (led/head tmp) :entry-hash))
        (check "checkpoint objects" (get cp :objects) 5)
        (check "checkpoint file exists" (not (nil? (os/stat cpath))) true)
        (check "checkpoint chain-id matches"
               (get cp :chain-id) (u/chain-id-hex)))
      # Replay on the good chain.
      (let [r (rep/replay tmp)]
        (check "replay identical on good chain" (get r :identical) true)
        (check "replay objects" (get r :objects) 5)
        (check "replay head" (get r :head) (get (led/head tmp) :entry-hash)))
      # Double round-trip: a score that Janet's %q cannot
      # print exactly (0.9484129583333292 prints as
      # 0.948412958333329 and parses back to a different
      # double) must survive append -> read -> replay with
      # its exact bits, or the payload-hash breaks on
      # replay. The ledger serializes doubles with %.17g.
      (let [dbl (led/append-record tmp 5 {:candidate "ZM-06" :epoch 12
                                          :seed-index 6 :objective "spectral-fitness"
                                          :oracle-state :unresolved
                                          :seed "sobol" :epochs 12
                                          :candidate-set-digest (crypto/sha256 (can/canonical-bytes ["ZM-06"]))
                                          :mode "perturbation-ranking"
                                          :best-score 0.9484129583333292
                                          :survivors ["ZM-06"]})
            back (get (get (led/read-chain tmp) 5) :payload)]
        (check "double append sequence" (get dbl :sequence) 5)
        (check "double survives read-back exactly"
               (get back :best-score) 0.9484129583333292)
        (check "verify-chain green after double append"
               (get (led/verify-chain tmp) :verified) true)
        (check "replay identical after double append"
               (get (rep/replay tmp) :identical) true))
      # Tamper: corrupt one entry-hash in a copy of chain.bin.
      (let [tamdir (string tmp "-tampered")
            _ (os/mkdir tamdir)
            raw (slurp (string tmp "/chain.bin"))
            lines (string/split "\n" (string/trim raw))
            bad-line (let [rec (parse (get lines 1))]
                       (string/format "%q" (merge rec {:entry-hash (string/repeat "0" 64)})))
            _ (put lines 1 bad-line)
            out (file/open (string tamdir "/chain.bin") :wb)]
        (file/write out (string/join lines "\n"))
        (file/write out "\n")
        (file/close out)
        (let [v (led/verify-chain tamdir)]
          (check "verify-chain fails on tampered chain" (get v :verified) false)
          (check "verify-chain names the tampered sequence"
                 (get (get (get v :failures) 0) :sequence) 1))
        (let [r (rep/replay tamdir)]
          (check "replay not identical after tamper" (get r :identical) false)
          (check "replay lists a mismatch" (> (length (get r :mismatches)) 0) true)))))
  # --- append-only enforcement ---
  # A second append of the same (kind, payload-hash) is a
  # no-op; a deleted chain cannot be silently rebuilt;
  # appending to a tampered chain is refused; the new
  # schema fields are required.
  (let [tmp2 (string (or (os/getenv "TMPDIR") "/tmp") "/uorw-test-append-" (os/getpid))
        _ (led/init-ledger tmp2)
        art-payload {:ref "audit/grh-corpus-receipt.md"
                     :oid (string "sha256:" (crypto/sha256 "receipt bytes"))
                     :bytes 13}
        first (led/append-record-if-new tmp2 1 art-payload)
        second (led/append-record-if-new tmp2 1 art-payload)]
    (check "append-record-if-new appends a new payload" (get first :appended) true)
    (check "append-record-if-new dedupes a repeated payload" (get second :appended) false)
    (check "dedupe leaves the chain length unchanged"
           (length (led/read-chain tmp2)) 2)
    (check "record-present? finds the appended payload"
           (not (nil? (led/record-present? tmp2 1 art-payload))) true)
    (check "record-present? misses a different payload"
           (led/record-present? tmp2 1 {:ref "other.md" :oid "sha256:00" :bytes 1}) nil))
  (let [gone (string (or (os/getenv "TMPDIR") "/tmp") "/uorw-test-gone-" (os/getpid))
        _ (os/mkdir gone)
        out (file/open (string gone "/stray.txt") :wb)]
    (file/write out "not a chain")
    (file/close out)
    (check-err "init-ledger refuses a non-empty dir without chain.bin"
               (fn [] (led/init-ledger gone)) "refusing to rebuild"))
  (let [tmp3 (string (or (os/getenv "TMPDIR") "/tmp") "/uorw-test-tamper2-" (os/getpid))
        _ (led/init-ledger tmp3)
        _ (led/append-record tmp3 1 {:ref "a.md" :oid (string "sha256:" (crypto/sha256 "a")) :bytes 1})
        raw (slurp (string tmp3 "/chain.bin"))
        lines (string/split "\n" (string/trim raw))
        bad-line (let [rec (parse (get lines 1))]
                   (string/format "%q" (merge rec {:entry-hash (string/repeat "0" 64)})))
        _ (put lines 1 bad-line)
        out (file/open (string tmp3 "/chain.bin") :wb)]
    (file/write out (string/join lines "\n"))
    (file/write out "\n")
    (file/close out)
    (check-err "append-record refuses a tampered chain"
               (fn [] (led/append-record tmp3 1 {:ref "b.md" :oid (string "sha256:" (crypto/sha256 "b")) :bytes 1}))
               "chain verification failed"))
  (check-err "validate-payload rejects an oracle payload without :method"
             (fn [] (can/validate-payload :oracle {:proposition "p" :proof-term "t"
                                                   :verdict :unresolved :receipt-hash "sha256:00"}))
             "missing required key")
  (check-err "validate-payload rejects a lisp-eval oracle payload without :form"
             (fn [] (can/validate-payload :oracle {:proposition "p" :proof-term "t"
                                                   :verdict :source-indexed :receipt-hash "sha256:00"
                                                   :method "lisp-eval" :scope "source-level"}))
             "missing required key")
  (check-err "validate-payload rejects a search payload without :candidate-set-digest"
             (fn [] (can/validate-payload :search {:candidate "ZM-01" :epoch 12 :seed-index 1
                                                   :objective "spectral-fitness" :oracle-state :unresolved
                                                   :seed "zeta" :epochs 12 :mode "perturbation-ranking"
                                                   :best-score 0.96 :survivors ["ZM-01"]}))
             "missing required key")
  (print (string "chain-id: " (u/chain-id-hex)))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
