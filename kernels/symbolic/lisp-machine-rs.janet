# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Evaluation is lexically scoped and deterministic: a lambda body runs in its defining environment extended by its parameters, car(cons a b) = a and cdr(cons a b) = b, and the same expression in the same environment always yields the same value.

# kernels/symbolic/lisp-machine-rs.janet — K51: Lisp
# tree-walking evaluator (Rust machine).
#
# Native Janet synthesis of the originals:
#   backend/lisp-rs/eval.rs (457 lines)
#     Evaluator / EvalError / apply_builtin
#   backend/lisp-rs/word.rs builtins 0–14
#   backend/lisp-rs/machine.rs install_builtins / eval_str
#     (eval_str / eval_expr / display)
# See audit/kernels.md K51.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: the machine owns a K53 heap, a K54 symbol table
# and a K54 env store, exactly as LispMachine does. The
# evaluator itself works over native K54 value words
# (audit K51 point 13: no heap indices in the evaluator);
# eval-str parses with K52 into the heap and dereferences
# into value words first. Builtins 0–14 are installed in
# the global env under their standard names, exactly as
# machine.rs install_builtins does (including "=" -> EQ).
#
# Special forms: quote / if / lambda / define / set! /
# begin / let / cond / and / or. Builtins: CONS 0, CAR 1,
# CDR 2, ADD 3, SUB 4, MUL 5, DIV 6, EQ 7, NULL_P 8,
# ATOM_P 9, LIST 10, NOT 11, PRINT 12, LT 13, GT 14.
# i64 truncating division; no Float type anywhere.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. bind_params FIXED, not reproduced. Rust
#      bind_params binds ONLY the first parameter of a
#      Cons param list (eval.rs: args.into_iter().next(),
#      comment "full variadic support in Phase 2") —
#      multi-param lambdas silently drop args after the
#      first, so the machine's own test (square 7) only
#      ever passes with one parameter. The Janet version
#      binds ALL parameters positionally (missing args
#      become Nil, extra args are ignored). A bare Symbol
#      param still binds the whole arg list via make-list,
#      as in Rust.
#  D2. eval_if else-presence. Rust checks `rest2 != 0`
#      where rest2 is a heap POINTER and 0 is the
#      empty-list sentinel — but heap cell 0 is a real
#      cell (the first allocation), so a list whose cdr
#      cell is at index 0 is misread as "no else". The
#      direct-value model has no sentinel collision: else
#      is present iff the rest word is not Nil.
#  D3. eval_let dead block NOT reproduced. Rust eval_let
#      allocates the bindings word twice (a dead `bind_ptr`
#      block, immediately redone with "Re-do: bindings_word
#      IS the first cell"). The Janet version allocates
#      nothing extra; bindings are evaluated in the parent
#      frame and defined in the child frame, as specified.
#  D4. Wrapping arithmetic. Rust `+`/`*` are plain i64
#      ops (wrapping in release, panic in debug — no
#      checked ops read, audit K51 point 6). Janet int/s64
#      arithmetic wraps silently, matching the release
#      behavior. Division of i64-min by -1 returns i64-min
#      (wrapping release semantics) instead of panicking.
#  D5. print is logged, not printed to stdout directly
#      by the test path: each PRINT appends its line to
#      the machine's :print-log (and prints it, as Rust
#      does with print!/println!). The return value is the
#      last arg, or Nil with no args, exactly as in Rust.
#  D6. Depth limit 512 preserved (MAX_DEPTH). Rust
#      checks `depth > MAX_DEPTH` before incrementing;
#      the Janet eval carries the same counter and errors
#      "stack overflow — recursion limit reached".
#  D7. Error strings match the Rust EvalError Display
#      forms: "unbound symbol: <name>",
#      "type error: expected <e>, got <g>",
#      "arity error: <form> expects <e> args, got <n>",
#      "invalid heap pointer: <n>", "division by zero",
#      "stack overflow — recursion limit reached",
#      "parse error: <msg>".
#  D8. Where the Rust machine DIFFERS from K1
#      (janet/lisp-machine.janet): the Rust machine
#      pre-binds all 16 builtin names in the global env
#      (K1's Clojure original never did — K1 D6, the bug
#      where no call could ever run); the Rust machine
#      has Agent/Trust words (self-evaluating, no ops —
#      K1 has no such words); the Rust machine has real
#      closures capturing an env frame id (K1 has no
#      lambda/define at all — its evaluator is a fixed
#      dispatch on + - * cons car cdr quote list); the
#      Rust depth cap is 512 (K1's is 1000); the Rust
#      heap is a real indexed store behind the parser
#      (K1 D5: heap dropped as dead code).

