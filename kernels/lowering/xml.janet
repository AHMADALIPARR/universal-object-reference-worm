# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/xml.janet — a real recursive-descent XML
# parser in Janet.
#
# Replaces the Python ElementTree step of the old lowering
# pipeline (lower.py). No regex, no string splitting: the
# parser walks the input byte by byte and builds an element
# tree. It handles:
#   * elements with namespaced tags (rdf:Description, zm:foo)
#   * attributes, single- or double-quoted, namespaced
#     (rdf:about, rdf:resource, rdf:datatype, rdf:nodeID)
#   * text content with entity decoding (&lt; &gt; &amp;
#     &quot; &apos; &#NN; &#xHH;)
#   * self-closing elements (<rdf:type .../>)
#   * XML declarations (<?xml ...?>) and processing
#     instructions (skipped)
#   * comments (<!-- ... -->) (skipped)
#   * CDATA sections (<![CDATA[...]]>) as text
#   * nested elements to arbitrary depth
#
# Elements are tables:
#   @{:tag "rdf:Description"
#     :attrs @{"rdf:about" "urn:zeta-mirror:ontology:ZM-05"}
#     :children @[ ... elements ... ]
#     :text "literal text, entities decoded"}
# :children holds child ELEMENTS only; :text holds the
# concatenated character data of the element (whitespace
# preserved, entities decoded). A mismatched close tag,
# unterminated element, or junk after the root is an error
# (fail closed — the caller never gets a partial tree).
#
# parse-xml takes the document text and returns the root
# element. parse-file reads a path and parses it.

(defn- is-space [b]
  (or (= b 32) (= b 9) (= b 10) (= b 13)))

(defn- is-name-byte [b]
  (or (and (>= b 65) (<= b 90))    # A-Z
      (and (>= b 97) (<= b 122))   # a-z
      (and (>= b 48) (<= b 57))    # 0-9
      (= b 95) (= b 45) (= b 46) (= b 58) # _ - . :
      (>= b 128)))                 # UTF-8 continuation / non-ASCII

(defn- make-parser [src]
  @{:src src :pos 0 :len (length src)})

(defn- peek [p]
  (if (< (get p :pos) (get p :len))
    (get (get p :src) (get p :pos))
    nil))

(defn- take-byte [p]
  (let [b (peek p)]
    (put p :pos (+ (get p :pos) 1))
    b))

(defn- starts-with? [p s]
  # True if the input at the current position begins with s.
  (let [pos (get p :pos)
        src (get p :src)]
    (and (<= (+ pos (length s)) (get p :len))
         (= (string/slice src pos (+ pos (length s))) s))))

(defn- expect-str [p s what]
  (when (not (starts-with? p s))
    (error (string "XML parse error at offset " (get p :pos)
                   ": expected " what)))
  (put p :pos (+ (get p :pos) (length s))))

(defn- skip-space [p]
  (while (and (peek p) (is-space (peek p)))
    (take-byte p)))

(defn- push-utf8 [buf code]
  # Append one Unicode code point to a buffer as UTF-8.
  (cond (< code 0x80)
        (buffer/push-byte buf code)
        (< code 0x800)
        (do (buffer/push-byte buf (bor 0xC0 (brshift code 6)))
            (buffer/push-byte buf (bor 0x80 (band code 0x3F))))
        (< code 0x10000)
        (do (buffer/push-byte buf (bor 0xE0 (brshift code 12)))
            (buffer/push-byte buf (bor 0x80 (band (brshift code 6) 0x3F)))
            (buffer/push-byte buf (bor 0x80 (band code 0x3F))))
        (do (buffer/push-byte buf (bor 0xF0 (brshift code 18)))
            (buffer/push-byte buf (bor 0x80 (band (brshift code 12) 0x3F)))
            (buffer/push-byte buf (bor 0x80 (band (brshift code 6) 0x3F)))
            (buffer/push-byte buf (bor 0x80 (band code 0x3F))))))

(defn- read-entity [p buf]
  # The current byte is '&'. Read through ';' and push the
  # decoded character(s) onto buf.
  (take-byte p) # consume '&'
  (let [start (get p :pos)]
    (while (and (peek p) (not= (peek p) 59)) # ';'
      (take-byte p))
    (when (nil? (peek p))
      (error (string "XML parse error at offset " start
                     ": unterminated entity reference")))
    (take-byte p) # consume ';'
    (let [name (string/slice (get p :src) start (- (get p :pos) 1))]
      (cond (= name "lt") (buffer/push-byte buf 60)
            (= name "gt") (buffer/push-byte buf 62)
            (= name "amp") (buffer/push-byte buf 38)
            (= name "quot") (buffer/push-byte buf 34)
            (= name "apos") (buffer/push-byte buf 39)
            (and (>= (length name) 2) (= (get name 0) 35)) # '#...'
            (let [digits (string/slice name 1)
                  code (if (and (> (length digits) 0)
                                (or (= (get digits 0) 120) (= (get digits 0) 88))) # 'x'/'X'
                         (scan-number (string "0x" (string/slice digits 1)))
                         (scan-number digits))]
              (when (or (nil? code) (< code 0))
                (error (string "XML parse error: bad numeric entity &" name ";")))
              (push-utf8 buf (math/floor code)))
            (error (string "XML parse error: unknown entity &" name ";"))))))

(defn- read-name [p what]
  (let [start (get p :pos)]
    (while (and (peek p) (is-name-byte (peek p)))
      (take-byte p))
    (when (= (get p :pos) start)
      (error (string "XML parse error at offset " start
                     ": expected " what)))
    (string/slice (get p :src) start (get p :pos))))

