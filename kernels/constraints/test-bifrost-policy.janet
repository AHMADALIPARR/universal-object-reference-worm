# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-bifrost-policy.janet — reference
# equivalence tests for K76 (Bifrost policy decision).
#
# References:
#  R1 — Lean Bifrost/Policy.lean: decide on all four
#       event kinds; validEvent as the disjunction.
#  R2 — Lean Bifrost/Attestation.lean:
#       validAttestationPayload (epoch root, golden
#       measurement, prev sealed-or-absent).
#  R3 — Rust bifrost-policy/src/lib.rs: the 9 unit tests
#       (zero policy CID, blocked/missing policy, sealed
#       policy, soulir sealed/missing, context handoff
#       missing/both-sealed/summary-missing).
#  R4 — Rust vs Lean divergences (audit K76 point 12):
#       dropped capExists check, dropped !sealed(wasm),
#       no attestation arm.
#  R5 — Prolog policy/*.pl: policy_allows trust gates,
#       opt levels, gas budget, INV-1..INV-5.
#
# Run: janet test-bifrost-policy.janet (from kernels/constraints/).

(import ./bifrost-policy :as pol)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn jit [soulir wasm]
  {:kind :jit-compile :soulir soulir :wasm wasm :opt 1 :gas 100})

(defn cap-tx [cap-hash policy-cid]
  {:kind :cap-transfer :from "a" :to "b"
   :cap-hash cap-hash :policy-cid policy-cid})

(defn handoff [ctx summary]
  {:kind :context-handoff :from "a" :to "b" :context-cid ctx
   :epoch 1 :schema 1 :summary summary})

(defn attest [epoch root]
  {:kind :attestation :epoch epoch :root root :sig "sig"})

