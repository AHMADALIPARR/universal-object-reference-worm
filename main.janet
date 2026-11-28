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

# K1-K124 inventory (from kernels/README.md status table):
# 124 entries, k 1..124, all distinct, none missing.
(def freeze-kernels
  [
  {:k 1 :title "Lisp machine evaluator" :module "janet/lisp-machine.janet" :test "janet/test.janet" :status :verified}
  {:k 2 :title "Fibonacci phi-power / TRS exact arithmetic" :module "janet/resonance.janet" :test "janet/test-resonance.janet" :status :verified}
  {:k 3 :title "Paragraph-aware text chunker with overlap" :module "janet/chunking.janet" :test "janet/test-chunking.janet" :status :verified}
  {:k 4 :title "Chunk overlap dedup / longest suffix-prefix join" :module "janet/dedup.janet" :test "janet/test-dedup.janet" :status :verified}
  {:k 5 :title "SHA-1 deterministic UUID-v5-style IDs" :module "janet/sha1.janet" :test "janet/test-sha1.janet" :status :verified}
  {:k 6 :title "SHA-256 digest helpers" :module "janet/sha256-digest.janet" :test "janet/test-sha256.janet" :status :verified}
  {:k 7 :title "Embedding invocation: mean-pool + L2-normalize" :module "janet/embedding.janet" :test "janet/test-embedding.janet" :status :verified}
  {:k 8 :title "ONNX MiniLM embedding, 384-dim" :module "janet/onnx-embedding.janet" :test "janet/test-onnx-embedding.janet" :status :verified}
  {:k 9 :title "Cosine vector search, Qdrant" :module "janet/qdrant-search.janet" :test "janet/test-qdrant-search.janet" :status :verified}
  {:k 10 :title "Token-bucket rate limiter" :module "kernels/runtime/rate-limiter.janet" :test "kernels/runtime/test-rate-limiter.janet" :status :verified}
  {:k 11 :title "Search dedup + rank + snippet truncate" :module "kernels/runtime/search-dedup.janet" :test "kernels/runtime/test-search-dedup.janet" :status :verified}
  {:k 12 :title "Tag frequency aggregation + set merge/remove" :module "kernels/transforms/tags.janet" :test "kernels/transforms/test-tags.janet" :status :verified}
  {:k 13 :title "Analytics aggregation" :module "kernels/runtime/analytics.janet" :test "kernels/runtime/test-analytics.janet" :status :verified}
  {:k 14 :title "Hiccup HTML renderer + escaping" :module "kernels/transforms/hiccup.janet" :test "kernels/transforms/test-hiccup.janet" :status :verified}
  {:k 15 :title "SSE broadcast + polling" :module "kernels/runtime/sse.janet" :test "kernels/runtime/test-sse.janet" :status :verified}
  {:k 16 :title "S-expression reader" :module "kernels/symbolic/sexp-reader.janet" :test "kernels/symbolic/test-sexp-reader.janet" :status :verified}
  {:k 17 :title "Form\xE2\x86\x92knowledge compiler" :module "kernels/transforms/form-compiler.janet" :test "kernels/transforms/test-form-compiler.janet" :status :verified}
  {:k 18 :title "EmojiScript lexer" :module "kernels/symbolic/emojiscript-lexer.janet" :test "kernels/symbolic/test-emojiscript-lexer.janet" :status :verified}
  {:k 19 :title "EmojiScript stack VM" :module "kernels/symbolic/emojiscript-vm.janet" :test "kernels/symbolic/test-emojiscript-vm.janet" :status :verified}
  {:k 20 :title "Capability downgrade shift" :module "kernels/symbolic/capability-downgrade.janet" :test "kernels/symbolic/test-capability-downgrade.janet" :status :verified}
  {:k 21 :title "Deterministic world serializer" :module "kernels/memory/world-serializer.janet" :test "kernels/memory/test-world-serializer.janet" :status :verified}
  {:k 22 :title "Defensive restore, 5 stages" :module "kernels/memory/world-restore.janet" :test "kernels/memory/test-world-restore.janet" :status :verified}
  {:k 23 :title "Explicit machine state + stack ops" :module "kernels/memory/explicit-state.janet" :test "kernels/memory/test-explicit-state.janet" :status :verified}
  {:k 24 :title "Mutation journal gate" :module "kernels/memory/mutation-journal.janet" :test "kernels/memory/test-mutation-journal.janet" :status :verified}
  {:k 25 :title "Opcode whitelist patch validation" :module "kernels/memory/patch-validator.janet" :test "kernels/memory/test-patch-validator.janet" :status :verified}
  {:k 26 :title "Deterministic replay + rollback" :module "kernels/memory/replay.janet" :test "kernels/memory/test-replay.janet" :status :verified}
  {:k 27 :title "NASM mutation gate + Blake3/Ed25519" :module "kernels/memory/native-mutation-gate.janet" :test "kernels/memory/test-native-mutation-gate.janet" :status :verified}
  {:k 28 :title "WASM crypto bridge" :module "kernels/memory/wasm-crypto-bridge.janet" :test "kernels/memory/test-wasm-crypto-bridge.janet" :status :verified}
  {:k 29 :title "Proof-cert validation + bitmask + cost model" :module "kernels/constraints/proof-cert.janet" :test "kernels/constraints/test-proof-cert.janet" :status :verified}
  {:k 30 :title "JIT ledger: hashing, signing, 8-gate append, JSONL, stats" :module "kernels/constraints/jit-ledger.janet" :test "kernels/constraints/test-jit-ledger.janet" :status :verified}
  {:k 31 :title "LTMS conflict resolution" :module "kernels/constraints/ltms-conflict.janet" :test "kernels/constraints/test-ltms-conflict.janet" :status :verified}
  {:k 32 :title "LTMS exponential confidence decay" :module "kernels/constraints/ltms-decay.janet" :test "kernels/constraints/test-ltms-decay.janet" :status :verified}
  {:k 33 :title "LTMS subsumption transitive closure" :module "kernels/constraints/ltms-subsumption.janet" :test "kernels/constraints/test-ltms-subsumption.janet" :status :verified}
  {:k 34 :title "LTMS rule-limit guard + complexity" :module "kernels/constraints/ltms-rule-limit.janet" :test "kernels/constraints/test-ltms-rule-limit.janet" :status :verified}
  {:k 35 :title "REPL command dispatch + history" :module "kernels/runtime/repl-dispatch.janet" :test "kernels/runtime/test-repl-dispatch.janet" :status :verified}
  {:k 36 :title "MCP tool dispatch + zod validation" :module "kernels/runtime/mcp-dispatch.janet" :test "kernels/runtime/test-mcp-dispatch.janet" :status :verified}
  {:k 37 :title "UUID v4 generation" :module "kernels/runtime/uuid-gen.janet" :test "kernels/runtime/test-uuid-gen.janet" :status :verified}
  {:k 38 :title "Emoji benchmark timing" :module "kernels/runtime/emoji-bench.janet" :test "kernels/runtime/test-emoji-bench.janet" :status :verified}
  {:k 39 :title "Gravity scoring" :module "kernels/arithmetic/gravity-score.janet" :test "kernels/arithmetic/test-gravity-score.janet" :status :verified}
  {:k 40 :title "djb2 string hash" :module "kernels/arithmetic/djb2.janet" :test "kernels/arithmetic/test-djb2.janet" :status :verified}
  {:k 41 :title "SHA-256 hash-chain seal + verify" :module "kernels/arithmetic/worm-seal.janet" :test "kernels/arithmetic/test-worm-seal.janet" :status :verified}
  {:k 42 :title "Forth stack VM" :module "kernels/symbolic/forth-vm.janet" :test "kernels/symbolic/test-forth-vm.janet" :status :verified}
  {:k 43 :title "S-expression parsing" :module "kernels/symbolic/deed-sexp.janet" :test "kernels/symbolic/test-deed-sexp.janet" :status :verified}
  {:k 44 :title "Deed validation V1\xE2\x80\x93V8" :module "kernels/algebra/deed-validation.janet" :test "kernels/algebra/test-deed-validation.janet" :status :verified}
  {:k 45 :title "WebSocket frame codec" :module "kernels/runtime/websocket-codec.janet" :test "kernels/runtime/test-websocket-codec.janet" :status :verified}
  {:k 46 :title "EmojiScript stack VM (orchestrator)" :module "kernels/symbolic/emojiscript-vm-orch.janet" :test "kernels/symbolic/test-emojiscript-vm-orch.janet" :status :verified}
  {:k 47 :title "Ed25519 signing + SHA-256 watermark" :module "kernels/arithmetic/ed25519-watermark.janet" :test "kernels/arithmetic/test-ed25519-watermark.janet" :status :verified}
  {:k 48 :title "ICP state-drift detection" :module "kernels/runtime/icp-drift.janet" :test "kernels/runtime/test-icp-drift.janet" :status :verified}
  {:k 49 :title "Prolog gravity classification + gating" :module "kernels/arithmetic/prolog-gravity.janet" :test "kernels/arithmetic/test-prolog-gravity.janet" :status :verified}
  {:k 50 :title "Repository metric aggregation" :module "kernels/runtime/repo-metrics.janet" :test "kernels/runtime/test-repo-metrics.janet" :status :verified}
  {:k 51 :title "Lisp tree-walking evaluator (Rust machine)" :module "kernels/symbolic/lisp-machine-rs.janet" :test "kernels/symbolic/test-lisp-machine-rs.janet" :status :verified}
  {:k 52 :title "Lisp s-expression parser, live `parse_and_alloc` path" :module "kernels/symbolic/lisp-parser-rs.janet" :test "kernels/symbolic/test-lisp-parser-rs.janet" :status :verified}
  {:k 53 :title "Lisp agent heap, mark-and-sweep" :module "kernels/memory/lisp-heap.janet" :test "kernels/memory/test-lisp-heap.janet" :status :verified}
  {:k 54 :title "Lisp environment store + word/symbol model" :module "kernels/symbolic/lisp-word.janet" :test "kernels/symbolic/test-lisp-word.janet" :status :verified}
  {:k 55 :title "World dump / vault / checkpoint chain" :module "kernels/memory/world-dump.janet" :test "kernels/memory/test-world-dump.janet" :status :verified}
  {:k 56 :title "FORGE collision registry" :module "kernels/memory/forge-registry.janet" :test "kernels/memory/test-forge-registry.janet" :status :verified}
  {:k 57 :title "FORGE generation engine" :module "kernels/memory/forge-engine.janet" :test "kernels/memory/test-forge-engine.janet" :status :verified}
  {:k 58 :title "HolyC mini-interpreter" :module "kernels/symbolic/holyc-interp.janet" :test "kernels/symbolic/test-holyc-interp.janet" :status :verified}
  {:k 59 :title "miniKanren relational evaluator evalo + unify" :module "kernels/symbolic/minikanren.janet" :test "kernels/symbolic/test-minikanren.janet" :status :verified}
  {:k 60 :title "Relational tag pipeline + EmojiScript stack VM" :module "kernels/symbolic/relational-pipeline.janet" :test "kernels/symbolic/test-relational-pipeline.janet" :status :verified}
  {:k 61 :title "Tree-invert synthesis demo" :module "kernels/symbolic/tree-invert.janet" :test "kernels/symbolic/test-tree-invert.janet" :status :verified}
  {:k 62 :title "TRS / \xCF\x86 orchestrator arithmetic" :module "kernels/algebra/trs-ruby.janet" :test "kernels/algebra/test-trs-ruby.janet" :status :verified}
  {:k 63 :title "JIT HTTP gateway" :module "kernels/runtime/jit-gateway.janet" :test "kernels/runtime/test-jit-gateway.janet" :status :verified}
  {:k 64 :title "GitLab WORM chain" :module "kernels/arithmetic/gitlab-worm-chain.janet" :test "kernels/arithmetic/test-gitlab-worm-chain.janet" :status :verified}
  {:k 65 :title "GitLab webhook \xE2\x86\x92 ROBOB \xE2\x86\x92 Abzu \xE2\x86\x92 GitLab API" :module "kernels/runtime/gitlab-webhook.janet" :test "kernels/runtime/test-gitlab-webhook.janet" :status :verified}
  {:k 66 :title "JS Lisp evaluator" :module "kernels/symbolic/lisp-bridge-js.janet" :test "kernels/symbolic/test-lisp-bridge-js.janet" :status :verified}
  {:k 67 :title "Lisp REPL" :module "kernels/symbolic/lisp-repl.janet" :test "kernels/symbolic/test-lisp-repl.janet" :status :verified}
  {:k 68 :title "injected worm runtime" :module nil :test nil :status :excluded}
  {:k 69 :title "injected worm runtime" :module nil :test nil :status :excluded}
  {:k 70 :title "injected worm runtime" :module nil :test nil :status :excluded}
  {:k 71 :title "Tag refinement + self-correction" :module "kernels/transforms/tag-refinement.janet" :test "kernels/transforms/test-tag-refinement.janet" :status :verified}
  {:k 72 :title "LiquidHaskell relational spec" :module "kernels/algebra/liquid-haskell.janet" :test "kernels/algebra/test-liquid-haskell.janet" :status :verified}
  {:k 73 :title "Machine-client handshake / seal chain" :module "kernels/memory/machine-handshake.janet" :test "kernels/memory/test-machine-handshake.janet" :status :verified}
  {:k 74 :title "Semantic passes router" :module "kernels/runtime/semantic-passes.janet" :test "kernels/runtime/test-semantic-passes.janet" :status :verified}
  {:k 75 :title "Claim guard / SGML + hedge check" :module "kernels/transforms/claimguard.janet" :test "kernels/transforms/test-claimguard.janet" :status :verified}
  {:k 76 :title "Bifrost policy decision" :module "kernels/constraints/bifrost-policy.janet" :test "kernels/constraints/test-bifrost-policy.janet" :status :verified}
  {:k 77 :title "Bifrost audit chain: CID / seal / DAG / WORM / verify" :module "kernels/constraints/bifrost-audit.janet" :test "kernels/constraints/test-bifrost-audit.janet" :status :verified}
  {:k 78 :title "JIT compile policy: opt level + gas budget" :module "kernels/constraints/jit-compile-policy.janet" :test "kernels/constraints/test-jit-compile-policy.janet" :status :verified}
  {:k 79 :title "Context hydrator" :module "kernels/runtime/context-hydrator.janet" :test "kernels/runtime/test-context-hydrator.janet" :status :verified}
  {:k 80 :title "Dialect compilers: EmojiScript / PoetCode / Scratch \xE2\x86\x92 SoulFunc" :module "kernels/runtime/dialect-compilers.janet" :test "kernels/runtime/test-dialect-compilers.janet" :status :verified}
  {:k 81 :title "LispMachine composition" :module "kernels/symbolic/lisp-machine-compose.janet" :test "kernels/symbolic/test-lisp-machine-compose.janet" :status :verified}
  {:k 82 :title "Buddy allocator" :module "kernels/memory/buddy-alloc.janet" :test "kernels/memory/test-buddy-alloc.janet" :status :verified}
  {:k 83 :title "Soul agent + bus" :module "kernels/runtime/soul-agent.janet" :test "kernels/runtime/test-soul-agent.janet" :status :verified}
  {:k 84 :title "Soul narrator" :module "kernels/runtime/soul-narrator.janet" :test "kernels/runtime/test-soul-narrator.janet" :status :verified}
  {:k 85 :title "SoulVM runtime + Cranelift JIT + bridge + genesis" :module "kernels/runtime/soulvm-runtime.janet" :test "kernels/runtime/test-soulvm-runtime.janet" :status :verified}
  {:k 86 :title "Immix GC heap" :module "kernels/memory/immix-gc.janet" :test "kernels/memory/test-immix-gc.janet" :status :verified}
  {:k 87 :title "Silverback capability system" :module "kernels/memory/capability-system.janet" :test "kernels/memory/test-capability-system.janet" :status :verified}
  {:k 88 :title "BLAKE3 hash (pure Janet)" :module "kernels/arithmetic/blake3.janet" :test "kernels/arithmetic/test-blake3.janet" :status :verified}
  {:k 89 :title "BLAKE3 verify (WASM wrapper)" :module "kernels/arithmetic/blake3-verify.janet" :test "kernels/arithmetic/test-blake3-verify.janet" :status :verified}
  {:k 90 :title "BLAKE3 verify (NASM stub, real verification)" :module "kernels/arithmetic/blake3-verify-stub.janet" :test "kernels/arithmetic/test-blake3-verify-stub.janet" :status :verified}
  {:k 91 :title "BLAKE3 verify (NASM production)" :module "kernels/arithmetic/blake3-verify-prod.janet" :test "kernels/arithmetic/test-blake3-verify-prod.janet" :status :verified}
  {:k 92 :title "Ed25519 verify (pure Janet)" :module "kernels/arithmetic/ed25519-verify.janet" :test "kernels/arithmetic/test-ed25519-verify.janet" :status :verified}
  {:k 93 :title "Ed25519 verify (NASM stub, real verification)" :module "kernels/arithmetic/ed25519-verify-stub.janet" :test "kernels/arithmetic/test-ed25519-verify-stub.janet" :status :verified}
  {:k 94 :title "Ed25519 verify (NASM production)" :module "kernels/arithmetic/ed25519-verify-prod.janet" :test "kernels/arithmetic/test-ed25519-verify-prod.janet" :status :verified}
  {:k 95 :title "Mutation validation gate (8-point, WASM)" :module "kernels/arithmetic/validate-mutation.janet" :test "kernels/arithmetic/test-validate-mutation.janet" :status :verified}
  {:k 96 :title "Mutation validation gate (NASM, 8-point)" :module "kernels/memory/mutation-validate-gate.janet" :test "kernels/memory/test-mutation-validate-gate.janet" :status :verified}
  {:k 97 :title "Generation monotonicity helper" :module "kernels/memory/generation-monotonic.janet" :test "kernels/memory/test-generation-monotonic.janet" :status :verified}
  {:k 98 :title "Proof certificate validation (WASM)" :module "kernels/arithmetic/proof-cert-wasm.janet" :test "kernels/arithmetic/test-proof-cert-wasm.janet" :status :verified}
  {:k 99 :title "EmojiScript parse + compile to IR" :module "kernels/arithmetic/emojiscript-ir.janet" :test "kernels/arithmetic/test-emojiscript-ir.janet" :status :verified}
  {:k 100 :title "EmojiScript native codegen" :module "kernels/arithmetic/emojiscript-codegen.janet" :test "kernels/arithmetic/test-emojiscript-codegen.janet" :status :excluded-stub}
  {:k 101 :title "WASM module initialization" :module "kernels/arithmetic/init-wasm.janet" :test "kernels/arithmetic/test-init-wasm.janet" :status :verified}
  {:k 102 :title "Node.js binding wrappers" :module "kernels/arithmetic/binding-wrappers.janet" :test "kernels/arithmetic/test-binding-wrappers.janet" :status :verified}
  {:k 103 :title "SGML grove parser" :module "kernels/symbolic/sgml-grove.janet" :test "kernels/symbolic/test-sgml-grove.janet" :status :verified}
  {:k 104 :title "miniKanren unification core" :module "kernels/symbolic/minikanren-unify.janet" :test "kernels/symbolic/test-minikanren-unify.janet" :status :verified}
  {:k 105 :title "DSSSL synthesis kernel" :module "kernels/transforms/dsssl-synthesis.janet" :test "kernels/transforms/test-dsssl-synthesis.janet" :status :verified}
  {:k 106 :title "DSSSL rule evaluator" :module "kernels/transforms/dsssl-rules.janet" :test "kernels/transforms/test-dsssl-rules.janet" :status :verified}
  {:k 107 :title "Append synthesis + pseudo-Z3 validation" :module "kernels/transforms/append-synthesis.janet" :test "kernels/transforms/test-append-synthesis.janet" :status :verified}
  {:k 108 :title "Receipt signing + Lean certificate generation" :module "kernels/lowering/receipt-signing.janet" :test "kernels/lowering/test-receipt-signing.janet" :status :verified}
  {:k 109 :title "Receipt verification" :module "kernels/lowering/receipt-verification.janet" :test "kernels/lowering/test-receipt-verification.janet" :status :verified}
  {:k 110 :title "Partition-number ASP recurrence (Euler pentagonal)" :module "kernels/arithmetic/partition-numbers.janet" :test "kernels/arithmetic/test-partition-numbers.janet" :status :verified}
  {:k 111 :title "Lean proof synthesizer (ASP trace \xE2\x86\x92 complete Lean 4 proof)" :module "kernels/lowering/lean-synthesizer.janet" :test "kernels/lowering/test-lean-synthesizer.janet" :status :verified}
  {:k 112 :title "Lisp machine step dispatch + run loop" :module "kernels/symbolic/lisp-step-dispatch.janet" :test "kernels/symbolic/test-lisp-step-dispatch.janet" :status :verified}
  {:k 113 :title "Mutation gate + journal + rollback/replay" :module "kernels/memory/mutation-gate-journal.janet" :test "kernels/memory/test-mutation-gate-journal.janet" :status :verified}
  {:k 114 :title "World construction, validation, allocation" :module "kernels/memory/world-construction.janet" :test "kernels/memory/test-world-construction.janet" :status :verified}
  {:k 115 :title "Canonical dump encoding + defensive restore" :module "kernels/memory/dump-restore.janet" :test "kernels/memory/test-dump-restore.janet" :status :verified}
  {:k 116 :title "Lean / Coq formal artifact" :module nil :test nil :status :keep-intact}
  {:k 117 :title "Lean / Coq formal artifact" :module nil :test nil :status :keep-intact}
  {:k 118 :title "Lean proof-certificate codec (157-byte)" :module "kernels/constraints/proof-cert-codec.janet" :test "kernels/constraints/test-proof-cert-codec.janet" :status :verified}
  {:k 119 :title "PL/I primitive-type validators + invariant checkers" :module "kernels/constraints/pli-validators.janet" :test "kernels/constraints/test-pli-validators.janet" :status :verified}
  {:k 120 :title "Clojure \xE2\x86\x92 EmojiScript compiler" :module "kernels/transforms/clojure-emojiscript.janet" :test "kernels/transforms/test-clojure-emojiscript.janet" :status :verified}
  {:k 121 :title "SoulVM / sovereign-runtime evaluator" :module "kernels/symbolic/soulvm-evaluator.janet" :test "kernels/symbolic/test-soulvm-evaluator.janet" :status :verified}
  {:k 122 :title "ONNX embedding bridge" :module "kernels/arithmetic/onnx-bridge.janet" :test "kernels/arithmetic/test-onnx-bridge.janet" :status :verified}
  {:k 123 :title "Lean / Coq formal artifact" :module nil :test nil :status :keep-intact}
  {:k 124 :title "Remaining runtime kernels" :module "kernels/runtime/remaining-runtime.janet" :test "kernels/runtime/test-remaining-runtime.janet" :status :verified}
  ])


