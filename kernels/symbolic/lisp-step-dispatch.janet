# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The step function is a total deterministic function on (state, input) - step(s, i) = step(s, i): the same state and input always yield the same next state, world, and result.

# kernels/symbolic/lisp-step-dispatch.janet — K112: Lisp
# machine step dispatch + run loop (the VM core).
#
# Native Janet synthesis of the original:
#   skclisp-formal/runtime/machine-architecture.lisp
#     (step-result constructors, 30 exec-* opcodes,
#     step-machine, run-machine, frame-discipline
#     validators)
#   skclisp-formal/runtime/world-reconstruction.lisp
#     (machine-state / instruction / world types)
# See audit/kernels.md K112.
#
# Contracts: a machine-state is a K114 table (pc, code,
# value-stack, frame-stack, env, handlers, status,
# generation). step-machine takes [machine world] and
# returns a step-result struct {:kind :next-state :world
# :observable :effect-request :result-value :error-code
# :error-message}; the :world is the world after the step
# (functional — the input world is never mutated).
# run-machine takes [initial-state world max-steps] and
# returns {:final-result :final-state :step-count
# :observables :status :world} with :status in :halted
# :trapped :fuel-exhausted.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. TRAPPED ARGUMENT ORDER FIXED. Every call site in
#      the original passes (trapped machine code message)
#      — the machine struct lands in the error-code slot
#      and the check-type on error-code signals (audit
#      K112 point 5). The Janet trapped takes (code
#      message state) in the correct order; trap codes
#      1/2/3/255 and the per-executor codes 4–29 are kept.
#  D2. HALTED/TRAPPED FINAL-STATE FIXED. The original's
#      run-machine discards the step-result's next-state
#      and returns the PRE-step state with the status
#      stamped on it (audit K112 point 3). The Janet
#      run-machine returns the result's next-state with
#      the status set.
#  D3. FUEL EXHAUSTION IS EXPLICIT. The original stops
#      silently at max-steps with no marker (audit K112
#      point 3). The Janet run-machine returns :status
#      :fuel-exhausted when the loop ends on fuel.
#  D4. DEEP COPY PER STEP. The original's copy-machine-
#      state / copy-environment are shallow (the value-
#      stack vector and the env bindings table are shared),
#      so exec-bind mutates the caller's environment and
#      pushes mutate the caller's stack (audit K112 point
#      4). The Janet copy gives every step fresh stack /
#      frame / handler / mutation arrays and a fresh env
#      bindings table; a step cannot alias-mutate its
#      input. The env parent chain is shared (read-only).
#  D5. exec-pop USES array/pop, not the original's subseq
#      copy of the whole stack on every pop (audit K112
#      point 11).
#  D6. exec-make-closure PRESERVED AS WRITTEN. It
#      check-types code-id but never uses it, building a
#      closure over a FRESH EMPTY code object. Calling
#      such a closure switches to empty code and halts
#      with nil on the next step. Documented with a test;
#      the call/return path is exercised with a closure
#      built directly over real code.
#  D7. exec-call / exec-tail-call DROP THE ARGUMENTS, as
#      written: the new value stack is truncated to the
#      closure index, so the callee starts with an empty
#      stack. Documented with a test.
#  D8. exec-jump-if-false PEEKS, as written: the condition
#      stays on the stack in both branches.
#  D9. exec-setcar / exec-setcdr / exec-patch-code /
#      exec-rewrite-dispatch pass 'setcar / 'setcdr /
#      'patch-code / 'rewrite-dispatch as the mutation
#      operation, but none of those is in the mutation-
#      kind type — make-mutation-event's check-type
#      signals. The Janet port maps them to the valid
#      kinds :replace-object / :patch-code-range /
#      :rewrite-dispatch-entry.
#  D10. exec-patch-code's LOOP-VARIABLE SHADOWING is
#       fixed. The original's loop binds new-instr over
#       the patch list, shadowing the copied instruction
#       vector, so (aref new-instr ...) runs on an
#       instruction struct and signals for any non-empty
#       patch. The Janet version patches the copied
#       vector directly.
#  D11. exec-commit-generation does NOT clear
#       mutations-this-generation afterwards, as written:
#       a second commit re-pushes the same events.
#  D12. exec-rollback-generation only changes the
#       machine's generation field, as written — it does
#       not replay the world.
#  D13. LEAN BOUNDS AS PRE-STEP PREDICATES. valid-state?
#       checks stack <= 256, heap (object-store size) <=
#       4096, generation < 2^32 (audit K112 point 13);
#       step-machine traps code 30 "invalid state" when
#       they fail.
#  D14. MISSING OPERANDS raise a named error ("missing
#       operand for <opcode>"); the original signals a
#       host aref bounds error. Operand arity is checked
#       in step-machine before dispatch.
#  D15. LOOKUP READS ONLY THE CURRENT ENVIRONMENT, as
#       written — no parent-chain walk — and a nil-valued
#       binding reads as unbound (gethash returns nil for
#       both). Documented with tests.
#  D16. Digests on the setcar/setcdr/patch-code/
#       rewrite-dispatch mutation events are SHA-256 hex
#       of the canonical encoding (K113's object-digest),
#       not the original's printed strings.
#  D17. RETURN / RESTORE RESUME THE CALLER'S CODE. The
#       original's frame records only return-address +
#       environment, and exec-return restores only those —
#       the machine keeps running the CALLEE's code at the
#       caller's pc, so the caller never resumes (a call
#       that returns into a shorter callee then halts with
#       nil via the pc-out-of-range branch). The Janet
#       frame/continuation carry an optional :code slot
#       (K114 D11): exec-call / exec-push-frame store the
#       caller's code, exec-return restores it, and
#       exec-capture/restore-continuation do the same.
#       Frames built without a code keep the original
#       behavior (the current code is left alone).

