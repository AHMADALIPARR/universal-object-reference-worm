# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# main.janet -- the authoritative Janet CLI entry point.
#
# Call graph (no adapters, no foreign runtimes):
#
#   CLI
#    |
#   main.janet (this file -- dispatch)
#    |
#   Native Janet kernels (kernels/*, janet/*)
#    |
#   Computed result
#
# The production runtime, kernel dispatcher, lowering
# pipeline, and verification system invoke Janet
# implementations directly. There is no shell adapter,
# no AssemblyScript runtime, no foreign runtime in this
# path. The historical AS/Clojure implementations are
# reference oracles only; they are not required by the
# production build or the ordinary verification path.
#
# Usage (run from the repo root):
#   janet main.janet verify   -- verify all baseline results
#   janet main.janet crt      -- print the ZM-02 CRT oracle
#   janet main.janet graph    -- print SCCs, topo order, search
#   janet main.janet lower    -- run the OWL lowering
#   janet main.janet wasm     -- build the zeta-zeros WASM
#   janet main.janet help     -- this help

(import ./kernels/arithmetic/crt :as crt)
(import ./kernels/runtime/graph :as graph)
(import ./kernels/runtime/search-baselines :as baselines)
(import ./kernels/lowering/owl-lower :as lower)
(import ./kernels/lowering/wasm-build :as wasm)
(import ./kernels/symbolic/oracle :as oracle)
(import ./uorw/uorw :as uorw)
(import ./uorw/ledger :as ledger)
(import ./uorw/replay :as replay)
(import ./pipeline :as pipeline)
(import ./dot :as dotgen)
(import ./janet/lisp-machine :as lm)
(import ./worm/worm_sha256 :as crypto)

(var failures 0)

(defn check [name got want]
  (if (= got want)
    (print (string "PASS " name))
    (do (++ failures)
        (print (string "FAIL " name " -- got " got ", want " want)))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (print (string "PASS " name))
    (do (++ failures)
        (print (string "FAIL " name " -- got " got ", want " want " ±" tol)))))

(defn dag-edge-count [dag]
  (reduce + 0 (map (fn [row] (reduce + 0 row)) dag)))

(defn cmd-crt [& args]
  # The ZM-02 CRT oracle, computed from a, b, moduli.
  (let [m (crt/product crt/moduli)
        fac (crt/factor crt/zm02-m)
        res (crt/crt-reconstruct
              (map (fn [mi] (crt/mod-pos (+ crt/zm02-a crt/zm02-b) mi)) crt/moduli)
              crt/moduli)
        direct (crt/direct-mod crt/zm02-a crt/zm02-b crt/zm02-m)]
    (print (string "M = " m))
    (print (string "M factors into " (string/join (map string fac) " ")))
    (print (string "pairwise coprime: " (crt/pairwise-coprime crt/moduli)))
    (print (string "reconstruction = " res))
    (print (string "direct mod = " direct))
    (print (string "crt-check: " (crt/crt-check crt/zm02-a crt/zm02-b crt/moduli)))
    (when (not= res crt/zm02-expected)
      (error "CRT reconstruction mismatch"))
    (when (not= direct crt/zm02-expected)
      (error "direct mod mismatch"))))

(defn cmd-graph [& args]
  # SCCs, condensed DAG, topo order, fitness, search.
  (let [sccs (graph/scc)
        dag (graph/condensed-dag sccs)
        order (graph/topo-order dag)
        zeta (graph/search "zeta" 12)
        sobol (graph/search "sobol" 12)]
    (print (string "SCCs: " (length sccs)))
    (print (string "condensed DAG edges: " (dag-edge-count dag)))
    (print (string "topo order: " (string/join (map string order) " ")))
    (print (string "zeta survivor: " (get graph/candidate-ids (get zeta :best))
                   " best " (get zeta :best-score)))
    (print (string "sobol survivor: " (get graph/candidate-ids (get sobol :best))
                   " best " (get sobol :best-score)))))

(defn cmd-lower [& args]
  (let [lowered (lower/lower-owl "zeta-mirror.owl")]
    (print (string "candidates: " (length (get lowered :candidate-ids))))
    (print (string "edges: " (get lowered :edges)))))

(defn cmd-wasm [& args]
  (let [zeros (wasm/read-zeros (slurp "olsl/zeta-zeros.lisp"))
        mod (wasm/build-wasm zeros)
        sha (crypto/sha256 (string mod))]
    (print (string "wasm bytes: " (length mod)))
    (print (string "sha256: " sha))
    (when (not= sha wasm/expected-wasm-sha256)
      (error "wasm sha256 mismatch"))))

