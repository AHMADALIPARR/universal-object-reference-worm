# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Test for kernels/symbolic/lisp-machine-compose.janet (K81).
# Ported from backend/lisp-rs/machine.rs tests (integer
# eval, (+ 1 2), define/lookup, if, lambda square,
# checkpoint, nested arithmetic, cons/car/cdr, display)
# plus the composed end-to-end scenario (forge + HolyC
# attached to the same machine).

(import ./lisp-machine-compose :as mc)
(import ./lisp-word :as w)

(var total 0)
(var failed 0)

(defn check [name got want]
  (++ total)
  (if (deep= got want)
    (print "ok   " name)
    (do (++ failed)
        (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-sub]
  (++ total)
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-sub (string res)))
      (print "ok   " name)
      (do (++ failed)
          (print "FAIL " name " — got "
                 (if ok (string "no error: " res) (string res))
                 ", want error containing " want-sub)))))

(defn i64 [n] (int/s64 n))

(defn int-word [n] {:tag :int :val (i64 n)})

(defn main [& args]
  (let [m (mc/make-machine)]
    (check "agent-id" (mc/machine-agent-id m) "METATRON")
    (check "tick-starts-zero" (mc/machine-tick m) 0)
    # --- machine.rs tests ---
    (check "eval-integer-42"
           (mc/eval-str m "42") (int-word 42))
    (check "display-42"
           (mc/display m (mc/eval-str m "42")) "42")
    (check "eval-add"
           (mc/eval-str m "(+ 1 2)") (int-word 3))
    (check "eval-define-lookup"
           (do (mc/eval-str m "(define x 40)")
               (mc/eval-str m "(+ x 2)"))
           (int-word 42))
    (check "eval-if-true"
           (mc/eval-str m "(if true 1 2)") (int-word 1))
    (check "eval-if-false"
           (mc/eval-str m "(if false 1 2)") (int-word 2))
    (check "eval-lambda-square"
           (do (mc/eval-str m "(define square (lambda (x) (* x x)))")
               (mc/eval-str m "(square 7)"))
           (int-word 49))
    (check "eval-nested-arith"
           (mc/eval-str m "(* (+ 2 3) (- 10 4))") (int-word 30))
    (check "eval-cons-car"
           (mc/eval-str m "(car (cons 1 2))") (int-word 1))
    (check "eval-cons-cdr"
           (mc/eval-str m "(cdr (cons 1 2))") (int-word 2))
    (check "display-cons"
           (mc/display m (mc/eval-str m "(cons 1 2)"))
           "(1 . 2)")
    (check "eval-expr-direct"
           (mc/eval-expr m (int-word 42)) (int-word 42))
    (check "eval-expr-bool"
           (mc/eval-expr m {:tag :bool :val true})
           {:tag :bool :val true})
    (check-err "eval-unbound"
      (fn [] (mc/eval-str m "nosuchsymbol"))
      "unbound")
    # --- checkpoint (D1: K55 chain, not the missing
    #     crate::chain module) ---
    (let [seal (mc/machine-checkpoint! m "before-answer" 1000)]
      (check "checkpoint-seal-nonempty" (> (length seal) 0) true)
      (check "checkpoint-tick" (mc/machine-tick m) 1)
      (check "vault-chain-length"
             (mc/machine-vault-chain-length m) 1)
      (check "vault-verify" (mc/machine-vault-verify m) true)
      (check "vault-latest-agent"
             ((mc/machine-vault-latest m) :agent-id)
             "METATRON (before-answer)"))
    # State survives a checkpoint + GC.
    (check "eval-after-checkpoint"
           (mc/eval-str m "(+ x 2)") (int-word 42))
    (let [swept (mc/machine-gc m)]
      (check "gc-returns-count" (= (type swept) :number) true)
      (check "eval-after-gc"
             (mc/eval-str m "(square 7)") (int-word 49)))
    # --- restore round-trip ---
    (mc/eval-str m "(define y 100)")
    (mc/machine-checkpoint! m "with-y" 2000)
    (let [dump (mc/machine-vault-latest m)
          m2 (mc/machine-restore dump)]
      (check "restore-tick" (mc/machine-tick m2) 2)
      (check "restore-agent-suffix"
             (mc/machine-agent-id m2) "METATRON (with-y)")
      (check "restore-eval-y"
             (mc/eval-str m2 "(+ y 42)") (int-word 142))
      (check "restore-eval-square"
             (mc/eval-str m2 "(square 7)") (int-word 49))
      (check "restore-fresh-vault"
             (mc/machine-vault-chain-length m2) 0)
      (check "restore-print-log-empty"
             (mc/machine-print-log m2) [])))
  # --- Attached forge subsystem ---
  (let [m (mc/make-machine)]
    (let [rec (mc/forge-record! m "METATRON" "SENTINEL"
                "(+ 1 2)" :incompatible "METATRON")]
      (check "forge-record-id" (rec :id) 0)
      (check "forge-record-seal-len" (length (rec :seal)) 64)
      (check "forge-pair-history"
             (length (mc/forge-pair-history m "SENTINEL" "METATRON"))
             1))
    (let [out (mc/forge-generate! m "build a bridge over the river"
                "north" "METATRON")]
      (check "forge-generate-worm-id"
             (string/has-prefix? "WORM-FORGE-" (out :worm-id)) true)
      (check "forge-generate-seal-len" (length (out :seal)) 64)))
  # --- Attached HolyC subsystem ---
  (let [m (mc/make-machine)]
    (check "holyc-arith"
           ((mc/holyc-run m "6 * 7") :value)
           {:tag :int :val (i64 42)})
    (check "holyc-print-log"
           ((mc/holyc-run m "Print(\"hello sovereign\")") :log)
           ["[HolyC::Print] hello sovereign"]))
  # --- Composed scenario: Lisp computes a value, it is
  #     injected into HolyC, forge records the exchange,
  #     and the whole world is checkpointed. ---
  (let [m (mc/make-machine)]
    (check "composed-define-tag"
           ((mc/eval-str m "(define answer 42)") :tag) :sym)
    (check "composed-lisp-value"
           (mc/eval-str m "(+ 40 2)") (int-word 42))
    (mc/holyc-inject! m "answer" 42)
    (check "composed-holyc-sees-answer"
           ((mc/holyc-run m "answer + 0") :value)
           {:tag :int :val (i64 42)})
    (mc/forge-record! m "METATRON" "SENTINEL" "answer=42"
      :incompatible "METATRON")
    (let [seal (mc/machine-checkpoint! m "composed" 3000)]
      (check "composed-checkpoint-seal" (> (length seal) 0) true)
      (check "composed-chain-length"
             (mc/machine-vault-chain-length m) 1)
      (check "composed-verify" (mc/machine-vault-verify m) true)
      (check "composed-eval-still-works"
             (mc/eval-str m "answer") (int-word 42))))

  (print (string "CHECKS " (- total failed) "/" total
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
