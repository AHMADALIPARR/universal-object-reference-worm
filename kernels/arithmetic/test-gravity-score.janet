# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-gravity-score.janet — reference
# equivalence tests for K39 (gravity scoring).
#
# References:
#  R1 — orchestrator/shadow/constitution/arena.sexp:
#       gravity = (lines * dep_fan_out * recursion_depth)
#       / total_lines; thresholds 0.6 / 0.3.
#  R2 — orchestrator/shadow/runtime/crawlers/ahmad-bot.mjs:
#       gravity(), crawlRepo (size/depCount/depth/1000,
#       min(score, 1).toFixed(4), status from raw score).
#  R3 — orchestrator/shadow/runtime/injector/index.mjs:
#       the 0.2-sum variant.
#  R4 — orchestrator/shadow/index.html: the size/1000
#       variant.
#
# Run: janet test-gravity-score.janet (from
# kernels/arithmetic/).

(import ./gravity-score :as g)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- canonical formula (R1/R2) ---
  (check-close "formula-basic" (g/gravity 100 2 1 1000) 0.2 1e-12)
  (check-close "formula-600" (g/gravity 300 2 1 1000) 0.6 1e-12)
  (check-close "formula-depth2" (g/gravity 300 1 2 1000) 0.6 1e-12)
  (check-close "formula-over-one" (g/gravity 2000 2 2 1000) 8.0 1e-12)
  (check "zero-total" (g/gravity 100 2 1 0) 0)
  (check "zero-lines" (g/gravity 0 2 1 1000) 0)
  # Raw formula has no guard: division by zero is inf,
  # as in JS (D3).
  (check "raw-div-zero" (g/gravity-raw 100 2 1 0) (/ 1.0 0.0))
  # --- status thresholds, incl. boundaries (R1/R2) ---
  (check "status-alive" (g/gravity-status 0.6) :alive)
  (check "status-alive-above" (g/gravity-status 0.9) :alive)
  (check "status-broken" (g/gravity-status 0.3) :broken)
  (check "status-broken-mid" (g/gravity-status 0.59) :broken)
  (check "status-orphan" (g/gravity-status 0.29) :orphan)
  (check "status-orphan-zero" (g/gravity-status 0) :orphan)
  # --- clamp + format (R2, D4) ---
  (check "clamp-under" (g/gravity-clamped 0.6) 0.6)
  (check "clamp-over" (g/gravity-clamped 8.0) 1.0)
  (check "format-06000" (g/gravity-formatted 0.6) "0.6000")
  (check "format-clamped" (g/gravity-formatted 8.0) "1.0000")
  (check "format-zero" (g/gravity-formatted 0) "0.0000")
  # --- crawler instantiation (R2) ---
  # size 300, package.json present, no .github: 300*2*1/1000.
  (let [r (g/crawl-repo-gravity 300 true false)]
    (check-close "crawl-score" (r :score) 0.6 1e-12)
    (check "crawl-formatted" (r :formatted) "0.6000")
    (check "crawl-status" (r :status) :alive))
  # size 150, no package, .github present: 150*1*2/1000 = 0.3.
  (let [r (g/crawl-repo-gravity 150 false true)]
    (check-close "crawl-broken-score" (r :score) 0.3 1e-12)
    (check "crawl-broken-status" (r :status) :broken))
  # size 0, nothing: 0, orphan.
  (let [r (g/crawl-repo-gravity 0 false false)]
    (check "crawl-empty-score" (r :score) 0)
    (check "crawl-empty-status" (r :status) :orphan))
  # size 5000, package + actions: 5000*2*2/1000 = 20, clamped
  # in the formatted string but status from the raw score.
  (let [r (g/crawl-repo-gravity 5000 true true)]
    (check-close "crawl-huge-score" (r :score) 20.0 1e-12)
    (check "crawl-huge-formatted" (r :formatted) "1.0000")
    (check "crawl-huge-status" (r :status) :alive))
  # --- divergent variants disagree (D1) ---
  # All five injector signals: 1.0. Canonical for the same
  # repo shape would differ; the variants are not the
  # canonical formula.
  (check "injector-all" (g/injector-gravity true true true true true) 1.0)
  (check-close "injector-three" (g/injector-gravity true true true false false) 0.6 1e-12)
  (check "injector-none" (g/injector-gravity false false false false false) 0)
  (check "dashboard-600" (g/dashboard-gravity 600) 0.6)
  (check "dashboard-clamped" (g/dashboard-gravity 5000) 1)
  # Same size, three answers: canonical (300,2,1,1000)=0.6,
  # dashboard(300)=0.3, injector(all)=1.0.
  (check-close "divergence-canonical" (g/gravity 300 2 1 1000) 0.6 1e-12)
  (check "divergence-dashboard" (g/dashboard-gravity 300) 0.3)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
