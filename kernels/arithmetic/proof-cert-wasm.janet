# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A certificate is valid iff it is exactly 157 bytes with theorem_id in [0x0001, 0x000B], theorems_covered != 0, machine_state_invariants != 0, optimization_level <= 2, and backend in {"x86_64", "aarch64", "wasm32"} (error 0 = valid, 1 = gate failure, 2 = wrong size).

# kernels/arithmetic/proof-cert-wasm.janet — proof certificate
# validation (K98).
#
# Original: native/src/lib.rs + native/crypto-wasm.rs
#   (validate_proof_certificate_wasm). The Rust crate was
#   NEVER compiled on this host (no cargo/rustc); this is
#   translated from the source as read.
#
# Certificate layout (157 bytes, both files):
#   [0:4]   theorem_id (u32, LE)
#   [4:36]  proof_hash (32 bytes, unread)
#   [36:40] theorems_covered (u32, LE)
#   [40:44] machine_state_invariants (u32, LE)
#   [44:60] backend (16 bytes, NUL-padded)
#   [60]    optimization_level (u8)
#   [61:125] signature (64 bytes, unread)
#   [125:157] public_key (32 bytes, unread)
# The proof hash, signature and public key are NEVER read:
# no signature verification is performed.
#
# The gates, in order (identical in both files):
#   1 — size == 157 (else error 2, early return)
#   2 — theorem_id in [0x0001, 0x000B]
#   3 — theorems_covered != 0
#   4 — machine_state_invariants != 0
#   5 — optimization_level <= 2
#   6 — backend in {"x86_64", "aarch64", "wasm32"} after
#       UTF-8 decode (invalid UTF-8 -> "") and trimming
#       trailing NULs
# Gate failures (2-6) collapse to error_code 1; success is 0.
#
# THE MESSAGE-TEXT DIFFERENCE (exact, between the two files):
#   crypto-wasm.rs HAS a `message: String` field:
#     success -> "Proof certificate valid"
#     failure -> the error strings joined with "; "
#     size gate -> pushes
#       "Certificate size must be 157 bytes, got {len}"
#       and returns it as the message.
#   lib.rs has NO message field at all, and its size gate
#   returns early WITHOUT pushing any message (the errors
#   Vec is simply dropped). All other gate strings are
#   identical in both files:
#     "Theorem ID out of range: 0x{:04X}"
#     "No theorems covered (bitmask is zero)"
#     "Machine state invariants must be non-zero"
#     "Optimization level out of range: {}"
#     "Unknown backend: {}"
#   This file implements the crypto-wasm.rs behavior as the
#   main function (validate-proof-certificate, WITH message)
#   and the lib.rs shape as a wrapper
#   (validate-proof-certificate-lib, WITHOUT message).
#
# Deviations from the original (each documented):
#  D1 — the UTF-8 decode of the backend field is reproduced
#       with a strict validator (utf8-valid?): Rust's
#       from_utf8 rejects overlong forms, surrogates and
#       code points > U+10FFFF, and this validator does
#       the same; invalid input yields "" exactly as
#       unwrap_or("") does.
#  D2 — theorem_id formatting uses Janet's %04X, which
#       matches Rust's {:04X} (uppercase hex, zero-padded
#       to 4, wider values print in full).
#
# Public API:
#   (validate-proof-certificate cert-bytes)
#     -> {:valid :theorem-id :theorems-covered :error-code
#         :message}  (crypto-wasm.rs shape)
#   (validate-proof-certificate-lib cert-bytes)
#     -> {:valid :theorem-id :theorems-covered :error-code}
#     (lib.rs shape, no message)
#   (proof-cert-errors cert-bytes)
#     -> array of error strings (the `errors` Vec)

(defn- s64->int
  "int/s64 -> plain int (exact for values < 2^53)."
  [x]
  (scan-number (string x)))

(defn- u32le
  "4 little-endian bytes at offset o of byte-tuple b -> int."
  [b o]
  (var acc (int/s64 0))
  (for i 0 4
    (set acc (bor acc (blshift (int/s64 (get b (+ o i))) (* i 8)))))
  (s64->int acc))

(defn- cont?
  "True iff byte b is a UTF-8 continuation byte."
  [b]
  (and (>= b 128) (<= b 191)))