(defn cmd-verify [& args]
  # The authoritative verification: compute every baseline
  # result directly through the kernels and assert it.
  # No foreign runtime is invoked.
  (print "== Janet runtime verification ==")
  # CRT baseline.
  (let [m (crt/product crt/moduli)
        fac (crt/factor crt/zm02-m)
        res (crt/crt-reconstruct
              (map (fn [mi] (crt/mod-pos (+ crt/zm02-a crt/zm02-b) mi)) crt/moduli)
              crt/moduli)
        direct (crt/direct-mod crt/zm02-a crt/zm02-b crt/zm02-m)]
    (check "crt: M factors into 977 983 991 997" (tuple ;(map string fac)) ["977" "983" "991" "997"])
    (check "crt: moduli pairwise coprime" (crt/pairwise-coprime crt/moduli) true)
    (check "crt: product of moduli is M" m crt/zm02-m)
    (check "crt: reconstruction equals (a+b) mod M" res crt/zm02-expected)
    (check "crt: direct mod is 1111111110" direct crt/zm02-expected)
    (check "crt: crt-check on ZM-02 evidence" (crt/crt-check crt/zm02-a crt/zm02-b crt/moduli) true))
  # Graph baseline.
  (let [sccs (graph/scc)
        dag (graph/condensed-dag sccs)
        order (graph/topo-order dag)]
    (check "graph: 13 strongly connected components" (length sccs) 13)
    (check "graph: exactly 3 cycles of size 2"
           (length (filter (fn [c] (= (length c) 2)) sccs)) 3)
    (check "graph: condensed DAG has 4 edges" (dag-edge-count dag) 4)
    (check "graph: topo order covers 13" (length order) 13))
  # Fitness baseline.
  (check "fitness: all values in [0, 1]" (graph/fitness-in-range) true)
  (check "fitness: F matches recomputedF within 1e-6" (graph/fitness-matches-recomputed) true)
  (check "fitness: residuals within 5e-7" (graph/residuals-zero) true)
  # Search baseline.
  (let [zeta (graph/search "zeta" 12)
        sobol (graph/search "sobol" 12)]
    (check "search: zeta survivor is ZM-01"
           (get graph/candidate-ids (get zeta :best)) "ZM-01")
    (check-close "search: zeta best" (get zeta :best-score) 0.9605851361647086 1e-15)
    (check "search: sobol survivor is ZM-06"
           (get graph/candidate-ids (get sobol :best)) "ZM-06")
    (check-close "search: sobol best" (get sobol :best-score) 0.9484129583333292 1e-15)
    (check "search: 0 survivors in common"
           (length (filter (fn [s] (index-of s (get sobol :survivors)))
                           (get zeta :survivors))) 0))
  # Lowering baseline.
  (let [lowered (lower/lower-owl "zeta-mirror.owl")]
    (check "lower: 16 candidates" (length (get lowered :candidate-ids)) 16)
    (check "lower: 10 edges" (get lowered :edges) 10))
  # WASM baseline.
  (let [zeros (wasm/read-zeros (slurp "olsl/zeta-zeros.lisp"))
        mod (wasm/build-wasm zeros)
        sha (crypto/sha256 (string mod))]
    (check "wasm: 215 bytes" (length mod) 215)
    (check "wasm: sha256 matches committed module" sha wasm/expected-wasm-sha256))
  # Lisp machine baseline (K1): the kernel that powered the
  # bridge. Representative evaluations through the native
  # Janet machine.
  (let [m (lm/make-machine)]
    (check "lisp: (+ 1 2 3) is 6"
           (lm/word-str m (lm/machine-eval! m "(+ 1 2 3)")) "6")
    (check "lisp: (quote (a b)) is (a b)"
           (lm/word-str m (lm/machine-eval! m "(quote (a b))")) "(a b)"))
  (print (string "VERIFY: " (if (= failures 0) "all green" (string failures " failures"))))
  (os/exit (if (= failures 0) 0 1)))

(defn cmd-compare [& args]
  # The four search baselines, same candidate space and
  # budget, measured not ranked. Prints the report.
  (print (baselines/baseline-report 12)))

(defn cmd-oracle [sub & args]
  # The Lisp oracle interface against the symbolic index.
  #   janet main.janet oracle ingest [corpus-path]
  #   janet main.janet oracle retrieve <hypothesis> [k]
  #   janet main.janet oracle dependencies <theorem-id>
  #   janet main.janet oracle verify <proposition> <proof-term>
  #   janet main.janet oracle axioms <theorem-id>
  #   janet main.janet oracle typecheck <expression>
  #   janet main.janet oracle seal <proposition> <proof-term> <verdict>
  (case sub
    "ingest"
    (let [loaded (oracle/oracle-load (if (> (length args) 0) (get args 0) "proofs/grh-compact"))]
      (print (string "oracle: " (get loaded :status) " " (get loaded :count)
                     " declarations (" (get loaded :source) ")")))
    "retrieve"
    (let [hyp (get args 0)
          k (if (> (length args) 1) (scan-number (get args 1)) 5)
          results (oracle/oracle-retrieve hyp k)]
      (each r results
        (print (string "  " (get r :name) " [" (get r :kind) "] "
                       (get r :verdict) " score " (get r :score))))
      (print (string "oracle: retrieve " hyp " -> " (length results) " declarations")))
    "dependencies"
    (let [d (oracle/oracle-dependencies (get args 0))]
      (print (string "oracle: " (get d :theorem) " -> " (get d :verdict)))
      (each dep (get d :dependencies []) (print (string "  " dep))))
    "verify"
    (let [v (oracle/oracle-verify (get args 0) (get args 1))]
      (print (string "oracle: " (get v :proposition) " -> " (get v :verdict)))
      (when (get v :reason) (print (string "  " (get v :reason)))))
    "axioms"
    (let [a (oracle/oracle-axioms (get args 0))]
      (print (string "oracle: " (get a :theorem) " -> " (get a :verdict)))
      (each ax (get a :axioms []) (print (string "  " ax))))
    "typecheck"
    (let [t (oracle/oracle-typecheck (get args 0))]
      (print (string "oracle: typecheck -> " (get t :verdict))))
    "seal"
    (let [s (oracle/oracle-seal {:proposition (get args 0)
                                 :proof-term (get args 1)
                                 :verdict (keyword (get args 2))})]
      (print (string "oracle: sealed " (get s :receipt-hash) " (" (get s :verdict) ")")))
    (do (print (string "unknown oracle subcommand: " sub))
        (os/exit 1))))

