# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: decide and valid-event? agree by construction, and a JIT compile is valid only when its SoulIR CID is WORM-sealed and its WASM CID is not yet sealed.

# kernels/constraints/bifrost-policy.janet — K76: Bifrost
# policy decision.
#
# Native Janet synthesis of the originals:
#   backend/snap-os/bifrost-policy/lean/Bifrost/Policy.lean
#     (validJitCompile / validCapTransfer /
#      validAttestation / validContextHandoff / decide)
#   backend/snap-os/bifrost-policy/lean/Bifrost/State.lean
#     (wormSealed / capExists / epochRoot)
#   backend/snap-os/bifrost-policy/lean/Bifrost/Attestation.lean
#     (validAttestationPayload)
#   backend/snap-os/bifrost-policy/src/lib.rs
#     (policy_decide / enforce — the Rust stub)
#   backend/snap-os/bifrost/policy/cap_transfer.pl
#     (policy_allows / trust_level / cap_owner /
#      cap_revoked / transfer_blocked / delegate_allowed /
#      seal_allowed / cap_rights)
#   backend/snap-os/bifrost/policy/jit_compile.pl
#     (valid_jit_request / opt_level_permitted /
#      gas_budget_valid / gas_allocation)
#   backend/snap-os/bifrost/policy/system_invariants.pl
#     (INV-1..INV-5: valid_transfer / valid_jit_compile /
#      chain_valid / height_monotone / pubkey_valid)
# See audit/kernels.md K76.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc) and the Lean proofs were never run here;
# this is a translation from the SOURCE as read. No Rust
# or Lean verification is claimed. In particular the Lean
# theorem decide_sound is UNPROVED in the original
# (`sorry`, tracked P0) and decide_complete is not even
# stated — no proof evidence carries over.
#
# Model: ONE Janet policy module implementing the Lean
# decide (the fuller spec) as the canonical decision
# procedure, plus the Prolog trust/gas/invariant layers
# as explicit predicates over Janet fact tables, plus the
# Rust stub as a separate adapter so the divergences are
# demonstrable. A state is a table:
#   {:worm <table cid -> true>        ; sealed blobs
#    :caps <table cap-hash -> owner>  ; cap registry
#    :epoch-roots <table epoch -> cid>
#    :trust <table soul -> int>       ; Prolog facts
#    :gas-alloc <table soul -> int>
#    :revoked-pubkeys <table pubkey -> true>
#    :revoked-caps <table cap -> true>
#    :cap-rights <table cap -> int>
#    :events <table cid -> {:prev :height}>}
# An event is a struct {:kind :jit-compile :soulir :wasm
# :opt :gas} | {:kind :cap-transfer :from :to :cap-hash
# :policy-cid} | {:kind :attestation :epoch :root :sig} |
# {:kind :context-handoff :from :to :context-cid :epoch
# :schema :summary}. CIDs are strings (hex); the zero CID
# is 64 "0" characters.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The Rust stub's dropped checks are NOT
#      reproduced in decide: Rust drops the capExists
#      check on CapTransfer, drops the !wormSealed(wasm)
#      freshness check on JitCompile, and has no
#      attestation arm at all (audit K76 point 12). The
#      canonical decide is the Lean one; rust-decide is
#      a separate adapter that reproduces the stub
#      exactly, including erroring on attestation (there
#      is no Rust arm for it — the Rust code cannot even
#      name that event).
#  D2. The Prolog stub defaults are NOT reproduced.
#      trust_level(_, 128), cap_rights(_, 0b11111) and
#      cap_owner(_, _) (always true) make the .pl policy
#      permissive-by-default (audit K76 point 12). The
#      Janet predicates take real facts and FAIL CLOSED
#      on missing facts: unknown trust denies levels 1/2
#      and policy_allows, unknown rights deny
#      delegate/seal checks, unknown ownership denies
#      valid_transfer.
#  D3. The gas default IS reproduced (as in K78):
#      gas_allocation(_, 1_000_000) is a real default
#      rule, so a soul with no allocation fact gets
#      1,000,000.
#  D4. Attestation signature verification is excluded
#      from valid-attestation-payload, exactly as in the
#      Lean spec (it needs the genesis key, handled by
#      bifrost-attest in Rust, out of scope here).
#  D5. decide is pure: no state mutation, matching Lean
#      decide and Rust policy_decide.

