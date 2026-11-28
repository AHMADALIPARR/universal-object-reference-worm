# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-gitlab-webhook.janet — reference
# equivalence tests for K65 (gitlab-webhook.janet).
#
# References:
#  R1 — backend/gitlab/webhook-receiver.mjs: verifyToken,
#       classifyEvent (all five event kinds), POST /webhook,
#       GET /health.
#  R2 — backend/gitlab/robob-orchestrator.mjs: the five
#       PIPELINE_PROMPTS (asserted verbatim), route, the
#       "Unknown pipeline" error.
#  R3 — backend/gitlab/abzu-bridge.mjs: pushToAbzu (sig =
#       first 16 hex of SHA-256(secret:ts:json(payload))),
#       formatForAbzu.
#  R4 — backend/gitlab/gitlab-api.mjs: formatGitLabComment
#       (verdict emoji, 800/600/1000 slices), postToGitLab
#       (per-pipeline routing, no-token skip).
#  R5 — system sha256sum oracle for the Abzu signature.
#
# Run: janet test-gitlab-webhook.janet
#      (from kernels/runtime/).

(import ./gitlab-webhook :as gl)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-sub]
  (let [[ok err] (protect (f))]
    (if (and (not ok) (string/find want-sub (string err)))
      (do (++ passed) (print "PASS " name))
      (do (++ failed)
          (print "FAIL " name " — ok " ok ", err " err ", want substring " want-sub)))))

