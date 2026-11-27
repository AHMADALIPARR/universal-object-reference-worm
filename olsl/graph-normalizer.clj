; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; graph-normalizer.clj -- Convert RDF into immutable EDN structures.
;;
;; Takes the triples from owl-reader and builds the candidate EDN maps
;; the Clojure plane works on. The worked example is ZM-02: normalizing
;; the zeta-mirror.owl triples for ZM-02 must produce exactly
;;
;;   {:id :ZM-02
;;    :epoch 12
;;    :domains [:number-theory :semiconductor]
;;    :operator :crt
;;    :classification :isomorphism
;;    :reported-verdict :admit
;;    :verification-state :pending
;;    :dependencies []
;;    :assumptions [:pairwise-coprime]}
;;
;; The OWL properties behind each key (verified against the file):
;;   :id                 rdfs:label / candidateId
;;   :epoch              zm:epoch
;;   :domains            zm:firstDomain + zm:secondDomain, resolved
;;                       through the domain individuals' zm:domainCode
;;   :operator           derived from zm:formalExpression and
;;                       zm:reproductionMethod (see operator-from-text)
;;   :classification     zm:hasClassification (ISOMORPHISM -> :isomorphism)
;;   :reported-verdict   zm:hasReportedVerdict (ADMIT -> :admit)
;;   :verification-state zm:independentStatus (NOT_VERIFIED -> :pending)
;;   :dependencies       zm:reportedDependsOn
;;   :assumptions        zm:assumption -- the OWL lists two for ZM-02,
;;                       so the normalizer carries both:
;;                       [:pairwise-coprime :bounded-inputs]. The
;;                       example map above shows the first alone.

(ns zeta-mirror.olsl.graph-normalizer
  (:require [clojure.string :as str]))

(def zeta-ns "urn:zeta-mirror:ontology:")

(def domain-codes
  "Domain code -> EDN keyword. Only the codes seen in the ontology so
   far are mapped; anything else falls back to :domain-<code>."
  {"02" :number-theory
   "18" :semiconductor})

(def assumption-text
  "Assumption text -> EDN keyword. Unmapped text is kept as its string."
  {"Pairwise coprime moduli m_i" :pairwise-coprime
   "Inputs bounded within dynamic range M = prod m_i" :bounded-inputs})

(def operator-words
  "Words in the formal expression / reproduction method -> operator."
  {"crt" :crt
   "chinese remainder" :crt
   "fisher" :fisher-rao
   "mps" :mps
   "entanglement" :entanglement})

(defn- local
  "The last segment of a URI."
  [uri]
  (last (str/split uri #"[/#:]")))

(defn- lower-kw
  "A URI or token lowercased as a keyword."
  [x]
  (keyword (str/lower-case (local (str x)))))

(defn- triples-for
  "The triples of SUBJECT with predicate PRED from the by-subject map."
  [by-subject subject pred]
  (filter #(= (str zeta-ns pred) (:p %))
          (get by-subject subject [])))

(defn- literal
  "The literal of the first triple of SUBJECT with predicate PRED."
  [by-subject subject pred]
  (some-> (first (triples-for by-subject subject pred)) :o :literal))

(defn- uri-objects
  "The object URIs of SUBJECT's triples with predicate PRED."
  [by-subject subject pred]
  (keep #(-> % :o :uri) (triples-for by-subject subject pred)))

(defn operator-from-text
  "The operator named by a formal expression or reproduction method,
   or nil when none is named."
  [text]
  (when text
    (let [t (str/lower-case text)]
      (some (fn [[word op]]
              (when (str/includes? t word) op))
            operator-words))))

(defn normalize-candidate
  "The EDN map for the candidate at SUBJECT-URI, resolved against the
   full by-subject map (needed for domain codes)."
  [by-subject subject-uri]
  (let [triples (get by-subject subject-uri [])
        label   (some-> (first (filter #(= (str "http://www.w3.org/2000/01/rdf-schema#label") (:p %)) triples))
                        :o :literal)
        domains (for [pred ["firstDomain" "secondDomain"]
                      :let [d (first (uri-objects by-subject subject-uri pred))]
                      :when d
                      :let [code (literal by-subject d "domainCode")]
                      :when code]
                  (get domain-codes code (keyword (str "domain-" code))))
        formal  (literal by-subject subject-uri "formalExpression")
        repro   (literal by-subject subject-uri "reproductionMethod")
        verdict (first (uri-objects by-subject subject-uri "hasReportedVerdict"))
        classif (first (uri-objects by-subject subject-uri "hasClassification"))
        status  (literal by-subject subject-uri "independentStatus")]
    {:id                 (keyword (or label (local subject-uri)))
     :epoch              (some-> (literal by-subject subject-uri "epoch")
                                (Long/parseLong))
     :domains            (vec domains)
     :operator           (or (operator-from-text formal)
                             (operator-from-text repro))
     :classification     (lower-kw classif)
     :reported-verdict   (lower-kw verdict)
     :verification-state (case status
                           "NOT_VERIFIED" :pending
                           "VERIFIED" :verified
                           :unknown)
     :dependencies       (vec (map (comp keyword local)
                                   (uri-objects by-subject subject-uri "reportedDependsOn")))
     :assumptions        (vec (map #(get assumption-text % %)
                                   (keep #(-> % :o :literal)
                                         (triples-for by-subject subject-uri "assumption"))))}))

(defn candidate-uris
  "The URIs of the individuals typed as Candidates."
  [by-subject]
  (for [[s triples] by-subject
        :when (some #(and (= (str "http://www.w3.org/1999/02/22-rdf-syntax-ns#type") (:p %))
                          (= (str zeta-ns "Candidate") (-> % :o :uri)))
                    triples)]
    s))

(defn normalize-all
  "All candidates in the ontology as EDN maps, keyed by candidate id."
  [by-subject]
  (into {} (map (fn [uri]
                  (let [c (normalize-candidate by-subject uri)]
                    [(:id c) c]))
                (candidate-uris by-subject))))
