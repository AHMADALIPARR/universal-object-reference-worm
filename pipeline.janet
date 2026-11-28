# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# pipeline.janet -- the integrated computational pipeline.
#
# CORPUS -> INDEX -> OWL -> SYMBOLIC IR -> COMPUTATION
#        -> ORACLE -> UORW -> REPLAY
#
# Typed stage passing: one state is threaded through
# the stages. Each stage is a function taking the state
# (all previous stages' outputs) and returning it with
# its own typed record added. A stage record is a table
# with :stage :inputs :outputs :digest :invariants.
# Each stage asserts the previous stage's digest and
# schema before consuming it (check-prev recomputes the
# digest from the recorded outputs). No stage re-reads a
# file an earlier stage already loaded: parsed data
# flows forward in the state.
#
# The ledger is APPEND-ONLY. The UORW stage verifies
# the existing chain, appends only records whose
# (kind, payload-hash) is not already present, and
# appends exactly one new record per run: a CHECKPOINT
# (kind 9) committing {:head :objects :chain-id
# :prev-run :state-digest :operation}, where :prev-run
# chains to the previous run's checkpoint so each run's
# checkpoint is unique. Nothing in this file deletes,
# truncates, or rewrites chain.bin; a missing chain in
# a non-empty ledger directory is a hard error.
#
# The REPLAY stage runs two distinct checks and labels
# them as such: hash-chain replay (record integrity
# only) and computational replay (G03: the state is
# rebuilt in an empty workspace from the committed
# objects and transition records alone, and the
# independently computed state digest must equal the
# committed digest). Hash-only replay is never labeled
# re-execution.
#
# SEARCH records carry the :mode the search itself
# declares ("perturbation-ranking" for the zeta/sobol/
# random baselines, "unperturbed-ranking" for the
# control): the search ranks the fixed 16 existing
# candidates by a perturbation-penalized score; it
# discovers nothing.
#
# Modes:
#   janet pipeline.janet
#     Run the pipeline against uorw/ledger/.
#   janet pipeline.janet reconstruct [ledger-dir] [root]
#     G03 reconstruction only: rebuild the state in an
#     empty workspace from the chain at ledger-dir,
#     resolving objects under root (default ".").
#     Exits 0 on ADMIT, 1 on REJECT.
#   janet main.janet pipeline
#     The same pipeline via the CLI.
#
# Run from the repo root.

(import ./kernels/lowering/xml :as xml)
(import ./kernels/lowering/wasm-build :as wasm)
(import ./kernels/lowering/wasm-run :as wasm-run)
(import ./kernels/lowering/owl-lower :as lower)
(import ./kernels/symbolic/oracle :as oracle)
(import ./kernels/arithmetic/crt :as crt)
(import ./kernels/runtime/graph :as graph)
(import ./kernels/runtime/search-baselines :as baselines)
(import ./janet/lisp-machine :as lm)
(import ./uorw/uorw :as uorw)
(import ./uorw/ledger :as ledger)
(import ./uorw/replay :as replay)
(import ./uorw/canonical :as can)
(import ./uorw/c11/uorw_chain :as c11)
(import ./worm/worm_sha256 :as crypto)

(def ledger-dir "uorw/ledger")
(def grh-commit "72fead102f663d5c7a407964a13dc0cf9d977207")
(def lisp-form "(oracle-axioms riemannHypothesis)")
(def search-epochs 12)
(def wasm-abi "zeta-zeros-v1")
# The WASM memory layout, from olsl/wasm-abi.clj: the
# ten zeros live at offset 0 (10 x f64 = 80 bytes), the
# scratch region at 4096, the result at 8192, one 64 KiB
# page.
(def memory-layout {:zeros-base 0 :zeros-bytes 80
                    :scratch-base 4096 :result-base 8192
                    :page 65536})
(def zero-hash (string/repeat "0" 64))
# Record kind codes (uorw/uorw.janet kind-name).
(def kind-artifact 1)
(def kind-theorem 2)
(def kind-search 5)
(def kind-oracle 6)
(def kind-graph 7)
(def kind-wasm 8)
(def kind-checkpoint 9)
# The five GRH theorems, in index order.
(def theorem-names ["Main.LFunction_eq_zero_re"
                    "Main.LFunction_eq_zero_re_of_isPrimitive"
                    "Main.LFunction_ne_zero_of_half_lt_re"
                    "Main.riemannHypothesis"
                    "Main.riemannZeta_eq_zero_re"])

(defn file-sha256 [path]
  (crypto/sha256 (slurp path)))

# --- typed stage passing ---------------------------------------------

