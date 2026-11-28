# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/owl-lower.janet — the OWL lowering in
# Janet.
#
# Replaces lower.py (the Python ElementTree step of the old
# lowering pipeline). Parses zeta-mirror.owl with
# kernels/lowering/xml.janet, extracts exactly what lower.py
# extracted, and emits kernels/data/graph-data.janet as Janet
# literals — NOT TypeScript.
#
# Extracted (16 candidates, sorted by ID):
#   candidate-ids     -- ["ZM-01" ... "ZM-16"]
#   reported-verdicts -- ADMIT / REJECT / UNRESOLVED per candidate
#   independent-statuses -- NOT_VERIFIED per candidate
#   adjacency         -- 16x16, reportedDependsOn, row=source col=target
#   fitness           -- 16x7 [N C E R U K F]
#   recomputed-f      -- the OWL's recomputed F per candidate
#   score-residual    -- the OWL's score residual per candidate
#   seed-matrix       -- 16x4 [gamma phase angleRad seedIndex]
#   seed-table        -- 10x3 [gamma phase angleRad], seed order 1..10
#
# The emitted file is data, not code: defs of plain Janet
# literals. Every derived structure (SCCs, condensed DAG,
# topological order, search) is computed by the engine, never
# baked in here.
#
# Usage: janet owl-lower.janet [owl-path] [out-path]
# Defaults: ../../zeta-mirror.owl and ../data/graph-data.janet
# (relative to this file). Exits nonzero on any error.

(import ./xml :as xml)

(def zm-prefix "urn:zeta-mirror:ontology:")

(defn- fragment [ref]
  # The fragment of a URI: after the last '#', else after the
  # last '/', else after the last ':'.
  (let [after-hash (last (string/split "#" ref))]
    (if (not= after-hash ref)
      after-hash
      (let [after-slash (last (string/split "/" ref))]
        (if (not= after-slash ref)
          after-slash
          (last (string/split ":" ref)))))))

(defn- index-descriptions [root]
  # Index every rdf:Description by its about URI and by its
  # fragment (with and without '#'), exactly like lower.py.
  (let [descs @{}]
    (each d (xml/find-all root "rdf:Description")
      (let [about (get (get d :attrs) "rdf:about")]
        (when about
          (put descs about d)
          (let [frag (fragment about)]
            (put descs (string "#" frag) d)
            (put descs frag d)))))
    descs))

(defn- resolve-ref [descs ref]
  # A rdf:resource value -> the Description it points at.
  (if (get descs ref)
    (get descs ref)
    (let [frag (fragment ref)]
      (cond (get descs (string "#" frag)) (get descs (string "#" frag))
            (get descs frag) (get descs frag)
            (error (string "unresolved resource " ref))))))

(defn- lit [el tag]
  # Text of a literal-valued child property; errors when
  # missing (fail closed, like lower.py's assert).
  (let [v (xml/child-text el tag)]
    (when (nil? v)
      (error (string "missing " tag " in " (get (get el :attrs) "rdf:about"))))
    v))

(defn- res [descs el tag]
  # A resource-valued child property, resolved to its
  # Description.
  (let [ref (xml/child-resource el tag)]
    (when (nil? ref)
      (error (string tag " is not a resource in " (get (get el :attrs) "rdf:about"))))
    (resolve-ref descs ref)))

(defn- res-name [el tag]
  # A resource-valued property: the fragment of the resource
  # URI (e.g. urn:zeta-mirror:ontology:ADMIT -> ADMIT).
  (let [ref (xml/child-resource el tag)]
    (when (nil? ref)
      (error (string tag " is not a resource")))
    (fragment ref)))

(defn lower-owl [owl-path]
  # Parse the OWL and extract the nine data structures.
  # Returns a table with the keys listed at the top.
  (let [root (xml/parse-file owl-path)
        descs (index-descriptions root)
        # Candidates in ID order.
        cands @{}]
    (each d (xml/find-all root "rdf:Description")
      (let [cid (xml/child-text d "zm:candidateId")]
        (when cid (put cands cid d))))
    (let [ids (sorted (keys cands))]
      (when (not= (length ids) 16)
        (error (string "expected 16 candidates, got " (length ids))))
      (let [idx (tabseq [i :range [0 (length ids)]] (get ids i) i)
            # Adjacency: reportedDependsOn, 16x16.
            adj (map (fn [_] (array/new-filled 16 0)) (range 16))]
        (each cid ids
          (let [s (get cands cid)]
            (each el (xml/child-elements s "zm:reportedDependsOn")
              (let [ref (get (get el :attrs) "rdf:resource")]
                (when (nil? ref)
                  (error "reportedDependsOn without rdf:resource"))
                (let [target (resolve-ref descs ref)
                      tid (lit target "zm:candidateId")]
                  (put (get adj (get idx cid)) (get idx tid) 1))))))
        (let [edges (reduce + 0 (map (fn [r] (reduce + 0 r)) adj))
              # Fitness 16x7 + recomputedF + scoreResidual.
              fit @[] recomp @[] resid @[]
              # Seeds 16x4.
              seeds @[]]
          (each cid ids
            (let [f (res descs (get cands cid) "zm:hasFitness")]
              (array/push fit (map (fn [k] (scan-number (lit f (string "zm:" k))))
                                   ["N" "C" "E" "R" "U" "K" "F"]))
              (array/push recomp (scan-number (lit f "zm:recomputedF")))
              (array/push resid (scan-number (lit f "zm:scoreResidual")))))
          (each cid ids
            (let [s (res descs (get cands cid) "zm:hasSpectralSeed")]
              (array/push seeds [(scan-number (lit s "zm:gamma"))
                                 (scan-number (lit s "zm:phase"))
                                 (scan-number (lit s "zm:angleRad"))
                                 (scan-number (lit s "zm:seedIndex"))])))
          (let [verdicts (map (fn [c] (res-name (get cands c) "zm:hasReportedVerdict")) ids)
                statuses (map (fn [c] (lit (get cands c) "zm:independentStatus")) ids)
                # The ten seeds, in seed order.
                seed-rows @{}]
            (each cid ids
              (let [s (res descs (get cands cid) "zm:hasSpectralSeed")
                    n (scan-number (lit s "zm:seedIndex"))]
                (put seed-rows n [(scan-number (lit s "zm:gamma"))
                                  (scan-number (lit s "zm:phase"))
                                  (scan-number (lit s "zm:angleRad"))])))
            (let [seed-table (map (fn [n] (get seed-rows n)) (range 1 11))]
              @{:candidate-ids ids
                :reported-verdicts verdicts
                :independent-statuses statuses
                :adjacency adj
                :fitness fit
                :recomputed-f recomp
                :score-residual resid
                :seed-matrix seeds
                :seed-table seed-table
                :edges edges})))))))

