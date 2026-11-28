# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-dedup.janet — reference equivalence tests for K4
# (chunk overlap dedup / longest suffix-prefix join).
#
# References:
#  R1 — the original ClojureScript (documents.cljs find-overlap
#       + deduplicate-chunks; random.cljs deduplicate-chunks
#       with the loop inlined), audit K4.
#  R2 — the defining property: the join removes the LARGEST
#       exact suffix/prefix overlap, and the result is the
#       concatenation with that overlap counted once.
#
# Run: janet test-dedup.janet   (from janet/).

(import ./dedup :as d)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- find-overlap (R1: longest suffix of a == prefix of b) ---
  (check "overlap-full" (d/find-overlap "abc" "abc") 3)
  (check "overlap-partial" (d/find-overlap "abcdef" "defghi") 3)
  (check "overlap-one" (d/find-overlap "hello" "o world") 1)
  (check "overlap-none" (d/find-overlap "abc" "xyz") 0)
  (check "overlap-empty-a" (d/find-overlap "" "abc") 0)
  (check "overlap-empty-b" (d/find-overlap "abc" "") 0)
  (check "overlap-b-shorter" (d/find-overlap "abcdef" "cde") 0)
  (check "overlap-a-shorter" (d/find-overlap "cde" "cdef") 3)
  (check "overlap-repeated" (d/find-overlap "aaaa" "aaab") 3)
  # --- deduplicate-chunks (R1) ---
  (check "dedup-empty" (d/deduplicate-chunks []) nil)
  (check "dedup-one" (d/deduplicate-chunks ["only"]) "only")
  (check "dedup-two-overlap"
         (d/deduplicate-chunks ["abcdef" "defghi"]) "abcdefghi")
  (check "dedup-two-none"
         (d/deduplicate-chunks ["abc" "xyz"]) "abcxyz")
  (check "dedup-three"
         (d/deduplicate-chunks ["the quick brown" "brown fox jumps" "jumps over"])
         "the quick brown fox jumps over")
  # The K3 overlap carry, rejoined: chunk 1 "Para one here."
  # and chunk 2 "here. Para two here." share the suffix/prefix
  # "here.", so the join counts it once.
  (check "dedup-k3-carry"
         (d/deduplicate-chunks ["Para one here." "here. Para two here."])
         "Para one here. Para two here.")
  # --- R2: the overlap removed is the LARGEST one ---
  (let [a "abcabc" b "abcabd"]
    (check "largest-overlap" (d/find-overlap a b) 3)
    (check "largest-join" (d/deduplicate-chunks [a b]) "abcabcabd"))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
