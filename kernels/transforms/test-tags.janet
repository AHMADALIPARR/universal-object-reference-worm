# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-tags.janet — reference
# equivalence tests for K12 (tag frequency aggregation
# + set merge/remove).
#
# References:
#  R1 — the original ClojureScript (tools/tags.cljs:
#       list-tags, tag-document!, untag-document!):
#       frequency count over tags of chunk_index=0
#       points (scroll limit 1000); {:tags [{:tag
#       :count}]} sorted by count desc; merge =
#       distinct(concat(existing, new)); remove = filter
#       out a set; tagging a nonexistent doc reads [] and
#       writes anyway; audit K12.
#
# Qdrant is a retained interface (D1): tag-document /
# untag-document are tested against stub fetch/write
# functions that record their arguments.
#
# Run: janet test-tags.janet   (from kernels/transforms/).

(import ./tags :as t)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  (defn pt [tags] {:payload {:tags tags}})
  # --- frequencies + sorted list (R1, D2, D3) ---
  (check "list-tags-sorted"
         (t/list-tags [(pt ["a" "b"]) (pt ["a" "c"]) (pt ["b"])])
         {:tags [{:tag "a" :count 2} {:tag "b" :count 2} {:tag "c" :count 1}]})
  (check "list-tags-tie-alphabetical"
         (t/list-tags [(pt ["z"]) (pt ["a"])])
         {:tags [{:tag "a" :count 1} {:tag "z" :count 1}]})
  (check "list-tags-empty" (t/list-tags []) {:tags []})
  (check "list-tags-no-tags-point"
         (t/list-tags [(pt nil) (pt ["a"])])
         {:tags [{:tag "a" :count 1}]})
  (check "list-tags-single-doc-many-tags"
         (t/list-tags [(pt ["x" "x" "y"])])
         {:tags [{:tag "x" :count 2} {:tag "y" :count 1}]})
  (check "frequencies-struct"
         (t/tag-frequencies [(pt ["a" "b"]) (pt ["a"])])
         {"a" 2 "b" 1})
  (check "scan-limit" t/scan-limit 1000)
  # --- merge (R1) ---
  (check "merge-order"
         (t/merge-tags ["a" "b"] ["c" "a" "d"])
         ["a" "b" "c" "d"])
  (check "merge-empty-existing" (t/merge-tags [] ["b" "a"]) ["b" "a"])
  (check "merge-empty-new" (t/merge-tags ["a" "b"] []) ["a" "b"])
  (check "merge-dups-in-new" (t/merge-tags ["a"] ["b" "b" "c"]) ["a" "b" "c"])
  (check "merge-dups-in-existing" (t/merge-tags ["a" "a" "b"] ["c"]) ["a" "b" "c"])
  # --- remove (R1, D5) ---
  (check "remove-some" (t/remove-tags ["a" "b" "c"] ["b"]) ["a" "c"])
  (check "remove-all-occurrences" (t/remove-tags ["a" "b" "a"] ["a"]) ["b"])
  (check "remove-missing" (t/remove-tags ["a" "b"] ["z"]) ["a" "b"])
  (check "remove-empty-set" (t/remove-tags ["a"] []) ["a"])
  # --- read-merge-write flow with stubs (R1, D1, D4) ---
  (let [writes @[]
        fetch (fn [id] ["old" "keep"])
        write (fn [id tags] (array/push writes [id tags]))]
    (check "tag-document"
           (t/tag-document fetch write "doc1" ["new" "old"])
           {:id "doc1" :tags ["old" "keep" "new"]})
    (check "tag-document-write" (get writes 0) ["doc1" ["old" "keep" "new"]]))
  (let [writes @[]
        fetch (fn [id] nil)
        write (fn [id tags] (array/push writes [id tags]))]
    (check "tag-document-missing-doc"
           (t/tag-document fetch write "ghost" ["t"])
           {:id "ghost" :tags ["t"]})
    (check "tag-document-missing-write" (get writes 0) ["ghost" ["t"]]))
  (let [writes @[]
        fetch (fn [id] ["a" "b" "c"])
        write (fn [id tags] (array/push writes [id tags]))]
    (check "untag-document"
           (t/untag-document fetch write "doc1" ["b"])
           {:id "doc1" :tags ["a" "c"]})
    (check "untag-document-write" (get writes 0) ["doc1" ["a" "c"]]))
  (print (string "CHECKS " (+ passed failed) "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
