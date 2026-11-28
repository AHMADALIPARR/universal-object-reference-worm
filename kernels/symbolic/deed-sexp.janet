# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Parsing is structure-preserving: a balanced s-expression parses to the nested list of exactly its atoms in order, and unbalanced input errors instead of returning a partial tree.

# kernels/symbolic/deed-sexp.janet — K43: S-expression
# parsing (deed rules and crawl data).
#
# Native Janet synthesis of the originals:
#   funtan/deed_validator.hs (parseSExprs)
#   funtan/deed_validator_bridge.mjs (tokenize, parseExpr,
#     parseFuntan, extractSpec)
# See audit/kernels.md K43.
#
# Grammar: expr := atom | '(' expr* ')' | '"' chars '"';
# atoms are maximal runs of non-space, non-paren
# characters; `;;` comments run to end of line.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. ONE parser with explicit errors, not two silent
#      ones. The Haskell parser silently accepts
#      unbalanced input (parseMany stops at end-of-string
#      and drops a `)` if present); the JS parser returns
#      [null, pos] past the end and never raises (audit
#      K43 point 9). The Janet parser errors on
#      unbalanced parens ("unbalanced: unexpected )" /
#      "unbalanced: missing )") and on unterminated
#      strings.
#  D2. Two atom modes, one parser. The Haskell parser
#      keeps every atom a String and converts later with
#      `reads`; the JS parser coerces numeric-looking
#      atoms with Number() and recognises true/false
#      (audit K43 point 5). `parse-sexprs` defaults to
#      Haskell mode (atoms are strings); `:coerce true`
#      selects JS mode (numbers as Janet numbers, true /
#      false as booleans). The mode is explicit, not a
#      silent disagreement between two parsers.
#  D3. Comments are `;`-to-end-of-line, recognised only
#      OUTSIDE strings. The Haskell stripComments removes
#      from ANY `;` — including one inside a string
#      literal, corrupting the string. The JS form strips
#      `;;` per line before tokenising, with the same
#      blind spot. The Janet tokenizer tracks string state,
#      so a `;` inside "..." survives.
#  D4. Strings have no escape sequences in either
#      original (both scan to the next `"`). The Janet
#      parser matches: no escapes, and an unterminated
#      string errors (D1) instead of the JS behaviour of
#      swallowing to end of input.
#  D5. Depth guard: nesting past `max-depth` (1000)
#      errors. Both originals recurse on input depth with
#      no guard (audit K43 point 10).
#  D6. `extract-spec` follows the JS shape (a struct keyed
#      by the field name string; a single value is
#      unwrapped, several stay a tuple). The Haskell
#      `lookup*` helpers are also provided, reading the
#      same parsed forms.

(def max-depth 1000)

# --- atom coercion (JS mode, D2) ---
(defn- digit-byte? [b] (and (>= b 48) (<= b 57)))
(defn- hex-byte? [b]
  (or (digit-byte? b)
      (and (>= b 97) (<= b 102))
      (and (>= b 65) (<= b 70))))

(defn- js-number [tok]
  # Returns the Janet number for tok iff JS Number(tok)
  # would be a non-NaN number, else nil. Covers decimal,
  # hex (0x), exponent, and Infinity; "NaN" itself yields
  # nil (Number("NaN") is NaN, so the JS parser does not
  # return it as a number either).
  (let [bs (string/bytes tok)
        n (length bs)]
    (when (> n 0)
      (var i 0)
      (when (and (< i n) (or (= (get bs i) 43) (= (get bs i) 45))) (++ i))
      (cond
        (or (= tok "Infinity") (= tok "+Infinity")) (/ 1.0 0.0)
        (= tok "-Infinity") (/ -1.0 0.0)
        (and (<= (+ i 2) n) (= (get bs i) 48)
             (or (= (get bs (+ i 1)) 120) (= (get bs (+ i 1)) 88)))
        (do (var ok true)
            (var j (+ i 2))
            (when (= j n) (set ok false))
            (while (< j n)
              (when (not (hex-byte? (get bs j))) (set ok false))
              (++ j))
            (if ok (scan-number tok) nil))
        (do
          (var digits 0)
          (while (and (< i n) (digit-byte? (get bs i))) (++ digits) (++ i))
          (when (and (< i n) (= (get bs i) 46))
            (++ i)
            (while (and (< i n) (digit-byte? (get bs i))) (++ digits) (++ i)))
          (when (and (> digits 0) (< i n)
                     (or (= (get bs i) 101) (= (get bs i) 69)))
            (++ i)
            (when (and (< i n) (or (= (get bs i) 43) (= (get bs i) 45))) (++ i))
            (var e-digits 0)
            (while (and (< i n) (digit-byte? (get bs i))) (++ e-digits) (++ i))
            (when (= e-digits 0) (set digits 0)))
          (if (and (> digits 0) (= i n)) (scan-number tok) nil))))))

