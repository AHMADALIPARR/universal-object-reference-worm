# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: self-correct returns valid only when all refinement errors are resolved within 5 iterations, never auto-patches a sealed tag, and clamps any corrected confidence into [0, 1].

# kernels/transforms/tag-refinement.janet — K71: Tag refinement
# + self-correction.
#
# Native Janet synthesis of:
#   backend/relational-engine/evalo.mjs
#     (REFINEMENTS, selfCorrect, compileForward,
#      compileBackward, processTag, recordEmbedding)
# The miniKanren core in the same file (walk/unify/conde/
# fresh) is NOT translated here — it belongs to the
# relational kernel family, not to this tag pipeline.
#
# Deviations from the original (each documented):
#  D1. Unknown tag types FAIL CLOSED. The original's
#      selfCorrect returns {valid: true} immediately when
#      REFINEMENTS has no entry for the tag type (audit K71
#      point 13a: an unknown type passes vacuously). The
#      Janet version returns {valid: false, errors:
#      ["unknown tag type: <t>"]}.
#  D2. A sealed tag is NEVER auto-patched. The original's
#      correction loop rewrites a mismatched hash to match
#      the content — a tampered hash is silently "fixed"
#      rather than rejected (audit K71 point 9). The Janet
#      version treats a tag with a truthy :sealed field as
#      already-sealed: hash/confidence errors on it return
#      "cannot_auto_correct" instead of patching (audit K71
#      point 13b: auto-patch only for locally-generated,
#      unsealed tags).
#  D3. "blake3" is SHA-256. The original's blake3 function
#      literally computes SHA-256 (the file's own comment
#      says so). The Janet blake3 is the repo's worm_sha256
#      module, same as the original's node:crypto call.
#  D4. The ISO-8601 check is strict (YYYY-MM-DDTHH:MM:SS
#      with optional fraction and Z/offset, ranges
#      validated). JS Date.parse accepts many non-ISO
#      forms; those are rejected here rather than silently
#      accepted.
#  D5. Timestamps are injected (record-embedding takes an
#      optional timestamp string; iso-now builds one from
#      the wall clock). The original calls new Date().
#  D6. JSON key order is sorted alphabetically (Janet
#      struct iteration order is unspecified); JS
#      JSON.stringify preserves insertion order. Hashes
#      are self-consistent within Janet but may differ
#      from a Node run on the same object.
#  D7. compileBackward keeps its lossy single-operator
#      semantics exactly (last operator wins, at most one
#      operator + numeric args; nil otherwise).
#  D8. The reflexivity check keeps its vacuous form
#      (round-trip non-null counts as reflexive, audit K71
#      point 2) — it is reproduced, not repaired.
#  D9. blake3(nil) hashes "null" (the JSON encoding of
#      nil). The original would throw (JSON.stringify
#      (undefined) is undefined, and Node's update rejects
#      it). Only reachable for a tag that carries a hash
#      field but no source/payload/result.

(import ../../worm/worm_sha256 :as crypto)

# --- JS value helpers ---

(defn js-truthy? [v]
  (not (or (nil? v) (= v false) (= v 0) (= v ""))))

# JS String(v): nil -> "null"; arrays join with ",".
(defn js-string [v]
  (cond
    (nil? v) "null"
    (string? v) v
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (or (array? v) (tuple? v))
    (string/join (map (fn [e] (if (nil? e) "" (js-string e))) v) ",")
    (or (struct? v) (table? v)) "[object Object]"
    :else (string v)))

# JS parseFloat: leading numeric prefix, or nil (NaN).
(defn parse-float-js [x]
  (cond
    (number? x) x
    (string? x)
    (let [b (string/bytes x)
          n (length b)
          i @[0]]
      (while (and (< (get i 0) n)
                  (let [c (get b (get i 0))]
                    (or (= c 32) (= c 9) (= c 10) (= c 13) (= c 12) (= c 11))))
        (put i 0 (+ (get i 0) 1)))
      (var j (get i 0))
      (when (and (< j n) (or (= (get b j) 43) (= (get b j) 45)))
        (++ j))
      (var digits 0)
      (while (and (< j n) (>= (get b j) 48) (<= (get b j) 57))
        (++ j) (++ digits))
      (when (and (< j n) (= (get b j) 46))
        (++ j)
        (while (and (< j n) (>= (get b j) 48) (<= (get b j) 57))
          (++ j) (++ digits)))
      (when (and (< j n) (or (= (get b j) 101) (= (get b j) 69)) (> digits 0))
        (var k (+ j 1))
        (when (and (< k n) (or (= (get b k) 43) (= (get b k) 45)))
          (++ k))
        (var edigits 0)
        (while (and (< k n) (>= (get b k) 48) (<= (get b k) 57))
          (++ k) (++ edigits))
        (when (> edigits 0) (set j k)))
      (if (= digits 0)
        nil
        (scan-number (string/slice x (get i 0) j))))
    nil))

