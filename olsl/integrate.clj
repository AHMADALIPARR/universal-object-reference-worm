; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; integrate.clj -- The Clojure half of the end-to-end oracle
;; integration. Reads the receipt that `olsl.sh evidence export`
;; wrote (receipt.edn), appends it to a COPY of the ontology with
;; writeback/append-verified, and re-reads the copy to prove the
;; status triple and the receipt triples landed. The original OWL
;; is never written. Run from the repo root, after evidence export:
;;   java -cp /usr/share/java/clojure.jar clojure.main olsl/integrate.clj
;; Exit 0 only when every check passes.

(require '[clojure.java.io :as io]
         '[clojure.edn :as edn])
(import '(java.nio.file Files Paths StandardCopyOption)
        '(java.security MessageDigest))

(def olsl-dir (.getParent (io/file *file*)))
(def root-dir (.getParent (io/file olsl-dir)))
(def owl-path (str root-dir "/zeta-mirror.owl"))
(def receipt-path (str olsl-dir "/receipt.edn"))

(load-file (str olsl-dir "/owl-reader.clj"))
(load-file (str olsl-dir "/writeback.clj"))

(def results (atom []))
(defn check
  ([name cond] (check name cond ""))
  ([name cond detail]
   (swap! results conj {:name name :ok (boolean cond)})
   (println (str (if cond "PASS" "FAIL") "  " name (when (seq detail) (str " -- " detail))))))
(defn sha256 [path]
  (let [md (MessageDigest/getInstance "SHA-256")]
    (.update md (Files/readAllBytes (.toPath (io/file path))))
    (apply str (map #(format "%02x" %) (.digest md)))))

;; --- 1. the receipt, from the oracle ---
(def receipt (edn/read-string (slurp receipt-path)))
(check "integrate: receipt names ZM-02" (= :ZM-02 (:candidate-id receipt)))
(check "integrate: oracle verdict is :pass" (= :pass (:verdict receipt)))
(check "integrate: receipt result is 1111111110" (= 1111111110 (:result receipt)))
(check "integrate: tolerance is 0 (exact integer CRT)" (= 0 (:tolerance receipt)))
(check "integrate: receipt carries all three hashes"
       (and (string? (:compiler-hash receipt))
            (string? (:wasm-module-hash receipt))
            (string? (:input-hash receipt))))

;; --- 2. append it to a copy, verify the copy, leave the original alone ---
(def tmp-owl (str (System/getProperty "java.io.tmpdir") "/zeta-mirror-integration.owl"))
(Files/copy (.toPath (io/file owl-path)) (.toPath (io/file tmp-owl))
            (into-array StandardCopyOption [StandardCopyOption/REPLACE_EXISTING]))
(def owl-sha-before (sha256 owl-path))
(def added (zeta-mirror.olsl.writeback/append-verified
             tmp-owl (:candidate-id receipt) (dissoc receipt :candidate-id)))
(check "integrate: 9 triples appended (1 status + 8 receipt)" (= 9 added))
(check "integrate: the original OWL is untouched" (= owl-sha-before (sha256 owl-path)))
(def ont2 (zeta-mirror.olsl.owl-reader/read-ontology tmp-owl))
(check "integrate: copy now has 1503 triples" (= 1503 (count (:triples ont2)))
       (str (count (:triples ont2)) " triples"))
(def receipt-triples
  (filter #(= "urn:zeta-mirror:ontology:ZM-02-receipt" (:s %)) (:triples ont2)))
(check "integrate: receipt individual has 8 triples" (= 8 (count receipt-triples)))
(check "integrate: receipt carries the oracle's wasm module hash"
       (some #(and (= "urn:zeta-mirror:ontology:wasmModuleHash" (:p %))
                   (= (:wasm-module-hash receipt) (-> % :o :literal)))
             receipt-triples))
(check "integrate: receipt carries the oracle's verdict"
       (some #(and (= "urn:zeta-mirror:ontology:independentVerdict" (:p %))
                   (= "PASS" (-> % :o :literal)))
             receipt-triples))
(check "integrate: status triple flips to VERIFIED"
       (some #(and (= "urn:zeta-mirror:ontology:ZM-02" (:s %))
                   (= "urn:zeta-mirror:ontology:independentStatus" (:p %))
                   (= "VERIFIED" (-> % :o :literal)))
             (:triples ont2)))
(io/delete-file tmp-owl true)

;; --- summary ---
(let [failed (filter (complement :ok) @results)]
  (println (str "\n" (- (count @results) (count failed)) "/" (count @results) " checks passed, " (count failed) " failed."))
  (when (seq failed)
    (doseq [f failed] (println (str "  FAILED: " (:name f)))))
  (System/exit (if (empty? failed) 0 1)))
