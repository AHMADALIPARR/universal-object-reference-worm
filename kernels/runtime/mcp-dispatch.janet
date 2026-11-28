# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A handler only ever runs on validated params containing exactly the schema fields, with unknown keys stripped and defaults applied, and any validation failure or handler throw becomes a tool-error, never a crash.

# kernels/runtime/mcp-dispatch.janet — K36: MCP tool
# dispatch + zod validation.
#
# Native Janet synthesis of the original ClojureScript:
#   src/doomsun/solarium/server.cljs (register-tools! /
#     wrap-handler — 9 tools)
#   src/snapkitty/lisp/mcp/tools.cljs (register-tools! /
#     handle-* — 8 tools)
#   src/doomsun/solarium/util.cljs (tool-result / tool-error)
#   src/snapkitty/lisp/mcp/util.cljs (tool-result / tool-error)
# See audit/kernels.md K36 and the 13-point analysis there.
#
# Dispatch + schema validation logic is translated here.
# Transport (the MCP SDK server, JSON-RPC) is injected:
# handlers receive validated params and call injected
# service fns (store, search, native gate, crypto, emoji).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. TWO result shapes, kept distinct. Solarium's
#      util/tool-result JSON-stringifies the handler's
#      return value and wraps it as
#      {:content [{:type "text" :text <json>}]}; its
#      tool-error is {:content [{:type "text" :text msg}]
#      :isError true}. Snapkitty's util/tool-result is
#      the flat {:type "text" :text content :is-error
#      bool}. The audit's single shape matches Solarium
#      only; both are implemented here and each registry
#      uses its own.
#  D2. Zod is not portable; schemas are data. A schema is
#      a map of field -> {:type :string | :number |
#      :array-of-strings, :optional bool, :default val}.
#      Validation enforces: required fields present,
#      types exact, defaults applied for missing optionals,
#      unknown keys stripped (zod's default for z.object).
#      A number must be a Janet number (int or double);
#      a string must be a string; an array-of-strings must
#      be an array/tuple of strings.
#  D3. Error convention is Solarium's catch-all: a
#      validation failure or a handler throw becomes a
#      tool-error with "Error: <msg>". The snapkitty
#      handlers as read do NOT catch z/parse failures
#      (they reject the promise); the Janet dispatch
#      normalizes both registries to the Solarium
#      convention so a caller always gets a result map.
#  D4. The two registries share three tool names
#      (store_document, search, delete_document) with
#      DIFFERENT schemas and handlers. They are kept as
#      two separate registries (`solarium-tools` /
#      `snapkitty-tools`); dispatch takes the registry, so
#      the name collision is never merged.
#  D5. The snapkitty emoji handlers' message formats are
#      preserved exactly, including the "✅ Compiled: N
#      instructions" / "❌ Compilation failed: …" /
#      "✅ Result: …" strings. The Solarium handlers
#      return their service values, which tool-result
#      JSON-stringifies (D1).
#  D6. The JSON encoder here is a minimal one for the
#      values Solarium handlers return (strings, numbers,
#      booleans, nil, tables/structs, arrays/tuples).
#      Keys are emitted in sorted order for determinism
#      (the original's JSON.stringify preserves insertion
#      order; Janet tables have none).

# --- JSON encoding (for Solarium tool-result) ---

(defn json-escape [s]
  (let [out @""]
    (each c s
      (cond
        (= c 34) (buffer/push-string out "\\\"")
        (= c 92) (buffer/push-string out "\\\\")
        (= c 10) (buffer/push-string out "\\n")
        (= c 13) (buffer/push-string out "\\r")
        (= c 9) (buffer/push-string out "\\t")
        (< c 32) (buffer/push-string out
                                      (string/format "\\u%04x" c))
        (buffer/push-byte out c)))
    (string out)))

(defn to-json [v]
  (cond
    (nil? v) "null"
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (string? v) (string "\"" (json-escape v) "\"")
    (keyword? v) (string "\"" v "\"")
    (or (array? v) (tuple? v))
    (string "[" (string/join (map to-json v) ",") "]")
    (dictionary? v)
    (let [ks (sorted (keys v))]
      (string "{" (string/join
                    (map (fn [k]
                           (string "\"" k "\":" (to-json (get v k))))
                         ks)
                    ",")
              "}"))
    (string "\"" (json-escape (string v)) "\"")))

