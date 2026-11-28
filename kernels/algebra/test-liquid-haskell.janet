# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/algebra/test-liquid-haskell.janet — reference
# equivalence tests for K72 (liquid-haskell.janet).
#
# References:
#  R1 — backend/relational-engine/Refinement.hs: the
#       SExpr type, the slen / isWellFormed /
#       containsNoHoles measures, the NonEmptyExpr /
#       ValidAST aliases, evalo / lookupo / fromLst,
#       synthesizeAndVerify, and the two `trivial`
#       theorems. Every assertion below is checked
#       against the spec's own text, including the spec
#       bugs (D2), which are asserted as specified
#       behaviour, not repaired.
#
# Run: janet test-liquid-haskell.janet
#      (from kernels/algebra/).

(import ./liquid-haskell :as lh)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- constructors ---
  (check "sym" (lh/sym "x") {:tag :sym :name "x"})
  (check "num" (lh/num 5) {:tag :num :val 5})
  (check "lst" (lh/lst [(lh/num 1)]) {:tag :lst :items [(lh/num 1)]})
  (check "hole" (lh/hole 3) {:tag :hole :id 3})

  # --- slen (R1) ---
  (check "slen sym" (lh/slen (lh/sym "abc")) 3)
  (check "slen num" (lh/slen (lh/num 7)) 1)
  (check "slen lst" (lh/slen (lh/lst [(lh/num 1) (lh/num 2)])) 2)
  (check "slen empty lst" (lh/slen (lh/lst [])) 0)
  (check "slen hole" (lh/slen (lh/hole 1)) 0)
  (check "slen lambda" (lh/slen (lh/lambda "x" (lh/num 1))) 2)
  (check "slen app" (lh/slen (lh/app (lh/sym "f") (lh/num 1))) 3)
  (check "slen closure ignores env"
         (lh/slen (lh/closure "x" (lh/num 1) (lh/lst [(lh/num 9) (lh/num 8)])))
         2)

  # --- isWellFormed (R1) ---
  (check "wf sym" (lh/well-formed? (lh/sym "x")) true)
  (check "wf num" (lh/well-formed? (lh/num 1)) true)
  (check "wf hole" (lh/well-formed? (lh/hole 1)) false)
  (check "wf empty lst" (lh/well-formed? (lh/lst [])) false)
  (check "wf lst" (lh/well-formed? (lh/lst [(lh/num 1) (lh/sym "x")])) true)
  (check "wf lst with hole"
         (lh/well-formed? (lh/lst [(lh/num 1) (lh/hole 2)])) false)
  (check "wf lambda" (lh/well-formed? (lh/lambda "x" (lh/num 1))) true)
  (check "wf lambda hole body"
         (lh/well-formed? (lh/lambda "x" (lh/hole 1))) false)
  (check "wf app" (lh/well-formed? (lh/app (lh/sym "f") (lh/num 1))) true)
  (check "wf app hole"
         (lh/well-formed? (lh/app (lh/hole 1) (lh/num 1))) false)
  (check "wf closure"
         (lh/well-formed? (lh/closure "x" (lh/num 1) (lh/lst []))) false)
  (check "wf closure good env"
         (lh/well-formed? (lh/closure "x" (lh/num 1) (lh/lst [(lh/num 2)]))) true)

  # --- containsNoHoles (R1) ---
  (check "no-holes sym" (lh/contains-no-holes? (lh/sym "x")) true)
  (check "no-holes hole" (lh/contains-no-holes? (lh/hole 1)) false)
  (check "no-holes empty lst" (lh/contains-no-holes? (lh/lst [])) true)
  (check "no-holes nested hole"
         (lh/contains-no-holes? (lh/lst [(lh/num 1) (lh/app (lh/hole 2) (lh/num 3))]))
         false)
  (check "no-holes closure env hole"
         (lh/contains-no-holes?
           (lh/closure "x" (lh/num 1) (lh/lst [(lh/hole 1)]))) false)

  # --- refinement aliases (R1; D4) ---
  (check "non-empty sym" (lh/non-empty-expr? (lh/sym "x")) true)
  (check "non-empty hole" (lh/non-empty-expr? (lh/hole 1)) false)
  (check "non-empty empty lst" (lh/non-empty-expr? (lh/lst [])) false)
  (check "valid-ast good" (lh/valid-ast? (lh/lst [(lh/num 1)])) true)
  (check "valid-ast hole" (lh/valid-ast? (lh/hole 1)) false)
  (check "valid-ast empty lst" (lh/valid-ast? (lh/lst [])) false)

  # --- lookupo (R1) ---
  (let [env [(lh/lst [(lh/sym "x") (lh/num 5)])
             (lh/lst [(lh/sym "y") (lh/num 6)])
             (lh/num 99)]]
    (check "lookupo hit" (lh/lookupo "x" env (lh/num 5)) (lh/num 5))
    (check "lookupo second" (lh/lookupo "y" env (lh/num 6)) (lh/num 6))
    (check "lookupo value mismatch stops"
           (lh/lookupo "x" env (lh/num 7)) nil)
    (check "lookupo missing key" (lh/lookupo "z" env (lh/num 5)) nil)
    (check "lookupo skips non-lst entries"
           (lh/lookupo "y" env (lh/num 6)) (lh/num 6))
    (check "lookupo empty env" (lh/lookupo "x" [] (lh/num 5)) nil))
  (check "lookupo non-pair lst skipped"
         (lh/lookupo "x" [(lh/lst [(lh/sym "x")])] (lh/num 5)) nil)
  (check "lookupo 3-elem lst skipped"
         (lh/lookupo "x" [(lh/lst [(lh/sym "x") (lh/num 5) (lh/num 6)])] (lh/num 5))
         nil)

  # --- from-lst (R1) ---
  (check "from-lst" (lh/from-lst (lh/lst [(lh/num 5) (lh/sym "y")]))
         @[["0" (lh/num 5)] ["1" (lh/sym "y")]])
  (check "from-lst empty" (lh/from-lst (lh/lst [])) @[])
  (check "from-lst non-lst" (lh/from-lst (lh/num 1)) @[])

  # --- evalo: Sym / Num / Lambda (R1) ---
  (let [env [(lh/lst [(lh/sym "x") (lh/num 5)])]]
    (check "evalo sym" (lh/evalo (lh/sym "x") env (lh/num 5)) (lh/num 5))
    (check "evalo sym mismatch" (lh/evalo (lh/sym "x") env (lh/num 6)) nil))
  (check "evalo num match" (lh/evalo (lh/num 5) [] (lh/num 5)) (lh/num 5))
  (check "evalo num mismatch" (lh/evalo (lh/num 5) [] (lh/num 6)) nil)
  (check "evalo lambda makes closure"
         (lh/evalo (lh/lambda "x" (lh/num 1)) [] (lh/num 9))
         (lh/closure "x" (lh/num 1) (lh/lst [])))
  (check "evalo lambda captures env"
         (lh/evalo (lh/lambda "x" (lh/num 1))
                   [(lh/lst [(lh/sym "y") (lh/num 2)])]
                   (lh/num 9))
         (lh/closure "x" (lh/num 1)
                     (lh/lst [(lh/lst [(lh/sym "y") (lh/num 2)])])))
  (check "evalo hole is nothing" (lh/evalo (lh/hole 1) [] (lh/num 1)) nil)
  (check "evalo lst is nothing"
         (lh/evalo (lh/lst [(lh/num 1)]) [] (lh/num 1)) nil)
  (check "evalo closure is nothing"
         (lh/evalo (lh/closure "x" (lh/num 1) (lh/lst [])) [] (lh/num 1)) nil)

  # --- evalo: App, closed body (R1; D2) ---
  # App (λx.7) 5 against expected 7: fv is the closure,
  # xv is 5 (evaluated against 7? No — xv is evalo 5
  # against val 7, which is Nothing, so the whole App
  # is Nothing: BOTH f and x are evaluated against the
  # SAME expected val.
  (check "evalo app arg must match val too"
         (lh/evalo (lh/app (lh/lambda "x" (lh/num 7)) (lh/num 5))
                   [] (lh/num 7))
         nil)
  # App (λx.7) 7 against expected 7: xv = evalo 7 == 7,
  # body is the closed Num 7, so it returns 7.
  (check "evalo app closed body"
         (lh/evalo (lh/app (lh/lambda "x" (lh/num 7)) (lh/num 7))
                   [] (lh/num 7))
         (lh/num 7))
  # App (λx.x) 7 against expected 7: the body is Sym "x",
  # but the env entry fromLst builds is the bare pair
  # ["0", 7] — NOT a Lst [Sym, v] — so lookupo can never
  # match it (SPEC BUG, D2). The App evaluates to nil.
  (check "evalo app param lookup fails (spec bug)"
         (lh/evalo (lh/app (lh/lambda "x" (lh/sym "x")) (lh/num 7))
                   [] (lh/num 7))
         nil)
  # Non-closure head: App 5 7 -> Nothing.
  (check "evalo app non-closure head"
         (lh/evalo (lh/app (lh/num 5) (lh/num 7)) [] (lh/num 7)) nil)

  # --- synthesizeAndVerify (R1) ---
  (check "synth valid" (lh/synthesize-and-verify (lh/lst [(lh/num 1)]))
         (lh/lst [(lh/num 1)]))
  (check "synth hole" (lh/synthesize-and-verify (lh/hole 1)) nil)
  (check "synth empty lst" (lh/synthesize-and-verify (lh/lst [])) nil)
  (check "synth nested hole"
         (lh/synthesize-and-verify (lh/lst [(lh/num 1) (lh/hole 2)])) nil)
  (check "synth sym" (lh/synthesize-and-verify (lh/sym "x")) (lh/sym "x"))

  # --- theorem checks (R1; D1) ---
  (check "theorem synth preserves wf, valid"
         (lh/check-synthesis-preserves-wf (lh/lst [(lh/num 1)])) true)
  (check "theorem synth preserves wf, hole"
         (lh/check-synthesis-preserves-wf (lh/hole 1)) true)
  (check "theorem synth preserves wf, empty"
         (lh/check-synthesis-preserves-wf (lh/lst [])) true)
  (check "theorem evalo deterministic, num"
         (lh/check-evalo-deterministic (lh/num 5) [] (lh/num 5) (lh/num 5)) true)
  (check "theorem evalo deterministic, mismatch"
         (lh/check-evalo-deterministic (lh/num 5) [] (lh/num 5) (lh/num 6)) true)
  (check "theorem evalo deterministic, app"
         (lh/check-evalo-deterministic
           (lh/app (lh/lambda "x" (lh/num 7)) (lh/num 7)) [] (lh/num 7) (lh/num 7))
         true)

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
