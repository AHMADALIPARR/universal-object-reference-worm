# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: compile-clojure resolves every Jump/JumpIf label to its recorded bytecode index (erroring on an unknown label), and link-for-k19 replaces each Push index with the actual constant value, so no label or index survives into the linked bytecode.

# kernels/transforms/clojure-emojiscript.janet — K120:
# Clojure -> EmojiScript compiler.
#
# Native Janet synthesis of the originals:
#   docs/js/clojure-to-emojiscript.mjs (421 lines)
#   bin/clojure-to-bytecode.mjs (421 lines)
# The two files carry the identical compiler (the bin copy
# adds a verbose constructor flag that the compiler never
# reads, plus a CLI main()); this module folds them into
# one compiler with the CLI as data (cli-run over injected
# read/write fns). See audit/kernels.md K120.
#
# Contracts:
#   (parse-clojure source) -> tuple of AST forms (throws).
#   AST nodes: {:type :list :elements [...]}
#     {:type :vector :elements [...]}
#     {:type :map :pairs [[k v] ...]}
#     {:type :quote :value form}
#     {:type :string :value s} {:type :keyword :value kw}
#     {:type :number :value n} {:type :symbol :value s}.
#   (compile-clojure source) -> {:success true :bytecode
#     [...] :constants [...] :symbol-table {...} :labels
#     {...} :emojiscript "..."} or {:success false :error
#     :phase "compile"}.
#   Bytecode is K19-shaped structs: {:op :Push :value idx}
#     (idx into the constants table), {:op :Add} etc.,
#     {:op :JumpIf :target i} {:op :Jump :target i},
#     {:op :Call :arity n}, {:op :Alloc :count n},
#     {:op :Load :index n}.
#   (link-for-k19 compiled) -> K19-executable structs
#     (PUSH values resolved through the constants table).
#   (link-for-soulvm compiled) -> K121 SoulVM structs.
#   (cli-run args read-file write-file) ->
#     {:exit-code :output [...]}.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. LABELS ARE RESOLVED. The original leaves the label
#      strings ("__label_0") in the bytecode and never
#      returns the labels map, so its `if` output cannot
#      execute anywhere. The Janet compiler resolves every
#      label to a bytecode index in a second pass (the
#      labels table IS returned), and the emojiscript
#      string shows the resolved indices.
#  D2. `/` CANNOT BE PARSED. The parser's symbol-dispatch
#      regex is /[a-zA-Z_*+?!<>=&|]/ — it has no '/'. So
#      "(/ 8 2)" throws "Unexpected character: / at line 1,
#      col 2" (verified by running the original under
#      node). The DIV branch in compile-list therefore
#      never fires through the parser; it is kept verbatim
#      and is only reachable from a hand-built AST.
#  D3. UNTERMINATED STRINGS ERROR INSTEAD OF HANGING. The
#      original's parseString loop never terminates on an
#      unterminated string (peek() stays undefined, which
#      is never '"', so it appends "undefined" forever).
#      The Janet parser fails closed with "Unterminated
#      string at line L".
#  D4. MAPS COMPILE TO NOTHING. compileForm has no map
#      branch — a map form emits no bytecode at all. Kept
#      as written.
#  D5. `def`/`fn`/`let`/`do`/`quote` ARE NOT SPECIAL.
#      They fall through to the generic CALL (LOAD the head
#      symbol, compile the args, CALL with the arity).
#      Only + - * / and or if are special (and / is
#      unreachable — D2). The audit's claim that def/fn/
#      let/do are special is wrong; the original's own
#      output proves it (see the test).
#  D6. A MISSING `if` ELSE THROWS. compileForm(elseForm ||
#      null) calls compileForm(null), which reads .type of
#      null. The Janet version raises the same Node 24
#      message: "Cannot read properties of null (reading
#      'type')".
#  D7. NUMBERS ARE DOUBLES VIA parseFloat. "-foo" parses as
#      the number NaN followed by the symbol foo (the '-'
#      dispatches to parseNumber, which collects just "-").
#      "1-2" parses as the two forms 1 and -2. "1.2.3"
#      parses as 1.2 (parseFloat takes the longest valid
#      prefix). All kept exactly.
#  D8. LINE/COL DRIFT. parseNumber/parseSymbol/parseKey-
#      word advance pos without updating col, and comments
#      do not advance col at all — so col is only accurate
#      up to the first multi-character token. The Janet
#      parser performs the same operations, so it drifts
#      the same way.
#  D9. CALL/LOAD HAVE NO EXECUTABLE MEANING. The compiled
#      CALL carries an arity, not a target address, and
#      LOAD carries a symbol-table index, not a memory
#      address — neither VM can execute them (K19 errors on
#      both; K121 traps). They are emitted faithfully and
#      the linkers pass them through unchanged.

