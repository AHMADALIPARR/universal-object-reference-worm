# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: No module ever holds more than 80 rules: add-rule returns [:err ...] at the limit instead of adding, and complexity is count/80 with refactor flagged above 0.7.

# kernels/constraints/ltms-rule-limit.janet — K34: LTMS
# rule-limit guard + complexity metric.
#
# Native Janet synthesis of the same kernel in three
# original implementations:
#   src/snapkitty/ltms/ltms.cljs
#     (add-rule! / update-module-stats! /
#      module-complexity / modules-needing-refactor)
#   src/snapkitty/ltms/LTMS.hs
#     (addRule / needsRefactor / complexityPercent)
#   src/snapkitty/ltms/ltms.pl
#     (assert_rule/4 / update_module_stats /
#      module_complexity / suggest_refactor)
# See audit/kernels.md K34 and the 13-point analysis there.
#
# One guard: hard cap 80 rules per module; complexity =
# count / 80; refactor flag at complexity > 0.7 (more
# than 56 rules). The three implementations are
# consolidated into ONE Janet guard with three thin
# adapters — and the tests prove all three agree on
# shared vectors.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. ONE error convention. The originals disagree:
#      CLJS throws ex-info "Module <m> exceeded rule
#      limit (80)", Haskell returns Left "<m> has reached
#      rule limit (<n> rules)", Prolog throws
#      error(module_overflow, ...) with a broken `+`
#      -concatenated message. The core returns
#      [:ok new-stats] or [:err message]; the adapters
#      reproduce each original's surface (throw / Either
#      / Prolog-style throw) from the same core decision.
#  D2. Complexity is the RATIO count/80 (0.0-1.0) in the
#      core, matching the CLJS stats field and the
#      Haskell `needsRefactor` check. `module-complexity`
#      returns the PERCENTAGE 0-100, matching the CLJS
#      `module-complexity` and the Prolog
#      `module_complexity/2`. The >70% flag compares the
#      ratio (> 0.7), i.e. more than 56 rules.
#  D3. Stats are plain maps {:module :count :max-rules
#      :updated :complexity}. The :updated timestamp comes
#      from an injected clock fn (ms) so tests are
#      deterministic; the originals use the wall clock.
#  D4. The CLJS adapter mutates a knowledge-base table
#      @{:rules @{} :module-stats @{}} (the original
#      mutates the `rules` and `module-stats` atoms); the
#      Haskell adapter is pure; the Prolog adapter mutates
#      a table of asserted rules and throws
#      "error(module_overflow, ...)" on overflow.

(def max-rules 80)
(def refactor-threshold 0.7)

(defn make-module-stats [module &opt clock-fn]
  {:module module
   :count 0
   :max-rules max-rules
   :updated (if clock-fn (clock-fn) 0)
   :complexity 0.0})

(defn complexity-ratio [stats]
  (/ (stats :count) (stats :max-rules)))

(defn module-complexity [stats]
  # Percentage 0-100 (see D2).
  (* (complexity-ratio stats) 100))

(defn needs-refactor? [stats]
  (> (complexity-ratio stats) refactor-threshold))

(defn add-rule [stats rule &opt clock-fn]
  # Pure core: [:ok new-stats] or [:err message].
  # `rule` is a map {:head :body :priority}; it is not
  # stored by the core (the adapters own storage).
  (if (>= (stats :count) (stats :max-rules))
    [:err (string "Module " (stats :module)
                  " exceeded rule limit (" (stats :max-rules) ")")]
    [:ok (table/to-struct
           (merge stats
                  {:count (+ (stats :count) 1)
                   :updated (if clock-fn (clock-fn) (stats :updated))
                   :complexity (/ (+ (stats :count) 1)
                                  (stats :max-rules))}))]))

(defn modules-needing-refactor [stats-map]
  # stats-map: module -> stats. Returns the modules over
  # 70% as {:module :rules :percentage} maps, in module
  # sort order.
  (tuple
    ;(map (fn [[module stats]]
            {:module module
             :rules (stats :count)
             :percentage (module-complexity stats)})
          (sorted-by (fn [[module _]] module)
                     (filter (fn [[_ stats]] (needs-refactor? stats))
                             (pairs stats-map))))))

# --- adapters, one per original ---

(defn make-kb []
  # CLJS/Prolog-style mutable knowledge base.
  @{:rules @{} :module-stats @{}})

(defn add-rule-cljs! [kb module head body priority &opt clock-fn]
  # CLJS: throws ex-info on overflow; otherwise appends
  # the rule and refreshes module stats. Returns the new
  # stats map.
  (let [module-rules (or (get (kb :rules) module) @[])
        stats (or (get (kb :module-stats) module)
                  (make-module-stats module clock-fn))
        [tag result] (add-rule stats {:head head :body body
                                      :priority priority}
                               clock-fn)]
    (if (= tag :err)
      (error result)
      (do
        (put (kb :rules) module (array/push module-rules
                                            {:head head :body body
                                             :priority priority}))
        (put (kb :module-stats) module result)
        result))))

(defn module-complexity-cljs [kb module]
  # CLJS module-complexity: percentage or nil.
  (let [stats (get (kb :module-stats) module)]
    (if (nil? stats) nil (module-complexity stats))))

(defn modules-needing-refactor-cljs [kb]
  (modules-needing-refactor (kb :module-stats)))

(defn add-rule-hs [stats rule]
  # Haskell: addRule is pure Either. Identical to the core.
  (add-rule stats rule))

(defn assert-rule-pl! [kb head body module priority &opt clock-fn]
  # Prolog: throws error(module_overflow, ...) on
  # overflow; otherwise asserts the rule and updates stats.
  (let [module-rules (or (get (kb :rules) module) @[])
        stats (or (get (kb :module-stats) module)
                  (make-module-stats module clock-fn))
        [tag result] (add-rule stats {:head head :body body
                                      :priority priority}
                               clock-fn)]
    (if (= tag :err)
      (error (string "error(module_overflow, context(assert_rule/4, "
                     "\"Module " module " has reached rule limit\"))"))
      (do
        (put (kb :rules) module (array/push module-rules
                                            {:head head :body body
                                             :priority priority}))
        (put (kb :module-stats) module result)
        result))))
