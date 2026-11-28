# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-token accepts exactly when token equals secret, returning false on any length mismatch or nil, and handle-webhook dispatches only after a valid token, with an invalid token always yielding 401 and no dispatch.

# kernels/runtime/gitlab-webhook.janet — K65: GitLab webhook
# → ROBOB → Abzu → GitLab API.
#
# Native Janet synthesis of:
#   backend/gitlab/webhook-receiver.mjs
#     (verifyToken, classifyEvent, POST /webhook, GET /health)
#   backend/gitlab/robob-orchestrator.mjs
#     (PIPELINE_PROMPTS, frankenstein, route)
#   backend/gitlab/abzu-bridge.mjs
#     (pushToAbzu, formatForAbzu)
#   backend/gitlab/gitlab-api.mjs
#     (glFetch, postMRComment, postCommitComment,
#      formatGitLabComment, postToGitLab)
#
# The HTTP server (Fastify) and all outbound HTTP calls
# are retained interfaces, injected as functions:
# frankenstein-fn takes a prompt string and returns the
# workflow result struct; post-comment-fn takes
# (project-id, mr-iid, comment); fetch-fn takes a request
# struct and returns {:ok bool :status int}. The webhook
# seal step is injected as seal-fn (a K64-style seal
# returning an entry with :this-hash). No HTTP client is
# reimplemented here.
#
# Body structs use kebab-case keyword keys mirroring the
# GitLab JSON snake_case fields (:user-name, :web-url,
# :object-attributes, :merge-request, :build-status, ...).
#
# Deviations from the original (each documented):
#  D1. verify-token is FIXED: the original calls
#      crypto.timingSafeEqual on the two buffers, which
#      THROWS when they differ in length — a wrong-length
#      token crashes the handler instead of returning
#      false. The Janet compare returns false on a length
#      mismatch and is constant-time (xor-accumulate) when
#      the lengths match.
#  D2. The dangling imports are fixed by construction:
#      the receiver imports robob/abzu/worm paths that do
#      not exist (audit K65 point 8), and robob-orchestrator
#      imports '../gitlab/api.mjs' while the file is
#      gitlab-api.mjs. This module is the single unit that
#      wires classifier + router + Abzu + GitLab API, with
#      no cross-file imports to dangle.
#  D3. Dispatch is synchronous: the original fires route()
#      via setImmediate after replying (fire-and-forget).
#      handle-webhook calls the injected :dispatch-fn
#      synchronously before returning the accepted
#      response, and swallows its errors exactly as the
#      original's try/catch logs them.
#  D4. The Frankenstein fetch has a 180 s timeout in the
#      original (AbortSignal.timeout) and the Abzu fetch a
#      5 s timeout; the GitLab fetches have none. Timeouts
#      are the injected transport's job and are recorded
#      in the request structs' documentation, not enforced
#      here.
#  D5. post-to-gitlab returns a status struct instead of
#      logging: :posted / :skipped (no token / no mr_id /
#      no project) / :logged (code-review, pipeline-
#      diagnose, job-fix — the original only logs for
#      these) / :ignored (unknown pipeline). The
#      commented-out postCommitComment stays unposted.
#  D6. JSON key order is sorted alphabetically (Janet
#      struct iteration order is unspecified); JS
#      JSON.stringify preserves insertion order. The Abzu
#      signature is therefore self-consistent within
#      Janet but may differ from a Node run on the same
#      payload with more than one key.
#  D7. `??` (nullish) vs `||` (falsy) are kept distinct:
#      js-or reproduces JS `||` (0/"" count as missing);
#      nil-only fallbacks use plain `or`/explicit nil
#      checks, matching JS `??`.
#  D8. The "bypass" caveat: the verdict regexes are
#      substring matches, so a review containing "bypass"
#      matches /PASS/i. The Janet verdict-emoji keeps the
#      same substring rule (and the same precedence:
#      PASS/APPROVE first), so verdicts agree exactly.

(import ../../worm/worm_sha256 :as crypto)

(def default-port 4700)
(def default-frankenstein-url "http://localhost:4300")
(def default-abzu-url "http://localhost:4000")
(def default-abzu-secret "sovereign-abzu-bridge")
(def default-gitlab-url "https://gitlab.com")
(def default-webhook-secret "sovereign-snapkitty")
(def health-pipelines ["code-review" "mr-review" "pipeline-diagnose"
                       "direct-command" "job-fix"])

(defn default-now-ms [] (math/floor (* 1000 (os/time))))

