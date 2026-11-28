# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: narrate is a total deterministic function on the seven known event kinds, so the same event always yields the same string, and it errors only on an unknown kind.

# kernels/runtime/soul-narrator.janet — K84: Soul narrator.
#
# Native Janet synthesis of the original:
#   backend/snap-os/soul-narrator/src/lib.rs (101 lines)
#     Narrator::narrate(&MachineEvent) -> String
# See audit/kernels.md K84.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: a MachineEvent is a struct {:kind <keyword> ...}
# with the Rust variant's fields; narrate is a total pure
# function returning the exact format string.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The exact template strings are preserved verbatim,
#      including the two ignored fields: FuncCalled
#      ignores func_name, ChainSealed ignores cid.
#  D2. FluxConsultation lowercases the instrument with
#      ASCII lowercasing (Rust to_lowercase is Unicode;
#      the test vectors are ASCII, where they agree) and
#      uses "step" iff steps == 1, else "steps".

(defn narrate [event]
  (let [kind (event :kind)]
    (cond
      (= kind :soul-spawned)
      (string "Soul " (event :soul-id) " has come online and is ready.")

      (= kind :soul-despawned)
      (string "Soul " (event :soul-id) " has gone offline.")

      (= kind :func-loaded)
      (string "Soul " (event :soul-id) " loaded a new program called "
              (event :func-name) ".")

      (= kind :func-called)
      (string "Soul " (event :soul-id) " ran a program and got "
              (event :result) ".")

      (= kind :chain-sealed)
      (string "A new " (event :event-type)
              " was sealed to the permanent record.")

      (= kind :flux-consultation)
      (string "Soul " (event :soul-id)
              " received a financial plan with " (event :steps)
              " step" (if (= (event :steps) 1) "" "s")
              " to " (string/ascii-lower (event :instrument)) ".")

      (= kind :health-signal)
      (string "System health: " (event :message))

      (error (string "unknown machine event: " kind)))))

(defn soul-spawned [soul-id]
  {:kind :soul-spawned :soul-id soul-id})

(defn soul-despawned [soul-id]
  {:kind :soul-despawned :soul-id soul-id})

(defn func-loaded [soul-id func-name]
  {:kind :func-loaded :soul-id soul-id :func-name func-name})

(defn func-called [soul-id func-name result]
  {:kind :func-called :soul-id soul-id :func-name func-name
   :result result})

(defn chain-sealed [cid event-type]
  {:kind :chain-sealed :cid cid :event-type event-type})

(defn flux-consultation [soul-id instrument steps]
  {:kind :flux-consultation :soul-id soul-id
   :instrument instrument :steps steps})

(defn health-signal [message]
  {:kind :health-signal :message message})
