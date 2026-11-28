# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-lisp-parser-rs.janet — reference
# equivalence tests for K52 (Rust Lisp parser, live path).
#
# References:
#  R1 — backend/lisp-rs/parser.rs parse_and_alloc (the
#       LIVE path): tokenize, quote lowering, builtin
#       before symbol, i64-only literals, no string
#       escapes, one top-level expr, trailing tokens
#       ignored, "unexpected end in list" / "unexpected
#       ')'" errors, empty input -> Nil.
#  R2 — the DEAD parse()/parse_expr() path (D1): its `'`
#       arm drops the quoted expr and its parse_list
#       drops every item (from_vec_raw Cons(0, 0)). The
#       live path must NOT show either defect; the tests
#       assert the quoted expr and the list items survive.
#  R3 — K16 (kernels/symbolic/sexp-reader.janet):
#       machine-tokenize / machine-parse must agree with
#       the Rust parser on shared vectors (same tokens,
#       same word trees modulo the builtin/symbol and
#       overflow divergences documented in D6/D7).
#
# Run: janet test-lisp-parser-rs.janet (from kernels/symbolic/).

(import ./lisp-parser-rs :as p)
(import ./lisp-word :as w)
(import ../memory/lisp-heap :as heap)
(import ./sexp-reader :as k16)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn fresh []
  [(w/make-symbol-table) (heap/make-heap)])

(defn parse-sexps [src]
  # Parse with the Rust live path and render as plain
  # sexps (builtins as symbols by opcode name).
  (let [[tbl hp] (fresh)]
    (w/word->sexp (p/parse-value src tbl hp) tbl)))

(defn k16-sexps [src]
  # Same rendering through K16's machine parser.
  (let [tbl (k16/make-symtab)]
    (w/word->sexp (k16/machine-parse (k16/machine-tokenize src) tbl) tbl)))

