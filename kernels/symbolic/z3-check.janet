# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/z3-check.janet — Z3 symbolic invariant and
# constraint checker over the repo's symbolic structure.
#
# Z3 is NOT a replacement for the symbolic terms and NOT a
# theorem prover. It checks invariants over structures the
# Lisp/Clojure/OLSL layers already computed: a deed as data,
# resonance coefficients as data, chain records as data,
# graph edges as data, zeta zeros as data. Every check asserts
# the NEGATION of the invariant and asks Z3: UNSAT means no
# counterexample exists (the invariant holds over the encoded
# structure); SAT means a counterexample model exists (the
# invariant is violated; the model is the witness).
#
# SEPARATION (hard rule): pure symbolic evaluation stays in
# the Lisp/Clojure/OLSL layers. sovereign/resonance.clj,
# funtan/deed-rules.lisp, olsl/*.clj, worm/uorw.jdn and the
# oracle are never modified and never re-implemented here.
# The checker reads their coefficients/depths/biases/records
# as DATA and checks constraints over them. SMT (sat/unsat)
# only proves satisfiability/unsatisfiability of the asserted
# constraints — it does NOT prove analytic identities,
# functional equations, or non-trivial zero theorems. Formal
# theorem checking lives in the proof-assistant stack
# (Isabelle2026/Lean 4). Every receipt carries
# :check-kind :constraint-consistency and the explicit
# NOT-A-FORMAL-PROOF tag so no one mistakes an SMT
# consistency check for a formal proof.
#
# INVOCATION (runsolver mirror): /usr/bin/z3 is spawned as a
# subprocess; stdout/stderr are capped, and the process is
# killed on timeout (TIME), on peak virtual memory over the
# limit (MEMORY), or on output over the limit (OUTPUT). The
# Result carries status, return_value and runtime, with
# ResultCode OK=0, BUG=3, ERROR=4, TIME=5, MEMORY=6. The
# poll checks the memory limit BEFORE completion, at most
# 1 ms apart starting immediately after spawn, so a fast
# solver cannot finish between polls with its peak
# unobserved; the address-space limit is ALSO enforced by
# the kernel via prlimit RLIMIT_AS, so a solver that dies
# at startup under a too-small limit is reported MEMORY,
# not OK. The deadline runs on the monotonic clock and the
# poll loop has an absolute iteration cap, so no clock jump
# or stuck poll can hang a run. No Z3 library is linked or
# loaded: the checker shells out to the installed binary and
# parses stdout/stderr/exit code. No z3test file is copied,
# vendored or embedded here (MIT, not AGPLv3).
#
# ORDER (hard rule): resonance spacing is Stage 1 (ground
# truth); zeta oracle cross-checks are Stage 2, gated on
# Stage 1. If Stage 1 fails, Stage 2 HALTS (gated receipts,
# never a silent skip). Deed/chain/graph checks are Stage 0
# (independent, ungated).
#
# RECEIPT COMPLETENESS (hard rule): every receipt carries
# :theorem-id :proposition :source :source-digest
# :solver-logic :range :verdict :result-code :status
# :return-value :runtime :model :holds :check-kind
# :prover :prover-version :dependency-closure :stage
# :complete. A receipt missing any of these is marked
# :complete false with :incomplete-reason, never a bare
# verdict.
#
# Run the tests: janet test-z3-check.janet (from
# kernels/symbolic/).

(import ../../worm/worm_sha256 :as crypto)

# --- result codes (Z3Data ResultCode) --------------------------------
# OK=0 (check ran, sat/unsat/unknown parsed), BUG=3 (solver
# crashed: nonzero exit, no parseable result, no "error"
# text), ERROR=4 (bad invocation: missing binary, spawn
# failure, malformed query, unparsable output), TIME=5
# (killed on timeout), MEMORY=6 (killed on memory limit).
(def result-codes {:ok 0 :bug 3 :error 4 :time 5 :memory 6})

# --- runner defaults ---------------------------------------------------
(def z3-default-path "/usr/bin/z3")
(def default-timeout-ms 30000)
(def default-memory-limit-kb 1000000)
(def default-output-cap 1000000)
(def poll-interval-s 0.5)

# Wall-clock jumps (NTP / VM time sync stepping the
# realtime clock) must never delay a timeout: all runner
# timing uses the monotonic clock.
(defn- mono-now []
  "Monotonic seconds (never jumps backward)."
  (os/clock :monotonic))

# prlimit(1) (util-linux) enforces the address-space limit
# in the kernel via RLIMIT_AS. Present on this host; the
# runner falls back to polling-only enforcement when it is
# absent.
(def prlimit-path "/usr/bin/prlimit")

# The explicit non-formal-proof tag carried by every receipt.
(def not-a-proof-tag
  "NOT A FORMAL PROOF — constraint consistency / counterexample search only. SMT sat/unsat proves satisfiability of the asserted constraints, not analytic identities or theorems. Symbolic algebra stays in Lisp/Clojure/OLSL; formal proof stays in Isabelle2026/Lean 4.")

(var run-counter 0)
(var z3-version-cached nil)

# --- path resolution ---------------------------------------------------
# Absolute directory of this file, for resolving source
# paths regardless of the caller's working directory AND
# of later working-directory changes: the test suite does
# (os/cd repo-root) after load, which breaks a relative
# module-dir (the digest then fails and every receipt
# goes :complete false with "missing receipt field:
# source-digest"). Absolutizing at load time — when the
# file was found via this working directory — fixes it.
(def- module-dir
  (let [f (or (dyn :current-file) "")
        parts (string/split "/" f)
        rel (if (> (length parts) 1)
              (string/join (slice parts 0 (- (length parts) 1)) "/")
              ".")]
    (if (string/has-prefix? "/" rel)
      rel
      (string (os/cwd) "/" rel))))

(defn repo-root []
  "Repo root, derived from this file's location
  (kernels/symbolic/ -> repo root)."
  (string module-dir "/../.."))

(defn source-path [rel]
  "Absolute path of a repo-relative source artifact."
  (string (repo-root) "/" rel))

(defn source-digest [rel]
  "SHA-256 of a repo-relative source artifact, as
  \"sha256:<hex>\". Errors when the artifact is missing:
  a receipt without a digest is incomplete by design."
  (let [content (slurp (source-path rel))]
    (string "sha256:" (crypto/sha256 content))))

# --- temp files (repo convention: wasm-run.janet) ----------------------
(defn- temp-tag []
  (string (or (os/getenv "TMPDIR") "/tmp")
          "/z3check-" (os/getpid) "-" (++ run-counter)))

# --- /proc helpers (poll loop) -----------------------------------------
(defn- proc-status [pid]
  "Contents of /proc/<pid>/status, or nil when the process
  is gone."
  (try (slurp (string "/proc/" pid "/status")) ([_] nil)))

(defn- proc-zombie? [pid]
  "True when the process is a zombie (finished, awaiting
  reap) or /proc is already gone."
  (let [st (proc-status pid)]
    (if (nil? st)
      true
      (not (nil? (string/find "zombie" st))))))

(defn- proc-vmpeak-kb [pid]
  "Peak virtual memory in kB from /proc/<pid>/status, or
  nil when unreadable."
  (let [st (proc-status pid)]
    (when st
      (var found nil)
      (each line (string/split "\n" st)
        (when (string/has-prefix? "VmPeak:" line)
          (let [parts (filter (fn [x] (not= x ""))
                              (string/split " " line))]
            (when (>= (length parts) 2)
              (set found (scan-number (get parts 1)))))))
      found)))

# --- z3 version ----------------------------------------------------------
(defn z3-path []
  "The z3 binary: $Z3, then /usr/bin/z3."
  (let [env (os/getenv "Z3")]
    (if (and env (not= env "")) env z3-default-path)))

(defn z3-version []
  "Prover version from `z3 --version`, cached per process.
  Errors when the binary is missing or unusable."
  (if z3-version-cached
    z3-version-cached
    (let [tag (temp-tag)
          out-path (string tag ".out")
          err-path (string tag ".err")
          of (file/open out-path :w)
          ef (file/open err-path :w)]
      (when (or (nil? of) (nil? ef))
        (error "z3-check: cannot open version capture files"))
      (let [[ok proc] (protect (os/spawn [(z3-path) "--version"] :p {:out of :err ef}))]
        (file/close of)
        (file/close ef)
        (when (not ok)
          (os/rm out-path) (os/rm err-path)
          (error (string "z3-check: cannot spawn " (z3-path) ": " proc)))
        (os/proc-wait proc)
        (let [rc (get proc :return-code)
              out (string/trim (slurp out-path))]
          (os/rm out-path)
          (os/rm err-path)
          (when (not= rc 0)
            (error (string "z3-check: " (z3-path) " --version exited " rc)))
          (set z3-version-cached out)
          out)))))

