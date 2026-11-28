# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Model embeddings are L2-normalized (unit length, so cosine similarity is the dot product), and semantic-search returns candidates with similarity > threshold sorted in descending similarity order.

# kernels/arithmetic/onnx-bridge.janet — K122: ONNX
# embedding bridge (tokenize -> mean-pool -> cosine
# search).
#
# Native Janet synthesis of the original:
#   docs/js/onnx-bridge.mjs (309 lines)
# See audit/kernels.md K122.
#
# Composes the already-verified pieces:
#   janet/embedding.janet (K7: mean-pool, L2-normalize)
#   janet/onnx-embedding.janet (K8: model SHA-256, embed)
#   janet/qdrant-search.janet (K9: cosine similarity)
#
# Contracts:
#   (tokenize text) -> 128-token tuple ([CLS] 101 first,
#     [SEP] 102 last, [PAD] 0, unknown -> 100).
#   (attention-mask tokens) -> 128 ones; (token-type-ids
#     tokens) -> 128 zeros.
#   (make-bridge &opt token-session dim) -> bridge table.
#   (bridge-ready? bridge) -> bool.
#   (generate-embedding bridge text) ->
#     {:vector :provider} (:model or :fallback).
#   (semantic-search bridge query candidates &opt
#     threshold) -> [{:text :similarity}] sorted desc,
#     filtered > threshold (default 0.3).
#   (load-model read-file model-path expected-hash
#     make-token-session &opt dim) -> bridge.
#   (get-status bridge) -> {:onnx-ready :model-ready
#     :provider}.
#   (hash-code str) -> non-negative int (JS hashCode).
#   (fallback-embedding text) -> 10-dim PRECOMPUTED
#     vector as-is, or a 384-dim LCG vector, normalized.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. MEAN-POOL IS REAL. The original's meanPool is a
#      misnomer: it takes the first 384 values of
#      last_hidden_state (one token's worth) and calls it
#      a mean. The Janet bridge mean-pools for real via
#      K7/K8 (element-wise mean over the sequence) and
#      then L2-normalizes, as the original's own comment
#      ("should be full output") admits it should.
#  D2. THE SESSION IS TOKEN-LEVEL. K8's session takes TEXT
#      and returns last_hidden_state; this bridge's
#      session takes the 128 TOKEN ids (the original's
#      session.run takes input_ids / attention_mask /
#      token_type_ids tensors). A text-level session is
#      built from a token-level one by (make-text-session
#      token-session), so K8's embed is still the call
#      that runs the model. The attention mask (all 1s,
#      even for [PAD] — the original attends to padding,
#      a latent defect) and token-type ids (all 0s) are
#      exposed as helpers but are not consumed by the
#      token-level contract.
#  D3. THE FALLBACK IS OBSERVABLE. The original falls back
#      silently (a console.warn) when the model is not
#      ready or inference throws. generate-embedding
#      returns {:vector :provider} with :provider :model
#      or :fallback, so the caller can tell which path
#      ran. A session error still falls back, as written.
#  D4. PRECOMPUTED VECTORS ARE RETURNED AS-IS. They are
#      10-dimensional and unnormalized, exactly as the
#      original returns them — they do NOT go through the
#      384-dim model path and are not normalized.
#  D5. THE EMPTY-INPUT NaN IS FIXED BY THE K8 CONTRACT.
#      The original's all-padding input yields maskSum 0
#      and a NaN embedding. Here an empty hidden state
#      errors in K8's embed ("embed: empty
#      last_hidden_state") and the bridge falls back
#      (D3) instead of producing NaN.
#  D6. NO CDN, NO BROWSER RUNTIME. initONNXRuntime loads
#      onnxruntime-web from a CDN and loadModel fetches
#      the MiniLM model from a URL — neither exists in
#      Janet. The bridge is constructed with an injected
#      token-session fn (load-model verifies the model
#      bytes with SHA-256 via K8 before creating the
#      session, as K8 does). The model is all-MiniLM-L6-v2
#      (384-dim, provider "wasm" when a session is
#      attached, "fallback" otherwise).
#  D7. COSINE USES THE FULL VECTORS. The original's
#      cosineSimilarity iterates to min(a.length,
#      b.length) for the dot AND the norms. K9's
#      cosine-similarity normalizes over the full vectors
#      (the dot stops at the shorter one). For
#      equal-length vectors they agree exactly; for mixed
#      lengths (a 10-dim PRECOMPUTED vector vs a 384-dim
#      model vector) the scores differ — demonstrated in
#      the test.
#  D8. THE SEARCH ERROR PATH IS DEFENSIVE. The original
#      returns every candidate at 0.5 if anything throws.
#      generate-embedding never throws (it falls back),
#      so the 0.5 path is reached only if the bridge
#      itself is malformed; it is kept verbatim.

