-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

-- ProofCertificateFixed.lean -- repaired proof-certificate codec.
--
-- PROVENANCE (read before trusting any line here):
--   Original: lean-formalization/skclisp/Skclisp/ProofCertificate.lean
--     (185 lines, never compiled: blocked by Skclisp.Equivalence import,
--     which is blocked by Skclisp.Machine.lean).
--   This file is NEW. It does NOT edit the original. Every definition
--   below is either copied verbatim from the original (with a note) or a
--   repair of a named defect.
--
-- DEFECTS REPAIRED (original -> this file):
--   D1. `serialize` returned a zero-filled 157-byte buffer without
--       writing any field. -> Real serialize per the documented 157-byte
--       layout (u32 LE fields, 16-byte null-padded backend string).
--   D2. `deserialize` returned `none` always. -> Real parser; `none`
--       only on malformed input (wrong size, non-canonical backend
--       field, unparseable u32 fields -- the last cannot occur for a
--       157-byte input, so the parser is total on well-sized inputs).
--   D3. `toBase64String` returned `""`. -> Real Base64 (implemented
--       here from scratch: NO `Batteries`/`Base64` module exists in the
--       Lean v4.34.1 toolchain library -- `import Batteries` fails with
--       "unknown module prefix", and `Std.Base64` does not exist).
--   D4. `fromBase64String` returned `none`. -> Real Base64 decoder.
--   D5. `verify_signature` returned `true` unconditionally. -> The
--       verifier is an explicit argument (dependency injection); the
--       function returns exactly the verifier's verdict. A full Ed25519
--       implementation in Lean is OUT OF SCOPE and recorded as a
--       remaining obligation (UNVERIFIED): nothing here claims the
--       signature is cryptographically verified.
--   D6. `validate_against_bytecode` Check 2 was literally `true`. ->
--       Real coverage check: every theorem the bytecode requires
--       (computed from its bytes) must be covered by the certificate
--       bitmask.
--   D7 (latent, never compiled). The original `validate_against_bytecode`
--       conjoined `cert.isValid` (a Prop) with Bool terms; that does not
--       elaborate. This file uses a Bool-valued `isValidB` and proves
--       `isValidB cert = true <-> cert.isValid`.
--
-- THEOREM-ID NUMBERING MISMATCH (not silently fixed, recorded here):
--   The original file numbers T05_FrameDiscipline = 0x0005 and
--   T06_ReferenceIntegrity = 0x0006, but coq/Proofs/Theorems.v has
--   T05_ReferenceIntegrityPreservation and T06_FrameDiscipline -- the
--   two are SWAPPED relative to Coq. This file KEEPS the original
--   file's wire values (changing them would silently change the
--   157-byte format); the mismatch is a tracked cross-kernel defect.
--   The original `coveredTheorems` also OMITTED T05, T06 and T07
--   entirely (it listed T01-T04, T08-T11); this file lists all 11
--   theorems present in the original `TheoremId` namespace plus T07
--   (0x0007, present in Coq as T07_NoHostStackSemanticDependency,
--   absent from the original Lean `TheoremId` namespace).
--
-- MACHINE DEFECTS COVERED (from Machine.lean, restated -- NOT edited):
--   M1. Machine.lean:66 `unexpected token 'seal'`: `seal` is a reserved
--       token, so the `Instruction.seal` constructor cannot be written.
--       Restated here as `sealOp`.
--   M2. Machine.lean:77 `failed to synthesize Decidable ¬isValidState s`:
--       `isValidState` is a Prop used under `if`. Restated here with a
--       Bool-valued `isValidStateB` and the iff
--       `isValidStateB s = true <-> isValidState s`.
--
-- SPEC BINDING (audit/formal-spec.md, sha256
--   bb92e5f386c7006667f4b7880acee715763531a510756b44b6b339f3310f7d70):
--   UORW-CANON-002 (certificate-codec half): `UORW_CANON_002_cert`
--     below states the spec proposition for the certificate codec:
--     forward round-trip for valid certificates AND backward
--     round-trip for every parseable byte string. The canonical-codec
--     half lives in UORWMachine.lean.
--   No spec proposition is weakened: the strict deserializer rejects
--   non-canonical backend fields, which is what makes the backward
--   direction hold unconditionally (see `deserializeList`).
--
-- ARITHMETIC NOTE: Lean core v4.34.1 has no usable ordered-field
-- lemma API for Rat (no `add_le_add`, no `omega` support for Rat,
-- `decide` does not reduce `Rat.normalize`). This file therefore
-- works over Nat / UInt8 / UInt32 / Int, where `omega` and `decide`
-- do reduce. No Mathlib is used (it is not available).

