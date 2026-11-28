# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/oracle.janet — the Lisp oracle interface.
#
# SOURCE-LEVEL SYMBOLIC INDEX ONLY. This module indexes
# Lean source text and records what the corpus claims. It
# does NOT prove anything. It does not run Lean's kernel,
# does not discharge proof obligations, does not check
# elaborated proof terms, and must never be described as
# a theorem prover, a formal verifier, or proof
# verification. Every verdict it returns is a statement
# about the source index (what is recorded, what was
# computed numerically on this host, what is unknown),
# never a claim that a proposition is formally proved.
# A caller that needs a kernel-verified proof artifact
# must call require-kernel-proof!, which FAILS: no such
# artifact can exist on this host. There is no code path
# in this module that returns :kernel-verified, by design.
#
# Native Janet synthesis of the Formal Spectral Oracle:
# a symbolic oracle over the compact GRH Lean archive
# (proofs/grh-compact/, commit
# 72fead102f663d5c7a407964a13dc0cf9d977207).
#
# The five main theorems are the seed data, read from the
# corpus's own files (proofs/grh-compact/src/Main.lean and
# src/Statements.lean). They are the corpus's declarations,
# not computed answers. Everything else is computed from
# the declaration index when it exists, or from the seed
# when it does not.
#
# HONEST LIMITS (read before trusting any result):
#  L1. Lean's kernel is NOT available on this host
#      (toolchain v4.35.0 not installed, 7.7GB RAM vs
#      24GB required, Mathlib not fetched). Nothing here
#      runs Lean, lake, or elan. oracle-verify checks the
#      RECORDED axiom closure and statement consistency
#      from the source index. It is NOT Lean kernel
#      verification, and no result here claims otherwise.
#  L2. Full proof-term dependency extraction requires the
#      elaborated Lean environment, which is unavailable.
#      Dependencies are recorded only for the five main
#      theorems (their proof terms are written out in
#      src/Main.lean). For every other declaration the
#      oracle returns :unknown, never a fabricated graph.
#  L3. oracle-typecheck is a source-level syntactic check
#      (balanced parens + known-identifier lookup). It is
#      NOT Lean kernel typechecking.
#  L4. oracle-retrieve is symbolic similarity (substring
#      matching on names and types). A match is never
#      equivalence: results carry :match :symbolic and
#      :verdict :symbolic-match.
#  L5. oracle-seal binds a receipt's content to a SHA-256
#      hash. The seal does not prove the proposition and
#      does not upgrade the verdict it seals.
#  L6. :kernel-verified is defined but unreachable BY
#      DESIGN. No oracle function returns it, and
#      require-kernel-proof! errors whenever a caller
#      demands a kernel-verified artifact: a missing
#      kernel proof is a hard failure, never a soft
#      verdict and never an excuse to treat a
#      source-indexed result as proof.
#
# Every oracle return payload carries :source :source-text
# (or :source :seed when the five seed theorems are the
# fallback): the provenance of the answer is part of the
# answer. A payload without a :source field is not an
# oracle result.
#
# Verdict states (exactly seven; do not invent others,
# do not collapse them):
#  :source-indexed       — indexed from source with its
#      recorded proof term / axiom closure; NOT kernel
#      verification.
#  :symbolic-match       — a symbolic name/type match;
#      never an equivalence claim.
#  :numerically-verified — the numerical content was
#      actually computed and checked on this host
#      (currently only the ZM-02 CRT reconstruction).
#  :kernel-verified      — Lean's kernel verified it on
#      this host. DEFINED BUT UNREACHABLE: no code path
#      returns it, because the kernel is unavailable.
#      Nothing here is :kernel-verified.
#  :rejected             — refuted by a recorded
#      counterexample.
#  :unresolved           — no matching recorded proof;
#      preserved as unresolved, never coerced.
#  :backend-unavailable  — the operation requires the
#      Lean kernel or the elaborated environment.
#
# The index (kernels/data/grh-declarations.janet) is built
# by a separate process from the corpus source text. When
# it exists it is loaded; when it does not, the five seed
# theorems are the fallback. oracle-load never errors on
# a missing index.
#
# Run the tests: janet test-oracle.janet (from
# kernels/symbolic/).

(import ../../janet/lisp-machine :as lm)
(import ../../worm/worm_sha256 :as crypto)
(import ../arithmetic/crt :as crt)

