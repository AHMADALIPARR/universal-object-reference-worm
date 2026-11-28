# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/algebra/test-trs-ruby.janet — reference
# equivalence tests for K62 (TRS / φ orchestrator).
#
# References:
#  R1 — backend/ruby/orchestrator.rb: WORM seal chain /
#       stage_clojure (inline fallback) / stage_apl /
#       stage_seal / main.
#  R2 — backend/ruby/axiom_stage.rb: stage_axiom
#       (file_not_found / axiom verify / sorry text
#       scan fallback).
#  R3 — backend/ruby/orchestrator_stage4.rb:
#       Stage4.run / verify_all (python3 call DROPPED).
#  R4 — janet/resonance.janet (K2): φ-power / TRS
#       equivalence on shared vectors (fib, phi-power,
#       TRS value 388.985128).
#
# Run: janet test-trs-ruby.janet (from kernels/algebra/).

(import ./trs-ruby :as trs)
(import ../../janet/resonance :as k2)
(import ../../worm/worm_sha256 :as crypto)
(import ../memory/world-serializer :as ser)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want]
  # Exact double equality after round6.
  (check name got want))

(def fixed-now (fn [] "2026-11-27T00:00:00.000Z"))
(def test-opts {:now fixed-now})

(defn main [& args]
  # --- constants (R1/R4) ---
  (check "phi" trs/phi-num k2/phi-num)
  (check "phi-hat" trs/phi-hat k2/phi-hat)
  (check "depths" trs/depths k2/depths)
  (check "biases" trs/biases k2/biases)
  (check "canon" trs/trs-canon 388.985128)
  (check "canon-k2" k2/trs-canon-literal 388.985128)
  # --- TRS arithmetic (R1) ---
  # The computed TRS is ASSERTED against the canon
  # here (D4) — Ruby never checks it.
  (check-close "trs-computed" (trs/round6 (trs/compute-trs)) 388.985128)
  (check-close "trs-equals-canon"
               (trs/round6 (trs/compute-trs)) trs/trs-canon)
  (check-close "symbol-sum-me"
               (trs/round6 (trs/symbol-sum (trs/biases :ME)))
               (trs/round6 (k2/evaluate (k2/symbol-sum-exact (k2/biases :ME)))))
  (check-close "symbol-sum-an"
               (trs/round6 (trs/symbol-sum (trs/biases :AN)))
               (trs/round6 (k2/evaluate (k2/symbol-sum-exact (k2/biases :AN)))))
  (check-close "symbol-sum-ki"
               (trs/round6 (trs/symbol-sum (trs/biases :KI)))
               (trs/round6 (k2/evaluate (k2/symbol-sum-exact (k2/biases :KI)))))
  (check-close "symbol-sum-dingir"
               (trs/round6 (trs/symbol-sum (trs/biases :DINGIR)))
               (trs/round6 (k2/evaluate (k2/symbol-sum-exact (k2/biases :DINGIR)))))
  (check "symbol-sums-map" (trs/symbol-sums)
         {:ME (trs/round6 (trs/symbol-sum (trs/biases :ME)))
          :AN (trs/round6 (trs/symbol-sum (trs/biases :AN)))
          :KI (trs/round6 (trs/symbol-sum (trs/biases :KI)))
          :DINGIR (trs/round6 (trs/symbol-sum (trs/biases :DINGIR)))})
  (check-close "trs-conj-k2"
               (trs/round6 (trs/compute-trs-conj))
               (trs/round6 (k2/galois-conjugate (k2/trs-exact))))
  (check-close "norm-k2"
               (trs/round6 (trs/compute-norm))
               (trs/round6 (k2/trs-norm (k2/trs-exact))))
  (check-close "trs-k2"
               (trs/round6 (trs/compute-trs))
               (trs/round6 (k2/evaluate (k2/trs-exact))))
  # K2's exact-coefficient path agrees with Ruby's
  # direct float sum after rounding (D8).
  (check "round6" (trs/round6 1.23456789) 1.234568)
  (check "round6-neg" (trs/round6 -1.23456789) -1.234568)
  # --- parse-clojure-output (R1, D2) ---
  (check "parse-ok"
         (trs/parse-clojure-output
           "  TRS num    = 388.985128\n  Norm N(TRS)  = -12.345678\n")
         {:trs 388.985128 :norm -12.345678})
  (check "parse-no-match"
         (trs/parse-clojure-output "nothing here") {:trs nil :norm nil})
  (check "parse-trs-only"
         (trs/parse-clojure-output "TRS num = 42\n") {:trs 42 :norm nil})
  (check "parse-norm-negative"
         (trs/parse-clojure-output "Norm N(TRS) = -0.5") {:trs nil :norm -0.5})
  (check "parse-no-space-after-eq"
         (trs/parse-clojure-output "TRS num =42") {:trs nil :norm nil})
  (check "parse-extra-dots"
         (trs/parse-clojure-output "TRS num = 1.2.3") {:trs 1.2 :norm nil})
  (check "parse-dot-only"
         (trs/parse-clojure-output "TRS num = .") {:trs 0.0 :norm nil})
  # --- stage-clojure (R1, D1) ---
  (let [r (trs/stage-clojure "." test-opts)]
    (check "stage-clojure-default-inline" (r :inline) true)
    (check "stage-clojure-default-ok" (r :ok) false)
    (check-close "stage-clojure-default-trs" (r :trs) 388.985128)
    (check-close "stage-clojure-default-norm"
                 (r :norm) (trs/round6 (trs/compute-norm))))
  (let [r (trs/stage-clojure "."
                             (merge test-opts
                                    {:runner (fn [_dir]
                                               {:ok true
                                                :out "TRS num = 388.985128\nNorm N(TRS) = -7.5\n"
                                                :err ""}) }))]
    (check "stage-clojure-runner-ok" (r :ok) true)
    (check "stage-clojure-runner-trs" (r :trs) 388.985128)
    (check "stage-clojure-runner-norm" (r :norm) -7.5)
    (check "stage-clojure-runner-no-inline" (get r :inline) nil))
  (let [r (trs/stage-clojure "."
                             (merge test-opts
                                    {:runner (fn [_dir]
                                               {:ok true
                                                :out "garbage, no numbers\n"
                                                :err ""}) }))]
    # D2: parse failure yields nil, NOT 0.0.
    (check "stage-clojure-runner-unparsed" (r :trs) nil)
    (check "stage-clojure-runner-unparsed-norm" (r :norm) nil)
    (check "stage-clojure-runner-unparsed-ok" (r :ok) true))
  (let [r (trs/stage-clojure "."
                             (merge test-opts
                                    {:runner (fn [_dir] {:ok false :out "" :err "x"}) }))]
    (check "stage-clojure-runner-fails-inline" (r :inline) true)
    (check-close "stage-clojure-runner-fails-trs" (r :trs) 388.985128))
  # --- stage-apl (R1, D5) ---
  (check-close "stage-apl" (trs/stage-apl "dummy.apl" test-opts) 388.985128)
  (check "stage-apl-agrees-clojure"
         (trs/stage-apl "x" test-opts)
         ((trs/stage-clojure "." test-opts) :trs))
  # --- WORM chain (R1, D3) ---
  (let [worm (trs/make-worm-chain)
        s1 (trs/worm-seal worm "clj-stage" {:trs 388.985128} test-opts)
        s2 (trs/worm-seal worm "apl-stage" {:trs 388.985128} test-opts)]
    (check "worm-seal-length" (length s1) 64)
    (check "worm-seal-value"
           s1 (crypto/sha256 (ser/canonical {:label "clj-stage"
                                             :payload {:trs 388.985128}
                                             :ts "2026-11-27T00:00:00.000Z"
                                             :prev (string/repeat "0" 64)})))
    (check "worm-genesis-prev"
           ((get (worm :entries) 0) :prev) (string/repeat "0" 64))
    (check "worm-chain-prev" ((get (worm :entries) 1) :prev) s1)
    (check "worm-valid" (trs/worm-valid? worm) true)
    (check "worm-chain-length" (length (worm :entries)) 2)
    (check "worm-distinct-seals" (= s1 s2) false))
  (let [worm (trs/make-worm-chain)]
    (check "worm-empty-valid" (trs/worm-valid? worm) true)
    (trs/worm-seal worm "a" {:x 1} test-opts)
    (trs/worm-seal worm "b" {:x 2} test-opts)
    # Tamper: break the chain link (replace the entry).
    (put (worm :entries) 1
         (struct ;(kvs (get (worm :entries) 1)) :prev "tampered"))
    (check "worm-tamper-detected" (trs/worm-valid? worm) false))
  # --- stage-seal (R1) ---
  (let [worm (trs/make-worm-chain)
        clj (trs/stage-clojure "." test-opts)
        apl (trs/stage-apl "x" test-opts)
        seal (trs/stage-seal worm clj apl test-opts)
        entry (last (worm :entries))]
    (check "stage-seal-length" (length seal) 64)
    (check "stage-seal-label" (entry :label) "SOVEREIGN-RUBY-FINAL")
    (check "stage-seal-delta" ((entry :payload) :trs-delta) 0)
    (check "stage-seal-canon" ((entry :payload) :canon) 388.985128)
    (check "stage-seal-chain-ok" ((entry :payload) :chain-ok) true)
    (check "stage-seal-book" ((entry :payload) :book) "BOW-Ω-φ-∂-2026")
    (check "stage-seal-stack"
           ((entry :payload) :stack) "Ruby → Clojure → APL → WORM")
    (check "stage-seal-shadow"
           ((entry :payload) :shadow)
           "σ: φ → -1/φ  (Galois conjugation over Q(√5))")
    (check "stage-seal-trs-clj" ((entry :payload) :trs-clj) 388.985128)
    (check "stage-seal-trs-apl" ((entry :payload) :trs-apl) 388.985128)
    (check "stage-seal-norm"
           ((entry :payload) :norm) (trs/round6 (trs/compute-norm))))
  (let [worm (trs/make-worm-chain)
        seal (trs/stage-seal worm {:trs nil :norm nil} 388.985128 test-opts)
        entry (last (worm :entries))]
    (check "stage-seal-nil-delta" ((entry :payload) :trs-delta) nil))
  # --- stage-axiom (R2, D6) ---
  (check "stage-axiom-missing"
         (trs/stage-axiom "/nonexistent/trs_proof.axiom" test-opts)
         {:proof "/nonexistent/trs_proof.axiom" :verified false
          :ok false :error "file_not_found"})
  (let [opts (merge test-opts
                    {:file-exists? (fn [_] true)
                     :read-file (fn [_] "theorem t : True := by trivial\n")})]
    (check "stage-axiom-no-binary"
           (trs/stage-axiom "trs_proof.axiom" opts)
           {:proof "trs_proof.axiom" :verified false :sorry-count 0 :ok false
            :inline true
            :note "axiom binary absent: sorry-count is a text scan, not verification"}))
  (let [opts (merge test-opts
                    {:file-exists? (fn [_] true)
                     :read-file (fn [_] "sorry sorry\n")
                     :axiom-runner (fn [_] {:ok false :out ""})})]
    (check "stage-axiom-runner-fails-counts"
           (trs/stage-axiom "trs_proof.axiom" opts)
           {:proof "trs_proof.axiom" :verified false :sorry-count 2 :ok false
            :inline true
            :note "axiom binary absent: sorry-count is a text scan, not verification"}))
  (let [opts (merge test-opts
                    {:file-exists? (fn [_] true)
                     :read-file (fn [_] "clean\n")
                     :axiom-runner (fn [_] {:ok true :out "verified\n"})})]
    (check "stage-axiom-runner-ok"
           (trs/stage-axiom "trs_proof.axiom" opts)
           {:proof "trs_proof.axiom" :verified true :sorry-count 0 :ok true}))
  (let [opts (merge test-opts
                    {:file-exists? (fn [_] true)
                     :read-file (fn [_] "clean\n")
                     :axiom-runner (fn [_] {:ok true :out "sorry in output\n"})})]
    # Ruby's success path: verified stays true even
    # with sorry present; ok goes false.
    (check "stage-axiom-runner-sorry"
           (trs/stage-axiom "trs_proof.axiom" opts)
           {:proof "trs_proof.axiom" :verified true :sorry-count 1 :ok false}))
  # --- stage4 (R3, D7) ---
  (let [worm (trs/make-worm-chain)
        r (trs/stage4-run worm "phi_squared" test-opts)]
    (check "stage4-no-verifier" (r :verified) false)
    (check "stage4-no-verifier-error" (r :error)
           "python3 axiom_kernel.py dropped: no verifier injected")
    (check "stage4-no-verifier-stage" (r :stage) "AXIOM")
    (check "stage4-no-verifier-no-seal" (trs/worm-valid? worm) true)
    (check "stage4-no-verifier-chain-empty" (length (worm :entries)) 0))
  (let [worm (trs/make-worm-chain)
        opts (merge test-opts
                    {:verifier (fn [_t] {:ok true :out "verified"})})
        r (trs/stage4-run worm "phi_squared" opts)]
    (check "stage4-verifier-ok" (r :verified) true)
    (check "stage4-verifier-seal-string" (string? (r :seal)) true)
    (check "stage4-verifier-seal-length" (length (r :seal)) 64)
    (check "stage4-verifier-chain" (length (worm :entries)) 1)
    (check "stage4-verifier-label"
           ((get (worm :entries) 0) :label) "AXIOM_VERIFIED"))
  (let [worm (trs/make-worm-chain)
        opts (merge test-opts
                    {:verifier (fn [_t] {:ok false :out "boom"})})
        r (trs/stage4-run worm "phi_inverse" opts)]
    (check "stage4-verifier-fails" (r :verified) false)
    (check "stage4-verifier-fails-error" (r :error) "boom"))
  (let [worm (trs/make-worm-chain)
        results (trs/stage4-verify-all worm test-opts)]
    (check "verify-all-length" (length results) 2)
    (check "verify-all-theorems"
           (tuple ;(map (fn [r] (r :theorem)) results))
           ["phi_squared" "phi_inverse"])
    (check "verify-all-none-verified"
           (tuple ;(map (fn [r] (r :verified)) results)) [false false]))
  # --- run-orchestrator (R1 main) ---
  (let [r (trs/run-orchestrator test-opts)]
    (check-close "orchestrator-trs" ((r :clj) :trs) 388.985128)
    (check-close "orchestrator-apl" (r :apl) 388.985128)
    (check "orchestrator-seal-length" (length (r :seal)) 64)
    (check "orchestrator-chain-length" (length ((r :worm) :entries)) 3)
    (check "orchestrator-labels"
           (tuple ;(map (fn [e] (e :label)) ((r :worm) :entries)))
           ["clj-stage" "apl-stage" "SOVEREIGN-RUBY-FINAL"])
    (check "orchestrator-valid" (trs/worm-valid? (r :worm)) true))
  # --- K2 fib non-overlap (D8) ---
  # Ruby has no fib; K2's fib is out of scope here.
  # Recorded, not tested as equivalence: the shared
  # surface is phi / depths / biases / TRS / norm.
  (check "k2-fib-reference" (k2/fib 10) (int/s64 55))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
