# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: compile-to-ir assigns SSA value ids sequentially from 0 in emission order, and the returned value is the top of the simulated stack (or 0 when the stack is empty).

# kernels/arithmetic/emojiscript-ir.janet — EmojiScript
# parse_bytecode + compile_to_ir (K99).
#
# Original: native/cranelift-backend.rs
#   (EmojiScriptCompiler::parse_bytecode, :69-82, and
#   compile_to_ir, :85-221). The Rust crate was NEVER
#   compiled on this host (no cargo/rustc — and the
#   Cranelift deps are NOT in native/Cargo.toml or
#   Cargo.lock, so this file cannot build as-is); this is
#   translated from the source as read.
#
# Opcode alphabet (cranelift-backend.rs:14-42, 19 opcodes):
#   Push32 0x01, Pop 0x02, Dup 0x03, Swap 0x04,
#   Add 0x10, Sub 0x11, Mul 0x12, Div 0x13,
#   Eq 0x20, Lt 0x21, Jmp 0x30, JmpIf 0x31,
#   Stream 0x40, PolicyCheck 0x41, Seal 0x42,
#   ReadOnly 0x43, Print 0x50, Halt 0xFF.
#
# compile_to_ir builds a Cranelift Function named
# "emojiscript_main" with signature () -> i64 (the return
# is the top of the simulated stack, or 0). This file
# represents that function as Janet data:
#   {:name "emojiscript_main"
#    :signature "() -> i64"
#    :linkage :local
#    :instructions [[:iconst id imm] [:iadd id a b]
#                   [:isub id a b] [:imul id a b]
#                   [:icmp-eq id a b] [:bint id cmp-id]
#                   [:band-imm id v 2147483647] ...]
#    :return <ssa-value-id>}
# Value ids are sequential integers starting at 0, in
# emission order; the :instructions list records ONLY the
# IR instructions the original emits (the stack simulation
# itself emits nothing).
#
# Deviations from the original (each documented):
#  D1 — Push32 emits iconst I64 42 in the original
#       (:114 "Placeholder: real impl reads immediate").
#       The immediate bytes are NEVER read: each bytecode
#       byte is its own opcode, so a Push32 consumes no
#       following byte. This file reproduces the placeholder
#       exactly (every Push32 -> [:iconst id 42]).
#  D2 — stack underflow is silently ignored in the original
#       (Pop/Dup/Add/Sub/Mul/Eq/ReadOnly guard on the stack
#       length and do nothing when it is too short). This
#       file reproduces the silent no-op exactly.
#  D3 — Swap, Div, Lt, Jmp, JmpIf and Print fall through the
#       original's `_ => {}` (:208) and emit NOTHING: the
#       stack is left exactly as it was (a Div does not
#       divide; a Swap does not swap). This file reproduces
#       the no-op exactly.
#  D4 — Stream, PolicyCheck and Seal read the stack top but
#       emit no IR (placeholders: telemetry bus / policy
#       registry / Blake3 seal are not called). Reproduced
#       as no-ops here.
#  D5 — stack_limit = 256 is declared (:108) but NEVER
#       enforced in the original. This file does not enforce
#       it either (300 Push32s compile to 300 iconsts).
#  D6 — the JITModule side effects of the original (making
#       a signature, declaring the function in the module,
#       the FunctionBuilderContext) are not reproduced:
#       there is no JIT here, only the IR data the builder
#       would have produced. The function name, signature
#       and linkage are recorded in the IR struct.
#  D7 — parse errors use (error ...) with the original's
#       exact message ("Unknown opcode: 0x{:02x}", lowercase
#       hex, :78); the first unknown byte aborts parsing,
#       as the original's collect() short-circuits.
#
# Public API:
#   (parse-bytecode bytes) -> array of opcode keywords
#     (throws "Unknown opcode: 0x.." on the first bad byte)
#   (compile-to-ir opcodes) -> IR struct (see above)
#   opcode-table — byte -> opcode keyword
#   (opcode-byte kw) -> byte value

