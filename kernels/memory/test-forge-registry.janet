# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-forge-registry.janet — reference
# equivalence tests for K56 (FORGE collision registry).
#
# References:
#  R1 — backend/lisp-rs/forge.rs tests, ported verbatim
#       in intent: record_is_sealed (seal 64 hex chars),
#       pair_is_canonical (pair sorted), entropy_grows_
#       with_collisions (second Incompatible costs more
#       than the first), audit_passes_on_clean_registry,
#       total_collisions_count.
#  R2 — audit/kernels.md K56: entropy weights
#       Incompatible 1.0 / Contradictory 0.6 / Silent 0.4,
#       entropy = weight * log2(count + 1) with the count
#       incremented first; input hashed, never stored.
#
# Run: janet test-forge-registry.janet (from kernels/memory/).

(import ./forge-registry :as fr)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn hex64? [s]
  (and (= (length s) 64)
       (all (fn [b] (or (and (>= b 48) (<= b 57))
                        (and (>= b 97) (<= b 102))))
            (string/bytes s))))

(defn fixed-clock [ts]
  (fn [] ts))

(defn main [& args]
  # --- record_is_sealed (R1) ---
  (let [reg (fr/make-forge-registry (fixed-clock "2026-11-27T00:00:00Z"))
        rec (fr/forge-record reg "finance" "risk" "approve $50k wire"
                             :incompatible "risk")]
    (check "record-is-sealed-hex64" (hex64? (rec :seal)) true)
    (check "record-id-0" (rec :id) 0)
    (check "record-pair-sorted" (rec :agent-pair) ["finance" "risk"])
    # D4: the input itself is never stored; only its hash.
    (check "record-input-hash" (rec :input-hash)
           (crypto/sha256 "approve $50k wire"))
    (check "record-has-no-input" (get rec :input) nil)
    (check "record-winner" (rec :resolution-winner) "risk")
    (check "record-timestamp" (rec :timestamp) "2026-11-27T00:00:00Z"))
  # --- pair_is_canonical (R1) ---
  (let [reg (fr/make-forge-registry (fixed-clock "t0"))
        rec (fr/forge-record reg "risk" "finance" "test" :silent "finance")]
    (check "pair-is-canonical" (<= (get (rec :agent-pair) 0)
                                   (get (rec :agent-pair) 1)) true)
    (check "pair-key-same-both-orders"
           (fr/pair-key "risk" "finance")
           (fr/pair-key "finance" "risk"))
    (check "pair-history-either-order"
           (length (fr/pair-history reg "finance" "risk")) 1))
  # --- entropy values (R2) ---
  (let [reg (fr/make-forge-registry (fixed-clock "t0"))
        r1 (fr/forge-record reg "a" "b" "input1" :incompatible "a")
        r2 (fr/forge-record reg "a" "b" "input2" :incompatible "a")]
    # First record: count 1 -> 1.0 * log2(2) = 1.0.
    (check-close "entropy-first-incompatible" (r1 :entropy-cost) 1.0 1e-12)
    # Second record: count 2 -> 1.0 * log2(3).
    (check-close "entropy-second-incompatible" (r2 :entropy-cost)
                 (math/log2 3) 1e-12)
    (check "entropy-grows-with-collisions"
           (> (r2 :entropy-cost) (r1 :entropy-cost)) true)
    (check "entropy-ids" [(r1 :id) (r2 :id)] [0 1]))
  (let [reg (fr/make-forge-registry (fixed-clock "t0"))]
    (check-close "entropy-contradictory-first"
                 ((fr/forge-record reg "a" "b" "x" :contradictory "a")
                  :entropy-cost)
                 (* 0.6 (math/log2 2)) 1e-12)
    (check-close "entropy-silent-first"
                 ((fr/forge-record reg "c" "d" "y" :silent "c")
                  :entropy-cost)
                 (* 0.4 (math/log2 2)) 1e-12))
  # --- pair_entropy sums the pair's records (R2) ---
  (let [reg (fr/make-forge-registry (fixed-clock "t0"))]
    (fr/forge-record reg "a" "b" "i1" :incompatible "a")
    (fr/forge-record reg "a" "b" "i2" :incompatible "a")
    (fr/forge-record reg "a" "c" "i3" :incompatible "a")
    (check-close "pair-entropy-sum"
                 (fr/pair-entropy reg "a" "b")
                 (+ 1.0 (math/log2 3)) 1e-12)
    (check-close "pair-entropy-other-pair"
                 (fr/pair-entropy reg "a" "c") 1.0 1e-12)
    (check "pair-entropy-empty" (fr/pair-entropy reg "x" "y") 0.0))
  # --- audit_passes_on_clean_registry (R1) ---
  (let [reg (fr/make-forge-registry (fixed-clock "t0"))]
    (fr/forge-record reg "oracle" "sentinel" "payload" :contradictory "oracle")
    (fr/forge-record reg "forge" "nexus" "data" :silent "nexus")
    (check "audit-passes-on-clean" (fr/forge-audit reg) []))
  # --- audit detects a corrupted seal (D6) ---
  (let [reg (fr/make-forge-registry (fixed-clock "t0"))]
    (fr/forge-record reg "a" "b" "x" :incompatible "a")
    (fr/forge-record reg "c" "d" "y" :silent "c")
    (fr/tamper-record! reg 0
                       (fn [r] (struct ;(kvs r) :seal (string/repeat "0" 64))))
    (check "audit-finds-corrupted" (fr/forge-audit reg) [0])
    # Tampering with a non-seal field is also caught
    # (the seal covers the full record).
    (fr/tamper-record! reg 0
                       (fn [r] (struct ;(kvs r)
                                       :seal (get (get (reg :records) 0) :seal)
                                       :resolution-winner "b")))
    (check "audit-finds-field-tamper" (fr/forge-audit reg) [0]))
  # --- total_collisions_count (R1) + recent (R2) ---
  (let [reg (fr/make-forge-registry (fixed-clock "t0"))]
    (fr/forge-record reg "a" "b" "x" :incompatible "a")
    (fr/forge-record reg "c" "d" "y" :silent "c")
    (check "total-collisions" (fr/total-collisions reg) 2)
    (check "recent-newest-first"
           (tuple ;(map (fn [r] (r :id)) (fr/recent reg 2))) [1 0])
    (check "recent-take-1"
           (tuple ;(map (fn [r] (r :id)) (fr/recent reg 1))) [1])
    (check "recent-take-all"
           (length (fr/recent reg 10)) 2))
  # --- seal preimage is the Rust format (D1) ---
  (let [reg (fr/make-forge-registry (fixed-clock "2026-11-27T00:00:00Z"))
        rec (fr/forge-record reg "a" "b" "in" :silent "a")]
    (check "seal-matches-preimage"
           (rec :seal)
           (crypto/sha256
             (string "0|a|b|" (crypto/sha256 "in")
                     "|Silent|a|"
                     (string/format "%.6f" (* 0.4 (math/log2 2)))
                     "|2026-11-27T00:00:00Z"))))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
