# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The grove/sexpr conversion is a round-trip: grove->sexpr(parse-grove(sexpr->sgml(s))) = s for every well-formed s-expression, and a mismatched or unclosed tag errors instead of returning a partial tree.

# kernels/symbolic/sgml-grove.janet — K103: SGML grove parser
# (SGML -> tree / S-expr).
#
# Native Janet synthesis of the originals:
#   dsssl-synthesis/dsssl-kernel.mjs
#     parseGrove (GroveNode{gi,data,children,attrs})
#   dsssl-synthesis/dsssl-synthesis-fixed.mjs
#     parseSGML + astToSExpr + sExprToSGML
#   dsssl-synthesis/dsssl-synthesis.mjs
#     SGMLGrove.tokenize / parseTokens / sExprToSGML
# See audit/kernels.md K103.
#
# The three originals are independent copies with divergent
# behaviour (comment stripping, case handling, text handling,
# error signalling). This module is ONE recursive-descent
# parser replacing all three (audit K103 point 13); the
# S-expr form is derived from the same tree by grove->sexpr,
# not by a second parser.
#
# Model: a node is a table {:gi :data :children :attrs}
# where :gi is the uppercased tag name (kernel behaviour),
# :data is the concatenated trimmed text (kernel behaviour),
# :children is an array of child nodes, and :attrs is a
# table of verbatim attribute names -> values (fixed-variant
# behaviour: only double quotes are stripped).
#
# parse-grove returns {:ok true :tree node} or
# {:ok false :error <keyword>}; it never throws for
# malformed input and never returns a silently truncated
# partial tree.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. Closing-tag names ARE validated against the opening
#      tag (case-insensitively); a mismatch returns
#      {:ok false :error :mismatched-close}. None of the
#      three originals checks closing-tag names.
#  D2. Missing ">" returns {:ok false :error
#      :missing-close} instead of the originals' behaviour:
#      the kernel returns null (safe), the fixed variant
#      resets pos to 0 and can recurse unboundedly (audit
#      K103 point 9 — a non-termination risk, NOT
#      reproduced).
#  D3. Unterminated input (EOF inside an element) returns
#      {:ok false :error :unclosed-element} instead of the
#      kernel's silent partial tree and parseTokens'
#      silent partial tree.
#  D4. Self-closing tags (<CONFIG pass="1"/>) are handled:
#      the tag is a leaf node with no children. All three
#      originals mishandle them (the trailing "/" lands in
#      the last attribute value and the following siblings
#      nest inside the element).
#  D5. Attribute handling follows the FIXED variant
#      (audit K103 point 13): keys verbatim (not
#      uppercased as in the kernel), only '"' stripped
#      (not "'" as in the kernel). Callers that need a
#      case-insensitive lookup must try both cases, as
#      the kernel's own applyRule does (VAR/var, ID/id).
#  D6. Text handling follows the KERNEL: trimmed text is
#      concatenated into :data. The fixed variant pushes
#      text as child strings instead; that shape is NOT
#      kept (one tree shape only). grove->sexpr emits
#      non-empty :data as a string child, matching the
#      fixed variant's S-expr layout.
#  D7. Comment / PI / DOCTYPE / SGML-decl stripping
#      follows the KERNEL (applied in one left-to-right
#      scan here, same result as the kernel's four regex
#      passes on the shipped inputs).
#  D8. Attribute order in grove->sexpr / serialize output
#      is sorted by name (Janet table iteration order is
#      unspecified; the originals use JS insertion order).
#      Single-attribute cases render identically either way.
#  D9. Input size is capped at max-grove-input (default
#      1000000 chars); larger input returns {:ok false
#      :error :input-too-large}. The originals have no cap
#      (audit K103 point 7).
# D10. HOLE is EMPTY, as in the kernel: no children, no
#      closing tag consumed. This is what makes the
#      shipped dsssl-input.sgml parse (<hole var="?x">
#      is closed by </left>, not by </hole>).

(def max-grove-input 1000000)

(defn- ws-byte? [b]
  (or (= b 32) (= b 9) (= b 10) (= b 13)))

