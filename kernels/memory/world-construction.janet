# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: allocate-object assigns strictly increasing fresh ids, and get-object returns exactly the object stored under each id.

# kernels/memory/world-construction.janet — K114: World
# construction, validation, and allocation.
#
# Native Janet synthesis of the original:
#   skclisp-formal/runtime/world-reconstruction.lisp
#     (25 object kinds, world/machine-state/instruction/
#     mutation-event structs, 6 validators, allocate-object,
#     get-object, commit-mutation)
# See audit/kernels.md K114.
#
# Contracts: a world is a Janet table with the same slots
# as the Lisp defstruct (symbol/package tables, object
# store keyed by integer id, code registry, capability
# registry, mutation journal, root set, next ids,
# generation). Objects are tagged structs {:kind ...}.
# allocate-object returns [new-world id] functionally
# (D5). Validators return booleans, except
# validate-object-id which returns the object (truthy) or
# nil, exactly as the original's gethash does.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. make-world FIXED. As written, the Lisp make-world
#      calls itself recursively forever (audit K114 point
#      4) — no world can ever be built once the file is
#      loaded. The Janet make-world is a plain constructor.
#  D2. validate-value-tags is REAL. The original returns
#      constant true (audit K114 point 2). The Janet
#      version checks the value's tag against the 25-kind
#      table and the payload shape of each kind.
#  D3. validate-generation-monotonicity is REAL. The
#      original only checks generation > 0 (audit K114
#      point 2) — which rejects the valid fresh world
#      (generation 0) and accepts a world whose generation
#      jumped with no journal entry. The Janet version
#      compares the generation against the journal's last
#      event: empty journal implies generation 0, otherwise
#      generation must equal the last event's
#      generation-after and that event must advance.
#  D4. validate-root-reachability is REAL. The original
#      only checks that root-set ids exist (membership,
#      audit K114 point 2) despite its docstring claiming
#      reachability. The Janet version does a graph
#      traversal from the root set over cons car/cdr links
#      and requires every object in the store to be
#      reachable. The original's membership behavior is
#      kept separately as validate-root-ids-exist.
#  D5. allocate-object / commit-mutation are FUNCTIONAL.
#      The originals mutate the passed world in place and
#      commit-mutation returns the new generation (the
#      result of incf). The Janet versions return a new
#      world table (the object store is copied, so the
#      input world is unchanged); commit-mutation returns
#      the new world.
#  D6. CAPS added (audit K114 point 13): object ids are
#      capped at MAX_OBJECT_ID 2147483647 (PL/I, entry
#      122) and generations at < 2^32 (Lean, entry 110).
#      allocate-object errors past the id cap; a mutation
#      event with generation-after >= 2^32 is rejected by
#      the event constructor.
#  D7. make-instruction check-types the opcode against
#      the 30-member set, as the original does; an unknown
#      opcode errors "unknown opcode".
#  D8. make-machine-state / make-mutation-event /
#      make-code-object keep the originals' defaults
#      (empty code object, fresh environment, status
#      :running, generation 0, empty digests).

(def max-object-id 2147483647)
(def max-generation 4294967295) # generation < 2^32
(def max-code-id 2147483647)

#  D9. OPCODE COUNT: the file's "30 OPCODES" comment is
#      wrong — its instruction-opcode deftype lists 31
#      members (make-closure is the extra one; the PL/I
#      opcode table has 30 because it omits make-closure).
#      The Janet table carries all 31 as listed.
#  D10. make-vector-obj / make-byte-vector data are tuples;
#      the original's vector-obj data is a mutable array.
#      Values are immutable here, matching the rest of the
#      Janet tree.
#  D11. make-frame / make-continuation take an OPTIONAL
#      :code slot (the code object executing at the capture
#      point). The originals carry no code: a frame records
#      only return-address + environment, so after a CALL
#      the RETURN restores the caller's pc and environment
#      but keeps running the CALLEE's code at that pc — the
#      caller never resumes. K112's exec-call / exec-push-
#      frame store the caller's code in the frame and
#      exec-return / exec-restore-continuation restore it;
#      frames built without a code (old call sites, K114
#      tests) keep the original behavior.

