# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-worm-seal.janet — reference
# equivalence tests for K41 (WORM ledger seal/verify).
#
# References:
#  R1 — governance/worm-chain.mjs: sealEvent / sha256 /
#       verifyChain (stub) / load genesis head.
#  R2 — orchestrator/shadow/runtime/bob-bridge/index.mjs:
#       wormSeal.
#  R3 — orchestrator/shadow/runtime/benevolent-worm/
#       index.mjs: auditArenaChain / verify / sealReport.
#  R4 — FIPS 180-4 SHA-256 vectors (empty, "abc").
#
# Run: janet test-worm-seal.janet (from kernels/arithmetic/).

(import ./worm-seal :as w)
(import ./djb2 :as djb2)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- SHA-256 is real (R4) ---
  (check "sha256-empty"
         (w/sha256 "")
         "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
  (check "sha256-abc"
         (w/sha256 "abc")
         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  # --- JSON encoder: key order is the seal contract (D2) ---
  (check "encode-order"
         (w/encode-object [["agent" "BOB"] ["action" "seal"] ["prev" "x"]])
         "{\"agent\":\"BOB\",\"action\":\"seal\",\"prev\":\"x\"}")
  (check "encode-nested"
         (w/json-encode {:b 1 :a "x"})
         "{\"a\":\"x\",\"b\":1}")
  (check "encode-escape"
         (w/json-encode "a\"b\\c\nd")
         "\"a\\\"b\\\\c\\nd\"")
  (check "encode-array" (w/json-encode [1 "two" true nil]) "[1,\"two\",true,null]")
  # --- governance seal: seal + sha recomputed from content ---
  (let [entry (w/seal-governance-event "AHMAD-BOT" "crawl" {:repos 3}
                                       "2026-11-27T00:00:00.000Z"
                                       w/genesis-head)
        content (w/governance-content "AHMAD-BOT" "crawl" {:repos 3}
                                      "2026-11-27T00:00:00.000Z"
                                      w/genesis-head)]
    (check "gov-seal-matches-djb2" (entry :seal) (djb2/djb2 content))
    (check "gov-sha-matches-sha256" (entry :sha) (w/sha256 content))
    (check "gov-prev" (entry :prev) w/genesis-head))
  # Determinism: same inputs, same seal and sha.
  (let [a (w/seal-governance-event "A" "x" {} "t" w/genesis-head)
        b (w/seal-governance-event "A" "x" {} "t" w/genesis-head)]
    (check "gov-deterministic-seal" (a :seal) (b :seal))
    (check "gov-deterministic-sha" (a :sha) (b :sha)))
  # --- governance chain: append + genuine verify (D3) ---
  (let [chain (w/new-governance-chain)]
    (check "genesis-head" (chain :head) "GENESIS:b1ada656-worm-1e")
    (let [e1 (w/append-governance! chain "AHMAD-BOT" "crawl" {:repos 1} "t1")
          e2 (w/append-governance! chain "BOB" "reason" {:avg 0.5} "t2")]
      (check "chain-head-is-last-seal" (chain :head) (e2 :seal))
      (check "chain-link" (e2 :prev) (e1 :seal))
      (let [v (w/verify-governance-chain chain)]
        (check "verify-valid" (v :valid) true)
        (check "verify-length" (v :length) 2)
        (check "verify-last-seal" (v :last-seal) (e2 :seal))
        (check "verify-broken-nil" (v :broken) nil))
      # Tamper with the sha of entry 1: verify must fail
      # at index 1 with the recomputed value.
      (put (get (chain :entries) 1) :sha "00")
      (let [v (w/verify-governance-chain chain)]
        (check "tamper-invalid" (v :valid) false)
        (check "tamper-index" ((v :broken) :index) 1)
        (check "tamper-got" ((v :broken) :got-sha) "00"))
      # Tamper with the prev linkage instead: caught too.
      (put (get (chain :entries) 1) :sha (e2 :sha))
      (put (get (chain :entries) 1) :prev "forged")
      (let [v (w/verify-governance-chain chain)]
        (check "link-invalid" (v :valid) false)
        (check "link-index" ((v :broken) :index) 1))))
  # Empty chain verifies (length 0, last seal = genesis).
  (let [v (w/verify-governance-chain (w/new-governance-chain))]
    (check "empty-valid" (v :valid) true)
    (check "empty-length" (v :length) 0)
    (check "empty-last-seal" (v :last-seal) w/genesis-head))
  # --- BOB arena chain: seal + audit (R2/R3) ---
  (let [e1 (w/bob-seal [["agent" "BOB"] ["avg_gravity" 0.5]] w/bob-genesis 1000)
        e2 (w/bob-seal [["agent" "BOB"] ["avg_gravity" 0.7]] (e1 :hash) 2000)
        audit (w/audit-arena-chain [e1 e2] w/bob-genesis)]
    (check "bob-hash-is-sha256"
           (e1 :hash) (w/sha256 (w/bob-content [["agent" "BOB"] ["avg_gravity" 0.5]] w/bob-genesis)))
    (check "audit-valid" (audit :valid) true)
    (check "audit-length" (audit :length) 2)
    (check "audit-last-seal" (audit :last-seal) (e2 :hash))
    # Tamper: the audit must report the broken index.
    (let [bad (w/audit-arena-chain [e1 {:hash "00" :ts 2000
                                        :data [["agent" "BOB"] ["avg_gravity" 0.7]]}]
                                   w/bob-genesis)]
      (check "audit-tamper-invalid" (bad :valid) false)
      (check "audit-tamper-index" ((bad :broken) :index) 1)))
  # Empty arena chain: valid, length 0, last seal ARENA_GENESIS.
  (let [audit (w/audit-arena-chain [])]
    (check "audit-empty-valid" (audit :valid) true)
    (check "audit-empty-last" (audit :last-seal) "ARENA_GENESIS"))
  # --- joint seal (R3) ---
  (let [j1 (w/joint-seal "aaa" "bbb" "t" 3 3)
        j2 (w/joint-seal "aaa" "bbb" "t" 3 3)
        j3 (w/joint-seal "aaa" "bbb" "t" 2 3)]
    (check "joint-deterministic" j1 j2)
    (check "joint-differs-on-checks" (not= j1 j3) true)
    (check "joint-is-sha256" j1 (w/sha256 (w/encode-object
      [["arena_seal" "aaa"] ["grisp_seal" "bbb"] ["ts" "t"]
       ["checks_passed" 3] ["checks_total" 3]]))))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