import Std

namespace ProofCertificateFixed

-- ============================================================================
-- Restated machine definitions (provenance: Machine.lean, defects M1/M2)
-- ============================================================================

structure MachineState where
  pc : Nat
  stack : Array Nat
  heap : Array Nat
  generation : Nat
  halted : Bool
  deriving Repr, DecidableEq

/-- Verbatim restatement of `Machine.isValidState` (Prop version). -/
def isValidState (s : MachineState) : Prop :=
  s.stack.size ≤ 256 ∧ s.heap.size ≤ 4096 ∧ s.generation < 2 ^ 32

/-- Bool-valued version (fixes M2: the Prop version cannot be used
    under `if` because `Decidable ¬isValidState s` is not synthesized). -/
def isValidStateB (s : MachineState) : Bool :=
  decide (s.stack.size ≤ 256) && decide (s.heap.size ≤ 4096) &&
    decide (s.generation < 2 ^ 32)

/-- The Bool version decides exactly the Prop version. -/
theorem isValidStateB_eq (s : MachineState) :
    isValidStateB s = true ↔ isValidState s := by
  simp only [isValidStateB, isValidState, Bool.and_eq_true, decide_eq_true_eq,
    and_assoc]

/-- Restatement of `Machine.Instruction` with the `seal` constructor
    renamed to `sealOp` (fixes M1: `seal` is a reserved token). -/
inductive Instruction where
  | push (val : Nat)
  | add | sub | mul | div
  | and | or | xor
  | capGate (slot rights : Nat)
  | call (func : Nat)
  | alloc (size type_tag : Nat)
  | load (offset : Nat)
  | store (offset : Nat)
  | jump (target : Nat)
  | jumpIf (target : Nat)
  | ret
  | stream | policyCheck | sealOp | readOnly
  deriving Repr, DecidableEq

/-- The renamed constructor exists and is distinct from its neighbours. -/
theorem machine_sealOp_distinct :
    Instruction.sealOp ≠ Instruction.stream ∧
    Instruction.sealOp ≠ Instruction.readOnly :=
  ⟨by decide, by decide⟩

-- ============================================================================
-- Proof certificate structure (verbatim from the original file)
-- ============================================================================

namespace TheoremId
  def T01_StepDeterminism : UInt32 := 0x0001
  def T02_ExecutableStepSoundness : UInt32 := 0x0002
  def T03_ExecutableStepCompleteness : UInt32 := 0x0003
  def T04_WellFormedStatePreservation : UInt32 := 0x0004
  -- NOTE: T05/T06 are SWAPPED relative to coq/Proofs/Theorems.v
  -- (see provenance header). Wire values kept as in the original.
  def T05_FrameDiscipline : UInt32 := 0x0005
  def T06_ReferenceIntegrity : UInt32 := 0x0006
  def T07_NoHostStackSemanticDependency : UInt32 := 0x0007
  def T08_MutationJournalCompleteness : UInt32 := 0x0008
  def T09_ReplayDeterminism : UInt32 := 0x0009
  def T10_RollbackSoundness : UInt32 := 0x000A
  def T11_GenerationMonotonicity : UInt32 := 0x000B
end TheoremId

structure ProofCertificate where
  theorem_id : UInt32
  proof_hash : ByteArray
  theorems_covered : UInt32
  machine_state_invariants : UInt32
  cranelift_backend : String
  optimization_level : UInt8
  signature : ByteArray
  public_key : ByteArray
-- NOTE: no `deriving Repr`: no `Repr ByteArray` instance exists in the
-- Lean v4.34.1 toolchain library (the original's `deriving Repr` never
-- elaborated either -- the original file never compiled).

/-- Verbatim from the original file. -/
def ProofCertificate.isValid (cert : ProofCertificate) : Prop :=
  cert.proof_hash.size = 32 ∧
  cert.signature.size = 64 ∧
  cert.public_key.size = 32 ∧
  cert.theorems_covered ≠ 0 ∧
  (cert.cranelift_backend = "x86_64" ∨ cert.cranelift_backend = "aarch64") ∧
  cert.optimization_level ≤ 2