# The seven verdict states. :kernel-verified is defined
# here and nowhere returned: there is currently no code
# path that can produce it, because Lean's kernel is
# unavailable on this host.
(def verdict-states
  [:source-indexed :symbolic-match :numerically-verified
   :kernel-verified :rejected :unresolved :backend-unavailable])

# --- corpus constants ------------------------------------------------

# Pinned corpus commit (proofs/grh-compact/).
(def grh-commit "72fead102f663d5c7a407964a13dc0cf9d977207")

# Recorded axiom closure for the five main theorems, from
# the corpus README (verified upstream by
# `lake env lean scripts/PrintAxioms.lean`).
(def axiom-closure ["propext" "Classical.choice" "Quot.sound"])

# The five main theorems, read from
# proofs/grh-compact/src/Main.lean (lines 4, 6, 8, 10, 12)
# and src/Statements.lean. :proof is the proof term as
# written in Main.lean; :dependencies are the declaration
# names that proof term references.
(def seed-theorems
  [{:name "riemannHypothesis"
    :kind :theorem
    :type "RiemannHypothesis"
    :file "src/Main.lean"
    :line 4
    :proof "New.zeta_zeros_on_line New.grh"
    :dependencies ["New.zeta_zeros_on_line" "New.grh"]}
   {:name "riemannZeta_eq_zero_re"
    :kind :theorem
    :type "RiemannZetaZerosOnLine"
    :file "src/Main.lean"
    :line 6
    :proof "riemannHypothesis"
    :dependencies ["riemannHypothesis"]}
   {:name "LFunction_ne_zero_of_half_lt_re"
    :kind :theorem
    :type "DirichletLNonvanishingRightOfHalf"
    :file "src/Main.lean"
    :line 8
    :proof "New.grh"
    :dependencies ["New.grh"]}
   {:name "LFunction_eq_zero_re"
    :kind :theorem
    :type "DirichletLZerosOnLine"
    :file "src/Main.lean"
    :line 10
    :proof "New.zeros_on_line New.grh"
    :dependencies ["New.zeros_on_line" "New.grh"]}
   {:name "LFunction_eq_zero_re_of_isPrimitive"
    :kind :theorem
    :type "PrimitiveDirichletLZerosOnLine"
    :file "src/Main.lean"
    :line 12
    :proof "fun N _ χ _ ↦ LFunction_eq_zero_re N χ"
    :dependencies ["LFunction_eq_zero_re"]}])

# Recorded proof terms, keyed by theorem name. The
# verification check is equality against these strings
# (after whitespace normalization).
(def seed-proof-terms
  (let [t @{}]
    (each d seed-theorems (put t (d :name) (d :proof)))
    t))

# Numerically verifiable propositions: their numerical
# content is computed and checked on this host by the
# kernels (not asserted from the corpus). Currently one:
# the ZM-02 CRT reconstruction, (123456789 + 987654321)
# mod 948892238557 = 1111111110, with moduli
# 977 x 983 x 991 x 997. The proof-term names the
# computation that must be run.
(def numerical-propositions
  {"ZM-02-crt"
   {:proof-term "crt-reconstruction"
    :claim "(123456789 + 987654321) mod 948892238557 = 1111111110"}})

# Refuted propositions: refuted by a recorded
# counterexample. The ZM-02 record in the ontology
# carries the counterexample "Non-coprime moduli (e.g.,
# m1=6, m2=10) collapse dynamic range to lcm(6,10)=30
# < 60": CRT reconstruction requires pairwise coprime
# moduli, so the claim that it works for arbitrary
# moduli is rejected.
(def rejected-propositions
  {"crt-arbitrary-moduli"
   {:counterexample "m1=6, m2=10: lcm(6,10)=30 < 60; the dynamic range collapses"
    :reason "CRT reconstruction requires pairwise coprime moduli; the recorded counterexample (m1=6, m2=10) refutes the claim for arbitrary moduli"}})