# --- JSON encoding (JS JSON.stringify; keys sorted, D6) ---

(defn json-escape [s]
  (let [out @""]
    (each c (string/bytes s)
      (cond
        (= c 34) (buffer/push-string out "\\\"")
        (= c 92) (buffer/push-string out "\\\\")
        (= c 10) (buffer/push-string out "\\n")
        (= c 13) (buffer/push-string out "\\r")
        (= c 9) (buffer/push-string out "\\t")
        (= c 8) (buffer/push-string out "\\b")
        (= c 12) (buffer/push-string out "\\f")
        (< c 32) (buffer/push-string out (string/format "\\u%04x" c))
        (buffer/push-byte out c)))
    (string out)))

(defn json-encode [v]
  (cond
    (nil? v) "null"
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (string? v) (string "\"" (json-escape v) "\"")
    (or (array? v) (tuple? v))
    (string "[" (string/join (map json-encode v) ",") "]")
    (or (struct? v) (table? v))
    (let [ks (sorted (map string (keys v)))]
      (string "{" (string/join
                     (map (fn [k] (string "\"" (json-escape k) "\":"
                                          (json-encode (get v (keyword k)))))
                          ks)
                     ",") "}"))
    :else (error (string "json-encode: unsupported value " (type v)))))

# --- JS value helpers (D7) ---

(defn js-truthy? [v]
  (not (or (nil? v) (= v false) (= v 0) (= v ""))))

(defn js-or [a b] (if (js-truthy? a) a b))

# JS String(v) for template interpolation: nil -> "undefined".
(defn js-str [v]
  (if (nil? v) "undefined" (string v)))

(defn replace-first [s patt repl]
  (let [i (string/find patt s)]
    (if (nil? i)
      s
      (string (string/slice s 0 i) repl
              (string/slice s (+ i (length patt)))))))

(defn slice8 [id]
  (if (nil? id) nil (string/slice id 0 (min 8 (length id)))))

(defn js-slice [s n]
  (if (nil? s) nil (string/slice s 0 (min n (length s)))))

# --- verify-token (original: verifyToken; D1) ---

(defn verify-token [token secret]
  (if (or (nil? token) (nil? secret))
    false
    (let [tb (string/bytes token)
          sb (string/bytes secret)]
      (if (not= (length tb) (length sb))
        false
        (do (var diff 0)
            (var i 0)
            (while (< i (length tb))
              (set diff (bor diff (bxor (get tb i) (get sb i))))
              (++ i))
            (= diff 0))))))

# --- classify-event (original: classifyEvent) ---

(defn- commits-5 [commits]
  (when commits
    (map (fn [c] {:id (slice8 (get c :id)) :msg (get c :message)})
         (array/slice commits 0 (min 5 (length commits))))))

(defn- failed-jobs [builds]
  (when builds
    (map (fn [b] {:name (get b :name) :stage (get b :stage)})
         (filter (fn [b] (= (get b :status) "failed")) builds))))

(defn classify-event [event body]
  (cond
    (= event "Push Hook")
    {:pipeline "code-review"
     :context {:repo (get-in body [:project :name])
               :branch (let [ref (get body :ref)]
                         (if (nil? ref) nil (replace-first ref "refs/heads/" "")))
               :commits (commits-5 (get body :commits))
               :author (get body :user-name)
               :diff-url (get-in body [:project :web-url])}}
    (= event "Merge Request Hook")
    {:pipeline "mr-review"
     :context {:mr-id (get-in body [:object-attributes :iid])
               :title (get-in body [:object-attributes :title])
               :source (get-in body [:object-attributes :source-branch])
               :target (get-in body [:object-attributes :target-branch])
               :action (get-in body [:object-attributes :action])
               :url (get-in body [:object-attributes :url])
               :diff (get-in body [:object-attributes :description])
               :author (get-in body [:user :username])}}
    (= event "Pipeline Hook")
    {:pipeline "pipeline-diagnose"
     :context {:pipeline-id (get-in body [:object-attributes :id])
               :status (get-in body [:object-attributes :status])
               :ref (get-in body [:object-attributes :ref])
               :failed-jobs (failed-jobs (get body :builds))
               :project (get-in body [:project :name])
               :url (string (js-str (get-in body [:project :web-url]))
                            "/-/pipelines/"
                            (js-str (get-in body [:object-attributes :id])))}}
    (or (= event "Note Hook") (= event "Merge Request Note Hook"))
    (let [note (or (get-in body [:object-attributes :note]) "")]
      (if (and (not (string/has-prefix? "/snapkitty" note))
               (not (string/has-prefix? "/sk " note)))
        nil
        (let [command (string/trim
                        (if (string/has-prefix? "/snapkitty" note)
                          (string/slice note 10)
                          (string/slice note 3)))]
          {:pipeline "direct-command"
           :context {:command command
                     :mr-id (get-in body [:merge-request :iid])
                     :note-id (get-in body [:object-attributes :id])
                     :author (get-in body [:user :username])
                     :url (get-in body [:object-attributes :url])}})))
    (= event "Job Hook")
    (if (not= (get body :build-status) "failed")
      nil
      {:pipeline "job-fix"
       :context {:job-id (get body :build-id)
                 :job-name (get body :build-name)
                 :stage (get body :build-stage)
                 :log-url (string (js-str (get-in body [:repository :homepage]))
                                  "/-/jobs/" (js-str (get body :build-id)))
                 :project (get body :project-name)
                 :ref (get body :ref)}})
    nil))

