# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-native-mutation-gate.janet — reference
# equivalence tests for K27 (native-mutation-gate.janet).
#
# References:
#  R1 — src/snapkitty/lisp/native.cljs: the 64-byte layout
#       comment, the 2-byte result decode, and the three
#       error-code tables.
#  R2 — audit/kernels.md K27: the packing loop is garbled
#       as written and must be rewritten from the layout;
#       code 7 maps to check 8 (the integration test
#       expecting 8 contradicts the code).
#
# The stub crypto fns below are known-vector stubs: the
# blake3 stub is a lookup table over fixed payload/digest
# pairs; the ed25519 stub accepts exactly one
# (message signature key) triple.
#
# Run: janet test-native-mutation-gate.janet
#      (from kernels/memory/).

(import ./native-mutation-gate :as g)

(var passed 0)
(var failed 0)

(defn pick [m keys]
  # Build a struct with only the listed keys (no dissoc/select-keys
  # in this Janet build).
  (let [out @{}]
    (each k keys (put out k (m k)))
    (table/to-struct out)))

(defn buf-bytes [buf a b]
  # Bytes buf[a..b) as a tuple (slice of a buffer is a string,
  # which cannot be spliced directly).
  (tuple ;(map (fn [x] x) (slice buf a b))))

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

# --- stub crypto with known vectors ---

(def stub-blake3-digests
  {"hello" "b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9"
   "abc" "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262"
   "" "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262"})

(defn stub-blake3 [payload]
  (or (get stub-blake3-digests payload)
      (error "stub blake3: unknown payload")))

(defn stub-ed25519 [message signature public-key]
  (and (= message "msg-1")
       (= signature "sig-1")
       (= public-key "key-1")))

(defn make-loaded-native []
  (let [n (g/make-native)]
    (g/load-native-library! n stub-blake3 stub-ed25519)
    n))

(def good-event
  {:mutation-id 7
   :generation-before 3
   :generation-after 4
   :actor 11
   :target 42
   :operation 1
   :old-digest "old-d"
   :new-digest "new-d"
   :replacement {:value "replacement code" :references [43]}})

(def good-store
  {42 {:digest "old-d" :generation 3 :sealed? false}
   43 {:digest "other" :generation 0 :sealed? false}})

