# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# replay.janet -- UORW v1 replay: two distinct checks.
#
# 1. Hash-chain replay (replay): re-reads chain.bin and
#    recomputes every entry hash in order. This establishes
#    RECORD INTEGRITY only: identical canonical inputs
#    produce identical digests. It does NOT reconstruct
#    anything and must never be labeled re-execution.
#
# 2. Computational replay (computational-replay, G03):
#    rebuilds the computational state in an EMPTY
#    workspace from the committed objects and transition
#    records ALONE, following exactly:
#      EMPTY WORKSPACE -> Resolve genesis objects
#      -> Restore Lisp machine -> Restore graph + tensor
#      state -> Reproduce recorded transitions
#      -> Recompute oracle results -> Compare final state
#      digest -> ADMIT or REJECT.
#    Each step consumes the previous step's output. No
#    computed tensors, graph state, or results are copied
#    into the workspace; every intermediate state is
#    recomputed in sequence. ADMIT only when the
#    independently computed final state digest equals the
#    committed state digest (the latest checkpoint
#    record's :state-digest); otherwise REJECT with the
#    differing step named. A valid hash chain is necessary
#    but insufficient.
#
# The computational state (make-state) is the complete
# world the chain commits to: the Lisp evaluation, the
# WASM invocations, the OWL tensors, the graph
# derivations, the oracle verdicts, the search rankings,
# and the CRT. Its digest (state-digest) is sealed by
# the checkpoint record of each pipeline run.

(import ./uorw :as u)
(import ./ledger :as led)
(import ./canonical :as can)
(import ../worm/worm_sha256 :as crypto)
(import ../kernels/lowering/xml :as xml)
(import ../kernels/lowering/owl-lower :as lower)
(import ../kernels/lowering/wasm-run :as wasm-run)
(import ../kernels/symbolic/oracle :as oracle)
(import ../kernels/arithmetic/crt :as crt)
(import ../kernels/runtime/graph :as graph)
(import ../kernels/runtime/search-baselines :as baselines)
(import ../janet/lisp-machine :as lm)

(defn replay [dir]
  # Hash-chain replay. Returns {:objects N :head <hex>
  # :replayed true :identical bool
  # :mismatches [{:sequence N :reason ...}]}.
  # This is record integrity only, NOT re-execution.
  (let [stored (led/read-chain dir)
        cid (u/chain-id)
        recomputed @[]
        mismatches @[]
        expected-prev u/zero-hash]
    (var prev expected-prev)
    (each rec stored
      (let [s (get rec :sequence)
            kind (u/kind-code (get rec :kind))
            pd (can/payload-digest (get rec :payload))
            eh (u/entry-hash cid s kind
                             (can/hex->bytes (get rec :prev-hash))
                             (can/hex->bytes pd))]
        (array/push recomputed eh)
        (when (not= pd (get rec :payload-hash))
          (array/push mismatches {:sequence s :reason "recomputed payload-hash differs"}))
        (when (not= eh (get rec :entry-hash))
          (array/push mismatches {:sequence s :reason "recomputed entry-hash differs"}))
        (when (not= (get rec :prev-hash) prev)
          (array/push mismatches {:sequence s :reason "prev-hash link broken"}))
        (set prev (get rec :entry-hash))))
    (let [stored-hashes (map (fn [r] (get r :entry-hash)) stored)]
      {:objects (length stored)
       :head (if (> (length stored) 0) (get (last stored) :entry-hash) u/zero-hash)
       :replayed true
       :identical (and (= (length mismatches) 0)
                       (= (tuple ;recomputed) (tuple ;stored-hashes)))
       :mismatches (tuple ;mismatches)})))

# --- shared helpers ---------------------------------------------------

(defn kw-name [k]
  # A keyword's name as a string: :source-indexed ->
  # "source-indexed". (string :kw) already drops the
  # colon in Janet, so no slicing: slicing would eat
  # the first letter of the name.
  (string k))