# --- Part 1: Clojure parser ----------------------------------------------------------

(defn- char-in? [ch set-str]
  (not (nil? (string/find ch set-str))))

(defn- whitespace-char? [ch]
  # JS /\s/ over the ASCII inputs this parser sees.
  (char-in? ch " \t\n\v\f\r"))

(defn make-parser [source]
  @{:source source :pos 0 :line 1 :col 1})

(defn- peek [p]
  (let [source (p :source)
        pos (p :pos)]
    (if (>= pos (length source))
      nil
      (string/slice source pos (+ pos 1)))))

(defn- skip-whitespace-and-comments [p]
  (while (< (p :pos) (length (p :source)))
    (let [ch (peek p)]
      (cond
        (whitespace-char? ch)
        (do
          (when (= ch "\n")
            (put p :line (+ (p :line) 1))
            (put p :col 0))
          (put p :pos (+ (p :pos) 1))
          (put p :col (+ (p :col) 1)))

        (= ch ";")
        (while (and (< (p :pos) (length (p :source)))
                    (not= (peek p) "\n"))
          (put p :pos (+ (p :pos) 1)))

        (break)))))

(defn- consume [p expected]
  (let [got (peek p)]
    (when (not= got expected)
      (error (string "Expected '" expected "', got '"
                     (if (nil? got) "undefined" got)
                     "' at line " (p :line))))
    (put p :pos (+ (p :pos) 1))
    (put p :col (+ (p :col) 1))
    expected))

(defn- parse-number-value [num-str]
  # JS parseFloat over the -?[0-9.]* token: the longest
  # valid float prefix; "-" or "-." (no digits) is NaN.
  (let [n (length num-str)]
    (var i 0)
    (var digits 0)
    (when (and (< i n) (= (get num-str i) 45))
      (++ i))
    (while (and (< i n)
                (let [b (get num-str i)]
                  (and (>= b 48) (<= b 57))))
      (++ i)
      (++ digits))
    (when (and (< i n) (= (get num-str i) 46))
      (++ i)
      (while (and (< i n)
                  (let [b (get num-str i)]
                    (and (>= b 48) (<= b 57))))
        (++ i)
        (++ digits)))
    (if (= digits 0)
      (/ 0 0) # NaN
      (scan-number (string/slice num-str 0 i)))))

(defn- parse-number [p]
  (let [buf @""]
    (when (= (peek p) "-")
      (buffer/push-string buf (consume p "-")))
    (while (and (< (p :pos) (length (p :source)))
                (let [ch (peek p)]
                  (or (and (>= (get ch 0) 48) (<= (get ch 0) 57))
                      (= ch "."))))
      (buffer/push-string buf (peek p))
      (put p :pos (+ (p :pos) 1)))
    {:type :number :value (parse-number-value (string buf))}))

(defn- parse-symbol [p]
  (let [buf @""]
    (while (and (< (p :pos) (length (p :source)))
                (char-in? (peek p)
                          "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_*+?!<>=&|/-"))
      (buffer/push-string buf (peek p))
      (put p :pos (+ (p :pos) 1)))
    {:type :symbol :value (string buf)}))

