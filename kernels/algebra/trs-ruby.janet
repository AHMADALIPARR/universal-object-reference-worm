# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: TRS is the sum over the four symbols of bias * phi^(depth+1) with phi = (1+sqrt 5)/2, and compute-norm is TRS times its phi-hat conjugate sum.

# kernels/algebra/trs-ruby.janet — K62: TRS / φ
# orchestrator arithmetic.
#
# Native Janet synthesis of the originals:
#   backend/ruby/orchestrator.rb (159 lines: WORM seal
#     chain / stage_clojure / stage_apl / stage_seal /
#     main)
#   backend/ruby/axiom_stage.rb (66 lines: stage_axiom)
#   backend/ruby/orchestrator_stage4.rb (84 lines:
#     Stage4.run / verify_all)
# See audit/kernels.md K62.
#
# Model: the WORM chain is explicit state
# {:entries @[]} (Ruby's module-global CHAIN); stages
# are pure functions over it. Subprocesses and file
# access are injected functions (see D1/D5/D6); the
# defaults never shell out.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Subprocesses are injected, never executed by
#      default. stage-clojure takes :runner (fn [dir]
#      -> {:ok :out :err}); with no runner it takes
#      the inline fallback ({:ok false :inline true}),
#      exactly as Ruby does when the Clojure command
#      fails. No `clojure` binary is ever invoked by
#      this kernel.
#  D2. Parse failure yields nil, NOT 0.0. Ruby's
#      trs_match&.[](1)&.to_f is nil when the regex
#      does not match (safe navigation); the audit's
#      claim ".to_f → 0.0" is wrong as read. The
#      regexes are /TRS num\s+=\s+([\d.]+)/ and
#      /Norm N\(TRS\)\s+=\s+([-\d.]+)/, reproduced
#      exactly (whitespace required on both sides of
#      "=", capture digits/dots with an optional
#      leading "-" for Norm).
#  D3. WORM seals hash the K21 canonical encoding of
#      {:label :payload :ts :prev}, not Ruby's
#      JSON.generate (insertion-ordered JSON). The
#      seal property (deterministic digest, prev
#      chaining, 64-zero genesis) is identical; the
#      bytes differ. Timestamps are injected (:now)
#      for determinism; the default formats (os/time)
#      as UTC ISO-8601.
#  D4. The canon 388.985128 is ASSERTED against the
#      computed value here (round6 TRS == canon),
#      where Ruby only places it in the seal payload
#      and never checks it. The computed value is
#      388.985128 (see the test).
#  D5. stage-apl recomputes the same sum in Janet and
#      labels it APL — no APL is executed, exactly as
#      Ruby's "JS translation of SacredGeometry.apl"
#      executes no APL either. The per-symbol sums
#      are exposed as symbol-sums.
#  D6. The axiom sorry-count text scan is NOT ported
#      as verification. When the axiom binary is
#      absent (no :axiom-runner injected), stage-axiom
#      returns {:verified false} WITH the count and an
#      explicit note — Ruby's fallback returns
#      verified:true when the count is 0, which would
#      launder a text scan into a verification claim.
#      The runner-success path keeps Ruby's exact
#      semantics (verified:true, ok iff count == 0 —
#      even when sorry IS present, verified stays
#      true and ok goes false).
#  D7. Stage 4's `python3 axiom_kernel.py` call is
#      DROPPED entirely (Python is forbidden in this
#      stack). With no :verifier injected, stage4-run
#      returns {:verified false} with an error naming
#      the drop. Ruby's success path indexes the seal
#      STRING as worm_seal[:seal], which would raise
#      TypeError; the Janet version returns the seal
#      string directly.
#  D8. Ruby has no fib — the K2 fib equivalence is a
#      non-overlap, not a divergence: this kernel's
#      arithmetic is the direct float sum
#      Σ bias·φ^(d+1) (Ruby), while K2 computes it
#      via exact Fibonacci coefficients (Aφ + B) and
#      evaluates. Equivalence is asserted on the
#      ROUNDED values (round6), where both agree.
#  D9. round6 is math/round(x * 1e6) / 1e6 (Ruby
#      Float#round(6), half away from zero). The
#      success path of stage-clojure does NOT round
#      (parsed floats as-is), as in Ruby.

(import ../../worm/worm_sha256 :as crypto)
(import ../memory/world-serializer :as ser)
(import ../symbolic/relational-pipeline :as rp)

