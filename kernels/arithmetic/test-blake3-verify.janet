# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-blake3-verify.janet — tests for K89.
#
# Original: native/src/lib.rs + native/crypto-wasm.rs
#   (blake3_verify_wasm). Mirrors the Rust tests
#   test_blake3_verify_valid (round-trip) and
#   test_blake3_verify_invalid (first byte flipped, error 1),
#   plus the precondition cases the Rust tests never cover
#   (empty payload, empty digest, wrong digest lengths).
#   Digests are COMPUTED by the K88 BLAKE3 and asserted
#   against the official vectors; nothing is hardcoded
#   except the expected result structs.
#
# Run: janet test-blake3-verify.janet   (from kernels/arithmetic/).

(import ./blake3 :as b3)
(import ./blake3-verify :as v)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn bad-digest
  "A digest with its first byte flipped."
  [digest]
  (let [b (string/bytes digest)
        buf @""]
    (for i 0 32
      (buffer/push-byte buf (if (= i 0) (bxor (get b i) 255) (get b i))))
    (string buf)))

(defn main [& args]
  (let [payload "test payload"
        digest (b3/blake3 payload)]
    (check "roundtrip-valid" (v/verify-blake3 payload digest)
           {:valid true :error-code 0})
    (check "roundtrip-invalid" (v/verify-blake3 payload (bad-digest digest))
           {:valid false :error-code 1})
    (check "last-byte-flip" (v/verify-blake3 payload
                             (let [b (string/bytes digest)
                                   buf @""]
                               (for i 0 32
                                 (buffer/push-byte buf (if (= i 31) (bxor (get b i) 1) (get b i))))
                               (string buf)))
           {:valid false :error-code 1})
    (check "empty-payload" (v/verify-blake3 "" digest)
           {:valid false :error-code 2})
    (check "empty-digest" (v/verify-blake3 payload "")
           {:valid false :error-code 2})
    (check "digest-31" (v/verify-blake3 payload (string/slice digest 0 31))
           {:valid false :error-code 2})
    (check "digest-33" (v/verify-blake3 payload (string digest "x"))
           {:valid false :error-code 2})
    (check "digest-0-vs-32" (v/verify-blake3 payload (b3/blake3 "other"))
           {:valid false :error-code 1}))
  (check "abc-vector" (v/verify-blake3 "abc" (b3/hex->bytes "6437b3ac38465133ffb63b75273a8db548c558465d79db03fd359c6cd5bd9d85"))
         {:valid true :error-code 0})
  (check "abc-vector-bad" (v/verify-blake3 "abc" (b3/hex->bytes "6437b3ac38465133ffb63b75273a8db5489bcaab46d8b9b3ba1f5b3b1f6a5f1e"))
         {:valid false :error-code 1})
  (check "empty-vector" (v/verify-blake3 "" (b3/hex->bytes "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262"))
         {:valid false :error-code 2})
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
