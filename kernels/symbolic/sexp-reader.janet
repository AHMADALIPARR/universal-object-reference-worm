# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Parsing is structure-preserving: a balanced s-expression parses to the tree of exactly its forms in order, interning maps each distinct symbol to one stable id, and unbalanced input errors instead of returning a partial tree.

# kernels/symbolic/sexp-reader.janet — K16: S-expression reader.
#
# Native Janet synthesis of the originals:
#   src/snapkitty/lisp/bridge/reader.cljs (21 lines)
#     read-lisp / read-lisp-file / lisp->knowledge
#   clojure/ahmad_lisp_machine.clj (141 lines)
#     tokenize / parse (the machine side)
# See audit/kernels.md K16.
#
# Two readers live in this file, matching the two originals:
#  - The BRIDGE reader (read-lisp): wraps the input as
#    "(" code ")" and EDN-reads it, returning a sequence of
#    forms. Janet has no EDN reader, so the bridge side is a
#    hand-written recursive-descent parser over the same
#    token classes (ints, floats, strings, symbols,
#    keywords, nil/true/false, lists, quote).
#  - The MACHINE reader (machine-tokenize / machine-parse):
#    the Clojure machine's whitespace tokenizer + recursive
#    parser producing tagged word trees
#    {:tag :int :val <s64>} / {:tag :bool} / {:tag :nil} /
#    {:tag :sym :id <int>} / {:tag :cons :car :cdr}, with an
#    interning symbol table.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Bridge forms are Janet values, not Clojure data:
#      lists are tuples, symbols are Janet symbols,
#      keywords are Janet keywords, integers are int/s64,
#      floats are doubles. (first (read-lisp "42")) is the
#      int/s64 42; (first (read-lisp "(+ 1 2)")) is the
#      tuple (+ 1 2).
#  D2. Machine side follows K1 (janet/lisp-machine.janet),
#      NOT a silent duplicate: the machine tokenizer/parser
#      here produce the same tagged word trees as K1's, and
#      test-sexp-reader.janet proves equivalence against
#      K1 on shared vectors (same tokens, same parse trees,
#      same symbol ids from fresh symtabs). The relationship
#      is recorded here rather than hidden: K1 is the live
#      evaluator's reader; this file is the bridge reader
#      plus the machine reader kept for the bridge/compiler
#      pipeline (compiler.cljs reads through the bridge).
#      K1's deviations carry over to the machine side: the
#      quote shorthand `'` lowers to (quote x) (K1 D3) and
#      the parser carries the depth guard (K1 D1, max 1000).
#  D3. The bridge EDN reader is replaced, not reproduced
#      byte-for-byte: `;` line comments, string escapes
#      (\" \\ \n \t \r \uXXXX) and `:keyword` tokens are
#      supported; EDN dispatch forms (#inst, #uuid, tagged
#      literals) are not — they never occur in the bridge's
#      Lisp inputs.
#  D4. Unbalanced input ERRORS here ("LISP parse error"),
#      as the bridge does. The Clojure machine mis-parses
#      unbalanced input silently (audit K16 point 3); the
#      Janet machine parser errors on end-of-input instead
#      of returning a partial tree.
#  D5. Integer overflow: the machine's Long/parseLong throws
#      past 19 digits (audit K16 point 6); int/s64 throws
#      the same way here, surfaced as "LISP parse error".

(def max-depth 1000)

# --- byte classes (bridge tokenizer) ---
(defn- digit-byte? [b] (and (>= b 48) (<= b 57)))
(defn- ws-byte? [b]
  (or (= b 32) (= b 10) (= b 9) (= b 13) (= b 44)))
(defn- delim-byte? [b]
  (or (ws-byte? b) (= b 40) (= b 41) (= b 34) (= b 59)))

(defn- hex-val [b]
  (cond
    (and (>= b 48) (<= b 57)) (- b 48)
    (and (>= b 97) (<= b 102)) (+ (- b 97) 10)
    (and (>= b 65) (<= b 70)) (+ (- b 65) 10)
    (error "bad hex digit in \\u escape")))

(defn- encode-codepoint [cp buf]
  (cond
    (< cp 128)
    (buffer/push-byte buf cp)
    (< cp 2048)
    (do (buffer/push-byte buf (bor 0xC0 (brshift cp 6)))
        (buffer/push-byte buf (bor 0x80 (band cp 0x3F))))
    (< cp 65536)
    (do (buffer/push-byte buf (bor 0xE0 (brshift cp 12)))
        (buffer/push-byte buf (bor 0x80 (band (brshift cp 6) 0x3F)))
        (buffer/push-byte buf (bor 0x80 (band cp 0x3F))))
    (do (buffer/push-byte buf (bor 0xF0 (brshift cp 18)))
        (buffer/push-byte buf (bor 0x80 (band (brshift cp 12) 0x3F)))
        (buffer/push-byte buf (bor 0x80 (band (brshift cp 6) 0x3F)))
        (buffer/push-byte buf (bor 0x80 (band cp 0x3F))))))

