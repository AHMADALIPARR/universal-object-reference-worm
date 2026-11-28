# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Checkpoint/restore is the identity on observable machine state: restoring a checkpoint returns a machine with the same tick, definitions, and evaluation results.

# kernels/symbolic/lisp-machine-compose.janet — K81:
# LispMachine composition.
#
# Native Janet synthesis of the original:
#   backend/lisp-rs/machine.rs
#     (LispMachine / eval_str / eval_expr / display /
#      checkpoint / restore / gc)
# See audit/kernels.md K81.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: a composed machine is a table holding the
# already-translated pieces:
#   :rs    — K51 LispMachine (rs-machine: symtab, env,
#             heap, print-log, agent)
#   :tick  — checkpoint tick (K55)
#   :agent-id — agent name (default "METATRON")
#   :vault — K55 world-dump vault (sealed checkpoints)
#   :forge-registry — K56 forge registry
#   :forge-engine   — K57 forge engine
#   :holyc — K58 HolyC interpreter
# eval-str / eval-expr / display delegate to K51;
# checkpoint / restore / gc delegate to K55; the forge
# and HolyC subsystems are attached and exercised
# end-to-end by the composed scenario test.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. machine.rs checkpoint exercises the missing
#      `crate::chain` module: the Rust crate as it
#      stands cannot run checkpoint at all (the module
#      does not exist in the tree). The Janet chain is
#      K55's explicit one (vault + seals), not the
#      missing Rust module.
#  D2. Key-name bridge: K51's rs-machine stores its
#      symbol table under :symtab and its agent under
#      :agent; K55's checkpoint! expects :symbols and
#      :agent-id. machine-checkpoint! builds a K55
#      view over the live rs-machine fields and syncs
#      the tick back — the rs-machine itself is never
#      renamed.
#  D3. Restore rebuilds only the Lisp core (heap,
#      symbols, env, tick, fresh vault). The forge
#      registry, forge engine and HolyC interpreter
#      restart fresh: they hold no checkpointed state
#      in the original either (machine.rs has no such
#      fields; they are attached subsystems).
#  D4. The agent id recorded in a dump is
#      "<agent> (<reason>)" (K55 D5); after a restore
#      the machine's agent-id is the dump's agent-id,
#      reason suffix included.
#  D5. Display uses K51's word-str (depth cap 32),
#      exactly as LispMachine::display does.

(import ./lisp-machine-rs :as rs)
(import ./lisp-word :as w)
(import ../memory/lisp-heap :as heap)
(import ../memory/world-dump :as wd)
(import ../memory/forge-registry :as forge)
(import ../memory/forge-engine :as forge-engine)
(import ./holyc-interp :as holyc)

(defn make-machine [&opt agent]
  (default agent "METATRON")
  @{:rs (rs/make-rs-machine agent)
    :tick 0
    :agent-id agent
    :vault (wd/make-vault)
    :forge-registry (forge/make-forge-registry (fn [] "0"))
    :forge-engine (forge-engine/make-forge-engine (fn [] 0))
    :holyc (holyc/make-holyc-interp (fn [] 0))})

(defn machine-agent-id [m] (m :agent-id))

(defn machine-tick [m] (m :tick))

(defn eval-str [m src]
  (rs/rs-eval-str (m :rs) src))

(defn eval-expr [m expr]
  (rs/rs-eval (m :rs) expr 0))

(defn display [m word]
  (rs/word-str (m :rs) word))

(defn machine-print-log [m]
  (tuple ;((m :rs) :print-log)))

(defn machine-heap-stats [m]
  (heap/heap-stats ((m :rs) :heap)))

(defn- checkpoint-view [m]
  @{:tick (m :tick)
    :heap ((m :rs) :heap)
    :symbols ((m :rs) :symtab)
    :env ((m :rs) :env)
    :vault (m :vault)
    :agent-id (m :agent-id)})

(defn machine-checkpoint! [m reason &opt timestamp-ms]
  (let [view (checkpoint-view m)
        seal (wd/checkpoint! view reason timestamp-ms)]
    (put m :tick (view :tick))
    seal))

(defn machine-restore [dump]
  # D3: only the Lisp core is restored; forge and
  # HolyC restart fresh.
  (let [restored (wd/restore-machine dump)
        agent (restored :agent-id)]
    @{:rs @{:symtab (restored :symbols)
            :env (restored :env)
            :heap (restored :heap)
            :print-log @[]
            :agent agent}
      :tick (restored :tick)
      :agent-id agent
      :vault (restored :vault)
      :forge-registry (forge/make-forge-registry (fn [] "0"))
      :forge-engine (forge-engine/make-forge-engine (fn [] 0))
      :holyc (holyc/make-holyc-interp (fn [] 0))}))

(defn machine-gc [m]
  (wd/machine-gc @{:env ((m :rs) :env) :heap ((m :rs) :heap)}))

(defn machine-vault-chain-length [m]
  (wd/vault-chain-length (m :vault)))

(defn machine-vault-verify [m]
  (wd/vault-verify-chain (m :vault)))

(defn machine-vault-latest [m]
  (wd/vault-latest (m :vault)))

# --- Attached subsystems ---

(defn forge-record! [m agent-a agent-b input conflict-type winner]
  (forge/forge-record (m :forge-registry)
                      agent-a agent-b input conflict-type winner))

(defn forge-pair-history [m agent-a agent-b]
  (forge/pair-history (m :forge-registry) agent-a agent-b))

(defn forge-generate! [m intent district requester]
  (let [eng (m :forge-engine)
        req (forge-engine/parse-intent eng intent district requester)]
    (forge-engine/execute! eng req)))

(defn holyc-run [m src]
  (holyc/holyc-exec (m :holyc) src))

(defn holyc-inject! [m name value]
  # Bridge a Lisp-computed value into the HolyC
  # interpreter's variable store.
  (holyc/inject-var! (m :holyc) name value))

(defn holyc-run-lines [m src]
  (holyc/holyc-exec-lines (m :holyc) src))
