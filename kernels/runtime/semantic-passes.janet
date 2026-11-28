# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: run-all-passes always runs telemetry, policy, sealing, then rights in that order, with sealing running even on DENIED, and policy decides ALLOWED exactly when the violation list is empty.

# kernels/runtime/semantic-passes.janet — K74: Semantic passes
# router.
#
# Native Janet synthesis of:
#   backend/semantic-passes.mjs
#     (telemetryPass, policyPass, sealingPass, rightsPass,
#      runAllPasses)
#
# All four passes are pure functions over tag structs; the
# runner preserves the order telemetry → policy → sealing
# → rights. Timestamps are injected (each pass takes an
# optional timestamp string; iso-now builds one from the
# wall clock).
#
# Deviations from the original (each documented):
#  D1. "blake3" is SHA-256. The file's blake3 function
#      computes SHA-256 via node:crypto. The Janet blake3
#      is the repo's worm_sha256 module. The sealing
#      algorithm label stays "sha256-chain", as written.
#  D2. runAllPasses does NOT short-circuit: the sealing
#      pass runs even when the policy pass DENIED the
#      payload (audit K74 point 3). This is reproduced
#      exactly — sealing a DENIED payload is by design
#      here, unlike the K10 pipeline's abort.
#  D3. The score default keeps JS `??` (nullish) vs `||`
#      distinct: a bobVerdict score of 0 is KEPT (0 is
#      not nullish), while a missing score falls back to
#      0.99/0.1 by the policy decision.
#  D4. JSON key order is sorted alphabetically (Janet
#      struct iteration order is unspecified); JS
#      JSON.stringify preserves insertion order. The
#      sealing hash input is therefore self-consistent
#      within Janet but may differ from a Node run on the
#      same tags.
#  D5. Emoji token matching is byte-based (Janet strings
#      are UTF-8 byte strings); the original matches on
#      UTF-16 code units. All emoji tokens used here are
#      single code points, so the token sets agree.
#  D6. The rights reason string uses %.2f formatting for
#      the score, exactly as the original's toFixed(2).
#  D7. Nil-valued struct keys are DROPPED from JSON
#      (Janet structs cannot hold nil). This matches JS
#      JSON.stringify for `undefined` values; a genuine
#      JS `null` value would keep the key as null. A nil
#      execution-tag therefore seals over content without
#      the executionTag key at all.

(import ../../worm/worm_sha256 :as crypto)

(def op-limit 10000)
(def score-threshold 0.42)
(def allowed-confidence 0.99)
(def denied-confidence 0.0)
(def default-allowed-score 0.99)
(def default-denied-score 0.1)

# JS falsiness (for the `!field` presence checks).
(defn js-truthy? [v]
  (not (or (nil? v) (= v false) (= v 0) (= v ""))))

# --- JSON encoding (JS JSON.stringify; keys sorted, D4) ---

(defn json-escape [s]
  (let [out @""]
    (each c (string/bytes s)
      (cond
        (= c 34) (buffer/push-string out "\\\"")
        (= c 92) (buffer/push-string out "\\\\")
        (= c 10) (buffer/push-string out "\\n")
        (= c 13) (buffer/push-string out "\\r")
        (= c 9) (buffer/push-string out "\\t")
        (= c 8) (buffer/push-string out "\\b")
        (= c 12) (buffer/push-string out "\\f")
        (< c 32) (buffer/push-string out (string/format "\\u%04x" c))
        (buffer/push-byte out c)))
    (string out)))

(defn json-encode [v]
  (cond
    (nil? v) "null"
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (string? v) (string "\"" (json-escape v) "\"")
    (or (array? v) (tuple? v))
    (string "[" (string/join (map json-encode v) ",") "]")
    (or (struct? v) (table? v))
    (let [ks (sorted (map string (keys v)))]
      (string "{" (string/join
                     (map (fn [k] (string "\"" (json-escape k) "\":"
                                          (json-encode (get v (keyword k)))))
                          ks)
                     ",") "}"))
    :else (error (string "json-encode: unsupported value " (type v)))))

(defn blake3 [data]
  (crypto/sha256 (if (string? data) data (json-encode data))))

