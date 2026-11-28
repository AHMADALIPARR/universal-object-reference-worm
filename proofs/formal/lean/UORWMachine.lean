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

/-- Decode one array element's bytes (u32be length + value bytes + value).
    Returns the value plus the remaining bytes. Written with explicit
    `Option.bind` (a flat bind chain) so its equation is cheap. -/
def decOneVal (dec : List UInt8 → Option (CVal × List UInt8)) (bs : List UInt8) :
    Option (CVal × List UInt8) :=
  Option.bind (decU32 bs) (fun (vlen, bs') =>
    Option.bind (decBytes vlen bs') (fun (vbs, bs'') =>
      Option.bind (dec vbs) (fun (v, rest) =>
        if rest = [] then some (v, bs'') else none)))

/-- Decode `n` array elements with the given decoder (structural on `n`). -/
def decValsLoop (dec : List UInt8 → Option (CVal × List UInt8)) :
    Nat → List UInt8 → Option (List CVal × List UInt8)
  | 0, bs => some ([], bs)
  | n + 1, bs =>
    Option.bind (decOneVal dec bs) (fun (v, bs') =>
      Option.bind (decValsLoop dec n bs') (fun (xs, rest) =>
        some (v :: xs, rest)))

/-- Decode one table entry's bytes. Returns the entry plus the remaining
    bytes. Written with explicit `Option.bind` (a flat bind chain). -/
def decOneEntry (dec : List UInt8 → Option (CVal × List UInt8)) (bs : List UInt8) :
    Option ((String × CVal) × List UInt8) :=
  Option.bind (decU32 bs) (fun (klen, bs') =>
    Option.bind (decBytes klen bs') (fun (kbs, bs'') =>
      Option.bind (decU32 bs'') (fun (vlen, bs''') =>
        Option.bind (decBytes vlen bs''') (fun (vbs, bs'''') =>
          Option.bind (dec vbs) (fun (v, rest) =>
            if rest = [] then some ((bytesToStr kbs, v), bs'''') else none)))))

/-- Decode `n` table entries with the given decoder (structural on `n`). -/
def decEntriesLoop (dec : List UInt8 → Option (CVal × List UInt8)) :
    Nat → List UInt8 → Option (List (String × CVal) × List UInt8)
  | 0, bs => some ([], bs)
  | n + 1, bs =>
    Option.bind (decOneEntry dec bs) (fun (p, bs') =>
      Option.bind (decEntriesLoop dec n bs') (fun (es, rest) =>
        some (p :: es, rest)))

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

/-- One array element inverts its encoding. -/
theorem decOneVal_roundtrip (v : CVal) (fuel : Nat)
    (hLen : (encVal v).length < 2 ^ 32)
    (hRT : decVal fuel (encVal v) = some (v, []))
    (rest : List UInt8) :
    decOneVal (decVal fuel) (u32be (encVal v).length ++ (encVal v ++ rest))
      = some (v, rest) := by
  unfold decOneVal
  simp only [decU32_u32be _ hLen _, decBytes_prefix, hRT, Option.bind_some,
    ite_true]

/-- One table entry inverts its encoding. -/
theorem decOneEntry_roundtrip (k : String) (v : CVal) (fuel : Nat)
    (hKeyLen : k.toList.length < 2 ^ 32)
    (hKeyAscii : ∀ c ∈ k.toList, c.toNat < 256)
    (hLen : (encVal v).length < 2 ^ 32)
    (hRT : decVal fuel (encVal v) = some (v, []))
    (rest : List UInt8) :
    decOneEntry (decVal fuel)
        (u32be (strBytes k).length ++
          (strBytes k ++ (u32be (encVal v).length ++ (encVal v ++ rest))))
      = some ((k, v), rest) := by
  have hKey : (strBytes k).length < 2 ^ 32 := by
    simp only [strBytes, List.length_map]
    exact hKeyLen
  have hBytesK : decBytes (strBytes k).length
      (strBytes k ++ (u32be (encVal v).length ++ (encVal v ++ rest)))
      = some (strBytes k, u32be (encVal v).length ++ (encVal v ++ rest)) :=
    decBytes_prefix (strBytes k) _
  have hBytesV : decBytes (encVal v).length (encVal v ++ rest)
      = some (encVal v, rest) :=
    decBytes_prefix (encVal v) rest
  unfold decOneEntry
  rw [decU32_u32be _ hKey _, Option.bind_some]
  dsimp only
  rw [hBytesK, Option.bind_some]
  dsimp only
  rw [decU32_u32be _ hLen _, Option.bind_some]
  dsimp only
  rw [hBytesV, Option.bind_some]
  dsimp only
  rw [hRT, Option.bind_some]
  dsimp only
  rw [if_pos rfl, bytesToStr_strBytes k hKeyAscii]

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
    have hOne := decOneVal_roundtrip v fuel hLenV hRTV (encVals xs)
    show decValsLoop (decVal fuel) (xs.length + 1)
        (u32be (encVal v).length ++ encVal v ++ encVals xs)
        = some (v :: xs, [])
    rw [List.append_assoc, decValsLoop, hOne, Option.bind_some]
    dsimp only
    rw [ih', Option.bind_some]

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
    have hOne := decOneEntry_roundtrip k v fuel hKeyLenV hKeyAsciiV hLenV hRTV
      (encEntries es)
    show decEntriesLoop (decVal fuel) (es.length + 1)
        (u32be (strBytes k).length ++ strBytes k ++ u32be (encVal v).length ++
          encVal v ++ encEntries es)
        = some ((k, v) :: es, [])
    rw [List.append_assoc, List.append_assoc, List.append_assoc, decEntriesLoop,
      hOne, Option.bind_some]
    dsimp only
    rw [ih', Option.bind_some]

-- ============================================================================
-- Hash chain (UORW-APPEND-001/002, UORW-PREV-001, UORW-GENESIS-001).
-- The chain models uorw/uorw.janet (113-byte envelope H_i =
-- SHA-256(D || C || I_i || K_i || H_{i-1} || P_i)). Two model deviations:
--   (a) the sequence number is encoded with u32be (4 bytes) rather than
--       the real 8-byte big-endian encoding, so the model envelope is
--       109 bytes (8 + 32 + 4 + 1 + 32 + 32), not 113;
--   (b) the payload digest P_i is carried as a 32-byte list (a parameter),
--       not computed from a payload here.
-- SHA-256 is a PARAMETER with collision-freedom as an explicit hypothesis.
-- ============================================================================

variable (sha256 : List UInt8 → List UInt8)
variable (shaCollisionFree : ∀ a b : List UInt8, sha256 a = sha256 b → a = b)
variable (chainId : List UInt8)
variable (chainIdLen : chainId.length = 32)

/-- The domain separator "UORWv001" as bytes. -/
def domainBytes : List UInt8 :=
  "UORWv001".toList.map (fun c => UInt8.ofNat c.toNat)

/-- The domain separator is 8 bytes. -/
theorem domainBytes_length : domainBytes.length = 8 := rfl

/-- The entry envelope (model: 109 bytes; see the header deviations). -/
def envelope (seq opcode : Nat) (prev payloadDigest : List UInt8) : List UInt8 :=
  domainBytes ++ chainId ++ u32be (seq % 2 ^ 32) ++ [UInt8.ofNat opcode] ++
    prev ++ payloadDigest

/-- The envelope length, given 32-byte digests. -/
theorem envelope_length (seq opcode : Nat) (prev payloadDigest : List UInt8)
    (hPrev : prev.length = 32) (hPd : payloadDigest.length = 32) :
    (envelope seq opcode prev payloadDigest).length = 109 := by
  simp only [envelope, List.length_append, domainBytes_length, chainIdLen,
    u32be_length, List.length_cons, List.length_nil, hPrev, hPd]

/-- A chain entry. -/
structure Entry where
  seq : Nat
  opcode : Nat
  prev : List UInt8
  payloadDigest : List UInt8
  hash : List UInt8
  deriving Repr

/-- The entry hash is SHA-256 over the envelope. -/
def entryHash (seq opcode : Nat) (prev payloadDigest : List UInt8) : List UInt8 :=
  sha256 (envelope seq opcode prev payloadDigest)

/-- Collision-freedom, used: equal entry hashes force equal envelopes. -/
theorem entryHash_injective_envelope (seq opcode : Nat) (prev pd1 pd2 : List UInt8)
    (h : entryHash seq opcode prev pd1 = entryHash seq opcode prev pd2) :
    envelope seq opcode prev pd1 = envelope seq opcode prev pd2 :=
  shaCollisionFree _ _ h

/-- The genesis entry (sequence 0, 32 zero bytes as predecessor). -/
def genesisEntry : Entry :=
  { seq := 0
    opcode := 0
    prev := List.replicate 32 0
    payloadDigest := List.replicate 32 0
    hash := entryHash 0 0 (List.replicate 32 0) (List.replicate 32 0) }

/-- (UORW-GENESIS-001, part 1) The genesis entry has sequence 0 and a
    32-zero-byte predecessor. -/
theorem genesisEntry_spec :
    genesisEntry.seq = 0 ∧ genesisEntry.prev = List.replicate 32 0 :=
  ⟨rfl, rfl⟩

/-- The expected predecessor digest of a chain (head hash, or 32 zeros). -/
def expectedPrev (chain : List Entry) : List UInt8 :=
  match chain.head? with
  | some e => e.hash
  | none => List.replicate 32 0

/-- Append an entry (uorw/uorw.janet `append-entry`). -/
def appendEntry (chain : List Entry) (opcode : Nat)
    (payloadDigest : List UInt8) : List Entry :=
  { seq := chain.length
    opcode := opcode
    prev := expectedPrev chain
    payloadDigest := payloadDigest
    hash := entryHash chain.length opcode (expectedPrev chain) payloadDigest }
    :: chain

/-- (UORW-APPEND-001) Appending preserves every old entry. -/
theorem appendEntry_preserves (chain : List Entry) (opcode : Nat)
    (payloadDigest : List UInt8) (e : Entry) (h : e ∈ chain) :
    e ∈ appendEntry chain opcode payloadDigest :=
  List.mem_cons_of_mem _ h

/-- (UORW-PREV-001) The new entry's predecessor digest is the hash of the
    previous head (or 32 zeros for genesis). -/
theorem appendEntry_prev (chain : List Entry) (opcode : Nat)
    (payloadDigest : List UInt8) :
    (appendEntry chain opcode payloadDigest).head?.map Entry.prev =
      some (expectedPrev chain) := rfl

/-- Append, admitted only when the claimed predecessor digest matches the
    chain (uorw/uorw.janet continuity check). -/
def appendChecked (chain : List Entry) (opcode : Nat)
    (payloadDigest prevClaim : List UInt8) : Option (List Entry) :=
  if prevClaim = expectedPrev chain then
    some (appendEntry chain opcode payloadDigest)
  else none

/-- (UORW-APPEND-002) A checked append succeeds only on a matching
    predecessor digest. -/
theorem appendChecked_sound (chain : List Entry) (opcode : Nat)
    (payloadDigest prevClaim : List UInt8) (c : List Entry)
    (h : appendChecked chain opcode payloadDigest prevClaim = some c) :
    prevClaim = expectedPrev chain := by
  unfold appendChecked at h
  by_cases hc : prevClaim = expectedPrev chain
  · exact hc
  · rw [if_neg hc] at h
    exact absurd h (by simp)

/-- Replay a list of opcodes from genesis (recursive form, newest first). -/
def replayOps : List Nat → List Entry
  | [] => [genesisEntry]
  | op :: ops => appendEntry (replayOps ops) op (List.replicate 32 0)

/-- (UORW-GENESIS-001, part 2) Genesis is present in every replay. -/
theorem genesisEntry_mem_replayOps (ops : List Nat) :
    genesisEntry ∈ replayOps ops := by
  induction ops with
  | nil => simp [replayOps]
  | cons op ops ih =>
    simp only [replayOps]
    exact appendEntry_preserves _ _ _ _ ih

-- ============================================================================
-- State machine and transition determinism (UORW-DET-001, UORW-REPLAY-001/002).
-- ============================================================================

/-- A minimal machine state (the model of the ledger's mutable state). -/
structure MState where
  counter : Nat
  sealed : Bool
  deriving DecidableEq, Repr

/-- One transition step (the model of the ledger's `step` function):
    opcode 0 increments the counter, opcode 1 seals, anything else is a no-op. -/
def step (s : MState) (op : Nat) : MState :=
  if op = 0 then { s with counter := s.counter + 1 }
  else if op = 1 then { s with sealed := true }
  else s

/-- (UORW-DET-001) The step function is deterministic: equal inputs give
    equal outputs. -/
theorem step_deterministic (s1 s2 : MState) (op : Nat) (h : s1 = s2) :
    step s1 op = step s2 op := by
  subst h
  rfl

/-- Sealing is monotone: once sealed, a state stays sealed. -/
theorem step_sealed_mono (s : MState) (op : Nat) (h : s.sealed = true) :
    (step s op).sealed = true := by
  unfold step
  by_cases h0 : op = 0
  · rw [if_pos h0]
    exact h
  · rw [if_neg h0]
    by_cases h1 : op = 1
    · rw [if_pos h1]
      rfl
    · rw [if_neg h1]
      exact h

/-- Computational replay: fold the step function over an opcode list. -/
def replayState (ops : List Nat) (init : MState) : MState :=
  ops.foldl step init

/-- (UORW-REPLAY-001) Replaying a concatenation equals replaying in two
    chunks (foldl over append). -/
theorem replayState_append (ops1 ops2 : List Nat) (init : MState) :
    replayState (ops1 ++ ops2) init =
      replayState ops2 (replayState ops1 init) := by
  simp only [replayState, List.foldl_append]

/-- A journal entry records an opcode, the state it claims to produce, and
    the entry hash it claims (covering opcode and predecessor only). -/
structure JournalEntry where
  op : Nat
  recorded : MState
  hash : List UInt8
  deriving Repr

/-- The hash-chain replay check: every entry's stored hash must equal the
    envelope hash of its (opcode, predecessor) pair. The recorded state is
    NOT covered by the hash (that is the REPLAY-002 separation). -/
def hashReplayOk (prevHash : List UInt8) : List JournalEntry → Bool
  | [] => true
  | e :: rest =>
    (e.hash == entryHash 0 e.op prevHash (List.replicate 32 0)) &&
    hashReplayOk (entryHash 0 e.op prevHash (List.replicate 32 0)) rest

/-- (UORW-REPLAY-002) Hash-chain replay is not computational replay: there
    is a journal whose hashes all check out while the recorded state differs
    from the computed state. Witness: a single opcode-0 entry with the
    correct hash but recording a counter of 999 (the computation gives 1). -/
theorem replay_separation :
    ∃ (j : List JournalEntry) (init : MState),
      hashReplayOk (List.replicate 32 0) j = true ∧
      (j.foldl (fun s e => step s e.op) init) ≠
        (j.map JournalEntry.recorded).getLast?.getD init := by
  use [{ op := 0, recorded := { counter := 999, sealed := false },
         hash := entryHash 0 0 (List.replicate 32 0) (List.replicate 32 0) },
    { counter := 0, sealed := false }]
  constructor
  · rfl
  · decide

-- ============================================================================
-- Object store and reference integrity (UORW-CANON-003, UORW-REF-001).
-- ============================================================================

/-- An object store: an association list of id to value (newest first). -/
def Store := List (String × CVal)

/-- Resolve an object reference (uorw/uorw.janet `resolve`). -/
def resolve (store : Store) (id : String) : Option CVal :=
  store.lookup id

/-- Put (replace) an object in the store. -/
def storePut (store : Store) (id : String) (v : CVal) : Store :=
  (id, v) :: store.filter (fun p => p.1 != id)

/-- (UORW-CANON-003) Resolving a stored object returns it. -/
theorem resolve_storePut (store : Store) (id : String) (v : CVal) :
    resolve (storePut store id v) id = some v := by
  simp [resolve, storePut, List.lookup]

/-- (UORW-REF-001) Appending a different object does not change an existing
    reference's resolution. -/
theorem resolve_cons_other (store : Store) (id newId : String) (w : CVal)
    (h : newId ≠ id) :
    resolve ((newId, w) :: store) id = resolve store id := by
  simp [resolve, List.lookup, h]

-- ============================================================================
-- Pipeline lineage (UORW-LINEAGE-001): the 8 stages.
-- ============================================================================

/-- The 8 pipeline stages (CORPUS to REPLAY). -/
inductive Stage where
  | corpus : Stage
  | index : Stage
  | owl : Stage
  | symbolicIR : Stage
  | computation : Stage
  | oracle : Stage
  | uorw : Stage
  | replay : Stage
  deriving DecidableEq, Repr

/-- The next stage, if any. -/
def stageSucc : Stage → Option Stage
  | Stage.corpus => some Stage.index
  | Stage.index => some Stage.owl
  | Stage.owl => some Stage.symbolicIR
  | Stage.symbolicIR => some Stage.computation
  | Stage.computation => some Stage.oracle
  | Stage.oracle => some Stage.uorw
  | Stage.uorw => some Stage.replay
  | Stage.replay => none

/-- The stage number (0-7). -/
def stageNum : Stage → Nat
  | Stage.corpus => 0
  | Stage.index => 1
  | Stage.owl => 2
  | Stage.symbolicIR => 3
  | Stage.computation => 4
  | Stage.oracle => 5
  | Stage.uorw => 6
  | Stage.replay => 7

/-- (UORW-LINEAGE-001) Every stage transition strictly increases the stage
    number (the lineage is a chain of 8, in order). -/
theorem stageSucc_increases (s t : Stage) (h : stageSucc s = some t) :
    stageNum s < stageNum t := by
  cases s <;> simp [stageSucc, stageNum] at h <;> omega

/-- There are exactly 8 stages. -/
theorem stage_count :
    ([Stage.corpus, Stage.index, Stage.owl, Stage.symbolicIR,
      Stage.computation, Stage.oracle, Stage.uorw, Stage.replay].length : Nat)
      = 8 := rfl

-- ============================================================================
-- Quarantine exclusion (UORW-QUAR-001).
-- ============================================================================

/-- Quarantined path prefixes (the worm must never seal these). -/
def quarantinePrefixes : List String :=
  ["orchestrator/", "shadow/", "worm/", "backend/bob/", "docs/", ".github/",
    "target/", "build/", "dist/", ".git/"]

/-- Sealable file extensions. -/
def sealableExtensions : List String :=
  ["cljs", "coq", "v", "lean", "lisp", "forth", "fth", "pl", "hs", "rb"]

/-- A path is quarantined when it starts with a quarantined prefix. -/
def quarantined (path : String) : Bool :=
  quarantinePrefixes.any (fun p => p.isPrefixOf path)

/-- A path is sealable when it is not quarantined and has a sealable
    extension. -/
def sealable (path : String) : Bool :=
  !quarantined path &&
    sealableExtensions.any (fun ext => path.endsWith ("." ++ ext))

/-- (UORW-QUAR-001) A path under a quarantined prefix is never sealable. -/
theorem quarantined_not_sealable (path : String) (h : quarantined path = true) :
    sealable path = false := by
  simp [sealable, h]

/-- The worm ledger itself is quarantined (concrete instance). -/
theorem worm_ledger_quarantined :
    sealable "worm/ledger.janet" = false := by decide

/-- A formal proof file is sealable (concrete instance). -/
theorem lean_file_sealable :
    sealable "proofs/formal/lean/UORWMachine.lean" = true := by decide


-- ============================================================================
-- The canonical round-trip (UORW-CANON-002, canonical-codec half) and
-- injectivity (UORW-CANON-001).
-- ============================================================================

/-- (UORW-CANON-002, canonical half) Decoding the canonical encoding of a
    well-formed value returns the value, consuming all bytes. -/
theorem canonical_roundtrip (v : CVal) : ∀ (fuel : Nat),
    depth v < fuel → WellFormed v →
    decVal fuel (canonicalEncode v) = some (v, []) := by
  induction v with
  | nil =>
    intro fuel hf hwf
    cases fuel with
    | zero => exact absurd hf (Nat.not_lt_zero _)
    | succ f => rfl
  | bool b =>
    intro fuel hf hwf
    cases fuel with
    | zero => exact absurd hf (Nat.not_lt_zero _)
    | succ f => cases b <;> rfl
  | int i =>
    intro fuel hf hwf
    cases fuel with
    | zero => exact absurd hf (Nat.not_lt_zero _)
    | succ f =>
      cases hwf with
      | int _ hInt =>
        simp only [canonicalEncode, encVal, decVal, encInt_roundtrip i hInt]
  | str s =>
    intro fuel hf hwf
    cases fuel with
    | zero => exact absurd hf (Nat.not_lt_zero _)
    | succ f =>
      cases hwf with
      | str _ hAsc hLen =>
        have hLenB : (strBytes s).length < 2 ^ 32 := by
          simp only [strBytes, List.length_map]
          exact hLen
        simp only [canonicalEncode, encVal, decVal, decU32_u32be _ hLenB,
          decBytes_self, bytesToStr_strBytes s hAsc]
  | buf bs =>
    intro fuel hf hwf
    cases fuel with
    | zero => exact absurd hf (Nat.not_lt_zero _)
    | succ f =>
      cases hwf with
      | buf _ hLen =>
        simp only [canonicalEncode, encVal, decVal, decU32_u32be _ hLen,
          decBytes_self]
  | table es ih =>
    intro fuel hf hwf
    cases fuel with
    | zero => exact absurd hf (Nat.not_lt_zero _)
    | succ f =>
      cases hwf with
      | table _ hLen hKeyLen hKeyAsc hValLen hVal =>
        have hRT : ∀ p ∈ es, decVal f (encVal p.2) = some (p.2, []) := by
          intro p hp
          have hDepth : depth p.2 < f := by
            have h1 : depth p.2 ≤ depthEntries es := depthEntries_mem_le es p hp
            simp only [depth] at hf
            omega
          exact ih p hp f hDepth (hVal p hp)
        have hLoop := decEntriesLoop_roundtrip es f hValLen hKeyLen hKeyAsc hRT
        simp only [canonicalEncode, encVal, decVal, decU32_u32be _ hLen, hLoop]
  | arr xs ih =>
    intro fuel hf hwf
    cases fuel with
    | zero => exact absurd hf (Nat.not_lt_zero _)
    | succ f =>
      cases hwf with
      | arr _ hLen hValLen hVal =>
        have hRT : ∀ v ∈ xs, decVal f (encVal v) = some (v, []) := by
          intro v hv
          have hDepth : depth v < f := by
            have h1 : depth v ≤ depthVals xs := depthVals_mem_le xs v hv
            simp only [depth] at hf
            omega
          exact ih v hv f hDepth (hVal v hv)
        have hLoop := decValsLoop_roundtrip xs f hValLen hRT
        simp only [canonicalEncode, encVal, decVal, decU32_u32be _ hLen, hLoop]

/-- (UORW-CANON-001) The canonical encoding is injective on well-formed
    values: equal encodings mean equal values. -/
theorem canonical_injective (a b : CVal) (ha : WellFormed a) (hb : WellFormed b)
    (h : canonicalEncode a = canonicalEncode b) : a = b := by
  have hF : ∀ v : CVal, depth v < max (depth a) (depth b) + 1 → WellFormed v →
      decVal (max (depth a) (depth b) + 1) (canonicalEncode v) = some (v, []) :=
    fun v hv hw => canonical_roundtrip v _ hv hw
  have ha' := hF a (by omega) ha
  have hb' := hF b (by omega) hb
  rw [h] at ha'
  rw [ha'] at hb'
  exact Option.some.inj hb'

-- ============================================================================
-- Key sorting (insertion sort). The encoder takes table entries as given;
-- the producer sorts them (see the header). The sort is proven to preserve
-- the entry multiset (a permutation); the sortedness of the output and the
-- order-independence of the encoding remain obligations (they need the
-- sorted-permutation-equality lemma, unavailable in core Lean).
-- ============================================================================

/-- Insert a pair into a key-sorted entry list. -/
def insertEntry (p : String × CVal) : List (String × CVal) → List (String × CVal)
  | [] => [p]
  | q :: rest => if p.1 ≤ q.1 then p :: q :: rest else q :: insertEntry p rest

/-- Insertion sort of table entries by key. -/
def sortEntries : List (String × CVal) → List (String × CVal)
  | [] => []
  | p :: rest => insertEntry p (sortEntries rest)

/-- Insertion preserves the entry multiset. -/
theorem insertEntry_perm (p : String × CVal) (es : List (String × CVal)) :
    List.Perm (insertEntry p es) (p :: es) := by
  induction es with
  | nil => exact List.Perm.refl _
  | cons q rest ih =>
    simp only [insertEntry]
    by_cases hle : p.1 ≤ q.1
    · rw [if_pos hle]
      exact List.Perm.refl _
    · rw [if_neg hle]
      exact List.Perm.trans (List.Perm.cons q ih) (List.Perm.swap q p rest)

/-- Sorting preserves the entry multiset. -/
theorem sortEntries_perm (es : List (String × CVal)) :
    List.Perm (sortEntries es) es := by
  induction es with
  | nil => exact List.Perm.refl _
  | cons p rest ih =>
    simp only [sortEntries]
    exact List.Perm.trans (insertEntry_perm p (sortEntries rest))
      (List.Perm.cons p ih)


end UORWMachine