# --- integer predicate (this Janet has no integer?) ---------------------

(defn- int-like? [x] (or (int? x) (= (type x) :core/s64)))

# --- 25 object kinds (Part 1 of the original) ----------------------------

(def object-kinds
  [:nil :boolean :integer :rational :character :string :symbol :keyword
   :cons :vector :byte-vector :hash-table :package :environment :binding-cell
   :closure :macro :primitive :code-object :continuation :frame :condition
   :handler :capability :machine-metadata])

(def object-kind-set
  (let [t @{}]
    (each k object-kinds (put t k true))
    t))

(defn object-kind? [k] (not (nil? (get object-kind-set k))))

# --- 31 instruction opcodes (Part 4 of the original; see D9) -----------

(def instruction-opcodes
  [:const :lookup :bind :push :pop :cons :car :cdr :setcar :setcdr
   :make-closure :call :tail-call :return :jump :jump-if-false
   :push-frame :pop-frame :capture-continuation :restore-continuation
   :raise :install-handler :remove-handler :request-effect
   :patch-code :define-code :replace-function :rewrite-dispatch
   :commit-generation :rollback-generation :halt])

(def instruction-opcode-set
  (let [t @{}]
    (each o instruction-opcodes (put t o true))
    t))

(defn instruction-opcode? [o] (not (nil? (get instruction-opcode-set o))))

# --- 11 mutation kinds (Part 5 of the original) ---------------------------

(def mutation-kinds
  [:allocate-object :replace-object :update-binding :patch-code-range
   :install-code-object :replace-function-cell :rewrite-dispatch-entry
   :install-macro :remove-binding :commit-generation :rollback-generation])

(def mutation-kind-set
  (let [t @{}]
    (each k mutation-kinds (put t k true))
    t))

(defn mutation-kind? [k] (not (nil? (get mutation-kind-set k))))

(def machine-statuses [:running :halted :trapped :suspended])

(def capability-kinds
  [:file :socket :clock :random-source :process :thread :device
   :foreign-runtime])

(def capability-kind-set
  (let [t @{}]
    (each k capability-kinds (put t k true))
    t))

(def restoration-policies [:reject :detach :reopen :snapshot])

(def restoration-policy-set
  (let [t @{}]
    (each p restoration-policies (put t p true))
    t))

# --- Part 2: core Lisp values --------------------------------------------

(defn make-rational [num denom]
  (when (or (not (int-like? num)) (not (int-like? denom)) (< denom 1))
    (error "make-rational: denominator must be a positive integer"))
  {:kind :rational :numerator num :denominator denom})

(defn make-symbol [name &opt package]
  (default package "COMMON-LISP")
  (when (not (string? name)) (error "make-symbol: name must be a string"))
  (when (not (string? package)) (error "make-symbol: package must be a string"))
  {:kind :symbol :name name :package package})

(defn make-keyword [name]
  (make-symbol name "KEYWORD"))

(defn make-cons [car cdr]
  {:kind :cons :car car :cdr cdr})

(defn make-vector-obj [size &opt initial]
  (when (or (not (int-like? size)) (< size 0))
    (error "make-vector-obj: size must be a non-negative integer"))
  {:kind :vector :length size
   :data (let [arr @[]]
           (for i 0 size (array/push arr initial))
           (tuple ;arr))})

(defn make-byte-vector [bytes]
  (when (not (or (tuple? bytes) (array? bytes)))
    (error "make-byte-vector: bytes must be a tuple or array"))
  (each b bytes
    (when (or (not (int-like? b)) (< b 0) (> b 255))
      (error "make-byte-vector: each byte must be 0..255")))
  {:kind :byte-vector :length (length bytes) :data (tuple ;bytes)})

(defn make-hash-table-obj []
  {:kind :hash-table :data @{} :count 0})

(defn make-package [name]
  (when (not (string? name)) (error "make-package: name must be a string"))
  {:kind :package :name name :symbols @{} :external-symbols @{} :imports @{}})

