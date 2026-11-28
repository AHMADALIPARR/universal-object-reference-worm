# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/wasm-build.janet — a Janet WASM binary
# encoder.
#
# Replaces build.mjs (the Node step of the old lowering
# pipeline). Reads the defparameter from olsl/zeta-zeros.lisp
# (the single source of truth: ten f64s), encodes them
# little-endian, and builds the zeta-zeros WASM module with
# the same type/func/memory/export/code/data sections and the
# same function bodies build.mjs built — byte-identical output.
#
# The module:
#   exports memory (1 page), zero(i) -> f64 (0-based),
#   zero-count() -> i32 (10), seed-gamma(i) -> f64 (1-based,
#   traps outside 1..10). The ten zeros live in linear memory
#   at offset 0 (10 x f64 = 80 bytes).
#
# f64 encoding is pure Janet: the double is decomposed into
# sign/exponent/mantissa by exact power-of-two scaling (no
# float-to-int cast, which Janet rejects for non-integers),
# then the 64 bits are emitted little-endian. Verified
# bit-exact against the committed module for all ten zeros.
#
# Outputs (under kernels/data/):
#   zeta-zeros.wasm -- the 215-byte module
#   zeta-zeros.wat  -- the .wat text equivalent
#
# Usage: janet wasm-build.janet [lisp-path] [wasm-path] [wat-path]
# Defaults (relative to this file): ../../olsl/zeta-zeros.lisp,
# ../data/zeta-zeros.wasm, ../data/zeta-zeros.wat.
# Exits nonzero on any error.

(import ../../worm/worm_sha256 :as crypto)

(def expected-wasm-sha256
  "79387f5eda6f501eaf3a720f5f2a479106881d8951f82836dd8b0d1edb2d93e2")

(def expected-wasm-len 215)

# --- byte assembly ---

(defn- plain-num [x]
  # buffer/push-byte wants a plain number, not int/s64
  # (bitwise ops return int/s64). Convert via string.
  (if (= (type x) :number) x (scan-number (string x))))

(defn- push-bytes [buf bytes]
  (each b bytes (buffer/push-byte buf (plain-num b)))
  buf)

(defn- uleb [n]
  # Unsigned LEB128 of a non-negative integer. Returns an
  # array of bytes. (Note: break does not carry a value out
  # of a while loop in Janet, so use a done flag and return
  # out after the loop.)
  (let [out @[]]
    (var v n)
    (var done false)
    (while (not done)
      (let [b (band v 0x7F)]
        (set v (brshift v 7))
        (if (> v 0)
          (array/push out (bor b 0x80))
          (do (array/push out b) (set done true)))))
    out))

(defn- section [buf id payload]
  # One WASM section: id, LEB128 length, payload bytes.
  (buffer/push-byte buf id)
  (push-bytes buf (uleb (length payload)))
  (push-bytes buf payload)
  buf)

(defn- vec-of [items]
  # A vector: LEB128 count, then each item's bytes in order.
  # Each item is an array of bytes.
  (let [out @[]]
    (array/push out ;(uleb (length items)))
    (each it items (array/push out ;it))
    out))

(defn- str-bytes [s]
  # A length-prefixed UTF-8 string.
  (let [bytes (string/bytes s)]
    [;(uleb (length bytes)) ;bytes]))

# --- f64 encoding (pure Janet, bit-exact) ---

(defn f64-bits [x]
  # The IEEE 754 binary64 bits of a double, as int/s64.
  # Exact for normal numbers: scaling by powers of two is
  # exact, and the mantissa integer is < 2^52, exactly
  # representable. Zero, negatives, and subnormals are not
  # needed for the zeta zeros (all normal and positive), but
  # zero and negative are handled anyway.
  (cond (= x 0.0) (int/s64 0)
        (< x 0.0) (bor (f64-bits (- x)) (blshift (int/s64 1) 63))
        (do (var v x)
            (var e 0)
            (while (>= v 2.0) (set v (/ v 2.0)) (++ e))
            (while (< v 1.0) (set v (* v 2.0)) (-- e))
            (let [m (math/floor (+ (* (- v 1.0) 4503599627370496.0) 0.5))]
              (bor (blshift (int/s64 (+ e 1023)) 52) (int/s64 m))))))

