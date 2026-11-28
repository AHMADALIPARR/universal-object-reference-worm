# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/binding-wrappers.janet — Node.js binding
# wrappers (K102).
#
# Original: native/binding.cc (LoadAsmLibrary,
# ValidateMutation, VerifyBlake3, VerifyEd25519; module
# `skclisp_native`, exports loadAsmLibrary,
# validateMutation, verifyBlake3, verifyEd25519). The C++
# was never compiled on this host (no node-gyp build, no
# .node in the tree); this is translated from the source as
# read.
#
# WHAT IS REAL (translated faithfully):
#   LoadAsmLibrary (:61-95): <1 arg -> TypeError "Missing
#     library path"; dlopen failure -> Error(dlerror());
#     any of the three symbols missing -> Error("Failed to
#     load ASM symbols"); success -> Boolean true. The
#     handle is leaked (never dlclosed).
#   The three wrappers (:101-171): not loaded -> Error("ASM
#     library not loaded"); too few args -> TypeError
#     "Invalid argument count" (ValidateMutation < 3,
#     VerifyBlake3 < 3, VerifyEd25519 < 4). Extra args are
#     ignored (only the minimum is checked).
#   The typedefs (:32-51): MutationValidateGate takes 3
#     args (event, store, result); Blake3Verify takes 4
#     (payload, length, digest, result); Ed25519Verify takes
#     5 (message, length, signature, public_key, result).
#
# WHAT IS STUB (documented, NOT reproduced as behavior):
#   binding.cc:119 "For now: stub implementation (returns 1
#     = pass)" — ValidateMutation returns constant Number 1
#     without calling the loaded symbol.
#   binding.cc:144 "Stub: returns 1 = valid" — VerifyBlake3
#     returns constant Number 1.
#   binding.cc:169 "Stub: returns 1 = valid" —
#     VerifyEd25519 returns constant Number 1.
#   This file instead DISPATCHES to the loaded symbol and
#   returns its result. The constant-1 behavior is kept
#   only as stub-symbols (a symbol table of constant-1
#   functions), so the tests can prove the defect lives in
#   the symbol the loader resolves — loading stub-symbols
#   makes a bad digest verify as 1, exactly as the C++
#   stub does.
#
# Deviations from the original (each documented):
#  D1 — Janet has no dlopen/dlsym. The loader is INJECTED:
#       (load-asm-library path loader-fn), where loader-fn
#       takes a path and returns a symbol table (or throws
#       with the dlopen failure message). The DEFAULT loader
#       throws, honestly: there is no native library to open
#       from Janet. Tests inject loaders that return
#       real-symbols (adapters over K88/K92/K96) or
#       stub-symbols (constant 1). The missing-path, load-
#       failure, and missing-symbol error paths are the
#       original's, reproduced exactly.
#  D2 — the wrappers' return value is the loaded symbol's
#       return (1 = pass/valid, 0 = fail/invalid), matching
#       the NASM functions' eax return and the value the
#       Node wrapper would surface. The original stub's
#       constant Number 1 is NOT the return; see stub-symbols.
#  D3 — the result-pointer / length arguments are accepted
#       (they count toward the arg-count check) and then
#       ignored: Janet strings carry their own length, and
#       the symbol's numeric return IS the result (the NASM
#       also returns 1/0 in eax alongside writing the result
#       struct). ValidateMutation takes (event-bytes,
#       store-count, _result); VerifyBlake3 takes (payload,
#       payload-length, expected-digest); VerifyEd25519
#       takes (message, message-length, signature,
#       public-key).
#  D4 — ABI mismatch (documented, not fixed): the Blake3Verify
#       typedef (binding.cc:38-43) takes 4 args with the
#       result as the 4th — matching the STUB blake3 layout
#       (digest-verifier.asm: result in rcx) but NOT the
#       PROD layout (digest-verifier-prod.asm: result in r8,
#       a 5th argument). Loading the prod .so under this
#       typedef would call it with the wrong signature.
#       The Janet symbols are plain functions, so there is
#       no ABI to mismatch; the mismatch is recorded in
#       binding-evidence.
#  D5 — the leaked handle: the original never dlcloses.
#       Janet has no handles; reloading simply replaces
#       the symbol table (the old table is dropped, not
#       leaked in any observable way).
#
# Public API:
#   (load-asm-library path &opt loader-fn) -> true
#     (throws "Missing library path" / loader error /
#      "Failed to load ASM symbols")
#   (validate-mutation event-bytes store-count &opt result)
#     -> 1 or 0 (dispatches to the loaded symbol)
#   (verify-blake3 payload payload-length expected-digest)
#     -> 1 or 0
#   (verify-ed25519 message message-length signature public-key)
#     -> 1 or 0
#   (asm-library-loaded?) -> bool
#   real-symbols — adapters over K88 (blake3-verify),
#     K92 (ed25519-verify), K96 (mutation-validate-gate)
#   stub-symbols — constant-1 functions (the stub model)
#   binding-evidence — the cited source lines.

(import ./blake3-verify :as b3v)
(import ./ed25519-verify :as e)
(import ../memory/mutation-validate-gate :as mg)

