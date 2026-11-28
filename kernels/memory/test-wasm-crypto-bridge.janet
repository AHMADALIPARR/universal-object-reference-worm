# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-wasm-crypto-bridge.janet — reference
# equivalence tests for K28 (wasm-crypto-bridge.janet).
#
# References:
#  R1 — src/snapkitty/lisp/wasm-bridge.cljs: the ready
#       guard, the error-code message tables, the four-step
#       compile-with-proof-browser pipeline and its error
#       accumulation order.
#  R2 — audit/kernels.md K28: crypto runs in the WASM
#       module; the CLJS side only marshals buffers and
#       maps error codes 0/1/2.
#
# The stub WASM module below implements the injected
# interface with known vectors: blake3 of "hello" matches
# one digest only; ed25519 accepts one triple; the cert
# check accepts one 157-byte cert; the mutation gate
# accepts one event.
#
# Run: janet test-wasm-crypto-bridge.janet
#      (from kernels/memory/).

(import ./wasm-crypto-bridge :as w)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn pick [m keys]
  (let [out @{}]
    (each k keys (put out k (m k)))
    (table/to-struct out)))

(defn check-compile [name got want]
  # Compare every field except :bytecode by value, and the
  # bytecode by its string content (buffers compare by
  # identity in Janet).
  (check name [(string (got :bytecode)) (pick got [:status :proof-id
                                                   :blake3-verified?
                                                   :ed25519-verified?
                                                   :errors])]
         [(string (want :bytecode)) (pick want [:status :proof-id
                                                :blake3-verified?
                                                :ed25519-verified?
                                                :errors])]))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn buf-bytes [buf]
  (tuple ;(map (fn [x] x) buf)))

# --- stub WASM module (known vectors) ---

(def stub-digest-hello
  (let [b (buffer/new-filled 32 0)]
    (put b 0 0xB9) (put b 1 0x4D) (put b 2 0x27)
    b))

(defn stub-blake3-hash [input]
  # Returns the fixed digest for "hello", zeros otherwise.
  (if (= (string input) "hello")
    stub-digest-hello
    (buffer/new-filled 32 0)))

(defn stub-blake3-verify [payload expected]
  (if (and (= (string payload) "hello")
           (= (string expected) (string stub-digest-hello)))
    {:valid? true :error-code 0}
    (if (or (= (length payload) 0) (= (length expected) 0))
      {:valid? false :error-code 2}
      {:valid? false :error-code 1})))

(defn stub-ed25519-verify [message signature public-key]
  # The pipeline signs the source itself, so the message is
  # the source string ("hello" here).
  (if (and (= (string message) "hello")
           (= (string signature) "sig-1")
           (= (string public-key) "key-1"))
    {:valid? true :error-code 0}
    (if (or (= (length signature) 0) (= (length public-key) 0))
      {:valid? false :error-code 2}
      {:valid? false :error-code 1})))

(defn stub-validate-mutation [event-id generation source-hash
                               bytecode-hash native-code-hash
                               actor-signature]
  (if (and (= event-id 7) (= generation 4)
           (= (string actor-signature) "sig-1"))
    {:valid? true :error-code 255 :message "All checks passed"}
    {:valid? false :error-code 0 :message "Check 1 failed: target does not exist"}))

(defn stub-validate-cert [cert-bytes]
  (if (= (length cert-bytes) 157)
    {:valid? true :theorem-id 1 :theorems-covered 15
     :error-code 0 :message "Certificate valid"}
    {:valid? false :theorem-id 0 :theorems-covered 0
     :error-code 2 :message "Invalid input"}))

(def stub-wasm
  {:blake3-hash stub-blake3-hash
   :blake3-verify stub-blake3-verify
   :ed25519-verify stub-ed25519-verify
   :validate-mutation stub-validate-mutation
   :validate-proof-certificate stub-validate-cert})

(defn make-ready-bridge []
  (let [b (w/make-bridge)]
    (w/init-wasm! b (fn [] stub-wasm))
    b))

(defn stub-compile [source]
  {:bytecode (buffer "BC") :source source})

(def good-cert
  {:bytes (buffer/new-filled 157 0)
   :expected-source-digest stub-digest-hello
   :signature "sig-1"
   :public-key "key-1"})