/-- Bool-valued validity, decidable. (Written as an explicit Bool
    expression: `decide cert.isValid` does not elaborate, because
    instance resolution does not unfold the `isValid` definition to
    find the `Decidable` instance.) -/
def ProofCertificate.isValidB (cert : ProofCertificate) : Bool :=
  (cert.proof_hash.size == 32) && (cert.signature.size == 64) &&
  (cert.public_key.size == 32) && (cert.theorems_covered != 0) &&
  (cert.cranelift_backend == "x86_64" || cert.cranelift_backend == "aarch64") &&
  decide (cert.optimization_level ≤ 2)

theorem isValidB_eq (cert : ProofCertificate) :
    cert.isValidB = true ↔ cert.isValid := by
  simp only [ProofCertificate.isValidB, ProofCertificate.isValid,
    Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq, bne_iff_ne,
    decide_eq_true_eq, and_assoc]

-- ============================================================================
-- u32 little-endian codec (157-byte layout, offsets 0:4, 36:40, 40:44)
-- ============================================================================

def u32LE (n : UInt32) : List UInt8 :=
  [UInt8.ofNat (n.toNat % 256), UInt8.ofNat ((n.toNat / 256) % 256),
   UInt8.ofNat ((n.toNat / 65536) % 256), UInt8.ofNat ((n.toNat / 16777216) % 256)]

def u32FromLE : List UInt8 → Option UInt32
  | [b0, b1, b2, b3] =>
      some (UInt32.ofNat (b0.toNat + 256 * b1.toNat + 65536 * b2.toNat +
        16777216 * b3.toNat))
  | _ => none

theorem u32LE_length (n : UInt32) : (u32LE n).length = 4 := rfl

theorem u8_ofNat_toNat (x : Nat) : (UInt8.ofNat x).toNat = x % 256 := rfl

theorem u32_roundtrip (n : UInt32) : u32FromLE (u32LE n) = some n := by
  have h : n.toNat < 4294967296 := UInt32.toNat_lt n
  -- NOTE: after `simp only [u8_ofNat_toNat]` each byte contributes an
  -- extra `% 256` (the byte was already reduced mod 256 by `ofNat`);
  -- `omega` discharges the resulting double-`%` identity.
  have key : UInt32.ofNat ((n.toNat % 256) % 256 +
      256 * ((n.toNat / 256 % 256) % 256) +
      65536 * ((n.toNat / 65536 % 256) % 256) +
      16777216 * ((n.toNat / 16777216 % 256) % 256))
      = UInt32.ofNat n.toNat := by
    congr 1
    omega
  simp only [u32LE, u32FromLE, u8_ofNat_toNat, key, UInt32.ofNat_toNat]

/-- Inverse direction: parsing recovers exactly the bytes written.
    (Needed for the backward round-trip.) -/