# --- K1-K124 freeze seal ---------------------------------------------
# The freeze seals the K1-K124 computational substrate (Ahmad,
# 2026-11-27 21:54 PST): the 126-test inventory, 5,762 assertion
# results, source digests, kernel inventory, and exclusion evidence,
# into the persistent UORW chain. `janet main.janet freeze` re-runs
# the 126 tests itself, writes audit/freeze-k1-k124.jdn, appends an
# :artifact record and a CHECKPOINT, and verifies the chain.
# Fail-closed: any test failure, any count mismatch, or any chain
# verification failure exits nonzero and appends nothing.
# No new record kinds, no ledger changes, no gates: a sealing
# operation only.

(def freeze-expected-files 126)
(def freeze-expected-checks 5774)
(def freeze-ledger-dir "uorw/ledger")
(def freeze-path "audit/freeze-k1-k124.jdn")
(def freeze-operation "freeze-k1-k124")
(def freeze-zero-hash (string/repeat "0" 64))
# The Z3 checker test is OUT OF SCOPE for this seal: the Z3 checker
# (kernels/symbolic/z3-check.janet) is a new kernel added after the
# freeze order (2026-11-27 22:43 PST), not one of K1-K124, and its
# test is slow (exceeds the 300s bound) with two failing
# memory-limit expectations. It is listed in the freeze file as
# out-of-scope, not silently skipped.
# The QLB demo-chain test is OUT OF SCOPE for this seal: it tests
# the QLB demonstration chain (uorw/qlb-demo-chain.janet), not one
# of K1-K124, and was added after the freeze order to satisfy the
# gate's kernel-module coverage check. It is listed in the freeze
# file as out-of-scope, not silently skipped.
(def freeze-out-of-scope ["kernels/symbolic/test-z3-check.janet"
                          "uorw/tests/test-qlb-demo-chain.janet"])
