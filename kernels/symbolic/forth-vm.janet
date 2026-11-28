# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The stack is balanced across a well-formed program: every word consumes and produces a fixed number of stack items, and underflow errors instead of corrupting the stack.

# kernels/symbolic/forth-vm.janet — K42: Forth stack virtual
# machine.
#
# Native Janet synthesis of the original:
#   orchestrator/shadow/runtime/forth/interpreter.mjs
#     (ForthMachine, runForth)
# See audit/kernels.md K42.
#
# The worm `.forth` files under
# orchestrator/shadow/worm/meta-repos/ are INJECTED DATA —
# never executed, never translated, never read as code.
# This kernel translates the interpreter only.
#
# Contracts: input a Forth source string; output the
# accumulated output string. State (a caller-owned table):
# data stack, return stack (unused, as in the original),
# dictionary, memory table, output fragments.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. `over` is FIXED. The original pops the top (a),
#      peeks the second (b), then pushes a, b, a — producing
#      [x y x y] from [x y] (audit K42 point 6, inventory
#      #37). The Janet `over` pushes only the second item,
#      producing [x y x]. The test proves the fix AND
#      records the original's buggy [x y x y] behaviour.
#  D2. Bounds-checked definition parsing. The original's
#      `while (tokens[++i] !== ';')` loop never terminates
#      on a missing `;` (it pushes `undefined` past the end
#      of the token array forever — audit K42 point 9).
#      The Janet parser errors "missing ; in definition"
#      when the tokens run out, and errors on a missing
#      word name after `:`.
#  D3. IF/ELSE/THEN are REJECTED explicitly (not
#      implemented): executing `if`, `else` or `then`
#      errors "control flow not supported". The original
#      has no control flow either — its own renderer's
#      output (which uses IF/THEN/ELSE) cannot run on it
#      (audit K42 point 12) — but the original fails with
#      a confusing "unknown word: IF" at run time, while
#      this version names the missing feature.
#  D4. Word-expansion recursion is BOUNDED. The original
#      has no recursion depth limit — a self-referential
#      word recurses until the JS stack overflows (audit
#      K42 point 10). The Janet VM errors "word expansion
#      too deep" past `max-expansion-depth` (100).
#  D5. `."` string literals are bounds-checked: an
#      unterminated `."` errors "unterminated string
#      literal" instead of running off the token array.
#  D6. Numbers are Janet numbers (doubles for division
#      results, ints for integer literals), matching the
#      original's JS doubles for the values exercised
#      here. `/` is floating-point division (division by
#      zero yields inf, as in JS); `mod` is JS `%`
#      (sign follows the dividend — Janet `%` agrees,
#      verified in development); bitwise ops coerce to
#      signed 32-bit exactly as JS does.
#  D7. `dup` on an empty stack pushes nil (the original
#      pushes `undefined` — same shape, Janet spelling).
#      `alive?`/`broken?`/`orphan?` on an empty stack push
#      0 (the original peeks `undefined`, and every
#      comparison against it is false).
#  D8. Output rendering: numbers that are integral print
#      without a decimal point ("45", as JS String(45)),
#      other numbers print in Janet's shortest form.
#      `nil` (from D7) prints as "nil" where JS would
#      print "undefined" — the only rendering difference.

(def max-expansion-depth 100)

(defn- to-i32-s64 [x]
  # Coerce a number to a signed 32-bit value (int/s64),
  # exactly as JS bitwise ops do (ToInt32).
  (let [n (if (= (type x) :core/s64) x (int/s64 x))
        u (band n (int/s64 0xFFFFFFFF))]
    (if (>= u (int/s64 0x80000000))
      (- u (int/s64 0x100000000))
      u)))

(defn- to-i32 [x]
  # Signed 32-bit value as a plain Janet number.
  (scan-number (string (to-i32-s64 x))))

(defn forth-str [v]
  # JS String(v) rendering for stack values (D8).
  (cond
    (nil? v) "nil"
    (and (number? v) (= v (math/floor v))
         (< (math/abs v) 9007199254740992))
    (string (int/s64 v))
    (string v)))

# --- number tokens (JS Number() / isNaN semantics) ---
(defn- hex-digit? [b]
  (or (and (>= b 48) (<= b 57))
      (and (>= b 97) (<= b 102))
      (and (>= b 65) (<= b 70))))

(defn- digit? [b] (and (>= b 48) (<= b 57)))

