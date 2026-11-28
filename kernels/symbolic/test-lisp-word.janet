# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-lisp-word.janet — reference
# equivalence tests for K54 (word/symbol/env model).
#
# References:
#  R1 — backend/lisp-rs/word.rs: Tag 0–9, Word variants,
#       SymbolTable interning, builtins 0–14.
#  R2 — backend/lisp-rs/env.rs: EnvStore frames (global
#       0), get walks the parent chain, define writes the
#       named frame, set walks up else defines, mark_roots
#       / mark_word follow Cons/Closure heap pointers only.
#
# Run: janet test-lisp-word.janet (from kernels/symbolic/).

(import ./lisp-word :as w)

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

(defn main [& args]
  # --- tags (R1: word.rs Tag repr u8) ---
  (check "tag-numbers"
         [(w/word-tag-number (w/nil-word))
          (w/word-tag-number (w/bool-word true))
          (w/word-tag-number (w/int-word 1))
          (w/word-tag-number (w/sym-word 0))
          (w/word-tag-number (w/cons-word (w/nil-word) (w/nil-word)))
          (w/word-tag-number (w/closure-word (w/nil-word) (w/nil-word) 0))
          (w/word-tag-number (w/agent-word 3))
          (w/word-tag-number (w/trust-word 4))
          (w/word-tag-number (w/builtin-word 3))
          (w/word-tag-number (w/str-word 0))]
         [0 1 2 3 4 5 6 7 8 9])
  # --- truthiness / atom (R1: is_truthy, is_atom) ---
  (check "truthy-nil" (w/is-truthy? (w/nil-word)) false)
  (check "truthy-false" (w/is-truthy? (w/bool-word false)) false)
  (check "truthy-true" (w/is-truthy? (w/bool-word true)) true)
  (check "truthy-zero" (w/is-truthy? (w/int-word 0)) true)
  (check "truthy-str" (w/is-truthy? (w/str-word 0)) true)
  (check "atom-int" (w/is-atom? (w/int-word 1)) true)
  (check "atom-cons" (w/is-atom? (w/cons-word (w/nil-word) (w/nil-word))) false)
  (check "atom-cons-ptr" (w/is-atom? (w/cons-ptr-word 0 1)) false)
  (check "atom-closure" (w/is-atom? (w/closure-word (w/nil-word) (w/nil-word) 0)) true)
  # --- cons identity (D2: Rust PartialEq on Cons ptrs) ---
  (check "cons-identity-distinct"
         (w/word-eq? (w/cons-word (w/int-word 1) (w/int-word 2))
                     (w/cons-word (w/int-word 1) (w/int-word 2)))
         false)
  (let [c (w/cons-word (w/int-word 1) (w/int-word 2))]
    (check "cons-identity-same" (w/word-eq? c c) true))
  (check "int-eq" (w/word-eq? (w/int-word 5) (w/int-word 5)) true)
  (check "int-neq" (w/word-eq? (w/int-word 5) (w/int-word 6)) false)
  # --- builtins (R1: word::builtins 0–14) ---
  (check "builtin-opcodes"
         [(w/builtin-for-name "cons") (w/builtin-for-name "car")
          (w/builtin-for-name "cdr") (w/builtin-for-name "+")
          (w/builtin-for-name "-") (w/builtin-for-name "*")
          (w/builtin-for-name "/") (w/builtin-for-name "eq?")
          (w/builtin-for-name "=") (w/builtin-for-name "null?")
          (w/builtin-for-name "atom?") (w/builtin-for-name "list")
          (w/builtin-for-name "not") (w/builtin-for-name "print")
          (w/builtin-for-name "<") (w/builtin-for-name ">")
          (w/builtin-for-name "nope")]
         [0 1 2 3 4 5 6 7 7 8 9 10 11 12 13 14 nil])
  (check "builtin-name-7" (w/builtin-name 7) "eq?")
  (check "builtin-name-14" (w/builtin-name 14) ">")
  (check "builtin-name-bad" (w/builtin-name 99) nil)
  # --- symbol table (R1: intern/name/intern_str/str_val) ---
  (let [tbl (w/make-symbol-table)]
    (check "intern-first" (w/intern! tbl "foo") 0)
    (check "intern-second" (w/intern! tbl "bar") 1)
    (check "intern-stable" (w/intern! tbl "foo") 0)
    (check "sym-name-0" (w/sym-name tbl 0) "foo")
    (check "sym-name-1" (w/sym-name tbl 1) "bar")
    (check "sym-name-missing" (w/sym-name tbl 9) nil)
    (check "intern-str-first" (w/intern-str! tbl "hello") 0)
    (check "intern-str-stable" (w/intern-str! tbl "hello") 0)
    (check "str-val-0" (w/str-val tbl 0) "hello")
    (check "str-val-missing" (w/str-val tbl 7) nil)
    # Symbol and string ids live in separate namespaces.
    (check "sym-str-namespaces-separate" (w/intern! tbl "hello") 2))
  # --- env store (R2: EnvStore) ---
  (let [store (w/make-env-store)
        tbl (w/make-symbol-table)
        x (w/intern! tbl "x")
        y (w/intern! tbl "y")]
    (check "global-id" (w/env-global-id store) 0)
    (check "get-unbound" (w/env-get store 0 x) nil)
    (w/env-define! store 0 x (w/int-word 99))
    (check "get-global" (w/env-get store 0 x) (w/int-word 99))
    (let [child (w/env-extend! store 0)]
      (check "child-id" child 1)
      (check "get-parent-chain" (w/env-get store child x) (w/int-word 99))
      (w/env-define! store child y (w/int-word 7))
      (check "get-child-local" (w/env-get store child y) (w/int-word 7))
      (check "define-local-only" (w/env-get store 0 y) nil)
      # set! walks up and writes in the frame that holds it.
      (w/env-set! store child x (w/int-word 5))
      (check "set-writes-parent" (w/env-get store 0 x) (w/int-word 5))
      (check "set-visible-in-child" (w/env-get store child x) (w/int-word 5))
      # set! of an unbound name defines it in the given frame.
      (let [z (w/intern! tbl "z")]
        (w/env-set! store child z (w/int-word 3))
        (check "set-defines-in-frame" (w/env-get store child z) (w/int-word 3))
        (check "set-define-not-in-parent" (w/env-get store 0 z) nil)))
    # D5: unknown frames no-op, lookups return nil.
    (check "get-unknown-frame" (w/env-get store 999 x) nil)
    (w/env-define! store 999 x (w/int-word 1))
    (check "define-unknown-frame-noop" (w/env-get store 999 x) nil)
    (w/env-set! store 999 x (w/int-word 2))
    (check "set-unknown-frame-noop" (w/env-get store 999 x) nil))
  # --- mark_word / mark_roots (R2) ---
  (let [store (w/make-env-store)
        tbl (w/make-symbol-table)
        x (w/intern! tbl "x")
        marked @[]]
    (w/env-define! store 0 x (w/cons-ptr-word 4 9))
    (w/env-define! store 0 (w/intern! tbl "c")
                   (w/closure-word 2 3 0))
    (w/env-define! store 0 (w/intern! tbl "plain") (w/int-word 1))
    (w/env-mark-roots store (fn [ptr] (array/push marked ptr)))
    (check "mark-roots-ptrs" (tuple ;(sorted marked)) [2 3 4 9])
    # Symbol/Str/Agent/Trust contribute no roots.
    (let [seen @[]]
      (w/mark-word (w/sym-word 0) (fn [p] (array/push seen p)))
      (w/mark-word (w/agent-word 0) (fn [p] (array/push seen p)))
      (w/mark-word (w/int-word 1) (fn [p] (array/push seen p)))
      (check "mark-word-non-roots" (tuple ;seen) [])))
  # --- word->sexp ---
  (let [tbl (w/make-symbol-table)
        x (w/intern! tbl "x")]
    (check "sexp-list"
           (w/word->sexp
             (w/cons-word (w/sym-word x)
                          (w/cons-word (w/int-word 1) (w/nil-word)))
             tbl)
           [(symbol "x") (int/s64 1)])
    (check "sexp-builtin"
           (w/word->sexp (w/builtin-word 3) tbl) (symbol "+"))
    (check "sexp-dotted"
           (w/word->sexp (w/cons-word (w/int-word 1) (w/int-word 2)) tbl)
           [:dotted [(int/s64 1)] (int/s64 2)])
    (check-err "sexp-cons-ptr-errors"
               (fn [] (w/word->sexp (w/cons-ptr-word 0 1) tbl))
               "heap word outside a heap context"))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