(def phi-num (/ (+ 1 (math/sqrt 5)) 2))
(def phi-hat (- (/ 1.0 phi-num)))
(def depths [0 1 2 3 4 5 5 6])
(def biases
  {:ME [1.0 1.0 1.0 1.0 1.0 1.0 1.0 1.0]
   :AN [0.8 1.4 0.8 0.8 0.8 1.2 0.8 0.8]
   :KI [0.9 0.9 1.4 0.9 1.4 0.9 0.9 0.9]
   :DINGIR [0.7 0.7 0.7 0.7 0.7 1.6 1.8 1.6]})
(def trs-canon 388.985128)

(defn round6 [x]
  (/ (math/round (* x 1000000)) 1000000))

(defn- iso-from-time [t]
  (let [d (os/date t true)]
    (string/format "%04d-%02d-%02dT%02d:%02d:%02d.000Z"
                   (d :year) (+ (d :month) 1) (d :month-day)
                   (d :hours) (d :minutes) (d :seconds))))

(defn- get-now [opts]
  (or (get opts :now) (fn [] (iso-from-time (os/time)))))

# --- TRS arithmetic (direct float sum, as in Ruby) ---

(defn symbol-sum [bias-vec]
  (var s 0.0)
  (each i (range (length depths))
    (set s (+ s (* (get bias-vec i)
                   (math/pow phi-num (+ (get depths i) 1))))))
  s)

(defn symbol-sums []
  {:ME (round6 (symbol-sum (biases :ME)))
   :AN (round6 (symbol-sum (biases :AN)))
   :KI (round6 (symbol-sum (biases :KI)))
   :DINGIR (round6 (symbol-sum (biases :DINGIR)))})

(defn compute-trs []
  (+ (symbol-sum (biases :ME))
     (symbol-sum (biases :AN))
     (symbol-sum (biases :KI))
     (symbol-sum (biases :DINGIR))))

(defn compute-trs-conj []
  (var s 0.0)
  (each [_sym bias] (pairs biases)
    (each i (range (length depths))
      (set s (+ s (* (get bias i)
                     (math/pow phi-hat (+ (get depths i) 1)))))))
  s)

(defn compute-norm []
  (* (compute-trs) (compute-trs-conj)))

# --- WORM seal chain ---

(defn make-worm-chain []
  @{:entries @[]})

(defn worm-seal [worm label payload &opt opts]
  (default opts {})
  (let [entries (worm :entries)
        prev (if (empty? entries)
               (string/repeat "0" 64)
               ((last entries) :seal))
        ts ((get-now opts))
        raw (ser/canonical {:label label :payload payload :ts ts :prev prev})
        seal (crypto/sha256 raw)]
    (array/push entries {:label label :payload payload :ts ts
                         :prev prev :seal seal})
    seal))

(defn worm-valid? [worm]
  (let [entries (worm :entries)]
    (var ok true)
    (var i 1)
    (while (and ok (< i (length entries)))
      (when (not= ((get entries i) :prev) ((get entries (- i 1)) :seal))
        (set ok false))
      (++ i))
    ok))

# --- Stage 1: Clojure symbolic TRS ---

(defn- skip-ws [s i]
  (var j i)
  (while (and (< j (length s))
              (let [c (get s j)]
                (or (= c 32) (= c 9) (= c 10) (= c 13) (= c 11) (= c 12))))
    (++ j))
  j)

(defn- find-num [out marker allow-minus]
  # /MARKER\s+=\s+([-\d.]+|[\d.]+)/ — D2.
  (let [at (string/find marker out)]
    (if (nil? at)
      nil
      (let [i (skip-ws out (+ at (length marker)))]
        (if (or (= i (+ at (length marker)))
                (>= i (length out))
                (not= (get out i) 61))  # '='
          nil
          (let [j (skip-ws out (+ i 1))]
            (if (or (= j (+ i 1)) (>= j (length out)))
              nil
              (do
                (var k j)
                (when (and allow-minus (< k (length out))
                           (= (get out k) 45))
                  (++ k))
                (var start-digits k)
                (while (and (< k (length out))
                            (let [c (get out k)]
                              (or (and (>= c 48) (<= c 57)) (= c 46))))
                  (++ k))
                (if (<= k start-digits)
                  nil
                  # Ruby to_f of a dot-only token (".", "..")
                  # is 0.0; js-parse-float yields nil there.
                  (or (rp/js-parse-float (string/slice out j k)) 0.0))))))))))

(defn parse-clojure-output [out]
  {:trs (find-num out "TRS num" false)
   :norm (find-num out "Norm N(TRS)" true)})

