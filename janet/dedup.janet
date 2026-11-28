# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: find-overlap returns the longest suffix of a that is a prefix of b, so deduplicate-chunks joins adjacent chunks with the overlap counted exactly once.

# janet/dedup.janet — K4: Chunk overlap dedup / longest
# suffix-prefix join.
#
# Native Janet synthesis of the original ClojureScript:
#   src/doomsun/solarium/dashboard/views/documents.cljs
#     (find-overlap, deduplicate-chunks)
#   src/doomsun/solarium/dashboard/views/random.cljs
#     (deduplicate-chunks, overlap loop inlined)
# See audit/kernels.md K4 and janet/README.md for the
# per-function record.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Consolidated. The two copies are identical in logic
#      (audit K4 point 2); the Janet tree keeps ONE
#      find-overlap and ONE deduplicate-chunks (audit K4
#      point 13).
#  D2. Byte lengths. The original counts JS string length
#      (UTF-16 code units — audit K4 point 5). Janet strings
#      are UTF-8, so (length s) is the byte count. For ASCII
#      text the two agree; for non-ASCII a suffix/prefix
#      boundary can differ. The tests use ASCII, where the
#      behavior is identical.
#  D3. Empty input returns nil, matching both originals
#      ((first chunks) of an empty vector is nil — audit K4
#      point 3).

(defn find-overlap [a b]
  # Length of the longest suffix of a that is a prefix of b.
  (var len (min (length a) (length b)))
  (var found 0)
  (while (> len 0)
    (when (= (string/slice a (- (length a) len))
             (string/slice b 0 len))
      (set found len)
      (break))
    (-- len))
  found)

(defn deduplicate-chunks [chunks]
  # Join chunks, removing overlapping content between adjacent
  # chunks. 0 chunks -> nil; 1 chunk -> that chunk.
  (if (<= (length chunks) 1)
    (first chunks)
    (do
      (var result (first chunks))
      (each next-chunk (slice chunks 1)
        (let [overlap (find-overlap result next-chunk)]
          (set result (string result (string/slice next-chunk overlap)))))
      result)))
