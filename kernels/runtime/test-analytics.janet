# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-analytics.janet — reference
# equivalence tests for K13 (analytics aggregation:
# date frequencies + chunk-size distribution).
#
# References:
#  R1 — the original ClojureScript (dashboard/views/
#       analytics.cljs: page): docs-by-date =
#       frequencies of the 10-char prefix of
#       :created_at, sorted by date; chunk sizes = count
#       of :content per point; stats table rows Points /
#       Vectors / Indexed Vectors / Segments from the
#       collection info with 0 defaults; audit K13.
#
# Qdrant is a retained interface (D1) and chart rendering
# stays Vega-Lite/CDN (D2): the tests feed points directly
# and assert the aggregated data the charts consume.
#
# Run: janet test-analytics.janet   (from kernels/runtime/).

(import ./analytics :as a)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string? res) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  (defn mkdoc [created-at] {:payload {:created_at created-at}})
  (defn mkchunk [content] {:payload {:content content}})
  # --- docs-by-date (R1, D3) ---
  (check "docs-by-date"
         (a/docs-by-date [(mkdoc "2026-11-20T10:00:00Z")
                          (mkdoc "2026-11-20T11:00:00Z")
                          (mkdoc "2026-11-21T09:00:00Z")])
         [{:date "2026-11-20" :count 2} {:date "2026-11-21" :count 1}])
  (check "docs-by-date-sorted"
         (a/docs-by-date [(mkdoc "2026-12-01T00:00:00Z")
                          (mkdoc "2026-01-05T00:00:00Z")
                          (mkdoc "2026-06-15T00:00:00Z")])
         [{:date "2026-01-05" :count 1}
          {:date "2026-06-15" :count 1}
          {:date "2026-12-01" :count 1}])
  (check "docs-by-date-skips-nil"
         (a/docs-by-date [(mkdoc nil) (mkdoc "2026-11-20T10:00:00Z")])
         [{:date "2026-11-20" :count 1}])
  (check "docs-by-date-empty" (a/docs-by-date []) ())
  (check-err "docs-by-date-short-date-throws"
             (fn [] (a/docs-by-date [(mkdoc "2026-11")]))
             "out of range")
  (check "date-prefix" (a/date-prefix "2026-11-27T19:00:00Z") "2026-11-27")
  # --- chunk sizes (R1, D5) ---
  (check "chunk-sizes"
         (a/chunk-sizes [(mkchunk "hello") (mkchunk "") (mkchunk "1234567890")])
         [{:size 5} {:size 0} {:size 10}])
  (check "chunk-sizes-nil-content"
         (a/chunk-sizes [{:payload {}} {:payload {:content nil}}])
         [{:size 0} {:size 0}])
  (check "chunk-sizes-empty" (a/chunk-sizes []) ())
  # --- stats table (R1) ---
  (check "stats-table"
         (a/stats-table {:points_count 42 :vectors_count 42
                         :indexed_vectors_count 40 :segments_count 3})
         [{:label "Points" :value "42"}
          {:label "Vectors" :value "42"}
          {:label "Indexed Vectors" :value "40"}
          {:label "Segments" :value "3"}])
  (check "stats-table-defaults"
         (a/stats-table {})
         [{:label "Points" :value "0"}
          {:label "Vectors" :value "0"}
          {:label "Indexed Vectors" :value "0"}
          {:label "Segments" :value "0"}])
  # --- scroll limits (D1) ---
  (check "scroll-limit-doc" a/scroll-limit-doc 1000)
  (check "scroll-limit-all" a/scroll-limit-all 1000)
  # --- combined analytics (R1, D2, D4) ---
  (check "analytics"
         (a/analytics [(mkdoc "2026-11-20T10:00:00Z") (mkdoc "2026-11-20T11:00:00Z")]
                      [(mkchunk "abc") (mkchunk "de")]
                      {:tags [{:tag "a" :count 2}]}
                      {:points_count 2 :vectors_count 2
                       :indexed_vectors_count 2 :segments_count 1})
         {:docs-by-date [{:date "2026-11-20" :count 2}]
          :chunk-sizes [{:size 3} {:size 2}]
          :tags [{:tag "a" :count 2}]
          :stats [{:label "Points" :value "2"}
                  {:label "Vectors" :value "2"}
                  {:label "Indexed Vectors" :value "2"}
                  {:label "Segments" :value "1"}]})
  (check "analytics-empty"
         (a/analytics [] [] {:tags []} {})
         {:docs-by-date [] :chunk-sizes [] :tags []
          :stats [{:label "Points" :value "0"}
                  {:label "Vectors" :value "0"}
                  {:label "Indexed Vectors" :value "0"}
                  {:label "Segments" :value "0"}]})
  (print (string "CHECKS " (+ passed failed) "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
