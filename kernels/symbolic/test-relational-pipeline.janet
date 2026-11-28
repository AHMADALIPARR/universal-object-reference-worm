# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-relational-pipeline.janet —
# reference equivalence tests for K60 (relational tag
# pipeline + EmojiScript stack VM).
#
# References:
#  R1 — backend/relational-engine/evalo.mjs:
#       processTag / selfCorrect / REFINEMENTS /
#       compileForward / compileBackward /
#       recordEmbedding.
#  R2 — backend/relational-engine/pipeline.mjs: six
#       phases / evalEmojiScript / runPipeline /
#       renderMarkdown / tagToXml.
#  R3 — kernels/symbolic/emojiscript-vm.janet (K19):
#       execute-source on the shared vectors; div and
#       div-by-zero differ BY DESIGN (pipeline floats
#       vs K19 truncating int/s64).
#
# Run: janet test-relational-pipeline.janet (from
# kernels/symbolic/).

(import ./relational-pipeline :as rp)
(import ./emojiscript-vm :as k19)
(import ../../worm/worm_sha256 :as crypto)
(import ../memory/world-serializer :as ser)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-contains [name hay needle]
  (if (string/find needle hay)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — missing " needle " in " hay))))

(def fixed-now (fn [] "2026-11-27T00:00:00.000Z"))
(def fixed-ms (fn [] 1000))
(def test-opts {:now fixed-now :now-ms fixed-ms})

(defn main [& args]
  # --- js-parse-float (D6) ---
  (check "parse-42" (rp/js-parse-float "42") 42)
  (check "parse-1.5" (rp/js-parse-float "1.5") 1.5)
  (check "parse-1abc" (rp/js-parse-float "1abc") 1)
  (check "parse-0x10" (rp/js-parse-float "0x10") 0)
  (check "parse-dot5" (rp/js-parse-float ".5") 0.5)
  (check "parse-5dot" (rp/js-parse-float "5.") 5)
  (check "parse-1e2" (rp/js-parse-float "1e2") 100)
  (check "parse-1e-no-digits" (rp/js-parse-float "1e") 1)
  (check "parse-neg" (rp/js-parse-float "-3") -3)
  (check "parse-plus" (rp/js-parse-float "+3") 3)
  (check "parse-abc" (rp/js-parse-float "abc") nil)
  (check "parse-empty" (rp/js-parse-float "") nil)
  (check "parse-infinity" (rp/js-parse-float "Infinity") (/ 1.0 0.0))
  (check "parse-neg-infinity" (rp/js-parse-float "-Infinity") (/ -1.0 0.0))
  (check "js-string-nil" (rp/js-string nil) "null")
  (check "js-string-true" (rp/js-string true) "true")
  (check "js-string-2.0" (rp/js-string 2.0) "2")
  (check "js-number-nan" (rp/js-number-string (/ 0.0 0.0)) "NaN")
  # --- compileForward (R1, D3) ---
  (check "forward-add" (rp/compile-forward "(+ 1 2)") "➕ 🔢1 🔢2 ↩️")
  (check "forward-sub" (rp/compile-forward "(- 10 4)") "➖ 🔢10 🔢4 ↩️")
  (check "forward-mul" (rp/compile-forward "(* 6 7)") "✖️ 🔢6 🔢7 ↩️")
  (check "forward-div" (rp/compile-forward "(/ 7 2)") "➗ 🔢7 🔢2 ↩️")
  (check "forward-mod" (rp/compile-forward "(mod 7 3)") "🤝 🔢7 🔢3 ↩️")
  (check "forward-bare-number" (rp/compile-forward "42") "🔢42 ↩️")
  (check "forward-float" (rp/compile-forward "(+ 1.5 2)") "➕ 🔢1.5 🔢2 ↩️")
  (check "forward-empty" (rp/compile-forward "") "↩️")
  (check "forward-unknown-token-skipped"
         (rp/compile-forward "(+ foo 1)") "➕ 🔢1 ↩️")
  (check "forward-1abc" (rp/compile-forward "1abc") "🔢1 ↩️")
  # --- compileBackward (R1, D9) ---
  (check "backward-add" (rp/compile-backward "➕ 🔢1 🔢2 ↩️") "(+ 1 2)")
  (check "backward-sub" (rp/compile-backward "➖ 🔢10 🔢4 ↩️") "(- 10 4)")
  (check "backward-mul" (rp/compile-backward "✖️ 🔢6 🔢7 ↩️") "(* 6 7)")
  (check "backward-no-op" (rp/compile-backward "🔢1 🔢2 ↩️") nil)
  (check "backward-one-arg" (rp/compile-backward "➕ 🔢1 ↩️") nil)
  (check "backward-last-op-wins"
         (rp/compile-backward "➕ 🔢1 ➖ 🔢2 ↩️") "(- 1 2)")
  (check "backward-empty" (rp/compile-backward "↩️") nil)
  # --- evalEmojiScript (R2) ---
  (check "vm-add" (rp/eval-emoji-script "🔢1 🔢2 ➕ ↩️") {:value 3})
  (check "vm-sub" (rp/eval-emoji-script "🔢10 🔢4 ➖ ↩️") {:value 6})
  (check "vm-mul" (rp/eval-emoji-script "🔢6 🔢7 ✖️ ↩️") {:value 42})
  (check "vm-div-float" (rp/eval-emoji-script "🔢7 🔢2 ➗ ↩️") {:value 3.5})
  (check "vm-div-by-zero" (rp/eval-emoji-script "🔢1 🔢0 ➗ ↩️") {:value nil})
  (check "vm-null-coerces-to-zero"
         (rp/eval-emoji-script "🔢1 🔢0 ➗ 🔢5 ➕ ↩️") {:value 5})
  (check "vm-mod" (rp/eval-emoji-script "🔢7 🔢3 🤝 ↩️") {:value 1})
  (check "vm-no-halt" (rp/eval-emoji-script "🔢1 🔢2 ➕") {:value 3})
  (check "vm-bare-number" (rp/eval-emoji-script "🔢5") {:value 5})
  (check "vm-empty" (rp/eval-emoji-script "") {:value nil})
  (check "vm-only-halt" (rp/eval-emoji-script "↩️") {:value nil})
  (check "vm-unknown-token-ignored"
         (rp/eval-emoji-script "🔢1 🔢2 🐱 ➕ ↩️") {:value 3})
  (check "vm-underflow-is-nan"
         (let [v ((rp/eval-emoji-script "➕ ↩️") :value)]
           (not= v v))
         true)
  (check "vm-underflow-one-operand-is-nan"
         (let [v ((rp/eval-emoji-script "🔢1 ➕ ↩️") :value)]
           (not= v v))
         true)
  (check "vm-nan-number"
         (let [v ((rp/eval-emoji-script "🔢abc ↩️") :value)]
           (not= v v))
         true)
  # D3: the compiled "(+ 1 2)" executes to 2, not 3 —
  # the operator runs before its operands are pushed.
  (check "vm-prefix-quirk"
         (rp/eval-emoji-script (rp/compile-forward "(+ 1 2)"))
         {:value 2})
  # --- K19 equivalence (R3) ---
  # Shared vectors where both agree on the VALUE
  # (pipeline doubles vs K19 int/s64; (= 3.0 3) holds
  # numerically in Janet).
  (each [payload want]
    [["🔢1 🔢2 ➕ ↩️" 3]
     ["🔢10 🔢4 ➖ ↩️" 6]
     ["🔢6 🔢7 ✖️ ↩️" 42]
     ["🔢3 🔢4 ➕" 7]]
    (check (string "k19-equiv-" payload)
           ((rp/eval-emoji-script payload) :value) want)
    (check (string "k19-agrees-" payload)
           ((k19/execute-source payload) :result) (int/s64 want)))
  # Designed differences, asserted, not hidden:
  # pipeline ➗ is float division; K19 Div truncates.
  (check "k19-div-differs-pipeline"
         ((rp/eval-emoji-script "🔢7 🔢2 ➗ ↩️") :value) 3.5)
  (check "k19-div-differs-k19"
         ((k19/execute-source "🔢7 🔢2 ➗ ↩️") :result) (int/s64 3))
  # Pipeline div-by-zero yields nil; K19 errors.
  (check "k19-divzero-differs-pipeline"
         (rp/eval-emoji-script "🔢1 🔢0 ➗ ↩️") {:value nil})
  (check "k19-divzero-differs-k19"
         ((k19/execute-source "🔢1 🔢0 ➗ ↩️") :error) "Division by zero")
  # --- processTag + self-correction (R1) ---
  (let [tag {:tag-type "compilation" :source "(+ 1 2)" :language "clojure"
             :source-hash (crypto/sha256 "(+ 1 2)")
             :author "user@browser" :timestamp "2026-11-27T00:00:00.000Z"}
        r (rp/process-tag "compilation" tag test-opts)]
    (check "processtag-compilation-valid" (r :valid) true)
    (check "processtag-forward-payload"
           ((r :forward) :payload) "➕ 🔢1 🔢2 ↩️")
    (check "processtag-forward-hash"
           ((r :forward) :artifact-hash)
           (crypto/sha256 "➕ 🔢1 🔢2 ↩️"))
    (check "processtag-compiled-from"
           ((r :forward) :compiled-from) (crypto/sha256 "(+ 1 2)"))
    (check "processtag-reflexive" (r :reflexive) true)
    (check "processtag-backward-nil" (r :backward) nil)
    (check "processtag-cert-type"
           ((r :proof-certificate) :type) "relational-proof")
    (check "processtag-cert-forward-hash"
           ((r :proof-certificate) :forward-hash)
           (crypto/sha256 (ser/canonical (r :forward))))
    (check "processtag-cert-corrections"
           ((r :proof-certificate) :correction-attempts) 0))
  (let [tag {:tag-type "bytecode" :payload "➕ 🔢1 🔢2 ↩️"
             :compiled-from "abc" :artifact-hash (crypto/sha256 "➕ 🔢1 🔢2 ↩️")}
        r (rp/process-tag "bytecode" tag test-opts)]
    (check "processtag-bytecode-valid" (r :valid) true)
    (check "processtag-bytecode-backward"
           (r :backward)
           {:tag-type "compilation" :source "(+ 1 2)"
            :source-hash (crypto/sha256 "(+ 1 2)") :language "clojure"})
    (check "processtag-bytecode-forward-nil" (r :forward) nil))
  # Self-correction: a wrong sourceHash is repaired.
  (let [tag {:tag-type "compilation" :source "(+ 1 2)" :language "clojure"
             :source-hash "deadbeef" :timestamp "2026-11-27T00:00:00.000Z"}
        r (rp/process-tag "compilation" tag test-opts)]
    (check "selfcorrect-sourcehash-valid" (r :valid) true)
    (check "selfcorrect-sourcehash-iterations" (r :iterations) 1)
    (check "selfcorrect-sourcehash-log"
           (tuple ;(map (fn [e] (e :status)) (r :correction-log)))
           ["corrected"])
    (check "selfcorrect-sourcehash-fixed"
           ((r :tag) :source-hash) (crypto/sha256 "(+ 1 2)")))
  # Uncorrectable errors fail with the exact message.
  (let [r (rp/process-tag "compilation"
                          {:tag-type "compilation" :language "clojure"}
                          test-opts)]
    (check "selfcorrect-missing-source-valid" (r :valid) false)
    (check "selfcorrect-missing-source-errors"
           (r :errors) ["source required"]))
  (let [r (rp/process-tag "bytecode"
                          {:tag-type "bytecode" :payload ""
                           :compiled-from "abc"}
                          test-opts)]
    (check "selfcorrect-empty-payload-valid" (r :valid) false)
    (check "selfcorrect-empty-payload-errors"
           (r :errors) ["payload must be non-empty"]))
  (let [r (rp/process-tag "policy-verdict"
                          {:tag-type "policy-verdict" :decision "EVIDENCE"
                           :rules-evaluated {:bytecode-safety "PASS"
                                             :memory-bounds "FAIL"}
                           :confidence 0.99}
                          test-opts)]
    (check "selfcorrect-evidence-fail-valid" (r :valid) false)
    (check "selfcorrect-evidence-fail-errors"
           (r :errors) ["EVIDENCE decision requires all rules to PASS"]))
  (let [r (rp/process-tag "execution"
                          {:tag-type "execution" :compile-duration-ns 0
                           :execution-duration-ns 1 :result 2
                           :result-hash "deadbeef"}
                          test-opts)]
    (check "selfcorrect-resulthash-valid" (r :valid) true)
    (check "selfcorrect-resulthash-fixed"
           ((r :tag) :result-hash) (crypto/sha256 "2")))
  (let [r (rp/process-tag "policy-verdict"
                          {:tag-type "policy-verdict" :decision "EVIDENCE"
                           :rules-evaluated {:bytecode-safety "PASS"}
                           :confidence 1.5}
                          test-opts)]
    (check "selfcorrect-confidence-clamped" (r :valid) true)
    (check "selfcorrect-confidence-value"
           ((r :tag) :confidence) 1))
  # Unknown tag types pass self-correction trivially.
  (let [r (rp/process-tag "mystery" {:tag-type "mystery"} test-opts)]
    (check "processtag-unknown-valid" (r :valid) true))
  # --- recordEmbedding (R1) ---
  (let [store (rp/make-store)
        e (rp/record-embedding store "bytecode" "compiled"
                               {:tag-type "bytecode"} nil test-opts)]
    (check "record-embedding-entry" (e :tag-type) "bytecode")
    (check "record-embedding-stage" (e :stage) "compiled")
    (check "record-embedding-constraints" (e :refinement-constraints-met) false)
    (check "record-embedding-attempts" (e :self-correction-attempts) 0)
    (check "record-embedding-store" (length (store :entries)) 1))
  # --- policy + grant phases (R2) ---
  (let [store (rp/make-store)
        bc {:tag-type "bytecode"
            :payload "➕ 🔢1 🔢2 ↩️"
            :artifact-hash (crypto/sha256 "➕ 🔢1 🔢2 ↩️")
            :compiled-from (crypto/sha256 "(+ 1 2)")}
        p2 (rp/phase-bytecode->policy bc store test-opts)]
    (check "policy-evidence" ((p2 :tag) :decision) "EVIDENCE")
    (check "policy-confidence" ((p2 :tag) :confidence) 0.99)
    (check "policy-rules"
           ((p2 :tag) :rules-evaluated)
           {:bytecode-safety "PASS" :memory-bounds "PASS"})
    (check "policy-valid" (p2 :valid) true)
    (let [p3 (rp/phase-policy->grant (p2 :tag) store test-opts)]
      (check "grant-to" ((p3 :tag) :granted-to) "agent:jit-executor")
      (check "grant-caps" ((p3 :tag) :capabilities) ["EXECUTE" "SEAL"])))
  (let [store (rp/make-store)
        bc {:tag-type "bytecode"
            :payload "HALT_SYSTEM 🔢1 ↩️"
            :artifact-hash (crypto/sha256 "HALT_SYSTEM 🔢1 ↩️")
            :compiled-from "x"}
        p2 (rp/phase-bytecode->policy bc store test-opts)]
    (check "policy-silence-halt" ((p2 :tag) :decision) "SILENCE")
    (check "policy-silence-confidence" ((p2 :tag) :confidence) 0.1)
    (check "policy-silence-rule"
           (((p2 :tag) :rules-evaluated) :bytecode-safety) "FAIL")
    (let [p3 (rp/phase-policy->grant (p2 :tag) store test-opts)]
      (check "grant-denied" (p3 :error)
             "capability denied: policy verdict is SILENCE")
      (check "grant-denied-tag" (p3 :tag) nil)))
  # --- execute phase + claimguard gate (R2, D8) ---
  (let [store (rp/make-store)
        bc {:tag-type "bytecode"
            :payload "🔢1 🔢2 ➕ ↩️"
            :artifact-hash (crypto/sha256 "🔢1 🔢2 ➕ ↩️")
            :compiled-from (crypto/sha256 "(+ 1 2)")}
        grant {:tag-type "capability-grant" :granted-to "agent:jit-executor"}
        p4 (rp/phase-execute bc grant store test-opts)]
    (check "execute-valid" (p4 :valid) true)
    (check "execute-result" ((p4 :tag) :result) 3)
    (check "execute-result-hash"
           ((p4 :tag) :result-hash) (crypto/sha256 "3"))
    (check "execute-duration" ((p4 :tag) :execution-duration-ns) 1)
    (check "execute-backend" ((p4 :tag) :backend) "soulvm-js"))
  (let [store (rp/make-store)
        bc {:tag-type "bytecode" :payload "🔢1 🔢2 ➕ ↩️"
            :artifact-hash "x" :compiled-from "x"}
        grant {:tag-type "capability-grant" :granted-to "agent:jit-executor"}
        bad-opts (merge test-opts
                        {:guard-claim (fn [_] {:verified false :reason "nope"})})
        p4 (rp/phase-execute bc grant store bad-opts)]
    (check "execute-guard-rejects" (p4 :error) "claimguard rejected: nope")
    (check "execute-guard-tag" (p4 :tag) nil))
  # --- seal phase (R2, D7) ---
  (let [store (rp/make-store)
        exec {:tag-type "execution"
              :result-hash (crypto/sha256 "2")
              :artifact-hash (crypto/sha256 "🔢1 🔢2 ➕ ↩️")}
        s1 (rp/phase-execution->seal exec store test-opts)
        s2 (rp/phase-execution->seal exec store test-opts)]
    (check "seal-valid" (s1 :valid) true)
    (check "seal-cid-prefix"
           (string/has-prefix? "blake3:" ((s1 :tag) :bifrost-cid)) true)
    (check "seal-prev-nil" ((s1 :tag) :previous-cid) nil)
    (check "seal-prev-chains"
           ((s2 :tag) :previous-cid) ((s1 :tag) :bifrost-cid))
    (check "seal-sig-prefix"
           (string/has-prefix? "ed25519:" ((s1 :tag) :signature)) true)
    (check "seal-sig-fake-value"
           ((s1 :tag) :signature)
           (string "ed25519:"
                   (crypto/sha256 (string ((s1 :tag) :bifrost-cid) ""))))
    (check "seal-pubkey" ((s1 :tag) :sealed-by-pubkey)
           "ed25519:sovereign-bridge-v1"))
  # --- full pipeline (R2) ---
  (let [r (rp/run-pipeline "(+ 1 2)" "clojure" test-opts)]
    (check "pipeline-no-error" (get r :error) nil)
    (check "pipeline-chain-length" (length (r :chain)) 5)
    (check "pipeline-chain-types"
           (tuple ;(map (fn [t] (t :tag-type)) (r :chain)))
           ["bytecode" "policy-verdict" "capability-grant"
            "execution" "bifrost-seal"])
    (check "pipeline-exec-result"
           ((get (r :chain) 3) :result) 2)
    (check "pipeline-receipt-valid" ((r :receipt) :signature-valid) true)
    (check "pipeline-receipt-chain-valid" ((r :receipt) :chain-valid) true)
    (check "pipeline-receipt-confidence" ((r :receipt) :neural-confidence) 0.97)
    (check "pipeline-receipt-phases" ((r :receipt) :phases-completed) 5)
    (check "pipeline-receipt-corrections" ((r :receipt) :self-correction-total) 0)
    (check "pipeline-receipt-tamper" ((r :receipt) :tampering-detected) false)
    (check "pipeline-receipt-cid"
           ((r :receipt) :bifrost-cid)
           ((get (r :chain) 4) :bifrost-cid))
    (check "pipeline-store-entries"
           (length ((r :neural-store) :entries)) 5)
    (check-contains "pipeline-md-title"
                    (r :markdown-artifact) "# Sovereign Execution Artifact")
    (check-contains "pipeline-md-compilation"
                    (r :markdown-artifact) "## `<compilation>`")
    (check-contains "pipeline-md-bytecode"
                    (r :markdown-artifact) "## `<bytecode>`")
    (check-contains "pipeline-md-receipt"
                    (r :markdown-artifact) "## `<verified-receipt>`")
    (check-contains "pipeline-md-xml"
                    (r :markdown-artifact) "<execution>"))
  # Policy rejection aborts the pipeline (bounds rule:
  # a payload over 65536 chars fails memory_bounds).
  (let [big-src (string "(+ " (string/repeat "1 " 20000) ")")
        r (rp/run-pipeline big-src "clojure" test-opts)]
    (check "pipeline-policy-rejects-error" (r :error) "policy rejected")
    (check "pipeline-policy-rejects-verdict"
           ((r :verdict) :decision) "SILENCE")
    (check "pipeline-policy-rejects-chain" (length (r :chain)) 2))
  # Claimguard rejection aborts at execute (chain of 3).
  (let [bad-opts (merge test-opts
                        {:guard-claim (fn [_] {:verified false :reason "nope"})})
        r (rp/run-pipeline "(+ 1 2)" "clojure" bad-opts)]
    (check "pipeline-guard-error" (r :error) "claimguard rejected: nope")
    (check "pipeline-guard-chain" (length (r :chain)) 3))
  # Default timestamps are ISO-shaped (D11).
  (let [r (rp/run-pipeline "(+ 1 2)")]
    (check "pipeline-default-now"
           (string/has-prefix? "20" ((get (r :chain) 0) :created-at)) true))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
