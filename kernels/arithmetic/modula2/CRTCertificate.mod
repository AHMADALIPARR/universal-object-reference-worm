(* SPDX-License-Identifier: AGPL-3.0-only *)
(* Copyright (C) 2026 AHMADALIPARR *)
IMPLEMENTATION MODULE CRTCertificate;

FROM ModularArithmetic IMPORT MaxModuli, ModulusProduct;
FROM CRT IMPORT ResidueDecompose, PartialProducts, ModularInverses,
  ClassicalCRT, IncrementalCRT, DirectMod;

PROCEDURE BuildCertificate (a, b: LONGCARD; n: CARDINAL; VAR moduli: ModulusArray; VAR cert: Certificate) : BOOLEAN;
VAR
  i: CARDINAL;
BEGIN
  IF (n < 1) OR (n > MaxModuli) THEN RETURN FALSE END;
  cert.a := a;
  cert.b := b;
  cert.n := n;
  FOR i := 0 TO n - 1 DO cert.moduli[i] := moduli[i] END;
  IF NOT ModulusProduct(n, moduli, cert.product) THEN RETURN FALSE END;
  IF NOT ResidueDecompose(a, b, n, moduli, cert.residues) THEN RETURN FALSE END;
  IF NOT PartialProducts(n, moduli, cert.product, cert.partials) THEN RETURN FALSE END;
  IF NOT ModularInverses(n, moduli, cert.partials, cert.inverses) THEN RETURN FALSE END;
  IF NOT ClassicalCRT(n, cert.residues, moduli, cert.classical) THEN RETURN FALSE END;
  IF NOT IncrementalCRT(n, cert.residues, moduli, cert.incremental) THEN RETURN FALSE END;
  IF NOT DirectMod(a, b, cert.product, cert.direct) THEN RETURN FALSE END;
  RETURN TRUE
END BuildCertificate;

PROCEDURE ValidateCertificate (VAR cert: Certificate; VAR report: CertificateReport) : BOOLEAN;
VAR
  fxResidues, fxPartials, fxInverses: ModulusArray;
  i: CARDINAL;
BEGIN
  FixtureResidues(fxResidues);
  FixturePartials(fxPartials);
  FixtureInverses(fxInverses);
  report.productOk := cert.product = VAL(LONGCARD, FixtureM);
  report.residuesOk := TRUE;
  report.partialsOk := TRUE;
  report.inversesOk := TRUE;
  FOR i := 0 TO cert.n - 1 DO
    IF cert.residues[i] # fxResidues[i] THEN report.residuesOk := FALSE END;
    IF cert.partials[i] # fxPartials[i] THEN report.partialsOk := FALSE END;
    IF cert.inverses[i] # fxInverses[i] THEN report.inversesOk := FALSE END
  END;
  report.classicalOk := cert.classical = VAL(LONGCARD, FixtureExpected);
  report.incrementalOk := cert.incremental = VAL(LONGCARD, FixtureExpected);
  report.agreementOk := cert.classical = cert.incremental;
  report.directOk := cert.direct = VAL(LONGCARD, FixtureExpected);
  report.overallOk := report.productOk AND report.residuesOk AND
    report.partialsOk AND report.inversesOk AND report.classicalOk AND
    report.incrementalOk AND report.agreementOk AND report.directOk;
  RETURN report.overallOk
END ValidateCertificate;

PROCEDURE FixtureModuli (VAR moduli: ModulusArray);
BEGIN
  moduli[0] := 977; moduli[1] := 983; moduli[2] := 991; moduli[3] := 997
END FixtureModuli;

PROCEDURE FixtureResidues (VAR residues: ModulusArray);
BEGIN
  residues[0] := 274; residues[1] := 652; residues[2] := 919; residues[3] := 472
END FixtureResidues;

PROCEDURE FixturePartials (VAR partials: ModulusArray);
BEGIN
  partials[0] := 971230541; partials[1] := 965302379;
  partials[2] := 957509827; partials[3] := 951747481
END FixturePartials;

PROCEDURE FixtureInverses (VAR inverses: ModulusArray);
BEGIN
  inverses[0] := 353; inverses[1] := 806; inverses[2] := 379; inverses[3] := 435
END FixtureInverses;

END CRTCertificate.