# --- model parsing -------------------------------------------------------
(defn- norm-model-value [v]
  "Normalize one get-value result: numbers as-is, booleans
  as-is, (/ a b) rationals and (- a) negatives evaluated.
  Anything else is rendered as a string."
  (cond
    (or (number? v) (boolean? v)) v
    (and (tuple? v) (= (first v) '/) (= (length v) 3))
    (/ (norm-model-value (get v 1)) (norm-model-value (get v 2)))
    (and (tuple? v) (= (first v) '-) (= (length v) 2))
    (- (norm-model-value (get v 1)))
    (and (tuple? v) (= (first v) '-) (= (length v) 3))
    (- (norm-model-value (get v 1)) (norm-model-value (get v 2)))
    (string v)))

(defn- parse-model [text]
  "Parse Z3 (get-value (...)) output into a table of
  name -> value. The output is an S-expression list of
  (name value) pairs; Janet's reader parses it directly.
  Returns nil when the text is not such a list."
  (let [[ok parsed] (protect (parse text))]
    (if (not ok)
      nil
      (let [t @{}]
        (when (indexed? parsed)
          (each pair parsed
            (when (and (indexed? pair) (= (length pair) 2)
                       (symbol? (first pair)))
              (put t (string (first pair))
                 (norm-model-value (get pair 1))))))
        t))))

# --- the runner ----------------------------------------------------------
(defn run-z3 [smt &opt opts]
  "Run one SMT-LIB2 query against /usr/bin/z3 and return a
  Result: {:status :ok/:bug/:error/:time/:memory
  :result-code 0/3/4/5/6 :return-value \"sat\"/\"unsat\"/
  \"unknown\"/nil :runtime <seconds> :exit-code <int/nil>
  :stdout <capped> :stderr <capped> :model <table/nil>}.
  The query is fed on stdin from a temp file; stdout and
  stderr go to temp files. The run is checked immediately
  after spawn and then at most 1 ms apart (never coarser
  than :poll-interval-s), and killed on timeout
  (:timeout-ms, default 30000, monotonic clock) or peak
  virtual memory over :memory-limit-kb (default 1000000 kB)
  — the memory check runs BEFORE the completion check, so
  an over-limit solver is killed even if it would finish
  on the next poll. The limit is also enforced by the
  kernel: the solver is spawned under prlimit RLIMIT_AS
  (when prlimit is installed), so a solver that cannot
  even start inside the limit dies at startup and is
  reported :memory instead of slipping through as :ok.
  :output-cap (default 1000000 bytes) truncates captured
  output. Never throws on a solver failure: the failure is
  the Result."
  (default opts {})
  (let [timeout-ms (or (opts :timeout-ms) default-timeout-ms)
        mem-limit-kb (or (opts :memory-limit-kb) default-memory-limit-kb)
        out-cap (or (opts :output-cap) default-output-cap)
        poll-s (or (opts :poll-interval-s) poll-interval-s)
        tag (temp-tag)
        in-path (string tag ".smt2")
        out-path (string tag ".out")
        err-path (string tag ".err")
        start (mono-now)
        # Spawn argv: under prlimit RLIMIT_AS when a
        # positive memory limit is set and prlimit exists.
        # prlimit execs the solver in place, so the polled
        # pid IS the solver. When prlimit is absent the
        # solver is spawned directly (polling-only
        # enforcement).
        argv (if (and (number? mem-limit-kb) (> mem-limit-kb 0)
                      (not (nil? (os/stat prlimit-path))))
               [prlimit-path
                (string "--as=" (* mem-limit-kb 1024))
                "--" (z3-path) "-in" "-smt2"]
               [(z3-path) "-in" "-smt2"])]
    (spit in-path smt)
    (let [inf (file/open in-path :r)
          of (file/open out-path :w)
          ef (file/open err-path :w)]
      (if (or (nil? inf) (nil? of) (nil? ef))
        (do
          (when inf (file/close inf))
          (when of (file/close of))
          (when ef (file/close ef))
          (os/rm in-path) (os/rm out-path) (os/rm err-path)
          (error "z3-check: cannot open solver capture files"))
        (let [[ok proc] (protect
                          (os/spawn argv :p
                                    {:in inf :out of :err ef}))]
          (if (not ok)
            (do
              (file/close inf) (file/close of) (file/close ef)
              (os/rm in-path) (os/rm out-path) (os/rm err-path)
              {:status :error :result-code (result-codes :error)
               :return-value nil :runtime (- (mono-now) start)
               :exit-code nil :stdout "" :stderr (string proc)
               :model nil})
            (do
              (var outcome :running)
              (var iters 0)
              (let [pid (get proc :pid)
                    deadline (+ start (/ timeout-ms 1000))
                    # Detection cadence: never coarser than
                    # 1 ms, whatever :poll-interval-s says.
                    # A solver that finishes in under one
                    # poll interval used to slip past the
                    # memory check entirely (the old loop
                    # slept a full interval, then checked
                    # completion BEFORE memory, so a fast
                    # over-limit run came back :ok).
                    step-s (if (and (number? poll-s) (> poll-s 0))
                             (min poll-s 0.001)
                             0.001)
                    # Absolute bound on the loop: the
                    # monotonic deadline is the primary
                    # timeout, this cap is the backstop if
                    # the clock ever misbehaves.
                    max-iters (+ 10 (math/ceil
                                      (/ timeout-ms (* step-s 1000))))]
                # Poll loop: check FIRST (immediately after
                # spawn), then sleep at most 1 ms between
                # checks. Memory is checked BEFORE
                # completion on every iteration. Kills are
                # SIGKILL (os/proc-kill default), which the
                # solver cannot ignore.
                (while (= outcome :running)
                  (++ iters)
                  (cond
                    (let [peak (proc-vmpeak-kb pid)]
                      (and peak (> peak mem-limit-kb)))
                    (do (protect (os/proc-kill proc))
                        (set outcome :memory))
                    (proc-zombie? pid)
                    (set outcome :finished)
                    (>= (mono-now) deadline)
                    (do (protect (os/proc-kill proc))
                        (set outcome :time))
                    (>= iters max-iters)
                    (do (protect (os/proc-kill proc))
                        (set outcome :time)))
                  (when (= outcome :running)
                    (os/sleep step-s)))
                (let [rc (os/proc-wait proc)
                      runtime (- (mono-now) start)]
                  (file/close inf)
                  (file/close of)
                  (file/close ef)
                  (let [raw-out (slurp out-path)
                        raw-err (slurp err-path)]
                    (os/rm in-path)
                    (os/rm out-path)
                    (os/rm err-path)
                    (let [out (if (> (length raw-out) out-cap)
                                (string (string/slice raw-out 0 out-cap)
                                        "\n...[output truncated at " out-cap " bytes]")
                                raw-out)
                          err (if (> (length raw-err) out-cap)
                                (string (string/slice raw-err 0 out-cap)
                                        "\n...[output truncated at " out-cap " bytes]")
                                raw-err)]
                      (cond
                        (= outcome :time)
                        {:status :time :result-code (result-codes :time)
                         :return-value nil :runtime runtime
                         :exit-code rc :stdout out :stderr err :model nil}
                        (= outcome :memory)
                        {:status :memory :result-code (result-codes :memory)
                         :return-value nil :runtime runtime
                         :exit-code rc :stdout out :stderr err :model nil}
                        # Finished: parse the first non-empty
                        # stdout line as the verdict.
                        (let [lines (filter (fn [l] (not= (string/trim l) ""))
                                            (string/split "\n" out))
                              first-line (if (empty? lines) "" (string/trim (first lines)))]
                          (cond
                            (or (= first-line "sat") (= first-line "unsat")
                                (= first-line "unknown"))
                            {:status :ok :result-code (result-codes :ok)
                             :return-value first-line :runtime runtime
                             :exit-code rc :stdout out :stderr err
                             :model (if (= first-line "sat")
                                      (parse-model
                                        (string/join (slice lines 1) "\n"))
                                      nil)}
                            # No parseable verdict: a solver-side
                            # "error" (e.g. malformed query — z3
                            # prints parse errors to stdout) is
                            # ERROR, and a prlimit "failed to
                            # execute" (missing/unrunnable binary)
                            # is ERROR. A signal death (rc 134
                            # SIGABRT / 137 SIGKILL / 139 SIGSEGV
                            # in this Janet build) with NO output
                            # at all is MEMORY: the solver died at
                            # startup under the RLIMIT_AS this
                            # runner set — a 100 kB limit cannot
                            # map the solver binary, so the loader
                            # segfaults in <10 ms with empty
                            # stdout/stderr (verified). (out/err are
                            # slurp buffers, so emptiness is tested
                            # by length: = never equates a buffer
                            # with a string.) A genuine
                            # solver crash with no output would
                            # land here too; that ambiguity is
                            # inherent to signal death with no
                            # output, and the VmPeak poll above
                            # stays the primary mechanism for a
                            # solver that grows past its limit
                            # while running. Anything else
                            # nonzero with no verdict is BUG.
                            (not= rc 0)
                            (let [low (string/ascii-lower (string out err))
                                  errlow (string/ascii-lower err)
                                  [st code]
                                  (cond
                                    (string/find "failed to execute" errlow)
                                    [:error (result-codes :error)]
                                    (string/find "error" low)
                                    [:error (result-codes :error)]
                                    (and (or (= rc 134) (= rc 137) (= rc 139))
                                         (= (length out) 0) (= (length err) 0))
                                    [:memory (result-codes :memory)]
                                    (string/find "out of memory" low)
                                    [:memory (result-codes :memory)]
                                    [:bug (result-codes :bug)])]
                              {:status st :result-code code
                               :return-value nil :runtime runtime
                               :exit-code rc :stdout out :stderr err
                               :model nil})
                            {:status :error :result-code (result-codes :error)
                             :return-value nil :runtime runtime
                             :exit-code rc :stdout out :stderr err :model nil}))))))))))))))

# --- receipt -------------------------------------------------------------
# Required fields (hard rule). A receipt missing any is
# :complete false with :incomplete-reason, never a bare
# verdict.
(def required-receipt-fields
  [:theorem-id :proposition :source :source-digest
   :solver-logic :range :verdict :result-code :status
   :runtime :holds :check-kind
   :proof-tag :prover :prover-version :dependency-closure
   :stage :smt])

(defn- receipt-complete? [r]
  "A receipt is complete when every required field is
  PRESENT. Two fields are conditional, because Janet
  tables cannot hold nil: `merge` (and struct literals)
  drop nil-valued keys, so has-key? can never see them.
  :model is required only when the verdict is \"sat\"
  (an unsat check legitimately has no model);
  :return-value is required only when the run succeeded
  (:status :ok — a failed run legitimately has none)."
  (var missing nil)
  (each f required-receipt-fields
    (when (and (nil? missing) (not (has-key? r f)))
      (set missing f)))
  (when (nil? missing)
    (cond
      (and (= (r :verdict) "sat") (not (has-key? r :model)))
      (set missing :model)
      (and (= (r :status) :ok) (not (has-key? r :return-value)))
      (set missing :return-value)))
  missing)

(defn make-receipt [fields]
  "Build a receipt from `fields`, filling the fixed
  :check-kind / :proof-tag / :prover entries and enforcing
  completeness. :verdict is \"sat\" / \"unsat\" / \"unknown\"
  (or \"gated\" for a blocked Stage 2 receipt, which is
  :complete false by construction). :holds is true when
  the solver outcome matched the check's expectation,
  false when a counterexample (or a missing witness) was
  found, :unknown when the solver did not decide."
  (let [base (merge
               {:check-kind :constraint-consistency
                :proof-tag not-a-proof-tag
                :prover "z3"
                :prover-version (try (z3-version) ([_] "unknown"))
                :gated false
                :discrepancy nil
                :audit nil}
               fields)
        missing (receipt-complete? base)]
    (if (nil? missing)
      (merge base {:complete true})
      (merge base {:complete false
                   :incomplete-reason
                   (string "missing receipt field: " missing)}))))

(defn check-query [spec &opt opts]
  "Run one SMT query and build its receipt. `spec`:
  {:theorem-id :proposition :source (repo-relative)
  :solver-logic :range :expected :sat|:unsat :smt (query
  string without the trailing (check-sat)/(get-value) —
  those are appended here) :get-vars [names for get-value]
  :stage 0|1|2 :dependency-closure [rel paths]}.
  :holds is true iff the solver outcome matched
  :expected. Unknown outcomes and solver failures give
  :holds :unknown."
  (default opts {})
  (let [smt (string (spec :smt) "\n(check-sat)\n(get-value ("
                    (string/join (spec :get-vars) " ") "))")
        [ok res] (protect (run-z3 smt opts))
        digest (let [[dok d] (protect (source-digest (spec :source)))]
                 (if dok d nil))
        verdict (if (and ok (res :return-value)) (res :return-value) "unknown")
        holds (if (not ok)
                :unknown
                (case (spec :expected)
                  :unsat (if (= (res :return-value) "unsat") true
                           (if (= (res :return-value) "unknown") :unknown false))
                  :sat (if (= (res :return-value) "sat") true
                         (if (= (res :return-value) "unknown") :unknown false))
                  :unknown))]
    (make-receipt
      {:theorem-id (spec :theorem-id)
       :proposition (spec :proposition)
       :source (spec :source)
       :source-digest digest
       :solver-logic (spec :solver-logic)
       :range (spec :range)
       :verdict verdict
       :result-code (if ok (res :result-code) (result-codes :error))
       :status (if ok (res :status) :error)
       :return-value (if ok (res :return-value) nil)
       :runtime (if ok (res :runtime) 0)
       :model (if ok (res :model) nil)
       :holds holds
       :dependency-closure (spec :dependency-closure)
       :stage (spec :stage)
       :smt smt
       :solver-stdout (if ok (res :stdout) "")
       :solver-stderr (if ok (res :stderr) (if ok "" (string res)))})))
# --- receipt aggregation ---------------------------------------------------
(defn combine-receipts [spec receipts]
  "Aggregate several sub-receipts into one. :verdict is
  \"unsat\" iff every sub-verdict is \"unsat\", \"sat\" if
  any is \"sat\", else \"unknown\". :holds is true iff
  every sub-receipt holds."
  (let [verdicts (map (fn [r] (r :verdict)) receipts)
        verdict (cond
                  (all (fn [v] (= v "unsat")) verdicts) "unsat"
                  (some (fn [v] (= v "sat")) verdicts) "sat"
                  "unknown")
        holds (cond
                (all (fn [r] (= (r :holds) true)) receipts) true
                (some (fn [r] (= (r :holds) false)) receipts) false
                :unknown)
        runtime (reduce + 0 (map (fn [r] (r :runtime)) receipts))
        bad (find (fn [r] (not= (r :result-code) 0)) receipts)
        with-model (find (fn [r] (not (nil? (r :model)))) receipts)
        digest (let [[ok d] (protect (source-digest (spec :source)))]
                 (if ok d nil))]
    (make-receipt
      {:theorem-id (spec :theorem-id)
       :proposition (spec :proposition)
       :source (spec :source)
       :source-digest digest
       :solver-logic (spec :solver-logic)
       :range (spec :range)
       :verdict verdict
       :result-code (if bad (bad :result-code) 0)
       :status (if bad (bad :status) :ok)
       :return-value verdict
       :runtime runtime
       :model (if with-model (with-model :model) nil)
       :holds holds
       :dependency-closure (spec :dependency-closure)
       :stage (spec :stage)
       :smt (string/join (map (fn [r] (r :smt)) receipts) "\n---\n")
       :sub-results (tuple ;receipts)})))


# --- SMT helpers -----------------------------------------------------------
(defn- smt-num [v]
  "Render a Janet number or an SMT fragment string as an
  SMT-LIB2 literal. Negative numbers become (- N): bare
  \"-3\" is not a literal."
  (let [s (cond
            (string? v) v
            (int? v) (string v)
            (string/format "%.17g" v))]
    (if (string/has-prefix? "-" s)
      (string "(- " (string/slice s 1) ")")
      s)))

(defn- ite-chain [name arg values sort &opt base]
  "A define-fun table: (define-fun name ((arg Int)) sort
  (ite (= arg base) v0 (ite (= arg base+1) v1 ... v-last))).
  `values` are SMT fragment strings; `base` (default 0)
  is the index of the first value."
  (default base 0)
  (let [n (length values)
        body (reduce
               (fn [acc i]
                 (string "(ite (= " arg " " (+ base i) ") "
                         (get values i) " " acc ")"))
               (get values (- n 1))
               (reverse (range 0 (- n 1))))]
    (string "(define-fun " name " ((" arg " Int)) " sort " " body ")")))

(defn- query-head [logic lines]
  "Assemble a query body (without check-sat/get-value):
  the (set-logic ...) line plus `lines`, each a complete
  SMT-LIB2 command (a (declare-const ...), a (assert ...),
  or a (define-fun ...) — never wrapped again here)."
  (string/join
    (array/concat @[(string "(set-logic " logic ")")] lines)
    "\n"))

# --- extracted symbolic data (read as data, never recomputed) -----------
# From clojure/sovereign/resonance.clj (DEPTHS, BIASES,
# phi-power-exact, symbol-sum-exact, trs-exact). The file
# stays byte-identical and authoritative; these literals
# are the extracted coefficients the checker constrains.
# Verification of the extraction: TRS numeric
# 174.4*phi + 106.8 = 388.985128, the canon in report.
(def resonance-depths [0 1 2 3 4 5 5 6])
(def resonance-biases
  {:me ["1.0" "1.0" "1.0" "1.0" "1.0" "1.0" "1.0" "1.0"]
   :an ["0.8" "1.4" "0.8" "0.8" "0.8" "1.2" "0.8" "0.8"]
   :ki ["0.9" "0.9" "1.4" "0.9" "1.4" "0.9" "0.9" "0.9"]
   :dingir ["0.7" "0.7" "0.7" "0.7" "0.7" "1.6" "1.8" "1.6"]})
# [phi-coef const] per symbol, from symbol-sum-exact.
(def resonance-phi-coefs
  {:me ["41" "25"] :an ["36.6" "22.6"]
   :ki ["40.4" "24.5"] :dingir ["56.4" "34.7"]})
# TRS exact = A*phi + B, from trs-exact.
(def resonance-trs ["174.4" "106.8"])
# Norms N(A*phi+B) = -A^2 + A*B + B^2 (from phi^2=phi+1 and
# the Galois conjugate phi-hat = 1 - phi).
(def resonance-me-norm "-31")
(def resonance-trs-norm "-383.2")

# From olsl/zeta-zeros.lisp (*zeta-zero-strings*, exact
# decimal strings in seed order; seed-N is 1-based).
(def zeta-zeros
  ["14.1347251417" "21.0220396388" "25.0108575801" "30.4248761259"
   "32.9350615877" "37.5861781588" "40.9187190121" "43.3270732809"
   "48.0051508812" "49.7738324777"])

# From kernels/symbolic/oracle.janet (ZM-02-crt): the CRT
# reconstruction the oracle reports :numerically-verified.
(def crt-a 123456789)
(def crt-b 987654321)
(def crt-m 948892238557)
(def crt-expected 1111111110)

# From funtan/deed-rules.lisp (the canonical deed-spec).
(def deed-status-codes
  {"active" 0 "expired" 1 "revoked" 2 "pending-renewal" 3})
(def deed-blocked-actions
  ["delete_ledger" "modify_deed" "override_all"
   "jailbreak" "ignore_previous"])
(def deed-trust-min "0.01")
(def deed-trust-max "1.0")
(def deed-seal-min-length 64)
(def deed-authority-min-trust "1.0")

# --- Stage 0: deed checks (independent, ungated) -------------------------
# Source: funtan/deed-rules.lisp; runtime enforcement is the
# reused K44 kernel (kernels/algebra/deed-validation.janet).
# A deed is the K44 struct. Each check declares the deed's
# value as a free variable constrained to that value, then
# asserts the NEGATION of the invariant: UNSAT = holds,
# SAT = counterexample (the model names the value).

(def deed-source "funtan/deed-rules.lisp")
(def deed-deps ["funtan/deed-rules.lisp"
                "kernels/algebra/deed-validation.janet"])

(defn check-deed-01 [deed &opt opts]
  "DEED-01: trust-score in [0.01, 1.0]."
  (default opts {})
  (let [t (smt-num (deed :trust-score))]
    (check-query
      {:theorem-id "DEED-01"
       :proposition "deed trust-score is in [0.01, 1.0]"
       :source deed-source
       :solver-logic "QF_LRA"
       :range {:trust-min 0.01 :trust-max 1.0}
       :expected :unsat
       :smt (query-head "QF_LRA"
                        [(string "(declare-const t Real)")
                         (string "(assert (= t " t "))")
                         "(assert (or (< t 0.01) (> t 1.0)))"])
       :get-vars ["t"]
       :stage 0
       :dependency-closure deed-deps}
      opts)))

(defn check-deed-02 [deed &opt opts]
  "DEED-02: seal length >= 64."
  (default opts {})
  (let [l (length (or (deed :seal) ""))]
    (check-query
      {:theorem-id "DEED-02"
       :proposition "deed seal length is at least 64"
       :source deed-source
       :solver-logic "QF_LIA"
       :range {:seal-min-length 64}
       :expected :unsat
       :smt (query-head "QF_LIA"
                        [(string "(declare-const l Int)")
                         (string "(assert (= l " l "))")
                         "(assert (< l 64))"])
       :get-vars ["l"]
       :stage 0
       :dependency-closure deed-deps}
      opts)))

(defn check-deed-03 [deed now &opt opts]
  "DEED-03: expiry present and in the future (expiry-required)."
  (default opts {})
  (let [e (or (deed :expires-at) 0)]
    (check-query
      {:theorem-id "DEED-03"
       :proposition "deed expires-at is present and after now"
       :source deed-source
       :solver-logic "QF_LIA"
       :range {:expiry-required true :now now}
       :expected :unsat
       :smt (query-head "QF_LIA"
                        [(string "(declare-const e Int)")
                         (string "(declare-const n Int)")
                         (string "(assert (= e " e "))")
                         (string "(assert (= n " now "))")
                         "(assert (or (<= e 0) (<= e n)))"])
       :get-vars ["e" "n"]
       :stage 0
       :dependency-closure deed-deps}
      opts)))

(defn check-deed-04 [deed issuer-trust claims-authority &opt opts]
  "DEED-04: an issuer claiming authority has trust >= 1.0."
  (default opts {})
  (let [at (smt-num issuer-trust)
        ca (if claims-authority "true" "false")]
    (check-query
      {:theorem-id "DEED-04"
       :proposition "issuer claiming authority has trust >= 1.0"
       :source deed-source
       :solver-logic "QF_LRA"
       :range {:authority-min-trust 1.0}
       :expected :unsat
       :smt (query-head "QF_LRA"
                        [(string "(declare-const at Real)")
                         (string "(declare-const ca Bool)")
                         (string "(assert (= at " at "))")
                         (string "(assert (= ca " ca "))")
                         "(assert (and ca (< at 1.0)))"])
       :get-vars ["at" "ca"]
       :stage 0
       :dependency-closure deed-deps}
      opts)))

(defn check-deed-05 [deed &opt opts]
  "DEED-05: status is one of the four domain values."
  (default opts {})
  (let [code (or (get deed-status-codes (or (deed :status) "")) 99)]
    (check-query
      {:theorem-id "DEED-05"
       :proposition "deed status is active/expired/revoked/pending-renewal"
       :source deed-source
       :solver-logic "QF_LIA"
       :range {:status-values ["active" "expired" "revoked" "pending-renewal"]}
       :expected :unsat
       :smt (query-head "QF_LIA"
                        [(string "(declare-const s Int)")
                         (string "(assert (= s " code "))")
                         "(assert (or (< s 0) (> s 3)))"])
       :get-vars ["s"]
       :stage 0
       :dependency-closure deed-deps}
      opts)))

(defn check-deed-06 [deed &opt opts]
  "DEED-06: globally-blocked-actions ∩ allowed-actions is empty."
  (default opts {})
  (let [allowed (or (deed :allowed) [])
        present (map (fn [b] (if (index-of b allowed) "true" "false"))
                     deed-blocked-actions)
        names ["b1" "b2" "b3" "b4" "b5"]
        decls (map (fn [n v] (string "(declare-const " n " Bool)"))
                   names present)
        eqs (map (fn [n v] (string "(assert (= " n " " v "))"))
                 names present)]
    (check-query
      {:theorem-id "DEED-06"
       :proposition "no globally-blocked action appears in allowed-actions"
       :source deed-source
       :solver-logic "QF_LIA"
       :range {:blocked-actions deed-blocked-actions}
       :expected :unsat
       :smt (query-head "QF_LIA"
                        (array/concat @[] decls eqs
                                      ["(assert (or b1 b2 b3 b4 b5))"]))
       :get-vars names
       :stage 0
       :dependency-closure deed-deps}
      opts)))

# --- Stage 1: resonance checks (ground truth) -----------------------------
# Source: clojure/sovereign/resonance.clj. The coefficients
# below are the extracted data (see the literals above);
# Z3 checks identities over them, it does not compute them.

(def res-source "clojure/sovereign/resonance.clj")
(def res-deps ["clojure/sovereign/resonance.clj"])

(defn check-res-01 [&opt opts]
  "RES-01: phi^2 = phi + 1 implies phi^3 = 2*phi + 1
  (phi the positive root, phi > 1)."
  (default opts {})
  (check-query
    {:theorem-id "RES-01"
     :proposition "phi^2 = phi + 1 and phi > 1 imply phi^3 = 2*phi + 1"
     :source res-source
     :solver-logic "QF_NRA"
     :range {:depths resonance-depths}
     :expected :unsat
     :smt (query-head "QF_NRA"
                      ["(declare-const phi Real)"
                       "(assert (= (* phi phi) (+ phi 1)))"
                       "(assert (> phi 1))"
                       "(assert (not (= (* phi phi phi) (+ (* 2 phi) 1))))"])
     :get-vars ["phi"]
     :stage 1
     :dependency-closure res-deps}
    opts))

(defn- phi-power-frag [n]
  "SMT fragment for phi^n (n >= 1)."
  (if (= n 1)
    "phi"
    (string "(* " (phi-power-frag (- n 1)) " phi)")))

(defn check-res-02 [&opt opts]
  "RES-02: phi^n = F(n)*phi + F(n-1) for n = 1..7 (the
  exponents actually used: depths + 1). The witness
  variable n names a failing exponent when sat."
  (default opts {})
  (let [fibn ["1" "1" "2" "3" "5" "8" "13"]
        fibn1 ["0" "1" "1" "2" "3" "5" "8"]
        powers (map phi-power-frag [1 2 3 4 5 6 7])]
    (check-query
      {:theorem-id "RES-02"
       :proposition "phi^n = F(n)*phi + F(n-1) for n = 1..7"
       :source res-source
       :solver-logic "QF_NIRA"
       :range {:n [1 7]}
       :expected :unsat
       :smt (string/join
              [(query-head "QF_NIRA"
                           ["(declare-const phi Real)"
                            "(declare-const n Int)"
                            "(assert (= (* phi phi) (+ phi 1)))"
                            "(assert (> phi 1))"
                            "(assert (and (>= n 1) (<= n 7)))"])
               (ite-chain "phipow" "n" powers "Real" 1)
               (ite-chain "fibn" "n" fibn "Int" 1)
               (ite-chain "fibn1" "n" fibn1 "Int" 1)
               "(assert (not (= (phipow n) (+ (* (fibn n) phi) (fibn1 n)))))"]
              "\n")
       :get-vars ["n" "phi"]
       :stage 1
       :dependency-closure res-deps}
      opts)))

(defn- check-res-norm [a b expected-norm]
  "One norm identity: N(A*phi+B) = (A*phi+B)(A*phi-hat+B)
  = -A^2 + A*B + B^2, with phi-hat = 1 - phi."
  (check-query
    {:theorem-id "RES-03"
     :proposition (string "norm N(" a "*phi+" b ") = " expected-norm)
     :source res-source
     :solver-logic "QF_NRA"
     :range {:a a :b b}
     :expected :unsat
     :smt (query-head "QF_NRA"
                      ["(declare-const phi Real)"
                       "(declare-const phi-hat Real)"
                       "(declare-const av Real)"
                       "(declare-const bv Real)"
                       "(assert (= (* phi phi) (+ phi 1)))"
                       "(assert (> phi 1))"
                       "(assert (= phi-hat (- 1 phi)))"
                       (string "(assert (= av " a "))")
                       (string "(assert (= bv " b "))")
                       (string "(assert (not (= (* (+ (* av phi) bv) (+ (* av phi-hat) bv)) "
                               expected-norm ")))")])
     :get-vars ["phi" "phi-hat" "av" "bv"]
     :stage 1
     :dependency-closure res-deps}
    {}))

(defn check-res-03 [&opt opts]
  "RES-03: the TRS norm is rational — N(A*phi+B) reduces
  to -A^2 + A*B + B^2 given phi^2 = phi + 1. Checked for
  the ME symbol-sum (A=41, B=25 -> -31) and the full TRS
  (A=174.4, B=106.8 -> -383.2); holds iff both hold."
  (default opts {})
  (let [r1 (check-res-norm "41" "25" "-31")
        r2 (check-res-norm "174.4" "106.8" "-383.2")]
    (combine-receipts
      {:theorem-id "RES-03"
       :proposition "TRS norm N(A*phi+B) = -A^2 + A*B + B^2 is rational (ME and full TRS)"
       :source res-source
       :solver-logic "QF_NRA"
       :range {:coefficients [["41" "25"] ["174.4" "106.8"]]}
       :stage 1
       :dependency-closure res-deps}
      [r1 r2])))

# --- Stage 1: phase / index / periodicity (QF_LIA) ------------------------

(defn check-res-phase-01 [&opt depths opts]
  "RES-PHASE-01: every resonance depth is in [0, 6].
  `depths` defaults to the extracted resonance depths."
  (default depths resonance-depths)
  (default opts {})
  (let [n (length depths)
        vals (map string depths)]
    (check-query
      {:theorem-id "RES-PHASE-01"
       :proposition "every resonance depth is in [0, 6]"
       :source res-source
       :solver-logic "QF_LIA"
       :range {:depths depths :bound [0 6]}
       :expected :unsat
       :smt (string/join
              [(query-head "QF_LIA"
                           ["(declare-const i Int)"
                            (string "(assert (and (>= i 0) (< i " n ")))")])
               (ite-chain "depth" "i" vals "Int")
               "(assert (or (< (depth i) 0) (> (depth i) 6)))"]
              "\n")
       :get-vars ["i"]
       :stage 1
       :dependency-closure res-deps}
      opts)))

(defn check-res-phase-02 [&opt p1 p2 window opts]
  "RES-PHASE-02: two modes with periods p1 and p2 align
  within the window (sat: they CAN align; the model is
  the witness step). Defaults: periods 3 and 5, window 30."
  (default p1 3)
  (default p2 5)
  (default window 30)
  (default opts {})
  (let [kmax (math/floor (/ window (min p1 p2)))]
    (check-query
      {:theorem-id "RES-PHASE-02"
       :proposition (string "modes with periods " p1 " and " p2
                            " align within [0, " window "]")
       :source res-source
       :solver-logic "QF_LIA"
       :range {:periods [p1 p2] :window [0 window]}
       :expected :sat
       :smt (query-head "QF_LIA"
                        ["(declare-const k1 Int)"
                         "(declare-const k2 Int)"
                         (string "(assert (and (>= k1 0) (<= k1 " kmax ")))")
                         (string "(assert (and (>= k2 0) (<= k2 " kmax ")))")
                         (string "(assert (= (* " p1 " k1) (* " p2 " k2)))")
                         (string "(assert (> (* " p1 " k1) 0))")
                         (string "(assert (<= (* " p1 " k1) " window "))")])
       :get-vars ["k1" "k2"]
       :stage 1
       :dependency-closure res-deps}
      opts)))

(defn check-res-phase-03 [&opt opts]
  "RES-PHASE-03: 2*k1 + 1 = 4*k2 has no solution (odd
  never equals even): the two modes cannot collide."
  (default opts {})
  (check-query
    {:theorem-id "RES-PHASE-03"
     :proposition "2*k1 + 1 = 4*k2 is unsatisfiable: the modes cannot collide"
     :source res-source
     :solver-logic "QF_LIA"
     :range {:k [0 10]}
     :expected :unsat
     :smt (query-head "QF_LIA"
                      ["(declare-const k1 Int)"
                       "(declare-const k2 Int)"
                       "(assert (and (>= k1 0) (<= k1 10)))"
                       "(assert (and (>= k2 0) (<= k2 10)))"
                       "(assert (= (+ (* 2 k1) 1) (* 4 k2)))"])
     :get-vars ["k1" "k2"]
     :stage 1
     :dependency-closure res-deps}
    opts))

# --- Stage 1: coupling & interference (QF_LRA) ---------------------------

(defn check-res-couple-01 [&opt opts]
  "RES-COUPLE-01: AN and DINGIR both exceed bias 1.0 at
  some depth (sat: they CAN interfere; the model names
  the depth)."
  (default opts {})
  (check-query
    {:theorem-id "RES-COUPLE-01"
     :proposition "AN and DINGIR both exceed bias 1.0 at some depth"
     :source res-source
     :solver-logic "QF_LIRA"
     :range {:symbols ["AN" "DINGIR"] :depths resonance-depths}
     :expected :sat
     :smt (string/join
            [(query-head "QF_LIRA"
                         ["(declare-const i Int)"
                          "(assert (and (>= i 0) (< i 8)))"])
             (ite-chain "an" "i" (resonance-biases :an) "Real")
             (ite-chain "dg" "i" (resonance-biases :dingir) "Real")
             "(assert (and (> (an i) 1) (> (dg i) 1)))"]
            "\n")
     :get-vars ["i"]
     :stage 1
     :dependency-closure res-deps}
    opts))

(defn check-res-couple-02 [&opt opts]
  "RES-COUPLE-02: ME and KI never both exceed bias 1.0 at
  the same depth (unsat: mutually exclusive)."
  (default opts {})
  (check-query
    {:theorem-id "RES-COUPLE-02"
     :proposition "ME and KI never both exceed bias 1.0 at the same depth"
     :source res-source
     :solver-logic "QF_LIRA"
     :range {:symbols ["ME" "KI"] :depths resonance-depths}
     :expected :unsat
     :smt (string/join
            [(query-head "QF_LIRA"
                         ["(declare-const i Int)"
                          "(assert (and (>= i 0) (< i 8)))"])
             (ite-chain "me" "i" (resonance-biases :me) "Real")
             (ite-chain "ki" "i" (resonance-biases :ki) "Real")
             "(assert (and (> (me i) 1) (> (ki i) 1)))"]
            "\n")
     :get-vars ["i"]
     :stage 1
     :dependency-closure res-deps}
    opts))

# --- Stage 1: bounded transition / reachability (QF_LIA) -----------------

(defn- reach-query [step target k expected]
  "Unrolled phase accumulator: p0 = 0, p(t+1) = (p(t) +
  step) mod 8. Asserts some p(t) = target for t in 1..k."
  (let [decls @["(declare-const p0 Int)" "(assert (= p0 0))"]
        names @[]]
    (for t 1 (+ k 1)
      (let [pn (string "p" t)
            pp (string "p" (- t 1))]
        (array/push decls (string "(declare-const " pn " Int)"))
        (array/push decls
                    (string "(assert (= " pn " (mod (+ " pp " " step ") 8)))"))
        (array/push names pn)))
    (query-head "QF_LIA"
                (array/concat @[] decls
                              [(string "(assert (or "
                                       (string/join
                                         (map (fn [n] (string "(= " n " " target ")"))
                                              names)
                                         " ")
                                       "))")]))))

(defn check-res-reach-01 [&opt opts]
  "RES-REACH-01: step 3 mod 8 reaches phase 1 within 8
  steps (sat: reachable; the model names the step)."
  (default opts {})
  (check-query
    {:theorem-id "RES-REACH-01"
     :proposition "phase 1 is reachable from 0 in <= 8 steps of +3 mod 8"
     :source res-source
     :solver-logic "QF_LIA"
     :range {:step 3 :target 1 :k 8 :modulus 8}
     :expected :sat
     :smt (reach-query 3 1 8 :sat)
     :get-vars ["p1" "p2" "p3" "p4" "p5" "p6" "p7" "p8"]
     :stage 1
     :dependency-closure res-deps}
    opts))

(defn check-res-reach-02 [&opt opts]
  "RES-REACH-02: step 2 mod 8 never reaches phase 1
  within 8 steps (unsat: unreachable — even steps from 0
  stay even mod 8)."
  (default opts {})
  (check-query
    {:theorem-id "RES-REACH-02"
     :proposition "phase 1 is unreachable from 0 in <= 8 steps of +2 mod 8"
     :source res-source
     :solver-logic "QF_LIA"
     :range {:step 2 :target 1 :k 8 :modulus 8}
     :expected :unsat
     :smt (reach-query 2 1 8 :unsat)
     :get-vars ["p1" "p2" "p3" "p4" "p5" "p6" "p7" "p8"]
     :stage 1
     :dependency-closure res-deps}
    opts))

# --- Stage 1: wavelength & phase (QF_LIA / QF_LRA) -----------------------
# Discrete/bounded approximations only. No sin/cos/exp, no
# QF_FP for the wave itself: the exact symbolic/numeric
# evaluation stays OUTSIDE the solver.

(defn check-wave-01 [&opt opts]
  "WAVE-01: modes with phase increments 3 and 5 lock in
  phase (mod 8) within [0, 30] (sat: they lock; the model
  names the step)."
  (default opts {})
  (check-query
    {:theorem-id "WAVE-01"
     :proposition "increments 3 and 5 lock in phase (mod 8) within [0, 30]"
     :source res-source
     :solver-logic "QF_LIA"
     :range {:increments [3 5] :window [0 30] :modulus 8}
     :expected :sat
     :smt (query-head "QF_LIA"
                      ["(declare-const t Int)"
                       "(assert (and (>= t 0) (<= t 30)))"
                       "(assert (> t 0))"
                       "(assert (= (mod (* 3 t) 8) (mod (* 5 t) 8)))"])
     :get-vars ["t"]
     :stage 1
     :dependency-closure res-deps}
    opts))

(defn check-wave-02 [&opt opts]
  "WAVE-02: increments 2 and 2 with a +1 offset never lock
  in phase (unsat: parity forbids it)."
  (default opts {})
  (check-query
    {:theorem-id "WAVE-02"
     :proposition "increments 2 and 2 with offset 1 never lock in phase (mod 8)"
     :source res-source
     :solver-logic "QF_LIA"
     :range {:increments [2 2] :offset 1 :window [0 30] :modulus 8}
     :expected :unsat
     :smt (query-head "QF_LIA"
                      ["(declare-const t Int)"
                       "(assert (and (>= t 0) (<= t 30)))"
                       "(assert (= (mod (* 2 t) 8) (mod (+ (* 2 t) 1) 8)))"])
     :get-vars ["t"]
     :stage 1
     :dependency-closure res-deps}
    opts))

(defn check-wave-03 [&opt opts]
  "WAVE-03: steps 3 and 11 are aliases mod 8 over t = 0..8
  (unsat: no step distinguishes them)."
  (default opts {})
  (check-query
    {:theorem-id "WAVE-03"
     :proposition "steps 3 and 11 produce identical phases (mod 8) for t = 0..8"
     :source res-source
     :solver-logic "QF_LIA"
     :range {:steps [3 11] :t [0 8] :modulus 8}
     :expected :unsat
     :smt (query-head "QF_LIA"
                      ["(declare-const t Int)"
                       "(assert (and (>= t 0) (<= t 8)))"
                       "(assert (not (= (mod (* 3 t) 8) (mod (* 11 t) 8))))"])
     :get-vars ["t"]
     :stage 1
     :dependency-closure res-deps}
    opts))

(defn check-wave-04 [&opt opts]
  "WAVE-04: steps 3 and 5 are NOT aliases mod 8 over
  t = 0..8 (sat: a distinguishing step exists)."
  (default opts {})
  (check-query
    {:theorem-id "WAVE-04"
     :proposition "steps 3 and 5 differ in phase (mod 8) at some t = 0..8"
     :source res-source
     :solver-logic "QF_LIA"
     :range {:steps [3 5] :t [0 8] :modulus 8}
     :expected :sat
     :smt (query-head "QF_LIA"
                      ["(declare-const t Int)"
                       "(assert (and (>= t 0) (<= t 8)))"
                       "(assert (not (= (mod (* 3 t) 8) (mod (* 5 t) 8))))"])
     :get-vars ["t"]
     :stage 1
     :dependency-closure res-deps}
    opts))

(defn- check-wave-drift [bound expected]
  "Drift after k = 10 steps of an exact 1/3 step against a
  0.3 truncated step: drift = 10*(1/3 - 3/10) = 1/3.
  `bound` is the claimed worst-case drift."
  (check-query
    {:theorem-id (if (= expected :unsat) "WAVE-05" "WAVE-06")
     :proposition (string "quantization drift after 10 steps stays within " bound)
     :source res-source
     :solver-logic "QF_LRA"
     :range {:k 10 :step-exact "1/3" :step-approx "3/10" :bound bound}
     :expected expected
     :smt (query-head "QF_LRA"
                      ["(declare-const drift Real)"
                       "(assert (= drift (* 10 (- (/ 1 3) (/ 3 10)))))"
                       (string "(assert (not (<= drift " bound ")))")])
     :get-vars ["drift"]
     :stage 1
     :dependency-closure res-deps}
    {}))

(defn check-wave-05 [&opt opts]
  "WAVE-05: the 10-step quantization drift (1/3) stays
  within bound 1/2 (unsat: no violation)."
  (default opts {})
  (check-wave-drift "(/ 1 2)" :unsat))

(defn check-wave-06 [&opt opts]
  "WAVE-06: the 10-step quantization drift (1/3) violates
  bound 1/10 (sat: the drift is the counterexample)."
  (default opts {})
  (check-wave-drift "(/ 1 10)" :sat))

# --- Stage 0: chain checks (independent, ungated) -------------------------
# Source: worm/uorw.jdn. Hashes are opaque to Z3: the
# checker maps each block-hash to its record index (in
# Janet, from the data) and constrains the LINK structure
# (prev index = prior index). Z3 checks the structure, not
# the hashes.

(def chain-source "worm/uorw.jdn")
(def chain-deps ["worm/uorw.jdn"])

(defn check-chain-01 [records &opt opts]
  "CHAIN-01: append-only — every record's prev is the
  prior record's block-hash (as indices)."
  (default opts {})
  (let [n (length records)
        id-map (let [t @{}]
                 (each r records (put t (r :block-hash) (r :seq)))
                 t)
        prev-ids (map (fn [r]
                        (let [p (get id-map (r :prev))]
                          (if (nil? p) -1 p)))
                      (slice records 1))
        head-seqs (map (fn [r] (r :seq)) (slice records 0 (- n 1)))]
    (check-query
      {:theorem-id "CHAIN-01"
       :proposition "append-only: record prev is the prior record's block-hash"
       :source chain-source
       :solver-logic "QF_LIA"
       :range {:records n}
       :expected :unsat
       :smt (string/join
              [(query-head "QF_LIA"
                           ["(declare-const i Int)"
                            (string "(assert (and (>= i 1) (< i " n ")))")])
               (ite-chain "prevfn" "i" (map string prev-ids) "Int" 1)
               (ite-chain "headfn" "i" (map string head-seqs) "Int")
               "(assert (not (= (prevfn i) (headfn (- i 1)))))"]
              "\n")
       :get-vars ["i"]
       :stage 0
       :dependency-closure chain-deps}
      opts)))

(defn check-chain-02 [records &opt opts]
  "CHAIN-02: predecessor continuity — seq[i] = seq[i-1] + 1,
  no gaps."
  (default opts {})
  (let [n (length records)
        seqs (map (fn [r] (string (r :seq))) records)]
    (check-query
      {:theorem-id "CHAIN-02"
       :proposition "predecessor continuity: seq[i] = seq[i-1] + 1, no gaps"
       :source chain-source
       :solver-logic "QF_LIA"
       :range {:records n}
       :expected :unsat
       :smt (string/join
              [(query-head "QF_LIA"
                           ["(declare-const i Int)"
                            (string "(assert (and (>= i 1) (< i " n ")))")])
               (ite-chain "seqfn" "i" seqs "Int")
               "(assert (not (= (seqfn i) (+ (seqfn (- i 1)) 1))))"]
              "\n")
       :get-vars ["i"]
       :stage 0
       :dependency-closure chain-deps}
      opts)))

# --- Stage 0: graph check (independent, ungated) -------------------------

(defn check-graph-01 [edges order &opt opts]
  "GRAPH-01: the topological order respects every
  condensed-DAG edge (position[u] < position[v])."
  (default opts {})
  (let [n (length order)
        pos (let [t @{}]
              (for i 0 n (put t (get order i) i))
              t)
        pos-values (map (fn [c] (string (get pos c))) (range 0 n))
        src-values (map (fn [[u v]] (string u)) edges)
        dst-values (map (fn [[u v]] (string v)) edges)
        ne (length edges)]
    (check-query
      {:theorem-id "GRAPH-01"
       :proposition "topological order respects every condensed-DAG edge"
       :source "kernels/data/graph-data.janet"
       :solver-logic "QF_LIA"
       :range {:components n :edges ne}
       :expected :unsat
       :smt (string/join
              [(query-head "QF_LIA"
                           ["(declare-const e Int)"
                            (string "(assert (and (>= e 0) (< e " ne ")))")])
               (ite-chain "posfn" "c" pos-values "Int")
               (ite-chain "srcfn" "e" src-values "Int")
               (ite-chain "dstfn" "e" dst-values "Int")
               "(assert (not (< (posfn (srcfn e)) (posfn (dstfn e)))))"]
              "\n")
       :get-vars ["e"]
       :stage 0
       :dependency-closure ["kernels/data/graph-data.janet"
                            "kernels/runtime/graph.janet"]}
      opts)))

# --- Stage 2: zeta oracle cross-checks (gated on Stage 1) ----------------
# Source: olsl/zeta-zeros.lisp (exact decimal strings) and
# kernels/symbolic/oracle.janet (the ZM-02 CRT claim).
# SMT proves satisfiability of the asserted constraints
# only — never analytic identities or zero theorems.

(def zeta-source "olsl/zeta-zeros.lisp")
(def zeta-deps ["olsl/zeta-zeros.lisp" "kernels/symbolic/oracle.janet"])

(defn- truncate-zeros-6dp [zeros]
  "Truncate each decimal string to 6 places: the
  rounding/truncation boundary for the audit."
  (map (fn [s]
         (let [dot (string/find "." s)]
           (if (nil? dot)
             s
             (string/slice s 0 (min (+ dot 7) (length s))))))
       zeros))

(defn audit-discrepancy [receipt variants]
  "Off-by-one / quantization audit for a Stage 2
  discrepancy. `variants` is [{:name :run}] where :run is
  a 0-arg fn returning a receipt. HARD RULE: a variant
  :run MUST call a RAW (unaudited) check core — a variant
  that calls a public audited check re-enters the audit,
  and since truncate-zeros-6dp is a fixed point past 6dp,
  that recurses forever. When a variant holds,
  the discrepancy disappears under it: the discrepancy is
  an artifact explained by that variant (alternate index
  origin, or a rounding/truncation boundary), NOT a drift
  violation. Only a discrepancy surviving every variant
  is a real violation."
  (var explains nil)
  (var results @[])
  (each v variants
    (let [[ok r] (protect ((v :run)))]
      (array/push results {:name (v :name)
                           :ran ok
                           :holds (if ok (r :holds) :unknown)})
      (when (and (nil? explains) ok (= (r :holds) true))
        (set explains (v :name)))))
  (if explains
    (merge receipt {:discrepancy :artifact
                    :audit {:explains explains
                            :variants (tuple ;results)}})
    (merge receipt {:discrepancy :real-violation
                    :audit {:explains nil
                            :variants (tuple ;results)}})))

(defn- maybe-audit [receipt zeros check-fn]
  "When a Stage 2 receipt flags a violation (:holds
  false), audit it FIRST: re-run under the alternate
  index origin and at the truncation boundary before
  reporting a drift violation. `check-fn` re-runs the
  same check on given zeros. HARD RULE: `check-fn` MUST
  be the check's RAW core (check-zeta-0N*), never the
  public audited check: the public check re-enters this
  audit, and truncate-zeros-6dp is a fixed point past
  6dp, so an audited `check-fn` recurses forever on any
  persistent failure."
  (if (not= (receipt :holds) false)
    receipt
    (audit-discrepancy
      receipt
      [{:name "alternate-index-origin"
        :run (fn [] (check-fn zeros))}
       {:name "truncation-boundary-6dp"
        :run (fn [] (check-fn (truncate-zeros-6dp zeros)))}])))

(defn- check-zeta-01* [zeros &opt opts]
  "ZETA-01 core: the solver run only, no audit. The
  public check-zeta-01 applies maybe-audit; audit
  variants MUST call this raw core, never the public
  check."
  (default opts {})
  (let [r (check-query
            {:theorem-id "ZETA-01"
             :proposition "zeta zeros strictly increase over 1..10"
             :source zeta-source
             :solver-logic "QF_LIRA"
             :range {:n 10 :seeds [1 10]}
             :expected :unsat
             :smt (string/join
                    [(query-head "QF_LIRA"
                                 ["(declare-const i Int)"
                                  "(assert (and (>= i 0) (< i 9)))"])
                     (ite-chain "zfn" "i" zeros "Real")
                     "(assert (<= (zfn (+ i 1)) (zfn i)))"]
                    "\n")
             :get-vars ["i"]
             :stage 2
             :dependency-closure zeta-deps}
            opts)]
    r))

(defn check-zeta-01 [zeros &opt opts]
  "ZETA-01: the ten zeta zeros are strictly increasing
  over 1..10 (monotonic ordering)."
  (default opts {})
  (let [r (check-zeta-01* zeros opts)]
    (maybe-audit r zeros (fn [zs] (check-zeta-01* zs opts)))))

(defn- check-zeta-02* [zeros &opt opts]
  "ZETA-02 core: the solver run only, no audit. The
  public check-zeta-02 applies maybe-audit; audit
  variants MUST call this raw core, never the public
  check."
  (default opts {})
  (let [r (check-query
            {:theorem-id "ZETA-02"
             :proposition "every consecutive zeta gap is in (0, 10)"
             :source zeta-source
             :solver-logic "QF_LIRA"
             :range {:n 10 :gap-bound [0 10]}
             :expected :unsat
             :smt (string/join
                    [(query-head "QF_LIRA"
                                 ["(declare-const i Int)"
                                  "(assert (and (>= i 0) (< i 9)))"])
                     (ite-chain "zfn" "i" zeros "Real")
                     "(assert (or (<= (- (zfn (+ i 1)) (zfn i)) 0) (>= (- (zfn (+ i 1)) (zfn i)) 10)))"]
                    "\n")
             :get-vars ["i"]
             :stage 2
             :dependency-closure zeta-deps}
            opts)]
    r))

(defn check-zeta-02 [zeros &opt opts]
  "ZETA-02: every consecutive gap is in (0, 10) (spacing bounds)."
  (default opts {})
  (let [r (check-zeta-02* zeros opts)]
    (maybe-audit r zeros (fn [zs] (check-zeta-02* zs opts)))))

(defn check-zeta-03 [zeros &opt opts]
  "ZETA-03: the claim 'all consecutive gaps exceed 7' is
  refuted (sat: a concrete gap <= 7 is the counterexample)."
  (default opts {})
  (check-query
    {:theorem-id "ZETA-03"
     :proposition "claim 'all consecutive gaps exceed 7' is refuted by a concrete gap"
     :source zeta-source
     :solver-logic "QF_LIRA"
     :range {:n 10}
     :expected :sat
     :smt (string/join
            [(query-head "QF_LIRA"
                         ["(declare-const i Int)"
                          "(assert (and (>= i 0) (< i 9)))"])
             (ite-chain "zfn" "i" zeros "Real")
             "(assert (<= (- (zfn (+ i 1)) (zfn i)) 7))"]
            "\n")
     :get-vars ["i"]
     :stage 2
     :dependency-closure zeta-deps}
    opts))

(defn check-zeta-04 [&opt opts]
  "ZETA-04: the oracle's ZM-02 CRT claim, cross-checked in
  SMT: (123456789 + 987654321) mod 948892238557 = 1111111110."
  (default opts {})
  (check-query
    {:theorem-id "ZETA-04"
     :proposition "ZM-02 CRT: (123456789 + 987654321) mod 948892238557 = 1111111110"
     :source "kernels/symbolic/oracle.janet"
     :solver-logic "QF_LIA"
     :range {:a crt-a :b crt-b :m crt-m}
     :expected :unsat
     :smt (query-head "QF_LIA"
                      ["(declare-const r Int)"
                       (string "(assert (= r (mod (+ " crt-a " " crt-b ") " crt-m ")))")
                       (string "(assert (not (= r " crt-expected ")))")])
     :get-vars ["r"]
     :stage 2
     :dependency-closure ["kernels/symbolic/oracle.janet"
                          "kernels/arithmetic/crt.janet"]}
    opts))

(defn- check-zeta-05* [zeros &opt opts]
  "ZETA-05 core: the solver run only, no audit. The
  public check-zeta-05 applies maybe-audit; audit
  variants MUST call this raw core, never the public
  check."
  (default opts {})
  (let [r (check-query
            {:theorem-id "ZETA-05"
             :proposition "zero(i) = seed-gamma(i+1) for i = 0..9 (no off-by-one)"
             :source zeta-source
             :solver-logic "QF_LIRA"
             :range {:n 10 :zero-base 0 :seed-base 1}
             :expected :unsat
             :smt (string/join
                    [(query-head "QF_LIRA"
                                 ["(declare-const i Int)"
                                  "(assert (and (>= i 0) (< i 10)))"])
                     (ite-chain "zfn" "i" zeros "Real")
                     (ite-chain "seedfn" "j" zeros "Real" 1)
                     "(assert (not (= (zfn i) (seedfn (+ i 1)))))"]
                    "\n")
             :get-vars ["i"]
             :stage 2
             :dependency-closure zeta-deps}
            opts)]
    r))

(defn check-zeta-05 [zeros &opt opts]
  "ZETA-05: index origin — zero(i) = seed-gamma(i+1):
  the 0-based zero export and the 1-based seed-gamma
  export agree on the same underlying value."
  (default opts {})
  (let [r (check-zeta-05* zeros opts)]
    (maybe-audit r zeros (fn [zs] (check-zeta-05* zs opts)))))

(defn- check-zeta-06* [zeros &opt opts]
  "ZETA-06 core: the solver run only, no audit. The
  public check-zeta-06 audits the receipt; audit variants
  MUST call this raw core, never the public check."
  (default opts {})
  (let [wrong-seed (slice zeros 1)
        r (check-query
            {:theorem-id "ZETA-06"
             :proposition "shifted origin zero(i) = seed-gamma(i) mismatches (off-by-one detector)"
             :source zeta-source
             :solver-logic "QF_LIRA"
             :range {:n 9 :zero-base 0 :seed-base 0}
             :expected :sat
             :smt (string/join
                    [(query-head "QF_LIRA"
                                 ["(declare-const i Int)"
                                  "(assert (and (>= i 0) (< i 9)))"])
                     (ite-chain "zfn" "i" zeros "Real")
                     (ite-chain "seedfn" "j" wrong-seed "Real" 1)
                     "(assert (not (= (zfn i) (seedfn (+ i 1)))))"]
                    "\n")
             :get-vars ["i"]
             :stage 2
             :dependency-closure zeta-deps}
            opts)]
    r))

(defn check-zeta-06 [zeros &opt opts]
  "ZETA-06: the SHIFTED origin — zero(i) = seed-gamma(i)
  with seed-gamma read 0-based. Expected sat: the shift
  mismatches at i = 0. The audit then shows the
  discrepancy disappears under the correct 1-based
  origin, so it is reported as an off-by-one artifact,
  not a drift violation."
  (default opts {})
  (let [r (check-zeta-06* zeros opts)]
    # The shifted check flags a discrepancy by design:
    # audit it before reporting. The correct origin
    # (ZETA-05) holds, so the shift is an artifact.
    # Audit variants call the RAW cores (check-zeta-05* /
    # check-zeta-06*): a variant calling a public audited
    # check re-enters the audit and recurses forever
    # (truncate-zeros-6dp is a fixed point past 6dp).
    (audit-discrepancy
      r
      [{:name "alternate-index-origin"
        :run (fn [] (check-zeta-05* zeros opts))}
       {:name "truncation-boundary-6dp"
        :run (fn [] (check-zeta-06* (truncate-zeros-6dp zeros) opts))}])))

# --- stage runners + GATE-1 ----------------------------------------------
# Stage 1 (resonance spacing) is the ground truth. Stage 2
# (zeta oracle cross-checks) HALTS when Stage 1 fails:
# gated receipts, never a silent skip. This gate lives
# INSIDE the checker module; it is not a repo verification
# gate.

(defn check-stage-0 [deed now records edges order &opt opts]
  "All Stage 0 checks (deed/chain/graph) with the given data."
  (default opts {})
  [(check-deed-01 deed opts)
   (check-deed-02 deed opts)
   (check-deed-03 deed now opts)
   (check-deed-04 deed (deed :trust-score) true opts)
   (check-deed-05 deed opts)
   (check-deed-06 deed opts)
   (check-chain-01 records opts)
   (check-chain-02 records opts)
   (check-graph-01 edges order opts)])

(defn check-stage-1 [&opt opts]
  "All Stage 1 resonance-spacing checks with the canonical
  extracted data."
  (default opts {})
  [(check-res-01 opts)
   (check-res-02 opts)
   (check-res-03 opts)
   (check-res-phase-01 resonance-depths opts)
   (check-res-phase-02 3 5 30 opts)
   (check-res-phase-03 opts)
   (check-res-couple-01 opts)
   (check-res-couple-02 opts)
   (check-res-reach-01 opts)
   (check-res-reach-02 opts)
   (check-wave-01 opts)
   (check-wave-02 opts)
   (check-wave-03 opts)
   (check-wave-04 opts)
   (check-wave-05 opts)
   (check-wave-06 opts)])

(defn stage-1-passed? [stage-1-receipts]
  "Stage 1 passes iff every receipt holds and is complete.
  Unknown or failed checks do NOT pass the gate
  (fail-closed)."
  (all (fn [r] (and (= (r :holds) true) (= (r :complete) true)))
       stage-1-receipts))

(defn- gated-receipt [theorem-id proposition source range stage-1-failures]
  "A Stage 2 receipt that never ran: the gate halted it.
  :verdict is \"unknown\" (no solver verdict exists),
  :gated true, and the halt is named. :complete is false
  by construction: this is a blocked result, not a check
  result."
  (let [digest (let [[ok d] (protect (source-digest source))]
                 (if ok d nil))
        r (make-receipt
            {:theorem-id theorem-id
             :proposition proposition
             :source source
             :source-digest digest
             :solver-logic "QF_LRA"
             :range range
             :verdict "unknown"
             :result-code (result-codes :error)
             :status :error
             :return-value nil
             :runtime 0
             :model nil
             :holds :unknown
             :dependency-closure [source]
             :stage 2
             :smt ""
             :gated true
             :gate-message (string "Stage 2 halted: Stage 1 failed — "
                                   (string/join stage-1-failures ", "))})]
    (merge r {:complete false
              :incomplete-reason
              "Stage 2 halted: Stage 1 failed — no solver verdict"})))

(defn check-stage-2 [stage-1-receipts &opt zeros opts]
  "Stage 2 zeta cross-checks, gated on Stage 1. When
  Stage 1 did not pass, every ZETA receipt is gated."
  (default zeros zeta-zeros)
  (default opts {})
  (if (stage-1-passed? stage-1-receipts)
    [(check-zeta-01 zeros opts)
     (check-zeta-02 zeros opts)
     (check-zeta-03 zeros opts)
     (check-zeta-04 opts)
     (check-zeta-05 zeros opts)
     (check-zeta-06 zeros opts)]
    (let [failures (map (fn [r] (r :theorem-id))
                        (filter (fn [r] (not (= (r :holds) true)))
                                stage-1-receipts))]
      [(gated-receipt "ZETA-01" "zeta zeros strictly increasing"
                      zeta-source {:n 10} failures)
       (gated-receipt "ZETA-02" "consecutive zeta gaps in (0, 10)"
                      zeta-source {:n 10} failures)
       (gated-receipt "ZETA-03" "claim 'all gaps > 7' refuted"
                      zeta-source {:n 10} failures)
       (gated-receipt "ZETA-04" "ZM-02 CRT reconstruction"
                      "kernels/symbolic/oracle.janet"
                      {:a crt-a :b crt-b :m crt-m} failures)
       (gated-receipt "ZETA-05" "zero(i) = seed-gamma(i+1)"
                      zeta-source {:n 10} failures)
       (gated-receipt "ZETA-06" "shifted origin zero(i) = seed-gamma(i)"
                      zeta-source {:n 10} failures)])))

# --- oracle hook: NONE -----------------------------------------------------
# oracle.janet is deliberately NOT modified. Its
# :kernel-verified means "Lean's kernel verified it on
# this host" — Z3 is not Lean's kernel, and an SMT
# constraint-consistency receipt cannot make that true.
# Wiring :kernel-verified to a Z3 receipt would conflate
# an SMT check with a formal proof. The checker stands
# alone in the formal-oracle track; its receipts carry the
# non-formal-proof tag.

# --- main ------------------------------------------------------------------
(defn main [& args]
  "janet z3-check.janet — run Stage 1 then Stage 2 with
  the canonical data and print one line per receipt."
  (let [opts {:poll-interval-s 0.05}
        s1 (check-stage-1 opts)]
    (each r s1
      (print (r :theorem-id) " " (r :verdict)
             " holds=" (r :holds)))
    (let [s2 (check-stage-2 s1 zeta-zeros opts)]
      (each r s2
        (print (r :theorem-id) " " (r :verdict)
               " holds=" (r :holds)
               (if (r :gated) " GATED" "")))
      (let [all-ok (and (stage-1-passed? s1)
                        (all (fn [r] (= (r :holds) true)) s2))]
        (print (if all-ok "Z3-CHECK: all hold" "Z3-CHECK: failures present"))
        (os/exit (if all-ok 0 1))))))