(defn main [& args]
  # --- lifecycle ---
  (let [b (w/make-bridge)]
    (check "starts-not-ready" (w/bridge-ready? b) false)
    (check "status-not-ready" (w/bridge-status b) {:wasm-ready? false})
    (check-err "ensure-throws-when-not-ready"
               (fn [] (w/ensure-wasm-ready b))
               "WASM module not initialized")
    (check-err "blake3-throws-when-not-ready"
               (fn [] (w/blake3-verify b "hello" "x"))
               "WASM module not initialized")
    (check "init-returns-true" (w/init-wasm! b (fn [] stub-wasm)) true)
    (check "ready-after-init" (w/bridge-ready? b) true)
    (check "status-ready" (w/bridge-status b) {:wasm-ready? true}))
  (let [b (w/make-bridge)]
    (check-err "init-rethrows-loader-failure"
               (fn [] (w/init-wasm! b (fn [] (error "wasm load boom"))))
               "wasm load boom")
    (check "still-not-ready-after-failed-init" (w/bridge-ready? b) false))

  # --- marshalling ---
  (check "to-bytes-string" (buf-bytes (w/to-bytes "AB")) [65 66])
  (let [buf (buffer "AB")]
    (check "to-bytes-buffer-passthrough" (w/to-bytes buf) buf))
  (check "to-bytes-array" (buf-bytes (w/to-bytes [1 2 3])) [1 2 3])
  (check-err "to-bytes-rejects-number"
             (fn [] (w/to-bytes 42)) "Cannot convert input to bytes")

  # --- blake3 ---
  (let [b (make-ready-bridge)]
    (check "blake3-hash-hello"
           (buf-bytes (w/blake3-hash b "hello"))
           (let [t @[]]
             (array/push t 0xB9) (array/push t 0x4D) (array/push t 0x27)
             (for i 0 29 (array/push t 0))
             (tuple ;t)))
    (check "blake3-verify-match"
           (w/blake3-verify b "hello" stub-digest-hello)
           {:valid? true :error-code 0 :message "Digest match"})
    (check "blake3-verify-mismatch"
           (w/blake3-verify b "hello" (buffer/new-filled 32 9))
           {:valid? false :error-code 1 :message "Digest mismatch"})
    (check "blake3-verify-invalid"
           (w/blake3-verify b "" (buffer/new-filled 32 0))
           {:valid? false :error-code 2 :message "Invalid input"})
    (check "blake3-msg-unknown" (w/blake3-message 9) "Unknown error"))

  # --- ed25519 ---
  (let [b (make-ready-bridge)]
    (check "ed25519-valid"
           (w/ed25519-verify b "hello" "sig-1" "key-1")
           {:valid? true :error-code 0 :message "Signature valid"})
    (check "ed25519-invalid"
           (w/ed25519-verify b "hello" "sig-2" "key-1")
           {:valid? false :error-code 1 :message "Signature invalid"})
    (check "ed25519-invalid-input"
           (w/ed25519-verify b "hello" "" "key-1")
           {:valid? false :error-code 2 :message "Invalid input"})
    (check "ed25519-msg-unknown" (w/ed25519-message 9) "Unknown error"))

  # --- mutation gate (WASM version) ---
  (let [b (make-ready-bridge)]
    (check "wasm-gate-pass"
           (w/validate-mutation b 7 4 "sh" "bh" "nh" "sig-1")
           {:valid? true :error-code 255 :message "All checks passed"})
    (check "wasm-gate-fail-message-passthrough"
           (w/validate-mutation b 8 4 "sh" "bh" "nh" "sig-1")
           {:valid? false :error-code 0
            :message "Check 1 failed: target does not exist"}))

  # --- proof certificates ---
  (let [b (make-ready-bridge)]
    (check "cert-valid"
           (w/validate-proof-certificate b (buffer/new-filled 157 0))
           {:valid? true :theorem-id 1 :theorems-covered 15
            :error-code 0 :message "Certificate valid"})
    (check "cert-invalid-length"
           (w/validate-proof-certificate b (buffer/new-filled 10 0))
           {:valid? false :theorem-id 0 :theorems-covered 0
            :error-code 2 :message "Invalid input"}))

  # --- compile-with-proof-browser ---
  (let [b (make-ready-bridge)]
    (check-compile "compile-all-valid"
           (w/compile-with-proof-browser b "hello" good-cert stub-compile)
           {:status "compiled" :bytecode (buffer "BC") :proof-id 1
            :blake3-verified? true :ed25519-verified? true :errors []})
    (check-compile "compile-blake3-fails"
           (w/compile-with-proof-browser
             b "other-source" good-cert stub-compile)
           {:status "error" :bytecode (buffer "BC") :proof-id 1
            :blake3-verified? false :ed25519-verified? false
            :errors ["Digest mismatch" "Signature invalid"]})
    (check-compile "compile-cert-fails"
           (w/compile-with-proof-browser
             b "hello" (merge good-cert {:bytes (buffer/new-filled 10 0)})
             stub-compile)
           {:status "error" :bytecode (buffer "BC") :proof-id 0
            :blake3-verified? true :ed25519-verified? true
            :errors ["Invalid input"]})
    (check "compile-throwing-compiler"
           (w/compile-with-proof-browser
             b "hello" good-cert (fn [_] (error "emoji boom")))
           {:status "error" :error "emoji boom"}))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
