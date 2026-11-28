# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-proof-cert.janet — reference
# equivalence tests for K29 (proof-cert.janet).
#
# References:
#  R1 — src/snapkitty/lisp/jit.cljs: the in-file
#       run-jit-tests asserts (extract [0x01 0x02 0x03] ->
#       #{:T01}, [0x20 0x21] -> #{:T01 :T04}); the cost
#       model factor * (50 + 10 * op-count); the 157-byte
#       cert layout comment.
#  R2 — audit/kernels.md K29: the theorem list has no
#       :T07; extract-required-ops must be fixed to read
#       op maps before translating.
#
# Run: janet test-proof-cert.janet
#      (from kernels/constraints/).

(import ./proof-cert :as p)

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

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn buf-bytes [buf]
  (tuple ;(map (fn [x] x) buf)))

# Stub Ed25519: only one (message signature key) triple verifies.
(defn stub-verify [message signature public-key]
  (and (= (string signature) "sig-ok")
       (= (string public-key) "key-ok")))

(defn good-cert []
  {:proof-hash (buffer/new-filled 32 0xAB)
   :signature "sig-ok"
   :public-key "key-ok"
   :theorems-covered 0x000F
   :machine-state-invariants 0x7
   :cranelift-backend "x86_64"
   :theorem-id 3
   :optimization-level 2})

