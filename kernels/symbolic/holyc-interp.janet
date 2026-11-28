# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Execution is sequential and deterministic: statements run in source order, a variable read after assignment returns the assigned value, and the seal is the hash of exactly the log lines produced.

# kernels/symbolic/holyc-interp.janet — K58: HolyC
# mini-interpreter.
#
# Native Janet synthesis of the original:
#   backend/lisp-rs/holyc_interp.rs (261 lines)
#     HolyCInterp / HolyCValue / HolyCResult
# See audit/kernels.md K58.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed. Note the module
# path itself is broken as read (audit K58 point 8):
# holyc_mod.rs declares `pub mod interp;` for a file
# named holyc_interp.rs, and lib.rs declares `pub mod
# holyc;` with no holyc/ directory — so no caller in
# scope can even reach this interpreter.
#
# This is NOT a HolyC compiler: it is a tiny statement
# interpreter for Print / FreqAnchor / JitCompile /
# assign / bare expression only. No control flow, no
# functions, no types.
#
# Model: an interpreter is a table
#   {:vars @{} :log @[] :nanos <fn -> int>}
# Values are tagged structs {:tag :int :val <s64>} /
# {:tag :str :val <string>} / {:tag :void}. Results are
# {:value :log <tuple> :seal :freq-hz <int-or-nil>}.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Statement order is exactly the Rust order:
#      Print(...) first, then FreqAnchor(...), then
#      JitCompile(...), then name=expr assignment, then a
#      bare expression. A line is matched by prefix, so
#      "Printx(1)" is not a Print (strip_call requires
#      the "Name(" prefix) and falls through to the
#      expression path.
#  D2. find_binop precedence is the Rust quirk, kept
#      verbatim: operators are scanned in the order
#      +, -, *, /, % and the LAST occurrence (rfind) of
#      the FIRST-listed operator present wins. So
#      "a-b+c" splits on '+' first ("a-b" + "c"), and
#      "10-2*3" splits on '-' ("10" - "2*3" = 4), NOT by
#      arithmetic precedence. Only one split happens per
#      eval_expr call; the operands recurse.
#  D3. Div/mod by zero yield 0 (Rust: `if r != 0 { l/r }
#      else { 0 }`). No error is ever raised by eval.
#  D4. Unresolved expressions become the string
#      "[unresolved: <s>]" (with the input trimmed), and
#      to_i64 maps a Str via parse-or-0 and Void to 0.
#  D5. JitCompile evaluates its argument as an
#      EXPRESSION, not as code: JitCompile("2+3") sees
#      the string literal "2+3" (quotes included) and
#      caches the Str "2+3" under __jit_<first 8 hex of
#      SHA-256(inner)> — it does not compute 5.
#  D6. FreqAnchor's clock is injected. Rust reads
#      SystemTime subsec_nanos (wall clock). The Janet
#      :nanos function returns sub-second nanoseconds
#      (default: the fractional part of (os/clock) in
#      nanoseconds, a monotonic clock — documented, not
#      claimed to be the wall clock); aligned =
#      now_ns % (1_000_000_000 / max(hz, 1)). A non-Int
#      argument defaults hz to 1618 (the canonical
#      golden-ratio frequency). A NEGATIVE hz panics in
#      Rust (hz as u64 wraps huge, 1e9/huge = 0,
#      now_ns % 0); the Janet version ERRORS
#      "FreqAnchor: negative hz" instead of panicking.
#  D7. The seal is the first 16 hex chars of SHA-256
#      over the log lines, each followed by "\n"
#      (Rust updates the hasher per line plus b"\n").
#      The empty-log seal is therefore the SHA-256 of
#      the empty string, e3b0c44298fc1c14.
#  D8. Wrapping i64 arithmetic (Janet int/s64 wraps,
#      matching Rust release behavior); the one
#      exception is i64-min / -1, which wraps to i64-min
#      here (see quot-trunc).

(import ../../worm/worm_sha256 :as crypto)

(def i64-min (int/s64 "-9223372036854775808"))
(def s64-zero (int/s64 0))

