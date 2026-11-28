# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-ed25519-verify-prod.janet — tests for K94.
#
# The original (native/digest-verifier-prod.asm
# ed25519_verify) is real verification via libsodium, but it
# calls crypto_sign_open with the caller's message buffer as
# BOTH the output buffer and the input message — a
# destructive in-place overwrite. This file proves the Janet
# version verifies really AND leaves its input untouched.
#
# Run: janet test-ed25519-verify-prod.janet   (from kernels/arithmetic/).

(import ./ed25519-verify :as e)
(import ./ed25519-verify-prod :as p)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn flip-byte
  "Copy of string s with byte i XORed by v."
  [s i v]
  (let [b (string/bytes s)
        buf @""]
    (for j 0 (length b)
      (buffer/push-byte buf (if (= j i) (bxor (get b j) v) (get b j))))
    (string buf)))

(def rfc2-msg (e/hex->bytes "72"))
(def rfc2-sig (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"))
(def rfc2-pk (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
(def bad-sig (flip-byte rfc2-sig 40 1))

# --- real verification ---------------------------------------------------------

(check "prod accepts a valid signature"
  (p/verify-ed25519-prod rfc2-msg rfc2-sig rfc2-pk)
  {:valid true :error-code 0})
(check "prod rejects a bad signature"
  (p/verify-ed25519-prod rfc2-msg bad-sig rfc2-pk)
  {:valid false :error-code 1})
(check "prod rejects a wrong-length signature"
  (p/verify-ed25519-prod rfc2-msg (string/slice rfc2-sig 0 63) rfc2-pk)
  {:valid false :error-code 2})
(check "prod rejects a wrong-length public key"
  (p/verify-ed25519-prod rfc2-msg rfc2-sig (string/slice rfc2-pk 0 31))
  {:valid false :error-code 2})
(check "prod rejects an empty message (K92 contract)"
  (p/verify-ed25519-prod "" rfc2-sig rfc2-pk)
  {:valid false :error-code 2})

# --- the input is never written to (the D1 defect, not reproduced) --------------

(check "message string unchanged after a valid verify"
  (do (p/verify-ed25519-prod rfc2-msg rfc2-sig rfc2-pk)
      rfc2-msg)
  (e/hex->bytes "72"))
(check "message string unchanged after a failed verify"
  (do (p/verify-ed25519-prod rfc2-msg bad-sig rfc2-pk)
      rfc2-msg)
  (e/hex->bytes "72"))
(check "signature string unchanged after verify"
  (do (p/verify-ed25519-prod rfc2-msg rfc2-sig rfc2-pk)
      rfc2-sig)
  (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"))
(check "public-key string unchanged after verify"
  (do (p/verify-ed25519-prod rfc2-msg rfc2-sig rfc2-pk)
      rfc2-pk)
  (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))

# --- equivalence with K92 on shared vectors -------------------------------------

(check "K94 agrees with K92 on the valid vector"
  (p/verify-ed25519-prod rfc2-msg rfc2-sig rfc2-pk)
  (e/ed25519-verify rfc2-msg rfc2-sig rfc2-pk))
(check "K94 agrees with K92 on the bad vector"
  (p/verify-ed25519-prod rfc2-msg bad-sig rfc2-pk)
  (e/ed25519-verify rfc2-msg bad-sig rfc2-pk))
(check "K94 agrees with K92 on the empty-message vector"
  (p/verify-ed25519-prod "" rfc2-sig rfc2-pk)
  (e/ed25519-verify "" rfc2-sig rfc2-pk))

# --- the evidence record ---------------------------------------------------------

(check "prod evidence names the branch, dir, prod file and symbol"
  [(get p/prod-evidence :branch) (get p/prod-evidence :dir)
   (get p/prod-evidence :file) (get p/prod-evidence :symbol)]
  ["preserved/original-bridge" "native" "digest-verifier-prod.asm" "ed25519_verify"])
(check "prod evidence records the destructive-overwrite defect"
  (get p/prod-evidence :defect)
  "destructive in-place crypto_sign_open: caller's message buffer is both input and output")

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
