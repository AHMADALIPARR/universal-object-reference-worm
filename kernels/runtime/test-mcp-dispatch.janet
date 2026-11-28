# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-mcp-dispatch.janet — reference
# equivalence tests for K36 (mcp-dispatch.janet).
#
# References:
#  R1 — src/doomsun/solarium/server.cljs: 9 tools, the
#       wrap-handler try/catch -> tool-result / tool-error
#       ("Error: <msg>"); src/doomsun/solarium/util.cljs:
#       tool-result JSON-stringifies into
#       {:content [{:type "text" :text <json>}]}.
#  R2 — src/snapkitty/lisp/mcp/tools.cljs: 8 tools, the
#       zod schemas (incl. defaults limit 10 / max-steps
#       10000), the handler message formats; and
#       src/snapkitty/lisp/mcp/util.cljs: the flat
#       {:type "text" :text :is-error} result shape.
#  R3 — audit/kernels.md K36: no dispatch tests in scope.
#
# Services are stubs backed by small tables, so the tests
# assert dispatch + validation + message formats, not the
# services themselves.
#
# Run: janet test-mcp-dispatch.janet
#      (from kernels/runtime/).

(import ./mcp-dispatch :as m)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# --- stub services ---

(defn make-store []
  @{:docs @{} :calls @[]})

(defn stub-services [store]
  {:store_document
   (fn [params]
     (put (store :docs) (params :title)
          {:title (params :title) :content (params :content)
           :tags (or (params :tags) [])})
     {:stored (params :title)})
   :search
   (fn [params]
     [{:id "d1" :score 0.9} {:id "d2" :score 0.8}])
   :list_documents
   (fn [params] [{:id "d1"}])
   :read_document
   (fn [params]
     (or (get (store :docs) (params :id))
         {:error "Document not found"}))
   :update_document
   (fn [params] {:updated (params :id)})
   :delete_document
   (fn [params] {:deleted (params :id)})
   :list_tags
   (fn [params] [{:tag "a" :count 2}])
   :tag_document
   (fn [params] {:tagged (params :id) :tags (params :tags)})
   :untag_document
   (fn [params] {:untagged (params :id) :tags (params :tags)})
   # snapkitty services (namespaced keys; the :search
   # name collides with the Solarium service otherwise)
   :sk-store-document
   (fn [id document] (put (store :docs) id document) true)
   :sk-search
   (fn [query opts] [{:id "d1"} {:id "d2"} {:id "d3"}])
   :sk-delete-document
   (fn [id] true)
   :sk-validate-mutation
   (fn [validated]
     (if (= (validated :mutation-id) 7)
       {:passes-gate true :error-code 255 :details "All checks passed"}
       {:passes-gate false :error-code 0
        :details "Check 1 failed: target does not exist"}))
   :sk-verify-blake3
   (fn [payload expected]
     (if (= expected "good-digest")
       {:digest-valid true :error-code 0 :details "Digest matches"}
       {:digest-valid false :error-code 1 :details "Digest mismatch"}))
   :sk-verify-ed25519
   (fn [message signature public-key]
     (if (= signature "good-sig")
       {:signature-valid true :error-code 0 :details "Signature is valid"}
       {:signature-valid false :error-code 1
        :details "Signature is invalid"}))
   :sk-compile-emojiscript
   (fn [source]
     (if (= source "bad")
       (error "emoji parse error")
       {:instructions-count 3
        :hash "0123456789abcdef0123456789abcdef"
        :bytecode (buffer "BC")}))
   :sk-execute-emojiscript
   (fn [bytecode max-steps]
     (if (= (string bytecode) "ERR")
       {:error "division by zero"}
       {:result 42 :stack [42] :steps 3}))})

