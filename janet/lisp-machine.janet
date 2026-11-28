# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Evaluation is deterministic: (quote x) returns x unevaluated, car(cons a b) = a and cdr(cons a b) = b, and +, -, * are exact checked i64 arithmetic (overflow errors, never wraps).

# janet/lisp-machine.janet — K1: Lisp machine evaluator.
#
# Native Janet synthesis of the original Clojure Lisp machine:
#   clojure/ahmad_lisp_machine.clj (141 lines)
#   (Clojure port of the Sovereign Lisp Machine; Rust canonical
#   in src/lisp/ — see audit/kernels.md K1.)
#
# Original file + symbol, contract, I/O representation,
# invariants, dependencies, reference comparison, and
# verification results are recorded in janet/README.md.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Depth guard: the original has no fuel limit — deeply
#      nested input can stack-overflow (audit K1 point 10).
#      The evaluator carries a depth counter (max 1000) and
#      errors past it. The parser carries the same guard.
#  D2. Checked integer arithmetic: the original uses unchecked
#      JVM longs (overflow wraps silently, audit K1 point 6).
#      checked-add/sub/mul error on overflow instead.
#  D3. Quote shorthand: the original parser has NO `'` form —
#      `(quote x)` is the only quotation (audit K1: the
#      evaluator handles "quote" as a special form; `'` is
#      interned as an ordinary symbol). The OLSL AssemblyScript
#      engine (olsl/lisp.ts) lowers `'` to (quote x), and its
#      11-check quote regression passes through that path.
#      This Janet parser lowers `'` the same way, so the
#      Janet machine matches the repo's live Lisp. The
#      difference from the Clojure original is recorded here.
#  D4. world-seal: the original seals with Clojure's `hash`
#      (a JVM-specific value, not portable). The Janet seal is
#      the SHA-256 (via the repo's own worm_sha256 native
#      module) of "tick:agent". The format differs; the
#      property (a deterministic digest of tick + agent) is
#      the same.
#  D5. The heap (halloc!/hget) is dead code in the evaluator
#      path (audit K1 point 4: allocated but never used by
#      evaluate). It is NOT translated; the evaluator keeps
#      words as immutable values. The symtab and env are
#      translated faithfully.
#  D6. Builtin self-evaluation: the original evaluates the car
#      of every call, so an unbound builtin symbol would throw
#      "Unbound: +" and NO call could ever run (the env starts
#      empty and the original never pre-binds the builtins —
#      audit K1 point 12: no tests cover this file, so the bug
#      was never caught). A builtin name that is unbound
#      evaluates to itself (the symbol word), so the call
#      dispatch works. A non-builtin unbound symbol still
#      throws "Unbound: ...". This matches the OLSL
#      AssemblyScript engine's behavior.
#
# Values are tagged structs, the same shape as the original's
# word maps: {:tag :int :val <s64>}, {:tag :bool :val true},
# {:tag :nil}, {:tag :sym :id <int>}, {:tag :cons :car :cdr}.
# Integers are Janet int/s64 (exact 64-bit, not doubles).

(import ../worm/worm_sha256 :as crypto)

(def max-depth 1000)
(def i64-min (int/s64 "-9223372036854775808"))
(def i64-max (int/s64 "9223372036854775807"))

# --- Checked i64 arithmetic (D2) ---
# NOTE: Janet's < and > miscompare int/s64 against a DOUBLE
# literal 0 at the i64 extremes ( (< i64-min 0) is false,
# though (compare i64-min 0) is -1). All comparisons below
# use int/s64 zeros so the sign checks are correct.
(def s64-zero (int/s64 0))
(defn checked-add [a b]
  (let [r (+ a b)]
    (when (or (and (> a s64-zero) (> b s64-zero) (< r s64-zero))
              (and (< a s64-zero) (< b s64-zero) (> r s64-zero)))
      (error "integer overflow in +"))
    r))
(defn checked-sub [a b]
  (let [r (- a b)]
    (when (or (and (> a s64-zero) (< b s64-zero) (< r s64-zero))
              (and (< a s64-zero) (> b s64-zero) (> r s64-zero)))
      (error "integer overflow in -"))
    r))
