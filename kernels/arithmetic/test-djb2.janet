# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-djb2.janet — reference equivalence
# tests for K40 (djb2 string hash).
#
# References:
#  R1 — governance/worm-chain.mjs: djb2.
#  R2 — Node oracle: the same function run under node
#       (values below were produced by running the
#       original JS djb2 on each input).
#
# Run: janet test-djb2.janet (from kernels/arithmetic/).

(import ./djb2 :as d)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- seed / empty (R1: h0 = 5381) ---
  (check "hash-empty" (d/djb2-hash "") (int/s64 5381))
  (check "seal-empty" (d/djb2 "") "00001505-worm-0")
  # --- node-oracle vectors (R2) ---
  (check "seal-hello" (d/djb2 "hello") "0a9cede7-worm-5")
  (check "seal-genesis" (d/djb2 "GENESIS") "f81620c5-worm-7")
  (check "seal-abc" (d/djb2 "abc") "0b873285-worm-3")
  (check "seal-fox" (d/djb2 "The quick brown fox jumps over the lazy dog")
         "b679b80a-worm-2b")
  (check "hash-hello" (d/djb2-hash "hello") (int/s64 178056679))
  # 0x0a9cede7 = 178056679.
  # --- single char: 5381*33 ^ code ---
  (check "hash-a" (d/djb2-hash "a") (int/s64 177604))
  # 5381*33 = 177573; 177573 ^ 97 = 177604.
  (check "seal-a" (d/djb2 "a") "0002b5c4-worm-1")
  # --- determinism + avalanche (same input, same seal;
  #     one char differs, seal differs) ---
  (check "deterministic" (d/djb2 "hello") (d/djb2 "hello"))
  (check "differs" (not= (d/djb2 "hello") (d/djb2 "hellp")) true)
  # --- UTF-16 code units (D2): "é" is one code unit
  # (U+00E9), so length suffix is 1; the astral "😀"
  # (U+1F600) is a surrogate pair, length suffix 2.
  (check "units-e-acute" (d/utf16-units "é") [233])
  (check "units-astral" (d/utf16-units "😀") [55357 56832])
  (check "seal-e-acute" (d/djb2 "é") "0002b54c-worm-1")
  # Node oracle for "é": 0002b54c-worm-1.
  (check "seal-astral" (d/djb2 "😀") "0050fe98-worm-2")
  # Node oracle for "😀": 0050fe98-worm-2.
  # --- wraparound: a long input wraps the 32-bit state
  # many times and still matches the node oracle ---
  (check "seal-long" (d/djb2 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
         "40032705-worm-20")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