(defn deep-equal? [a b]
  # Structural equality for values canonical-bytes can
  # serialize: numbers, strings, keywords, booleans,
  # nil, indexed collections, and dictionaries. Janet's
  # `=` on arrays and tables is identity, so a recorded
  # tensor (parsed back from JDN) and a recomputed tensor
  # (a fresh array) need this comparison.
  (cond
    (and (number? a) (number? b)) (= a b)
    (and (string? a) (string? b)) (= a b)
    (and (keyword? a) (keyword? b)) (= a b)
    (and (boolean? a) (boolean? b)) (= a b)
    (and (nil? a) (nil? b)) true
    (and (indexed? a) (indexed? b))
    (and (= (length a) (length b))
         (all (fn [i] (deep-equal? (get a i) (get b i)))
              (range (length a))))
    (and (dictionary? a) (dictionary? b))
    (and (= (length (keys a)) (length (keys b)))
         (all (fn [k] (and (has-key? b k)
                           (deep-equal? (get a k) (get b k))))
              (keys a)))
    false))

(defn count-triples [owl-path]
  # Measure the number of RDF (subject, predicate,
  # object) triples in the OWL file with the repo's
  # Janet XML parser. Two independent counts are taken
  # and must agree: (A) the sum over all rdf:Description
  # elements of their direct child element count; (B)
  # the length of the explicit (subject, predicate,
  # object) list built by a recursive walk of the whole
  # document. A description's subject is its rdf:about
  # or, for a blank node, its rdf:nodeID; either way
  # each child element is one triple. Returns the count.
  # Errors on an empty file, a malformed document, a
  # zero count, or disagreement between the two methods.
  # No count is asserted here; the value is measured
  # from the data.
  (let [root (xml/parse-file owl-path)]
    (when (nil? root)
      (error (string "cannot parse OWL file: " owl-path)))
    (let [descs (xml/find-all root "rdf:Description")
          count-a (reduce (fn [acc d] (+ acc (length (get d :children)))) 0 descs)]
      (when (= (length descs) 0)
        (error (string "OWL file has no rdf:Description elements: " owl-path)))
      (let [triples @[]]
        (defn walk [e]
          (when (= (get e :tag) "rdf:Description")
            (let [subj (or (get (get e :attrs) "rdf:about")
                           (get (get e :attrs) "rdf:nodeID")
                           "blank")]
              (each child (get e :children)
                (let [attrs (get child :attrs)
                      obj (or (get attrs "rdf:resource")
                              (get attrs "rdf:datatype")
                              (string/trim (get child :text)))]
                  (array/push triples [subj (get child :tag) obj])))))
          (each c (get e :children) (walk c)))
        (walk root)
        (let [count-b (length triples)]
          (when (not= count-a count-b)
            (error (string "triple count inconsistent: method A " count-a
                           " vs method B " count-b " in " owl-path)))
          (when (= count-a 0)
            (error (string "OWL file has zero triples: " owl-path)))
          count-a)))))

(defn machine-env-summary [m]
  # The Lisp machine's environment summary: the agent,
  # the tick, and the bound symbol names in the root
  # frame (sorted). A fresh machine has no bindings.
  (let [env (get m :env)
        frames (get env :frames)
        root (get frames 0)
        bindings (get root :bindings)
        symtab (get m :symtab)
        i2n (get symtab :i2n)
        names (sorted (map (fn [sid] (get i2n sid)) (keys bindings)))]
    {:agent (get m :agent)
     :tick (first (get m :tick))
     :bindings (tuple ;names)}))

# --- the computational state ------------------------------------------

(def state-keys [:lisp :wasm :tensors :graph :oracle :search :crt])

(defn make-state [parts]
  # The computational state: seven components, each
  # produced by a pipeline stage and recomputed by the
  # reconstruction. Errors when a component is missing.
  (each k state-keys
    (when (nil? (get parts k))
      (error (string "make-state: missing component: " k))))
  parts)

(defn state-digest [state]
  # SHA-256 over the canonical bytes of the state.
  (crypto/sha256 (can/canonical-bytes state)))

(defn graph-state []
  # The graph derivations from the (verified)
  # module-level graph data: SCCs as candidate-ID lists,
  # the condensed DAG edge count, the topological order,
  # and the three fitness consistency checks. Callers
  # must have verified the module-level data equals the
  # recomputed lowering output before calling this.
  (let [comps (graph/scc)
        comp-ids (map (fn [c]
                        (tuple ;(sorted (map (fn [i] (get graph/candidate-ids i)) c))))
                      comps)
        dag (graph/condensed-dag comps)
        topo (graph/topo-order dag)
        edges (reduce + 0 (map (fn [row] (reduce + 0 row)) dag))]
    {:sccs (tuple ;comp-ids)
     :condensed-edges edges
     :topo topo
     :fitness-in-range (graph/fitness-in-range)
     :fitness-matches-recomputed (graph/fitness-matches-recomputed)
     :residuals-zero (graph/residuals-zero)}))

