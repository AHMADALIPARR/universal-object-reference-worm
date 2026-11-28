# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: synthesize emits Lean 4 text containing no `sorry`, with each partition value and each Euler-recurrence instance stated as a theorem proved `by decide` (definitional theorems by `rfl`/induction) and only the standard Lean axioms printed.

# kernels/lowering/lean-synthesizer.janet — K111:
# Lean proof synthesizer (ASP trace -> complete Lean 4 proof).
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
# TEXT: a COMPLETE proof, kernel-checked, with no `sorry`
# and no unproved correctness axioms. It compiles under
# Lean 4.34.1 as a standalone file (no Mathlib — the
# repo's Lean project does not declare it, so the
# generated file must not import it).
#
# What the generated Lean establishes (the mathematical
# correspondence between the generated program and its
# specification):
#  * partition_num is a complete definition by structural
#    recursion on n (via the partTable dynamic-programming
#    table). The recursive case is implemented, not
#    sketched; termination is structural (no
#    termination_by / well-founded recursion needed).
#  * partition_num_eq_partSum (by rfl) states the program
#    IS the pentagonal recurrence: partition_num n is the
#    pentagonal sum over the table of earlier values.
#  * partTable_get (by induction on n) states the table
#    entries are the partition numbers — the induction
#    steps that tie the table to the function.
#  * partition_value_n (by decide) states each computed
#    value equals the trace's known partition number.
#  * euler_recurrence_n (by decide) states the Euler
#    pentagonal recurrence at each computed n, as a sum
#    of sign * partition_num (n - g) over the trace's
#    terms for that n.
# The generated file ends with #print axioms for the
# main theorems; the only axioms are the standard Lean
# ones (propext, Quot.sound). It is compiled by the
# same `lean` invocation as proofs/formal/lean/*.lean
# and receives a receipt by the same mechanism
# (proofs/formal/RECEIPT.md).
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
#      difference. The complete version keeps that fix
#      and additionally proves each recurrence instance
#      by computation (decide) over the trace's terms.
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
#      the original's order (0..10, 15, 20). The
#      values are additionally PROVED as theorems
#      (partition_value_n, by decide), so the
#      verification is kernel-checked, not just a
#      comment.
#  D6. No Mathlib import: the output is standalone
#      Lean 4.34.1 (no Mathlib imports), so it
#      compiles with the plain `lean` invocation used
#      for proofs/formal/lean/*.lean. The original's
#      Mathlib imports are dropped (they cannot
#      resolve in this repo). The generated proof uses
#      only core Lean (decide, omega, rfl, simp,
#      induction) plus the standard axioms.
#  D7. set_option maxRecDepth 10000: the table
#      construction is structural recursion, but
#      `decide` on values up to n=20 needs a deeper
#      kernel reduction stack than the default 512.

(import ../arithmetic/partition-numbers :as part)

# Contract-directed synthesis (Ahmad, 2026-11-28).
# The synthesizer generates Lean code from a K110 partition trace.
# It consults the K110 contract status (the source of truth is
# proofs/grh-graph/uorw-contracts.pl; this table mirrors it for
# the kernels this synthesizer touches). Status roles:
#   kernel_verified = foundation WITHIN ITS PROVED SCOPE. The
#     synthesizer may build on it, but only within the scope that
#     was actually proved. Cite the exact theorem + receipt.
#   tested = empirically supported constraint. The synthesizer must
#     respect it as a constraint, but it is NOT a proven foundation
#     -- it cannot be used as a proof step.
#   declared = outstanding proof obligation. The synthesizer must
#     NOT treat it as established. It must not emit a proof for it,
#     and must not present it as verified.
# K110 (partition-numbers) is tested: its Euler-recurrence
# invariant is respected as a constraint, but the generated proof
# never cites it as a proved lemma. Each recurrence instance is
# proved by computation (decide), so the proof stands on its own.
# If the source contract were declared, synthesize refuses.
(def contract-status
  {:k110 :tested
   :k111 :tested})

(defn contract-status-of [kernel]
  # Look up a kernel's contract status. Returns :declared,
  # :tested, or :kernel_verified. Unknown kernels are :declared
  # (fail closed: an unknown contract is an open obligation, not
  # an established foundation).
  (get contract-status kernel :declared))

