# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A JIT request is valid only if the SoulIR is sealed, the opt level is permitted (0 always, 1 needs trust >= 64, 2 needs trust >= 128), and 0 < gas <= allocation, with gas estimated at 10 per instruction.

# kernels/constraints/jit-compile-policy.janet — K78: JIT
# compile policy (opt level + gas budget).
#
# Native Janet synthesis of the originals:
#   backend/snap-os/bifrost/policy/jit_compile.pl
#     (valid_jit_request / opt_level_permitted /
#      gas_budget_valid / gas_allocation)
#   backend/snap-os/soulvm/src/bridge.rs
#     (gas = body.len() * 10, opt_level hardcoded 1)
#   backend/snap-os/soulvm/src/jit/compiler.rs
#     (Cranelift flags: use_colocated_libcalls=false,
#      is_pic=false, opt_level=speed)
# See audit/kernels.md K78.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the SOURCE as
# read. No Rust verification is claimed.
#
# Model: trust/gas facts live in a table {:trust <table
# soul -> int> :gas-alloc <table soul -> int>}; a missing
# trust fact fails closed (see D1); a missing gas
# allocation falls back to the Prolog default (D2).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. No permissive trust default. Prolog
#      trust_level(_, 128) makes everyone "elevated" —
#      the audit flags it as a stub (K76 point 12). The
#      Janet predicates take real facts and FAIL CLOSED
#      on a missing trust fact: opt levels 1 and 2 are
#      denied, level 0 is still always allowed (the
#      Prolog rule for level 0 never consults trust).
#  D2. The gas default IS reproduced: Prolog
#      gas_allocation(_, 1_000_000) is a real default
#      rule, not a stub, so a soul with no allocation
#      fact gets 1,000,000.
#  D3. The SoulVM opt_level and the Cranelift opt_level
#      are unrelated as read (audit K78 point 2):
#      Cranelift is always "speed" regardless of the
#      SoulVM level. cranelift-opt-level is therefore a
#      fixed choice, not a parameter.
#  D4. The CLI gas default of 0 is a policy failure, not
#      reproduced silently (audit K78 point 9): gas 0
#      fails gas-budget-valid, and cli-default-gas is the
#      constant 0 so callers can assert the failure.

(def default-gas-allocation 1000000)
(def cli-default-gas 0)
(def trust-for-opt-1 64)
(def trust-for-opt-2 128)
(def gas-per-instruction 10)
(def bridge-opt-level 1)

(def jit-flags
  {:use-colocated-libcalls false
   :is-pic false
   :opt-level "speed"})

(defn cranelift-opt-level [_soul-opt-level]
  # The Cranelift level is "speed" whatever the SoulVM
  # opt_level is (D3).
  "speed")

(defn trust-level [facts soul]
  (get (facts :trust) soul))

(defn gas-allocation [facts soul]
  (or (get (facts :gas-alloc) soul) default-gas-allocation))

(defn opt-level-permitted? [facts soul level]
  (cond
    (= level 0) true
    (= level 1) (let [t (trust-level facts soul)]
                  (and (not (nil? t)) (>= t trust-for-opt-1)))
    (= level 2) (let [t (trust-level facts soul)]
                  (and (not (nil? t)) (>= t trust-for-opt-2)))
    false))

(defn gas-budget-valid? [facts soul gas]
  (and (> gas 0)
       (<= gas (gas-allocation facts soul))))

(defn gas-estimate [body-len]
  (* body-len gas-per-instruction))

(defn valid-jit-request? [facts soul soulir-sealed? level gas]
  (and soulir-sealed?
       (opt-level-permitted? facts soul level)
       (gas-budget-valid? facts soul gas)))

(defn bridge-gas-estimate [func-body-len]
  # bridge.rs: gas = body.len() * 10, opt_level 1.
  {:gas (gas-estimate func-body-len)
   :opt-level bridge-opt-level})

(defn make-facts [&opt trust gas-alloc]
  @{:trust (or trust @{})
    :gas-alloc (or gas-alloc @{})})

(defn set-trust! [facts soul level]
  (put (facts :trust) soul level))

(defn set-gas-allocation! [facts soul alloc]
  (put (facts :gas-alloc) soul alloc))