(import ./lisp-word :as w)
(import ../memory/lisp-heap :as heap)
(import ./lisp-parser-rs :as parser)

(def max-depth 512)
(def i64-min (int/s64 "-9223372036854775808"))
(def s64-zero (int/s64 0))

(defn quot-trunc [a b]
  # Rust i64 `/`: truncating division. Janet `div` floors,
  # so adjust by one when the remainder is non-zero and
  # the operands have opposite signs. i64-min / -1 wraps
  # to i64-min (D4, release semantics).
  (when (= b s64-zero) (error "division by zero"))
  (if (and (= a i64-min) (= b (int/s64 -1)))
    i64-min
    (let [q (div a b)
          r (% a b)]
      (if (and (not= r s64-zero)
               (or (and (< a s64-zero) (> b s64-zero))
                   (and (> a s64-zero) (< b s64-zero))))
        (+ q (int/s64 1))
        q))))

(defn- word-tag-name [word]
  # Rust format!("{:?}", word.tag()) — the Debug name of
  # the Tag enum.
  (cond
    (= (word :tag) :nil) "Nil"
    (= (word :tag) :bool) "Bool"
    (= (word :tag) :int) "Integer"
    (= (word :tag) :sym) "Symbol"
    (or (= (word :tag) :cons) (= (word :tag) :cons-ptr)) "Cons"
    (= (word :tag) :closure) "Closure"
    (= (word :tag) :agent) "Agent"
    (= (word :tag) :trust) "Trust"
    (= (word :tag) :builtin) "Builtin"
    (= (word :tag) :str) "Str"
    "?"))

(defn- type-error [expected got-word]
  (error (string "type error: expected " expected
                 ", got " (word-tag-name got-word))))

(defn- arity-error [form expected got]
  (error (string "arity error: " form " expects " expected
                 " args, got " got)))

(defn make-rs-machine [&opt agent]
  (default agent "METATRON")
  (let [m @{:symtab (w/make-symbol-table)
            :env (w/make-env-store)
            :heap (heap/make-heap)
            :print-log @[]
            :agent agent}]
    # install_builtins (machine.rs): all 16 names in the
    # global env, including "=" -> EQ.
    (each [name op] [["cons" 0] ["car" 1] ["cdr" 2]
                     ["+" 3] ["-" 4] ["*" 5] ["/" 6]
                     ["eq?" 7] ["=" 7] ["null?" 8] ["atom?" 9]
                     ["list" 10] ["not" 11] ["print" 12]
                     ["<" 13] [">" 14]]
      (let [sym-id (w/intern! (m :symtab) name)]
        (w/env-define! (m :env) 0 sym-id (w/builtin-word op))))
    m))

# --- Display (original: LispMachine::display) ---
(defn word-str-depth [m word depth]
  (if (> depth 32)
    "..."
    (cond
      (= (word :tag) :nil) "nil"
      (= (word :tag) :bool) (if (word :val) "#t" "#f")
      (= (word :tag) :int) (string (word :val))
      (= (word :tag) :sym)
      (or (w/sym-name (m :symtab) (word :id)) "?")
      (= (word :tag) :str)
      (string "\"" (or (w/str-val (m :symtab) (word :id)) "") "\"")
      (= (word :tag) :builtin)
      (string "#<builtin:" (word :op) ">")
      (= (word :tag) :agent)
      (string "#<agent:" (word :id) ">")
      (= (word :tag) :trust)
      (string "#<trust:" (word :id) ">")
      (= (word :tag) :closure) "#<closure>"
      (= (word :tag) :cons)
      (let [parts @[]]
        (var cur word)
        (while (= (cur :tag) :cons)
          (array/push parts (word-str-depth m (cur :car) (+ depth 1)))
          (set cur (cur :cdr)))
        (if (= (cur :tag) :nil)
          (string "(" (string/join parts " ") ")")
          (string "(" (string/join parts " ") " . "
                  (word-str-depth m cur (+ depth 1)) ")")))
      "?")))

