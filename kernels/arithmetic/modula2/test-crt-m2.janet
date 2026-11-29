# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/modula2/test-crt-m2.janet — tests for the
# differential comparison logic (crt-m2-diff.janet).
#
# Verifies that fields-agree? accepts the true Janet values and
# rejects a corrupted field in each position, so a corrupted
# Modula-2 output can never produce a false PASS. The end-to-end
# differential check (running the real Modula-2 binary and
# comparing) is exercised by `make verify` and by the repository
# gate (verify.sh check 9), not by this file.
#
# Run: janet test-crt-m2.janet   (from kernels/arithmetic/modula2/).

(import ./crt-m2-diff :as d)
(import ../crt :as c)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn good-fields [janet]
  @{"MODULUS_PRODUCT" (get janet "MODULUS_PRODUCT")
    "RESIDUES" (get janet "RESIDUES")
    "PARTIAL_PRODUCTS" (get janet "PARTIAL_PRODUCTS")
    "MODULAR_INVERSES" (get janet "MODULAR_INVERSES")
    "CLASSICAL_CRT" (get janet "CLASSICAL_CRT")
    "INCREMENTAL_CRT" (get janet "CLASSICAL_CRT")
    "DIRECT_MOD" (get janet "DIRECT_MOD")})

(defn main [& args]
  (let [janet (d/janet-fields)
        good (good-fields janet)]
    (check "agree-good" (d/fields-agree? good janet) true)
    # One corrupted field in each position must be detected.
    (each field ["MODULUS_PRODUCT" "RESIDUES" "PARTIAL_PRODUCTS"
                 "MODULAR_INVERSES" "CLASSICAL_CRT" "INCREMENTAL_CRT"
                 "DIRECT_MOD"]
      (let [bad (table/clone good)]
        (put bad field "CORRUPTED")
        (check (string "reject-corrupt-" field)
               (d/fields-agree? bad janet) false)))
    # The Janet fields themselves are the known ZM-02 values.
    (check "janet-product" (get janet "MODULUS_PRODUCT") "948892238557")
    (check "janet-residues" (get janet "RESIDUES") "274 652 919 472")
    (check "janet-classical" (get janet "CLASSICAL_CRT") "1111111110")
    (check "janet-direct" (get janet "DIRECT_MOD") "1111111110")
    # Idempotents: e_i = M_i * u_i mod M (computed, never hardcoded).
    (let [idem (d/janet-idempotents)]
      (check "janet-idempotents"
             (string/join (map string idem) " ")
             "342844380973 778033717474 362896224433 414010154235")
      # Idempotence, orthogonality, partition of unity (overflow-safe).
      (each i (range 4)
        (check (string "janet-idem-idem-" i)
               (d/mulmod (get idem i) (get idem i) c/zm02-m)
               (get idem i)))
      (each i (range 4)
        (each j (range 4)
          (when (not= i j)
            (check (string "janet-idem-ortho-" i "-" j)
                   (d/mulmod (get idem i) (get idem j) c/zm02-m)
                   (int/s64 0)))))
      (var s (int/s64 0))
      (each v idem (set s (c/mod-pos (c/checked-add s v) c/zm02-m)))
      (check "janet-idem-unity" s (int/s64 1))
      # Reconstruction via idempotents.
      (let [residues @[(int/s64 274) (int/s64 652) (int/s64 919) (int/s64 472)]
            acc (do (var a (int/s64 0))
                    (each i (range 4)
                      (set a (c/mod-pos
                              (c/checked-add a
                                (d/mulmod (get residues i) (get idem i) c/zm02-m))
                              c/zm02-m)))
                    a)]
        (check "janet-idem-reconstruct" acc (int/s64 1111111110)))))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