(defn checked-mul [a b]
  (when (or (and (= a i64-min) (= b (int/s64 -1)))
            (and (= b i64-min) (= a (int/s64 -1))))
    (error "integer overflow in *"))
  (if (or (= a s64-zero) (= b s64-zero))
    (int/s64 0)
    (let [r (* a b)]
      (when (not= (div r a) b)
        (error "integer overflow in *"))
      r)))

# --- Word constructors (original: nil-word/bool-word/int-word/sym-word/cons-word) ---
(defn nil-word [] {:tag :nil})
(defn bool-word [v] {:tag :bool :val v})
(defn int-word [n] {:tag :int :val n})
(defn sym-word [id] {:tag :sym :id id})
(defn cons-word [car cdr] {:tag :cons :car car :cdr cdr})

# --- Symbol table (original: make-symtab/intern!/sym-name) ---
(defn make-symtab [] @{:n2i @{} :i2n @{} :next 0})
(defn intern! [tbl name]
  (or (get-in tbl [:n2i name])
      (let [id (tbl :next)]
        (put-in tbl [:n2i name] id)
        (put-in tbl [:i2n id] name)
        (put tbl :next (+ id 1))
        id)))
(defn sym-name [tbl id] (get-in tbl [:i2n id]))

# --- Environment (original: make-env/extend-env!/bind!/lookup) ---
(defn make-env [] @{:frames @{0 {:id 0 :parent nil :bindings @{}}} :next 1})
(defn extend-env! [e pid]
  (let [id (e :next)]
    (put-in e [:frames id] {:id id :parent pid :bindings @{}})
    (put e :next (+ id 1))
    id))
(defn bind! [e fid sid val]
  (put-in e [:frames fid :bindings sid] val))
(defn lookup [e fid sid]
  # NOTE: `break` inside `if-let` does not propagate the value
  # out of the while loop in Janet (verified: it returns nil).
  # Use an explicit result var and plain `if` instead.
  (var f fid)
  (var out nil)
  (while (and (not (nil? f)) (nil? out))
    (let [frame (get-in e [:frames f])
          v (get-in frame [:bindings sid])]
      (if v
        (set out v)
        (set f (frame :parent)))))
  out)

# --- Tokenizer (original: tokenize) ---
# D3: `'` is also spaced out so the quote shorthand tokenizes
# as its own token. (The original has no string literals, so
# `'` never appears inside one.)
(defn tokenize [s]
  (let [spaced (->> s
                    (string/replace-all "(" " ( ")
                    (string/replace-all ")" " ) ")
                    (string/replace-all "'" " ' "))]
    (filter |(not= $ "") (string/split " " spaced))))

# --- Parser (original: parse; D1 depth guard, D3 quote lowering) ---
# int-token? matches the original's regex -?\d+ (decimal only).
# (Janet PEG `capture` around a repetition only captures the
# first iteration, and int/s64 alone would also accept hex
# like "0x10", so the check is done on raw bytes.)
(defn int-token? [t]
  (when (not (empty? t))
    (let [s (if (string/has-prefix? "-" t) (string/slice t 1) t)]
      (and (not (empty? s))
           (all (fn [c] (and (>= c 48) (<= c 57))) (string/bytes s))))))

(defn parse [tokens tbl]
  (var pos 0)
  (defn adv [] (let [t (get tokens pos)] (++ pos) t))
  (defn peek [] (get tokens pos))
  # expr and lst are mutually recursive; declare as vars first.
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
          (int-token? t)
          (int-word (int/s64 t))
          (sym-word (intern! tbl t))))))
  (set lst
    (fn [depth]
      (when (> depth max-depth) (error "parser depth exceeded"))
      (if (= (peek) ")")
        (do (adv) (nil-word))
        (cons-word (expr depth) (lst depth)))))
  (expr 0))

# --- Evaluator (original: evaluate; D1 depth guard, D2 checked arithmetic) ---
# D6: builtin function names, self-evaluating when unbound.
(def builtin-names @{"+" true "-" true "*" true
                     "cons" true "car" true "cdr" true
                     "quote" true "list" true})