(defn word-str [m word]
  (word-str-depth m word 0))

# --- Helpers ---
(defn- list-head [word]
  # Original: list_head(ptr) -> (car_word, cdr_ptr).
  # Nil -> (Nil, Nil); Cons -> (car, cdr); any other word
  # -> (word, Nil).
  (cond
    (= (word :tag) :nil) [(w/nil-word) (w/nil-word)]
    (= (word :tag) :cons) [(word :car) (word :cdr)]
    [word (w/nil-word)]))

(defn- list-words [word]
  # All elements of a proper list, as an array.
  (let [out @[]]
    (var cur word)
    (while (= (cur :tag) :cons)
      (array/push out (cur :car))
      (set cur (cur :cdr)))
    out))

(defn make-list [items]
  (var result (w/nil-word))
  (each item (reverse items)
    (set result (w/cons-word item result)))
  result)

# --- Evaluator (original: Evaluator) ---
(var eval-fn nil)
(var eval-args-fn nil)
(var apply-fn nil)

(defn- eval-special [m car-name cdr-word frame-id depth]
  (cond
    (= car-name "quote")
    (first (list-head cdr-word))

    (= car-name "if")
    (let [[cond-expr rest] (list-head cdr-word)
          [then-expr rest2] (list-head rest)
          cond-val (eval-fn m cond-expr frame-id (+ depth 1))]
      (if (w/is-truthy? cond-val)
        (eval-fn m then-expr frame-id (+ depth 1))
        (if (not (w/is-nil? rest2))
          (let [[else-expr _] (list-head rest2)]
            (eval-fn m else-expr frame-id (+ depth 1)))
          (w/nil-word))))

    (= car-name "lambda")
    (let [[params rest] (list-head cdr-word)
          [body _] (list-head rest)]
      (w/closure-word params body frame-id))

    (= car-name "define")
    (let [[name-word rest] (list-head cdr-word)
          [val-expr _] (list-head rest)]
      (when (not (= (name-word :tag) :sym))
        (type-error "symbol" name-word))
      (let [val (eval-fn m val-expr frame-id (+ depth 1))]
        (w/env-define! (m :env) frame-id (name-word :id) val)
        (w/sym-word (name-word :id))))

    (= car-name "set!")
    (let [[name-word rest] (list-head cdr-word)
          [val-expr _] (list-head rest)]
      (when (not (= (name-word :tag) :sym))
        (type-error "symbol" name-word))
      (let [val (eval-fn m val-expr frame-id (+ depth 1))]
        (w/env-set! (m :env) frame-id (name-word :id) val)
        (w/nil-word)))

    (= car-name "begin")
    (let [result (w/nil-word)]
      (var r result)
      (each expr (list-words cdr-word)
        (set r (eval-fn m expr frame-id (+ depth 1))))
      r)

    (= car-name "let")
    (let [[bindings-word rest] (list-head cdr-word)
          [body-expr _] (list-head rest)
          child (w/env-extend! (m :env) frame-id)]
      # Bindings ((sym val) ...) evaluated in the PARENT
      # frame (D3: no dead double allocation).
      (each binding (list-words bindings-word)
        (let [[sym-word val-rest] (list-head binding)
              [val-expr _] (list-head val-rest)]
          (when (not (= (sym-word :tag) :sym))
            (type-error "symbol" sym-word))
          (let [val (eval-fn m val-expr frame-id (+ depth 1))]
            (w/env-define! (m :env) child (sym-word :id) val))))
      (eval-fn m body-expr child (+ depth 1)))

    (= car-name "cond")
    (let [result (w/nil-word)]
      (var r result)
      (var done false)
      (each clause (list-words cdr-word)
        (when (not done)
          (let [[test-expr body-rest] (list-head clause)
                is-else (and (= (test-expr :tag) :sym)
                             (= (w/sym-name (m :symtab) (test-expr :id))
                                "else"))]
            (when (or is-else
                      (w/is-truthy?
                        (eval-fn m test-expr frame-id (+ depth 1))))
              (let [[body-expr _] (list-head body-rest)]
                (set r (eval-fn m body-expr frame-id (+ depth 1)))
                (set done true))))))
      r)

    (= car-name "and")
    (let [result (w/bool-word true)]
      (var r result)
      (var done false)
      (each expr (list-words cdr-word)
        (when (not done)
          (set r (eval-fn m expr frame-id (+ depth 1)))
          (when (not (w/is-truthy? r))
            (set r (w/bool-word false))
            (set done true))))
      r)

    (= car-name "or")
    (let [result (w/bool-word false)]
      (var r result)
      (var done false)
      (each expr (list-words cdr-word)
        (when (not done)
          (let [v (eval-fn m expr frame-id (+ depth 1))]
            (when (w/is-truthy? v)
              (set r v)
              (set done true)))))
      r)))