(import ../memory/world-construction :as wc)
(import ../memory/mutation-gate-journal :as gate)

# --- Part 1: step results ----------------------------------------------------

(def step-result-kinds [:stepped :emitted :requested :halted :trapped])

(defn stepped [next-state &opt world]
  {:kind :stepped :next-state next-state :world world
   :observable nil :effect-request nil :result-value nil
   :error-code nil :error-message ""})

(defn emitted [observable next-state &opt world]
  {:kind :emitted :next-state next-state :world world
   :observable observable :effect-request nil :result-value nil
   :error-code nil :error-message ""})

(defn requested [effect-request next-state &opt world]
  {:kind :requested :next-state next-state :world world
   :observable nil :effect-request effect-request :result-value nil
   :error-code nil :error-message ""})

(defn halted [result-value final-state &opt world]
  {:kind :halted :next-state final-state :world world
   :observable nil :effect-request nil :result-value result-value
   :error-code nil :error-message ""})

(defn trapped [error-code error-message final-state &opt world]
  # D1: correct argument order (code, message, state).
  (when (or (not (int? error-code)) (< error-code 0) (> error-code 255))
    (error "trapped: error-code must be an integer 0..255"))
  (when (not (string? error-message))
    (error "trapped: error-message must be a string"))
  {:kind :trapped :next-state final-state :world world
   :observable nil :effect-request nil :result-value nil
   :error-code error-code :error-message error-message})

# --- machine copying (D4) -----------------------------------------------------

(defn- copy-environment [env]
  (struct ;(kvs env)
          :bindings (table ;(kvs (env :bindings)))
          :dynamic-bindings (table ;(kvs (env :dynamic-bindings)))))

(defn copy-machine-state [machine]
  (let [m (table ;(kvs machine))]
    (put m :value-stack (array ;(machine :value-stack)))
    (put m :frame-stack (array ;(machine :frame-stack)))
    (put m :handlers (array ;(machine :handlers)))
    (put m :mutations-this-generation
         (array ;(machine :mutations-this-generation)))
    (put m :dynamic-bindings (table ;(kvs (machine :dynamic-bindings))))
    (put m :lexical-environment
         (copy-environment (machine :lexical-environment)))
    m))

(defn- bumped [machine]
  # Copy the machine and advance pc by 1.
  (let [m (copy-machine-state machine)]
    (put m :program-counter (+ (machine :program-counter) 1))
    m))

(defn- push-onto [machine value]
  # Copy the machine, push a value, advance pc.
  (let [m (bumped machine)]
    (array/push (m :value-stack) value)
    m))

(defn- check-int-operand [v name]
  (when (or (nil? v) (not (or (int? v) (= (type v) :core/s64))))
    (error (string "operand " name " must be an integer")))
  (when (< v 0)
    (error (string "operand " name " must be non-negative"))))

# --- Part 2: executors ---------------------------------------------------------