(defn main [& args]
  (let [s (pol/make-state)]
    (pol/state-seal! s "soulir")
    (pol/state-seal! s "policy")
    (pol/state-seal! s "ctx")
    (pol/state-seal! s "summary")
    (put (s :caps) "cap1" "alice")
    (put (s :epoch-roots) 3 "root3")

    # --- R1: Lean decide, JitCompile arm ---
    (check "lean-jit-allowed" (pol/decide (jit "soulir" "wasm-fresh") s) true)
    (check "lean-jit-blocked-unsealed-soulir"
           (pol/decide (jit "missing" "wasm-fresh") s) false)
    (pol/state-seal! s "wasm-fresh")
    (check "lean-jit-blocked-sealed-wasm"
           (pol/decide (jit "soulir" "wasm-fresh") s) false)
    (check "lean-valid-jit-agrees"
           (pol/valid-jit-compile? (jit "soulir" "wasm2") s) true)

    # --- R1: Lean decide, CapTransfer arm ---
    (check "lean-cap-zero-policy-zero-cap"
           (pol/decide (cap-tx pol/zero-cid pol/zero-cid) s) true)
    (check "lean-cap-sealed-policy-known-cap"
           (pol/decide (cap-tx "cap1" "policy") s) true)
    (check "lean-cap-sealed-policy-unknown-cap"
           (pol/decide (cap-tx "capX" "policy") s) false)
    (check "lean-cap-unsealed-policy"
           (pol/decide (cap-tx "cap1" "missing-policy") s) false)
    (check "lean-cap-zero-policy-known-cap"
           (pol/decide (cap-tx "cap1" pol/zero-cid) s) true)

    # --- R1: Lean decide, attestation arm ---
    (check "lean-attest-match" (pol/decide (attest 3 "root3") s) true)
    (check "lean-attest-mismatch" (pol/decide (attest 3 "rootX") s) false)
    (check "lean-attest-unknown-epoch" (pol/decide (attest 9 "root3") s) false)

    # --- R1: Lean decide, ContextHandoff arm ---
    (check "lean-handoff-both"
           (pol/decide (handoff "ctx" "summary") s) true)
    (check "lean-handoff-no-summary"
           (pol/decide (handoff "ctx" nil) s) true)
    (check "lean-handoff-missing-ctx"
           (pol/decide (handoff "nope" nil) s) false)
    (check "lean-handoff-missing-summary"
           (pol/decide (handoff "ctx" "nope") s) false)

    # --- R1: validEvent disjunction / unknown kind ---
    (check "valid-event-jit" (pol/valid-event? (jit "soulir" "w9") s) true)
    (check "valid-event-unknown" (pol/valid-event? {:kind :nope} s) false)
    (check "decide-unknown" (pol/decide {:kind :nope} s) false)
    (check "empty-state-denies"
           (pol/decide (jit "soulir" "wasm") (pol/make-state)) false)

    # --- R2: attestation payload validity ---
    (let [msmt {:pcr "p" :verity "v" :boot "b"}
          payload {:epoch 3 :epoch-root "root3" :measurement msmt
                   :prev nil}]
      (check "attest-payload-valid"
             (pol/valid-attestation-payload? payload s msmt) true)
      (check "attest-payload-bad-measurement"
             (pol/valid-attestation-payload?
               payload s {:pcr "p" :verity "v" :boot "OTHER"}) false)
      (check "attest-payload-bad-root"
             (pol/valid-attestation-payload?
               (merge payload {:epoch-root "rootX"}) s msmt) false)
      (check "attest-payload-prev-sealed"
             (pol/valid-attestation-payload?
               (merge payload {:prev "ctx"}) s msmt) true)
      (check "attest-payload-prev-unsealed"
             (pol/valid-attestation-payload?
               (merge payload {:prev "nope"}) s msmt) false))

    # --- R3: Rust tests ported (same vectors, Rust adapter) ---
    (check "rust-cap-zero-policy"
           (pol/rust-decide (cap-tx "capX" pol/zero-cid) s) true)
    (check "rust-cap-blocked-policy-missing"
           (pol/rust-decide (cap-tx "capX" "missing-policy") s) false)
    (check "rust-cap-sealed-policy"
           (pol/rust-decide (cap-tx "capX" "policy") s) true)
    (check "rust-jit-soulir-sealed"
           (pol/rust-decide (jit "soulir" "wasm2") s) true)
    (check "rust-jit-soulir-missing"
           (pol/rust-decide (jit "missing" "wasm2") s) false)
    (check "rust-handoff-missing-ctx"
           (pol/rust-decide (handoff "nope" nil) s) false)
    (check "rust-handoff-no-summary"
           (pol/rust-decide (handoff "ctx" nil) s) true)
    (check "rust-handoff-missing-summary"
           (pol/rust-decide (handoff "ctx" "nope") s) false)
    (check "rust-handoff-both"
           (pol/rust-decide (handoff "ctx" "summary") s) true)
    (check "rust-enforce-ok"
           ((pol/rust-enforce (jit "soulir" "wasm2") s) 0) :ok)
    (check "rust-enforce-err-kind"
           ((pol/rust-enforce (jit "missing" "wasm2") s) 0) :err)

    # --- R4: Rust vs Lean divergences, same vectors ---
    # CapTransfer with sealed policy but UNKNOWN cap:
    # Lean denies (capExists), Rust allows (check dropped).
    (check "divergence-cap-exists"
           [(pol/decide (cap-tx "capX" "policy") s)
            (pol/rust-decide (cap-tx "capX" "policy") s)]
           [false true])
    # JitCompile with a SEALED wasm output: Lean denies
    # (freshness), Rust allows (check dropped).
    (check "divergence-wasm-freshness"
           [(pol/decide (jit "soulir" "wasm-fresh") s)
            (pol/rust-decide (jit "soulir" "wasm-fresh") s)]
           [false true])
    # Attestation: Lean decides, Rust has no arm.
    (check "divergence-attestation-lean"
           (pol/decide (attest 3 "root3") s) true)
    (check-err "divergence-attestation-rust"
               (fn [] (pol/rust-decide (attest 3 "root3") s))
               "no Rust arm")

    # --- R5: Prolog trust / policy_allows ---
    (pol/set-trust! s "alice" 200)
    (pol/set-trust! s "bob" 100)
    (pol/set-trust! s "carol" 40)
    (check "policy-allows"
           (pol/policy-allows? s "policy" "alice" "bob") true)
    (check "policy-allows-low-trust-from"
           (pol/policy-allows? s "policy" "bob" "alice") false)
    (check "policy-allows-low-trust-40"
           (pol/policy-allows? s "policy" "carol" "bob") false)
    (check "policy-allows-unsealed"
           (pol/policy-allows? s "missing" "alice" "bob") false)
    (check "policy-allows-blocked-pair"
           (pol/policy-allows? s "policy" "koko" "silverback") false)
    (check "transfer-blocked-pair" (pol/transfer-blocked? "koko" "silverback") true)
    (check "transfer-not-blocked" (pol/transfer-blocked? "alice" "bob") false)
    # D2: unknown trust fails closed (no 128 default).
    (check "policy-allows-unknown-trust"
           (pol/policy-allows? s "policy" "nobody" "bob") false)

    # --- R5: opt levels + gas (Prolog) ---
    (check "pl-opt-0" (pol/opt-level-permitted? s "carol" 0) true)
    (check "pl-opt-1-100" (pol/opt-level-permitted? s "bob" 1) true)
    (check "pl-opt-1-40" (pol/opt-level-permitted? s "carol" 1) false)
    (check "pl-opt-2-200" (pol/opt-level-permitted? s "alice" 2) true)
    (check "pl-opt-2-100" (pol/opt-level-permitted? s "bob" 2) false)
    (check "pl-gas-default" (pol/gas-allocation s "alice") 1000000)
    (check "pl-gas-ok" (pol/gas-budget-valid? s "alice" 999999) true)
    (check "pl-gas-zero" (pol/gas-budget-valid? s "alice" 0) false)
    (check "pl-gas-over" (pol/gas-budget-valid? s "alice" 1000001) false)
    (check "pl-valid-jit-request"
           (pol/valid-jit-request? s "alice" "soulir" 2 500000) true)
    (check "pl-valid-jit-request-unsealed"
           (pol/valid-jit-request? s "alice" "nope" 2 500000) false)

    # --- R5: delegate / seal rights checks ---
    (pol/set-cap-rights! s "capA" 31)
    (pol/set-cap-rights! s "capB" 1)
    (check "delegate-allowed" (pol/delegate-allowed? s "capA") true)
    (check "delegate-denied" (pol/delegate-allowed? s "capB") false)
    (check "seal-allowed" (pol/seal-allowed? s "capA") true)
    (check "seal-denied" (pol/seal-allowed? s "capB") false)
    (check "delegate-unknown-denied" (pol/delegate-allowed? s "capZ") false)

    # --- R5: INV-1 valid_transfer ---
    (put (s :caps) "capT" "alice")
    (check "inv1-valid"
           (pol/valid-transfer? s "alice" "bob" "capT" "policy") true)
    (check "inv1-wrong-owner"
           (pol/valid-transfer? s "bob" "alice" "capT" "policy") false)
    (check "inv1-unsealed-policy"
           (pol/valid-transfer? s "alice" "bob" "capT" "missing") false)
    (pol/revoke-cap! s "capT")
    (check "inv1-revoked"
           (pol/valid-transfer? s "alice" "bob" "capT" "policy") false)

    # --- R5: INV-2 valid_jit_compile ---
    (check "inv2-valid"
           (pol/valid-jit-compile-inv? s "soulir" "wasm-new") true)
    (check "inv2-sealed-wasm"
           (pol/valid-jit-compile-inv? s "soulir" "wasm-fresh") false)
    (check "inv2-unsealed-soulir"
           (pol/valid-jit-compile-inv? s "nope" "wasm-new") false)

    # --- R5: INV-3 chain_valid ---
    (pol/register-event! s "e1" :genesis 0)
    (pol/register-event! s "e2" "e1" 1)
    (pol/register-event! s "e3" "e2" 2)
    (check "inv3-genesis" (pol/chain-valid? s :genesis) true)
    (check "inv3-chain" (pol/chain-valid? s "e3") true)
    (check "inv3-missing" (pol/chain-valid? s "eX") false)
    (pol/register-event! s "loop" "loop" 5)
    (check "inv3-cycle" (pol/chain-valid? s "loop") false)

    # --- R5: INV-4 height_monotone ---
    (check "inv4-genesis" (pol/height-monotone? s "e1") true)
    (check "inv4-next" (pol/height-monotone? s "e2") true)
    (check "inv4-next2" (pol/height-monotone? s "e3") true)
    (pol/register-event! s "bad" "e3" 9)
    (check "inv4-bad" (pol/height-monotone? s "bad") false)
    (check "inv4-missing" (pol/height-monotone? s "nope") false)

    # --- R5: INV-5 pubkey_valid ---
    (check "inv5-valid" (pol/pubkey-valid? s "pk1") true)
    (pol/revoke-pubkey! s "pk1")
    (check "inv5-revoked" (pol/pubkey-valid? s "pk1") false)

    # --- state helpers ---
    (check "cap-owner" (pol/cap-owner s "cap1") "alice")
    (check "cap-exists" (pol/cap-exists? s "cap1") true)
    (check "cap-missing" (pol/cap-exists? s "capZ") false)
    (check "epoch-root" (pol/epoch-root s 3) "root3")
    (check "zero-cid" pol/zero-cid (string/repeat "0" 64))
    (check "cid-zero" (pol/cid-zero? pol/zero-cid) true)
    (check "cid-nonzero" (pol/cid-zero? "abc") false))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
