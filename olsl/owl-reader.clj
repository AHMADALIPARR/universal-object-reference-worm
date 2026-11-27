; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; owl-reader.clj -- Deserialize RDF triples and ontology relationships.
;;
;; Parses an OWL/RDF-XML file with the JDK DOM parser only (no external
;; dependencies) and returns the triples as data:
;;   {:s "<subject URI>" :p "<predicate URI>" :o {:uri "<object URI>"}}
;;   {:s "<subject URI>" :p "<predicate URI>" :o {:literal "..."}}
;;   {:s "<subject URI>" :p "<predicate URI>" :o {:literal "..." :datatype "<datatype URI>"}}
;; Predicates and classes resolve to full namespace URIs, so the reader
;; does not depend on the XML prefix the file happens to use.

(ns zeta-mirror.olsl.owl-reader
  (:import (javax.xml.parsers DocumentBuilderFactory)
           (org.w3c.dom Document Element Node NodeList)))

(def rdf-ns "http://www.w3.org/1999/02/22-rdf-syntax-ns#")
(def rdfs-ns "http://www.w3.org/2000/01/rdf-schema#")
(def owl-ns "http://www.w3.org/2002/07/owl#")
(def zeta-ns "urn:zeta-mirror:ontology:")

(defn- node-seq
  "A NodeList as a lazy seq of Nodes."
  [^NodeList nl]
  (map #(.item nl %) (range (.getLength nl))))

(defn- child-elements
  "The child Elements of an Element."
  [^Element el]
  (filter #(= Node/ELEMENT_NODE (.getNodeType %))
          (node-seq (.getChildNodes el))))

(defn- qname
  "The full URI of an element: namespace URI + local name."
  [^Element el]
  (str (.getNamespaceURI el) (.getLocalName el)))

(defn- subject-of
  "The subject URI of a description element: rdf:about, rdf:ID or
   rdf:nodeID, in that order. Returns nil when there is none."
  [^Element el]
  (or (let [v (.getAttributeNS el rdf-ns "about")]
        (when (seq v) v))
      (let [v (.getAttributeNS el rdf-ns "ID")]
        (when (seq v) (str "#" v)))
      (let [v (.getAttributeNS el rdf-ns "nodeID")]
        (when (seq v) (str "_:" v)))))

(defn- object-of
  "The object of a property element: an rdf:resource URI, an
   rdf:nodeID blank node (\"_:\" + the id), a typed literal, or plain
   literal text. Whitespace-only text is nil."
  [^Element el]
  (let [res (.getAttributeNS el rdf-ns "resource")
        nid (.getAttributeNS el rdf-ns "nodeID")
        dt  (.getAttributeNS el rdf-ns "datatype")
        txt (.getTextContent el)]
    (cond
      (seq res) {:uri res}
      (seq nid) {:uri (str "_:" nid)}
      (seq dt)  {:literal txt :datatype dt}
      (seq (clojure.string/trim txt)) {:literal (clojure.string/trim txt)}
      :else nil)))

(defn- element-triples
  "The triples carried by one description element: one per child
   property element, plus the rdf:type triple from the element name."
  [^Element el]
  (let [s (subject-of el)]
    (when s
      (concat
        ;; The element itself types the subject (owl:NamedIndividual,
        ;; rdf:Description carries no type; owl:Class and friends do).
        (when (not= (qname el) (str rdf-ns "Description"))
          [{:s s :p (str rdf-ns "type") :o {:uri (qname el)}}])
        (keep (fn [^Element child]
                (when-let [o (object-of child)]
                  {:s s :p (qname child) :o o}))
              (child-elements el))))))

(defn read-triples
  "Parse the OWL file at PATH and return the vector of triples."
  [path]
  (let [factory (doto (DocumentBuilderFactory/newInstance)
                  (.setNamespaceAware true))
        builder (.newDocumentBuilder factory)
        ^Document doc (.parse builder (java.io.File. ^String path))
        root (.getDocumentElement doc)]
    (vec (mapcat element-triples (child-elements root)))))

(defn triples-by-subject
  "Triples grouped by subject: {subject-URI [triple ...]}."
  [triples]
  (group-by :s triples))

(defn read-ontology
  "Parse the OWL file at PATH and return
   {:triples [...] :by-subject {subject-URI [triple ...]}}."
  [path]
  (let [triples (read-triples path)]
    {:triples triples
     :by-subject (triples-by-subject triples)}))