(defn exec-const [machine constant-index]
  (check-int-operand constant-index "constant-index")
  (let [code (machine :current-code)
        constants (code :constants)]
    (if (>= constant-index (length constants))
      (trapped 1 "constant index out of range" machine)
      (stepped (push-onto machine (get constants constant-index))))))

(defn exec-lookup [machine symbol-name]
  (when (not (string? symbol-name))
    (error "exec-lookup: symbol must be a string"))
  (let [env (machine :lexical-environment)
        value (get (env :bindings) symbol-name)]
    # D15: current env only; a nil value reads as unbound.
    (if value
      (stepped (push-onto machine value))
      (trapped 2 (string "unbound variable: " symbol-name) machine))))

(defn exec-bind [machine symbol-name value]
  (when (not (string? symbol-name))
    (error "exec-bind: symbol must be a string"))
  (let [m (bumped machine)]
    (put ((m :lexical-environment) :bindings) symbol-name value)
    (stepped m)))

(defn exec-push [machine value]
  (stepped (push-onto machine value)))

(defn exec-pop [machine]
  # D5: array/pop, not a subseq copy of the whole stack.
  (let [stack (machine :value-stack)]
    (if (empty? stack)
      (trapped 3 "stack underflow on POP" machine)
      (let [m (bumped machine)]
        (array/pop (m :value-stack))
        (stepped m)))))

(defn exec-cons [machine world]
  (let [stack (machine :value-stack)]
    (if (< (length stack) 2)
      (trapped 4 "stack underflow on CONS (need 2 values)" machine world)
      (let [cdr (last stack)
            car (get stack (- (length stack) 2))
            cell (wc/make-cons car cdr)
            [w2 oid] (wc/allocate-object world cell)
            m (bumped machine)]
        (array/pop (m :value-stack))
        (array/pop (m :value-stack))
        (array/push (m :value-stack) oid)
        (stepped m w2)))))

(defn exec-car [machine world]
  (let [stack (machine :value-stack)]
    (if (empty? stack)
      (trapped 5 "stack underflow on CAR" machine world)
      (let [oid (last stack)
            obj (wc/get-object world oid)]
        (if (not (and (struct? obj) (= (obj :kind) :cons)))
          (trapped 6 "CAR applied to non-cons" machine world)
          (let [m (bumped machine)]
            (array/pop (m :value-stack))
            (array/push (m :value-stack) (obj :car))
            (stepped m world)))))))

(defn exec-cdr [machine world]
  (let [stack (machine :value-stack)]
    (if (empty? stack)
      (trapped 7 "stack underflow on CDR" machine world)
      (let [oid (last stack)
            obj (wc/get-object world oid)]
        (if (not (and (struct? obj) (= (obj :kind) :cons)))
          (trapped 8 "CDR applied to non-cons" machine world)
          (let [m (bumped machine)]
            (array/pop (m :value-stack))
            (array/push (m :value-stack) (obj :cdr))
            (stepped m world)))))))

(defn- setcar-setcdr [machine world mutation-id which new-val]
  (let [stack (machine :value-stack)]
    (if (< (length stack) 2)
      (trapped (if (= which :car) 9 11)
               (string "stack underflow on "
                       (if (= which :car) "SETCAR" "SETCDR")
                       " (need 2 values)")
               machine world)
      (let [oid (get stack (- (length stack) 2))
            obj (wc/get-object world oid)]
        (if (not (and (struct? obj) (= (obj :kind) :cons)))
          (trapped (if (= which :car) 10 12)
                   (string (if (= which :car) "SETCAR" "SETCDR")
                           " on non-cons")
                   machine world)
          (let [old-val (obj which)
                new-cons (struct ;(kvs obj) which new-val)
                # Functional update: copy the world shell and
                # the object store, write the new cell over the
                # SAME id (no fresh allocation is consumed).
                w2 (let [c (table ;(kvs world))]
                     (put c :object-store
                          (table ;(kvs (world :object-store))))
                     (put (c :object-store) oid new-cons)
                     c)
                event (struct
                        ;(kvs (wc/make-mutation-event
                               mutation-id 0 oid :replace-object))
                        :old-digest (gate/object-digest old-val)
                        :new-digest (gate/object-digest new-val)
                        :accepted true)
                m (bumped machine)]
            (array/pop (m :value-stack))
            (array/pop (m :value-stack))
            (array/push (m :mutations-this-generation) event)
            (stepped m w2)))))))

