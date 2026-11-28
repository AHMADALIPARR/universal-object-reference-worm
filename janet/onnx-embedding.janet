# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: embed returns one fixed-dim vector equal to the element-wise mean of last_hidden_state over the sequence dimension, and load-model! creates a session only if SHA-256(model) equals the expected hash.

# janet/onnx-embedding.janet — K8: ONNX MiniLM embedding,
# 384-dim.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/knowledge/embedding.cljs
#     (embed, load-model!, verify-model-sha256)
# See audit/kernels.md K8 and janet/README.md for the
# per-function record.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. CORRECTED CONTRACT. The original `embed` returns the
#      raw `last_hidden_state` (a nested tensor: sequence x
#      hidden), NOT a single 384-dim vector — but the Qdrant
#      collection schema claims 384-dim vectors (audit K8
#      point 5). Those do not match. The Janet interface
#      specifies the contract the original SHOULD have had:
#      tokenizer + mean-pool + fixed-dim output. `embed`
#      mean-pools the last_hidden_state over the sequence
#      dimension and returns one fixed-dim vector. The
#      dimension is part of the contract and is checked.
#  D2. verify-model-sha256 is ACTUALLY CALLED. In the
#      original it exists but is never invoked, so a corrupt
#      model is not detected (audit K8 point 9) — and
#      `load-model!`'s docstring claims verification it never
#      performs. The Janet `load-model!` verifies the model
#      SHA-256 before creating the session, and throws
#      "Model SHA-256 mismatch" on failure.
#  D3. The 384 vs 768 schema conflict is recorded, not
#      resolved silently (audit K8 point 13). The Solarium
#      side (K7) uses 768-dim vectors; this MiniLM side uses
#      384-dim. They are different models with different
#      dimensions and must NOT be mixed in one collection.
#      The Janet interface carries the dimension explicitly
#      (minilm-dim 384) so a caller cannot silently mix them.
#  D4. The ONNX runtime is a native interface, like K7. The
#      session is injected (a function that runs the model and
#      returns last_hidden_state); no ONNX runtime is
#      reimplemented in Janet. The model file is read through
#      the injected file reader so the hash can be verified.

(import ./sha256-digest :as digest)
(import ./embedding :as emb)

(def minilm-dim 384)
(def solarium-dim 768)

(defn verify-model-sha256 [model-bytes expected-hash]
  # Verify model file integrity against SHA-256. Returns true
  # on match; throws on mismatch.
  (let [actual (digest/sha256 model-bytes)]
    (when (not= actual expected-hash)
      (error (string "Model SHA-256 mismatch — possible corruption or attack: expected "
                     expected-hash " actual " actual)))
    true))

(defn load-model! [read-file model-path expected-hash make-session]
  # Load an ONNX model with SHA-256 verification (D2). The
  # verification runs BEFORE the session is created. Returns
  # the session. read-file and make-session are injected so
  # the runtime stays outside this module.
  (let [model-bytes (read-file model-path)]
    (verify-model-sha256 model-bytes expected-hash)
    (make-session model-bytes)))

(defn embed [session text dim]
  # Embed one text: run the session (which returns the
  # last_hidden_state tensor, sequence x hidden), mean-pool
  # over the sequence dimension, and return one fixed-dim
  # vector (D1). Throws if the pooled vector does not have
  # the contracted dimension.
  (let [last-hidden (session text)
        pooled (emb/mean-pool last-hidden)]
    (when (nil? pooled)
      (error "embed: empty last_hidden_state"))
    (when (not= (length pooled) dim)
      (error (string "embed: dimension mismatch — expected " dim
                     ", got " (length pooled))))
    pooled))