(defn- default-nanos []
  # Sub-second nanoseconds from the monotonic clock.
  (let [c (os/clock)
        frac (- c (math/floor c))]
    (scan-number (string/format "%.0f" (* frac 1000000000)))))

(defn make-holyc-interp [&opt nanos-fn]
  (default nanos-fn default-nanos)
  @{:vars @{} :log @[] :nanos nanos-fn})

(defn int-value [n] {:tag :int :val (if (= (type n) :core/s64) n (int/s64 n))})
(defn str-value [s] {:tag :str :val s})
(defn void-value [] {:tag :void})

(defn value-str [v]
  (cond
    (= (v :tag) :int) (string (v :val))
    (= (v :tag) :str) (v :val)
    (= (v :tag) :void) "Void"
    "?"))

(defn- quot-trunc [a b]
  # Rust i64 `/` and `%` are truncating. Janet `div`
  # floors; adjust by one when the remainder is non-zero
  # and the operands have opposite signs. i64-min / -1
  # wraps to i64-min (D8).
  (if (and (= a i64-min) (= b (int/s64 -1)))
    i64-min
    (let [q (div a b)
          r (% a b)]
      (if (and (not= r s64-zero)
               (or (and (< a s64-zero) (> b s64-zero))
                   (and (> a s64-zero) (< b s64-zero))))
        (+ q (int/s64 1))
        q))))

(defn- rem-trunc [a b]
  # Rust `%` (remainder with the sign of the dividend).
  (if (and (= a i64-min) (= b (int/s64 -1)))
    s64-zero
    (- a (* (quot-trunc a b) b))))

(defn- to-i64 [v]
  (cond
    (= (v :tag) :int) (v :val)
    (= (v :tag) :str)
    (let [[ok n] (protect (int/s64 (v :val)))]
      (if ok n s64-zero))
    (= (v :tag) :void) s64-zero
    s64-zero))

(defn short-hash [s]
  (string/slice (crypto/sha256 s) 0 8))

(defn- seal-log [interp]
  (let [buf @""]
    (each line (interp :log)
      (buffer/push-string buf line)
      (buffer/push-string buf "\n"))
    (string/slice (crypto/sha256 (string buf)) 0 16)))

(defn- strip-call [s name]
  # Original: strip_call requires s to start with
  # "Name(" and end with ")".
  (let [prefix (string name "(")]
    (if (and (string/has-prefix? prefix s)
             (string/has-suffix? ")" s)
             (> (length s) (length prefix)))
      (string/slice s (length prefix) (- (length s) 1))
      nil)))

(defn- split-assign [s]
  # Original: split_assign — first '=', lhs trimmed,
  # lhs all alphanumeric or '_', non-empty.
  (let [pos (string/find "=" s)]
    (when pos
      (let [lhs (string/trim (string/slice s 0 pos))
            rhs (string/trim (string/slice s (+ pos 1)))]
        (when (and (not (empty? lhs))
                   (all (fn [b] (or (and (>= b 48) (<= b 57))
                                    (and (>= b 65) (<= b 90))
                                    (and (>= b 97) (<= b 122))
                                    (= b 95)))
                        (string/bytes lhs)))
          [lhs rhs])))))

(defn- rfind [s sub]
  # Last index of sub in s, or nil.
  (var found nil)
  (var start 0)
  (var hit (string/find sub s start))
  (while hit
    (set found hit)
    (set start (+ hit 1))
    (set hit (string/find sub s start)))
  found)

(defn- find-binop [s]
  # D2: operators in the order +, -, *, /, %; the LAST
  # occurrence of the first-listed operator present wins.
  # pos must be strictly inside the string.
  (var result nil)
  (each op ["+" "-" "*" "/" "%"]
    (when (nil? result)
      (let [pos (rfind s op)]
        (when (and pos (> pos 0) (< pos (- (length s) 1)))
          (set result [(string/trim (string/slice s 0 pos))
                       op
                       (string/trim (string/slice s (+ pos 1)))])))))
  result)

(var eval-expr-fn nil)

