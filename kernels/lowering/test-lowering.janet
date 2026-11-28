# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/test-lowering.janet — tests for the native
# Janet lowering pipeline (xml.janet, owl-lower.janet,
# wasm-build.janet).
#
# References:
#  R1 — the original Python lower.py (231 lines) and Node
#       build.mjs, read in full. The Janet lowering must
#       produce the same VALUES as lower.py and the same
#       BYTES as build.mjs.
#  R2 — the committed artifacts: kernels/data/graph-data.janet
#       (the Janet data file the lowerer emits; same values
#       element-for-element as the retired olsl/graph-data.ts),
#       olsl/zeta-zeros.wasm (215 bytes, sha256 79387f5e...),
#       olsl/zeta-zeros.wat.
#
# The test parses kernels/data/graph-data.janet (the committed
# lowering output) and compares every value element-for-element
# against a fresh lowering of the OWL (exact double equality,
# not approximate). The WASM output is compared byte-for-byte
# against the committed module.
#
# Run: janet test-lowering.janet   (from kernels/lowering/).
# Exits 0 when all checks pass, 1 otherwise.

(import ./xml :as xml)
(import ./owl-lower :as lower)
(import ./wasm-build :as wb)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn- deep= [a b]
  # Value equality for indexed collections (arrays AND
  # tuples): Janet's = is identity for arrays, so compare
  # element-wise. Falls back to = for scalars.
  (cond (and (indexed? a) (indexed? b))
        (and (= (length a) (length b))
             (all (fn [i] (deep= (get a i) (get b i))) (range (length a))))
        (= a b)))

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got:")
        (pp got)
        (print "  want:")
        (pp want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok)
             (or (= want-substr "") (string/find want-substr res)))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn check-matrix [name got want]
  # Element-for-element exact equality of nested arrays.
  (var ok true)
  (when (not= (length got) (length want)) (set ok false))
  (each [i row] (pairs got)
    (when (and ok (not= (length row) (length (get want i)))) (set ok false))
    (each [j v] (pairs row)
      (when (and ok (not= v (get (get want i) j))) (set ok false))))
  (if ok
    (do (++ passed) (print "PASS " name))
    (do (++ failed)
        (print "FAIL " name " — matrices differ")
        (print "  got:  " got)
        (print "  want: " want))))

