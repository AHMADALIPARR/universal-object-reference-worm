# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-jit-ledger.janet — reference
# equivalence tests for K30 (jit-ledger.janet).
#
# References:
#  R1 — src/snapkitty/lisp/jit-ledger.cljs: the event
#       record, the 8 gates, the query fns, the JSONL
#       field set, the stats shape, and the in-file
#       run-ledger-tests (event creation, serialization,
#       queries, stats on an empty ledger).
#  R2 — audit/kernels.md K30: the signing serialization
#       writes into Buffer.alloc 0 (broken as written);
#       rand-int event ids exceed the safe-integer range.
#  R3 — FIPS 180-4: SHA-256("abc") =
#       ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad.
#
# Hashing is real (the repo's worm_sha256 module).
# Signing is a deterministic stub: sign-fn is SHA-256 of
# (serialized bytes + private key); verify-fn recomputes
# it. No real Ed25519 is claimed here.
#
# Run: janet test-jit-ledger.janet
#      (from kernels/constraints/).

(import ./jit-ledger :as l)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn buf-bytes [buf a b]
  (tuple ;(map (fn [x] x) (slice buf a b))))

# --- deterministic stubs ---

(defn make-id-gen [start]
  (let [counter @[start]]
    (fn [] (let [id (get counter 0)]
             (put counter 0 (+ id 1))
             id))))

(defn fixed-clock [ms]
  (fn [] ms))

(defn stub-sign [bytes private-key]
  # Deterministic stub signature: SHA-256 of bytes + key.
  (l/sha256-hex (string bytes private-key)))

(defn stub-verify [bytes signature-bytes public-key]
  # Accepts exactly the signature stub-sign would make
  # with "priv-1" for actor "actor-1" (pubkey "pub-1").
  (and (= public-key "pub-1")
       (= (l/hex-encode signature-bytes)
          (l/sha256-hex (string bytes "priv-1")))))

(defn stub-get-key [actor]
  (if (= actor "actor-1") "pub-1" nil))

(def proof-cert {:proof-id 1 :theorems-covered 0x0F})

(defn make-signed-event [&opt id clock-ms]
  (let [event (l/create-compilation-event
                "abc" proof-cert (buffer "BC") (buffer "N") "x86_64"
                "actor-1"
                (make-id-gen (or id 1)) (fixed-clock (or clock-ms 1000)))]
    (l/sign-compilation-event event "priv-1" stub-sign)))

