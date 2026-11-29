% Copyright (C) 2026 AHMADALIPARR
% SPDX-License-Identifier: AGPL-3.0-only

% Forensic evidence — original embedding reference, preserved unchanged.
%
% File: uorw-embeddings-reference.pl (this directory, byte-identical copy)
% SHA-256: cef6697f4434010e6ccb868e91ba7e668c545e1811984bc840e51230c2d93585
% Preserved: 2026-11-29, as step 1 of the Option 1 embedding-sign resolution.
%
% Why it is preserved: Ahmad chose Option 1 (generator authoritative). The
% live reference (proofs/grh-graph/uorw-embeddings-reference.pl) is being
% regenerated from the current generator, because the reference violates the
% token-pure sign rule (ue_hash(C,37) mod 2) on 5 coordinates and no rule
% inside the frozen parameters can produce those flips. This copy is the
% pre-regeneration reference, kept unchanged so the original discrepancy
% (5 sign flips: ZM-01/179, ZM-05/163, ZM-06/54, ZM-11/161, ZM-13/163)
% remains independently checkable.
%
% SHA-256 discrepancy: Ahmad stated the authoritative reference SHA-256 as
% b4f9d632... (audit/phase7-acceptance.md), but the on-disk file hashes to
% cef6697f... No alternate copy exists on disk (searched ~/workspace, /tmp,
% scratch; proofs/grh-graph/ is untracked, 0 files in git HEAD). The
% 9a9138fd... in the reference header is the source JSONL SHA, not the file
% SHA. The mismatch supports that the on-disk reference is not the file
% originally intended, which is consistent with Option 1.
%
% DO NOT MODIFY this file. It is forensic evidence, not a live reference.
% The live (regenerated, versioned, golden) reference is at
% proofs/grh-graph/uorw-embeddings-reference.pl.