# --- Pipeline prompt builders (original: PIPELINE_PROMPTS) ---

(defn- commits-lines [commits]
  (if (or (nil? commits) (empty? commits))
    "none"
    (string/join
      (map (fn [c] (string "  [" (js-str (c :id)) "] " (js-str (c :msg))))
           commits)
      "\n")))

(defn- failed-jobs-lines [jobs]
  (if (or (nil? jobs) (empty? jobs))
    "none listed"
    (string/join
      (map (fn [j] (string "  - " (js-str (j :stage)) "/" (js-str (j :name))))
           jobs)
      "\n")))

(defn prompt-code-review [ctx]
  (string "You are performing a sovereign code review for a GitLab push event.\n\n"
          "Repository: " (js-str (ctx :repo)) "\n"
          "Branch: " (js-str (ctx :branch)) "\n"
          "Author: " (js-str (ctx :author)) "\n"
          "Recent commits:\n"
          (commits-lines (ctx :commits))
          "\n\nPerform a sovereign code review. Check for:\n"
          "1. Security vulnerabilities (injection, auth bypass, secrets in code)\n"
          "2. Trust Deed violations (mutable audit trails, bypassed governance)\n"
          "3. Double-entry violations if accounting code is present\n"
          "4. Architecture regressions from WORM/sovereign patterns\n"
          "5. Missing error boundaries on async operations\n\n"
          "Output: structured review with PASS/WARN/BLOCK verdict per category."))

(defn prompt-mr-review [ctx]
  (string "You are performing a sovereign merge request review.\n\n"
          "MR #" (js-str (ctx :mr-id)) ": \"" (js-str (ctx :title)) "\"\n"
          (js-str (ctx :source)) " → " (js-str (ctx :target)) "\n"
          "Author: " (js-str (ctx :author)) "\n"
          "Action: " (js-str (ctx :action)) "\n"
          "Description: " (js-or (ctx :diff) "none") "\n\n"
          "Sovereign MR review:\n"
          "1. Security gate — injection, auth, secrets\n"
          "2. Trust Deed compliance — governance, WORM chain integrity\n"
          "3. Breaking changes to any public API surface\n"
          "4. Missing tests for critical paths\n"
          "5. Overall APPROVE / REQUEST_CHANGES / BLOCK verdict\n\n"
          "Format as a GitLab MR comment with emoji status indicators."))

(defn prompt-pipeline-diagnose [ctx]
  (string "You are diagnosing a failed GitLab CI pipeline.\n\n"
          "Project: " (js-str (ctx :project)) "\n"
          "Pipeline #" (js-str (ctx :pipeline-id)) " on " (js-str (ctx :ref)) "\n"
          "Status: " (js-str (ctx :status)) "\n"
          "Failed jobs:\n"
          (failed-jobs-lines (ctx :failed-jobs))
          "\n\nPipeline URL: " (js-str (ctx :url)) "\n\n"
          "Diagnose the failure and provide:\n"
          "1. Most likely root cause (be specific — don't say \"check the logs\")\n"
          "2. Exact fix — commands or code changes\n"
          "3. Prevention — what to add to catch this earlier\n"
          "4. Confidence level (HIGH/MEDIUM/LOW) with reasoning\n\n"
          "Output actionable fix that the developer can apply in under 5 minutes."))

(defn prompt-direct-command [ctx]
  (string "A developer issued a SnapKitty command in a GitLab MR comment.\n\n"
          "Command: " (js-str (ctx :command)) "\n"
          "Author: " (js-str (ctx :author)) "\n"
          "MR: #" (js-or (ctx :mr-id) "N/A") "\n\n"
          "Execute this sovereign command and return the result.\n"
          "Format as a clean GitLab comment reply."))

