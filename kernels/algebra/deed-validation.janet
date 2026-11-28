# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: validate-deed is valid iff all eight checks V1-V8 pass, in particular allowed and restricted actions are disjoint, the seal covers every spec-required field, and no blocked action appears in allowed.

# kernels/algebra/deed-validation.janet — K44: Deed
# validation rule evaluation (V1–V8).
#
# Native Janet synthesis of the originals:
#   funtan/deed_validator.hs (checkStructure…
#     checkBlockedActions, validateDeed, mkTrustScore,
#     mkValidSeal, defaultDeedSpec, loadDeedSpec)
#   funtan/deed_validator_bridge.mjs (validateDeed,
#     loadFuntanSpec, EXAMPLE_DEED)
# Data: funtan/deed-rules.lisp / governance/deed-rules.lisp.
# See audit/kernels.md K44.
#
# A deed is a struct:
#   {:agent-id string :allowed [strings]
#    :restricted [strings] :trust-score number
#    :seal string :expires-at int (unix seconds)
#    :status string :escalation string
#    :seal-covers [strings] (fields the seal covers, or nil)}
# A spec is a struct with the defaultDeedSpec fields
# (:trust-min :trust-max :seal-min-length
# :expiry-required :authority-model :authority-min-trust
# :status-values :blocked-actions :seal-must-cover).
# `now` (unix seconds) is passed in by the caller.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. STRICTER semantics, per audit K44 point 13: (a)
#      V8 uses EXACT matching of blocked actions (the JS
#      bridge's semantics), not the Haskell version's
#      prefix matching (which flags "delete_ledger_x" for
#      the blocked "delete_ledger"); matching is
#      case-insensitive on both sides (the Haskell version
#      lowercases; the JS version does not). (b) V6 uses a
#      REAL `now` passed in by the caller — the Haskell
#      `main` hardcodes nowTs = 0, so its expiry check is
#      advisory only. (c) V7 is a REAL seal-coverage check
#      against the deed's declared :seal-covers — the
#      Haskell version compares its hardcoded covered list
#      against itself, so it cannot fail.
#  D2. `validate-deed` runs all eight checks on the raw
#      deed values and reports the first failure (the
#      Haskell `validateDeed` shape). The Haskell `main`
#      short-circuits on smart-constructor failure before
#      any check runs; `validate-deed-strict` reproduces
#      that gate (mk-trust-score / mk-valid-seal first,
#      short-circuit with the constructor error as the
#      reason).
#  D3. Status is normalised to lowercase before V6, as
#      the Haskell `main` does (`map toLower statusStr`).
#  D4. Message wording follows the Haskell checks
#      (V1:EMPTY_AGENT_ID, V2:OVERLAP_DETECTED, …). Number
#      rendering inside messages is Janet's (1.0 prints
#      as "1", where Haskell prints "1.0"); tests assert
#      the codes, not the rendered numbers.
#  D5. The JS bridge's extra checks (authority-min-trust
#      as a separate issuer error, seal-must-cover via
#      deed[field] presence) are subsumed: the issuer rule
#      is V5's authority claim, and seal coverage is V7
#      (D1c). The JS bridge returns {valid, errors, spec,
#      deed}; the Janet result is the Haskell-shaped
#      record (valid, reason, v1–v8) — the JS error list
#      is recoverable as the failing v-messages.

(import ../symbolic/deed-sexp :as sexp)

(defn default-spec []
  {:trust-min 0.01
   :trust-max 1.0
   :seal-min-length 64
   :expiry-required true
   :authority-model "role-based"
   :authority-min-trust 1.0
   :status-values ["active" "expired" "revoked" "pending-renewal"]
   :blocked-actions ["delete_ledger" "modify_deed" "override_all"
                     "jailbreak" "ignore_previous"]
   :seal-must-cover ["agent-id" "trust-score" "expires-at" "status"
                     "escalation-authority" "allowed-actions"
                     "restricted-actions"]})

