# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-ed25519-verify-stub.janet — tests for K93.
#
# The original (native/digest-verifier.asm ed25519_verify) is a
# STUB that always passes: no signature verification. This file
# proves the Janet implementation is REAL verification and
# that it REJECTS exactly the signatures the stub would have
# accepted (via the stub-verdict model, which is documentation
# only — never a verifier).
#
# Run: janet test-ed25519-verify-stub.janet   (from kernels/arithmetic/).

(import ./ed25519-verify :as e)
(import ./ed25519-verify-stub :as s)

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

(defn aa64 []
  (let [buf @""]
    (for i 0 64 (buffer/push-byte buf 170))
    (string buf)))

(def rfc2-msg (e/hex->bytes "72"))
(def rfc2-sig (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"))
(def rfc2-pk (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
(def bad-sig (flip-byte rfc2-sig 0 1))

# --- the stub model accepts what the real verifier rejects -------------------

(check "stub model accepts a bad signature"
  (s/stub-verdict rfc2-msg bad-sig rfc2-pk)
  {:valid true :error-code 0})
(check "real verifier rejects that bad signature"
  (s/verify-ed25519-stub rfc2-msg bad-sig rfc2-pk)
  {:valid false :error-code 1})
(check "stub model accepts a garbage 64-byte signature"
  (s/stub-verdict rfc2-msg (aa64) rfc2-pk)
  {:valid true :error-code 0})
(check "real verifier rejects that garbage signature"
  (s/verify-ed25519-stub rfc2-msg (aa64) rfc2-pk)
  {:valid false :error-code 1})

# --- agreement on a valid signature ------------------------------------------

(check "stub model accepts a valid signature"
  (s/stub-verdict rfc2-msg rfc2-sig rfc2-pk)
  {:valid true :error-code 0})
(check "real verifier accepts a valid signature"
  (s/verify-ed25519-stub rfc2-msg rfc2-sig rfc2-pk)
  {:valid true :error-code 0})

# --- the stub's null-pointer checks, modeled ---------------------------------

(check "stub model rejects a null message pointer"
  (s/stub-verdict nil rfc2-sig rfc2-pk)
  {:valid false :error-code 2})
(check "stub model rejects a null signature pointer"
  (s/stub-verdict rfc2-msg nil rfc2-pk)
  {:valid false :error-code 2})
(check "stub model rejects a null public-key pointer"
  (s/stub-verdict rfc2-msg rfc2-sig nil)
  {:valid false :error-code 2})

# --- equivalence with K92 on shared vectors -----------------------------------

(check "K93 agrees with K92 on the valid vector"
  (s/verify-ed25519-stub rfc2-msg rfc2-sig rfc2-pk)
  (e/ed25519-verify rfc2-msg rfc2-sig rfc2-pk))
(check "K93 agrees with K92 on the bad vector"
  (s/verify-ed25519-stub rfc2-msg bad-sig rfc2-pk)
  (e/ed25519-verify rfc2-msg bad-sig rfc2-pk))

# --- the evidence record -------------------------------------------------------

(check "stub evidence names the branch, dir, stub file and symbol"
  [(get s/stub-evidence :branch) (get s/stub-evidence :dir)
   (get s/stub-evidence :file) (get s/stub-evidence :symbol)]
  ["preserved/original-bridge" "native" "digest-verifier.asm" "ed25519_verify"])
(check "stub evidence records the always-pass defect"
  (get s/stub-evidence :defect)
  "always passes: no signature verification performed")

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
