(* SPDX-License-Identifier: AGPL-3.0-only *)
(* Copyright (C) 2026 AHMADALIPARR *)
MODULE CRTTests;
(* Negative and boundary tests for the Modula-2 CRT backend
   (kernels/arithmetic/modula2/).

   Every test asserts that the backend behaves correctly on
   invalid or boundary input: invalid inputs are rejected (FALSE),
   corrupted certificates never validate, overflow is detected
   (never silent), and boundary reconstructions are exact.
   A corrupted certificate cannot produce a false PASS: validation
   compares every computed field against the fixture, so any
   corrupted field fails the overall verdict.

   Exit code: 0 when every test behaves as expected; the program
   HALTs (non-zero exit) otherwise. The printed TESTS_PASSED /
   TESTS_FAILED counts are the actual counts (the exhaustive
   small-modulus test contributes one count per value per
   algorithm, 1155 x 2 = 2310 checks). *)

FROM InOut IMPORT Write, WriteString, WriteLn;
FROM ExactInteger IMPORT MaxCard, MaxSingleModulus, CheckedAdd,
  CheckedSub, CheckedMul;
FROM ModularArithmetic IMPORT ModulusArray, MaxModuli, Gcd, ExtGcd,
  ModInverse, AddMod, MulMod, Coprime, PairwiseCoprime,
  ModulusProduct;
FROM CRT IMPORT ResidueDecompose, PartialProducts, ModularInverses,
  ClassicalCRT, IncrementalCRT, ComponentAdd, DirectMod;
FROM CRTCertificate IMPORT NModuli, FixtureA, FixtureB, FixtureM,
  FixtureExpected, Certificate, CertificateReport, BuildCertificate,
  ValidateCertificate, FixtureModuli, FixtureResidues;
FROM CRTIdempotents IMPORT Idempotents, CheckIdempotence,
  CheckOrthogonality, CheckPartitionOfUnity, CheckComponentSelection,
  ReconstructViaIdempotents;
FROM CRToperators IMPORT ApplyOperator, CheckOperatorIdempotence,
  CheckOperatorOrthogonality, CheckOperatorIdentity,
  CheckOperatorSelection, CheckOperatorProperties;

CONST
  SmallM = 1155;  (* 3 * 5 * 7 * 11 *)

VAR
  passed, failed: CARDINAL;

PROCEDURE WriteLongCard (v: LONGCARD);
VAR
  buf: ARRAY [0..19] OF CHAR;
  n: CARDINAL;
  d: LONGCARD;
BEGIN
  IF v = 0 THEN Write('0'); RETURN END;
  n := 0;
  WHILE v > 0 DO
    d := v MOD 10;
    buf[n] := CHR(ORD('0') + VAL(CARDINAL, d));
    INC(n);
    v := v DIV 10
  END;
  WHILE n > 0 DO
    DEC(n);
    Write(buf[n])
  END
END WriteLongCard;

PROCEDURE Check (name: ARRAY OF CHAR; cond: BOOLEAN);
VAR
  i: CARDINAL;
