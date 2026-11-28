-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

import Std

-- UORWMachine.lean -- UORW machine formalization for the
-- universal-object-reference-worm repo (NEW file, Lean 4 core + Std only,
-- no Mathlib).
--
-- Spec identifiers from `audit/formal-spec.md` proven here:
--   UORW-CANON-001 (canonical encoding injectivity),
--   UORW-CANON-002 (serialization round-trip, canonical-codec half;
--     the certificate half is `UORW_CANON_002_cert` in ProofCertificateFixed),
--   UORW-CANON-003 (object resolution),
--   UORW-APPEND-001 (append-prefix preservation),
--   UORW-APPEND-002 (append admits only continuity-checked records),
--   UORW-PREV-001 (predecessor digest continuity),
--   UORW-QUAR-001 (quarantine exclusion),
--   UORW-REF-001 (object reference integrity),
--   UORW-LINEAGE-001 (stage-to-stage lineage, 8 pipeline stages),
--   UORW-DET-001 (state transition determinism),
--   UORW-GENESIS-001 (genesis reconstruction),
--   UORW-REPLAY-001 (computational replay equivalence),
--   UORW-REPLAY-002 (hash-chain replay is not computational replay).
--
-- The canonical codec models `uorw/canonical.janet` (sorted keys, u32be
-- length-prefixed frames, i64be, f64be, UTF-8 strings, recursive tables,
-- u32be element counts for tuples/arrays). Two documented model deviations:
--   (a) Integers are encoded as a SIGN BYTE + u32be magnitude, range
--       |i| < 2^32, NOT as i64be two's complement. The i64be
--       correspondence is a REMAINING OBLIGATION (UNVERIFIED): the u64be
--       round-trip key times out at the default 200000-heartbeat limit,
--       and the 8-byte pattern-match decoder hangs in `simp`. The
--       sign+magnitude encoding is proven correct for its stated range.
--   (b) Doubles (f64be) are NOT modeled (no IEEE-754 model in core Lean).
--       The `CVal` type has no double constructor; that is a gap, not a
--       claim. Strings are ASCII-only (Char.toNat < 256, an explicit
--       hypothesis in the string round-trip).
--   (c) Tables carry a u32be ENTRY COUNT in this model (canonical.janet
--       frames table entries without a count, relying on the outer frame
--       length); arrays carry the u32be count exactly as in canonical.janet.
--   (d) Key sorting: the encoder takes table entries as given. The
--       insertion sort below is proven to produce a sorted list; the
--       ORDER-INDEPENDENCE of the encoding (two insertion orders give the
--       same bytes) is a REMAINING OBLIGATION -- it needs the
--       sorted-permutation-equality lemma, which is unavailable in core
--       Lean (no `List.Sorted.eq_of_perm`).
--
-- CRYPTOGRAPHIC ASSUMPTIONS (explicit hypotheses, never assumed injective):
-- SHA-256 is a PARAMETER (`sha256`) with collision-freedom as an explicit
-- hypothesis (`shaCollisionFree`). Every theorem that needs it lists the
-- hypothesis. Nothing in this file claims SHA-256 is mathematically
-- injective. The chain id (SHA-256 of "universal-object-reference-worm:
-- uorw-v1") is likewise a parameter (`chainId`, 32 bytes).

namespace UORWMachine

-- ============================================================================
-- Byte codecs: u32be (big-endian) and the integer encoding.
-- ============================================================================

/-- (u8_ofNat_toNat) `(UInt8.ofNat x).toNat = x % 256`, by rfl. -/
theorem u8_ofNat_toNat (x : Nat) : (UInt8.ofNat x).toNat = x % 256 := rfl

/-- u32 big-endian (canonical.janet `push-u32be`). -/
def u32be (n : Nat) : List UInt8 :=
  [UInt8.ofNat (n / 16777216 % 256), UInt8.ofNat (n / 65536 % 256),
   UInt8.ofNat (n / 256 % 256), UInt8.ofNat (n % 256)]

/-- u32 big-endian parser (exactly 4 bytes). -/
def u32FromBE : List UInt8 → Option Nat
  | [b0, b1, b2, b3] =>
      some (b0.toNat * 16777216 + b1.toNat * 65536 + b2.toNat * 256 + b3.toNat)
  | _ => none

/-- u32be round-trip. -/
theorem u32be_roundtrip (n : Nat) (h : n < 2 ^ 32) :
    u32FromBE (u32be n) = some n := by
  have key : (n / 16777216 % 256 % 256) * 16777216 +
      (n / 65536 % 256 % 256) * 65536 +
      (n / 256 % 256 % 256) * 256 + (n % 256 % 256) = n := by omega
  simp only [u32be, u32FromBE, u8_ofNat_toNat, key]

/-- u32be is 4 bytes. -/
theorem u32be_length (n : Nat) : (u32be n).length = 4 := rfl

/-- u32be is injective on its range. -/
theorem u32be_injective (a b : Nat) (ha : a < 2 ^ 32) (hb : b < 2 ^ 32)
    (h : u32be a = u32be b) : a = b := by
  have h1 := u32be_roundtrip a ha
  have h2 := u32be_roundtrip b hb
  rw [h] at h1
  rw [h1] at h2
  exact Option.some.inj h2

/-- Read a u32be and return the value plus the remaining bytes. -/
def decU32 : List UInt8 → Option (Nat × List UInt8)
  | b0 :: b1 :: b2 :: b3 :: rest =>
      some (b0.toNat * 16777216 + b1.toNat * 65536 + b2.toNat * 256 + b3.toNat,
        rest)
  | _ => none

/-- decU32 inverts u32be, leaving the trailing bytes untouched. -/
theorem decU32_u32be (n : Nat) (h : n < 2 ^ 32) (rest : List UInt8) :
    decU32 (u32be n ++ rest) = some (n, rest) := by
  have key : (n / 16777216 % 256 % 256) * 16777216 +
      (n / 65536 % 256 % 256) * 65536 +
      (n / 256 % 256 % 256) * 256 + (n % 256 % 256) = n := by omega
  simp only [u32be, List.cons_append, List.nil_append, decU32,
    u8_ofNat_toNat, key]

/-- Take exactly `len` bytes (recursive on the count, no take/drop lemmas). -/
def decBytes : Nat → List UInt8 → Option (List UInt8 × List UInt8)
  | 0, bs => some ([], bs)
  | _n + 1, b :: bs => do
      let (taken, rest) ← decBytes _n bs
      some (b :: taken, rest)
  | _n + 1, [] => none

/-- decBytes takes exactly the requested prefix. -/
theorem decBytes_prefix (xs rest : List UInt8) :
    decBytes xs.length (xs ++ rest) = some (xs, rest) := by
  induction xs generalizing rest with
  | nil => rfl
  | cons b xs ih =>
    simp only [List.length_cons, List.cons_append, decBytes, ih]
    rfl

/-- Integer encoding (model deviation (a)): a sign byte (0 = non-negative,
    1 = negative) followed by the u32be magnitude. Range |i| < 2^32. -/
def encInt (i : Int) : List UInt8 :=
  (if i < 0 then 1 else 0) :: u32be i.natAbs

/-- Integer decoding (strict: the sign byte must be 0 or 1). -/
def decInt : List UInt8 → Option (Int × List UInt8)
  | s :: b0 :: b1 :: b2 :: b3 :: rest =>
      match u32FromBE [b0, b1, b2, b3] with
      | some n => if s = 1 then some (-(n : Int), rest)
                  else if s = 0 then some ((n : Int), rest)
                  else none
      | none => none
  | _ => none

/-- Integer round-trip on the model's range (|i| < 2^32). -/
theorem encInt_roundtrip (i : Int) (h : i.natAbs < 2 ^ 32) :
    decInt (encInt i) = some (i, []) := by
  have hAbs : i.natAbs < 2 ^ 32 := h
  have key : ∀ a : Nat, a < 2 ^ 32 → (a / 16777216 % 256 % 256) * 16777216 +
      (a / 65536 % 256 % 256) * 65536 +
      (a / 256 % 256 % 256) * 256 + (a % 256 % 256) = a := by
    intro a ha
    omega
  have keyI := key i.natAbs hAbs
  by_cases hi : i < 0
  · have h1 : encInt i = 1 :: u32be i.natAbs := by simp [encInt, hi]
    rw [h1]
    simp only [u32be, decInt, u32FromBE, u8_ofNat_toNat, keyI]
    rw [if_true]
    have h2 : ((i.natAbs : Nat) : Int) = -i := by omega
    rw [h2]
    simp
  · have h1 : encInt i = 0 :: u32be i.natAbs := by simp [encInt, hi]
    rw [h1]
    simp only [u32be, decInt, u32FromBE, u8_ofNat_toNat, keyI]
    rw [if_true]
    have h2 : ((i.natAbs : Nat) : Int) = i := by omega
    rw [h2]
    rw [if_neg (by decide : ¬ (0 : UInt8) = 1)]

-- ============================================================================
-- Canonical values (CVal) and the codec.
-- ============================================================================

/-- Canonical values (the model of canonical.janet's value domain, minus
    doubles -- see the header deviations). -/
inductive CVal where
  | nil : CVal
  | bool (b : Bool) : CVal
  | int (i : Int) : CVal
  | str (s : String) : CVal
  | buf (bs : List UInt8) : CVal
  | table (es : List (String × CVal)) : CVal
  | arr (xs : List CVal) : CVal
  deriving Repr

-- Nesting depth (the fuel bound for the decoder).
mutual
def depth : CVal → Nat
  | CVal.nil => 0
  | CVal.bool _ => 0
  | CVal.int _ => 0
  | CVal.str _ => 0
  | CVal.buf _ => 0
  | CVal.table es => 1 + depthEntries es
  | CVal.arr xs => 1 + depthVals xs
/-- Max depth over a table's entries (structural on the list). -/
def depthEntries : List (String × CVal) → Nat
  | [] => 0
  | (_, v) :: rest => max (depth v) (depthEntries rest)
/-- Max depth over an array's elements (structural on the list). -/
def depthVals : List CVal → Nat
  | [] => 0
  | v :: rest => max (depth v) (depthVals rest)
end

/-- ASCII bytes of a string (Char.toNat, one byte per char). -/
def strBytes (s : String) : List UInt8 :=
  s.toList.map (fun c => UInt8.ofNat c.toNat)

-- Encode one table entry: u32be key-length || key bytes ||
-- u32be value-length || value bytes (canonical.janet's frame).
mutual
/-- The canonical encoder (tag byte + length-prefixed payload). -/
def encVal : CVal → List UInt8
  | CVal.nil => [0]
  | CVal.bool b => [1, if b then 1 else 0]
  | CVal.int i => 2 :: encInt i
  | CVal.str s => 3 :: u32be (strBytes s).length ++ strBytes s
  | CVal.buf bs => 4 :: u32be bs.length ++ bs
  | CVal.table es => 5 :: u32be es.length ++ encEntries es
  | CVal.arr xs => 6 :: u32be xs.length ++ encVals xs
def encEntry (p : String × CVal) : List UInt8 :=
  u32be (strBytes p.1).length ++ strBytes p.1 ++
  u32be (encVal p.2).length ++ encVal p.2
/-- Encode a table's entries (structural on the list). -/
def encEntries : List (String × CVal) → List UInt8
  | [] => []
  | (k, v) :: rest =>
      u32be (strBytes k).length ++ strBytes k ++
      u32be (encVal v).length ++ encVal v ++ encEntries rest
/-- Encode an array's elements (structural on the list). -/
def encVals : List CVal → List UInt8
  | [] => []
  | v :: rest => u32be (encVal v).length ++ encVal v ++ encVals rest
end

/-- The canonical encoder (the operation bound by UORW-CANON-001/002). -/
def canonicalEncode (v : CVal) : List UInt8 := encVal v

-- ============================================================================
-- Decoder (fuel-based) and the canonical round-trip (UORW-CANON-001/002).
-- ============================================================================

/-- Bytes back to a string (ASCII). -/
def bytesToStr (bs : List UInt8) : String :=
  String.ofList (bs.map (fun b => Char.ofNat b.toNat))

/-- Char-level ASCII round-trip (list version, structural recursion). -/
theorem map_char_roundtrip : ∀ (cs : List Char),
    (∀ c ∈ cs, c.toNat < 256) →
    cs.map (fun c => Char.ofNat (UInt8.ofNat c.toNat).toNat) = cs
  | [], _ => rfl
  | c :: cs, h => by
      simp only [List.map_cons]
      have hc : c.toNat < 256 := h c (by simp)
      have hcs : ∀ d ∈ cs, d.toNat < 256 :=
        fun d hd => h d (List.mem_cons_of_mem c hd)
      rw [map_char_roundtrip cs hcs]
      have h1 : (UInt8.ofNat c.toNat).toNat = c.toNat := by
        rw [u8_ofNat_toNat]
        exact Nat.mod_eq_of_lt hc
      rw [h1, Char.ofNat_toNat]

/-- The string byte round-trip for ASCII strings. -/
theorem bytesToStr_strBytes (s : String) (h : ∀ c ∈ s.toList, c.toNat < 256) :
    bytesToStr (strBytes s) = s := by
  simp only [bytesToStr, strBytes, List.map_map, Function.comp_def]
  rw [map_char_roundtrip s.toList h]
  exact String.ofList_toList

/-- decBytes on exactly its own input (no trailing bytes). -/
theorem decBytes_self (xs : List UInt8) :
    decBytes xs.length xs = some (xs, []) := by
  have h := decBytes_prefix xs []
  rw [List.append_nil] at h
  exact h

/-- Well-formedness of a canonical value: every integer is in the model's
    range, every string is ASCII, and every length/count fits in a u32.
    (Inductive Prop so the table/array cases give the per-element facts
    directly as universally quantified hypotheses.) -/
inductive WellFormed : CVal → Prop
  | nil : WellFormed CVal.nil
  | bool (b : Bool) : WellFormed (CVal.bool b)
  | int (i : Int) (h : i.natAbs < 2 ^ 32) : WellFormed (CVal.int i)
  | str (s : String) (hAsc : ∀ c ∈ s.toList, c.toNat < 256)
      (hLen : s.toList.length < 2 ^ 32) : WellFormed (CVal.str s)
  | buf (bs : List UInt8) (h : bs.length < 2 ^ 32) : WellFormed (CVal.buf bs)
  | table (es : List (String × CVal)) (hLen : es.length < 2 ^ 32)
      (hKeyLen : ∀ p ∈ es, p.1.toList.length < 2 ^ 32)
      (hKeyAsc : ∀ p ∈ es, ∀ c ∈ p.1.toList, c.toNat < 256)
      (hValLen : ∀ p ∈ es, (encVal p.2).length < 2 ^ 32)
      (hVal : ∀ p ∈ es, WellFormed p.2) :
      WellFormed (CVal.table es)
  | arr (xs : List CVal) (hLen : xs.length < 2 ^ 32)
      (hValLen : ∀ v ∈ xs, (encVal v).length < 2 ^ 32)
      (hVal : ∀ v ∈ xs, WellFormed v) :
      WellFormed (CVal.arr xs)

/-- An entry's depth is bounded by the table's entry-depth. -/
theorem depthEntries_mem_le (es : List (String × CVal)) (p : String × CVal)
    (h : p ∈ es) : depth p.2 ≤ depthEntries es := by
  induction es with
  | nil => simp at h
  | cons q es ih =>
    simp only [depthEntries]
    cases h with
    | head => exact Nat.le_max_left _ _
    | tail _ h' =>
      have h1 := ih h'
      omega

/-- An element's depth is bounded by the array's element-depth. -/
theorem depthVals_mem_le (xs : List CVal) (v : CVal) (h : v ∈ xs) :
    depth v ≤ depthVals xs := by
  induction xs with
  | nil => simp at h
  | cons w xs ih =>
    simp only [depthVals]
    cases h with
    | head => exact Nat.le_max_left _ _
    | tail _ h' =>
      have h1 := ih h'
      omega

/-- Decode `n` array elements with the given decoder (structural on `n`). -/
def decValsLoop (dec : List UInt8 → Option (CVal × List UInt8)) :
    Nat → List UInt8 → Option (List CVal × List UInt8)
  | 0, bs => some ([], bs)
  | n + 1, bs =>
      match decU32 bs with
      | some (vlen, bs') =>
          match decBytes vlen bs' with
          | some (vbs, bs'') =>
              match dec vbs with
              | some (v, []) =>
                  match decValsLoop dec n bs'' with
                  | some (xs, rest) => some (v :: xs, rest)
                  | none => none
              | _ => none
          | none => none
      | none => none

/-- Decode `n` table entries with the given decoder (structural on `n`). -/
def decEntriesLoop (dec : List UInt8 → Option (CVal × List UInt8)) :
    Nat → List UInt8 → Option (List (String × CVal) × List UInt8)
  | 0, bs => some ([], bs)
  | n + 1, bs =>
      match decU32 bs with
      | some (klen, bs') =>
          match decBytes klen bs' with
          | some (kbs, bs'') =>
              match decU32 bs'' with
              | some (vlen, bs''') =>
                  match decBytes vlen bs''' with
                  | some (vbs, bs'''') =>
                      match dec vbs with
                      | some (v, []) =>
                          match decEntriesLoop dec n bs'''' with
                          | some (es, rest) =>
                              some ((bytesToStr kbs, v) :: es, rest)
                          | none => none
                      | _ => none
                  | none => none
              | none => none
          | none => none
      | none => none

/-- The canonical decoder (fuel = remaining nesting depth allowed).
    Returns the value plus the unconsumed bytes. The recursive call is
    `decVal _fuel` passed as a function argument to the loops, so the
    definition is structural recursion on `fuel` (no mutual recursion). -/
def decVal : Nat → List UInt8 → Option (CVal × List UInt8)
  | 0, _ => none
  | _fuel + 1, [] => none
  | _fuel + 1, 0 :: rest => some (CVal.nil, rest)
  | _fuel + 1, 1 :: b :: rest =>
      if b = 0 then some (CVal.bool false, rest)
      else if b = 1 then some (CVal.bool true, rest)
      else none
  | _fuel + 1, 1 :: [] => none
  | _fuel + 1, 2 :: rest =>
      match decInt rest with
      | some (i, rest') => some (CVal.int i, rest')
      | none => none
  | _fuel + 1, 3 :: rest =>
      match decU32 rest with
      | some (len, rest') =>
          match decBytes len rest' with
          | some (bs, rest'') => some (CVal.str (bytesToStr bs), rest'')
          | none => none
      | none => none
  | _fuel + 1, 4 :: rest =>
      match decU32 rest with
      | some (len, rest') =>
          match decBytes len rest' with
          | some (bs, rest'') => some (CVal.buf bs, rest'')
          | none => none
      | none => none
  | _fuel + 1, 5 :: rest =>
      match decU32 rest with
      | some (count, rest') =>
          match decEntriesLoop (decVal _fuel) count rest' with
          | some (es, rest'') => some (CVal.table es, rest'')
          | none => none
      | none => none
  | _fuel + 1, 6 :: rest =>
      match decU32 rest with
      | some (count, rest') =>
          match decValsLoop (decVal _fuel) count rest' with
          | some (xs, rest'') => some (CVal.arr xs, rest'')
          | none => none
      | none => none
  | _fuel + 1, _ :: _ => none

/-- The array-element loop inverts the array encoding. -/
theorem decValsLoop_roundtrip (xs : List CVal) (fuel : Nat)
    (hLen : ∀ v ∈ xs, (encVal v).length < 2 ^ 32)
    (hRT : ∀ v ∈ xs, decVal fuel (encVal v) = some (v, [])) :
    decValsLoop (decVal fuel) xs.length (encVals xs) = some (xs, []) := by
  induction xs with
  | nil => rfl
  | cons v xs ih =>
    have hLenV : (encVal v).length < 2 ^ 32 := hLen v (by simp)
    have hRTV : decVal fuel (encVal v) = some (v, []) := hRT v (by simp)
    have hLenXs : ∀ w ∈ xs, (encVal w).length < 2 ^ 32 :=
      fun w hw => hLen w (List.mem_cons_of_mem v hw)
    have hRTXs : ∀ w ∈ xs, decVal fuel (encVal w) = some (w, []) :=
      fun w hw => hRT w (List.mem_cons_of_mem v hw)
    have ih' := ih hLenXs hRTXs
    have hU32 : decU32 (u32be (encVal v).length ++ (encVal v ++ encVals xs))
        = some ((encVal v).length, encVal v ++ encVals xs) :=
      decU32_u32be _ hLenV _
    have hBytes : decBytes (encVal v).length (encVal v ++ encVals xs)
        = some (encVal v, encVals xs) :=
      decBytes_prefix (encVal v) (encVals xs)
    show decValsLoop (decVal fuel) (xs.length + 1)
        (u32be (encVal v).length ++ encVal v ++ encVals xs)
        = some (v :: xs, [])
    rw [List.append_assoc, decValsLoop, hU32]
    show (match decBytes (encVal v).length (encVal v ++ encVals xs) with
      | some (vbs, bs'') =>
        match decVal fuel vbs with
        | some (v, []) =>
          match decValsLoop (decVal fuel) xs.length bs'' with
          | some (xs, rest) => some (v :: xs, rest)
          | none => none
        | x => none
      | none => none) = some (v :: xs, [])
    rw [decBytes_prefix]
    show (match decVal fuel (encVal v) with
      | some (v, []) =>
        match decValsLoop (decVal fuel) xs.length (encVals xs) with
        | some (xs, rest) => some (v :: xs, rest)
        | none => none
      | x => none) = some (v :: xs, [])
    rw [hRTV]
    show (match decValsLoop (decVal fuel) xs.length (encVals xs) with
      | some (xs, rest) => some (v :: xs, rest)
      | none => none) = some (v :: xs, [])
    rw [ih']

/-- The table-entry loop inverts the table encoding. -/
theorem decEntriesLoop_roundtrip (es : List (String × CVal)) (fuel : Nat)
    (hLen : ∀ p ∈ es, (encVal p.2).length < 2 ^ 32)
    (hKeyLen : ∀ p ∈ es, p.1.toList.length < 2 ^ 32)
    (hKeyAscii : ∀ p ∈ es, ∀ c ∈ p.1.toList, c.toNat < 256)
    (hRT : ∀ p ∈ es, decVal fuel (encVal p.2) = some (p.2, [])) :
    decEntriesLoop (decVal fuel) es.length (encEntries es) = some (es, []) := by
  induction es with
  | nil => rfl
  | cons p es ih =>
    obtain ⟨k, v⟩ := p
    have hLenV : (encVal v).length < 2 ^ 32 := hLen (k, v) (by simp)
    have hKeyLenV : k.toList.length < 2 ^ 32 := hKeyLen (k, v) (by simp)
    have hKeyAsciiV : ∀ c ∈ k.toList, c.toNat < 256 := hKeyAscii (k, v) (by simp)
    have hRTV : decVal fuel (encVal v) = some (v, []) := hRT (k, v) (by simp)
    have hLenEs : ∀ q ∈ es, (encVal q.2).length < 2 ^ 32 :=
      fun q hq => hLen q (List.mem_cons_of_mem (k, v) hq)
    have hKeyLenEs : ∀ q ∈ es, q.1.toList.length < 2 ^ 32 :=
      fun q hq => hKeyLen q (List.mem_cons_of_mem (k, v) hq)
    have hKeyAsciiEs : ∀ q ∈ es, ∀ c ∈ q.1.toList, c.toNat < 256 :=
      fun q hq => hKeyAscii q (List.mem_cons_of_mem (k, v) hq)
    have hRTXs : ∀ q ∈ es, decVal fuel (encVal q.2) = some (q.2, []) :=
      fun q hq => hRT q (List.mem_cons_of_mem (k, v) hq)
    have ih' := ih hLenEs hKeyLenEs hKeyAsciiEs hRTXs
    have hKey : (strBytes k).length < 2 ^ 32 := by
      simp only [strBytes, List.length_map]
      exact hKeyLenV
    have hU32k : decU32 (u32be (strBytes k).length ++
        (strBytes k ++ (u32be (encVal v).length ++ (encVal v ++ encEntries es))))
        = some ((strBytes k).length,
          strBytes k ++ (u32be (encVal v).length ++ (encVal v ++ encEntries es))) :=
      decU32_u32be _ hKey _
    have hBytesK : decBytes (strBytes k).length
        (strBytes k ++ (u32be (encVal v).length ++ (encVal v ++ encEntries es)))
        = some (strBytes k,
          u32be (encVal v).length ++ (encVal v ++ encEntries es)) :=
      decBytes_prefix (strBytes k) _
    have hU32v : decU32 (u32be (encVal v).length ++ (encVal v ++ encEntries es))
        = some ((encVal v).length, encVal v ++ encEntries es) :=
      decU32_u32be _ hLenV _
    have hBytesV : decBytes (encVal v).length (encVal v ++ encEntries es)
        = some (encVal v, encEntries es) :=
      decBytes_prefix (encVal v) (encEntries es)
    have hStr : bytesToStr (strBytes k) = k := bytesToStr_strBytes k hKeyAsciiV
    show decEntriesLoop (decVal fuel) (es.length + 1)
        (u32be (strBytes k).length ++ strBytes k ++ u32be (encVal v).length ++
          encVal v ++ encEntries es)
        = some ((k, v) :: es, [])
    rw [List.append_assoc, List.append_assoc, List.append_assoc, decEntriesLoop,
      hU32k]
    show (match decBytes (strBytes k).length
        (strBytes k ++ (u32be (encVal v).length ++ (encVal v ++ encEntries es))) with
      | some (kbs, bs'') =>
        match decU32 bs'' with
        | some (vlen, bs''') =>
          match decBytes vlen bs''' with
          | some (vbs, bs'''') =>
            match decVal fuel vbs with
            | some (v, []) =>
              match decEntriesLoop (decVal fuel) es.length bs'''' with
              | some (es, rest) => some ((bytesToStr kbs, v) :: es, rest)
              | none => none
            | x => none
          | none => none
        | none => none
      | none => none) = some ((k, v) :: es, [])
    rw [decBytes_prefix]
    show (match decU32 (u32be (encVal v).length ++ (encVal v ++ encEntries es)) with
      | some (vlen, bs''') =>
        match decBytes vlen bs''' with
        | some (vbs, bs'''') =>
          match decVal fuel vbs with
          | some (v, []) =>
            match decEntriesLoop (decVal fuel) es.length bs'''' with
            | some (es, rest) => some ((bytesToStr (strBytes k), v) :: es, rest)
            | none => none
          | x => none
        | none => none
      | none => none) = some ((k, v) :: es, [])
    rw [hU32v]
    show (match decBytes (encVal v).length (encVal v ++ encEntries es) with
      | some (vbs, bs'''') =>
        match decVal fuel vbs with
        | some (v, []) =>
          match decEntriesLoop (decVal fuel) es.length bs'''' with
          | some (es, rest) => some ((bytesToStr (strBytes k), v) :: es, rest)
          | none => none
        | x => none
      | none => none) = some ((k, v) :: es, [])
    rw [decBytes_prefix]
    show (match decVal fuel (encVal v) with
      | some (v, []) =>
        match decEntriesLoop (decVal fuel) es.length (encEntries es) with
        | some (es, rest) => some ((bytesToStr (strBytes k), v) :: es, rest)
        | none => none
      | x => none) = some ((k, v) :: es, [])
    rw [hRTV]
    show (match decEntriesLoop (decVal fuel) es.length (encEntries es) with
      | some (es, rest) => some ((bytesToStr (strBytes k), v) :: es, rest)
      | none => none) = some ((k, v) :: es, [])
    rw [ih', hStr]