(defn word-seq [w]
  (if (= :nil (w :tag)) @[]
      (array/concat @[(w :car)] (word-seq (w :cdr)))))

(defn evaluate [machine w fid depth]
  (when (> depth max-depth) (error "evaluator depth exceeded"))
  (let [{:symtab symtab :env env} machine
        tag (w :tag)]
    (cond
      (or (= tag :nil) (= tag :bool) (= tag :int)) w
      # D6: builtins are self-evaluating as function names (see
      # header). An unbound builtin evaluates to itself so the
      # call dispatch works; a non-builtin unbound symbol throws.
      (= tag :sym) (let [v (lookup env fid (w :id))]
                      (cond
                        v v
                        (get builtin-names (sym-name symtab (w :id))) w
                        true (error (string "Unbound: " (sym-name symtab (w :id))))))
      (= tag :cons)
      (let [fn-w (evaluate machine (w :car) fid (+ depth 1))
            args (word-seq (w :cdr))
            fname (when (= :sym (fn-w :tag)) (sym-name symtab (fn-w :id)))]
        (case fname
          "+" (int-word (reduce checked-add (int/s64 0)
                                (map (fn [a] ((evaluate machine a fid (+ depth 1)) :val)) args)))
          "-" (let [vals (map (fn [a] ((evaluate machine a fid (+ depth 1)) :val)) args)]
                (int-word (if (empty? vals)
                            (int/s64 0)
                            (reduce checked-sub (first vals) (drop 1 vals)))))
          "*" (int-word (reduce checked-mul (int/s64 1)
                                (map (fn [a] ((evaluate machine a fid (+ depth 1)) :val)) args)))
          "cons" (let [[a b] (map (fn [a] (evaluate machine a fid (+ depth 1))) args)]
                   (cons-word a b))
          "car" ((evaluate machine (first args) fid (+ depth 1)) :car)
          "cdr" ((evaluate machine (first args) fid (+ depth 1)) :cdr)
          "quote" (first args)
          "list" (reduce (fn [acc v] (cons-word v acc)) (nil-word)
                         (reverse (map (fn [a] (evaluate machine a fid (+ depth 1))) args)))
          (error (string "Unknown: " fname)))))))

# --- Machine (original: make-machine/machine-eval!/world-seal) ---
(defn make-machine [&opt agent]
  (default agent "METATRON")
  @{:symtab (make-symtab)
    :env (make-env)
    :tick @[0]
    :agent agent})

(defn machine-eval! [m src]
  (put m :tick @[(+ (first (m :tick)) 1)])
  (evaluate m (parse (tokenize src) (m :symtab)) 0 0))

(defn world-seal [m]
  # D4: SHA-256 of "tick:agent" via the repo's native module.
  (let [tick (first (m :tick))
        agent (m :agent)]
    {:tick tick :agent agent
     :seal (crypto/sha256 (string/format "%d:%s" tick agent))}))

# --- Pretty-printer (for the REPL and tests) ---
# Takes the machine so symbol names resolve via the symtab
# (the word itself carries only the interned id, as in the
# original). Improper lists print in dotted notation.
(defn word-str [m w]
  (case (w :tag)
    :nil "()"
    :bool (if (w :val) "true" "false")
    :int (string (w :val))
    :sym (sym-name (m :symtab) (w :id))
    :cons (let [parts @[]]
            (var cur w)
            (while (= :cons (cur :tag))
              (array/push parts (word-str m (cur :car)))
              (set cur (cur :cdr)))
            (if (= :nil (cur :tag))
              (string "(" (string/join parts " ") ")")
              (string "(" (string/join parts " ") " . " (word-str m cur) ")")))))

(defn main [& args]
  (let [m (make-machine)]
    (print "Ahmad Docking -- Sovereign Lisp Machine (Janet)")
    (print (string "Agent: " (m :agent) "  |  Omega = TRUST and CODE"))
    (while true
      (prin "lambda> ")
      (flush)
      (def line (file/read stdin :line))
      (when (nil? line) (break))
      (let [line (string/trim line)]
        (when (not= line "(quit)")
          (try
            (print "=> " (word-str m (machine-eval! m line)))
            ([e] (print "ERR: " e))))))))