# Integration + supporting tests that are part of the frozen 126
# but are not K-kernel tests: the pipeline replay, the UORW chain
# tests, and the AS-engine / lowering / oracle / search substrate
# tests. (The K-kernel test files come from freeze-kernels :test.)
(def freeze-extra-tests
  ["tests/test-pipeline-replay.janet"
   "uorw/c11/test-uorw-chain.janet"
   "uorw/tests/test-uorw.janet"
   "kernels/arithmetic/test-crt.janet"
   "kernels/lowering/test-lowering.janet"
   "kernels/runtime/test-graph.janet"
   "kernels/runtime/test-search-baselines.janet"
   "kernels/symbolic/test-oracle.janet"])

(defn- freeze-fail [msg]
  # Fail closed: print the reason and exit nonzero. Nothing
  # is appended after this is called (callers check the
  # gate before any ledger write).
  (print (string "FREEZE FAIL: " msg))
  (os/exit 1))

(defn- freeze-jdn [v]
  # Deterministic JDN serialization: dictionary keys sorted by
  # string form, doubles with %.17g (the ledger's round-trip
  # rule). Mirrors ledger/value->jdn but sorts pairs, so a re-run
  # produces byte-identical output (required: the artifact's
  # content address must be stable across runs, or the
  # idempotency check would see a different payload-hash).
  (cond
    (nil? v) "nil"
    (boolean? v) (if v "true" "false")
    (keyword? v) (string/format "%q" v)
    (string? v) (string/format "%q" v)
    (int? v) (string v)
    (number? v)
    (let [s (string/format "%.17g" v)]
      (if (and (not (string/find "." s)) (not (string/find "e" s)) (not (string/find "E" s)))
        (string s ".0")
        s))
    (dictionary? v)
    (string "{" (string/join
                  (map (fn [[k val]] (string (freeze-jdn k) " " (freeze-jdn val)))
                       (sorted (pairs v)
                               (fn [a b] (< (string (get a 0)) (string (get b 0))))))
                  " ") "}")
    (indexed? v)
    (string "[" (string/join (map freeze-jdn v) " ") "]")
    (string/format "%q" v)))

