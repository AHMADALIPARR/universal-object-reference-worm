# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-generation-monotonic.janet — tests for K97.
#
# The helper is translated from
# native/mutation-validator.asm:140-152
# (check_generation_monotonic: 1 iff after > before, signed
# compare). The NASM was never assembled on this host.
#
# Run: janet test-generation-monotonic.janet   (from kernels/memory/).

(import ./generation-monotonic :as g)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn s64 [n] (int/s64 n))

(check "after greater passes"
  (g/generation-monotonic? (s64 5) (s64 6)) true)
(check "after equal fails"
  (g/generation-monotonic? (s64 5) (s64 5)) false)
(check "after smaller fails"
  (g/generation-monotonic? (s64 6) (s64 5)) false)
(check "zero to one passes"
  (g/generation-monotonic? (s64 0) (s64 1)) true)
(check "one to zero fails"
  (g/generation-monotonic? (s64 1) (s64 0)) false)
(check "large values: 2^62 to 2^62+1 passes"
  (g/generation-monotonic? (int/s64 "4611686018427387904") (int/s64 "4611686018427387905")) true)
(check "max int/s64 to itself fails"
  (g/generation-monotonic? (int/s64 "9223372036854775807") (int/s64 "9223372036854775807")) false)
# Signed semantics (D1): 2^63-1 compared against the wrapped
# bit pattern of 2^63 (negative as int/s64) is NOT monotonic
# — exactly as the NASM's signed jle would decide.
(check "signed: max-int/s64 vs wrapped 2^63 fails"
  (g/generation-monotonic? (int/s64 "9223372036854775807") (blshift (s64 1) 63)) false)
(check "plain-int arguments coerce"
  (g/generation-monotonic? 5 6) true)
(check "plain-int equal fails"
  (g/generation-monotonic? 5 5) false)

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