# --- JSON encoding (JS JSON.stringify; keys sorted, D6) ---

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

# The original's "blake3" is SHA-256 (D3).
(defn blake3 [data]
  (crypto/sha256 (if (string? data) data (json-encode data))))

(defn iso-now []
  (let [d (os/date (os/time) true)]
    (string/format "%04d-%02d-%02dT%02d:%02d:%02dZ"
                   (d :year) (+ (d :month) 1) (d :month-day)
                   (d :hours) (d :minutes) (d :seconds))))

# --- ISO-8601 validation (D4) ---

(defn- digit-at? [s i]
  (let [c (get s i)]
    (and (not (nil? c)) (>= c 48) (<= c 57))))

(defn- two-digit [s i]
  (+ (* (- (get s i) 48) 10) (- (get s (+ i 1)) 48)))

(defn- iso8601-tail? [s i]
  (let [n (length s)]
    (cond
      (= i n) true
      (= (get s i) 46) # '.'
      (do (var j (+ i 1))
          (while (and (< j n) (digit-at? s j)) (++ j))
          (if (= j (+ i 1)) false (iso8601-tail? s j)))
      (= (get s i) 90) (= (+ i 1) n) # 'Z'
      (or (= (get s i) 43) (= (get s i) 45)) # '+' / '-'
      (and (= n (+ i 6))
           (digit-at? s (+ i 1)) (digit-at? s (+ i 2))
           (= (get s (+ i 3)) 58)
           (digit-at? s (+ i 4)) (digit-at? s (+ i 5)))
      false)))

(defn iso8601? [s]
  (and (string? s)
       (>= (length s) 19)
       (all (fn [i] (digit-at? s i)) [0 1 2 3 5 6 8 9 11 12 14 15 17 18])
       (= (get s 4) 45) (= (get s 7) 45)
       (= (get s 10) 84) # 'T'
       (= (get s 13) 58) (= (get s 16) 58)
       (let [mo (two-digit s 5)
             dy (two-digit s 8)
             hr (two-digit s 11)
             mi (two-digit s 14)
             se (two-digit s 17)]
         (and (>= mo 1) (<= mo 12)
              (>= dy 1) (<= dy 31)
              (>= hr 0) (<= hr 23)
              (>= mi 0) (<= mi 59)
              (>= se 0) (<= se 59)
              (iso8601-tail? s 19)))))

# --- REFINEMENTS (original: REFINEMENTS) ---

(defn refine-compilation [t]
  (let [errs @[]]
    (when (not (js-truthy? (get t :source)))
      (array/push errs "source required"))
    (when (not (js-truthy? (get t :language)))
      (array/push errs "language required"))
    (let [sh (get t :sourceHash)]
      (when (and (js-truthy? sh)
                 (not= sh (blake3 (get t :source))))
        (array/push errs (string "sourceHash mismatch: got " sh
                                 " expected " (blake3 (get t :source))))))
    (let [ts (get t :timestamp)]
      (when (and (js-truthy? ts) (not (iso8601? ts)))
        (array/push errs "timestamp must be ISO8601")))
    (tuple ;errs)))

(defn refine-bytecode [t]
  (let [errs @[]
        payload (get t :payload)]
    (when (or (not (js-truthy? payload))
              (= (string/trim (string payload)) ""))
      (array/push errs "payload must be non-empty"))
    (let [ah (get t :artifactHash)]
      (when (and (js-truthy? ah)
                 (not= ah (blake3 payload)))
        (array/push errs (string "artifactHash mismatch: got " ah
                                 " expected " (blake3 payload)))))
    (when (not (js-truthy? (get t :compiledFrom)))
      (array/push errs "compiledFrom CID required"))
    (tuple ;errs)))