(import ../../janet/embedding :as emb)
(import ../../janet/onnx-embedding :as onnx)
(import ../../janet/qdrant-search :as qdr)

(def max-tokens 128)
(def model-dim 384)

(def vocabulary
  {"[CLS]" 101 "[SEP]" 102 "[MASK]" 103 "[PAD]" 0
   "the" 1996 "is" 2003 "and" 1998 "a" 1037 "to" 2000
   "of" 1997 "in" 1999 "human" 2038 "mortal" 19629
   "socrates" 17821 "knowledge" 3716 "belief" 3867
   "truth" 3597 "logic" 5207})

(defn- word-byte? [b]
  # JS \w over ASCII: [A-Za-z0-9_].
  (or (and (>= b 48) (<= b 57))
      (and (>= b 65) (<= b 90))
      (and (>= b 97) (<= b 122))
      (= b 95)))

(defn tokenize [text]
  # [CLS] + word ids + [SEP], padded with [PAD] to 128,
  # truncated to 128 (a long input loses its [SEP]).
  (let [lower (string/ascii-lower text)
        tokens @[101]
        n (length lower)]
    (var i 0)
    (while (< i n)
      (if (word-byte? (get lower i))
        (let [start i]
          (while (and (< i n) (word-byte? (get lower i)))
            (++ i))
          (let [word (string/slice lower start i)]
            (array/push tokens (or (get vocabulary word) 100))))
        (++ i)))
    (array/push tokens 102)
    (while (< (length tokens) max-tokens)
      (array/push tokens 0))
    (tuple ;(array/slice tokens 0 max-tokens))))

(defn attention-mask [tokens]
  # All 1s, even for [PAD] positions — as written (D2).
  (tuple ;(array/new-filled (length tokens) 1)))

(defn token-type-ids [tokens]
  (tuple ;(array/new-filled (length tokens) 0)))

# --- Fallback path ---------------------------------------------------------------

(def precomputed
  {"human" [0.12 0.34 -0.15 0.22 0.09 -0.18 0.31 0.07 -0.12 0.19]
   "mortal" [0.14 0.32 -0.14 0.21 0.10 -0.17 0.30 0.08 -0.11 0.18]
   "socrates" [0.13 0.33 -0.15 0.22 0.09 -0.18 0.31 0.07 -0.12 0.19]
   "knowledge" [0.08 0.25 -0.09 0.16 0.12 -0.14 0.23 0.10 -0.08 0.14]
   "truth" [0.10 0.28 -0.12 0.19 0.11 -0.16 0.26 0.09 -0.10 0.17]
   "belief" [0.09 0.26 -0.10 0.17 0.11 -0.15 0.24 0.09 -0.09 0.15]
   "logic" [0.11 0.30 -0.13 0.20 0.10 -0.17 0.28 0.08 -0.11 0.16]})

(defn- to-i32 [x]
  (let [y (mod x 4294967296)]
    (if (>= y 2147483648) (- y 4294967296) y)))

