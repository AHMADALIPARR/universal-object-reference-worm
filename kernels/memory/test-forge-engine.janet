# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-forge-engine.janet — reference
# equivalence tests for K57 (FORGE generation engine).
#
# References:
#  R1 — backend/lisp-rs/forge_engine.rs tests, ported
#       verbatim in intent: test_parse_economy_intent,
#       test_forge_builds_economy_shard, test_forge_
#       conflict_arena, test_settlement_pressure_
#       priorities.
#  R2 — audit/kernels.md K57: classify priority order,
#       extract_rate branches, tax default 0.02, seal
#       preimages and truncations, highest_priority tie
#       rule (max_by returns the last maximum).
#
# Run: janet test-forge-engine.janet (from kernels/memory/).

(import ./forge-engine :as fe)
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

(defn hex-upper? [s n]
  (and (= (length s) n)
       (all (fn [b] (or (and (>= b 48) (<= b 57))
                        (and (>= b 65) (<= b 70))))
            (string/bytes s))))

(defn fixed-engine [ts]
  (fe/make-forge-engine (fn [] ts)))

(defn main [& args]
  # --- classify_intent (R2): fixed priority order ---
  (check "classify-economy-tax" (fe/classify-intent "charges 2% tax") :economy)
  (check "classify-economy-market" (fe/classify-intent "build a market") :economy)
  (check "classify-economy-trade" (fe/classify-intent "trade post") :economy)
  (check "classify-economy-bank" (fe/classify-intent "open a bank") :economy)
  (check "classify-conflict" (fe/classify-intent "create a combat arena") :conflict)
  (check "classify-conflict-war" (fe/classify-intent "war zone") :conflict)
  (check "classify-ecosystem" (fe/classify-intent "grow a forest") :ecosystem)
  (check "classify-ecosystem-farm" (fe/classify-intent "a river farm") :ecosystem)
  (check "classify-infrastructure" (fe/classify-intent "build a bridge") :infrastructure)
  (check "classify-infrastructure-portal" (fe/classify-intent "open a portal") :infrastructure)
  (check "classify-event" (fe/classify-intent "host a festival") :event)
  (check "classify-social" (fe/classify-intent "community hall") :social)
  (check "classify-structure-default" (fe/classify-intent "build a tower") :structure)
  (check "classify-case-insensitive" (fe/classify-intent "TAX OFFICE") :economy)
  # Priority: economy beats conflict when both match.
  (check "classify-priority-economy-first"
         (fe/classify-intent "tax arena") :economy)
  (check "classify-priority-conflict-before-eco"
         (fe/classify-intent "arena forest") :conflict)
  # --- extract_rate (R2) ---
  (check-close "extract-rate-2pct" (fe/extract-rate "charges 2% tax" "tax") 0.02 1e-12)
  (check-close "extract-rate-5pct" (fe/extract-rate "5% tax rate" "tax") 0.05 1e-12)
  (check-close "extract-rate-10pct-market" (fe/extract-rate "10% market fee" "market") 0.1 1e-12)
  (check "extract-rate-none" (fe/extract-rate "build a market" "tax") nil)
  # 150 is out of (0, 100], so no rate is found.
  (check "extract-rate-150-out-of-range"
         (fe/extract-rate "150% tax" "tax") nil)
  # Branch 1: "tax%" directly after a number.
  (check-close "extract-rate-branch1"
               (fe/extract-rate "set tax to 3tax%" "tax") 0.03 1e-12)
  # First token in range wins in branch 2.
  (check-close "extract-rate-first-token"
               (fe/extract-rate "build 5 markets 2% tax" "tax") 0.05 1e-12)
  # --- name_from_intent (R2) ---
  (check "name-from-intent"
         (fe/name-from-intent "Build a trading post" "Exchange")
         "Build trading post")
  (check "name-from-intent-fallback"
         (fe/name-from-intent "go" "Exchange") "Exchange")
  (check "name-from-intent-short-words"
         (fe/name-from-intent "a an the" "Hub") "Hub")
  # --- parse_intent (R1: test_parse_economy_intent) ---
  (let [engine (fixed-engine 1700000000000)
        req (fe/parse-intent engine "Build a trading post that charges 2% tax"
                             "Downtown" "PLAYER-001")]
    (check "parse-economy-intent" (req :parsed-kind) :economy)
    (check "request-id-prefix"
           (string/has-prefix? "FREQ-" (req :id)) true)
    (check "request-id-suffix-hex"
           (hex-upper? (string/slice (req :id) 5) 12) true)
    (check "request-seal"
           (req :seal)
           (crypto/sha256 "FORGE-REQ:Economy:Downtown:PLAYER-001:1700000000000"))
    (check "request-ts" (req :ts) 1700000000000)
    (check "request-constraints" (req :constraints) []))
  # --- execute: economy (R1: test_forge_builds_economy_shard) ---
  (let [engine (fixed-engine 1700000000000)
        req (fe/parse-intent engine "Build a trading post that charges 2% tax"
                             "Downtown" "PLAYER")
        out (fe/execute! engine req)]
    (check "economy-shard-id-nonempty" (not= ((out :shard) :id) "") true)
    (check "economy-shard-kind" ((out :shard) :kind) :trading-post)
    (check "economy-shard-name" ((out :shard) :name) "Build trading post")
    (check "economy-shard-district" ((out :shard) :district) "Downtown")
    (check "economy-shard-capacity" ((out :shard) :capacity) 200)
    (check "economy-objects-nonempty" (not (empty? (out :objects))) true)
    (check "economy-rules-nonempty" (not (empty? (out :economic-rules))) true)
    (check "economy-rule-kind" ((get (out :economic-rules) 0) :kind) :tax)
    (check-close "economy-rule-rate"
                 ((get (out :economic-rules) 0) :rate) 0.02 1e-12)
    (check "economy-rule-condition"
           ((get (out :economic-rules) 0) :condition) "every_trade")
    (check "economy-rule-beneficiary"
           ((get (out :economic-rules) 0) :beneficiary) "PLAYER")
    (check "economy-rule-id-prefix"
           (string/has-prefix? "ERULE-" ((get (out :economic-rules) 0) :id)) true)
    (check "economy-rule-seal"
           ((get (out :economic-rules) 0) :seal)
           (crypto/sha256 "TAX:0.02:1700000000000"))
    (check "economy-worm-id-prefix"
           (string/has-prefix? "WORM-FORGE-" (out :worm-id)) true)
    (check "economy-worm-id-suffix"
           (hex-upper? (string/slice (out :worm-id) 11) 16) true)
    (check "economy-output-seal"
           (out :seal)
           (crypto/sha256
             (string "FORGE-OUT:" (req :id) ":" ((out :shard) :id)
                     ":1700000000000")))
    (check "economy-build-ms" (out :build-ms) 0)
    (check "economy-generations-count" (length (engine :generations)) 1)
    # Market object attributes and the forge_rewrite.
    (let [market (get (out :objects) 0)]
      (check "market-name" (market :name) "Market Hall")
      (check "market-kind" (market :kind) :economic)
      (check-close "market-tax-rate"
                   ((market :attributes) :tax-rate) 0.02 1e-12)
      (check "market-trade-volume"
             ((market :attributes) :trade-volume) 0.0)
      (check "market-rewrite"
             (get (market :rules) 0)
             {:trigger "on_trade" :condition "price > 0"
              :action "apply_tax(0.02); seal_ledger(); emit_to_vault()"}))
    (check "vault-object"
           (get (out :objects) 1)
           {:kind :economic :name "Tax Vault"
            :attributes {:balance 0.0} :rules []})
    (check "economy-script"
           (out :behavior-script)
           "-- Sovereign trading post: Build a trading post that charges 2% tax\n-- Tax: 2%\n-- WORM-sealed every trade")
    (check "economy-shard-patch"
           ((out :shard) :patch)
           "-- FORGE generated economy script\nTAX_RATE = 0.02\nfunction on_trade(item, price)\n  tax = price * TAX_RATE\nledger:seal(item, price, tax)\n  vault:deposit(tax)\nend"))
  # --- execute: default tax rate 0.02 when no rate given ---
  (let [engine (fixed-engine 1700000000000)
        req (fe/parse-intent engine "build a market hall" "Downtown" "P")
        out (fe/execute! engine req)]
    (check-close "economy-default-tax"
                 ((get (out :economic-rules) 0) :rate) 0.02 1e-12))
  # --- execute: conflict arena (R1) ---
  (let [engine (fixed-engine 1700000000000)
        req (fe/parse-intent engine "create a combat arena for player tournaments"
                             "Underground" "NEXUS")
        out (fe/execute! engine req)]
    (check "conflict-shard-kind" ((out :shard) :kind) :combat-arena)
    (check "conflict-shard-capacity" ((out :shard) :capacity) 40)
    (check "conflict-object-name" ((get (out :objects) 0) :name) "Combat Arena")
    (check "conflict-no-rules" (out :economic-rules) []))
  # --- execute: the other five kinds ---
  (let [engine (fixed-engine 1700000000000)]
    (each [intent kind cap] [["build a stone tower" :structure 50]
                             ["gather in the hall" :social 150]
                             ["plant a forest" :ecosystem 500]
                             ["build a road" :infrastructure 1000]
                             ["host a festival" :event 300]]
      (let [out (fe/execute! engine
                             (fe/parse-intent engine intent "D" "P"))]
        (check (string "build-kind-" (string kind))
               ((out :shard) :kind)
               (cond (= kind :structure) :build-zone
                     (= kind :social) :social-hub
                     (= kind :ecosystem) :wilderness
                     (= kind :infrastructure) :portal
                     (= kind :event) :event-space))
        (check (string "build-cap-" (string kind))
               ((out :shard) :capacity) cap))))
  # --- settlement pressure (R1) ---
  (let [high-trade {:population-density 0.3 :trade-volume 0.9
                    :conflict-index 0.2 :resource-scarcity 0.1
                    :cultural-momentum 0.4}]
    (check "pressure-trade-economy"
           (fe/highest-priority high-trade) :economy))
  (let [high-conflict {:population-density 0.2 :trade-volume 0.3
                       :conflict-index 0.95 :resource-scarcity 0.1
                       :cultural-momentum 0.2}]
    (check "pressure-conflict"
           (fe/highest-priority high-conflict) :conflict))
  # D3: ties resolve to the LATER entry (max_by); all
  # equal yields :structure.
  (check "pressure-tie-all-equal"
         (fe/highest-priority {:population-density 0.5 :trade-volume 0.5
                               :conflict-index 0.5 :resource-scarcity 0.5
                               :cultural-momentum 0.5})
         :structure)
  (check "pressure-tie-first-two"
         (fe/highest-priority {:population-density 0.9 :trade-volume 0.9
                               :conflict-index 0.1 :resource-scarcity 0.1
                               :cultural-momentum 0.1})
         :economy)
  # D4: NaN never wins.
  (check "pressure-nan-ignored"
         (fe/highest-priority {:population-density (/ 0.0 0.0)
                               :trade-volume 0.3 :conflict-index 0.2
                               :resource-scarcity 0.1 :cultural-momentum 0.1})
         :economy)

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