(defn crt-state []
  # The CRT computation from the committed inputs
  # (a=123456789, b=987654321, moduli 977 983 991 997):
  # the reconstruction, the direct modular computation,
  # and the boolean check. The values are the kernel's
  # own constants and functions, not asserted literals.
  (let [a crt/zm02-a
        b crt/zm02-b
        ms crt/moduli
        m (crt/product ms)
        residues (map (fn [mi] (crt/mod-pos (crt/checked-add a b) mi)) ms)
        recon (crt/crt-reconstruct residues ms)
        dm (crt/direct-mod a b m)
        ok (crt/crt-check a b ms)]
    {:a a :b b :moduli (tuple ;ms)
     :reconstruction recon :direct-mod dm :crt-check ok}))

# --- record selection -------------------------------------------------

(defn- has-fields? [rec fields]
  (let [p (get rec :payload)]
    (all (fn [k] (not (nil? (get p k)))) fields)))

(defn- latest-by [records kind key-fn]
  # The latest record of `kind` for each key produced by
  # key-fn (applied to the record). key-fn returns nil
  # for records that do not carry the reconstruction
  # fields, so legacy records are excluded, not used.
  (let [out @{}]
    (each rec records
      (when (= (get rec :kind) (string kind))
        (let [k (key-fn rec)]
          (when (not (nil? k))
            (put out k rec)))))
    out))

(defn- latest-checkpoint [records]
  (var cp nil)
  (each rec records
    (when (= (get rec :kind) "checkpoint")
      (set cp rec)))
  cp)

(var recon-counter 0)

(defn- make-workdir []
  # An empty reconstruction workspace under /tmp. Holds
  # only the reconstructed WASM binary (written from the
  # committed :module-hex). Resolved input files are read
  # in place after hash verification; computed tensors,
  # graph state, and results are never copied in.
  (let [dir (string (or (os/getenv "TMPDIR") "/tmp")
                    "/uorw-recon-" (os/getpid) "-" (++ recon-counter))]
    (os/mkdir dir)
    dir))

(defn- remove-workdir [dir]
  # Remove the workspace and the single .wasm file it
  # holds. Called on success; on REJECT the workspace
  # is left in place and its path reported.
  (let [[ok names] (protect (os/dir dir))]
    (when ok
      (each n names (os/rm (string dir "/" n))))
    (os/rm dir)))

# --- reconstruction steps ---------------------------------------------

(defn- count-kind [records kind]
  # How many records in the chain carry this kind name.
  # The resolve gates below fire only when a kind is
  # present but unreconstructable: a chain that commits
  # to no graph/wasm record has no graph/wasm object to
  # resolve, and demanding one would make every
  # non-zeta chain unresolvable by construction.
  (length (filter (fn [rec] (= (get rec :kind) kind)) records)))

(defn- resolve-theorem-file [root payload]
  # Resolve a :theorem record's file through the
  # canonical representation: :file is a repo-relative
  # content address, so the canonical candidate is
  # root/:file. The zeta pipeline recorded :file
  # relative to proofs/grh-compact/ instead, so the
  # legacy candidate root/proofs/grh-compact/:file is
  # tried second. A candidate resolves ONLY when it
  # reads AND its SHA-256 equals :file-sha256, so a
  # stale file at one base can never shadow the right
  # bytes at the other. Returns {:path ...} on success,
  # or {:error ...} naming what was tried.
  (let [file (get payload :file)
        want (get payload :file-sha256)
        cands [(string root "/" file)
               (string root "/proofs/grh-compact/" file)]
        mismatches @[]]
    (var found nil)
    (each path cands
      (when (nil? found)
        (let [[ok bytes] (protect (slurp path))]
          (when ok
            (let [h (crypto/sha256 bytes)]
              (if (= h want)
                (set found path)
                (array/push mismatches
                            (string path " hash mismatch: " h " != " want))))))))
    (if found
      {:path found}
      {:error (if (> (length mismatches) 0)
                (string/join mismatches "; ")
                (string "unreadable at " (string/join cands " and ")))})))

