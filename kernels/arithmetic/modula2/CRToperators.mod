(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* kernels/arithmetic/modula2/CRToperators.mod -- residue-ring operators.
 * See CRToperators.def for the specification.
 *)

IMPLEMENTATION MODULE CRToperators;

FROM ModularArithmetic IMPORT ModulusArray, MaxModuli, MulMod, AddMod;

PROCEDURE ApplyOperator (e_i, x, M: LONGCARD) : LONGCARD;
  BEGIN
    RETURN MulMod(e_i, x, M)
  END ApplyOperator;

PROCEDURE CheckOperatorIdempotence (e: ModulusArray; n: CARDINAL;
                                    M: LONGCARD; x: LONGCARD): BOOLEAN;
  VAR i: CARDINAL;
      p, pp: LONGCARD;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    FOR i := 0 TO n - 1 DO
      p := ApplyOperator(e[i], x, M);
      pp := ApplyOperator(e[i], p, M);
      IF pp # p THEN RETURN FALSE END;
    END;
    RETURN TRUE
  END CheckOperatorIdempotence;

PROCEDURE CheckOperatorOrthogonality (e: ModulusArray; n: CARDINAL;
                                      M: LONGCARD; x: LONGCARD): BOOLEAN;
  VAR i, j: CARDINAL;
      p: LONGCARD;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    FOR i := 0 TO n - 1 DO
      FOR j := 0 TO n - 1 DO
        IF i # j THEN
          p := ApplyOperator(e[i], ApplyOperator(e[j], x, M), M);
          IF p # 0 THEN RETURN FALSE END;
        END;
      END;
    END;
    RETURN TRUE
  END CheckOperatorOrthogonality;

PROCEDURE CheckOperatorIdentity (e: ModulusArray; n: CARDINAL;
                                 M: LONGCARD; x: LONGCARD): BOOLEAN;
  VAR i: CARDINAL;
      sum: LONGCARD;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    sum := 0;
    FOR i := 0 TO n - 1 DO
      sum := AddMod(sum, ApplyOperator(e[i], x, M), M);
    END;
    RETURN sum = (x MOD M)
  END CheckOperatorIdentity;

PROCEDURE CheckOperatorSelection (e, m: ModulusArray; n: CARDINAL;
                                  M: LONGCARD; x: LONGCARD): BOOLEAN;
  VAR i: CARDINAL;
      r, want: LONGCARD;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    FOR i := 0 TO n - 1 DO
      IF m[i] = 0 THEN RETURN FALSE END;
      r := x MOD m[i];
      want := MulMod(r, e[i], M);
      IF ApplyOperator(e[i], x, M) # want THEN RETURN FALSE END;
    END;
    RETURN TRUE
  END CheckOperatorSelection;

PROCEDURE CheckOperatorProperties (e, m: ModulusArray; n: CARDINAL;
                                   M: LONGCARD; x: LONGCARD): BOOLEAN;
  BEGIN
    RETURN CheckOperatorIdempotence(e, n, M, x) AND
           CheckOperatorOrthogonality(e, n, M, x) AND
           CheckOperatorIdentity(e, n, M, x) AND
           CheckOperatorSelection(e, m, n, M, x)
  END CheckOperatorProperties;

END CRToperators.
