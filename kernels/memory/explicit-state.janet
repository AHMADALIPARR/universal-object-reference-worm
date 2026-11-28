# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The value and frame stacks are LIFO: pop-value/pop-frame after a push returns the pushed value and restores the prior state.

# kernels/memory/explicit-state.janet — K23: Explicit
# machine state + stack ops.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/machine/explicit_state.cljs (59 lines)
#     MachineState / initial-state / push-value / pop-value /
#     push-frame / pop-frame / well-formed?
# See audit/kernels.md K23.
#
# Contracts: a MachineState is an immutable struct with 13
# fields (world-generation, control, value-stack,
# frame-stack, environment, heap, code-store,
# program-counter, dynamic-context, handlers,
# pending-effects, mutation-log, status). push-value /
# push-frame return a NEW state; pop-value / pop-frame
# return [value new-state]; pop on an empty stack throws.
# well-formed? = generation > 0 AND (pc != [0 0] OR status
# = :halted).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Structs, not records. Janet structs are immutable
#      like Clojure records, so push/pop return new structs
#      (built with the struct-splice idiom — this Janet has
#      no `assoc`; `update` refuses structs and `merge`
#      returns a table, which never `=`-equals a struct).
#      Stacks are tuples; push appends, pop drops the last
#      element.
#  D2. well-formed? is translated exactly, including its
#      consequence: the initial state (generation 1, pc
#      [0 0], status :running) is NOT well-formed. That is
#      the original's predicate, not a bug to fix.

(defn- sassoc [s k v]
  # Struct assoc (this Janet has no `assoc`): rebuild the
  # struct from its kvs with the new pair last, so it wins.
  (struct ;(kvs s) k v))

(defn initial-state []
  {:world-generation 1
   :control :fetch
   :value-stack []
   :frame-stack []
   :environment 0
   :heap {}
   :code-store {}
   :program-counter [0 0]
   :dynamic-context {}
   :handlers []
   :pending-effects []
   :mutation-log []
   :status :running})

(defn push-value [state val]
  (sassoc state :value-stack
          (tuple ;(state :value-stack) val)))

(defn pop-value [state]
  (let [stack (state :value-stack)]
    (when (empty? stack)
      (error "Value stack underflow"))
    [(last stack)
     (sassoc state :value-stack
             (take (- (length stack) 1) stack))]))

(defn push-frame [state frame]
  (sassoc state :frame-stack
          (tuple ;(state :frame-stack) frame)))

(defn pop-frame [state]
  (let [stack (state :frame-stack)]
    (when (empty? stack)
      (error "Frame stack underflow"))
    [(last stack)
     (sassoc state :frame-stack
             (take (- (length stack) 1) stack))]))

(defn well-formed? [state]
  (and (> (state :world-generation) 0)
       (or (not= (state :program-counter) [0 0])
           (= (state :status) :halted))))