(defn- skip-comment [p]
  # Current position is at "<!--".
  (expect-str p "<!--" "'<!--'")
  (while (not (starts-with? p "-->"))
    (when (nil? (peek p))
      (error "XML parse error: unterminated comment"))
    (take-byte p))
  (expect-str p "-->" "'-->'"))

(defn- skip-pi [p]
  # Current position is at "<?" (XML declaration or PI).
  (expect-str p "<?" "'<?'")
  (while (not (starts-with? p "?>"))
    (when (nil? (peek p))
      (error "XML parse error: unterminated processing instruction"))
    (take-byte p))
  (expect-str p "?>" "'?>'"))

(defn- skip-misc [p]
  # Whitespace, comments, and PIs between/around elements.
  (var again true)
  (while again
    (skip-space p)
    (cond (starts-with? p "<!--") (skip-comment p)
          (starts-with? p "<?") (skip-pi p)
          (set again false))))

(defn- read-attr-value [p]
  # The current byte is the opening quote.
  (let [q (take-byte p)
        buf (buffer/new 0)]
    (when (and (not= q 34) (not= q 39)) # '"' or '\''
      (error (string "XML parse error at offset " (- (get p :pos) 1)
                     ": attribute value must be quoted")))
    (while (and (peek p) (not= (peek p) q))
      (let [b (peek p)]
        (if (= b 38) # '&'
          (read-entity p buf)
          (buffer/push-byte buf (take-byte p)))))
    (when (nil? (peek p))
      (error "XML parse error: unterminated attribute value"))
    (take-byte p) # consume closing quote
    (string buf)))

(defn- parse-element [p]
  # The current byte is '<' and this is an element start.
  (expect-str p "<" "'<'")
  (let [tag (read-name p "element name")
        attrs @{}
        el @{:tag tag :attrs attrs :children @[] :text ""}]
    # Attributes, until '>' or '/>'.
    (var self-closed false)
    (var done false)
    (while (not done)
      (skip-space p)
      (let [b (peek p)]
        (cond (nil? b)
              (error (string "XML parse error: unterminated element <" tag))
              (= b 62) # '>'
              (do (take-byte p) (set done true))
              (and (= b 47) (= (get (get p :src) (+ (get p :pos) 1)) 62)) # '/>'
              (do (take-byte p) (take-byte p)
                  (set self-closed true)
                  (set done true))
              (do (let [aname (read-name p "attribute name")]
                    (skip-space p)
                    (when (not= (peek p) 61) # '='
                      (error (string "XML parse error at offset " (get p :pos)
                                     ": expected '=' after attribute " aname)))
                    (take-byte p)
                    (skip-space p)
                    (put attrs aname (read-attr-value p)))))))
    # Content: child elements, text, CDATA, comments, PIs.
    # Skipped entirely for self-closing elements.
    (when (not self-closed)
      (let [textbuf (buffer/new 0)]
        (var closed false)
        (while (not closed)
          (let [b (peek p)]
            (cond (nil? b)
                  (error (string "XML parse error: unterminated element <" tag))
                  (= b 60) # '<'
                  (cond (starts-with? p "</")
                        (do (expect-str p "</" "'</'")
                            (let [ctag (read-name p "closing tag name")]
                              (skip-space p)
                              (when (not= (peek p) 62) # '>'
                                (error (string "XML parse error at offset " (get p :pos)
                                               ": expected '>' in closing tag")))
                              (take-byte p)
                              (when (not= ctag tag)
                                (error (string "XML parse error: closing tag </" ctag
                                               "> does not match <" tag ">")))
                              (set closed true)))
                        (starts-with? p "<!--")
                        (skip-comment p)
                        (starts-with? p "<![CDATA[")
                        (do (expect-str p "<![CDATA[" "'<![CDATA['")
                            (while (not (starts-with? p "]]>"))
                              (when (nil? (peek p))
                                (error "XML parse error: unterminated CDATA section"))
                              (buffer/push-byte textbuf (take-byte p)))
                            (expect-str p "]]>" "']]>'"))
                        (starts-with? p "<?")
                        (skip-pi p)
                        (array/push (get el :children) (parse-element p)))
                  (= b 38) # '&'
                  (read-entity p textbuf)
                  (buffer/push-byte textbuf (take-byte p)))))
        (put el :text (string textbuf))))
    el))

(defn parse-xml [text]
  # Parse a whole XML document. Returns the root element.
  # Errors on any malformed input.
  (let [p (make-parser text)]
    (skip-misc p)
    (when (not= (peek p) 60) # '<'
      (error "XML parse error: document has no root element"))
    (let [root (parse-element p)]
      (skip-misc p)
      (when (peek p)
        (error (string "XML parse error at offset " (get p :pos)
                       ": junk after root element")))
      root)))

(defn parse-file [path]
  (parse-xml (slurp path)))

# --- queries over the element tree ---

(defn find-all [el tag]
  # All descendant elements (including el itself) with this
  # tag, in document order.
  (let [out @[]]
    (defn walk [e]
      (when (= (get e :tag) tag) (array/push out e))
      (each c (get e :children) (walk c)))
    (walk el)
    out))

(defn children-of [el tag]
  # Direct child elements with this tag.
  (filter (fn [c] (= (get c :tag) tag)) (get el :children)))

(defn child-text [el tag]
  # Text of the first direct child element with this tag,
  # trimmed; nil when absent.
  (let [cs (children-of el tag)]
    (when (not (empty? cs))
      (string/trim (get (first cs) :text)))))

(defn child-resource [el tag]
  # rdf:resource of the first direct child element with this
  # tag; nil when absent or not a resource.
  (let [cs (children-of el tag)]
    (when (not (empty? cs))
      (get (get (first cs) :attrs) "rdf:resource"))))

(defn child-elements [el tag]
  # All direct child elements with this tag.
  (children-of el tag))