(defn- freeze-basename [path]
  (last (string/split "/" path)))

(defn- freeze-dirname [path]
  (let [parts (string/split "/" path)]
    (if (= (length parts) 1)
      "."
      (string/join (slice parts 0 (- (length parts) 1)) "/"))))

(defn- freeze-walk [dir acc pred]
  # Recursively walk dir (repo-relative, "" for the root),
  # pushing repo-relative file paths satisfying pred.
  # Skips .git. Returns acc.
  (each name (os/dir (if (= dir "") "." dir))
    (when (not= name ".git")
      (let [rel (if (= dir "") name (string dir "/" name))
            mode (os/stat rel :mode)]
        (cond
          (= mode :directory) (freeze-walk rel acc pred)
          (pred rel) (array/push acc rel)))))
  acc)

(defn- freeze-test-file? [rel]
  # A Janet test file: a .janet file named test-*.janet or
  # test.janet (verify.sh stage 2 step 5 discovery). The
  # .janet suffix matters: test-gate-negative.sh and
  # test-chain.c are not Janet tests.
  (and (string/has-suffix? ".janet" rel)
       (let [base (freeze-basename rel)]
         (or (string/has-prefix? "test-" base) (= base "test.janet")))))

(defn- freeze-module-file? [rel]
  # A kernel source module: a .janet file that is not a test
  # and not under a data/ directory (data is committed data,
  # not source; verify.sh step 5b excludes it the same way).
  (and (string/has-suffix? ".janet" rel)
       (not (freeze-test-file? rel))
       (nil? (string/find "/data/" (string "/" rel "/")))))

