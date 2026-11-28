# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The stack is balanced: every binary op pops exactly two values and pushes exactly one, :Ret halts with the stack top as the result, and :steps counts exactly the instructions executed.

# kernels/symbolic/emojiscript-vm.janet — K19: EmojiScript
# stack VM.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/emojiscript.cljs
#     execute-emojiscript (plus the :Stream/:PolicyCheck/
#     :Seal/:ReadOnly semantic-pass stubs it calls)
# See audit/kernels.md K19.
#
# Contracts: (execute-emojiscript bytecode &opt opts) with
# opts {:max-steps 10000 :telemetry-bus :policy-registry
# :worm-ledger} -> {:result :stack :steps :halted? :events}
# or, on any execution error, {:error :stack :steps
# :halted? false :events}. :result is the stack top (nil
# when the stack is empty); :halted? is true only on :Ret;
# :steps counts executed instructions.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Integer arithmetic is int/s64 (exact 64-bit), not
#      JS doubles. The original loses integer precision
#      past 2^53 and its bit ops truncate to 32 bits
#      (audit K19 point 6). Addition/subtraction/
#      multiplication wrap silently at the i64 extremes
#      exactly as Janet's int/s64 arithmetic does; the
#      test vectors (42/60/7/13/9) are far from either
#      boundary, so the observable behavior matches.
#  D2. Division is truncating (quot), not Janet's
#      floor-division `div` (Janet (div -7 2) is -4).
#      quot-trunc matches the original's (quot a b):
#      (div -7 2) truncates to -3. Division by zero throws
#      "Division by zero", caught into {:error …} as in
#      the original.
#  D3. Bitwise ops use JS 32-bit semantics via K20's
#      to-i32 (operands coerced to signed 32-bit, result
#      coerced back), matching the original's ClojureScript
#      bit-and/bit-or/bit-xor.
#  D4. DEFINED empty-stack errors. The original peeks nil
#      off an empty stack and computes (+ nil nil), which
#      throws inside the try and lands in {:error …} with
#      whatever message the nil arithmetic produced.
#      The Janet version throws the explicit "Stack
#      underflow" (and "Stack underflow: <op> requires a
#      value on stack" for the semantic passes, keeping
#      the originals' messages) before touching the stack.
#      The shape is the same — an {:error …} result — but
#      the message is defined instead of accidental.
#  D5. :JumpIf keeps the original's INVERTED semantics:
#      it jumps when the popped condition is NON-ZERO and
#      falls through when it is zero (audit K19 point 10).
#      This is preserved deliberately, not "fixed".
#  D6. The :Stream/:PolicyCheck/:Seal event stubs are
#      translated as pure event records, exactly as the
#      original builds them (telemetry-log / policy-route /
#      bifrost-seal) — no real I/O happens, and the
#      :telemetry-bus/:policy-registry/:worm-ledger opts
#      are accepted and stored in the event, never used
#      beyond that. The timestamp is (os/time) (seconds),
#      where the original uses js/Date.now (milliseconds);
#      no test asserts its value.
#  D7. :Call/:Alloc/:Load/:Store throw the original's
#      "not yet supported" errors, caught into {:error …}.
#      A :Jump to an out-of-range target exits the loop
#      with :halted? false, as in the original.
#  D8. Jump targets are coerced to plain ints for pc use
#      (as-plain-int). Targets arrive as int/s64 from the
#      lexer, but Janet's `<` miscompares int/s64 against
#      plain ints ((< (int/s64 0) 1) is false) and int/s64
#      cannot index a tuple, so a raw int/s64 pc would end
#      the loop after the first jump. Targets are
#      instruction indices (small), so the coercion
#      through the decimal string form is exact.

(import ./emojiscript-lexer :as lex)
(import ./capability-downgrade :as cap)

(defn quot-trunc [a b]
  # Truncating integer division (original: quot). Janet's
  # `div` floors, so adjust by one when the remainder is
  # non-zero and the operands have opposite signs.
  (when (= b (int/s64 0)) (error "Division by zero"))
  (let [q (div a b)
        r (% a b)]
    (if (and (not= r (int/s64 0))
             (or (and (< a (int/s64 0)) (> b (int/s64 0)))
                 (and (> a (int/s64 0)) (< b (int/s64 0)))))
      (+ q (int/s64 1))
      q)))

(defn- as-plain-int [v]
  # Jump targets arrive as int/s64 from the lexer, but
  # Janet's `<` miscompares int/s64 against plain ints
  # ((< (int/s64 0) 1) is false) and int/s64 cannot index
  # a tuple ((get t (int/s64 1)) is nil). The pc is a
  # plain int, so targets are coerced through their
  # decimal string form. Values are small (instruction
  # indices), so the conversion is exact.
  (if (= (type v) :core/s64) (scan-number (string v)) v))