(def zero-cid (string/repeat "0" 64))
(def default-gas-allocation 1000000)

(defn cid-zero? [cid] (= cid zero-cid))

(defn make-state [&opt worm caps epoch-roots]
  @{:worm (or worm @{})
    :caps (or caps @{})
    :epoch-roots (or epoch-roots @{})
    :trust @{}
    :gas-alloc @{}
    :revoked-pubkeys @{}
    :revoked-caps @{}
    :cap-rights @{}
    :events @{}})

(defn state-seal! [state cid]
  (put (state :worm) cid true))

(defn worm-sealed? [state cid]
  (not (nil? (get (state :worm) cid))))

(defn cap-owner [state cap-hash]
  (get (state :caps) cap-hash))

(defn cap-exists? [state cap-hash]
  (not (nil? (cap-owner state cap-hash))))

(defn epoch-root [state epoch]
  (get (state :epoch-roots) epoch))

# --- Lean validity predicates (Policy.lean) ---

(defn valid-jit-compile? [event state]
  (and (worm-sealed? state (event :soulir))
       (not (worm-sealed? state (event :wasm)))))

(defn valid-cap-transfer? [event state]
  (and (or (cid-zero? (event :policy-cid))
           (worm-sealed? state (event :policy-cid)))
       (or (cid-zero? (event :cap-hash))
           (cap-exists? state (event :cap-hash)))))

(defn valid-attestation? [event state]
  (= (epoch-root state (event :epoch)) (event :root)))

(defn valid-context-handoff? [event state]
  (and (worm-sealed? state (event :context-cid))
       (let [s (event :summary)]
         (if (nil? s)
           true
           (worm-sealed? state s)))))

(defn valid-event? [event state]
  (let [kind (event :kind)]
    (cond
      (= kind :jit-compile) (valid-jit-compile? event state)
      (= kind :cap-transfer) (valid-cap-transfer? event state)
      (= kind :attestation) (valid-attestation? event state)
      (= kind :context-handoff) (valid-context-handoff? event state)
      false)))

# --- Lean decide (the canonical decision procedure) ---

(defn decide [event state]
  # decide and validEvent agree by construction here:
  # the same predicates back both (the Lean decide_sound
  # proof is a sorry in the original, so the agreement is
  # a tested property, not a carried-over proof).
  (valid-event? event state))

# --- Attestation payload validity (Attestation.lean) ---

(defn valid-attestation-payload? [payload state expected-measurement]
  (and (= (epoch-root state (payload :epoch)) (payload :epoch-root))
       (deep= (payload :measurement) expected-measurement)
       (let [prev (payload :prev)]
         (if (nil? prev)
           true
           (worm-sealed? state prev)))))

# --- Rust adapter (lib.rs policy_decide / enforce) ---

(defn rust-decide [event state]
  # Reproduces the Rust stub exactly, dropped checks and
  # all (D1). Attestation has no Rust arm.
  (let [kind (event :kind)]
    (cond
      (= kind :cap-transfer)
      (or (cid-zero? (event :policy-cid))
          (worm-sealed? state (event :policy-cid)))

      (= kind :jit-compile)
      (worm-sealed? state (event :soulir))

      (= kind :context-handoff)
      (and (worm-sealed? state (event :context-cid))
           (let [s (event :summary)]
             (if (nil? s)
               true
               (worm-sealed? state s))))

      (error "rust-decide: no Rust arm for attestation"))))

(defn rust-enforce [event state]
  # Returns [:ok nil] or [:err "policy violation: <event>"].
  (if (rust-decide event state)
    [:ok nil]
    [:err (string "policy violation: " (string event))]))

