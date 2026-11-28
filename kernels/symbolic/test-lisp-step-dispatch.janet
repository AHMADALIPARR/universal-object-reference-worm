# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/symbolic/test-lisp-step-dispatch.janet —
# reference equivalence tests for K112 (Lisp machine
# step dispatch + run loop).
#
# References:
#  R1 — skclisp-formal/runtime/machine-architecture.lisp:
#       step-result constructors, 30 exec-* opcodes,
#       step-machine, run-machine, frame validators.
#  R2 — janet/lisp-machine.janet (K1): machine-eval!
#       over the Clojure Lisp machine.
#  R3 — kernels/symbolic/lisp-machine-rs.janet (K51):
#       rs-eval-str over the Rust tree-walking evaluator.
#  R4 — kernels/symbolic/lisp-machine-compose.janet (K81):
#       eval-str / display over the composed machine.
#
# Run: janet test-lisp-step-dispatch.janet (from kernels/symbolic/).

(import ./lisp-step-dispatch :as vm)
(import ../memory/world-construction :as wc)
(import ../../janet/lisp-machine :as k1)
(import ./lisp-machine-rs :as k51)
(import ./lisp-machine-compose :as k81)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

# --- test helpers -------------------------------------------------------------

(defn prog [instrs &opt consts]
  (wc/make-code-object "test" 0 instrs (or consts [])))

(defn fresh-machine [code]
  (wc/make-machine-state code (wc/make-environment)))

(defn fresh-world [] (wc/make-world))

(defn run-prog [instrs max-steps &opt consts]
  (let [code (prog instrs consts)
        m (fresh-machine code)
        w (fresh-world)]
    (vm/run-machine m w (or max-steps 100))))

(defn to-int [v]
  # int/s64 vs plain int: coerce for comparison.
  (if (= (type v) :core/s64) (scan-number (string v)) v))

(defn word->plain [w]
  # K1/K51/K81 tagged words -> plain Janet values.
  (cond
    (= (w :tag) :int) (to-int (w :val))
    (= (w :tag) :nil) nil
    (= (w :tag) :bool) (w :val)
    (= (w :tag) :cons) [(word->plain (w :car)) (word->plain (w :cdr))]
    (error (string "word->plain: unhandled tag " (w :tag)))))

(defn resolve-value [world v]
  # A K112 stack value -> plain value, resolving cons oids
  # through the world (a cons resolves to a [car cdr] pair).
  (if (and (int? v) (not (nil? (wc/get-object world v))))
    (let [obj (wc/get-object world v)]
      (if (= (obj :kind) :cons)
        [(resolve-value world (obj :car))
         (resolve-value world (obj :cdr))]
        v))
    v))