(defn exec-setcar [machine world mutation-id]
  (check-int-operand mutation-id "mutation-id")
  (let [stack (machine :value-stack)]
    (if (< (length stack) 2)
      (trapped 9 "stack underflow on SETCAR (need 2 values)" machine world)
      (setcar-setcdr machine world mutation-id :car (last stack)))))

(defn exec-setcdr [machine world mutation-id]
  (check-int-operand mutation-id "mutation-id")
  (let [stack (machine :value-stack)]
    (if (< (length stack) 2)
      (trapped 11 "stack underflow on SETCDR (need 2 values)" machine world)
      (setcar-setcdr machine world mutation-id :cdr (last stack)))))

(defn exec-make-closure [machine code-id]
  # D6: preserved as written — code-id is check-typed and
  # never used; the closure wraps a fresh EMPTY code object.
  (check-int-operand code-id "code-id")
  (let [env (machine :lexical-environment)
        code (wc/make-code-object "closure" 0 [] [])
        closure-obj (wc/make-closure code env)]
    (stepped (push-onto machine closure-obj))))

(defn exec-call [machine arity]
  (check-int-operand arity "arity")
  (let [stack (machine :value-stack)]
    (if (< (length stack) (+ arity 1))
      (trapped 13 "stack underflow on CALL" machine)
      (let [closure-index (- (length stack) arity 1)
            closure (get stack closure-index)
            return-address (+ (machine :program-counter) 1)
            frame (wc/make-frame return-address
                                 (machine :lexical-environment)
                                 (machine :current-code))]
        (if (not (and (struct? closure) (= (closure :kind) :closure)))
          (trapped 14 "CALL on non-closure" machine)
          (let [m (copy-machine-state machine)]
            (array/push (m :frame-stack) frame)
            # D7: the value stack is truncated to the closure
            # index — the closure AND its arguments are dropped.
            (put m :value-stack (array ;(array/slice stack 0 closure-index)))
            (put m :lexical-environment (closure :environment))
            (put m :current-code (closure :code))
            (put m :program-counter 0)
            (stepped m)))))))

(defn exec-tail-call [machine arity]
  (check-int-operand arity "arity")
  (let [stack (machine :value-stack)]
    (if (< (length stack) (+ arity 1))
      (trapped 15 "stack underflow on TAIL-CALL" machine)
      (let [closure-index (- (length stack) arity 1)
            closure (get stack closure-index)]
        (if (not (and (struct? closure) (= (closure :kind) :closure)))
          (trapped 16 "TAIL-CALL on non-closure" machine)
          (let [m (copy-machine-state machine)]
            # D7: arguments dropped, as in exec-call.
            (put m :value-stack (array ;(array/slice stack 0 closure-index)))
            (put m :lexical-environment (closure :environment))
            (put m :current-code (closure :code))
            (put m :program-counter 0)
            (stepped m)))))))

(defn exec-return [machine]
  (let [frame-stack (machine :frame-stack)]
    (if (empty? frame-stack)
      (let [result (if (> (length (machine :value-stack)) 0)
                     (last (machine :value-stack))
                     nil)]
        (halted result machine))
      (let [frame (last frame-stack)
            m (copy-machine-state machine)]
        (array/pop (m :frame-stack))
        (put m :lexical-environment (frame :environment))
        # D17: restore the caller's code too (see header).
        (when (frame :code)
          (put m :current-code (frame :code)))
        (put m :program-counter (frame :return-address))
        (stepped m)))))

(defn exec-jump [machine target-address]
  (check-int-operand target-address "target-address")
  (let [code (machine :current-code)
        max-pc (length (code :instructions))]
    (if (>= target-address max-pc)
      (trapped 17 "jump address out of range" machine)
      (let [m (copy-machine-state machine)]
        (put m :program-counter target-address)
        (stepped m)))))

(defn exec-jump-if-false [machine target-address]
  (check-int-operand target-address "target-address")
  (let [stack (machine :value-stack)]
    (if (empty? stack)
      (trapped 18 "stack underflow on JUMP-IF-FALSE" machine)
      (let [condition (last stack)]
        # D8: the condition is PEEKED, not popped.
        (if (not condition)
          (let [code (machine :current-code)
                max-pc (length (code :instructions))]
            (if (>= target-address max-pc)
              (trapped 19 "jump address out of range" machine)
              (let [m (copy-machine-state machine)]
                (put m :program-counter target-address)
                (stepped m))))
          (stepped (bumped machine)))))))