# Identifiers known to the corpus: the seed theorem names
# and their types, the definition names from
# src/Statements.lean, the proof-reference names from
# src/Main.lean, and the Mathlib/Lean builtins and
# variables the statements use. Anything else that looks
# like a declaration reference is :unknown-identifier.
(def known-identifiers
  (let [s @{}]
    (each n ["Prop" "Type" "Nat" "Int" "Real" "Complex" "ℂ"
             "∀" "∃" "→" "=" "≠" "<" ">" "≤" "≥" "+" "*" "/"
             "re" "s" "N" "χ"
             "riemannZeta" "DirichletCharacter" "LFunction"
             "NeZero" "IsPrimitive"
             "RiemannHypothesis" "RiemannZetaZerosOnLine"
             "DirichletLNonvanishingRightOfHalf"
             "DirichletLZerosOnLine"
             "PrimitiveDirichletLZerosOnLine"
             "New.grh" "New.zeta_zeros_on_line"
             "New.zeros_on_line"]
      (put s n true))
    (each d seed-theorems
      (put s (d :name) true)
      (put s (d :type) true))
    s))

# --- module state ----------------------------------------------------

(var loaded-decls nil)
(var load-info nil)

# Directory of this file, for resolving the index path
# regardless of the caller's working directory.
(def- module-dir
  (let [f (or (dyn :current-file) "")
        parts (string/split "/" f)]
    (if (> (length parts) 1)
      (string/join (slice parts 0 (- (length parts) 1)) "/")
      ".")))

(defn- index-candidates []
  [(string module-dir "/../data/grh-declarations.janet")
   "kernels/data/grh-declarations.janet"
   "../data/grh-declarations.janet"])

(defn- find-index-path []
  (var found nil)
  (each p (index-candidates)
    (when (and (nil? found) (os/stat p))
      (set found p)))
  found)

# --- index loading ---------------------------------------------------

(defn- env-value [env name]
  (let [b (get env name)]
    (if (and b (table? b)) (get b :value) b)))

(defn- extract-decls [env]
  (var decls nil)
  (each name ['declarations 'grh-declarations 'decls 'index]
    (when (nil? decls)
      (let [v (env-value env name)]
        (when (indexed? v)
          (set decls v)))))
  decls)

