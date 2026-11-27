; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; evidence-dot.clj -- The evidence-provenance DOT graph, generated
;; from actual runtime state: the OWL (candidate, reported verdict,
;; independent status, reported evidence) plus receipt.edn when the
;; independent oracle has produced one. Emits DOT to stdout; the CLI
;; saves it as graphs/evidence.dot and renders it with Graphviz.
;; Run from the repo root:
;;   java -cp /usr/share/java/clojure.jar clojure.main olsl/evidence-dot.clj

(require '[clojure.java.io :as io]
         '[clojure.edn :as edn]
         '[clojure.string :as str])

(def olsl-dir (.getParent (io/file *file*)))
(def root-dir (.getParent (io/file olsl-dir)))
(def owl-path (str root-dir "/zeta-mirror.owl"))
(def receipt-path (str olsl-dir "/receipt.edn"))

(load-file (str olsl-dir "/owl-reader.clj"))
(load-file (str olsl-dir "/graph-normalizer.clj"))

(defn esc [s]
  (-> (str s)
      (str/replace "\\" "\\\\")
      (str/replace "\"" "\\\"")
      (str/replace "\n" " ")))

(defn short-hash [h]
  (if (and (string? h) (> (count h) 12)) (subs h 0 12) (str h)))

(let [ont (zeta-mirror.olsl.owl-reader/read-ontology owl-path)
      by-subject (:by-subject ont)
      normalized (zeta-mirror.olsl.graph-normalizer/normalize-all by-subject)
      zm-02 (:ZM-02 normalized)
      receipt (when (.exists (io/file receipt-path))
                (edn/read-string (slurp receipt-path)))
      ;; The reported evidence text, from the OWL triples.
      ev-uri (first (for [t (get by-subject "urn:zeta-mirror:ontology:ZM-02")
                          :when (= "urn:zeta-mirror:ontology:hasReportedEvidence" (:p t))]
                      (-> t :o :uri)))
      ev-text (when ev-uri
                (some #(-> % :o :literal)
                      (filter #(= "urn:zeta-mirror:ontology:evidenceText" (:p %))
                              (get by-subject ev-uri []))))]
  (println "digraph evidence {")
  (println "  rankdir=LR;")
  (println "  node [shape=box, style=filled, fillcolor=\"#e8f4f8\", fontname=\"Helvetica\"];")
  (println (str "  candidate [label=\"ZM-02\\n" (:classification zm-02)
                " / epoch " (:epoch zm-02) "\\ndomains: "
                (str/join ", " (map name (:domains zm-02))) "\"];"))
  (println (str "  reported [label=\"reported verdict\\n" (:reported-verdict zm-02)
                "\", fillcolor=\"#fff3cd\"];"))
  (println (str "  independent [label=\"independent status\\n"
                (:verification-state zm-02)
                "\", fillcolor=\"#f8d7da\"];"))
  (when ev-text
    (println (str "  evidence [label=\"reported evidence\\n"
                  (esc (subs ev-text 0 (min 90 (count ev-text)))) "..."
                  "\", fillcolor=\"#d4edda\"];")))
  (when receipt
    (println (str "  receipt [label=\"independent receipt\\nresult "
                  (:result receipt) " / tolerance " (:tolerance receipt)
                  "\\nverdict " (:verdict receipt)
                  "\\ncompiler " (short-hash (:compiler-hash receipt))
                  "\\nwasm " (short-hash (:wasm-module-hash receipt))
                  "\\ninput " (short-hash (:input-hash receipt))
                  "\", fillcolor=\"#d4edda\"];")))
  (println "  candidate -> reported [label=\"hasReportedVerdict\"];")
  (println "  candidate -> independent [label=\"independentStatus\"];")
  (when ev-text
    (println "  candidate -> evidence [label=\"hasReportedEvidence\"];"))
  (when receipt
    (println "  receipt -> candidate [label=\"verifies\", color=\"#28a745\"];")
    (println "  receipt -> independent [label=\"writeback flips to VERIFIED\", color=\"#28a745\"];"))
  (println "}"))