(defn iso-now []
  (let [d (os/date (os/time) true)]
    (string/format "%04d-%02d-%02dT%02d:%02d:%02dZ"
                   (d :year) (+ (d :month) 1) (d :month-day)
                   (d :hours) (d :minutes) (d :seconds))))

# --- Telemetry pass (original: telemetryPass) ---

(def arith-ops @{"➕" true "➖" true "✖️" true "➗" true "🤝" true})

(defn telemetry-pass [bytecode-tag &opt timestamp]
  (default timestamp (iso-now))
  (let [payload (or (get bytecode-tag :payload) "")
        ops (filter (fn [t] (and (not= t "") (not= t "↩️")))
                    (string/split " " payload))
        nums (length (filter (fn [t] (string/has-prefix? "🔢" t)) ops))
        arith (length (filter (fn [t] (get arith-ops t)) ops))]
    {:pass "telemetry"
     :bytecodeHash (get bytecode-tag :artifactHash)
     :opCount (length ops)
     :numericPushes nums
     :arithmeticOps arith
     :stackDepthEst (max 0 (- nums arith))
     :timestamp timestamp}))

# --- Policy pass (original: policyPass) ---

(defn policy-pass [bytecode-tag telemetry]
  (let [payload (or (get bytecode-tag :payload) "")
        violations @[]]
    (when (not (js-truthy? (get bytecode-tag :artifactHash)))
      (array/push violations "missing artifact hash"))
    (when (not (js-truthy? (get bytecode-tag :compiledFrom)))
      (array/push violations "missing compiledFrom CID"))
    (when (= (string/trim payload) "")
      (array/push violations "empty bytecode payload"))
    (when (> (telemetry :opCount) op-limit)
      (array/push violations "bytecode exceeds safe op limit"))
    (let [allowed (empty? violations)]
      {:pass "policy"
       :engine "trust-deed-v1.0"
       :bytecodeHash (get bytecode-tag :artifactHash)
       :violations (tuple ;violations)
       :decision (if allowed "ALLOWED" "DENIED")
       :confidence (if allowed allowed-confidence denied-confidence)})))

# --- Sealing pass (original: sealingPass) ---

(defn sealing-pass [bytecode-tag execution-tag prev-seal &opt timestamp]
  (default timestamp (iso-now))
  (let [content (json-encode {:bytecodeTag bytecode-tag
                              :executionTag execution-tag})
        hash (blake3 content)
        chain (if prev-seal
                (blake3 (string (prev-seal :seal) hash))
                hash)]
    {:pass "sealing"
     :seal chain
     :bytecodeHash (get bytecode-tag :artifactHash)
     :resultHash (if execution-tag (get execution-tag :resultHash) nil)
     :previousSeal (if prev-seal (get prev-seal :seal) nil)
     :algorithm "sha256-chain"
     :sealedAt timestamp
     :immutable true}))

# --- Rights pass (original: rightsPass; D3, D6) ---

(defn rights-pass [policy-result bob-verdict]
  (let [score (let [s (and bob-verdict (get bob-verdict :score))]
                (if (nil? s)
                  (if (= (policy-result :decision) "ALLOWED")
                    default-allowed-score
                    default-denied-score)
                  s))
        downgrade (or (= (policy-result :decision) "DENIED")
                      (< score score-threshold))]
    {:pass "rights"
     :score score
     :capabilities (if downgrade ["READ_ONLY"] ["EXECUTE" "SEAL" "DELEGATE"])
     :downgraded downgrade
     :requiresHumanReview downgrade
     :reason (if downgrade
               (string/format "score %.2f < 0.42 or policy DENIED" score)
               "full rights granted")}))

# --- Runner (original: runAllPasses; D2) ---

(defn run-all-passes [bytecode-tag execution-tag prev-seal bob-verdict &opt timestamp]
  (default timestamp (iso-now))
  (let [telemetry (telemetry-pass bytecode-tag timestamp)
        policy (policy-pass bytecode-tag telemetry)
        sealing (sealing-pass bytecode-tag execution-tag prev-seal timestamp)
        rights (rights-pass policy bob-verdict)]
    {:telemetry telemetry :policy policy :sealing sealing :rights rights}))