(defn- extract-commit [env]
  (var c nil)
  (each name ['grh-commit 'commit 'pinned-commit]
    (when (nil? c)
      (let [v (env-value env name)]
        (when (string? v)
          (set c v)))))
  (or c grh-commit))

(defn- normalize-decl [d]
  (when (or (table? d) (struct? d))
    (let [name (get d :name)]
      (when (and name (string? name) (not (empty? name)))
        {:name name
         :kind (or (get d :kind) :unknown)
         :type (or (get d :type) "")
         :file (or (get d :file) "")
         :line (or (get d :line) 0)
         :proof (get d :proof)
         :dependencies (get d :dependencies)}))))

# The index stores fully qualified names
# ("Main.riemannHypothesis"); the seed uses short names
# ("riemannHypothesis"). The short name is the part after
# the last dot.
(defn- short-name [n]
  (let [parts (string/split "." (string n))]
    (last parts)))

(defn- enrich-with-seed [decls]
  # Fill :proof and :dependencies for the five known
  # theorems from the seed when the index lacks them.
  # Matched by short name: the index stores fully
  # qualified names, the seed stores short names.
  (let [by-short @{}]
    (each s seed-theorems (put by-short (s :name) s))
    (map (fn [d]
           (let [seed (get by-short (short-name (d :name)))]
             (if (nil? seed)
               d
               (merge d {:proof (or (d :proof) (seed :proof))
                         :dependencies (or (d :dependencies)
                                           (seed :dependencies))}))))
         decls)))

(defn oracle-load [&opt corpus-path]
  "Load the declaration index. When
  kernels/data/grh-declarations.janet exists it is loaded
  and :status is :loaded; when it does not exist (or fails
  to load, or holds no usable declarations) the five seed
  theorems are the fallback and :status is :seed-only.
  Never errors on a missing index. Records which source
  was used. The returned info carries
  :verdict :source-indexed: the corpus is indexed at
  source level; the index is not an elaborated kernel
  artifact."
  (default corpus-path "proofs/grh-compact")
  (let [path (find-index-path)]
    (if (nil? path)
      (do (set loaded-decls seed-theorems)
          (set load-info {:status :seed-only :count 5
                          :source :seed :commit grh-commit
                          :corpus corpus-path
                          :verdict :source-indexed})
          load-info)
      (let [[ok env] (protect (dofile path))]
        (cond
          (not ok)
          (do (set loaded-decls seed-theorems)
              (set load-info {:status :seed-only :count 5
                              :source :seed :commit grh-commit
                              :corpus corpus-path
                              :verdict :source-indexed
                              :note "index file failed to load; seed fallback"})
              load-info)
          (let [raw (extract-decls env)
                norm (if raw (filter (fn [x] (not (nil? x))) (map normalize-decl raw)) @[])]
            (if (empty? norm)
              (do (set loaded-decls seed-theorems)
                  (set load-info {:status :seed-only :count 5
                                  :source :seed :commit grh-commit
                                  :corpus corpus-path
                                  :verdict :source-indexed
                                  :note "index held no usable declarations; seed fallback"})
                  load-info)
              (do (set loaded-decls (enrich-with-seed norm))
                  (set load-info {:status :loaded
                                  :count (length loaded-decls)
                                  :source :source-text
                                  :commit (extract-commit env)
                                  :corpus corpus-path
                                  :verdict :source-indexed})
                  load-info))))))))

(defn- get-decls []
  (when (nil? loaded-decls)
    (oracle-load))
  loaded-decls)

# --- symbolic retrieval ----------------------------------------------

# Word tokens: runs of alphanumerics and underscore.
(def- token-peg ~(any (+ (capture (some (+ :a :d "_"))) 1)))

(defn- query-tokens [q]
  (let [m (peg/match token-peg (string q))]
    (if (nil? m) @[] m)))

(defn oracle-retrieve [hypothesis &opt k]
  "Symbolic retrieval over the loaded declarations.
  Matches query tokens (case-insensitive substrings)
  against declaration names and types. Ranked by (a)
  exact name match first, (b) then number of matching
  tokens, (c) then name order. Returns a list of
  {:name :kind :type :file :line :score :match :verdict}.
  The match is symbolic (:match :symbolic,
  :verdict :symbolic-match), never equivalence. k
  defaults to 5."
  (default k 5)
  (let [decls (get-decls)
        query (string/ascii-lower (string hypothesis))
        tokens (query-tokens hypothesis)]
    (if (empty? tokens)
      @[]
      (let [scored
            (filter
              (fn [r] (or (r :exact) (> (r :nmatch) 0)))
              (map
                (fn [d]
                  (let [name (d :name)
                        sname (short-name name)
                        lname (string/ascii-lower name)
                        lsname (string/ascii-lower sname)
                        ltype (string/ascii-lower (d :type))
                        exact (or (= lname query) (= lsname query))
                        # Token points: a token matching in the
                        # NAME counts 2, in the TYPE only counts
                        # 1, plus 1 when it matches at the start
                        # of the short name. The kind bonus (+2
                        # for :theorem) applies only to the
                        # ranking score, never to the filter:
                        # a declaration with no token match is
                        # not a match however strong its kind.
                        nmatch (reduce
                                 (fn [acc t]
                                   (let [lt (string/ascii-lower t)]
                                     (+ acc
                                        (if (string/find lt lname) 2 0)
                                        (if (and (not (string/find lt lname))
                                                 (string/find lt ltype)) 1 0)
                                        (if (string/has-prefix? lt lsname) 1 0))))
                                 0 tokens)
                        n (+ nmatch (if (= (d :kind) :theorem) 2 0))]
                    {:name name :kind (d :kind) :type (d :type)
                     :file (d :file) :line (d :line)
                     :score n :nmatch nmatch
                     :match :symbolic :verdict :symbolic-match
                     :source :source-text
                     :exact exact}))
                decls))
            ranked (sorted-by
                     (fn [r] [(if (r :exact) 0 1) (- (r :score)) (r :name)])
                     scored)]
        (map (fn [r] {:name (r :name) :kind (r :kind) :type (r :type)
                      :file (r :file) :line (r :line)
                      :score (r :score) :match (r :match)
                      :verdict (r :verdict) :source :source-text})
             (slice ranked 0 (min k (length ranked))))))))

# --- dependencies ------------------------------------------------------

(defn oracle-dependencies [theorem-id]
  "Dependency list for a theorem: its recorded proof-term
  reference from src/Main.lean, its file, and the axiom
  closure. For declarations other than the five main
  theorems the dependencies are :unknown: full proof-term
  dependency extraction requires the elaborated Lean
  environment, which is unavailable; no dependency graph
  is fabricated. Found dependencies carry
  :verdict :source-indexed (from source imports and
  recorded proof terms, not the elaborated kernel graph)."
  (let [id (string theorem-id)
        decls (get-decls)
        d (find (fn [x] (or (= (x :name) id)
                            (= (short-name (x :name)) id)))
                decls)]
    (if (nil? d)
      {:theorem id :found false :verdict :unresolved
       :dependencies :unknown :axioms :unknown
       :source :source-text
       :reason "no such declaration in the loaded index"}
      (let [deps (d :dependencies)]
        {:theorem id
         :found true
         :kind (d :kind)
         :file (d :file)
         :line (d :line)
         :proof-term (d :proof)
         :dependencies (or deps :unknown)
         :axioms axiom-closure
         :verdict :source-indexed
         :source :source-text
         :note (if deps
                 nil
                 "full proof-term dependency extraction requires the elaborated Lean environment; recorded dependencies only")}))))

# --- source-level typecheck ------------------------------------------

# Expression tokens: runs of characters that are not
# whitespace or ()[]{},;: delimiters. Dotted names stay
# whole (New.grh is one token).
(def- expr-token-peg
  ~(any (+ (capture (some (if-not (set " \t\n()[]{},;:=") 1))) 1)))

(defn- paren-balance [s]
  (var depth 0)
  (var bad false)
  (each c (string/bytes s)
    (cond (= c 40) (++ depth)
          (= c 41) (do (-- depth) (when (< depth 0) (set bad true)))))
  (if bad :unbalanced (if (= depth 0) :balanced :unbalanced)))

(defn- declaration-reference? [t]
  # A token is a declaration reference when it starts
  # with an uppercase letter or contains a dot.
  (or (and (not (empty? t))
           (let [c (first (string/bytes t))]
             (and (>= c 65) (<= c 90))))
      (not (nil? (string/find "." t)))))

(defn oracle-typecheck [expression]
  "Source-level syntactic check of a Lean expression
  string. Well-formed means: non-empty, balanced
  parentheses, and every identifier token that looks like
  a declaration reference (starts with an uppercase
  letter or contains a dot) is a known declaration name,
  a Mathlib/Lean builtin, or a corpus identifier.
  This is NOT Lean kernel typechecking (see L3).
  The verdict is :symbolic-match when the expression
  parses and all identifiers resolve in the index, and
  :unresolved when an identifier is unknown or the
  expression is malformed. :backend-unavailable is NOT
  used here: typechecking is source-level by design."
  (let [expr (string expression)]
    (cond
      (empty? (string/trim expr))
      {:well-formed false :reason "empty expression"
       :verdict :unresolved
       :source :source-text
       :unknown-identifiers []}
      (not= (paren-balance expr) :balanced)
      {:well-formed false :reason "unbalanced parentheses"
       :verdict :unresolved
       :source :source-text
       :unknown-identifiers []}
      (let [tokens (or (peg/match expr-token-peg expr) @[])
            unknown (filter
                      (fn [t] (and (declaration-reference? t)
                                   (nil? (get known-identifiers t))))
                      tokens)]
        (if (empty? unknown)
          {:well-formed true
           :reason "balanced parentheses; all declaration references known"
           :verdict :symbolic-match
           :source :source-text
           :unknown-identifiers []}
          {:well-formed false
           :reason "unknown identifiers"
           :verdict :unresolved
           :source :source-text
           :unknown-identifiers (tuple ;unknown)})))))

# --- recorded-closure verification ------------------------------------

(defn- normalize-ws [s]
  (string/join
    (filter (fn [x] (not= x ""))
            (string/split " " (string/trim (string s))))
    " "))

(defn- verify-numerical [prop pt]
  # Actually compute the ZM-02 CRT reconstruction on this
  # host through the kernels and check it against the
  # claimed value. The computation is the verification;
  # nothing is asserted from the corpus.
  (let [residues (map (fn [mi] (crt/mod-pos (+ crt/zm02-a crt/zm02-b) mi)) crt/moduli)
        res (crt/crt-reconstruct residues crt/moduli)
        direct (crt/direct-mod crt/zm02-a crt/zm02-b crt/zm02-m)]
    (if (and (= res crt/zm02-expected) (= direct crt/zm02-expected))
      {:proposition prop :proof-term pt :verdict :numerically-verified
       :basis :computed-on-host
       :source :source-text
       :computed {:reconstruction res :direct-mod direct
                  :expected crt/zm02-expected}
       :note "CRT reconstruction computed by kernels/arithmetic/crt.janet on this host; the value was checked, not asserted"}
      {:proposition prop :proof-term pt :verdict :rejected
       :reason "computed reconstruction does not match the claimed value"
       :source :source-text
       :computed {:reconstruction res :direct-mod direct
                  :expected crt/zm02-expected}})))

(defn oracle-verify [proposition proof-term]
  "Verify a proposition against the index. The verdict
  is one of the seven states (see the header):
  :numerically-verified — only when the proposition's
  numerical content was actually computed and checked on
  this host (currently only ZM-02-crt, via the CRT
  kernel).
  :source-indexed — one of the five recorded GRH theorems
  whose proof-term matches the recorded reference (the
  theorem is indexed from source; NOT kernel
  verification).
  :kernel-verified — Lean's kernel verified it on this
  host. No code path returns this: the kernel is
  unavailable, so nothing is :kernel-verified.
  :rejected — the proposition is refuted by a recorded
  counterexample.
  :unresolved — no matching recorded proof; preserved as
  unresolved, never coerced.
  :backend-unavailable — the request requires the Lean
  kernel or the elaborated environment (e.g. a kernel
  re-verification request).
  This checks the recorded axiom closure and statement
  consistency from the source index. It is NOT Lean
  kernel verification (see L1)."
  (let [prop (string proposition)
        pt (normalize-ws proof-term)
        # Lookups use the short name: the index stores fully
        # qualified names ("Main.riemannHypothesis") while
        # callers may pass either form.
        sprop (short-name prop)]
    (cond
      # A kernel re-verification request needs the kernel.
      (or (= pt "kernel") (= pt "kernel-reverify") (= pt "kernel-verify"))
      {:proposition prop :proof-term pt :verdict :backend-unavailable
       :source :source-text
       :reason "kernel re-verification requires Lean's kernel, which is unavailable on this host"}
      # Numerically verifiable: compute it on this host.
      (get numerical-propositions sprop)
      (if (= pt (get (get numerical-propositions sprop) :proof-term))
        (verify-numerical prop pt)
        {:proposition prop :proof-term pt :verdict :unresolved
         :source :source-text
         :reason "proof-term does not name the recorded numerical computation for this proposition"
         :recorded-proof-term (get (get numerical-propositions sprop) :proof-term)})
      # Known refuted proposition: the recorded
      # counterexample refutes the proposition itself.
      (get rejected-propositions sprop)
      (let [r (get rejected-propositions sprop)]
        {:proposition prop :proof-term pt :verdict :rejected
         :source :source-text
         :reason (r :reason)
         :counterexample (r :counterexample)})
      # One of the five recorded GRH theorems.
      (get seed-proof-terms sprop)
      (if (= pt (normalize-ws (get seed-proof-terms sprop)))
        {:proposition prop :proof-term pt :verdict :source-indexed
         :basis :recorded-axiom-closure
         :axioms axiom-closure
         :source :source-text
         :note "indexed from source with its recorded proof term; NOT Lean kernel verification"}
        {:proposition prop :proof-term pt :verdict :unresolved
         :source :source-text
         :reason "proof-term does not match the recorded proof reference for this proposition"
         :recorded-proof-term (get seed-proof-terms sprop)})
      # Anything else: no matching recorded proof.
      {:proposition prop :proof-term pt :verdict :unresolved
       :source :source-text
       :reason "proposition is not one of the recorded main theorems or a numerically verifiable proposition"})))

# --- axiom closure -----------------------------------------------------

(defn oracle-axioms [theorem-id]
  "Axiom dependency closure for a theorem. The five main
  theorems return the corpus's recorded closure
  [propext, Classical.choice, Quot.sound] with
  :verdict :source-indexed (recorded, not re-verified).
  Any other declaration returns :verdict
  :backend-unavailable: the full closure requires the
  elaborated environment."
  (let [id (string theorem-id)
        sid (short-name id)]
    (if (get seed-proof-terms sid)
      {:theorem id
       :axioms ["propext" "Classical.choice" "Quot.sound"]
       :verdict :source-indexed
       :source :source-text
       :note "recorded closure from the corpus README; not re-verified on this host"}
      {:theorem id
       :axioms :unknown
       :verdict :backend-unavailable
       :source :source-text
       :reason "axiom closure recorded only for the five main theorems; full closure requires the elaborated environment"})))

# --- receipt sealing ---------------------------------------------------

(defn oracle-seal [receipt]
  "Seal a verification receipt {:proposition :proof-term
  :verdict}. The canonical string fixes key order
  (proposition, proof-term, verdict) and prints values;
  its SHA-256 (repo native module) binds the receipt
  content. The sealed receipt carries the :verdict it
  seals: sealing does NOT upgrade a verdict (a
  :source-indexed receipt sealed stays :source-indexed).
  The seal does not prove the proposition."
  (let [prop (string (get receipt :proposition ""))
        pt (string (get receipt :proof-term ""))
        verdict (get receipt :verdict :unresolved)
        canon (string "proposition=" prop
                      "|proof-term=" pt
                      "|verdict=" verdict)
        hash (crypto/sha256 canon)]
    {:proposition prop :proof-term pt :verdict verdict
     :source :source-text
     :receipt-hash (string "sha256:" hash) :sealed true}))