# --- Prolog layer (cap_transfer.pl / jit_compile.pl) ---

(defn trust-level [state soul]
  (get (state :trust) soul))

(defn set-trust! [state soul level]
  (put (state :trust) soul level))

(defn set-gas-allocation! [state soul alloc]
  (put (state :gas-alloc) soul alloc))

(defn gas-allocation [state soul]
  (or (get (state :gas-alloc) soul) default-gas-allocation))

(defn transfer-blocked? [from to]
  # The only blocked pair in the .pl facts.
  (and (= from "koko") (= to "silverback")))

(defn policy-allows? [state policy-cid from to]
  (let [ft (trust-level state from)
        tt (trust-level state to)]
    (and (not (nil? ft))
         (not (nil? tt))
         (>= ft 128)
         (>= tt 0)
         (worm-sealed? state policy-cid)
         (not (transfer-blocked? from to)))))

(defn cap-revoked? [state cap]
  (not (nil? (get (state :revoked-caps) cap))))

(defn cap-rights [state cap]
  (get (state :cap-rights) cap))

(defn delegate-allowed? [state cap]
  (let [r (cap-rights state cap)]
    (and (not (nil? r)) (= (band r 8) 8))))

(defn seal-allowed? [state cap]
  (let [r (cap-rights state cap)]
    (and (not (nil? r)) (= (band r 16) 16))))

(defn opt-level-permitted? [state soul level]
  (cond
    (= level 0) true
    (= level 1) (let [t (trust-level state soul)]
                  (and (not (nil? t)) (>= t 64)))
    (= level 2) (let [t (trust-level state soul)]
                  (and (not (nil? t)) (>= t 128)))
    false))

(defn gas-budget-valid? [state soul gas]
  (and (> gas 0)
       (<= gas (gas-allocation state soul))))

(defn valid-jit-request? [state soul soulir-cid level gas]
  (and (worm-sealed? state soulir-cid)
       (opt-level-permitted? state soul level)
       (gas-budget-valid? state soul gas)))

# --- System invariants INV-1..INV-5 ---

(defn valid-transfer? [state from to cap policy-cid]
  (and (worm-sealed? state policy-cid)
       (= (cap-owner state cap) from)
       (policy-allows? state policy-cid from to)
       (not (cap-revoked? state cap))))

(defn valid-jit-compile-inv? [state soulir-cid wasm-cid]
  (and (worm-sealed? state soulir-cid)
       (not (worm-sealed? state wasm-cid))))

(defn chain-valid? [state head]
  # Recursion to genesis: :genesis is valid; any other
  # head is valid iff its prev is valid. A missing event
  # or a cycle fails (visited set guards the cycle).
  (var cur head)
  (var seen @{})
  (var ok true)
  (var done false)
  (while (and ok (not done))
    (cond
      (= cur :genesis) (set done true)
      (get seen cur) (set ok false)
      (do
        (put seen cur true)
        (let [ev (get (state :events) cur)]
          (if (nil? ev)
            (set ok false)
            (set cur (ev :prev)))))))
  (and ok done))

(defn height-monotone? [state cid]
  (let [ev (get (state :events) cid)]
    (when (nil? ev)
      (break false))
    (let [prev (ev :prev)
          height (ev :height)]
      (if (= prev :genesis)
        (= height 0)
        (let [pev (get (state :events) prev)]
          (and (not (nil? pev))
               (= height (+ (pev :height) 1))))))))

(defn pubkey-valid? [state pubkey]
  (nil? (get (state :revoked-pubkeys) pubkey)))

(defn revoke-pubkey! [state pubkey]
  (put (state :revoked-pubkeys) pubkey true))

(defn revoke-cap! [state cap]
  (put (state :revoked-caps) cap true))

(defn set-cap-rights! [state cap rights]
  (put (state :cap-rights) cap rights))

(defn register-event! [state cid prev height]
  (put (state :events) cid {:prev prev :height height}))