(defn- split-ws [s]
  # Split on runs of whitespace; empty input -> empty array.
  (let [out @[]
        len (length s)]
    (var i 0)
    (while (< i len)
      (while (and (< i len) (ws-byte? (get s i)))
        (++ i))
      (when (< i len)
        (var j i)
        (while (and (< j len) (not (ws-byte? (get s j))))
          (++ j))
        (array/push out (string/slice s i j))
        (set i j)))
    out))

(defn- starts-with-ci? [s pos prefix]
  # Case-insensitive prefix test at byte position pos.
  (let [n (length prefix)]
    (and (<= (+ pos n) (length s))
         (= (string/ascii-lower (string/slice s pos (+ pos n)))
            (string/ascii-lower prefix)))))

(defn strip-preamble [s]
  # Remove <!-- comments -->, <? PIs ?>, <!DOCTYPE ... ]>,
  # and <!SGML ... > declarations (D7). One left-to-right
  # scan; anything else is copied verbatim.
  (let [out @""
        len (length s)]
    (var i 0)
    (while (< i len)
      (cond
        (starts-with-ci? s i "<!--")
        (let [end (string/find "-->" s (+ i 4))]
          (set i (if end (+ end 3) len)))
        (starts-with-ci? s i "<?")
        (let [end (string/find ">" s (+ i 2))]
          (set i (if end (+ end 1) len)))
        (starts-with-ci? s i "<!DOCTYPE")
        (let [end (string/find "]>" s (+ i 9))]
          (set i (if end (+ end 2) len)))
        (starts-with-ci? s i "<!SGML")
        (let [end (string/find ">" s (+ i 6))]
          (set i (if end (+ end 1) len)))
        (do (buffer/push out (get s i))
            (++ i))))
    (string out)))

(defn- parse-attrs [parts]
  # parts[1..] are "k=v" words. Verbatim keys, '"' stripped
  # from values (D5). Valueless words are skipped, as in
  # both originals (kernel: `if (v)`).
  (let [attrs @{}]
    (each part (drop 1 parts)
      (let [eq (string/find "=" part)]
        (when (and eq (< (+ eq 1) (length part)))
          (let [k (string/slice part 0 eq)
                v (string/replace-all "\"" "" (string/slice part (+ eq 1)))]
            (put attrs k v)))))
    attrs))

(defn- skip-ws [st]
  (let [s (st :s)
        len (st :len)]
    (while (and (< (st :pos) len) (ws-byte? (get s (st :pos))))
      (put st :pos (+ (st :pos) 1)))))

(defn- parse-node [st]
  # Recursive-descent element parser. Errors with a keyword
  # (D1/D2/D3); the top-level parse-grove converts them to
  # the {:ok false :error} shape.
  (skip-ws st)
  (let [s (st :s)
        len (st :len)]
    (if (or (>= (st :pos) len) (not= (string/slice s (st :pos) (+ (st :pos) 1)) "<"))
      (error :missing-open))
    (if (= (string/slice s (+ (st :pos) 1) (+ (st :pos) 2)) "/")
      (error :unexpected-close))
    (put st :pos (+ (st :pos) 1))
    (let [tag-end (string/find ">" s (st :pos))]
      (if (nil? tag-end)
        (error :missing-close))
      (var tag-content (string/trim (string/slice s (st :pos) tag-end)))
      (put st :pos (+ tag-end 1))
      # Self-closing tag: trailing "/" (D4).
      (var self-closing false)
      (when (string/has-suffix? "/" tag-content)
        (set self-closing true)
        (set tag-content (string/trim (string/slice tag-content 0 (- (length tag-content) 1)))))
      (let [parts (split-ws tag-content)]
        (if (empty? parts)
          (error :missing-open))
        (let [gi (string/ascii-upper (get parts 0))
              attrs (parse-attrs parts)]
          (if (or self-closing (= gi "HOLE"))
            # EMPTY element (D10): no children, no closing
            # tag consumed.
            @{:gi gi :data "" :children @[] :attrs attrs}
            (let [children @[]
                  data @""]
              (var closed false)
              (while (and (< (st :pos) len) (not closed))
                (skip-ws st)
                (if (>= (st :pos) len)
                  (break))
                (if (= (string/slice s (st :pos) (+ (st :pos) 1)) "<")
                  (if (= (string/slice s (+ (st :pos) 1) (+ (st :pos) 2)) "/")
                    (let [close-end (string/find ">" s (st :pos))]
                      (if (nil? close-end)
                        (error :missing-close))
                      (let [close-name (string/ascii-upper
                                         (string/trim (string/slice s (+ (st :pos) 2) close-end)))]
                        (put st :pos (+ close-end 1))
                        (if (not= close-name gi)
                          (error :mismatched-close))
                        (set closed true)))
                    (let [child (parse-node st)]
                      (array/push children child)))
                  (let [next-tag (string/find "<" s (st :pos))
                        end (if (nil? next-tag) len next-tag)
                        txt (string/trim (string/slice s (st :pos) end))]
                    (when (not= txt "")
                      (buffer/push data txt))
                    (put st :pos end))))
              (if (not closed)
                (error :unclosed-element))
              @{:gi gi :data (string data) :children children :attrs attrs})))))))

