# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-prolog-gravity.janet — reference
# equivalence tests for K49 (Prolog gravity classification
# and governance gating).
#
# References:
#  R1 — orchestrator/shadow/constitution/gravity.pl:
#       thresholds, classify_gap, assign_crawler,
#       gap_priority.
#  R2 — governance/agents/orchestrate.mjs:
#       queryGovernance, agentAllowed, statusAllowed,
#       dispatchGate, prologAtom, sealed.
#  R3 — K39 (kernels/arithmetic/gravity-score.janet):
#       agreement on shared vectors (D1).
#
# Run: janet test-prolog-gravity.janet (from
# kernels/arithmetic/).

(import ./prolog-gravity :as p)
(import ./gravity-score :as g)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- classification thresholds (R1) ---
  (check "alive" (p/classify-gravity 0.6) :alive)
  (check "alive-above" (p/classify-gravity 1.0) :alive)
  (check "broken" (p/classify-gravity 0.3) :broken)
  (check "broken-mid" (p/classify-gravity 0.59) :broken)
  (check "orphan" (p/classify-gravity 0.29) :orphan)
  (check "orphan-zero" (p/classify-gravity 0) :orphan)
  (check "orphan-negative" (p/classify-gravity -0.5) :orphan)
  # --- repo_gravity (R1) ---
  (check "repo-alive" (p/repo-gravity "my-repo" 0.8)
         {:repo "my-repo" :score 0.8 :status :alive})
  (check "repo-broken" (p/repo-gravity "my-repo" 0.45)
         {:repo "my-repo" :score 0.45 :status :broken})
  (check "repo-orphan" (p/repo-gravity "my-repo" 0.1)
         {:repo "my-repo" :score 0.1 :status :orphan})
  # --- agreement with K39 on shared vectors (R3, D1) ---
  (each score [0 0.1 0.29 0.3 0.45 0.59 0.6 0.8 1.0 8.0 -1.0]
    (check (string "agree-k39-" score)
           (p/classify-gravity score) (g/gravity-status score)))
  # And the full crawl path agrees: K39's crawl status
  # equals K49's classification of the same score.
  (each [size pkg act]
        [[300 true false] [150 false true] [0 false false] [5000 true true]]
    (let [crawl (g/crawl-repo-gravity size pkg act)]
      (check (string "agree-crawl-" size)
             (p/classify-gravity (crawl :score)) (crawl :status))))
  # --- gap classification messages (R1) ---
  (check "gap-missing-wire"
         (p/classify-gap :missing_wire "repo-x")
         {:gap "repo-x" :message "AHMAD-BOT finds the broken pipe"})
  (check "gap-dead-page"
         (p/classify-gap :dead_page "repo-x")
         {:gap "repo-x" :message "AHMAD-BOT marks the grave"})
  (check "gap-local-only"
         (p/classify-gap :local_only "repo-x")
         {:gap "repo-x" :message "EDUALC pushes it to GitHub"})
  (check "gap-github-only"
         (p/classify-gap :github_only "repo-x")
         {:gap "repo-x" :message "EDUALC pulls it local"})
  (check "gap-no-tests"
         (p/classify-gap :no_tests "repo-x")
         {:gap "repo-x" :message "EDUALC writes the first test"})
  (check "gap-no-readme"
         (p/classify-gap :no_readme "repo-x")
         {:gap "repo-x" :message "EDUALC writes the README"})
  (check "gap-unknown" (p/classify-gap :nope "repo-x") nil)
  # --- crawler assignment (R1) ---
  (check "assign-missing-wire" (p/assign-crawler :missing_wire) "AHMAD-BOT")
  (check "assign-dead-page" (p/assign-crawler :dead_page) "AHMAD-BOT")
  (check "assign-local-only" (p/assign-crawler :local_only) "EDUALC")
  (check "assign-github-only" (p/assign-crawler :github_only) "EDUALC")
  (check "assign-no-tests" (p/assign-crawler :no_tests) "EDUALC")
  (check "assign-no-readme" (p/assign-crawler :no_readme) "EDUALC")
  (check "assign-unknown" (p/assign-crawler :nope) nil)
  # --- gap priorities (R1) ---
  (check "prio-missing-wire" (p/gap-priority :missing_wire) 5)
  (check "prio-dead-page" (p/gap-priority :dead_page) 4)
  (check "prio-local-only" (p/gap-priority :local_only) 3)
  (check "prio-github-only" (p/gap-priority :github_only) 3)
  (check "prio-no-tests" (p/gap-priority :no_tests) 2)
  (check "prio-no-readme" (p/gap-priority :no_readme) 1)
  (check "prio-unknown" (p/gap-priority :nope) nil)
  # Highest priority first: missing_wire > dead_page >
  # local_only = github_only > no_tests > no_readme.
  (check "prio-order"
         (> (p/gap-priority :missing_wire) (p/gap-priority :dead_page)) true)
  # --- prolog-atom escaping (R2) ---
  (check "atom-plain" (p/prolog-atom "icp-verifier") "'icp-verifier'")
  (check "atom-quote" (p/prolog-atom "o'clock") "'o\\'clock'")
  (check "atom-backslash" (p/prolog-atom "a\\b") "'a\\\\b'")
  # --- query shapes (R2) ---
  (check "query-agent"
         (p/agent-allowed-query "icp-verifier" "tick")
         "agent_allowed('icp-verifier', 'tick').")
  (check "query-status"
         (p/status-verdict-query "icp-verifier" "VERIFIED")
         "status_verdict('icp-verifier', 'VERIFIED', 'ALLOW').")
  (check "query-dispatch"
         (p/dispatch-verdict-query "ransom_worm:dispatch")
         "dispatch_verdict('ransom_worm:dispatch', 'resurrect', 'ACCEPTED').")
  # --- gating with a stub engine (R2, D4) ---
  # The stub allows exactly the agent_allowed query for
  # icp-verifier/tick and denies everything else.
  (defn stub-engine [goal]
    (= goal "agent_allowed('icp-verifier', 'tick')."))
  (check "gate-agent-allowed"
         (p/agent-allowed stub-engine "icp-verifier" "tick") true)
  (check "gate-agent-denied"
         (p/agent-allowed stub-engine "metric-stream" "tick") false)
  (check "gate-status-denied"
         (p/status-allowed stub-engine "icp-verifier" "VERIFIED") false)
  (let [gate (p/dispatch-gate stub-engine "ransom_worm:dispatch")]
    (check "gate-dispatch-denied" (gate :allowed) false)
    (check "gate-dispatch-agent" (gate :agent) "resurrect")
    (check "gate-dispatch-status" (gate :status) "REJECTED"))
  (defn allow-all [goal] true)
  (let [gate (p/dispatch-gate allow-all "x:dispatch")]
    (check "gate-dispatch-allowed" (gate :allowed) true)
    (check "gate-dispatch-accepted" (gate :status) "ACCEPTED"))
  (let [s (p/sealed-status allow-all "watermark" "WATERMARKED")]
    (check "sealed-allowed" (s :status) "WATERMARKED")
    (check "sealed-governance-allow" (s :governance) "tau-prolog:allow"))
  (let [s (p/sealed-status stub-engine "icp-verifier" "VERIFIED")]
    (check "sealed-denied" (s :status) "REJECTED")
    (check "sealed-governance-reject" (s :governance) "tau-prolog:reject"))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
