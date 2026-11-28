# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-dsssl-rules.janet — reference
# equivalence tests for K106 (dsssl-rules.janet).
#
# References:
#  R1 — dsssl-synthesis/dsssl-synthesis.mjs
#       DSSSLEvaluator: element / process-children /
#       make / attribute-string / string=? / if / let*.
#  R2 — dsssl-synthesis/dsssl-synthesis-fixed.mjs
#       Phase 2 inline mapping (processedNodes).
#  R3 — dsssl-synthesis/dsssl-synthesis.mjs
#       synthesizeWithDSSL Phase 2 + Phase 3
#       (unify the VERIFIED-AST-NODE against its
#       pattern — K104).
#  R4 — audit/kernels.md K106 points 2, 9, 13.
#
# Run: janet test-dsssl-rules.janet
#      (from kernels/transforms/).

(import ./dsssl-rules :as r)
(import ../symbolic/sgml-grove :as g)
(import ../symbolic/minikanren-unify :as u)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(def node-1 ["NODE" ":pass" "1" ":status" "CANDIDATE_1"
             ["VERDICT" "UNSAT"]])
(def node-2 ["NODE" ":pass" "2" ":status" "CANDIDATE_2"
             ["VERDICT" "SAT"]])

(defn main [& args]
  # --- R1: scalars pass through ---
  (check "rule string" (r/eval-rule "hello" node-1) "hello")
  (check "rule number" (r/eval-rule 42 node-1) 42)
  (check "rule nil" (r/eval-rule nil node-1) nil)

  # --- R1: element ignores its pattern, evaluates body ---
  (check "element process-children"
         (r/eval-rule ["element" "NODE" ["process-children"]] node-1)
         [["VERDICT" "UNSAT"]])

  # --- R1/D1: process-children strips attribute pairs ---
  (check "process-children children only"
         (r/process-children node-1) [["VERDICT" "UNSAT"]])
  (check "process-children no children"
         (r/process-children ["NODE" ":status" "X"]) [])
  (check "process-children no attrs"
         (r/process-children ["NODE" ["A"] ["B"]]) [["A"] ["B"]])
  (check-err "process-children non-sexp"
             (fn [] (r/process-children "not-a-sexp"))
             "process-children: context is not an S-expr")

  # --- R1/D9: make returns operands unevaluated ---
  (check "make"
         (r/eval-rule ["make" "VERIFIED-AST-NODE" ":status" "CANDIDATE_2"] node-1)
         ["VERIFIED-AST-NODE" ":status" "CANDIDATE_2"])

  # --- R1: attribute-string ---
  (check "attribute-string found"
         (r/eval-rule ["attribute-string" "status"] node-1) "CANDIDATE_1")
  (check "attribute-string missing"
         (r/eval-rule ["attribute-string" "nope"] node-1) nil)
  (check "get-attribute direct" (r/get-attribute "pass" node-2) "2")

  # --- R1/D5: string=? compares raw operands ---
  (check "string=? true" (r/eval-rule ["string=?" "a" "a"] node-1) true)
  (check "string=? false" (r/eval-rule ["string=?" "a" "b"] node-1) false)
  (check "string=? raw forms"
         (r/eval-rule ["string=?" ["process-children"] ["process-children"]] node-1)
         true)

  # --- R1/D4: if ---
  (check "if then"
         (r/eval-rule ["if" ["string=?" "a" "a"] "yes" "no"] node-1) "yes")
  (check "if else"
         (r/eval-rule ["if" ["string=?" "a" "b"] "yes" "no"] node-1) "no")
  (check "if nil cond is false"
         (r/eval-rule ["if" ["attribute-string" "nope"] "yes" "no"] node-1) "no")
  (check "if 0 cond is truthy in Janet (D4)"
         (r/eval-rule ["if" 0 "yes" "no"] node-1) "yes")

  # --- R1/D2/D3: let* ---
  (check "let* single body"
         (r/eval-rule ["let*" [["x" "bound"]] ["string=?" "a" "a"]] node-1)
         true)
  (check "let* multi body"
         (r/eval-rule ["let*" [["x" 1]] "first" "second"] node-1)
         ["first" "second"])
  (check "let* body sees context"
         (r/eval-rule ["let*" [["x" 1]] ["attribute-string" "status"]] node-1)
         "CANDIDATE_1")
  (check-err "let* throwing binding propagates"
             (fn [] (r/eval-rule ["let*" [["x" ["process-children"]]] "body"]
                                 "not-a-sexp"))
             "process-children: context is not an S-expr")

  # --- R1: unknown operator echoes the rule ---
  (check "unknown operator"
         (r/eval-rule ["frobnicate" 1 2] node-1) ["frobnicate" 1 2])

  # --- R2/D7: Phase 2 node mapping (fixed variant) ---
  (check "phase2 candidate_1"
         (r/process-refinement-node node-1)
         ["MUTATE-BACKTRACK-NODE" ":status" "CANDIDATE_1"])
  (check "phase2 candidate_2"
         (r/process-refinement-node node-2)
         ["VERIFIED-AST-NODE" ":status" "CANDIDATE_2"])
  (check "phase2 non-array passes through"
         (r/process-refinement-node "text") "text")

  # --- R2/R3: Phase 2 over the shipped SGML input, then
  #     Phase 3 unification (K104) on the verified node ---
  (let [sgml (string "<SYNTHESIS-GROVE verbose=\"TRUE\" engine=\"DSSSL-SCHEME\">\n"
                     "  <REFINEMENT-TREE>\n"
                     "    <NODE pass=\"1\" status=\"CANDIDATE_1\">\n"
                     "      <VERDICT>UNSAT</VERDICT>\n"
                     "    </NODE>\n"
                     "    <NODE pass=\"2\" status=\"CANDIDATE_2\">\n"
                     "      <VERDICT>SAT</VERDICT>\n"
                     "    </NODE>\n"
                     "  </REFINEMENT-TREE>\n"
                     "</SYNTHESIS-GROVE>")
        sexpr (g/grove->sexpr ((g/parse-grove sgml) :tree))
        processed (r/process-refinement-tree sexpr)]
    (check "phase2 tree"
           processed
           @[["MUTATE-BACKTRACK-NODE" ":status" "CANDIDATE_1"]
             ["VERIFIED-AST-NODE" ":status" "CANDIDATE_2"]])
    (check "phase2 no tree" (r/process-refinement-tree ["GROVE"]) [])
    (check "phase3 unify verified node"
           (u/unify (get processed 1)
                    ["VERIFIED-AST-NODE" ":status" "_status_var"] {})
           {"_status_var" "CANDIDATE_2"})
    (check "phase3 unify rejected node fails"
           (u/unify (get processed 0)
                    ["VERIFIED-AST-NODE" ":status" "_status_var"] {})
           nil))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
