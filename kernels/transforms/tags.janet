# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: merge-tags returns distinct(existing ++ new) in first-occurrence order and remove-tags drops exactly the tags in the remove-set, preserving the order of the rest.

# kernels/transforms/tags.janet — K12 tag frequency
# aggregation + set merge/remove.
#
# Original: src/doomsun/solarium/tools/tags.cljs —
#   list-tags, tag-document!, untag-document! (audit K12).
#
# The original scrolls Qdrant for chunk_index=0 points
# (limit 1000) and counts tag frequencies, returning
# {:tags [{:tag :count}]} sorted by count desc; tag/untag
# read the existing tags from any chunk of a document,
# merge with distinct(concat(existing, new)) or remove a
# set of tags, write the result back to all chunks via
# set-payload!, and return {:id :tags merged}.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Qdrant is a retained interface. The pure cores —
#      frequency counting, merge, remove — are implemented
#      here and tested directly. tag-document /
#      untag-document take the fetch function (id -> tags
#      or nil) and the write function (id, tags -> any) as
#      arguments, so the read-merge-write flow is verified
#      against stubs, not a live Qdrant server.
#  D2. The 1000-point scan window is the caller's
#      responsibility: list-tags counts exactly the points
#      it is given (scan-limit 1000 records the original's
#      scroll limit). Counts are exact ints over the
#      scanned window, not the whole collection when it
#      holds more than 1000 docs.
#  D3. Tie-break for equal counts is deterministic: tags
#      with the same count sort by tag name ascending.
#      The original sorts by count only, so its tie order
#      is Clojure map order (unspecified); the counts are
#      identical either way.
#  D4. Tagging a nonexistent document silently writes to
#      zero points in the original: reading tags from an
#      empty scroll yields [] via the get-in default, and
#      the merge is written anyway. Here a nil fetch
#      result means the same [] default, and the write
#      still happens.
#  D5. Remove drops EVERY occurrence of a removed tag,
#      matching the original's (remove remove-set existing)
#      over the existing tag vector.

(def scan-limit 1000)

(defn tag-frequencies
  "Frequency struct (tag -> exact int count) over the
   :payload :tags of the given points. A point with no
   tags contributes nothing. Returns a struct."
  [points]
  (let [counts @{}]
    (each pt points
      (each tag (or (get-in pt [:payload :tags]) [])
        (put counts tag (+ (or (get counts tag) 0) 1))))
    (table/to-struct counts)))

(defn list-tags
  "Aggregate tags with counts from the given points:
   {:tags [{:tag :count}]} sorted by count desc
   (tag name ascending on ties, D3). Returns a tuple
   of tag rows."
  [points]
  (let [counts (tag-frequencies points)
        pairs (sorted (pairs counts)
                      (fn [a b]
                        (let [ca (get a 1) cb (get b 1)]
                          (if (not= ca cb)
                            (> ca cb)
                            (< (get a 0) (get b 0))))))]
    {:tags (tuple ;(map (fn [[tag count]] {:tag tag :count count})
                      pairs))}))

(defn merge-tags
  "distinct(concat(existing, new)): existing order first,
   then new tags in order, duplicates dropped. Returns
   a tuple."
  [existing new-tags]
  (let [seen @{}
        out @[]
        add (fn [tag]
              (when (nil? (get seen tag))
                (put seen tag true)
                (array/push out tag)))]
    (each tag existing (add tag))
    (each tag new-tags (add tag))
    (tuple ;out)))

(defn remove-tags
  "Existing tags with every tag in remove-set dropped
   (D5). Returns a tuple."
  [existing remove-set]
  (let [drop (let [t @{}]
               (each tag remove-set (put t tag true))
               t)
        out @[]]
    (each tag existing
      (when (nil? (get drop tag))
        (array/push out tag)))
    (tuple ;out)))

(defn tag-document
  "Add tags to a document: fetch its existing tags
   (fetch-fn id -> tags or nil, nil means [] per D4),
   merge, write the merged tags (write-fn id tags), and
   return {:id id :tags merged}."
  [fetch-fn write-fn id tags]
  (let [existing (or (fetch-fn id) [])
        merged (merge-tags existing tags)]
    (write-fn id merged)
    {:id id :tags merged}))

(defn untag-document
  "Remove tags from a document: fetch, remove, write,
   return {:id id :tags filtered}."
  [fetch-fn write-fn id tags]
  (let [existing (or (fetch-fn id) [])
        filtered (remove-tags existing tags)]
    (write-fn id filtered)
    {:id id :tags filtered}))
