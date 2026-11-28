# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# test-uorw-chain.janet — smoke test for the UORW v1 C11
# hash-chain Janet binding (uorw_chain.so).
#
# Run from uorw/c11/:
#   ~/workspace/.tools/janet-src/build/janet test-uorw-chain.janet
(import ./uorw_chain :as c)

(var passed 0)
(var failed 0)

(defn check [name ok]
  (if ok
    (do (++ passed) (print (string "PASS " name)))
    (do (++ failed) (print (string "FAIL " name)))))

(defn check-err [name f]
  (let [ok (try (do (f) false)
                ([e] true))]
    (check name ok)))

(defn main [& args]
  (check "envelope size is 113" (= (c/uorw-envelope-size) 113))
  (let [cid (c/uorw-chain-id)]
    (check "chain id is 32 bytes" (= (length cid) 32))
    (check "chain id is deterministic"
           (= (string (c/uorw-chain-id)) (string (c/uorw-chain-id))))
    (let [zeros (buffer/new-filled 32 0)
          h1 (c/uorw-entry-hash cid 0 0 zeros zeros)
          h2 (c/uorw-entry-hash cid 0 0 zeros zeros)
          h3 (c/uorw-entry-hash cid 1 0 zeros zeros)
          h4 (c/uorw-entry-hash cid 0 1 zeros zeros)]
      (check "entry hash is 64-char hex"
             (and (= (length h1) 64)
                  (peg/match '(* (some (range "09" "af" "AF")) -1) h1)))
      (check "entry hash is deterministic" (= h1 h2))
      (check "entry hash changes with sequence" (not= h1 h3))
      (check "entry hash changes with kind" (not= h1 h4))))
  (check-err "kind 11 errors"
             (fn [] (c/uorw-entry-hash (c/uorw-chain-id) 0 11
                                       (buffer/new-filled 32 0)
                                       (buffer/new-filled 32 0))))
  (check-err "short chain-id errors"
             (fn [] (c/uorw-entry-hash @"short" 0 0
                                       (buffer/new-filled 32 0)
                                       (buffer/new-filled 32 0))))
  (check-err "negative sequence errors"
             (fn [] (c/uorw-entry-hash (c/uorw-chain-id) -1 0
                                       (buffer/new-filled 32 0)
                                       (buffer/new-filled 32 0))))
  (print (string "CHAIN TESTS " passed "/" (+ passed failed) " PASS"))
  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
