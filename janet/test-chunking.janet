# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-chunking.janet — reference equivalence tests for
# K3 (paragraph-aware text chunker with overlap).
#
# References:
#  R1 — the original ClojureScript
#       (src/doomsun/solarium/chunking.cljs), audit K3.
#       The original's 6 cljs.test deftests cover chunk counts
#       and prefix strings; overlap content itself is never
#       asserted there (audit K3 point 12), so the overlap
#       tests below assert the carry content explicitly.
#
# Run: janet test-chunking.janet   (from janet/).

(import ./chunking :as c)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- Short text (R1: count(text) <= max returns [text]) ---
  (check "short" (c/chunk-text {:chunk-max-chars 1600 :chunk-overlap 200} "hello")
         ["hello"])
  (check "short-exact" (c/chunk-text {:chunk-max-chars 5 :chunk-overlap 2} "hello")
         ["hello"])
  (check "empty" (c/chunk-text {:chunk-max-chars 1600 :chunk-overlap 200} "")
         [""])
  # --- Defaults (R1: max 1600, overlap 200) ---
  (check "defaults" (c/chunk-text {} "hi") ["hi"])
  # --- Sentence splitting (max 20, overlap 5) ---
  (check "sentences"
         (c/chunk-text {:chunk-max-chars 20 :chunk-overlap 5}
                       "Hello world. This is a test. Another sentence here.")
         ["Hello world." "This is a test." "Another sentence here."])
  # --- Single sentence exceeding max is force-included whole (D3) ---
  (check "long-sentence"
         (c/chunk-text {:chunk-max-chars 10 :chunk-overlap 2}
                       "This is a very long single sentence.")
         ["This is a very long single sentence."])
  # --- Two paragraphs: overlap carry is visible in chunk 2 ---
  (check "two-paras-overlap"
         (c/chunk-text {:chunk-max-chars 20 :chunk-overlap 5}
                       "Para one here.\n\nPara two here.")
         ["Para one here." "here. Para two here."])
  # --- Two paragraphs that fit in one chunk stay together ---
  (check "two-paras-fit"
         (c/chunk-text {:chunk-max-chars 100 :chunk-overlap 5}
                       "Para one here.\n\nPara two here.")
         ["Para one here.\n\nPara two here."])
  # --- split-sentences / split-paragraphs directly ---
  (check "split-sentences"
         (c/split-sentences "One. Two! Three? Four")
         ["One." "Two!" "Three?" "Four"])
  (check "split-paragraphs"
         (c/split-paragraphs "a\nb\n\nc\nd\n\n\ne")
         ["a\nb" "c\nd" "e"])
  (check "split-paragraphs-single"
         (c/split-paragraphs "a\nb") ["a\nb"])
  # --- Prefix helpers (R1) ---
  (check "prefix-docs"
         (c/prefix-document-chunks ["a" "b"])
         ["search_document: a" "search_document: b"])
  (check "prefix-query"
         (c/prefix-query "hello") "search_query: hello")
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
