# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: generation-monotonic? returns true iff after > before under signed 64-bit comparison.

# kernels/memory/generation-monotonic.janet — generation
# monotonicity helper (K97).
#
# Original: native/mutation-validator.asm
#   (check_generation_monotonic, lines 140-152):
#     ; rdi = generation_before (u64)
#     ; rsi = generation_after (u64)
#     ; return: 1 if after > before, 0 otherwise
#     cmp rsi, rdi
#     jle .not_monotonic
#     mov eax, 1
#     ret
#   .not_monotonic:
#     xor eax, eax
#     ret
# The NASM was never assembled on this host; this is
# translated from the source as read.
#
# Deviations from the original (each documented):
#  D1 — the NASM compares with `jle`, a SIGNED comparison
#       on the u64 values. This Janet version compares
#       int/s64 values, which are also signed 64-bit, so
#       the comparison agrees EXACTLY with the original,
#       including for values >= 2^63 (which read as
#       negative in both). Callers must pass int/s64
#       values (as produced by mutation-validate-gate's
#       struct parser); plain-int arguments are coerced
#       with (int/s64 x), which is exact for x < 2^63.
#  D2 — the return is a Janet boolean (true/false) rather
#       than the NASM's 1/0 in eax; the meaning is
#       identical (true iff after > before).
#
# Public API:
#   (generation-monotonic? before after) -> bool
#     true iff after > before (signed 64-bit comparison)

(defn generation-monotonic?
  "True iff after > before, signed 64-bit comparison,
   exactly as the NASM helper's cmp/jle."
  [before after]
  (let [b (if (= (type before) :core/s64) before (int/s64 before))
        a (if (= (type after) :core/s64) after (int/s64 after))]
    (> a b)))
