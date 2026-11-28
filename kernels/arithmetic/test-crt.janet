# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-crt.janet — reference equivalence
# tests for the CRT oracle (kernels/arithmetic/crt.janet).
#
# References:
#  R1 — the AssemblyScript engine (olsl/crt.ts): the ZM-02
#       oracle with M = 977 x 983 x 991 x 997, a = 123456789,
#       b = 987654321, (a + b) mod M = 1111111110.
#  R2 — the OLSL engine's verified verify-mode assertions
#       (olsl/engine.ts): M factors into 977 983 991 997,
#       pairwise coprime, product == M, reconstruction ==
#       1111111110, direct mod == 1111111110, crt-check true.
#
# The CRT result is COMPUTED, never hardcoded: every test
# below computes the reconstruction from a, b, and the moduli
# and asserts it equals the expected value (and equals the
# direct modular computation). The constant zm02-expected is
# the assertion target, exactly as ZM02_EXPECTED is in the
# source.
#
# Run: janet test-crt.janet   (from kernels/arithmetic/).

(import ./crt :as c)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- checked i64 arithmetic (R1: the AS checked ops) ---
  (check "add" (c/checked-add (int/s64 2) (int/s64 3)) (int/s64 5))
  (check "sub" (c/checked-sub (int/s64 10) (int/s64 3)) (int/s64 7))
  (check "mul" (c/checked-mul (int/s64 6) (int/s64 7)) (int/s64 42))
  (check "div" (c/checked-div (int/s64 17) (int/s64 5)) (int/s64 3))
  (check "neg" (c/checked-neg (int/s64 5)) (int/s64 -5))
  (check-err "overflow-add" (fn [] (c/checked-add c/i64-max (int/s64 1)))
             "integer overflow")
  (check-err "overflow-sub" (fn [] (c/checked-sub c/i64-min (int/s64 1)))
             "integer overflow")
  (check-err "overflow-mul" (fn [] (c/checked-mul c/i64-max (int/s64 2)))
             "integer overflow")
  (check-err "overflow-mul-min-neg1"
             (fn [] (c/checked-mul c/i64-min (int/s64 -1)))
             "integer overflow")
  (check-err "overflow-neg-min" (fn [] (c/checked-neg c/i64-min))
             "integer overflow")
  (check-err "div-by-zero" (fn [] (c/checked-div (int/s64 5) c/s64-zero))
             "division by zero")
  # --- mod-pos / gcd / egcd / mod-inv (R1) ---
  (check "mod-pos-neg" (c/mod-pos (int/s64 -7) (int/s64 3)) (int/s64 2))
  (check "mod-pos-pos" (c/mod-pos (int/s64 7) (int/s64 3)) (int/s64 1))
  (check "gcd" (c/gcd (int/s64 12) (int/s64 8)) (int/s64 4))
  (check "gcd-neg" (c/gcd (int/s64 -12) (int/s64 8)) (int/s64 4))
  (check "gcd-coprime" (c/gcd (int/s64 977) (int/s64 983)) (int/s64 1))
  (check "egcd" (c/egcd (int/s64 30) (int/s64 18))
         [(int/s64 6) (int/s64 -1) (int/s64 2)])
  (check "egcd-bezout" (c/egcd (int/s64 3) (int/s64 5))
         [(int/s64 1) (int/s64 2) (int/s64 -1)])
  (check "mod-inv" (c/mod-inv (int/s64 3) (int/s64 11)) (int/s64 4))
  (check "mod-inv-none" (c/mod-inv (int/s64 6) (int/s64 10)) (int/s64 -1))
  # --- factor (R1: M factors into 977 983 991 997) ---
  (check "factor-M" (c/factor c/zm02-m)
         [(int/s64 977) (int/s64 983) (int/s64 991) (int/s64 997)])
  (check "factor-60" (c/factor (int/s64 60))
         [(int/s64 2) (int/s64 2) (int/s64 3) (int/s64 5)])
  (check "factor-prime" (c/factor (int/s64 13)) [(int/s64 13)])
  (check "factor-1" (c/factor (int/s64 1)) [])
  # --- pairwise coprime + product (R2) ---
  (check "pairwise-coprime" (c/pairwise-coprime c/moduli) true)
  (check "pairwise-not-coprime"
         (c/pairwise-coprime @[(int/s64 6) (int/s64 10)]) false)
  (check "product" (c/product c/moduli) c/zm02-m)
  # --- the ZM-02 oracle (R2): computed, then asserted ---
  (let [residues (tuple ;(map (fn [mi] (c/mod-pos (c/checked-add c/zm02-a c/zm02-b) mi))
                              c/moduli))
        recon (c/crt-reconstruct residues c/moduli)
        direct (c/direct-mod c/zm02-a c/zm02-b c/zm02-m)]
    (check "residues"
           residues
           [(int/s64 274) (int/s64 652) (int/s64 919) (int/s64 472)])
    (check "crt-reconstruct" recon c/zm02-expected)
    (check "direct-mod" direct c/zm02-expected)
    (check "recon-eq-direct" recon direct)
    (check "crt-check" (c/crt-check c/zm02-a c/zm02-b c/moduli) true))
  # --- negative tests (R2) ---
  (check "crt-check-non-coprime"
         (c/crt-check c/zm02-a c/zm02-b @[(int/s64 6) (int/s64 10)]) false)
  (check-err "crt-check-zero-modulus"
             (fn [] (c/crt-check c/zm02-a c/zm02-b @[(int/s64 0) (int/s64 7)]))
             "modulus must be positive")
  (check-err "crt-check-negative-modulus"
             (fn [] (c/crt-check c/zm02-a c/zm02-b @[(int/s64 -3) (int/s64 7)]))
             "modulus must be positive")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
