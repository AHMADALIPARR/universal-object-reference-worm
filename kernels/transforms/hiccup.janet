# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: render escapes & < > " ' in that order with & first, so no user text can break out of an element or attribute, and void elements are emitted with no closing tag.

# kernels/transforms/hiccup.janet — K14 Hiccup HTML renderer
# + escaping.
#
# Original: src/doomsun/solarium/dashboard/html.cljs —
#   render, escape-html, raw (RawHTML) (audit K14).
#
# The original walks a hiccup form (nil / string / number
# / keyword / seq / vector / RawHTML) and returns an HTML
# string. Escaping replaces & < > " ' in that order.
# The first vector element must be a tag name (keyword or
# string); the second element may be an attrs map. Void
# tags have no close tag; boolean true attrs render bare;
# false/nil attrs are omitted; RawHTML is inserted
# unescaped. The original's 10 exact-output cljs.test
# assertions are ported verbatim in test-hiccup.janet.
#
# Hiccup values in Janet: tags are keywords or strings,
# elements are tuples/arrays, attrs are structs/tables,
# children are any renderable form, sequences are
# tuples/arrays produced by map (and friends), and
# raw HTML is {:raw-html "<...>"}.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. string/replace-all argument order. This Janet's
#      (string/replace-all patt subst str) takes the
#      pattern FIRST and the string LAST, and replaces
#      all occurrences (verified against the binary).
#      The replacement order is the original's: & first,
#      then < > " '.
#  D2. Attribute order is deterministic: attrs render
#      sorted by attribute name. The original iterates a
#      Clojure map (insertion order for small maps);
#      Janet struct/table iteration order is unspecified,
#      so sorting by name keeps the output stable. All
#      single-attribute cases — including every original
#      conformance test — render identically either way.
#  D3. Depth guard. The original recurses to tree depth
#      and can stack-overflow on deep trees (audit K14
#      point 6). render errors past max-render-depth
#      (1000). Shallow trees — including all conformance
#      tests — are unaffected.
#  D4. Tuples are hiccup vectors and arrays are sequences.
#      The original tells them apart with vector? vs seq?
#      (a vector is an element, a seq renders its children).
#      Janet uses tuples for both literal vectors and for
#      (map ...) results — except (map ...) returns an
#      ARRAY in Janet, so the split is preserved exactly:
#      a tuple is an element, an array is a sequence of
#      children. An empty tuple therefore errors like the
#      original's empty vector (name of nil), via D5.
#  D5. A tuple with a non-nameable first element errors
#      ("hiccup: tag must be a keyword or string"),
#      matching the original's throw on (name ...).
#      An empty tuple errors the same way.
#  D6. RawHTML is a plain struct {:raw-html html-str}
#      (the original's defrecord). A form is raw HTML
#      when it is a struct carrying a :raw-html key.
#  D7. A RawHTML form in the SECOND position of an
#      element is treated as the attrs map, because the
#      original's (map? (second form)) is true for its
#      RawHTML record too (records satisfy the map
#      interface). Put raw HTML third or later to render
#      it as a child.

(def void-elements
  {"area" true "base" true "br" true "col" true "embed" true
   "hr" true "img" true "input" true "link" true "meta" true
   "param" true "source" true "track" true "wbr" true})

(def max-render-depth 1000)

(defn escape-html
  "Escape & < > \" ' in that order (D1). Non-strings are
   coerced with (string s) first, as the original's
   (str s) does."
  [s]
  (->> (string s)
       (string/replace-all "&" "&amp;")
       (string/replace-all "<" "&lt;")
       (string/replace-all ">" "&gt;")
       (string/replace-all "\"" "&quot;")
       (string/replace-all "'" "&#39;")))

(defn raw-html
  "Insert raw HTML without escaping."
  [html-str]
  {:raw-html html-str})

(defn- render-attr-value [k v]
  (cond
    (true? v) (string " " (string k))
    (false? v) ""
    (nil? v) ""
    :else (string " " (string k) "=\"" (escape-html v) "\"")))

(defn- render-attrs [attrs]
  (if (nil? attrs)
    ""
    (let [ks (sorted (keys attrs) (fn [a b] (< (string a) (string b))))]
      (string ;(map (fn [k] (render-attr-value k (get attrs k))) ks)))))

(var render-depth nil)

(defn- render-children [children depth]
  (string ;(map (fn [child] (render-depth child depth)) children)))

(defn render
  "Render a hiccup form to an HTML string."
  [form]
  (render-depth form 0))

(set render-depth
     (fn [form depth]
       (when (> depth max-render-depth)
         (error "hiccup: max render depth exceeded"))
       (cond
         (nil? form) ""
         (and (struct? form) (not (nil? (get form :raw-html))))
         (get form :raw-html)
         (string? form) (escape-html form)
         (number? form) (string form)
         (keyword? form) (string form)
         (tuple? form)
         (if (and (> (length form) 0)
                  (or (keyword? (get form 0)) (string? (get form 0))))
           (let [tag (string (get form 0))
                 has-attrs? (or (struct? (get form 1)) (table? (get form 1)))
                 attrs (if has-attrs? (get form 1) nil)
                 children (if has-attrs? (tuple/slice form 2) (tuple/slice form 1))]
             (if (get void-elements tag)
               (string "<" tag (render-attrs attrs) ">")
               (string "<" tag (render-attrs attrs) ">"
                       (render-children children (+ depth 1))
                       "</" tag ">")))
           (error "hiccup: tag must be a keyword or string"))
         (array? form)
         (render-children form (+ depth 1))
         :else (escape-html (string form)))))
