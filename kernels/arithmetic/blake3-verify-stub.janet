# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-blake3-stub returns valid iff BLAKE3(payload) equals the expected 32-byte digest byte-for-byte (error 0 = match, 1 = mismatch, 2 = invalid input) - real verification, not the NASM stub's assume-valid.

# kernels/arithmetic/blake3-verify-stub.janet — BLAKE3 verification
# for the NASM STUB (K90), implemented as REAL verification.
#
# Original: native/digest-verifier.asm (blake3_verify).
# THE STUB DEFECT (exact source evidence — read, not fixed):
#   digest-verifier.asm:41
#     "; This is a stub that validates digest pointer layout"
#   digest-verifier.asm:50-52
#     "; Assume digest matches for now (in production, call blake3_hasher)"
#     "mov byte [r15 + 0], 1   ; digest_valid = 1"
#     "mov byte [r15 + 1], 0   ; error_code = 0 (match)"
#   digest-verifier.asm:56-60 (.warn_alignment) — a payload
#     that is NOT 16-byte aligned ALSO gets valid=1/error 0.
#   digest-verifier.asm:31-39 — the only invalid-input checks
#     are payload_length == 0 and expected_digest == NULL.
#     A NULL payload (rdi=0) is NOT checked: only its
#     alignment is tested, and 0 is 16-byte aligned, so a null
#     payload passes. A NULL result pointer (rcx) is not
#     checked either (the write would fault).
#   No hash is computed and no comparison is performed anywhere
#   in the function: it asserts validity by fiat (audit K90
#   point 2). The audit's integration strategy (point 13) is
#   explicit: DO NOT integrate this stub as a verifier.
#
# This file therefore does NOT reproduce the always-pass
# behavior as the implementation. verify-blake3-stub is REAL
# verification over the pure-Janet BLAKE3 (K88), with the same
# result contract as K89 ({:valid :error-code}, 0/1/2).
# stub-verdict is a MODEL of the stub's logic, kept ONLY so
# the tests can prove the Janet version rejects a digest the
# stub would have accepted; it is labeled as the stub model,
# never used as a verifier.
#
# Public API:
#   (verify-blake3-stub payload expected-digest)
#     -> {:valid bool :error-code int}  (real verification)
#   (stub-verdict payload-or-nil payload-length digest-or-nil)
#     -> {:valid bool :error-code int}  (stub MODEL, doc only)
#   stub-evidence — the cited source lines.

(import ./blake3 :as b3)

# Provenance is branch-qualified: the original lives on
# preserved/original-bridge (dir native), not in the working tree.
(def stub-evidence
  {:branch "preserved/original-bridge"
   :dir "native"
   :file "digest-verifier.asm"
   :symbol "blake3_verify"
   :lines
   ["41: ; This is a stub that validates digest pointer layout"
    "50: ; Assume digest matches for now (in production, call blake3_hasher)"
    "51: mov byte [r15 + 0], 1   ; digest_valid = 1"
    "52: mov byte [r15 + 1], 0   ; error_code = 0 (match)"
    "56: .warn_alignment: (also sets valid=1, error=0)"
    "31-39: only checks are payload_length == 0 and expected_digest == NULL; null payload unchecked (0 is 16-aligned)"]
   :defect "always passes: no hash computed, no comparison performed"})

(defn verify-blake3-stub
  "REAL BLAKE3 verification (K88 hash + full 32-byte compare).
   Same contract as K89: error 0 = match, 1 = mismatch,
   2 = invalid input."
  [payload expected-digest]
  (if (or (= (length payload) 0)
          (= (length expected-digest) 0)
          (not= (length expected-digest) 32))
    {:valid false :error-code 2}
    (let [computed (b3/blake3 payload)
          cb (string/bytes computed)
          eb (string/bytes expected-digest)]
      (var match-flag true)
      (for i 0 32
        (when (not= (get cb i) (get eb i))
          (set match-flag false)))
      {:valid match-flag
       :error-code (if match-flag 0 1)})))

(defn stub-verdict
  "MODEL of the stub's logic (digest-verifier.asm), for
   documentation/testing only. payload-or-nil and
   digest-or-nil are nil for a NULL pointer. The stub checks
   only payload_length == 0 and digest == NULL; a NULL
   payload passes (only its alignment is tested, and 0 is
   16-byte aligned). NEVER use as a verifier."
  [payload-or-nil payload-length digest-or-nil]
  (if (or (= payload-length 0) (nil? digest-or-nil))
    {:valid false :error-code 2}
    {:valid true :error-code 0}))