(defn pr-str-list [v]
  # Print an array/tuple the way Clojure's pr-str does:
  # [42] or ["a" "b"].
  (string "[" (string/join (map (fn [x]
                                  (if (string? x)
                                    (string "\"" x "\"")
                                    (string x)))
                                v)
                             " ")
          "]"))

(defn tool-result [data]
  # Solarium: JSON-stringified data in a text content block.
  {:content [{:type "text" :text (to-json data)}]})

(defn tool-error [message]
  # Solarium error: same content shape plus :isError.
  {:content [{:type "text" :text message}] :isError true})

(defn sk-tool-result [content]
  # Snapkitty: flat text result.
  {:type "text" :text content :is-error false})

(defn sk-tool-error [message]
  {:type "text" :text message :is-error true})

# --- schema validation (D2) ---

(defn field-type-ok? [spec value]
  (cond
    (= (spec :type) :string) (string? value)
    (= (spec :type) :number) (number? value)
    (= (spec :type) :array-of-strings)
    (and (or (array? value) (tuple? value))
         (all string? value))
    false))

(defn type-name [spec]
  (cond
    (= (spec :type) :string) "a string"
    (= (spec :type) :number) "a number"
    (= (spec :type) :array-of-strings) "an array of strings"
    "a valid value"))

(defn validate-params [params schema]
  # Returns [:ok validated] or [:err message]. Validated
  # contains only schema fields, with defaults applied.
  (if (not (dictionary? params))
    [:err "Params must be an object"]
    (let [out @{}]
      (var err nil)
      (each [field spec] (pairs schema)
        (when (nil? err)
          (let [value (get params field)]
            (cond
              (nil? value)
              (cond
                (spec :optional)
                (when (not (nil? (spec :default)))
                  (put out field (spec :default)))
                (set err (string "Missing required field: " field)))
              (not (field-type-ok? spec value))
              (set err (string "Field " field " must be " (type-name spec)))
              (put out field value)))))
      (if err
        [:err err]
        [:ok (table/to-struct out)]))))

# --- schemas ---

(def solarium-store-document-schema
  {:title {:type :string}
   :content {:type :string}
   :tags {:type :array-of-strings :optional true}
   :source_url {:type :string :optional true}})

(def solarium-search-schema
  {:query {:type :string}
   :limit {:type :number :optional true}})

(def solarium-list-documents-schema
  {:limit {:type :number :optional true}
   :offset {:type :string :optional true}})

(def solarium-read-document-schema
  {:id {:type :string}})

(def solarium-update-document-schema
  {:id {:type :string}
   :title {:type :string :optional true}
   :content {:type :string :optional true}
   :tags {:type :array-of-strings :optional true}
   :source_url {:type :string :optional true}})

(def solarium-delete-document-schema
  {:id {:type :string}})

(def solarium-list-tags-schema {})

(def solarium-tag-document-schema
  {:id {:type :string}
   :tags {:type :array-of-strings}})

(def solarium-untag-document-schema
  {:id {:type :string}
   :tags {:type :array-of-strings}})

(def sk-store-document-schema
  {:id {:type :string}
   :title {:type :string}
   :content {:type :string}
   :tags {:type :array-of-strings :optional true}})

(def sk-search-schema
  {:query {:type :string}
   :limit {:type :number :optional true :default 10}
   :tags {:type :array-of-strings :optional true}})

(def sk-delete-document-schema
  {:id {:type :string}})

(def sk-validate-mutation-schema
  {:mutation-id {:type :number}
   :generation-before {:type :number}
   :generation-after {:type :number}
   :actor {:type :number}
   :target {:type :number}
   :operation {:type :number :optional true}
   :old-digest {:type :string :optional true}
   :new-digest {:type :string :optional true}})

(def sk-verify-blake3-schema
  {:payload {:type :string}
   :expected-digest {:type :string}})

