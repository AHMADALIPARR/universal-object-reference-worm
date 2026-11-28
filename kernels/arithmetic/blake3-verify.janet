# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-blake3 returns valid iff BLAKE3(payload) equals the expected 32-byte digest byte-for-byte (error 0 = match, 1 = mismatch, 2 = invalid input).

# kernels/arithmetic/blake3-verify.janet — BLAKE3 verification (K89).
#
# Original: native/src/lib.rs + native/crypto-wasm.rs
#   (blake3_verify_wasm, identical behaviour in both files).
#   Contract: valid iff BLAKE3(payload) == expected_digest
#   byte-for-byte; error 0 = match, 1 = mismatch,
#   2 = invalid_input (empty payload/digest, or digest != 32
#   bytes). The Rust crate was NEVER compiled on this host
#   (no cargo/rustc); the hash comes from the pure-Janet
#   BLAKE3 in ./blake3.janet (K88), verified against the
#   official test vectors and the committed WASM oracle.
#
# Public API:
#   (verify-blake3 payload expected-digest)
#     -> {:valid bool :error-code int}
#
# Deviations from the original (each documented):
#  D1 — the hash is pure Janet (K88), not the blake3 crate.
#       The verify logic (preconditions, codes, comparison)
#       is the original's, line for line.
#  D2 — the "constant-time" comment is NOT reproduced as a
#       claim. The original's loop sets match_flag=false on
#       mismatch but continues all 32 iterations (no early
#       exit), so its timing is data-independent in iteration
#       count only (audit K89 point 12). This Janet version
#       keeps the same full-loop shape and makes no
#       side-channel claim: there is no constant-time
#       primitive here (no subtle::ConstantTimeEq), exactly
#       as in the original.

(import ./blake3 :as b3)

(defn verify-blake3
  "Verify a BLAKE3 digest. Returns {:valid bool :error-code int}
   with error 0 = match, 1 = mismatch, 2 = invalid input."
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