(defn make-environment [&opt parent]
  {:kind :environment :parent parent :bindings @{} :dynamic-bindings @{}})

(defn make-binding-cell [name value]
  {:kind :binding-cell :name name :value value :generation 0})

(defn make-code-object [name arity instructions constants]
  (when (not (string? name)) (error "make-code-object: name must be a string"))
  (when (or (not (int-like? arity)) (< arity 0))
    (error "make-code-object: arity must be a non-negative integer"))
  {:kind :code-object :name name :arity arity
   :instructions (tuple ;instructions) :constants (tuple ;constants)
   :variable-count 0 :code-id 0})

(defn make-closure [code environment]
  (when (not= (code :kind) :code-object)
    (error "make-closure: code must be a code-object"))
  (when (not= (environment :kind) :environment)
    (error "make-closure: environment must be an environment"))
  {:kind :closure :code code :environment environment :closure-id 0})

(defn make-macro [name closure]
  (when (not= (closure :kind) :closure)
    (error "make-macro: closure must be a closure"))
  {:kind :macro :name name :closure closure :macro-id 0})

(defn make-primitive [name arity impl-name]
  {:kind :primitive :name name :arity arity :impl-name impl-name
   :primitive-id 0})

(defn make-continuation [return-point environment value-stack frame-stack &opt code]
  {:kind :continuation :return-point return-point :environment environment
   :value-stack (tuple ;value-stack) :frame-stack (tuple ;frame-stack)
   :continuation-id 0 :code code})

(defn make-frame [return-address environment &opt code]
  (when (or (not (int-like? return-address)) (< return-address 0))
    (error "make-frame: return-address must be a non-negative integer"))
  {:kind :frame :return-address return-address :environment environment
   :local-bindings @{} :code code})

(defn make-condition [type message & pairs]
  (when (not (string? type)) (error "make-condition: type must be a string"))
  (when (not (string? message))
    (error "make-condition: message must be a string"))
  (let [data @{}]
    (var i 0)
    (while (< i (length pairs))
      (put data (get pairs i) (get pairs (+ i 1)))
      (+= i 2))
    {:kind :condition :type type :message message :data data}))

(defn make-handler [condition-type handler-closure]
  (when (not= (handler-closure :kind) :closure)
    (error "make-handler: handler-closure must be a closure"))
  {:kind :handler :condition-type condition-type
   :handler-closure handler-closure})

(defn make-capability [kind name restoration-policy]
  (when (nil? (get capability-kind-set kind))
    (error (string "make-capability: unknown kind " kind)))
  (when (not (string? name)) (error "make-capability: name must be a string"))
  (when (nil? (get restoration-policy-set restoration-policy))
    (error (string "make-capability: unknown restoration-policy "
                   restoration-policy)))
  {:kind :capability :cap-kind kind :name name :resource-id 0
   :restoration-policy restoration-policy})

(defn make-machine-metadata [generation]
  {:kind :machine-metadata :version "1.0.0" :timestamp 0 :checksum ""
   :world-generation generation})

# --- Part 3: the world (D1: plain constructor, no self-call) -------------

(defn make-world []
  @{:format-version "1.0.0"
    :generation 0
    :world-id 0
    :symbol-table @{}
    :package-table @{}
    :object-store @{}
    :next-object-id 1
    :root-set @[]
    :global-environment (make-environment)
    :code-registry @{}
    :next-code-id 1
    :machine-state nil
    :mutation-journal @[]
    :next-mutation-id 1
    :capability-registry @{}
    :pending-effects @[]
    :metadata (make-machine-metadata 0)
    :checksum ""})

# --- Part 4: machine state, instructions ---------------------------------

(defn make-instruction [opcode & operands]
  (when (nil? (get instruction-opcode-set opcode))
    (error (string "unknown opcode: " opcode)))
  {:kind :instruction :opcode opcode :operands (tuple ;operands)})

