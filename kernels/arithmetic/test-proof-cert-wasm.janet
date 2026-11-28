# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-proof-cert-wasm.janet — tests for K98.
#
# The gates are translated from native/src/lib.rs and
# native/crypto-wasm.rs (validate_proof_certificate_wasm).
# The test asserts the exact message-text difference between
# the two files: crypto-wasm.rs has a message field (with the
# size message on the size gate); lib.rs has none.
#
# Run: janet test-proof-cert-wasm.janet   (from kernels/arithmetic/).

(import ./proof-cert-wasm :as p)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn s64->int
  [x]
  (scan-number (string x)))

(defn u32le-bytes
  "Plain int n -> 4 little-endian bytes."
  [n]
  (let [buf @""]
    (for i 0 4
      (buffer/push-byte buf (s64->int (band (brshift (int/s64 n) (* i 8)) (int/s64 255)))))
    (string buf)))

(defn make-cert
  "Build a 157-byte certificate from an options struct.
   Keys: :theorem :covered :invariants :backend :opt
   (backend is a string placed at [44:60], NUL-padded)."
  [opts]
  (let [theorem (get opts :theorem 1)
        covered (get opts :covered 15)
        invariants (get opts :invariants 7)
        backend (get opts :backend "x86_64")
        opt (get opts :opt 2)
        buf @""]
    (buffer/push buf (u32le-bytes theorem))
    (buffer/push buf (string/repeat "\0" 32))
    (buffer/push buf (u32le-bytes covered))
    (buffer/push buf (u32le-bytes invariants))
    (buffer/push buf backend)
    (buffer/push buf (string/repeat "\0" (- 16 (length backend))))
    (buffer/push-byte buf opt)
    (buffer/push buf (string/repeat "\0" 64))
    (buffer/push buf (string/repeat "\0" 32))
    (string buf)))

(check "cert builder makes 157 bytes"
  (length (make-cert {})) 157)

# --- the Rust test's valid case -----------------------------------------------------

(check "Rust valid case passes (crypto-wasm shape)"
  (p/validate-proof-certificate (make-cert {}))
  {:valid true :theorem-id 1 :theorems-covered 15
   :error-code 0 :message "Proof certificate valid"})
(check "Rust valid case passes (lib shape, no message)"
  (p/validate-proof-certificate-lib (make-cert {}))
  {:valid true :theorem-id 1 :theorems-covered 15 :error-code 0})
(check "lib result has no :message key"
  (get (p/validate-proof-certificate-lib (make-cert {})) :message)
  nil)

# --- gate 1: size ----------------------------------------------------------------------

(check "size 156 fails with error 2 and the size message"
  (p/validate-proof-certificate (string/repeat "\0" 156))
  {:valid false :theorem-id 0 :theorems-covered 0
   :error-code 2
   :message "Certificate size must be 157 bytes, got 156"})
(check "size 158 fails with error 2 and the size message"
  (p/validate-proof-certificate (string (make-cert {}) "\0"))
  {:valid false :theorem-id 0 :theorems-covered 0
   :error-code 2
   :message "Certificate size must be 157 bytes, got 158"})
(check "size gate: lib shape has no message either"
  (p/validate-proof-certificate-lib (string/repeat "\0" 156))
  {:valid false :theorem-id 0 :theorems-covered 0 :error-code 2})
(check "size gate error list"
  (p/proof-cert-errors (string/repeat "\0" 100))
  @["Certificate size must be 157 bytes, got 100"])

# --- gate 2: theorem id -------------------------------------------------------------------

(check "theorem 0 fails"
  (get (p/validate-proof-certificate (make-cert {:theorem 0})) :message)
  "Theorem ID out of range: 0x0000")
(check "theorem 0x000C fails"
  (get (p/validate-proof-certificate (make-cert {:theorem 12})) :message)
  "Theorem ID out of range: 0x000C")
(check "theorem 0x000B (max) passes"
  (get (p/validate-proof-certificate (make-cert {:theorem 11})) :valid)
  true)
(check "theorem 0x0001 (min) passes"
  (get (p/validate-proof-certificate (make-cert {:theorem 1})) :valid)
  true)

# --- gates 3-5 ------------------------------------------------------------------------------

(check "covered 0 fails"
  (get (p/validate-proof-certificate (make-cert {:covered 0})) :message)
  "No theorems covered (bitmask is zero)")
(check "invariants 0 fails"
  (get (p/validate-proof-certificate (make-cert {:invariants 0})) :message)
  "Machine state invariants must be non-zero")
(check "opt 3 fails"
  (get (p/validate-proof-certificate (make-cert {:opt 3})) :message)
  "Optimization level out of range: 3")
(check "opt 255 fails"
  (get (p/validate-proof-certificate (make-cert {:opt 255})) :message)
  "Optimization level out of range: 255")
(check "opt 0 passes"
  (get (p/validate-proof-certificate (make-cert {:opt 0})) :valid)
  true)

# --- gate 6: backend --------------------------------------------------------------------------

(check "backend aarch64 passes"
  (get (p/validate-proof-certificate (make-cert {:backend "aarch64"})) :valid)
  true)
(check "backend wasm32 passes"
  (get (p/validate-proof-certificate (make-cert {:backend "wasm32"})) :valid)
  true)
(check "backend arm64 fails"
  (get (p/validate-proof-certificate (make-cert {:backend "arm64"})) :message)
  "Unknown backend: arm64")
(check "backend empty fails"
  (get (p/validate-proof-certificate (make-cert {:backend ""})) :message)
  "Unknown backend: ")
(check "backend with trailing NULs passes (trimmed)"
  (get (p/validate-proof-certificate (make-cert {:backend "x86_64"})) :valid)
  true)

# --- multiple failures join with "; " in gate order -----------------------------------------------

(check "multiple failures join in gate order"
  (get (p/validate-proof-certificate (make-cert {:theorem 0 :covered 0 :invariants 0 :opt 9 :backend "nope"})) :message)
  "Theorem ID out of range: 0x0000; No theorems covered (bitmask is zero); Machine state invariants must be non-zero; Optimization level out of range: 9; Unknown backend: nope")
(check "multiple failures: error code is 1"
  (get (p/validate-proof-certificate (make-cert {:theorem 0 :covered 0})) :error-code)
  1)

# --- UTF-8 handling (D1) ----------------------------------------------------------------------------

(check "utf8-valid? accepts plain ASCII"
  (p/utf8-valid? "x86_64") true)
(check "utf8-valid? accepts a 2-byte sequence"
  (p/utf8-valid? "é") true)
(check "utf8-valid? rejects a lone continuation byte"
  (p/utf8-valid? (string (string/repeat "\0" 15) (let [b @""] (buffer/push-byte b 128) (string b)))) false)
(check "invalid UTF-8 backend decodes to empty"
  (get (p/validate-proof-certificate
         (let [cert (make-cert {:backend "x86_64"})
               buf (buffer/new 157)]
           (buffer/push buf (string/slice cert 0 44))
           (buffer/push-byte buf 255)
           (buffer/push buf (string/slice cert 45 157))
           (string buf)))
       :message)
  "Unknown backend: ")

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