# --- kernel-proof guard ------------------------------------------------
# A caller that NEEDS a kernel-verified proof artifact must
# call this instead of treating a :source-indexed or
# :symbolic-match result as proof. The Lean kernel is
# unavailable on this host, so no kernel-verified artifact
# can exist here: this function ALWAYS errors. There is no
# soft fallback, no :unresolved verdict, and no path that
# returns a proof claim. A missing kernel proof is a hard
# failure by design (see L6). Do not catch this error and
# continue as if a proof existed.
(defn require-kernel-proof! [proposition]
  (error (string "kernel proof required but unavailable: "
                 (string proposition)
                 " — Lean's kernel is not installed on this host; "
                 "no :kernel-verified artifact exists; "
                 "source-level index results are not proof")))

# --- Lisp oracle interface ---------------------------------------------

(defn- strip-quotes [s]
  (if (and (>= (length s) 2)
           (string/has-prefix? "\"" s)
           (string/has-suffix? "\"" s))
    (string/slice s 1 (- (length s) 1))
    s))

(defn- word->string [m w]
  (case (w :tag)
    :sym (strip-quotes (lm/sym-name (m :symtab) (w :id)))
    :int (string (w :val))
    :bool (if (w :val) "true" "false")
    :nil ""
    :cons (let [s (lm/word-str m w)]
            (if (and (string/has-prefix? "(" s)
                     (string/has-suffix? ")" s))
              (string/slice s 1 (- (length s) 1))
              s))
    (string w)))