(defn main [& args]
  # --- buffer packing (R1 layout) ---
  (let [buf (g/pack-mutation-buffer good-event)]
    (check "pack-length" (length buf) 64)
    (check "pack-mutation-id" (buf-bytes buf 0 8) [7 0 0 0 0 0 0 0])
    (check "pack-gen-before" (buf-bytes buf 8 16) [3 0 0 0 0 0 0 0])
    (check "pack-gen-after" (buf-bytes buf 16 24) [4 0 0 0 0 0 0 0])
    (check "pack-actor" (buf-bytes buf 24 32) [11 0 0 0 0 0 0 0])
    (check "pack-target" (buf-bytes buf 32 40) [42 0 0 0 0 0 0 0])
    (check "pack-operation" (buf-bytes buf 40 44) [1 0 0 0])
    (check "pack-reserved-zero" (buf-bytes buf 44 48) [0 0 0 0])
    (check "pack-digest-ptrs-zero" (buf-bytes buf 48 64)
           [0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]))
  (let [buf (g/pack-mutation-buffer {:mutation-id 300 :generation-before 0
                                     :generation-after 0 :actor 0 :target 0})]
    # 300 = 0x012C -> LE bytes [44 1 0 ...]: multi-byte u64 LE works.
    (check "pack-multi-byte" (buf-bytes buf 0 8) [44 1 0 0 0 0 0 0]))

  # --- error-code tables (R1) ---
  (check "msg-check-1" (g/mutation-error-message 0)
         "Check 1 failed: target does not exist")
  (check "msg-check-8-is-code-7" (g/mutation-error-message 7)
         "Check 8 failed: generation not monotonic")
  (check "msg-pass" (g/mutation-error-message 255) "All checks passed")
  (check "msg-unknown" (g/mutation-error-message 8) "Unknown error")
  (check "msg-blake3-match" (g/blake3-error-message 0) "Digest matches")
  (check "msg-blake3-mismatch" (g/blake3-error-message 1) "Digest mismatch")
  (check "msg-blake3-invalid" (g/blake3-error-message 2)
         "Invalid input (null or malformed)")
  (check "msg-ed-valid" (g/ed25519-error-message 0) "Signature is valid")
  (check "msg-ed-invalid" (g/ed25519-error-message 1) "Signature is invalid")
  (check "msg-ed-input" (g/ed25519-error-message 2) "Invalid input")

  # --- result decode ---
  (check "decode-pass" (g/decode-gate-result [1 255])
         {:passes? true :error-code 255})
  (check "decode-fail" (g/decode-gate-result [0 3])
         {:passes? false :error-code 3})

  # --- the gate, check by check ---
  (let [r (g/run-mutation-gate good-event good-store)]
    (check "gate-pass" r {:passes-gate true :error-code 255
                          :details "All checks passed"}))
  (check "gate-check-1-missing-target"
         (g/run-mutation-gate (merge good-event {:target 99}) good-store)
         {:passes-gate false :error-code 0
          :details "Check 1 failed: target does not exist"})
  (check "gate-check-2-old-digest"
         (g/run-mutation-gate (merge good-event {:old-digest "wrong"}) good-store)
         {:passes-gate false :error-code 1
          :details "Check 2 failed: old_digest mismatch"})
  (check "gate-check-3-new-eq-old"
         (g/run-mutation-gate (merge good-event {:new-digest "old-d"}) good-store)
         {:passes-gate false :error-code 2
          :details "Check 3 failed: new_digest mismatch"})
  (check "gate-check-4-malformed"
         (g/run-mutation-gate
           (merge good-event {:replacement {:value ""}}) good-store)
         {:passes-gate false :error-code 3
          :details "Check 4 failed: replacement not well-formed"})
  (check "gate-check-5-bad-ref"
         (g/run-mutation-gate
           (merge good-event {:replacement {:value "x" :references [99]}})
           good-store)
         {:passes-gate false :error-code 4
          :details "Check 5 failed: invalid references"})
  (check "gate-check-6-bad-code"
         (g/run-mutation-gate
           (merge good-event {:replacement {:value "x" :code ""}}) good-store)
         {:passes-gate false :error-code 5
          :details "Check 6 failed: invalid code"})
  (check "gate-check-7-sealed"
         (g/run-mutation-gate good-event
                              (merge good-store
                                     {42 {:digest "old-d" :generation 3
                                          :sealed? true}}))
         {:passes-gate false :error-code 6
          :details "Check 7 failed: invariants not preserved"})
  (check "gate-check-8-not-monotonic"
         (g/run-mutation-gate (merge good-event {:generation-after 3})
                              good-store)
         {:passes-gate false :error-code 7
          :details "Check 8 failed: generation not monotonic"})
  (check "gate-check-8-stale-generation"
         (g/run-mutation-gate (merge good-event {:generation-before 2
                                                 :generation-after 3})
                              good-store)
         {:passes-gate false :error-code 7
          :details "Check 8 failed: generation not monotonic"})
  # First failing check wins when several fail.
  (check "gate-first-failure-wins"
         (g/run-mutation-gate (merge good-event {:target 99 :old-digest "x"})
                              good-store)
         {:passes-gate false :error-code 0
          :details "Check 1 failed: target does not exist"})

  # --- validate-mutation through the native handle ---
  (let [n (g/make-native)]
    (check "not-loaded-flag" (g/lib-loaded? n) false)
    (check-err "validate-not-loaded"
               (fn [] (g/validate-mutation n good-event good-store))
               "Native library not loaded")
    (check-err "blake3-not-loaded"
               (fn [] (g/verify-blake3 n "hello" "x"))
               "Native library not loaded")
    (check-err "ed25519-not-loaded"
               (fn [] (g/verify-ed25519 n "m" "s" "k"))
               "Native library not loaded"))
  (let [n (make-loaded-native)
        r (g/validate-mutation n good-event good-store)]
    (check "validate-pass-flag" (g/lib-loaded? n) true)
    (check "validate-pass" (pick r [:passes-gate :error-code :details
                                            :native-result])
           {:passes-gate true :error-code 255
            :details "All checks passed" :native-result [1 255]})
    (check "validate-packed" (length (r :packed-buffer)) 64)
    (check "validate-fail"
           (pick (g/validate-mutation n (merge good-event {:target 99})
                                             good-store)
                        [:passes-gate :error-code :details :native-result])
           {:passes-gate false :error-code 0
            :details "Check 1 failed: target does not exist"
            :native-result [0 0]}))

  # --- verify-blake3 with the stub hash fn ---
  (let [n (make-loaded-native)]
    (check "blake3-match"
           (g/verify-blake3 n "hello"
                            "b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9")
           {:digest-valid true :error-code 0 :details "Digest matches"
            :native-result [1 0]})
    (check "blake3-mismatch"
           (g/verify-blake3 n "hello" "00")
           {:digest-valid false :error-code 1 :details "Digest mismatch"
            :native-result [0 1]})
    (check "blake3-invalid-nil"
           (g/verify-blake3 n nil "00")
           {:digest-valid false :error-code 2
            :details "Invalid input (null or malformed)"
            :native-result [0 2]})
    (check "blake3-invalid-empty-digest"
           (g/verify-blake3 n "hello" "")
           {:digest-valid false :error-code 2
            :details "Invalid input (null or malformed)"
            :native-result [0 2]}))

  # --- verify-ed25519 with the stub verify fn ---
  (let [n (make-loaded-native)]
    (check "ed25519-valid"
           (g/verify-ed25519 n "msg-1" "sig-1" "key-1")
           {:signature-valid true :error-code 0 :details "Signature is valid"
            :native-result [1 0]})
    (check "ed25519-invalid"
           (g/verify-ed25519 n "msg-1" "sig-2" "key-1")
           {:signature-valid false :error-code 1 :details "Signature is invalid"
            :native-result [0 1]})
    (check "ed25519-invalid-input"
           (g/verify-ed25519 n "msg-1" "" "key-1")
           {:signature-valid false :error-code 2 :details "Invalid input"
            :native-result [0 2]}))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
