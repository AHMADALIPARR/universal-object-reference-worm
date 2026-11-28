# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Test for K122 onnx-bridge: tokenize -> mean-pool ->
# cosine search, composing K7/K8/K9. The full pipeline
# runs end-to-end against a stub ONNX runtime (fixed
# token embeddings); the fallback path is checked against
# values measured from the original under node.

(import ./onnx-bridge :as k122)
(import ../../janet/embedding :as emb)
(import ../../janet/onnx-embedding :as onnx)
(import ../../janet/qdrant-search :as qdr)
(import ../../janet/sha256-digest :as digest)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got: " (string/format "%j" got)
               " want: " (string/format "%j" want)))))

(defn check-close [name got want tol]
  (if (and (number? got) (number? want)
           (<= (math/abs (- got want)) tol))
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got: " got " want: " want
               " tol: " tol))))

(defn check-vec-close [name got want tol]
  (if (and (= (length got) (length want))
           (all (fn [[g w]] (<= (math/abs (- g w)) tol))
                (map (fn [i] [(get got i) (get want i)])
                     (range (length want)))))
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got len " (length got)
               " want len " (length want)))))

(defn check-true [name v]
  (if v
    (++ passed)
    (do (++ failed) (print "FAIL " name " got false/nil"))))

(defn check-err [name f want-substr]
  (let [res (try (do (f) nil) ([e] (string e)))]
    (if (and (string? res)
             (not (nil? (string/find want-substr res))))
      (++ passed)
      (do (++ failed)
          (print "FAIL " name " got: " (string/format "%j" res)
                 " want error containing: " want-substr)))))

# --- Part 1: tokenization -----------------------------------------------------------

(check "tokenize-socrates"
  (tuple ;(array/slice (k122/tokenize "Socrates is mortal") 0 5))
  [101 17821 2003 19629 102])
(check "tokenize-length" (length (k122/tokenize "Socrates is mortal")) 128)
(check "tokenize-pad"
  (tuple ;(array/slice (k122/tokenize "Socrates is mortal") 5 8)) [0 0 0])
(check "tokenize-empty"
  (tuple ;(array/slice (k122/tokenize "") 0 4)) [101 102 0 0])
(check "tokenize-unknown"
  (tuple ;(array/slice (k122/tokenize "hello") 0 4)) [101 100 102 0])
(check "tokenize-case"
  (tuple ;(array/slice (k122/tokenize "THE") 0 3)) [101 1996 102])
(check "tokenize-word-digits"
  (tuple ;(array/slice (k122/tokenize "abc123") 0 3)) [101 100 102])
(let [long (string/join (array/new-filled 200 "human") " ")
      toks (k122/tokenize long)]
  (check "tokenize-long-length" (length toks) 128)
  # The 128-token cut drops the [SEP]: the last token is
  # a word id, not 102.
  (check "tokenize-long-truncates-sep" (last toks) 2038))
(check "attention-mask"
  (k122/attention-mask (k122/tokenize "hi"))
  (tuple ;(array/new-filled 128 1)))
(check "token-type-ids"
  (k122/token-type-ids (k122/tokenize "hi"))
  (tuple ;(array/new-filled 128 0)))
(check "vocabulary-size" (length k122/vocabulary) 18)

# --- Part 2: hashCode + fallback (values measured from the original) ----------------

(check "hash-empty" (k122/hash-code "") 0)
(check "hash-hello" (k122/hash-code "hello") 99162322)
(check "hash-unknownword" (k122/hash-code "unknownword") 1620721236)
(check "hash-hello-world" (k122/hash-code "Hello World") 862545276)
(check "hash-human" (k122/hash-code "human") 99639597)
(check-vec-close "fallback-human-precomputed"
  (k122/fallback-embedding "human")
  [0.12 0.34 -0.15 0.22 0.09 -0.18 0.31 0.07 -0.12 0.19]
  1e-6)
(check "fallback-human-length"
  (length (k122/fallback-embedding "human")) 10)
(check-vec-close "fallback-human-first-word"
  (k122/fallback-embedding "HUMAN mortal")
  [0.12 0.34 -0.15 0.22 0.09 -0.18 0.31 0.07 -0.12 0.19]
  1e-6)
(check-vec-close "fallback-human-tab-split"
  (k122/fallback-embedding "human\tmortal")
  [0.12 0.34 -0.15 0.22 0.09 -0.18 0.31 0.07 -0.12 0.19]
  1e-6)