# --- token classes ---
# int-token? matches the machine's regex -?\d+ (decimal only),
# as in K1.
(defn int-token? [t]
  (when (not (empty? t))
    (let [s (if (string/has-prefix? "-" t) (string/slice t 1) t)]
      (and (not (empty? s))
           (all (fn [c] (and (>= c 48) (<= c 57))) (string/bytes s))))))

(defn float-token? [t]
  # -? digits (. digits)? ([eE] [+-]? digits)? — must contain
  # a '.' or an exponent to count as a float.
  (let [bs (string/bytes t)
        n (length bs)]
    (var i (if (and (> n 0) (= (get bs 0) 45)) 1 0))
    (var digits 0)
    (while (and (< i n) (digit-byte? (get bs i)))
      (++ digits) (++ i))
    (var is-float false)
    (when (and (< i n) (= (get bs i) 46))
      (set is-float true)
      (++ i)
      (while (and (< i n) (digit-byte? (get bs i)))
        (++ digits) (++ i)))
    (when (and (< i n) (or (= (get bs i) 101) (= (get bs i) 69)))
      (set is-float true)
      (++ i)
      (when (and (< i n) (or (= (get bs i) 43) (= (get bs i) 45)))
        (++ i))
      (var e-digits 0)
      (while (and (< i n) (digit-byte? (get bs i)))
        (++ e-digits) (++ i))
      (when (= e-digits 0) (set is-float false)))
    (and is-float (> digits 0) (= i n))))

(defn- classify-atom [s]
  (cond
    (= s "nil") [:nil]
    (= s "true") [:bool true]
    (= s "false") [:bool false]
    (string/has-prefix? ":" s) [:kw (string/slice s 1)]
    (int-token? s) [:int s]
    (float-token? s) [:float s]
    [:sym s]))

(defn- scan-string [bs i]
  # bs[i] is the opening quote. Returns [value next-index].
  (let [n (length bs)
        buf @""]
    (var j (+ i 1))
    (var done false)
    (var val nil)
    (while (and (< j n) (not done))
      (let [b (get bs j)]
        (cond
          (= b 34) (do (set val (string buf)) (set done true) (++ j))
          (= b 92)
          (do (++ j)
              (when (>= j n) (error "unterminated string"))
              (let [e (get bs j)]
                (cond
                  (= e 34) (buffer/push-byte buf 34)
                  (= e 92) (buffer/push-byte buf 92)
                  (= e 110) (buffer/push-byte buf 10)
                  (= e 116) (buffer/push-byte buf 9)
                  (= e 114) (buffer/push-byte buf 13)
                  (= e 117)
                  (do (when (> (+ j 4) (- n 1)) (error "bad \\u escape"))
                      (var cp 0)
                      (for k 0 4
                        (set cp (+ (* cp 16) (hex-val (get bs (+ j 1 k))))))
                      (encode-codepoint cp buf)
                      (+= j 4))
                  (error "bad string escape")))
              (++ j))
          (do (buffer/push-byte buf b) (++ j)))))
    (when (nil? val) (error "unterminated string"))
    [val j]))

(defn- scan-atom [bs i]
  (let [n (length bs)
        buf @""]
    (var j i)
    (while (and (< j n) (not (delim-byte? (get bs j))))
      (buffer/push-byte buf (get bs j))
      (++ j))
    [(string buf) j]))

# --- bridge tokenizer ---
# Returns a tuple of token tuples: [:lparen] [:rparen]
# [:quote] [:int "42"] [:float "1.5"] [:string "hi"]
# [:sym "foo"] [:kw "bar"] [:bool true] [:nil].
(defn tokenize [s]
  (let [bs (string/bytes s)
        n (length bs)
        toks @[]]
    (var i 0)
    (while (< i n)
      (let [b (get bs i)]
        (cond
          (ws-byte? b) (++ i)
          (= b 59)
          (do (while (and (< i n) (not= (get bs i) 10)) (++ i)))
          (= b 40) (do (array/push toks [:lparen]) (++ i))
          (= b 41) (do (array/push toks [:rparen]) (++ i))
          (= b 39) (do (array/push toks [:quote]) (++ i))
          (= b 34)
          (let [[val ni] (scan-string bs i)]
            (array/push toks [:string val])
            (set i ni))
          (let [[tok ni] (scan-atom bs i)]
            (array/push toks (classify-atom tok))
            (set i ni)))))
    (tuple ;toks)))