(def sk-verify-ed25519-schema
  {:message {:type :string}
   :signature {:type :string}
   :public-key {:type :string}})

(def sk-compile-emojiscript-schema
  {:source {:type :string}})

(def sk-execute-emojiscript-schema
  {:source {:type :string}
   :max-steps {:type :number :optional true :default 10000}})

# --- Solarium handlers (thin: call the service, wrap) ---

(defn solarium-handler [tool-name validated services]
  # services fns take the validated params map.
  (let [svc (get services (keyword tool-name))]
    (if (nil? svc)
      (error (string "No service for tool: " tool-name))
      (svc validated))))

# --- snapkitty handlers (message formats preserved, D5) ---

(defn sk-handle-store-document [validated services]
  (let [store-fn (services :sk-store-document)
        _ (store-fn (validated :id)
                    {:title (validated :title)
                     :content (validated :content)
                     :tags (or (validated :tags) [])})]
    (sk-tool-result (string "Stored document " (validated :id)))))

(defn sk-handle-search [validated services]
  (let [results ((services :sk-search) (validated :query)
                                    {:limit (validated :limit)
                                     :tags (validated :tags)})]
    (sk-tool-result (string "Found " (length results) " documents"))))

(defn sk-handle-delete-document [validated services]
  ((services :sk-delete-document) (validated :id))
  (sk-tool-result (string "Deleted document " (validated :id))))

(defn sk-handle-validate-mutation [validated services]
  (let [result ((services :sk-validate-mutation) validated)]
    (sk-tool-result
      (string "Mutation validation: "
              (if (result :passes-gate)
                "PASS"
                (string "FAIL — " (result :details)))))))

(defn sk-handle-verify-blake3 [validated services]
  (let [result ((services :sk-verify-blake3)
                (validated :payload) (validated :expected-digest))]
    (sk-tool-result
      (string "Blake3 verification: "
              (if (result :digest-valid)
                "MATCH"
                (string "MISMATCH — " (result :details)))))))

(defn sk-handle-verify-ed25519 [validated services]
  (let [result ((services :sk-verify-ed25519)
                (validated :message) (validated :signature)
                (validated :public-key))]
    (sk-tool-result
      (string "Ed25519 verification: "
              (if (result :signature-valid)
                "VALID"
                (string "INVALID — " (result :details)))))))

(defn sk-handle-compile-emojiscript [validated services]
  (let [[ok result] (protect
                      ((services :sk-compile-emojiscript)
                       (validated :source)))]
    (if ok
      (sk-tool-result
        (string "✅ Compiled: " (result :instructions-count)
                " instructions\n"
                "Hash: " (slice (result :hash) 0 16) "...\n"
                "Bytecode: " (string (result :bytecode))))
      (sk-tool-result (string "❌ Compilation failed: " result)))))

(defn sk-handle-execute-emojiscript [validated services]
  (let [[ok compiled] (protect
                        ((services :sk-compile-emojiscript)
                         (validated :source)))]
    (if (not ok)
      (error (string "Compile failed: " compiled))
      (let [result ((services :sk-execute-emojiscript)
                    (compiled :bytecode)
                    (validated :max-steps))]
        (sk-tool-result
          (if (result :error)
            (string "❌ Runtime error: " (result :error))
            (string "✅ Result: " (result :result) "\n"
                    "Stack: " (pr-str-list (result :stack)) "\n"
                    "Steps: " (result :steps) " / "
                    (validated :max-steps))))))))

# --- registries (D4) ---

(def solarium-tools
  [{:name "store_document"
    :description "Store a document in the knowledge base. Chunks and embeds the content for semantic search."
    :schema solarium-store-document-schema :kind :solarium}
   {:name "search"
    :description "Semantic search across all documents. Returns ranked results with snippets."
    :schema solarium-search-schema :kind :solarium}
   {:name "list_documents"
    :description "List all documents in the knowledge base with metadata."
    :schema solarium-list-documents-schema :kind :solarium}
   {:name "read_document"
    :description "Read the full content of a document by its ID."
    :schema solarium-read-document-schema :kind :solarium}
   {:name "update_document"
    :description "Update a document's content or metadata. Re-embeds if content changes."
    :schema solarium-update-document-schema :kind :solarium}
   {:name "delete_document"
    :description "Delete a document and all its chunks from the knowledge base."
    :schema solarium-delete-document-schema :kind :solarium}
   {:name "list_tags"
    :description "List all tags used across documents with counts."
    :schema solarium-list-tags-schema :kind :solarium}
   {:name "tag_document"
    :description "Add tags to a document."
    :schema solarium-tag-document-schema :kind :solarium}
   {:name "untag_document"
    :description "Remove tags from a document."
    :schema solarium-untag-document-schema :kind :solarium}])