(defn main [& args]
  # --- bitmask decode ---
  (check "theorem-list-no-T07"
         p/theorem-list
         [:T01 :T02 :T03 :T04 :T05 :T06 :T08 :T09 :T10 :T11])
  (check "covered-0x000F" (p/get-covered-theorems 0x000F)
         [:T01 :T02 :T03 :T04])
  (check "covered-zero" (p/get-covered-theorems 0) [])
  (check "covered-all" (p/get-covered-theorems 0x3FF)
         [:T01 :T02 :T03 :T04 :T05 :T06 :T08 :T09 :T10 :T11])
  (check "covered-bit-6-is-T08" (p/get-covered-theorems 64) [:T08])
  (check "covered-bit-9-is-T11" (p/get-covered-theorems 512) [:T11])
  (check "bit-set" [(p/bit-set? 5 0) (p/bit-set? 5 1) (p/bit-set? 5 2)]
         [true false true])

  # --- invariants ---
  (check "invariants-0x7" (p/check-machine-state-invariants 0x7) true)
  (check "invariants-0x6" (p/check-machine-state-invariants 0x6) false)
  (check "invariants-0x5" (p/check-machine-state-invariants 0x5) false)
  (check "invariants-0" (p/check-machine-state-invariants 0) false)
  (check "invariants-0xF" (p/check-machine-state-invariants 0xF) true)

  # --- op extraction (R1 in-file asserts) ---
  (check "extract-T01" (p/extract-required-ops [0x01 0x02 0x03]) [:T01])
  (check "extract-T01-T04" (p/extract-required-ops [0x20 0x21])
         [:T01 :T04])
  (check "extract-semantic" (p/extract-required-ops [0x40 0x41])
         [:T08 :T10])
  (check "extract-mixed" (p/extract-required-ops [0x01 0x20 0x40])
         [:T01 :T04 :T08 :T10])
  (check "extract-unknown-byte" (p/extract-required-ops [0xFF]) [])
  (check "extract-empty" (p/extract-required-ops []) [])
  # The fix (D1): op maps, which the original never matched.
  (check "extract-op-maps"
         (p/extract-required-ops [{:op 0x01} {:opcode 0x20} {:op 0x42}])
         [:T01 :T04 :T08 :T10])
  (check "extract-mixed-forms"
         (p/extract-required-ops [0x01 {:op 0x30}])
         [:T01 :T04])

  # --- validate-proof-cert ---
  (let [r (p/validate-proof-cert (good-cert) [0x01 0x02 0x03] stub-verify)]
    (check "validate-good" r {:valid? true :missing-theorems []
                              :errors []}))
  (check "validate-bad-hash-size"
         (p/validate-proof-cert
           (merge (good-cert) {:proof-hash (buffer/new-filled 16 0)})
           [0x01] stub-verify)
         {:valid? false :missing-theorems []
          :errors ["Invalid proof_hash size (expected 32 bytes)"]})
  (check "validate-bad-signature"
         (p/validate-proof-cert
           (merge (good-cert) {:signature "sig-bad"})
           [0x01] stub-verify)
         {:valid? false :missing-theorems []
          :errors ["Ed25519 signature invalid"]})
  (check "validate-missing-theorems"
         (p/validate-proof-cert
           (merge (good-cert) {:theorems-covered 0x0001})
           [0x01 0x20] stub-verify)
         {:valid? false :missing-theorems [:T04]
          :errors ["Missing theorem coverage for: #{:T04}"]})
  (check "validate-zero-covered-means-none"
         (p/validate-proof-cert
           (merge (good-cert) {:theorems-covered 0})
           [0x01] stub-verify)
         {:valid? false :missing-theorems [:T01]
          :errors ["Missing theorem coverage for: #{:T01}"]})
  (check "validate-bad-invariants"
         (p/validate-proof-cert
           (merge (good-cert) {:machine-state-invariants 0x3})
           [0x01] stub-verify)
         {:valid? false :missing-theorems []
          :errors ["Machine state invariants not satisfied"]})
  (check "validate-bad-backend"
         (p/validate-proof-cert
           (merge (good-cert) {:cranelift-backend "riscv64"})
           [0x01] stub-verify)
         {:valid? false :missing-theorems []
          :errors ["Unsupported target: riscv64"]})
  (check "validate-aarch64-backend"
         (p/validate-proof-cert
           (merge (good-cert) {:cranelift-backend "aarch64"})
           [0x01] stub-verify)
         {:valid? true :missing-theorems [] :errors []})
  (let [r (p/validate-proof-cert
            (merge (good-cert) {:proof-hash (buffer/new-filled 16 0)
                                :signature "bad"
                                :machine-state-invariants 0
                                :cranelift-backend "wasm32"
                                :theorems-covered 0})
            [0x01 0x20] stub-verify)]
    (check "validate-errors-in-check-order"
           (r :errors)
           ["Invalid proof_hash size (expected 32 bytes)"
            "Ed25519 signature invalid"
            "Missing theorem coverage for: #{:T01 :T04}"
            "Machine state invariants not satisfied"
            "Unsupported target: wasm32"])
    (check "validate-all-bad-invalid" (r :valid?) false)
    (check "validate-all-bad-missing" (r :missing-theorems) [:T01 :T04]))

  # --- 157-byte cert codec ---
  (let [cert (merge (good-cert)
                    {:proof-hash (buffer/new-filled 32 0xAB)
                     :signature (buffer/new-filled 64 0xCD)
                     :public-key (buffer/new-filled 32 0xEF)})
        buf (p/serialize-proof-certificate cert)
        back (p/deserialize-proof-certificate buf)]
    (check "cert-roundtrip-length" (length buf) 157)
    (check "cert-roundtrip-id" (back :theorem-id) 3)
    (check "cert-roundtrip-covered" (back :theorems-covered) 0x000F)
    (check "cert-roundtrip-invariants" (back :machine-state-invariants) 0x7)
    (check "cert-roundtrip-backend" (back :cranelift-backend) "x86_64")
    (check "cert-roundtrip-opt" (back :optimization-level) 2)
    (check "cert-roundtrip-hash" (buf-bytes (back :proof-hash))
           (buf-bytes (buffer/new-filled 32 0xAB)))
    (check "cert-roundtrip-sig" (buf-bytes (back :signature))
           (buf-bytes (buffer/new-filled 64 0xCD)))
    (check "cert-roundtrip-key" (buf-bytes (back :public-key))
           (buf-bytes (buffer/new-filled 32 0xEF)))
    # Raw backend bytes are null-padded to 16 (D3).
    (check "cert-backend-padded"
           (buf-bytes (slice buf 44 60))
           [120 56 54 95 54 52 0 0 0 0 0 0 0 0 0 0]))
  (check-err "cert-bad-length"
             (fn [] (p/deserialize-proof-certificate (buffer/new-filled 10 0)))
             "Invalid certificate length")
  # LE u32 reads: theorem-id 0x01020304 stored LE.
  (let [buf (buffer/new-filled 157 0)]
    (put buf 0 0x04) (put buf 1 0x03) (put buf 2 0x02) (put buf 3 0x01)
    (check "cert-u32-le" ((p/deserialize-proof-certificate buf) :theorem-id)
           0x01020304))

  # --- cost model (R1) ---
  (check "cost-x86-5ops" (p/estimate-execution-time [1 2 3 4 5] "x86_64") 100)
  (check "cost-x86-empty" (p/estimate-execution-time [] "x86_64") 50)
  (check-close "cost-aarch64-5ops"
               (p/estimate-execution-time [1 2 3 4 5] "aarch64") 110 0.001)
  (check "cost-unknown-target" (p/estimate-execution-time [1 2 3] "wasm32") 80)

  # --- compile-with-proof ---
  (let [deps {:compile-fn (fn [_] [0x01 0x02 0x03])
              :verify-fn stub-verify
              :compile-native-fn (fn [bc target] (buffer "NATIVE"))
              :sign-fn (fn [code key] "sig-out")}
        r (p/compile-with-proof "src" (good-cert) "x86_64" deps)]
    (check "compile-proof-id" (r :proof-id) 3)
    (check "compile-covered" (r :theorems-covered) 0x000F)
    (check "compile-signature" (r :signature) "sig-out")
    (check "compile-perf" (r :performance-estimate) 80)
    (check "compile-target" (r :target) "x86_64")
    (check "compile-native" (string (r :native-code)) "NATIVE"))
  (check-err "compile-throws-when-proof-short"
             (fn [] (p/compile-with-proof
                      "src" (merge (good-cert) {:theorems-covered 0})
                      "x86_64"
                      {:compile-fn (fn [_] [0x01])
                       :verify-fn stub-verify
                       :compile-native-fn (fn [bc t] (buffer "N"))
                       :sign-fn (fn [c k] "s")}))
             "Proof does not cover bytecode")

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
