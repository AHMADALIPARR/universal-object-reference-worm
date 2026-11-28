# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: ancestors returns the concept together with its full transitive closure under is-a, sorted, with cycles terminated by the visited set.

# kernels/constraints/ltms-subsumption.janet — K33: LTMS
# subsumption transitive closure.
#
# Native Janet synthesis of the same kernel in three
# original implementations:
#   src/snapkitty/ltms/ltms.cljs (ancestors)
#   src/snapkitty/ltms/LTMS.hs   (ancestors)
#   src/snapkitty/ltms/ltms.pl  (is_a/2)
# See audit/kernels.md K33 and the 13-point analysis there.
#
# The transitive closure over is-a relations, with cycle
# protection via a visited set. The three originals are
# consolidated into ONE Janet implementation with three
# thin adapters — and the tests prove all three agree on
# shared vectors.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The HASKELL version is the reference (audit K33
#      point 13). The CLJS version is broken as written:
#      it composes a transducer with `comp` and then calls
#      the result as a function of the fact set, which
#      does not yield parents. The CLJS transducer form is
#      NOT ported; only its intended semantics (parents of
#      the current concept, unioned recursively) are.
#  D2. The Prolog `is_a/2` is only a DIRECT-fact lookup,
#      not a closure. It is translated as `is-a?` and the
#      tests demonstrate the difference explicitly: a
#      transitive pair is false for `is-a?` and present in
#      `ancestors`.
#  D3. Results are sorted tuples (deterministic). The
#      originals return sets (CLJS/Haskell) whose
#      iteration order is unspecified; sorting makes the
#      result comparable with `=`. The concept itself is
#      included, as in the CLJS/Haskell versions.
#  D4. Cycles terminate: a concept already in the visited
#      set is not revisited. A self-loop contributes only
#      the concept itself.

(defn ancestors [relations concept]
  # relations: sequence of [specific general] pairs.
  # Returns the sorted tuple of the concept and all its
  # transitive ancestors.
  (let [visited @{}
        stack @[concept]]
    (while (not (empty? stack))
      (let [current (array/pop stack)]
        (when (nil? (get visited current))
          (put visited current true)
          (each [specific general] relations
            (when (= specific current)
              (array/push stack general))))))
    (tuple ;(sorted (keys visited)))))

(defn is-a? [relations specific general]
  # Direct lookup only (the Prolog is_a/2, see D2).
  (not (nil? (find (fn [[s g]]
                     (and (= s specific) (= g general)))
                   relations))))

# --- adapters, one per original ---

(defn ancestors-cljs [facts concept]
  # CLJS: is-a relations are facts whose :value is
  # {:is-a [specific general]}.
  (let [relations (tuple
                    ;(map (fn [f] ((f :value) :is-a))
                          (filter (fn [f]
                                    (and (dictionary? (f :value))
                                         ((f :value) :is-a)))
                                  facts)))]
    (ancestors relations concept)))

(defn ancestors-hs [subsumptions concept]
  # Haskell: [Subsumption] values with subSpecific /
  # subGeneral. Here they are [specific general] pairs.
  (ancestors subsumptions concept))

(defn ancestors-pl [fact-tuples concept]
  # Prolog: is_a facts are fact(is_a(S,G),...) tuples.
  # The closure is computed over the direct facts (the
  # Prolog version itself has no closure — see D2).
  (let [relations (tuple
                    ;(map (fn [[v _ _ _ _]] v)
                          (filter (fn [[v _ _ _ _]]
                                    (and (tuple? v) (= (get v 0) :is-a)))
                                  fact-tuples)))]
    (ancestors (tuple ;(map (fn [[_ s g]] [s g]) relations)) concept)))

(defn is-a-pl? [fact-tuples specific general]
  # Prolog is_a/2 as a direct lookup over fact tuples.
  (not (nil? (find (fn [[v _ _ _ _]]
                     (and (tuple? v) (= (get v 0) :is-a)
                          (= (get v 1) specific)
                          (= (get v 2) general)))
                   fact-tuples))))
