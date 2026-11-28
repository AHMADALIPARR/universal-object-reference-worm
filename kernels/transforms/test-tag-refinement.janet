# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-tag-refinement.janet — reference
# equivalence tests for K71 (tag-refinement.janet).
#
# References:
#  R1 — backend/relational-engine/evalo.mjs: REFINEMENTS,
#       selfCorrect, compileForward, compileBackward,
#       processTag, recordEmbedding. Hashes are pinned
#       against the system sha256sum oracle.
#  R2 — audit/kernels.md K71 points 9 and 13: the silent
#       hash re-patch and the vacuous unknown-type pass,
#       both fixed here (D1, D2) and asserted below.
#  R3 — FIPS 180-4: SHA-256("abc") =
#       ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad.
#
# Run: janet test-tag-refinement.janet
#      (from kernels/transforms/).

(import ./tag-refinement :as tr)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(def src-hash "390e79ac6bb3f3b2240e1186fd2c94da4af3a66387965acbbfcf40853bd4a652")
(def art-hash "37785d1b65d916fa3dda9cff28b8d0b008a4566dc7f7ff4ae0ae83516150c0a6")
# Artifact hash of what compile-forward actually emits for
# "(+ 1 2)" — token order is preserved (D7), so the payload
# is "➕ 🔢1 🔢2 ↩️", not the postfix form.
(def fwd-art-hash "dfe7d15f9855332b7defb2e628c4043dca7807a12b56d147ae4dcdc967292c82")

