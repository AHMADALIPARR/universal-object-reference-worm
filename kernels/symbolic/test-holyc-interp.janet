# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-holyc-interp.janet — reference
# equivalence tests for K58 (HolyC mini-interpreter).
#
# References:
#  R1 — backend/lisp-rs/holyc_interp.rs tests, ported
#       verbatim in intent: test_print, test_arithmetic,
#       test_assign_and_read, test_freq_anchor.
#  R2 — audit/kernels.md K58: statement order, rfind
#       operator precedence, div/mod by zero -> 0,
#       unresolved -> "[unresolved: ...]", 16-hex seal,
#       1618 Hz default, JitCompile caching.
#
# Run: janet test-holyc-interp.janet (from kernels/symbolic/).

(import ./holyc-interp :as hc)
(import ../../worm/worm_sha256 :as crypto)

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

(defn fixed-nanos [n]
  (fn [] n))

(defn main [& args]
  # --- test_print (R1) ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec interp "Print(\"hello sovereign\")")]
    (check "print-log" (r :log) ["[HolyC::Print] hello sovereign"])
    (check "print-value-void" (r :value) {:tag :void})
    (check "print-freq-nil" (r :freq-hz) nil))
  # --- test_arithmetic (R1) ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec interp "1618 + 618")]
    (check "arith-1618-618" (r :value) {:tag :int :val (int/s64 2236)}))
  (check "arith-sub" ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "10 - 4") :value)
         {:tag :int :val (int/s64 6)})
  (check "arith-mul" ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "6 * 7") :value)
         {:tag :int :val (int/s64 42)})
  (check "arith-div" ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "7 / 2") :value)
         {:tag :int :val (int/s64 3)})
  (check "arith-div-neg-trunc"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "-7 / 2") :value)
         {:tag :int :val (int/s64 -3)})
  (check "arith-mod" ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "7 % 3") :value)
         {:tag :int :val (int/s64 1)})
  # --- test_assign_and_read (R1) ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))]
    (hc/holyc-exec interp "x=42")
    (check "assign-and-read"
           ((hc/holyc-exec interp "x + 8") :value)
           {:tag :int :val (int/s64 50)})
    (check "assign-log"
           ((hc/holyc-exec interp "y=1") :log)
           ["[HolyC::Assign] x = 42" "[HolyC::Assign] y = 1"]))
  # --- test_freq_anchor (R1) ---
  # Fixed nanos 123456789, hz 1618: period =
  # 1000000000 / 1618 = 618046 (integer division);
  # aligned = 123456789 % 618046.
  (let [interp (hc/make-holyc-interp (fixed-nanos 123456789))
        r (hc/holyc-exec interp "FreqAnchor(1618)")]
    (check "freq-anchor-var"
           (get-in interp [:vars "__freq_hz"])
           {:tag :int :val (int/s64 1618)})
    (check "freq-anchor-result" (r :freq-hz) 1618)
    (check "freq-anchor-value"
           (r :value)
           {:tag :int :val (int/s64 (% 123456789 618046))})
    (check "freq-anchor-log"
           (r :log)
           [(string "[HolyC::FreqAnchor] hz=1618 drift_ns="
                    (% 123456789 618046))]))
  # FreqAnchor with a non-Int argument defaults to 1618.
  (let [interp (hc/make-holyc-interp (fixed-nanos 1000000))
        r (hc/holyc-exec interp "FreqAnchor(\"fast\")")]
    (check "freq-anchor-default-hz" (r :freq-hz) 1618)
    (check "freq-anchor-default-value"
           (r :value)
           {:tag :int :val (int/s64 (% 1000000 618046))}))
  # D6: a negative hz errors instead of panicking
  # (Rust wraps hz as u64 and divides by zero).
  (check-err "freq-anchor-negative-hz"
             (fn [] (hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0))
                                   "FreqAnchor(0 - 5)"))
             "FreqAnchor: negative hz")
  # --- div/mod by zero -> 0 (R2, D3) ---
  (check "div-by-zero"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "5 / 0") :value)
         {:tag :int :val (int/s64 0)})
  (check "mod-by-zero"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "5 % 0") :value)
         {:tag :int :val (int/s64 0)})
  # --- unresolved (R2, D4) ---
  (check "unresolved"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "nosuchvar") :value)
         {:tag :str :val "[unresolved: nosuchvar]"})
  (check "unresolved-in-arith"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "nosuchvar + 5") :value)
         {:tag :int :val (int/s64 5)})
  # --- string literals and vars ---
  (check "string-literal"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "\"abc\"") :value)
         {:tag :str :val "abc"})
  (check "str-to-i64"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "\"12\" + 1") :value)
         {:tag :int :val (int/s64 13)})
  (check "str-non-numeric-to-i64"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "\"ab\" + 1") :value)
         {:tag :int :val (int/s64 1)})
  # --- D2: rfind operator precedence (kept verbatim) ---
  # "a-b+c" splits on '+' first.
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))]
    (hc/holyc-exec interp "a=10")
    (hc/holyc-exec interp "b=2")
    (hc/holyc-exec interp "c=3")
    (check "rfind-plus-first"
           ((hc/holyc-exec interp "a-b+c") :value)
           {:tag :int :val (int/s64 11)}))
  # "10-2*3" splits on '-' first: 10 - (2*3) = 4.
  (check "rfind-minus-first"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "10-2*3") :value)
         {:tag :int :val (int/s64 4)})
  # "2*3+4" splits on '+' first: (2*3) + 4 = 10.
  (check "rfind-plus-over-star"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "2*3+4") :value)
         {:tag :int :val (int/s64 10)})
  # "20/2/2" splits on the LAST '/': 20/2 = 10, then... 
  # rfind '/' gives "20/2" / "2" = 5.
  (check "rfind-last-div"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "20/2/2") :value)
         {:tag :int :val (int/s64 5)})
  # --- JitCompile (R2, D5) ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec interp "JitCompile(\"2+3\")")]
    # The argument is a string literal: the cached value
    # is the Str "2+3", NOT the computed 5.
    (check "jit-value-str" (r :value) {:tag :str :val "2+3"})
    (let [key (string "__jit_" (string/slice (crypto/sha256 "\"2+3\"") 0 8))]
      (check "jit-cached" (get-in interp [:vars key])
             {:tag :str :val "2+3"})
      (check "jit-log" (r :log)
             [(string "[HolyC::JitCompile] cached " key " = 2+3")])))
  # --- inject_var ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))]
    (hc/inject-var! interp "signal" 41)
    (check "inject-var"
           ((hc/holyc-exec interp "signal + 1") :value)
           {:tag :int :val (int/s64 42)}))
  # --- exec_lines ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec-lines interp "x=1\n// a comment\n\nx + 1\n")]
    (check "exec-lines-value" (r :value) {:tag :int :val (int/s64 2)})
    (check "exec-lines-log" (r :log) ["[HolyC::Assign] x = 1"]))
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec-lines interp "// only comments\n\n")]
    (check "exec-lines-empty-void" (r :value) {:tag :void}))
  # --- seal (R2, D7) ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec interp "x=1")]
    (check "seal-16-hex"
           (and (= (length (r :seal)) 16)
                (all (fn [b] (or (and (>= b 48) (<= b 57))
                                 (and (>= b 97) (<= b 102))))
                     (string/bytes (r :seal))))
           true)
    (check "seal-value"
           (r :seal)
           (string/slice (crypto/sha256 "[HolyC::Assign] x = 1\n") 0 16)))
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec interp "42")]
    # Empty log: SHA-256 of "" is e3b0c44298fc1c14...
    (check "seal-empty-log" (r :seal) "e3b0c44298fc1c14"))
  # --- statement order (D1): Print is checked before
  # assign, so "Print(...)" never assigns. ---
  (let [interp (hc/make-holyc-interp (fixed-nanos 0))
        r (hc/holyc-exec interp "Print(\"x=1\")")]
    (check "print-not-assign" (get-in interp [:vars "Print"]) nil)
    (check "print-stmt-log" (r :log) ["[HolyC::Print] x=1"]))
  # An assign whose lhs has a space is not an assign.
  (check "assign-bad-lhs"
         ((hc/holyc-exec (hc/make-holyc-interp (fixed-nanos 0)) "x y=1") :value)
         {:tag :str :val "[unresolved: x y=1]"})

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