(defn main [& args]
  # --- registries ---
  (check "solarium-tool-count" (length m/solarium-tools) 9)
  (check "snapkitty-tool-count" (length m/snapkitty-tools) 8)
  (check "solarium-names" (m/tool-names m/solarium-tools)
         ["store_document" "search" "list_documents" "read_document"
          "update_document" "delete_document" "list_tags"
          "tag_document" "untag_document"])
  (check "snapkitty-names" (m/tool-names m/snapkitty-tools)
         ["store_document" "search" "delete_document"
          "validate_mutation" "verify_blake3" "verify_ed25519"
          "compile_emojiscript" "execute_emojiscript"])

  # --- result shapes (D1) ---
  (check "tool-result-shape"
         (m/tool-result {:stored "doc-1"})
         {:content [{:type "text" :text "{\"stored\":\"doc-1\"}"}]})
  (check "tool-result-string"
         (m/tool-result "hello")
         {:content [{:type "text" :text "\"hello\""}]})
  (check "tool-error-shape"
         (m/tool-error "Error: boom")
         {:content [{:type "text" :text "Error: boom"}] :isError true})
  (check "sk-tool-result-shape"
         (m/sk-tool-result "Stored document d1")
         {:type "text" :text "Stored document d1" :is-error false})
  (check "sk-tool-error-shape"
         (m/sk-tool-error "Error: boom")
         {:type "text" :text "Error: boom" :is-error true})
  (check "json-nested"
         (m/to-json {:b 2 :a [1 "x" true nil]})
         "{\"a\":[1,\"x\",true,null],\"b\":2}")
  (check "json-escape" (m/to-json "a\"b") "\"a\\\"b\"")

  # --- validation ---
  (check "validate-ok"
         (m/validate-params {:title "t" :content "c"}
                            m/solarium-store-document-schema)
         [:ok {:title "t" :content "c"}])
  (check "validate-default"
         (m/validate-params {:query "q"} m/sk-search-schema)
         [:ok {:query "q" :limit 10}])
  (check "validate-default-max-steps"
         (m/validate-params {:source "s"} m/sk-execute-emojiscript-schema)
         [:ok {:source "s" :max-steps 10000}])
  (check "validate-strips-unknown"
         (m/validate-params {:title "t" :content "c" :extra 1}
                            m/solarium-store-document-schema)
         [:ok {:title "t" :content "c"}])
  (check "validate-missing-required"
         (m/validate-params {:content "c"}
                            m/solarium-store-document-schema)
         [:err "Missing required field: title"])
  (check "validate-wrong-type-string"
         (m/validate-params {:title 5 :content "c"}
                            m/solarium-store-document-schema)
         [:err "Field title must be a string"])
  (check "validate-wrong-type-number"
         (m/validate-params {:query "q" :limit "ten"} m/sk-search-schema)
         [:err "Field limit must be a number"])
  (check "validate-wrong-type-array"
         (m/validate-params {:id "d" :tags "not-array"}
                            m/solarium-tag-document-schema)
         [:err "Field tags must be an array of strings"])
  (check "validate-array-item-type"
         (m/validate-params {:id "d" :tags ["ok" 5]}
                            m/solarium-tag-document-schema)
         [:err "Field tags must be an array of strings"])
  (check "validate-non-object"
         (m/validate-params "nope" m/sk-search-schema)
         [:err "Params must be an object"])
  (check "validate-empty-schema"
         (m/validate-params {} m/solarium-list-tags-schema)
         [:ok {}])

  # --- Solarium dispatch ---
  (let [store (make-store)
        services (stub-services store)]
    (check "solarium-store"
           (m/dispatch m/solarium-tools "store_document"
                       {:title "doc-1" :content "hello"} services)
           {:content [{:type "text" :text "{\"stored\":\"doc-1\"}"}]})
    (check "solarium-store-strips-unknown"
           (m/dispatch m/solarium-tools "store_document"
                       {:title "doc-2" :content "x" :zzz 1} services)
           {:content [{:type "text" :text "{\"stored\":\"doc-2\"}"}]})
    (check "solarium-search"
           (m/dispatch m/solarium-tools "search" {:query "q"} services)
           {:content
            [{:type "text"
              :text "[{\"id\":\"d1\",\"score\":0.9},{\"id\":\"d2\",\"score\":0.8}]"}]})
    (check "solarium-list-tags"
           (m/dispatch m/solarium-tools "list_tags" {} services)
           {:content [{:type "text"
                       :text "[{\"count\":2,\"tag\":\"a\"}]"}]})
    (check "solarium-tag"
           (m/dispatch m/solarium-tools "tag_document"
                       {:id "d1" :tags ["a" "b"]} services)
           {:content [{:type "text"
                       :text "{\"tagged\":\"d1\",\"tags\":[\"a\",\"b\"]}"}]})
    (check "solarium-validation-error"
           (m/dispatch m/solarium-tools "store_document"
                       {:content "no title"} services)
           {:content [{:type "text"
                       :text "Error: Missing required field: title"}]
            :isError true})
    (check "solarium-unknown-tool"
           (m/dispatch m/solarium-tools "nope" {} services)
           {:content [{:type "text" :text "Error: Unknown tool: nope"}]
            :isError true})
    (check "solarium-handler-throws"
           (m/dispatch m/solarium-tools "search" {:query "q"}
                       (merge services {:search (fn [p] (error "db down"))}))
           {:content [{:type "text" :text "Error: db down"}]
            :isError true})
    (check "solarium-read-missing-doc"
           (m/dispatch m/solarium-tools "read_document" {:id "ghost"}
                       services)
           {:content [{:type "text"
                       :text "{\"error\":\"Document not found\"}"}]}))

  # --- snapkitty dispatch ---
  (let [store (make-store)
        services (stub-services store)]
    (check "sk-store"
           (m/dispatch m/snapkitty-tools "store_document"
                       {:id "d1" :title "t" :content "c"} services)
           {:type "text" :text "Stored document d1" :is-error false})
    (check "sk-search"
           (m/dispatch m/snapkitty-tools "search" {:query "q"} services)
           {:type "text" :text "Found 3 documents" :is-error false})
    (check "sk-search-default-limit-applied"
           (let [seen @[nil]
                 svcs (merge services
                             {:sk-search (fn [q o]
                                        (put seen 0 (o :limit))
                                        [])})]
             (m/dispatch m/snapkitty-tools "search" {:query "q"} svcs)
             (get seen 0))
           10)
    (check "sk-delete"
           (m/dispatch m/snapkitty-tools "delete_document" {:id "d1"}
                       services)
           {:type "text" :text "Deleted document d1" :is-error false})
    (check "sk-validate-mutation-pass"
           (m/dispatch m/snapkitty-tools "validate_mutation"
                       {:mutation-id 7 :generation-before 1
                        :generation-after 2 :actor 1 :target 2}
                       services)
           {:type "text" :text "Mutation validation: PASS" :is-error false})
    (check "sk-validate-mutation-fail"
           (m/dispatch m/snapkitty-tools "validate_mutation"
                       {:mutation-id 8 :generation-before 1
                        :generation-after 2 :actor 1 :target 2}
                       services)
           {:type "text"
            :text "Mutation validation: FAIL — Check 1 failed: target does not exist"
            :is-error false})
    (check "sk-verify-blake3-match"
           (m/dispatch m/snapkitty-tools "verify_blake3"
                       {:payload "p" :expected-digest "good-digest"}
                       services)
           {:type "text" :text "Blake3 verification: MATCH" :is-error false})
    (check "sk-verify-blake3-mismatch"
           (m/dispatch m/snapkitty-tools "verify_blake3"
                       {:payload "p" :expected-digest "bad"}
                       services)
           {:type "text"
            :text "Blake3 verification: MISMATCH — Digest mismatch"
            :is-error false})
    (check "sk-verify-ed25519-valid"
           (m/dispatch m/snapkitty-tools "verify_ed25519"
                       {:message "m" :signature "good-sig"
                        :public-key "k"}
                       services)
           {:type "text" :text "Ed25519 verification: VALID"
            :is-error false})
    (check "sk-verify-ed25519-invalid"
           (m/dispatch m/snapkitty-tools "verify_ed25519"
                       {:message "m" :signature "bad" :public-key "k"}
                       services)
           {:type "text"
            :text "Ed25519 verification: INVALID — Signature is invalid"
            :is-error false})
    (check "sk-compile-ok"
           (m/dispatch m/snapkitty-tools "compile_emojiscript"
                       {:source "🔢6 🔢7 ✖️ ↩️"} services)
           {:type "text"
            :text "✅ Compiled: 3 instructions\nHash: 0123456789abcdef...\nBytecode: BC"
            :is-error false})
    (check "sk-compile-fails"
           (m/dispatch m/snapkitty-tools "compile_emojiscript"
                       {:source "bad"} services)
           {:type "text"
            :text "❌ Compilation failed: emoji parse error"
            :is-error false})
    (check "sk-execute-ok"
           (m/dispatch m/snapkitty-tools "execute_emojiscript"
                       {:source "🔢6 🔢7 ✖️ ↩️"} services)
           {:type "text"
            :text "✅ Result: 42\nStack: [42]\nSteps: 3 / 10000"
            :is-error false})
    (check "sk-execute-runtime-error"
           (m/dispatch m/snapkitty-tools "execute_emojiscript"
                       {:source "bad"} services)
           {:type "text" :text "Error: Compile failed: emoji parse error"
            :is-error true})
    (check "sk-validation-error"
           (m/dispatch m/snapkitty-tools "search" {} services)
           {:type "text" :text "Error: Missing required field: query"
            :is-error true})
    (check "sk-unknown-tool"
           (m/dispatch m/snapkitty-tools "nope" {} services)
           {:type "text" :text "Error: Unknown tool: nope" :is-error true})
    # D4: the same name in the two registries is a different
    # tool with a different schema.
    (check "same-name-different-schema"
           [(m/dispatch m/solarium-tools "store_document"
                        {:title "t" :content "c"} services)
            (m/dispatch m/snapkitty-tools "store_document"
                        {:id "d9" :title "t" :content "c"} services)]
           [{:content [{:type "text" :text "{\"stored\":\"t\"}"}]}
            {:type "text" :text "Stored document d9" :is-error false}])
    (check "solarium-store-requires-no-id"
           (m/dispatch m/solarium-tools "store_document"
                       {:id "d9" :title "t" :content "c"} services)
           {:content [{:type "text" :text "{\"stored\":\"t\"}"}]})
    (check "sk-store-requires-id"
           (m/dispatch m/snapkitty-tools "store_document"
                       {:title "t" :content "c"} services)
           {:type "text" :text "Error: Missing required field: id"
            :is-error true}))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
