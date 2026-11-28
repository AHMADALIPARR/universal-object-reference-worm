# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-machine-handshake.janet — reference
# equivalence tests for K73 (machine-handshake.janet).
#
# References:
#  R1 — backend/ahmad-docking/machine-client.mjs: evaluate,
#       handshake, seal, batchEval, snapshot,
#       runSexpHandshake. Seals are pinned against the
#       system sha256sum oracle, not against the JS file.
#  R2 — kernels/symbolic/lisp-bridge-js.janet (K66): the
#       evaluator underneath; the handshake tick/seal
#       values come from its eval-src.
#
# Run: janet test-machine-handshake.janet
#      (from kernels/memory/).

(import ./machine-handshake :as hs)
(import ../symbolic/lisp-bridge-js :as lisp)

(var passed 0)
(var failed 0)

# NOTE: `=` on mutable arrays is identity-based in this
# Janet build; all value comparisons here use `deep=`.
(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-close [name got want tol]
  (if (<= (math/abs (- got want)) tol)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want " ±" tol))))

(defn main [& args]
  (check-close "phi-weight" hs/phi-weight 11.090169943749475 1e-9)

  # --- evaluate (R1, R2) ---
  (let [m (lisp/make-machine)]
    (check "evaluate result" ((hs/evaluate m "(+ 1 2)") :result) 3)
    (check "evaluate tick" ((hs/evaluate m "(+ 3 4)") :tick) 2))

  # --- handshake (R1; D1) ---
  (let [m (lisp/make-machine)
        h (hs/handshake m "(+ 1 2)" "lisp" 1700000000000)]
    (check "handshake agent" (h :agent) "METATRON-LISP")
    (check "handshake hat" (h :hat) "lisp")
    (check "handshake ts injected" (h :ts) 1700000000000)
    (check "handshake tick" (h :tick) 1)
    (check "handshake src" (h :src) "(+ 1 2)")
    (check "handshake result json" (h :result) "3")
    # SHA-256("1:3") first 16 hex, pinned by the oracle.
    (check "handshake seal" (h :seal) "85f2ef987b76f4c3")
    (check-close "handshake phi-weight" (h :phi-weight) 11.090169943749475 1e-9))
  (let [m (lisp/make-machine)
        h (hs/handshake m "(list 1 2 3)")]
    (check "handshake default hat" (h :hat) "lisp")
    (check "handshake list result json" (h :result) "[1,2,3]")
    (check "handshake ts is a number" (number? (h :ts)) true))

  # --- seal (R1) ---
  (let [m (lisp/make-machine)
        s (hs/seal m 42)]
    # SHA-256("DOCKING:42:{}") first 16 hex, pinned.
    (check "seal 42" (s :seal) "c240f1a35860b1f6")
    (check "seal token" (s :token) "42")
    (check "seal observed" (s :observed) true)
    (check "seal tick" (s :tick) 0))
  (let [m (lisp/make-machine)
        s (hs/seal m "hello")]
    # SHA-256("DOCKING:\"hello\":{}") first 16 hex, pinned.
    (check "seal string" (s :seal) "173c21caa3e11180")
    (check "seal string token" (s :token) "\"hello\""))

  # --- batch-eval (R1, R2; D2) ---
  (let [m (lisp/make-machine)
        b (hs/batch-eval m ["(+ 1 2)" "(+ 3 4)"])]
    (check "batch results" (map (fn [r] (r :result)) (b :results)) @[3 7])
    (check "batch ticks" (map (fn [r] (r :tick)) (b :results)) @[1 2])
    # SHA-256("85f2ef987b76f4c3:7bcddfc2024dd934") first 16, pinned.
    (check "batch chain seal" (b :chain-seal) "e68e49cc7d31c2d1"))
  (let [m (lisp/make-machine)
        b (hs/batch-eval m [])]
    (check "batch empty results" (b :results) @[])
    # SHA-256("") first 16 hex.
    (check "batch empty chain" (b :chain-seal) "e3b0c44298fc1c14"))

  # --- snapshot (R1) ---
  (let [m (lisp/make-machine)]
    (hs/evaluate m "(define x 5)")
    (let [s (hs/snapshot m)]
      (check "snapshot tick" (s :tick) 1)
      (check "snapshot env" (s :env) {"x" 5})
      (check "vault length" (length (m :vault)) 1)))

  # --- run-sexp-handshake (R1; D5) ---
  (let [m (lisp/make-machine)
        out (hs/run-sexp-handshake m ["(+ 1 2)"])]
    (check "sexp handshake" out
           (string "(machine-handshake\n"
                   "  (agent \"METATRON\")\n"
                   "  (tick 1)\n"
                   "  (world-seal \"20a25db2ce9ffc98\")\n"
                   "  (entry (index 0) (src \"(+ 1 2)\") (result 3) (tick 1) (seal \"85f2ef987b76f4c3\"))\n"
                   ")")))
  (let [m (lisp/make-machine)
        out (hs/run-sexp-handshake m ["(quote \"hi\")" "(+ 1 2)"])]
    # `"` in src is escaped as `'` (D5); the result of
    # (quote "hi") is the 4-char SYMBOL `"hi"` (there are
    # no string literals), whose JSON form is `"\"hi\""`;
    # its seal is SHA-256("1:\"\\\"hi\\\"\"") first 16 hex.
    (check "sexp handshake escaping" out
           (string "(machine-handshake\n"
                   "  (agent \"METATRON\")\n"
                   "  (tick 2)\n"
                   "  (world-seal \"f18d4605078377be\")\n"
                   "  (entry (index 0) (src \"(quote 'hi')\") (result \"\\\"hi\\\"\") (tick 1) (seal \"e017120d86a57c38\"))\n"
                   "  (entry (index 1) (src \"(+ 1 2)\") (result 3) (tick 2) (seal \"8e0375adfc1f4563\"))\n"
                   ")")))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
