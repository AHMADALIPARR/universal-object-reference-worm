# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: execute! appends exactly one generation per request, sealed as SHA-256 of its FORGE-OUT preimage, so a fixed clock makes generation deterministic.

# kernels/memory/forge-engine.janet — K57: FORGE
# generation engine.
#
# Native Janet synthesis of the original:
#   backend/lisp-rs/forge_engine.rs (417 lines)
#     ForgeEngine / ForgeRequest / ForgeOutput /
#     EconomicRule / SettlementPressure
# See audit/kernels.md K57.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed. The Rust tests
# in forge_engine.rs cannot run as the crate stands: the
# build_* fns call WorldShard::spawn / forge_patch and
# ObjectDna::new / forge_rewrite from super::object_dna
# and super::world_shard, which do NOT exist in scope,
# and `hex` is not in Cargo.toml (audit K57 points 4, 8,
# 12).
#
# Model: an engine is a table {:generations @[] :now fn}.
# Requests, shards, objects, rules and outputs are
# immutable structs. GenerationKind is one of
# :structure :economy :ecosystem :social
# :infrastructure :conflict :event. EconomicRuleKind is
# one of :tax :tariff :subsidy :interest-rate
# :exchange-rate :resource-cap.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. WorldShard / ObjectDna are DEFINED here from
#      scratch. No Rust definition exists in scope to
#      translate (audit K57 point 13): the shard is
#      {:id :kind :name :district :capacity :description
#      :patch} and an object is {:kind :name :attributes
#      :rules} with rules {:trigger :condition :action}.
#      The shard id is "SHARD-" + the first 12 uppercase
#      hex chars of SHA-256("SHARD:{kind}:{name}:
#      {district}:{ts}") — an invented deterministic
#      scheme, recorded as such; the Rust spawn gave the
#      shard an id by means unknown in scope.
#  D2. Timestamps are injected. Rust reads the wall
#      clock twice per execute (t0, ts) and once per
#      request. The engine takes a :now function
#      returning integer milliseconds (default:
#      (os/time) * 1000); the tests pass a fixed clock,
#      so build_ms is 0 there and seals are
#      deterministic.
#  D3. highest_priority tie rule. Rust uses
#      Iterator::max_by, which returns the LAST element
#      among equally-maximum pressures. The Janet scan
#      replaces the current best only on a strictly
#      greater-or-equal comparison, so ties resolve to
#      the LATER entry in the [Social Economy Conflict
#      Infrastructure Structure] order — all-equal
#      pressures yield :structure, as in Rust.
#  D4. NaN does NOT panic. Rust's
#      partial_cmp().unwrap() panics on a NaN pressure.
#      Janet comparisons with NaN are false, so a NaN
#      pressure is treated as less than every other
#      pressure (it can never win). No panic is raised.
#  D5. Rust float formatting. Rust prints f64 with {}
#      (0.02 -> "0.02", 2.0 -> "2"). Janet (string x)
#      prints the same forms for the values used here
#      (0.02, 0.05, 2.0), so the script strings and the
#      "apply_tax(0.02)" rewrite action match exactly.
#  D6. Seals use the repo's own worm_sha256 module
#      (Janet has no crypto module). The preimage formats
#      are the Rust ones verbatim:
#      request "FORGE-REQ:{kind:?}:{district}:{requester}:
#      {ts}" (Debug of the kind = "Economy" etc.),
#      rule "TAX:{rate}:{req.ts}",
#      output "FORGE-OUT:{req.id}:{shard.id}:{ts}",
#      with id truncations FREQ- (12) / ERULE- (10) /
#      WORM-FORGE- (16), uppercased.

(import ../../worm/worm_sha256 :as crypto)

(def generation-kinds
  [:structure :economy :ecosystem :social
   :infrastructure :conflict :event])

(defn kind-debug-name [kind]
  (cond
    (= kind :structure) "Structure"
    (= kind :economy) "Economy"
    (= kind :ecosystem) "Ecosystem"
    (= kind :social) "Social"
    (= kind :infrastructure) "Infrastructure"
    (= kind :conflict) "Conflict"
    (= kind :event) "Event"
    (error (string "unknown generation kind: " kind))))

(defn make-forge-engine [&opt now-fn]
  (default now-fn (fn [] (* (os/time) 1000)))
  @{:generations @[] :now now-fn})

# --- Intent parsing (original: classify_intent) ---
(defn classify-intent [intent]
  (let [i (string/ascii-lower intent)]
    (cond
      (or (string/find "tax" i) (string/find "market" i)
          (string/find "trade" i) (string/find "economy" i)
          (string/find "bank" i))
      :economy
      (or (string/find "arena" i) (string/find "combat" i)
          (string/find "fight" i) (string/find "war" i))
      :conflict
      (or (string/find "forest" i) (string/find "river" i)
          (string/find "nature" i) (string/find "farm" i))
      :ecosystem
      (or (string/find "road" i) (string/find "bridge" i)
          (string/find "portal" i) (string/find "gate" i))
      :infrastructure
      (or (string/find "festival" i) (string/find "event" i)
          (string/find "celebration" i))
      :event
      (or (string/find "hall" i) (string/find "community" i)
          (string/find "gather" i) (string/find "social" i))
      :social
      :structure)))

