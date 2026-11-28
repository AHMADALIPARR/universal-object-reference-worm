# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: compile-lisp maps each form structurally -- an s-expression compiles to its head with its arguments compiled recursively -- so the compiled tree has exactly the shape of the source form.

# kernels/transforms/form-compiler.janet — K17: Form→knowledge
# compiler.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/bridge/compiler.cljs (19 lines)
#     compile-form / compile-lisp
# See audit/kernels.md K17.
#
# compile-form walks a form (as produced by K16's bridge
# reader) and returns a structured knowledge tree:
#   symbol  -> {:type :symbol :name <string>}
#   number  -> {:type :number :value <number>}
#   string  -> {:type :string :value <string>}
#   list    -> {:type :sexpr :head <raw first element>
#               :args <tuple of compiled rest>}
#   else    -> {:type :unknown :value <form>}
# compile-lisp reads code with the K16 bridge reader and
# compiles every top-level form.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Forms are Janet values (K16 D1): lists are tuples,
#      symbols are Janet symbols, integers are int/s64.
#      The :sexpr :head keeps the RAW first element (a
#      Janet symbol for (+ 1 2)), exactly as the original
#      keeps the raw first element uncompiled.
#  D2. Numbers are int/s64 or doubles. The original's
#      (number? form) is true for both; the Janet check is
#      (or (= (type form) :core/s64) (number? form)) because
#      Janet's number? excludes int/s64.
#  D3. The original is total — every input maps to one of
#      the five types and no error is raised. The Janet
#      version is total in the same way: keywords, booleans,
#      nil and anything else fall through to :unknown.

(import ../symbolic/sexp-reader :as reader)

(defn- number-value? [form]
  (or (number? form) (= (type form) :core/s64)))

(defn compile-form [form]
  (cond
    (symbol? form) {:type :symbol :name (string form)}
    (number-value? form) {:type :number :value form}
    (string? form) {:type :string :value form}
    (tuple? form) {:type :sexpr
                   :head (first form)
                   :args (tuple ;(map compile-form (drop 1 form)))}
    {:type :unknown :value form}))

(defn compile-lisp [code]
  (tuple ;(map compile-form (reader/read-lisp code))))