(defn- refinement-lines []
  # The refinement proposition: the emitted program refines the
  # Euler pentagonal recurrence specification (the K110 contract).
  # partition_num is the program; the recurrence is the spec.
  # The proposition states the program IS the pentagonal sum over
  # the table, and it is proved by citing only the theorems the
  # generated file already proves (partition_num_eq_partSum, by
  # rfl) -- never by citing the K110 contract as a proved lemma
  # (K110 is tested, not kernel_verified). This is artifact
  # refinement: the generated code correctly implements its formal
  # specification. It is distinct from component correctness (K110
  # itself) and from composition correctness (the sequence that
  # produced the trace).
  (string
    "-- Refinement proposition: the emitted program refines the\n"
    "-- Euler pentagonal recurrence specification (K110 contract,\n"
    "-- status tested). The program is the pentagonal sum over the\n"
    "-- table (partition_num_eq_partSum, by rfl); each recurrence\n"
    "-- instance holds by computation (euler_recurrence_n, by\n"
    "-- decide); the table entries are the partition numbers\n"
    "-- (partTable_get, by induction). This theorem records the\n"
    "-- refinement as a single proposition. Its proof cites only\n"
    "-- the theorems above, never the K110 contract as a proved\n"
    "-- lemma (K110 is tested, not kernel_verified).\n"
    "theorem partition_num_refines_euler (n : Nat) (hn : n ≥ 1) :\n"
    "    partition_num n = (partSum (partTable (n - 1)) n).toNat :=\n"
    "  partition_num_eq_partSum n hn\n"))

(defn synthesis-record [trace]
  # Knowledge accumulation: a Prolog fact recording this
  # synthesized artifact plus its derivation, so later synthesis
  # can build on it. The artifact is the generated Lean file; the
  # derivation is the K110 trace it was generated from. Status is
  # declared until a Lean kernel checks the emitted file (the
  # synthesizer itself does not run Lean and does not claim kernel
  # verification). Returns a Prolog fact string for the caller to
  # add to the graph (see uc_record_synthesis/3 in uorw-compose.pl).
  # The artifact is usable as a premise only when its status is
  # kernel_verified.
  (let [n (length (trace :values))]
    (string "synthesized_artifact(partition_proof_n" n
            ", deriv(k110_trace, values_" n "), declared).")))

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
  (string
    "-- Copyright (C) 2026 AHMADALIPARR\n"
    "-- SPDX-License-Identifier: AGPL-3.0-only\n"
    "\n"
    "-- Complete Lean 4 proof (no sorry) generated from a K110 partition trace.\n"
    "-- Standalone Lean 4.34.1, no Mathlib.\n"
    "set_option maxRecDepth 10000\n"
    "\n"
    "namespace PartitionProof\n"
    "\n"
    "-- Sign for pentagonal index m (m >= 1): +1 if m odd, -1 if m even.\n"
    "-- This is the Euler sign (-1)^(m+1).\n"
    "def pentSign (m : Nat) : Int := if m % 2 = 1 then 1 else -1\n"
    "\n"
    "-- The two generalized pentagonal numbers for index m (m >= 1).\n"
    "def pent1 (m : Nat) : Nat := m * (3 * m - 1) / 2\n"
    "def pent2 (m : Nat) : Nat := m * (3 * m + 1) / 2\n"
    "\n"
    "-- Sum of pentagonal contributions for p(n) given a table of p(0..n-1).\n"
    "-- Iterates m = 1..n; for each, adds sign * table[n - g1] if g1 <= n,\n"
    "-- and sign * table[n - g2] if g2 <= n.\n"
    "def partSum (table : List Nat) (n : Nat) : Int :=\n"
    "  (List.range (n + 1)).foldl (fun acc m =>\n"
    "    if m = 0 then acc\n"
    "    else\n"
    "      let g1 := pent1 m\n"
    "      let g2 := pent2 m\n"
    "      let s := pentSign m\n"
    "      let acc1 := if g1 ≤ n then acc + s * (table.getD (n - g1) 0 : Int) else acc\n"
    "      let acc2 := if g2 ≤ n then acc1 + s * (table.getD (n - g2) 0 : Int) else acc1\n"
    "      acc2\n"
    "  ) 0\n"
    "\n"
    "-- The table p(0..n), built by structural recursion on n.\n"
    "-- Termination is structural: partTable (n+1) recurses only on partTable n.\n"
    "def partTable : Nat → List Nat\n"
    "  | 0 => [1]\n"
    "  | n + 1 =>\n"
    "    let prev := partTable n\n"
    "    prev ++ [(partSum prev (n + 1)).toNat]\n"
    "\n"
    "-- The partition function: p(0) = 1; p(n+1) is the pentagonal sum over the table.\n"
    "-- Structural recursion on n (via partTable); no well-founded recursion needed.\n"
    "def partition_num : Nat → Nat\n"
    "  | 0 => 1\n"
    "  | n + 1 => (partSum (partTable n) (n + 1)).toNat\n"
    "\n"
    "-- List.getD on append: left part.\n"
    "theorem getD_append_left (l : List Nat) (x : Nat) (i : Nat) (h : i < l.length) :\n"
    "    (l ++ [x]).getD i 0 = l.getD i 0 := by\n"
    "  unfold List.getD\n"
    "  rw [List.getElem?_append]\n"
    "  simp [h]\n"
    "\n"
    "-- List.getD on append: the appended element.\n"
    "theorem getD_append_right (l : List Nat) (x : Nat) :\n"
    "    (l ++ [x]).getD l.length 0 = x := by\n"
    "  unfold List.getD\n"
    "  rw [List.getElem?_append]\n"
    "  simp\n"
    "\n"
    "-- The table has length n + 1 (by induction on n).\n"
    "theorem partTable_length (n : Nat) : (partTable n).length = n + 1 := by\n"
    "  induction n with\n"
    "  | zero => rfl\n"
    "  | succ n ih => simp [partTable, ih]\n"
    "\n"
    "-- Table correctness (by induction on n): entry k of the table is partition_num k.\n"
    "theorem partTable_get (n k : Nat) (hk : k ≤ n) :\n"
    "    (partTable n).getD k 0 = partition_num k := by\n"
    "  induction n with\n"
    "  | zero =>\n"
    "    have : k = 0 := by omega\n"
    "    subst this\n"
    "    rfl\n"
    "  | succ n ih =>\n"
    "    by_cases hk2 : k ≤ n\n"
    "    · rw [partTable]\n"
    "      rw [getD_append_left _ _ _ (by rw [partTable_length]; omega)]\n"
    "      exact ih hk2\n"
    "    · have hkeq : k = n + 1 := by omega\n"
    "      subst hkeq\n"
    "      rw [partTable]\n"
    "      have hlen : (partTable n).length = n + 1 := partTable_length n\n"
    "      rw [← hlen, getD_append_right, hlen]\n"
    "      rfl\n"
    "\n"))

