; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; writeback.clj -- Append verified results to the OWL graph.
;;
;; A verified candidate gets two things written back:
;;   1. its independentStatus flips to VERIFIED;
;;   2. a SEAL receipt individual is added, carrying the verification
;;      standard: candidate ID, compiler hash, WASM module hash, input
;;      hash, numerical results, tolerance, and independent verdict.
;; The original verdict is never rewritten -- the receipt is new
;; evidence attached to the candidate, and the reported verdict stands.
;; Writeback is append-only: it inserts triples before </rdf:RDF> and
;; never edits or deletes an existing triple.

(ns zeta-mirror.olsl.writeback
  (:require [clojure.string :as str]))

(def zeta-ns "urn:zeta-mirror:ontology:")
(def rdf-ns "http://www.w3.org/1999/02/22-rdf-syntax-ns#")

(defn- xml-escape
  "Escape text for an XML literal."
  [s]
  (-> (str s)
      (str/replace "&" "&amp;")
      (str/replace "<" "&lt;")
      (str/replace ">" "&gt;")
      (str/replace "\"" "&quot;")))

(defn receipt-id
  "The receipt individual id for a candidate id."
  [candidate-id]
  (str (name candidate-id) "-receipt"))

(defn verification-triples
  "The triples a SEAL writes for CANDIDATE-ID with RECEIPT, where
   RECEIPT is {:compiler-hash :wasm-module-hash :input-hash
   :result :tolerance :verdict}. The candidate's own status triple is
   returned separately, so the caller can see exactly what changes."
  [candidate-id receipt]
  (let [rid (receipt-id candidate-id)]
    {:status-triple
     {:s (str zeta-ns (name candidate-id))
      :p (str zeta-ns "independentStatus")
      :o {:literal "VERIFIED"}}
     :receipt-triples
     [{:s (str zeta-ns rid) :p (str rdf-ns "type")
       :o {:uri (str zeta-ns "VerificationReceipt")}}
      {:s (str zeta-ns rid) :p (str zeta-ns "candidateId")
       :o {:literal (name candidate-id)}}
      {:s (str zeta-ns rid) :p (str zeta-ns "compilerHash")
       :o {:literal (:compiler-hash receipt)}}
      {:s (str zeta-ns rid) :p (str zeta-ns "wasmModuleHash")
       :o {:literal (:wasm-module-hash receipt)}}
      {:s (str zeta-ns rid) :p (str zeta-ns "inputHash")
       :o {:literal (:input-hash receipt)}}
      {:s (str zeta-ns rid) :p (str zeta-ns "result")
       :o {:literal (str (:result receipt))}}
      {:s (str zeta-ns rid) :p (str zeta-ns "tolerance")
       :o {:literal (str (:tolerance receipt))}}
      {:s (str zeta-ns rid) :p (str zeta-ns "independentVerdict")
       :o {:literal (clojure.string/upper-case (name (:verdict receipt)))}}]}))

(defn- prefix-for
  "The XML prefix bound to NAMESPACE-URI in the file text, or nil when
   the file binds it some other way (default namespace, or not at all)."
  [text ns-uri]
  (second (re-find (re-pattern (str "xmlns:([A-Za-z0-9_.-]+)=\""
                                    (java.util.regex.Pattern/quote ns-uri)
                                    "\""))
                   text)))

(defn- split-predicate
  "A predicate URI as [namespace-URI local-name]."
  [p]
  (let [m (re-matches #"(.*[/#:])([^/#:]+)$" p)]
    [(nth m 1) (nth m 2)]))

(defn triple->xml
  "One triple as an RDF/XML description block. PREFIXES maps a
   namespace URI to the XML prefix the file uses for it. rdf:type is
   written with the rdf prefix, never the zeta prefix."
  [prefixes {:keys [s p o]}]
  (let [[ns-uri local] (split-predicate p)
        prefix (get prefixes ns-uri "zm")
        open   (str "<" prefix ":" local)]
    (str "  <rdf:Description rdf:about=\"" (xml-escape s) "\">\n"
         "    " open
         (if (:uri o)
           (str " rdf:resource=\"" (xml-escape (:uri o)) "\" />\n")
           (str ">" (xml-escape (:literal o)) "</" prefix ":" local ">\n"))
         "  </rdf:Description>\n")))

(defn append-verified
  "Append the verification of CANDIDATE-ID with RECEIPT to the OWL
   file at PATH, before the closing </rdf:RDF>. Returns the number of
   triples added. The file is otherwise untouched. The zeta prefix is
   read off the file's own xmlns declarations, so the inserted blocks
   use the prefix the file already uses."
  [path candidate-id receipt]
  (let [{:keys [status-triple receipt-triples]}
        (verification-triples candidate-id receipt)
        triples (cons status-triple receipt-triples)
        text    (slurp path)
        prefixes {rdf-ns  (or (prefix-for text rdf-ns) "rdf")
                  zeta-ns (or (prefix-for text zeta-ns) "zm")}
        block   (str/join (map #(triple->xml prefixes %) triples))]
    (assert (str/includes? text "</rdf:RDF>")
            "not an RDF/XML file: no closing </rdf:RDF>")
    (spit path (str/replace-first text "</rdf:RDF>"
                                   (str block "</rdf:RDF>")))
    (count triples)))
