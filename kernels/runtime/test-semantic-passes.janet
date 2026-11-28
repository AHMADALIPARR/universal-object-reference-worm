# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-semantic-passes.janet — reference
# equivalence tests for K74 (semantic-passes.janet).
#
# References:
#  R1 — backend/semantic-passes.mjs: telemetryPass
#       (emoji op counts, stackDepthEst), policyPass
#       (four violations, ALLOWED/DENIED, 0.99/0.0),
#       sealingPass (sha256-chain, prev-seal chaining),
#       rightsPass (0.42 threshold, score defaults),
#       runAllPasses (order, no short-circuit). Hashes
#       are pinned against the system sha256sum oracle.
#  R2 — audit/kernels.md K74 point 3: sealing runs even
#       when policy DENIED (D2), asserted below.
#
# Run: janet test-semantic-passes.janet
#      (from kernels/runtime/).

(import ./semantic-passes :as sp)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(def ts "2026-11-27T16:24:00Z")
(def tag {:payload "➕ 🔢1 🔢2 ↩️" :artifactHash "ah" :compiledFrom "cid"})
(def exec-tag {:resultHash "rh"})

(defn main [& args]
  (check "op limit" sp/op-limit 10000)
  (check "score threshold" sp/score-threshold 0.42)

  # --- telemetry-pass (R1) ---
  (check "telemetry"
         (sp/telemetry-pass tag ts)
         {:pass "telemetry" :bytecodeHash "ah" :opCount 3
          :numericPushes 2 :arithmeticOps 1 :stackDepthEst 1
          :timestamp ts})
  (check "telemetry empty payload"
         (sp/telemetry-pass {:payload ""} ts)
         {:pass "telemetry" :bytecodeHash nil :opCount 0
          :numericPushes 0 :arithmeticOps 0 :stackDepthEst 0
          :timestamp ts})
  (check "telemetry all arithmetic"
         (sp/telemetry-pass {:payload "➕ ➖ ✖️ ➗ 🤝 ↩️"} ts)
         {:pass "telemetry" :bytecodeHash nil :opCount 5
          :numericPushes 0 :arithmeticOps 5 :stackDepthEst 0
          :timestamp ts})
  (check "telemetry stack depth floors at 0"
         (sp/telemetry-pass {:payload "🔢1 ➕ ➕ ↩️"} ts)
         {:pass "telemetry" :bytecodeHash nil :opCount 3
          :numericPushes 1 :arithmeticOps 2 :stackDepthEst 0
          :timestamp ts})
  (check "telemetry missing payload"
         (sp/telemetry-pass {} ts)
         {:pass "telemetry" :bytecodeHash nil :opCount 0
          :numericPushes 0 :arithmeticOps 0 :stackDepthEst 0
          :timestamp ts})
  (check "telemetry ignores extra spaces"
         (sp/telemetry-pass {:payload "🔢1  🔢2 ↩️"} ts)
         {:pass "telemetry" :bytecodeHash nil :opCount 2
          :numericPushes 2 :arithmeticOps 0 :stackDepthEst 2
          :timestamp ts})
  (check "telemetry iso-now"
         (string? ((sp/telemetry-pass tag) :timestamp)) true)

  # --- policy-pass (R1) ---
  (check "policy allowed"
         (sp/policy-pass tag (sp/telemetry-pass tag ts))
         {:pass "policy" :engine "trust-deed-v1.0" :bytecodeHash "ah"
          :violations [] :decision "ALLOWED" :confidence 0.99})
  (check "policy all violations"
         (sp/policy-pass {} {:opCount 0})
         {:pass "policy" :engine "trust-deed-v1.0" :bytecodeHash nil
          :violations ["missing artifact hash" "missing compiledFrom CID"
                       "empty bytecode payload"]
          :decision "DENIED" :confidence 0.0})
  (check "policy violation order"
         (sp/policy-pass {:payload "🔢1" :artifactHash "ah"}
                         {:opCount 1})
         {:pass "policy" :engine "trust-deed-v1.0" :bytecodeHash "ah"
          :violations ["missing compiledFrom CID"]
          :decision "DENIED" :confidence 0.0})
  (check "policy op limit"
         (sp/policy-pass tag {:opCount 10001})
         {:pass "policy" :engine "trust-deed-v1.0" :bytecodeHash "ah"
          :violations ["bytecode exceeds safe op limit"]
          :decision "DENIED" :confidence 0.0})
  (check "policy op limit boundary"
         (sp/policy-pass tag {:opCount 10000})
         {:pass "policy" :engine "trust-deed-v1.0" :bytecodeHash "ah"
          :violations [] :decision "ALLOWED" :confidence 0.99})
  (check "policy empty string hash counts as missing"
         (sp/policy-pass {:payload "🔢1" :artifactHash "" :compiledFrom "cid"}
                         {:opCount 1})
         {:pass "policy" :engine "trust-deed-v1.0" :bytecodeHash ""
          :violations ["missing artifact hash"]
          :decision "DENIED" :confidence 0.0})

  # --- sealing-pass (R1) ---
  (check "sealing genesis"
         (sp/sealing-pass tag exec-tag nil ts)
         {:pass "sealing"
          :seal "7566e105361bd54f58fe86e7b908ecb2af4d18e273636f9cd0f0664e19256104"
          :bytecodeHash "ah" :resultHash "rh" :previousSeal nil
          :algorithm "sha256-chain" :sealedAt ts :immutable true})
  (check "sealing chained"
         (sp/sealing-pass tag exec-tag {:seal "prevseal"} ts)
         {:pass "sealing"
          :seal "6485f478aff0dcd199f29aecaac18a45e112659aa7735e786d3dbd60e0d78e86"
          :bytecodeHash "ah" :resultHash "rh" :previousSeal "prevseal"
          :algorithm "sha256-chain" :sealedAt ts :immutable true})
  (check "sealing nil execution tag"
         (sp/sealing-pass tag nil nil ts)
         {:pass "sealing"
          # SHA-256 of {"bytecodeTag":{...}} — the nil
          # executionTag key is dropped from the JSON (D7).
          :seal "2e19180a2c4f5083ed2fd03046c6d56a58f258a73b1cd2f5b19ded847141b350"
          :bytecodeHash "ah" :resultHash nil :previousSeal nil
          :algorithm "sha256-chain" :sealedAt ts :immutable true})

  # --- rights-pass (R1; D3, D6) ---
  (let [allowed {:decision "ALLOWED" :confidence 0.99}
        denied {:decision "DENIED" :confidence 0.0}]
    (check "rights full, no verdict"
           (sp/rights-pass allowed nil)
           {:pass "rights" :score 0.99
            :capabilities ["EXECUTE" "SEAL" "DELEGATE"]
            :downgraded false :requiresHumanReview false
            :reason "full rights granted"})
    (check "rights denied, no verdict"
           (sp/rights-pass denied nil)
           {:pass "rights" :score 0.1
            :capabilities ["READ_ONLY"]
            :downgraded true :requiresHumanReview true
            :reason "score 0.10 < 0.42 or policy DENIED"})
    (check "rights denied even with high score"
           (sp/rights-pass denied {:score 0.99})
           {:pass "rights" :score 0.99
            :capabilities ["READ_ONLY"]
            :downgraded true :requiresHumanReview true
            :reason "score 0.99 < 0.42 or policy DENIED"})
    (check "rights low score downgrades"
           (sp/rights-pass allowed {:score 0.41})
           {:pass "rights" :score 0.41
            :capabilities ["READ_ONLY"]
            :downgraded true :requiresHumanReview true
            :reason "score 0.41 < 0.42 or policy DENIED"})
    (check "rights threshold boundary keeps rights"
           (sp/rights-pass allowed {:score 0.42})
           {:pass "rights" :score 0.42
            :capabilities ["EXECUTE" "SEAL" "DELEGATE"]
            :downgraded false :requiresHumanReview false
            :reason "full rights granted"})
    (check "rights zero score is kept, not defaulted"
           (sp/rights-pass allowed {:score 0})
           {:pass "rights" :score 0
            :capabilities ["READ_ONLY"]
            :downgraded true :requiresHumanReview true
            :reason "score 0.00 < 0.42 or policy DENIED"})
    (check "rights nil score falls back"
           (sp/rights-pass allowed {:other 1})
           {:pass "rights" :score 0.99
            :capabilities ["EXECUTE" "SEAL" "DELEGATE"]
            :downgraded false :requiresHumanReview false
            :reason "full rights granted"}))

  # --- run-all-passes (R1, R2; D2) ---
  (let [r (sp/run-all-passes tag exec-tag nil nil ts)]
    (check "run all telemetry" (r :telemetry) (sp/telemetry-pass tag ts))
    (check "run all policy decision" (get-in r [:policy :decision]) "ALLOWED")
    (check "run all sealing"
           (get-in r [:sealing :seal])
           "7566e105361bd54f58fe86e7b908ecb2af4d18e273636f9cd0f0664e19256104")
    (check "run all rights" (get-in r [:rights :downgraded]) false))
  (let [r (sp/run-all-passes {} nil nil nil ts)]
    (check "run all denied still seals"
           (get-in r [:policy :decision]) "DENIED")
    (check "run all denied sealing present"
           (not (nil? (get-in r [:sealing :seal]))) true)
    (check "run all denied rights downgraded"
           (get-in r [:rights :downgraded]) true))
  (let [r (sp/run-all-passes tag exec-tag {:seal "prev"} {:score 0.5} ts)]
    (check "run all chained seal"
           (get-in r [:sealing :previousSeal]) "prev")
    (check "run all verdict score"
           (get-in r [:rights :score]) 0.5))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