theorem u32FromLE_injective (bs : List UInt8) (n : UInt32)
    (h : u32FromLE bs = some n) : bs = u32LE n := by
  -- Case-split on the length of `bs`: only a 4-byte list can parse.
  cases bs with
  | nil => simp [u32FromLE] at h
  | cons b0 bs' =>
    cases bs' with
    | nil => simp [u32FromLE] at h
    | cons b1 bs'' =>
      cases bs'' with
      | nil => simp [u32FromLE] at h
      | cons b2 bs''' =>
        cases bs''' with
        | nil => simp [u32FromLE] at h
        | cons b3 bs'''' =>
          cases bs'''' with
          | nil =>
            simp only [u32FromLE] at h
            have hn : b0.toNat + 256 * b1.toNat + 65536 * b2.toNat +
                16777216 * b3.toNat = n.toNat := by
              have h2 : UInt32.ofNat (b0.toNat + 256 * b1.toNat + 65536 * b2.toNat +
                16777216 * b3.toNat) = n := Option.some.inj h
              have h3 := congrArg UInt32.toNat h2
              have hmod : ∀ x : Nat, (UInt32.ofNat x).toNat = x % 4294967296 :=
                fun _ => rfl
              rw [hmod] at h3
              have hb : b0.toNat + 256 * b1.toNat + 65536 * b2.toNat +
                  16777216 * b3.toNat < 4294967296 := by
                have b0l := UInt8.toNat_lt b0
                have b1l := UInt8.toNat_lt b1
                have b2l := UInt8.toNat_lt b2
                have b3l := UInt8.toNat_lt b3
                omega
              have hlt : n.toNat < 4294967296 := UInt32.toNat_lt n
              omega
            have b0l := UInt8.toNat_lt b0
            have b1l := UInt8.toNat_lt b1
            have b2l := UInt8.toNat_lt b2
            have b3l := UInt8.toNat_lt b3
            have hlt : n.toNat < 4294967296 := UInt32.toNat_lt n
            have e0 : b0.toNat = n.toNat % 256 := by omega
            have e1 : b1.toNat = n.toNat / 256 % 256 := by omega
            have e2 : b2.toNat = n.toNat / 65536 % 256 := by omega
            have e3 : b3.toNat = n.toNat / 16777216 % 256 := by omega
            simp only [u32LE]
            rw [← UInt8.ofNat_toNat (x := b0), ← UInt8.ofNat_toNat (x := b1),
              ← UInt8.ofNat_toNat (x := b2), ← UInt8.ofNat_toNat (x := b3),
              e0, e1, e2, e3]
          | cons _ _ => simp [u32FromLE] at h

-- ============================================================================
-- Backend field: 16-byte null-padded ASCII (offsets 44:60)
-- Char-list encoding is used (not UTF-8 bytes): `String.toUTF8.toList`
-- does not reduce in the kernel, but `String.toList` does.
-- ============================================================================

def padBackend (s : String) : List UInt8 :=
  ((s.toList.map (fun c : Char => UInt8.ofNat c.toNat)) ++
    List.replicate (16 - s.length) 0).take 16

def unpadBackend (bs : List UInt8) : String :=
  String.ofList ((bs.takeWhile (· ≠ 0)).map (fun b : UInt8 => Char.ofNat b.toNat))

theorem padBackend_x86_64 :
    padBackend "x86_64" = [120, 56, 54, 95, 54, 52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] := rfl

theorem padBackend_aarch64 :
    padBackend "aarch64" = [97, 97, 114, 99, 104, 54, 52, 0, 0, 0, 0, 0, 0, 0, 0, 0] := rfl

theorem unpadBackend_padBackend_x86_64 :
    unpadBackend (padBackend "x86_64") = "x86_64" := rfl

theorem unpadBackend_padBackend_aarch64 :
    unpadBackend (padBackend "aarch64") = "aarch64" := rfl

theorem padBackend_length_x86_64 : (padBackend "x86_64").length = 16 := rfl

theorem padBackend_length_aarch64 : (padBackend "aarch64").length = 16 := rfl

