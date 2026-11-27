; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; graph.clj -- The Clojure driver behind `olsl ingest`, `olsl graph
;; validate`, `olsl graph topo` and `olsl graph inspect <ID>`.
;; Clojure owns semantic graph orchestration, dependency scheduling and
;; evidence management. It reads the OWL with the existing owl-reader,
;; normalizes with graph-normalizer and schedules with dag-scheduler.
;; Run from the repo root:
;;   java -cp /usr/share/java/clojure.jar clojure.main olsl/graph.clj <cmd> [args]
;; Exit 0 only when the command's checks pass.

(require '[clojure.java.io :as io])

(def olsl-dir (.getParent (io/file *file*)))
(def root-dir (.getParent (io/file olsl-dir)))
(def owl-path (str root-dir "/zeta-mirror.owl"))

(load-file (str olsl-dir "/owl-reader.clj"))
(load-file (str olsl-dir "/graph-normalizer.clj"))
(load-file (str olsl-dir "/dag-scheduler.clj"))

(def failed (atom 0))
(defn check [name cond detail]
  (println (str (if cond "PASS" "FAIL") "  " name (when (seq detail) (str " -- " detail))))
  (when-not cond (swap! failed inc)))

(defn load-ontology []
  (let [ont (zeta-mirror.olsl.owl-reader/read-ontology owl-path)
        by-subject (:by-subject ont)
        normalized (zeta-mirror.olsl.graph-normalizer/normalize-all by-subject)
        sched (zeta-mirror.olsl.dag-scheduler/schedule (vals normalized))]
    {:ont ont :by-subject by-subject :normalized normalized :sched sched}))

(defn cmd-ingest []
  (let [{:keys [ont normalized]} (load-ontology)
        edges (zeta-mirror.olsl.dag-scheduler/dependency-edges (vals normalized))]
    (println (str "ingest: " (count (:triples ont)) " triples, "
                  (count normalized) " candidates, "
                  (count edges) " reportedDependsOn edges"))
    (check "ingest: 1494 triples" (= 1494 (count (:triples ont))) "")
    (check "ingest: 16 candidates" (= 16 (count normalized)) "")
    (check "ingest: 10 dependency edges" (= 10 (count edges)) "")))

(defn cmd-validate []
  (let [{:keys [ont normalized sched]} (load-ontology)
        verdicts (frequencies (map :reported-verdict (vals normalized)))
        epochs (set (map :epoch (vals normalized)))
        states (set (map :verification-state (vals normalized)))
        edges (zeta-mirror.olsl.dag-scheduler/dependency-edges (vals normalized))
        zm-02 (:ZM-02 normalized)
        expected-zm-02 {:id :ZM-02 :epoch 12 :domains [:number-theory :semiconductor]
                        :operator :crt :classification :isomorphism
                        :reported-verdict :admit :verification-state :pending
                        :dependencies [] :assumptions [:pairwise-coprime :bounded-inputs]}]
    (check "validate: 1494 triples" (= 1494 (count (:triples ont)))
           (str (count (:triples ont)) " triples"))
    (check "validate: 16 candidates" (= 16 (count normalized)) "")
    (check "validate: every candidate is epoch 12" (= #{12} epochs) (str epochs))
    (check "validate: every candidate is independently NOT_VERIFIED"
           (= #{:pending} states) (str states))
    (check "validate: reported verdicts are ADMIT 10, REJECT 3, UNRESOLVED 3"
           (= {:admit 10 :reject 3 :unresolved 3} verdicts) (str verdicts))
    (check "validate: 10 dependency edges" (= 10 (count edges)) "")
    (check "validate: ZM-02 normalizes to the expected EDN map" (= expected-zm-02 zm-02)
           (str zm-02))
    (check "validate: 8 candidates order cleanly" (= 8 (count (:order sched)))
           (str "order: " (:order sched)))
    (check "validate: the 3 cycles block 8 candidates"
           (= #{:ZM-01 :ZM-06 :ZM-03 :ZM-08 :ZM-05 :ZM-09 :ZM-14 :ZM-16}
              (first (:cycles sched)))
           (str "blocked: " (first (:cycles sched))))
    (check "validate: no unresolved dependencies" (empty? (:unresolved sched))
           (str (:unresolved sched)))))

(defn cmd-topo []
  (let [{:keys [sched]} (load-ontology)]
    (println (str "topo order (" (count (:order sched)) "): " (pr-str (:order sched))))
    (println (str "blocked by cycles (" (count (first (:cycles sched))) "): "
                  (pr-str (sort (first (:cycles sched))))))
    (println (str "unresolved dependencies: " (pr-str (:unresolved sched))))
    (when (seq (:unresolved sched)) (swap! failed inc))))

(defn cmd-inspect [id]
  (let [{:keys [normalized]} (load-ontology)
        kw (keyword id)
        c (get normalized kw)]
    (if (nil? c)
      (do (println (str "inspect: no candidate " id))
          (System/exit 1))
      (do (println (str "candidate " id ":"))
          (println (pr-str c))
          (println (str "domains: " (pr-str (:domains c))))
          (println (str "classification: " (:classification c)))
          (println (str "reported verdict: " (:reported-verdict c)))
          (println (str "independent status: " (:verification-state c)))
          (println (str "dependencies: " (pr-str (:dependencies c))))
          (println (str "assumptions: " (pr-str (:assumptions c))))))))

(let [args *command-line-args*
      cmd (first args)]
  (cond
    (= cmd "ingest") (cmd-ingest)
    (= cmd "validate") (cmd-validate)
    (= cmd "topo") (cmd-topo)
    (= cmd "inspect") (cmd-inspect (second args))
    :else (do (println "usage: graph.clj ingest|validate|topo|inspect <ID>")
              (System/exit 2)))
  (System/exit (if (zero? @failed) 0 1)))
