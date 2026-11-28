# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-oracle.janet — reference
# equivalence tests for the Lisp oracle interface
# (kernels/symbolic/oracle.janet).
#
# References:
#  R1 — proofs/grh-compact/src/Main.lean (the five main
#       theorems, their types, and their proof terms).
#  R2 — proofs/grh-compact/src/Statements.lean (the four
#       Prop definitions the theorem types name).
#  R3 — proofs/grh-compact/README.md (the recorded axiom
#       closure [propext, Classical.choice, Quot.sound]).
#
# Honest limits (see oracle.janet L1-L5): no Lean kernel
# runs here. oracle-verify checks the recorded axiom
# closure from the source index, not kernel verification.
# The index file kernels/data/grh-declarations.janet may
# or may not exist when these tests run; oracle-load
# falls back to the five seed theorems, and the tests
# accept either :loaded or :seed-only.
#
# Run: janet test-oracle.janet (from kernels/symbolic/).

(import ./oracle :as o)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-true [name got]
  (if got
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got false/nil"))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn hex-char? [c]
  (or (and (>= c 48) (<= c 57))
      (and (>= c 97) (<= c 102))))

(defn hex-hash? [s]
  (and (string? s)
       (= (length s) 71)
       (string/has-prefix? "sha256:" s)
       (all hex-char? (string/bytes (string/slice s 7)))))