(defn- freeze-parse-checks [out]
  # The last CHECKS line: "CHECKS <passed>/<total> FAILURES <n>".
  # Returns {:passed N :total N :failures N} or nil.
  (var found nil)
  (each line (string/split "\n" out)
    (let [parts (string/split " " (string/trim line))]
      (when (and (= (length parts) 4)
                 (= (get parts 0) "CHECKS")
                 (= (get parts 2) "FAILURES"))
        (let [pt (string/split "/" (get parts 1))
              p (scan-number (get pt 0))
              t (scan-number (get pt 1))
              f (scan-number (get parts 3))]
          (when (and p t f (int? p) (int? t) (int? f))
            (set found {:passed p :total t :failures f}))))))
  found)

(var freeze-spawn-counter 0)

(defn- freeze-run-one-test [janet-bin rel]
  # Run one test file from its own directory (tests import
  # sibling modules by relative path), under the same 300s
  # bound verify.sh uses. Output is captured to temp files
  # (the wasm-run.janet pattern: os/spawn :pipe streams are
  # not readable with slurp/file-read in this Janet).
  # Returns {:path rel :passed N :total N :failures N
  #          :status :pass/:fail :reason <str>}.
  (let [dir (freeze-dirname rel)
        base (freeze-basename rel)
        tag (string (or (os/getenv "TMPDIR") "/tmp")
                    "/freeze-test-" (os/getpid) "-" (++ freeze-spawn-counter))
        out-path (string tag ".out")
        err-path (string tag ".err")
        of (file/open out-path :w)
        ef (file/open err-path :w)]
    (when (or (nil? of) (nil? ef))
      (freeze-fail "cannot open test capture files"))
    (let [[ok proc] (protect
                      (os/spawn ["timeout" "300" janet-bin base] :p
                                {:out of :err ef :cd dir}))]
      (file/close of)
      (file/close ef)
      (when (not ok)
        (os/rm out-path) (os/rm err-path)
        (freeze-fail (string "spawn failed for " rel ": " proc)))
      (os/proc-wait proc)
      (let [rc (get proc :return-code)
            out (slurp out-path)
            err (slurp err-path)]
        (os/rm out-path)
        (os/rm err-path)
        (let [checks (freeze-parse-checks out)]
          (cond
            (not= rc 0)
            {:path rel :passed 0 :total 0 :failures 0 :status :fail
             :reason (string "exit " rc
                             (if (> (length (string/trim err)) 0)
                               (string ": " (string/slice (string/trim err) 0 200))
                               ""))}
            (nil? checks)
            {:path rel :passed 0 :total 0 :failures 0 :status :fail
             :reason "no CHECKS line"}
            (or (not= (get checks :failures) 0)
                (not= (get checks :passed) (get checks :total)))
            {:path rel :passed (get checks :passed) :total (get checks :total)
             :failures (get checks :failures) :status :fail
             :reason (string "CHECKS " (get checks :passed) "/"
                             (get checks :total) " FAILURES "
                             (get checks :failures))}
            {:path rel :passed (get checks :passed) :total (get checks :total)
             :failures 0 :status :pass :reason ""}))))))