(defn- eval-stmt [interp s]
  (let [s (string/trim s)]
    (cond
      # Print("...") — eval inner, log, Void.
      (strip-call s "Print")
      (let [inner (strip-call s "Print")
            val (eval-expr-fn interp inner)]
        (array/push (interp :log)
                    (string "[HolyC::Print] " (value-str val)))
        (void-value))

      # FreqAnchor(hz) — aligned drift, __freq_hz set.
      (strip-call s "FreqAnchor")
      (let [inner (strip-call s "FreqAnchor")
            hz-val (eval-expr-fn interp inner)
            hz-s64 (if (= (hz-val :tag) :int)
                     (hz-val :val)
                     (int/s64 1618))]
        (when (< hz-s64 s64-zero)
          (error "FreqAnchor: negative hz"))
        (let [period (div (int/s64 1000000000)
                          (if (> hz-s64 (int/s64 1))
                            hz-s64
                            (int/s64 1)))
              now-ns (int/s64 ((interp :nanos)))
              aligned (% now-ns period)]
          (array/push (interp :log)
                      (string "[HolyC::FreqAnchor] hz=" hz-s64
                              " drift_ns=" aligned))
          (put-in interp [:vars "__freq_hz"] (int-value hz-s64))
          (int-value aligned)))

      # JitCompile("expr") — eval, cache, return (D5).
      (strip-call s "JitCompile")
      (let [inner (strip-call s "JitCompile")
            result (eval-expr-fn interp inner)
            key (string "__jit_" (short-hash inner))]
        (array/push (interp :log)
                    (string "[HolyC::JitCompile] cached " key
                            " = " (value-str result)))
        (put-in interp [:vars key] result)
        result)

      # Assign: name=expr.
      (split-assign s)
      (let [[lhs rhs] (split-assign s)
            val (eval-expr-fn interp rhs)]
        (put-in interp [:vars lhs] val)
        (array/push (interp :log)
                    (string "[HolyC::Assign] " lhs " = "
                            (value-str val)))
        val)

      # Bare expression.
      (eval-expr-fn interp s))))

(set eval-expr-fn
  (fn [interp s]
    (let [s (string/trim s)]
      (cond
        # String literal.
        (and (string/has-prefix? "\"" s)
             (string/has-suffix? "\"" s)
             (>= (length s) 2))
        (str-value (string/slice s 1 (- (length s) 1)))

        # Variable lookup.
        (get-in interp [:vars s])
        (get-in interp [:vars s])

        # Integer literal, else binary arithmetic (D2)
        # or unresolved (D4).
        :else
        (let [[ok n] (protect (int/s64 s))]
          (if ok
            (int-value n)
            (let [split (find-binop s)]
              (if split
                (let [[lhs op rhs] split
                      l (to-i64 (eval-expr-fn interp lhs))
                      r (to-i64 (eval-expr-fn interp rhs))]
                  (int-value
                    (cond
                      (= op "+") (+ l r)
                      (= op "-") (- l r)
                      (= op "*") (* l r)
                      (= op "/") (if (not= r s64-zero) (quot-trunc l r) s64-zero)
                      (= op "%") (if (not= r s64-zero) (rem-trunc l r) s64-zero)
                      s64-zero)))
                (str-value (string "[unresolved: " s "]"))))))))))

(defn inject-var! [interp name value]
  (put-in interp [:vars name] (int-value value)))

(defn- result-of [interp value]
  {:value value
   :log (tuple ;(interp :log))
   :seal (seal-log interp)
   :freq-hz (let [f (get-in interp [:vars "__freq_hz"])]
              (if (and f (= (f :tag) :int))
                (scan-number (string (f :val)))
                nil))})

(defn holyc-exec [interp src]
  (let [value (eval-stmt interp (string/trim src))]
    (result-of interp value)))

(defn holyc-exec-lines [interp src]
  # Last non-empty, non-comment line's value.
  (var last (void-value))
  (each line (string/split "\n" src)
    (let [line (string/trim line)]
      (when (and (not (empty? line))
                 (not (string/has-prefix? "//" line)))
        (set last (eval-stmt interp line)))))
  (result-of interp last))
