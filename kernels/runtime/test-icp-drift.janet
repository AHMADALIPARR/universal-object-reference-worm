# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-icp-drift.janet — reference
# equivalence tests for K48 (ICP state-drift detection).
#
# References:
#  R1 — governance/agents/icp-verifier.mjs: detectDrift,
#       verifyOnce.
#  R2 — audit/kernels.md K48 points 2/6 (the hash-of-hash
#       comparison and the ts-in-snapshot false positive).
#
# The hash function is injected: most tests use a trivial
# deterministic stub (hash = "h:" + input, so the drift
# logic itself is what is exercised); the SHA-256 tests
# use the repo's real worm_sha256 module.
#
# Run: janet test-icp-drift.janet (from kernels/runtime/).

(import ./icp-drift :as icp)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn stub-hash [s] (string "h:" s))

(defn snap []
  (icp/make-snapshot "http://localhost:4943" {:status "ok"} "broadcast" ["a" "b"]))

(defn main [& args]
  # --- detect-drift: the three outcomes (R1) ---
  (check "no-baseline" (icp/detect-drift nil "abc")
         {:drifted false :reason "no baseline"})
  (check "no-drift" (icp/detect-drift "abc" "abc") {:drifted false})
  (check "drift" (icp/detect-drift "abc" "def")
         {:drifted true :prev-hash "abc" :curr-hash "def"
          :reason "state hash mismatch"})
  # --- snapshot hash is canonical (D3): key order does
  # not matter, content does ---
  (let [a (icp/snapshot-hash (snap) stub-hash)
        b (icp/snapshot-hash {:dfx-canisters ["a" "b"] :canister-id "broadcast"
                             :replica-status {:status "ok"}
                             :replica "http://localhost:4943"} stub-hash)]
    (check "hash-canonical" a b)
    (check "hash-shape" (string/has-prefix? "h:" a) true))
  (let [changed (icp/snapshot-hash
                  (icp/make-snapshot "http://localhost:4943" {:status "down"}
                                     "broadcast" ["a" "b"])
                  stub-hash)]
    (check "hash-changes-on-content"
           (not= changed (icp/snapshot-hash (snap) stub-hash)) true))
  # --- verify-state: first run has no baseline (R1) ---
  (let [r (icp/verify-state nil (snap) stub-hash)]
    (check "first-run-verified" (r :status) :VERIFIED)
    (check "first-run-hash" (r :state-hash) (icp/snapshot-hash (snap) stub-hash)))
  # --- verify-state: identical snapshot, second run —
  # NO drift (the corrected kernel, D1a) ---
  (let [first (icp/verify-state nil (snap) stub-hash)
        prev (icp/new-state (first :state-hash) (snap) "t1" false)
        second (icp/verify-state prev (snap) stub-hash)]
    (check "second-run-verified" (second :status) :VERIFIED)
    (check "second-run-same-hash" (second :state-hash) (first :state-hash)))
  # --- verify-state: changed replica status → drift ---
  (let [first (icp/verify-state nil (snap) stub-hash)
        prev (icp/new-state (first :state-hash) (snap) "t1" false)
        changed-snap (icp/make-snapshot "http://localhost:4943" {:status "down"}
                                        "broadcast" ["a" "b"])
        r (icp/verify-state prev changed-snap stub-hash)]
    (check "drift-detected" (r :status) :DRIFT_DETECTED)
    (check "drift-flag" ((r :drift) :drifted) true)
    (check "drift-prev" ((r :drift) :prev-hash) (first :state-hash))
    (check "drift-curr" ((r :drift) :curr-hash) (r :state-hash)))
  # --- verify-state: changed canister list → drift ---
  (let [first (icp/verify-state nil (snap) stub-hash)
        prev (icp/new-state (first :state-hash) (snap) "t1" false)
        r (icp/verify-state
            prev
            (icp/make-snapshot "http://localhost:4943" {:status "ok"}
                               "broadcast" ["a" "b" "c"])
            stub-hash)]
    (check "drift-canisters" (r :status) :DRIFT_DETECTED))
  # --- verify-state: no replica → offline (R1) ---
  (check "offline" (icp/verify-state nil nil stub-hash) {:status :offline})
  # --- THE ORIGINAL BUG (D1a): ts inside the snapshot
  # makes the hash change every run, so the original
  # reports drift on the second run with NO state change ---
  (let [s1 (icp/snapshot-with-ts (snap) "2026-11-27T00:00:00.000Z")
        s2 (icp/snapshot-with-ts (snap) "2026-11-27T00:00:01.000Z")
        h1 (icp/snapshot-hash s1 stub-hash)
        h2 (icp/snapshot-hash s2 stub-hash)]
    (check "buggy-ts-hash-changes" (not= h1 h2) true)
    (check "buggy-ts-false-drift"
           ((icp/detect-drift h1 h2) :drifted) true))
  # --- the hash-of-hash shape (D1b): the original's
  # detect-drift-original agrees with the direct
  # comparison when the inputs are equal or differ, but
  # it hashes the hashes — the returned hashes are
  # hash-of-hash, not the stored/current hashes ---
  (check "original-no-drift"
         ((icp/detect-drift-original "abc" "abc" stub-hash) :drifted) false)
  (let [d (icp/detect-drift-original "abc" "def" stub-hash)]
    (check "original-drift" (d :drifted) true)
    (check "original-prev-is-hash-of-hash" (d :prev-hash) "h:abc")
    (check "original-curr-is-hash-of-hash" (d :curr-hash) "h:def"))
  # --- real SHA-256 (D2): the same logic over real hashes ---
  (let [r1 (icp/verify-state nil (snap) crypto/sha256)
        prev (icp/new-state (r1 :state-hash) (snap) "t1" false)
        r2 (icp/verify-state prev (snap) crypto/sha256)]
    (check "real-sha-verified" (r2 :status) :VERIFIED)
    (check "real-sha-64-hex" (length (r2 :state-hash)) 64))
  (let [r1 (icp/verify-state nil (snap) crypto/sha256)
        prev (icp/new-state (r1 :state-hash) (snap) "t1" false)
        r2 (icp/verify-state
             prev
             (icp/make-snapshot "https://ic0.app" {:status "ok"} "broadcast" ["a" "b"])
             crypto/sha256)]
    (check "real-sha-drift" (r2 :status) :DRIFT_DETECTED))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
