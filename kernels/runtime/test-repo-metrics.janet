# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-repo-metrics.janet — reference
# equivalence tests for K50 (repository metric
# aggregation).
#
# References:
#  R1 — governance/agents/metric-stream.mjs: walk,
#       walkSync, gitMetrics, run (LANG_MAP, IGNORE,
#       ranking, headline, probabilisticErrors = 0).
#
# Run: janet test-repo-metrics.janet (from
# kernels/runtime/).

(import ./repo-metrics :as m)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- line counting: the two definitions (D2) ---
  (check "wc-empty" (m/count-lines-wc "") 0)
  (check "wc-one-nl" (m/count-lines-wc "a\n") 1)
  (check "wc-two" (m/count-lines-wc "a\nb\n") 2)
  (check "wc-no-trailing" (m/count-lines-wc "a\nb") 1)
  (check "wc-crlf" (m/count-lines-wc "a\r\nb\r\n") 2)
  (check "split-empty" (m/count-lines-split "") 0)
  (check "split-one-nl" (m/count-lines-split "a\n") 2)
  (check "split-two" (m/count-lines-split "a\nb\n") 3)
  (check "split-no-trailing" (m/count-lines-split "a\nb") 2)
  (check "split-cr" (m/count-lines-split "a\rb") 2)
  (check "split-crlf-one" (m/count-lines-split "a\r\nb") 2)
  # Canonical is wc -l.
  (check "canonical-is-wc" (m/count-lines "a\nb\n") 2)
  # The +1 discrepancy, measured, not hidden (D2).
  (check "discrepancy" (- (m/count-lines-split "x\n") (m/count-lines-wc "x\n")) 1)
  # --- aggregation over supplied records (R1) ---
  (let [res (m/aggregate-entries
              [{:path "src/a.rs" :content "fn a() {}\nfn b() {}\n"}
               {:path "src/b.rs" :content "fn c() {}\n"}
               {:path "src/c.ts" :content "const x = 1;\nconst y = 2;\nconst z = 3;\n"}
               {:path "README.md" :content "# Hi\n\ntext\n"}
               {:path "notes.txt" :content "ignored ext\n"}
               {:path "node_modules/dep/index.js" :content "x\n"}
               {:path ".git/config" :content "x\n"}
               {:path "dist/out.js" :content "x\n"}])]
    (check "agg-files" (res :files) 4)
    (check "agg-total-lines" (res :total-lines) (+ 2 1 3 3))
    (check "agg-rust" ((res :by-lang) "Rust") {:files 2 :lines 3})
    (check "agg-ts" ((res :by-lang) "TypeScript") {:files 1 :lines 3})
    (check "agg-md" ((res :by-lang) "Markdown") {:files 1 :lines 3})
    (check "agg-no-js" (get (res :by-lang) "JavaScript") nil))
  # --- nil content counts as a file with 0 lines (D5) ---
  (let [res (m/aggregate-entries [{:path "a.rs" :content nil}])]
    (check "nil-content-files" (res :files) 1)
    (check "nil-content-lines" (res :total-lines) 0)
    (check "nil-content-lang" ((res :by-lang) "Rust") {:files 1 :lines 0}))
  # --- extension is case-insensitive; dot in a dir name
  # is not an extension ---
  (let [res (m/aggregate-entries [{:path "src/FOO.TS" :content "a\n"}
                                  {:path "dir.with.dot/file" :content "a\n"}])]
    (check "upper-ext-files" (res :files) 1)
    (check "upper-ext-lang" ((res :by-lang) "TypeScript") {:files 1 :lines 1}))
  # --- symlink-cycle protection (D3): same :real-path
  # counted once ---
  (let [res (m/aggregate-entries
              [{:path "a/b.rs" :content "x\n" :real-path "/real/b.rs"}
               {:path "a/link.rs" :content "x\n" :real-path "/real/b.rs"}
               {:path "a/c.rs" :content "x\nx\n" :real-path "/real/c.rs"}])]
    (check "cycle-files" (res :files) 2)
    (check "cycle-lines" (res :total-lines) 3))
  # Same path twice without :real-path also dedupes.
  (let [res (m/aggregate-entries [{:path "a.rs" :content "x\n"}
                                  {:path "a.rs" :content "x\n"}])]
    (check "dup-path-files" (res :files) 1))
  # --- ranking: lines desc, ties by name (D4) ---
  (check "rank-order"
         (m/rank-languages {"Rust" {:files 2 :lines 3}
                            "TypeScript" {:files 1 :lines 9}
                            "Markdown" {:files 1 :lines 3}})
         [{:lang "TypeScript" :files 1 :lines 9}
          {:lang "Markdown" :files 1 :lines 3}
          {:lang "Rust" :files 2 :lines 3}])
  (check "rank-empty" (m/rank-languages {}) [])
  # --- git metrics (R1) ---
  (check "git-empty" (m/git-metrics-empty)
         {:commits 0 :last-commit nil :authors 0 :velocity-7d 0})
  (check "git-passthrough"
         (m/git-metrics {:commits 42
                         :last-commit {:hash "abc" :date "2026-11-27" :msg "hi"}
                         :authors 3 :velocity-7d 5})
         {:commits 42
          :last-commit {:hash "abc" :date "2026-11-27" :msg "hi"}
          :authors 3 :velocity-7d 5})
  (check "git-defaults" (m/git-metrics {}) (m/git-metrics-empty))
  # --- velocity-7d over supplied commit times ---
  (let [now 1790000000]
    (check "velocity" (m/velocity-7d [(- now 100) (- now 86400) (- now (* 8 86400)) now] now) 3)
    (check "velocity-empty" (m/velocity-7d [] now) 0)
    (check "velocity-future-excluded"
           (m/velocity-7d [(+ now 100)] now) 0))
  # --- full metrics object (R1 run) ---
  (let [walk (m/aggregate-entries
               [{:path "a.rs" :content "x\nx\n"}
                {:path "b.ts" :content "x\n"}])
        git {:commits 10 :last-commit {:hash "h" :date "d" :msg "m"}
             :authors 2 :velocity-7d 4}
        res (m/build-metrics walk git "/repo" "2026-11-27T00:00:00.000Z" 123)]
    (check "metrics-agent" (res :agent) "METRIC-STREAM")
    (check "metrics-repo" (res :repo) "/repo")
    (check "metrics-summary"
           (res :summary)
           {:total-files 2 :total-lines 3 :languages 2
            :probabilistic-errors 0 :audited-in-ms 123})
    (check "metrics-git" (res :git) git)
    (check "metrics-by-lang"
           (res :by-language)
           [{:lang "Rust" :files 1 :lines 2}
            {:lang "TypeScript" :files 1 :lines 1}])
    (check "metrics-headline" (res :headline)
           "3 lines audited · 2 files · 10 commits · 0 probabilistic errors remaining"))
  # Empty repo: zero everything, headline still renders.
  (let [res (m/build-metrics (m/aggregate-entries []) (m/git-metrics-empty)
                             "/repo" "t" 0)]
    (check "empty-headline" (res :headline)
           "0 lines audited · 0 files · 0 commits · 0 probabilistic errors remaining")
    (check "empty-by-lang" (res :by-language) []))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