(defn utf8-valid?
  "Strict UTF-8 validation of a byte string (rejects
   overlong forms, surrogates, > U+10FFFF, and truncated
   sequences), matching Rust's std::str::from_utf8."
  [s]
  (let [b (string/bytes s)
        n (length b)]
    (var ok true)
    (var i 0)
    (while (and ok (< i n))
      (let [b0 (get b i)]
        (cond
          (< b0 128)
          (set i (+ i 1))
          (and (>= b0 194) (<= b0 223))
          (if (and (< (+ i 1) n) (cont? (get b (+ i 1))))
            (set i (+ i 2))
            (set ok false))
          (= b0 224)
          (if (and (< (+ i 2) n)
                   (>= (get b (+ i 1)) 160) (<= (get b (+ i 1)) 191)
                   (cont? (get b (+ i 2))))
            (set i (+ i 3))
            (set ok false))
          (and (>= b0 225) (<= b0 236))
          (if (and (< (+ i 2) n)
                   (cont? (get b (+ i 1))) (cont? (get b (+ i 2))))
            (set i (+ i 3))
            (set ok false))
          (= b0 237)
          (if (and (< (+ i 2) n)
                   (>= (get b (+ i 1)) 128) (<= (get b (+ i 1)) 159)
                   (cont? (get b (+ i 2))))
            (set i (+ i 3))
            (set ok false))
          (and (>= b0 238) (<= b0 239))
          (if (and (< (+ i 2) n)
                   (cont? (get b (+ i 1))) (cont? (get b (+ i 2))))
            (set i (+ i 3))
            (set ok false))
          (= b0 240)
          (if (and (< (+ i 3) n)
                   (>= (get b (+ i 1)) 144) (<= (get b (+ i 1)) 191)
                   (cont? (get b (+ i 2))) (cont? (get b (+ i 3))))
            (set i (+ i 4))
            (set ok false))
          (and (>= b0 241) (<= b0 243))
          (if (and (< (+ i 3) n)
                   (cont? (get b (+ i 1)))
                   (cont? (get b (+ i 2))) (cont? (get b (+ i 3))))
            (set i (+ i 4))
            (set ok false))
          (= b0 244)
          (if (and (< (+ i 3) n)
                   (>= (get b (+ i 1)) 128) (<= (get b (+ i 1)) 143)
                   (cont? (get b (+ i 2))) (cont? (get b (+ i 3))))
            (set i (+ i 4))
            (set ok false))
          :else
          (set ok false))))
    ok))

(defn- trim-trailing-nul
  "Remove trailing NUL bytes from a byte string."
  [s]
  (let [b (string/bytes s)
        n (length b)]
    (var end n)
    (while (and (> end 0) (= (get b (- end 1)) 0))
      (-- end))
    (string/slice s 0 end)))

(defn- backend-string
  "The backend field [44:60] decoded as Rust does:
   from_utf8(...).unwrap_or(\"\").trim_end_matches('\\0')."
  [cert-bytes]
  (let [raw (string/slice cert-bytes 44 60)]
    (if (utf8-valid? raw)
      (trim-trailing-nul raw)
      "")))

(defn proof-cert-errors
  "The list of gate failures, in gate order (the `errors`
   Vec). For a wrong-size certificate this is the single
   size message, as crypto-wasm.rs pushes it."
  [cert-bytes]
  (let [errors @[]]
    (if (not= (length cert-bytes) 157)
      (array/push errors
        (string "Certificate size must be 157 bytes, got "
                (length cert-bytes)))
      (let [b (string/bytes cert-bytes)
            theorem-id (u32le b 0)
            covered (u32le b 36)
            invariants (u32le b 40)
            opt-level (get b 60)
            backend (backend-string cert-bytes)]
        (when (or (< theorem-id 1) (> theorem-id 11))
          (array/push errors
            (string/format "Theorem ID out of range: 0x%04X" theorem-id)))
        (when (= covered 0)
          (array/push errors "No theorems covered (bitmask is zero)"))
        (when (= invariants 0)
          (array/push errors "Machine state invariants must be non-zero"))
        (when (> opt-level 2)
          (array/push errors
            (string "Optimization level out of range: " opt-level)))
        (when (not (or (= backend "x86_64")
                       (= backend "aarch64")
                       (= backend "wasm32")))
          (array/push errors (string "Unknown backend: " backend)))))
    errors))

(defn- validate-proof-certificate*
  "Shared core: crypto-wasm.rs behavior (WITH message)."
  [cert-bytes]
  (if (not= (length cert-bytes) 157)
    (let [errors (proof-cert-errors cert-bytes)]
      {:valid false :theorem-id 0 :theorems-covered 0
       :error-code 2 :message (get errors 0)})
    (let [b (string/bytes cert-bytes)
          theorem-id (u32le b 0)
          covered (u32le b 36)
          errors (proof-cert-errors cert-bytes)
          valid (empty? errors)]
      {:valid valid :theorem-id theorem-id :theorems-covered covered
       :error-code (if valid 0 1)
       :message (if valid
                  "Proof certificate valid"
                  (string/join errors "; "))})))

(defn validate-proof-certificate
  "crypto-wasm.rs shape: result WITH the message field."
  [cert-bytes]
  (validate-proof-certificate* cert-bytes))

(defn validate-proof-certificate-lib
  "lib.rs shape: result WITHOUT the message field. (The
   lib.rs size gate also pushes no message, but since the
   message is dropped here anyway, the only observable
   difference from the crypto-wasm shape is the missing
   :message key.)"
  [cert-bytes]
  (let [r (validate-proof-certificate* cert-bytes)]
    {:valid (r :valid)
     :theorem-id (r :theorem-id)
     :theorems-covered (r :theorems-covered)
     :error-code (r :error-code)}))
