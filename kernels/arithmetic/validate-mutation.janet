# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: validate-mutation is valid iff all 8 gates hold at once - event_id != 0, generation <= 0x7FFFFFFF, source/bytecode/native hashes 32 bytes, signature 64 bytes, source != bytecode and bytecode != native, and source hash not all-zeros (error 0 = valid, 1 = any gate fails).

# kernels/arithmetic/validate-mutation.janet — 8-point mutation
# validation gate (K95).
#
# Original: native/src/lib.rs + native/crypto-wasm.rs
#   (validate_mutation_wasm, identical gates in both files).
#   The Rust crate was NEVER compiled on this host (no
#   cargo/rustc); this is translated from the source as read.
#
# The gates (identical in both files, in order):
#   1 — event_id != 0
#   2 — generation <= 0x7FFFFFFF
#   3 — source_hash is 32 bytes
#   4 — bytecode_hash is 32 bytes
#   5 — native_code_hash is 32 bytes
#   6 — actor_signature is 64 bytes
#   7 — source_hash != bytecode_hash AND
#       bytecode_hash != native_code_hash
#       (NOTE: source vs native is NOT compared — see D3)
#   8 — source_hash is not all-zeros
#       (NOTE: bytecode/native all-zeros pass — see D4)
# No signature verification is performed: the signature is
# only length-checked.
#
# Deviations from the original (each documented):
#  D1 — this implements the lib.rs behavior: the result is
#       {:valid :error-code} only (valid, error_code 0/1).
#       The crypto-wasm.rs version adds a `message: String`
#       field ("All validation gates passed" on success, or
#       the error strings joined with "; " on failure);
#       lib.rs has NO message field, and its
#       with_message(valid, error_code) constructor ignores
#       any message entirely (it is dead code — it takes no
#       message argument). The message is therefore
#       DISCARDED here, exactly as lib.rs discards it.
#  D2 — the original computes an `errors` Vec and then
#       discards it (lib.rs) / joins it into the message
#       (crypto-wasm.rs). This file computes the same list
#       and exposes it separately as mutation-gate-errors,
#       so the tests can assert each gate's message; the
#       main function returns only {:valid :error-code},
#       matching lib.rs.
#  D3 — gate 7's gap is preserved: source_hash ==
#       native_code_hash (with bytecode different from both)
#       is VALID. The original compares source==bytecode
#       and bytecode==native only (lib.rs:213,
#       crypto-wasm.rs:213).
#  D4 — gate 8's gap is preserved: only the SOURCE hash is
#       checked for all-zeros. An all-zero bytecode or
#       native hash passes (lib.rs:218, crypto-wasm.rs:218).
#  D5 — error_code is 0 on success, 1 on any failure (the
#       original has no per-gate error code; all failures
#       collapse to 1). There is no error code 2 here.
#
# Public API:
#   (validate-mutation event-id generation source-hash
#     bytecode-hash native-code-hash actor-signature)
#     -> {:valid bool :error-code int}
#   (mutation-gate-errors event-id generation source-hash
#     bytecode-hash native-code-hash actor-signature)
#     -> array of error strings (empty when valid)

(defn- all-zeros?
  [s]
  (var z true)
  (each b (string/bytes s)
    (when (not= b 0)
      (set z false)))
  z)

(defn mutation-gate-errors
  "The list of gate failures, in gate order (the `errors`
   Vec the original computes, then discards in lib.rs)."
  [event-id generation source-hash bytecode-hash native-code-hash actor-signature]
  (let [errors @[]]
    (when (= event-id 0)
      (array/push errors "Event ID must be non-zero"))
    (when (> generation 2147483647)
      (array/push errors "Generation counter overflow"))
    (when (not= (length source-hash) 32)
      (array/push errors "Source hash must be 32 bytes"))
    (when (not= (length bytecode-hash) 32)
      (array/push errors "Bytecode hash must be 32 bytes"))
    (when (not= (length native-code-hash) 32)
      (array/push errors "Native code hash must be 32 bytes"))
    (when (not= (length actor-signature) 64)
      (array/push errors "Actor signature must be 64 bytes"))
    (when (or (= source-hash bytecode-hash)
              (= bytecode-hash native-code-hash))
      (array/push errors "Hash aliasing detected (hashes must be distinct)"))
    (when (all-zeros? source-hash)
      (array/push errors "Source hash is all-zeros (invalid)"))
    errors))

(defn validate-mutation
  "The lib.rs result shape: {:valid :error-code}, 0 on
   success, 1 on any gate failure. The message is
   discarded (see D1)."
  [event-id generation source-hash bytecode-hash native-code-hash actor-signature]
  (let [errors (mutation-gate-errors event-id generation source-hash
                                     bytecode-hash native-code-hash
                                     actor-signature)
        valid (empty? errors)]
    {:valid valid :error-code (if valid 0 1)}))
