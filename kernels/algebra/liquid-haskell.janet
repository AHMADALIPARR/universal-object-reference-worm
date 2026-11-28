# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: synthesize-and-verify returns its input unchanged only when it is well-formed and hole-free (valid-ast?), and returns nil otherwise -- it never returns an ill-formed or hole-containing AST as verified.

# kernels/algebra/liquid-haskell.janet — K72: LiquidHaskell
# relational spec.
#
# Native Janet synthesis of the EXECUTABLE computational
# content of:
#   backend/relational-engine/Refinement.hs
#     (SExpr, slen, isWellFormed, containsNoHoles,
#      NonEmptyExpr / ValidAST / QuineProof / Synthesis
#      refinement aliases, evalo, lookupo, fromLst,
#      synthesizeAndVerify, theorem_synthesis_preserves_wf,
#      theorem_evalo_deterministic)
#
# The .hs file is a SPEC with refinement types, not an
# implementation. What is translated here is exactly what
# the spec states as executable content: the three measure
# predicates, the two refinement aliases that reduce to
# them (NonEmptyExpr, ValidAST), evalo/lookupo/fromLst as
# written, and synthesizeAndVerify as written. Nothing is
# invented beyond the spec.
#
# S-expressions are structs:
#   {:tag :sym :name "..."}  {:tag :num :val <int>}
#   {:tag :lst :items [...]} {:tag :hole :id <int>}
#   {:tag :lambda :param "..." :body <expr>}
#   {:tag :app :f <expr> :x <expr>}
#   {:tag :closure :param "..." :body <expr> :env <tuple>}
# Maybe is nil for Nothing and the value for Just.
#
# Deviations / recorded spec issues (each documented):
#  D1. The `trivial` proofs carry zero verification
#      evidence (audit K72 point 9: they assert the
#      property without a proof term). The Janet
#      counterparts are RUNTIME CHECKS, not proofs:
#      check-synthesis-preserves-wf and
#      check-evalo-deterministic evaluate the stated
#      property on given inputs and return a boolean.
#      They prove nothing in general.
#  D2. evalo's App case is reproduced EXACTLY as written,
#      including its two divergences from the JS evalo
#      (audit K72 point 2): (a) it evaluates BOTH f and x
#      against the SAME expected val; (b) fromLst
#      fabricates env keys from integer indices via show,
#      producing bare [name value] pairs — NOT Lst [Sym k,
#      v] entries — so lookupo can never match a variable
#      bound by an App call. An App whose body references
#      its parameter therefore evaluates to nil. This is
#      a SPEC BUG, recorded here and asserted in the
#      tests; it is not "fixed" by inventing semantics
#      the spec does not state.
#  D3. matchesSpec (referenced by the Synthesis alias)
#      and the QuineProof alias (eval p == p) have NO
#      definition in the spec file. Neither is
#      implemented; both are recorded here as missing.
#  D4. evalo's refinement signature demands
#      NonEmptyExpr inputs, but the implementation never
#      checks it. The Janet evalo likewise does not
#      enforce the signature; non-empty-expr? is provided
#      so callers can check it.
#  D5. Depth guard: evalo recurses with no termination
#      argument in the spec (audit K72 point 10:
#      termination is not established). The Janet evalo
#      errors past max-depth 1000.
#  D6. slen counts string BYTES (Janet strings are UTF-8);
#      the spec's `length` counts Haskell Chars. ASCII
#      agrees; non-ASCII symbol names can differ.
#  D7. Numbers are Janet doubles in this module (the spec
#      uses Haskell Int). The tests use small integers,
#      where the two agree exactly.

(def max-depth 1000)

# --- Constructors (original: data SExpr) ---

(defn sym [name] {:tag :sym :name name})
(defn num [n] {:tag :num :val n})
(defn lst [items] {:tag :lst :items (tuple ;items)})
(defn hole [id] {:tag :hole :id id})
(defn lambda [param body] {:tag :lambda :param param :body body})
(defn app [f x] {:tag :app :f f :x x})
(defn closure [param body env] {:tag :closure :param param :body body :env env})

# --- Measures (original: slen / isWellFormed /
#     containsNoHoles) ---

(defn slen [e]
  (case (e :tag)
    :sym (length (e :name))
    :num 1
    :lst (length (e :items))
    :hole 0
    :lambda (+ 1 (slen (e :body)))
    :app (+ 1 (slen (e :f)) (slen (e :x)))
    :closure (+ 1 (slen (e :body)))))

(defn well-formed? [e]
  (case (e :tag)
    :hole false
    :lst (if (empty? (e :items))
           false
           (all well-formed? (e :items)))
    :lambda (well-formed? (e :body))
    :app (and (well-formed? (e :f)) (well-formed? (e :x)))
    :closure (and (well-formed? (e :body)) (well-formed? (e :env)))
    true))

(defn contains-no-holes? [e]
  (case (e :tag)
    :hole false
    :lst (all contains-no-holes? (e :items))
    :lambda (contains-no-holes? (e :body))
    :app (and (contains-no-holes? (e :f)) (contains-no-holes? (e :x)))
    :closure (and (contains-no-holes? (e :body))
                  (contains-no-holes? (e :env)))
    true))

# --- Refinement aliases (original: NonEmptyExpr / ValidAST) ---

(defn non-empty-expr? [e] (> (slen e) 0))
(defn valid-ast? [e] (and (well-formed? e) (contains-no-holes? e)))

# --- lookupo / fromLst / evalo (original, as written; D2) ---

(defn lookupo [k env val]
  (var out nil)
  (var found false)
  (var i 0)
  (while (and (< i (length env)) (not found))
    (let [entry (get env i)]
      (if (and (= :lst (get entry :tag))
               (= 2 (length (get entry :items)))
               (= :sym (get (get (get entry :items) 0) :tag)))
        (let [k2 ((get (entry :items) 0) :name)
              v (get (entry :items) 1)]
          (if (= k k2)
            (do (set found true)
                (when (= v val) (set out v)))
            nil))
        nil))
    (++ i))
  out)

(defn from-lst [e]
  (if (= :lst (e :tag))
    (map (fn [i] [(string i) (get (e :items) i)])
         (range (length (e :items))))
    @[]))

(var evalo nil)
(set evalo
  (fn [expr env val &opt depth]
    (default depth 0)
    (when (> depth max-depth) (error "evalo depth exceeded"))
    (case (expr :tag)
      :sym (lookupo (expr :name) env val)
      :num (if (= expr val) expr nil)
      :lambda (closure (expr :param) (expr :body) (lst env))
      :app (let [fv (evalo (expr :f) env val (+ depth 1))
                 xv (evalo (expr :x) env val (+ depth 1))]
             (if (or (nil? fv) (nil? xv))
               nil
               (if (= :closure (fv :tag))
                 (evalo (fv :body)
                        (array/concat @[[(fv :param) xv]]
                                      (from-lst (fv :env)))
                        val (+ depth 1))
                 nil)))
      nil)))

# --- synthesizeAndVerify (original, as written) ---

(defn synthesize-and-verify [input]
  (cond
    (not (well-formed? input)) nil
    (not (contains-no-holes? input)) nil
    input))

# --- Theorem checks (original: `trivial` proofs; D1) ---
# Runtime checks of the stated properties, not proofs.

(defn check-synthesis-preserves-wf [input]
  (let [r (synthesize-and-verify input)]
    (or (nil? r) (well-formed? r))))

(defn check-evalo-deterministic [e env v1 v2]
  (let [r1 (evalo e env v1)
        r2 (evalo e env v2)]
    (or (nil? r1) (nil? r2) (= r1 r2))))
