# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/transforms/test-hiccup.janet — reference
# equivalence tests for K14 (Hiccup HTML renderer +
# escaping).
#
# References:
#  R1 — the original ClojureScript (dashboard/html.cljs:
#       render, escape-html, raw) and its 10 exact-output
#       cljs.test assertions in test/doomsun/solarium/
#       dashboard/html_test.cljs, ported verbatim below
#       (the first 10 checks); audit K14.
#  R2 — the escaping contract: & < > " ' replaced in
#       that order, so a literal "&lt;" becomes
#       "&amp;lt;".
#
# Run: janet test-hiccup.janet   (from kernels/transforms/).

(import ./hiccup :as h)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string? res) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- the 10 original conformance tests, verbatim (R1) ---
  (check "renders-simple-element" (h/render [:div "hello"]) "<div>hello</div>")
  (check "renders-attributes"
         (h/render [:div {:class "foo"} "bar"])
         "<div class=\"foo\">bar</div>")
  (check "renders-nested-elements"
         (h/render [:ul [:li "a"] [:li "b"]])
         "<ul><li>a</li><li>b</li></ul>")
  (check "escapes-html-content"
         (h/render [:p "<script>alert(1)</script>"])
         "<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>")
  (check "renders-void-br" (h/render [:br]) "<br>")
  (check "renders-void-img"
         (h/render [:img {:src "a.png"}])
         "<img src=\"a.png\">")
  (check "renders-void-input"
         (h/render [:input {:type "text"}])
         "<input type=\"text\">")
  (check "renders-boolean-attr-true"
         (h/render [:input {:disabled true}])
         "<input disabled>")
  (check "renders-boolean-attr-false"
         (h/render [:input {:disabled false}])
         "<input>")
  (check "renders-nil-as-empty" (h/render nil) "")
  (check "renders-numbers" (h/render [:span 42]) "<span>42</span>")
  (check "renders-sequences"
         (h/render [:div (map (fn [x] [:span x]) ["a" "b"])])
         "<div><span>a</span><span>b</span></div>")
  (check "renders-no-attrs"
         (h/render [:div [:p "hi"]])
         "<div><p>hi</p></div>")
  # --- escaping, direct (R2, D1) ---
  (check "escape-all-five"
         (h/escape-html "&<>\"'")
         "&amp;&lt;&gt;&quot;&#39;")
  (check "escape-amp-first"
         (h/escape-html "&lt;")
         "&amp;lt;")
  (check "escape-number-coerced" (h/escape-html 42) "42")
  # --- raw HTML (R1, D7) ---
  (check "raw-unescaped"
         (h/render [:div "x" (h/raw-html "<b>bold</b>")])
         "<div>x<b>bold</b></div>")
  (check "raw-top-level" (h/render (h/raw-html "<hr>")) "<hr>")
  # --- attrs: nil omitted, multi-attr sorted (D2) ---
  (check "attr-nil-omitted"
         (h/render [:input {:disabled nil :type "text"}])
         "<input type=\"text\">")
  (check "attrs-sorted"
         (h/render [:div {:id "b" :class "a"} "x"])
         "<div class=\"a\" id=\"b\">x</div>")
  (check "attr-value-escaped"
         (h/render [:div {:title "a\"b&c"} "x"])
         "<div title=\"a&quot;b&amp;c\">x</div>")
  # --- keywords, strings, doubles, booleans as forms (R1) ---
  (check "keyword-form" (h/render :hello) "hello")
  (check "string-tag" (h/render ["div" "hi"]) "<div>hi</div>")
  (check "double-child" (h/render [:span 1.5]) "<span>1.5</span>")
  (check "boolean-child" (h/render [:span true]) "<span>true</span>")
  # --- errors + depth guard (D3, D5) ---
  (check-err "non-nameable-tag"
             (fn [] (h/render [42 "x"]))
             "hiccup: tag must be a keyword or string")
  (check-err "empty-tuple-errors"
             (fn [] (h/render []))
             "hiccup: tag must be a keyword or string")
  (var deep [:span "x"])
  (for i 0 1005 (set deep [:div deep]))
  (check-err "depth-guard"
             (fn [] (h/render deep))
             "hiccup: max render depth exceeded")
  (print (string "CHECKS " (+ passed failed) "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