# --- Rate extraction (original: extract_rate) ---
(defn- number-token? [t]
  # JS/Rust f64 parse of a whitespace token, with a
  # trailing '%' stripped. scan-number requires the whole
  # string to be numeric, which is the same test here.
  (scan-number t))

(defn- strip-pct [tok]
  (var t tok)
  (while (string/has-suffix? "%" t)
    (set t (string/slice t 0 (- (length t) 1))))
  t)

(defn- extract-rate-branch-1 [intent keyword]
  # "keyword%" — scan backwards from the keyword for a
  # number (digits / '.'). Returns nil when the pattern
  # is absent or the number does not parse, so the caller
  # can fall through to branch 2 (as in Rust).
  (let [lower (string/ascii-lower intent)
        pattern (string keyword "%")
        pos (string/find pattern lower)]
    (when pos
      (let [before (string/slice intent 0 pos)
            bytes (string/bytes before)]
        (var num-start 0)
        (var i (- (length bytes) 1))
        (while (>= i 0)
          (let [b (get bytes i)]
            (if (or (and (>= b 48) (<= b 57)) (= b 46))
              (set i (- i 1))
              (do (set num-start (+ i 1)) (set i -1)))))
        (let [v (scan-number (string/slice before num-start))]
          (when v (/ v 100.0)))))))

(defn extract-rate [intent keyword]
  (or (extract-rate-branch-1 intent keyword)
      # Branch 2: any whitespace token in (0, 100] near
      # the keyword (first match wins).
      (when (string/find keyword (string/ascii-lower intent))
        (var found nil)
        (each tok (string/split " " intent)
          (when (nil? found)
            (let [v (number-token? (strip-pct tok))]
              (when (and v (> v 0.0) (<= v 100.0))
                (set found (/ v 100.0))))))
        found)))

(defn name-from-intent [intent fallback]
  # First 3 words longer than 3 chars, else the fallback.
  (let [words (filter (fn [w] (> (length w) 3))
                      (string/split " " intent))
        taken (take 3 words)]
    (if (empty? taken)
      fallback
      (string/join taken " "))))

# --- Requests (original: ForgeRequest::new) ---
(defn make-request [engine intent district requester]
  (let [kind (classify-intent intent)
        ts ((engine :now))
        seal (crypto/sha256
               (string "FORGE-REQ:" (kind-debug-name kind) ":"
                       district ":" requester ":" ts))]
    {:id (string "FREQ-" (string/ascii-upper (string/slice seal 0 12)))
     :intent intent
     :parsed-kind kind
     :district district
     :constraints []
     :requester requester
     :seal seal
     :ts ts}))

(defn parse-intent [engine raw-intent district requester]
  (make-request engine raw-intent district requester))

# --- Shards / objects (D1: defined from scratch) ---
(defn- shard-kind-debug-name [kind]
  (cond
    (= kind :trading-post) "TradingPost"
    (= kind :build-zone) "BuildZone"
    (= kind :social-hub) "SocialHub"
    (= kind :combat-arena) "CombatArena"
    (= kind :wilderness) "Wilderness"
    (= kind :portal) "Portal"
    (= kind :event-space) "EventSpace"
    (error (string "unknown shard kind: " kind))))

(defn- make-shard [kind name district capacity description ts]
  (let [seal (crypto/sha256
               (string "SHARD:" (shard-kind-debug-name kind) ":" name ":"
                       district ":" ts))]
    {:id (string "SHARD-" (string/ascii-upper (string/slice seal 0 12)))
     :kind kind
     :name name
     :district district
     :capacity capacity
     :description description
     :patch nil}))

(defn- with-patch [shard patch]
  (struct ;(kvs shard) :patch patch))

(defn- make-object [kind name &opt attributes rules]
  (default attributes {})
  (default rules [])
  {:kind kind :name name :attributes attributes :rules rules})

# --- Generation routines (original: build_*) ---
(defn- build-economy [req]
  (let [tax-rate (or (extract-rate (req :intent) "tax") 0.02)
        shard (make-shard :trading-post
                          (name-from-intent (req :intent) "Exchange")
                          (req :district) 200
                          (string "FORGE built by: " (req :requester))
                          (req :ts))
        market (make-object :economic "Market Hall"
                            {:trade-volume 0.0 :tax-rate tax-rate}
                            [{:trigger "on_trade"
                              :condition "price > 0"
                              :action (string "apply_tax(" tax-rate
                                              "); seal_ledger(); emit_to_vault()")}])
        vault (make-object :economic "Tax Vault" {:balance 0.0})
        rule-seal (crypto/sha256
                    (string "TAX:" tax-rate ":" (req :ts)))
        econ-rule {:id (string "ERULE-"
                               (string/ascii-upper
                                 (string/slice rule-seal 0 10)))
                   :kind :tax
                   :rate tax-rate
                   :condition "every_trade"
                   :beneficiary (req :requester)
                   :seal rule-seal}
        patched (with-patch
                  shard
                  (string "-- FORGE generated economy script\n"
                          "TAX_RATE = " tax-rate "\n"
                          "function on_trade(item, price)\n"
                          "  tax = price * TAX_RATE\n"
                          "ledger:seal(item, price, tax)\n"
                          "  vault:deposit(tax)\n"
                          "end"))
        script (string "-- Sovereign trading post: " (req :intent) "\n"
                       "-- Tax: " (* tax-rate 100.0) "%\n"
                       "-- WORM-sealed every trade")]
    [patched [market vault] [econ-rule] script]))