(defn- fmt-num [v]
  # A number as a Janet literal. (string v) is the shortest
  # round-trip decimal, verified exact for every value in
  # the OWL.
  (string v))

(defn- fmt-str [s]
  # A string as a Janet literal, JSON-style escaping (the
  # values here are plain identifiers, but escape anyway).
  (string "\""
          (string/replace-all "\\" "\\\\" s)
          "\""))

(defn- fmt-row [row]
  (string "[" (string/join (map fmt-num row) " ") "]"))

(defn- fmt-matrix [rows]
  (string "[\n"
          (string/join (map (fn [r] (string "  " (fmt-row r))) rows) "\n")
          "\n]"))

(defn- fmt-str-vec [vals]
  (string "[\n"
          (string/join (map (fn [v] (string "  " (fmt-str v))) vals) "\n")
          "\n]"))

(defn emit-graph-data [lowered]
  # The emitted kernels/data/graph-data.janet text.
  (string
    "# Copyright (C) 2026 AHMADALIPARR\n"
    "# SPDX-License-Identifier: AGPL-3.0-only\n"
    "\n"
    "# graph-data.janet -- GENERATED by kernels/lowering/owl-lower.janet\n"
    "# from zeta-mirror.owl. Do not edit by hand. Re-run the lowerer\n"
    "# after any OWL change. These are the raw ontology values as\n"
    "# Janet literals; every derived structure (SCCs, condensed DAG,\n"
    "# topological order, search) is computed by the engine, never\n"
    "# baked in here.\n"
    "\n"
    "# Candidate IDs, index order (ZM-01 is index 0).\n"
    "(def candidate-ids " (fmt-str-vec (get lowered :candidate-ids)) ")\n"
    "\n"
    "# Reported verdicts (ADMIT / REJECT / UNRESOLVED), per candidate.\n"
    "(def reported-verdicts " (fmt-str-vec (get lowered :reported-verdicts)) ")\n"
    "\n"
    "# Independent verification status per candidate (all NOT_VERIFIED\n"
    "# in the OWL; the engine's own verdicts are kept separate).\n"
    "(def independent-statuses " (fmt-str-vec (get lowered :independent-statuses)) ")\n"
    "\n"
    "# Adjacency 16x16: reportedDependsOn, row = source, col = target.\n"
    "(def adjacency " (fmt-matrix (get lowered :adjacency)) ")\n"
    "\n"
    "# Fitness 16x7: columns N, C, E, R, U, K, F.\n"
    "(def fitness " (fmt-matrix (get lowered :fitness)) ")\n"
    "\n"
    "# The OWL's recomputed F per candidate (must equal fitness[*][6]).\n"
    "(def recomputed-f " (fmt-row (get lowered :recomputed-f)) ")\n"
    "\n"
    "# The OWL's score residual per candidate.\n"
    "(def score-residual " (fmt-row (get lowered :score-residual)) ")\n"
    "\n"
    "# Spectral seeds 16x4: [gamma phase angleRad seedIndex].\n"
    "(def seed-matrix " (fmt-matrix (get lowered :seed-matrix)) ")\n"
    "\n"
    "# The ten spectral seeds, in seed order: [gamma phase angleRad].\n"
    "(def seed-table " (fmt-matrix (get lowered :seed-table)) ")\n"))

(defn main [& args]
  # args[0] is the script path itself; the user's args follow.
  (let [uargs (drop 1 args)
        owl-path (if (> (length uargs) 0) (get uargs 0) "../../zeta-mirror.owl")
        out-path (if (> (length uargs) 1) (get uargs 1) "../data/graph-data.janet")
        lowered (lower-owl owl-path)]
    (spit out-path (emit-graph-data lowered))
    (print (string "wrote " out-path))
    (print (string "OK: " (length (get lowered :candidate-ids))
                   " candidates, " (get lowered :edges) " edges"))))