(def opcode-table
  {1 :push32 2 :pop 3 :dup 4 :swap
   16 :add 17 :sub 18 :mul 19 :div
   32 :eq 33 :lt 48 :jmp 49 :jmp-if
   64 :stream 65 :policy-check 66 :seal
   67 :read-only 80 :print 255 :halt})

(def opcode-bytes
  {:push32 1 :pop 2 :dup 3 :swap 4
   :add 16 :sub 17 :mul 18 :div 19
   :eq 32 :lt 33 :jmp 48 :jmp-if 49
   :stream 64 :policy-check 65 :seal 66
   :read-only 67 :print 80 :halt 255})

(defn opcode-byte
  "Opcode keyword -> byte value."
  [kw]
  (get opcode-bytes kw))

(defn parse-bytecode
  "Parse a byte string into an array of opcode keywords.
   Throws (error \"Unknown opcode: 0x..\") on the first
   unknown byte, exactly as the original."
  [bytes]
  (let [opcodes @[]]
    (each b (string/bytes bytes)
      (let [op (get opcode-table b)]
        (if (nil? op)
          (error (string/format "Unknown opcode: 0x%02x" b))
          (array/push opcodes op))))
    opcodes))

(defn- next-id!
  "Allocate the next SSA value id from the counter array."
  [counter]
  (let [id (get counter 0)]
    (put counter 0 (+ id 1))
    id))

(defn compile-to-ir
  "Compile an opcode array to the IR struct. The stack is
   simulated as a list of SSA value ids; instructions are
   emitted exactly as the original emits them."
  [opcodes]
  (let [instructions @[]
        stack @[]
        counter @[0]]
    (var ret nil)
    (var halted false)
    (each op opcodes
      (when (not halted)
        (cond
          (= op :push32)
          (let [id (next-id! counter)]
            (array/push instructions [:iconst id 42])
            (array/push stack id))
          (= op :pop)
          (when (not (empty? stack))
            (array/pop stack))
          (= op :dup)
          (when (not (empty? stack))
            (array/push stack (last stack)))
          (= op :add)
          (when (>= (length stack) 2)
            (let [b (array/pop stack)
                  a (array/pop stack)
                  id (next-id! counter)]
              (array/push instructions [:iadd id a b])
              (array/push stack id)))
          (= op :sub)
          (when (>= (length stack) 2)
            (let [b (array/pop stack)
                  a (array/pop stack)
                  id (next-id! counter)]
              (array/push instructions [:isub id a b])
              (array/push stack id)))
          (= op :mul)
          (when (>= (length stack) 2)
            (let [b (array/pop stack)
                  a (array/pop stack)
                  id (next-id! counter)]
              (array/push instructions [:imul id a b])
              (array/push stack id)))
          (= op :eq)
          (when (>= (length stack) 2)
            (let [b (array/pop stack)
                  a (array/pop stack)
                  cmp (next-id! counter)
                  res (next-id! counter)]
              (array/push instructions [:icmp-eq cmp a b])
              (array/push instructions [:bint res cmp])
              (array/push stack res)))
          (= op :read-only)
          (when (not (empty? stack))
            (let [v (array/pop stack)
                  id (next-id! counter)]
              (array/push instructions [:band-imm id v 2147483647])
              (array/push stack id)))
          (= op :halt)
          (do (if (empty? stack)
                (let [id (next-id! counter)]
                  (array/push instructions [:iconst id 0])
                  (set ret id))
                (set ret (array/pop stack)))
              (set halted true))
          # :swap :div :lt :jmp :jmp-if :print :stream
          # :policy-check :seal — the original's `_ => {}`
          # and placeholder arms: no IR, stack unchanged.
          :else nil)))
    (when (nil? ret)
      (if (empty? stack)
        (let [id (next-id! counter)]
          (array/push instructions [:iconst id 0])
          (set ret id))
        (set ret (array/pop stack))))
    {:name "emojiscript_main"
     :signature "() -> i64"
     :linkage :local
     :instructions (tuple ;instructions)
     :return ret}))