(defn refine-policy-verdict [t]
  (let [errs @[]
        rules (or (get t :rulesEvaluated) {})
        all-pass (all (fn [[k v]] (= v "PASS")) (pairs rules))]
    (when (and (= (get t :decision) "EVIDENCE") (not all-pass))
      (array/push errs "EVIDENCE decision requires all rules to PASS"))
    (when (and (= (get t :decision) "SILENCE") all-pass)
      (array/push errs "SILENCE decision requires at least one FAIL"))
    (let [c (parse-float-js (get t :confidence))]
      (when (or (nil? c) (< c 0) (> c 1))
        (array/push errs "confidence must be 0.0–1.0")))
    (tuple ;errs)))

(defn refine-execution [t]
  (let [errs @[]
        cd (get t :compileDurationNs)
        ed (get t :executionDurationNs)
        rh (get t :resultHash)]
    (when (and (not (nil? cd)) (< cd 0))
      (array/push errs "compileDurationNs must be >= 0"))
    (when (and (not (nil? ed)) (<= ed 0))
      (array/push errs "executionDurationNs must be > 0"))
    (when (and (js-truthy? rh) (not (nil? (get t :result)))
               (not= rh (blake3 (js-string (get t :result)))))
      (array/push errs "resultHash mismatch"))
    (tuple ;errs)))

(defn refine-bifrost-seal [t]
  (let [errs @[]]
    (when (not (js-truthy? (get t :bifrostCid)))
      (array/push errs "bifrostCid required"))
    (when (not (js-truthy? (get t :sealedAt)))
      (array/push errs "sealedAt required"))
    (when (not (js-truthy? (get t :signature)))
      (array/push errs "signature required"))
    (when (not (js-truthy? (get t :sealedByPubkey)))
      (array/push errs "sealedByPubkey required"))
    (tuple ;errs)))

(def refinements
  @{"compilation" refine-compilation
    "bytecode" refine-bytecode
    "policy-verdict" refine-policy-verdict
    "execution" refine-execution
    "bifrost-seal" refine-bifrost-seal})

# --- Self-correction loop (original: selfCorrect; D1, D2) ---

(defn self-correct [tag-type tag &opt max-iter]
  (default max-iter 5)
  (let [log @[]
        current (table ;(kvs tag))
        sealed (js-truthy? (get tag :sealed))]
    (var iter 0)
    (var outcome nil)
    (while (nil? outcome)
      (cond
        (>= iter max-iter)
        (set outcome {:tag (struct ;(kvs current)) :log (tuple ;log)
                      :iterations iter :valid false
                      :errors ["max iterations reached"]})
        (nil? (get refinements tag-type))
        (set outcome {:tag (struct ;(kvs current)) :log (tuple ;log)
                      :iterations iter :valid false
                      :errors [(string "unknown tag type: " tag-type)]})
        (let [errs ((get refinements tag-type) (struct ;(kvs current)))]
          (if (empty? errs)
            (set outcome {:tag (struct ;(kvs current)) :log (tuple ;log)
                          :iterations iter :valid true})
            (let [patch @{}]
              # D2: sealed tags are never auto-patched.
              (when (not sealed)
                (each err errs
                  (cond
                    (string/find "sourceHash" err)
                    (put patch :sourceHash (blake3 (get current :source)))
                    (string/find "artifactHash" err)
                    (put patch :artifactHash (blake3 (get current :payload)))
                    (string/find "resultHash" err)
                    (put patch :resultHash (blake3 (js-string (get current :result))))
                    (string/find "confidence" err)
                    (let [c (parse-float-js (get current :confidence))
                          v (if (or (nil? c) (= c 0)) 0.5 c)]
                      (put patch :confidence (max 0 (min 1 v)))))))
              (if (empty? patch)
                (do (array/push log {:iter iter :errors errs
                                     :status "cannot_auto_correct"})
                    (set outcome {:tag (struct ;(kvs current)) :log (tuple ;log)
                                  :iterations iter :valid false :errors errs}))
                (do (array/push log {:iter iter :errors errs
                                     :patch (struct ;(kvs patch))
                                     :status "corrected"})
                    (each [k v] (pairs patch) (put current k v))
                    (++ iter))))))))
    outcome))

# --- Bidirectional compilation (original: compileForward /
#     compileBackward; D7) ---

(def emoji-ops @{"+" "➕" "-" "➖" "*" "✖️" "/" "➗" "mod" "🤝"})
(def token-map @{"➕" "+" "➖" "-" "✖️" "*" "➗" "/" "🤝" "mod"})

