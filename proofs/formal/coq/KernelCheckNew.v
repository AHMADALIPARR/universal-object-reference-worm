(* Copyright (C) 2026 AHMADALIPARR
   SPDX-License-Identifier: AGPL-3.0-only *)
(* KernelCheckNew.v -- small NEW propositions proved by the Coq kernel
   during the 2026-11-27/28 kernel-check run (Coq 8.18.0, /usr/bin/coqc).
   Provenance: written fresh by the COQ KERNEL-CHECK engineer; NOT an edit
   of the four fixed files (TheoremsFixed.v, SpectralOracle.v,
   ZMCandidates.v, UORWMachine.v), which all FAILED their kernel runs
   (see proofs/formal/coq/KERNEL_CHECKS.md for the exact exit codes and
   errors). Scope: stdlib only (ZArith). The ZM-02 CRT identity is stated
   over Z, NOT nat: the nat statement in ZMCandidates.v
   (977 * 983 * 991 * 997 = 948892238557, proved by `reflexivity`) OOM-kills
   coqc (unary nat of ~9.5e11; peak RSS 2.89 GB before SIGKILL, twice).
   Z is binary, so the same arithmetic closes cheaply here. No GRH corpus,
   no Mathlib, no real analysis, no spectral graph theory, no SHA-256 --
   none of those can run on this host. *)
Require Import Coq.ZArith.ZArith.
Open Scope Z_scope.

(* ZM-02 CRT arithmetic identity, over Z: the sum is below the modulus,
   so the mod is the sum itself. *)
Theorem zm02_crt_sum_Z : (123456789 + 987654321) mod 948892238557 = 1111111110.
Proof. reflexivity. Qed.

(* ZM-02 modulus value, over Z. *)
Theorem zm02_M_value_Z : 977 * 983 * 991 * 997 = 948892238557.
Proof. reflexivity. Qed.

(* The modulus is divisible by each CRT modulus (it is their product). *)
Theorem zm02_M_divisible_Z :
  948892238557 mod 977 = 0
  /\ 948892238557 mod 983 = 0
  /\ 948892238557 mod 991 = 0
  /\ 948892238557 mod 997 = 0.
Proof. repeat split; reflexivity. Qed.

(* The CRT moduli are pairwise coprime, over Z. *)
Theorem zm02_moduli_coprime_Z :
  Z.gcd 977 983 = 1
  /\ Z.gcd 977 991 = 1
  /\ Z.gcd 977 997 = 1
  /\ Z.gcd 983 991 = 1
  /\ Z.gcd 983 997 = 1
  /\ Z.gcd 991 997 = 1.
Proof. repeat split; reflexivity. Qed.

(* Each modular inverse from the ZM-02 CRT reconstruction checks out:
   (Mi * inv_i) mod m_i = 1. Values as recorded in ZMCandidates.v. *)
Theorem zm02_inverses_Z :
  (971230541 * 353) mod 977 = 1
  /\ (965302379 * 806) mod 983 = 1
  /\ (957509827 * 379) mod 991 = 1
  /\ (951747481 * 435) mod 997 = 1.
Proof. repeat split; reflexivity. Qed.

(* Residues of (a+b) mod each CRT modulus, as recorded in ZMCandidates.v. *)
Theorem zm02_residues_Z :
  (123456789 + 987654321) mod 977 = 274
  /\ (123456789 + 987654321) mod 983 = 652
  /\ (123456789 + 987654321) mod 991 = 919
  /\ (123456789 + 987654321) mod 997 = 472.
Proof. repeat split; reflexivity. Qed.

(* Full CRT reconstruction: the residue-weighted sum mod M is (a+b) mod M. *)
Theorem zm02_crt_reconstruction_Z :
  (274 * 971230541 * 353 +
   652 * 965302379 * 806 +
   919 * 957509827 * 379 +
   472 * 951747481 * 435) mod 948892238557 = 1111111110.
Proof. reflexivity. Qed.
