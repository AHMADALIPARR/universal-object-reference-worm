# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/modula2/crt-m2-diff.janet — differential check.
#
# Reads the Modula-2 backend's output (build/crtverify.out and
# build/crttests.out, produced by `make verify`), recomputes the
# same values with the Janet CRT oracle (kernels/arithmetic/
# crt.janet), compares them field by field, and prints the full
# acceptance report. This is the differential verification: the
# Modula-2 results must agree with the independently established
# Janet runtime values (which themselves agree with the Coq
# theorems in KernelCheckNew.v, the Isabelle oracle ORACLE-001
# in UORW_Oracle.thy, and the Lean theorems in ZMCandidates.lean).
#
# The comparison logic is exposed as fields-agree? so the test
# file (test-crt-m2.janet) can verify it, including that a
# corrupted field is detected. Exits 0 only when every compared
# field agrees and the certificate and negative tests pass. Any
# disagreement exits 1 (REJECT). Run via `make verify` from this
# directory, or via the repository gate (verify.sh check 9).

(import ../crt :as c)

(def out-file "build/crtverify.out")
(def idem-file "build/crtidempotent.out")
(def test-file "build/crttests.out")

(defn parse-out [path]
  (let [text (slurp path)
        fields @{}]
    (each line (string/split "\n" text)
      (let [idx (string/find ": " line)]
        (when idx
          (put fields (string/slice line 0 idx)
               (string/trim (string/slice line (+ idx 2)))))))
    fields))

(defn mulmod [a b m]
  # binary modular multiplication; never forms a*b (a,b < m < 2^40).
  # Needed for the idempotents: e_i ~ 3.4e11, so e_i^2 overflows int64.
  (var r (int/s64 0))
  (var x (c/mod-pos a m))
  (var y b)
  (while (not= y (int/s64 0))
    (when (= (mod y (int/s64 2)) (int/s64 1))
      (set r (c/mod-pos (c/checked-add r x) m)))
    (set x (c/mod-pos (c/checked-add x x) m))
    (set y (div y (int/s64 2))))
  r)

(defn janet-idempotents []
  # e_i = M_i * u_i mod M, computed from the moduli (never hardcoded).
  (let [ms c/moduli
        m c/zm02-m
        partials (map (fn [mi] (c/checked-div m mi)) ms)
        invs (map (fn [i]
                    (c/mod-inv (c/mod-pos (get partials i) (get ms i))
                               (get ms i)))
                  (range (length ms)))]
    (map (fn [i] (mulmod (get partials i) (get invs i) m))
         (range (length ms)))))

(defn janet-fields []
  (let [a c/zm02-a
        b c/zm02-b
        ms c/moduli
        m (c/product ms)
        sum (c/checked-add a b)
        residues (map (fn [mi] (c/mod-pos sum mi)) ms)
        partials (map (fn [mi] (c/checked-div m mi)) ms)
        inverses (map (fn [i]
                        (c/mod-inv (c/mod-pos (get partials i) (get ms i))
                                   (get ms i)))
                      (range (length ms)))
        classical (c/crt-reconstruct residues ms)
        direct (c/direct-mod a b m)]
    @{"MODULUS_PRODUCT" (string m)
      "RESIDUES" (string/join (map string residues) " ")
      "PARTIAL_PRODUCTS" (string/join (map string partials) " ")
      "MODULAR_INVERSES" (string/join (map string inverses) " ")
      "CLASSICAL_CRT" (string classical)
      "DIRECT_MOD" (string direct)}))

(defn fields-agree? [m2 janet]
  (and (= (get m2 "MODULUS_PRODUCT") (get janet "MODULUS_PRODUCT"))
       (= (get m2 "RESIDUES") (get janet "RESIDUES"))
       (= (get m2 "PARTIAL_PRODUCTS") (get janet "PARTIAL_PRODUCTS"))
       (= (get m2 "MODULAR_INVERSES") (get janet "MODULAR_INVERSES"))
       (= (get m2 "CLASSICAL_CRT") (get janet "CLASSICAL_CRT"))
       (= (get m2 "INCREMENTAL_CRT") (get janet "CLASSICAL_CRT"))
       (= (get m2 "DIRECT_MOD") (get janet "DIRECT_MOD"))))