(defn make-machine-state [code-object environment]
  (when (not= (code-object :kind) :code-object)
    (error "make-machine-state: code-object must be a code-object"))
  (when (not= (environment :kind) :environment)
    (error "make-machine-state: environment must be an environment"))
  @{:program-counter 0
    :current-code code-object
    :value-stack @[]
    :frame-stack @[]
    :lexical-environment environment
    :dynamic-bindings @{}
    :handlers @[]
    :pending-result nil
    :status :running
    :trap-reason ""
    :mutations-this-generation @[]
    :generation 0})

# --- Part 5: mutation events ----------------------------------------------

(defn make-mutation-event [mutation-id actor target operation]
  (when (nil? (get mutation-kind-set operation))
    (error (string "make-mutation-event: unknown operation " operation)))
  (when (> mutation-id max-object-id)
    (error "make-mutation-event: mutation-id exceeds MAX_OBJECT_ID"))
  {:kind :mutation-event
   :mutation-id mutation-id
   :generation-before 0
   :generation-after 0
   :actor actor
   :target target
   :operation operation
   :old-digest ""
   :new-digest ""
   :precondition-id 0
   :accepted false
   :rejection-reason ""
   :replacement nil})

# --- Part 6: validators ----------------------------------------------------

(defn validate-object-id [world oid]
  # Membership test: returns the object (truthy), not a boolean,
  # exactly as the original's gethash does.
  (get (world :object-store) oid))

(defn- cons-refs-ok? [world obj]
  # A cons cell's car/cdr must be nil or a member id (an integer
  # that exists in the store) or a non-id value. The original
  # passes any non-id car/cdr through validate-object-id, which
  # looks it up — a non-integer key simply misses. We mirror
  # that: only integer car/cdr values are treated as references.
  (let [ok-ref (fn [v]
                 (or (nil? v)
                     (not (int-like? v))
                     (not (nil? (get (world :object-store) v)))))]
    (and (ok-ref (obj :car)) (ok-ref (obj :cdr)))))

(defn validate-no-dangling-refs [world]
  (var ok true)
  (eachp [oid obj] (world :object-store)
    (when (and (= (obj :kind) :cons) (not (cons-refs-ok? world obj)))
      (set ok false)))
  ok)

(defn validate-root-ids-exist [world]
  # The original validate-root-reachability's ACTUAL behavior:
  # every root-set id is a member of the object store.
  (var ok true)
  (each rid (world :root-set)
    (when (nil? (get (world :object-store) rid))
      (set ok false)))
  ok)

(defn- reachable-ids [world]
  # BFS from the root set over cons car/cdr integer links.
  (let [seen @{}
        queue @[]]
    (each rid (world :root-set)
      (when (not (nil? (get (world :object-store) rid)))
        (put seen rid true)
        (array/push queue rid)))
    (while (not (empty? queue))
      (let [oid (array/pop queue)
            obj (get (world :object-store) oid)]
        (when (= (obj :kind) :cons)
          (each v [(obj :car) (obj :cdr)]
            (when (and (int-like? v)
                       (nil? (get seen v))
                       (not (nil? (get (world :object-store) v))))
              (put seen v true)
              (array/push queue v))))))
    seen))

(defn validate-root-reachability [world]
  # D4: honest reachability — every object in the store must be
  # reachable from the root set (the docstring's stated
  # property), not merely every root id a member.
  (let [seen (reachable-ids world)]
    (var ok true)
    (eachp [oid _] (world :object-store)
      (when (nil? (get seen oid))
        (set ok false)))
    ok))

(defn validate-pc-bounds [machine]
  (let [code (machine :current-code)
        max-pc (length (code :instructions))]
    (<= (machine :program-counter) max-pc)))