(defn- step-resolve [ctx]
  # Step 1: resolve genesis objects (G02). Every
  # committed object must resolve to its actual payload:
  # the artifact files by sha256, the theorem files by
  # sha256, the OWL by sha256, the WASM binary by sha256
  # of the hex-decoded :module-hex. Theorem files resolve
  # through the canonical representation first
  # (root/:file, the repo-relative content address) with
  # the legacy proofs/grh-compact/ base as fallback; a
  # kind with no records in this chain has nothing to
  # resolve and is not demanded. On success the
  # resolved paths and bytes are stored in ctx for the
  # later steps; each later step consumes them, it does
  # not re-read the source files independently.
  (let [records (get ctx :records)
        root (get ctx :root)
        unresolved @[]
        resolved @{}
        artifacts (latest-by records :artifact
                             (fn [rec] (get (get rec :payload) :ref)))
        theorems (latest-by records :theorem
                            (fn [rec]
                              (when (has-fields? rec [:dependencies :proof-reference])
                                (get (get rec :payload) :name))))
        graph-rec (get (latest-by records :graph
                                  (fn [rec]
                                    (when (has-fields? rec [:tensor-shapes :owl-sha256])
                                      :graph)))
                       :graph)
        wasm-rec (get (latest-by records :wasm
                                (fn [rec]
                                  (when (has-fields? rec [:module-hex :compiler])
                                    :wasm)))
                      :wasm)]
    (when (= (length records) 0)
      (array/push unresolved "empty chain: no records"))
    (when (and (= (length artifacts) 0) (> (count-kind records "artifact") 0))
      (array/push unresolved "no artifact records"))
    (when (and (= (length theorems) 0) (> (count-kind records "theorem") 0))
      (array/push unresolved "no reconstructable theorem records (chain predates the extended schemas)"))
    (when (and (nil? graph-rec) (> (count-kind records "graph") 0))
      (array/push unresolved "no reconstructable graph record (chain predates the extended schemas)"))
    (when (and (nil? wasm-rec) (> (count-kind records "wasm") 0))
      (array/push unresolved "no reconstructable wasm record (chain predates the extended schemas)"))
    (each [ref rec] (pairs artifacts)
      (let [path (string root "/" (get (get rec :payload) :ref))
            oid (get (get rec :payload) :oid)
            [ok bytes] (protect (slurp path))]
        (if (not ok)
          (array/push unresolved (string "artifact " ref " unreadable at " path))
          (let [h (string "sha256:" (crypto/sha256 bytes))]
            (if (not= h oid)
              (array/push unresolved (string "artifact " ref " hash mismatch: " h " != " oid))
              (put resolved ref path))))))
    (each [name rec] (pairs theorems)
      (let [p (get rec :payload)
            res (resolve-theorem-file root p)]
        (if (get res :path)
          (put resolved (string "theorem:" name) (get res :path))
          (array/push unresolved (string "theorem " name " " (get res :error))))))
    (var owl-path nil)
    (when graph-rec
      (let [p (get graph-rec :payload)
            path (string root "/" (get p :owl-ref))
            [ok bytes] (protect (slurp path))]
        (if (not ok)
          (array/push unresolved (string "owl " (get p :owl-ref) " unreadable at " path))
          (let [h (crypto/sha256 bytes)]
            (if (not= h (get p :owl-sha256))
              (array/push unresolved (string "owl hash mismatch: " h " != " (get p :owl-sha256)))
              (do (set owl-path path)
                  (put resolved :owl path)))))))
    (var wasm-bytes nil)
    (when wasm-rec
      (let [p (get wasm-rec :payload)
            [ok bytes] (protect (can/hex->bytes (get p :module-hex)))]
        (if (not ok)
          (array/push unresolved "wasm module-hex does not decode")
          (let [h (crypto/sha256 bytes)]
            (if (not= h (get p :module-sha256))
              (array/push unresolved (string "wasm module hash mismatch: " h " != " (get p :module-sha256)))
              (do (set wasm-bytes bytes)
                  (put resolved :wasm-bytes bytes)))))))
    (put ctx :resolved resolved)
    (put ctx :graph-rec graph-rec)
    (put ctx :wasm-rec wasm-rec)
    (put ctx :owl-path owl-path)
    (put ctx :wasm-bytes wasm-bytes)
    (put ctx :unresolved (length unresolved))
    (put ctx :unresolved-refs (tuple ;unresolved))
    (if (= (length unresolved) 0)
      {:step "resolve-genesis-objects" :ok true
       :detail (string (length records) " records; "
                       (length resolved)
                       " objects resolved, 0 unresolved")}
      {:step "resolve-genesis-objects" :ok false
       :detail (string (length unresolved) " unresolved: "
                       (string/join unresolved "; "))})))