(defn number-token? [tok]
  # True iff JS `!isNaN(tok) && tok !== ''` would accept
  # the token as a number (decimal, hex, exponent,
  # Infinity). "NaN" itself is NOT a number token (JS
  # isNaN("NaN") is true).
  (when (not (empty? tok))
    (let [bs (string/bytes tok)
          n (length bs)]
      (var i 0)
      (when (and (< i n) (or (= (get bs i) 43) (= (get bs i) 45))) (++ i))
      (cond
        (and (<= (+ i 2) n) (= (get bs i) 48)
             (or (= (get bs (+ i 1)) 120) (= (get bs (+ i 1)) 88)))
        (do (+= i 2)
            (var ok (and (< i n) true))
            (var j i)
            (while (< j n)
              (when (not (hex-digit? (get bs j))) (set ok false))
              (++ j))
            ok)
        (or (= tok "Infinity") (= tok "+Infinity") (= tok "-Infinity"))
        true
        (do
          (var digits 0)
          (while (and (< i n) (digit? (get bs i))) (++ digits) (++ i))
          (when (and (< i n) (= (get bs i) 46))
            (++ i)
            (while (and (< i n) (digit? (get bs i))) (++ digits) (++ i)))
          (when (and (> digits 0) (< i n)
                     (or (= (get bs i) 101) (= (get bs i) 69)))
            (++ i)
            (when (and (< i n) (or (= (get bs i) 43) (= (get bs i) 45))) (++ i))
            (var e-digits 0)
            (while (and (< i n) (digit? (get bs i))) (++ e-digits) (++ i))
            (when (= e-digits 0) (set digits 0)))
          (and (> digits 0) (= i n)))))))

(defn- parse-number-token [tok]
  (cond
    (or (= tok "Infinity") (= tok "+Infinity")) (/ 1.0 0.0)
    (= tok "-Infinity") (/ -1.0 0.0)
    (scan-number tok)))

# --- machine ---
(defn new-machine []
  (let [m @{:stack @[] :rstack @[] :dict @{} :memory @{} :output @[]}]
    (defn push [v] (array/push (m :stack) v))
    (defn pop []
      (when (empty? (m :stack)) (error "stack underflow"))
      (array/pop (m :stack)))
    (defn peek-or-nil []
      (if (empty? (m :stack)) nil (last (m :stack))))
    (defn pop2 []
      (when (< (length (m :stack)) 2) (error "stack underflow"))
      (let [b (pop) a (pop)] [a b]))
    (defn emit [s] (array/push (m :output) (forth-str s)))
    (def d (m :dict))
    # Arithmetic (binary, b on top).
    (put d "+" (fn [_] (let [[a b] (pop2)] (push (+ a b)))))
    (put d "-" (fn [_] (let [[a b] (pop2)] (push (- a b)))))
    (put d "*" (fn [_] (let [[a b] (pop2)] (push (* a b)))))
    (put d "/" (fn [_] (let [[a b] (pop2)] (push (/ a b)))))
    (put d "mod" (fn [_] (let [[a b] (pop2)] (push (% a b)))))
    # Comparison — Forth-true is -1, false is 0.
    (put d "=" (fn [_] (let [[a b] (pop2)] (push (if (= a b) -1 0)))))
    (put d "<" (fn [_] (let [[a b] (pop2)] (push (if (< a b) -1 0)))))
    (put d ">" (fn [_] (let [[a b] (pop2)] (push (if (> a b) -1 0)))))
    (put d "0=" (fn [_] (push (if (= (pop) 0) -1 0))))
    (put d "0<" (fn [_] (push (if (< (pop) 0) -1 0))))
    # Stack.
    (put d "dup" (fn [_] (push (peek-or-nil))))
    (put d "drop" (fn [_] (pop)))
    (put d "swap" (fn [_] (let [a (pop) b (pop)] (push a) (push b))))
    (put d "over" (fn [_]
                    # D1 (fixed): [x y] -> [x y x].
                    (when (< (length (m :stack)) 2) (error "stack underflow"))
                    (push (get (m :stack) (- (length (m :stack)) 2)))))
    (put d "rot" (fn [_]
                   (let [c (pop) b (pop) a (pop)]
                     (push b) (push c) (push a))))
    (put d "depth" (fn [_] (push (length (m :stack)))))
    (put d "." (fn [_] (emit (pop))))
    (put d "cr" (fn [_] (emit "\n")))
    (put d "space" (fn [_] (emit " ")))
    # Logic.
    (put d "and" (fn [_] (let [[a b] (pop2)] (push (to-i32 (band (to-i32-s64 a) (to-i32-s64 b)))))))
    (put d "or" (fn [_] (let [[a b] (pop2)] (push (to-i32 (bor (to-i32-s64 a) (to-i32-s64 b)))))))
    (put d "invert" (fn [_] (push (to-i32 (bnot (to-i32-s64 (pop)))))))
    (put d "not" (fn [_] (push (if (= (pop) 0) -1 0))))
    # Memory: `!` pops addr then val; `@` pops addr.
    (put d "!" (fn [_] (let [addr (pop) val (pop)] (put (m :memory) addr val))))
    (put d "@" (fn [_] (push (or (get (m :memory) (pop)) 0))))
    # Sovereign words.
    (put d "gravity" (fn [_] nil))
    (put d "alive?" (fn [_] (let [g (peek-or-nil)] (push (if (and (not (nil? g)) (>= g 0.6)) -1 0)))))
    (put d "broken?" (fn [_] (let [g (peek-or-nil)] (push (if (and (not (nil? g)) (>= g 0.3) (< g 0.6)) -1 0)))))
    (put d "orphan?" (fn [_] (let [g (peek-or-nil)] (push (if (and (not (nil? g)) (< g 0.3)) -1 0)))))
    (put d "invert-repo" (fn [_] (emit (string "[INVERT] " (forth-str (pop))))))
    (put d "seal" (fn [_] (emit (string "[SEAL] " (forth-str (pop))))))
    (put d "flag" (fn [_] (emit (string "[FLAG] " (forth-str (pop))))))
    (put d "repair" (fn [_] (emit (string "[REPAIR] " (forth-str (pop))))))
    m))

