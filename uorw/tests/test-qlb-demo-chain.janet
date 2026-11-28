# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# test-qlb-demo-chain.janet -- tests for uorw/qlb-demo-chain.janet.
#
# The demo chain (uorw/qlb-demo-chain.janet) builds QLB payload records
# and appends them to a SCRATCH chain only, via the existing ledger API
# (uorw/canonical.janet + uorw/ledger.janet). This test imports the demo
# module and verifies the same mechanics on an isolated scratch chain:
# canonical record construction, deterministic digest computation,
# predecessor continuity, and isolated replay. It never appends to the
# production ledger (uorw/ledger): the production head is read before
# and after (read-only) to prove it is unchanged.
#
# Run: janet test-qlb-demo-chain.janet   (from uorw/tests/).
# The scratch chain lives in a PID-unique directory under /tmp and is
# left in place after the run (same convention as test-uorw.janet).

(import ../qlb-demo-chain :as demo)
(import ../canonical :as can)
(import ../ledger :as led)
(import ../replay :as rep)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  (let [tmp (string (or (os/getenv "TMPDIR") "/tmp") "/qlb-demo-chain-test-" (os/getpid))
        prod-dir "../ledger"
        content "qlb-demo-chain test content\n"
        content2 "qlb-demo-chain second payload\n"
        prod-before (get (led/head prod-dir) :entry-hash)]
    (check "demo module exposes file-sha256" (function? demo/file-sha256) true)
    (check "demo module exposes file-bytes" (function? demo/file-bytes) true)
    (check "production head is a 64-hex digest" (length prod-before) 64)
    # --- scratch chain: init (genesis, sequence 0) ---
    (let [gen (led/init-ledger tmp)]
      (check "genesis sequence is 0" (get gen :sequence) 0)
      (check "genesis kind is 0" (get gen :kind) "genesis")
      (check "genesis prev-hash is 64 zeros" (get gen :prev-hash) (string/repeat "0" 64)))
    # --- scratch content files ---
    (spit (string tmp "/content.txt") content)
    (spit (string tmp "/content2.txt") content2)
    # --- canonical record construction (artifact payload, as the demo builds it) ---
    (let [payload {:ref "content.txt"
                   :oid (string "sha256:" (demo/file-sha256 (string tmp "/content.txt")))
                   :bytes (demo/file-bytes (string tmp "/content.txt"))}]
      (check "artifact payload validates" (can/validate-payload :artifact payload) true)
      (check "artifact payload bytes" (get payload :bytes) (length content))
      (check "artifact payload oid is sha256-prefixed"
             (string/slice (get payload :oid) 0 7) "sha256:")
      (let [r (led/append-record-if-new tmp 1 payload)]
        (check "first append appends" (get r :appended) true)
        (let [rec (get r :record)]
          (check "record sequence is 1" (get rec :sequence) 1)
          (check "record kind is artifact" (get rec :kind) "artifact")
          (check "record payload-hash is 64 hex" (length (get rec :payload-hash)) 64)
          (check "record entry-hash is 64 hex" (length (get rec :entry-hash)) 64)
          (check "record payload ref matches" (get (get rec :payload) :ref) "content.txt"))))
    # --- deterministic digest computation ---
    (let [h1 (demo/file-sha256 (string tmp "/content.txt"))
          h2 (demo/file-sha256 (string tmp "/content.txt"))]
      (check "file-sha256 deterministic" h1 h2)
      (check "file-sha256 matches sha256 of content" h1 (crypto/sha256 content)))
    (let [payload {:ref "content.txt"
                   :oid (string "sha256:" (demo/file-sha256 (string tmp "/content.txt")))
                   :bytes (demo/file-bytes (string tmp "/content.txt"))}]
      (check "payload-digest deterministic"
             (can/payload-digest payload) (can/payload-digest payload))
      (check "canonical-bytes deterministic"
             (string (can/canonical-bytes payload)) (string (can/canonical-bytes payload)))
      (let [before (get (led/verify-chain tmp) :objects)
            r (led/append-record-if-new tmp 1 payload)]
        (check "re-append is a dedup (not appended)" (get r :appended) false)
        (check "dedup leaves object count unchanged"
               (get (led/verify-chain tmp) :objects) before)))
    # --- predecessor continuity (second record links to the first) ---
    (let [payload2 {:ref "content2.txt"
                    :oid (string "sha256:" (demo/file-sha256 (string tmp "/content2.txt")))
                    :bytes (demo/file-bytes (string tmp "/content2.txt"))}
          r2 (led/append-record-if-new tmp 1 payload2)
          chain (led/read-chain tmp)
          rec1 (get chain 1)
          rec2 (get chain 2)]
      (check "second append appends" (get r2 :appended) true)
      (check "second record sequence is 2" (get rec2 :sequence) 2)
      (check "second record prev-hash links to first entry-hash"
             (get rec2 :prev-hash) (get rec1 :entry-hash))
      (check "first record prev-hash links to genesis entry-hash"
             (get rec1 :prev-hash) (get (get chain 0) :entry-hash))
      (let [v (led/verify-chain tmp)]
        (check "scratch chain verifies" (get v :verified) true)
        (check "scratch chain has 3 objects" (get v :objects) 3)
        (check "scratch chain has no failures" (length (get v :failures)) 0)))
    # --- isolated replay (scratch only; production untouched) ---
    (let [r (rep/replay tmp)]
      (check "scratch replay is identical" (get r :identical) true)
      (check "scratch replay has 3 objects" (get r :objects) 3)
      (check "scratch replay has no mismatches" (length (get r :mismatches)) 0)
      (check "scratch replay head matches ledger head"
             (get r :head) (get (led/head tmp) :entry-hash)))
    (check "production head unchanged" (get (led/head prod-dir) :entry-hash) prod-before)
    (check "scratch head differs from production head"
           (not= (get (led/head tmp) :entry-hash) prod-before) true)
    (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
    (os/exit (if (= failed 0) 0 1))))