(let [v (k122/fallback-embedding "unknownword")]
  (check "fallback-lcg-length" (length v) 384)
  # First five values measured from the original (node).
  (check-vec-close "fallback-lcg-first5"
    (array/slice v 0 5)
    [0.05370338633656502 -0.01876061037182808
     0.005902613513171673 0.005703299771994352
     -0.009876501746475697]
    1e-6)
  (check-close "fallback-lcg-norm" (emb/l2-norm v) 1.0 1e-9))
(let [v (k122/fallback-embedding "")]
  (check-vec-close "fallback-empty-first3"
    (array/slice v 0 3)
    [-0.03333917632699013 0.07702465355396271
     0.05366431549191475]
    1e-6))
(let [v (k122/fallback-embedding "Hello World")]
  (check-vec-close "fallback-hello-world-first3"
    (array/slice v 0 3)
    [0.0992712676525116 -0.0038636198733001947
     -0.02611096203327179]
    1e-6))

# --- Part 3: stub ONNX runtime + model path ------------------------------------------

# The stub: token t at any position embeds as the
# 384-dim vector [(t + j) / 1000 for j in 0..383].
# Mean-pooling over the sequence gives
# (mean-token-id + j) / 1000 per component.
(defn stub-session [tokens]
  (map (fn [t]
         (tuple ;(map (fn [j] (/ (+ t j) 1000.0)) (range 384))))
       tokens))

(defn mean-token-id [text]
  (/ (reduce + 0 (k122/tokenize text)) 128))

(defn expected-model-vec [text]
  # Independent computation of the mean-pooled +
  # normalized vector for the stub.
  (let [m (mean-token-id text)
        pooled (map (fn [j] (/ (+ m j) 1000.0)) (range 384))]
    (emb/l2-normalize pooled)))

(let [bridge (k122/make-bridge stub-session)
      r (k122/generate-embedding bridge "human")]
  (check "model-provider" (r :provider) :model)
  (check "model-length" (length (r :vector)) 384)
  (check-vec-close "model-vector"
    (r :vector) (expected-model-vec "human") 1e-9)
  (check-close "model-norm" (emb/l2-norm (r :vector)) 1.0 1e-9)
  # D1: the original's misnomer would take the first
  # token's values ([CLS] = 101) instead of the mean
  # (17.5) — the real mean-pool differs.
  (check-true "model-not-first-token"
    (> (math/abs (- ((r :vector) 0)
                    (/ (/ 101 1000.0)
                       (emb/l2-norm
                         (map (fn [j] (/ (+ 101 j) 1000.0))
                              (range 384))))))
       1e-6)))
(let [bridge (k122/make-bridge stub-session)]
  (check-true "model-human-vs-knowledge-differ"
    (not= ((k122/generate-embedding bridge "human") :vector)
          ((k122/generate-embedding bridge "knowledge") :vector)))
  (check "bridge-ready" (k122/bridge-ready? bridge) true)
  (check "bridge-status" (k122/get-status bridge)
    {:onnx-ready true :model-ready true :provider "wasm"}))
(let [bridge (k122/make-bridge nil)]
  (check "bridge-not-ready" (k122/bridge-ready? bridge) false)
  (check "bridge-fallback-status" (k122/get-status bridge)
    {:onnx-ready false :model-ready false :provider "fallback"})
  (check "bridge-no-session-falls-back"
    ((k122/generate-embedding bridge "human") :provider) :fallback)
  (check-vec-close "bridge-no-session-human"
    ((k122/generate-embedding bridge "human") :vector)
    [0.12 0.34 -0.15 0.22 0.09 -0.18 0.31 0.07 -0.12 0.19]
    1e-6))
(let [bridge (k122/make-bridge (fn [_] (error "boom")))]
  (check "bridge-session-error-falls-back"
    ((k122/generate-embedding bridge "human") :provider) :fallback))
(let [bridge (k122/make-bridge (fn [_] []))]
  # D5: an empty hidden state errors in K8 and falls back.
  (check "bridge-empty-hidden-falls-back"
    ((k122/generate-embedding bridge "human") :provider) :fallback))
(let [bridge (k122/make-bridge
               (fn [tokens]
                 (map (fn [_] (tuple ;(array/new-filled 100 0.5)))
                      tokens)))]
  # A 100-dim hidden state mismatches the 384 contract.
  (check "bridge-dim-mismatch-falls-back"
    ((k122/generate-embedding bridge "human") :provider) :fallback))

# --- Part 4: load-model ---------------------------------------------------------------

