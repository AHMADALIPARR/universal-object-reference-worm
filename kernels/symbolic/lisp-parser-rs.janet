# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Parsing allocates a proper heap Cons chain containing exactly the parsed forms in order, every cell index resolves to an allocated cell, and interning assigns each distinct symbol one stable id.

# kernels/symbolic/lisp-parser-rs.janet — K52: Lisp
# s-expression parser (Rust machine).
#
# Native Janet synthesis of the original:
#   backend/lisp-rs/parser.rs (244 lines)
#     tokenize / parse_and_alloc / parse_and_alloc_expr /
#     parse_and_alloc_list / builtin_for
#     (plus the dead parse / parse_expr / parse_list /
#     Word::from_vec_raw path — see D1)
# See audit/kernels.md K52.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# LIVE PATH ONLY. parser.rs has TWO parse paths:
#  - parse_and_alloc() is the CORRECT live path:
#    machine.rs eval_str calls it (machine.rs line ~"let
#    expr = parse_and_alloc(input, &mut self.symbols,
#    &mut self.heap)?"), and it allocates a real Cons
#    chain into the heap. This file translates it.
#  - parse()/parse_expr()/parse_list() is the DEAD BROKEN
#    path (see D1): it has ZERO callers in the crate.
#    It is documented here, not translated.
#
# Token rules preserved from the live path: `(` … `)`
# becomes a proper Cons list; `'` lowers to
# (quote <expr>) with 4 heap allocations; `#t/#f/true/
# false` become Bool; `nil`/`null` become Nil; i64
# literals become Int; `"…"` becomes an interned Str
# (no escape handling — a `\"` inside a string toggles
# in_string off/on); a builtin name becomes Builtin(op)
# BEFORE symbol interning; anything else becomes an
# interned Symbol. Empty input returns Nil. Only the
# FIRST top-level expression is parsed; trailing tokens
# are silently ignored. Unbalanced `(` errors
# "unexpected end in list"; a stray `)` errors
# "unexpected ')'".
#
# Translation notes (deviations from the original, each
# documented):
#  D1. DEAD BROKEN PATH (evidence, parser.rs as read).
#      (a) The `'` arm of dead parse_expr parses the
#      quoted expr and then DROPS it: it interns "quote"
#      and returns Ok(Word::Symbol(quote_sym)) — the
#      comment says "simplified — full quoting requires
#      heap". So dead `'x` parses to the bare symbol
#      `quote`, losing x entirely.
#      (b) Dead parse_list collects items correctly and
#      then DROPS them: Word::from_vec_raw builds
#      Cons(0, 0) placeholders in a loop that binds
#      `let _ = item;` — every item is discarded, and
#      the returned chain is N copies of Cons(0, 0).
#      (c) ZERO callers: the only parse call in the
#      crate is machine.rs eval_str -> parse_and_alloc.
#      The audit (K52 point 8) claims "parse is a thin
#      wrapper over parse_and_alloc" — that is WRONG as
#      read: parse() calls parse_expr(), the dead path.
#      The file's doc comment claims an earlier duplicate
#      parse path returning placeholder Cons(0,0) cells
#      "is removed" — it is NOT removed; it is the dead
#      parse() path above. This file translates ONLY the
#      live parse_and_alloc path.
#  D2. Depth cap. The Rust parser has no depth cap
#      (audit K52 point 10) and can stack-overflow on
#      deep nesting. parse-and-alloc errors past
#      max-parse-depth 512.
#  D3. Oversized literal becomes a symbol, exactly as in
#      Rust (audit K52 point 5): a token that fails
#      i64 parsing falls through to symbol interning.
#      (int/s64 of an over-long token errors; the error
#      is caught and the token is interned instead.)
#  D4. A lone `"` token (unterminated string) PANICS in
#      Rust: the atom arm slices s[1..len-1] = s[1..0].
#      The Janet version errors "unterminated string
#      literal" instead of panicking.
#  D6. K16 divergence — #t/#f. K16's machine parser
#      (from the Clojure machine) has no #t/#f forms:
#      "#t" parses as a SYMBOL there, as Bool true here.
#      "true"/"false" agree on both sides.
#  D7. K16 divergence — strings and overflow. K16's
#      machine parser has no string literals ("\"hi\""
#      parses as a symbol there, as Str here) and ERRORS
#      on an oversized integer literal (int/s64 throws),
#      where the Rust parser interns it as a symbol (D3).
#      Both divergences are asserted in the tests, not
#      hidden.

