# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-qdrant-search.janet — reference equivalence
# tests for K9 (cosine vector search, Qdrant).
#
# References:
#  R1 — the original ClojureScript (knowledge/qdrant.cljs:
#       http-request, search-points, ensure-collection!,
#       upsert-point!, delete-point!; qdrant/points.cljs:
#       search, scroll), audit K9.
#  R2 — the math: cosine similarity is dot(a,b)/(|a||b|),
#       in [-1, 1]; identical vectors score 1, orthogonal
#       score 0, opposite score -1.
#
# The Qdrant server is a native interface (D1). The tests use
# a stub fetch that records the request and returns a canned
# response, so they verify the request/response shapes and the
# ranking, not a live server. No Qdrant server is contacted.
#
# Run: janet test-qdrant-search.janet   (from janet/).

(import ./qdrant-search :as q)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- cosine similarity (R2) ---
  (check-close "cosine-identical" (q/cosine-similarity [1.0 2.0] [1.0 2.0]) 1.0 1e-12)
  (check-close "cosine-orthogonal" (q/cosine-similarity [1.0 0.0] [0.0 1.0]) 0.0 1e-12)
  (check-close "cosine-opposite" (q/cosine-similarity [1.0 0.0] [-1.0 0.0]) -1.0 1e-12)
  (check-close "cosine-scaled" (q/cosine-similarity [1.0 1.0] [2.0 2.0]) 1.0 1e-12)
  (check-close "cosine-45deg" (q/cosine-similarity [1.0 0.0] [1.0 1.0]) (/ 1.0 (math/sqrt 2.0)) 1e-12)
  (check "cosine-zero-vec" (q/cosine-similarity [0.0 0.0] [1.0 0.0]) 0.0)
  # --- request shapes (R1, exact) ---
  (check "search-body" (q/search-body [0.1 0.2] 5 nil)
         {:vector [0.1 0.2] :limit 5 :filter nil})
  (check "search-body-default-limit" (q/search-body [0.1 0.2] nil nil)
         {:vector [0.1 0.2] :limit 10 :filter nil})
  (check "search-body-solarium" (q/search-body-solarium [0.1 0.2] 5 nil)
         {:vector [0.1 0.2] :limit 5 :with_payload true})
  (check "search-body-solarium-filter"
         (q/search-body-solarium [0.1 0.2] 5 {:must [{:key "k" :match {:value "v"}}]})
         {:vector [0.1 0.2] :limit 5 :with_payload true
          :filter {:must [{:key "k" :match {:value "v"}}]}})
  (check "collection-body-384" (q/collection-body 384)
         {:vectors {:size 384 :distance "Cosine"}})
  (check "collection-body-768" (q/collection-body 768)
         {:vectors {:size 768 :distance "Cosine"}})
  (check "upsert-body" (q/upsert-body "id-1" [0.1 0.2] {:text "hello"})
         {:points [{:id "id-1" :vector [0.1 0.2] :payload {:text "hello"}}]})
  (check "delete-body" (q/delete-body "id-1")
         {:points_selector {:ids ["id-1"]}})
  # --- ranking (D2) ---
  (check "rank-results"
         (q/rank-results [{:id "a" :score 0.5} {:id "b" :score 0.9} {:id "c" :score 0.7}])
         [{:id "b" :score 0.9} {:id "c" :score 0.7} {:id "a" :score 0.5}])
  (check "rank-results-empty" (q/rank-results []) [])
  # --- search-points with a stub fetch (D1) ---
  (let [seen @[]
        stub-fetch (fn [url headers body]
                     (array/push seen {:url url :headers headers :body body})
                     {:ok true :status 200
                      :json {:result [{:id "p1" :score 0.9 :payload {:text "a"}}
                                      {:id "p2" :score 0.7 :payload {:text "b"}}]}})
        cfg {:qdrant-url "http://localhost:6333" :qdrant-key "test-key"}
        resp (q/search-points stub-fetch cfg "my-coll" [0.1 0.2 0.3] 3 5 nil)]
    (check "search-points-response" resp
           {:result [{:id "p1" :score 0.9 :payload {:text "a"}}
                     {:id "p2" :score 0.7 :payload {:text "b"}}]})
    (let [req (get seen 0)]
      (check "search-points-url" (get req :url)
             "http://localhost:6333/collections/my-coll/points/search")
      (check "search-points-api-key" (get (get req :headers) "api-key") "test-key")
      (check "search-points-body" (get req :body)
             {:vector [0.1 0.2 0.3] :limit 5 :filter nil})))
  # --- dimension mismatch is caught before any request (D3) ---
  (let [called @[false]
        stub-fetch (fn [url headers body] (put called 0 true) {:ok true :json {}})]
    (check-err "search-dim-mismatch"
               (fn [] (q/search-points stub-fetch {:qdrant-url "http://x" :qdrant-key "k"}
                                       "c" [0.1 0.2] 3 5 nil))
               "dimension mismatch")
    (check "search-dim-mismatch-no-request" (get called 0) false))
  # --- non-ok response throws (D5) ---
  (let [stub-fetch (fn [url headers body] {:ok false :status 404 :json nil})]
    (check-err "search-qdrant-error"
               (fn [] (q/search-points stub-fetch {:qdrant-url "http://x" :qdrant-key "k"}
                                       "c" [0.1 0.2 0.3] 3 5 nil))
               "Qdrant error: 404"))
  (check "snapkitty-dim" q/snapkitty-dim 384)
  (check "solarium-dim" q/solarium-dim 768)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
