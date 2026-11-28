# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Test for K120 clojure-emojiscript: the Clojure ->
# EmojiScript compiler (parser + compiler + linkers +
# CLI). End-to-end sections execute compiled forms under
# K19 (arithmetic) and K121 (if / vectors).

(import ./clojure-emojiscript :as k120)
(import ../symbolic/emojiscript-vm :as k19)
(import ../symbolic/soulvm-evaluator :as k121)

(var passed 0)
(var failed 0)

(defn safe-show [v]
  (try (string/format "%j" v)
    ([_] (string v))))

(defn check [name got want]
  (if (deep= got want)
    (++ passed)
    (do (++ failed)
        (print "FAIL " name " got: " (safe-show got)
               " want: " (safe-show want)))))

(defn check-err [name f want-substr]
  (let [res (try (do (f) nil) ([e] (string e)))]
    (if (and (string? res)
             (not (nil? (string/find want-substr res))))
      (++ passed)
      (do (++ failed)
          (print "FAIL " name " got: " (string/format "%j" res)
                 " want error containing: " want-substr)))))

(defn check-true [name v]
  (if v
    (++ passed)
    (do (++ failed) (print "FAIL " name " got false/nil"))))

(defn is-nan [v] (not= v v))

(defn to-int [v]
  (if (= (type v) :core/s64) (scan-number (string v)) v))

# --- Part 1: parser ---------------------------------------------------------------

(check "parse-add"
  (k120/parse-clojure "(+ 1 2)")
  [{:type :list
    :elements [{:type :symbol :value "+"}
               {:type :number :value 1}
               {:type :number :value 2}]}])
(check "parse-number" (k120/parse-clojure "42")
  [{:type :number :value 42}])
(check "parse-negative" (k120/parse-clojure "-5")
  [{:type :number :value -5}])
(check "parse-float" (k120/parse-clojure "1.5")
  [{:type :number :value 1.5}])
(check "parse-float-prefix" (k120/parse-clojure "1.2.3")
  [{:type :number :value 1.2}])
(check-true "parse-lone-dash-is-nan"
  (is-nan (((k120/parse-clojure "-") 0) :value)))
(let [forms (k120/parse-clojure "-foo")]
  (check-true "parse-minus-foo-first-is-nan"
    (is-nan ((first forms) :value)))
  (check "parse-minus-foo-second" (get forms 1)
    {:type :symbol :value "foo"}))
(check "parse-one-minus-two" (k120/parse-clojure "1-2")
  [{:type :number :value 1} {:type :number :value -2}])
(check "parse-string-escape-n" (k120/parse-clojure "\"a\\nb\"")
  [{:type :string :value "a\nb"}])
(check "parse-string-escape-t" (k120/parse-clojure "\"a\\tb\"")
  [{:type :string :value "a\tb"}])
(check "parse-string-escape-backslash" (k120/parse-clojure "\"a\\\\b\"")
  [{:type :string :value "a\\b"}])
(check "parse-keyword" (k120/parse-clojure ":kw")
  [{:type :keyword :value "kw"}])
(check "parse-bare-colon" (k120/parse-clojure ":")
  [{:type :keyword :value ""}])
(check "parse-quote" (k120/parse-clojure "'x")
  [{:type :quote :value {:type :symbol :value "x"}}])
(check "parse-vector" (k120/parse-clojure "[1 2]")
  [{:type :vector
    :elements [{:type :number :value 1} {:type :number :value 2}]}])
(check "parse-map" (k120/parse-clojure "{:a 1 :b 2}")
  [{:type :map
    :pairs [[{:type :keyword :value "a"} {:type :number :value 1}]
            [{:type :keyword :value "b"} {:type :number :value 2}]]}])
(check "parse-comment" (k120/parse-clojure "; comment\n(+ 1 2)")
  [{:type :list
    :elements [{:type :symbol :value "+"}
               {:type :number :value 1}
               {:type :number :value 2}]}])
(check "parse-slash-symbol" (k120/parse-clojure "a/b")
  [{:type :symbol :value "a/b"}])
(check-err "parse-eof-in-list"
  (fn [] (k120/parse-clojure "(+ 1 2"))
  "Unexpected character: undefined at line 1, col 4")
(check-err "parse-unexpected-close"
  (fn [] (k120/parse-clojure ")"))
  "Unexpected character: ) at line 1, col 1")
(check-err "parse-slash-errors"
  (fn [] (k120/parse-clojure "/"))
  "Unexpected character: / at line 1, col 1")
