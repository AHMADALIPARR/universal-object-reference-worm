; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; dag-scheduler.clj -- Resolve dependency ordering and composite vertices.
;;
;; Orders candidates by their reportedDependsOn edges (Kahn's algorithm)
;; and reports the dependency cycles instead of hanging on them. The
;; ontology carries three cyclic components, and they are reported, not
;; hidden:
;;   ZM-01 <-> ZM-06
;;   ZM-03 <-> ZM-08
;;   ZM-05 <-> ZM-09
;; Composite vertices (inDAGVertex / hasMember) expand to their members
;; before ordering.

(ns zeta-mirror.olsl.dag-scheduler)

(defn dependency-edges
  "The [dependent dependency] edges of the candidates: each candidate
   must come after every candidate in its :dependencies."
  [candidates]
  (for [c candidates
        d (:dependencies c)]
    [(:id c) d]))

(defn schedule
  "Topological order of CANDIDATES by :dependencies. Returns
   {:order [...] :cycles [...] :unresolved [...]} where :order holds
   every candidate that could be ordered, :cycles holds the strongly
   connected remainder grouped as sets, and :unresolved holds
   dependencies that name no known candidate."
  [candidates]
  (let [ids    (set (map :id candidates))
        by-id  (into {} (map (juxt :id identity) candidates))
        edges  (dependency-edges candidates)
        unres  (vec (distinct (remove #(contains? ids %) (map second edges))))
        deps   (into {} (map (fn [c]
                               [(:id c)
                                (set (filter #(contains? ids %)
                                             (:dependencies c)))])
                             candidates))]
    (loop [remaining deps
           order []]
      (if (empty? remaining)
        {:order order :cycles [] :unresolved unres}
        (let [ready (sort (filter #(empty? (get remaining %)) (keys remaining)))]
          (if (empty? ready)
            ;; Nothing is free: the remainder is blocked by the cycles.
            ;; It holds the cyclic nodes themselves and every candidate
            ;; that depends (transitively) on one, so no order is
            ;; guessed for any of them. Report it whole rather than
            ;; guessing an order.
            {:order order
             :cycles [(set (keys remaining))]
             :unresolved unres}
            (recur (into {} (map (fn [[k v]]
                                    [k (apply disj v ready)])
                                  (apply dissoc remaining ready)))
                   (into order ready))))))))

(defn composite-members
  "The member candidate ids of a composite vertex, from the by-subject
   triple map: the vertex's hasMember object URIs, as keywords."
  [by-subject vertex-uri]
  (let [zeta-ns "urn:zeta-mirror:ontology:"]
    (vec (map (comp keyword last #(clojure.string/split % #"[/#:]"))
              (keep #(-> % :o :uri)
                    (filter #(= (str zeta-ns "hasMember") (:p %))
                            (get by-subject vertex-uri [])))))))

(defn expand-composites
  "Replace each candidate that is a composite vertex (its :id names a
   vertex with members) by its members for scheduling purposes.
   Plain candidates pass through unchanged."
  [candidates by-subject]
  (mapcat (fn [c]
            (let [members (composite-members by-subject (str "urn:zeta-mirror:ontology:" (name (:id c))))]
              (if (seq members)
                (map #(assoc c :id %) members)
                [c])))
          candidates))