(defn f64-le-bytes [x]
  # The 8 little-endian bytes of a double, as plain numbers
  # (bitwise ops return int/s64; convert, as in push-bytes).
  (let [bits (f64-bits x)
        out @[]]
    (for i 0 8
      (array/push out (scan-number (string (band (brshift bits (* i 8)) 255)))))
    out))

# --- reading the defparameter ---

(defn read-zeros [lisp-text]
  # The ten numbers out of (defparameter *zeta-zeros* #(...
  # d0 ...)). The "d0" suffix is stripped; each token must
  # parse to a finite number. Exactly 10 required.
  (let [marker "(defparameter *zeta-zeros*"
        mi (string/find marker lisp-text)]
    (when (nil? mi)
      (error "defparameter *zeta-zeros* not found"))
    (let [vi (string/find "#(" lisp-text mi)]
      (when (nil? vi)
        (error "defparameter *zeta-zeros* has no #( vector"))
      (let [start (+ vi 2)
            ei (string/find ")" lisp-text start)]
        (when (nil? ei)
          (error "defparameter *zeta-zeros* vector is unterminated"))
        (let [body (string/slice lisp-text start ei)
              toks (filter (fn [t] (not= t "")) (string/split " " (string/replace-all "\n" " " body)))
              nums @[]]
          (each t toks
            (let [clean (if (string/has-suffix? "d0" t)
                          (string/slice t 0 (- (length t) 2))
                          t)
                  n (scan-number clean)]
              (when (or (nil? n) (not= n n) (= n math/inf) (= n (- math/inf)))
                (error (string "bad zero literal: " t)))
              (array/push nums n)))
          (when (not= (length nums) 10)
            (error (string "expected 10 zeros, got " (length nums))))
          nums)))))

# --- the module (same sections and bodies as build.mjs) ---

(def zero-body
  [0x00                     # no locals
   0x20 0x00                # local.get 0
   0x41 0x08                # i32.const 8
   0x6c                     # i32.mul
   0x2b 0x03 0x00           # f64.load align=3 offset=0
   0x0b])                   # end

(def count-body
  [0x00 0x41 0x0a 0x0b])     # no locals; i32.const 10; end

(def gamma-body
  [0x00
   0x20 0x00 0x41 0x01 0x48 # local.get 0; i32.const 1; i32.lt_s
   0x04 0x40 0x00 0x0b      # if; unreachable; end
   0x20 0x00 0x41 0x0a 0x4a # local.get 0; i32.const 10; i32.gt_s
   0x04 0x40 0x00 0x0b      # if; unreachable; end
   0x20 0x00 0x41 0x01 0x6b # local.get 0; i32.const 1; i32.sub
   0x41 0x08 0x6c           # i32.const 8; i32.mul
   0x2b 0x03 0x00           # f64.load
   0x0b])

(defn build-wasm [zeros]
  # The full 215-byte module as a buffer.
  (let [data @[]]
    (each z zeros (array/push data ;(f64-le-bytes z)))
    (let [out (buffer/new 0)]
      # Magic + version.
      (push-bytes out [0x00 0x61 0x73 0x6d 0x01 0x00 0x00 0x00])
      # Type section: 0: (i32)->f64, 1: ()->i32
      (section out 1 (vec-of [[0x60 0x01 0x7f 0x01 0x7c]
                              [0x60 0x00 0x01 0x7f]]))
      # Function section: zero (type 0), zero-count (type 1),
      # seed-gamma (type 0)
      (section out 3 (vec-of [[0] [1] [0]]))
      # Memory section: one memory, min 1 page
      (section out 5 (vec-of [[0x00 0x01]]))
      # Export section: memory, zero, zero-count, seed-gamma
      (section out 7 (vec-of [[;(str-bytes "memory") 0x02 0x00]
                              [;(str-bytes "zero") 0x00 0x00]
                              [;(str-bytes "zero-count") 0x00 0x01]
                              [;(str-bytes "seed-gamma") 0x00 0x02]]))
      # Code section
      (section out 10 (vec-of [[;(uleb (length zero-body)) ;zero-body]
                               [;(uleb (length count-body)) ;count-body]
                               [;(uleb (length gamma-body)) ;gamma-body]]))
      # Data section: active segment, memory 0, offset 0, 80 bytes
      (section out 11 (vec-of [[0x00 0x41 0x00 0x0b
                                ;(uleb (length data)) ;data]]))
      out)))