(defn- step-lisp [ctx]
  # Step 2: restore the Lisp machine. Re-evaluate the
  # committed Lisp form through janet/lisp-machine.janet
  # from the recorded inputs and compare the outputs to
  # the ledger record: the canonical AST is re-parsed
  # and compared, the evaluation result is compared, and
  # the fresh-machine environment summary must match.
  (let [records (get ctx :records)
        lisp-recs (latest-by records :oracle
                             (fn [rec]
                               (when (and (has-fields? rec [:method :scope])
                                          (= (get (get rec :payload) :method) "lisp-eval"))
                                 (get (get rec :payload) :proposition))))
        lisp-rec (get lisp-recs "riemannHypothesis")]
    (if (nil? lisp-rec)
      {:step "restore-lisp-machine" :ok false
       :detail "no lisp-eval oracle record; the Lisp evaluation is not committed"}
      (let [p (get lisp-rec :payload)
            form (get p :form)
            m (lm/make-machine)
            [ok ast] (protect (lm/parse (lm/tokenize form) (get m :symtab)))]
        (if (not ok)
          {:step "restore-lisp-machine" :ok false
           :detail (string "committed form does not parse: " ast)}
          (let [ast-str (lm/word-str m ast)
                result (oracle/oracle-eval-form form)
                env (machine-env-summary m)
                diffs @[]]
            (when (not= ast-str (get p :ast))
              (array/push diffs (string "ast differs: " ast-str " != " (get p :ast))))
            (when (not= result (get p :result))
              (array/push diffs "result differs from the recorded evaluation"))
            (when (not (deep-equal? env (get p :environment)))
              (array/push diffs "environment differs from the recorded fresh-machine environment"))
            (if (= (length diffs) 0)
              (do (put ctx :lisp {:form form :ast ast-str :result result :environment env})
                  {:step "restore-lisp-machine" :ok true
                   :detail (string "form " form " re-evaluated; ast and result match the record")})
              {:step "restore-lisp-machine" :ok false
               :detail (string/join diffs "; ")})))))))

(defn- step-tensors [ctx]
  # Step 3: restore the graph + tensor state. Re-run the
  # lowering on the resolved OWL and compare the
  # recomputed tensors to the recorded GRAPH record, and
  # re-measure the triple count. The module-level graph
  # data (which graph/scc and the fitness checks read)
  # is verified equal to the recomputed tensors first,
  # so the graph derivations that follow are derivations
  # of the recomputed lowering output, not of a cached
  # copy. Then the SCCs, condensed DAG, topological
  # order, and fitness checks are recomputed.
  (let [graph-rec (get ctx :graph-rec)
        owl-path (get ctx :owl-path)]
    (if (or (nil? graph-rec) (nil? owl-path))
      {:step "restore-graph-tensor-state" :ok false
       :detail "no resolved graph record or owl path from the previous step"}
      (let [p (get graph-rec :payload)
            lowered (lower/lower-owl owl-path)
            triples (count-triples owl-path)
            diffs @[]]
        (when (not= triples (get p :triples))
          (array/push diffs (string "triple count " triples " != recorded " (get p :triples))))
        (each [key rec-key]
              [[:candidate-ids :candidate-ids]
               [:adjacency :adjacency]
               [:fitness :fitness]
               [:recomputed-f :recomputed-f]
               [:score-residual :score-residual]
               [:seed-matrix :seed-matrix]
               [:seed-table :seed-table]]
          (when (not (deep-equal? (get lowered key) (get p rec-key)))
            (array/push diffs (string "tensor " key " differs from the recorded value"))))
        (when (not (deep-equal? graph/adjacency (get lowered :adjacency)))
          (array/push diffs "module-level adjacency differs from the recomputed lowering"))
        (when (not (deep-equal? graph/fitness (get lowered :fitness)))
          (array/push diffs "module-level fitness differs from the recomputed lowering"))
        (when (not (deep-equal? graph/recomputed-f (get lowered :recomputed-f)))
          (array/push diffs "module-level recomputed-f differs from the recomputed lowering"))
        (when (not (deep-equal? graph/score-residual (get lowered :score-residual)))
          (array/push diffs "module-level score-residual differs from the recomputed lowering"))
        (if (> (length diffs) 0)
          {:step "restore-graph-tensor-state" :ok false
           :detail (string/join diffs "; ")}
          (let [tensors {:candidate-ids (get lowered :candidate-ids)
                         :adjacency (get lowered :adjacency)
                         :fitness (get lowered :fitness)
                         :recomputed-f (get lowered :recomputed-f)
                         :score-residual (get lowered :score-residual)
                         :seed-matrix (get lowered :seed-matrix)
                         :seed-table (get lowered :seed-table)
                         :triples triples
                         :candidates (length (get lowered :candidate-ids))
                         :owl-sha256 (get p :owl-sha256)}]
            (put ctx :tensors tensors)
            (put ctx :graph (graph-state))
            {:step "restore-graph-tensor-state" :ok true
             :detail (string "tensors recomputed from the resolved OWL: "
                             triples " triples, "
                             (length (get lowered :candidate-ids))
                             " candidates, "
                             (get lowered :edges) " edges; "
                             (length (get (get ctx :graph) :sccs)) " SCCs")}))))))