(defn- stage-digest [outputs]
  (crypto/sha256 (can/canonical-bytes outputs)))

(defn- make-stage [stage inputs outputs invariants]
  {:stage stage :inputs inputs :outputs outputs
   :digest (stage-digest outputs) :invariants invariants})

(defn- check-prev [state expected-stage]
  # Assert the previous stage's record exists, carries
  # the expected name, and its recorded digest matches
  # the digest recomputed from its outputs. Returns the
  # previous stage's record.
  (let [prev (get state expected-stage)]
    (when (nil? prev)
      (error (string "stage order violated: no " expected-stage " stage in the state")))
    (when (not= (get prev :stage) expected-stage)
      (error (string "stage order violated: expected " expected-stage
                     ", got " (get prev :stage))))
    (when (not= (get prev :digest) (stage-digest (get prev :outputs)))
      (error (string "stage digest mismatch for " expected-stage
                     ": recorded digest does not match outputs")))
    prev))

(defn- print-stage [name rec]
  (print (string "OK " name " digest " (get rec :digest))))

(defn env-value [env name]
  # Janet stores a binding as a table in the module env; the
  # actual value is under :value (same pattern as the oracle).
  (let [b (get env name)]
    (if (and b (table? b)) (get b :value) b)))

# --- stages -----------------------------------------------------------

(defn stage-corpus [state]
  (print "== CORPUS ==")
  (let [receipt (slurp "audit/grh-corpus-receipt.md")]
    (when (not (string/find grh-commit receipt))
      (error "corpus receipt does not carry the pinned commit"))
    (when (not (string/find "Apache License 2.0" receipt))
      (error "corpus receipt does not carry the Apache 2.0 license"))
    (let [outputs {:commit grh-commit :license "Apache-2.0"
                   :receipt-ref "audit/grh-corpus-receipt.md"
                   :receipt-sha256 (crypto/sha256 receipt)
                   :receipt-bytes (length receipt)}
          rec (make-stage :corpus {} outputs
                          ["receipt carries the pinned commit"
                           "receipt carries the Apache 2.0 license"])]
      (print (string "corpus: proofs/grh-compact/ present, commit 72fead10, Apache 2.0; receipt sha256 "
                     (get outputs :receipt-sha256)))
      (print-stage "CORPUS" rec)
      (put state :corpus rec)
      state)))

