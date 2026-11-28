# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The gate passes (error 255) iff checks 1, 2, 3, and 8 pass — checks 4-7 are unimplemented and never fail — and the first failing check determines the error code.

# kernels/memory/mutation-validate-gate.janet — 8-point mutation
# validation gate (K96).
#
# Original: native/mutation-validator.asm
#   (mutation_validate_gate, lines 28-131). The NASM was never
#   assembled on this host; this is translated from the source
#   as read.
#
# mutation_event struct layout (64 bytes, asm lines 10-19):
#   [0]   mutation_id (u64)
#   [8]   generation_before (u64)
#   [16]  generation_after (u64)
#   [24]  actor (u64)
#   [32]  target (u64)
#   [40]  operation (u32)
#   [44]  reserved (u32)
#   [48]  old_digest (u64 ptr)
#   [56]  new_digest (u64 ptr)
# validation_result (asm lines 21-23):
#   [0]   passes_gate (u8, 1=pass, 0=fail)
#   [1]   error_code (u8, 1-8 for the failed check, 255=pass)
#
# The checks, in order (asm line references):
#   1 — target exists or allocation requested (:44-51):
#       target == 0 skips the check (allocation case);
#       otherwise target >= object_store->count fails.
#   2 — old_digest non-null (:57-62).
#   3 — new_digest non-null (:68-73).
#   4 — replacement well-formed: UNIMPLEMENTED-IN-ORIGINAL
#       (:79-81 "; CHECK 4: replacement well-formed (always
#       true, placeholder)" then an unconditional jump).
#   5 — all references valid: UNIMPLEMENTED-IN-ORIGINAL
#       (:83-85, same shape).
#   6 — code is valid: UNIMPLEMENTED-IN-ORIGINAL (:87-89).
#   7 — invariants preserved: UNIMPLEMENTED-IN-ORIGINAL
#       (:91-93).
#   8 — generation advances (:95-101): generation_after >
#       generation_before, via K97's predicate (which is the
#       same cmp/jle as the helper the asm's check 8 inlines).
#
# Deviations from the original (each documented):
#  D1 — checks 4-7 are NOT invented here. The original has
#       no check at all for them (unconditional jumps past
#       placeholder comments), so this file reports them as
#       :unimplemented-checks [4 5 6 7] in every result and
#       never fails on them. Error codes 4-7 are unreachable
#       in the original, and unreachable here too.
#  D2 — the original takes pointers (event*, store*,
#       result*). This file takes the 64-byte event struct
#       as a string and the object store's count as an
#       int/s64, and returns a struct. The event is parsed
#       as little-endian u64/u32 fields; field values are
#       int/s64 (signed 64-bit, matching the NASM's signed
#       `jge` in check 1, :50, and `jle` in check 8, :100).
#  D3 — the original has no input-length validation (a
#       short struct is undefined behavior there). A
#       non-64-byte event returns {:passes false
#       :error-code 0 :failed-check :invalid-input ...} as a
#       Janet-side guard; error-code 0 is unused by the
#       original (its failures are 1-8, pass is 255).
#  D4 — the "digest matches" wording of checks 2-3
#       (:57, :68) is a simplification in the original
#       itself: only non-null is tested, no digest bytes are
#       ever compared. This file reproduces the non-null
#       test exactly (a zero pointer value fails).
#
# Public API:
#   (mutation-validate-gate event-bytes store-count)
#     -> {:passes bool :error-code int :failed-check int-or-keyword
#         :unimplemented-checks [4 5 6 7]}
#     :error-code 255 = pass, 1/2/3/8 = the failed check,
#     0 = :invalid-input guard (see D3)
#   (parse-mutation-event event-bytes)
#     -> {:mutation-id :generation-before :generation-after
#         :actor :target :operation :reserved
#         :old-digest :new-digest} (int/s64 values)

(import ./generation-monotonic :as gm)

(def unimplemented-checks [4 5 6 7])

(defn- parse-u64le
  "8 little-endian bytes at offset o -> int/s64 (wrapping
   two's-complement, exactly the u64 bit pattern as signed)."
  [b o]
  (var acc (int/s64 0))
  (for i 0 8
    (set acc (bor acc (blshift (int/s64 (get b (+ o i))) (* i 8)))))
  acc)

(defn- s64->int
  "int/s64 -> plain int (exact for values < 2^53)."
  [x]
  (scan-number (string x)))

(defn- parse-u32le
  "4 little-endian bytes at offset o -> plain int."
  [b o]
  (var acc (int/s64 0))
  (for i 0 4
    (set acc (bor acc (blshift (int/s64 (get b (+ o i))) (* i 8)))))
  (s64->int acc))

(defn parse-mutation-event
  "Parse a 64-byte mutation_event struct into a struct of
   int/s64 fields (operation/reserved are plain ints)."
  [event-bytes]
  (let [b (string/bytes event-bytes)]
    {:mutation-id (parse-u64le b 0)
     :generation-before (parse-u64le b 8)
     :generation-after (parse-u64le b 16)
     :actor (parse-u64le b 24)
     :target (parse-u64le b 32)
     :operation (parse-u32le b 40)
     :reserved (parse-u32le b 44)
     :old-digest (parse-u64le b 48)
     :new-digest (parse-u64le b 56)}))

(defn mutation-validate-gate
  "Run the 8-point gate. store-count is the object store's
   count (int/s64). Checks 4-7 are unimplemented in the
   original and never fail; they are listed in
   :unimplemented-checks on every result."
  [event-bytes store-count]
  (if (not= (length event-bytes) 64)
    {:passes false :error-code 0 :failed-check :invalid-input
     :unimplemented-checks unimplemented-checks}
    (let [ev (parse-mutation-event event-bytes)
          target (ev :target)
          failed
          (cond
            # Check 1: target == 0 is the allocation case
            # (skips); otherwise target >= count fails.
            (and (not= target (int/s64 0))
                 (>= target store-count))
            1
            # Check 2: old_digest non-null.
            (= (ev :old-digest) (int/s64 0))
            2
            # Check 3: new_digest non-null.
            (= (ev :new-digest) (int/s64 0))
            3
            # Checks 4-7: placeholders, always pass.
            # Check 8: generation advances.
            (not (gm/generation-monotonic?
                   (ev :generation-before) (ev :generation-after)))
            8
            :else nil)]
      (if (nil? failed)
        {:passes true :error-code 255 :failed-check nil
         :unimplemented-checks unimplemented-checks}
        {:passes false :error-code failed :failed-check failed
         :unimplemented-checks unimplemented-checks}))))
