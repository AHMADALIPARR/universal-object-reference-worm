# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Downgrade is monotone and non-negative: the result is always >= 0, shift 0 returns the 32-bit-coerced rights unchanged, and a larger shift never increases the result.

# kernels/symbolic/capability-downgrade.janet — K20:
# Capability downgrade shift.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/emojiscript.cljs
#     capability-downgrade
# See audit/kernels.md K20.
#
# Contracts: (capability-downgrade rights from-level
# to-level) -> int >= 0, defined as
#   (max 0 (rights >> (from - to)))
# called with defaults from=7, to=3 (shift 4) by the
# :ReadOnly arm of execute-emojiscript (K19).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Explicit shift-count validation. The original
#      assumes from >= to; with from < to the JS `>>`
#      masks the negative shift count mod 32 and silently
#      produces a large shift (audit K20 point 3). The
#      Janet version errors
#      "capability-downgrade: from-level must be >=
#      to-level" instead of silently shifting.
#  D2. 32-bit shift semantics, made explicit. JS bit ops
#      coerce their operand to a signed 32-bit int; Janet
#      bit ops are 64-bit. to-i32 coerces a value to the
#      signed 32-bit range first, so (capability-downgrade
#      255 7 3) is 15 exactly as in JS, and a rights value
#      above 2^31 behaves as its 32-bit truncation. to-i32
#      is exported for K19's :And/:Or/:Xor arms, which
#      share the same JS 32-bit coercion.
#  D3. The result is clamped at 0 from below (max 0 …),
#      as in the original, so a negative coerced rights
#      value downgrades to 0 rather than staying negative.

(def i32-min (int/s64 "-2147483648"))
(def i32-max (int/s64 "2147483647"))
(def u32-mod (int/s64 "4294967296"))
(def u32-mask (int/s64 "4294967295"))

(defn to-i32 [n]
  # Coerce an integer to the signed 32-bit range, as JS bit
  # ops do (low 32 bits, then sign-extend).
  (let [low (band n u32-mask)]
    (if (> low i32-max)
      (- low u32-mod)
      low)))

(defn capability-downgrade [rights from-level to-level]
  (when (< from-level to-level)
    (error "capability-downgrade: from-level must be >= to-level"))
  (let [shift (- from-level to-level)
        shifted (brshift (to-i32 rights) shift)]
    (if (< shifted (int/s64 0))
      (int/s64 0)
      shifted)))