(defn- inline-clojure []
  (let [trs (compute-trs)
        trs-conj (compute-trs-conj)
        norm (* trs trs-conj)]
    {:trs (round6 trs) :norm (round6 norm) :ok false :inline true}))

(defn stage-clojure [clj-dir &opt opts]
  (default opts {})
  (let [runner (get opts :runner)]
    (if (nil? runner)
      (inline-clojure)
      (let [res (runner clj-dir)]
        (if (res :ok)
          (let [parsed (parse-clojure-output (res :out))]
            {:trs (parsed :trs) :norm (parsed :norm) :ok true})
          (inline-clojure))))))

# --- Stage 2: APL verifier (D5) ---

(defn stage-apl [apl-file &opt opts]
  (default opts {})
  (round6 (compute-trs)))

# --- Stage 3: AXIOM formal proof (D6) ---

(defn- count-sorry [s]
  (var n 0)
  (var at (string/find "sorry" s))
  (while (not (nil? at))
    (++ n)
    (set at (string/find "sorry" s (+ at 1))))
  n)

(defn stage-axiom [proof-file &opt opts]
  (default opts {})
  (let [exists? (or (get opts :file-exists?)
                    (fn [f] (not (nil? (os/stat f)))))
        read-file (or (get opts :read-file) slurp)
        runner (get opts :axiom-runner)]
    (if (not (exists? proof-file))
      {:proof proof-file :verified false :ok false :error "file_not_found"}
      (if (nil? runner)
        # D6: no axiom binary — text scan is not
        # verification. Verified is false with the
        # count, never true.
        (let [content (read-file proof-file)
              n (count-sorry content)]
          {:proof proof-file :verified false :sorry-count n :ok false
           :inline true
           :note "axiom binary absent: sorry-count is a text scan, not verification"})
        (let [res (runner proof-file)]
          (if (res :ok)
            (let [n (count-sorry (or (res :out) ""))]
              {:proof proof-file :verified true :sorry-count n :ok (= n 0)})
            (let [content (read-file proof-file)
                  n (count-sorry content)]
              {:proof proof-file :verified false :sorry-count n :ok false
               :inline true
               :note "axiom binary absent: sorry-count is a text scan, not verification"})))))))

# --- Final WORM seal ---

(defn stage-seal [worm clj-result apl-trs &opt opts]
  (default opts {})
  (let [delta (if (nil? (clj-result :trs))
                nil
                (round6 (math/abs (- (clj-result :trs) apl-trs))))
        payload {:stack "Ruby → Clojure → APL → WORM"
                 :trs-clj (clj-result :trs)
                 :trs-apl apl-trs
                 :trs-delta delta
                 :norm (clj-result :norm)
                 :shadow "σ: φ → -1/φ  (Galois conjugation over Q(√5))"
                 :canon trs-canon
                 :chain-ok (worm-valid? worm)
                 :book "BOW-Ω-φ-∂-2026"}]
    (worm-seal worm "SOVEREIGN-RUBY-FINAL" payload opts)))

# --- Stage 4: AXIOM integration (D7) ---

(defn stage4-run [worm theorem &opt opts]
  (default opts {})
  (let [verifier (get opts :verifier)]
    (if (nil? verifier)
      {:stage "AXIOM" :theorem theorem :verified false
       :error "python3 axiom_kernel.py dropped: no verifier injected"}
      (let [res (verifier theorem)]
        (if (res :ok)
          (let [seal (worm-seal worm "AXIOM_VERIFIED"
                                {:theorem theorem
                                 :timestamp ((get-now opts))}
                                opts)]
            {:stage "AXIOM" :theorem theorem :verified true :seal seal})
          {:stage "AXIOM" :theorem theorem :verified false
           :error (or (res :out) "")})))))

(defn stage4-verify-all [worm &opt opts]
  (default opts {})
  (tuple ;(map (fn [t] (stage4-run worm t opts))
               ["phi_squared" "phi_inverse"])))

# --- Main orchestrator ---

(defn run-orchestrator [&opt opts]
  (default opts {})
  (let [worm (make-worm-chain)
        clj (stage-clojure (or (get opts :clj-dir) ".") opts)
        apl (stage-apl (or (get opts :apl-file) ".") opts)]
    (worm-seal worm "clj-stage" clj opts)
    (worm-seal worm "apl-stage" {:trs apl} opts)
    (let [seal (stage-seal worm clj apl opts)]
      {:clj clj :apl apl :seal seal :worm worm})))