(import ./lisp-word :as w)
(import ../memory/lisp-heap :as heap)

(def max-parse-depth 512)

(defn tokenize [src]
  # Original: tokenize — single char scan. `"` toggles
  # in_string (no escape handling: a `\"` toggles it
  # off/on); `(`/`)`/`'` are their own tokens; space/tab/
  # newline/CR split; anything else accumulates. An
  # unterminated string swallows the rest of the input
  # as one token.
  (let [tokens @[]
        current @""]
    (var in-string false)
    (defn flush []
      (when (not (empty? current))
        (array/push tokens (string current))
        (buffer/clear current)))
    (each ch (string/bytes src)
      (cond
        (= ch 34) # "
        (do (set in-string (not in-string))
            (buffer/push-byte current ch)
            (when (not in-string) (flush)))
        in-string
        (buffer/push-byte current ch)
        (or (= ch 40) (= ch 41)) # ( )
        (do (flush)
            (array/push tokens (string/from-bytes ch)))
        (= ch 39) # '
        (do (flush) (array/push tokens "'"))
        (or (= ch 32) (= ch 9) (= ch 10) (= ch 13))
        (flush)
        (buffer/push-byte current ch)))
    (flush)
    (tuple ;tokens)))

(defn parse-and-alloc [input symtab h]
  # Original: parse_and_alloc — text -> tokens -> Word
  # tree -> heap allocations. Parses ONE top-level
  # expression; trailing tokens are ignored (D: audit
  # K52 point 3).
  (let [tokens (tokenize input)]
    (var pos 0)
    (defn adv []
      (let [t (get tokens pos)]
        (++ pos)
        t))
    (defn peek [] (get tokens pos))
    (var expr nil)
    (var lst nil)
    (set expr
      (fn [depth]
        (when (> depth max-parse-depth)
          (error "parser depth exceeded"))
        (let [t (adv)]
          (cond
            (nil? t) (w/nil-word)
            (= t "(") (lst (+ depth 1))
            (= t ")") (error "unexpected ')'")
            (= t "'")
            (let [quoted (expr (+ depth 1))
                  quote-sym (w/sym-word (w/intern! symtab "quote"))
                  quoted-ptr (heap/heap-alloc h quoted)
                  nil-ptr (heap/heap-alloc h (w/nil-word))
                  rest-ptr (heap/heap-alloc
                             h (w/cons-ptr-word quoted-ptr nil-ptr))
                  sym-ptr (heap/heap-alloc h quote-sym)]
              (w/cons-ptr-word sym-ptr rest-ptr))
            (or (= t "#t") (= t "true")) (w/bool-word true)
            (or (= t "#f") (= t "false")) (w/bool-word false)
            (or (= t "nil") (= t "null")) (w/nil-word)
            :else
            (let [n (protect (w/int-word (int/s64 t)))]
              (if (first n)
                (get n 1)
                (cond
                  (and (string/has-prefix? "\"" t)
                       (string/has-suffix? "\"" t))
                  (do (when (< (length t) 2)
                        (error "unterminated string literal"))
                      (w/str-word
                        (w/intern-str!
                          symtab (string/slice t 1 (- (length t) 1)))))
                  :else
                  (let [op (w/builtin-for-name t)]
                    (if op
                      (w/builtin-word op)
                      (w/sym-word (w/intern! symtab t)))))))))))
    (set lst
      (fn [depth]
        (when (> depth max-parse-depth)
          (error "parser depth exceeded"))
        (let [items @[]]
          (var done false)
          (while (not done)
            (cond
              (>= pos (length tokens))
              (error "unexpected end in list")
              (= (peek) ")")
              (do (adv) (set done true))
              (array/push items (expr depth))))
          # Build the cons chain: (a b c) ->
          # Cons(a, Cons(b, Cons(c, Nil))).
          (var result (w/nil-word))
          (each item (reverse items)
            (let [item-ptr (heap/heap-alloc h item)
                  rest-ptr (heap/heap-alloc h result)]
              (set result (w/cons-ptr-word item-ptr rest-ptr))))
          result)))
    (expr 0)))

(defn parse-value [input symtab h]
  # Convenience: parse-and-alloc, then dereference the
  # heap word into a native value word (K54 :cons) for
  # the evaluator (K51).
  (heap/heap-word->value h (parse-and-alloc input symtab h)))
