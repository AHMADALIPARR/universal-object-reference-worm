# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The gravity thresholds partition every score into exactly one status - :alive iff score >= 0.6, :broken iff 0.3 <= score < 0.6, :orphan iff score < 0.3 - and classify-gravity agrees with K39 gravity-status on all scores.

# kernels/arithmetic/prolog-gravity.janet — K49: Prolog
# gravity classification and governance gating.
#
# Native Janet synthesis of the originals:
#   orchestrator/shadow/constitution/gravity.pl
#     (repo_gravity, classify_gap, assign_crawler,
#     gap_priority)
#   governance/agents/orchestrate.mjs (queryGovernance,
#     agentAllowed, statusAllowed, dispatchGate,
#     prologAtom, sealed)
# See audit/kernels.md K49.
#
# The Prolog rules are translated to Janet data (threshold
# constants + priority/assignment tables) and plain
# functions — no Prolog engine is embedded. The Tau-Prolog
# queries in orchestrate.mjs target
# governance/shadow-orchestrator.pl, which is out of
# scope, so only the query SHAPE is translated here and
# the engine itself is an injected interface.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Same thresholds as K39 (kernels/arithmetic/
#      gravity-score.janet): alive G >= 0.6, broken
#      0.3 <= G < 0.6, orphan G < 0.3. `classify-gravity`
#      delegates to K39's `gravity-status`, and the tests
#      prove the two agree on shared vectors — the
#      thresholds are one definition, not two copies that
#      can drift (the audit notes the Prolog file and the
#      JS reimplementation agree as read; this keeps them
#      agreeing by construction).
#  D2. No printing. repo_gravity/3, classify_gap/3 and
#      assign_crawler/3 print (write/nl) as a side effect
#      of proving. The Janet functions return values
#      (status atoms, message strings, crawler names);
#      printing is the caller's job.
#  D3. Unknown gap types return nil (no message, no
#      crawler, no priority) instead of failing a Prolog
#      query — the caller distinguishes "unknown gap
#      type" from a known type with a known answer.
#  D4. Governance gating is an injected interface:
#      `query-fn` takes a goal string and returns a
#      boolean (the query succeeded / the answer was not
#      false). A failed query resolves false (deny), as
#      in the original; a consult/query error is the
#      caller's to surface (the original's runTick
#      try/catch seals a tick-error incident — sealing is
#      not this kernel's job).
#  D5. `sealed-status` reproduces only the allow/deny
#      mapping of orchestrate.mjs `sealed` (allowed ?
#      status : "REJECTED", governance
#      "tau-prolog:allow" / "tau-prolog:reject"). It does
#      NOT seal a WORM event — that belongs to K41.

(import ./gravity-score :as g)

(def alive-threshold 0.6)
(def broken-threshold 0.3)

(defn classify-gravity [score]
  # Exactly one status holds (thresholds partition the
  # reals). Delegates to K39 (D1).
  (g/gravity-status score))

(defn repo-gravity [repo score]
  {:repo repo :score score :status (classify-gravity score)})

(def gap-priorities
  {:missing_wire 5
   :dead_page 4
   :local_only 3
   :github_only 3
   :no_tests 2
   :no_readme 1})

(defn gap-priority [gap-type]
  (get gap-priorities gap-type))

(def gap-messages
  {:missing_wire "AHMAD-BOT finds the broken pipe"
   :dead_page "AHMAD-BOT marks the grave"
   :local_only "EDUALC pushes it to GitHub"
   :github_only "EDUALC pulls it local"
   :no_tests "EDUALC writes the first test"
   :no_readme "EDUALC writes the README"})

(defn classify-gap [gap-type gap]
  # Returns {:gap :message} or nil for an unknown type
  # (D3). The gap identifier is carried, not printed (D2).
  (let [msg (get gap-messages gap-type)]
    (if (nil? msg) nil {:gap gap :message msg})))

(def gap-crawlers
  {:missing_wire "AHMAD-BOT"
   :dead_page "AHMAD-BOT"
   :local_only "EDUALC"
   :github_only "EDUALC"
   :no_tests "EDUALC"
   :no_readme "EDUALC"})

(defn assign-crawler [gap-type]
  (get gap-crawlers gap-type))

# --- governance gating (orchestrate.mjs query shape) ---
(defn prolog-atom [value]
  # Escape backslashes and single quotes, wrap in quotes.
  (string "'"
          (->> (string value)
               (string/replace-all "\\" "\\\\")
               (string/replace-all "'" "\\'"))
          "'"))

(defn agent-allowed-query [name phase]
  (string "agent_allowed(" (prolog-atom name) ", " (prolog-atom phase) ")."))

(defn status-verdict-query [name status]
  (string "status_verdict(" (prolog-atom name) ", " (prolog-atom status) ", 'ALLOW')."))

(defn dispatch-verdict-query [dispatch-type]
  (string "dispatch_verdict(" (prolog-atom dispatch-type) ", 'resurrect', 'ACCEPTED')."))

(defn query-governance [query-fn goal]
  # query-fn takes a goal string and returns a boolean
  # (D4). Returns the boolean.
  (query-fn goal))

(defn agent-allowed [query-fn name phase]
  (query-governance query-fn (agent-allowed-query name phase)))

(defn status-allowed [query-fn name status]
  (query-governance query-fn (status-verdict-query name status)))

(defn dispatch-gate [query-fn dispatch-type]
  # Mirrors orchestrate.mjs dispatchGate (without the
  # sealing side effect, D5).
  (let [allowed (query-governance query-fn (dispatch-verdict-query dispatch-type))]
    {:allowed allowed
     :agent "resurrect"
     :status (if allowed "ACCEPTED" "REJECTED")}))

(defn sealed-status [query-fn name status]
  # Mirrors the allow/deny mapping of orchestrate.mjs
  # `sealed` (D5).
  (let [allowed (status-allowed query-fn name status)]
    {:name name
     :status (if allowed status "REJECTED")
     :governance (if allowed "tau-prolog:allow" "tau-prolog:reject")}))