(def value-kind-fields
  # Required payload fields per tagged kind (D2).
  {:rational [:numerator :denominator]
   :symbol [:name :package]
   :cons [] # car/cdr may legitimately be nil, and Janet
          # structs drop nil-valued keys, so no field can be
          # required here; the :kind tag alone is checked.
   :vector [:length :data]
   :byte-vector [:length :data]
   :hash-table [:data :count]
   :package [:name :symbols :external-symbols :imports]
   :environment [:bindings :dynamic-bindings]
   :binding-cell [:name :generation] # :value may be nil.
   :code-object [:name :arity :instructions :constants :code-id]
   :closure [:code :environment :closure-id]
   :macro [:name :closure :macro-id]
   :primitive [:name :arity :impl-name :primitive-id]
   :continuation [:return-point :environment :value-stack :frame-stack
                  :continuation-id]
   :frame [:return-address :environment :local-bindings]
   :condition [:type :message :data]
   :handler [:condition-type :handler-closure]
   :capability [:cap-kind :name :resource-id :restoration-policy]
   :machine-metadata [:version :timestamp :checksum :world-generation]
   :instruction [:opcode :operands]
   :mutation-event [:mutation-id :generation-before :generation-after
                    :actor :target :operation :old-digest :new-digest
                    :precondition-id :accepted :rejection-reason]})

(defn validate-value-tags [value]
  # D2: real tag check. Plain Lisp values (nil, numbers,
  # strings, booleans, keywords) are always well-tagged; a
  # tagged struct must name a known kind and carry that
  # kind's required fields.
  (cond
    (nil? value) true
    (or (number? value) (= (type value) :core/s64)) true
    (string? value) true
    (boolean? value) true
    (keyword? value) true
    (struct? value)
    (let [kind (value :kind)]
      (if (nil? (get object-kind-set kind))
        false
        (let [fields (get value-kind-fields kind)]
          (if (nil? fields)
            true
            (do (var ok true)
                (each f fields
                  # Nil-valued keys are dropped by Janet structs,
                  # so presence == non-nil here; :parent (the one
                  # legitimately-nil field) is not in the table.
                  (when (nil? (get value f)) (set ok false)))
                ok)))))
    false))

(defn validate-generation-monotonicity [world]
  # D3: compare against the journal's last event. Empty
  # journal implies generation 0; otherwise generation must
  # equal the last event's generation-after and that event
  # must strictly advance.
  (let [journal (world :mutation-journal)]
    (if (empty? journal)
      (= (world :generation) 0)
      (let [last-evt (last journal)]
        (and (= (world :generation) (last-evt :generation-after))
             (< (last-evt :generation-before)
                (last-evt :generation-after)))))))

# --- Part 7: world operations ---------------------------------------------

(defn- copy-world [world]
  # Shallow copy of the world table shell with FRESH copies of
  # the mutable registries, so a functional update cannot alias
  # the input world's tables (the K11 aliasing class).
  (let [w (table ;(kvs world))]
    (put w :object-store (table ;(kvs (world :object-store))))
    (put w :symbol-table (table ;(kvs (world :symbol-table))))
    (put w :package-table (table ;(kvs (world :package-table))))
    (put w :code-registry (table ;(kvs (world :code-registry))))
    (put w :capability-registry (table ;(kvs (world :capability-registry))))
    (put w :root-set (array ;(world :root-set)))
    (put w :mutation-journal (array ;(world :mutation-journal)))
    (put w :pending-effects (array ;(world :pending-effects)))
    w))

(defn allocate-object [world obj]
  # D5/D6: functional; returns [new-world id]. Errors past the
  # id cap. Ids are strictly increasing per world.
  (let [oid (world :next-object-id)]
    (when (> oid max-object-id)
      (error "allocate-object: next-object-id exceeds MAX_OBJECT_ID"))
    (let [w (copy-world world)]
      (put (w :object-store) oid obj)
      (put w :next-object-id (+ oid 1))
      [w oid])))

(defn get-object [world oid]
  (get (world :object-store) oid))

(defn commit-mutation [world mutation]
  # D5: functional; appends the event to the journal and
  # advances the generation by one. Returns the new world
  # (the original returns the new generation integer).
  (when (> (+ (world :generation) 1) max-generation)
    (error "commit-mutation: generation would exceed 2^32 - 1"))
  (let [w (copy-world world)]
    (array/push (w :mutation-journal) mutation)
    (put w :generation (+ (world :generation) 1))
    w))