(defn- freeze-run-tests [janet-bin in-scope]
  # Run the in-scope tests. Returns the results array.
  # Fail-closed on any failure or any count mismatch.
  (var total-passed 0)
  (let [results @[]]
    (each rel in-scope
      (let [r (freeze-run-one-test janet-bin rel)]
        (array/push results r)
        (if (= (get r :status) :pass)
          (+= total-passed (get r :passed))
          (print (string "freeze: test failed: " rel
                         " (" (get r :reason) ")")))))
    (let [failed (filter (fn [r] (not= (get r :status) :pass)) results)]
      (when (> (length failed) 0)
        (freeze-fail (string (length failed) " test file(s) failed; nothing sealed"))))
    (when (not= total-passed freeze-expected-checks)
      (freeze-fail (string "total checks " total-passed
                           ", expected " freeze-expected-checks)))
    (print (string "freeze: " (length results) " test files green, "
                   total-passed " checks passed, 0 failures"))
    results))

(defn- freeze-build-data [results]
  # Build the freeze data structure (tests, summary, digests,
  # kernels, exclusions) and return [freeze-text freeze-sha
  # freeze-bytes]. The file is written by the caller.
  (let [mod-files (sorted
                    (reduce (fn [acc d]
                              (freeze-walk d acc freeze-module-file?))
                            @[] ["kernels" "janet"]))
        digests (map (fn [p]
                       {:path p :sha256 (crypto/sha256 (slurp p))})
                     mod-files)
        digest-by-path (do (let [t @{}]
                             (each d digests (put t (get d :path) (get d :sha256)))
                             t))
        test-by-path (do (let [t @{}]
                           (each r results (put t (get r :path) (get r :passed)))
                           t))
        kernels (map (fn [e]
                       (let [t (get e :test)
                             checks (if t (get test-by-path t) nil)
                             mod (get e :module)
                             sha (if mod (get digest-by-path mod) nil)]
                         {:k (get e :k) :title (get e :title)
                          :module mod :status (get e :status)
                          :test t :checks checks :sha256 sha}))
                     freeze-kernels)
        k64 (find (fn [e] (= (get e :k) 64)) kernels)
        k41 (find (fn [e] (= (get e :k) 41)) kernels)
        k100 (find (fn [e] (= (get e :k) 100)) kernels)
        out-scope (filter (fn [p] (not (nil? (index-of p freeze-out-of-scope))))
                          (sorted (freeze-walk "" @[] freeze-test-file?)))
        exclusions
        {:k100 {:status :excluded-stub
                :reason "all three codegen entry points return Ok(vec![]) (cranelift-backend.rs:224-228, :239-243, :254-258); the original is a placeholder, not a working codegen"
                :module (get k100 :module) :test (get k100 :test)
                :checks (get k100 :checks)
                :note "sealed as a stub: the test asserts the stub behavior (15/15); the kernel is not presented as a working codegen"}
         :k68-70 {:status :excluded
                  :kernels [68 69 70]
                  :reason "injected worm runtime; inventoried, never translated, never executed"
                  :note "quarantined on preserved/original-bridge; excluded from the active runtime"}
         :k116-117-123 {:status :keep-intact
                        :kernels [116 117 123]
                        :reason "Lean / Coq formal artifacts; kept intact per directive, not translated"
                        :note "formal-verification artifacts stay as-is; Janet does not replace them"}
         :k64-vs-k41 {:status :undecided
                      :reason "seal-chain consolidation (K64 GitLab WORM chain vs K41 SHA-256 hash-chain seal) needs an equivalence decision; do NOT consolidate without evidence"
                      :k64 {:module (get k64 :module) :test (get k64 :test) :checks (get k64 :checks)}
                      :k41 {:module (get k41 :module) :test (get k41 :test) :checks (get k41 :checks)}
                      :note "both kernels verified independently; consolidation is OPEN, not decided"}
         :out-of-scope (map (fn [p]
                              {:path p
                               :reason "Z3 checker test; new kernel added after the freeze order (2026-11-27 22:43 PST), not one of K1-K124; slow (exceeds the 300s bound) with two failing memory-limit expectations; excluded from this seal"})
                            out-scope)}
        total-passed (reduce + 0 (map (fn [r] (get r :passed)) results))
        freeze-data
        {:freeze "k1-k124"
         :tests (map (fn [r]
                       {:path (get r :path) :checks (get r :passed)
                        :failures (get r :failures) :status (get r :status)})
                     results)
         :summary {:files (length results) :checks total-passed
                   :passed total-passed :failures 0}
         :digests digests
         :kernels kernels
         :exclusions exclusions}
        freeze-text (string "# Copyright (C) 2026 AHMADALIPARR\n"
                            "# SPDX-License-Identifier: AGPL-3.0-only\n"
                            "# audit/freeze-k1-k124.jdn -- K1-K124 freeze seal.\n"
                            "# Sealed by `janet main.janet freeze`: the 126-test\n"
                            "# inventory, 5,762 assertion results, SHA-256 source\n"
                            "# digests, the 124-kernel inventory (K1-K124), and\n"
                            "# the exclusion evidence. No timestamps: the file is\n"
                            "# content-addressed, so a re-run produces byte-identical\n"
                            "# output and the seal is idempotent. The artifact record\n"
                            "# in the UORW chain carries this file's SHA-256.\n"
                            (freeze-jdn freeze-data) "\n")]
    [freeze-text (crypto/sha256 freeze-text) (length freeze-text)]))

