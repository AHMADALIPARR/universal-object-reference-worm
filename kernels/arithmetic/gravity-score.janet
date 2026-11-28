# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: gravity = (lines * dep_fan_out * recursion_depth) / total_lines (0 when total_lines is 0), and the status thresholds partition every score into exactly one of :alive (>= 0.6), :broken ([0.3, 0.6)), :orphan (< 0.3).

# kernels/arithmetic/gravity-score.janet — K39: Gravity scoring
# (repo load-bearing score).
#
# Native Janet synthesis of the originals:
#   orchestrator/shadow/constitution/arena.sexp (formula)
#   orchestrator/shadow/runtime/crawlers/ahmad-bot.mjs (gravity,
#     crawlRepo)
#   orchestrator/shadow/runtime/injector/index.mjs (crawlTarget —
#     0.2-sum variant)
#   orchestrator/shadow/index.html (fetchRepos — size/1000 variant)
# See audit/kernels.md K39.
#
# Canonical formula (arena.sexp):
#   gravity = (lines * dep_fan_out * recursion_depth) / total_lines
# Status thresholds: >= 0.6 alive, >= 0.3 broken, else orphan.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. One canonical function only. The three observed
#      formulas (canonical, injector 0.2-sum, dashboard
#      size/1000) disagree with each other (audit K39 point
#      12); the canonical formula is implemented as
#      `gravity`, and the two divergent variants are kept
#      as separate, explicitly-named functions
#      (`injector-gravity`, `dashboard-gravity`) so the
#      divergence is visible, not silently merged.
#  D2. The crawler substitutes repo size (KB, GitHub API
#      `size`) for lines, depCount + 1 for dep_fan_out
#      (depCount in {0,1}), depth 1 or 2 for
#      recursion_depth, and a hardcoded total of 1000.
#      `crawl-repo-gravity` reproduces that instantiation
#      exactly; `gravity` itself takes real lines.
#  D3. Zero-total guard: the crawler returns 0 when
#      total-lines is 0; the raw formula in arena.sexp has
#      no clamp and no guard. `gravity` keeps the guard
#      (return 0); the raw unguarded quotient is available
#      as `gravity-raw` (division by zero yields inf in
#      Janet doubles, as in JS).
#  D4. The crawler clamps with Math.min(score, 1.0) and
#      formats to 4 decimal places as a STRING
#      ("0.6000"). `gravity-formatted` reproduces that
#      (clamp + "%.4f"); `gravity` returns the unclamped
#      double. Status is computed from the UNCLAMPED score
#      in the original (`score >= 0.6`, not the formatted
#      string); `gravity-status` does the same.
#  D5. The Forth renderer prints full double precision
#      (0.6 -> 0.6000000000000001); Janet doubles are the
#      same IEEE-754 doubles, so the same rendering
#      behaviour holds here.

(def alive-threshold 0.6)
(def broken-threshold 0.3)

(defn gravity-raw [lines dep-fan-out recursion-depth total-lines]
  # The raw arena.sexp formula, no guard, no clamp.
  (/ (* lines dep-fan-out recursion-depth) total-lines))

(defn gravity [lines dep-fan-out recursion-depth total-lines]
  # Canonical gravity with the crawler's zero-total guard.
  (if (= total-lines 0)
    0
    (gravity-raw lines dep-fan-out recursion-depth total-lines)))

(defn gravity-status [score]
  # alive >= 0.6, broken 0.3 <= score < 0.6, else orphan.
  (cond
    (>= score alive-threshold) :alive
    (>= score broken-threshold) :broken
    :else :orphan))

(defn gravity-clamped [score]
  # Crawler clamp: min(score, 1.0). No lower clamp in the
  # original (a negative score stays negative).
  (min score 1.0))

(defn gravity-formatted [score]
  # Crawler rendering: clamped, 4 decimal places, a string.
  (string/format "%.4f" (gravity-clamped score)))

(defn crawl-repo-gravity [size has-package-or-cargo has-action]
  # The crawler's instantiation of the formula for one repo
  # (ahmad-bot.mjs crawlRepo): lines = repo.size (KB),
  # dep_fan_out = depCount + 1, recursion_depth = 2 when
  # the repo has a .github action dir else 1, total = 1000.
  # Returns {:score :formatted :status}.
  (let [dep-count (if has-package-or-cargo 1 0)
        depth (if has-action 2 1)
        score (gravity size (+ dep-count 1) depth 1000)]
    {:score score
     :formatted (gravity-formatted score)
     :status (gravity-status score)}))

(defn injector-gravity [has-readme has-tests has-build has-ci has-docs]
  # The injector's divergent variant: 0.2 per present
  # signal, summed (orchestrator/shadow/runtime/injector/
  # index.mjs crawlTarget). Documented as divergent (D1),
  # not the canonical formula.
  (+ (if has-readme 0.2 0)
     (if has-tests 0.2 0)
     (if has-build 0.2 0)
     (if has-ci 0.2 0)
     (if has-docs 0.2 0)))

(defn dashboard-gravity [size-kb]
  # The dashboard's divergent variant (orchestrator/shadow/
  # index.html fetchRepos): min(size / 1000, 1).
  (min (/ size-kb 1000) 1))