(defn- step-transitions [ctx]
  # Step 4: reproduce the recorded transitions. The WASM
  # module is re-instantiated from the committed binary
  # (written to the empty reconstruction workspace from
  # :module-hex) and every recorded invocation is
  # re-run; the four search baselines are re-run from
  # the recorded :seed/:epochs; the CRT is recomputed.
  # Any difference from a recorded value fails the step.
  (let [records (get ctx :records)
        wasm-rec (get ctx :wasm-rec)
        search-recs (latest-by records :search
                               (fn [rec]
                                 (when (has-fields? rec [:candidate-set-digest :mode])
                                   (get (get rec :payload) :seed))))
        diffs @[]]
    (var transitions 0)
    (when wasm-rec
      (let [p (get wasm-rec :payload)
            workdir (get ctx :workdir)
            wasm-path (string workdir "/zeta-zeros.wasm")
            out (file/open wasm-path :wb)]
        (if (nil? out)
          (array/push diffs "cannot write the reconstructed wasm module to the workspace")
          (do (file/write out (get ctx :wasm-bytes))
              (file/flush out)
              (file/close out)
              (let [zeros (tuple ;(slice (get p :expected-outputs) 0 10))
                    [ok res] (protect (wasm-run/run-zeros-check wasm-path zeros))]
                (if (not ok)
                  (array/push diffs (string "wasm re-invocation failed: " res))
                  (do (++ transitions)
                      (when (not (deep-equal? (get res :seed-gammas)
                                              (tuple ;(slice (get p :expected-outputs) 10 20))))
                        (array/push diffs "re-invoked seed-gammas differ from the recorded values"))
                      (when (not= (get res :zero-count)
                                  (get (get p :expected-outputs) 20))
                        (array/push diffs "re-invoked zero-count differs from the recorded value"))
                      (put ctx :wasm {:module-sha256 (get p :module-sha256)
                                      :zeros (get res :zeros)
                                      :seed-gammas (get res :seed-gammas)
                                      :zero-count (get res :zero-count)}))))))))
    (let [tensors (get ctx :tensors)
          csd (when tensors
                (crypto/sha256 (can/canonical-bytes (get tensors :candidate-ids))))
          zeta-rec (get search-recs "zeta")
          epochs (if zeta-rec
                   (get (get zeta-rec :payload) :epochs)
                   (let [any-rec (first (values search-recs))]
                     (if any-rec (get (get any-rec :payload) :epochs) 12)))
          comp (baselines/compare-all epochs)
          search-state @{}]
      (each [seed key] [["zeta" :zeta] ["sobol" :sobol]
                        ["random" :random] ["unperturbed" :unperturbed]]
        (let [r (get comp key)
              rec (get search-recs seed)]
          (if (nil? rec)
            (array/push diffs (string "no reconstructable search record for seed " seed))
            (let [p (get rec :payload)
                  best-id (get graph/candidate-ids (get r :best))
                  surv-ids (tuple ;(sorted (map (fn [i] (get graph/candidate-ids i))
                                                (get r :survivors))))]
              (++ transitions)
              (when (not= best-id (get p :candidate))
                (array/push diffs (string "search " seed ": best " best-id " != recorded " (get p :candidate))))
              (when (not= (get r :best-score) (get p :best-score))
                (array/push diffs (string "search " seed ": best-score differs from the recorded value")))
              (when (not (deep-equal? surv-ids (tuple ;(sorted (get p :survivors)))))
                (array/push diffs (string "search " seed ": survivors differ from the recorded set")))
              (when (not= csd (get p :candidate-set-digest))
                (array/push diffs (string "search " seed ": candidate-set digest differs")))
              (when (not= (get r :mode) (keyword (get p :mode)))
                (array/push diffs (string "search " seed ": mode " (get r :mode) " != recorded " (get p :mode))))
              (put search-state key {:best best-id
                                     :best-score (get r :best-score)
                                     :mode (kw-name (get r :mode))
                                     :survivors surv-ids})))))
      (put search-state :best-overall (get comp :best-overall))
      (put search-state :best-score (get comp :best-score))
      (put search-state :survivors-in-common (get comp :survivors-in-common))
      (put ctx :search search-state))
    (let [cs (crt-state)]
      (when (not= (get cs :reconstruction) crt/zm02-expected)
        (array/push diffs "crt reconstruction differs from the expected value"))
      (when (not= (get cs :direct-mod) crt/zm02-expected)
        (array/push diffs "crt direct-mod differs from the expected value"))
      (when (not (get cs :crt-check))
        (array/push diffs "crt-check is false"))
      (put ctx :crt cs))
    (put ctx :transitions transitions)
    (if (= (length diffs) 0)
      {:step "reproduce-recorded-transitions" :ok true
       :detail (string transitions " transitions reproduced (wasm + search); crt recomputed")}
      {:step "reproduce-recorded-transitions" :ok false
       :detail (string/join diffs "; ")})))