(defn- parse-keyword [p]
  (consume p ":")
  (let [buf @""]
    (while (and (< (p :pos) (length (p :source)))
                (char-in? (peek p)
                          "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"))
      (buffer/push-string buf (peek p))
      (put p :pos (+ (p :pos) 1)))
    {:type :keyword :value (string buf)}))

(defn- parse-string [p]
  (consume p "\"")
  (let [buf @""]
    (while (not= (peek p) "\"")
      (when (>= (p :pos) (length (p :source)))
        # D3: the original loops forever here.
        (error (string "Unterminated string at line " (p :line))))
      (if (= (peek p) "\\")
        (do
          (put p :pos (+ (p :pos) 1))
          (when (>= (p :pos) (length (p :source)))
            (error (string "Unterminated string at line " (p :line))))
          (let [escaped (peek p)]
            (buffer/push-string
              buf
              (cond (= escaped "n") "\n"
                    (= escaped "t") "\t"
                    escaped))))
        (buffer/push-string buf (peek p)))
      (put p :pos (+ (p :pos) 1)))
    (consume p "\"")
    {:type :string :value (string buf)}))

(var parse-form nil)

(defn- parse-list [p]
  (consume p "(")
  (let [elements @[]]
    (skip-whitespace-and-comments p)
    (while (not= (peek p) ")")
      (array/push elements (parse-form p))
      (skip-whitespace-and-comments p))
    (consume p ")")
    {:type :list :elements (tuple ;elements)}))

(defn- parse-vector [p]
  (consume p "[")
  (let [elements @[]]
    (skip-whitespace-and-comments p)
    (while (not= (peek p) "]")
      (array/push elements (parse-form p))
      (skip-whitespace-and-comments p))
    (consume p "]")
    {:type :vector :elements (tuple ;elements)}))

(defn- parse-map [p]
  (consume p "{")
  (let [pairs @[]]
    (skip-whitespace-and-comments p)
    (while (not= (peek p) "}")
      (let [key (parse-form p)]
        (skip-whitespace-and-comments p)
        (let [value (parse-form p)]
          (array/push pairs [key value])))
      (skip-whitespace-and-comments p))
    (consume p "}")
    {:type :map :pairs (tuple ;pairs)}))

(defn- parse-quote [p]
  (consume p "'")
  {:type :quote :value (parse-form p)})

(set parse-form
  (fn [p]
    (skip-whitespace-and-comments p)
    (let [ch (peek p)]
      (cond
        (nil? ch)
        (error (string "Unexpected character: undefined at line "
                       (p :line) ", col " (p :col)))

        (= ch "(") (parse-list p)
        (= ch "[") (parse-vector p)
        (= ch "{") (parse-map p)
        (= ch "'") (parse-quote p)
        (= ch "\"") (parse-string p)
        (= ch ":") (parse-keyword p)
        (char-in? ch "0123456789-") (parse-number p)
        (char-in? ch "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_*+?!<>=&|")
        (parse-symbol p)

        (error (string "Unexpected character: " ch
                       " at line " (p :line) ", col " (p :col)))))))

(defn parse-clojure [source]
  # -> tuple of top-level forms (throws on error).
  (let [p (make-parser source)
        forms @[]]
    (while (< (p :pos) (length source))
      (skip-whitespace-and-comments p)
      (when (< (p :pos) (length source))
        (array/push forms (parse-form p))))
    (tuple ;forms)))

# --- Part 2: compiler ------------------------------------------------------------

(defn make-compiler []
  @{:bytecode @[]
    :constants @[]
    :symbol-table @{}
    :labels @{}
    :label-counter 0})

(defn- emit-push [c value]
  (array/push (c :constants) value)
  (array/push (c :bytecode)
              {:op :Push :value (- (length (c :constants)) 1)}))

(defn- gen-label [c]
  (let [lbl (string "__label_" (c :label-counter))]
    (put c :label-counter (+ (c :label-counter) 1))
    lbl))

