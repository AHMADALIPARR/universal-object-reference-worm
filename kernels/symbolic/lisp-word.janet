# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Environment lookup is lexically scoped: env-get follows the parent chain to the defining frame, define binds only in its own frame, set! writes the frame that defined the name, and interning is a bijection between names and ids.

# kernels/symbolic/lisp-word.janet — K54: Lisp environment
# store + word/symbol model.
#
# Native Janet synthesis of the originals:
#   backend/lisp-rs/env.rs (124 lines)
#     EnvStore / EnvFrame / mark_word
#   backend/lisp-rs/word.rs (139 lines)
#     Word / Tag / SymbolTable / builtins
# See audit/kernels.md K54.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Word representation: tagged structs, the same shape as
# K1 (janet/lisp-machine.janet):
#   {:tag :nil} / {:tag :bool :val b} /
#   {:tag :int :val <s64>} / {:tag :sym :id n} /
#   {:tag :str :id n} / {:tag :builtin :op n} /
#   {:tag :agent :id n} / {:tag :trust :id n} /
#   {:tag :closure :params w :body w :env-id n} /
#   {:tag :cons :car w :cdr w} (VALUE cons: car/cdr are
#   words, the evaluator's native form, audit K51 point 13)
#   {:tag :cons-ptr :car <int> :cdr <int>} (HEAP cons:
#   car/cdr are heap cell indices, exactly the Rust
#   Word::Cons(u32, u32); used by K53's heap and K52's
#   parser, which allocate into a heap).
# Integers are int/s64 (exact 64-bit, no Float type
# anywhere, as in the Rust text).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. TWO cons encodings. Rust has only Cons(u32, u32)
#      heap pointers; the evaluator dereferences them on
#      every access. The Janet evaluator (K51) works over
#      native values (audit K51 point 13), so :cons holds
#      words directly, while :cons-ptr holds heap indices
#      for the heap/parser layer (K53/K52). heap-word->value
#      (K53) converts between them. The two tags are never
#      confused: word->sexp errors on a :cons-ptr outside a
#      heap context, and mark-word only follows :cons-ptr.
#  D2. Cons identity. Rust Word derives PartialEq, so two
#      Cons cells are equal iff their (car_ptr, cdr_ptr)
#      pairs are equal — two separately built conses with
#      the same contents are NOT equal. A direct-value
#      :cons would compare structurally under Janet `=`,
#      so every :cons carries a unique :uid from a module
#      counter and word-eq? compares conses by :uid only.
#      (cons 1 2) is not word-eq? to a second (cons 1 2),
#      exactly as in Rust.
#  D3. No HashMap nondeterminism. Rust frames are
#      HashMaps (iteration order nondeterministic, audit
#      K54 point 6). Janet frames are tables; mark-roots
#      iterates bindings in table order, which is likewise
#      unspecified — but marking order has no semantic
#      effect, as in the original.
#  D4. Agent/Trust are opaque ids with no backing store,
#      exactly as in the Rust text (audit K54 point 5):
#      they are self-evaluating values with no operations.
#      They are NOT given invented semantics here.
#  D5. Unknown frames. Rust get returns None on an
#      unknown frame; define/set silently no-op (except
#      set's fallback define, which also no-ops). The
#      Janet versions do the same: env-get returns nil,
#      env-define!/env-set! do nothing on an unknown
#      frame id.
#  D6. Symbol/string ids are plain ints (insertion order
#      from 0), never reused — the Rust u32 counters.
#      Janet symbols/keywords are NOT used for Lisp
#      symbols here: the ids are the model, as in Rust.

(def tag-nil 0)
(def tag-bool 1)
(def tag-int 2)
(def tag-sym 3)
(def tag-cons 4)
(def tag-closure 5)
(def tag-agent 6)
(def tag-trust 7)
(def tag-builtin 8)
(def tag-str 9)

(var cons-uid-counter 0)

(defn- next-cons-uid []
  (++ cons-uid-counter)
  cons-uid-counter)

(defn- as-s64 [n]
  (if (= (type n) :core/s64) n (int/s64 n)))