(defn- step-oracle [ctx]
  # Step 5: recompute the oracle results. Re-run
  # oracle-verify on every recorded proposition with
  # its recorded proof-term and compare the verdicts;
  # re-seal each receipt and compare the receipt hash.
  # The lisp-eval record was already re-run in step 2
  # and is excluded here.
  (let [records (get ctx :records)
        oracle-recs (latest-by records :oracle
                               (fn [rec]
                                 (when (and (has-fields? rec [:method :scope])
                                            (not= (get (get rec :payload) :method) "lisp-eval"))
                                   [(get (get rec :payload) :proposition)
                                    (get (get rec :payload) :method)])))
        diffs @[]
        verdicts @{}
        methods @{}
        scopes @{}]
    (each [key rec] (pairs oracle-recs)
      (let [p (get rec :payload)
            prop (get p :proposition)
            pt (get p :proof-term)
            v (oracle/oracle-verify prop pt)
            sealed (oracle/oracle-seal {:proposition prop :proof-term pt
                                        :verdict (get v :verdict)})]
        (when (not= (get v :verdict) (get p :verdict))
          (array/push diffs (string "oracle " prop ": verdict " (get v :verdict)
                                    " != recorded " (get p :verdict))))
        (when (not= (get sealed :receipt-hash) (get p :receipt-hash))
          (array/push diffs (string "oracle " prop ": receipt-hash differs from the recorded receipt")))
        (put verdicts prop (kw-name (get v :verdict)))
        (put methods prop (get p :method))
        (put scopes prop (get p :scope))))
    (let [retrieved (length (oracle/oracle-retrieve "ZM-14" 3))]
      (when (not= retrieved 3)
        (array/push diffs (string "oracle retrieve ZM-14 returned " retrieved ", expected 3")))
      (put ctx :oracle {:verdicts verdicts :retrieved retrieved
                        :methods methods :scopes scopes}))
    (if (= (length diffs) 0)
      {:step "recompute-oracle-results" :ok true
       :detail (string (length oracle-recs) " oracle verdicts recomputed and re-sealed; retrieve 3")}
      {:step "recompute-oracle-results" :ok false
       :detail (string/join diffs "; ")})))