(defn main [& args]
  # --- blake3 is SHA-256 (R1, R3; D3) ---
  (check "blake3 abc" (tr/blake3 "abc")
         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  (check "blake3 source" (tr/blake3 "(+ 1 2)") src-hash)
  (check "blake3 payload" (tr/blake3 "🔢1 🔢2 ➕ ↩️") art-hash)

  # --- parse-float-js ---
  (check "parse float" (tr/parse-float-js "1.5") 1.5)
  (check "parse float prefix" (tr/parse-float-js "12abc") 12)
  (check "parse float exponent" (tr/parse-float-js "1e3") 1000)
  (check "parse float hex is 0" (tr/parse-float-js "0x10") 0)
  (check "parse float nan" (tr/parse-float-js "abc") nil)
  (check "parse float empty" (tr/parse-float-js "") nil)
  (check "parse float number passthrough" (tr/parse-float-js 2.5) 2.5)

  # --- iso8601? (D4) ---
  (check "iso8601 full" (tr/iso8601? "2026-11-27T16:24:00Z") true)
  (check "iso8601 fraction" (tr/iso8601? "2026-11-27T16:24:00.123Z") true)
  (check "iso8601 offset" (tr/iso8601? "2026-11-27T16:24:00+02:00") true)
  (check "iso8601 no zone" (tr/iso8601? "2026-11-27T16:24:00") true)
  (check "iso8601 bad month" (tr/iso8601? "2026-13-27T16:24:00Z") false)
  (check "iso8601 bad hour" (tr/iso8601? "2026-11-27T25:24:00Z") false)
  (check "iso8601 date only" (tr/iso8601? "2026-11-27") false)
  (check "iso8601 garbage" (tr/iso8601? "not-a-date") false)
  (check "iso-now parses" (tr/iso8601? (tr/iso-now)) true)

  # --- REFINEMENTS: compilation (R1) ---
  (check "compilation valid"
         (tr/refine-compilation {:source "(+ 1 2)" :language "clojure"
                                 :sourceHash src-hash
                                 :timestamp "2026-11-27T16:24:00Z"})
         [])
  (check "compilation missing fields"
         (tr/refine-compilation {})
         ["source required" "language required"])
  (check "compilation bad hash"
         (tr/refine-compilation {:source "(+ 1 2)" :language "clojure"
                                 :sourceHash "wrong"})
         [(string "sourceHash mismatch: got wrong expected " src-hash)])
  (check "compilation bad timestamp"
         (tr/refine-compilation {:source "(+ 1 2)" :language "clojure"
                                 :timestamp "yesterday"})
         ["timestamp must be ISO8601"])

  # --- REFINEMENTS: bytecode (R1) ---
  (check "bytecode valid"
         (tr/refine-bytecode {:payload "🔢1 🔢2 ➕ ↩️"
                              :artifactHash art-hash :compiledFrom "cid"})
         [])
  (check "bytecode empty payload"
         (tr/refine-bytecode {:payload "   " :compiledFrom "cid"})
         ["payload must be non-empty"])
  (check "bytecode bad hash"
         (tr/refine-bytecode {:payload "🔢1 🔢2 ➕ ↩️"
                              :artifactHash "wrong" :compiledFrom "cid"})
         [(string "artifactHash mismatch: got wrong expected " art-hash)])
  (check "bytecode missing compiledFrom"
         (tr/refine-bytecode {:payload "🔢1" :artifactHash (tr/blake3 "🔢1")})
         ["compiledFrom CID required"])

  # --- REFINEMENTS: policy-verdict (R1) ---
  (check "policy EVIDENCE all pass"
         (tr/refine-policy-verdict {:decision "EVIDENCE"
                                    :rulesEvaluated {:a "PASS" :b "PASS"}
                                    :confidence 0.9})
         [])
  (check "policy EVIDENCE needs all pass"
         (tr/refine-policy-verdict {:decision "EVIDENCE"
                                    :rulesEvaluated {:a "PASS" :b "FAIL"}
                                    :confidence 0.9})
         ["EVIDENCE decision requires all rules to PASS"])
  (check "policy SILENCE needs a fail"
         (tr/refine-policy-verdict {:decision "SILENCE"
                                    :rulesEvaluated {:a "PASS"}
                                    :confidence 0.9})
         ["SILENCE decision requires at least one FAIL"])
  (check "policy SILENCE empty rules passes allPass"
         (tr/refine-policy-verdict {:decision "SILENCE"
                                    :rulesEvaluated {}
                                    :confidence 0.9})
         ["SILENCE decision requires at least one FAIL"])
  (check "policy confidence out of range"
         (tr/refine-policy-verdict {:decision "EVIDENCE"
                                    :rulesEvaluated {} :confidence 1.5})
         ["confidence must be 0.0–1.0"])
  (check "policy confidence nan"
         (tr/refine-policy-verdict {:decision "EVIDENCE"
                                    :rulesEvaluated {} :confidence "abc"})
         ["confidence must be 0.0–1.0"])
  (check "policy confidence string parses"
         (tr/refine-policy-verdict {:decision "EVIDENCE"
                                    :rulesEvaluated {} :confidence "0.5"})
         [])

  # --- REFINEMENTS: execution + bifrost-seal (R1) ---
  (check "execution valid"
         (tr/refine-execution {:compileDurationNs 0 :executionDurationNs 5
                               :result 42 :resultHash (tr/blake3 "42")})
         [])
  (check "execution bad durations"
         (tr/refine-execution {:compileDurationNs -1 :executionDurationNs 0})
         ["compileDurationNs must be >= 0" "executionDurationNs must be > 0"])
  (check "execution missing durations are ok"
         (tr/refine-execution {})
         [])
  (check "execution bad result hash"
         (tr/refine-execution {:executionDurationNs 5 :result 42 :resultHash "wrong"})
         ["resultHash mismatch"])
  (check "bifrost-seal valid"
         (tr/refine-bifrost-seal {:bifrostCid "c" :sealedAt "t"
                                  :signature "s" :sealedByPubkey "p"})
         [])
  (check "bifrost-seal missing"
         (tr/refine-bifrost-seal {})
         ["bifrostCid required" "sealedAt required"
          "signature required" "sealedByPubkey required"])

  # --- self-correct: clean + auto-patch (R1) ---
  (check "self-correct clean"
         (tr/self-correct "compilation"
                          {:source "(+ 1 2)" :language "clojure" :sourceHash src-hash})
         {:tag {:source "(+ 1 2)" :language "clojure" :sourceHash src-hash}
          :log [] :iterations 0 :valid true})
  (let [r (tr/self-correct "compilation"
                           {:source "(+ 1 2)" :language "clojure" :sourceHash "wrong"})]
    (check "self-correct patches hash" (r :valid) true)
    (check "self-correct iterations" (r :iterations) 1)
    (check "self-correct patched hash" ((r :tag) :sourceHash) src-hash)
    (check "self-correct log"
           (r :log)
           [{:iter 0
             :errors [(string "sourceHash mismatch: got wrong expected " src-hash)]
             :patch {:sourceHash src-hash}
             :status "corrected"}]))
  (let [r (tr/self-correct "policy-verdict"
                           {:decision "EVIDENCE" :rulesEvaluated {}
                            :confidence 1.5})]
    (check "self-correct clamps confidence" ((r :tag) :confidence) 1)
    (check "self-correct confidence valid" (r :valid) true))
  (let [r (tr/self-correct "policy-verdict"
                           {:decision "EVIDENCE" :rulesEvaluated {}
                            :confidence "abc"})]
    (check "self-correct nan confidence to 0.5" ((r :tag) :confidence) 0.5))
  (let [r (tr/self-correct "policy-verdict"
                           {:decision "EVIDENCE" :rulesEvaluated {}
                            :confidence -0.5})]
    (check "self-correct negative confidence to 0" ((r :tag) :confidence) 0))

  # --- self-correct: cannot auto-correct (R1) ---
  (let [r (tr/self-correct "compilation" {:language "clojure"})]
    (check "self-correct uncorrectable" (r :valid) false)
    (check "self-correct uncorrectable errors" (r :errors) ["source required"])
    (check "self-correct uncorrectable log"
           (r :log)
           [{:iter 0 :errors ["source required"] :status "cannot_auto_correct"}]))

  # --- self-correct: unknown type fails closed (R2; D1) ---
  (check "self-correct unknown type"
         (tr/self-correct "nope" {:x 1})
         {:tag {:x 1} :log [] :iterations 0 :valid false
          :errors ["unknown tag type: nope"]})

  # --- self-correct: sealed tag is never patched (R2; D2) ---
  (let [r (tr/self-correct "compilation"
                           {:source "(+ 1 2)" :language "clojure"
                            :sourceHash "wrong" :sealed true})]
    (check "sealed tag not patched" (r :valid) false)
    (check "sealed tag hash kept" ((r :tag) :sourceHash) "wrong")
    (check "sealed tag log"
           (r :log)
           [{:iter 0
             :errors [(string "sourceHash mismatch: got wrong expected " src-hash)]
             :status "cannot_auto_correct"}]))

  # --- self-correct: max iterations (R1) ---
  (check "self-correct max-iter 0"
         (tr/self-correct "compilation"
                          {:source "(+ 1 2)" :language "clojure" :sourceHash "wrong"}
                          0)
         {:tag {:source "(+ 1 2)" :language "clojure" :sourceHash "wrong"}
          :log [] :iterations 0 :valid false
          :errors ["max iterations reached"]})

  # --- compile-forward / compile-backward (R1; D7) ---
  # compile-forward preserves TOKEN ORDER (the original
  # appends in token order; it does not postfix). "(+ 1 2)"
  # emits the operator first.
  (check "compile-forward" (tr/compile-forward "(+ 1 2)" "clojure") "➕ 🔢1 🔢2 ↩️")
  (check "compile-forward all ops"
         (tr/compile-forward "(+ (- * / mod) 3)" "clojure")
         "➕ ➖ ✖️ ➗ 🤝 🔢3 ↩️")
  (check "compile-forward empty" (tr/compile-forward "" "clojure") "↩️")
  (check "compile-forward float" (tr/compile-forward "(+ 1.5 2)" "clojure") "➕ 🔢1.5 🔢2 ↩️")
  (check "compile-forward ignores unknown tokens"
         (tr/compile-forward "(foo 1 2)" "clojure") "🔢1 🔢2 ↩️")
  (check "compile-backward" (tr/compile-backward "➕ 🔢1 🔢2 ↩️") "(+ 1 2)")
  (check "compile-backward postfix input" (tr/compile-backward "🔢1 🔢2 ➕ ↩️") "(+ 1 2)")
  (check "compile-backward mod" (tr/compile-backward "🔢7 🔢3 🤝 ↩️") "(mod 7 3)")
  (check "compile-backward last op wins"
         (tr/compile-backward "🔢1 🔢2 ➕ ➖ ↩️") "(- 1 2)")
  (check "compile-backward too few args" (tr/compile-backward "🔢1 ➕ ↩️") nil)
  (check "compile-backward no op" (tr/compile-backward "🔢1 🔢2 ↩️") nil)
  (check "compile-backward empty" (tr/compile-backward "↩️") nil)

  # --- process-tag: compilation (R1; D8) ---
  (let [r (tr/process-tag "compilation"
                          {:source "(+ 1 2)" :language "clojure" :sourceHash src-hash})]
    (check "process compilation valid" (r :valid) true)
    (check "process compilation forward"
           (r :forward)
           {:tagType "bytecode" :format "soulfunc"
            :compiledFrom src-hash :payload "➕ 🔢1 🔢2 ↩️"
            :artifactHash fwd-art-hash})
    (check "process compilation backward nil" (r :backward) nil)
    (check "process compilation reflexive" (r :reflexive) true)
    (check "process compilation forward hash"
           (get-in r [:proofCertificate :forwardHash])
           "9c2dc8d1f94989d5c311491260175bf3fa150ff678309b106cfdd6b1222535d4")
    (check "process compilation cert"
           (get-in r [:proofCertificate :type]) "relational-proof")
    (check "process compilation tag kept" (r :tag)
           {:source "(+ 1 2)" :language "clojure" :sourceHash src-hash}))
  (let [r (tr/process-tag "compilation"
                          {:source "(+ 1 2)" :language "clojure" :sourceHash "wrong"})]
    (check "process compilation auto-corrects" (r :valid) true)
    (check "process compilation iterations" (r :iterations) 1))

  # --- process-tag: bytecode (R1) ---
  (let [r (tr/process-tag "bytecode"
                          {:payload "🔢1 🔢2 ➕ ↩️"
                           :artifactHash art-hash :compiledFrom src-hash})]
    (check "process bytecode valid" (r :valid) true)
    (check "process bytecode backward"
           (r :backward)
           {:tagType "compilation" :source "(+ 1 2)"
            :sourceHash src-hash :language "clojure"})
    (check "process bytecode forward nil" (r :forward) nil)
    (check "process bytecode backward hash"
           (get-in r [:proofCertificate :backwardHash])
           "a482894266e60ad08453e485c21e9dd230ee283cd8954bced3588f720204a6db"))

  # --- process-tag: invalid + unknown (R1, R2) ---
  (let [r (tr/process-tag "compilation" {:language "clojure"})]
    (check "process invalid" (r :valid) false)
    (check "process invalid errors" (r :errors) ["source required"])
    (check "process invalid forward nil" (r :forward) nil)
    (check "process invalid cert nil" (r :proofCertificate) nil))
  (let [r (tr/process-tag "nope" {:x 1})]
    (check "process unknown type" (r :valid) false)
    (check "process unknown errors" (r :errors) ["unknown tag type: nope"]))

  # --- process-tag: verbose (R1) ---
  (let [r (tr/process-tag "compilation"
                          {:source "(+ 1 2)" :language "clojure" :sourceHash "wrong"}
                          true)]
    (check "process verbose log"
           (get-in r [:proofCertificate :verbose :correctionLog])
           [{:iter 0
             :errors [(string "sourceHash mismatch: got wrong expected " src-hash)]
             :patch {:sourceHash src-hash}
             :status "corrected"}])
    (check "process verbose iterations" (r :iterations) 1))

  # --- record-embedding (R1; D5) ---
  (let [store @[]
        r (tr/process-tag "compilation"
                          {:source "(+ 1 2)" :language "clojure" :sourceHash src-hash})
        e (tr/record-embedding store "compilation" "forward"
                               {:event "x"} (r :proofCertificate)
                               "2026-11-27T16:24:00Z")]
    (check "record-embedding entry"
           e
           {:tagType "compilation" :stage "forward"
            :hash "ebc2c4ea03938ee05e18c1a712d9fa02de923d6f2db34b68fe1f8dcf651e479d"
            :refinementConstraintsMet true
            :refinementViolations []
            :selfCorrectionAttempts 0
            :reflexive true
            :timestamp "2026-11-27T16:24:00Z"})
    (check "record-embedding stored" (length store) 1)
    (check "record-embedding nil cert"
           (tr/record-embedding store "compilation" "forward" {:event "x"} nil
                                "2026-11-27T16:24:00Z")
           {:tagType "compilation" :stage "forward"
            :hash "ebc2c4ea03938ee05e18c1a712d9fa02de923d6f2db34b68fe1f8dcf651e479d"
            :refinementConstraintsMet false
            :refinementViolations []
            :selfCorrectionAttempts 0
            :reflexive nil
            :timestamp "2026-11-27T16:24:00Z"}))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