(defn- lean-base-case []
  (string "-- Base Case: p(0) = 1\n"
          "theorem partition_base : partition_num 0 = 1 := by decide\n"
          "\n"))

(defn- lean-definitional-recurrence []
  (string
    "-- The program implements the pentagonal recurrence (definitional, by rfl).\n"
    "-- partition_num n is the pentagonal sum over the table of earlier values.\n"
    "theorem partition_num_eq_partSum (n : Nat) (hn : n ≥ 1) :\n"
    "    partition_num n = (partSum (partTable (n - 1)) n).toNat := by\n"
    "  obtain ⟨k, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩\n"
    "  rfl\n"
    "\n"))

(defn- value-lines [trace]
  # One theorem per computed value, proved by computation.
  (let [values (trace :values)
        lines @["-- Values (from the trace), each proved by computation."]]
    (var n 0)
    (while (< n (length values))
      (array/push lines
                  (string "theorem partition_value_" n
                          " : partition_num " n " = " (get values n)
                          " := by decide"))
      (++ n))
    lines))

(defn- recurrence-lines [trace]
  # One Euler-recurrence instance per n >= 1, as a sum of
  # sign * partition_num (n - g) over the trace's terms
  # for that n, proved by computation.
  (let [values (trace :values)
        terms (trace :terms)
        lines @["-- Recurrence instances (Euler pentagonal recurrence at each n, by computation)."]]
    (var n 1)
    (while (< n (length values))
      (let [contribs (filter (fn [t] (= (t :n) n)) terms)]
        (when (not (empty? contribs))
          (let [rhs (string/join
                      (map (fn [t]
                             (string "(" (t :sign) " : Int) * (partition_num "
                                     (- n (t :g)) " : Int)"))
                           contribs)
                      " + ")]
            (array/push lines
                        (string "theorem euler_recurrence_" n
                                " : (partition_num " n " : Int)\n"
                                "    = " rhs " := by decide")))))
      (++ n))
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

(defn- lean-axioms []
  (string
    "#print axioms partition_base\n"
    "#print axioms partition_num_eq_partSum\n"
    "#print axioms partTable_get\n"))

(defn synthesize [trace]
  # Synthesize the complete Lean 4 proof from a K110
  # trace: header + base case + definitional recurrence
  # + values + recurrence instances + derivation steps
  # + verification + refinement proposition + axioms + footer.
  # No sorry.
  #
  # Contract-directed: K110's contract status governs what the
  # synthesizer may assume. K110 is tested: its Euler-recurrence
  # invariant is respected as a constraint, but it is NOT used as
  # a proof step -- every recurrence instance is proved by
  # computation (decide), so the proof stands on its own. If the
  # source contract were declared (an outstanding proof
  # obligation), synthesize refuses (returns nil) rather than
  # emitting a proof for it or presenting it as verified. Only a
  # kernel_verified contract (within its proved scope) could be
  # cited as a proved foundation.
  (let [status (contract-status-of :k110)]
    (when (= status :declared)
      (error "K110 contract is declared (outstanding proof obligation): refusing to synthesize a proof for it"))
    (let [values (string/join (value-lines trace) "\n")
          recurrence (string/join (recurrence-lines trace) "\n")
          derivation (let [dl (derivation-lines trace)]
                       (if (empty? dl)
                         ""
                         (string "\n-- Derivation Steps\n"
                                 (string/join dl "\n"))))
          verification (string/join (verification-lines trace) "\n")]
      (string (lean-header)
              (lean-base-case)
              (lean-definitional-recurrence)
              values
              "\n\n"
              recurrence
              derivation
              verification
              "\n"
              (refinement-lines)
              "\n"
              (lean-axioms)
              "\nend PartitionProof\n"))))
