# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The sum of the docs-by-date counts equals the number of points with a :created_at, and chunk-sizes has exactly one entry per input point.

# kernels/runtime/analytics.janet — K13 analytics
# aggregation: date frequencies + chunk-size distribution.
#
# Original: src/doomsun/solarium/dashboard/views/analytics.cljs
#   — page (audit K13).
#
# The original page scrolls Qdrant twice (chunk_index=0
# points, limit 1000; all points, limit 1000), pulls the
# tag distribution from tools.tags/list-tags, and renders
# a page with three Vega-Lite bar charts (documents over
# time, tag distribution, chunk-size distribution) plus a
# collection-stats table. The aggregation core is:
#   docs-by-date = frequencies of the 10-char date prefix
#     of :created_at, sorted by date ascending;
#   chunk sizes = count of :content per point;
#   stats rows = points / vectors / indexed vectors /
#     segments counts from the collection info.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Qdrant is a retained interface. The aggregation
#      runs over points the caller supplies (already
#      scrolled); the scroll limits (1000 / 1000) are
#      recorded as scroll-limit-doc / scroll-limit-all.
#      No Qdrant server is contacted here.
#  D2. Chart rendering stays a retained Vega-Lite/CDN
#      concern. This module computes the exact data the
#      three chart specs consume (docs-by-date, tags,
#      chunk-sizes) and the stats table — the Vega-Lite
#      specs themselves are JSON for the browser and are
#      not reimplemented.
#  D3. Dates are string prefixes, not parsed dates
#      (audit K13 point 5). The 10-char prefix is taken
#      with string/slice, which errors when :created_at
#      is shorter than 10 chars — the same throw the
#      original's (subs d 0 10) produces (audit K13
#      point 6). A missing :created_at is skipped
#      (when-let in the original).
#  D4. The tag distribution is an input, not recomputed:
#      the original calls tools.tags/list-tags, which is
#      K12 (kernels/transforms/tags.janet); the caller
#      composes it and passes {:tags [...]} in. The
#      analytics function passes the tag rows through
#      unchanged.
#  D5. Chunk sizes count bytes. The original counts JS
#      string length (UTF-16 code units); Janet counts
#      UTF-8 bytes. ASCII content agrees; the tests use
#      ASCII. A missing :content counts as "" (length 0),
#      matching the original's get-in default.

(def scroll-limit-doc 1000)
(def scroll-limit-all 1000)

(defn date-prefix
  "The first 10 characters of a :created_at string.
   Errors when the string is shorter than 10 chars
   (D3 — same throw as the original's (subs d 0 10))."
  [created-at]
  (string/slice created-at 0 10))

(defn docs-by-date
  "Frequencies of the 10-char date prefix of :created_at
   over the given doc points, sorted by date ascending.
   Points with no :created_at are skipped. Returns a
   tuple of {:date :count}."
  [doc-points]
  (let [counts @{}]
    (each pt doc-points
      (when-let [d (get-in pt [:payload :created_at])]
        (let [date (date-prefix d)]
          (put counts date (+ (or (get counts date) 0) 1)))))
    (let [dates (sorted (keys counts))]
      (tuple ;(map (fn [date] {:date date :count (get counts date)})
                   dates)))))

(defn chunk-sizes
  "One {:size n} per point, n = count of its :content
   (missing content counts as 0, D5). Returns a tuple."
  [points]
  (tuple ;(map (fn [pt]
                 {:size (length (or (get-in pt [:payload :content]) ""))})
               points)))

(defn stats-table
  "Collection-stats rows from collection info, in the
   original's table order, values rendered as strings
   with missing counts defaulting to 0. Returns a tuple
   of {:label :value}."
  [coll-info]
  (let [row (fn [lbl key]
              {:label lbl :value (string (or (get coll-info key) 0))})]
    [(row "Points" :points_count)
     (row "Vectors" :vectors_count)
     (row "Indexed Vectors" :indexed_vectors_count)
     (row "Segments" :segments_count)]))

(defn analytics
  "The aggregation core of the analytics page, over
   already-fetched inputs: doc-points (chunk_index=0),
   all-points, tag-data ({:tags [...]} from K12), and
   coll-info. Returns {:docs-by-date :chunk-sizes :tags
   :stats} — the exact data the three charts and the
   stats table consume (D2)."
  [doc-points all-points tag-data coll-info]
  {:docs-by-date (docs-by-date doc-points)
   :chunk-sizes (chunk-sizes all-points)
   :tags (or (get tag-data :tags) [])
   :stats (stats-table coll-info)})