(defn- handle-symbol [c sym]
  (when (nil? (get (c :symbol-table) sym))
    (put (c :symbol-table) sym (length (c :symbol-table))))
  (array/push (c :bytecode)
              {:op :Load :index (get (c :symbol-table) sym)}))

(defn- emit-op [c op]
  (array/push (c :bytecode) {:op op}))

(var compile-form nil)

(defn- emit-nary [c args op]
  (each arg args (compile-form c arg))
  (var i 1)
  (while (< i (length args))
    (emit-op c op)
    (++ i)))

(defn- compile-vector [c form]
  (each elem (form :elements) (compile-form c elem))
  (array/push (c :bytecode)
              {:op :Alloc :count (length (form :elements))}))

(defn- compile-list [c form]
  (let [elements (form :elements)]
    (if (empty? elements)
      (emit-push c nil)
      (let [head (first elements)
            args (slice elements 1)]
        (if (= (head :type) :symbol)
          (let [op (head :value)]
            (cond
              (= op "+") (emit-nary c args :Add)
              (= op "-") (emit-nary c args :Sub)
              (= op "*") (emit-nary c args :Mul)
              (= op "/") (emit-nary c args :Div) # D2: unreachable via the parser
              (= op "and") (emit-nary c args :And)
              (= op "or") (emit-nary c args :Or)
              (= op "if")
              (let [cond-form (get args 0)
                    then-form (get args 1)
                    else-form (get args 2)
                    jif-label (gen-label c)
                    end-label (gen-label c)]
                (compile-form c cond-form)
                (array/push (c :bytecode)
                            {:op :JumpIf :target jif-label})
                (compile-form c then-form)
                (array/push (c :bytecode)
                            {:op :Jump :target end-label})
                (put (c :labels) jif-label (length (c :bytecode)))
                # D6: a missing else compiles nil and throws.
                (compile-form c else-form)
                (put (c :labels) end-label (length (c :bytecode))))
              # Generic call (D5): LOAD the head, compile the
              # args, CALL with the arity (D9).
              (do
                (compile-form c head)
                (each arg args (compile-form c arg))
                (array/push (c :bytecode)
                            {:op :Call :arity (length args)}))))
          # Non-symbol head: compile the elements in order,
          # no CALL.
          (each elem elements (compile-form c elem)))))))

(set compile-form
  (fn [c form]
    # D6: reading :type of nil raises the Node 24 message.
    (when (nil? form)
      (error "Cannot read properties of null (reading 'type')"))
    (cond
      (= (form :type) :number) (emit-push c (form :value))
      (= (form :type) :string) (emit-push c (form :value))
      (= (form :type) :symbol) (handle-symbol c (form :value))
      (= (form :type) :list) (compile-list c form)
      (= (form :type) :vector) (compile-vector c form)
      (= (form :type) :keyword) (emit-push c (string ":" (form :value)))
      (= (form :type) :quote) (emit-push c (form :value))
      # D4: maps compile to nothing.
      (= (form :type) :map) nil
      nil)))

(defn- resolve-labels [c]
  # D1: replace every label string with its recorded
  # bytecode index.
  (let [resolved @[]]
    (each instr (c :bytecode)
      (if (and (or (= (instr :op) :JumpIf) (= (instr :op) :Jump))
               (string? (instr :target)))
        (let [target (get (c :labels) (instr :target))]
          (when (nil? target)
            (error (string "Unknown label: " (instr :target))))
          (array/push resolved
                      (struct ;(kvs instr) :target target)))
        (array/push resolved instr)))
    (put c :bytecode resolved)))

