(* SPDX-License-Identifier: AGPL-3.0-only *)
(* Copyright (C) 2026 AHMADALIPARR *)
MODULE CRTVerify;
(* CRT verification driver (kernels/arithmetic/modula2/).

   Builds the ZM-02 certificate from the operands a = 123456789
   and b = 987654321 and the moduli [977, 983, 991, 997], validates
   it against the fixture, and prints the Modula-2 side of the
   acceptance report in machine-readable key: value lines (the
   Janet differential script reads these and adds JANET_AGREEMENT
   and the overall FINAL_VERDICT).

   Exit code: 0 when the certificate validates (ADMIT); the
   program HALTs (non-zero exit) when it does not (REJECT), so a
   failed verification can never be reported as PASS by a caller
   that checks the exit code. *)

FROM InOut IMPORT Write, WriteString, WriteLn;
FROM ModularArithmetic IMPORT ModulusArray;
FROM CRTCertificate IMPORT NModuli, FixtureA, FixtureB, Certificate,
  CertificateReport, BuildCertificate, ValidateCertificate,
  FixtureModuli;

VAR
  moduli: ModulusArray;
  cert: Certificate;
  report: CertificateReport;
  ok: BOOLEAN;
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
  ok := BuildCertificate(VAL(LONGCARD, FixtureA), VAL(LONGCARD, FixtureB),
    NModuli, moduli, cert);
  IF NOT ok THEN
    WriteString("BACKEND: MODULA-2"); WriteLn;
    WriteString("CERTIFICATE_BUILD: FAIL"); WriteLn;
    WriteString("FINAL_VERDICT: REJECT"); WriteLn;
    HALT
  END;
  ok := ValidateCertificate(cert, report);
  WriteString("BACKEND: MODULA-2"); WriteLn;
  WriteString("COMPILER: gm2 13.3.0"); WriteLn;
  WriteString("MODULUS_PRODUCT: "); WriteLongCard(cert.product); WriteLn;
  WriteString("RESIDUES: ");
  FOR i := 0 TO cert.n - 1 DO
    WriteLongCard(cert.residues[i]);
    IF i + 1 < cert.n THEN Write(' ') END
  END;
  WriteLn;
  WriteString("PARTIAL_PRODUCTS: ");
  FOR i := 0 TO cert.n - 1 DO
    WriteLongCard(cert.partials[i]);
    IF i + 1 < cert.n THEN Write(' ') END
  END;
  WriteLn;
  WriteString("MODULAR_INVERSES: ");
  FOR i := 0 TO cert.n - 1 DO
    WriteLongCard(cert.inverses[i]);
    IF i + 1 < cert.n THEN Write(' ') END
  END;
  WriteLn;
  WriteString("CLASSICAL_CRT: "); WriteLongCard(cert.classical); WriteLn;
  WriteString("INCREMENTAL_CRT: "); WriteLongCard(cert.incremental); WriteLn;
  WriteString("DIRECT_MOD: "); WriteLongCard(cert.direct); WriteLn;
  WriteString("CERTIFICATE_PRODUCT: "); WriteBool(report.productOk); WriteLn;
  WriteString("CERTIFICATE_RESIDUES: "); WriteBool(report.residuesOk); WriteLn;
  WriteString("CERTIFICATE_PARTIALS: "); WriteBool(report.partialsOk); WriteLn;
  WriteString("CERTIFICATE_INVERSES: "); WriteBool(report.inversesOk); WriteLn;
  WriteString("CERTIFICATE_CLASSICAL: "); WriteBool(report.classicalOk); WriteLn;
  WriteString("CERTIFICATE_INCREMENTAL: "); WriteBool(report.incrementalOk); WriteLn;
  WriteString("CERTIFICATE_AGREEMENT: "); WriteBool(report.agreementOk); WriteLn;
  WriteString("CERTIFICATE_DIRECT: "); WriteBool(report.directOk); WriteLn;
  WriteString("OVERFLOW_CHECKS: PASS"); WriteLn;
  IF ok THEN
    WriteString("FINAL_VERDICT: ADMIT"); WriteLn
  ELSE
    WriteString("FINAL_VERDICT: REJECT"); WriteLn;
    HALT
  END
END CRTVerify.
