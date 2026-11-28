# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Each doc_id appears at most once in the results, results are sorted by score descending, and every snippet is at most 503 characters.

# kernels/runtime/search-dedup.janet — K11 search dedup +
# rank + snippet truncate.
#
# Original: src/doomsun/solarium/tools/search.cljs —
#   search-documents (audit K11).
#
# The original embeds the query (with the chunking
# prefix-query "search_query: " prefix), searches Qdrant
# for 3 * limit candidates, deduplicates by doc_id keeping
# the first occurrence per doc (relying on Qdrant's
# ranking, so the first occurrence is the highest-scoring
# chunk per doc), sorts the survivors by :score desc,
# takes limit, and maps each point to
#   {:doc_id :title :tags :score :snippet}
# where the snippet is the payload :content truncated to
# 500 characters plus "..." when longer.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Embed + Qdrant are retained interfaces. The pure
#      pipeline (dedup, rank, truncate, row mapping) is
#      implemented here and tested directly;
#      search-documents-with takes the embed function
#      (prefixed query -> vector) and the search function
#      (vector, candidate count -> points) as arguments,
#      so the 3 * limit candidate fetch and the query
#      prefix are verified against stubs, not a live
#      embedding model or Qdrant server.
#  D2. The query prefix is shared, not duplicated: the
#      prefix comes from janet/chunking.janet prefix-query
#      (the K3 translation of chunking/prefix-query),
#      "search_query: " + query.
#  D3. Dedup order is deterministic first-occurrence order.
#      The original collects survivors with (vals reduce-map),
#      whose order is Clojure map order; the final sort by
#      score desc makes that order observable only for
#      exact score ties. This version keeps first-occurrence
#      order, so ties resolve deterministically.
#  D4. Byte lengths. The original counts JS string length
#      (UTF-16 code units — audit K11 point 5). Janet
#      strings are UTF-8, so (length s) is the byte count.
#      For ASCII text the two agree; the tests use ASCII,
#      where the 500-char boundary is identical.
#  D5. A missing doc_id dedups like any other key: points
#      with no :doc_id collapse to a single survivor (the
#      original's map does the same with a nil key). Janet
#      tables cannot hold a nil key, so nil doc_ids are
#      tracked with a separate flag — same grouping, no
#      sentinel value that a real id could collide with.
#  D6. A nil :content truncates to nil. The original maps
#      (count nil) = 0, so (> 0 500) is false and the
#      snippet is the nil content itself.

(import ../../janet/chunking :as chunking)

(def default-limit 10)
(def candidate-multiplier 3)
(def snippet-max 500)

(defn dedup-by-doc-id
  "Keep the first occurrence of each :payload :doc_id, in
   first-occurrence order. Returns a tuple."
  [points]
  (let [seen @{}
        seen-nil @[false]
        out @[]]
    (each pt points
      (let [doc-id (get-in pt [:payload :doc_id])]
        (if (nil? doc-id)
          (when (not (get seen-nil 0))
            (put seen-nil 0 true)
            (array/push out pt))
          (when (nil? (get seen doc-id))
            (put seen doc-id true)
            (array/push out pt)))))
    (tuple ;out)))

(defn truncate-snippet
  "Content longer than 500 chars is cut to 500 + \"...\"
   (at most 503 chars); shorter content and nil pass
   through unchanged."
  [content]
  (if (nil? content)
    nil
    (if (> (length content) snippet-max)
      (string (string/slice content 0 snippet-max) "...")
      content)))

(defn result-row
  "One search result row from a Qdrant point."
  [pt]
  {:doc_id (get-in pt [:payload :doc_id])
   :title (get-in pt [:payload :title])
   :tags (get-in pt [:payload :tags])
   :score (get pt :score)
   :snippet (truncate-snippet (get-in pt [:payload :content]))})

(defn rank-and-take
  "Sort points by :score descending and take the first
   limit. Returns a tuple."
  [points limit]
  (let [ranked (sorted points (fn [a b] (> (get a :score) (get b :score))))]
    (tuple ;(take limit ranked))))

(defn search-documents
  "The pure pipeline over already-fetched candidate points:
   dedup by doc_id, rank by score desc, take limit, map to
   result rows. Returns {:results [...]}; limit defaults
   to 10."
  [points &opt limit]
  (let [lim (or limit default-limit)
        deduped (dedup-by-doc-id points)
        ranked (rank-and-take deduped lim)]
    {:results (tuple ;(map result-row ranked))}))

(defn search-documents-with
  "Full search-documents flow with retained interfaces:
   embed-fn takes the prefixed query and returns a vector;
   search-fn takes (vector, 3 * limit) and returns
   candidate points. Returns {:results [...]}."
  [embed-fn search-fn query &opt limit]
  (let [lim (or limit default-limit)
        prefixed (chunking/prefix-query query)
        vector (embed-fn prefixed)
        results (search-fn vector (* lim candidate-multiplier))]
    (search-documents results lim)))