(check-err "parse-unterminated-string"
  (fn [] (k120/parse-clojure "\"abc"))
  "Unterminated string at line 1")
(check-err "parse-trailing-close"
  (fn [] (k120/parse-clojure "(+ 1 2))"))
  "Unexpected character: ) at line 1, col 5")

# --- Part 2: compiler --------------------------------------------------------------

(check "compile-add" (k120/compile-clojure "(+ 1 2)")
  {:success true
   :bytecode [{:op :Push :value 0} {:op :Push :value 1} {:op :Add}]
   :constants [1 2]
   :symbol-table {}
   :labels {}
   :emojiscript "🔢 0 🔢 1 ➕"})
(check "compile-add-nary"
  ((k120/compile-clojure "(+ 1 2 3 4)") :bytecode)
  [{:op :Push :value 0} {:op :Push :value 1} {:op :Push :value 2}
   {:op :Push :value 3} {:op :Add} {:op :Add} {:op :Add}])
(check "compile-mul"
  ((k120/compile-clojure "(* 2 3)") :bytecode)
  [{:op :Push :value 0} {:op :Push :value 1} {:op :Mul}])
(check "compile-and"
  ((k120/compile-clojure "(and 12 10)") :bytecode)
  [{:op :Push :value 0} {:op :Push :value 1} {:op :And}])
(check "compile-or"
  ((k120/compile-clojure "(or 12 10)") :bytecode)
  [{:op :Push :value 0} {:op :Push :value 1} {:op :Or}])
(let [r (k120/compile-clojure "(- 10 3)")]
  # D2/D7: '-' dispatches to parseNumber, so the head is
  # the number NaN — three PUSHes, no SUB.
  (check "compile-minus-no-sub" (r :bytecode)
    [{:op :Push :value 0} {:op :Push :value 1} {:op :Push :value 2}])
  (check-true "compile-minus-nan-constant"
    (is-nan ((r :constants) 0)))
  (check "compile-minus-rest"
    [(get (r :constants) 1) (get (r :constants) 2)] [10 3]))
(check "compile-div-unreachable"
  (k120/compile-clojure "(/ 8 2)")
  {:success false
   :error "Unexpected character: / at line 1, col 2"
   :phase "compile"})
(let [c (k120/make-compiler)]
  # The DIV and SUB branches exist but are only reachable
  # from a hand-built AST (D2).
  (k120/compile-form
    c {:type :list
       :elements [{:type :symbol :value "/"}
                  {:type :number :value 8}
                  {:type :number :value 2}]})
  (check "compile-div-branch" (tuple ;(c :bytecode))
    [{:op :Push :value 0} {:op :Push :value 1} {:op :Div}])
  (k120/compile-form
    c {:type :list
       :elements [{:type :symbol :value "-"}
                  {:type :number :value 10}
                  {:type :number :value 3}]})
  (check "compile-sub-branch"
    (tuple ;(array/slice (c :bytecode) 3))
    [{:op :Push :value 2} {:op :Push :value 3} {:op :Sub}]))
(check "compile-if" (k120/compile-clojure "(if 5 1 2)")
  {:success true
   :bytecode [{:op :Push :value 0} {:op :JumpIf :target 4}
              {:op :Push :value 1} {:op :Jump :target 5}
              {:op :Push :value 2}]
   :constants [5 1 2]
   :symbol-table {}
   :labels {"__label_0" 4 "__label_1" 5}
   :emojiscript "🔢 0 ❓ 4 🔢 1 ➡️ 5 🔢 2"})
(check "compile-if-symbol-cond" (k120/compile-clojure "(if true 1 2)")
  {:success true
   :bytecode [{:op :Load :index 0} {:op :JumpIf :target 4}
              {:op :Push :value 0} {:op :Jump :target 5}
              {:op :Push :value 1}]
   :constants [1 2]
   :symbol-table {"true" 0}
   :labels {"__label_0" 4 "__label_1" 5}
   :emojiscript "📤 0 ❓ 4 🔢 0 ➡️ 5 🔢 1"})
(check "compile-if-missing-else"
  (k120/compile-clojure "(if 0 1)")
  {:success false
   :error "Cannot read properties of null (reading 'type')"
   :phase "compile"})
(check "compile-map-empty" (k120/compile-clojure "{:a 1}")
  {:success true :bytecode [] :constants [] :symbol-table {}
   :labels {} :emojiscript ""})
(check "compile-vector" (k120/compile-clojure "[1 2]")
  {:success true
   :bytecode [{:op :Push :value 0} {:op :Push :value 1}
              {:op :Alloc :count 2}]
   :constants [1 2]
   :symbol-table {}
   :labels {}
   :emojiscript "🔢 0 🔢 1 🏗️ 2"})
