# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A shut-down agent never becomes alive again and rejects every load and call, and broadcast returns exactly one result per registered soul in ascending soul-id order, with one failed soul never affecting the others.

# kernels/runtime/soul-agent.janet — K83: Soul agent + bus.
#
# Native Janet synthesis of the originals:
#   backend/snap-os/soul-agent/src/agent.rs
#     (SoulAgent / load / load_named / call /
#      shutdown / is_alive)
#   backend/snap-os/soul-agent/src/handle.rs
#     (SoulHandle / shutdown / is_alive)
#   backend/snap-os/soul-agent/src/error.rs
#     (SoulError: AgentDead / ExecError /
#      CompileError / DialectError)
#   backend/snap-os/soul-bus/src/bus.rs
#     (SoulBus / register / spawn_soul / call /
#      load / broadcast / despawn / souls)
#   backend/snap-os/soul-bus/src/error.rs
#     (BusError: UnknownSoul / AgentError)
# See audit/kernels.md K83.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: an agent is a table {:soul-id :funcs @{} :alive
# :executor <fn>}. A bus is a table {:souls @{}}
# mapping soul-id -> agent. Functions are SoulFuncs in
# the K80/K85 shape ({:name :params :returns :locals
# :body}); the default executor runs them through the
# K85 interpreter (vm/interpret-func). Dialect compile
# functions are injected (see agent-load-named!).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Synchronous model. The original spawns a thread
#      per soul (handle.rs: mpsc channel + JoinHandle)
#      and call() blocks on the channel. Janet is
#      single-threaded, so agents are plain tables and
#      calls execute inline. The state machine
#      (load / call / shutdown / is_alive) and every
#      error string are preserved; only the transport
#      is synchronous.
#  D2. The arity >= 3 gate is kept exactly as written
#      ("arity {n} not yet supported (Sprint 3)"),
#      even though the K85 interpreter supports N-ary
#      functions. It is a policy of the original
#      agent, not a limitation of the interpreter.
#  D3. broadcast returns {:ok true :results
#      [[soul-id [:ok result] | [:err msg]] ...]}
#      sorted by soul-id. The original's soul-0 error
#      sentinel (broadcast returns 0 for a failed soul)
#      is replaced by a proper error value per audit
#      K83 point 13: a failed soul reports [:err msg]
#      and the other results are unaffected.
#  D4. Error strings: AgentDead is exactly
#      "soul agent is not running" (error.rs Display).
#      The missing-function and unknown-soul messages
#      ("function not found: {name}",
#      "unknown soul {id}") are this translation's
#      wording for the ExecError / UnknownSoul variants;
#      the variant names and the call sites are the
#      same as the original.
#  D5. Dialect compile errors are rethrown as
#      "compile error: {msg}" (agent.rs load_named
#      maps a dialect failure to CompileError). The
#      injected compile function may throw any error
#      string; it is wrapped, never swallowed.
#  D6. agent-load-named! stores the compiled function
#      under the caller's name, renaming it when the
#      dialect compiler's generated name differs
#      (e.g. emoji_fn_<hash>). The original loads by
#      the compiled function's own name; this
#      translation honors the name the caller asked
#      for, so bus-call can address it by that name.

(import ./soulvm-runtime :as vm)

(def agent-dead-msg "soul agent is not running")

(defn- default-executor [func args]
  (vm/interpret-func func args {}))

(defn make-agent [soul-id &opt opts]
  (default opts {})
  @{:soul-id soul-id
    :funcs @{}
    :alive true
    :executor (or (get opts :executor) default-executor)})

(defn agent-soul-id [agent] (agent :soul-id))

(defn agent-is-alive? [agent] (agent :alive))

(defn- agent-require-alive [agent]
  (when (not (agent :alive))
    (error agent-dead-msg)))

(defn agent-load! [agent func]
  (agent-require-alive agent)
  (put (agent :funcs) (func :name) func)
  nil)

(defn agent-load-named! [agent name source compile-fn]
  (agent-require-alive agent)
  (let [[ok res] (protect (compile-fn source))]
    (when (not ok)
      (error (string "compile error: " res)))
    (agent-load! agent
      (if (= (res :name) name)
        res
        (struct ;(kvs res) :name name))))
  nil)

(defn agent-call [agent name args]
  (agent-require-alive agent)
  (let [func (get (agent :funcs) name)]
    (when (nil? func)
      (error (string "function not found: " name)))
    (let [arity (length (func :params))]
      (when (not= (length args) arity)
        (error (string "arity mismatch: expected " arity
                       ", got " (length args))))
      (when (>= arity 3)
        (error (string "arity " arity
                       " not yet supported (Sprint 3)")))
      ((agent :executor) func args))))

(defn agent-shutdown! [agent]
  (put agent :alive false)
  nil)

# --- Bus ---

(defn make-bus []
  @{:souls @{}})

(defn bus-register! [bus soul-id agent]
  (let [old (get (bus :souls) soul-id)]
    (when old (agent-shutdown! old)))
  (put (bus :souls) soul-id agent)
  agent)

(defn bus-spawn-soul! [bus soul-id &opt opts]
  (default opts {})
  (bus-register! bus soul-id (make-agent soul-id opts)))

(defn bus-souls [bus]
  (tuple ;(sorted (keys (bus :souls)))))

(defn bus-soul-alive? [bus soul-id]
  (let [agent (get (bus :souls) soul-id)]
    (if (nil? agent) false (agent :alive))))

(defn- bus-require-soul [bus soul-id]
  (let [agent (get (bus :souls) soul-id)]
    (when (nil? agent)
      (error (string "unknown soul " soul-id)))
    agent))

(defn bus-call [bus soul-id name args]
  (agent-call (bus-require-soul bus soul-id) name args))

(defn bus-load [bus soul-id func]
  (agent-load! (bus-require-soul bus soul-id) func))

(defn bus-broadcast [bus name args]
  (let [results @[]]
    (each soul-id (bus-souls bus)
      (let [agent (get (bus :souls) soul-id)
            [ok res] (protect (agent-call agent name args))]
        (array/push results
          (tuple soul-id (if ok [:ok res] [:err (string res)])))))
    {:ok true :results (tuple ;results)}))

(defn bus-despawn! [bus soul-id]
  (let [agent (bus-require-soul bus soul-id)]
    (agent-shutdown! agent)
    (put (bus :souls) soul-id nil)
    nil))