(defn- bind-params [m params args frame-id]
  # D1: ALL parameters are bound positionally (the Rust
  # text binds only the first). Missing args become Nil;
  # extra args are ignored. A bare Symbol param binds the
  # whole arg list via make-list, as in Rust.
  (cond
    (= (params :tag) :nil) nil
    (= (params :tag) :cons)
    (do
      (var i 0)
      (each param (list-words params)
        (when (= (param :tag) :sym)
          (w/env-define! (m :env) frame-id (param :id)
                         (or (get args i) (w/nil-word))))
        (++ i)))
    (= (params :tag) :sym)
    (w/env-define! (m :env) frame-id (params :id)
                   (make-list args))))

(defn- apply-builtin [m op args]
  (cond
    (= op 0) # CONS
    (w/cons-word (or (get args 0) (w/nil-word))
                 (or (get args 1) (w/nil-word)))

    (= op 1) # CAR
    (let [a (or (get args 0) (w/nil-word))]
      (if (= (a :tag) :cons)
        (a :car)
        (type-error "cons" a)))

    (= op 2) # CDR
    (let [a (or (get args 0) (w/nil-word))]
      (if (= (a :tag) :cons)
        (a :cdr)
        (type-error "cons" a)))

    (= op 3) # ADD: n-ary fold from 0, ints only.
    (do
      (var sum s64-zero)
      (each a args
        (if (= (a :tag) :int)
          (set sum (+ sum (a :val)))
          (type-error "integer" a)))
      (w/int-word sum))

    (= op 4) # SUB: 1 arg negates, 2 args subtract.
    (cond
      (and (= (length args) 2)
           (= ((get args 0) :tag) :int)
           (= ((get args 1) :tag) :int))
      (w/int-word (- ((get args 0) :val) ((get args 1) :val)))
      (and (= (length args) 1)
           (= ((get args 0) :tag) :int))
      (w/int-word (- (int/s64 0) ((get args 0) :val)))
      (arity-error "-" "1 or 2" (length args)))

    (= op 5) # MUL: n-ary fold from 1, ints only.
    (do
      (var prod (int/s64 1))
      (each a args
        (if (= (a :tag) :int)
          (set prod (* prod (a :val)))
          (type-error "integer" a)))
      (w/int-word prod))

    (= op 6) # DIV: 2 args, truncating, DivZero on 0.
    (cond
      (and (= (length args) 2)
           (= ((get args 0) :tag) :int)
           (= ((get args 1) :tag) :int))
      (w/int-word (quot-trunc ((get args 0) :val)
                              ((get args 1) :val)))
      (arity-error "/" "2" (length args)))

    (= op 7) # EQ: pairwise windows(2).all — true for
    # 0 or 1 args, conses equal by identity (D2).
    (do
      (var equal true)
      (each i (range (- (length args) 1))
        (when (not (w/word-eq? (get args i) (get args (+ i 1))))
          (set equal false)))
      (w/bool-word equal))

    (= op 8) # NULL_P
    (w/bool-word (if (empty? args)
                   true
                   (w/is-nil? (get args 0))))

    (= op 9) # ATOM_P
    (w/bool-word (if (empty? args)
                   true
                   (w/is-atom? (get args 0))))

    (= op 10) # LIST
    (make-list args)

    (= op 11) # NOT
    (w/bool-word (not (if (empty? args)
                        false
                        (w/is-truthy? (get args 0)))))

    (= op 12) # PRINT: print each arg + space, newline;
    # return the last arg, or Nil.
    (do
      (let [line (string
                   (string/join (map (fn [a] (word-str m a)) args)
                                " ")
                   (if (empty? args) "" " "))]
        (array/push (m :print-log) line)
        (print line))
      (or (last args) (w/nil-word)))

    (= op 13) # LT
    (cond
      (and (= (length args) 2)
           (= ((get args 0) :tag) :int)
           (= ((get args 1) :tag) :int))
      (w/bool-word (< ((get args 0) :val) ((get args 1) :val)))
      (error (string "type error: expected integer integer"
                     ", got other")))

    (= op 14) # GT
    (cond
      (and (= (length args) 2)
           (= ((get args 0) :tag) :int)
           (= ((get args 1) :tag) :int))
      (w/bool-word (> ((get args 0) :val) ((get args 1) :val)))
      (error (string "type error: expected integer integer"
                     ", got other")))

    (error (string "type error: expected known builtin, got opcode "
                   op))))