# --- tokenizer ---
(defn tokenize [src]
  # Returns a tuple of tokens: [:lparen] [:rparen]
  # [:string <str>] [:atom <str>]. Comments (`;` to EOL)
  # are stripped only outside strings (D3).
  (let [bs (string/bytes src)
        n (length bs)
        toks @[]]
    (var i 0)
    (while (< i n)
      (let [b (get bs i)]
        (cond
          (or (= b 32) (= b 10) (= b 9) (= b 13)) (++ i)
          (= b 59) # ';' comment to end of line
          (do (while (and (< i n) (not= (get bs i) 10)) (++ i)))
          (= b 40) (do (array/push toks [:lparen]) (++ i))
          (= b 41) (do (array/push toks [:rparen]) (++ i))
          (= b 34) # string to the next quote (D4)
          (do (var j (+ i 1))
              (var closed false)
              (while (and (< j n) (not closed))
                (if (= (get bs j) 34) (set closed true) (++ j)))
              (when (not closed) (error "unterminated string"))
              (array/push toks [:string (string/slice src (+ i 1) j)])
              (set i (+ j 1)))
          (do (var j i)
              (while (and (< j n)
                          (let [c (get bs j)]
                            (and (not= c 32) (not= c 10) (not= c 9) (not= c 13)
                                 (not= c 40) (not= c 41) (not= c 34) (not= c 59))))
                (++ j))
              (array/push toks [:atom (string/slice src i j)])
              (set i j)))))
    (tuple ;toks)))

# --- parser ---
(defn- parse-expr [toks pos coerce depth]
  # Returns [value next-pos]. Lists are tuples.
  (when (> depth max-depth) (error "parser depth exceeded"))
  (when (>= pos (length toks)) (error "unbalanced: missing )"))
  (let [tok (get toks pos)
        kind (first tok)]
    (cond
      (= kind :rparen) (error "unbalanced: unexpected )")
      (= kind :lparen)
      (do (var p (+ pos 1))
          (let [items @[]]
            (var done false)
            (while (not done)
              (when (>= p (length toks)) (error "unbalanced: missing )"))
              (if (= (first (get toks p)) :rparen)
                (do (set done true) (++ p))
                (let [[v np] (parse-expr toks p coerce (+ depth 1))]
                  (array/push items v)
                  (set p np))))
            [(tuple ;items) p]))
      (= kind :string) [(get tok 1) (+ pos 1)]
      (let [s (get tok 1)]
        (if coerce
          (cond
            (= s "true") [true (+ pos 1)]
            (= s "false") [false (+ pos 1)]
            (let [num (js-number s)]
              (if (nil? num) [s (+ pos 1)] [num (+ pos 1)])))
          [s (+ pos 1)])))))

(defn parse-sexprs [src &opt opts]
  # Parse all top-level forms in src. opts: {:coerce bool}
  # (default false — Haskell mode, atoms are strings).
  (default opts {})
  (let [coerce (get opts :coerce false)
        toks (tokenize src)
        out @[]
        n (length toks)]
    (var pos 0)
    (while (< pos n)
      (let [[v np] (parse-expr toks pos coerce 0)]
        (array/push out v)
        (set pos np)))
    (tuple ;out)))

(defn parse-one [src &opt opts]
  # Parse exactly one top-level form (errors on trailing
  # input after it).
  (default opts {})
  (let [forms (parse-sexprs src opts)]
    (when (not= (length forms) 1)
      (error (string "expected one form, got " (length forms))))
    (first forms)))

# --- spec extraction (JS extractSpec + Haskell lookup*) ---
(defn extract-spec [exprs]
  # From parsed forms, find (deed-spec ...) and build the
  # struct of its fields (D6): single value unwrapped,
  # several values kept as a tuple.
  (let [spec @{}]
    (each expr exprs
      (when (and (tuple? expr) (> (length expr) 0)
                 (= (first expr) "deed-spec"))
        (each field (slice expr 1)
          (when (tuple? field)
            (let [key (first field)
                  vals (slice field 1)]
              (put spec key (if (= (length vals) 1) (first vals) (tuple ;vals))))))))
    spec))

(defn lookup-list [key expr]
  # Haskell lookupList: the values of (key ...) inside a
  # (deed-spec ...) form, or nil. Works on any top-level
  # list form, as the Haskell version's second clause does.
  (when (tuple? expr)
    (var found nil)
    (each child (slice expr 1)
      (when (and (nil? found) (tuple? child) (> (length child) 0)
                 (= (first child) key))
        (set found (tuple ;(slice child 1)))))
    found))

(defn lookup-atom [key expr]
  # Returns the first value as a string. In coerce mode a
  # numeric/boolean value is stringified (the Haskell
  # original only ever sees strings); lookup-float returns
  # numbers directly either way.
  (let [vals (lookup-list key expr)]
    (if (and vals (> (length vals) 0))
      (let [v (first vals)]
        (cond
          (string? v) v
          (or (number? v) (= v true) (= v false)) (string v)
          nil))
      nil)))

(defn lookup-float [key expr]
  (let [vals (lookup-list key expr)]
    (if (and vals (> (length vals) 0))
      (let [v (first vals)]
        (cond
          (number? v) v
          (string? v) (js-number v)
          nil))
      nil)))

(defn lookup-atoms [key expr]
  (let [vals (lookup-list key expr)]
    (if (nil? vals)
      []
      (tuple ;(filter string? vals)))))