(defn oracle-eval-form [form-string &opt machine]
  "Evaluate a Lisp oracle form through the Janet Lisp
  machine: the form is read by the machine's reader
  (tokenize + parse) and dispatched to the oracle
  functions above; the result is returned as a string.
  The oracle operations are Janet functions, not Lisp
  builtins. Supported forms:
    (oracle-load [corpus-path])
    (oracle-retrieve hypothesis [k])
    (oracle-dependencies theorem-id)
    (oracle-typecheck expression)
    (oracle-verify proposition proof-term)
    (oracle-axioms theorem-id)
    (oracle-seal proposition proof-term verdict)
    (oracle-require-kernel-proof proposition)
      — always fails with an error string: the kernel is
      unavailable, so no kernel-verified artifact exists.
      Callers that need proof must use this form and treat
      its error as a hard failure, never as a soft verdict."
  (default machine (lm/make-machine))
  (let [[ok word] (protect (lm/parse (lm/tokenize (string form-string)) (machine :symtab)))]
    (if (not ok)
      (string "error: " word)
      (let [parts (lm/word-seq word)]
        (if (empty? parts)
          "error: empty form"
          (let [op (word->string machine (first parts))
                args (map (fn [w] (word->string machine w)) (drop 1 parts))
                arg0 (fn [] (get args 0 ""))
                result
                (case op
                  "oracle-load"
                  (oracle-load (if (empty? args) nil (arg0)))
                  "oracle-retrieve"
                  (oracle-retrieve (arg0)
                                   (if (> (length args) 1)
                                     (scan-number (get args 1))
                                     5))
                  "oracle-dependencies"
                  (oracle-dependencies (arg0))
                  "oracle-typecheck"
                  (oracle-typecheck (arg0))
                  "oracle-verify"
                  (oracle-verify (arg0) (get args 1 ""))
                  "oracle-axioms"
                  (oracle-axioms (arg0))
                  "oracle-seal"
                  (oracle-seal {:proposition (arg0)
                                :proof-term (get args 1 "")
                                :verdict (keyword (get args 2 "unresolved"))})
                  "oracle-require-kernel-proof"
                  (let [[ok res] (protect (require-kernel-proof! (arg0)))]
                    (if ok
                      res
                      (string "error: " res)))
                  (string "error: unknown oracle operation " op))]
            (string/format "%j" result)))))))
