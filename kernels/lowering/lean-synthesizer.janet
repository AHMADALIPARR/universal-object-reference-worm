# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/lean-synthesizer.janet — K111:
# Lean proof synthesizer (ASP trace -> Lean 4 sketch).
#
# Native Janet synthesis of the original:
#   skclisp-formal/synthesize_lean.py
#     LeanProofSynthesizer: parse_clingo_output /
#     _parse_atom / generate_lean_header /
#     generate_base_case / generate_recurrence_steps /
#     generate_verification / generate_lean_footer /
#     synthesize
#   skclisp-formal/run_partition_proof.sh (entry 130,
#     the driver that feeds it Clingo JSON)
# See audit/kernels.md K111.
#
# Model: the input is a K110 trace {:values [...] :terms
# [...] :steps [...]} — NOT Clingo JSON (the JSON layer
# is dropped, audit K111 point 13). The output is Lean 4
# TEXT (a proof SKETCH: every non-base step is `sorry`,
# including the definition's recursive case). It is
# labelled as a sketch throughout; it is NOT presented
# as a verified proof and was never type-checked.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. NO Clingo JSON INPUT. synthesize takes the K110
#      trace data directly. parse-atom is still
#      provided (it parses single Clingo atoms by
#      splitting on the first "(" — the audit's
#      recommended fix) and is tested, but the
#      synthesizer itself does not consume JSON.
#  D2. AUDIT CORRECTION — the audit's K111 point 9
#      claim is WRONG: it says the slice atom[18:-1]
#      drops ALL term_contribution atoms "due to the
#      off-by-one slice atom[18:-1] on a 19-char
#      prefix". The prefix "term_contribution(" is 18
#      characters, not 19, and atom[18:-1] on
#      "term_contribution(5,1,1,1,3)" yields
#      "5,1,1,1,3" — verified by running Python
#      here. The term_contribution parsing in the
#      original is CORRECT. The real drops in the
#      original are derivation_step (parsed as `pass`)
#      and invalid-JSON-continue. parse-atom splits
#      on the first "(" either way, so no hardcoded
#      offset can go wrong.
#  D3. THE RECURRENCE STATEMENT IS FIXED (audit K111
#      point 13): the original emits
#      `((-1 : ℤ) ^ (k - 1)).natAbs * partition_num
#      ((n - gen_pentagonal k).natAbs)` — .natAbs on
#      the sign DESTROYS the alternation (every term
#      becomes positive) and .natAbs on the index
#      saturates negative (n - g_k) to 0 instead of
#      excluding the term. The fixed statement keeps
#      the sign as ℤ, guards with `gen_pentagonal k >
#      (n : ℤ)` so the sum is restricted to g_k <= n,
#      and takes .toNat of the guarded non-negative
#      difference. It is still a sketch (sorry).
#  D4. derivation_step atoms are EMITTED as trace
#      comments in a "-- Derivation Steps" section
#      (audit K111 point 13) instead of being dropped
#      by the original's `pass`. The section follows
#      the original's own section-boundary spacing
#      (single newline, no blank line) — the Python's
#      recurrence -> verification and verification ->
#      footer joins have no blank lines either, and
#      this section sits on the same joins.
#  D5. The verification section keeps the original's
#      known table and its ✓/✗ comment format, in
#      the original's order (0..10, 15, 20).
#  D6. No Mathlib import fix is attempted: the output
#      imports Mathlib (as the original does) although
#      the repo's Lean project does not declare it
#      (audit K111 point 8) — the output is a sketch,
#      and the import lines are kept verbatim.

(import ../arithmetic/partition-numbers :as part)

(def known-order [0 1 2 3 4 5 6 7 8 9 10 15 20])

(defn- parse-int [s]
  (scan-number (string/trim s)))

(defn- has-nil? [xs]
  (var found false)
  (each x xs
    (when (nil? x)
      (set found true)))
  found)

(defn parse-atom [atom]
  # Parse one Clingo atom string by splitting on the
  # FIRST "(" (D1/D2). Returns [:partition n v],
  # [:term-contribution n k g s v],
  # [:derivation-step kind desc n v], or nil when the
  # atom is malformed or of an unknown kind.
  (let [open (string/find "(" atom)]
    (if (nil? open)
      nil
      (let [name (string/slice atom 0 open)
            # The LAST ")" — the description in a
            # derivation_step may itself contain ")".
            close (last (string/find-all ")" atom))
            inner (if (nil? close)
                    (string/slice atom (+ open 1))
                    (string/slice atom (+ open 1) close))]
        (cond
          (= name "partition")
          (let [parts (string/split "," inner)]
            (if (not= (length parts) 2)
              nil
              (let [n (parse-int (get parts 0))
                    v (parse-int (get parts 1))]
                (if (or (nil? n) (nil? v))
                  nil
                  [:partition n v]))))
          (= name "term_contribution")
          (let [parts (string/split "," inner)]
            (if (not= (length parts) 5)
              nil
              (let [nums (map parse-int parts)]
                (if (has-nil? nums) nil
                  [:term-contribution ;nums]))))
          (= name "derivation_step")
          (let [comma (string/find "," inner)]
            (if (nil? comma)
              nil
              (let [kind (string/trim (string/slice inner 0 comma))
                    q1 (string/find "\"" inner (+ comma 1))]
                (if (nil? q1)
                  nil
                  (let [q2 (string/find "\"" inner (+ q1 1))]
                    (if (nil? q2)
                      nil
                      (let [desc (string/slice inner (+ q1 1) q2)
                            tail (string/split "," (string/slice inner (+ q2 1)))
                            nums (map parse-int
                                      (filter (fn [s] (not= (string/trim s) "")) tail))]
                        (if (or (not= (length nums) 2)
                                (has-nil? nums))
                          nil
                          [:derivation-step kind desc (get nums 0) (get nums 1)]))))))))
          nil)))))