(defn- build-structure [req]
  (let [shard (make-shard :build-zone
                          (name-from-intent (req :intent) "Structure")
                          (req :district) 50
                          (string "FORGE built by: " (req :requester))
                          (req :ts))
        script (string "-- Structure: " (req :intent) "\n"
                       "-- All state sealed to WORM")
        building (make-object :structure (req :intent))]
    [(with-patch shard script) [building] [] script]))

(defn- build-social [req]
  (let [shard (make-shard :social-hub
                          (name-from-intent (req :intent) "Hub")
                          (req :district) 150
                          (string "FORGE: " (req :intent))
                          (req :ts))
        hall (make-object :structure "Community Hall")
        patch "-- Social hub: NPC memory events sealed here\n-- Governance voting enabled"]
    [(with-patch shard patch) [hall] [] "-- community hub script"]))

(defn- build-conflict [req]
  (let [shard (make-shard :combat-arena
                          (name-from-intent (req :intent) "Arena")
                          (req :district) 40
                          (string "FORGE: " (req :intent))
                          (req :ts))
        arena (make-object :structure "Combat Arena")
        script "-- Combat arena: every kill sealed to weapon DNA + player ledger"]
    [(with-patch shard script) [arena] [] "-- combat script"]))

(defn- build-ecosystem [req]
  (let [shard (make-shard :wilderness
                          (name-from-intent (req :intent) "Wilderness")
                          (req :district) 500
                          (string "FORGE: " (req :intent))
                          (req :ts))
        terrain (make-object :natural-feature "Procedural Terrain")
        script "-- Ecosystem: resource nodes, fauna population, weather sealed per tick"]
    [(with-patch shard script) [terrain] [] "-- ecosystem script"]))

(defn- build-infrastructure [req]
  (let [shard (make-shard :portal
                          (name-from-intent (req :intent) "Portal")
                          (req :district) 1000
                          (string "FORGE: " (req :intent))
                          (req :ts))
        portal (make-object :portal "Shard Gate")
        script "-- Portal: cross-shard travel point, toll optional, usage sealed to ledger"]
    [(with-patch shard script) [portal] [] "-- infrastructure script"]))

(defn- build-event [req]
  (let [shard (make-shard :event-space
                          (name-from-intent (req :intent) "Event")
                          (req :district) 300
                          (string "FORGE event: " (req :intent))
                          (req :ts))
        stage (make-object :structure "Event Stage")
        script "-- Temporary event shard: auto-tears down when players leave"]
    [(with-patch shard script) [stage] [] "-- event script"]))

(defn execute! [engine req]
  (let [t0 ((engine :now))
        [shard objects econ-rules script]
        (cond
          (= (req :parsed-kind) :economy) (build-economy req)
          (= (req :parsed-kind) :structure) (build-structure req)
          (= (req :parsed-kind) :social) (build-social req)
          (= (req :parsed-kind) :conflict) (build-conflict req)
          (= (req :parsed-kind) :ecosystem) (build-ecosystem req)
          (= (req :parsed-kind) :infrastructure) (build-infrastructure req)
          (= (req :parsed-kind) :event) (build-event req)
          (error (string "unknown generation kind: "
                         (req :parsed-kind))))
        ts ((engine :now))
        build-ms (- ts t0)
        seal (crypto/sha256
               (string "FORGE-OUT:" (req :id) ":" (shard :id) ":" ts))
        output {:request-id (req :id)
                :shard shard
                :objects (tuple ;objects)
                :behavior-script script
                :economic-rules (tuple ;econ-rules)
                :seal seal
                :worm-id (string "WORM-FORGE-"
                                 (string/ascii-upper
                                   (string/slice seal 0 16)))
                :build-ms build-ms
                :ts ts}]
    (array/push (engine :generations) output)
    output))

# --- Settlement pressure (original: SettlementPressure) ---
(defn highest-priority [pressures]
  # D3: max_by returns the LAST equally-maximum entry,
  # so ties resolve to the later entry. D4: NaN never
  # wins (Janet comparisons with NaN are false).
  (let [entries [[(pressures :population-density) :social]
                 [(pressures :trade-volume) :economy]
                 [(pressures :conflict-index) :conflict]
                 [(pressures :resource-scarcity) :infrastructure]
                 [(pressures :cultural-momentum) :structure]]]
    (var best-val nil)
    (var best-kind :structure)
    (each [v kind] entries
      # (= v v) is false for NaN, so a NaN pressure can
      # never win (D4).
      (when (and (= v v) (or (nil? best-val) (>= v best-val)))
        (set best-val v)
        (set best-kind kind)))
    best-kind))
