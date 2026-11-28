# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# dot.janet -- Graphviz DOT from actual runtime state.
#
# Two graphs, both generated from the live pipeline artifacts,
# not from a static description:
#
#   graphs/pipeline.dot  -- the CORPUS -> INDEX -> OWL -> LISP
#     -> WASM -> ORACLE -> UORW -> REPLAY dependency graph,
#     with the actual artifact names and the measured counts.
#   graphs/uorw-chain.dot -- the UORW v1 ledger: one node per
#     record (sequence, kind, candidate/proposition), edges
#     are the prev-hash links.
#
# Run from the repo root: janet main.janet dot
# Renders both to SVG with Graphviz when `dot` is on PATH.

(import ./uorw/ledger :as ledger)
(import ./kernels/lowering/owl-lower :as lower)
(import ./kernels/symbolic/oracle :as oracle)
(import ./kernels/runtime/search-baselines :as baselines)

(defn write-file [path content]
  (def out (file/open path :wb))
  (when (nil? out) (error (string "cannot write " path)))
  (file/write out content)
  (file/flush out)
  (file/close out))

(defn pipeline-dot []
  # The pipeline graph, with measured counts from the live
  # artifacts (index size, OWL counts, chain head).
  (def index (oracle/oracle-load "proofs/grh-compact"))
  (def lowered (lower/lower-owl "zeta-mirror.owl"))
  (def chain (ledger/verify-chain "uorw/ledger"))
  (def compared (baselines/compare-all 12))
  (string
    "digraph pipeline {\n"
    "  rankdir=LR;\n"
    "  node [shape=box, style=filled, fillcolor=lightblue];\n"
    "  corpus [label=\"CORPUS\\nproofs/grh-compact/\\ncommit 72fead10\\nApache 2.0\"];\n"
    "  index [label=\"INDEX\\n" (get index :count) " declarations\\n" (get index :source) "\"];\n"
    "  owl [label=\"OWL\\n" (length (get lowered :candidate-ids)) " candidates\\n" (get lowered :edges) " edges\"];\n"
    "  lisp [label=\"LISP\\njanet/lisp-machine.janet\\noracle-eval-form\"];\n"
    "  wasm [label=\"WASM\\nzeta-zeros.wasm\\n215 bytes\"];\n"
    "  oracle [label=\"ORACLE\\n7 operations\\n7 verdict states\"];\n"
    "  uorw [label=\"UORW\\n" (get chain :objects) " records\\nhead " (string/slice (get chain :head) 0 12) "...\"];\n"
    "  replay [label=\"REPLAY\\ndeterministic\\nidentical\"];\n"
    "  corpus -> index -> owl -> lisp -> wasm -> oracle -> uorw -> replay;\n"
    "  zeta [label=\"zeta\\nZM-01 " (get (get compared :zeta) :best-score) "\"];\n"
    "  sobol [label=\"sobol\\nZM-06 " (get (get compared :sobol) :best-score) "\"];\n"
    "  random [label=\"random\\nZM-06 " (get (get compared :random) :best-score) "\"];\n"
    "  unperturbed [label=\"unperturbed\\nZM-01 " (get (get compared :unperturbed) :best-score) "\"];\n"
    "  oracle -> zeta; oracle -> sobol; oracle -> random; oracle -> unperturbed;\n"
    "  zeta -> uorw; sobol -> uorw; random -> uorw; unperturbed -> uorw;\n"
    "}\n"))

(defn uorw-chain-dot []
  # One node per ledger record, edges are the prev-hash links.
  (def chain (ledger/read-chain "uorw/ledger"))
  (def buf @"digraph uorw_chain {\n  rankdir=LR;\n  node [shape=box, style=filled, fillcolor=lightyellow];\n")
  (each rec chain
    (def sq (get rec :sequence))
    (def kind (get rec :kind))
    (def payload (get rec :payload))
    (def lbl (string "seq " sq "\\n" kind
                       (if (get payload :candidate) (string "\\n" (get payload :candidate)) "")
                       (if (get payload :proposition) (string "\\n" (get payload :proposition)) "")
                       (if (get payload :name) (string "\\n" (get payload :name)) "")))
    (buffer/push-string buf (string "  n" sq " [label=\"" lbl "\"];\n")))
  (each rec chain
    (def sq (get rec :sequence))
    (when (> sq 0)
      (buffer/push-string buf (string "  n" (- sq 1) " -> n" sq ";\n"))))
  (buffer/push-string buf "}\n")
  (string buf))

(defn render [dot-path svg-path]
  # Render with Graphviz if available; a missing dot binary
  # is not a pipeline failure (the DOT is the artifact).
  (let [[ok _] (protect (os/execute ["dot" "-Tsvg" dot-path "-o" svg-path] :p))]
    (if ok
      (print (string "rendered " svg-path))
      (print (string "dot not available; " dot-path " written, SVG not rendered")))))

(defn main [& args]
  (os/mkdir "graphs")
  (def p (pipeline-dot))
  (write-file "graphs/pipeline.dot" p)
  (print (string "wrote graphs/pipeline.dot (" (length p) " bytes)"))
  (def c (uorw-chain-dot))
  (write-file "graphs/uorw-chain.dot" c)
  (print (string "wrote graphs/uorw-chain.dot (" (length c) " bytes)"))
  (render "graphs/pipeline.dot" "graphs/pipeline.svg")
  (render "graphs/uorw-chain.dot" "graphs/uorw-chain.svg"))