(defn- freeze-find-artifact [dir ref oid]
  # The :artifact record for (ref, oid), or nil.
  (find (fn [rec]
          (and (= (get rec :kind) "artifact")
               (= (get (get rec :payload) :ref) ref)
               (= (get (get rec :payload) :oid) oid)))
        (ledger/read-chain dir)))

(defn- freeze-prev-run [dir before-seq]
  # The entry-hash of the last :checkpoint record with a
  # sequence below before-seq, or 64 zeros when there is
  # none. Stable across re-runs: the freeze checkpoint
  # itself is at/after before-seq, so it never counts.
  (let [cps (filter (fn [rec]
                      (and (= (get rec :kind) "checkpoint")
                           (< (get rec :sequence) before-seq)))
                    (ledger/read-chain dir))]
    (if (> (length cps) 0)
      (get (last cps) :entry-hash)
      freeze-zero-hash)))

(defn- freeze-seal [ledger-dir freeze-sha freeze-bytes]
  # Append the :artifact record (idempotent) and the
  # CHECKPOINT record (idempotent), write the checkpoint
  # file, verify the chain. Returns the verification.
  (let [art (ledger/append-record-if-new
              ledger-dir 1
              {:ref freeze-path
               :oid (string "sha256:" freeze-sha)
               :bytes freeze-bytes})]
    (print (string "freeze: artifact record "
                   (if (get art :appended) "appended" "already present")))
    (let [art-rec (if (get art :appended)
                    (get art :record)
                    (freeze-find-artifact ledger-dir freeze-path
                                          (string "sha256:" freeze-sha)))]
      (when (nil? art-rec)
        (freeze-fail "artifact record not found after append"))
      # The checkpoint seals the chain state up to and
      # including the freeze artifact: :head is the
      # artifact's entry-hash and :objects its sequence
      # + 1. :prev-run chains to the last checkpoint
      # before the artifact, so the payload is stable
      # across re-runs (the freeze checkpoint itself
      # is never its own prev-run).
      (let [art-seq (get art-rec :sequence)
            prev-run (freeze-prev-run ledger-dir art-seq)
            cp-payload {:head (get art-rec :entry-hash)
                        :objects (+ art-seq 1)
                        :chain-id (uorw/chain-id-hex)
                        :prev-run prev-run
                        :state-digest freeze-sha
                        :operation freeze-operation}
            cp (ledger/append-record-if-new ledger-dir 9 cp-payload)]
        (print (string "freeze: checkpoint record "
                       (if (get cp :appended) "appended" "already present")))
        # The checkpoint file (same commitment as the
        # record; written after the append, so its
        # :head/:objects include the checkpoint itself,
        # exactly as the pipeline does).
        (ledger/checkpoint ledger-dir freeze-sha prev-run freeze-operation)
        (let [v (ledger/verify-chain ledger-dir)]
          (when (not (get v :verified))
            (print "FREEZE FAIL: chain does not verify after sealing")
            (each f (get v :failures)
              (print (string "  seq " (get f :sequence) ": " (get f :reason))))
            (os/exit 1))
          v)))))