(defn exec-push-frame [machine]
  (let [return-address (+ (machine :program-counter) 1)
        frame (wc/make-frame return-address
                             (machine :lexical-environment)
                             (machine :current-code))
        m (bumped machine)]
    (array/push (m :frame-stack) frame)
    (stepped m)))

(defn exec-pop-frame [machine]
  (let [frame-stack (machine :frame-stack)]
    (if (empty? frame-stack)
      (trapped 20 "frame stack underflow on POP-FRAME" machine)
      (let [m (bumped machine)]
        (array/pop (m :frame-stack))
        (stepped m)))))

(defn exec-capture-continuation [machine world]
  (let [cont (wc/make-continuation
               (machine :program-counter)
               (machine :lexical-environment)
               (machine :value-stack)
               (machine :frame-stack)
               (machine :current-code))
        [w2 oid] (wc/allocate-object world cont)]
    (stepped (push-onto machine oid) w2)))

(defn exec-restore-continuation [machine world]
  (let [stack (machine :value-stack)]
    (if (empty? stack)
      (trapped 21 "stack underflow on RESTORE-CONTINUATION" machine world)
      (let [oid (last stack)
            obj (wc/get-object world oid)]
        (if (not (and (struct? obj) (= (obj :kind) :continuation)))
          (trapped 22 "RESTORE-CONTINUATION on non-continuation"
                   machine world)
          (let [m (copy-machine-state machine)]
            (put m :program-counter (obj :return-point))
            (put m :lexical-environment (obj :environment))
            # D17: restore the captured code too (see header).
            (when (obj :code)
              (put m :current-code (obj :code)))
            (put m :value-stack (array ;(obj :value-stack)))
            (put m :frame-stack (array ;(obj :frame-stack)))
            (stepped m world)))))))

(defn exec-raise [machine world]
  (let [stack (machine :value-stack)]
    (if (empty? stack)
      (trapped 23 "stack underflow on RAISE" machine world)
      (let [condition (last stack)]
        (if (and (struct? condition) (= (condition :kind) :condition))
          (trapped 24 (condition :message) machine world)
          (trapped 25 (string condition) machine world))))))

(defn exec-install-handler [machine handler]
  (when (not (and (struct? handler) (= (handler :kind) :handler)))
    (error "exec-install-handler: handler must be a handler struct"))
  (let [m (bumped machine)]
    (array/push (m :handlers) handler)
    (stepped m)))

(defn exec-remove-handler [machine]
  (let [handlers (machine :handlers)]
    (if (empty? handlers)
      (trapped 26 "handler stack underflow on REMOVE-HANDLER" machine)
      (let [m (bumped machine)]
        (array/pop (m :handlers))
        (stepped m)))))

(defn exec-request-effect [machine effect]
  (requested effect (bumped machine) nil))

(defn exec-patch-code [machine start-addr new-instructions world mutation-id]
  (check-int-operand start-addr "start-addr")
  (check-int-operand mutation-id "mutation-id")
  (let [code (machine :current-code)
        instructions (code :instructions)
        end-addr (+ start-addr (length new-instructions))]
    (if (> end-addr (length instructions))
      (trapped 27 "patch range out of bounds" machine world)
      (let [old-digest (gate/object-digest
                         (array/slice instructions start-addr end-addr))
            # D10: patch the copied vector directly.
            new-instr (array ;instructions)]
        (var i 0)
        (each ni new-instructions
          (put new-instr (+ start-addr i) ni)
          (++ i))
        (let [new-code (struct ;(kvs code)
                               :instructions (tuple ;new-instr))
              new-digest (gate/object-digest
                           (array/slice new-instr start-addr end-addr))
              event (struct
                      ;(kvs (wc/make-mutation-event
                             mutation-id 0 0 :patch-code-range))
                      :old-digest old-digest
                      :new-digest new-digest
                      :accepted true)
              m (bumped machine)]
          (put m :current-code new-code)
          (array/push (m :mutations-this-generation) event)
          (stepped m world))))))

(defn exec-define-code [machine code-object world]
  (when (not (and (struct? code-object)
                  (= (code-object :kind) :code-object)))
    (error "exec-define-code: code-object must be a code-object"))
  (let [code-id (world :next-code-id)
        w2 (let [c (table ;(kvs world))]
             (put c :code-registry (table ;(kvs (world :code-registry))))
             (put (c :code-registry) code-id code-object)
             (put c :next-code-id (+ code-id 1))
             c)
        m (bumped machine)]
    (stepped m w2)))

