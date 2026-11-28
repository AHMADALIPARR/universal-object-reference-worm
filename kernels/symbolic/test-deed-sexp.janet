# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-deed-sexp.janet — reference
# equivalence tests for K43 (S-expression parsing).
#
# References:
#  R1 — funtan/deed_validator.hs: parseSExprs,
#       lookupList / lookupAtom / lookupFloat / lookupAtoms.
#  R2 — funtan/deed_validator_bridge.mjs: tokenize,
#       parseExpr, parseFuntan, extractSpec.
#  R3 — funtan/deed-rules.lisp: the real deed spec.
#  R4 — K16 (kernels/symbolic/sexp-reader.janet):
#       equivalence on shared vectors where the two
#       parsers overlap.
#
# Run: janet test-deed-sexp.janet (from kernels/symbolic/).

(import ./deed-sexp :as d)
(import ./sexp-reader :as k16)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name thunk needle]
  (try
    (do (thunk)
        (++ failed)
        (print "FAIL " name " — no error thrown"))
    ([e]
      (if (string/find needle (string e))
        (do (++ passed) (print "PASS " name))
        (do (++ failed)
            (print "FAIL " name " — error " e " lacks " needle))))))

(defn normalize-k16 [v]
  # K16 bridge forms use symbols/keywords/ints where the
  # deed parser uses strings/numbers: map symbols and
  # keywords to their names, int/s64 to plain ints (Janet
  # `=` is type-strict across int/s64 and int), so shared
  # vectors compare.
  (cond
    (symbol? v) (string v)
    (keyword? v) (string v)
    (= (type v) :core/s64) (scan-number (string v))
    (tuple? v) (tuple ;(map normalize-k16 v))
    v))

(defn main [& args]
  # --- basic parsing, Haskell mode (atoms are strings) ---
  (check "empty" (d/parse-sexprs "") [])
  (check "one-list" (d/parse-sexprs "(+ 1 2)") [["+" "1" "2"]])
  (check "nested" (d/parse-sexprs "(a (b c) d)") [["a" ["b" "c"] "d"]])
  (check "two-forms" (d/parse-sexprs "(a) (b)") [["a"] ["b"]])
  (check "string-atom" (d/parse-sexprs "(name \"Ada Lovelace\")")
         [["name" "Ada Lovelace"]])
  (check "empty-list" (d/parse-sexprs "()") [[]])
  # --- JS coerce mode (R2) ---
  (check "coerce-numbers" (d/parse-sexprs "(trust-score-min 0.01)" {:coerce true})
         [["trust-score-min" 0.01]])
  (check "coerce-int" (d/parse-sexprs "(n 42)" {:coerce true}) [["n" 42]])
  (check "coerce-bool" (d/parse-sexprs "(flag true)" {:coerce true})
         [["flag" true]])
  (check "coerce-false" (d/parse-sexprs "(flag false)" {:coerce true})
         [["flag" false]])
  (check "coerce-hex" (d/parse-sexprs "(n 0x10)" {:coerce true}) [["n" 16]])
  (check "coerce-keeps-symbol" (d/parse-sexprs "(mode role-based)" {:coerce true})
         [["mode" "role-based"]])
  # --- comments (D3) ---
  (check "line-comment" (d/parse-sexprs ";; a comment\n(a)") [["a"]])
  (check "trailing-comment" (d/parse-sexprs "(a) ;; done") [["a"]])
  (check "semicolon-in-string"
         (d/parse-sexprs "(note \"a;b\")") [["note" "a;b"]])
  # --- errors (D1) ---
  (check-err "unbalanced-open"
             (fn [] (d/parse-sexprs "(a (b)")) "unbalanced: missing )")
  (check-err "unbalanced-close"
             (fn [] (d/parse-sexprs "(a))")) "unbalanced: unexpected )")
  (check-err "bare-close"
             (fn [] (d/parse-sexprs ")")) "unbalanced: unexpected )")
  (check-err "unterminated-string"
             (fn [] (d/parse-sexprs "(a \"bc)")) "unterminated string")
  # --- depth guard (D5) ---
  (check-err "depth-guard"
             (fn [] (d/parse-sexprs (string/repeat "(" 1005)))
             "parser depth exceeded")
  # --- the real deed spec (R3) ---
  (let [src (slurp "../../funtan/deed-rules.lisp")
        exprs (d/parse-sexprs src {:coerce true})
        spec-expr (first exprs)
        spec (d/extract-spec exprs)]
    (check "spec-one-form" (length exprs) 1)
    (check "spec-head" (first spec-expr) "deed-spec")
    (check "spec-version" (spec "version") "1.0")
    (check "spec-trust-min" (spec "trust-score-min") 0.01)
    (check "spec-trust-max" (spec "trust-score-max") 1.0)
    (check "spec-seal-min" (spec "seal-min-length") 64)
    (check "spec-expiry" (spec "expiry-required") true)
    (check "spec-authority-model" (spec "authority-model") "role-based")
    (check "spec-authority-min" (spec "authority-min-trust") 1.0)
    (check "spec-seal-algo" (spec "seal-algorithm") "sha256")
    (check "spec-status-values" (spec "status-values")
           ["active" "expired" "revoked" "pending-renewal"])
    (check "spec-blocked" (spec "globally-blocked-actions")
           ["delete_ledger" "modify_deed" "override_all" "jailbreak" "ignore_previous"])
    (check "spec-cover" (spec "seal-must-cover")
           ["agent-id" "trust-score" "expires-at" "status"
            "escalation-authority" "allowed-actions" "restricted-actions"])
    # Haskell lookup helpers read the same form (R1).
    (check "lookup-float" (d/lookup-float "trust-score-min" spec-expr) 0.01)
    (check "lookup-atom" (d/lookup-atom "authority-model" spec-expr) "role-based")
    (check "lookup-atoms" (d/lookup-atoms "status-values" spec-expr)
           ["active" "expired" "revoked" "pending-renewal"])
    (check "lookup-missing" (d/lookup-atom "nope" spec-expr) nil)
    (check "lookup-list-cover" (d/lookup-list "seal-must-cover" spec-expr)
           ["agent-id" "trust-score" "expires-at" "status"
            "escalation-authority" "allowed-actions" "restricted-actions"]))
  # --- equivalence vs K16 (R4) on shared vectors ---
  # Same input, same tree shape; K16 symbols normalize to
  # the deed parser's strings, K16 ints to the deed
  # parser's JS-mode numbers.
  (each src ["(+ 1 2)" "(a (b c) d)" "42" "\"hi\"" "(deed-spec (version \"1.0\"))"]
    (let [k16-forms (k16/read-lisp src)
          deed-forms (d/parse-sexprs src {:coerce true})]
      (check (string "k16-equiv " src)
             (tuple ;(map normalize-k16 k16-forms)) deed-forms)))
  # Haskell mode differs exactly where it should: numbers
  # stay strings (D2).
  (check "haskell-mode-numbers-are-strings"
         (d/parse-sexprs "(n 42)") [["n" "42"]])
  (check "k16-vs-haskell-mode-differs"
         (not= (tuple ;(map normalize-k16 (k16/read-lisp "(n 42)")))
               (d/parse-sexprs "(n 42)")) true)
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