BEGIN
  IF cond THEN
    INC(passed);
    WriteString("PASS ")
  ELSE
    INC(failed);
    WriteString("FAIL ")
  END;
  (* A string literal passed to an open ARRAY OF CHAR carries a
     terminating 0C; stop at it so no NUL byte is written. *)
  i := 0;
  WHILE (i <= HIGH(name)) AND (name[i] # 0C) DO
    Write(name[i]);
    INC(i)
  END;
  WriteLn
END Check;

PROCEDURE CheckSilent (cond: BOOLEAN);
BEGIN
  IF cond THEN INC(passed) ELSE INC(failed) END
END CheckSilent;

VAR
  moduli, residues, partials, inverses: ModulusArray;
  cert: Certificate;
  report: CertificateReport;
  ok: BOOLEAN;
  x, r, mTotal, mMinus1, expected, got: LONGCARD;
  g, xx, yy: LONGINT;
  i: CARDINAL;
  vals: ARRAY [0..4] OF LONGCARD;
  smallModuli, smallResidues: ModulusArray;
  e, eBad, eSmall, badModuli: ModulusArray;

BEGIN
  passed := 0; failed := 0;
  FixtureModuli(moduli);

  (* --- 1. Non-coprime moduli [6, 10, 15, 7] --- *)
  moduli[0] := 6; moduli[1] := 10; moduli[2] := 15; moduli[3] := 7;
  Check("noncoprime-pairwise", NOT PairwiseCoprime(4, moduli));
  Check("noncoprime-classical", NOT ClassicalCRT(4, residues, moduli, x));
  Check("noncoprime-incremental", NOT IncrementalCRT(4, residues, moduli, x));
  Check("noncoprime-gcd-6-10", Gcd(6, 10) = 2);
  FixtureModuli(moduli);

  (* --- 2. Zero modulus [977, 0, 991, 997] --- *)
  moduli[1] := 0;
  Check("zero-modulus-pairwise", NOT PairwiseCoprime(4, moduli));
  Check("zero-modulus-product", NOT ModulusProduct(4, moduli, mTotal));
  Check("zero-modulus-classical", NOT ClassicalCRT(4, residues, moduli, x));
  Check("zero-modulus-inverse", NOT ModInverse(5, 0, r));
  FixtureModuli(moduli);

  (* --- 3. Unit modulus (m = 1) --- *)
  moduli[1] := 1;
  Check("unit-modulus-pairwise", PairwiseCoprime(4, moduli));
  Check("unit-modulus-direct", DirectMod(123, 456, 1, r) AND (r = 0));
  ok := ResidueDecompose(0, 0, 4, moduli, residues);
  Check("unit-modulus-residue-zero", ok AND (residues[1] = 0));
  residues[0] := 0; residues[1] := 0; residues[2] := 0; residues[3] := 0;
  Check("unit-modulus-reconstruct-zero",
    ClassicalCRT(4, residues, moduli, x) AND (x = 0));
  FixtureModuli(moduli);

  (* --- 4. Negative inputs (signed ExtGcd) --- *)
  g := ExtGcd(-6, 10, xx, yy);
  Check("extgcd-neg-gcd", g = 2);
  Check("extgcd-neg-bezout", (-6) * xx + 10 * yy = 2);
  g := ExtGcd(6, -10, xx, yy);
  Check("extgcd-neg2-gcd", g = 2);
  Check("extgcd-neg2-bezout", 6 * xx + (-10) * yy = 2);

  (* --- 5. Invalid modular inverses --- *)
  Check("inverse-6-mod-10", NOT ModInverse(6, 10, r));
  Check("inverse-0-mod-977", NOT ModInverse(0, 977, r));
  Check("inverse-977-mod-977", NOT ModInverse(977, 977, r));
  Check("inverse-1-mod-977", ModInverse(1, 977, r) AND (r = 1));

  (* --- 6. Corrupted residues (fixture residue 274 -> 275) --- *)
  ok := BuildCertificate(VAL(LONGCARD, FixtureA), VAL(LONGCARD, FixtureB),
    NModuli, moduli, cert);
  Check("cert-build", ok);
  residues := cert.residues;
  residues[0] := 275;
  Check("corrupt-residue-classical",
    ClassicalCRT(4, residues, moduli, x) AND
    (x # VAL(LONGCARD, FixtureExpected)));
  Check("corrupt-residue-incremental",
    IncrementalCRT(4, residues, moduli, x) AND
    (x # VAL(LONGCARD, FixtureExpected)));
  cert.residues[0] := 275;
  Check("corrupt-cert-residues", NOT ValidateCertificate(cert, report));
  ok := BuildCertificate(VAL(LONGCARD, FixtureA), VAL(LONGCARD, FixtureB),
    NModuli, moduli, cert);
  cert.classical := 0;
  Check("corrupt-cert-classical", NOT ValidateCertificate(cert, report));
  cert.classical := VAL(LONGCARD, FixtureExpected);
  cert.product := 1;
  Check("corrupt-cert-product", NOT ValidateCertificate(cert, report));

  (* --- 7. Overflow boundaries --- *)
  Check("overflow-mul-max-2", NOT CheckedMul(MaxCard, 2, r));
  Check("overflow-mul-max-max", NOT CheckedMul(MaxCard, MaxCard, r));
  Check("overflow-add-max-1", NOT CheckedAdd(MaxCard, 1, r));
  Check("overflow-sub-neg", NOT CheckedSub(5, 10, r));
  Check("checked-sub-ok", CheckedSub(10, 5, r) AND (r = 5));
  Check("overflow-mul-2^32-squared",
    NOT CheckedMul(VAL(LONGCARD, 4294967296), VAL(LONGCARD, 4294967296), r));
  Check("checked-mul-maxsingle-squared",
    CheckedMul(MaxSingleModulus, MaxSingleModulus, r));
  (* MulMod with operands whose product overflows 64 bits: it must
     not overflow, and must equal the small-number computation. *)
  expected := ((MaxCard MOD 977) * (MaxCard MOD 977)) MOD 977;
  Check("mulmod-huge-operands",
    MulMod(MaxCard, MaxCard, 977) = expected);
  (* Modulus product overflow: (2^32-1)^2 * 4 exceeds 2^64. *)
  moduli[0] := MaxSingleModulus; moduli[1] := MaxSingleModulus;
  moduli[2] := 2; moduli[3] := 2;
  Check("overflow-modulus-product", NOT ModulusProduct(4, moduli, mTotal));
  FixtureModuli(moduli);

  (* --- 8. Zero reconstruction (a = 0, b = 0) --- *)
  ok := ResidueDecompose(0, 0, 4, moduli, residues);
  Check("zero-reconstruct-classical",
    ok AND ClassicalCRT(4, residues, moduli, x) AND (x = 0));
  ok := ResidueDecompose(0, 0, 4, moduli, residues);
  Check("zero-reconstruct-incremental",
    ok AND IncrementalCRT(4, residues, moduli, x) AND (x = 0));
  Check("zero-direct-mod",
    DirectMod(0, 0, VAL(LONGCARD, FixtureM), r) AND (r = 0));

  (* --- 9. Reconstruction of M - 1 (max canonical representative) --- *)
  mMinus1 := VAL(LONGCARD, FixtureM) - 1;
  ok := ResidueDecompose(mMinus1, 0, 4, moduli, residues);
  Check("mminus1-classical",
    ok AND ClassicalCRT(4, residues, moduli, x) AND (x = mMinus1));
  Check("mminus1-incremental",
    IncrementalCRT(4, residues, moduli, x) AND (x = mMinus1));
  Check("mminus1-direct",
    DirectMod(mMinus1, 0, VAL(LONGCARD, FixtureM), r) AND (r = mMinus1));

  (* --- 10. Residue round-trip (x -> residues -> reconstruction = x) --- *)
  vals[0] := 0; vals[1] := 1; vals[2] := 12345;
  vals[3] := VAL(LONGCARD, FixtureExpected); vals[4] := mMinus1;
  FOR i := 0 TO 4 DO
    ok := ResidueDecompose(vals[i], 0, 4, moduli, residues);
    CheckSilent(ok AND ClassicalCRT(4, residues, moduli, x) AND (x = vals[i]));
    CheckSilent(IncrementalCRT(4, residues, moduli, x) AND (x = vals[i]))
  END;
  WriteString("ROUNDTRIP: 5 values x 2 algorithms"); WriteLn;

  (* --- 11. Modulus permutation invariance --- *)
  moduli[0] := 997; moduli[1] := 991; moduli[2] := 983; moduli[3] := 977;
  residues[0] := 472; residues[1] := 919; residues[2] := 652; residues[3] := 274;
  Check("permutation-classical",
    ClassicalCRT(4, residues, moduli, x) AND
    (x = VAL(LONGCARD, FixtureExpected)));
  Check("permutation-incremental",
    IncrementalCRT(4, residues, moduli, x) AND
    (x = VAL(LONGCARD, FixtureExpected)));
  FixtureModuli(moduli);

  (* --- 12. Exhaustive reconstruction, small coprime moduli [3,5,7,11] --- *)
  smallModuli[0] := 3; smallModuli[1] := 5;
  smallModuli[2] := 7; smallModuli[3] := 11;
  Check("exhaustive-pairwise", PairwiseCoprime(4, smallModuli));
  Check("exhaustive-product",
    ModulusProduct(4, smallModuli, mTotal) AND (mTotal = SmallM));
  FOR got := 0 TO SmallM - 1 DO
    ok := ResidueDecompose(got, 0, 4, smallModuli, smallResidues);
    CheckSilent(ok AND ClassicalCRT(4, smallResidues, smallModuli, x) AND (x = got));
    CheckSilent(IncrementalCRT(4, smallResidues, smallModuli, x) AND (x = got))
  END;
  WriteString("EXHAUSTIVE: 1155 values x 2 algorithms"); WriteLn;

  (* --- 13. CRT idempotents (Phase II) --- *)
  FixtureModuli(moduli);
  FixtureResidues(residues);
  Check("idempotent-compute",
    Idempotents(e, moduli, NModuli, VAL(LONGCARD, FixtureM)));
  Check("idempotent-values",
    (e[0] = 342844380973) AND (e[1] = 778033717474) AND
    (e[2] = 362896224433) AND (e[3] = 414010154235));
  Check("idempotent-idempotence",
    CheckIdempotence(e, NModuli, VAL(LONGCARD, FixtureM)));
  Check("idempotent-orthogonality",
    CheckOrthogonality(e, NModuli, VAL(LONGCARD, FixtureM)));
  Check("idempotent-partition",
    CheckPartitionOfUnity(e, NModuli, VAL(LONGCARD, FixtureM)));
  Check("idempotent-selection",
    CheckComponentSelection(e, moduli, NModuli));
  Check("idempotent-reconstruct",
    ReconstructViaIdempotents(residues, e, NModuli,
      VAL(LONGCARD, FixtureM), x) AND
    (x = VAL(LONGCARD, FixtureExpected)));
  (* Corrupted idempotent (e_0 + 1) must fail every property. *)
  eBad[0] := e[0] + 1; eBad[1] := e[1]; eBad[2] := e[2]; eBad[3] := e[3];
  Check("idempotent-corrupt-idempotence",
    NOT CheckIdempotence(eBad, NModuli, VAL(LONGCARD, FixtureM)));
  Check("idempotent-corrupt-orthogonality",
    NOT CheckOrthogonality(eBad, NModuli, VAL(LONGCARD, FixtureM)));
  Check("idempotent-corrupt-partition",
    NOT CheckPartitionOfUnity(eBad, NModuli, VAL(LONGCARD, FixtureM)));
  Check("idempotent-corrupt-selection",
    NOT CheckComponentSelection(eBad, moduli, NModuli));
  Check("idempotent-corrupt-reconstruct",
    NOT (ReconstructViaIdempotents(residues, eBad, NModuli,
      VAL(LONGCARD, FixtureM), x) AND
    (x = VAL(LONGCARD, FixtureExpected))));
  (* Invalid inputs rejected by Idempotents. *)
  badModuli[0] := 6; badModuli[1] := 10; badModuli[2] := 15; badModuli[3] := 7;
  Check("idempotent-noncoprime-rejected",
    NOT Idempotents(e, badModuli, 4, VAL(LONGCARD, FixtureM)));
  badModuli[0] := 0; badModuli[1] := 983; badModuli[2] := 991; badModuli[3] := 997;
  Check("idempotent-zero-modulus-rejected",
    NOT Idempotents(e, badModuli, 4, VAL(LONGCARD, FixtureM)));
  FixtureModuli(moduli);
  Check("idempotent-wrong-product-rejected",
    NOT Idempotents(e, moduli, NModuli, VAL(LONGCARD, FixtureM) + 1));
  (* Exhaustive idempotent reconstruction, small moduli [3,5,7,11]. *)
  smallModuli[0] := 3; smallModuli[1] := 5;
  smallModuli[2] := 7; smallModuli[3] := 11;
  Check("idempotent-small-compute",
    Idempotents(eSmall, smallModuli, 4, SmallM));
  CheckSilent(CheckIdempotence(eSmall, 4, SmallM));
  CheckSilent(CheckOrthogonality(eSmall, 4, SmallM));
  CheckSilent(CheckPartitionOfUnity(eSmall, 4, SmallM));
  CheckSilent(CheckComponentSelection(eSmall, smallModuli, 4));
  FOR got := 0 TO SmallM - 1 DO
    ok := ResidueDecompose(got, 0, 4, smallModuli, smallResidues);
    CheckSilent(ok AND ReconstructViaIdempotents(smallResidues, eSmall,
      4, SmallM, x) AND (x = got))
  END;
  WriteString("IDEMPOTENT-EXHAUSTIVE: 1155 values"); WriteLn;

  (* --- 14. Residue-ring operators P_i(x) = e_i * x mod M (Phase II) --- *)
  FixtureModuli(moduli);
  Check("operator-compute",
    Idempotents(e, moduli, NModuli, VAL(LONGCARD, FixtureM)));
  (* Operator properties on the ZM-02 reconstruction and boundaries. *)
  vals[0] := VAL(LONGCARD, FixtureExpected);
  vals[1] := 0;
  vals[2] := 1;
  vals[3] := VAL(LONGCARD, FixtureM) - 1;
  vals[4] := 12345;
  FOR i := 0 TO 4 DO
    CheckSilent(CheckOperatorProperties(e, moduli, NModuli,
      VAL(LONGCARD, FixtureM), vals[i]))
  END;
  WriteString("OPERATOR: 5 values x 4 properties"); WriteLn;
  (* Corrupted idempotent breaks the operator properties. *)
  eBad[0] := e[0] + 1; eBad[1] := e[1]; eBad[2] := e[2]; eBad[3] := e[3];
  Check("operator-corrupt-idempotence",
    NOT CheckOperatorIdempotence(eBad, NModuli,
      VAL(LONGCARD, FixtureM), VAL(LONGCARD, FixtureExpected)));
  Check("operator-corrupt-orthogonality",
    NOT CheckOperatorOrthogonality(eBad, NModuli,
      VAL(LONGCARD, FixtureM), VAL(LONGCARD, FixtureExpected)));
  Check("operator-corrupt-identity",
    NOT CheckOperatorIdentity(eBad, NModuli,
      VAL(LONGCARD, FixtureM), VAL(LONGCARD, FixtureExpected)));
  Check("operator-corrupt-selection",
    NOT CheckOperatorSelection(eBad, moduli, NModuli,
      VAL(LONGCARD, FixtureM), VAL(LONGCARD, FixtureExpected)));
  (* Exhaustive operator properties, small moduli [3,5,7,11]. *)
  smallModuli[0] := 3; smallModuli[1] := 5;
  smallModuli[2] := 7; smallModuli[3] := 11;
  Check("operator-small-compute",
    Idempotents(eSmall, smallModuli, 4, SmallM));
  FOR got := 0 TO SmallM - 1 DO
    CheckSilent(CheckOperatorProperties(eSmall, smallModuli, 4,
      SmallM, got))
  END;
  WriteString("OPERATOR-EXHAUSTIVE: 1155 values"); WriteLn;

  (* --- verdict --- *)
  WriteString("TESTS_PASSED: "); WriteLongCard(passed); WriteLn;
  WriteString("TESTS_FAILED: "); WriteLongCard(failed); WriteLn;
  IF failed = 0 THEN
    WriteString("FINAL_VERDICT: ADMIT"); WriteLn
  ELSE
    WriteString("FINAL_VERDICT: REJECT"); WriteLn;
    HALT
  END
END CRTTests.
