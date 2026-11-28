# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: total-lines equals the sum of per-language lines, files equals the sum of per-language file counts, each real path is counted at most once, and languages rank by lines descending with ties by name ascending.

# kernels/runtime/repo-metrics.janet — K50: Repository
# metric aggregation (line/file counting + git stats).
#
# Native Janet synthesis of the original:
#   governance/agents/metric-stream.mjs (walk, walkSync,
#     gitMetrics, run)
# See audit/kernels.md K50.
#
# Contracts: input caller-supplied file records
# [{:path :content :real-path?} ...] and caller-supplied
# git data; output the metrics object {summary, git,
# byLanguage, headline} the original writes to
# public/metrics.json.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. NO shell-outs and NO file-system access from this
#      kernel. The original shells out to `wc -l` (async
#      `walk`, dead code — its recursive call is not
#      awaited) and to `git` (gitMetrics), and reads every
#      file with readFileSync (walkSync). Here the caller
#      supplies file records and git data as arguments;
#      the kernel is pure aggregation over them. The
#      async `walk`'s path-interpolation shell injection
#      surface (audit K50 point 9) does not exist here.
#  D2. ONE line-count definition. The two originals
#      disagree by one on files ending with a newline:
#      `wc -l` counts newline bytes ("a\n" is 1 line),
#      `split(/\r\n|\r|\n/).length` counts segments
#      ("a\n" is 2). The canonical `count-lines` is the
#      `wc -l` definition (newline count); the split
#      definition is kept as `count-lines-split` so the
#      discrepancy is measurable, not hidden.
#  D3. Symlink-cycle protection. The original's walkSync
#      follows symlinks with statSync and has no
#      visited-set, so a symlink loop recurses forever
#      (audit K50 point 10). The Janet aggregation skips
#      any entry whose :real-path (or :path when no
#      :real-path is given) was already seen.
#  D4. Deterministic ranking. The original sorts
#      languages by lines descending; ties fall out in
#      JS object-insertion order. The Janet ranking breaks
#      ties by language name ascending, so the output is
#      fully deterministic.
#  D5. Unreadable files/directories are skipped silently
#      in the original (try/catch → continue). Here the
#      caller omits them from the input; a record with a
#      nil :content counts 0 lines and still counts as a
#      file, matching the original's catch branch (which
#      increments :files but not :lines).
#  D6. The headline renders the total-lines count as a
#      plain number. The original uses toLocaleString
#      ("1,234"); Janet has no locale grouping, so the
#      headline says "1234 lines audited".
#  D7. `probabilisticErrors` is the constant 0, as in the
#      original ("WORM chain verified: deterministic
#      audit").

(def lang-map
  {".rs" "Rust" ".ts" "TypeScript" ".tsx" "TypeScript"
   ".mjs" "JavaScript" ".js" "JavaScript"
   ".lean" "Lean4" ".hs" "Haskell" ".pl" "Prolog"
   ".ex" "Elixir" ".exs" "Elixir"
   ".apl" "APL" ".py" "Python"
   ".dart" "Dart" ".sol" "Solidity"
   ".html" "HTML" ".css" "CSS"
   ".toml" "TOML" ".json" "JSON" ".yaml" "YAML" ".yml" "YAML"
   ".md" "Markdown"})

(def ignore-set
  {"node_modules" true ".git" true "dist" true "target" true
   ".next" true "build" true "__pycache__" true})

(def probabilistic-errors 0)

(defn count-lines-wc [text]
  # `wc -l` semantics: the number of newline bytes.
  (if (or (nil? text) (empty? text))
    0
    (do (var n 0)
        (each b (string/bytes text)
          (when (= b 10) (++ n)))
        n)))