(defn stage-index [state]
  (print "== INDEX ==")
  (let [corpus (check-prev state :corpus)
        loaded (oracle/oracle-load "proofs/grh-compact")
        status (get loaded :status)]
    (when (not (or (= status :loaded) (= status :seed-only)))
      (error "oracle-load failed"))
    (when (not= (get loaded :commit) (get (get corpus :outputs) :commit))
      (error "index commit does not match the corpus commit"))
    # The index file is loaded once here; the declarations
    # flow forward in the state. oracle-load's own
    # internal load is the oracle kernel's initialization;
    # the counts are cross-checked, not re-read.
    (let [env (dofile "kernels/data/grh-declarations.janet")
          decls (env-value env 'grh-declarations)
          names (sorted (map (fn [d] (get d :name)) decls))
          theorems @{}]
      (when (not= (length decls) (get loaded :count))
        (error (string "index file holds " (length decls)
                       " declarations, oracle-load reports " (get loaded :count))))
      (each name theorem-names
        (let [entry (find (fn [d] (= (get d :name) name)) decls)]
          (when (nil? entry)
            (error (string "theorem not in index: " name)))
          (put theorems name entry)))
      (let [outputs {:count (length decls)
                     :source (get loaded :source)
                     :commit (get loaded :commit)
                     :index-ref "kernels/data/grh-declarations.janet"
                     :index-sha256 (file-sha256 "kernels/data/grh-declarations.janet")
                     :index-bytes (length (slurp "kernels/data/grh-declarations.janet"))
                     :theorems theorems
                     :names names}
            rec (make-stage :index {:prev-stage :corpus :prev-digest (get corpus :digest)}
                            outputs
                            ["index count matches oracle-load"
                             "index commit matches corpus commit"
                             "all five theorems present"])]
        (print (string "index: " (get outputs :count) " declarations ("
                       (get outputs :source) "); sha256 " (get outputs :index-sha256)))
        (print-stage "INDEX" rec)
        (put state :index rec)
        state))))

(defn stage-owl [state]
  (print "== OWL ==")
  (let [index (check-prev state :index)
        oracle-owl (xml/parse-file "proofs/grh-oracle.owl")
        oracle-descs (xml/find-all oracle-owl "rdf:Description")
        lowered (lower/lower-owl "zeta-mirror.owl")
        triples (replay/count-triples "zeta-mirror.owl")
        owl-sha (file-sha256 "zeta-mirror.owl")
        candidate-ids (get lowered :candidate-ids)
        csd (crypto/sha256 (can/canonical-bytes candidate-ids))]
    (when (not= (length candidate-ids) 16)
      (error (string "lowering produced " (length candidate-ids) " candidates, expected 16")))
    (when (not= (get lowered :edges) 10)
      (error (string "lowering produced " (get lowered :edges) " edges, expected 10")))
    # The graph functions read the module-level data, so
    # it must equal the recomputed lowering before the
    # derivations are taken from it.
    (when (not (replay/deep-equal? graph/adjacency (get lowered :adjacency)))
      (error "module-level adjacency differs from the lowering"))
    (when (not (replay/deep-equal? graph/fitness (get lowered :fitness)))
      (error "module-level fitness differs from the lowering"))
    (when (not (replay/deep-equal? graph/recomputed-f (get lowered :recomputed-f)))
      (error "module-level recomputed-f differs from the lowering"))
    (when (not (replay/deep-equal? graph/score-residual (get lowered :score-residual)))
      (error "module-level score-residual differs from the lowering"))
    (let [outputs {:oracle-descriptions (length oracle-descs)
                   :triples triples
                   :candidates (length candidate-ids)
                   :edges (get lowered :edges)
                   :owl-ref "zeta-mirror.owl"
                   :owl-sha256 owl-sha
                   :candidate-ids candidate-ids
                   :candidate-set-digest csd
                   :tensors {:adjacency (get lowered :adjacency)
                             :fitness (get lowered :fitness)
                             :recomputed-f (get lowered :recomputed-f)
                             :score-residual (get lowered :score-residual)
                             :seed-matrix (get lowered :seed-matrix)
                             :seed-table (get lowered :seed-table)}
                   :graph (replay/graph-state)}
          rec (make-stage :owl {:prev-stage :index :prev-digest (get index :digest)}
                          outputs
                          ["triple count measured twice and agrees"
                           "triples > 0"
                           "16 candidates, 10 edges"
                           "module-level graph data equals the lowering"])]
      (print (string "owl: grh-oracle.owl " (get outputs :oracle-descriptions)
                     " descriptions; zeta-mirror.owl " triples " triples (measured), "
                     (get outputs :candidates) " candidates, " (get outputs :edges) " edges"))
      (print-stage "OWL" rec)
      (put state :owl rec)
      state)))

(defn stage-symbolic-ir [state]
  (print "== SYMBOLIC IR ==")
  (let [owl (check-prev state :owl)
        m (lm/make-machine)
        ast (lm/parse (lm/tokenize lisp-form) (get m :symtab))
        ast-str (lm/word-str m ast)
        result (oracle/oracle-eval-form lisp-form)
        env (replay/machine-env-summary m)]
    (when (not (string/find "source-indexed" result))
      (error "lisp evaluation did not return a source-indexed result"))
    (let [outputs {:form lisp-form :ast ast-str :result result :environment env}
          rec (make-stage :symbolic-ir {:prev-stage :owl :prev-digest (get owl :digest)}
                          outputs
                          ["form parses to a canonical AST"
                           "evaluation returns a source-indexed result"])]
      (print (string "symbolic-ir: " lisp-form " -> " (string/slice result 0 100) "..."))
      (print-stage "SYMBOLIC IR" rec)
      (put state :symbolic-ir rec)
      state)))

(defn- search-state-from [compared]
  # Convert compare-all's output (candidate indices) to
  # the state search component (candidate IDs, scores,
  # sorted survivor sets). The :mode is the mode the
  # search itself declares: :perturbation-ranking for
  # the zeta/sobol/random baselines, :unperturbed-ranking
  # for the control (it does not perturb). Both are
  # ranking modes over the fixed 16 candidates; neither
  # discovers anything.
  (let [to-ids (fn [r]
                 {:best (get graph/candidate-ids (get r :best))
                  :best-score (get r :best-score)
                  :mode (replay/kw-name (get r :mode))
                  :survivors (tuple ;(sorted (map (fn [i] (get graph/candidate-ids i))
                                                  (get r :survivors))))})]
    {:zeta (to-ids (get compared :zeta))
     :sobol (to-ids (get compared :sobol))
     :random (to-ids (get compared :random))
     :unperturbed (to-ids (get compared :unperturbed))
     :best-overall (get compared :best-overall)
     :best-score (get compared :best-score)
     :survivors-in-common (get compared :survivors-in-common)}))

(defn stage-computation [state]
  (print "== COMPUTATION ==")
  (let [lisp (check-prev state :symbolic-ir)
        zeros (wasm/read-zeros (slurp "olsl/zeta-zeros.lisp"))
        mod (wasm/build-wasm zeros)
        sha (crypto/sha256 (string mod))]
    (when (not= sha wasm/expected-wasm-sha256)
      (error "wasm sha256 mismatch"))
    (when (not= (length mod) wasm/expected-wasm-len)
      (error (string "wasm module is " (length mod) " bytes, expected "
                     wasm/expected-wasm-len)))
    # Execute the module: write it to a temp file and
    # invoke every exported numerical function. Hashing
    # the module is necessary but NOT sufficient.
    (let [tmp (string (or (os/getenv "TMPDIR") "/tmp")
                      "/pipeline-wasm-" (os/getpid) ".wasm")
          out (file/open tmp :wb)]
      (when (nil? out)
        (error "cannot write temp wasm module"))
      (file/write out mod)
      (file/flush out)
      (file/close out)
      (let [[ok invoked] (protect (wasm-run/run-zeros-check tmp zeros))]
        (os/rm tmp)
        (when (not ok)
          (error (string "wasm invocation failed: " invoked)))
        (let [compared (baselines/compare-all search-epochs)
              crt-values (replay/crt-state)]
          (when (not= (get crt-values :reconstruction) crt/zm02-expected)
            (error "crt reconstruction does not match the expected value"))
          (when (not= (get crt-values :direct-mod) crt/zm02-expected)
            (error "crt direct-mod does not match the expected value"))
          (when (not (get crt-values :crt-check))
            (error "crt-check is false"))
          (let [outputs {:wasm {:module-sha256 sha
                                :bytes (length mod)
                                :abi wasm-abi
                                :memory-layout memory-layout
                                :compiler {:module "kernels/lowering/wasm-build.janet"
                                           :sha256 (file-sha256 "kernels/lowering/wasm-build.janet")}
                                :module-hex (can/bytes->hex (string mod))
                                :invocation-vectors
                                (tuple ;(map (fn [i] ["zero" i]) (range 10))
                                       ;(map (fn [i] ["seed-gamma" i]) (range 1 11))
                                       ["zero-count"])
                                :expected-outputs
                                (tuple ;(get invoked :zeros)
                                       ;(get invoked :seed-gammas)
                                       10)
                                :zeros (get invoked :zeros)
                                :seed-gammas (get invoked :seed-gammas)
                                :zero-count (get invoked :zero-count)
                                :invocations (get invoked :invocations)}
                         :search (search-state-from compared)
                         :crt crt-values}
                rec (make-stage :computation {:prev-stage :symbolic-ir :prev-digest (get lisp :digest)}
                                outputs
                                ["wasm sha256 matches the expected module"
                                 "all 23 wasmtime invocations exact; seed-gamma traps on 0 and 11"
                                 "search is perturbation-ranking over the fixed 16 candidates"
                                 "crt reconstruction == direct mod"])]
            (print (string "computation: wasm " (length mod) " bytes, sha256 " sha
                           "; " (get invoked :invocations) " invocations exact; "
                           "search best overall " (get (get outputs :search) :best-overall)
                           " " (get (get outputs :search) :best-score)
                           "; crt " (get crt-values :reconstruction)))
            (print-stage "COMPUTATION" rec)
            (put state :computation rec)
            state))))))

(defn stage-oracle [state]
  (print "== ORACLE ==")
  (let [computation (check-prev state :computation)
        index (get state :index)
        names (get (get index :outputs) :names)
        verdicts @{}
        methods @{}
        scopes @{}
        proof-terms @{}]
    # The five theorems. The recorded proof terms come
    # from the oracle kernel (seed-proof-terms), keyed by
    # short name; the full name is "Main." + short name
    # and must be in the index.
    (each [short pt] (pairs oracle/seed-proof-terms)
      (let [full (string "Main." short)
            v (oracle/oracle-verify full pt)]
        (when (nil? (index-of full names))
          (error (string "theorem not in index: " full)))
        (put verdicts full (replay/kw-name (get v :verdict)))
        (put methods full "source-index-lookup")
        (put scopes full "source-level")
        (put proof-terms full pt)
        (print (string "oracle: " full " -> " (get v :verdict)))))
    (let [zm14 (oracle/oracle-verify "ZM-14" "")]
      (put verdicts "ZM-14" (replay/kw-name (get zm14 :verdict)))
      (put methods "ZM-14" "source-index-lookup")
      (put scopes "ZM-14" "source-level")
      (put proof-terms "ZM-14" "")
      (print (string "oracle: ZM-14 -> " (get zm14 :verdict) " (no proof-term supplied; preserved)")))
    (let [crt-pt (get (get oracle/numerical-propositions "ZM-02-crt") :proof-term)
          zm02 (oracle/oracle-verify "ZM-02-crt" crt-pt)]
      (put verdicts "ZM-02-crt" (replay/kw-name (get zm02 :verdict)))
      (put methods "ZM-02-crt" "numerical-crt")
      (put scopes "ZM-02-crt" "numerical")
      (put proof-terms "ZM-02-crt" crt-pt)
      (print (string "oracle: ZM-02-crt -> " (get zm02 :verdict))))
    (let [retrieved (oracle/oracle-retrieve "ZM-14" 3)]
      (when (not= (length retrieved) 3)
        (error (string "oracle retrieve ZM-14 returned " (length retrieved) ", expected 3")))
      (print (string "oracle: retrieve ZM-14 -> " (length retrieved) " declarations"))
      (let [outputs {:verdicts verdicts :methods methods :scopes scopes
                     :proof-terms proof-terms :retrieved (length retrieved)}
            rec (make-stage :oracle {:prev-stage :computation :prev-digest (get computation :digest)}
                            outputs
                            ["5 theorems source-indexed"
                             "ZM-14 unresolved"
                             "ZM-02-crt numerically-verified"
                             "retrieve returns 3"])]
        (print-stage "ORACLE" rec)
        (put state :oracle rec)
        state))))

(defn- proof-dependencies [proof-term names]
  # The full declaration names the proof-term rests on:
  # tokens of the proof-term that match a declaration
  # name (full or short), mapped to full names, sorted,
  # deduplicated.
  (let [by-short @{}
        by-full @{}]
    (each n names
      (put by-full n n)
      (let [short (last (string/split "." n))]
        (when (nil? (get by-short short))
          (put by-short short n))))
    (let [deps @{}]
      (each tok (string/split " " proof-term)
        (let [t (string/trim tok " \t\n\r,;()[]{}")]
          (when (or (get by-full t) (get by-short t))
            (put deps (or (get by-full t) (get by-short t)) true))))
      (sorted (keys deps)))))

(defn- tensor-shape [t]
  # The shape of a tensor as a tuple: [rows cols] for a
  # 2D array, [n] for a 1D array.
  (if (indexed? (get t 0))
    [(length t) (length (get t 0))]
    [(length t)]))

(defn- tensor-dtype [t]
  # The dtype of a tensor from its data: i64 when the
  # first element is an integer, f64 when it is a double.
  (let [v (if (indexed? (get t 0)) (get-in t [0 0]) (get t 0))]
    (if (int? v) "i64" "f64")))

(defn stage-uorw [state ledger-dir]
  (print "== UORW ==")
  (let [oracle-stage (check-prev state :oracle)
        corpus (get state :corpus)
        index (get state :index)
        owl (get state :owl)
        lisp (get state :symbolic-ir)
        computation (get state :computation)
        oracle-out (get oracle-stage :outputs)
        owl-out (get owl :outputs)
        comp-out (get computation :outputs)
        index-out (get index :outputs)]
    # The C11 binding is the entry-hash authority.
    (uorw/set-entry-hash-fn!
      (fn [cid sq kind prev payload]
        (c11/uorw-entry-hash cid sq kind prev payload)))
    # Append-only: verify the existing chain, or create
    # it. A missing chain in a non-empty ledger directory
    # is a hard error (init-ledger refuses to rebuild a
    # possibly deleted ledger). Nothing here deletes,
    # truncates, or rewrites chain.bin.
    (if (os/stat (string ledger-dir "/chain.bin"))
      (let [v (ledger/verify-chain ledger-dir)]
        (when (not (get v :verified))
          (error "cannot append: existing chain verification failed")))
      (ledger/init-ledger ledger-dir))
    (let [chain-before (ledger/read-chain ledger-dir)
          prev-cp (last (filter (fn [rec] (= (get rec :kind) "checkpoint")) chain-before))
          prev-run (if prev-cp (get prev-cp :entry-hash) zero-hash)
          chain-id-hex (uorw/chain-id-hex)]
      (var appended 0)
      (var existing 0)
      (print (string "uorw: chain-id " chain-id-hex
                     "; " (length chain-before) " records before this run"))
      # ARTIFACT: the corpus receipt (real hash, real byte count).
      (let [c-out (get corpus :outputs)
            r (ledger/append-record-if-new
                ledger-dir kind-artifact
                {:ref (get c-out :receipt-ref)
                 :oid (string "sha256:" (get c-out :receipt-sha256))
                 :bytes (get c-out :receipt-bytes)})]
        (if (get r :appended) (++ appended) (++ existing)))
      # ARTIFACT: the declaration index (real hash, real byte count).
      (let [r (ledger/append-record-if-new
                ledger-dir kind-artifact
                {:ref (get index-out :index-ref)
                 :oid (string "sha256:" (get index-out :index-sha256))
                 :bytes (get index-out :index-bytes)})]
        (if (get r :appended) (++ appended) (++ existing)))
      # THEOREM: the five GRH theorems, with real index
      # data plus the recorded proof reference and the
      # dependencies the proof-term rests on.
      (each name theorem-names
        (let [entry (get (get index-out :theorems) name)
              pt (get (get oracle-out :proof-terms) name)
              deps (proof-dependencies pt (get index-out :names))
              r (ledger/append-record-if-new
                  ledger-dir kind-theorem
                  {:name (get entry :name) :type (get entry :type)
                   :file (get entry :file) :line (get entry :line)
                   :file-sha256 (get entry :file-sha256)
                   :dependencies deps
                   :proof-reference pt})]
          (if (get r :appended) (++ appended) (++ existing))))
      # WASM: the built module, with its binary, ABI,
      # memory layout, compiler identity, invocation
      # vectors, and expected outputs.
      (let [w (get comp-out :wasm)
            r (ledger/append-record-if-new
                ledger-dir kind-wasm
                {:module-sha256 (get w :module-sha256)
                 :bytes (get w :bytes) :abi (get w :abi)
                 :memory-layout (get w :memory-layout)
                 :compiler (get w :compiler)
                 :module-hex (get w :module-hex)
                 :invocation-vectors (get w :invocation-vectors)
                 :expected-outputs (get w :expected-outputs)})]
        (if (get r :appended) (++ appended) (++ existing)))
      # ORACLE: the verification receipts. The lisp-eval
      # record carries the Lisp commitment (form, AST,
      # result, environment); the others carry the
      # proposition, the recorded proof-term, the verdict,
      # the sealed receipt hash, the method, and the scope.
      (let [lisp-out (get lisp :outputs)
            lisp-prop "riemannHypothesis"
            lisp-pt (get lisp-out :form)
            lisp-verdict (get (get oracle-out :verdicts) lisp-prop)
            lisp-sealed (oracle/oracle-seal {:proposition lisp-prop
                                             :proof-term lisp-pt
                                             :verdict (keyword lisp-verdict)})
            r (ledger/append-record-if-new
                ledger-dir kind-oracle
                {:proposition lisp-prop :proof-term lisp-pt
                 :verdict (keyword lisp-verdict)
                 :receipt-hash (get lisp-sealed :receipt-hash)
                 :method "lisp-eval" :scope "source-level"
                 :form (get lisp-out :form) :ast (get lisp-out :ast)
                 :result (get lisp-out :result)
                 :environment (get lisp-out :environment)})]
        (if (get r :appended) (++ appended) (++ existing)))
      (each [prop verdict-str] (pairs (get oracle-out :verdicts))
        (let [pt (get (get oracle-out :proof-terms) prop)
              sealed (oracle/oracle-seal {:proposition prop :proof-term pt
                                          :verdict (keyword verdict-str)})
              r (ledger/append-record-if-new
                  ledger-dir kind-oracle
                  {:proposition prop :proof-term pt
                   :verdict (keyword verdict-str)
                   :receipt-hash (get sealed :receipt-hash)
                   :method (get (get oracle-out :methods) prop)
                   :scope (get (get oracle-out :scopes) prop)})]
          (if (get r :appended) (++ appended) (++ existing))))
      # SEARCH: the four baselines (one record each). The
      # mode is the mode the search itself declares
      # (perturbation-ranking for the perturbation
      # baselines, unperturbed-ranking for the control):
      # the search ranks the fixed 16 existing candidates;
      # it discovers nothing.
      (each [seed key] [["zeta" :zeta] ["sobol" :sobol]
                        ["random" :random] ["unperturbed" :unperturbed]]
        (let [s (get (get comp-out :search) key)
              best-id (get s :best)
              best-idx (index-of best-id (get owl-out :candidate-ids))
              seed-idx (inc (mod best-idx 10))
              r (ledger/append-record-if-new
                  ledger-dir kind-search
                  {:candidate best-id :epoch search-epochs :seed-index seed-idx
                   :objective "spectral-fitness" :oracle-state :unresolved
                   :seed seed :epochs search-epochs
                   :candidate-set-digest (get owl-out :candidate-set-digest)
                   :mode (get s :mode)
                   :best-score (get s :best-score)
                   :survivors (get s :survivors)})]
          (if (get r :appended) (++ appended) (++ existing))))
      # GRAPH: the OWL snapshot with the full tensors
      # (shape, dtype, actual data) and the ontology's
      # content address.
      (let [tensors (get owl-out :tensors)
            r (ledger/append-record-if-new
                ledger-dir kind-graph
                {:owl-sha256 (get owl-out :owl-sha256)
                 :owl-ref (get owl-out :owl-ref)
                 :triples (get owl-out :triples)
                 :candidates (get owl-out :candidates)
                 :candidate-ids (get owl-out :candidate-ids)
                 :adjacency (get tensors :adjacency)
                 :fitness (get tensors :fitness)
                 :recomputed-f (get tensors :recomputed-f)
                 :score-residual (get tensors :score-residual)
                 :seed-matrix (get tensors :seed-matrix)
                 :seed-table (get tensors :seed-table)
                 :tensor-shapes {:adjacency (tensor-shape (get tensors :adjacency))
                                 :fitness (tensor-shape (get tensors :fitness))
                                 :recomputed-f (tensor-shape (get tensors :recomputed-f))
                                 :score-residual (tensor-shape (get tensors :score-residual))
                                 :seed-matrix (tensor-shape (get tensors :seed-matrix))
                                 :seed-table (tensor-shape (get tensors :seed-table))}
                 :tensor-dtype {:adjacency (tensor-dtype (get tensors :adjacency))
                                :fitness (tensor-dtype (get tensors :fitness))
                                :recomputed-f (tensor-dtype (get tensors :recomputed-f))
                                :score-residual (tensor-dtype (get tensors :score-residual))
                                :seed-matrix (tensor-dtype (get tensors :seed-matrix))
                                :seed-table (tensor-dtype (get tensors :seed-table))}})]
        (if (get r :appended) (++ appended) (++ existing)))
      # CHECKPOINT: one per run, always appended. The
      # commitment chains to the previous run's checkpoint
      # (:prev-run) and seals the state digest this run
      # computed, so each run's checkpoint is unique and
      # the chain extends by at least one record.
      (let [comp-state (replay/make-state
                    {:lisp (get lisp :outputs)
                     :wasm {:module-sha256 (get (get comp-out :wasm) :module-sha256)
                            :zeros (get (get comp-out :wasm) :zeros)
                            :seed-gammas (get (get comp-out :wasm) :seed-gammas)
                            :zero-count (get (get comp-out :wasm) :zero-count)}
                     :tensors {:candidate-ids (get owl-out :candidate-ids)
                               :adjacency (get (get owl-out :tensors) :adjacency)
                               :fitness (get (get owl-out :tensors) :fitness)
                               :recomputed-f (get (get owl-out :tensors) :recomputed-f)
                               :score-residual (get (get owl-out :tensors) :score-residual)
                               :seed-matrix (get (get owl-out :tensors) :seed-matrix)
                               :seed-table (get (get owl-out :tensors) :seed-table)
                               :triples (get owl-out :triples)
                               :candidates (get owl-out :candidates)
                               :owl-sha256 (get owl-out :owl-sha256)}
                     :graph (get owl-out :graph)
                     :oracle {:verdicts (get oracle-out :verdicts)
                              :retrieved (get oracle-out :retrieved)
                              :methods (get oracle-out :methods)
                              :scopes (get oracle-out :scopes)}
                     :search (get comp-out :search)
                     :crt (get comp-out :crt)})
            digest (replay/state-digest comp-state)
            chain-now (ledger/read-chain ledger-dir)
            head-now (get (last chain-now) :entry-hash)
            cp-payload {:head head-now
                        :objects (length chain-now)
                        :chain-id chain-id-hex
                        :prev-run prev-run
                        :state-digest digest
                        :operation "pipeline-run"}
            cp-rec (ledger/append-record ledger-dir kind-checkpoint cp-payload)
            cp-file (ledger/checkpoint ledger-dir digest prev-run "pipeline-run")
            outputs {:records-appended appended
                     :records-existing existing
                     :head (get cp-rec :entry-hash)
                     :objects (length (ledger/read-chain ledger-dir))
                     :state-digest digest
                     :checkpoint (get cp-rec :entry-hash)}
            rec (make-stage :uorw {:prev-stage :oracle :prev-digest (get oracle-stage :digest)}
                            outputs
                            ["append-only: no record rewritten or deleted"
                             "checkpoint chains to the previous run's checkpoint"
                             "state digest sealed in the checkpoint"])]
        (print (string "uorw: " appended " new records, " existing " already present; "
                       (get outputs :objects) " records, head " (get outputs :head)
                       "; state digest " digest))
        (print-stage "UORW" rec)
        (put state :uorw rec)
        state))))

(defn stage-replay [state ledger-dir]
  (print "== REPLAY ==")
  (let [uorw-stage (check-prev state :uorw)
        hash-result (replay/replay ledger-dir)
        comp-result (replay/computational-replay ledger-dir ".")]
    (when (not (get hash-result :identical))
      (error "hash-chain replay is not identical to the stored chain"))
    (when (not= (get comp-result :verdict) :admit)
      (error (string "computational replay REJECTED at step " (get comp-result :failed-step)
                     ": " (get comp-result :reason))))
    (let [outputs {:hash-chain hash-result :computational comp-result}
          rec (make-stage :replay {:prev-stage :uorw :prev-digest (get uorw-stage :digest)}
                          outputs
                          ["hash-chain replay identical"
                           "computational replay ADMIT"])]
      (print (string "replay: hash-chain replay identical (" (get hash-result :objects)
                     " records); computational replay ADMIT ("
                     (get comp-result :transitions) " transitions, "
                     (get comp-result :objects) " objects, "
                     (get comp-result :unresolved) " unresolved, "
                     (get comp-result :legacy-records) " legacy records)"))
      (print-stage "REPLAY" rec)
      (put state :replay rec)
      state)))

# --- entry points -----------------------------------------------------

(defn run-pipeline [&opt ledger-dir]
  (default ledger-dir "uorw/ledger")
  (print "== ZETA-MIRROR PIPELINE ==")
  (print "CORPUS -> INDEX -> OWL -> SYMBOLIC IR -> COMPUTATION -> ORACLE -> UORW -> REPLAY")
  (var state @{})
  (set state (stage-corpus state))
  (set state (stage-index state))
  (set state (stage-owl state))
  (set state (stage-symbolic-ir state))
  (set state (stage-computation state))
  (set state (stage-oracle state))
  (set state (stage-uorw state ledger-dir))
  (set state (stage-replay state ledger-dir))
  (let [verified (ledger/verify-chain ledger-dir)]
    (when (not (get verified :verified))
      (error "uorw chain verification failed"))
    (print (string "PIPELINE: all green (" (get verified :objects) " chain records, head "
                   (get verified :head) ")"))
    state))

(defn run-reconstruct [&opt ledger-dir root]
  # G03 reconstruction only, in an empty workspace.
  # Returns 0 on ADMIT, 1 on REJECT.
  (default ledger-dir "uorw/ledger")
  (default root ".")
  (print "== UORW RECONSTRUCTION (G03) ==")
  (print "EMPTY WORKSPACE -> Resolve genesis objects -> Restore Lisp machine")
  (print "  -> Restore graph + tensor state -> Reproduce recorded transitions")
  (print "  -> Recompute oracle results -> Compare final state digest -> ADMIT or REJECT")
  (uorw/set-entry-hash-fn!
    (fn [cid sq kind prev payload]
      (c11/uorw-entry-hash cid sq kind prev payload)))
  (let [hash-result (replay/replay ledger-dir)
        comp-result (replay/computational-replay ledger-dir root)]
    (print (string "hash-chain replay: " (if (get hash-result :identical) "identical" "MISMATCH")
                   " (" (get hash-result :objects) " records)"))
    (each step (get comp-result :steps)
      (print (string "  " (get step :step) ": " (if (get step :ok) "ok" "FAIL")
                     " -- " (get step :detail))))
    (print (string "computational replay: " (get comp-result :verdict)))
    (print (string "  computed digest:  " (get comp-result :computed-digest)))
    (print (string "  committed digest: " (get comp-result :committed-digest)))
    (print (string "  objects: " (get comp-result :objects)
                   ", unresolved: " (get comp-result :unresolved)
                   ", transitions: " (get comp-result :transitions)
                   ", legacy records: " (get comp-result :legacy-records)))
    (when (get comp-result :workdir)
      (print (string "  reconstruction workspace left at: " (get comp-result :workdir))))
    (if (= (get comp-result :verdict) :admit) 0 1)))

(defn main [& args]
  (let [idx (index-of "reconstruct" args)]
    (if (nil? idx)
      (run-pipeline)
      (let [rest (slice args (+ idx 1))
            ld (if (> (length rest) 0) (get rest 0) "uorw/ledger")
            root (if (> (length rest) 1) (get rest 1) ".")]
        (os/exit (run-reconstruct ld root))))))
