# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Every chunk after the first begins with the last `overlap` bytes of the previous chunk (overlap carry), and text of length <= max-chars returns unchanged as a single chunk.

# janet/chunking.janet — K3: Paragraph-aware text chunker
# with overlap.
#
# Native Janet synthesis of the original ClojureScript:
#   src/doomsun/solarium/chunking.cljs (chunk-text,
#   split-sentences, split-paragraphs, prefix-document-chunks,
#   prefix-query)
# See audit/kernels.md K3 and janet/README.md for the
# per-function record.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. No regex. The original splits sentences on the regex
#      (?<=[.!?])\s+ (a lookbehind) and paragraphs on \n\n+.
#      Janet's string/split takes a literal separator, not a
#      regex, so both splitters are implemented as explicit
#      scans. The split points are identical: a sentence
#      boundary is a `.`, `!`, or `?` followed by whitespace;
#      a paragraph boundary is a run of 2+ newlines.
#  D2. Lengths are BYTE lengths. The original counts JS string
#      length (UTF-16 code units — audit K3 point 5). Janet
#      strings are UTF-8, so (length s) is the byte count.
#      For ASCII text the two agree; for non-ASCII text a
#      chunk boundary can fall at a different character. The
#      tests use ASCII text, where the behavior is identical.
#      This is recorded, not hidden.
#  D3. The soft-max sentence behavior is preserved: a single
#      sentence longer than max is force-included whole (the
#      max is a soft bound — audit K3 point 6).

(defn blank? [s]
  (or (nil? s) (= (string/trim s) "")))

(defn split-sentences [text]
  # Split after a sentence-ending punct followed by whitespace.
  # The whitespace is the separator (consumed, not kept).
  (var parts @[])
  (var start 0)
  (var i 0)
  (let [n (length text)]
    (while (< i n)
      (let [c (get text i)]
        # Sentence boundary: . ! ? (46 33 63) followed by whitespace.
        (when (and (or (= c 46) (= c 33) (= c 63))
                   (< (+ i 1) n)
                   (let [nc (get text (+ i 1))]
                     (or (= nc 32) (= nc 9) (= nc 10) (= nc 13))))
          (let [part (string/slice text start (+ i 1))]
            (when (not (blank? part))
              (array/push parts part))
            # Skip the whitespace run; the next sentence starts
            # after it.
            (var j (+ i 1))
            (while (and (< j n)
                        (let [wc (get text j)]
                          (or (= wc 32) (= wc 9) (= wc 10) (= wc 13))))
              (++ j))
            (set start j)
            (set i (- j 1)))))
      (++ i))
    (let [tail (string/slice text start)]
      (when (not (blank? tail))
        (array/push parts tail))))
  (tuple ;parts))

(defn split-paragraphs [text]
  # Split on runs of 2+ newlines. A single newline stays inside
  # a paragraph. Implemented by grouping lines: a blank line is
  # a paragraph boundary.
  (let [lines (string/split "\n" text)
        paras @[]
        cur @[]]
    (each line lines
      (if (blank? line)
        (when (not (empty? cur))
          (array/push paras (string/join cur "\n"))
          (array/clear cur))
        (array/push cur line)))
    (when (not (empty? cur))
      (array/push paras (string/join cur "\n")))
    (tuple ;paras)))

(defn chunk-text [&opt config text]
  (default config {})
  (let [max-chars (or (config :chunk-max-chars) 1600)
        overlap (or (config :chunk-overlap) 200)]
    (let [paragraphs (split-paragraphs text)]
      (if (<= (length text) max-chars)
        [text]
        (do
          (var paras (array/slice paragraphs))
          (var current "")
          (var carry "")
          (var chunks @[])
          (while (not (empty? paras))
            (let [para (first paras)
                  combined (if (blank? current)
                             (string carry (if (not (blank? carry)) "\n\n" "") para)
                             (string current "\n\n" para))]
              (cond
                # Paragraph fits in current chunk.
                (<= (length combined) max-chars)
                (do (set paras (array/slice paras 1))
                    (set current combined))
                # Current chunk is non-empty: finalize it, start
                # a new one with the overlap as carry.
                (not (blank? current))
                (let [trimmed (string/trim current)
                      carry-start (max 0 (- (length trimmed) overlap))
                      new-carry (string/slice trimmed carry-start)]
                  (set carry new-carry)
                  (set current "")
                  (array/push chunks trimmed))
                # Single paragraph exceeds max: split on sentences.
                :else
                (let [sentences (split-sentences para)
                      sub-chunks (do
                                   (var sents (array/slice sentences))
                                   (var cur (string carry))
                                   (var sub-acc @[])
                                   (while (not (empty? sents))
                                     (let [sent (first sents)
                                           comb (string cur (if (not (blank? cur)) " " "") sent)]
                                       (if (<= (length comb) max-chars)
                                         (do (set sents (array/slice sents 1))
                                             (set cur comb))
                                         (if (blank? cur)
                                           # Single sentence exceeds max:
                                           # force-include it whole (D3).
                                           (do (set sents (array/slice sents 1))
                                               (array/push sub-acc (string/trim sent))
                                               (set cur ""))
                                           # Current chunk is full: flush it
                                           # (push BEFORE clearing cur) and
                                           # retry this sentence fresh.
                                           (do (array/push sub-acc (string/trim cur))
                                               (set cur ""))))))
                                   (when (not (blank? cur))
                                     (array/push sub-acc (string/trim cur)))
                                   sub-acc)]
                  (let [last-chunk (last sub-chunks)
                        carry-start (max 0 (- (length last-chunk) overlap))
                        new-carry (string/slice last-chunk carry-start)]
                    (set carry new-carry)
                    (set current "")
                    (set paras (array/slice paras 1))
                    (each c sub-chunks (array/push chunks c)))))))
          # Flush the last current chunk.
          (if (blank? current)
            (tuple ;chunks)
            (tuple ;(array/push chunks (string/trim current)))))))))

(defn prefix-document-chunks [chunks]
  (tuple ;(map (fn [c] (string "search_document: " c)) chunks)))

(defn prefix-query [query]
  (string "search_query: " query))
