(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* kernels/arithmetic/modula2/CRTIdempotents.mod -- canonical CRT idempotents.
 *
 * Computes e_i = M_i * u_i mod M from the moduli and verifies the five
 * defining properties. All products use the overflow-safe MulMod.
 * See CRTIdempotents.def for the specification and the overflow note.
 *)

IMPLEMENTATION MODULE CRTIdempotents;

FROM CRT IMPORT PartialProducts, ModularInverses;
FROM ModularArithmetic IMPORT ModulusArray, MaxModuli, MulMod, AddMod,
     PairwiseCoprime, ModulusProduct;

(* Compute e_i = M_i * u_i mod M. *)
PROCEDURE Idempotents (VAR e: ModulusArray;
                       m: ModulusArray; n: CARDINAL; M: LONGCARD): BOOLEAN;
  VAR partials, inverses: ModulusArray;
      prod: LONGCARD;
      i: CARDINAL;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) THEN RETURN FALSE END;
    IF M = 0 THEN RETURN FALSE END;
    IF NOT PairwiseCoprime(n, m) THEN RETURN FALSE END;
    IF NOT ModulusProduct(n, m, prod) THEN RETURN FALSE END;
    IF prod # M THEN RETURN FALSE END;
    IF NOT PartialProducts(n, m, M, partials) THEN RETURN FALSE END;
    IF NOT ModularInverses(n, m, partials, inverses) THEN RETURN FALSE END;
    FOR i := 0 TO n - 1 DO
      (* M_i * u_i mod M, overflow-safe. M_i * u_i < M fits, but MulMod
         is uniform and cannot overflow for any valid input. *)
      e[i] := MulMod(partials[i], inverses[i], M);
    END;
    RETURN TRUE
  END Idempotents;

(* e_i^2 = e_i mod M for every i. *)
PROCEDURE CheckIdempotence (e: ModulusArray; n: CARDINAL;
                            M: LONGCARD): BOOLEAN;
  VAR i: CARDINAL;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    FOR i := 0 TO n - 1 DO
      IF MulMod(e[i], e[i], M) # e[i] THEN RETURN FALSE END;
    END;
    RETURN TRUE
  END CheckIdempotence;

(* e_i * e_j = 0 mod M for every i /= j. *)
PROCEDURE CheckOrthogonality (e: ModulusArray; n: CARDINAL;
                              M: LONGCARD): BOOLEAN;
  VAR i, j: CARDINAL;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    FOR i := 0 TO n - 1 DO
      FOR j := 0 TO n - 1 DO
        IF i # j THEN
          IF MulMod(e[i], e[j], M) # 0 THEN RETURN FALSE END;
        END;
      END;
    END;
    RETURN TRUE
  END CheckOrthogonality;

(* sum_i e_i = 1 mod M. *)
PROCEDURE CheckPartitionOfUnity (e: ModulusArray; n: CARDINAL;
                                 M: LONGCARD): BOOLEAN;
  VAR i: CARDINAL;
      sum: LONGCARD;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    sum := 0;
    FOR i := 0 TO n - 1 DO
      sum := AddMod(sum, e[i], M);
    END;
    RETURN sum = 1
  END CheckPartitionOfUnity;

(* e_i mod m_j = 1 if i = j, 0 otherwise. *)
PROCEDURE CheckComponentSelection (e, m: ModulusArray; n: CARDINAL): BOOLEAN;
  VAR i, j: CARDINAL;
      r: LONGCARD;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) THEN RETURN FALSE END;
    FOR i := 0 TO n - 1 DO
      FOR j := 0 TO n - 1 DO
        IF m[j] = 0 THEN RETURN FALSE END;
        r := e[i] MOD m[j];
        IF i = j THEN
          IF r # 1 THEN RETURN FALSE END;
        ELSE
          IF r # 0 THEN RETURN FALSE END;
        END;
      END;
    END;
    RETURN TRUE
  END CheckComponentSelection;

(* x = sum_i r_i * e_i mod M. *)
PROCEDURE ReconstructViaIdempotents (r, e: ModulusArray; n: CARDINAL;
                                     M: LONGCARD;
                                     VAR x: LONGCARD): BOOLEAN;
  VAR i: CARDINAL;
      term, acc: LONGCARD;
  BEGIN
    IF (n = 0) OR (n > MaxModuli) OR (M = 0) THEN RETURN FALSE END;
    acc := 0;
    FOR i := 0 TO n - 1 DO
      term := MulMod(r[i], e[i], M);
      acc := AddMod(acc, term, M);
    END;
    x := acc;
    RETURN TRUE
  END ReconstructViaIdempotents;

END CRTIdempotents.
