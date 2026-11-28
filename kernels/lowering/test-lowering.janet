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
#  R2 — the committed artifacts: olsl/graph-data.ts (the
#       numbers lower.py emitted), olsl/zeta-zeros.wasm
#       (215 bytes, sha256 79387f5e...), olsl/zeta-zeros.wat.
#
# The test parses olsl/graph-data.ts and compares every
# matrix element-for-element against the Janet lowering
# (exact double equality, not approximate). The WASM output
# is compared byte-for-byte against the committed module.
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

# --- extracting values out of the committed graph-data.ts ---

(def num-peg
  # NOTE: in Janet PEG, * is sequence and + is choice;
  # repetition is (some ...) / (any ...). (+ :d) matches
  # exactly ONE digit — that bug over-counted numbers.
  (peg/compile
    ~{:num (* (? "-") (some :d) (? (* "." (some :d)))
               (? (* (set "eE") (? (set "+-")) (some :d))))
      :main (any (choice (capture :num) 1))}))

(def str-peg
  (peg/compile
    ~{:main (any (choice (capture (* "\"" (any (if-not "\"" 1)) "\"")) 1))}))

(defn- bracket-span [text start]
  # The span from the '[' at start to its matching ']'.
  (var depth 0)
  (var i start)
  (var done false)
  (while (and (not done) (< i (length text)))
    (let [b (get text i)]
      (cond (= b 91) (++ depth)
            (= b 93) (do (-- depth) (when (= depth 0) (set done true)))))
    (++ i))
  (when (not done)
    (error (string "unbalanced brackets in graph-data.ts after " start)))
  (string/slice text start i))

(defn- const-span [text name]
  (let [mi (string/find (string "export const " name) text)]
    (when (nil? mi)
      (error (string "constant " name " not found in graph-data.ts")))
    (let [bi (string/find "[" text mi)]
      (bracket-span text bi))))

(defn- ts-numbers [text name]
  (let [span (const-span text name)
        caps (peg/match num-peg span)]
    (map scan-number (or caps []))))

(defn- ts-matrix [text name rows cols]
  # A rows x cols matrix of numbers, row-major.
  (let [flat (ts-numbers text name)]
    (when (not= (length flat) (* rows cols))
      (error (string name ": expected " (* rows cols)
                     " numbers, got " (length flat))))
    (map (fn [i] (array/slice flat (* i cols) (* (+ i 1) cols)))
         (range rows))))

(defn- ts-strings [text name]
  (let [span (const-span text name)
        caps (peg/match str-peg span)]
    (map (fn [s] (string/slice s 1 (- (length s) 1))) (or caps []))))

(defn main [& args]
  (let [owl-path "../../zeta-mirror.owl"
        ts-path "../../olsl/graph-data.ts"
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

    # --- 2. Lowering values match graph-data.ts exactly ---
    (let [lowered (lower/lower-owl owl-path)
          ts (slurp ts-path)]
      (check "lower-candidate-count" (length (get lowered :candidate-ids)) 16)
      (check "lower-edge-count" (get lowered :edges) 10)
      (check "lower-candidate-ids"
             (get lowered :candidate-ids) (ts-strings ts "CANDIDATE_IDS"))
      (check "lower-reported-verdicts"
             (get lowered :reported-verdicts) (ts-strings ts "REPORTED_VERDICTS"))
      (check "lower-independent-statuses"
             (get lowered :independent-statuses) (ts-strings ts "INDEPENDENT_STATUSES"))
      (check-matrix "lower-adjacency"
                    (get lowered :adjacency) (ts-matrix ts "ADJACENCY" 16 16))
      (check-matrix "lower-fitness"
                    (get lowered :fitness) (ts-matrix ts "FITNESS" 16 7))
      (check "lower-recomputed-f"
             (get lowered :recomputed-f) (ts-numbers ts "RECOMPUTED_F"))
      (check "lower-score-residual"
             (get lowered :score-residual) (ts-numbers ts "SCORE_RESIDUAL"))
      (check-matrix "lower-seed-matrix"
                    (get lowered :seed-matrix) (ts-matrix ts "SEED_MATRIX" 16 4))
      (check-matrix "lower-seed-table"
                    (get lowered :seed-table) (ts-matrix ts "SEED_TABLE" 10 3))
      # Spot values from the OWL (independent of the TS file).
      (check "lower-zm02-fitness"
             (get (get (get lowered :fitness) 1) 6) 0.955491)
      (check "lower-zm02-seed-gamma"
             (get (get (get lowered :seed-matrix) 1) 0) 21.0220396388)
      (check "lower-seed-table-first"
             (get (get (get lowered :seed-table) 0) 0) 14.1347251417)
      # The emitted Janet data file parses and matches. The
      # file is (def name literal) forms; parse them and take
      # the literal values directly (no dofile env juggling).
      (let [forms (parse-all (slurp "../data/graph-data.janet"))
            emitted (tabseq [f :in forms] (get f 1) (get f 2))]
        (check "emitted-candidate-ids" (get emitted 'candidate-ids) (get lowered :candidate-ids))
        (check-matrix "emitted-adjacency" (get emitted 'adjacency) (get lowered :adjacency))
        (check-matrix "emitted-fitness" (get emitted 'fitness) (get lowered :fitness))
        (check-matrix "emitted-seed-table" (get emitted 'seed-table) (get lowered :seed-table))))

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