(defn exec-replace-function [machine symbol-name new-closure]
  (when (not (string? symbol-name))
    (error "exec-replace-function: symbol must be a string"))
  (when (not (and (struct? new-closure)
                  (= (new-closure :kind) :closure)))
    (error "exec-replace-function: new-closure must be a closure"))
  (let [m (bumped machine)]
    (put ((m :lexical-environment) :bindings) symbol-name new-closure)
    (stepped m)))

(defn exec-rewrite-dispatch [machine table-id key new-value world mutation-id]
  (check-int-operand table-id "table-id")
  (check-int-operand mutation-id "mutation-id")
  (let [table-obj (wc/get-object world table-id)]
    (if (not (and (struct? table-obj) (= (table-obj :kind) :hash-table)))
      (trapped 28 "REWRITE-DISPATCH on non-table" machine world)
      (let [old-value (get (table-obj :data) key)
            new-data (table ;(kvs (table-obj :data)))
            _ (put new-data key new-value)
            new-table (struct ;(kvs table-obj)
                              :data new-data
                              :count (+ (table-obj :count) 1))
            w2 (let [c (table ;(kvs world))]
                 (put c :object-store
                      (table ;(kvs (world :object-store))))
                 (put (c :object-store) table-id new-table)
                 c)
            event (struct
                    ;(kvs (wc/make-mutation-event
                           mutation-id 0 table-id
                           :rewrite-dispatch-entry))
                    :old-digest (gate/object-digest old-value)
                    :new-digest (gate/object-digest new-value)
                    :accepted true)
            m (bumped machine)]
        (array/push (m :mutations-this-generation) event)
        (stepped m w2)))))

(defn exec-commit-generation [machine world]
  (let [mutations (machine :mutations-this-generation)
        w2 (let [c (table ;(kvs world))]
             (put c :mutation-journal (array ;(world :mutation-journal)))
             (each mut mutations
               (array/push (c :mutation-journal) mut))
             (put c :generation (+ (world :generation) 1))
             c)
        m (bumped machine)]
    # D11: mutations-this-generation is NOT cleared.
    (put m :generation (w2 :generation))
    (stepped m w2)))

(defn exec-rollback-generation [machine target-generation world]
  (check-int-operand target-generation "target-generation")
  (if (>= target-generation (world :generation))
    (trapped 29 "rollback target generation not committed" machine world)
    (let [m (bumped machine)]
      # D12: only the machine's generation field changes.
      (put m :generation target-generation)
      (stepped m world))))

(defn exec-halt [machine]
  (let [stack (machine :value-stack)
        result (if (> (length stack) 0) (last stack) nil)]
    (halted result machine)))

# --- Part 3: step dispatch -----------------------------------------------------

(def opcode-arity
  {:const 1 :lookup 1 :bind 2 :push 1 :pop 0 :cons 0 :car 0 :cdr 0
   :setcar 1 :setcdr 1 :make-closure 1 :call 1 :tail-call 1 :return 0
   :jump 1 :jump-if-false 1 :push-frame 0 :pop-frame 0
   :capture-continuation 0 :restore-continuation 0 :raise 0
   :install-handler 1 :remove-handler 0 :request-effect 1
   :patch-code 3 :define-code 1 :replace-function 2
   :rewrite-dispatch 4 :commit-generation 0 :rollback-generation 1
   :halt 0})

(defn valid-state? [machine world]
  # D13: Lean isValidState bounds as pre-step predicates.
  (and (<= (length (machine :value-stack)) 256)
       (<= (length (world :object-store)) 4096)
       (< (machine :generation) 4294967296)))