(defn parse-grove [text &opt max-len]
  # Parse SGML text into a grove tree. Returns
  # {:ok true :tree node} or {:ok false :error <keyword>}.
  # Error keywords: :empty-input :input-too-large
  # :missing-open :unexpected-close :missing-close
  # :mismatched-close :unclosed-element.
  (default max-len max-grove-input)
  (if (> (length text) max-len)
    {:ok false :error :input-too-large}
    (let [stripped (string/trim (strip-preamble text))]
      (if (= stripped "")
        {:ok false :error :empty-input}
        (let [st @{:s stripped :pos 0 :len (length stripped)}
              [ok res] (protect (parse-node st))]
          (if ok
            {:ok true :tree res}
            {:ok false :error res}))))))

(defn grove-attr [node name]
  # Attribute lookup (nil when absent), mirroring
  # GroveNode.attr (kernel) which returns null.
  (get (node :attrs) name))

(defn select-first [node gi]
  # First child with the given (uppercased) gi, or nil.
  (var found nil)
  (each c (node :children)
    (when (and (nil? found) (= (c :gi) gi))
      (set found c)))
  found)

(defn select-all [node gi]
  (let [out @[]]
    (each c (node :children)
      (when (= (c :gi) gi)
        (array/push out c)))
    out))

(defn grove->sexpr [node]
  # Tree -> S-expr tuple (TAG :attr val ... data? child...).
  # Attributes sorted by name (D8); non-empty :data becomes
  # a string child after the attributes (D6).
  (let [out @[(node :gi)]]
    (each k (sorted (keys (node :attrs)))
      (array/push out (string ":" k))
      (array/push out (get (node :attrs) k)))
    (when (not= (node :data) "")
      (array/push out (node :data)))
    (each c (node :children)
      (array/push out (grove->sexpr c)))
    (tuple ;out)))

(defn sexpr->sgml [sexpr &opt indent]
  # S-expr -> SGML text, mirroring sExprToSGML in both
  # .mjs variants. A string renders as itself (no indent);
  # a non-array scalar stringifies. An element with no
  # children renders self-closing <TAG attrs/>; otherwise
  # children are joined with newlines at indent + 2.
  # A dangling ":key" with no following value is treated
  # as a child, not rendered as name="undefined" (a JS
  # artefact of the original, not reproduced).
  (default indent 0)
  (cond
    (string? sexpr) sexpr
    (not (or (tuple? sexpr) (array? sexpr))) (string sexpr)
    (do
      (let [tag (get sexpr 0)
            rest (drop 1 sexpr)
            attrs @[]
            children @[]
            n (length rest)]
        (var i 0)
        (while (< i n)
          (let [x (get rest i)]
            (if (and (string? x)
                     (string/has-prefix? ":" x)
                     (< (+ i 1) n))
              (do (array/push attrs
                              (string (string/slice x 1) "=\""
                                      (get rest (+ i 1)) "\""))
                  (set i (+ i 2)))
              (do (array/push children x)
                  (++ i)))))
        (let [attr-str (if (empty? attrs) "" (string " " (string/join attrs " ")))
              ind (string/repeat " " indent)]
          (if (empty? children)
            (string ind "<" tag attr-str "/>")
            (string ind "<" tag attr-str ">\n"
                    (string/join (map (fn [c] (sexpr->sgml c (+ indent 2))) children) "\n")
                    "\n" ind "</" tag ">")))))))