(def snapkitty-tools
  [{:name "store_document"
    :description "Store a document with semantic embedding"
    :schema sk-store-document-schema :kind :snapkitty}
   {:name "search"
    :description "Semantic search across all documents"
    :schema sk-search-schema :kind :snapkitty}
   {:name "delete_document"
    :description "Delete a document by ID"
    :schema sk-delete-document-schema :kind :snapkitty}
   {:name "validate_mutation"
    :description "Fast-path mutation validation gate (8-point check) via NASM"
    :schema sk-validate-mutation-schema :kind :snapkitty}
   {:name "verify_blake3"
    :description "Blake3 digest verification via native ASM"
    :schema sk-verify-blake3-schema :kind :snapkitty}
   {:name "verify_ed25519"
    :description "Ed25519 signature verification via native ASM"
    :schema sk-verify-ed25519-schema :kind :snapkitty}
   {:name "compile_emojiscript"
    :description "Ahmad's EmojiScript → bytecode compiler (🔢6 🔢7 ✖️ ↩️)"
    :schema sk-compile-emojiscript-schema :kind :snapkitty}
   {:name "execute_emojiscript"
    :description "Ahmad's EmojiScript bytecode executor (stack-based VM)"
    :schema sk-execute-emojiscript-schema :kind :snapkitty}])

(defn find-tool [registry tool-name]
  (find (fn [t] (= (t :name) tool-name)) registry))

(defn tool-names [registry]
  (tuple ;(map (fn [t] (t :name)) registry)))

# --- dispatch ---

(defn registry-error [registry message]
  # A tool-error in the registry's own shape (D1): the
  # kind is read off the first registered tool.
  (let [first-tool (get registry 0)]
    (if (and first-tool (= (first-tool :kind) :snapkitty))
      (sk-tool-error message)
      (tool-error message))))

(defn dispatch [registry tool-name params services]
  # Validate, call the handler, wrap the result. Any
  # validation failure or handler throw becomes a
  # tool-error "Error: <msg>" (D3).
  (let [tool (find-tool registry tool-name)]
    (if (nil? tool)
      (registry-error registry (string "Error: Unknown tool: " tool-name))
      (let [[tag validated] (validate-params params (tool :schema))]
        (if (= tag :err)
          (if (= (tool :kind) :snapkitty)
            (sk-tool-error (string "Error: " validated))
            (tool-error (string "Error: " validated)))
          (let [[ok result]
                (protect
                  (if (= (tool :kind) :snapkitty)
                    (cond
                      (= tool-name "store_document")
                      (sk-handle-store-document validated services)
                      (= tool-name "search")
                      (sk-handle-search validated services)
                      (= tool-name "delete_document")
                      (sk-handle-delete-document validated services)
                      (= tool-name "validate_mutation")
                      (sk-handle-validate-mutation validated services)
                      (= tool-name "verify_blake3")
                      (sk-handle-verify-blake3 validated services)
                      (= tool-name "verify_ed25519")
                      (sk-handle-verify-ed25519 validated services)
                      (= tool-name "compile_emojiscript")
                      (sk-handle-compile-emojiscript validated services)
                      (= tool-name "execute_emojiscript")
                      (sk-handle-execute-emojiscript validated services)
                      (error (string "Unknown snapkitty tool: " tool-name)))
                    (tool-result
                      (solarium-handler tool-name validated services))))]
            (if ok
              result
              (if (= (tool :kind) :snapkitty)
                (sk-tool-error (string "Error: " result))
                (tool-error (string "Error: " result))))))))))