(set eval-args-fn
  (fn [m args-word frame-id depth]
    (let [out @[]]
      (each expr (list-words args-word)
        (array/push out (eval-fn m expr frame-id (+ depth 1))))
      (tuple ;out))))

(set apply-fn
  (fn [m func args depth]
    (cond
      (= (func :tag) :builtin)
      (apply-builtin m (func :op) args)

      (= (func :tag) :closure)
      (let [call-frame (w/env-extend! (m :env) (func :env-id))]
        (bind-params m (func :params) args call-frame)
        (eval-fn m (func :body) call-frame (+ depth 1)))

      (type-error "closure or builtin" func))))

(set eval-fn
  (fn [m expr frame-id depth]
    (when (> depth max-depth)
      (error "stack overflow — recursion limit reached"))
    (let [tag (expr :tag)]
      (cond
        (or (= tag :nil) (= tag :bool) (= tag :int)
            (= tag :str) (= tag :builtin) (= tag :closure)
            (= tag :agent) (= tag :trust))
        expr

        (= tag :sym)
        (let [v (w/env-get (m :env) frame-id (expr :id))]
          (if v
            v
            (error (string "unbound symbol: "
                           (or (w/sym-name (m :symtab) (expr :id))
                               "?")))))

        (= tag :cons)
        (let [car (expr :car)
              cdr (expr :cdr)]
          (if (and (= (car :tag) :sym)
                   (let [n (w/sym-name (m :symtab) (car :id))]
                     (and n (or (= n "quote") (= n "if")
                                (= n "lambda") (= n "define")
                                (= n "set!") (= n "begin")
                                (= n "let") (= n "cond")
                                (= n "and") (= n "or")))))
            (eval-special m (w/sym-name (m :symtab) (car :id))
                          cdr frame-id depth)
            (let [func (eval-fn m car frame-id (+ depth 1))
                  args (eval-args-fn m cdr frame-id depth)]
              (apply-fn m func args (+ depth 1)))))

        (error (string "cannot evaluate word tag: " tag))))))

(defn rs-eval [m expr frame-id]
  (eval-fn m expr frame-id 0))

(defn rs-eval-str [m input]
  # Original: LispMachine::eval_str — parse_and_alloc
  # into the heap, then eval_expr in the global frame.
  (let [word (parser/parse-and-alloc input (m :symtab) (m :heap))
        value (heap/heap-word->value (m :heap) word)]
    (rs-eval m value 0)))
