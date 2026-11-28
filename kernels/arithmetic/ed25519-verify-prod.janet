# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-ed25519-prod accepts iff [S]B = R + [k]A with k = SHA-512(R || A || M) mod L (RFC 8032), for a 64-byte signature and 32-byte public key (error 0 = valid, 1 = invalid, 2 = invalid input).

# kernels/arithmetic/ed25519-verify-prod.janet — Ed25519
# verification for the NASM PRODUCTION variant (K94),
# implemented in Janet.
#
# Original: native/digest-verifier-prod.asm (ed25519_verify),
#   real verification via libsodium (extern crypto_sign_open).
#   The NASM was never assembled or linked on this host (no
#   .o, no binding-prod.so in the tree); the verification here
#   is the pure-Janet Ed25519 (K92), verified against the RFC
#   8032 vectors and an openssl-generated vector.
#
# Production defects DOCUMENTED here (exact source evidence;
# the Janet version does not reproduce them):
#  D1 — DESTRUCTIVE in-place overwrite (audit K94 point 7):
#       digest-verifier-prod.asm:150-159
#         "; Call crypto_sign_open(message*, mlen_p, signature,
#         ;  message, message_length, public_key)"
#         "mov rdi, r9  ; rdi = message* (output buffer)"  (:153)
#         "mov rcx, r9  ; rcx = message* (input)"           (:156)
#         "call crypto_sign_open"                           (:159)
#       The same buffer (r9 = the caller's message) is passed
#       as BOTH the output buffer (rdi) and the input message
#       (rcx). crypto_sign_open writes the recovered message
#       over the caller's input: on success the caller's
#       message bytes are replaced by the recovered message
#       (identical bytes when the signature is valid, but the
#       buffer is still written through); on failure the
#       buffer contents are unspecified. Janet strings are
#       immutable and the Janet version never writes the
#       input; the tests prove the input string is unchanged
#       after verification.
#  D2 — callee-saved registers: the prod variant uses r12/r13
#       as saved parameters (r12 = public_key*, r13 =
#       verification_result*, :147-148) without preserving
#       them (SysV violation; audit K94 point 7). Janet has
#       no registers.
#  D3 — unsafe null-r8 write: the invalid-input path
#       (:140 \"test r8, r8\", :148 \"mov r13, r8\") writes the
#       error result via r13, so a NULL result pointer faults
#       in the error path itself instead of returning
#       error 2 (audit K94 point 9). The Janet version takes
#       values, not pointers; there is no null-result fault.
#  D4 — no length checks: neither the signature (64 bytes)
#       nor the public key (32 bytes) is length-checked; the
#       lengths are assumed by convention (audit K94 point 9).
#       The Janet version ADDS the checks: a signature != 64
#       bytes or a public key != 32 bytes returns error 2,
#       as K92 does.
#  D5 — the prod variant has no empty-message gate: it
#       passes any non-NULL message straight to
#       crypto_sign_open. The Janet version keeps K92's
#       contract (empty message -> error 2, matching the
#       WASM original's lib.rs:86 gate), which the tests
#       prove by equivalence with K92.
#
# Public API:
#   (verify-ed25519-prod message signature public-key)
#     -> {:valid bool :error-code int}  (real verification)

(import ./ed25519-verify :as e)

# Provenance is branch-qualified: the original lives on
# preserved/original-bridge (dir native), not in the working tree.
(def prod-evidence
  {:branch "preserved/original-bridge"
   :dir "native"
   :file "digest-verifier-prod.asm"
   :symbol "ed25519_verify"
   :lines
   ["19: extern crypto_sign_open"
    "150: ; Call crypto_sign_open(message*, mlen_p, signature, message, message_length, public_key)"
    "153: mov rdi, r9                 ; rdi = message* (output buffer)"
    "156: mov rcx, r9                 ; rcx = message* (input)"
    "159: call crypto_sign_open"
    "147-148: mov r12, rcx (public_key*); mov r13, r8 (verification_result*) — callee-saved, not preserved"
    "140: test r8, r8 — null result pointer still dereferenced on the error path via r13"]
   :defect "destructive in-place crypto_sign_open: caller's message buffer is both input and output"})

(defn verify-ed25519-prod
  "REAL Ed25519 verification (K92). Same contract as K92:
   error 0 = valid, 1 = invalid signature, 2 = invalid
   input. Unlike the NASM prod variant, the input message
   is never written to."
  [message signature public-key]
  (e/ed25519-verify message signature public-key))