(defn cmd-uorw [sub & args]
  # The UORW v1 chain lifecycle (uorw/ledger).
  #   janet main.janet uorw init <dir>
  #   janet main.janet uorw verify [dir]
  #   janet main.janet uorw replay [dir]
  #   janet main.janet uorw head [dir]
  #   janet main.janet uorw trace <candidate> [dir]
  #   janet main.janet uorw checkpoint [dir]
  (let [dir (if (> (length args) 0) (last args) "uorw/ledger")]
    (case sub
      "init"
      (let [g (ledger/init-ledger dir)]
        (print (string "uorw: ledger initialised at " dir " (genesis " (get g :entry-hash) ")")))
      "verify"
      (let [v (ledger/verify-chain dir)]
        (print (string "uorw: " (get v :objects) " records, head " (get v :head)
                       ", verified " (get v :verified)))
        (when (not (get v :verified))
          (each f (get v :failures) (print (string "  seq " (get f :sequence) ": " (get f :reason))))
          (os/exit 1)))
      "replay"
      (let [r (replay/replay dir)]
        (print (string "uorw: replay " (get r :objects) " records, identical " (get r :identical)))
        (when (not (get r :identical))
          (each m (get r :mismatches) (print (string "  seq " (get m :sequence) ": " (get m :reason))))
          (os/exit 1)))
      "head"
      (let [h (ledger/head dir)]
        (print (string "uorw: head seq " (get h :sequence) " " (get h :entry-hash))))
      "trace"
      (let [candidate (get args 0)
            tr (ledger/trace dir candidate)]
        (each rec tr
          (print (string "  seq " (get rec :sequence) " " (get rec :kind) " " (get rec :entry-hash))))
        (print (string "uorw: trace " candidate " -> " (length tr) " records")))
      "checkpoint"
      (let [cp (ledger/checkpoint dir)]
        (print (string "uorw: checkpoint " (get cp :head) " (" (get cp :objects) " records)")))
      (do (print (string "unknown uorw subcommand: " sub))
          (os/exit 1)))))

(defn cmd-pipeline [& args]
  (pipeline/run-pipeline))

(defn cmd-reconstruct [& args]
  (pipeline/run-reconstruct))

(defn cmd-dot [& args]
  (dotgen/main))

(defn cmd-help [& args]
  (print "Usage: janet main.janet <command>")
  (print "  verify   verify all baseline results (Janet runtime)")
  (print "  crt      print the ZM-02 CRT oracle")
  (print "  graph    print SCCs, topo order, search")
  (print "  compare  run the four search baselines (zeta, sobol, random, unperturbed)")
  (print "  lower    run the OWL lowering")
  (print "  wasm     build the zeta-zeros WASM")
  (print "  oracle <sub>  the Lisp oracle interface (ingest, retrieve, dependencies, verify, axioms, typecheck, seal)")
  (print "  uorw <sub>    the UORW v1 chain lifecycle (init, verify, replay, head, trace, checkpoint)")
  (print "  pipeline run CORPUS -> INDEX -> OWL -> LISP -> WASM -> ORACLE -> UORW -> REPLAY")
  (print "  reconstruct  rebuild the computational state from genesis in an empty workspace (ADMIT or REJECT)")
  (print "  dot      generate Graphviz DOT + SVG from runtime state (graphs/)")
  (print "  help     this help"))

(defn main [& args]
  (let [cmd (if (> (length args) 1) (get args 1) "help")]
    (case cmd
      "verify" (cmd-verify)
      "crt" (cmd-crt)
      "graph" (cmd-graph)
      "compare" (cmd-compare)
      "lower" (cmd-lower)
      "wasm" (cmd-wasm)
      "oracle" (cmd-oracle (if (> (length args) 2) (get args 2) "") ;(tuple ;(slice args 3)))
      "uorw" (cmd-uorw (if (> (length args) 2) (get args 2) "") ;(tuple ;(slice args 3)))
      "pipeline" (cmd-pipeline)
      "reconstruct" (cmd-reconstruct)
      "dot" (cmd-dot)
      "help" (cmd-help)
      (do (print (string "unknown command: " cmd))
          (cmd-help)
          (os/exit 1)))))