(defn- render-instruction [instr]
  # The original's flat join(' ') rendering, from the
  # structs (D1: labels already resolved to indices).
  (cond
    (= (instr :op) :Push) (string "🔢 " (instr :value))
    (= (instr :op) :Add) "➕"
    (= (instr :op) :Sub) "➖"
    (= (instr :op) :Mul) "✖️"
    (= (instr :op) :Div) "➗"
    (= (instr :op) :And) "🤝"
    (= (instr :op) :Or) "👐"
    (= (instr :op) :JumpIf) (string "❓ " (instr :target))
    (= (instr :op) :Jump) (string "➡️ " (instr :target))
    (= (instr :op) :Call) (string "⚡ " (instr :arity))
    (= (instr :op) :Alloc) (string "🏗️ " (instr :count))
    (= (instr :op) :Load) (string "📤 " (instr :index))
    (string (instr :op))))

(defn generate-emojiscript [bytecode]
  (string/join (map render-instruction bytecode) " "))

(defn compile-clojure [source]
  (let [c (make-compiler)]
    (try
      (do
        (each form (parse-clojure source) (compile-form c form))
        (resolve-labels c)
        {:success true
         :bytecode (tuple ;(c :bytecode))
         :constants (tuple ;(c :constants))
         :symbol-table (table/to-struct (c :symbol-table))
         :labels (table/to-struct (c :labels))
         :emojiscript (generate-emojiscript (c :bytecode))})
      ([e] {:success false :error (string e) :phase "compile"}))))

# --- Part 3: linkers --------------------------------------------------------------

(defn link-for-k19 [compiled]
  # Resolve PUSH-by-index to the actual constant value;
  # everything else is already K19-shaped (labels
  # resolved in compile-clojure).
  (tuple
    ;(map
       (fn [instr]
         (if (= (instr :op) :Push)
           {:op :Push :value (get (compiled :constants) (instr :value))}
           instr))
       (compiled :bytecode))))

(defn link-for-soulvm [compiled]
  # Translate K19-shaped structs to K121 SoulVM structs.
  # :Alloc's count becomes a pushed size (the elements
  # are not stored in memory — the original never stores
  # them either). :Call/:Load pass through unchanged
  # (D9: no executable meaning under either VM).
  (let [out @[]]
    (each instr (compiled :bytecode)
      (cond
        (= (instr :op) :Push)
        (array/push out {:op :push
                         :operand (get (compiled :constants)
                                       (instr :value))})
        (= (instr :op) :Add) (array/push out {:op :add})
        (= (instr :op) :Sub) (array/push out {:op :sub})
        (= (instr :op) :Mul) (array/push out {:op :mul})
        (= (instr :op) :Div) (array/push out {:op :div})
        (= (instr :op) :And) (array/push out {:op :and})
        (= (instr :op) :Or) (array/push out {:op :or})
        (= (instr :op) :Jump)
        (array/push out {:op :jump :operand (instr :target)})
        (= (instr :op) :JumpIf)
        (array/push out {:op :jif :operand (instr :target)})
        (= (instr :op) :Alloc)
        (do (array/push out {:op :push :operand (instr :count)})
            (array/push out {:op :alloc}))
        (array/push out instr)))
    (tuple ;out)))

# --- Part 4: CLI ---------------------------------------------------------------------

(def cli-version "Clojure → EmojiScript Bytecode Compiler v1.0.0")

(def cli-help
  (string/join
    [""
     "Clojure → EmojiScript Bytecode Compiler v1.0.0"
     ""
     "Usage:"
     "  clojure-to-bytecode [input.clj] [options]"
     ""
     "Options:"
     "  --output, -o FILE    Write bytecode to FILE (default: input.emojis)"
     "  --verbose, -v        Show detailed compilation info"
     "  --help, -h           Show this help message"
     "  --version            Show version"
     ""
     "Examples:"
     "  clojure-to-bytecode program.clj"
     "  clojure-to-bytecode program.clj -o output.emojis --verbose"
     "    "]
    "\n"))