(defn- lean-header []
  (string "import Mathlib.Data.Nat.Basic\n"
          "import Mathlib.Data.Finset.Basic\n"
          "import Mathlib.Tactic.Omega\n"
          "import Mathlib.Algebra.BigOperators.Basic\n"
          "\n"
          "namespace PartitionProof\n"
          "\n"
          "-- Partition function definition\n"
          "def partition_num : ℕ → ℕ\n"
          "  | 0 => 1\n"
          "  | n + 1 => sorry  -- Will be defined by recurrence\n"
          "\n"
          "-- Generalized pentagonal numbers: g_k = k(3k-1)/2\n"
          "def gen_pentagonal (k : ℤ) : ℤ :=\n"
          "  if k = 0 then 0 else k * (3 * k - 1) / 2\n"
          "\n"
          "-- Sign function: (-1)^(k-1)\n"
          "def sign_pentagonal (k : ℤ) : ℤ :=\n"
          "  if k = 0 then 0 else if (k - 1) % 2 = 0 then 1 else -1\n"
          "\n"))

(defn- lean-base-case []
  (string "-- Base Case: p(0) = 1\n"
          "theorem partition_base : partition_num 0 = 1 := by\n"
          "  unfold partition_num\n"
          "  rfl\n"
          "\n"))

(defn- recurrence-lines [trace]
  # The recurrence-steps section (D3: fixed statement).
  (let [values (trace :values)
        terms (trace :terms)
        lines @["-- Recurrence Steps"
                "theorem euler_pentagonal_recurrence (n : ℕ) (hn : n ≥ 1) :"
                "    (partition_num n : ℤ) = ∑ k in Finset.range 100,"
                "      if k = 0 ∨ gen_pentagonal k > (n : ℤ) then 0"
                "      else ((-1 : ℤ) ^ (k - 1)) * (partition_num (((n : ℤ) - gen_pentagonal k).toNat) : ℤ) := by"
                "  intro n hn"
                ""]]
    (var n 1)
    (while (< n (length values))
      (let [v (get values n)
            contribs (filter (fn [t] (= (t :n) n)) terms)]
        (array/push lines (string "  have h_" n " : partition_num " n " = " v " := by"))
        (if (empty? contribs)
          (array/push lines "    sorry")
          (do (array/push lines (string "    -- Sum of pentagonal terms for p(" n ")"))
              (each t contribs
                (array/push lines
                            (string "    -- Term k=" (t :k) ": g_k=" (t :g)
                                    ", sign=" (if (> (t :sign) 0) "+" "-")
                                    ", p(" (- n (t :g)) ")=" (t :v))))
              (array/push lines (string "    sorry  -- Sum = " v))))
        (array/push lines ""))
      (++ n))
    (array/push lines "  sorry  -- Final proof by induction")
    lines))

(defn- derivation-lines [trace]
  # The derivation-step trace comments (D4).
  (let [lines @[]]
    (each st (trace :steps)
      (array/push lines
                  (string "-- derivation_step(" (st :kind) ", \""
                          (st :desc) "\", " (st :n) ", " (st :v) ")")))
    lines))

(defn- verification-lines [trace]
  # The known-values verification comments (D5).
  (let [values (trace :values)
        lines @["\n-- Verification Against Known Values"]]
    (each n known-order
      (when (< n (length values))
        (let [computed (get values n)
              expected (get part/known-partitions n)]
          (if (= computed expected)
            (array/push lines (string "-- ✓ p(" n ") = " computed " (verified)"))
            (array/push lines (string "-- ✗ p(" n ") computed as " computed
                                      ", expected " expected))))))
    lines))

(defn synthesize [trace]
  # Synthesize the complete Lean 4 proof sketch from a
  # K110 trace: header + base case + recurrence steps
  # + derivation steps + verification + footer.
  (let [recurrence (string/join (recurrence-lines trace) "\n")
        derivation (let [dl (derivation-lines trace)]
                     (if (empty? dl)
                       ""
                       (string "\n-- Derivation Steps\n"
                               (string/join dl "\n"))))
        verification (string/join (verification-lines trace) "\n")]
    (string (lean-header)
            (lean-base-case)
            recurrence
            derivation
            verification
            "\nend PartitionProof\n")))