(defn main [& args]
  # --- verify-token (R1; D1) ---
  (check "token match" (gl/verify-token "sekret" "sekret") true)
  (check "token mismatch" (gl/verify-token "sekret" "sekreX") false)
  (check "token wrong length is false, not a crash"
         (gl/verify-token "short" "a-much-longer-secret") false)
  (check "token nil" (gl/verify-token nil "sekret") false)
  (check "token empty vs non-empty" (gl/verify-token "" "sekret") false)
  (check "token empty vs empty" (gl/verify-token "" "") true)

  # --- classify-event: Push Hook (R1) ---
  (check "classify push"
         (gl/classify-event "Push Hook"
                            {:project {:name "kuda" :web-url "https://gitlab.com/a/kuda"}
                             :ref "refs/heads/main"
                             :commits [{:id "abcdef123456" :message "first"}
                                       {:id "12345678" :message "second"}]
                             :user-name "ahmad"})
         {:pipeline "code-review"
          :context {:repo "kuda" :branch "main"
                    :commits @[{:id "abcdef12" :msg "first"}
                               {:id "12345678" :msg "second"}]
                    :author "ahmad"
                    :diff-url "https://gitlab.com/a/kuda"}})
  (check "classify push trims to 5 commits"
         (length (get-in (gl/classify-event "Push Hook"
                                            {:project {:name "k"}
                                             :ref "refs/heads/b"
                                             :commits [{:id "a" :message "1"} {:id "b" :message "2"}
                                                       {:id "c" :message "3"} {:id "d" :message "4"}
                                                       {:id "e" :message "5"} {:id "f" :message "6"}]})
                         [:context :commits]))
         5)
  (check "classify push missing fields"
         (gl/classify-event "Push Hook" {})
         {:pipeline "code-review"
          :context {:repo nil :branch nil :commits nil :author nil :diff-url nil}})

  # --- classify-event: Merge Request Hook (R1) ---
  (check "classify mr"
         (gl/classify-event "Merge Request Hook"
                            {:object-attributes {:iid 7 :title "Fix it"
                                                :source-branch "feat" :target-branch "main"
                                                :action "open"
                                                :url "https://gitlab.com/a/kuda/-/merge_requests/7"
                                                :description "does the thing"}
                             :user {:username "ahmad"}})
         {:pipeline "mr-review"
          :context {:mr-id 7 :title "Fix it" :source "feat" :target "main"
                    :action "open"
                    :url "https://gitlab.com/a/kuda/-/merge_requests/7"
                    :diff "does the thing" :author "ahmad"}})

  # --- classify-event: Pipeline Hook (R1) ---
  (check "classify pipeline"
         (gl/classify-event "Pipeline Hook"
                            {:object-attributes {:id 42 :status "failed" :ref "main"}
                             :builds [{:name "test" :stage "test" :status "failed"}
                                      {:name "build" :stage "build" :status "success"}
                                      {:name "lint" :stage "test" :status "failed"}]
                             :project {:name "kuda" :web-url "https://gitlab.com/a/kuda"}})
         {:pipeline "pipeline-diagnose"
          :context {:pipeline-id 42 :status "failed" :ref "main"
                    :failed-jobs @[{:name "test" :stage "test"}
                                   {:name "lint" :stage "test"}]
                    :project "kuda"
                    :url "https://gitlab.com/a/kuda/-/pipelines/42"}})

  # --- classify-event: Note Hook (R1) ---
  (check "classify note command"
         (gl/classify-event "Note Hook"
                            {:object-attributes {:note "/snapkitty review this" :id 99
                                                :url "https://gitlab.com/note/99"}
                             :merge-request {:iid 7}
                             :user {:username "ahmad"}})
         {:pipeline "direct-command"
          :context {:command "review this" :mr-id 7 :note-id 99
                    :author "ahmad" :url "https://gitlab.com/note/99"}})
  (check "classify note /sk alias"
         (get-in (gl/classify-event "Note Hook"
                                     {:object-attributes {:note "/sk   fix it"} :merge-request {:iid 3}})
                 [:context :command])
         "fix it")
  (check "classify note without command ignored"
         (gl/classify-event "Note Hook"
                            {:object-attributes {:note "just a comment"}})
         nil)
  (check "classify note /sk without space ignored"
         (gl/classify-event "Note Hook"
                            {:object-attributes {:note "/sk"}})
         nil)
  (check "classify merge-request note hook"
         (not (nil? (gl/classify-event "Merge Request Note Hook"
                                       {:object-attributes {:note "/snapkitty go"}
                                        :merge-request {:iid 1}})))
         true)

  # --- classify-event: Job Hook (R1) ---
  (check "classify job failed"
         (gl/classify-event "Job Hook"
                            {:build-status "failed" :build-id 55 :build-name "test"
                             :build-stage "test"
                             :repository {:homepage "https://gitlab.com/a/kuda"}
                             :project-name "kuda" :ref "main"})
         {:pipeline "job-fix"
          :context {:job-id 55 :job-name "test" :stage "test"
                    :log-url "https://gitlab.com/a/kuda/-/jobs/55"
                    :project "kuda" :ref "main"}})
  (check "classify job success ignored"
         (gl/classify-event "Job Hook" {:build-status "success"})
         nil)
  (check "classify unknown event ignored"
         (gl/classify-event "Tag Push Hook" {})
         nil)

  # --- prompt builders, verbatim (R2) ---
  (check "prompt code-review"
         (gl/prompt-code-review
           {:repo "kuda" :branch "main" :author "ahmad"
            :commits [{:id "abcdef12" :msg "first"} {:id "12345678" :msg "second"}]})
         (string "You are performing a sovereign code review for a GitLab push event.\n\n"
                 "Repository: kuda\nBranch: main\nAuthor: ahmad\nRecent commits:\n"
                 "  [abcdef12] first\n  [12345678] second\n\n"
                 "Perform a sovereign code review. Check for:\n"
                 "1. Security vulnerabilities (injection, auth bypass, secrets in code)\n"
                 "2. Trust Deed violations (mutable audit trails, bypassed governance)\n"
                 "3. Double-entry violations if accounting code is present\n"
                 "4. Architecture regressions from WORM/sovereign patterns\n"
                 "5. Missing error boundaries on async operations\n\n"
                 "Output: structured review with PASS/WARN/BLOCK verdict per category."))
  (check "prompt code-review no commits"
         (gl/prompt-code-review {:repo "k" :branch "b" :author "a" :commits []})
         (string "You are performing a sovereign code review for a GitLab push event.\n\n"
                 "Repository: k\nBranch: b\nAuthor: a\nRecent commits:\nnone\n\n"
                 "Perform a sovereign code review. Check for:\n"
                 "1. Security vulnerabilities (injection, auth bypass, secrets in code)\n"
                 "2. Trust Deed violations (mutable audit trails, bypassed governance)\n"
                 "3. Double-entry violations if accounting code is present\n"
                 "4. Architecture regressions from WORM/sovereign patterns\n"
                 "5. Missing error boundaries on async operations\n\n"
                 "Output: structured review with PASS/WARN/BLOCK verdict per category."))
  (check "prompt mr-review"
         (gl/prompt-mr-review
           {:mr-id 7 :title "Fix it" :source "feat" :target "main"
            :author "ahmad" :action "open" :diff "does the thing"})
         (string "You are performing a sovereign merge request review.\n\n"
                 "MR #7: \"Fix it\"\nfeat → main\nAuthor: ahmad\nAction: open\n"
                 "Description: does the thing\n\n"
                 "Sovereign MR review:\n"
                 "1. Security gate — injection, auth, secrets\n"
                 "2. Trust Deed compliance — governance, WORM chain integrity\n"
                 "3. Breaking changes to any public API surface\n"
                 "4. Missing tests for critical paths\n"
                 "5. Overall APPROVE / REQUEST_CHANGES / BLOCK verdict\n\n"
                 "Format as a GitLab MR comment with emoji status indicators."))
  (check "prompt mr-review no description"
         (gl/prompt-mr-review
           {:mr-id 7 :title "T" :source "a" :target "b"
            :author "u" :action "open" :diff ""})
         (string "You are performing a sovereign merge request review.\n\n"
                 "MR #7: \"T\"\na → b\nAuthor: u\nAction: open\n"
                 "Description: none\n\n"
                 "Sovereign MR review:\n"
                 "1. Security gate — injection, auth, secrets\n"
                 "2. Trust Deed compliance — governance, WORM chain integrity\n"
                 "3. Breaking changes to any public API surface\n"
                 "4. Missing tests for critical paths\n"
                 "5. Overall APPROVE / REQUEST_CHANGES / BLOCK verdict\n\n"
                 "Format as a GitLab MR comment with emoji status indicators."))
  (check "prompt pipeline-diagnose"
         (gl/prompt-pipeline-diagnose
           {:project "kuda" :pipeline-id 42 :ref "main" :status "failed"
            :failed-jobs [{:stage "test" :name "test"}]
            :url "https://gitlab.com/a/kuda/-/pipelines/42"})
         (string "You are diagnosing a failed GitLab CI pipeline.\n\n"
                 "Project: kuda\nPipeline #42 on main\nStatus: failed\nFailed jobs:\n"
                 "  - test/test\n\nPipeline URL: https://gitlab.com/a/kuda/-/pipelines/42\n\n"
                 "Diagnose the failure and provide:\n"
                 "1. Most likely root cause (be specific — don't say \"check the logs\")\n"
                 "2. Exact fix — commands or code changes\n"
                 "3. Prevention — what to add to catch this earlier\n"
                 "4. Confidence level (HIGH/MEDIUM/LOW) with reasoning\n\n"
                 "Output actionable fix that the developer can apply in under 5 minutes."))
  (check "prompt direct-command"
         (gl/prompt-direct-command {:command "review this" :author "ahmad" :mr-id 7})
         (string "A developer issued a SnapKitty command in a GitLab MR comment.\n\n"
                 "Command: review this\nAuthor: ahmad\nMR: #7\n\n"
                 "Execute this sovereign command and return the result.\n"
                 "Format as a clean GitLab comment reply."))
  (check "prompt direct-command no mr"
         (gl/prompt-direct-command {:command "go" :author "ahmad" :mr-id nil})
         (string "A developer issued a SnapKitty command in a GitLab MR comment.\n\n"
                 "Command: go\nAuthor: ahmad\nMR: #N/A\n\n"
                 "Execute this sovereign command and return the result.\n"
                 "Format as a clean GitLab comment reply."))
  (check "prompt job-fix"
         (gl/prompt-job-fix
           {:project "kuda" :job-name "test" :stage "test" :ref "main"
            :log-url "https://gitlab.com/a/kuda/-/jobs/55"})
         (string "A GitLab CI job failed and needs a sovereign fix proposal.\n\n"
                 "Project: kuda\nJob: test (stage: test)\nBranch: main\n"
                 "Log URL: https://gitlab.com/a/kuda/-/jobs/55\n\n"
                 "Based on the job name and stage, propose:\n"
                 "1. The most likely failure cause\n"
                 "2. Exact .gitlab-ci.yml fix or code fix\n"
                 "3. Shell commands to reproduce and verify locally\n\n"
                 "Output a concrete fix, ready to copy-paste."))

  # --- route (R2) ---
  (let [seen @[]
        result (gl/route "code-review"
                         {:repo "kuda" :branch "main" :author "ahmad" :commits []}
                         "wormhash"
                         (fn [prompt] (array/push seen prompt) {:steps [] :final-out "PASS"})
                         (fn [p c r] (array/push seen :posted)))]
    (check "route returns frankenstein result" result {:steps [] :final-out "PASS"})
    (check "route sent the code-review prompt" (get seen 0)
           (gl/prompt-code-review {:repo "kuda" :branch "main" :author "ahmad" :commits []}))
    (check "route called post-fn" (get seen 1) :posted))
  (check-err "route unknown pipeline"
             (fn [] (gl/route "nope" {} "w" (fn [p] {})))
             "Unknown pipeline: nope")
  (let [result (gl/route "mr-review" {:mr-id 1} "w"
                         (fn [p] {:final-out "ok"})
                         (fn [p c r] (error "gitlab down")))]
    (check "route swallows post failure" result {:final-out "ok"}))

  # --- Abzu signature + push (R3, R5) ---
  # SHA-256("sovereign-abzu-bridge:1700000000000:{\"event\":\"x\",\"pipeline\":\"code-review\"}")[:16].
  (check "abzu sign"
         (gl/abzu-sign "sovereign-abzu-bridge" 1700000000000
                       {:event "x" :pipeline "code-review"})
         "13b63cf6f3457d4b")
  (check "abzu push body"
         (gl/abzu-push-body {:event "x" :worm "wh"} 1700000000000 "sig16")
         {:channel "sovereign:gitlab" :event "pipeline_result"
          :payload {:event "x" :worm "wh"} :ts 1700000000000 :sig "sig16"
          :worm-hash "wh" :seal "⬡ Ω ↺ Ψ Δ Λ Σ Φ α"})
  (let [seen @[]
        res (gl/push-to-abzu {:event "x" :worm "wh"}
                             (fn [req] (array/push seen req) {:ok true :status 200})
                             "http://localhost:4000" "sovereign-abzu-bridge" 1700000000000)]
    (check "abzu push ok" res {:status :pushed})
    (check "abzu push url" ((get seen 0) :url) "http://localhost:4000/api/pipeline_event")
    (check "abzu push sig header" (get-in (get seen 0) [:headers "X-Sovereign-Sig"])
           # SHA-256("sovereign-abzu-bridge:1700000000000:{\"event\":\"x\",\"worm\":\"wh\"}")[:16].
           "eb79227dbb3a29a4")
    (check "abzu push ts header" (get-in (get seen 0) [:headers "X-Sovereign-Ts"])
           "1700000000000"))
  (check "abzu push non-ok"
         (gl/push-to-abzu {:event "x"} (fn [req] {:ok false :status 500})
                          "http://localhost:4000" "s" 1)
         {:status :failed :http-status 500})
  (check "abzu push transport error is offline"
         (gl/push-to-abzu {:event "x"} (fn [req] (error "ECONNREFUSED"))
                          "http://localhost:4000" "s" 1)
         {:status :offline :error "ECONNREFUSED"})

  # --- format-for-abzu (R3) ---
  (check "format for abzu"
         (gl/format-for-abzu
           {:steps [{:step "BRAIN" :output "spec" :ms 12 :worm "w1"}
                    {:step "HANDS" :output "code" :ms 34}
                    {:step "LEGS" :output "run" :ms 56 :worm "w2" :model "granite"}
                    {:step "REVIEW" :worm "w3"}]
            :final-out "PASS it"
            :worm {:hash "ch" :seals 3}}
           {:repo "kuda"} 1700000000000)
         {:pipeline-id 1700000000000
          :event {:repo "kuda"}
          :brain {:output "spec" :ms 12 :worm "w1"}
          :hands {:output "code" :ms 34}
          :legs {:output "run" :ms 56 :worm "w2" :model "granite"}
          :review {:output "PASS it" :worm "w3"}
          :chain-hash "ch" :total-seals 3})
  (check "format for abzu empty"
         (gl/format-for-abzu {} {} 5)
         {:pipeline-id 5 :event {}
          :brain {:output "" :ms 0 :worm ""}
          :hands {:output "" :ms 0}
          :legs {:output "" :ms 0 :worm "" :model ""}
          :review {:output "" :worm ""}
          :chain-hash "" :total-seals 0})

  # --- verdict emoji (R4; D8) ---
  (check "verdict pass" (gl/verdict-emoji "All checks PASS") "✅")
  (check "verdict approve" (gl/verdict-emoji "please APPROVE") "✅")
  (check "verdict warn" (gl/verdict-emoji "WARN: flaky") "⚠️")
  (check "verdict request_changes" (gl/verdict-emoji "REQUEST_CHANGES") "⚠️")
  (check "verdict block" (gl/verdict-emoji "BLOCK this") "🚫")
  (check "verdict reject" (gl/verdict-emoji "REJECT") "🚫")
  (check "verdict none" (gl/verdict-emoji "looks fine") "🔍")
  (check "verdict bypass matches PASS substring" (gl/verdict-emoji "bypass the check") "✅")
  (check "verdict pass wins over block" (gl/verdict-emoji "PASS but BLOCK later") "✅")

  # --- format-gitlab-comment (R4) ---
  (check "gitlab comment"
         (gl/format-gitlab-comment
           "mr-review"
           {:steps [{:step "BRAIN" :output "brain text"}
                    {:step "LEGS" :output "legs text"}]
            :final-out "PASS: all good"
            :worm {:hash "abc123"}})
         (string "## ✅ SnapKitty Sovereign Review\n\n"
                 "> Pipeline: `mr-review` · WORM: `abc123` · ⬡ Ω ↺ Ψ Δ Λ Σ Φ α\n\n"
                 "### 🧠 Brain Analysis\nbrain text\n\n"
                 "### 🦵 Legs Implementation\n```\nlegs text\n```\n\n"
                 "### 🔍 Sovereign Review\nPASS: all good\n\n"
                 "---\n"
                 "*Powered by [SnapKitty](https://snapkitty.dev) · Frankenstein workflow · Granite Code 3B local GPU*\n"))
  (check "gitlab comment offline fallbacks"
         (gl/format-gitlab-comment "code-review" {})
         (string "## 🔍 SnapKitty Sovereign Review\n\n"
                 "> Pipeline: `code-review` · WORM: `` · ⬡ Ω ↺ Ψ Δ Λ Σ Φ α\n\n"
                 "### 🧠 Brain Analysis\n_Brain offline_\n\n"
                 "### 🦵 Legs Implementation\n```\n_Legs offline_\n```\n\n"
                 "### 🔍 Sovereign Review\n_No review_\n\n"
                 "---\n"
                 "*Powered by [SnapKitty](https://snapkitty.dev) · Frankenstein workflow · Granite Code 3B local GPU*\n"))
  (check "gitlab comment slices long outputs"
         (let [c (gl/format-gitlab-comment
                   "mr-review"
                   {:steps [{:step "BRAIN" :output (string/repeat "b" 900)}
                            {:step "LEGS" :output (string/repeat "l" 700)}]
                    :final-out (string/repeat "r" 1100)})
               lines (string/split "\n" c)]
           (and (= (length (get lines 5)) 800)
                (not (nil? (string/find (string/repeat "l" 600) c)))
                (not (nil? (string/find (string/repeat "r" 1000) c)))))
         true)

  # --- post-to-gitlab (R4; D5) ---
  (let [posted @[]
        res (gl/post-to-gitlab
              "mr-review" {:mr-id 7 :project-id 3} {:final-out "PASS"}
              (fn [pid mrid comment] (array/push posted [pid mrid comment]))
              "tok123" nil)]
    (check "post mr-review" res {:status :posted :target :mr-comment})
    (check "post mr-review args" (get posted 0)
           [3 7 (gl/format-gitlab-comment "mr-review" {:final-out "PASS"})]))
  (check "post no token"
         (gl/post-to-gitlab "mr-review" {:mr-id 7} {} (fn [a b c] nil) "" nil)
         {:status :skipped :reason "no token"})
  (check "post no mr_id"
         (gl/post-to-gitlab "mr-review" {} {} (fn [a b c] nil) "tok" 3)
         {:status :skipped :reason "no mr_id"})
  (check "post no project"
         (gl/post-to-gitlab "mr-review" {:mr-id 7} {} (fn [a b c] nil) "tok" nil)
         {:status :skipped :reason "no project"})
  (check "post code-review logs only"
         (gl/post-to-gitlab "code-review" {:repo "kuda" :branch "main"} {}
                            (fn [a b c] (error "must not post")) "tok" nil)
         {:status :logged :note "Code review complete for kuda@main"})
  (check "post pipeline-diagnose logs only"
         (gl/post-to-gitlab "pipeline-diagnose" {:pipeline-id 42} {}
                            (fn [a b c] (error "must not post")) "tok" nil)
         {:status :logged :note "Pipeline diagnosis ready for #42"})
  (check "post unknown pipeline ignored"
         (gl/post-to-gitlab "nope" {} {} (fn [a b c] nil) "tok" nil)
         {:status :ignored})

  # --- health + handle-webhook (R1; D3) ---
  (check "health"
         (gl/health-status "ws://localhost:4000/socket")
         {:status "SNAPKITTY_GITLAB_ONLINE"
          :pipelines ["code-review" "mr-review" "pipeline-diagnose" "direct-command" "job-fix"]
          :orchestrator "ROBOB shadow"
          :abzu-ide "ws://localhost:4000/socket"
          :worm "sealed"})
  (check "webhook bad token"
         (gl/handle-webhook "Push Hook" "wrong" {}
                            {:secret "sekret"
                             :seal-fn (fn [d] {:this-hash "h"})})
         {:http-status 401 :body {:error "Invalid webhook token"}})
  (check "webhook ignored event"
         (gl/handle-webhook "Tag Push Hook" "sekret" {}
                            {:secret "sekret"
                             :seal-fn (fn [d] {:this-hash "h"})})
         {:http-status 200 :body {:status "ignored" :event "Tag Push Hook"}})
  (let [dispatched @[]
        res (gl/handle-webhook
              "Push Hook" "sekret"
              {:project {:name "kuda"} :ref "refs/heads/main" :user-name "ahmad"}
              {:secret "sekret"
               :seal-fn (fn [d] {:this-hash "worm-abc"})
               :dispatch-fn (fn [p c w] (array/push dispatched [p w]))})]
    (check "webhook accepted" res
           {:http-status 200
            :body {:status "accepted" :pipeline "code-review"
                   :worm "worm-abc" :seal "⬡ Ω ↺ Ψ Δ Λ Σ Φ α"}})
    (check "webhook dispatched" (get dispatched 0) ["code-review" "worm-abc"]))
  (let [res (gl/handle-webhook
              "Push Hook" "sekret" {:project {:name "kuda"}}
              {:secret "sekret"
               :seal-fn (fn [d] {:this-hash "w"})
               :dispatch-fn (fn [p c w] (error "frankenstein down"))})]
    (check "webhook dispatch failure swallowed" (res :http-status) 200))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
