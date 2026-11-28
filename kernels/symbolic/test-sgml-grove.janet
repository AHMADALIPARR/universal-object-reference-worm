# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-sgml-grove.janet — reference
# equivalence tests for K103 (sgml-grove.janet).
#
# References:
#  R1 — dsssl-synthesis/dsssl-kernel.mjs parseGrove:
#       GroveNode tree, comment/PI/DOCTYPE stripping,
#       uppercased tags, HOLE is EMPTY, text concatenated
#       into data, null on missing < or >.
#  R2 — dsssl-synthesis/dsssl-synthesis-fixed.mjs
#       parseSGML + astToSExpr + sExprToSGML: verbatim
#       tags, verbatim attr keys, '"' stripped, S-expr
#       (TAG :attr val child...) layout, SGML renderer.
#  R3 — dsssl-synthesis/dsssl-synthesis.mjs SGMLGrove:
#       tokenize/parseTokens/sExprToSGML, same S-expr
#       layout; <CONFIG pass="1"/> self-closing input.
#  R4 — dsssl-synthesis/dsssl-input.sgml (the shipped
#       input grove, read from disk).
#  R5 — audit/kernels.md K103 points 1, 3, 9, 13.
#
# Run: janet test-sgml-grove.janet
#      (from kernels/symbolic/).

(import ./sgml-grove :as g)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- R4: the shipped input grove ---
  (let [sgml (slurp "../../dsssl-synthesis/dsssl-input.sgml")
        res (g/parse-grove sgml)]
    (check "shipped parses" (res :ok) true)
    (let [grove (res :tree)]
      (check "shipped root gi" (grove :gi) "GROVE")
      (check "shipped root children" (length (grove :children)) 1)
      (let [expr (get (grove :children) 0)]
        (check "shipped expr gi" (expr :gi) "EXPR")
        (check "shipped expr id attr" (g/grove-attr expr "id") "root")
        (check "shipped op data" ((g/select-first expr "OP") :data) "*")
        (check "shipped left gi" ((g/select-first expr "LEFT") :gi) "LEFT")
        (check "shipped right int" ((g/select-first (g/select-first expr "RIGHT") "INT") :data) "4")
        (let [inner (g/select-first (g/select-first expr "LEFT") "EXPR")]
          (check "shipped inner op" ((g/select-first inner "OP") :data) "+")
          (let [hole (g/select-first (g/select-first inner "LEFT") "HOLE")]
            (check "shipped hole gi" (hole :gi) "HOLE")
            (check "shipped hole var" (g/grove-attr hole "var") "?x")
            (check "shipped hole is EMPTY" (length (hole :children)) 0))))))

  # --- R2: the fixed variant's input, tree + S-expr ---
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
        res (g/parse-grove sgml)]
    (check "fixed parses" (res :ok) true)
    (check "fixed sexpr"
           (g/grove->sexpr (res :tree))
           ["SYNTHESIS-GROVE" ":engine" "DSSSL-SCHEME" ":verbose" "TRUE"
            ["REFINEMENT-TREE"
             ["NODE" ":pass" "1" ":status" "CANDIDATE_1" ["VERDICT" "UNSAT"]]
             ["NODE" ":pass" "2" ":status" "CANDIDATE_2" ["VERDICT" "SAT"]]]])
    (check "select-all nodes"
           (length (g/select-all (get ((res :tree) :children) 0) "NODE")) 2)
    (check "select-first missing" (g/select-first (res :tree) "NOPE") nil))

  # --- R3: self-closing tag + text child (D4, D6) ---
  (let [sgml (string "<SYNTHESIS-GROVE verbose=\"TRUE\" engine=\"DSSSL-SCHEME\">\n"
                     "  <CONFIG pass=\"1\"/>\n"
                     "  <RELATIONAL-CORE>\n"
                     "    evalo _x _y _z\n"
                     "  </RELATIONAL-CORE>\n"
                     "</SYNTHESIS-GROVE>")
        res (g/parse-grove sgml)]
    (check "self-closing parses" (res :ok) true)
    (let [root (res :tree)
          config (g/select-first root "CONFIG")]
      (check "self-closing leaf" (length (config :children)) 0)
      (check "self-closing attr" (g/grove-attr config "pass") "1")
      (check "relational-core text"
             ((g/select-first root "RELATIONAL-CORE") :data) "evalo _x _y _z"))
    (check "self-closing sexpr"
           (g/grove->sexpr (res :tree))
           ["SYNTHESIS-GROVE" ":engine" "DSSSL-SCHEME" ":verbose" "TRUE"
            ["CONFIG" ":pass" "1"]
            ["RELATIONAL-CORE" "evalo _x _y _z"]]))

  # --- R1/R2: attribute handling (D5) + text concat (D6) ---
  (let [res (g/parse-grove "<E a=\"1\" b='2' c><X>hello <B>x</B> world</X></E>")]
    (check "attrs parse" (res :ok) true)
    (let [root (res :tree)]
      (check "attr double quotes stripped" (g/grove-attr root "a") "1")
      (check "attr single quotes kept" (g/grove-attr root "b") "'2'")
      (check "attr valueless skipped" (g/grove-attr root "c") nil)
      (check "text concatenated" ((g/select-first root "X") :data) "helloworld")))
  (check "lowercase tag uppercased"
         (((g/parse-grove "<expr id=\"root\"></expr>") :tree) :gi) "EXPR")

  # --- R2: sexpr->sgml exact output ---
  (check "sexpr->sgml nested"
         (g/sexpr->sgml ["GROVE" ":status" "OK" ["INT" "4"]])
         (string "<GROVE status=\"OK\">\n"
                 "  <INT>\n"
                 "4\n"
                 "  </INT>\n"
                 "</GROVE>"))
  (check "sexpr->sgml empty"
         (g/sexpr->sgml ["NODE" ":pass" "1"]) "<NODE pass=\"1\"/>")
  (check "sexpr->sgml string" (g/sexpr->sgml "plain") "plain")
  # Round trip: sexpr -> sgml -> parse -> sexpr.
  (let [sexpr ["SYNTHESIS-GROVE" ":verbose" "TRUE"
               ["NODE" ":pass" "1" ":status" "CANDIDATE_1" ["VERDICT" "UNSAT"]]]
        back (g/parse-grove (g/sexpr->sgml sexpr))]
    (check "round trip parses" (back :ok) true)
    (check "round trip sexpr" (g/grove->sexpr (back :tree)) sexpr))

  # --- R5: error signalling (D1/D2/D3/D9) ---
  (check "empty input" (g/parse-grove "") {:ok false :error :empty-input})
  (check "no open bracket" (g/parse-grove "hello")
         {:ok false :error :missing-open})
  (check "missing close bracket" (g/parse-grove "<GROVE")
         {:ok false :error :missing-close})
  (check "mismatched close" (g/parse-grove "<A></B>")
         {:ok false :error :mismatched-close})
  (check "unclosed element" (g/parse-grove "<A><B></B>")
         {:ok false :error :unclosed-element})
  (check "unexpected close" (g/parse-grove "</A>")
         {:ok false :error :unexpected-close})
  (check "input too large" (g/parse-grove "<A></A>" 3)
         {:ok false :error :input-too-large})

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