(check "compile-keyword" (k120/compile-clojure ":kw")
  {:success true
   :bytecode [{:op :Push :value 0}]
   :constants [":kw"]
   :symbol-table {}
   :labels {}
   :emojiscript "🔢 0"})
(check "compile-quote-reader" (k120/compile-clojure "'x")
  {:success true
   :bytecode [{:op :Push :value 0}]
   :constants [{:type :symbol :value "x"}]
   :symbol-table {}
   :labels {}
   :emojiscript "🔢 0"})
(check "compile-empty-list" (k120/compile-clojure "()")
  {:success true
   :bytecode [{:op :Push :value 0}]
   :constants [nil]
   :symbol-table {}
   :labels {}
   :emojiscript "🔢 0"})
(check "compile-def-generic-call" (k120/compile-clojure "(def x 1)")
  {:success true
   :bytecode [{:op :Load :index 0} {:op :Load :index 1}
              {:op :Push :value 0} {:op :Call :arity 2}]
   :constants [1]
   :symbol-table {"def" 0 "x" 1}
   :labels {}
   :emojiscript "📤 0 📤 1 🔢 0 ⚡ 2"})
(check "compile-quote-generic-call" (k120/compile-clojure "(quote x)")
  {:success true
   :bytecode [{:op :Load :index 0} {:op :Load :index 1}
              {:op :Call :arity 1}]
   :constants []
   :symbol-table {"quote" 0 "x" 1}
   :labels {}
   :emojiscript "📤 0 📤 1 ⚡ 1"})
(check "compile-nonsymbol-head" (k120/compile-clojure "((+ 1 2) 3)")
  {:success true
   :bytecode [{:op :Push :value 0} {:op :Push :value 1} {:op :Add}
              {:op :Push :value 2}]
   :constants [1 2 3]
   :symbol-table {}
   :labels {}
   :emojiscript "🔢 0 🔢 1 ➕ 🔢 2"})
(check "compile-symbol-reuse" (k120/compile-clojure "x x y")
  {:success true
   :bytecode [{:op :Load :index 0} {:op :Load :index 0}
              {:op :Load :index 1}]
   :constants []
   :symbol-table {"x" 0 "y" 1}
   :labels {}
   :emojiscript "📤 0 📤 0 📤 1"})
(check "compile-two-forms"
  ((k120/compile-clojure "(if 5 1 2) (+ 1 2)") :bytecode)
  [{:op :Push :value 0} {:op :JumpIf :target 4}
   {:op :Push :value 1} {:op :Jump :target 5}
   {:op :Push :value 2} {:op :Push :value 3}
   {:op :Push :value 4} {:op :Add}])

# --- Part 3: end-to-end via K19 and K121 --------------------------------------------

(defn k19-run [src]
  (k19/execute-emojiscript
    (k120/link-for-k19 (k120/compile-clojure src))))

(defn k121-run [src]
  (let [vm (k121/make-soulvm)]
    (k121/soulvm-execute
      vm (k120/link-for-soulvm (k120/compile-clojure src)))))

(check "e2e-k19-add" ((k19-run "(+ 1 2)") :result) 3)
(check "e2e-k19-add-nary" ((k19-run "(+ 1 2 3 4)") :result) 10)
(check "e2e-k19-mul" ((k19-run "(* 3 4)") :result) 12)
(check "e2e-k19-and" (to-int ((k19-run "(and 12 10)") :result)) 8)
(check "e2e-k19-or" (to-int ((k19-run "(or 12 10)") :result)) 14)
(check "e2e-k121-if-true" ((k121-run "(if 5 1 2)") :stack) [1])
(check "e2e-k121-if-false" ((k121-run "(if 0 1 2)") :stack) [2])
(check "e2e-k19-if-wrong"
  # K19's JumpIf jumps for every plain-int condition, so
  # (if 5 1 2) takes the else branch there — the wrong
  # answer, demonstrated, not hidden.
  ((k19-run "(if 5 1 2)") :result) 2)
(let [vm (k121/make-soulvm)
      res (k121/soulvm-execute
             vm (k120/link-for-soulvm (k120/compile-clojure "[1 2]")))]
  (check "e2e-k121-vector-stack" (res :stack) [1 2 0])
  (check "e2e-k121-vector-heap" (vm :heap-ptr) 2))
(check "e2e-k19-load-errors"
  ((k19-run "x") :error) "Memory load not yet supported")