(defn prompt-job-fix [ctx]
  (string "A GitLab CI job failed and needs a sovereign fix proposal.\n\n"
          "Project: " (js-str (ctx :project)) "\n"
          "Job: " (js-str (ctx :job-name)) " (stage: " (js-str (ctx :stage)) ")\n"
          "Branch: " (js-str (ctx :ref)) "\n"
          "Log URL: " (js-str (ctx :log-url)) "\n\n"
          "Based on the job name and stage, propose:\n"
          "1. The most likely failure cause\n"
          "2. Exact .gitlab-ci.yml fix or code fix\n"
          "3. Shell commands to reproduce and verify locally\n\n"
          "Output a concrete fix, ready to copy-paste."))

(def pipeline-prompts
  @{"code-review" prompt-code-review
    "mr-review" prompt-mr-review
    "pipeline-diagnose" prompt-pipeline-diagnose
    "direct-command" prompt-direct-command
    "job-fix" prompt-job-fix})

# --- ROBOB route (original: route) ---
# frankenstein-fn: prompt string -> workflow result struct.
# post-fn (optional): (pipeline, context, result) -> any;
# its errors are swallowed, as in the original's .catch.

(defn route [pipeline context worm-hash frankenstein-fn &opt post-fn]
  (let [prompt-fn (get pipeline-prompts pipeline)]
    (when (nil? prompt-fn)
      (error (string "Unknown pipeline: " pipeline)))
    (let [result (frankenstein-fn (prompt-fn context))]
      (when post-fn
        (try (post-fn pipeline context result) ([e] nil)))
      result)))

# --- Abzu bridge (original: pushToAbzu, formatForAbzu) ---

(defn abzu-sign [secret ts payload]
  (string/slice (crypto/sha256 (string secret ":" ts ":" (json-encode payload))) 0 16))

(defn abzu-push-body [payload ts sig]
  {:channel "sovereign:gitlab"
   :event "pipeline_result"
   :payload payload
   :ts ts
   :sig sig
   :worm-hash (get payload :worm)
   :seal "⬡ Ω ↺ Ψ Δ Λ Σ Φ α"})

# fetch-fn: request struct -> {:ok bool :status int}.
# Never throws: transport failure -> {:status :offline}.
(defn push-to-abzu [payload fetch-fn &opt abzu-url secret ts-ms]
  (default abzu-url default-abzu-url)
  (default secret default-abzu-secret)
  (default ts-ms (default-now-ms))
  (let [sig (abzu-sign secret ts-ms payload)
        body (abzu-push-body payload ts-ms sig)
        req {:url (string abzu-url "/api/pipeline_event")
             :headers {"Content-Type" "application/json"
                       "X-Sovereign-Sig" sig
                       "X-Sovereign-Ts" (string ts-ms)}
             :body (json-encode body)}]
    (let [[ok res] (protect (fetch-fn req))]
      (cond
        (not ok) {:status :offline :error (string res)}
        (get res :ok) {:status :pushed}
        {:status :failed :http-status (get res :status)}))))

(defn- find-step [steps name]
  (find (fn [s] (= (get s :step) name)) steps))

(defn format-for-abzu [result context &opt ts-ms]
  (default ts-ms (default-now-ms))
  (let [steps (or (get result :steps) [])
        brain (find-step steps "BRAIN")
        hands (find-step steps "HANDS")
        legs (find-step steps "LEGS")
        review (find-step steps "REVIEW")]
    {:pipeline-id ts-ms
     :event context
     :brain {:output (or (get brain :output) "")
             :ms (or (get brain :ms) 0)
             :worm (or (get brain :worm) "")}
     :hands {:output (or (get hands :output) "")
             :ms (or (get hands :ms) 0)}
     :legs {:output (or (get legs :output) "")
            :ms (or (get legs :ms) 0)
            :worm (or (get legs :worm) "")
            :model (or (get legs :model) "")}
     :review {:output (or (get result :final-out) "")
              :worm (or (get review :worm) "")}
     :chain-hash (or (get-in result [:worm :hash]) "")
     :total-seals (or (get-in result [:worm :seals]) 0)}))

# --- GitLab API (original: formatGitLabComment, postToGitLab) ---