(defn build-wat [zeros]
  # The .wat text equivalent (same text build.mjs produced,
  # with the generator noted as this Janet module).
  (let [bytes @[]]
    (each z zeros (array/push bytes ;(f64-le-bytes z)))
    (let [escapes (string/join
                    (map (fn [b] (string "\\" (string/format "%02x" b))) bytes)
                    "")]
      (string
        ";; Copyright (C) 2026 AHMADALIPARR\n"
        ";; SPDX-License-Identifier: AGPL-3.0-only\n"
        "\n"
        ";; zeta-zeros.wat -- the zeta zeros in WASM linear memory.\n"
        ";; Generated by kernels/lowering/wasm-build.janet from the\n"
        ";; defparameter in zeta-zeros.lisp; do not edit by hand.\n"
        ";; Memory layout (see olsl/wasm-abi.clj):\n"
        ";;   offset 0, 80 bytes: the ten zeros as f64 little-endian.\n"
        ";; Exports: memory, zero(i) -> f64 (0-based), zero-count() -> i32,\n"
        ";; seed-gamma(i) -> f64 (1-based seed index, traps outside 1..10).\n"
        "(module\n"
        "  (memory (export \"memory\") 1)\n"
        "  (data (i32.const 0) \"" escapes "\")\n"
        "  (func (export \"zero\") (param i32) (result f64)\n"
        "    (f64.load\n"
        "      (i32.mul (local.get 0) (i32.const 8))))\n"
        "  (func (export \"zero-count\") (result i32)\n"
        "    (i32.const 10))\n"
        "  (func (export \"seed-gamma\") (param i32) (result f64)\n"
        "    (if (i32.lt_s (local.get 0) (i32.const 1)) (then unreachable))\n"
        "    (if (i32.gt_s (local.get 0) (i32.const 10)) (then unreachable))\n"
        "    (f64.load\n"
        "      (i32.mul\n"
        "        (i32.sub (local.get 0) (i32.const 1))\n"
        "        (i32.const 8)))))\n"))))

(defn main [& args]
  # args[0] is the script path itself; the user's args follow.
  (let [uargs (drop 1 args)
        lisp-path (if (> (length uargs) 0) (get uargs 0) "../../olsl/zeta-zeros.lisp")
        wasm-path (if (> (length uargs) 1) (get uargs 1) "../data/zeta-zeros.wasm")
        wat-path (if (> (length uargs) 2) (get uargs 2) "../data/zeta-zeros.wat")
        zeros (read-zeros (slurp lisp-path))
        wasm (build-wasm zeros)
        wat (build-wat zeros)]
    (when (not= (length wasm) expected-wasm-len)
      (error (string "built module is " (length wasm)
                     " bytes, expected " expected-wasm-len)))
    (spit wasm-path (string wasm))
    (spit wat-path wat)
    (let [sha (crypto/sha256 (string wasm))]
      (print (string "wrote " wasm-path " + " wat-path
                     " (" (length wasm) " bytes, 10 zeros)"))
      (print (string "sha256: " sha))
      (when (not= sha expected-wasm-sha256)
        (error (string "wasm sha256 mismatch: got " sha
                       ", expected " expected-wasm-sha256)))
      (print "sha256 matches the committed module"))
    (each [i z] (pairs zeros)
      (print (string "  zero[" i "] = " z)))))
