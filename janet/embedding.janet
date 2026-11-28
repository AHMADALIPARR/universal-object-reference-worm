# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: l2-normalize(v) has unit L2 norm (||v||_2 = 1 for nonzero v), so embed-one/embed-texts return one unit-norm vector per text and cosine-similarity of normalized vectors equals their dot product.

# janet/embedding.janet — K7: Embedding invocation: mean-pool
# + L2-normalize, 768-dim fp32.
#
# Native Janet synthesis of the original ClojureScript:
#   src/doomsun/solarium/embedding/pipeline.cljs
#     (embed-texts, embed-single)
#   src/doomsun/solarium/embedding/model.cljs
#     (get-pipeline)
# See audit/kernels.md K7 and janet/README.md for the
# per-function record.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The transformer is NOT reimplemented in Janet (audit
#      K7 point 13). The mean-pool + L2-normalize math runs
#      inside @huggingface/transformers in the original; the
#      Janet version keeps that boundary as a NATIVE
#      INTERFACE: the embedding runtime is injected as a
#      function (text -> sequence of token-embedding vectors),
#      and this module applies the mean-pool + normalize
#      contract to its output. No model is downloaded, no
#      transformer is reimplemented, and no fake embedding is
#      substituted.
#  D2. Mean-pool + L2-normalize are implemented here as pure
#      functions (mean-pool, l2-normalize) and tested
#      directly. This is the contract the pipeline fulfills:
#      one 768-dim unit-norm vector per input text.
#  D3. The lazy singleton (pipeline-atom) is a runtime
#      concern, not a computation. The Janet embed-texts /
#      embed-single take the runtime as an argument, so the
#      caching policy lives with the caller. No global mutable
#      pipeline atom is created here.
#  D4. fp32 vs double. The original requests fp32 dtype and
#      converts the output to JS doubles via .tolist (audit K7
#      point 5). Janet numbers are doubles throughout, so the
#      mean-pool and normalize run in double precision. The
#      unit-norm and cosine-similarity properties are exact in
#      either precision; the values agree to fp32 tolerance.

(def embed-dim 768)

(defn mean-pool [token-vecs]
  # Element-wise mean of a sequence of equal-length vectors.
  # Empty input -> nil (the pipeline never returns zero
  # tokens for a non-empty text, but the guard is explicit).
  (when (empty? token-vecs) (break nil))
  (let [n (length token-vecs)
        dim (length (first token-vecs))]
    (map (fn [j]
           (/ (reduce + 0.0 (map (fn [v] (get v j)) token-vecs)) n))
         (range dim))))

(defn l2-norm [v]
  (math/sqrt (reduce + 0.0 (map (fn [x] (* x x)) v))))

(defn l2-normalize [v]
  # Divide by the L2 norm. A zero vector has no direction;
  # it is returned unchanged (the pipeline never produces
  # one, but the guard is explicit rather than a NaN).
  (let [n (l2-norm v)]
    (if (= n 0.0)
      v
      (map (fn [x] (/ x n)) v))))

(defn embed-one [runtime text]
  # Apply the runtime to one text, then mean-pool +
  # L2-normalize. The runtime returns the token embeddings
  # for the text (a sequence of 768-dim vectors).
  (let [tokens (runtime text)]
    (l2-normalize (mean-pool tokens))))

(defn embed-texts [runtime texts]
  (map (fn [t] (embed-one runtime t)) texts))

(defn cosine-similarity [a b]
  # Dot product of two unit-norm vectors. (The normalize
  # option makes cosine similarity equal the dot product —
  # audit K7 point 6.)
  (reduce + 0.0 (map * a b)))