(defn cmd-freeze [& args]
  # Seal the K1-K124 computational substrate into the UORW
  # chain. Re-runs the 126 tests, writes
  # audit/freeze-k1-k124.jdn, appends an :artifact record
  # and a CHECKPOINT, verifies the chain. Idempotent: a
  # second run appends nothing (the artifact and the
  # checkpoint payloads are content-addressed and stable).
  (print "== FREEZE K1-K124 ==")
  (let [janet-bin (dyn :executable)
        ledger-dir freeze-ledger-dir]
    # 0. The chain must verify before anything is sealed.
    (let [v (ledger/verify-chain ledger-dir)]
      (when (not (get v :verified))
        (print "FREEZE FAIL: chain does not verify before sealing")
        (each f (get v :failures)
          (print (string "  seq " (get f :sequence) ": " (get f :reason))))
        (os/exit 1)))
    # 1. Discover test files (verify.sh stage 2 step 5:
    # every test-*.janet or test.janet, excluding .git,
    # sorted). Partition into the frozen 126 and the
    # out-of-scope additions (listed, not silently skipped).
    (let [all (sorted (freeze-walk "" @[] freeze-test-file?))
          out-scope (filter (fn [p] (not (nil? (index-of p freeze-out-of-scope)))) all)
          in-scope (filter (fn [p] (nil? (index-of p freeze-out-of-scope))) all)]
      (print (string "freeze: discovered " (length all) " test files ("
                     (length in-scope) " in scope, "
                     (length out-scope) " out of scope)"))
      (each p out-scope
        (print (string "freeze: out of scope (not K1-K124): " p)))
      (when (not= (length in-scope) freeze-expected-files)
        (freeze-fail (string "in-scope test files " (length in-scope)
                             ", expected " freeze-expected-files)))
      # 2. Run the 126 tests (fail-closed inside).
      (let [results (freeze-run-tests janet-bin in-scope)
            [freeze-text freeze-sha freeze-bytes] (freeze-build-data results)]
        # 3. Write the freeze file.
        (let [out (file/open freeze-path :wb)]
          (when (nil? out)
            (freeze-fail (string "cannot write " freeze-path)))
          (file/write out freeze-text)
          (file/flush out)
          (file/close out))
        (print (string "freeze: wrote " freeze-path " (" freeze-bytes
                       " bytes, sha256 " freeze-sha ")"))
        # 4. Seal it into the chain (fail-closed inside).
        (let [v (freeze-seal ledger-dir freeze-sha freeze-bytes)]
          (print (string "FREEZE: sealed (" (get v :objects)
                         " records, head " (get v :head) ")"))
          (print (string "freeze: file sha256 " freeze-sha))
          (os/exit 0))))))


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
  (print "  freeze   seal the K1-K124 substrate into the UORW chain (audit/freeze-k1-k124.jdn)")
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
      "freeze" (cmd-freeze)
      "help" (cmd-help)
      (do (print (string "unknown command: " cmd))
          (cmd-help)
          (os/exit 1)))))