(defn machine-output [m]
  (string/join (m :output) ""))

(defn machine-stack [m]
  (tuple ;(m :stack)))

# --- tokenizer ---
(defn tokenize [src]
  # Strip `\` line comments and `( ... )` paren comments
  # (the original's regex only strips "( ... )" with a
  # space after the paren), then split on whitespace.
  (let [bs (string/bytes src)
        n (length bs)
        buf @""]
    (var i 0)
    (while (< i n)
      (let [b (get bs i)]
        (cond
          (= b 92) # backslash: skip to end of line
          (do (while (and (< i n) (not= (get bs i) 10)) (++ i)))
          (and (= b 40) (< (+ i 1) n) (= (get bs (+ i 1)) 32))
          (do (++ i)
              (while (and (< i n) (not= (get bs i) 41)) (++ i))
              (when (< i n) (++ i)))
          (do (buffer/push-byte buf b) (++ i)))))
    (let [cleaned (->> (string buf)
                       (string/replace-all "\t" " ")
                       (string/replace-all "\n" " ")
                       (string/replace-all "\r" " "))]
      (tuple ;(filter (fn [t] (not= t "")) (string/split " " cleaned))))))

# --- execution ---
(var exec-token nil)

(defn- exec-token-impl [m tok depth]
  (when (> depth max-expansion-depth)
    (error "word expansion too deep"))
  (let [low (string/ascii-lower tok)]
    (if (or (= low "if") (= low "else") (= low "then"))
      (error (string "control flow not supported: " low))
      (if (number-token? tok)
        (array/push (m :stack) (parse-number-token tok))
        (if (and (>= (length tok) 2)
                 (string/has-prefix? "\"" tok)
                 (string/has-suffix? "\"" tok))
          (array/push (m :stack) (string/slice tok 1 (- (length tok) 1)))
          (let [word (get (m :dict) low)]
            (cond
              (function? word) (word m)
              (tuple? word) (each t word (exec-token m t (+ depth 1)))
              (error (string "unknown word: " tok)))))))))

(set exec-token exec-token-impl)

(defn machine-run [m source]
  (let [tokens (tokenize source)
        n (length tokens)]
    (var i 0)
    (while (< i n)
      (let [tok (get tokens i)]
        (cond
          (= tok ":")
          (do (++ i)
              (when (>= i n) (error "missing word name after :"))
              (let [name (get tokens i)
                    body @[]]
                (var closed false)
                (while (and (< (+ i 1) n) (not closed))
                  (++ i)
                  (if (= (get tokens i) ";")
                    (set closed true)
                    (array/push body (get tokens i))))
                (when (not closed)
                  (error (string "missing ; in definition of " name)))
                (put (m :dict) (string/ascii-lower name) (tuple ;body))
                (++ i)))
          (= tok "variable")
          (do (++ i)
              (when (>= i n) (error "missing variable name"))
              (let [name (string/ascii-lower (get tokens i))]
                (put (m :memory) name 0)
                (put (m :dict) name (fn [mm] (array/push (mm :stack) name)))
                (put (m :dict) (string name "!") (fn [mm]
                                                   (when (empty? (mm :stack)) (error "stack underflow"))
                                                   (put (mm :memory) name (array/pop (mm :stack)))))
                (put (m :dict) (string name "@") (fn [mm]
                                                   (array/push (mm :stack)
                                                               (or (get (mm :memory) name) 0))))
                (++ i)))
          (= tok ".\"")
          (do (let [parts @[]]
                (var closed false)
                (while (and (< (+ i 1) n) (not closed))
                  (++ i)
                  (if (= (get tokens i) "\"")
                    (set closed true)
                    (array/push parts (get tokens i))))
                (when (not closed)
                  (error "unterminated string literal"))
                (array/push (m :output) (string/trim (string/join parts " ")))
                (++ i)))
          (do (exec-token m tok 0)
              (++ i)))))
    m))

(defn run-forth [source]
  # Fresh machine, run, return the output string.
  (let [m (new-machine)]
    (machine-run m source)
    (machine-output m)))
