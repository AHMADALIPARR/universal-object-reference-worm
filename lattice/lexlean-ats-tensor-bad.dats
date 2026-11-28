// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

(* lexlean-ats-tensor-bad.dats -- NEGATIVE test for the QLB tensor layer.
   This file MUST FAIL to typecheck: the contraction below pairs
   (64 × 1024) with (512 × 4096), so the shared inner dimension is
   1024 vs 512 and no static k unifies both. It is intentionally NOT
   part of the build and NOT included by lexlean-ats.dats; run:
     patscc -c lattice/lexlean-ats-tensor-bad.dats
   and expect a non-zero exit with a type error. The definitions are
   a minimal self-contained copy of the mat_sig / tensor_contract_sig
   pair from lexlean-ats.dats §5a, so this check does not depend on
   the main file compiling. *)

#include "share/atspre_staload.hats"

datatype mat_sig (r: int, c: int) =
  | {r, c: pos} MatSig (r, c) of (int r, int c)

fun tensor_contract_sig {m, k, n: pos}
  (a: mat_sig (m, k), b: mat_sig (k, n)): mat_sig (m, n) =
  let
    val MatSig (mr, kc) = a
    val MatSig (kc2, nc) = b
  in
    MatSig (mr, nc)
  end

(* ILL-TYPED: inner dimensions 1024 vs 512. Must be rejected. *)
val bad = tensor_contract_sig (MatSig (64, 1024), MatSig (512, 4096))