(defn- json-escape [s]
  (let [buf @""]
    (each ch (string/bytes s)
      (cond
        (= ch 34) (buffer/push-string buf "\\\"")
        (= ch 92) (buffer/push-string buf "\\\\")
        (= ch 10) (buffer/push-string buf "\\n")
        (= ch 13) (buffer/push-string buf "\\r")
        (= ch 9) (buffer/push-string buf "\\t")
        (< ch 32) (buffer/push-string
                    buf (string/format "\\u%04x" ch))
        (buffer/push-byte buf ch)))
    (string buf)))

(defn json-render [v]
  # JSON.stringify-compatible rendering for the value
  # types that occur in constants/symbol tables.
  (cond
    (nil? v) "null"
    (boolean? v) (if v "true" "false")
    (number? v)
    (if (or (not= v v) (= v math/inf) (= v (- math/inf)))
      "null"
      (string v))
    (string? v) (string "\"" (json-escape v) "\"")
    (keyword? v) (string "\"" (json-escape (string v)) "\"")
    (or (tuple? v) (array? v))
    (string "[" (string/join (map json-render v) ",") "]")
    (or (struct? v) (table? v))
    (string "{"
            (string/join
              (map (fn [[k val]]
                     (string (json-render (string k)) ":" (json-render val)))
                   (sorted (pairs v)
                           (fn [[a _] [b _]] (< (string a) (string b)))))
              ",")
            "}")
    (string "\"" (json-escape (string v)) "\"")))

(defn- cli-output-file [args input-file]
  (let [default-file (if (string/has-suffix? ".clj" input-file)
                  (string (string/slice input-file 0
                                        (- (length input-file) 4))
                          ".emojis")
                  input-file)
        out-idx (let [o (index-of "--output" args)]
                  (if (nil? o)
                    (let [s (index-of "-o" args)]
                      (if (nil? s) 0 (+ s 1)))
                    (+ o 1)))]
    (if (and (> out-idx 0) (< out-idx (length args)))
      (get args out-idx)
      default-file)))

(defn cli-run [args read-file write-file]
  # The bin/clojure-to-bytecode.mjs main() over injected
  # I/O. Returns {:exit-code :output [printed lines]}.
  (if (or (empty? args)
          (not (nil? (index-of "--help" args)))
          (not (nil? (index-of "-h" args))))
    {:exit-code 0 :output [cli-help]}
    (if (not (nil? (index-of "--version" args)))
      {:exit-code 0 :output [cli-version]}
      (let [output @[]
            input-file (first args)
            verbose (or (not (nil? (index-of "--verbose" args)))
                        (not (nil? (index-of "-v" args))))
            output-file (cli-output-file args input-file)]
        (var exit-code 0)
        (try
          (do
            (when verbose
              (array/push output (string "[*] Reading: " input-file)))
            (let [source (read-file input-file)]
              (when verbose
                (array/push output
                            "[*] Compiling Clojure → EmojiScript..."))
              (let [result (compile-clojure source)]
                (if (not (result :success))
                  (do
                    (array/push output
                                (string "[✗] Compilation failed: "
                                        (result :error)))
                    (set exit-code 1))
                  (do
                    (when verbose
                      (array/push output
                                  (string "[*] Writing bytecode to: "
                                          output-file)))
                    (write-file output-file (result :emojiscript))
                    (array/push output
                                (string "✓ Compiled: " input-file
                                        " → " output-file))
                    (array/push output
                                (string "  Bytecode:   "
                                        (length (result :bytecode))
                                        " operations"))
                    (array/push output
                                (string "  Constants:  "
                                        (length (result :constants))))
                    (array/push output
                                (string "  Symbols:    "
                                        (length (result :symbol-table))))
                    (array/push output
                                (string "  Size:       "
                                        (length (result :emojiscript))
                                        " bytes"))
                    (when verbose
                      (array/push output
                                  (string "\nConstants: "
                                          (json-render
                                            (result :constants))))
                      (array/push output
                                  (string "Symbols: "
                                          (json-render
                                            (result :symbol-table))))))))))
          ([e]
            (array/push output (string "[✗] Error: " e))
            (set exit-code 1)))
        {:exit-code exit-code :output (tuple ;output)}))))