(defn main [& args]
  # --- oracle-load ---
  (let [info (o/oracle-load)]
    (check-true "load: status is loaded or seed-only"
                (or (= (info :status) :loaded)
                    (= (info :status) :seed-only)))
    (check-true "load: count is at least 5"
                (>= (info :count) 5))
    (check "load: commit is the pinned commit"
           (info :commit)
           "72fead102f663d5c7a407964a13dc0cf9d977207")
    (check "load: verdict is :source-indexed"
           (info :verdict) :source-indexed)
    # Finding 8: provenance is part of the answer. The
    # index is source text when loaded, the seed when the
    # seed is the fallback; either way the source is named.
    (check-true "load: source is :source-text when loaded, :seed when seed-only"
                (or (and (= (info :status) :loaded) (= (info :source) :source-text))
                    (and (= (info :status) :seed-only) (= (info :source) :seed)))))
  # --- verdict states ---
  (check "states: all seven verdict states are defined"
         o/verdict-states
         [:source-indexed :symbolic-match :numerically-verified
          :kernel-verified :rejected :unresolved :backend-unavailable])
  # --- oracle-retrieve ---
  (let [res (o/oracle-retrieve "riemann")]
    (check-true "retrieve: riemann finds riemannHypothesis in top 5"
                (some (fn [r] (string/has-suffix? "riemannHypothesis" (r :name))) res)))
  (let [res (o/oracle-retrieve "DirichletL")]
    (check-true "retrieve: DirichletL finds at least 3 LFunction theorems"
                (>= (length (filter (fn [r] (string/find "LFunction" (r :name))) res)) 3))
    (check-true "retrieve: every result carries :match :symbolic"
                (all (fn [r] (= (r :match) :symbolic)) res))
    (check-true "retrieve: every result carries :verdict :symbolic-match"
                (all (fn [r] (= (r :verdict) :symbolic-match)) res))
    (check-true "retrieve: every result carries :source :source-text"
                (all (fn [r] (= (r :source) :source-text)) res)))
  (check-true "retrieve: nonsense query returns an empty list"
              (empty? (o/oracle-retrieve "qqqzzz wwww yyyy")))
  (let [res (o/oracle-retrieve "riemannHypothesis")]
    (check-true "retrieve: exact name match ranks first"
                (and (not (empty? res))
                     (string/has-suffix? "riemannHypothesis" ((first res) :name)))))
  # --- oracle-dependencies ---
  (let [deps (o/oracle-dependencies "riemannHypothesis")]
    (check-true "deps: riemannHypothesis names New.zeta_zeros_on_line"
                (index-of "New.zeta_zeros_on_line" (deps :dependencies)))
    (check-true "deps: riemannHypothesis names New.grh"
                (index-of "New.grh" (deps :dependencies)))
    (check "deps: riemannHypothesis file is src/Main.lean"
           (deps :file) "src/Main.lean")
    (check "deps: verdict is :source-indexed"
           (deps :verdict) :source-indexed)
    (check "deps: source is :source-text"
           (deps :source) :source-text))
  (let [deps (o/oracle-dependencies "LFunction_eq_zero_re_of_isPrimitive")]
    (check "deps: isPrimitive depends on LFunction_eq_zero_re"
           (deps :dependencies) ["LFunction_eq_zero_re"]))
  (let [deps (o/oracle-dependencies "no-such-theorem")]
    (check "deps: unknown theorem reports :found false"
           (deps :found) false))
  # --- oracle-typecheck ---
  (check "typecheck: accepts (riemannHypothesis : RiemannHypothesis)"
         ((o/oracle-typecheck "(riemannHypothesis : RiemannHypothesis)") :well-formed) true)
  (check "typecheck: well-formed expression verdict is :symbolic-match"
         ((o/oracle-typecheck "(riemannHypothesis : RiemannHypothesis)") :verdict) :symbolic-match)
  (check "typecheck: rejects unbalanced parens"
         ((o/oracle-typecheck "(riemannHypothesis : RiemannHypothesis") :well-formed) false)
  (check "typecheck: rejects unknown identifiers"
         ((o/oracle-typecheck "(FooBar : Prop)") :well-formed) false)
  (check "typecheck: unknown identifier verdict is :unresolved"
         ((o/oracle-typecheck "(FooBar : Prop)") :verdict) :unresolved)
  (check "typecheck: rejects dotted unknown identifiers"
         ((o/oracle-typecheck "New.unknown_thing") :well-formed) false)
  (check "typecheck: rejects empty input"
         ((o/oracle-typecheck "   ") :well-formed) false)
  (check "typecheck: accepts a known dotted reference"
         ((o/oracle-typecheck "New.grh") :well-formed) true)
  # Finding 8: typecheck results name their provenance too.
  (check "typecheck: source is :source-text"
         ((o/oracle-typecheck "(riemannHypothesis : RiemannHypothesis)") :source) :source-text)
  # --- oracle-verify ---
  (let [v (o/oracle-verify "riemannHypothesis" "New.zeta_zeros_on_line New.grh")]
    (check "verify: riemannHypothesis with recorded proof-term is :source-indexed"
           (v :verdict) :source-indexed)
    (check-true "verify: riemannHypothesis is NOT :kernel-verified"
                (not= (v :verdict) :kernel-verified))
    (check "verify: basis is the recorded axiom closure"
           (v :basis) :recorded-axiom-closure)
    (check "verify: source is :source-text"
           (v :source) :source-text))
  (check "verify: made-up proposition is :unresolved"
         ((o/oracle-verify "myOwnTheorem" "New.grh") :verdict) :unresolved)
  (check "verify: ZM-14 stays :unresolved (no recorded proof)"
         ((o/oracle-verify "ZM-14" "New.grh") :verdict) :unresolved)
  (check "verify: wrong proof-term is :unresolved"
         ((o/oracle-verify "riemannHypothesis" "New.grh") :verdict) :unresolved)
  (check "verify: wrong proof-term for another theorem is :unresolved"
         ((o/oracle-verify "LFunction_eq_zero_re" "New.grh") :verdict) :unresolved)
  (let [v (o/oracle-verify "ZM-02-crt" "crt-reconstruction")]
    (check "verify: ZM-02 CRT reconstruction computed on this host is :numerically-verified"
           (v :verdict) :numerically-verified)
    (check "verify: numerical check computed 1111111110"
           (string (get (v :computed) :reconstruction)) "1111111110")
    (check "verify: numerical result source is :source-text"
           (v :source) :source-text))
  (check "verify: ZM-02-crt with a wrong proof-term is :unresolved"
         ((o/oracle-verify "ZM-02-crt" "New.grh") :verdict) :unresolved)
  (let [v (o/oracle-verify "crt-arbitrary-moduli" "any-proof")]
    (check "verify: crt-arbitrary-moduli is :rejected by the recorded counterexample"
           (v :verdict) :rejected)
    (check-true "verify: rejection names the counterexample"
                (string/find "6, m2=10" (v :counterexample))))
  (check "verify: a kernel re-verification request is :backend-unavailable"
         ((o/oracle-verify "riemannHypothesis" "kernel-reverify") :verdict) :backend-unavailable)
  # Finding 8: the guard. A caller that NEEDS a kernel
  # proof must fail hard, never fall back to a soft verdict.
  (check-err "guard: require-kernel-proof! errors for a recorded theorem"
             (fn [] (o/require-kernel-proof! "riemannHypothesis"))
             "kernel proof required but unavailable")
  (check-err "guard: require-kernel-proof! errors for an unknown proposition"
             (fn [] (o/require-kernel-proof! "ZM-14"))
             "kernel proof required but unavailable")
  # Finding 8: oracle-verify NEVER returns :kernel-verified,
  # across every proposition/proof-term combination the
  # tests exercise. The verdict state is defined but
  # unreachable by design.
  (let [sweep [["riemannHypothesis" "New.zeta_zeros_on_line New.grh"]
               ["riemannHypothesis" "New.grh"]
               ["riemannHypothesis" "kernel"]
               ["riemannHypothesis" "kernel-reverify"]
               ["riemannHypothesis" "kernel-verify"]
               ["riemannZeta_eq_zero_re" "riemannHypothesis"]
               ["LFunction_ne_zero_of_half_lt_re" "New.grh"]
               ["LFunction_eq_zero_re" "New.zeros_on_line New.grh"]
               ["LFunction_eq_zero_re_of_isPrimitive" "fun N _ χ _ ↦ LFunction_eq_zero_re N χ"]
               ["ZM-02-crt" "crt-reconstruction"]
               ["ZM-02-crt" "New.grh"]
               ["crt-arbitrary-moduli" "any-proof"]
               ["ZM-14" "any-proof"]
               ["myOwnTheorem" "New.grh"]]]
    (check-true "guard: no oracle-verify call in the sweep returns :kernel-verified"
                (all (fn [[p pt]]
                       (not= ((o/oracle-verify p pt) :verdict) :kernel-verified))
                     sweep)))
  # --- oracle-axioms ---
  (let [a (o/oracle-axioms "riemannHypothesis")]
    (check "axioms: riemannHypothesis returns exactly the 3 recorded axioms"
           (a :axioms)
           ["propext" "Classical.choice" "Quot.sound"])
    (check "axioms: riemannHypothesis verdict is :source-indexed"
           (a :verdict) :source-indexed)
    (check "axioms: source is :source-text"
           (a :source) :source-text))
  (let [a (o/oracle-axioms "some-other-decl")]
    (check "axioms: other declarations report :unknown"
           (a :axioms) :unknown)
    (check "axioms: non-principal declaration verdict is :backend-unavailable"
           (a :verdict) :backend-unavailable))
  # --- oracle-seal ---
  (let [r {:proposition "riemannHypothesis"
           :proof-term "New.zeta_zeros_on_line New.grh"
           :verdict :source-indexed}
        s1 (o/oracle-seal r)
        s2 (o/oracle-seal r)
        s3 (o/oracle-seal {:proposition "riemannHypothesis"
                           :proof-term "New.zeta_zeros_on_line New.grh"
                           :verdict :unresolved})]
    (check-true "seal: receipt hash is a 64-char hex sha256"
                (hex-hash? (s1 :receipt-hash)))
    (check "seal: deterministic, same receipt gives the same hash"
           (s1 :receipt-hash) (s2 :receipt-hash))
    (check-true "seal: hash changes when the verdict changes"
                (not= (s1 :receipt-hash) (s3 :receipt-hash)))
    (check "seal: sealed is true"
           (s1 :sealed) true)
    (check "seal: sealing does not upgrade the verdict"
           (s1 :verdict) :source-indexed)
    (check "seal: source is :source-text"
           (s1 :source) :source-text))
  (let [s (o/oracle-seal {:proposition "riemannHypothesis"
                          :proof-term "New.zeta_zeros_on_line New.grh"
                          :verdict :source-indexed})]
    (check "seal: a :source-indexed receipt sealed stays :source-indexed"
           (s :verdict) :source-indexed))
  # --- oracle-eval-form (Lisp interface) ---
  (let [out (o/oracle-eval-form "(oracle-axioms riemannHypothesis)")]
    (check-true "eval-form: (oracle-axioms riemannHypothesis) returns the 3 axioms"
                (and (string/find "propext" out)
                     (string/find "Classical.choice" out)
                     (string/find "Quot.sound" out))))
  (let [out (o/oracle-eval-form "(oracle-retrieve \"riemann\" 3)")]
    (check-true "eval-form: (oracle-retrieve \"riemann\" 3) finds riemannHypothesis"
                (string/find "riemannHypothesis" out)))
  (let [out (o/oracle-eval-form "(oracle-verify riemannHypothesis (New.zeta_zeros_on_line New.grh))")]
    (check-true "eval-form: (oracle-verify ...) reports :source-indexed"
                (string/find "source-indexed" out))
    (check-true "eval-form: (oracle-verify ...) does NOT claim :kernel-verified"
                (nil? (string/find "kernel-verified" out))))
  (let [out (o/oracle-eval-form "(oracle-nope x)")]
    (check-true "eval-form: unknown operation reports an error"
                (string/find "error" out)))
  # Finding 8: the Lisp interface exposes the guard too.
  # It returns an error string (eval-form's convention),
  # never a verdict, never a proof claim.
  (let [out (o/oracle-eval-form "(oracle-require-kernel-proof riemannHypothesis)")]
    (check-true "eval-form: (oracle-require-kernel-proof ...) reports an error"
                (string/find "error" out))
    (check-true "eval-form: the guard error names the missing kernel proof"
                (string/find "kernel proof required" out))
    (check-true "eval-form: the guard error never carries a :kernel-verified verdict"
                (nil? (string/find ":verdict :kernel-verified" out))))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