(defn- step-digest [ctx]
  # Step 6 (G04): compare the final state digest. The
  # state is built from the recomputed values only; its
  # digest must equal the committed state digest in the
  # latest checkpoint record. ADMIT only on equality.
  (let [cp (latest-checkpoint (get ctx :records))]
    (if (nil? cp)
      {:step "compare-state-digest" :ok false
       :detail "no checkpoint record; no committed state digest"}
      (let [committed (get (get cp :payload) :state-digest)]
        (if (nil? committed)
          {:step "compare-state-digest" :ok false
           :detail "latest checkpoint record carries no :state-digest"}
          (let [state (make-state {:lisp (get ctx :lisp)
                                   :wasm (get ctx :wasm)
                                   :tensors (get ctx :tensors)
                                   :graph (get ctx :graph)
                                   :oracle (get ctx :oracle)
                                   :search (get ctx :search)
                                   :crt (get ctx :crt)})
                computed (state-digest state)
                comp-digests (tabseq [k :in state-keys]
                                     k (crypto/sha256 (can/canonical-bytes (get state k))))]
            (put ctx :computed-digest computed)
            (put ctx :committed-digest committed)
            (put ctx :component-digests comp-digests)
            (if (= computed committed)
              {:step "compare-state-digest" :ok true
               :detail (string "computed state digest equals the committed digest: " computed)}
              {:step "compare-state-digest" :ok false
               :detail (string "computed state digest " computed
                               " != committed state digest " committed)})))))))

# --- computational replay (G03) ---------------------------------------

(defn computational-replay [dir &opt root]
  # Rebuild the computational state in an EMPTY workspace
  # from the committed objects and transition records
  # ALONE, and compare the independently computed final
  # state digest to the committed state digest. Returns
  # {:verdict :admit/:reject :failed-step <name or nil>
  #  :reason <string> :computed-digest <hex or nil>
  #  :committed-digest <hex or nil> :component-digests
  #  {<component> <hex>} (the per-component digests of
  #  the independently computed state, for diagnosis)
  #  :objects N
  #  :unresolved N :unresolved-refs [...] :transitions N
  #  :legacy-records N :workdir <path or nil>
  #  :steps [{:step <name> :ok bool :detail <string>}]}.
  # This is the computational replay; hash-chain replay
  # (replay) is a separate, lesser check.
  (default root ".")
  (let [records (led/read-chain dir)
        workdir (make-workdir)
        ctx @{:dir dir :root root :records records :workdir workdir
              :unresolved 0 :unresolved-refs [] :transitions 0}
        steps @[]
        legacy (length (filter
                         (fn [rec]
                           (let [k (get rec :kind)
                                 p (get rec :payload)]
                             (and (or (= k "search") (= k "oracle")
                                      (= k "graph") (= k "wasm")
                                      (= k "theorem") (= k "checkpoint"))
                                  (cond (= k "search")
                                        (nil? (get p :candidate-set-digest))
                                        (= k "oracle")
                                        (nil? (get p :method))
                                        (= k "graph")
                                        (nil? (get p :tensor-shapes))
                                        (= k "wasm")
                                        (nil? (get p :module-hex))
                                        (= k "theorem")
                                        (nil? (get p :dependencies))
                                        (= k "checkpoint")
                                        (nil? (get p :state-digest))))))
                         records))]
    (var failed-step nil)
    (each step-fn [step-resolve step-lisp step-tensors
                   step-transitions step-oracle step-digest]
      (when (nil? failed-step)
        (let [[ok res] (protect (step-fn ctx))]
          (if ok
            (do (array/push steps res)
                (when (not (get res :ok))
                  (set failed-step (get res :step))))
            (do (array/push steps {:step (string "error in step: " res) :ok false
                                   :detail (string res)})
                (set failed-step "error"))))))
    (let [admit? (nil? failed-step)
          result {:verdict (if admit? :admit :reject)
                  :failed-step failed-step
                  :reason (if admit?
                            "state digest matches the committed digest"
                            (get (last steps) :detail))
                  :computed-digest (get ctx :computed-digest)
                  :committed-digest (get ctx :committed-digest)
                  :component-digests (get ctx :component-digests)
                  :objects (length records)
                  :unresolved (get ctx :unresolved)
                  :unresolved-refs (get ctx :unresolved-refs)
                  :transitions (get ctx :transitions)
                  :legacy-records legacy
                  :workdir (if admit? nil workdir)
                  :steps (tuple ;steps)}]
      (when admit?
        (remove-workdir workdir))
      result)))
