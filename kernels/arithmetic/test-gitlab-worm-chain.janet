# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-gitlab-worm-chain.janet — reference
# equivalence tests for K64 (gitlab-worm-chain.janet).
#
# References:
#  R1 — backend/gitlab/worm-chain.mjs: wormSeal (hash
#       input "prev:ts:json(data)", 64-zero genesis,
#       JSONL append) and readWorm (last `limit` entries,
#       newest-first). Hashes are pinned against the
#       system sha256sum oracle, not against the JS file.
#  R2 — audit/kernels.md K64 points 7 and 13: the ...data
#       overwrite and the restart fork, both fixed here
#       (D1, D2) and asserted below.
#
# Run: janet test-gitlab-worm-chain.janet
#      (from kernels/arithmetic/).

(import ./gitlab-worm-chain :as wc)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(def genesis (string/repeat "0" 64))

(defn main [& args]
  (check "genesis is 64 zeroes" wc/genesis-prev genesis)
  (check "genesis length" (length wc/genesis-prev) 64)
  (check "default read limit" wc/default-read-limit 20)

  # --- worm-seal! (R1) ---
  (let [chain (wc/chain-new)
        e1 (wc/worm-seal! chain {:event "GITLAB_WEBHOOK" :pipeline "code-review"} 1700000000000)]
    # SHA-256("<64 zeroes>:1700000000000:{\"event\":\"GITLAB_WEBHOOK\",\"pipeline\":\"code-review\"}").
    (check "seal 1 hash" (e1 :this-hash)
           "9984965d1acac9fac86f3b7e30efde408e15eb5edb7c27870d794765478039e4")
    (check "seal 1 prev" (e1 :prev-hash) genesis)
    (check "seal 1 ts" (e1 :ts) 1700000000000)
    (check "seal 1 data kept" (e1 :event) "GITLAB_WEBHOOK")
    (check "chain prev advanced" (chain :prev-hash) (e1 :this-hash))
    (let [e2 (wc/worm-seal! chain {:event "PUSH"} 1700000000001)]
      # SHA-256("<h1>:1700000000001:{\"event\":\"PUSH\"}").
      (check "seal 2 hash" (e2 :this-hash)
             "afe97c799275daf8135fcde1f34256b34f5c91f69fad0180bc2a79d968d7db7b")
      (check "seal 2 prev is seal 1" (e2 :prev-hash) (e1 :this-hash))
      (check "chain has 2 entries" (length (chain :entries)) 2)))

  # --- D1: data cannot overwrite seal fields (R2) ---
  (let [chain (wc/chain-new)
        e1 (wc/worm-seal! chain {:event "GITLAB_WEBHOOK" :pipeline "code-review"} 1700000000000)
        e2 (wc/worm-seal! chain {:event "PUSH" :ts 999 :prev-hash "forged" :this-hash "forged"} 1700000000002)]
    (check "colliding ts loses" (e2 :ts) 1700000000002)
    (check "colliding prev-hash loses" (e2 :prev-hash) (e1 :this-hash))
    (check "colliding this-hash loses" (e2 :this-hash)
           "ab6a6e8ed63fb1aa5c3d08676084a6042bf65d5265cc32d75b6f6384eaf1aeb2")
    (check "colliding data kept" (e2 :event) "PUSH")
    # The stored entry no longer recomputes: its hash was
    # computed over the pre-overwrite data, so verify flags
    # it — the overwrite is detectable, not silent.
    (check "verify flags colliding entry"
           (wc/verify-chain (chain :entries))
           {:valid false :errors ["entry 1: this_hash mismatch"]}))

  # --- read-worm (R1; D7) ---
  (let [chain (wc/chain-new)]
    (check "read empty chain" (wc/read-worm chain) [])
    (wc/worm-seal! chain {:n 1} 1000)
    (wc/worm-seal! chain {:n 2} 1001)
    (wc/worm-seal! chain {:n 3} 1002)
    (check "read newest-first"
           (tuple ;(map (fn [e] (e :n)) (wc/read-worm chain)))
           [3 2 1])
    (check "read limit 2"
           (tuple ;(map (fn [e] (e :n)) (wc/read-worm chain 2)))
           [3 2])
    (check "read limit over size"
           (tuple ;(map (fn [e] (e :n)) (wc/read-worm chain 99)))
           [3 2 1])
    (check "read limit 0" (wc/read-worm chain 0) []))

  # --- verify-chain (D3) ---
  (let [chain (wc/chain-new)]
    (wc/worm-seal! chain {:event "GITLAB_WEBHOOK" :pipeline "code-review"} 1700000000000)
    (wc/worm-seal! chain {:event "PUSH"} 1700000000001)
    (check "verify good chain" (wc/verify-chain (chain :entries)) {:valid true :errors []})
    (check "verify empty chain" (wc/verify-chain []) {:valid true :errors []})
    (let [tampered (array ;(chain :entries))]
      (put tampered 1 (struct ;(kvs (get tampered 1)) :prev-hash genesis))
      (check "verify broken linkage"
             (wc/verify-chain tampered)
             {:valid false
              :errors ["entry 1: prev_hash linkage broken"
                       "entry 1: this_hash mismatch"]}))
    (let [tampered (array ;(chain :entries))]
      (put tampered 0 (struct ;(kvs (get tampered 0)) :event "FORGED"))
      (check "verify tampered data"
             (wc/verify-chain tampered)
             {:valid false :errors ["entry 0: this_hash mismatch"]})))

  # --- chain-restore fixes the restart fork (R2; D2) ---
  (let [chain (wc/chain-new)]
    (wc/worm-seal! chain {:event "GITLAB_WEBHOOK" :pipeline "code-review"} 1700000000000)
    (wc/worm-seal! chain {:event "PUSH"} 1700000000001)
    (let [restored (wc/chain-restore (chain :entries))
          e3 (wc/worm-seal! restored {:event "AFTER-RESTART"} 1700000000002)]
      (check "restored prev continues the chain" (e3 :prev-hash)
             "afe97c799275daf8135fcde1f34256b34f5c91f69fad0180bc2a79d968d7db7b")
      (check "restored chain verifies"
             (wc/verify-chain (restored :entries)) {:valid true :errors []}))
    (let [empty-restored (wc/chain-restore [])]
      (check "restore empty starts at genesis" (empty-restored :prev-hash) genesis)))

  # --- append-fn receives the JSONL line (R1) ---
  (let [lines @[]
        chain (wc/chain-new (fn [line] (array/push lines line)))
        e (wc/worm-seal! chain {:event "PUSH"} 1700000000001)]
    (check "one line appended" (length lines) 1)
    (check "appended line is entry json + newline"
           (get lines 0) (string (wc/entry-json e) "\n")))

  # --- entry-json (R1; D5) ---
  (check "entry json sorted keys"
         (wc/entry-json {:b 1 :a "x"})
         "{\"a\":\"x\",\"b\":1}")

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