# --- bridge parser (recursive descent over tokens) ---
(defn- parse-tokens [toks]
  (var pos 0)
  (defn adv [] (let [t (get toks pos)] (++ pos) t))
  (defn peek [] (get toks pos))
  (var expr nil)
  (var lst nil)
  (set expr
    (fn [depth]
      (when (> depth max-depth) (error "parser depth exceeded"))
      (let [t (adv)]
        (when (nil? t) (error "unexpected end of input"))
        (let [kind (first t)]
          (cond
            (= kind :lparen) (lst (+ depth 1))
            (= kind :rparen) (error "unexpected )")
            (= kind :quote) (tuple (symbol "quote") (expr (+ depth 1)))
            (= kind :int) (int/s64 (get t 1))
            (= kind :float) (scan-number (get t 1))
            (= kind :string) (get t 1)
            (= kind :sym) (symbol (get t 1))
            (= kind :kw) (keyword (get t 1))
            (= kind :bool) (get t 1)
            (= kind :nil) nil
            (error "bad token"))))))
  (set lst
    (fn [depth]
      (when (> depth max-depth) (error "parser depth exceeded"))
      (if (= (first (peek)) :rparen)
        (do (adv) [])
        (let [head (expr depth)
              tail (lst depth)]
          (tuple head ;tail)))))
  (let [out (expr 0)]
    (when (< pos (length toks)) (error "trailing tokens"))
    out))

# --- bridge public API (original: reader.cljs) ---
(defn read-lisp [code]
  # Parse LISP code string into Clojure forms. The input is
  # wrapped as "(" code ")" exactly as the original does,
  # so read-lisp returns a tuple of the top-level forms.
  (try
    (parse-tokens (tokenize (string "(" code ")")))
    ([e] (error (string "LISP parse error: " e)))))

(defn read-lisp-file [path]
  # Read a LISP file and parse it.
  (read-lisp (slurp path)))

(defn lisp->knowledge [lisp-form]
  # Convert a LISP form to its knowledge-graph shape.
  {:form lisp-form
   :type (if (tuple? lisp-form) :list :atom)
   :value (if (tuple? lisp-form) (first lisp-form) lisp-form)})

# --- machine side (original: ahmad_lisp_machine.clj) ---
# Word constructors, same shapes as K1.
(defn nil-word [] {:tag :nil})
(defn bool-word [v] {:tag :bool :val v})
(defn int-word [n] {:tag :int :val n})
(defn sym-word [id] {:tag :sym :id id})
(defn cons-word [car cdr] {:tag :cons :car car :cdr cdr})

# Symbol table, same shape as K1.
(defn make-symtab [] @{:n2i @{} :i2n @{} :next 0})
(defn intern! [tbl name]
  (or (get-in tbl [:n2i name])
      (let [id (tbl :next)]
        (put-in tbl [:n2i name] id)
        (put-in tbl [:i2n id] name)
        (put tbl :next (+ id 1))
        id)))
(defn sym-name [tbl id] (get-in tbl [:i2n id]))

(defn machine-tokenize [s]
  # The machine's tokenizer: space out parens (and the quote
  # shorthand, K1 D3), split on whitespace, drop empties.
  (let [spaced (->> s
                    (string/replace-all "(" " ( ")
                    (string/replace-all ")" " ) ")
                    (string/replace-all "'" " ' "))]
    (tuple ;(filter (fn [t] (not= t "")) (string/split " " spaced)))))

(defn machine-parse [tokens tbl]
  # Parse one form into a tagged word tree (original: parse).
  # Quote shorthand lowers to (quote x), as in K1 (D2/D3).
  (var pos 0)
  (defn adv [] (let [t (get tokens pos)] (++ pos) t))
  (defn peek [] (get tokens pos))
  (var expr nil)
  (var lst nil)
  (set expr
    (fn [depth]
      (when (> depth max-depth) (error "parser depth exceeded"))
      (let [t (adv)]
        (cond
          (nil? t) (error "unexpected end of input")
          (= t "(") (lst (+ depth 1))
          (= t "'") (cons-word (sym-word (intern! tbl "quote"))
                               (cons-word (expr (+ depth 1)) (nil-word)))
          (= t "nil") (nil-word)
          (= t "true") (bool-word true)
          (= t "false") (bool-word false)
          (int-token? t) (int-word (int/s64 t))
          (sym-word (intern! tbl t))))))
  (set lst
    (fn [depth]
      (when (> depth max-depth) (error "parser depth exceeded"))
      (if (= (peek) ")")
        (do (adv) (nil-word))
        (cons-word (expr depth) (lst depth)))))
  (expr 0))
