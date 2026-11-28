# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-search-dedup.janet — reference
# equivalence tests for K11 (search dedup + rank +
# snippet truncate).
#
# References:
#  R1 — the original ClojureScript (tools/search.cljs:
#       search-documents): fetch 3 * limit candidates,
#       dedup by doc_id keeping the first occurrence,
#       sort by :score desc, take limit, map to
#       {:doc_id :title :tags :score :snippet} with the
#       snippet cut to 500 + "..."; audit K11.
#  R2 — the query prefix "search_query: " from
#       chunking/prefix-query (K3).
#
# Embed + Qdrant are retained interfaces (D1): the tests
# use stubs that record their arguments, so the 3 * limit
# fetch and the prefix are verified without a live model
# or server.
#
# Run: janet test-search-dedup.janet   (from kernels/runtime/).

(import ./search-dedup :as s)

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

(defn pt [doc-id score &opt title tags content]
  {:score score
   :payload {:doc_id doc-id
             :title (or title "t")
             :tags (or tags ["x"])
             :content (if (= content :missing) nil (or content "body"))}})

(defn main [& args]
  # --- dedup (R1, D3, D5) ---
  (check "dedup-keeps-first"
         (s/dedup-by-doc-id [(pt "a" 0.9) (pt "b" 0.8) (pt "a" 0.7)])
         [(pt "a" 0.9) (pt "b" 0.8)])
  (check "dedup-no-dups"
         (s/dedup-by-doc-id [(pt "a" 0.9) (pt "b" 0.8)])
         [(pt "a" 0.9) (pt "b" 0.8)])
  (check "dedup-empty" (s/dedup-by-doc-id []) ())
  (check "dedup-nil-doc-id"
         (s/dedup-by-doc-id [(pt nil 0.9) (pt nil 0.8) (pt "a" 0.7)])
         [(pt nil 0.9) (pt "a" 0.7)])
  # --- rank (R1) ---
  (check "rank-desc"
         (s/rank-and-take [(pt "a" 0.5) (pt "b" 0.9) (pt "c" 0.7)] 3)
         [(pt "b" 0.9) (pt "c" 0.7) (pt "a" 0.5)])
  (check "rank-take-limit"
         (s/rank-and-take [(pt "a" 0.5) (pt "b" 0.9) (pt "c" 0.7)] 2)
         [(pt "b" 0.9) (pt "c" 0.7)])
  (check "rank-limit-over-n"
         (s/rank-and-take [(pt "a" 0.5)] 10)
         [(pt "a" 0.5)])
  # --- snippet truncate (R1, D4) ---
  (check "snippet-short" (s/truncate-snippet "hello") "hello")
  (check "snippet-exact-500"
         (s/truncate-snippet (string/repeat "a" 500))
         (string/repeat "a" 500))
  (let [cut (s/truncate-snippet (string/repeat "a" 501))]
    (check "snippet-501-length" (length cut) 503)
    (check "snippet-501-tail" (string/slice cut 500 503) "..."))
  (check "snippet-nil" (s/truncate-snippet nil) nil)
  # --- result row (R1, D6) ---
  (check "result-row"
         (s/result-row (pt "d1" 0.75 "Title" ["t1" "t2"] "content here"))
         {:doc_id "d1" :title "Title" :tags ["t1" "t2"] :score 0.75
          :snippet "content here"})
  (check "result-row-nil-content"
         (s/result-row (pt "d1" 0.75 "Title" ["t1"] :missing))
         {:doc_id "d1" :title "Title" :tags ["t1"] :score 0.75
          :snippet nil})
  # --- full pure pipeline (R1) ---
  (check "pipeline"
         (s/search-documents [(pt "a" 0.9) (pt "b" 0.8) (pt "a" 0.95)
                              (pt "c" 0.85)] 2)
         {:results [{:doc_id "a" :title "t" :tags ["x"] :score 0.9 :snippet "body"}
                    {:doc_id "c" :title "t" :tags ["x"] :score 0.85 :snippet "body"}]})
  (check "pipeline-empty" (s/search-documents [] 5) {:results []})
  # --- retained interfaces: prefix + 3x fetch (R1, R2, D1, D2) ---
  (let [seen @[]
        embed-fn (fn [q] (array/push seen [:embed q]) [0.1 0.2])
        search-fn (fn [v n] (array/push seen [:search v n])
                    [(pt "a" 0.9) (pt "b" 0.8) (pt "a" 0.7)])
        res (s/search-documents-with embed-fn search-fn "cats" 2)]
    (check "with-prefix" (get seen 0) [:embed "search_query: cats"])
    (check "with-3x-fetch" (get seen 1) [:search [0.1 0.2] 6])
    (check "with-results" res
           {:results [{:doc_id "a" :title "t" :tags ["x"] :score 0.9 :snippet "body"}
                      {:doc_id "b" :title "t" :tags ["x"] :score 0.8 :snippet "body"}]}))
  # --- default limit 10 (R1) ---
  (let [seen @[]
        embed-fn (fn [q] [0.1])
        search-fn (fn [v n] (array/push seen n) [])]
    (s/search-documents-with embed-fn search-fn "q")
    (check "with-default-limit-fetch" (get seen 0) 30))
  (print (string "CHECKS " (+ passed failed) "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