(defn main [& args]
  # --- tokenizer (R1) ---
  (check "tokenize-basic" (p/tokenize "(+ 1 2)") ["(" "+" "1" "2" ")"])
  (check "tokenize-quote" (p/tokenize "'x") ["'" "x"])
  (check "tokenize-string-spaces"
         (p/tokenize "(print \"hi there\")")
         ["(" "print" "\"hi there\"" ")"])
  (check "tokenize-string-escape-toggles"
         # No escape handling (R1): the \" toggles
         # in_string off, so the string ends early and
         # the rest re-tokenizes.
         (p/tokenize "\"a\\\"b\"")
         ["\"a\\\"" "b\""])
  (check "tokenize-unterminated-string"
         (p/tokenize "\"abc") ["\"abc"])
  (check "tokenize-empty" (p/tokenize "") [])
  (check "tokenize-ws" (p/tokenize "  \t\n\r ") [])
  # --- atoms (R1) ---
  (check "parse-int" (parse-sexps "42") (int/s64 42))
  (check "parse-negative" (parse-sexps "-7") (int/s64 -7))
  (check "parse-plus-int" (parse-sexps "+42") (int/s64 42))
  (check "parse-bool-t" (parse-sexps "#t") true)
  (check "parse-bool-true" (parse-sexps "true") true)
  (check "parse-bool-f" (parse-sexps "#f") false)
  (check "parse-bool-false" (parse-sexps "false") false)
  (check "parse-nil" (parse-sexps "nil") nil)
  (check "parse-null" (parse-sexps "null") nil)
  (check "parse-empty-input" (parse-sexps "") nil)
  (check "parse-string" (parse-sexps "\"hello\"") "hello")
  (check "parse-empty-string" (parse-sexps "\"\"") "")
  (check "parse-symbol" (parse-sexps "foo") (symbol "foo"))
  (check "parse-builtin-plus" (parse-sexps "+") (symbol "+"))
  (check "parse-builtin-eq-alias" (parse-sexps "=") (symbol "eq?"))
  # D3: an oversized literal falls through to a symbol.
  (check "parse-oversized-literal-is-symbol"
         (parse-sexps "99999999999999999999")
         (symbol "99999999999999999999"))
  (check "parse-float-is-symbol" (parse-sexps "1.5") (symbol "1.5"))
  # --- lists (R1) ---
  (check "parse-list" (parse-sexps "(+ 1 2)")
         [(symbol "+") (int/s64 1) (int/s64 2)])
  (check "parse-nested" (parse-sexps "((+ 1 2) 3)")
         [[(symbol "+") (int/s64 1) (int/s64 2)] (int/s64 3)])
  (check "parse-empty-list" (parse-sexps "()") nil)
  (check "parse-quote-form" (parse-sexps "(quote x)")
         [(symbol "quote") (symbol "x")])
  # --- quote lowering, live path (R1, R2) ---
  # The dead path drops the quoted expr (returns the bare
  # symbol `quote`); the live path keeps it.
  (check "parse-quote-shorthand" (parse-sexps "'x")
         [(symbol "quote") (symbol "x")])
  (check "parse-quote-list" (parse-sexps "'(1 2)")
         [(symbol "quote") [(int/s64 1) (int/s64 2)]])
  (check "parse-quote-nested" (parse-sexps "''x")
         [(symbol "quote") [(symbol "quote") (symbol "x")]])
  # The dead path drops every list item (Cons(0, 0)
  # placeholders); the live path keeps them all.
  (check "parse-list-items-survive" (parse-sexps "(a b c d)")
         [(symbol "a") (symbol "b") (symbol "c") (symbol "d")])
  # Quote lowering allocates exactly 4 heap cells
  # (quoted, Nil, Cons(quoted, Nil), Cons(sym, rest)).
  (let [[tbl hp] (fresh)
        before (heap/heap-len hp)]
    (p/parse-and-alloc "'x" tbl hp)
    (check "quote-lowering-allocs-4"
           (- (heap/heap-len hp) before) 4))
  # --- one expr only; trailing tokens ignored (R1) ---
  (check "parse-trailing-ignored" (parse-sexps "(+ 1 2) garbage (")
         [(symbol "+") (int/s64 1) (int/s64 2)])
  (check "parse-trailing-after-atom" (parse-sexps "42 43") (int/s64 42))
  # --- errors (R1) ---
  (check-err "parse-unbalanced"
             (fn [] (parse-sexps "(+ 1 2")) "unexpected end in list")
  (check-err "parse-stray-close"
             (fn [] (parse-sexps ")")) "unexpected ')'")
  # A stray ")" AFTER a complete form is a trailing
  # token and is silently ignored (R1).
  (check "parse-stray-close-is-trailing"
         (parse-sexps "(1))") [(int/s64 1)])
  # D4: a lone quote token errors instead of panicking
  # (Rust slices s[1..0]).
  (check-err "parse-lone-quote-token"
             (fn [] (parse-sexps "\"")) "unterminated string literal")
  # D2: depth cap.
  (let [deep (string/join (array/new-filled 600 "(") "")]
    (check-err "parse-depth-cap"
               (fn [] (parse-sexps deep)) "parser depth exceeded"))
  # --- symbol interning is shared and stable (R1) ---
  (let [[tbl hp] (fresh)]
    (p/parse-and-alloc "(foo bar foo)" tbl hp)
    (check "intern-ids-stable"
           [(w/sym-name tbl 0) (w/sym-name tbl 1)] ["foo" "bar"])
    (check "intern-quote-id"
           (w/sym-name tbl (w/intern! tbl "quote")) "quote"))
  # --- equivalence vs K16 (R3) on shared vectors ---
  # Same tokens (K16's machine tokenizer spaces parens
  # and quote the same way) and same word trees, once
  # both sides are rendered as plain sexps.
  (each src ["42" "-7" "nil" "true" "false" "(+ 1 2)"
             "(quote x)" "'x" "(define x 99)" "((+ 1 2) 3)"
             "()" "(list 1 2 3)" "foo"]
    (check (string "k16-equiv: " src)
           (parse-sexps src) (k16-sexps src)))
  # D6/D7 divergences, asserted explicitly rather than
  # hidden: K16's machine parser comes from the Clojure
  # machine, which has NO #t/#f forms and NO string
  # literals — "#t" and "\"hi\"" parse as SYMBOLS there,
  # while the Rust parser yields Bool true and Str "hi".
  # K16 has no builtin mapping ("+" is a symbol there, a
  # Builtin here — but both render as the symbol "+" so
  # the trees still agree), and K16 ERRORS on an
  # oversized literal where Rust interns a symbol.
  (check "k16-diverge-hash-t"
         [(parse-sexps "#t") (k16-sexps "#t")]
         [true (symbol "#t")])
  (check "k16-diverge-string"
         [(parse-sexps "\"hi\"") (k16-sexps "\"hi\"")]
         ["hi" (symbol "\"hi\"")])
  (check "k16-builtin-renders-same" (parse-sexps "+") (k16-sexps "+"))
  (check-err "k16-oversized-literal-errors"
             (fn [] (k16-sexps "99999999999999999999"))
             "can not convert string")

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
