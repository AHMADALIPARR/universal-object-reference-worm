# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-jit-compile-policy.janet —
# reference equivalence tests for K78 (JIT compile policy).
#
# References:
#  R1 — backend/snap-os/bifrost/policy/jit_compile.pl:
#       opt_level_permitted (0 always, 1 needs trust
#       >= 64, 2 needs trust >= 128), gas_budget_valid
#       (Gas > 0, Gas <= allocation, default 1,000,000),
#       valid_jit_request (sealed + opt + gas).
#  R2 — backend/snap-os/soulvm/src/bridge.rs: gas =
#       body.len() * 10, opt_level hardcoded 1.
#  R3 — backend/snap-os/soulvm/src/jit/compiler.rs:
#       Cranelift flags (colocated libcalls false, PIC
#       false, opt_level "speed").
#  R4 — audit K78 point 9: the CLI gas default 0 fails
#       the Prolog policy.
#
# Run: janet test-jit-compile-policy.janet (from kernels/constraints/).

(import ./jit-compile-policy :as jit)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  (let [facts (jit/make-facts @{"alice" 200 "bob" 100 "carol" 40} @{})]
    # --- R1: opt levels ---
    (check "opt-0-always" (jit/opt-level-permitted? facts "carol" 0) true)
    (check "opt-0-unknown-soul" (jit/opt-level-permitted? facts "nobody" 0) true)
    (check "opt-1-trust-200" (jit/opt-level-permitted? facts "alice" 1) true)
    (check "opt-1-trust-100" (jit/opt-level-permitted? facts "bob" 1) true)
    (check "opt-1-trust-40" (jit/opt-level-permitted? facts "carol" 1) false)
    (check "opt-1-boundary-64"
           (jit/opt-level-permitted?
             (jit/make-facts @{"s" 64} @{}) "s" 1) true)
    (check "opt-1-boundary-63"
           (jit/opt-level-permitted?
             (jit/make-facts @{"s" 63} @{}) "s" 1) false)
    (check "opt-2-trust-200" (jit/opt-level-permitted? facts "alice" 2) true)
    (check "opt-2-trust-100" (jit/opt-level-permitted? facts "bob" 2) false)
    (check "opt-2-boundary-128"
           (jit/opt-level-permitted?
             (jit/make-facts @{"s" 128} @{}) "s" 2) true)
    (check "opt-2-boundary-127"
           (jit/opt-level-permitted?
             (jit/make-facts @{"s" 127} @{}) "s" 2) false)
    (check "opt-3-denied" (jit/opt-level-permitted? facts "alice" 3) false)
    # D1: missing trust fails closed for levels 1 and 2.
    (check "opt-1-unknown-denied"
           (jit/opt-level-permitted? facts "nobody" 1) false)
    (check "opt-2-unknown-denied"
           (jit/opt-level-permitted? facts "nobody" 2) false)

    # --- R1: gas budget ---
    (check "gas-default-alloc" (jit/gas-allocation facts "alice") 1000000)
    (check "gas-positive-ok" (jit/gas-budget-valid? facts "alice" 500000) true)
    (check "gas-at-limit" (jit/gas-budget-valid? facts "alice" 1000000) true)
    (check "gas-over-limit" (jit/gas-budget-valid? facts "alice" 1000001) false)
    (check "gas-zero-invalid" (jit/gas-budget-valid? facts "alice" 0) false)
    (check "gas-negative-invalid" (jit/gas-budget-valid? facts "alice" -5) false)
    (jit/set-gas-allocation! facts "bob" 100)
    (check "gas-custom-alloc" (jit/gas-allocation facts "bob") 100)
    (check "gas-custom-ok" (jit/gas-budget-valid? facts "bob" 100) true)
    (check "gas-custom-over" (jit/gas-budget-valid? facts "bob" 101) false)

    # --- R1: valid_jit_request ---
    (check "valid-request"
           (jit/valid-jit-request? facts "alice" true 2 500000) true)
    (check "invalid-unsealed"
           (jit/valid-jit-request? facts "alice" false 2 500000) false)
    (check "invalid-opt"
           (jit/valid-jit-request? facts "bob" true 2 500000) false)
    (check "invalid-gas"
           (jit/valid-jit-request? facts "alice" true 2 0) false))

  # --- R2: gas formula + bridge opt level ---
  (check "gas-formula-0" (jit/gas-estimate 0) 0)
  (check "gas-formula-1" (jit/gas-estimate 1) 10)
  (check "gas-formula-5500" (jit/gas-estimate 5500) 55000)
  (check "gas-formula-4200" (jit/gas-estimate 4200) 42000)
  (check "bridge-gas" (jit/bridge-gas-estimate 4) {:gas 40 :opt-level 1})
  (check "bridge-opt-level" jit/bridge-opt-level 1)

  # --- R3: Cranelift flags ---
  (check "cranelift-flags" jit/jit-flags
         {:use-colocated-libcalls false :is-pic false :opt-level "speed"})
  (check "cranelift-opt-0" (jit/cranelift-opt-level 0) "speed")
  (check "cranelift-opt-1" (jit/cranelift-opt-level 1) "speed")
  (check "cranelift-opt-2" (jit/cranelift-opt-level 2) "speed")

  # --- R4: CLI gas default 0 fails the policy ---
  (check "cli-default-gas" jit/cli-default-gas 0)
  (check "cli-default-gas-fails"
         (jit/gas-budget-valid?
           (jit/make-facts @{"s" 255} @{}) "s" jit/cli-default-gas)
         false)
  (check "cli-default-request-fails"
         (jit/valid-jit-request?
           (jit/make-facts @{"s" 255} @{}) "s" true 1 jit/cli-default-gas)
         false)

  # --- constants ---
  (check "default-gas-allocation" jit/default-gas-allocation 1000000)
  (check "trust-thresholds" [jit/trust-for-opt-1 jit/trust-for-opt-2] [64 128])
  (check "gas-per-instruction" jit/gas-per-instruction 10)

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