(defn main [& args]
  (let [m2 (parse-out out-file)
        idem (parse-out idem-file)
        tests (parse-out test-file)
        janet (janet-fields)
        agreement (fields-agree? m2 janet)
        janet-idem (janet-idempotents)
        idem-agree (and (= (get idem "IDEMPOTENTS")
                           (string/join (map string janet-idem) " "))
                        (= (get idem "IDEMPOTENT_RECONSTRUCTED")
                           (get janet "CLASSICAL_CRT")))
        idem-ok (and idem-agree
                     (= (get idem "IDEMPOTENT_IDEMPOTENCE") "PASS")
                     (= (get idem "IDEMPOTENT_ORTHOGONALITY") "PASS")
                     (= (get idem "IDEMPOTENT_PARTITION_OF_UNITY") "PASS")
                     (= (get idem "IDEMPOTENT_COMPONENT_SELECTION") "PASS")
                     (= (get idem "IDEMPOTENT_RECONSTRUCTION") "PASS"))
        cert-ok (and (= (get m2 "CERTIFICATE_PRODUCT") "PASS")
                     (= (get m2 "CERTIFICATE_RESIDUES") "PASS")
                     (= (get m2 "CERTIFICATE_PARTIALS") "PASS")
                     (= (get m2 "CERTIFICATE_INVERSES") "PASS")
                     (= (get m2 "CERTIFICATE_CLASSICAL") "PASS")
                     (= (get m2 "CERTIFICATE_INCREMENTAL") "PASS")
                     (= (get m2 "CERTIFICATE_AGREEMENT") "PASS")
                     (= (get m2 "CERTIFICATE_DIRECT") "PASS"))
        neg-passed (get tests "TESTS_PASSED")
        neg-failed (get tests "TESTS_FAILED")
        neg-ok (and neg-failed (= neg-failed "0") neg-passed)
        verdict (and agreement cert-ok neg-ok idem-ok)]
    (print "BACKEND: MODULA-2")
    (print "COMPILER: " (get m2 "COMPILER"))
    (print "MODULUS_PRODUCT: " (get m2 "MODULUS_PRODUCT"))
    (print "RESIDUES: " (get m2 "RESIDUES"))
    (print "CLASSICAL_CRT: " (get m2 "CLASSICAL_CRT"))
    (print "INCREMENTAL_CRT: " (get m2 "INCREMENTAL_CRT"))
    (print "JANET_AGREEMENT: " (if agreement "PASS" "FAIL"))
    (print "CERTIFICATE_AGREEMENT: " (if cert-ok "PASS" "FAIL"))
    (print "IDEMPOTENTS: " (get idem "IDEMPOTENTS"))
    (print "IDEMPOTENT_IDEMPOTENCE: " (get idem "IDEMPOTENT_IDEMPOTENCE"))
    (print "IDEMPOTENT_ORTHOGONALITY: " (get idem "IDEMPOTENT_ORTHOGONALITY"))
    (print "IDEMPOTENT_PARTITION_OF_UNITY: " (get idem "IDEMPOTENT_PARTITION_OF_UNITY"))
    (print "IDEMPOTENT_COMPONENT_SELECTION: " (get idem "IDEMPOTENT_COMPONENT_SELECTION"))
    (print "IDEMPOTENT_RECONSTRUCTION: " (get idem "IDEMPOTENT_RECONSTRUCTION"))
    (print "IDEMPOTENT_AGREEMENT: " (if idem-ok "PASS" "FAIL"))
    (print "OVERFLOW_CHECKS: " (get m2 "OVERFLOW_CHECKS"))
    (print "NEGATIVE_TESTS: " neg-passed " passed, " neg-failed " failed")
    (print "FORMAL_OBLIGATIONS: CRT-M2-001..009 registered in audit/formal-catalog.md as runtime-tested (not formally proved)")
    (print "FINAL_VERDICT: " (if verdict "ADMIT" "REJECT"))
    (when (not verdict)
      (print "differential mismatch detail:")
      (print "  janet product: " (get janet "MODULUS_PRODUCT") "  m2: " (get m2 "MODULUS_PRODUCT"))
      (print "  janet residues: " (get janet "RESIDUES") "  m2: " (get m2 "RESIDUES"))
      (print "  janet partials: " (get janet "PARTIAL_PRODUCTS") "  m2: " (get m2 "PARTIAL_PRODUCTS"))
      (print "  janet inverses: " (get janet "MODULAR_INVERSES") "  m2: " (get m2 "MODULAR_INVERSES"))
      (print "  janet classical: " (get janet "CLASSICAL_CRT") "  m2 classical: " (get m2 "CLASSICAL_CRT") "  m2 incremental: " (get m2 "INCREMENTAL_CRT"))
      (print "  janet direct: " (get janet "DIRECT_MOD") "  m2: " (get m2 "DIRECT_MOD"))
      (os/exit 1))))
