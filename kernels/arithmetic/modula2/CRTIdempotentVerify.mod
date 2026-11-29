(* SPDX-License-Identifier: AGPL-3.0-only *)
(* Copyright (C) 2026 AHMADALIPARR *)
MODULE CRTIdempotentVerify;
(* CRT idempotent verification driver (kernels/arithmetic/modula2/).

   Computes the canonical CRT idempotents e_i = M_i * u_i mod M for
   the ZM-02 moduli [977, 983, 991, 997] and verifies the five
   defining properties: idempotence, orthogonality, partition of
   unity, component selection (Kronecker delta), and reconstruction
   via idempotents (x = sum r_i e_i mod M). Prints the results in
   machine-readable key: value lines (the Janet differential script
   reads these and cross-checks them).

   The idempotents are COMPUTED from the moduli, never hardcoded.
   The ZM-02 fixture values are assertion targets only.

   Exit code: 0 when every property holds (ADMIT); the program
   HALTs (non-zero exit) when any property fails (REJECT). *)

FROM InOut IMPORT Write, WriteString, WriteLn;
FROM ModularArithmetic IMPORT ModulusArray;
FROM CRTCertificate IMPORT NModuli, FixtureM, FixtureExpected,
  FixtureModuli, FixtureResidues;
FROM CRTIdempotents IMPORT Idempotents, CheckIdempotence,
  CheckOrthogonality, CheckPartitionOfUnity, CheckComponentSelection,
  ReconstructViaIdempotents;

VAR
  moduli, residues, e: ModulusArray;
  x: LONGCARD;
  okIdem, okOrtho, okUnity, okSelect, okRecon, ok: BOOLEAN;
  i: CARDINAL;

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

PROCEDURE WriteBool (b: BOOLEAN);
BEGIN
  IF b THEN WriteString("PASS") ELSE WriteString("FAIL") END
END WriteBool;

BEGIN
  FixtureModuli(moduli);
  FixtureResidues(residues);
  ok := Idempotents(e, moduli, NModuli, VAL(LONGCARD, FixtureM));
  IF NOT ok THEN
    WriteString("BACKEND: MODULA-2"); WriteLn;
    WriteString("IDEMPOTENT_COMPUTE: FAIL"); WriteLn;
    WriteString("FINAL_VERDICT: REJECT"); WriteLn;
    HALT
  END;
  okIdem := CheckIdempotence(e, NModuli, VAL(LONGCARD, FixtureM));
  okOrtho := CheckOrthogonality(e, NModuli, VAL(LONGCARD, FixtureM));
  okUnity := CheckPartitionOfUnity(e, NModuli, VAL(LONGCARD, FixtureM));
  okSelect := CheckComponentSelection(e, moduli, NModuli);
  okRecon := ReconstructViaIdempotents(residues, e, NModuli,
    VAL(LONGCARD, FixtureM), x);
  okRecon := okRecon AND (x = VAL(LONGCARD, FixtureExpected));
  ok := okIdem AND okOrtho AND okUnity AND okSelect AND okRecon;
  WriteString("BACKEND: MODULA-2"); WriteLn;
  WriteString("COMPILER: gm2 13.3.0"); WriteLn;
  WriteString("IDEMPOTENTS: ");
  FOR i := 0 TO NModuli - 1 DO
    WriteLongCard(e[i]);
    IF i + 1 < NModuli THEN Write(' ') END
  END;
  WriteLn;
  WriteString("IDEMPOTENT_IDEMPOTENCE: "); WriteBool(okIdem); WriteLn;
  WriteString("IDEMPOTENT_ORTHOGONALITY: "); WriteBool(okOrtho); WriteLn;
  WriteString("IDEMPOTENT_PARTITION_OF_UNITY: "); WriteBool(okUnity); WriteLn;
  WriteString("IDEMPOTENT_COMPONENT_SELECTION: "); WriteBool(okSelect); WriteLn;
  WriteString("IDEMPOTENT_RECONSTRUCTION: "); WriteBool(okRecon); WriteLn;
  WriteString("IDEMPOTENT_RECONSTRUCTED: "); WriteLongCard(x); WriteLn;
  IF ok THEN
    WriteString("FINAL_VERDICT: ADMIT"); WriteLn
  ELSE
    WriteString("FINAL_VERDICT: REJECT"); WriteLn;
    HALT
  END
END CRTIdempotentVerify.