(defn main [& args]
  # --- step-result constructors (R1 Part 1) ---
  (let [m (fresh-machine (prog []))
        s1 (vm/stepped m)
        s2 (vm/halted 42 m)
        s3 (vm/trapped 3 "underflow" m)]
    (check "ctor-stepped-kind" (s1 :kind) :stepped)
    (check "ctor-halted-value" (s2 :result-value) 42)
    (check "ctor-trapped-code" (s3 :error-code) 3)
    (check "ctor-trapped-msg" (s3 :error-message) "underflow")
    (check-err "trapped-code-range"
               (fn [] (vm/trapped 300 "x" m)) "0..255")
    (check-err "trapped-code-negative"
               (fn [] (vm/trapped -1 "x" m)) "0..255"))

  # --- CONST / PUSH / POP / HALT ---
  (let [r (run-prog [(wc/make-instruction :const 0)
                     (wc/make-instruction :const 1)
                     (wc/make-instruction :halt)] 10 ["a" "b"])]
    (check "const-halt-status" (r :status) :halted)
    (check "const-halt-result" (r :final-result) "b")
    (check "const-steps" (r :step-count) 3)
    (check "const-stack" (tuple ;((r :final-state) :value-stack)) ["a" "b"]))
  (let [r (run-prog [(wc/make-instruction :push 7)
                     (wc/make-instruction :pop)
                     (wc/make-instruction :push 9)
                     (wc/make-instruction :halt)] 10)]
    (check "push-pop-result" (r :final-result) 9)
    (check "push-pop-steps" (r :step-count) 4))
  (let [r (run-prog [(wc/make-instruction :pop)] 10)]
    (check "pop-underflow-status" (r :status) :trapped)
    (check "pop-underflow-code"
           (do (var c nil)
               (let [m (fresh-machine (prog [(wc/make-instruction :pop)]))
                     res (vm/step-machine m (fresh-world))]
                 (set c (res :error-code)))
               c) 3)
    (check "pop-underflow-result" (r :final-result) "stack underflow on POP"))
  (let [r (run-prog [(wc/make-instruction :const 5)] 10 ["a"])]
    (check "const-out-of-range-status" (r :status) :trapped)
    (check "const-out-of-range-result"
           (r :final-result) "constant index out of range"))

  # --- LOOKUP / BIND (D15: current env only, nil reads unbound) ---
  (let [code (prog [(wc/make-instruction :bind "x" 41)
                    (wc/make-instruction :lookup "x")
                    (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine code) (fresh-world) 10)]
    (check "bind-lookup-result" (r :final-result) 41))
  (let [r (run-prog [(wc/make-instruction :lookup "nope")
                     (wc/make-instruction :halt)] 10)]
    (check "lookup-unbound-status" (r :status) :trapped)
    (check "lookup-unbound-result"
           (r :final-result) "unbound variable: nope"))
  (let [code (prog [(wc/make-instruction :bind "x" nil)
                    (wc/make-instruction :lookup "x")
                    (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine code) (fresh-world) 10)]
    (check "lookup-nil-binding-unbound" (r :status) :trapped))
  # D4: a step cannot alias-mutate its input environment.
  (let [m (fresh-machine (prog [(wc/make-instruction :bind "x" 1)
                                (wc/make-instruction :halt)]))
        res (vm/step-machine m (fresh-world))]
    (check "bind-no-alias-original"
           (get ((m :lexical-environment) :bindings) "x") nil)
    (check "bind-stepped-has-binding"
           (get (((res :next-state) :lexical-environment) :bindings) "x") 1))

  # --- CONS / CAR / CDR ---
  (let [r (run-prog [(wc/make-instruction :push 1)
                     (wc/make-instruction :push 2)
                     (wc/make-instruction :cons)
                     (wc/make-instruction :car)
                     (wc/make-instruction :halt)] 10)]
    (check "cons-car-result" (r :final-result) 1)
    (check "cons-car-steps" (r :step-count) 5))
  (let [r (run-prog [(wc/make-instruction :push 1)
                     (wc/make-instruction :push 2)
                     (wc/make-instruction :cons)
                     (wc/make-instruction :cdr)
                     (wc/make-instruction :halt)] 10)]
    (check "cons-cdr-result" (r :final-result) 2))
  (let [r (run-prog [(wc/make-instruction :push 1)
                     (wc/make-instruction :cons)] 10)]
    (check "cons-underflow-status" (r :status) :trapped)
    (check "cons-underflow-result"
           (r :final-result) "stack underflow on CONS (need 2 values)"))
  (let [r (run-prog [(wc/make-instruction :push 5)
                     (wc/make-instruction :car)] 10)]
    (check "car-non-cons-status" (r :status) :trapped)
    (check "car-non-cons-result" (r :final-result) "CAR applied to non-cons"))
  (let [r (run-prog [(wc/make-instruction :car)] 10)]
    (check "car-underflow-result" (r :final-result) "stack underflow on CAR"))

  # --- SETCAR / SETCDR (D9: valid mutation kinds) ---
  (let [r (run-prog [(wc/make-instruction :push 1)
                     (wc/make-instruction :push 2)
                     (wc/make-instruction :cons)
                     (wc/make-instruction :push 99)
                     (wc/make-instruction :setcar 7)
                     (wc/make-instruction :push 1)
                     (wc/make-instruction :push 2)
                     (wc/make-instruction :cons)
                     (wc/make-instruction :car)
                     (wc/make-instruction :halt)] 20)]
    # The second cons is a fresh cell (the setcar mutated the
    # FIRST cell in place); car of the fresh cell is 1.
    (check "setcar-fresh-cell-car" (r :final-result) 1)
    (check "setcar-status" (r :status) :halted))
  (let [code (prog [(wc/make-instruction :push 1)
                    (wc/make-instruction :push 2)
                    (wc/make-instruction :cons)
                    (wc/make-instruction :push 99)
                    (wc/make-instruction :setcar 7)
                    (wc/make-instruction :halt)])
        m (fresh-machine code)
        w (fresh-world)
        r (vm/run-machine m w 20)
        # After setcar, the machine's mutations list holds one
        # event; the world object 1 holds the new car.
        cell (wc/get-object (r :world) 1)]
    (check "setcar-cell-car" (cell :car) 99)
    (check "setcar-cell-cdr" (cell :cdr) 2)
    (check "setcar-event-count"
           (length ((r :final-state) :mutations-this-generation)) 1)
    (check "setcar-event-operation"
           (get (((r :final-state) :mutations-this-generation) 0) :operation)
           :replace-object)
    (check "setcar-event-accepted"
           (get (((r :final-state) :mutations-this-generation) 0) :accepted) true))

  # --- CALL / TAIL-CALL / RETURN (D6, D7) ---
  # A closure built directly over real code: the callee
  # pushes 5 and returns; the caller halts with 5.
  (let [callee-code (prog [(wc/make-instruction :push 5)
                           (wc/make-instruction :return)])
        env (wc/make-environment)
        closure (wc/make-closure callee-code env)
        caller-code (prog [(wc/make-instruction :push closure)
                           (wc/make-instruction :call 0)
                           (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine caller-code) (fresh-world) 10)]
    (check "call-return-result" (r :final-result) 5)
    (check "call-return-status" (r :status) :halted)
    (check "call-return-steps" (r :step-count) 5))
  # D17: after the return the caller resumes in ITS OWN
  # code — push 7 after the call and halt with 7. Under
  # the original's frame (no code slot) the machine would
  # keep running the callee's 2-instruction code at pc 2
  # and halt with nil via the pc-out-of-range branch.
  (let [callee-code (prog [(wc/make-instruction :push 5)
                           (wc/make-instruction :return)])
        closure (wc/make-closure callee-code (wc/make-environment))
        caller-code (prog [(wc/make-instruction :push closure)
                           (wc/make-instruction :call 0)
                           (wc/make-instruction :pop)
                           (wc/make-instruction :push 7)
                           (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine caller-code) (fresh-world) 10)]
    (check "call-resumes-caller-code" (r :final-result) 7)
    (check "call-resumes-caller-steps" (r :step-count) 7))
  # D7: the arguments are dropped — the callee starts with an
  # empty value stack, so a callee that halts immediately
  # returns nil even though the caller pushed arguments.
  (let [callee-code (prog [(wc/make-instruction :halt)])
        closure (wc/make-closure callee-code (wc/make-environment))
        caller-code (prog [(wc/make-instruction :push closure)
                           (wc/make-instruction :push 111)
                           (wc/make-instruction :push 222)
                           (wc/make-instruction :call 2)
                           (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine caller-code) (fresh-world) 10)]
    (check "call-args-dropped-result" (r :final-result) nil))
  (let [r (run-prog [(wc/make-instruction :push 5)
                     (wc/make-instruction :call 0)] 10)]
    (check "call-non-closure-status" (r :status) :trapped)
    (check "call-non-closure-result" (r :final-result) "CALL on non-closure"))
  # D6: make-closure wraps an EMPTY code object — calling it
  # switches to empty code and halts with nil at once.
  (let [r (run-prog [(wc/make-instruction :make-closure 0)
                     (wc/make-instruction :call 0)
                     (wc/make-instruction :halt)] 10)]
    (check "make-closure-empty-code-result" (r :final-result) nil)
    (check "make-closure-empty-code-status" (r :status) :halted))
  # RETURN with no frame halts with the stack top.
  (let [r (run-prog [(wc/make-instruction :push 77)
                     (wc/make-instruction :return)] 10)]
    (check "return-no-frame-result" (r :final-result) 77)
    (check "return-no-frame-status" (r :status) :halted))

  # --- JUMP / JUMP-IF-FALSE (D8: peek, no pop) ---
  (let [r (run-prog [(wc/make-instruction :push 10)
                     (wc/make-instruction :jump 3)
                     (wc/make-instruction :push 20)
                     (wc/make-instruction :halt)] 10)]
    (check "jump-result" (r :final-result) 10))
  (let [r (run-prog [(wc/make-instruction :jump 99)] 10)]
    (check "jump-out-of-range-status" (r :status) :trapped)
    (check "jump-out-of-range-result"
           (r :final-result) "jump address out of range"))
  (let [r (run-prog [(wc/make-instruction :push false)
                     (wc/make-instruction :jump-if-false 4)
                     (wc/make-instruction :push 1)
                     (wc/make-instruction :halt)
                     (wc/make-instruction :push 2)
                     (wc/make-instruction :halt)] 10)]
    # Condition false -> jump to 4 (push 2); the false stays
    # on the stack underneath (D8), so halt returns 2.
    (check "jump-if-false-result" (r :final-result) 2))
  (let [r (run-prog [(wc/make-instruction :push true)
                     (wc/make-instruction :jump-if-false 4)
                     (wc/make-instruction :push 1)
                     (wc/make-instruction :halt)
                     (wc/make-instruction :push 2)
                     (wc/make-instruction :halt)] 10)]
    (check "jump-if-true-result" (r :final-result) 1))
  (let [m (fresh-machine (prog [(wc/make-instruction :push false)
                                (wc/make-instruction :jump-if-false 4)
                                (wc/make-instruction :push 1)
                                (wc/make-instruction :halt)
                                (wc/make-instruction :push 2)
                                (wc/make-instruction :halt)]))
        res (vm/step-machine m (fresh-world))
        res2 (vm/step-machine (res :next-state) (fresh-world))]
    # After the jump-if-false step the condition is STILL on
    # the stack (peeked, D8) and the pc is at the target.
    (check "jump-if-false-peeks"
           (tuple ;((res2 :next-state) :value-stack)) [false])
    (check "jump-if-false-pc" ((res2 :next-state) :program-counter) 4))

  # --- PUSH-FRAME / POP-FRAME ---
  (let [r (run-prog [(wc/make-instruction :push-frame)
                     (wc/make-instruction :pop-frame)
                     (wc/make-instruction :push 3)
                     (wc/make-instruction :halt)] 10)]
    (check "push-pop-frame-result" (r :final-result) 3))
  (let [r (run-prog [(wc/make-instruction :pop-frame)] 10)]
    (check "pop-frame-underflow-result"
           (r :final-result) "frame stack underflow on POP-FRAME"))

  # --- CAPTURE / RESTORE CONTINUATION ---
  (let [r (run-prog [(wc/make-instruction :push 8)
                     (wc/make-instruction :capture-continuation)
                     (wc/make-instruction :pop)
                     (wc/make-instruction :restore-continuation)
                     (wc/make-instruction :halt)] 20)]
    # Capture at pc=1 (oid pushed, stack [8 oid]); pop drops
    # the oid; restore needs the oid on top — so this traps.
    (check "restore-without-oid-status" (r :status) :trapped))
  (let [code (prog [(wc/make-instruction :push 8)
                    (wc/make-instruction :capture-continuation)
                    (wc/make-instruction :halt)])
        m (fresh-machine code)
        res (vm/run-machine m (fresh-world) 10)
        oid (last ((res :final-state) :value-stack))]
    (check "capture-pushes-oid" (int? oid) true)
    (check "capture-world-object-kind"
           ((wc/get-object (res :world) oid) :kind) :continuation))

  # --- RAISE / HANDLERS ---
  (let [cond-obj (wc/make-condition "boom" "kaboom")
        r (run-prog [(wc/make-instruction :push cond-obj)
                     (wc/make-instruction :raise)] 10)]
    (check "raise-condition-status" (r :status) :trapped)
    (check "raise-condition-result" (r :final-result) "kaboom"))
  (let [r (run-prog [(wc/make-instruction :push "plain")
                     (wc/make-instruction :raise)] 10)]
    (check "raise-plain-result" (r :final-result) "plain"))
  (let [r (run-prog [(wc/make-instruction :raise)] 10)]
    (check "raise-underflow-result"
           (r :final-result) "stack underflow on RAISE"))
  (let [code (prog [(wc/make-instruction :install-handler
                      (wc/make-handler "boom"
                        (wc/make-closure
                          (prog [(wc/make-instruction :halt)])
                          (wc/make-environment))))
                    (wc/make-instruction :remove-handler)
                    (wc/make-instruction :push 4)
                    (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine code) (fresh-world) 10)]
    (check "handler-install-remove-result" (r :final-result) 4))
  (let [r (run-prog [(wc/make-instruction :remove-handler)] 10)]
    (check "remove-handler-underflow-result"
           (r :final-result) "handler stack underflow on REMOVE-HANDLER"))

  # --- REQUEST-EFFECT (dummy response, continues) ---
  (let [r (run-prog [(wc/make-instruction :request-effect :read-clock)
                     (wc/make-instruction :push 6)
                     (wc/make-instruction :halt)] 10)]
    (check "request-effect-result" (r :final-result) 6)
    (check "request-effect-status" (r :status) :halted))

  # --- PATCH-CODE (D10: the original's loop shadowing is fixed) ---
  (let [code (prog [(wc/make-instruction :push 1)
                    (wc/make-instruction :push 2)
                    (wc/make-instruction :halt)])
        m (fresh-machine code)
        r (vm/run-machine
            m (fresh-world) 10)]
    (check "patch-baseline" (r :final-result) 2))
  (let [code (prog [(wc/make-instruction :patch-code 0
                      [(wc/make-instruction :push 42)] 3)
                    (wc/make-instruction :push 2)
                    (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine code) (fresh-world) 10)]
    # pc=0 patches [0] to push 42, then pc=1 pushes 2, halt -> 2.
    (check "patch-code-result" (r :final-result) 2)
    (check "patch-code-new-instr"
           ((((r :final-state) :current-code) :instructions) 0)
           (wc/make-instruction :push 42)))
  (let [r (run-prog [(wc/make-instruction :patch-code 5
                      [(wc/make-instruction :halt)] 3)] 10)]
    (check "patch-out-of-bounds-result"
           (r :final-result) "patch range out of bounds"))

  # --- DEFINE-CODE / REPLACE-FUNCTION / REWRITE-DISPATCH ---
  (let [code-obj (prog [(wc/make-instruction :halt)])
        r (run-prog [(wc/make-instruction :define-code code-obj)
                     (wc/make-instruction :halt)] 10)]
    (check "define-code-registered"
           (get ((r :world) :code-registry) 1) code-obj)
    (check "define-code-next" ((r :world) :next-code-id) 2))
  (let [closure (wc/make-closure
                  (prog [(wc/make-instruction :halt)])
                  (wc/make-environment))
        r (run-prog [(wc/make-instruction :bind "f" 0)
                     (wc/make-instruction :replace-function "f" closure)
                     (wc/make-instruction :lookup "f")
                     (wc/make-instruction :halt)] 10)]
    (check "replace-function-result" (r :final-result) closure))
  (let [world (fresh-world)
        [w1 tid] (wc/allocate-object world (wc/make-hash-table-obj))
        code (prog [(wc/make-instruction :rewrite-dispatch tid "k" 5 9)
                    (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine code) w1 10)
        table-obj (wc/get-object (r :world) tid)]
    (check "rewrite-dispatch-value" (get (table-obj :data) "k") 5)
    (check "rewrite-dispatch-count" (table-obj :count) 1))

  # --- COMMIT / ROLLBACK GENERATION (D11, D12) ---
  (let [code (prog [(wc/make-instruction :push 1)
                    (wc/make-instruction :push 2)
                    (wc/make-instruction :cons)
                    (wc/make-instruction :push 99)
                    (wc/make-instruction :setcar 7)
                    (wc/make-instruction :commit-generation)
                    (wc/make-instruction :halt)])
        r (vm/run-machine (fresh-machine code) (fresh-world) 20)]
    (check "commit-generation-world" ((r :world) :generation) 1)
    (check "commit-journal-length"
           (length ((r :world) :mutation-journal)) 1)
    (check "commit-machine-generation" ((r :final-state) :generation) 1))
  (let [world (fresh-world)
        w1 (let [c (table ;(kvs world))] (put c :generation 2) c)
        r (vm/run-machine
            (fresh-machine (prog [(wc/make-instruction :rollback-generation 1)
                                  (wc/make-instruction :halt)]))
            w1 10)]
    (check "rollback-generation-machine" ((r :final-state) :generation) 1)
    (check "rollback-generation-world-unchanged" ((r :world) :generation) 2))
  (let [r (run-prog [(wc/make-instruction :rollback-generation 0)] 10)]
    (check "rollback-not-committed-result"
           (r :final-result) "rollback target generation not committed"))

  # --- HALT / pc out of range / unknown opcode / missing operand ---
  (let [r (run-prog [(wc/make-instruction :halt)] 10)]
    (check "halt-empty-stack" (r :final-result) nil))
  (let [r (run-prog [] 10)]
    (check "empty-code-halts-nil" (r :final-result) nil)
    (check "empty-code-status" (r :status) :halted))
  (let [code (prog [{:kind :instruction :opcode :frob :operands []}])
        r (vm/run-machine (fresh-machine code) (fresh-world) 10)]
    (check "unknown-opcode-status" (r :status) :trapped)
    (check "unknown-opcode-result"
           (r :final-result) "unknown opcode: frob"))
  (check-err "missing-operand"
             (fn []
               (let [m (fresh-machine
                         (prog [(wc/make-instruction :const)]))]
                 (vm/step-machine m (fresh-world))))
             "missing operand for const")

  # --- run-machine: fuel exhaustion (D3) and validators ---
  (let [r (run-prog [(wc/make-instruction :push 1)
                     (wc/make-instruction :jump 0)] 5)]
    (check "fuel-status" (r :status) :fuel-exhausted)
    (check "fuel-steps" (r :step-count) 5)
    (check "fuel-result-nil" (r :final-result) nil))
  (let [m (fresh-machine (prog [(wc/make-instruction :halt)]))]
    (check "validate-frame-discipline" (vm/validate-frame-discipline m) true)
    (check "validate-no-host-recursion"
           (vm/validate-no-host-recursion m) true)
    (check "validate-pc-valid" (vm/validate-pc-valid m) true)
    (put m :program-counter 9)
    (check "validate-pc-invalid" (vm/validate-pc-valid m) false))
  # D13: the Lean bounds trap with code 30.
  (let [m (fresh-machine (prog [(wc/make-instruction :halt)]))]
    (for i 0 257 (array/push (m :value-stack) i))
    (let [res (vm/step-machine m (fresh-world))]
      (check "stack-cap-trap-kind" (res :kind) :trapped)
      (check "stack-cap-trap-code" (res :error-code) 30)))
  # D2: the trapped final-state carries status :trapped (the
  # post-step state), not the pre-step :running state.
  (let [r (run-prog [(wc/make-instruction :pop)] 10)]
    (check "trapped-final-state-status" ((r :final-state) :status) :trapped)
    (check "trapped-final-state-trap-reason"
           ((r :final-state) :trap-reason) "stack underflow on POP"))

  # --- equivalence vs K1 (R2), K51 (R3), K81 (R4) ---
  # Shared vectors: cons/car/cdr programs. K112 has no
  # arithmetic opcode, so the intersection is the pair
  # algebra; K1/K51/K81 evaluate the same forms.
  (let [m1 (k1/make-machine)
        m51 (k51/make-rs-machine)
        m81 (k81/make-machine)]
    # (car (cons 1 2)) = 1
    (let [v1 (word->plain (k1/machine-eval! m1 "(car (cons 1 2))"))
          v51 (word->plain (k51/rs-eval-str m51 "(car (cons 1 2))"))
          v81 (word->plain (k81/eval-str m81 "(car (cons 1 2))"))
          r112 (run-prog [(wc/make-instruction :push 1)
                          (wc/make-instruction :push 2)
                          (wc/make-instruction :cons)
                          (wc/make-instruction :car)
                          (wc/make-instruction :halt)] 10)]
      (check "equiv-k1-car" v1 1)
      (check "equiv-k51-car" v51 1)
      (check "equiv-k81-car" v81 1)
      (check "equiv-k112-car" (r112 :final-result) 1)
      (check "equiv-all-car-agree" [v1 v51 v81 (r112 :final-result)]
             [1 1 1 1]))
    # (cdr (cons 1 2)) = 2
    (let [v1 (word->plain (k1/machine-eval! m1 "(cdr (cons 1 2))"))
          v51 (word->plain (k51/rs-eval-str m51 "(cdr (cons 1 2))"))
          v81 (word->plain (k81/eval-str m81 "(cdr (cons 1 2))"))
          r112 (run-prog [(wc/make-instruction :push 1)
                          (wc/make-instruction :push 2)
                          (wc/make-instruction :cons)
                          (wc/make-instruction :cdr)
                          (wc/make-instruction :halt)] 10)]
      (check "equiv-all-cdr-agree" [v1 v51 v81 (r112 :final-result)]
             [2 2 2 2]))
    # (car (cons (cons 101 102) 103)) = (101 . 102): the K112
    # result is an oid; resolve it through the final world.
    # The values 101/102/103 are used (not 1/2/3) because a
    # plain integer equal to an allocated oid is
    # indistinguishable from that oid when resolving — the
    # resolver treats any integer present in the object
    # store as a reference.
    (let [v1 (word->plain (k1/machine-eval! m1 "(car (cons (cons 101 102) 103))"))
          v51 (word->plain (k51/rs-eval-str m51 "(car (cons (cons 101 102) 103))"))
          v81 (word->plain (k81/eval-str m81 "(car (cons (cons 101 102) 103))"))
          r112 (run-prog [(wc/make-instruction :push 101)
                          (wc/make-instruction :push 102)
                          (wc/make-instruction :cons)
                          (wc/make-instruction :push 103)
                          (wc/make-instruction :cons)
                          (wc/make-instruction :car)
                          (wc/make-instruction :halt)] 10)
          resolved (resolve-value (r112 :world) (r112 :final-result))]
      (check "equiv-k1-nested-car" v1 [101 102])
      (check "equiv-k51-nested-car" v51 [101 102])
      (check "equiv-k81-nested-car" v81 [101 102])
      (check "equiv-k112-nested-car" resolved [101 102]))
    # Where K112 differs from K1/K51/K81 (documented, not
    # hidden): K1 and K51 evaluate (+ 1 2) = 3, but the
    # step machine has NO arithmetic opcode — the same
    # program cannot run on it. The difference is the
    # opcode set, not the pair algebra.
    (check "diff-k1-add" (word->plain (k1/machine-eval! m1 "(+ 1 2)")) 3)
    (check "diff-k51-add" (word->plain (k51/rs-eval-str m51 "(+ 1 2)")) 3)
    (check "diff-k81-add" (word->plain (k81/eval-str m81 "(+ 1 2)")) 3)
    (check "diff-k112-no-add-opcode"
           (nil? (get vm/opcode-arity :add)) true)
    # K51/K81 differ from K1 on division: K51's SUB is
    # 2-arg only and DIV is truncating i64; K1's - is n-ary
    # with checked arithmetic. Both agree on (+ 1 2) = 3.
    (check "diff-k51-display"
           (k81/display m81 (k81/eval-str m81 "(cons 1 2)")) "(1 . 2)"))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
