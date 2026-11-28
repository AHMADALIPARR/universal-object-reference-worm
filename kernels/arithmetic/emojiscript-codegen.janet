# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/emojiscript-codegen.janet — EmojiScript
# native code generation (K100).
#
# *** EXCLUDED-STUB — there is no code generator to
# translate. This file documents the stub with exact source
# evidence and FAILS CLOSED on every codegen entry point
# instead of returning the stub's false Ok(vec![]). ***
#
# Original: native/cranelift-backend.rs.
# THE STUB EVIDENCE (exact source citations — read, not fixed):
#   cranelift-backend.rs:224-228 (finalize_to_native)
#     "/// Finalize + generate x64 or ARM64 native code"
#     "pub fn finalize_to_native(&mut self, func: Function)"
#     "    -> Result<Vec<u8>, String> {"
#     "    // In production, this would use Cranelift's native backends"
#     "    // For now, return a placeholder bytecode"
#     "    Ok(vec![])"
#   cranelift-backend.rs:239-243 (X64CodeGenerator::generate)
#     "/// Generate x86_64 machine code from Cranelift IR"
#     "pub fn generate(ir: &Function) -> Result<Vec<u8>, String> {"
#     "    // Placeholder: Real implementation uses Cranelift's x86_64 backend"
#     "    // Output: native x86_64 opcodes"
#     "    Ok(vec![])"
#   cranelift-backend.rs:254-258 (Arm64CodeGenerator::generate)
#     "/// Generate ARM64 machine code from Cranelift IR"
#     "pub fn generate(ir: &Function) -> Result<Vec<u8>, String> {"
#     "    // Placeholder: Real implementation uses Cranelift's ARM64 backend"
#     "    // Output: native ARM64 opcodes"
#     "    Ok(vec![])"
#   All three codegen entry points return Ok(vec![]) — an
#   EMPTY byte vector — unconditionally, for ANY input. A
#   caller that treats Ok as success (as the Rust test
#   test_compile_simple_program does, :301-311, asserting
#   only result.is_ok()) believes it has native code when
#   it has zero bytes.
#   The file cannot even build as written: its Cranelift
#   imports (cranelift, cranelift_jit, cranelift_module,
#   :4-6) have NO matching dependencies in
#   native/Cargo.toml or native/Cargo.lock, and neither
#   native/src/lib.rs nor native/crypto-wasm.rs includes
#   cranelift-backend.rs as a module — it is a standalone
#   file outside the crate. The Rust crate was NEVER
#   compiled on this host (no cargo/rustc).
#
# What IS real in this file (translated in K99): the opcode
# alphabet, parse_bytecode, and compile_to_ir (which builds
# a Cranelift Function in memory). The boundary this file
# implements honestly is: parse + IR succeed (K99), and
# code generation FAILS CLOSED with an error, because the
# original produces no native code at all.
#
# The one REAL behavior in compile_emojiscript_to_native
# (:265-283) that this file reproduces: the target dispatch.
# An unknown target returns Err("Unsupported target: {}")
# — AFTER parsing and IR compilation, so a bad bytecode
# errors on parse first, and a good bytecode with a bad
# target errors on the target. The two real targets both
# reach the stub, which this file reports as an error
# instead of Ok(vec![]).
#
# Public API (all codegen entry points FAIL CLOSED):
#   (compile-to-native ir target) -> throws
#   (finalize-to-native ir) -> throws
#   (x64-generate ir) -> throws
#   (arm64-generate ir) -> throws
#   (compile-emojiscript-to-native bytecode target)
#     -> throws ("Unsupported target: ..." for a bad
#        target; the stub error for x86_64/aarch64;
#        "Unknown opcode: 0x.." for bad bytecode)
#   stub-evidence — the cited source lines.

(import ./emojiscript-ir :as ir)

# Provenance is branch-qualified: the original lives on
# preserved/original-bridge (dir native), not in the working tree.
(def stub-evidence
  {:branch "preserved/original-bridge"
   :dir "native"
   :file "cranelift-backend.rs"
   :functions ["finalize_to_native" "X64CodeGenerator::generate"
               "Arm64CodeGenerator::generate"]
   :lines
   ["224-228: finalize_to_native — \"In production, this would use Cranelift's native backends\" / \"For now, return a placeholder bytecode\" / Ok(vec![])"
    "239-243: X64CodeGenerator::generate — \"Placeholder: Real implementation uses Cranelift's x86_64 backend\" / Ok(vec![])"
    "254-258: Arm64CodeGenerator::generate — \"Placeholder: Real implementation uses Cranelift's ARM64 backend\" / Ok(vec![])"
    "265-283: compile_emojiscript_to_native — real parse + IR, then target dispatch; unknown target => Err(\"Unsupported target: {}\")"
    "4-6: use cranelift::prelude::*; use cranelift_jit::{...}; use cranelift_module::{...} — no matching deps in the preserved branch Cargo.toml or Cargo.lock (dir: native); file is not a module of the crate"]
   :defect "codegen is a stub: every entry point returns Ok(vec![]) — zero bytes of native code, unconditionally"
   :status "EXCLUDED-STUB"})

(def stub-error
  "codegen is a stub (preserved/original-bridge: cranelift-backend.rs, dir native): finalize_to_native, X64CodeGenerator::generate and Arm64CodeGenerator::generate all return Ok(vec![]) — no native code is generated")

(defn finalize-to-native
  "FAILS CLOSED. The original returns Ok(vec![]) here;
   this file refuses to report empty bytes as native code."
  [ir-func]
  (error stub-error))

(defn x64-generate
  "FAILS CLOSED. The original returns Ok(vec![]) here."
  [ir-func]
  (error stub-error))

(defn arm64-generate
  "FAILS CLOSED. The original returns Ok(vec![]) here."
  [ir-func]
  (error stub-error))

(defn compile-to-native
  "FAILS CLOSED on the real targets; the original's exact
   \"Unsupported target: ...\" error on any other target.
   (The original dispatches after IR compilation, so this
   takes the IR struct, not bytecode.)"
  [ir-func target]
  (cond
    (= target "x86_64") (x64-generate ir-func)
    (= target "aarch64") (arm64-generate ir-func)
    :else (error (string "Unsupported target: " target))))

(defn compile-emojiscript-to-native
  "End-to-end entry point (original :265-283): parse, then
   IR, then target dispatch. Parse errors propagate first
   (\"Unknown opcode: 0x..\"); a good program with a bad
   target gives \"Unsupported target: ...\"; a good program
   with a real target reaches the stub and fails closed."
  [bytecode target]
  (let [opcodes (ir/parse-bytecode bytecode)
        ir-func (ir/compile-to-ir opcodes)]
    (compile-to-native ir-func target)))
