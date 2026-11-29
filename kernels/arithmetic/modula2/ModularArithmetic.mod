(* SPDX-License-Identifier: AGPL-3.0-only *)
(* Copyright (C) 2026 AHMADALIPARR *)
IMPLEMENTATION MODULE ModularArithmetic;

IMPORT NumberTheory, ModArith;
FROM ExactInteger IMPORT CheckedMul, InModulusRange;

PROCEDURE Gcd (a, b: LONGCARD) : LONGCARD;
BEGIN
  RETURN NumberTheory.Gcd(a, b)
END Gcd;

PROCEDURE ExtGcd (a, b: LONGINT; VAR x, y: LONGINT) : LONGINT;
BEGIN
  RETURN ModArith.ExtGcd(a, b, x, y)
END ExtGcd;

PROCEDURE ModInverse (a, m: LONGCARD; VAR r: LONGCARD) : BOOLEAN;
BEGIN
  RETURN ModArith.Inverse(a, m, r)
END ModInverse;

PROCEDURE AddMod (a, b, m: LONGCARD) : LONGCARD;
BEGIN
  RETURN NumberTheory.AddMod(a, b, m)
END AddMod;

PROCEDURE MulMod (a, b, m: LONGCARD) : LONGCARD;
BEGIN
  RETURN NumberTheory.MulMod(a, b, m)
END MulMod;

PROCEDURE Coprime (a, b: LONGCARD) : BOOLEAN;
BEGIN
  RETURN NumberTheory.Coprime(a, b)
END Coprime;

PROCEDURE PairwiseCoprime (n: CARDINAL; VAR moduli: ModulusArray) : BOOLEAN;
VAR
  i, j: CARDINAL;
BEGIN
  IF n < 1 THEN RETURN FALSE END;
  IF n > MaxModuli THEN RETURN FALSE END;
  FOR i := 0 TO n - 1 DO
    IF NOT InModulusRange(moduli[i]) THEN RETURN FALSE END
  END;
  FOR i := 0 TO n - 1 DO
    FOR j := i + 1 TO n - 1 DO
      IF NOT Coprime(moduli[i], moduli[j]) THEN RETURN FALSE END
    END
  END;
  RETURN TRUE
END PairwiseCoprime;

PROCEDURE ModulusProduct (n: CARDINAL; VAR moduli: ModulusArray; VAR product: LONGCARD) : BOOLEAN;
VAR
  i: CARDINAL;
  p: LONGCARD;
BEGIN
  IF n < 1 THEN RETURN FALSE END;
  IF n > MaxModuli THEN RETURN FALSE END;
  p := 1;
  FOR i := 0 TO n - 1 DO
    IF NOT InModulusRange(moduli[i]) THEN RETURN FALSE END;
    IF NOT CheckedMul(p, moduli[i], p) THEN RETURN FALSE END
  END;
  product := p;
  RETURN TRUE
END ModulusProduct;

END ModularArithmetic.
