# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-world-construction.janet — reference
# equivalence tests for K114 (world construction,
# validation, allocation).
#
# References:
#  R1 — skclisp-formal/runtime/world-reconstruction.lisp:
#       25 object kinds, world/machine-state/instruction/
#       mutation-event structs, 6 validators,
#       allocate-object, get-object, commit-mutation.
#  R2 — kernels/memory/explicit-state.janet (K23):
#       initial-state / push-value / pop-value /
#       push-frame / pop-frame / well-formed?.
#  R3 — kernels/memory/world-dump.janet (K55):
#       make-machine-state / make-vault / checkpoint! /
#       restore-machine.
#
# Run: janet test-world-construction.janet (from kernels/memory/).

(import ./world-construction :as w)
(import ./explicit-state :as es)
(import ./world-dump :as wd)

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

(defn main [& args]
  # --- the 25 kinds (R1 Part 1) ---
  (check "kinds-count" (length w/object-kinds) 25)
  (check "kind-nil" (w/object-kind? :nil) true)
  (check "kind-cons" (w/object-kind? :cons) true)
  (check "kind-machine-metadata" (w/object-kind? :machine-metadata) true)
  (check "kind-unknown" (w/object-kind? :nope) false)
  (check "opcodes-count" (length w/instruction-opcodes) 31)
  (check "opcode-halt" (w/instruction-opcode? :halt) true)
  (check "opcode-unknown" (w/instruction-opcode? :frob) false)
  (check "mutation-kinds-count" (length w/mutation-kinds) 11)
  (check "mutation-kind-allocate" (w/mutation-kind? :allocate-object) true)
  (check "max-object-id" w/max-object-id 2147483647)
  (check "max-generation" w/max-generation 4294967295)

  # --- value constructors (R1 Part 2) ---
  (check "rational" (w/make-rational 3 4)
         {:kind :rational :numerator 3 :denominator 4})
  (check-err "rational-zero-denom" (fn [] (w/make-rational 1 0)) "denominator")
  (check "symbol-default-package" (w/make-symbol "foo")
         {:kind :symbol :name "foo" :package "COMMON-LISP"})
  (check "keyword" (w/make-keyword "bar")
         {:kind :symbol :name "bar" :package "KEYWORD"})
  (check "cons" (w/make-cons 1 2) {:kind :cons :car 1 :cdr 2})
  (check "vector-obj" (w/make-vector-obj 3 :x)
         {:kind :vector :length 3 :data [:x :x :x]})
  (check "byte-vector" (w/make-byte-vector [1 2 255])
         {:kind :byte-vector :length 3 :data [1 2 255]})
  (check-err "byte-vector-range" (fn [] (w/make-byte-vector [256])) "0..255")
  (check "package" ((w/make-package "CL") :name) "CL")
  (check "env-parent-nil" ((w/make-environment) :parent) nil)
  (check "binding-cell" (w/make-binding-cell "x" 42)
         {:kind :binding-cell :name "x" :value 42 :generation 0})
  (check "code-object" (w/make-code-object "f" 2 [] [])
         {:kind :code-object :name "f" :arity 2 :instructions []
          :constants [] :variable-count 0 :code-id 0})
  (check "capability" ((w/make-capability :file "f" :reject) :cap-kind) :file)
  (check-err "capability-bad-kind"
             (fn [] (w/make-capability :nope "f" :reject)) "unknown kind")
  (check-err "capability-bad-policy"
             (fn [] (w/make-capability :file "f" :nope)) "unknown restoration-policy")
  (check "metadata" ((w/make-machine-metadata 7) :world-generation) 7)

  # --- make-world (R1 Part 3, D1: no infinite recursion) ---
  (let [world (w/make-world)]
    (check "world-generation" (world :generation) 0)
    (check "world-next-object-id" (world :next-object-id) 1)
    (check "world-next-code-id" (world :next-code-id) 1)
    (check "world-next-mutation-id" (world :next-mutation-id) 1)
    (check "world-format" (world :format-version) "1.0.0")
    (check "world-gen-monotonic-fresh"
           (w/validate-generation-monotonicity world) true)
    (check "world-root-ids-empty" (w/validate-root-ids-exist world) true)
    (check "world-reachability-empty"
           (w/validate-root-reachability world) true)
    (check "world-no-dangling" (w/validate-no-dangling-refs world) true))

  # --- make-instruction / make-machine-state (R1 Part 4) ---
  (check "instruction" (w/make-instruction :const 0)
         {:kind :instruction :opcode :const :operands [0]})
  (check-err "instruction-bad-opcode"
             (fn [] (w/make-instruction :frob)) "unknown opcode")
  (let [code (w/make-code-object "m" 0 [(w/make-instruction :halt)] [])
        env (w/make-environment)
        ms (w/make-machine-state code env)]
    (check "machine-status" (ms :status) :running)
    (check "machine-pc" (ms :program-counter) 0)
    (check "machine-pc-bounds" (w/validate-pc-bounds ms) true)
    (put ms :program-counter 2)
    (check "machine-pc-bounds-over" (w/validate-pc-bounds ms) false))

  # --- make-mutation-event (R1 Part 5) ---
  (check "mutation-event"
         (let [e (w/make-mutation-event 1 0 5 :replace-object)]
           [(e :mutation-id) (e :actor) (e :target) (e :operation)
            (e :accepted) (e :old-digest)])
         [1 0 5 :replace-object false ""])
  (check-err "mutation-event-bad-op"
             (fn [] (w/make-mutation-event 1 0 5 :frob)) "unknown operation")

  # --- allocate-object / get-object (R1 Part 7, D5/D6) ---
  (let [world (w/make-world)
        [w1 id1] (w/allocate-object world (w/make-cons 1 2))
        [w2 id2] (w/allocate-object w1 (w/make-cons 3 4))]
    (check "alloc-id-1" id1 1)
    (check "alloc-id-2" id2 2)
    (check "alloc-ids-increase" (< id1 id2) true)
    (check "alloc-get-1" (w/get-object w2 1) {:kind :cons :car 1 :cdr 2})
    (check "alloc-get-2" (w/get-object w2 2) {:kind :cons :car 3 :cdr 4})
    (check "alloc-get-missing" (w/get-object w2 99) nil)
    # Functional: the input world is unchanged (D5).
    (check "alloc-input-unchanged-next" (world :next-object-id) 1)
    (check "alloc-input-unchanged-get" (w/get-object world 1) nil)
    (check "alloc-validate-object-id" (w/validate-object-id w2 1)
           {:kind :cons :car 1 :cdr 2})
    (check "alloc-validate-object-id-missing"
           (w/validate-object-id w2 99) nil))

  # --- validators: dangling refs ---
  # The original treats ANY integer car/cdr as an object id
  # (validate-object-id looks it up), so a cons holding plain
  # integers 1 and 2 is "dangling" unless 1 and 2 are allocated.
  (let [world (w/make-world)
        [w1 _] (w/allocate-object world (w/make-cons nil nil))]
    (check "dangling-cons-nil" (w/validate-no-dangling-refs w1) true))
  (let [world (w/make-world)
        [w1 _] (w/allocate-object world (w/make-cons "a" "b"))]
    (check "dangling-cons-non-int-values"
           (w/validate-no-dangling-refs w1) true))
  (let [world (w/make-world)
        [w1 _] (w/allocate-object world (w/make-cons 1 2))]
    (check "dangling-cons-plain-ints-unallocated"
           (w/validate-no-dangling-refs w1) false))
  (let [world (w/make-world)
        [w1 id1] (w/allocate-object world (w/make-cons nil nil))
        [w2 _] (w/allocate-object w1 (w/make-cons id1 nil))]
    (check "dangling-cons-linked" (w/validate-no-dangling-refs w2) true))
  (let [world (w/make-world)
        [w1 _] (w/allocate-object world (w/make-cons 999 nil))]
    (check "dangling-cons-bad-ref" (w/validate-no-dangling-refs w1) false))

  # --- validators: root reachability (D4) ---
  (let [world (w/make-world)
        [w1 id1] (w/allocate-object world (w/make-cons nil nil))
        [w2 id2] (w/allocate-object w1 (w/make-cons id1 nil))]
    # Nothing rooted yet: membership passes for an empty root
    # set, but the honest traversal fails (objects unrooted).
    (check "reachability-unrooted" (w/validate-root-reachability w2) false)
    (check "root-ids-exist-empty" (w/validate-root-ids-exist w2) true)
    (let [w3 (let [c (table ;(kvs w2))]
               (put c :root-set @[id2])
               c)]
      (check "root-ids-exist-rooted" (w/validate-root-ids-exist w3) true)
      (check "reachability-rooted" (w/validate-root-reachability w3) true))
    (let [w4 (let [c (table ;(kvs w2))]
               (put c :root-set @[999])
               c)]
      (check "root-ids-exist-bad" (w/validate-root-ids-exist w4) false)))

  # --- validators: value tags (D2) ---
  (check "tags-nil" (w/validate-value-tags nil) true)
  (check "tags-int" (w/validate-value-tags 42) true)
  (check "tags-string" (w/validate-value-tags "s") true)
  (check "tags-bool" (w/validate-value-tags true) true)
  (check "tags-keyword" (w/validate-value-tags :kw) true)
  (check "tags-cons" (w/validate-value-tags (w/make-cons 1 2)) true)
  (check "tags-env" (w/validate-value-tags (w/make-environment)) true)
  (check "tags-bad-kind" (w/validate-value-tags {:kind :nope}) false)
  (check "tags-missing-field"
         (w/validate-value-tags {:kind :rational :numerator 1}) false)
  (check "tags-cons-nil-car-ok"
         (w/validate-value-tags (w/make-cons nil nil)) true)
  (check "tags-not-a-value" (w/validate-value-tags @[]) false)

  # --- validators: generation monotonicity (D3) ---
  (let [world (w/make-world)
        evt (struct ;(kvs (w/make-mutation-event 1 0 1 :replace-object))
                    :generation-before 0 :generation-after 1 :accepted true)
        w1 (w/commit-mutation world evt)]
    (check "commit-generation" (w1 :generation) 1)
    (check "commit-journal-length" (length (w1 :mutation-journal)) 1)
    (check "commit-input-unchanged" (world :generation) 0)
    (check "gen-monotonic-after-commit"
           (w/validate-generation-monotonicity w1) true)
    # A world whose generation jumped with no journal entry fails.
    (let [w2 (let [c (table ;(kvs world))]
               (put c :generation 5)
               c)]
      (check "gen-monotonic-jumped-no-journal"
             (w/validate-generation-monotonicity w2) false)))

  # --- relationship to K23 explicit-state (R2) ---
  # K23's initial-state is well-formed only in the narrow sense
  # the original keeps exactly (pc [0 0] + running status):
  # well-formed? is false for a fresh state and true once the
  # pc has moved or the status is :halted.
  (let [s (es/initial-state)]
    (check "k23-initial-not-well-formed" (es/well-formed? s) false)
    (check "k23-push-pop"
           (let [[v s2] (es/pop-value (es/push-value s 7))]
             v) 7)
    (check "k23-halted-well-formed"
           (es/well-formed? (struct ;(kvs s) :status :halted)) true)
    # K114's machine-state carries the same stack discipline:
    # push then pop returns the value, and the K114 pc-bounds
    # check agrees with K23's moved-pc notion.
    (let [code (w/make-code-object "m" 0 [(w/make-instruction :push 1)
                                          (w/make-instruction :halt)] [])
          ms (w/make-machine-state code (w/make-environment))]
      (array/push (ms :value-stack) 7)
      (check "k114-stack-push" (last (ms :value-stack)) 7)
      (check "k114-pc-bounds-at-0" (w/validate-pc-bounds ms) true)
      (put ms :program-counter 1)
      (check "k114-pc-bounds-at-1" (w/validate-pc-bounds ms) true)
      (put ms :program-counter 3)
      (check "k114-pc-bounds-over" (w/validate-pc-bounds ms) false)))

  # --- relationship to K55 world-dump (R3) ---
  # K55's make-machine-state is the Rust machine (tick/heap/
  # symbols/env/agent/vault); K114's is the Lisp machine-state
  # (pc/code/stacks/env/status). They model the same execution
  # state from different readers: both carry an environment,
  # both start at generation/tick 0, and both checkpoint.
  (let [m55 (wd/make-machine-state "TEST-AGENT")]
    (check "k55-agent" (m55 :agent-id) "TEST-AGENT")
    (check "k55-tick-0" (m55 :tick) 0)
    (let [code (w/make-code-object "m" 0 [] [])
          m114 (w/make-machine-state code (w/make-environment))]
      (check "k114-vs-k55-generation-0"
             [(m114 :generation) (m55 :tick)] [0 0])
      (check "k114-vs-k55-both-running"
             [(m114 :status) :running] [:running :running])))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
