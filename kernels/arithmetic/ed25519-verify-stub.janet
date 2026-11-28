# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-ed25519-stub accepts iff [S]B = R + [k]A with k = SHA-512(R || A || M) mod L (RFC 8032), for a 64-byte signature and 32-byte public key - real verification, not the NASM stub's assume-valid.

# kernels/arithmetic/ed25519-verify-stub.janet — Ed25519
# verification for the NASM STUB (K93), implemented as REAL
# verification.
#
# Original: native/digest-verifier.asm (ed25519_verify).
# THE STUB DEFECT (exact source evidence — read, not fixed):
#   digest-verifier.asm:81
#     "; ED25519 SIGNATURE VERIFICATION (stub)"
#   digest-verifier.asm:109-114
#     "; NOTE: Full Ed25519 requires libsodium or ed25519 library"
#     "; Stub: assume valid signature for now"
#     "mov byte [r8 + 0], 1    ; signature_valid = 1"
#     "mov byte [r8 + 1], 0    ; error_code = 0 (valid)"
#     "mov eax, 1"
#   digest-verifier.asm:104-108 — the only invalid-input
#     checks are message == NULL, signature == NULL and
#     public_key == NULL. The message LENGTH (rsi) is never
#     examined (an empty message passes), the signature is
#     never length-checked, and a NULL result pointer (r8)
#     is not checked either (the write would fault).
#   No signature verification is performed anywhere in the
#   function: it asserts validity by fiat (audit K93
#   point 2). The audit's integration strategy (point 13)
#   is explicit: DO NOT integrate this stub as a verifier.
#
# This file therefore does NOT reproduce the always-pass
# behavior as the implementation. verify-ed25519-stub is REAL
# verification over the pure-Janet Ed25519 (K92), with the
# same result contract ({:valid :error-code}, 0/1/2).
# stub-verdict is a MODEL of the stub's logic, kept ONLY so
# the tests can prove the Janet version rejects a signature
# the stub would have accepted; it is labeled as the stub
# model, never used as a verifier.
#
# Public API:
#   (verify-ed25519-stub message signature public-key)
#     -> {:valid bool :error-code int}  (real verification)
#   (stub-verdict message-or-nil signature-or-nil public-key-or-nil)
#     -> {:valid bool :error-code int}  (stub MODEL, doc only)
#   stub-evidence — the cited source lines.

(import ./ed25519-verify :as e)

# Provenance is branch-qualified: the original lives on
# preserved/original-bridge (dir native), not in the working tree.
(def stub-evidence
  {:branch "preserved/original-bridge"
   :dir "native"
   :file "digest-verifier.asm"
   :symbol "ed25519_verify"
   :lines
   ["81: ; ED25519 SIGNATURE VERIFICATION (stub)"
    "109: ; NOTE: Full Ed25519 requires libsodium or ed25519 library"
    "110: ; Stub: assume valid signature for now"
    "111: mov byte [r8 + 0], 1    ; signature_valid = 1"
    "112: mov byte [r8 + 1], 0    ; error_code = 0 (valid)"
    "104-108: only checks are message == NULL, signature == NULL, public_key == NULL; message length never examined; null result pointer unchecked"]
   :defect "always passes: no signature verification performed"})

(defn verify-ed25519-stub
  "REAL Ed25519 verification (K92). Same contract as K92:
   error 0 = valid, 1 = invalid signature, 2 = invalid input."
  [message signature public-key]
  (e/ed25519-verify message signature public-key))

(defn stub-verdict
  "MODEL of the stub's logic (digest-verifier.asm), for
   documentation/testing only. Each argument is nil for a
   NULL pointer, a string otherwise. The stub checks only
   for NULL pointers; any non-NULL triple is declared
   valid without verifying anything."
  [message-or-nil signature-or-nil public-key-or-nil]
  (if (or (nil? message-or-nil)
          (nil? signature-or-nil)
          (nil? public-key-or-nil))
    {:valid false :error-code 2}
    {:valid true :error-code 0}))
