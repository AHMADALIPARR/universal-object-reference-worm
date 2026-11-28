# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/crt.janet — the independent ZM-02 CRT oracle.
#
# Native Janet synthesis of the AssemblyScript engine:
#   olsl/crt.ts (the independent numerical oracle)
# The AssemblyScript engine is retired; this kernel is its
# verified replacement. Every function below reproduces the
# corresponding olsl/crt.ts function, including the checked
# i64 arithmetic (the AS engine's checked ops live in
# olsl/lisp.ts; they are reproduced here, self-contained).
#
# The CRT result is COMPUTED, never hardcoded: crt-check
# reconstructs (a + b) mod M from the residues and compares
# against direct modular arithmetic. The constant
# zm02-expected exists (as ZM02_EXPECTED does in the source)
# only as the assertion target.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. mod-pos: the AS code takes the truncating remainder
#      (a % m) and adds m when negative. Janet's `mod` is
#      floor-mod, so for a positive divisor it already yields
#      [0, m) — exactly the value the AS two-step computes.
#      (mod a m) is therefore mod-pos, with no branch.
#  D2. crt-check signals a non-positive modulus differently.
#      The AS version sets lastError and returns false. The
#      Janet version raises an error ("crt: modulus must be
#      positive") — an invalid modulus is a caller error, not
#      a verdict. Non-coprime moduli still return false (the
#      oracle refuses, it does not throw).
#  D3. Checked arithmetic mirrors janet/lisp-machine.janet
#      (D2): Janet's + - * on int/s64 wrap silently, so the
#      sign/division checks detect overflow and error. Janet's
#      `div` is floor division; every division here has
#      non-negative operands (moduli, residues, factor
#      candidates), where floor and truncating division agree.
#  D4. Janet `=` does NOT coerce across numeric types
#      ((= 0.0 (int/s64 0)) is false) and `<`/`>` miscompare
#      int/s64 against double literals. Every comparison below
#      is int/s64 against int/s64 (s64-zero, neg-one, i64-min,
#      i64-max).

# --- Checked i64 arithmetic (AS: olsl/lisp.ts checked ops) ---
(def s64-zero (int/s64 0))
(def i64-min (int/s64 "-9223372036854775808"))
(def i64-max (int/s64 "9223372036854775807"))
(def neg-one (int/s64 -1))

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
  (when (or (and (= a i64-min) (= b neg-one))
            (and (= b i64-min) (= a neg-one)))
    (error "integer overflow in *"))
  (if (or (= a s64-zero) (= b s64-zero))
    (int/s64 0)
    (let [r (* a b)]
      # No overflow iff r / a == b exactly. r and a are
      # divisible here (r is a multiple of a by construction),
      # so floor and truncating division agree.
      (when (not= (div r a) b)
        (error "integer overflow in *"))
      r)))

(defn checked-div [a b]
  (when (= b s64-zero)
    (error "integer division by zero"))
  (when (and (= a i64-min) (= b neg-one))
    (error "integer overflow in /"))
  (div a b))

(defn checked-neg [a]
  (when (= a i64-min)
    (error "integer overflow in neg"))
  (- s64-zero a))

# --- ZM-02 constants (AS: ZM02_A / ZM02_B / ZM02_M /
#     ZM02_EXPECTED / MODULI) ---
(def zm02-a (int/s64 123456789))
(def zm02-b (int/s64 987654321))
(def zm02-m (int/s64 948892238557))
(def zm02-expected (int/s64 1111111110))
(def moduli @[(int/s64 977) (int/s64 983) (int/s64 991) (int/s64 997)])

# mod for possibly negative a, in [0, m). See D1.
(defn mod-pos [a m]
  (mod a m))

(defn gcd [a b]
  (var x (if (< a s64-zero) (checked-neg a) a))
  (var y (if (< b s64-zero) (checked-neg b) b))
  (while (not= y s64-zero)
    (let [t (mod x y)]
      (set x y)
      (set y t)))
  x)

# (g, x, y) with g = gcd(a, b) and a*x + b*y = g.
(defn egcd [a b]
  (if (= b s64-zero)
    [a (int/s64 1) s64-zero]
    (let [rec (egcd b (mod a b))
          g (get rec 0)
          x (get rec 2)
          y (checked-sub (get rec 1)
                         (checked-mul (checked-div a b) (get rec 2)))]
      [g x y])))

(defn mod-inv [a m]
  (let [rec (egcd a m)]
    (if (not= (get rec 0) (int/s64 1))
      neg-one # no inverse
      (mod-pos (get rec 1) m))))

(defn product [xs]
  (var p (int/s64 1))
  (each x xs
    (set p (checked-mul p x)))
  p)

# Every pair coprime.
(defn pairwise-coprime [ms]
  (var ok true)
  (for i 0 (length ms)
    (for j (+ i 1) (length ms)
      (when (not= (gcd (get ms i) (get ms j)) (int/s64 1))
        (set ok false))))
  ok)

# CRT reconstruction with per-step mod-M reduction, so the
# accumulator stays below M. The raw sum can exceed i64 for
# large moduli; the reduced sum is congruent to it, so the
# reconstruction is unchanged.
(defn crt-reconstruct [residues ms]
  (let [m-total (product ms)]
    (var acc (int/s64 0))
    (for i 0 (length residues)
      (let [mi (get ms i)
            mi-bar (checked-div m-total mi)
            term1 (mod-pos (checked-mul (mod-pos (get residues i) m-total) mi-bar)
                           m-total)
            inv (mod-inv (mod-pos mi-bar mi) mi)]
        (when (< inv s64-zero)
          (error "crt: no modular inverse"))
        (let [term (mod-pos (checked-mul term1 inv) m-total)]
          (set acc (mod-pos (checked-add acc term) m-total)))))
    (mod-pos acc m-total)))

# The ZM-02 invariant as a boolean: reconstruction of the
# residues of (a + b) equals (a + b) mod M. Requires
# pairwise-coprime moduli. A zero or negative modulus is an
# error, not a verdict (D2).
(defn crt-check [a b ms]
  (each m ms
    (when (<= m s64-zero)
      (error (string "crt: modulus must be positive, got " m))))
  (when (not (pairwise-coprime ms))
    (break false))
  (let [m (product ms)
        residues (map (fn [mi] (mod-pos (checked-add a b) mi)) ms)]
    (= (crt-reconstruct residues ms)
       (mod-pos (checked-add a b) m))))

# Factor n by trial division; returns the prime factors in
# order as a tuple.
(defn factor [n]
  (var out @[])
  (var x n)
  (var d (int/s64 2))
  (while (<= (checked-mul d d) x)
    (while (= (mod x d) s64-zero)
      (array/push out d)
      (set x (checked-div x d)))
    (set d (if (= d (int/s64 2))
             (int/s64 3)
             (checked-add d (int/s64 2)))))
  (when (> x (int/s64 1))
    (array/push out x))
  (tuple ;out))

# Direct modular arithmetic: (a + b) mod M, no CRT.
(defn direct-mod [a b m]
  (mod-pos (checked-add a b) m))