(defn hash-code [str]
  # JS hashCode: hash = (hash << 5) - hash + char, 32-bit
  # wrap each step, then Math.abs. (31 * hash + char, with
  # the wrap, is the same computation.)
  (var hash 0)
  (each b (string/bytes str)
    (set hash (to-i32 (+ (* 31 hash) b))))
  (math/abs hash))

(defn- lcg-embedding [seed]
  # The original's hash-based fallback: LCG
  # rng = (rng * 1103515245 + 12345) >>> 0, then
  # ((rng / 2147483648) - 0.5) * 2, normalized.
  (var rng seed)
  (let [vec @[]]
    (var i 0)
    (while (< i model-dim)
      (set rng (mod (+ (* rng 1103515245) 12345) 4294967296))
      (array/push vec (* (- (/ rng 2147483648) 0.5) 2))
      (++ i))
    (emb/l2-normalize (tuple ;vec))))

(defn- first-word [lower]
  # text.toLowerCase().split(/\s+/)[0]: the text before
  # the first whitespace run ("" when it starts with
  # whitespace).
  (let [n (length lower)]
    (var i 0)
    (while (and (< i n)
                (let [b (get lower i)]
                  (not (or (= b 32) (= b 9) (= b 10)
                           (= b 11) (= b 12) (= b 13)))))
      (++ i))
    (string/slice lower 0 i)))

(defn fallback-embedding [text]
  # First whitespace-separated word (lowercased) decides:
  # a PRECOMPUTED vector as-is (D4), else the LCG vector.
  (let [word (first-word (string/ascii-lower text))
        hit (get precomputed word)]
    (if (not (nil? hit))
      hit
      (lcg-embedding (hash-code text)))))

# --- Model path --------------------------------------------------------------------

(defn make-text-session [token-session]
  # Adapt a token-level session to K8's text-level
  # contract (D2).
  (fn [text] (token-session (tokenize text))))

(defn make-bridge [&opt token-session dim]
  (default dim model-dim)
  @{:token-session token-session :dim dim})

(defn bridge-ready? [bridge]
  (not (nil? (bridge :token-session))))

(defn load-model [read-file model-path expected-hash
                  make-token-session &opt dim]
  # D6: verify the model bytes with SHA-256 (K8) before
  # creating the session; the session is injected.
  (default dim model-dim)
  (let [model-bytes (read-file model-path)]
    (onnx/verify-model-sha256 model-bytes expected-hash)
    (make-bridge (make-token-session model-bytes) dim)))

(defn get-status [bridge]
  {:onnx-ready (bridge-ready? bridge)
   :model-ready (bridge-ready? bridge)
   :provider (if (bridge-ready? bridge) "wasm" "fallback")})

(defn generate-embedding [bridge text]
  # D3: the provider tag makes the fallback observable.
  (if (bridge-ready? bridge)
    (try
      (let [text-session (make-text-session (bridge :token-session))
            pooled (onnx/embed text-session text (bridge :dim))]
        {:vector (emb/l2-normalize pooled) :provider :model})
      ([_] {:vector (fallback-embedding text) :provider :fallback}))
    {:vector (fallback-embedding text) :provider :fallback}))

# --- Semantic search -----------------------------------------------------------------

(defn semantic-search [bridge query candidates &opt threshold]
  # D8: any error returns every candidate at 0.5.
  (default threshold 0.3)
  (try
    (let [query-vec ((generate-embedding bridge query) :vector)
          results @[]]
      (each candidate candidates
        (let [vec ((generate-embedding bridge candidate) :vector)]
          (array/push results
                      {:text candidate
                       :similarity (qdr/cosine-similarity query-vec vec)})))
      (let [ranked (sorted-by (fn [r] (- (r :similarity))) results)]
        (tuple ;(filter (fn [r] (> (r :similarity) threshold)) ranked))))
    ([_] (tuple ;(map (fn [c] {:text c :similarity 0.5}) candidates)))))
