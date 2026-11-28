# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-dsssl-synthesis.janet — reference
# equivalence tests for K105 (dsssl-synthesis.janet).
#
# References:
#  R1 — dsssl-synthesis/dsssl-kernel.mjs: evalGroveNode
#       / synthesizeBindings / applyRule / serializeGrove
#       / runDSSL + TARGET_INVARIANT 20.
#  R2 — dsssl-synthesis/test-dsssl.mjs: the shipped test
#       (?x + 4) * 4 = 20, candidate 1, VERIFIED.
#  R3 — dsssl-synthesis/dsssl-input.sgml (read from disk).
#  R4 — dsssl-synthesis/sovereign-dsssl.dsl: the spec
#       (including its GROVE-evaluating divergence, D2).
#  R5 — audit/kernels.md K105 points 2, 3, 5, 13.
#
# Run: janet test-dsssl-synthesis.janet
#      (from kernels/transforms/).

(import ./dsssl-synthesis :as d)
(import ../symbolic/sgml-grove :as g)
(import ../../worm/worm_sha256 :as crypto)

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

(def shipped-sgml (slurp "../../dsssl-synthesis/dsssl-input.sgml"))

(def expected-output
  (string "<SYNTHESIZED-GROVE STATUS=\"VERIFIED\">\n"
          "  <EXPR ID=\"root\">\n"
          "    <OP>*</OP>\n"
          "    <LEFT>\n"
          "      <EXPR ID=\"inner\">\n"
          "        <OP>+</OP>\n"
          "        <LEFT>\n"
          "          <SYNTHESIZED-INT RESOLVED-FROM=\"?x\">1</SYNTHESIZED-INT>\n"
          "        </LEFT>\n"
          "        <RIGHT>\n"
          "          <INT>4</INT>\n"
          "        </RIGHT>\n"
          "      </EXPR>\n"
          "    </LEFT>\n"
          "    <RIGHT>\n"
          "      <INT>4</INT>\n"
          "    </RIGHT>\n"
          "  </EXPR>\n"
          "</SYNTHESIZED-GROVE>"))

(defn grove-of [sgml]
  ((g/parse-grove sgml) :tree))