(check "e2e-k19-call-errors"
  ((k19-run "(def x 1)") :error) "Memory load not yet supported")

# --- Part 4: CLI ----------------------------------------------------------------------

(defn capture-io [files]
  # files: {path -> contents}. Returns [read write written].
  (let [written @{}]
    [(fn [path]
       (let [content (get files path)]
         (if (nil? content)
           (error (string "file not found: " path))
           content)))
     (fn [path content] (put written path content))
     written]))

(check "cli-no-args" (k120/cli-run [] nil nil)
  {:exit-code 0 :output [k120/cli-help]})
(check "cli-help" (k120/cli-run ["--help"] nil nil)
  {:exit-code 0 :output [k120/cli-help]})
(check "cli-version" (k120/cli-run ["--version"] nil nil)
  {:exit-code 0 :output [k120/cli-version]})
(check-true "cli-help-text"
  (and (not (nil? (string/find "Usage:" k120/cli-help)))
       (not (nil? (string/find "v1.0.0" k120/cli-help)))))
(check "cli-version-string" k120/cli-version
  "Clojure → EmojiScript Bytecode Compiler v1.0.0")
(let [[read write written]
      (capture-io @{"prog.clj" "(+ 1 2)"})
      r (k120/cli-run ["prog.clj"] read write)]
  (check "cli-basic-exit" (r :exit-code) 0)
  (check "cli-basic-wrote" (get written "prog.emojis") "🔢 0 🔢 1 ➕")
  (check "cli-basic-output" (r :output)
    ["✓ Compiled: prog.clj → prog.emojis"
     "  Bytecode:   3 operations"
     "  Constants:  2"
     "  Symbols:    0"
     "  Size:       17 bytes"]))
(let [[read write written]
      (capture-io @{"prog.clj" "(+ 1 2)"})
      r (k120/cli-run ["prog.clj" "--output" "out.txt"] read write)]
  (check "cli-output-flag-exit" (r :exit-code) 0)
  (check "cli-output-flag-wrote" (get written "out.txt") "🔢 0 🔢 1 ➕")
  (check "cli-output-flag-line" (first (r :output))
    "✓ Compiled: prog.clj → out.txt"))
(let [[read write written]
      (capture-io @{"prog.clj" "(+ 1 2)"})
      r (k120/cli-run ["prog.clj" "-o" "out2.txt"] read write)]
  (check "cli-output-short-wrote" (get written "out2.txt") "🔢 0 🔢 1 ➕"))
(let [[read write written]
      (capture-io @{"prog.txt" "(+ 1 2)"})
      r (k120/cli-run ["prog.txt"] read write)]
  # No trailing .clj: the output name is unchanged.
  (check "cli-no-clj-suffix-wrote" (get written "prog.txt")
    "🔢 0 🔢 1 ➕"))
(let [[read write written]
      (capture-io @{"prog.clj" "(+ 1 2)"})
      r (k120/cli-run ["prog.clj" "--verbose"] read write)]
  (check "cli-verbose-exit" (r :exit-code) 0)
  (check "cli-verbose-output" (r :output)
    ["[*] Reading: prog.clj"
     "[*] Compiling Clojure → EmojiScript..."
     "[*] Writing bytecode to: prog.emojis"
     "✓ Compiled: prog.clj → prog.emojis"
     "  Bytecode:   3 operations"
     "  Constants:  2"
     "  Symbols:    0"
     "  Size:       17 bytes"
     "\nConstants: [1,2]"
     "Symbols: {}"]))
(let [[read write written]
      (capture-io @{})
      r (k120/cli-run ["missing.clj"] read write)]
  (check "cli-missing-file-exit" (r :exit-code) 1)
  (check "cli-missing-file-output" (r :output)
    ["[✗] Error: file not found: missing.clj"]))
(let [[read write written]
      (capture-io @{"bad.clj" "(/ 8 2)"})
      r (k120/cli-run ["bad.clj"] read write)]
  (check "cli-compile-fail-exit" (r :exit-code) 1)
  (check "cli-compile-fail-output" (r :output)
    ["[✗] Compilation failed: Unexpected character: / at line 1, col 2"]))

# --- Part 5: JSON rendering ------------------------------------------------------------

(check "json-array" (k120/json-render [1 2]) "[1,2]")
(check "json-struct" (k120/json-render {:a 1}) "{\"a\":1}")
(check "json-nan" (k120/json-render (/ 0 0)) "null")
(check "json-string-escape" (k120/json-render "a\nb") "\"a\\nb\"")
(check "json-nil" (k120/json-render nil) "null")

(print "CHECKS " passed "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