(defn main [& args]
  (let [owl-path "../../zeta-mirror.owl"
        wasm-path "../../olsl/zeta-zeros.wasm"
        wat-path "../../olsl/zeta-zeros.wat"
        lisp-path "../../olsl/zeta-zeros.lisp"]

    # --- 1. XML parser on the real OWL ---
    (let [root (xml/parse-file owl-path)
          descs (xml/find-all root "rdf:Description")]
      (check "xml-root-tag" (get root :tag) "rdf:RDF")
      (check "xml-description-count" (length descs) 236)
      (check "xml-triple-count"
             (reduce + 0 (map (fn [d] (length (get d :children))) descs))
             1494)
      # Entity decoding: a formalExpression containing &lt;=.
      (let [zm05 (first (filter (fn [d] (= (get (get d :attrs) "rdf:about")
                                           "urn:zeta-mirror:ontology:ZM-05"))
                                descs))]
        (check "xml-entity-decode"
               (string/find "<=" (or (xml/child-text zm05 "zm:formalExpression") ""))
               12)))

    # --- 2. Lowering values match the committed Janet data file exactly ---
    # The file is (def name literal) forms; parse them and take
    # the literal values directly (no dofile env juggling).
    (let [lowered (lower/lower-owl owl-path)
          forms (parse-all (slurp "../data/graph-data.janet"))
          emitted (tabseq [f :in forms] (get f 1) (get f 2))]
      (check "lower-candidate-count" (length (get lowered :candidate-ids)) 16)
      (check "lower-edge-count" (get lowered :edges) 10)
      (check "lower-candidate-ids"
             (get lowered :candidate-ids) (get emitted 'candidate-ids))
      (check "lower-reported-verdicts"
             (get lowered :reported-verdicts) (get emitted 'reported-verdicts))
      (check "lower-independent-statuses"
             (get lowered :independent-statuses) (get emitted 'independent-statuses))
      (check-matrix "lower-adjacency"
                    (get lowered :adjacency) (get emitted 'adjacency))
      (check-matrix "lower-fitness"
                    (get lowered :fitness) (get emitted 'fitness))
      (check "lower-recomputed-f"
             (get lowered :recomputed-f) (get emitted 'recomputed-f))
      (check "lower-score-residual"
             (get lowered :score-residual) (get emitted 'score-residual))
      (check-matrix "lower-seed-matrix"
                    (get lowered :seed-matrix) (get emitted 'seed-matrix))
      (check-matrix "lower-seed-table"
                    (get lowered :seed-table) (get emitted 'seed-table))
      # Spot values from the OWL (independent of the data file).
      (check "lower-zm02-fitness"
             (get (get (get lowered :fitness) 1) 6) 0.955491)
      (check "lower-zm02-seed-gamma"
             (get (get (get lowered :seed-matrix) 1) 0) 21.0220396388)
      (check "lower-seed-table-first"
             (get (get (get lowered :seed-table) 0) 0) 14.1347251417))

    # --- 3. f64 encoding is bit-exact ---
    (check "f64-zero-0" (wb/f64-le-bytes 14.1347251417)
           [0xd7 0x19 0x9b 0xb1 0xfa 0x44 0x2c 0x40])
    (check "f64-zero-1" (wb/f64-le-bytes 21.0220396388)
           [0x95 0xdc 0xc7 0x63 0xa4 0x05 0x35 0x40])
    (check "f64-zero-9" (wb/f64-le-bytes 49.7738324777)
           [0xee 0x26 0x50 0xf1 0x0c 0xe3 0x48 0x40])
    (check "f64-zero" (wb/f64-le-bytes 0.0) [0 0 0 0 0 0 0 0])

    # --- 4. WASM output byte-identical to the committed module ---
    (let [zeros (wb/read-zeros (slurp lisp-path))
          wasm (wb/build-wasm zeros)
          committed (slurp wasm-path)]
      (check "wasm-length" (length wasm) 215)
      # slurp returns a buffer; compare as strings (the
      # sha256 check below independently confirms the bytes).
      (check "wasm-bytes-identical" (string wasm) (string committed))
      (check "wasm-sha256" (crypto/sha256 (string wasm))
             "79387f5eda6f501eaf3a720f5f2a479106881d8951f82836dd8b0d1edb2d93e2")
      (check "wasm-emitted-identical"
             (string (slurp "../data/zeta-zeros.wasm")) (string committed))
      # The .wat module body matches the committed .wat exactly
      # (only the generator header comment differs).
      (let [committed-wat (slurp wat-path)
            emitted-wat (slurp "../data/zeta-zeros.wat")
            body (fn [t]
                   (let [lines (string/split "\n" t)
                         i (do (var k 0)
                               (while (not= (get lines k) "(module")
                                 (++ k))
                               k)]
                     (string/join (array/slice lines i) "\n")))]
        (check "wat-body-identical" (body emitted-wat) (body committed-wat))))

    # --- 5. Negative tests: malformed XML fails ---
    (check-err "xml-mismatched-close"
               (fn [] (xml/parse-xml "<a><b></a></b>"))
               "does not match")
    (check-err "xml-unterminated-element"
               (fn [] (xml/parse-xml "<a><b>text"))
               "unterminated")
    (check-err "xml-junk-after-root"
               (fn [] (xml/parse-xml "<a/> junk"))
               "junk after root")
    (check-err "xml-no-root"
               (fn [] (xml/parse-xml "just text, no tags"))
               "no root element")
    (check-err "xml-bad-entity"
               (fn [] (xml/parse-xml "<a>&nosuch;</a>"))
               "unknown entity")
    (check-err "xml-unterminated-attr"
               (fn [] (xml/parse-xml "<a b=\"unterminated>"))
               "unterminated attribute value")
    (check-err "lower-missing-file"
               (fn [] (lower/lower-owl "no-such-file.owl"))
               "")
    (check-err "wasm-bad-defparameter"
               (fn [] (wb/read-zeros "(defparameter *other* #(1.0d0))"))
               "not found")
    (check-err "wasm-wrong-zero-count"
               (fn [] (wb/read-zeros "(defparameter *zeta-zeros* #(1.0d0 2.0d0))"))
               "expected 10 zeros"))

  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
