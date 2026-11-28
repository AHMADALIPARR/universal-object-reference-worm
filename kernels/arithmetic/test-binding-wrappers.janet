# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-binding-wrappers.janet — tests for K102.
#
# The original (native/binding.cc) has REAL dispatch logic
# (load, loaded-check, arg-count-check) and STUB verify
# bodies (constant Number 1). This file proves the Janet
# version keeps the real dispatch, dispatches to REAL
# verifiers by default (K88/K92/K96), and reproduces the
# stub's observable behavior ONLY when stub symbols are
# loaded — proving the defect lives in the symbol.
#
# Run: janet test-binding-wrappers.janet   (from kernels/arithmetic/).

(import ./binding-wrappers :as bw)
(import ./blake3 :as b3)
(import ./ed25519-verify :as e)
(import ../memory/mutation-validate-gate :as mg)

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

(defn s64 [n] (int/s64 n))

(defn u64le
  [n]
  (let [buf @""]
    (for i 0 8
      (buffer/push-byte buf (scan-number (string (band (brshift (int/s64 n) (* i 8)) (int/s64 255))))))
    (string buf)))

(defn u32le
  [n]
  (let [buf @""]
    (for i 0 4
      (buffer/push-byte buf (scan-number (string (band (brshift (int/s64 n) (* i 8)) (int/s64 255))))))
    (string buf)))

(defn make-event [&opt target]
  (let [t (if (nil? target) 0 target)]
    (string (u64le 1) (u64le 5) (u64le 6) (u64le 7)
            (u64le t) (u32le 1) (u32le 0)
            (u64le 4096) (u64le 8192))))

(def good-payload "test payload")
(def good-digest (b3/blake3 good-payload))
(def bad-digest (let [b (string/bytes good-digest)
                      buf @""]
                  (for i 0 32
                    (buffer/push-byte buf (if (= i 0) (bxor (get b i) 255) (get b i))))
                  (string buf)))
(def rfc2-msg (e/hex->bytes "72"))
(def rfc2-sig (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"))
(def rfc2-pk (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
(def bad-sig (let [b (string/bytes rfc2-sig)
                   buf @""]
               (for i 0 64
                 (buffer/push-byte buf (if (= i 0) (bxor (get b i) 1) (get b i))))
               (string buf)))

# --- not loaded ---------------------------------------------------------------------

(check "starts unloaded"
  (bw/asm-library-loaded?) false)
(check-err "validate-mutation before load errors"
  (fn [] (bw/validate-mutation (make-event) (s64 10) nil))
  "ASM library not loaded")
(check-err "verify-blake3 before load errors"
  (fn [] (bw/verify-blake3 good-payload 12 good-digest))
  "ASM library not loaded")
(check-err "verify-ed25519 before load errors"
  (fn [] (bw/verify-ed25519 rfc2-msg 1 rfc2-sig rfc2-pk))
  "ASM library not loaded")

# --- loader errors ----------------------------------------------------------------------

(check-err "load with no path errors (Missing library path)"
  (fn [] (bw/load-asm-library nil))
  "Missing library path")
(check-err "load with an empty path errors"
  (fn [] (bw/load-asm-library ""))
  "Missing library path")
(check-err "default loader fails honestly (no dlopen in Janet)"
  (fn [] (bw/load-asm-library "/nonexistent/lib.so"))
  "dlopen failed")
(check-err "loader returning incomplete symbols errors"
  (fn [] (bw/load-asm-library "fake.so"
           (fn [path] {:blake3-verify (fn [& a] 1)})))
  "Failed to load ASM symbols")
(check-err "loader that throws propagates its error"
  (fn [] (bw/load-asm-library "fake.so"
           (fn [path] (error "custom dlerror: file not found"))))
  "custom dlerror: file not found")
(check "still unloaded after failed loads"
  (bw/asm-library-loaded?) false)

# --- load the real symbols -------------------------------------------------------------------

(check "load with real symbols returns true"
  (bw/load-asm-library "real.so" (fn [path] bw/real-symbols))
  true)
(check "loaded after a successful load"
  (bw/asm-library-loaded?) true)

# --- dispatch to the REAL verifiers ------------------------------------------------------------

(check "real dispatch: blake3 accepts a good digest"
  (bw/verify-blake3 good-payload 12 good-digest) 1)
(check "real dispatch: blake3 rejects a bad digest"
  (bw/verify-blake3 good-payload 12 bad-digest) 0)
(check "real dispatch: ed25519 accepts a valid signature"
  (bw/verify-ed25519 rfc2-msg 1 rfc2-sig rfc2-pk) 1)
(check "real dispatch: ed25519 rejects a bad signature"
  (bw/verify-ed25519 rfc2-msg 1 bad-sig rfc2-pk) 0)
(check "real dispatch: mutation gate passes a valid event"
  (bw/validate-mutation (make-event) (s64 10) nil) 1)
(check "real dispatch: mutation gate fails a bad event (target 99 of 10)"
  (bw/validate-mutation (make-event 99) (s64 10) nil) 0)

# --- arg-count checks (after load) ------------------------------------------------------------------

(check-err "validate-mutation with 2 args errors"
  (fn [] (bw/validate-mutation (make-event) (s64 10)))
  "Invalid argument count")
(check-err "verify-blake3 with 2 args errors"
  (fn [] (bw/verify-blake3 good-payload 12))
  "Invalid argument count")
(check-err "verify-ed25519 with 3 args errors"
  (fn [] (bw/verify-ed25519 rfc2-msg 1 rfc2-sig))
  "Invalid argument count")
(check "extra args are ignored (only the minimum is checked)"
  (bw/verify-blake3 good-payload 12 good-digest "extra" "args") 1)

# --- reload with STUB symbols: the defect lives in the symbol -----------------------------------------

(check "reload with stub symbols returns true"
  (bw/load-asm-library "stub.so" (fn [path] bw/stub-symbols))
  true)
(check "stub dispatch: blake3 accepts a BAD digest (the C++ stub behavior)"
  (bw/verify-blake3 good-payload 12 bad-digest) 1)
(check "stub dispatch: ed25519 accepts a BAD signature"
  (bw/verify-ed25519 rfc2-msg 1 bad-sig rfc2-pk) 1)
(check "stub dispatch: mutation gate passes a BAD event (target 99 of 10)"
  (bw/validate-mutation (make-event 99) (s64 10) nil) 1)
(check-err "stub dispatch: arg-count checks still apply"
  (fn [] (bw/verify-blake3 good-payload 12))
  "Invalid argument count")

# --- reload with real symbols again ----------------------------------------------------------------------

(check "reload with real symbols restores real dispatch"
  (bw/load-asm-library "real.so" (fn [path] bw/real-symbols))
  true)
(check "real dispatch restored: bad digest rejected again"
  (bw/verify-blake3 good-payload 12 bad-digest) 0)

# --- the evidence record -----------------------------------------------------------------------------------

(check "binding evidence names the branch, dir, file and module"
  [(get bw/binding-evidence :branch) (get bw/binding-evidence :dir)
   (get bw/binding-evidence :file) (get bw/binding-evidence :module)]
  ["preserved/original-bridge" "native" "binding.cc" "skclisp_native"])
(check "binding evidence names the four exports"
  (get bw/binding-evidence :exports)
  ["loadAsmLibrary" "validateMutation" "verifyBlake3" "verifyEd25519"])
(check "binding evidence records the constant-1 defect"
  (get bw/binding-evidence :defect)
  "the three wrappers return constant Number 1 without calling the loaded ASM symbols")

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
