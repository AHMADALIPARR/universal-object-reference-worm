# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/algebra/test-deed-validation.janet — reference
# equivalence tests for K44 (deed validation V1–V8).
#
# References:
#  R1 — funtan/deed_validator.hs: checkStructure…
#       checkBlockedActions, validateDeed, mkTrustScore,
#       mkValidSeal, defaultDeedSpec.
#  R2 — funtan/deed_validator_bridge.mjs: validateDeed,
#       EXAMPLE_DEED.
#  R3 — funtan/deed-rules.lisp: the real spec (loaded via
#       spec-from-source).
#
# Run: janet test-deed-validation.janet (from
# kernels/algebra/).

(import ./deed-validation :as v)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-contains [name haystack needle]
  (if (not (nil? (string/find needle haystack)))
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — " needle " not found in " haystack))))

(defn main [& args]
  (let [now 1790000000
        spec (v/default-spec)
        good (v/example-deed now)]
    # --- the example deed validates (R2) ---
    (let [r (v/validate-deed spec good now)]
      (check "example-valid" (r :valid) true)
      (check "example-reason" (r :reason) "ALL_CHECKS_PASSED")
      (check "example-agent" (r :agent) "METATRON")
      (check "example-v1" (first (r :v1)) true)
      (check "example-v2" (first (r :v2)) true)
      (check "example-v3" (first (r :v3)) true)
      (check "example-v4" (first (r :v4)) true)
      (check "example-v5" (first (r :v5)) true)
      (check "example-v6" (first (r :v6)) true)
      (check "example-v7" (first (r :v7)) true)
      (check "example-v8" (first (r :v8)) true))
    # --- V1: empty agent / no allowed actions ---
    (let [r (v/validate-deed spec (merge good {:agent-id ""}) now)]
      (check "v1-empty-agent" (r :valid) false)
      (check "v1-empty-agent-reason" (r :reason) "V1:EMPTY_AGENT_ID"))
    (let [r (v/validate-deed spec (merge good {:allowed []}) now)]
      (check "v1-no-allowed" (r :valid) false)
      (check-contains "v1-no-allowed-reason" (r :reason) "V1:NO_ALLOWED_ACTIONS"))
    # --- V2: allowed ∩ restricted ---
    (let [r (v/validate-deed spec (merge good {:restricted ["write"]}) now)]
      (check "v2-overlap" (r :valid) false)
      (check-contains "v2-overlap-reason" (r :reason) "V2:OVERLAP_DETECTED"))
    # --- V3: trust bounds (0.01–1.0) ---
    (let [r (v/validate-deed spec (merge good {:trust-score 0.005}) now)]
      (check "v3-below" (r :valid) false)
      (check-contains "v3-below-reason" (r :reason) "V3:TRUST_OUT_OF_RANGE"))
    (let [r (v/validate-deed spec (merge good {:trust-score 1.5}) now)]
      (check "v3-above" (r :valid) false))
    (let [r (v/validate-deed spec (merge good {:trust-score 0.01}) now)]
      (check "v3-min-boundary" (first (r :v3)) true))
    # --- V4: seal length + hex ---
    (let [r (v/validate-deed spec (merge good {:seal "abc"}) now)]
      (check "v4-short" (r :valid) false)
      (check "v4-short-fail" (first (r :v4)) false))
    (let [r (v/validate-deed spec (merge good {:seal (string/repeat "z" 64)}) now)]
      (check "v4-not-hex" (r :valid) false))
    (let [r (v/validate-deed spec (merge good {:seal (string/repeat "a" 64)}) now)]
      (check "v4-hex-ok" (first (r :v4)) true))
    # --- V5: authority model ---
    # Score 1.0 claims authority; role-based passes.
    (check "v5-role-based-ok" (first ((v/validate-deed spec good now) :v5)) true)
    # Same deed under a name-based model fails V5.
    (let [bad-spec (merge spec {:authority-model "name-based"})
          r (v/validate-deed bad-spec good now)]
      (check "v5-misconfigured" (r :valid) false)
      (check-contains "v5-reason" (r :reason) "V5:AUTHORITY_MODEL_MISCONFIGURED"))
    # A non-authority score does not claim, so the model
    # does not matter.
    (let [bad-spec (merge spec {:authority-model "name-based"})
          low (merge good {:trust-score 0.5})
          r (v/validate-deed bad-spec low now)]
      (check "v5-no-claim-ok" (first (r :v5)) true))
    # --- V6: expiry + status, with a REAL now (D1b) ---
    (let [r (v/validate-deed spec (merge good {:expires-at (- now 1)}) now)]
      (check "v6-expired" (r :valid) false)
      (check-contains "v6-expired-reason" (r :reason) "V6:DEED_EXPIRED"))
    (let [r (v/validate-deed spec (merge good {:expires-at 0}) now)]
      (check "v6-missing" (r :valid) false)
      (check "v6-missing-reason" (r :reason) "V6:EXPIRES_AT_MISSING"))
    (let [r (v/validate-deed spec (merge good {:status "revoked"}) now)]
      (check "v6-not-active" (r :valid) false)
      (check-contains "v6-not-active-reason" (r :reason) "V6:DEED_NOT_ACTIVE"))
    (let [r (v/validate-deed spec (merge good {:status "bogus"}) now)]
      (check "v6-bad-status" (r :valid) false)
      (check-contains "v6-bad-status-reason" (r :reason) "V6:INVALID_STATUS"))
    # Status is case-normalised (D3).
    (let [r (v/validate-deed spec (merge good {:status "Active"}) now)]
      (check "v6-status-case" (first (r :v6)) true))
    # The Haskell hardcoded now=0 would pass an expiry of
    # 1 — with a real now it must fail (D1b).
    (let [r (v/validate-deed spec (merge good {:expires-at 1}) now)]
      (check "v6-real-now-catches" (first (r :v6)) false))
    # --- V7: real seal coverage (D1c) ---
    (let [r (v/validate-deed spec (merge good {:seal-covers ["agent-id"]}) now)]
      (check "v7-incomplete" (r :valid) false)
      (check-contains "v7-incomplete-reason" (r :reason) "V7:SEAL_COVERAGE_INCOMPLETE"))
    (let [d (table ;(kvs good))]
      (put d :seal-covers nil)
      (let [r (v/validate-deed spec d now)]
        (check "v7-nil-covers" (first (r :v7)) false)))
    # --- V8: exact match (D1a) ---
    (let [r (v/validate-deed spec (merge good {:allowed ["read" "jailbreak"]}) now)]
      (check "v8-blocked" (r :valid) false)
      (check-contains "v8-blocked-reason" (r :reason) "V8:BLOCKED_ACTION_IN_ALLOWED"))
    # Prefix of a blocked action is NOT blocked (exact
    # match — the Haskell prefix semantics would fail this).
    (let [r (v/validate-deed spec (merge good {:allowed ["read" "jailbreak_now"]}) now)]
      (check "v8-prefix-not-blocked" (first (r :v8)) true))
    # Case-insensitive exact match still catches it.
    (let [r (v/validate-deed spec (merge good {:allowed ["read" "JAILBREAK"]}) now)]
      (check "v8-case-blocked" (first (r :v8)) false))
    # --- first-failure reason is the FIRST failing check ---
    (let [r (v/validate-deed spec (merge good {:agent-id "" :trust-score 5}) now)]
      (check "first-fail-is-v1" (r :reason) "V1:EMPTY_AGENT_ID"))
    # --- smart constructors (R1) ---
    (check "mk-score-ok" (v/mk-trust-score spec 0.5) [:ok 0.5])
    (check "mk-score-low" (first (v/mk-trust-score spec 0.0)) :err)
    (check-contains "mk-score-low-msg" (get (v/mk-trust-score spec 0.0) 1) "V3:TRUST_BELOW_MIN")
    (check-contains "mk-score-high-msg" (get (v/mk-trust-score spec 2.0) 1) "V3:TRUST_ABOVE_MAX")
    (check "mk-seal-ok" (first (v/mk-valid-seal spec (string/repeat "f" 64))) :ok)
    (check "mk-seal-none" (get (v/mk-valid-seal spec "") 1) "V4:NO_SEAL")
    (check-contains "mk-seal-short" (get (v/mk-valid-seal spec "ab") 1) "V4:SEAL_TOO_SHORT")
    (check "mk-seal-not-hex" (get (v/mk-valid-seal spec (string/repeat "g" 64)) 1) "V4:SEAL_NOT_HEX")
    # --- strict validation short-circuits (D2) ---
    (let [r (v/validate-deed-strict spec (merge good {:trust-score 0.0}) now)]
      (check "strict-short-score" (r :valid) false)
      (check-contains "strict-short-score-reason" (r :reason) "V3:TRUST_BELOW_MIN"))
    (let [r (v/validate-deed-strict spec (merge good {:seal "zz"}) now)]
      (check "strict-short-seal" (r :valid) false)
      (check-contains "strict-short-seal-reason" (r :reason) "V4:SEAL_TOO_SHORT"))
    (let [r (v/validate-deed-strict spec good now)]
      (check "strict-good" (r :valid) true))
    # --- spec loaded from the real deed-rules.lisp (R3) ---
    (let [src (slurp "../../funtan/deed-rules.lisp")
          real-spec (v/spec-from-source src)
          r (v/validate-deed real-spec good now)]
      (check "real-spec-valid" (r :valid) true)
      (check "real-spec-min" (real-spec :trust-min) 0.01)
      (check "real-spec-blocked" (real-spec :blocked-actions)
             ["delete_ledger" "modify_deed" "override_all" "jailbreak" "ignore_previous"])))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