# --- Word constructors (original: Word) ---
(defn nil-word [] {:tag :nil})
(defn bool-word [v] {:tag :bool :val (if v true false)})
(defn int-word [n] {:tag :int :val (as-s64 n)})
(defn sym-word [id] {:tag :sym :id id})
(defn str-word [id] {:tag :str :id id})
(defn builtin-word [op] {:tag :builtin :op op})
(defn agent-word [id] {:tag :agent :id id})
(defn trust-word [id] {:tag :trust :id id})
(defn closure-word [params body env-id]
  {:tag :closure :params params :body body :env-id env-id})
(defn cons-word [car cdr]
  {:tag :cons :car car :cdr cdr :uid (next-cons-uid)})
(defn cons-ptr-word [car-ptr cdr-ptr]
  {:tag :cons-ptr :car car-ptr :cdr cdr-ptr})

(defn word-tag-number [w]
  (cond
    (= (w :tag) :nil) tag-nil
    (= (w :tag) :bool) tag-bool
    (= (w :tag) :int) tag-int
    (= (w :tag) :sym) tag-sym
    (or (= (w :tag) :cons) (= (w :tag) :cons-ptr)) tag-cons
    (= (w :tag) :closure) tag-closure
    (= (w :tag) :agent) tag-agent
    (= (w :tag) :trust) tag-trust
    (= (w :tag) :builtin) tag-builtin
    (= (w :tag) :str) tag-str
    (error (string "unknown word tag: " (w :tag)))))

(defn is-nil? [w] (= (w :tag) :nil))
(defn is-truthy? [w]
  # Original: is_truthy = not Nil and not #f.
  (not (or (= (w :tag) :nil)
           (and (= (w :tag) :bool) (= (w :val) false)))))
(defn is-atom? [w]
  # Original: is_atom = not Cons.
  (not (or (= (w :tag) :cons) (= (w :tag) :cons-ptr))))

(defn word-eq? [a b]
  # Rust PartialEq on Word: Cons compares by pointer pair.
  # D2: value conses compare by :uid (identity).
  (if (and (= (a :tag) :cons) (= (b :tag) :cons))
    (= (a :uid) (b :uid))
    (= a b)))

# --- Builtin opcodes (original: word::builtins) ---
(def builtin-opcodes
  {:cons 0 :car 1 :cdr 2 :add 3 :sub 4 :mul 5 :div 6 :eq 7
   :null-p 8 :atom-p 9 :list 10 :not 11 :print 12 :lt 13 :gt 14})

(def builtin-names
  {"cons" 0 "car" 1 "cdr" 2 "+" 3 "-" 4 "*" 5 "/" 6
   "eq?" 7 "=" 7 "null?" 8 "atom?" 9 "list" 10 "not" 11
   "print" 12 "<" 13 ">" 14})

(defn builtin-for-name [s] (get builtin-names s))

(defn builtin-name [op]
  (cond
    (= op 0) "cons" (= op 1) "car" (= op 2) "cdr"
    (= op 3) "+" (= op 4) "-" (= op 5) "*" (= op 6) "/"
    (= op 7) "eq?" (= op 8) "null?" (= op 9) "atom?"
    (= op 10) "list" (= op 11) "not" (= op 12) "print"
    (= op 13) "<" (= op 14) ">"
    nil))

# --- Symbol table (original: SymbolTable) ---
(defn make-symbol-table []
  @{:by-name @{} :by-id @[] :str-by-name @{} :str-by-id @[]})

(defn intern! [tbl name]
  (or (get-in tbl [:by-name name])
      (let [id (length (tbl :by-id))]
        (put-in tbl [:by-name name] id)
        (array/push (tbl :by-id) name)
        id)))

(defn sym-name [tbl id]
  # K54 tables carry :by-id; K1/K16 tables carry :i2n.
  # Both are insertion-order id -> name maps.
  (if (tbl :by-id)
    (get (tbl :by-id) id)
    (get-in tbl [:i2n id])))

(defn intern-str! [tbl s]
  (or (get-in tbl [:str-by-name s])
      (let [id (length (tbl :str-by-id))]
        (put-in tbl [:str-by-name s] id)
        (array/push (tbl :str-by-id) s)
        id)))

(defn str-val [tbl id]
  (get (tbl :str-by-id) id))