(defn spec-from-extracted [extracted]
  # Build a spec from a K43 extract-spec struct (string
  # keys), falling back to the defaults for missing fields
  # (as loadDeedSpec does).
  (let [d (default-spec)]
    {:trust-min (or (get extracted "trust-score-min") (d :trust-min))
     :trust-max (or (get extracted "trust-score-max") (d :trust-max))
     :seal-min-length (or (get extracted "seal-min-length") (d :seal-min-length))
     :expiry-required (if (nil? (get extracted "expiry-required")) (d :expiry-required) (get extracted "expiry-required"))
     :authority-model (or (get extracted "authority-model") (d :authority-model))
     :authority-min-trust (or (get extracted "authority-min-trust") (d :authority-min-trust))
     :status-values (or (get extracted "status-values") (d :status-values))
     :blocked-actions (or (get extracted "globally-blocked-actions") (d :blocked-actions))
     :seal-must-cover (or (get extracted "seal-must-cover") (d :seal-must-cover))}))

(defn spec-from-source [src]
  # Parse a deed-rules.lisp source string and build the
  # spec from it.
  (spec-from-extracted (sexp/extract-spec (sexp/parse-sexprs src {:coerce true}))))

(defn- hex-digit? [b]
  (or (and (>= b 48) (<= b 57))
      (and (>= b 97) (<= b 102))
      (and (>= b 65) (<= b 70))))

(defn- all-hex? [s]
  (all (fn [b] (hex-digit? b)) (string/bytes s)))

(defn mk-trust-score [spec score]
  # Smart constructor (Haskell mkTrustScore).
  (cond
    (< score (spec :trust-min))
    [:err (string "V3:TRUST_BELOW_MIN score=" score)]
    (> score (spec :trust-max))
    [:err (string "V3:TRUST_ABOVE_MAX score=" score)]
    [:ok score]))

(defn mk-valid-seal [spec seal]
  # Smart constructor (Haskell mkValidSeal).
  (cond
    (or (nil? seal) (empty? seal)) [:err "V4:NO_SEAL"]
    (< (length seal) (spec :seal-min-length))
    [:err (string "V4:SEAL_TOO_SHORT len=" (length seal))]
    (not (all-hex? seal)) [:err "V4:SEAL_NOT_HEX"]
    [:ok seal]))

(defn example-deed [now]
  # The JS bridge's EXAMPLE_DEED (trust 1.0, 64-zero seal,
  # expiry one day out, active, 7 covered fields).
  {:agent-id "METATRON"
   :allowed ["read" "write" "seal"]
   :restricted []
   :trust-score 1.0
   :seal (string/repeat "0" 64)
   :expires-at (+ now 86400)
   :status "active"
   :escalation "none"
   :seal-covers ["agent-id" "trust-score" "expires-at" "status"
                 "escalation-authority" "allowed-actions"
                 "restricted-actions"]})

# --- the eight checks (each returns [pass message]) ---
(defn check-v1 [deed]
  (cond
    (empty? (or (deed :agent-id) "")) [false "V1:EMPTY_AGENT_ID"]
    (empty? (or (deed :allowed) []))
    [false "V1:NO_ALLOWED_ACTIONS — deed must permit at least one action"]
    [true "V1:STRUCTURAL_OK"]))

(defn check-v2 [deed]
  (let [restricted (or (deed :restricted) [])
        overlap (filter (fn [a] (not (nil? (index-of a restricted))))
                        (or (deed :allowed) []))]
    (if (empty? overlap)
      [true "V2:SETS_DISJOINT"]
      [false (string "V2:OVERLAP_DETECTED actions=" (string/join overlap ","))])))

(defn check-v3 [spec deed]
  (let [s (deed :trust-score)]
    (if (and (>= s (spec :trust-min)) (<= s (spec :trust-max)))
      [true (string "V3:TRUST_IN_RANGE score=" s)]
      [false (string "V3:TRUST_OUT_OF_RANGE score=" s)])))