(defn step-machine [machine world]
  (if (not (valid-state? machine world))
    (trapped 30 "invalid state: bounds violated" machine world)
    (let [code (machine :current-code)
          instructions (code :instructions)
          pc (machine :program-counter)]
      (if (>= pc (length instructions))
        (halted nil machine world)
        (let [instr (get instructions pc)
              opcode (instr :opcode)
              operands (instr :operands)]
          # D14: operand arity is checked before dispatch.
          (when (< (length operands) (get opcode-arity opcode 0))
            (error (string "missing operand for " opcode)))
        (cond
          (= opcode :const) (exec-const machine (get operands 0))
          (= opcode :lookup) (exec-lookup machine (get operands 0))
          (= opcode :bind) (exec-bind machine (get operands 0) (get operands 1))
          (= opcode :push) (exec-push machine (get operands 0))
          (= opcode :pop) (exec-pop machine)
          (= opcode :cons) (exec-cons machine world)
          (= opcode :car) (exec-car machine world)
          (= opcode :cdr) (exec-cdr machine world)
          (= opcode :setcar) (exec-setcar machine world (get operands 0))
          (= opcode :setcdr) (exec-setcdr machine world (get operands 0))
          (= opcode :make-closure) (exec-make-closure machine (get operands 0))
          (= opcode :call) (exec-call machine (get operands 0))
          (= opcode :tail-call) (exec-tail-call machine (get operands 0))
          (= opcode :return) (exec-return machine)
          (= opcode :jump) (exec-jump machine (get operands 0))
          (= opcode :jump-if-false) (exec-jump-if-false machine (get operands 0))
          (= opcode :push-frame) (exec-push-frame machine)
          (= opcode :pop-frame) (exec-pop-frame machine)
          (= opcode :capture-continuation) (exec-capture-continuation machine world)
          (= opcode :restore-continuation) (exec-restore-continuation machine world)
          (= opcode :raise) (exec-raise machine world)
          (= opcode :install-handler) (exec-install-handler machine (get operands 0))
          (= opcode :remove-handler) (exec-remove-handler machine)
          (= opcode :request-effect) (exec-request-effect machine (get operands 0))
          (= opcode :patch-code)
          (exec-patch-code machine (get operands 0) (get operands 1)
                           world (get operands 2))
          (= opcode :define-code) (exec-define-code machine (get operands 0) world)
          (= opcode :replace-function)
          (exec-replace-function machine (get operands 0) (get operands 1))
          (= opcode :rewrite-dispatch)
          (exec-rewrite-dispatch machine (get operands 0) (get operands 1)
                                 (get operands 2) world (get operands 3))
          (= opcode :commit-generation) (exec-commit-generation machine world)
          (= opcode :rollback-generation)
          (exec-rollback-generation machine (get operands 0) world)
          (= opcode :halt) (exec-halt machine)
          (trapped 255 (string "unknown opcode: " opcode) machine world)))))))

# --- Part 4: run loop ------------------------------------------------------------

(defn run-machine [initial-state world max-steps]
  (when (or (not (int? max-steps)) (< max-steps 1))
    (error "run-machine: max-steps must be an integer >= 1"))
  (var state initial-state)
  (var cur-world world)
  (var step-count 0)
  (var observables @[])
  (var final-result nil)
  (var status :running)
  (while (and (< step-count max-steps) (= (state :status) :running))
    (let [result (step-machine state cur-world)]
      (++ step-count)
      (when (result :world)
        (set cur-world (result :world)))
      (cond
        (= (result :kind) :stepped)
        (set state (result :next-state))

        (= (result :kind) :emitted)
        (do (array/push observables (result :observable))
            (set state (result :next-state)))

        (= (result :kind) :requested)
        # The original continues with a dummy response.
        (set state (result :next-state))

        (= (result :kind) :halted)
        (do (set final-result (result :result-value))
            # D2: the result's next-state, not the pre-step one.
            (set state (let [s (table ;(kvs (result :next-state)))]
                         (put s :status :halted)
                         s))
            (set status :halted))

        (= (result :kind) :trapped)
        (do (set final-result (result :error-message))
            # D2: the result's next-state, not the pre-step one.
            (set state (let [s (table ;(kvs (result :next-state)))]
                         (put s :status :trapped)
                         (put s :trap-reason (result :error-message))
                         s))
            (set status :trapped)))))
  # D3: fuel exhaustion is an explicit status.
  (when (and (= status :running) (= step-count max-steps))
    (set status :fuel-exhausted))
  {:final-result final-result
   :final-state state
   :step-count step-count
   :observables (tuple ;observables)
   :status status
   :world cur-world})

# --- Part 5: invariant properties -------------------------------------------------

(defn validate-frame-discipline [machine]
  (var ok true)
  (each f (machine :frame-stack)
    (when (not (and (struct? f) (= (f :kind) :frame)))
      (set ok false)))
  ok)

(defn validate-no-host-recursion [machine]
  # Architectural guarantee: explicit state manipulation only.
  true)

(defn validate-pc-valid [machine]
  (let [code (machine :current-code)
        max-pc (length (code :instructions))]
    (<= (machine :program-counter) max-pc)))