# --- Environment store (original: EnvStore) ---
(defn make-env-store []
  @{:frames @{0 @{:id 0 :parent nil :bindings @{}}} :next 1})

(defn env-global-id [_store] 0)

(defn env-extend! [store parent-id]
  (let [id (store :next)]
    (put-in store [:frames id]
            @{:id id :parent parent-id :bindings @{}})
    (put store :next (+ id 1))
    id))

(defn env-get [store frame-id sym-id]
  # Walk the parent chain; nil on an unknown frame or an
  # unbound symbol (D5).
  (var f frame-id)
  (var out nil)
  (var found false)
  (while (and (not (nil? f)) (not found))
    (let [frame (get-in store [:frames f])]
      (if (nil? frame)
        (set f nil)
        (let [v (get-in frame [:bindings sym-id])]
          (if (nil? v)
            (set f (frame :parent))
            (do (set out v) (set found true)))))))
  out)

(defn env-define! [store frame-id sym-id val]
  (let [frame (get-in store [:frames frame-id])]
    (when frame
      (put-in frame [:bindings sym-id] val))))

(defn env-set! [store frame-id sym-id val]
  # Walk up to the first frame containing the symbol and
  # write there; if not found anywhere, define in the
  # given frame (D5: no-op on an unknown frame).
  (var f frame-id)
  (var done false)
  (while (and (not (nil? f)) (not done))
    (let [frame (get-in store [:frames f])]
      (if (nil? frame)
        (set f nil)
        (if (has-key? (frame :bindings) sym-id)
          (do (put-in frame [:bindings sym-id] val)
              (set done true))
          (set f (frame :parent))))))
  (when (not done)
    (env-define! store frame-id sym-id val)))

(defn env-frame [store id]
  (get-in store [:frames id]))

(defn mark-word [word mark-fn]
  # Original: mark_word marks only Cons car/cdr and
  # Closure params/body — Symbol/Str/Agent/Trust values
  # contribute no heap roots. Here that is the :cons-ptr
  # and :closure cases; mark-fn takes a heap cell index.
  (cond
    (= (word :tag) :cons-ptr)
    (do (mark-fn (word :car)) (mark-fn (word :cdr)))
    (= (word :tag) :closure)
    (do (mark-fn (word :params)) (mark-fn (word :body)))))

(defn env-mark-roots [store mark-fn]
  # Original: mark all binding values in all frames.
  (each [_fid frame] (pairs (store :frames))
    (each [_sid val] (pairs (frame :bindings))
      (mark-word val mark-fn))))

# --- Conversion to plain Janet values (for tests) ---
(defn word->sexp [w symtab]
  # Canonical plain form: nil/bool/int/s64, symbols as
  # Janet symbols by name, strings as strings, builtins
  # as symbols by opcode name, conses as tuples (dotted
  # pairs as [:dotted <tuple> <sexp>]), closures/agents/
  # trust as tagged tuples.
  (cond
    (= (w :tag) :nil) nil
    (= (w :tag) :bool) (w :val)
    (= (w :tag) :int) (w :val)
    (= (w :tag) :sym)
    (let [n (if symtab (sym-name symtab (w :id)) nil)]
      (if n (symbol n) [:sym (w :id)]))
    (= (w :tag) :str)
    (let [s (if symtab (str-val symtab (w :id)) nil)]
      (if s s [:str (w :id)]))
    (= (w :tag) :builtin) (symbol (or (builtin-name (w :op)) "builtin?"))
    (= (w :tag) :agent) [:agent (w :id)]
    (= (w :tag) :trust) [:trust (w :id)]
    (= (w :tag) :closure)
    [:closure
     (word->sexp (w :params) symtab)
     (word->sexp (w :body) symtab)
     (w :env-id)]
    (= (w :tag) :cons)
    (let [parts @[]]
      (var cur w)
      (while (= (cur :tag) :cons)
        (array/push parts (word->sexp (cur :car) symtab))
        (set cur (cur :cdr)))
      (if (= (cur :tag) :nil)
        (tuple ;parts)
        [:dotted (tuple ;parts) (word->sexp cur symtab)]))
    (error (string "word->sexp: heap word outside a heap context: "
                   (w :tag)))))
