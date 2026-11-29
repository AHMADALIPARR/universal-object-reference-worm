(* SPDX-License-Identifier: AGPL-3.0-only *)
(* Copyright (C) 2026 AHMADALIPARR *)
IMPLEMENTATION MODULE ExactInteger;

FROM NatArith IMPORT Add, Mul;

PROCEDURE CheckedAdd (a, b: LONGCARD; VAR r: LONGCARD) : BOOLEAN;
BEGIN
  RETURN Add(a, b, r)
END CheckedAdd;

PROCEDURE CheckedSub (a, b: LONGCARD; VAR r: LONGCARD) : BOOLEAN;
BEGIN
  IF b > a THEN RETURN FALSE END;
  r := a - b;
  RETURN TRUE
END CheckedSub;

PROCEDURE CheckedMul (a, b: LONGCARD; VAR r: LONGCARD) : BOOLEAN;
BEGIN
  RETURN Mul(a, b, r)
END CheckedMul;

PROCEDURE InModulusRange (m: LONGCARD) : BOOLEAN;
BEGIN
  RETURN (m >= 1) AND (m <= MaxSingleModulus)
END InModulusRange;

END ExactInteger.
