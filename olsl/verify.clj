; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only

;; verify.clj -- Execute the Clojure side of the OLSL bridge and check
;; it against the ontology. Run from the repo root:
;;   java -cp /usr/share/java/clojure.jar clojure.main olsl/verify.clj
;; (Debian clojure 1.11.1; no other dependencies. Loads the namespaces
;; by file, so no classpath layout is assumed.)
;; Exit 0 only when every check passes.

(require '[clojure.java.io :as io]
         '[clojure.string :as str])
(import '(java.nio.file Files Paths StandardCopyOption)
        '(java.security MessageDigest))

(def olsl-dir (.getParent (io/file *file*)))
(def root-dir (.getParent (io/file olsl-dir)))
(def owl-path (str root-dir "/zeta-mirror.owl"))
(def lisp-path (str olsl-dir "/zeta-zeros.lisp"))
(def wasm-path (str olsl-dir "/zeta-zeros.wasm"))

(load-file (str olsl-dir "/owl-reader.clj"))
(load-file (str olsl-dir "/graph-normalizer.clj"))
(load-file (str olsl-dir "/dag-scheduler.clj"))
(load-file (str olsl-dir "/wasm-abi.clj"))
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
(defn bytes-contain? [^bytes hay ^bytes needle]
  (loop [i 0]
    (cond
      (> (+ i (alength needle)) (alength hay)) false
      (java.util.Arrays/equals hay i (+ i (alength needle)) needle 0 (alength needle)) true
      :else (recur (inc i)))))

;; --- 1. read the ontology ---
(def ont (zeta-mirror.olsl.owl-reader/read-ontology owl-path))
(check "owl-reader: 1494 triples" (= 1494 (count (:triples ont)))
       (str (count (:triples ont)) " triples"))
(def by-subject (:by-subject ont))
(check "owl-reader: 16 candidates" (= 16 (count (zeta-mirror.olsl.graph-normalizer/candidate-uris by-subject))))

;; --- 2. normalize ZM-02 ---
(def normalized (zeta-mirror.olsl.graph-normalizer/normalize-all by-subject))
(def zm-02 (:ZM-02 normalized))
(def expected-zm-02
  {:id :ZM-02
   :epoch 12
   :domains [:number-theory :semiconductor]
   :operator :crt
   :classification :isomorphism
   :reported-verdict :admit
   :verification-state :pending
   :dependencies []
   :assumptions [:pairwise-coprime :bounded-inputs]})
(check "graph-normalizer: ZM-02 normalizes to the expected EDN map" (= expected-zm-02 zm-02)
       (str zm-02))
(check "graph-normalizer: 16 candidates normalized" (= 16 (count normalized)))

;; --- 3. schedule ---
(def sched (zeta-mirror.olsl.dag-scheduler/schedule (vals normalized)))
(check "dag-scheduler: 8 candidates order cleanly"
       (= 8 (count (:order sched)))
       (str "order: " (:order sched)))
(check "dag-scheduler: the 3 cycles block 8 candidates (cycles + dependents)"
       (= #{:ZM-01 :ZM-06 :ZM-03 :ZM-08 :ZM-05 :ZM-09 :ZM-14 :ZM-16}
          (first (:cycles sched)))
       (str "blocked: " (first (:cycles sched))))
(check "dag-scheduler: no unresolved dependencies" (empty? (:unresolved sched)))

;; --- 4. marshal the zeros, compare with the wasm data segment ---
(def zero-strings
  (map #(Double/parseDouble %) (re-seq #"\d+\.\d+(?=d0)" (slurp lisp-path))))
(check "wasm-abi: ten zeros read out of the defparameter" (= 10 (count zero-strings)))
(def zero-bytes (zeta-mirror.olsl.wasm-abi/marshal-zeros (vec zero-strings)))
(check "wasm-abi: marshal-zeros is 80 bytes" (= 80 (alength zero-bytes)))
(def wasm-bytes (Files/readAllBytes (.toPath (io/file wasm-path))))
(check "wasm-abi: the wasm module carries exactly those 80 bytes"
       (bytes-contain? wasm-bytes zero-bytes))
(def roundtrip (zeta-mirror.olsl.wasm-abi/read-f64s zero-bytes 0 10))
(check "wasm-abi: f64 round-trip is exact" (= (vec zero-strings) roundtrip))

;; --- 5. writeback, on a copy only ---
(def tmp-owl (str (System/getProperty "java.io.tmpdir") "/zeta-mirror-writeback-test.owl"))
(Files/copy (.toPath (io/file owl-path)) (.toPath (io/file tmp-owl))
            (into-array StandardCopyOption [StandardCopyOption/REPLACE_EXISTING]))
(def owl-sha-before (sha256 owl-path))
(def receipt {:compiler-hash "test-compiler"
              :wasm-module-hash "test-wasm"
              :input-hash "test-input"
              :result 1111111110
              :tolerance 0
              :verdict :pass})
(def added (zeta-mirror.olsl.writeback/append-verified tmp-owl :ZM-02 receipt))
(check "writeback: 9 triples appended (1 status + 8 receipt)" (= 9 added))
(check "writeback: the original OWL is untouched" (= owl-sha-before (sha256 owl-path)))
(def ont2 (zeta-mirror.olsl.owl-reader/read-ontology tmp-owl))
(check "writeback: copy now has 1503 triples" (= 1503 (count (:triples ont2)))
       (str (count (:triples ont2)) " triples"))
(def receipt-triples
  (filter #(= "urn:zeta-mirror:ontology:ZM-02-receipt" (:s %)) (:triples ont2)))
(check "writeback: receipt individual has 8 triples" (= 8 (count receipt-triples)))
(check "writeback: status triple flips to VERIFIED"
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