(defn execute-emojiscript [bytecode &opt opts]
  (default opts {})
  (let [max-steps (get opts :max-steps 10000)
        worm-ledger (get opts :worm-ledger)
        stack @[]
        events @[]
        n (length bytecode)]
    (var pc 0)
    (var steps 0)
    (var halted false)
    (var result nil)
    (defn pop1 []
      (when (empty? stack) (error "Stack underflow"))
      (array/pop stack))
    (defn pop2 []
      (when (< (length stack) 2) (error "Stack underflow"))
      (let [b (array/pop stack)
            a (array/pop stack)]
        [a b]))
    (defn peek-or-err [msg]
      (when (empty? stack) (error msg))
      (last stack))
    (try
      (do
        (while (and (< pc n) (< steps max-steps) (not halted))
          (let [instr (get bytecode pc)]
            (++ steps)
            (let [op (instr :op)]
              (cond
                (= op :Push)
                (do (array/push stack (instr :value)) (++ pc))
                (= op :Add)
                (let [[a b] (pop2)]
                  (array/push stack (+ a b)) (++ pc))
                (= op :Sub)
                (let [[a b] (pop2)]
                  (array/push stack (- a b)) (++ pc))
                (= op :Mul)
                (let [[a b] (pop2)]
                  (array/push stack (* a b)) (++ pc))
                (= op :Div)
                (let [[a b] (pop2)]
                  (array/push stack (quot-trunc a b)) (++ pc))
                (= op :And)
                (let [[a b] (pop2)]
                  (array/push stack (cap/to-i32 (band (cap/to-i32 a) (cap/to-i32 b))))
                  (++ pc))
                (= op :Or)
                (let [[a b] (pop2)]
                  (array/push stack (cap/to-i32 (bor (cap/to-i32 a) (cap/to-i32 b))))
                  (++ pc))
                (= op :Xor)
                (let [[a b] (pop2)]
                  (array/push stack (cap/to-i32 (bxor (cap/to-i32 a) (cap/to-i32 b))))
                  (++ pc))
                (= op :CapGate)
                (++ pc)
                (= op :Call)
                (error "Function calls not yet supported")
                (= op :Alloc)
                (error "Memory allocation not yet supported")
                (= op :Load)
                (error "Memory load not yet supported")
                (= op :Store)
                (error "Memory store not yet supported")
                (= op :Jump)
                (set pc (as-plain-int (instr :target)))
                (= op :JumpIf)
                (let [c (pop1)]
                  (if (= c (int/s64 0))
                    (++ pc)
                    (set pc (as-plain-int (instr :target)))))
                (= op :Ret)
                (set halted true)
                (= op :Stream)
                (let [value (peek-or-err "🌊 Stream requires value on stack")]
                  (array/push events {:type :telemetry :event :stream-push
                                      :data {:value value}
                                      :timestamp (os/time)})
                  (++ pc))
                (= op :PolicyCheck)
                (let [value (peek-or-err "🧠 PolicyCheck requires value on stack")
                      policy-id (get instr :policy-id 0)]
                  (array/push events {:type :policy-route :value value
                                      :policy-id policy-id})
                  (++ pc))
                (= op :Seal)
                (let [value (peek-or-err "🔒 Seal requires value on stack")
                      seal-id (get instr :seal-id (string "seal-" steps))]
                  (array/push events {:type :bifrost-seal :value value
                                      :seal-id seal-id :ledger worm-ledger})
                  (++ pc))
                (= op :ReadOnly)
                (let [rights (peek-or-err "🔓 ReadOnly requires capability on stack")
                      from-level (get instr :from-level 7)
                      to-level (get instr :to-level 3)
                      downgraded (cap/capability-downgrade rights from-level to-level)]
                  (array/pop stack)
                  (array/push stack downgraded)
                  (array/push events {:type :capability-downgrade
                                      :from from-level :to to-level})
                  (++ pc))
                (error "Unknown instruction")))))
        (set result {:result (if (empty? stack) nil (last stack))
                     :stack (tuple ;stack)
                     :steps steps
                     :halted? halted
                     :events (tuple ;events)}))
      ([e]
        (set result {:error (string e)
                     :stack (tuple ;stack)
                     :steps steps
                     :halted? false
                     :events (tuple ;events)})))
    result))

(defn execute-source [source &opt opts]
  # Compile EmojiScript source with the K18 lexer, then
  # execute it (convenience over execute-emojiscript).
  (default opts {})
  (execute-emojiscript (get (lex/compile-emojiscript source) :bytecode) opts))
