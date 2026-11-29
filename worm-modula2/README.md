# worm-modula2

Write-Once / Read-Once encryption primitive in Modula-2 and JOVIAL.

Two complete hand-rolled implementations of the same abstract policy:

> Write once. Consume the secrets at encryption time. Seal the ciphertext. Allow at most one recovery.

## Files

| File | Language | Lines | Purpose |
|---|---|---|---|
| `src/WORMCrypto.def` | Modula-2 | ~90 | Definition module — public API |
| `src/WORMCrypto.mod` | Modula-2 | ~280 | Implementation — stream cipher, secure zero, state machine |
| `src/WORMDemo.mod` | Modula-2 | ~200 | Demo driver — happy path, rejection tests, stress |
| `jovial/WORMJOV.jov` | JOVIAL J73/J3 | 616 | Dense hand-rolled WORM engine — 20 demos, 3 selftests, support procs |

## State machine

```
Empty ──WritePlaintext──► Written ──SupplyKey──► Written
                                              │
                                              ▼
                                           Encrypt (plaintext + key consumed)
                                              │
                                              ▼
                                           Sealed ──Decrypt──► Consumed
                                              │
                                         (any further op rejected)
```

Result codes: `Ok`, `AlreadyWritten`, `AlreadyEncrypted`, `AlreadySealed`, `AlreadyConsumed`, `InvalidState`, `BufferTooSmall`, `KeyTooShort`, `IntegrityFail`, `NotInitialized`.

## Build (Modula-2)

```bash
gm2 -c src/WORMCrypto.mod
gm2 -c src/WORMDemo.mod
gm2 -o wormdemo src/WORMDemo.mod src/WORMCrypto.mod
./wormdemo
```

Or with Mocka / a commercial M2 toolchain — sources stay within the Wirth/ISO common subset.

## JOVIAL

`jovial/WORMJOV.jov` is self-contained (no external dependencies). It requires a JOVIAL J73 or J3 compiler. The file is also fully readable as a specification — the dense proc names (`WRITEP`, `SUPKEY`, `ENCRYPT`, `DECRYPT`) map directly to the Modula-2 interface.

JOVIAL demos 1–20 cover: happy path, double-write, no-key reject, double-decrypt, label roundtrip, multi-round stress, large payload, zero-after-consume verification, state machine walk, parallel independent WORMs, CAN-* predicate suite, 8-round stress, and post-destroy safety.

## Relationship to the quantum WORO stack

| Concept | Quantum (Ada/Dylan) | Classical (Modula-2/JOVIAL) |
|---|---|---|
| No-cloning / single write | `limited` + controlled types | Opaque pointer + state machine |
| Destructive consumption | `Reset` / finalization | `SecureZero` on `Encrypt` |
| One-time memory | `One_Time_Memory` | `Ciphertext` sealed object |
| Single-use decryption | `Clone_Already_Used` | `AlreadyConsumed` |
| Linear resource | `WORO_Resource` | Explicit state transitions |

Both enforce the same abstract invariant at the type-system or state-machine level. The JOVIAL implementation is the "somatic vault" counterpart — static allocation, bit-packed, radiation-hardened against recursive psychological re-reads.
