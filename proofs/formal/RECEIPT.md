<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Proof-kernel receipt format and UORW binding

A formal verdict requires an actual proof-kernel receipt bound to the exact
proposition, proof artifact, toolchain, and source digest. No computational
runtime may independently assign `:kernel-verified`. This document defines the
receipt and how it binds into the UORW v1 chain. It is a specification only:
it creates no receipt and changes no verdict.

## Status

No proof-kernel receipt exists yet. The Lean formalizations under
`proofs/formal/lean/` are being kernel-checked on this host (Lean 4.34.1);
the Coq formalizations under `proofs/formal/coq/` cannot be kernel-checked
here (no Coq on the host) and are UNVERIFIED. Until a receipt exists and
verifies per the procedure below, the oracle's `:kernel-verified` verdict
stays unreachable, exactly as implemented.

## The receipt (JDN)

A receipt is a JDN record stored at
`proofs/formal/receipts/<theorem-name>.jdn`. Fixed key order; doubles (if
any) serialize with `%.17g` (the same round-trip rule as `uorw/ledger.janet`).
Timestamps are recorded separately from identity: importing the same receipt
twice does not change its content address.

```janet
{:version 1
 :proposition "<exact statement text, verbatim from the proof source>"
 :proof-artifact {:ref "<repo-relative path to the proof source>"
                 :oid "sha256:<hex of the proof source bytes>"
                 :bytes <byte count>}
 :toolchain {:name "lean" | "rocq"
             :version "<toolchain version, e.g. 4.34.1>"
             :commit "<toolchain commit hash>"}
 :source-digest "sha256:<hex>"
 :kernel-result {:status :verified
                 :exit-code 0
                 :axioms [<axiom names from Lean #print axioms
                           or Coq Print Assumptions, in order>]}
 :receipt-hash "sha256:<hex of this receipt file>"
 :verified-at "<ISO-8601 UTC timestamp>"}
```

Invariants (the binding check asserts all of them):

- `:source-digest` MUST equal `:proof-artifact :oid`. The field exists
  separately so the check can compare the two without re-reading the chain.
- `:proposition` MUST equal the `:type` of the THEOREM record for the same
  declaration (see below). The statement text is the identity of the claim;
  a receipt for a different statement binds to nothing.
- `:kernel-result :status` MUST be `:verified` and `:exit-code` MUST be `0`.
  A non-zero exit, a timeout, or any `sorry` / `Admitted` in the source
  invalidates the receipt outright.
- `:kernel-result :axioms` MUST be present and MUST NOT contain any
  machine-specific correctness axiom. Permitted: Lean's standard axioms
  (`propext`, `Classical.choice`, `Quot.sound`) and Coq's standard axioms
  (e.g. `Classical` facts, functional extensionality) — listed explicitly,
  never hidden. Anything else fails the binding.
- `:receipt-hash` is the SHA-256 of this receipt file's bytes. It is what
  the ORACLE record carries (see below).

## UORW binding (three records, one verdict)

A kernel-verified verdict is carried by three chain records, in order:

1. **ARTIFACT (opcode 0x01)** — the proof source file.
   Payload `[:ref :oid :bytes]`, where `:ref` is the proof source path,
   `:oid` is `sha256:<hex>` of its bytes, `:bytes` its length. This is the
   content address of the proof artifact.
2. **THEOREM (opcode 0x02)** — the declaration.
   Payload `[:name :type :file :line :file-sha256 :dependencies
   :proof-reference]`, where `:proof-reference` is the receipt file path
   (`proofs/formal/receipts/<theorem-name>.jdn`). The `:type` is the exact
   proposition text; it must equal the receipt's `:proposition`.
3. **ORACLE (opcode 0x06)** — the verdict.
   Payload `[:proposition :proof-term :verdict :receipt-hash :method
   :scope]`, extended for kernel verdicts with the required fields
   `:kernel-receipt`, `:toolchain`, `:axioms`, `:source-digest`:
   - `:verdict` is `:kernel-verified`.
   - `:method` is `"lean-kernel"` or `"rocq-kernel"`.
   - `:scope` names the verification scope (e.g. `"proofs/formal/lean"`).
   - `:receipt-hash` is the receipt file's SHA-256 (the receipt's own
     `:receipt-hash`).
   - `:kernel-receipt` is the receipt file path.
   - `:toolchain` is `"<name>-<version>"`, e.g. `"lean-4.34.1"`.
   - `:axioms` is the axiom list from the kernel run.
   - `:source-digest` is the proof source SHA-256 (must equal the
     ARTIFACT record's `:oid`).

The existing `:oracle` payload schema (`uorw/canonical.janet`) already
carries `:proposition :proof-term :verdict :receipt-hash :method :scope`
(inputs, method, result, verification scope). The four kernel fields above
are an extension required exactly when `:verdict` is `:kernel-verified`;
the schema extension belongs to the owner of `uorw/canonical.janet`, not
to this document.

## Binding check (what the oracle must do before assigning `:kernel-verified`)

1. Load the receipt JDN at `:kernel-receipt`. Recompute SHA-256 of the
   proof source file at `:proof-artifact :ref`; compare to `:oid`,
   `:source-digest`, and the ARTIFACT record's `:oid`. Any mismatch fails.
2. Check `:toolchain` against the pinned toolchain list (Lean 4.34.1;
   Rocq as installed in CI). An unpinned toolchain fails.
3. Check `:kernel-result :status` is `:verified` and `:exit-code` is `0`.
4. Check the `:axioms` list contains no forbidden axiom (see above).
5. Check `:proposition` equals the THEOREM record's `:type`.
6. Only then may the oracle return `:kernel-verified` for that proposition.

If any step fails, the verdict is not `:kernel-verified`. There is no
fallback to a weaker verdict that claims proof: the result is
`:unresolved` (no proof available) or `:backend-unavailable` (the kernel
cannot run here), exactly as the oracle already reports.

## Cryptographic assumptions (stated, not hidden)

- SHA-256 is assumed **collision-resistant**, never mathematically
  injective. A receipt binds a proposition to a digest; it does not prove
  two distinct artifacts cannot share a digest.
- The chain's entry hashes (113-byte envelope, `uorw_entry_hash`) provide
  tamper evidence for the record sequence, not proof of the mathematics.
  Hashing a proof does not prove it. Lean and Coq/Rocq remain the formal
  authorities; the receipt is the evidence that a kernel ran, not a
  substitute for the run.