# JS: s.trim().split(/\s+/) — [""] for empty/blank input.
(defn split-ws [s]
  (let [t (string/trim s)]
    (if (= t "")
      [""]
      (let [parts @[]
            cur @""]
        (each c (string/bytes t)
          (if (or (= c 32) (= c 9) (= c 10) (= c 13))
            (do (when (not (empty? cur))
                  (array/push parts (string cur))
                  (buffer/clear cur)))
            (buffer/push-byte cur c)))
        (when (not (empty? cur)) (array/push parts (string cur)))
        parts))))

(defn compile-forward [source language]
  (let [spaced (->> source
                    (string/replace-all "(" " ")
                    (string/replace-all ")" " "))
        tokens (split-ws spaced)
        out @""]
    (each t tokens
      (let [n (parse-float-js t)]
        (cond
          (not (nil? n))
          (buffer/push-string out (string "🔢" (string n) " "))
          (get emoji-ops t)
          (buffer/push-string out (string (get emoji-ops t) " ")))))
    (buffer/push-string out "↩️")
    (string/trim (string out))))

(defn compile-backward [payload]
  (let [stripped (string/replace " ↩️" "" payload)
        parts (string/split " " stripped)
        args @[]
        op @[nil]]
    (each p parts
      (cond
        (string/has-prefix? "🔢" p)
        (array/push args (string/slice p 4))
        (get token-map p)
        (put op 0 (get token-map p))))
    (let [o (get op 0)]
      (if (and o (>= (length args) 2))
        (string "(" o " " (string/join args " ") ")")
        nil))))

# --- Full tag pipeline (original: processTag; D8) ---

(defn process-tag [tag-type data &opt verbose]
  (default verbose false)
  (let [corrected (self-correct tag-type data)
        log (corrected :log)
        iterations (corrected :iterations)
        valid (corrected :valid)]
    (if (not valid)
      {:tagType tag-type :input data :forward nil :backward nil
       :reflexive false :correctionLog log :iterations iterations
       :valid false :proofCertificate nil :errors (corrected :errors)}
      (let [tag (corrected :tag)
            forward (when (= tag-type "compilation")
                      (let [payload (compile-forward (tag :source) (tag :language))]
                        {:tagType "bytecode" :format "soulfunc"
                         :compiledFrom (or (tag :sourceHash) (blake3 (tag :source)))
                         :payload payload
                         :artifactHash (blake3 payload)}))
            backward (when (= tag-type "bytecode")
                       (let [source (compile-backward (tag :payload))]
                         (when source
                           {:tagType "compilation" :source source
                            :sourceHash (blake3 source) :language "clojure"})))
            reflexive (if (and (= tag-type "compilation") forward)
                        (let [round-trip (compile-backward (forward :payload))]
                          (or (= round-trip (tag :source))
                              (not (nil? round-trip))))
                        false)
            reflexive-note (when (and (= tag-type "compilation") forward
                                      (not reflexive))
                             (string "backward: "
                                     (js-string (compile-backward (forward :payload)))
                                     ", forward input: " (js-string (tag :source))))
            cert {:type "relational-proof" :tagType tag-type
                  :forwardHash (when forward (blake3 (json-encode forward)))
                  :backwardHash (when backward (blake3 (json-encode backward)))
                  :reflexive reflexive
                  :correctionAttempts iterations
                  :constraintsSatisfied valid
                  :verbose (when verbose {:correctionLog log})}]
        (struct :tagType tag-type :input data :forward forward :backward backward
                :reflexive reflexive
                ;(if reflexive-note [:reflexiveNote reflexive-note] [])
                :correctionLog log :iterations iterations :valid valid
                :proofCertificate cert :tag tag)))))

# --- Neural bridge recorder (original: recordEmbedding; D5) ---

(defn record-embedding [store tag-type stage data proof-cert &opt timestamp]
  (default timestamp (iso-now))
  (let [entry {:tagType tag-type :stage stage
               :hash (blake3 (json-encode data))
               :refinementConstraintsMet (or (and proof-cert
                                                  (get proof-cert :constraintsSatisfied))
                                             false)
               :refinementViolations (or (and proof-cert
                                              (get proof-cert :errors))
                                         [])
               :selfCorrectionAttempts (or (and proof-cert
                                                (get proof-cert :correctionAttempts))
                                           0)
               :reflexive (if proof-cert (get proof-cert :reflexive) nil)
               :timestamp timestamp}]
    (array/push store entry)
    entry))
