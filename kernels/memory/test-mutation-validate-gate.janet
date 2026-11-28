# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-mutation-validate-gate.janet — tests for K96.
#
# The gate is translated from native/mutation-validator.asm
# (mutation_validate_gate, lines 28-131). Checks 4-7 are
# placeholders in the original (unconditional jumps past
# "always true, placeholder" comments) and are asserted
# here as UNIMPLEMENTED-IN-ORIGINAL, never as passing
# checks of invented logic.
#
# Run: janet test-mutation-validate-gate.janet   (from kernels/memory/).

(import ./mutation-validate-gate :as g)
(import ./generation-monotonic :as gm)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn s64 [n] (int/s64 n))

(defn s64->int
  [x]
  (scan-number (string x)))

(defn u64le
  "Plain int n (< 2^53) -> 8 little-endian bytes."
  [n]
  (let [buf @""]
    (for i 0 8
      (buffer/push-byte buf (s64->int (band (brshift (int/s64 n) (* i 8)) (int/s64 255)))))
    (string buf)))

(defn u32le
  "Plain int n (< 2^32) -> 4 little-endian bytes."
  [n]
  (let [buf @""]
    (for i 0 4
      (buffer/push-byte buf (s64->int (band (brshift (int/s64 n) (* i 8)) (int/s64 255)))))
    (string buf)))

(defn make-event
  "Build a 64-byte mutation_event struct from an options
   struct. Keys: :id :before :after :actor :target :op
   :old-digest :new-digest (plain ints; digests are pointer
   values, 0 = NULL)."
  [opts]
  (let [id (get opts :id 1)
        before (get opts :before 5)
        after (get opts :after 6)
        actor (get opts :actor 7)
        target (get opts :target 0)
        op (get opts :op 1)
        old-digest (get opts :old-digest 4096)
        new-digest (get opts :new-digest 8192)]
    (string (u64le id) (u64le before) (u64le after) (u64le actor)
            (u64le target) (u32le op) (u32le 0)
            (u64le old-digest) (u64le new-digest))))

# --- struct parsing --------------------------------------------------------------

(check "event parses: all fields"
  (g/parse-mutation-event (make-event {:id 9 :before 5 :after 6 :actor 7 :target 3 :op 2 :old-digest 4096 :new-digest 8192}))
  {:mutation-id (s64 9) :generation-before (s64 5)
   :generation-after (s64 6) :actor (s64 7) :target (s64 3)
   :operation 2 :reserved 0
   :old-digest (s64 4096) :new-digest (s64 8192)})
(check "event length is 64"
  (length (make-event {})) 64)

# --- the passing case ---------------------------------------------------------------

(check "valid event passes with error 255"
  (g/mutation-validate-gate (make-event {}) (s64 10))
  {:passes true :error-code 255 :failed-check nil
   :unimplemented-checks [4 5 6 7]})
(check "allocation case (target 0) passes"
  (g/mutation-validate-gate (make-event {:target 0}) (s64 0))
  {:passes true :error-code 255 :failed-check nil
   :unimplemented-checks [4 5 6 7]})

# --- check 1 -------------------------------------------------------------------------

(check "check 1: target >= count fails"
  (g/mutation-validate-gate (make-event {:target 10}) (s64 10))
  {:passes false :error-code 1 :failed-check 1
   :unimplemented-checks [4 5 6 7]})
(check "check 1: target 11 of 10 fails"
  (g/mutation-validate-gate (make-event {:target 11}) (s64 10))
  {:passes false :error-code 1 :failed-check 1
   :unimplemented-checks [4 5 6 7]})
(check "check 1: target 9 of 10 passes the check (fails later only if another check fails)"
  (get (g/mutation-validate-gate (make-event {:target 9}) (s64 10)) :error-code)
  255)

# --- checks 2-3 ------------------------------------------------------------------------

(check "check 2: null old_digest fails"
  (g/mutation-validate-gate (make-event {:old-digest 0}) (s64 10))
  {:passes false :error-code 2 :failed-check 2
   :unimplemented-checks [4 5 6 7]})
(check "check 3: null new_digest fails"
  (g/mutation-validate-gate (make-event {:new-digest 0}) (s64 10))
  {:passes false :error-code 3 :failed-check 3
   :unimplemented-checks [4 5 6 7]})
(check "check 2 fires before check 3"
  (get (g/mutation-validate-gate (make-event {:old-digest 0 :new-digest 0}) (s64 10)) :error-code)
  2)
(check "check 1 fires before check 2"
  (get (g/mutation-validate-gate (make-event {:target 99 :old-digest 0}) (s64 10)) :error-code)
  1)

# --- checks 4-7: unimplemented in the original ------------------------------------------

(check "checks 4-7 are reported unimplemented, never failed"
  (get (g/mutation-validate-gate (make-event {}) (s64 10)) :unimplemented-checks)
  [4 5 6 7])
(check "a failing event still lists 4-7 as unimplemented"
  (get (g/mutation-validate-gate (make-event {:target 99}) (s64 10)) :unimplemented-checks)
  [4 5 6 7])

# --- check 8 (via K97) --------------------------------------------------------------------

(check "check 8: after == before fails"
  (g/mutation-validate-gate (make-event {:before 6 :after 6}) (s64 10))
  {:passes false :error-code 8 :failed-check 8
   :unimplemented-checks [4 5 6 7]})
(check "check 8: after < before fails"
  (g/mutation-validate-gate (make-event {:before 6 :after 5}) (s64 10))
  {:passes false :error-code 8 :failed-check 8
   :unimplemented-checks [4 5 6 7]})
(check "check 8 agrees with K97's predicate"
  (gm/generation-monotonic? (s64 5) (s64 6)) true)

# --- invalid input guard (Janet-side, D3) ---------------------------------------------------

(check "short event is the invalid-input guard"
  (g/mutation-validate-gate (string/repeat "x" 63) (s64 10))
  {:passes false :error-code 0 :failed-check :invalid-input
   :unimplemented-checks [4 5 6 7]})
(check "empty event is the invalid-input guard"
  (g/mutation-validate-gate "" (s64 10))
  {:passes false :error-code 0 :failed-check :invalid-input
   :unimplemented-checks [4 5 6 7]})

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
