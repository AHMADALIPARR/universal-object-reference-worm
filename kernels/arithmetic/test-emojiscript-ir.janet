# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-emojiscript-ir.janet — tests for K99.
#
# The translator is translated from
# native/cranelift-backend.rs (parse_bytecode :69-82,
# compile_to_ir :85-221). The Cranelift deps are not in
# Cargo.toml/Cargo.lock, so the original cannot build as-is;
# the tests assert the IR data the builder would produce,
# including its placeholders and silent no-ops.
#
# Run: janet test-emojiscript-ir.janet   (from kernels/arithmetic/).

(import ./emojiscript-ir :as ir)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn bytes-of
  "Build a byte string from opcode keywords."
  [& kws]
  (let [buf @""]
    (each kw kws
      (buffer/push-byte buf (ir/opcode-byte kw)))
    (string buf)))

# --- parse-bytecode ------------------------------------------------------------

(check "Rust test: parse 01 02 03 FF gives 4 opcodes"
  (ir/parse-bytecode (bytes-of :push32 :pop :dup :halt))
  @[:push32 :pop :dup :halt])
(check "parse all 19 opcodes"
  (ir/parse-bytecode (bytes-of :push32 :pop :dup :swap :add :sub :mul :div
                               :eq :lt :jmp :jmp-if :stream :policy-check
                               :seal :read-only :print :halt))
  @[:push32 :pop :dup :swap :add :sub :mul :div
    :eq :lt :jmp :jmp-if :stream :policy-check
    :seal :read-only :print :halt])
(check "parse empty input gives no opcodes"
  (ir/parse-bytecode "")
  @[])
(check-err "parse unknown opcode 0x05 errors"
  (fn [] (ir/parse-bytecode (let [b @""] (buffer/push-byte b 5) (string b))))
  "Unknown opcode: 0x05")
(check-err "parse unknown opcode 0x00 errors"
  (fn [] (ir/parse-bytecode (let [b @""] (buffer/push-byte b 0) (string b))))
  "Unknown opcode: 0x00")
(check-err "parse unknown opcode 0xfe errors (lowercase hex)"
  (fn [] (ir/parse-bytecode (let [b @""] (buffer/push-byte b 254) (string b))))
  "Unknown opcode: 0xfe")
(check-err "parse aborts at the first unknown byte"
  (fn [] (ir/parse-bytecode (let [b @""]
                              (buffer/push-byte b 1)
                              (buffer/push-byte b 153)
                              (buffer/push-byte b 154)
                              (string b))))
  "Unknown opcode: 0x99")

# --- compile_to_ir: the Rust test program ----------------------------------------

(check "Rust test: Push,Push,Add,Halt compiles to iconst/iadd IR"
  (ir/compile-to-ir [:push32 :push32 :add :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42] [:iadd 2 0 1]]
   :return 2})

# --- compile_to_ir: returns and empty programs -------------------------------------

(check "empty program returns iconst 0"
  (ir/compile-to-ir [])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 0]]
   :return 0})
(check "Halt alone returns iconst 0"
  (ir/compile-to-ir [:halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 0]]
   :return 0})
(check "Push,Halt returns the pushed value"
  (ir/compile-to-ir [:push32 :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42]]
   :return 0})
(check "default return is the stack top"
  (ir/compile-to-ir [:push32 :push32])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42]]
   :return 1})
(check "Halt ends compilation: opcodes after Halt are ignored"
  (ir/compile-to-ir [:push32 :halt :push32 :add])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42]]
   :return 0})

# --- compile_to_ir: arithmetic and comparison -----------------------------------------

(check "Sub emits isub"
  (ir/compile-to-ir [:push32 :push32 :sub :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42] [:isub 2 0 1]]
   :return 2})
(check "Mul emits imul"
  (ir/compile-to-ir [:push32 :push32 :mul :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42] [:imul 2 0 1]]
   :return 2})
(check "Eq emits icmp-eq then bint"
  (ir/compile-to-ir [:push32 :push32 :eq :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42] [:icmp-eq 2 0 1] [:bint 3 2]]
   :return 3})
(check "ReadOnly emits band-imm 0x7FFFFFFF on the top"
  (ir/compile-to-ir [:push32 :read-only :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:band-imm 1 0 2147483647]]
   :return 1})
(check "Dup duplicates the top value id (no new instruction)"
  (ir/compile-to-ir [:push32 :dup :add :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iadd 1 0 0]]
   :return 1})
(check "Pop removes the top"
  (ir/compile-to-ir [:push32 :push32 :pop :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42]]
   :return 0})

# --- compile_to_ir: silent no-ops ---------------------------------------------------------

(check "Add with one element is a silent no-op (underflow ignored)"
  (ir/compile-to-ir [:push32 :add :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42]]
   :return 0})
(check "Add with an empty stack is a silent no-op"
  (ir/compile-to-ir [:add :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 0]]
   :return 0})
(check "Pop on an empty stack is a silent no-op"
  (ir/compile-to-ir [:pop :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 0]]
   :return 0})
(check "Dup on an empty stack is a silent no-op"
  (ir/compile-to-ir [:dup :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 0]]
   :return 0})
(check "Swap emits nothing (the _ => {} arm): stack order unchanged"
  (ir/compile-to-ir [:push32 :push32 :swap :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42]]
   :return 1})
(check "Div emits nothing (does not divide)"
  (ir/compile-to-ir [:push32 :push32 :div :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42]]
   :return 1})
(check "Lt, Jmp, JmpIf, Print emit nothing"
  (ir/compile-to-ir [:push32 :lt :jmp :jmp-if :print :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42]]
   :return 0})
(check "Stream, PolicyCheck, Seal emit nothing (placeholders)"
  (ir/compile-to-ir [:push32 :stream :policy-check :seal :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42]]
   :return 0})
(check "ReadOnly on an empty stack is a silent no-op"
  (ir/compile-to-ir [:read-only :halt])
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 0]]
   :return 0})

# --- compile_to_ir: stack_limit unenforced (D5) ----------------------------------------------

(check "stack_limit 256 is unenforced: 300 Push32s compile"
  (do (def many @[])
      (for i 0 300 (array/push many :push32))
      (length (get (ir/compile-to-ir many) :instructions)))
  300)

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