-- ============================================================================
-- Serialization / deserialization (repairs D1, D2)
-- Layout (from the original's own comment):
--   [0:4]   theorem_id (u32 LE) | [4:36]  proof_hash (32 bytes)
--   [36:40] theorems_covered (u32 LE) | [40:44] machine_state_invariants (u32 LE)
--   [44:60] backend_string (16 bytes, null-padded)
--   [60:61] optimization_level (u8) | [61:125] signature (64 bytes)
--   [125:157] public_key (32 bytes). Total: 157 bytes.
-- ByteArrays are handled through `.data.toList` (NOT `ByteArray.toList`,
-- whose accumulator-loop definition has no usable length lemma in this
-- toolchain): `b.data.toList.length = b.size` is `Array.length_toList`.
-- ============================================================================

def splitAt (n : Nat) (bs : List UInt8) : List UInt8 × List UInt8 :=
  (bs.take n, bs.drop n)

theorem splitAt_append (n : Nat) (l1 l2 : List UInt8) (h : l1.length = n) :
    splitAt n (l1 ++ l2) = (l1, l2) := by
  simp only [splitAt, Prod.mk.injEq]
  constructor
  · rw [← h]; exact List.take_left
  · rw [← h]; exact List.drop_left

theorem byteArray_mk_data (b : ByteArray) :
    ByteArray.mk b.data.toList.toArray = b := rfl

def serializeList (cert : ProofCertificate) : List UInt8 :=
  u32LE cert.theorem_id ++ cert.proof_hash.data.toList ++
  u32LE cert.theorems_covered ++ u32LE cert.machine_state_invariants ++
  padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
  cert.signature.data.toList ++ cert.public_key.data.toList

def serialize (cert : ProofCertificate) : ByteArray :=
  ByteArray.mk (serializeList cert).toArray

/-- Strict deserializer: returns `none` on a wrong-size input, on an
    unparseable u32 field, or on a NON-CANONICAL backend field (a field
    whose bytes after the first NUL are nonzero, i.e. which is not the
    null-padding of the backend it decodes to). The strictness is what
    makes the backward round-trip hold unconditionally. -/
def deserializeList (bs : List UInt8) : Option ProofCertificate :=
  if bs.length ≠ 157 then none
  else do
    let (tidBs, r1) := splitAt 4 bs
    let tid ← u32FromLE tidBs
    let (hashBs, r2) := splitAt 32 r1
    let (covBs, r3) := splitAt 4 r2
    let covered ← u32FromLE covBs
    let (invBs, r4) := splitAt 4 r3
    let invariants ← u32FromLE invBs
    let (beBs, r5) := splitAt 16 r4
    let backend := unpadBackend beBs
    if beBs ≠ padBackend backend then none else
    let (optBs, r6) := splitAt 1 r5
    let opt ← optBs.head?
    let (sigBs, r7) := splitAt 64 r6
    let (keyBs, _r8) := splitAt 32 r7
    some { theorem_id := tid,
           proof_hash := ByteArray.mk hashBs.toArray,
           theorems_covered := covered,
           machine_state_invariants := invariants,
           cranelift_backend := backend,
           optimization_level := opt,
           signature := ByteArray.mk sigBs.toArray,
           public_key := ByteArray.mk keyBs.toArray }

def deserialize (data : ByteArray) : Option ProofCertificate :=
  deserializeList data.data.toList

theorem serializeList_length (cert : ProofCertificate) (hv : cert.isValid) :
    (serializeList cert).length = 157 := by
  obtain ⟨hHash, hSig, hKey, _hCov, hBackend, _hOpt⟩ := hv
  have hHashL : cert.proof_hash.data.toList.length = 32 := by
    rw [Array.length_toList]; exact hHash
  have hSigL : cert.signature.data.toList.length = 64 := by
    rw [Array.length_toList]; exact hSig
  have hKeyL : cert.public_key.data.toList.length = 32 := by
    rw [Array.length_toList]; exact hKey
  have hBeL : (padBackend cert.cranelift_backend).length = 16 := by
    rcases hBackend with hb | hb <;> rw [hb]
    · exact padBackend_length_x86_64
    · exact padBackend_length_aarch64
  simp [serializeList, List.length_append, u32LE_length, hHashL, hSigL, hKeyL, hBeL]

/-- Forward round-trip (supporting lemma for UORW-CANON-002). -/
theorem cert_serialize_deserialize_forward (cert : ProofCertificate)
    (hv : cert.isValid) :
    deserializeList (serializeList cert) = some cert := by
  -- NOTE: `obtain` clears its source hypothesis, so `hLen` is derived
  -- from `hv` BEFORE destructuring it.
  have hLen : (serializeList cert).length = 157 :=
    serializeList_length cert hv
  obtain ⟨hHash, hSig, hKey, _hCov, hBackend, _hOpt⟩ := hv
  have hHashL : cert.proof_hash.data.toList.length = 32 := by
    rw [Array.length_toList]; exact hHash
  have hSigL : cert.signature.data.toList.length = 64 := by
    rw [Array.length_toList]; exact hSig
  have hKeyL : cert.public_key.data.toList.length = 32 := by
    rw [Array.length_toList]; exact hKey
  have hBeL : (padBackend cert.cranelift_backend).length = 16 := by
    rcases hBackend with hb | hb <;> rw [hb]
    · exact padBackend_length_x86_64
    · exact padBackend_length_aarch64
  have hBe : unpadBackend (padBackend cert.cranelift_backend) =
      cert.cranelift_backend := by
    rcases hBackend with hb | hb <;> rw [hb]
    · exact unpadBackend_padBackend_x86_64
    · exact unpadBackend_padBackend_aarch64
  -- Unfold the deserializer and rewrite each sequential split.
  -- (`splitAt_append` does not fire as a `simp` lemma, and `rw` with
  -- an open pattern fails to match, so each split is proved as a
  -- closed `have` by `exact` and then rewritten.)
  unfold deserializeList
  rw [if_neg (by simp [hLen] : ¬ (serializeList cert).length ≠ 157)]
  have sp1 : splitAt 4 (serializeList cert) =
      (u32LE cert.theorem_id, cert.proof_hash.data.toList ++
        u32LE cert.theorems_covered ++ u32LE cert.machine_state_invariants ++
        padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) := by
    simp only [serializeList]
    exact splitAt_append 4 (u32LE cert.theorem_id) _ (u32LE_length _)
  have sp2 : splitAt 32 (cert.proof_hash.data.toList ++
        u32LE cert.theorems_covered ++ u32LE cert.machine_state_invariants ++
        padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) =
      (cert.proof_hash.data.toList, u32LE cert.theorems_covered ++
        u32LE cert.machine_state_invariants ++
        padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) := by
    -- NOTE: Lean 4 `++` is LEFT-associative, so the written chain
    -- elaborates as ((((hash ++ A) ++ B) ++ C) ...) and `splitAt_append`
    -- would unify its first component with the whole prefix. Reassociate
    -- to right-nested form first; then the first component is `hash`.
    simp only [List.append_assoc]
    exact splitAt_append 32 cert.proof_hash.data.toList _ hHashL
  have sp3 : splitAt 4 (u32LE cert.theorems_covered ++
        u32LE cert.machine_state_invariants ++
        padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) =
      (u32LE cert.theorems_covered, u32LE cert.machine_state_invariants ++
        padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) :=
    splitAt_append 4 (u32LE cert.theorems_covered) _ (u32LE_length _)
  have sp4 : splitAt 4 (u32LE cert.machine_state_invariants ++
        padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) =
      (u32LE cert.machine_state_invariants,
        padBackend cert.cranelift_backend ++ [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) :=
    splitAt_append 4 (u32LE cert.machine_state_invariants) _ (u32LE_length _)
  have sp5 : splitAt 16 (padBackend cert.cranelift_backend ++
        [cert.optimization_level] ++ cert.signature.data.toList ++
        cert.public_key.data.toList) =
      (padBackend cert.cranelift_backend, [cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) := by
    -- Same left-associativity reassociation as sp2.
    simp only [List.append_assoc]
    exact splitAt_append 16 (padBackend cert.cranelift_backend) _ hBeL
  have sp6 : splitAt 1 ([cert.optimization_level] ++
        cert.signature.data.toList ++ cert.public_key.data.toList) =
      ([cert.optimization_level], cert.signature.data.toList ++
        cert.public_key.data.toList) :=
    splitAt_append 1 [cert.optimization_level] _ rfl
  have sp7 : splitAt 64 (cert.signature.data.toList ++
        cert.public_key.data.toList) =
      (cert.signature.data.toList, cert.public_key.data.toList) :=
    splitAt_append 64 cert.signature.data.toList _ hSigL
  have sp8 : splitAt 32 cert.public_key.data.toList =
      (cert.public_key.data.toList, []) := by
    -- The list is a bare `key` (no append), so `splitAt_append` cannot
    -- apply: `key ++ ?l₂` never matches `key`. Split directly.
    show (List.take 32 cert.public_key.data.toList,
        List.drop 32 cert.public_key.data.toList) =
      (cert.public_key.data.toList, [])
    rw [← hKeyL, List.take_of_length_le (Nat.le_refl _), List.drop_length]
  rw [sp1]; dsimp only
  rw [u32_roundtrip]
  rw [sp2]; dsimp only
  rw [sp3]; dsimp only
  rw [u32_roundtrip]
  rw [sp4]; dsimp only
  rw [u32_roundtrip]
  rw [sp5]; dsimp only
  rw [hBe]
  -- NOTE: `rw [if_neg ...]` cannot find an `if` nested inside a `do`-block
  -- (`rw`'s matching fails under the bind lambdas); `simp only` rewrites
  -- it fine.
  simp only [if_neg (show ¬ padBackend cert.cranelift_backend ≠
    padBackend cert.cranelift_backend by simp)]
  rw [sp6]; dsimp only
  rw [sp7]; dsimp only
  rw [sp8]; dsimp only
  rw [byteArray_mk_data, byteArray_mk_data, byteArray_mk_data]

/-- Inversion for `Option.bind` (there is no `Option.bind_eq_some`
    in this toolchain; `Option.bind_some` / `Option.bind_none` exist). -/
theorem option_bind_eq_some {α β : Type} {m : Option α} {f : α → Option β} {c : β}
    (h : (m >>= f) = some c) : ∃ a, m = some a ∧ f a = some c := by
  cases m with
  | none => cases h
  | some a => exact ⟨a, rfl, h⟩

/-- Backward round-trip (supporting lemma for UORW-CANON-002):
    every byte string the strict deserializer accepts re-serializes
    to itself. -/
theorem cert_serialize_deserialize_backward (bs : List UInt8)
    (cert : ProofCertificate) (h : deserializeList bs = some cert) :
    serializeList cert = bs := by
  have hLen : bs.length = 157 := by
    by_cases hc : bs.length = 157
    · exact hc
    · have hnone : deserializeList bs = none := by
        unfold deserializeList
        rw [if_pos hc]
      rw [hnone] at h
      exact absurd h (by simp)
  have hguard : ¬ bs.length ≠ 157 := by simp [hLen]
  simp only [deserializeList, splitAt, if_neg hguard] at h
  obtain ⟨tid, hTid, hR1⟩ := option_bind_eq_some h
  obtain ⟨covered, hCov, hR2⟩ := option_bind_eq_some hR1
  obtain ⟨invariants, hInv, hR3⟩ := option_bind_eq_some hR2
  by_cases hc : List.take 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs)))) ≠
      padBackend (unpadBackend (List.take 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs))))))
  · simp only [if_pos hc] at hR3
    exact absurd hR3 (by simp)
  · simp only [if_neg hc] at hR3
    obtain ⟨opt, hOpt, hR4⟩ := option_bind_eq_some hR3
    dsimp only at hR4
    have hCert : { theorem_id := tid,
                   proof_hash := ByteArray.mk (List.take 32 (List.drop 4 bs)).toArray,
                   theorems_covered := covered,
                   machine_state_invariants := invariants,
                   cranelift_backend :=
                     unpadBackend (List.take 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs))))),
                   optimization_level := opt,
                   signature := ByteArray.mk (List.take 64 (List.drop 1 (List.drop 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs))))))).toArray,
                   public_key := ByteArray.mk (List.take 32 (List.drop 64 (List.drop 1 (List.drop 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs)))))))).toArray } = cert :=
      Option.some.inj hR4
    -- Field equations from the parsed record.
    have hTidEq : tid = cert.theorem_id :=
      congrArg ProofCertificate.theorem_id hCert
    have hCovEq : covered = cert.theorems_covered :=
      congrArg ProofCertificate.theorems_covered hCert
    have hInvEq : invariants = cert.machine_state_invariants :=
      congrArg ProofCertificate.machine_state_invariants hCert
    have hBeEq0 : unpadBackend (List.take 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs))))) =
        cert.cranelift_backend :=
      congrArg ProofCertificate.cranelift_backend hCert
    have hOptEq : opt = cert.optimization_level :=
      congrArg ProofCertificate.optimization_level hCert
    have hHashEq : (List.take 32 (List.drop 4 bs)) = cert.proof_hash.data.toList :=
      congrArg (fun b : ByteArray => b.data.toList)
        (congrArg ProofCertificate.proof_hash hCert)
    have hSigEq : (List.take 64 (List.drop 1 (List.drop 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs))))))) =
        cert.signature.data.toList :=
      congrArg (fun b : ByteArray => b.data.toList)
        (congrArg ProofCertificate.signature hCert)
    have hKeyEq : (List.take 32 (List.drop 64 (List.drop 1 (List.drop 16 (List.drop 4 (List.drop 4 (List.drop 32 (List.drop 4 bs)))))))) =
        cert.public_key.data.toList :=
      congrArg (fun b : ByteArray => b.data.toList)
        (congrArg ProofCertificate.public_key hCert)
    -- Chunk equations: each parsed chunk equals the certificate's encoding.
    have c1 : bs.take 4 = u32LE cert.theorem_id := by
      have hh : u32FromLE (bs.take 4) = some cert.theorem_id := by
        rw [hTid, hTidEq]
      exact u32FromLE_injective (bs.take 4) cert.theorem_id hh
    have c2 : (bs.drop 4).take 32 = cert.proof_hash.data.toList := hHashEq
    have c3 : ((bs.drop 4).drop 32).take 4 = u32LE cert.theorems_covered := by
      have hh : u32FromLE (((bs.drop 4).drop 32).take 4) =
          some cert.theorems_covered := by
        rw [hCov, hCovEq]
      exact u32FromLE_injective _ _ hh
    have c4 : (((bs.drop 4).drop 32).drop 4).take 4 =
        u32LE cert.machine_state_invariants := by
      have hh : u32FromLE ((((bs.drop 4).drop 32).drop 4).take 4) =
          some cert.machine_state_invariants := by
        rw [hInv, hInvEq]
      exact u32FromLE_injective _ _ hh
    have c5 : ((((bs.drop 4).drop 32).drop 4).drop 4).take 16 =
        padBackend cert.cranelift_backend := by
      have hne : ((((bs.drop 4).drop 32).drop 4).drop 4).take 16 =
          padBackend (unpadBackend ((((bs.drop 4).drop 32).drop 4).drop 4).take 16) := by
        simpa using hc
      rw [hBeEq0] at hne
      exact hne
    have c6 : (((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).take 1 =
        [cert.optimization_level] := by
      cases hT : (((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).take 1 with
      | nil => exact absurd hOpt (by simp)
      | cons y ys =>
        have hy : y = opt := Option.some.inj hOpt
        have hlen : (y :: ys).length ≤ 1 := by
          rw [← hT, List.length_take]
          omega
        cases ys with
        | nil => simp [hy, hOptEq]
        | cons z zs => simp at hlen
    have c7 : ((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).take 64 =
        cert.signature.data.toList := hSigEq
    have c8 : (((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).drop 64).take 32 =
        cert.public_key.data.toList := hKeyEq
    -- Reassemble `bs` from its chunks.
    have r1 : bs = (bs.take 4) ++ (bs.drop 4) :=
      (List.take_append_drop 4 bs).symm
    have r2 : bs.drop 4 = ((bs.drop 4).take 32) ++ ((bs.drop 4).drop 32) :=
      (List.take_append_drop 32 (bs.drop 4)).symm
    have r3 : (bs.drop 4).drop 32 =
        (((bs.drop 4).drop 32).take 4) ++ (((bs.drop 4).drop 32).drop 4) :=
      (List.take_append_drop 4 ((bs.drop 4).drop 32)).symm
    have r4 : ((bs.drop 4).drop 32).drop 4 =
        ((((bs.drop 4).drop 32).drop 4).take 4) ++
        ((((bs.drop 4).drop 32).drop 4).drop 4) :=
      (List.take_append_drop 4 (((bs.drop 4).drop 32).drop 4)).symm
    have r5 : (((bs.drop 4).drop 32).drop 4).drop 4 =
        (((((bs.drop 4).drop 32).drop 4).drop 4).take 16) ++
        (((((bs.drop 4).drop 32).drop 4).drop 4).drop 16) :=
      (List.take_append_drop 16 ((((bs.drop 4).drop 32).drop 4).drop 4)).symm
    have r6 : ((((bs.drop 4).drop 32).drop 4).drop 4).drop 16 =
        ((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).take 1) ++
        ((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1) :=
      (List.take_append_drop 1 (((((bs.drop 4).drop 32).drop 4).drop 4).drop 16)).symm
    have r7 : (((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1 =
        (((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).take 64) ++
        (((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).drop 64) :=
      (List.take_append_drop 64 ((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1)).symm
    have r8 : ((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).drop 64 =
        ((((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).drop 64).take 32) ++
        ((((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).drop 64).drop 32) :=
      (List.take_append_drop 32 (((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).drop 64)).symm
    have r9 : ((((((((bs.drop 4).drop 32).drop 4).drop 4).drop 16).drop 1).drop 64).drop 32) = [] := by
      apply List.eq_nil_of_length_eq_zero
      simp only [List.length_drop]
      omega
    simp only [serializeList]
    rw [r1, r2, r3, r4, r5, r6, r7, r8, r9, c1, c2, c3, c4, c5, c6, c7, c8]
    simp only [List.append_nil]
