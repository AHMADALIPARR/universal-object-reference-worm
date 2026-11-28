# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-emojiscript-codegen.janet — tests for K100.
#
# K100 is EXCLUDED-STUB: the native codegen in
# native/cranelift-backend.rs returns Ok(vec![]) — zero
# bytes — unconditionally, for every input. There is no
# code generator to test. This file asserts the stub is
# DOCUMENTED with exact evidence and that every codegen
# entry point FAILS CLOSED instead of returning a false
# Ok, and that the real parts of the pipeline (parse, IR,
# target dispatch) still behave as the original specifies.
#
# Run: janet test-emojiscript-codegen.janet   (from kernels/arithmetic/).

(import ./emojiscript-ir :as ir)
(import ./emojiscript-codegen :as cg)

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

(def good-ir (ir/compile-to-ir [:push32 :push32 :add :halt]))
(def good-bytes (bytes-of :push32 :push32 :add :halt))

# --- the stub is documented ---------------------------------------------------------

(check "stub evidence names the branch, dir and file"
  [(get cg/stub-evidence :branch) (get cg/stub-evidence :dir)
   (get cg/stub-evidence :file)]
  ["preserved/original-bridge" "native" "cranelift-backend.rs"])
(check "stub evidence status is EXCLUDED-STUB"
  (get cg/stub-evidence :status)
  "EXCLUDED-STUB")
(check "stub evidence names all three stub functions"
  (get cg/stub-evidence :functions)
  ["finalize_to_native" "X64CodeGenerator::generate"
   "Arm64CodeGenerator::generate"])
(check "stub evidence records the Ok(vec![]) defect"
  (get cg/stub-evidence :defect)
  "codegen is a stub: every entry point returns Ok(vec![]) — zero bytes of native code, unconditionally")

# --- every codegen entry point fails closed ----------------------------------------------

(check-err "finalize-to-native fails closed (no false Ok)"
  (fn [] (cg/finalize-to-native good-ir))
  "codegen is a stub")
(check-err "x64-generate fails closed"
  (fn [] (cg/x64-generate good-ir))
  "codegen is a stub")
(check-err "arm64-generate fails closed"
  (fn [] (cg/arm64-generate good-ir))
  "codegen is a stub")
(check-err "compile-to-native x86_64 fails closed"
  (fn [] (cg/compile-to-native good-ir "x86_64"))
  "codegen is a stub")
(check-err "compile-to-native aarch64 fails closed"
  (fn [] (cg/compile-to-native good-ir "aarch64"))
  "codegen is a stub")

# --- the real target dispatch is preserved ------------------------------------------------

(check-err "compile-to-native rejects an unknown target with the original's message"
  (fn [] (cg/compile-to-native good-ir "riscv64"))
  "Unsupported target: riscv64")
(check-err "end-to-end: unknown target errors after parse+IR"
  (fn [] (cg/compile-emojiscript-to-native good-bytes "wasm32"))
  "Unsupported target: wasm32")
(check-err "end-to-end: x86_64 reaches the stub and fails closed"
  (fn [] (cg/compile-emojiscript-to-native good-bytes "x86_64"))
  "codegen is a stub")
(check-err "end-to-end: aarch64 reaches the stub and fails closed"
  (fn [] (cg/compile-emojiscript-to-native good-bytes "aarch64"))
  "codegen is a stub")

# --- parse errors propagate before any codegen ----------------------------------------------

(check-err "end-to-end: bad bytecode errors on parse, not on codegen"
  (fn [] (cg/compile-emojiscript-to-native
           (let [b @""] (buffer/push-byte b 153) (string b))
           "x86_64"))
  "Unknown opcode: 0x99")

# --- the input to the stub boundary is real IR (K99) -----------------------------------------

(check "the IR handed to the stub is the real K99 IR"
  good-ir
  {:name "emojiscript_main" :signature "() -> i64" :linkage :local
   :instructions [[:iconst 0 42] [:iconst 1 42] [:iadd 2 0 1]]
   :return 2})

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
