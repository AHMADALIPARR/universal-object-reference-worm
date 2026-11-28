# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: resolve-conflict always returns the fact with highest priority, then highest confidence, with exact ties going to the earliest fact in input order (nil when no fact claims the value).

# kernels/constraints/ltms-conflict.janet — K31: LTMS
# conflict resolution.
#
# Native Janet synthesis of the same kernel in three
# original implementations:
#   src/snapkitty/ltms/ltms.cljs (resolve-conflict)
#   src/snapkitty/ltms/LTMS.hs   (resolveConflict)
#   src/snapkitty/ltms/ltms.pl  (resolve_conflict/2)
# See audit/kernels.md K31 and the 13-point analysis there.
#
# The three implementations are the same kernel: filter
# the facts to those claiming the queried value, then take
# the maximal fact under the total order (priority desc,
# confidence desc), with ties broken by sort stability.
# They are consolidated into ONE Janet implementation
# here, with three thin adapters matching each original's
# calling convention — and the tests prove all three agree
# on shared vectors.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Stable ties, made explicit. All three originals
#      rely on their sort being stable (CLJS sort-by,
#      Haskell sortBy, Prolog predsort with `=`). Janet's
#      sort stability is not relied on: the candidates are
#      decorated with their input index and the order is
#      (priority desc, confidence desc, index asc), so the
#      first fact in input order wins an exact tie —
#      exactly the stability the originals depend on.
#  D2. Facts are plain maps {:value :source :timestamp
#      :confidence :priority} in the core. The CLJS
#      adapter reads a knowledge-base table
#      @{:facts @[...]} (the original reads the global
#      `facts` atom); the Haskell adapter takes an explicit
#      list; the Prolog adapter takes fact tuples
#      [value source timestamp confidence priority] and
#      returns a tuple, or nil (the original fails).
#  D3. `get-belief` / `get-confidence` (the CLJS query
#      API) are included: get-belief returns the winning
#      fact or nil; get-confidence returns its confidence
#      or nil.

(defn resolve-conflict [facts value]
  # The winning fact for a value: highest priority, then
  # highest confidence; exact ties go to the first fact in
  # input order (see D1). Nil when no fact claims the value.
  (let [matches (filter (fn [f] (= (f :value) value)) facts)
        ranked (sorted-by
                 (fn [[_ f]]
                   [(- (f :priority)) (- (f :confidence)) _])
                 (map (fn [i] [i (get matches i)])
                      (range (length matches))))]
    (if (empty? ranked)
      nil
      (get (get ranked 0) 1))))

# --- adapters, one per original ---

(defn resolve-conflict-cljs [kb value]
  # CLJS: reads the global facts atom. Here the knowledge
  # base is a table @{:facts @[...]}.
  (resolve-conflict (kb :facts) value))

(defn resolve-conflict-hs [facts value]
  # Haskell: resolveConflict takes the fact list and the
  # value is filtered by the caller (getBelief). The list
  # here is already the facts for the value's query — the
  # filter is applied inside, matching getBelief.
  (resolve-conflict facts value))

(defn resolve-conflict-pl [fact-tuples value]
  # Prolog: facts are f(Value,Source,Timestamp,Conf,Prio)
  # tuples; resolve_conflict/2 fails (nil here) on no match.
  (let [facts (map (fn [[v s t c p]]
                     {:value v :source s :timestamp t
                      :confidence c :priority p})
                   fact-tuples)
        winner (resolve-conflict facts value)]
    (if (nil? winner)
      nil
      [(winner :value) (winner :source) (winner :timestamp)
       (winner :confidence) (winner :priority)])))

# --- query API (CLJS get-belief / get-confidence) ---

(defn get-belief [facts value]
  (resolve-conflict facts value))

(defn get-confidence [facts value]
  (let [fact (resolve-conflict facts value)]
    (if (nil? fact) nil (fact :confidence))))