(defn verdict-emoji [review]
  (let [r (string/ascii-lower (or review ""))]
    (cond
      (or (string/find "pass" r) (string/find "approve" r)) "✅"
      (or (string/find "warn" r) (string/find "request_changes" r)) "⚠️"
      (or (string/find "block" r) (string/find "reject" r)) "🚫"
      "🔍")))

(defn format-gitlab-comment [pipeline result]
  (let [steps (or (get result :steps) [])
        review (or (get result :final-out) "")
        worm (or (get-in result [:worm :hash]) "")
        brain (find-step steps "BRAIN")
        legs (find-step steps "LEGS")
        brain-out (get brain :output)
        legs-out (get legs :output)
        brain-text (if (or (nil? brain-out) (= brain-out ""))
                     "_Brain offline_" (js-slice brain-out 800))
        legs-text (if (or (nil? legs-out) (= legs-out ""))
                    "_Legs offline_" (js-slice legs-out 600))
        review-text (if (or (nil? review) (= review ""))
                      "_No review_" (js-slice review 1000))]
    (string/join
      [(string "## " (verdict-emoji review) " SnapKitty Sovereign Review")
       ""
       (string "> Pipeline: `" pipeline "` · WORM: `" worm "` · ⬡ Ω ↺ Ψ Δ Λ Σ Φ α")
       ""
       "### 🧠 Brain Analysis"
       brain-text
       ""
       "### 🦵 Legs Implementation"
       "```"
       legs-text
       "```"
       ""
       "### 🔍 Sovereign Review"
       review-text
       ""
       "---"
       "*Powered by [SnapKitty](https://snapkitty.dev) · Frankenstein workflow · Granite Code 3B local GPU*"
       ""]
      "\n")))

# post-comment-fn: (project-id, mr-iid, comment) -> any.
# Returns a status struct (D5).
(defn post-to-gitlab [pipeline context result post-comment-fn &opt token project-id]
  (if (or (nil? token) (= token ""))
    {:status :skipped :reason "no token"}
    (let [comment (format-gitlab-comment pipeline result)]
      (cond
        (or (= pipeline "mr-review") (= pipeline "direct-command"))
        (let [mr-id (get context :mr-id)
              pid (or project-id (get context :project-id))]
          (cond
            (nil? mr-id) {:status :skipped :reason "no mr_id"}
            (nil? pid) {:status :skipped :reason "no project"}
            (do (post-comment-fn pid mr-id comment)
                {:status :posted :target :mr-comment})))
        (= pipeline "code-review")
        {:status :logged
         :note (string "Code review complete for "
                       (js-str (get context :repo)) "@" (js-str (get context :branch)))}
        (or (= pipeline "pipeline-diagnose") (= pipeline "job-fix"))
        {:status :logged
         :note (string "Pipeline diagnosis ready for #"
                       (js-str (get context :pipeline-id)))}
        {:status :ignored}))))

# --- Health + webhook entry (original: GET /health, POST /webhook) ---

(defn health-status [&opt abzu-url]
  (default abzu-url "ws://localhost:4000/socket")
  {:status "SNAPKITTY_GITLAB_ONLINE"
   :pipelines health-pipelines
   :orchestrator "ROBOB shadow"
   :abzu-ide abzu-url
   :worm "sealed"})

# deps: {:secret :seal-fn :dispatch-fn}. seal-fn takes the
# seal data struct and returns an entry with :this-hash.
# dispatch-fn (optional) takes (pipeline, context, worm-hash)
# and runs the ROBOB route + Abzu push (D3).
(defn handle-webhook [event token body deps]
  (let [secret (get deps :secret)
        seal-fn (get deps :seal-fn)
        dispatch-fn (get deps :dispatch-fn)]
    (when (nil? seal-fn)
      (error "handle-webhook: :seal-fn required"))
    (if (not (verify-token token secret))
      {:http-status 401 :body {:error "Invalid webhook token"}}
      (let [classified (classify-event event body)]
        (if (nil? classified)
          {:http-status 200 :body {:status "ignored" :event event}}
          (let [seal (seal-fn {:event "GITLAB_WEBHOOK"
                               :pipeline (classified :pipeline)
                               :context (classified :context)})]
            (when dispatch-fn
              (try (dispatch-fn (classified :pipeline)
                                (classified :context)
                                (seal :this-hash))
                   ([e] nil)))
            {:http-status 200
             :body {:status "accepted"
                    :pipeline (classified :pipeline)
                    :worm (seal :this-hash)
                    :seal "⬡ Ω ↺ Ψ Δ Λ Σ Φ α"}}))))))