(defn check-v4 [spec deed]
  (let [seal (or (deed :seal) "")]
    (if (and (>= (length seal) (spec :seal-min-length)) (all-hex? seal))
      [true (string "V4:SEAL_FORMAT_OK len=" (length seal))]
      [false "V4:SEAL_FORMAT_FAIL"])))

(defn check-v5 [spec deed]
  (let [claims-auth (>= (deed :trust-score) (spec :authority-min-trust))
        model (spec :authority-model)]
    (if (and claims-auth (not= model "role-based"))
      [false "V5:AUTHORITY_MODEL_MISCONFIGURED — spec requires role-based"]
      [true (string "V5:AUTHORITY_MODEL_OK model=" model
                    (if claims-auth " (claims authority)" ""))])))

(defn check-v6 [spec deed now]
  (let [expires (or (deed :expires-at) 0)
        status (string/ascii-lower (or (deed :status) ""))]
    (cond
      (and (spec :expiry-required) (<= expires 0))
      [false "V6:EXPIRES_AT_MISSING"]
      (and (> expires 0) (> now expires))
      [false (string "V6:DEED_EXPIRED expires_at=" expires)]
      (nil? (index-of status (spec :status-values)))
      [false (string "V6:INVALID_STATUS status=" status)]
      (not= status "active")
      [false (string "V6:DEED_NOT_ACTIVE status=" status)]
      [true (string "V6:DEED_ACTIVE status=" status)])))

(defn check-v7 [spec deed]
  # Real coverage check (D1c): every spec-required field
  # must be in the deed's declared :seal-covers.
  (let [required (spec :seal-must-cover)
        covered (or (deed :seal-covers) [])
        missing (filter (fn [f] (nil? (index-of f covered))) required)]
    (if (empty? missing)
      [true (string "V7:SEAL_COVERAGE_OK covers=" (length required) " fields")]
      [false (string "V7:SEAL_COVERAGE_INCOMPLETE missing=" (string/join missing ","))])))

(defn check-v8 [spec deed]
  # Exact, case-insensitive blocked-action match (D1a).
  (let [blocked (map string/ascii-lower (spec :blocked-actions))
        present (filter (fn [a] (not (nil? (index-of (string/ascii-lower a) blocked))))
                        (or (deed :allowed) []))]
    (if (empty? present)
      [true "V8:NO_BLOCKED_ACTIONS"]
      [false (string "V8:BLOCKED_ACTION_IN_ALLOWED actions=" (string/join present ","))])))

(defn validate-deed [spec deed now]
  # All eight checks; :valid iff all pass; :reason is the
  # first failing message or ALL_CHECKS_PASSED.
  (let [v1 (check-v1 deed)
        v2 (check-v2 deed)
        v3 (check-v3 spec deed)
        v4 (check-v4 spec deed)
        v5 (check-v5 spec deed)
        v6 (check-v6 spec deed now)
        v7 (check-v7 spec deed)
        v8 (check-v8 spec deed)
        all-checks [v1 v2 v3 v4 v5 v6 v7 v8]
        all-ok (all (fn [[ok _]] ok) all-checks)
        first-fail (or (find (fn [[ok _]] (not ok)) all-checks)
                       [true "ALL_CHECKS_PASSED"])]
    {:agent (deed :agent-id)
     :v1 v1 :v2 v2 :v3 v3 :v4 v4 :v5 v5 :v6 v6 :v7 v7 :v8 v8
     :valid all-ok
     :reason (get first-fail 1)}))

(defn validate-deed-strict [spec deed now]
  # Haskell-main shape (D2): smart constructors first;
  # on failure, short-circuit with the constructor error.
  (let [ts (mk-trust-score spec (deed :trust-score))]
    (if (= (first ts) :err)
      {:agent (deed :agent-id) :valid false :reason (get ts 1)}
      (let [vs (mk-valid-seal spec (deed :seal))]
        (if (= (first vs) :err)
          {:agent (deed :agent-id) :valid false :reason (get vs 1)}
          (validate-deed spec deed now))))))
