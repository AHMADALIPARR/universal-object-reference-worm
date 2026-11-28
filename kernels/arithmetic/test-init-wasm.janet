# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-init-wasm.janet — tests for K101.
#
# The original (native/src/lib.rs:340-345, identical in
# crypto-wasm.rs:353-357) is #[wasm_bindgen(start)] and
# installs the console-error panic hook once (the feature
# is default-enabled in Cargo.toml:19). This file proves
# the Janet model starts uninitialized, installs once, and
# is a no-op on the second call.
#
# Run: janet test-init-wasm.janet   (from kernels/arithmetic/).

(import ./init-wasm :as w)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(check "starts uninitialized"
  (w/wasm-initialized?) false)
(check "state starts uninitialized"
  [(get w/wasm-state :initialized) (get w/wasm-state :panic-hook-installed)]
  [false false])
(check "first init installs the hook (feature default-enabled)"
  (w/init-wasm)
  {:initialized true :panic-hook-installed true})
(check "initialized after first init"
  (w/wasm-initialized?) true)
(check "second init is a no-op (set_once semantics)"
  (w/init-wasm)
  {:initialized true :panic-hook-installed true})
(check "state unchanged after the second init"
  [(get w/wasm-state :initialized) (get w/wasm-state :panic-hook-installed)]
  [true true])

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