(defn count-lines-split [text]
  # walkSync semantics: text.split(/\r\n|\r|\n/).length,
  # 0 for empty text. One more than wc -l for every file
  # ending with a newline (D2).
  (if (or (nil? text) (empty? text))
    0
    (do (var terms 0)
        (let [bs (string/bytes text)
              n (length bs)]
          (var i 0)
          (while (< i n)
            (let [b (get bs i)]
              (cond
                (= b 10) (do (++ terms) (++ i))
                (= b 13)
                (do (++ terms)
                    (if (and (< (+ i 1) n) (= (get bs (+ i 1)) 10))
                      (+= i 2)
                      (++ i)))
                (++ i)))))
        (+ terms 1))))

(defn count-lines [text]
  # The canonical definition (D2): wc -l.
  (count-lines-wc text))

(defn- ext-of [file-path]
  (let [basename (last (string/split "/" file-path))
        dots (string/find-all "." basename)]
    (if (empty? dots)
      ""
      (string/ascii-lower (string/slice basename (last dots))))))

(defn- ignored-path? [file-path ignore]
  # True when any path component is in the ignore set.
  (not (nil? (find (fn [part] (get ignore part))
                   (string/split "/" file-path)))))

(defn aggregate-entries [entries &opt opts]
  # Pure aggregation over caller-supplied file records
  # [{:path :content :real-path?} ...]. Returns
  # {:by-lang {lang {:files :lines}} :files :total-lines}.
  # Skips ignored paths, unmapped extensions, and
  # duplicate :real-paths (D3).
  (default opts {})
  (let [ignore (get opts :ignore ignore-set)
        by-lang @{}
        seen @{}]
    (var files 0)
    (var total-lines 0)
    (each entry entries
      (let [path (entry :path)
            real (or (entry :real-path) path)]
        (when (and (not (ignored-path? path ignore))
                   (nil? (get seen real)))
          (put seen real true)
          (let [lang (get lang-map (ext-of path))]
            (when lang
              (let [lines (count-lines (entry :content))]
                (++ files)
                (+= total-lines lines)
                (let [acc (or (get by-lang lang) {:files 0 :lines 0})]
                  (put by-lang lang {:files (+ (acc :files) 1)
                                     :lines (+ (acc :lines) lines)}))))))))
    {:by-lang by-lang :files files :total-lines total-lines}))

(defn rank-languages [by-lang]
  # Languages sorted by lines descending, ties by name
  # ascending (D4). Returns a tuple of
  # {:lang :files :lines}.
  (let [rows (map (fn [[lang stats]]
                    {:lang lang :files (stats :files) :lines (stats :lines)})
                  (pairs by-lang))]
    (tuple ;(sorted-by
             (fn [row] [(- (row :lines)) (row :lang)])
             rows))))

(defn git-metrics-empty []
  {:commits 0 :last-commit nil :authors 0 :velocity-7d 0})

(defn git-metrics [data]
  # Normalise caller-supplied git data to the gitMetrics
  # shape, with the failure defaults (D1) for missing
  # fields.
  {:commits (or (get data :commits) 0)
   :last-commit (get data :last-commit)
   :authors (or (get data :authors) 0)
   :velocity-7d (or (get data :velocity-7d) 0)})

(defn velocity-7d [commit-epochs now]
  # Count of commits in the last 7 days (the `git log
  # --since="7 days ago"` count), over caller-supplied
  # commit unix times.
  (length (filter (fn [ts] (and (<= ts now) (>= ts (- now (* 7 86400)))))
                  commit-epochs)))

(defn build-metrics [walk-result git-data repo-path generated audited-ms]
  # The full metrics object (run's output, minus the file
  # write and the WORM seal — those are the caller's job).
  (let [ranked (rank-languages (walk-result :by-lang))
        git (git-metrics git-data)
        total-files (walk-result :files)
        total-lines (walk-result :total-lines)]
    {:generated generated
     :agent "METRIC-STREAM"
     :repo repo-path
     :summary {:total-files total-files
               :total-lines total-lines
               :languages (length ranked)
               :probabilistic-errors probabilistic-errors
               :audited-in-ms audited-ms}
     :git git
     :by-language ranked
     :headline (string total-lines " lines audited · "
                       total-files " files · "
                       (git :commits) " commits · "
                       probabilistic-errors " probabilistic errors remaining")}))