# Provenance is branch-qualified: the original lives on
# preserved/original-bridge (dir native), not in the working tree.
(def binding-evidence
  {:branch "preserved/original-bridge"
   :dir "native"
   :file "binding.cc"
   :module "skclisp_native"
   :exports ["loadAsmLibrary" "validateMutation"
             "verifyBlake3" "verifyEd25519"]
   :lines
   ["65-70: args.Length() < 1 => TypeError \"Missing library path\""
    "73-80: dlopen fail => Error(dlerror())"
    "83-92: any symbol missing => Error \"Failed to load ASM symbols\""
    "94: success => Boolean true; handle leaked (never dlclosed)"
    "105-110: ValidateMutation not loaded => Error \"ASM library not loaded\""
    "112-117: ValidateMutation args < 3 => TypeError \"Invalid argument count\""
    "119: ValidateMutation — \"For now: stub implementation (returns 1 = pass)\" / Number 1"
    "130-135: VerifyBlake3 not loaded => Error \"ASM library not loaded\""
    "137-142: VerifyBlake3 args < 3 => TypeError \"Invalid argument count\""
    "144: VerifyBlake3 — \"Stub: returns 1 = valid\" / Number 1"
    "155-160: VerifyEd25519 not loaded => Error \"ASM library not loaded\""
    "162-167: VerifyEd25519 args < 4 => TypeError \"Invalid argument count\""
    "169: VerifyEd25519 — \"Stub: returns 1 = valid\" / Number 1"
    "38-43: Blake3Verify typedef takes 4 args (result 4th) — matches the STUB blake3 layout (result in rcx), NOT the PROD layout (result in r8, 5th arg)"]
   :defect "the three wrappers return constant Number 1 without calling the loaded ASM symbols"
   :dispatch "real: load + loaded-check + arg-count-check; stub: the verify bodies"})

(def loader-state
  @{:loaded false :path nil :symbols nil})

(defn- default-loader
  "The default loader: Janet cannot dlopen, so loading a
   native library path always fails (honestly, with the
   path in the message, as dlerror() would report it)."
  [path]
  (error (string "dlopen failed: no native library loading in Janet (cannot open " path ")")))

(defn load-asm-library
  "Load the ASM library at path, resolving the three
   symbols via loader-fn (default: default-loader, which
   always fails — see D1). Returns true on success.
   Throws \"Missing library path\" (no path), the loader's
   error (load failure), or \"Failed to load ASM symbols\"
   (any of the three symbols missing)."
  [path &opt loader-fn]
  (when (or (nil? path) (= path ""))
    (error "Missing library path"))
  (let [load (if (nil? loader-fn) default-loader loader-fn)
        symbols (load path)]
    (when (or (nil? (get symbols :mutation-validate-gate))
              (nil? (get symbols :blake3-verify))
              (nil? (get symbols :ed25519-verify)))
      (error "Failed to load ASM symbols"))
    (put loader-state :loaded true)
    (put loader-state :path path)
    (put loader-state :symbols symbols)
    true))

(defn asm-library-loaded?
  "True once (load-asm-library) has succeeded."
  []
  (get loader-state :loaded))

(defn- require-loaded
  []
  (when (not (get loader-state :loaded))
    (error "ASM library not loaded")))

(defn- require-args
  [args n]
  (when (< (length args) n)
    (error "Invalid argument count")))

# --- symbol tables ---------------------------------------------------------------

(def real-symbols
  "Adapters over the real Janet verifiers (K88/K92/K96).
   Each symbol returns 1 (pass/valid) or 0 (fail/invalid),
   as the NASM functions return in eax."
  {:mutation-validate-gate
   (fn [event-bytes store-count]
     (if (get (mg/mutation-validate-gate event-bytes store-count) :passes) 1 0))
   :blake3-verify
   (fn [payload expected-digest]
     (if (get (b3v/verify-blake3 payload expected-digest) :valid) 1 0))
   :ed25519-verify
   (fn [message signature public-key]
     (if (get (e/ed25519-verify message signature public-key) :valid) 1 0))})

(def stub-symbols
  "MODEL of the C++ stub bodies (binding.cc:119, :144,
   :169): every wrapper returns constant 1 without
   verifying anything. Loading this table reproduces the
   stub's observable behavior; it is never a verifier."
  {:mutation-validate-gate (fn [& args] 1)
   :blake3-verify (fn [& args] 1)
   :ed25519-verify (fn [& args] 1)})

# --- wrappers (real dispatch) ------------------------------------------------------

(defn validate-mutation
  "Dispatch to the loaded :mutation-validate-gate symbol.
   Takes (event-bytes store-count &opt _result); the result
   argument counts toward the 3-arg check and is ignored
   (see D3). Returns the symbol's 1/0."
  [& args]
  (require-loaded)
  (require-args args 3)
  ((get (get loader-state :symbols) :mutation-validate-gate)
   (get args 0) (get args 1)))

(defn verify-blake3
  "Dispatch to the loaded :blake3-verify symbol. Takes
   (payload payload-length expected-digest); the length
   counts toward the 3-arg check and is ignored (Janet
   strings carry their length). Returns the symbol's 1/0."
  [& args]
  (require-loaded)
  (require-args args 3)
  ((get (get loader-state :symbols) :blake3-verify)
   (get args 0) (get args 2)))

(defn verify-ed25519
  "Dispatch to the loaded :ed25519-verify symbol. Takes
   (message message-length signature public-key); the
   length counts toward the 4-arg check and is ignored.
   Returns the symbol's 1/0."
  [& args]
  (require-loaded)
  (require-args args 4)
  ((get (get loader-state :symbols) :ed25519-verify)
   (get args 0) (get args 2) (get args 3)))
