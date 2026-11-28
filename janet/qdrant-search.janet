# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: cosine-similarity(a, b) = dot(a,b) / (||a|| * ||b||) in [-1, 1], with cos(a,a) = 1, orthogonal vectors scoring 0, opposite vectors -1, and invariance under positive scaling.

# janet/qdrant-search.janet — K9: Cosine vector search
# (Qdrant).
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/knowledge/qdrant.cljs
#     (http-request, ensure-collection!, upsert-point!,
#      search-points, delete-point!)
#   src/doomsun/solarium/qdrant/points.cljs
#     (search, scroll)
# See audit/kernels.md K9 and janet/README.md for the
# per-function record.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Vector search stays in Qdrant (audit K9 point 13).
#      Janet needs only the HTTP client and the exact
#      request/response shapes. The HTTP transport is
#      injected (a function taking url/headers/body and
#      returning {:ok bool :status int :json any}), so no
#      HTTP library is reimplemented here.
#  D2. The cosine math is implemented here as a pure function
#      (cosine-similarity) for local ranking and verification.
#      Qdrant computes cosine server-side; the client-side
#      copy lets the caller verify a returned ranking and
#      re-rank locally. Scores are doubles in [-1, 1].
#  D3. The dimension contract is checked. The query vector
#      dimension must match the collection (384 snapkitty,
#      768 Solarium — audit K9 point 3). search-points throws
#      "dimension mismatch" before any request is sent.
#  D4. The two sides' request shapes are kept distinct.
#      The snapkitty side posts {:vector :limit (or 10)
#      :filter} and returns the whole response; the Solarium
#      side posts {:vector :limit :with_payload true} (+
#      :filter) and returns (:result resp). Both shapes are
#      preserved exactly, not merged.
#  D5. Error mapping is preserved. A non-ok HTTP response
#      throws "Qdrant error: <status>" with {:status
#      <status>} (snapkitty side) — the Solarium side throws
#      ex-info with status/body; the Janet version carries the
#      status in the error value.

(import ./embedding :as emb)

(def snapkitty-dim 384)
(def solarium-dim 768)
(def default-limit 10)

(defn cosine-similarity [a b]
  # Cosine similarity: dot(a,b) / (|a| * |b|). Returns 0.0
  # when either vector is zero (no direction to compare).
  # Scores are doubles in [-1, 1].
  (let [na (emb/l2-norm a)
        nb (emb/l2-norm b)]
    (if (or (= na 0.0) (= nb 0.0))
      0.0
      (/ (emb/cosine-similarity a b) (* na nb)))))

(defn search-body [query-vector limit filter]
  # The snapkitty-side search request body (exact shape).
  {:vector query-vector
   :limit (or limit default-limit)
   :filter filter})

(defn search-body-solarium [query-vector limit filter-clause]
  # The Solarium-side search request body (exact shape):
  # with_payload true, filter only when given.
  (if filter-clause
    {:vector query-vector
     :limit limit
     :with_payload true
     :filter filter-clause}
    {:vector query-vector
     :limit limit
     :with_payload true}))

(defn collection-body [dim]
  # The ensure-collection! request body (exact shape).
  {:vectors {:size dim :distance "Cosine"}})

(defn upsert-body [id vector payload]
  {:points [{:id id :vector vector :payload payload}]})

(defn delete-body [point-id]
  {:points_selector {:ids [point-id]}})

(defn rank-results [results]
  # Re-rank by score descending. The originals rely on the
  # server returning ranked results (audit K9 point 3); this
  # makes the ranking explicit and verifiable client-side.
  # Returns a tuple (the original returns a vector).
  (tuple ;(sorted-by (fn [r] (- (get r :score 0.0))) results)))

(defn search-points [fetch cfg coll-id query-vector dim limit filter]
  # Search for nearest vectors (snapkitty side). The fetch
  # function is injected (D1). Returns the parsed response.
  # Throws "dimension mismatch" before sending, and "Qdrant
  # error: <status>" on a non-ok response (D5).
  (when (not= (length query-vector) dim)
    (error (string "dimension mismatch — query vector is "
                   (length query-vector) " dims, collection expects " dim)))
  (let [url (string (get cfg :qdrant-url) "/collections/" coll-id "/points/search")
        headers {"Content-Type" "application/json"
                 "api-key" (get cfg :qdrant-key)}
        resp (fetch url headers (search-body query-vector limit filter))]
    (if (get resp :ok)
      (get resp :json)
      (error (string "Qdrant error: " (get resp :status))))))