(let [model-bytes "fake-model-bytes"
      expected (digest/sha256 model-bytes)
      seen @[]
      bridge (k122/load-model
               (fn [_] model-bytes)
               "model.onnx" expected
               (fn [bytes]
                 (array/push seen bytes)
                 stub-session))]
  (check "load-model-session-got-bytes" (first seen) model-bytes)
  (check "load-model-ready" (k122/bridge-ready? bridge) true)
  (check "load-model-embeds"
    ((k122/generate-embedding bridge "human") :provider) :model))
(check-err "load-model-bad-hash"
  (fn [] (k122/load-model (fn [_] "fake-model-bytes")
                          "model.onnx" "deadbeef"
                          (fn [_] stub-session)))
  "Model SHA-256 mismatch")

# --- Part 5: semantic search ------------------------------------------------------------

(let [bridge (k122/make-bridge stub-session)
      results (k122/semantic-search
                bridge "human" ["mortal" "knowledge" "socrates"])]
  # Mean token ids: human 17.5, knowledge 30.6,
  # socrates 140.8, mortal 154.9 — the ranking follows
  # closeness to the query.
  (check "search-model-order"
    (tuple ;(map (fn [r] (r :text)) results))
    ["knowledge" "socrates" "mortal"])
  (check-true "search-model-sims-in-range"
    (all (fn [r] (and (> (r :similarity) 0.3)
                      (<= (r :similarity) 1.0)))
         results)))
(let [bridge (k122/make-bridge stub-session)
      results (k122/semantic-search bridge "human" ["human"])]
  (check "search-self-similarity" (length results) 1)
  (check-close "search-self-is-one"
    ((first results) :similarity) 1.0 1e-9))
(let [bridge (k122/make-bridge nil)
      results (k122/semantic-search
                bridge "human"
                ["mortal" "knowledge" "truth" "belief" "logic"
                 "socrates"])
      # Independent ranking from the PRECOMPUTED vectors
      # (a local cosine, not K9's).
      q (get k122/precomputed "human")
      local-cosine
      (fn [a b]
        (let [dot (reduce + 0.0 (map * a b))
              na (math/sqrt (reduce + 0.0 (map (fn [x] (* x x)) a)))
              nb (math/sqrt (reduce + 0.0 (map (fn [x] (* x x)) b)))]
          (/ dot (* na nb))))
      expected (map (fn [w] w)
                    (sorted ["mortal" "knowledge" "truth" "belief"
                             "logic" "socrates"]
                            (fn [a b]
                              (> (local-cosine
                                   q (get k122/precomputed a))
                                 (local-cosine
                                   q (get k122/precomputed b))))))]
  (check "search-fallback-order"
    (tuple ;(map (fn [r] (r :text)) results))
    (tuple ;expected))
  (check-true "search-fallback-sims-above-threshold"
    (all (fn [r] (> (r :similarity) 0.3)) results)))
(let [bridge (k122/make-bridge stub-session)]
  (check "search-threshold-one-is-empty"
    (k122/semantic-search bridge "human" ["mortal"] 1.0) []))
(let [bridge (k122/make-bridge stub-session)]
  # D8: a non-string candidate throws inside embedding and
  # the search returns every candidate at 0.5.
  (check "search-error-all-half"
    (k122/semantic-search bridge "human" [123])
    [{:text 123 :similarity 0.5}]))

# --- Part 6: mixed-dimension cosine (D7) ----------------------------------------------

(let [bridge (k122/make-bridge stub-session)
      model-vec ((k122/generate-embedding bridge "human") :vector)
      pre (get k122/precomputed "human")
      k9-value (qdr/cosine-similarity pre model-vec)
      # The original's min-length formula: dot and norms
      # over the first 10 components only.
      min-dot (reduce + 0.0 (map * (array/slice pre 0 10)
                                 (array/slice model-vec 0 10)))
      min-na (math/sqrt
               (reduce + 0.0
                       (map (fn [x] (* x x))
                            (array/slice pre 0 10))))
      min-nb (math/sqrt
               (reduce + 0.0
                       (map (fn [x] (* x x))
                            (array/slice model-vec 0 10))))
      min-value (/ min-dot (* min-na min-nb))]
  (check-true "mixed-dim-cosine-differs"
    (> (math/abs (- k9-value min-value)) 1e-6))
  (check-true "equal-length-cosine-agrees"
    (let [a [1.0 2.0 3.0]
          b [4.0 5.0 6.0]
          dot (reduce + 0.0 (map * a b))
          na (math/sqrt (reduce + 0.0 (map (fn [x] (* x x)) a)))
          nb (math/sqrt (reduce + 0.0 (map (fn [x] (* x x)) b)))]
      (<= (math/abs (- (qdr/cosine-similarity a b)
                       (/ dot (* na nb))))
          1e-12))))

(print "CHECKS " passed "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
