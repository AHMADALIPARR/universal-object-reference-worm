(* SPDX-License-Identifier: AGPL-3.0-only *)
(* Copyright (C) 2026 AHMADALIPARR *)
IMPLEMENTATION MODULE CRT;

IMPORT ModArith;
FROM ExactInteger IMPORT CheckedAdd, InModulusRange;
FROM ModularArithmetic IMPORT MaxModuli, PairwiseCoprime, ModulusProduct,
  ModInverse, AddMod, MulMod;

PROCEDURE ResidueDecompose (a, b: LONGCARD; n: CARDINAL; VAR moduli: ModulusArray; VAR residues: ModulusArray) : BOOLEAN;
VAR
  s: LONGCARD;
  i: CARDINAL;
BEGIN
  IF (n < 1) OR (n > MaxModuli) THEN RETURN FALSE END;
  IF NOT CheckedAdd(a, b, s) THEN RETURN FALSE END;
  FOR i := 0 TO n - 1 DO
    IF NOT InModulusRange(moduli[i]) THEN RETURN FALSE END;
    residues[i] := s MOD moduli[i]
  END;
  RETURN TRUE
END ResidueDecompose;

PROCEDURE PartialProducts (n: CARDINAL; VAR moduli: ModulusArray; product: LONGCARD; VAR partials: ModulusArray) : BOOLEAN;
VAR
  i: CARDINAL;
BEGIN
  IF (n < 1) OR (n > MaxModuli) THEN RETURN FALSE END;
  IF product = 0 THEN RETURN FALSE END;
  FOR i := 0 TO n - 1 DO
    IF NOT InModulusRange(moduli[i]) THEN RETURN FALSE END;
    IF product MOD moduli[i] # 0 THEN RETURN FALSE END;
    partials[i] := product DIV moduli[i]
  END;
  RETURN TRUE
END PartialProducts;

PROCEDURE ModularInverses (n: CARDINAL; VAR moduli: ModulusArray; VAR partials: ModulusArray; VAR inverses: ModulusArray) : BOOLEAN;
VAR
  i: CARDINAL;
  inv: LONGCARD;
BEGIN
  IF (n < 1) OR (n > MaxModuli) THEN RETURN FALSE END;
  FOR i := 0 TO n - 1 DO
    IF NOT InModulusRange(moduli[i]) THEN RETURN FALSE END;
    IF NOT ModInverse(partials[i] MOD moduli[i], moduli[i], inv) THEN
      RETURN FALSE
    END;
    inverses[i] := inv
  END;
  RETURN TRUE
END ModularInverses;

PROCEDURE ClassicalCRT (n: CARDINAL; VAR residues: ModulusArray; VAR moduli: ModulusArray; VAR x: LONGCARD) : BOOLEAN;
VAR
  mTotal: LONGCARD;
  partials, inverses: ModulusArray;
  acc, t1, t2: LONGCARD;
  i: CARDINAL;
BEGIN
  IF (n < 1) OR (n > MaxModuli) THEN RETURN FALSE END;
  IF NOT PairwiseCoprime(n, moduli) THEN RETURN FALSE END;
  IF NOT ModulusProduct(n, moduli, mTotal) THEN RETURN FALSE END;
  IF NOT PartialProducts(n, moduli, mTotal, partials) THEN RETURN FALSE END;
  IF NOT ModularInverses(n, moduli, partials, inverses) THEN RETURN FALSE END;
  acc := 0;
  FOR i := 0 TO n - 1 DO
    t1 := MulMod(residues[i], partials[i], mTotal);
    t2 := MulMod(t1, inverses[i], mTotal);
    acc := AddMod(acc, t2, mTotal)
  END;
  x := acc;
  RETURN TRUE
END ClassicalCRT;

PROCEDURE IncrementalCRT (n: CARDINAL; VAR residues: ModulusArray; VAR moduli: ModulusArray; VAR x: LONGCARD) : BOOLEAN;
VAR
  curX, curM, newX, newM: LONGCARD;
  i: CARDINAL;
BEGIN
  IF (n < 1) OR (n > MaxModuli) THEN RETURN FALSE END;
  IF NOT PairwiseCoprime(n, moduli) THEN RETURN FALSE END;
  curX := residues[0] MOD moduli[0];
  curM := moduli[0];
  FOR i := 1 TO n - 1 DO
    IF NOT ModArith.Crt(curX, curM, residues[i], moduli[i], newX, newM) THEN
      RETURN FALSE
    END;
    curX := newX;
    curM := newM
  END;
  x := curX;
  RETURN TRUE
END IncrementalCRT;

PROCEDURE ComponentAdd (a, b: LONGCARD; n: CARDINAL; VAR moduli: ModulusArray; VAR residues: ModulusArray) : BOOLEAN;
BEGIN
  RETURN ResidueDecompose(a, b, n, moduli, residues)
END ComponentAdd;

PROCEDURE DirectMod (a, b, m: LONGCARD; VAR r: LONGCARD) : BOOLEAN;
VAR
  s: LONGCARD;
BEGIN
  IF m = 0 THEN RETURN FALSE END;
  IF NOT CheckedAdd(a, b, s) THEN RETURN FALSE END;
  r := s MOD m;
  RETURN TRUE
END DirectMod;

END CRT.
