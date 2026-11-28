# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-validate-mutation.janet — tests for K95.
#
# The gates are translated from native/src/lib.rs
# (validate_mutation_wasm, identical in crypto-wasm.rs).
# The test asserts the lib.rs result shape (no message) and
# each gate separately, including the two gaps the original
# leaves open (source==native passes; bytecode/native
# all-zeros pass).
#
# Run: janet test-validate-mutation.janet   (from kernels/arithmetic/).

(import ./validate-mutation :as m)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn byte-str
  "A 1-byte string with byte value b."
  [b]
  (let [buf @""]
    (buffer/push-byte buf b)
    (string buf)))

(defn h32 [b]
  (string/repeat (byte-str b) 32))

(defn h64 [b]
  (string/repeat (byte-str b) 64))

# --- the Rust test's valid case -------------------------------------------------

(check "Rust valid case passes"
  (m/validate-mutation 1 5 (h32 1) (h32 2) (h32 3) (h64 4))
  {:valid true :error-code 0})
(check "Rust valid case has no gate errors"
  (m/mutation-gate-errors 1 5 (h32 1) (h32 2) (h32 3) (h64 4))
  @[])

# --- each gate ------------------------------------------------------------------

(check "gate 1: event_id 0 fails"
  (m/validate-mutation 0 5 (h32 1) (h32 2) (h32 3) (h64 4))
  {:valid false :error-code 1})
(check "gate 1 error string"
  (m/mutation-gate-errors 0 5 (h32 1) (h32 2) (h32 3) (h64 4))
  @["Event ID must be non-zero"])
(check "gate 2: generation 0x80000000 fails"
  (m/validate-mutation 1 2147483648 (h32 1) (h32 2) (h32 3) (h64 4))
  {:valid false :error-code 1})
(check "gate 2: generation 0x7FFFFFFF passes"
  (m/validate-mutation 1 2147483647 (h32 1) (h32 2) (h32 3) (h64 4))
  {:valid true :error-code 0})
(check "gate 3: source hash 31 bytes fails"
  (m/validate-mutation 1 5 (string/repeat (byte-str 1) 31) (h32 2) (h32 3) (h64 4))
  {:valid false :error-code 1})
(check "gate 4: bytecode hash 33 bytes fails"
  (m/validate-mutation 1 5 (h32 1) (string/repeat (byte-str 2) 33) (h32 3) (h64 4))
  {:valid false :error-code 1})
(check "gate 5: native hash 0 bytes fails"
  (m/validate-mutation 1 5 (h32 1) (h32 2) "" (h64 4))
  {:valid false :error-code 1})
(check "gate 6: signature 63 bytes fails"
  (m/validate-mutation 1 5 (h32 1) (h32 2) (h32 3) (string/repeat (byte-str 4) 63))
  {:valid false :error-code 1})
(check "gate 7: source == bytecode fails"
  (m/validate-mutation 1 5 (h32 1) (h32 1) (h32 3) (h64 4))
  {:valid false :error-code 1})
(check "gate 7: bytecode == native fails"
  (m/validate-mutation 1 5 (h32 1) (h32 2) (h32 2) (h64 4))
  {:valid false :error-code 1})
(check "gate 7 error string"
  (m/mutation-gate-errors 1 5 (h32 1) (h32 1) (h32 3) (h64 4))
  @["Hash aliasing detected (hashes must be distinct)"])
(check "gate 8: source all-zeros fails"
  (m/validate-mutation 1 5 (h32 0) (h32 2) (h32 3) (h64 4))
  {:valid false :error-code 1})
(check "gate 8 error string"
  (m/mutation-gate-errors 1 5 (h32 0) (h32 2) (h32 3) (h64 4))
  @["Source hash is all-zeros (invalid)"])

# --- the gaps (original behavior, preserved) --------------------------------------

(check "gap D3: source == native (bytecode distinct) PASSES"
  (m/validate-mutation 1 5 (h32 1) (h32 2) (h32 1) (h64 4))
  {:valid true :error-code 0})
(check "gap D4: bytecode all-zeros PASSES"
  (m/validate-mutation 1 5 (h32 1) (h32 0) (h32 3) (h64 4))
  {:valid true :error-code 0})
(check "gap D4: native all-zeros PASSES"
  (m/validate-mutation 1 5 (h32 1) (h32 2) (h32 0) (h64 4))
  {:valid true :error-code 0})

# --- multiple failures accumulate, in gate order -----------------------------------

(check "multiple failures accumulate in gate order"
  (m/mutation-gate-errors 0 2147483648 (h32 0) (h32 0) (h32 0) (h64 4))
  @["Event ID must be non-zero"
    "Generation counter overflow"
    "Hash aliasing detected (hashes must be distinct)"
    "Source hash is all-zeros (invalid)"])

# --- the result carries no message (lib.rs shape) ----------------------------------

(check "result has exactly :valid and :error-code"
  (tuple ;(sorted (keys (m/validate-mutation 1 5 (h32 1) (h32 2) (h32 3) (h64 4)))))
  [:error-code :valid])

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