(defn main [& args]
  # --- hashing is real (R3) ---
  (check "sha256-abc"
         (l/sha256-hex "abc")
         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  (check "sha256-empty"
         (l/sha256-hex "")
         "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
  (check "hex-roundtrip"
         (l/hex-encode (l/hex-decode "00ff10ab")) "00ff10ab")

  # --- event creation ---
  (let [event (l/create-compilation-event
                "abc" proof-cert (buffer "BC") (buffer "N") "x86_64"
                "actor-1" (make-id-gen 41) (fixed-clock 7777))]
    (check "event-id-monotonic" (event :event-id) 41)
    (check "event-timestamp" (event :timestamp) 7777)
    (check "event-source-hash" (event :source-hash)
           "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    (check "event-bytecode-hash" (event :bytecode-hash)
           (l/sha256-hex (buffer "BC")))
    (check "event-native-hash" (event :native-code-hash)
           (l/sha256-hex (buffer "N")))
    (check "event-proof-id" (event :proof-id) 1)
    (check "event-theorems" (event :theorems-covered) 15)
    (check "event-status" (event :status) :compiled)
    (check "event-generation" (event :generation) 0)
    (check "event-signature-empty" (event :actor-signature) "")
    (check "event-compile-time-zero" (event :compile-time-ns) 0))
  # Default id-gen is a module counter: two events differ.
  (let [e1 (l/create-compilation-event "a" proof-cert (buffer "B")
                                       (buffer "N") "x86_64" "actor-1")
        e2 (l/create-compilation-event "a" proof-cert (buffer "B")
                                       (buffer "N") "x86_64" "actor-1")]
    (check "default-ids-increase" (> (e2 :event-id) (e1 :event-id)) true))

  # --- signing serialization (D1: real 160-byte buffer) ---
  (let [event (make-signed-event 1 1000)
        buf (l/serialize-event-for-signing event)]
    (check "serial-length" (length buf) 160)
    (check "serial-event-id" (buf-bytes buf 0 8) [1 0 0 0 0 0 0 0])
    (check "serial-timestamp" (buf-bytes buf 8 16) [232 3 0 0 0 0 0 0])
    (check "serial-source-hash" (buf-bytes buf 16 48)
           (tuple ;(map (fn [x] x)
                        (l/hex-decode
                          "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))))
    (check "serial-bytecode-hash" (buf-bytes buf 48 80)
           (tuple ;(map (fn [x] x)
                        (l/hex-decode (l/sha256-hex (buffer "BC"))))))
    (check "serial-proof-id" (buf-bytes buf 80 84) [1 0 0 0])
    (check "serial-theorems" (buf-bytes buf 84 88) [15 0 0 0])
    (check "serial-native-hash" (buf-bytes buf 88 120)
           (tuple ;(map (fn [x] x)
                        (l/hex-decode (l/sha256-hex (buffer "N"))))))
    (check "serial-target" (buf-bytes buf 120 136)
           [120 56 54 95 54 52 0 0 0 0 0 0 0 0 0 0])
    (check "serial-compile-time" (buf-bytes buf 136 144)
           [0 0 0 0 0 0 0 0])
    (check "serial-actor" (buf-bytes buf 144 160)
           [97 99 116 111 114 45 49 0 0 0 0 0 0 0 0 0])
    # The signature is deterministic and verifies.
    (check "sign-deterministic"
           (event :actor-signature)
           (l/sha256-hex (string (l/serialize-event-for-signing
                                   (merge event {:actor-signature ""}))
                                 "priv-1"))))

  # --- 8-gate append: success path ---
  (let [ledger (l/make-ledger)
        event (make-signed-event 1 1000)
        result (l/append-compilation-to-ledger!
                 event ledger stub-verify stub-get-key)]
    (check "append-success" (result :success?) true)
    (check "append-generation" (result :ledger-generation) 1)
    (check "append-errors" (result :errors) [])
    (check "append-entry-hash"
           (result :ledger-entry-hash)
           (l/sha256-hex
             (l/serialize-event-for-signing
               (merge event {:generation 1 :status :verified}))))
    (check "ledger-generation-after" ((l/ledger-state ledger) :generation) 1)
    (check "ledger-entries" (length (l/get-all-entries ledger)) 1)
    (let [stored (get (l/get-all-entries ledger) 0)]
      (check "stored-generation" (stored :generation) 1)
      (check "stored-status" (stored :status) :verified)))

  # --- 8-gate append: each gate failing ---
  (let [ledger (l/make-ledger)
        unsigned (l/create-compilation-event
                   "abc" proof-cert (buffer "BC") (buffer "N") "x86_64"
                   "actor-1" (make-id-gen 1) (fixed-clock 1000))]
    (check "gate-1-unsigned"
           (l/append-compilation-to-ledger!
             unsigned ledger stub-verify stub-get-key)
           {:success? false :ledger-generation 0
            :ledger-entry-hash (string/repeat "0" 64)
            # An unsigned event also fails gate 7: the empty
            # signature cannot verify.
            :errors ["Event not signed" "Actor signature invalid"]}))
  (check "gate-2-source-hash"
         ((l/append-compilation-to-ledger!
            (merge (make-signed-event 2 1000) {:source-code "tampered"})
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["Source hash mismatch"])
  (check "gate-3-bytecode-hash"
         ((l/append-compilation-to-ledger!
            (merge (make-signed-event 3 1000) {:bytecode (buffer "XX")})
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["Bytecode hash mismatch"])
  (check "gate-4-native-hash"
         ((l/append-compilation-to-ledger!
            (merge (make-signed-event 4 1000) {:native-code (buffer "XX")})
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["Native code hash mismatch"])
  (check "gate-5-no-proof"
         ((l/append-compilation-to-ledger!
            (let [e (l/create-compilation-event
                      "abc" {:proof-id 0 :theorems-covered 0}
                      (buffer "BC") (buffer "N") "x86_64" "actor-1"
                      (make-id-gen 5) (fixed-clock 1000))]
              (l/sign-compilation-event e "priv-1" stub-sign))
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["No proof certificate"])
  (check "gate-6-generation-nonzero"
         ((l/append-compilation-to-ledger!
            (merge (make-signed-event 6 1000) {:generation 1})
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["Generation counter not zero at append"])
  (check "gate-7-bad-signature"
         ((l/append-compilation-to-ledger!
            (let [e (l/create-compilation-event
                      "abc" proof-cert (buffer "BC") (buffer "N") "x86_64"
                      "actor-1" (make-id-gen 7) (fixed-clock 1000))]
              (l/sign-compilation-event e "priv-2" stub-sign))
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["Actor signature invalid"])
  (check "gate-7-unknown-actor"
         ((l/append-compilation-to-ledger!
            (let [e (l/create-compilation-event
                      "abc" proof-cert (buffer "BC") (buffer "N") "x86_64"
                      "nobody" (make-id-gen 8) (fixed-clock 1000))]
              (l/sign-compilation-event e "priv-1" stub-sign))
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["Actor signature invalid"])
  (let [ledger (l/make-ledger)]
    (l/seal-ledger! ledger)
    (check "gate-8-sealed"
           ((l/append-compilation-to-ledger!
              (make-signed-event 9 1000) ledger stub-verify stub-get-key)
            :errors)
           ["Ledger is sealed (no more appends)"]))
  # Several gates failing at once accumulate in gate order.
  (check "gates-accumulate-in-order"
         ((l/append-compilation-to-ledger!
            (l/create-compilation-event
              "abc" {:proof-id 0 :theorems-covered 0}
              (buffer "BC") (buffer "N") "x86_64" "actor-1"
              (make-id-gen 10) (fixed-clock 1000))
            (l/make-ledger) stub-verify stub-get-key) :errors)
         ["Event not signed" "No proof certificate"
          "Actor signature invalid"])

  # --- queries ---
  (let [ledger (l/make-ledger)]
    (l/append-compilation-to-ledger!
      (make-signed-event 11 1000) ledger stub-verify stub-get-key)
    (let [e2 (l/create-compilation-event
               "abc" {:proof-id 2 :theorems-covered 3}
               (buffer "BC") (buffer "N") "aarch64" "actor-2"
               (make-id-gen 12) (fixed-clock 2000))]
      (l/append-compilation-to-ledger!
        (l/sign-compilation-event e2 "priv-1" stub-sign)
        ledger
        (fn [b s k] (= (l/hex-encode s)
                       (l/sha256-hex (string b "priv-1"))))
        (fn [a] "pub-1")))
    (check "query-by-id-found"
           ((l/get-compilation-by-id ledger 11) :actor) "actor-1")
    (check "query-by-id-missing" (l/get-compilation-by-id ledger 99) nil)
    (check "query-by-actor-count"
           (length (l/get-compilations-by-actor ledger "actor-1")) 1)
    (check "query-by-actor-empty"
           (l/get-compilations-by-actor ledger "nobody") [])
    (check "query-by-proof"
           (length (l/get-compilations-by-proof ledger 2)) 1)
    (check "query-since-gen-0"
           (length (l/get-compilations-since-generation ledger 0)) 2)
    (check "query-since-gen-1"
           (length (l/get-compilations-since-generation ledger 1)) 1)
    (check "query-since-gen-2"
           (l/get-compilations-since-generation ledger 2) []))

  # --- mark executed + rollback ---
  (check "mark-executed"
         (l/mark-compilation-executed (l/make-ledger) 11 {:ok true})
         {:event-id 11 :status :executed :execution-result {:ok true}})
  (let [ledger (l/make-ledger)]
    (l/append-compilation-to-ledger!
      (make-signed-event 21 1000) ledger stub-verify stub-get-key)
    (let [e2 (l/create-compilation-event
               "abc" proof-cert (buffer "BC") (buffer "N") "x86_64"
               "actor-1" (make-id-gen 22) (fixed-clock 2000))]
      (l/append-compilation-to-ledger!
        (l/sign-compilation-event e2 "priv-1" stub-sign)
        ledger stub-verify stub-get-key))
    (check "rollback"
           (l/rollback-compilations-after-generation ledger 1)
           {:rolled-back-count 1
            :rollback-markers [{:type :rollback-marker
                                :rolled-back-event-id 22
                                :original-generation 2
                                :rollback-generation 1}]
            :new-current-generation 1})
    (check "rollback-nothing"
           (l/rollback-compilations-after-generation ledger 2)
           {:rolled-back-count 0 :rollback-markers []
            :new-current-generation 2}))

  # --- proof linking ---
  (let [ledger (l/make-ledger)
        res (l/link-proof-certificate-to-ledger!
              ledger {:theorem-id 5 :proof-hash "ph"
                      :theorems-covered 15 :signature "sig"} 3)]
    (check "link-success" (res :success?) true)
    (check "link-entry"
           (get (l/get-all-entries ledger) 0)
           {:type :proof-certificate-seal :theorem-id 5 :proof-hash "ph"
            :theorems-covered 15 :generation 3 :signature "sig"}))

  # --- JSONL codec ---
  (let [event (merge (make-signed-event 31 1000)
                     {:generation 1 :status :verified
                      :compile-time-ns 500})
        line (l/serialize-ledger-entry event)
        back (l/deserialize-ledger-entry line)]
    (check "jsonl-has-event-id"
           (not (nil? (string/find "\"event-id\":31" line))) true)
    (check "jsonl-has-status"
           (not (nil? (string/find "\"status\":\"verified\"" line))) true)
    (check "jsonl-roundtrip-id" (back :event-id) 31)
    (check "jsonl-roundtrip-timestamp" (back :timestamp) 1000)
    (check "jsonl-roundtrip-source-hash" (back :source-hash)
           (event :source-hash))
    (check "jsonl-roundtrip-bytecode-hash" (back :bytecode-hash)
           (event :bytecode-hash))
    (check "jsonl-roundtrip-native-hash" (back :native-code-hash)
           (event :native-code-hash))
    (check "jsonl-roundtrip-proof" (back :proof-id) 1)
    (check "jsonl-roundtrip-theorems" (back :theorems-covered) 15)
    (check "jsonl-roundtrip-arch" (back :target-arch) "x86_64")
    (check "jsonl-roundtrip-time" (back :compile-time-ns) 500)
    (check "jsonl-roundtrip-actor" (back :actor) "actor-1")
    (check "jsonl-roundtrip-sig" (back :actor-signature)
           (event :actor-signature))
    (check "jsonl-roundtrip-status" (back :status) :verified)
    (check "jsonl-roundtrip-gen" (back :generation) 1)
    # D5: source/bytecode/native-code are dropped by the codec.
    (check "jsonl-drops-source" (back :source-code) nil)
    (check "jsonl-drops-bytecode" (back :bytecode) nil)
    (check "jsonl-drops-native" (back :native-code) nil))
  (check "json-escape"
         (l/json-escape "a\"b\\c\nd") "a\\\"b\\\\c\\nd")
  (let [ledger (l/make-ledger)]
    (l/append-compilation-to-ledger!
      (make-signed-event 41 1000) ledger stub-verify stub-get-key)
    (let [e2 (l/create-compilation-event
               "abc" proof-cert (buffer "BC") (buffer "N") "x86_64"
               "actor-1" (make-id-gen 42) (fixed-clock 2000))]
      (l/append-compilation-to-ledger!
        (l/sign-compilation-event e2 "priv-1" stub-sign)
        ledger stub-verify stub-get-key))
    (let [lines (string/split "\n" (l/export-ledger-as-jsonl ledger))]
      (check "jsonl-export-lines" (length lines) 2)
      (check "jsonl-export-first-id"
             (not (nil? (string/find "\"event-id\":41" (get lines 0)))) true)
      (check "jsonl-export-second-id"
             (not (nil? (string/find "\"event-id\":42" (get lines 1)))) true)))

  # --- statistics ---
  (let [ledger (l/make-ledger)]
    (check "stats-empty"
           (l/export-ledger-statistics ledger)
           {:total-compilations 0 :total-compile-time-ns 0
            :avg-compile-time-ns 0
            :by-actor {} :by-proof {} :by-architecture {}
            :ledger-generation 0 :sealed? false})
    (let [e1 (merge (make-signed-event 51 1000) {:compile-time-ns 100})
          e2 (merge (make-signed-event 52 2000)
                    {:compile-time-ns 300})]
      (l/append-compilation-to-ledger!
        (l/sign-compilation-event e1 "priv-1" stub-sign)
        ledger stub-verify stub-get-key)
      (let [e2b (l/create-compilation-event
                  "abc" {:proof-id 2 :theorems-covered 3}
                  (buffer "BC") (buffer "N") "aarch64" "actor-2"
                  (make-id-gen 52) (fixed-clock 2000))]
        (l/append-compilation-to-ledger!
          (l/sign-compilation-event (merge e2b {:compile-time-ns 300})
                                    "priv-1" stub-sign)
          ledger
          (fn [b s k] (= (l/hex-encode s)
                         (l/sha256-hex (string b "priv-1"))))
          (fn [a] "pub-1"))))
    (let [stats (l/export-ledger-statistics ledger)]
      (check "stats-total" (stats :total-compilations) 2)
      (check "stats-total-time" (stats :total-compile-time-ns) 400)
      (check "stats-avg" (stats :avg-compile-time-ns) 200)
      (check "stats-by-actor" (stats :by-actor)
             {"actor-1" 1 "actor-2" 1})
      (check "stats-by-proof" (stats :by-proof) {1 1 2 1})
      (check "stats-by-arch" (stats :by-architecture)
             {"x86_64" 1 "aarch64" 1})
      (check "stats-generation" (stats :ledger-generation) 2)
      (check "stats-sealed" (stats :sealed?) false)))

  # --- end-to-end pipeline ---
  (let [ledger (l/make-ledger)
        timer-state @[1000]
        timer (fn [] (let [t (get timer-state 0)]
                       (put timer-state 0 (+ t 500))
                       t))
        deps {:compile-fn (fn [src cert target]
                            {:bytecode (buffer "BC")
                             :native-code (buffer "N")})
              :sign-fn stub-sign
              :verify-fn stub-verify
              :get-public-key-fn stub-get-key
              :id-gen (make-id-gen 61)
              :clock-fn (fixed-clock 5000)
              :timer-fn timer}
        result (l/compile-and-seal-to-ledger!
                 "abc" proof-cert "x86_64" "actor-1" "priv-1"
                 ledger deps)]
    (check "pipeline-success" (result :success?) true)
    (check "pipeline-generation" (result :ledger-generation) 1)
    (check "pipeline-event-id" ((result :compilation-event) :event-id) 61)
    (check "pipeline-compile-time"
           ((result :compilation-event) :compile-time-ns) 500)
    (check "pipeline-timestamp"
           ((result :compilation-event) :timestamp) 5000)
    (check "pipeline-ledger-size" (length (l/get-all-entries ledger)) 1))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