(defn main [& args]
  # --- R1: eval-grove ---
  (check "eval int" (d/eval-grove (grove-of "<INT>4</INT>") []) 4)
  (check "eval int empty is 0 (D6)"
         (d/eval-grove (grove-of "<INT></INT>") []) 0)
  (check "eval int exponent" (d/eval-grove (grove-of "<INT>1e3</INT>") []) 1000)
  (check "eval int hex" (d/eval-grove (grove-of "<INT>0x10</INT>") []) 16)
  (check "eval int unparseable" (d/eval-grove (grove-of "<INT>abc</INT>") []) nil)
  (check "eval nil node" (d/eval-grove nil []) nil)
  (check "eval unknown gi" (d/eval-grove (grove-of "<FOO>1</FOO>") []) nil)
  (check "eval hole unbound"
         (d/eval-grove (grove-of "<HOLE var=\"?x\">") []) nil)
  (check "eval hole bound"
         (d/eval-grove (grove-of "<HOLE var=\"?x\">") [["?x" 7]]) 7)
  (let [expr (grove-of (string "<EXPR><OP>/</OP>"
                               "<LEFT><INT>10</INT></LEFT>"
                               "<RIGHT><INT>0</INT></RIGHT></EXPR>"))]
    (check "eval div by zero" (d/eval-grove expr []) nil))
  (let [expr (grove-of (string "<EXPR><OP>^</OP>"
                               "<LEFT><INT>2</INT></LEFT>"
                               "<RIGHT><INT>3</INT></RIGHT></EXPR>"))]
    (check "eval unknown op is 0 (D4)" (d/eval-grove expr []) 0))
  (let [expr (grove-of (string "<EXPR><OP>-</OP>"
                               "<LEFT><INT>10</INT></LEFT>"
                               "<RIGHT><INT>3</INT></RIGHT></EXPR>"))]
    (check "eval subtract" (d/eval-grove expr []) 7))

  # --- R1: unify-hole / lookup-var ---
  (check "unify-hole extends" (d/unify-hole "?x" 1 []) [["?x" 1]])
  (check "unify-hole contradicts" (d/unify-hole "?x" 2 [["?x" 1]]) nil)

  # --- R2/R3: synthesize-bindings on the shipped grove ---
  (let [root (g/select-first (grove-of shipped-sgml) "EXPR")]
    (check "synthesize finds 1"
           (d/synthesize-bindings "?x" [1 2 3 4 5] [] root)
           {:env [["?x" 1]] :candidate 1 :result 20})
    (check "synthesize none without 1"
           (d/synthesize-bindings "?x" [2 3 4 5] [] root) nil)
    (check "synthesize custom target"
           (d/synthesize-bindings "?x" [1 2 3 4 5] [] root 24)
           {:env [["?x" 2]] :candidate 2 :result 24})
    # D2: evaluating the GROVE node itself never satisfies
    # the invariant (the .dsl's bug, fixed here).
    (check "grove node evaluates to nil"
           (d/eval-grove (grove-of shipped-sgml) [["?x" 1]]) nil)
    (check "synthesize on grove node fails"
           (d/synthesize-bindings "?x" [1 2 3 4 5] []
                                  (grove-of shipped-sgml))
           nil))

  # --- R2/R3: run-dsssl on the shipped input ---
  (let [res (d/run-dsssl shipped-sgml)]
    (check "run status" (res :status) "VERIFIED")
    (check "run candidate" ((res :synthesis) :candidate) 1)
    (check "run result" ((res :synthesis) :result) 20)
    (check "run holes" (res :holes-found) @["?x"])
    (check "run output grove" (res :output-grove-sgml) expected-output)
    (check "run summary" (res :transformation-summary)
           "Hole ?x resolved to 1. Grove evaluates to 20 (target: 20).")
    (check "run trace" (res :verification-trace)
           {:target-invariant 20 :candidates-tried [1 2 3 4 5]
            :smt-proof-status "SAT"})
    # D7: full 64-hex seal, deterministic, and equal to
    # SHA-256 of the seal input string.
    (check "seal length" (length (res :worm-seal)) 64)
    (check "seal value"
           (res :worm-seal)
           (crypto/sha256 (d/seal-input-string (res :output-grove-sgml)
                                               (res :synthesis))))
    (check "seal deterministic"
           (res :worm-seal) ((d/run-dsssl shipped-sgml) :worm-seal)))

  # --- FAILED synthesis keeps UNRESOLVED-HOLE ---
  (let [sgml (string "<GROVE><EXPR id=\"root\"><OP>*</OP>"
                     "<LEFT><EXPR id=\"inner\"><OP>+</OP>"
                     "<LEFT><HOLE var=\"?x\"></LEFT>"
                     "<RIGHT><INT>5</INT></RIGHT></EXPR></LEFT>"
                     "<RIGHT><INT>4</INT></RIGHT></EXPR></GROVE>")
        res (d/run-dsssl sgml)]
    (check "failed status" (res :status) "FAILED")
    (check "failed synthesis nil" (res :synthesis) nil)
    (check "failed summary" (res :transformation-summary)
           "No candidate satisfies invariant = 20.")
    (check "failed trace status"
           ((res :verification-trace) :smt-proof-status) "UNSAT")
    (check "failed keeps unresolved hole"
           (not (nil? (string/find "UNRESOLVED-HOLE" (res :output-grove-sgml))))
           true))

  # --- D10: multi-hole grove, only ?x is synthesized ---
  (let [sgml (string "<GROVE><EXPR id=\"r\"><OP>+</OP>"
                     "<LEFT><HOLE var=\"?x\"></LEFT>"
                     "<RIGHT><HOLE var=\"?y\"></RIGHT></EXPR></GROVE>")
        res (d/run-dsssl sgml)]
    (check "multi-hole found" (res :holes-found) @["?x" "?y"])
    (check "multi-hole failed" (res :status) "FAILED"))

  # --- run-dsssl throws on unparseable input (R1) ---
  (check-err "run unparseable" (fn [] (d/run-dsssl "not sgml"))
             "DSSSL: failed to parse SGML input grove")

  # --- serialize-grove bare element (no content, no close) ---
  (check "serialize bare"
         (d/serialize-grove (grove-of "<A></A>")) "<A>")
  (check "serialize nil" (d/serialize-grove nil) "")

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
