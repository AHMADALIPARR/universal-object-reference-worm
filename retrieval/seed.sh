#!/bin/sh
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# UORW retrieval subsystem: seed the noted_strings table.
# Uses the add command itself, so the seeding path is exercised.
# Run from the repo root: sh retrieval/seed.sh
# Requires: PostgreSQL running, database uorw_retrieval, table created
# (see retrieval/schema.sql). Safe to re-run: it inserts new rows
# (no dedup); clear the table first with:
#   psql -d uorw_retrieval -c "TRUNCATE noted_strings RESTART IDENTITY;"

set -eu
cd "$(dirname "$0")/.."

php retrieval/retrieve.php add --content "universal object reference worm ledger hash chain" --note "Content-addressed hash chain; 58 records, head 026efe99, verified true." --tags "uorw,ledger,hash-chain"
php retrieval/retrieve.php add --content "frozen kernel substrate seal" --note "K1-K124 computational substrate frozen: 126 test files, 5774 checks, 0 failures, sealed into the ledger." --tags "freeze,kernel,substrate"
php retrieval/retrieve.php add --content "K111 Lean proof synthesizer contract directed synthesis" --note "Contract-directed deductive synthesis; generates Lean code from tested contracts, refuses declared sources." --tags "k111,lean,synthesis,contract"
php retrieval/retrieve.php add --content "ZM-02 Chinese remainder theorem moduli reconstruction" --note "CRT over moduli 977 983 991 997; M 948892238557; reconstruction equals (a+b) mod M." --tags "zm02,crt,arithmetic"
php retrieval/retrieve.php add --content "quantum lemma brain Grover search oracle amplification" --note "27 qubits, Grover k_opt 7, measured P 0.9998420611002559; classical lookup is 93 comparisons." --tags "qlb,grover,quantum,oracle"
php retrieval/retrieve.php add --content "Bott Galois Clifford tensor invariant mask contraction" --note "Geometric tensor kernel; invariant mask 33 certified by LCF thm; 53 vs 33 vs 293 discrepancy open." --tags "bott-galois,tensor,mask,clifford"
php retrieval/retrieve.php add --content "deterministic sparse embedding sign discrepancy reference" --note "5 single-coordinate sign flips vs reference; hash verified correct; sign is not a function of the token; unresolved." --tags "embedding,sign,prolog"
php retrieval/retrieve.php add --content "Coq kernel verification forbidden proof terms workflow" --note "CI grep anchors Abort and sorry to line start; header comments no longer false-positive." --tags "coq,ci,workflow"
php retrieval/retrieve.php add --content "Horn clause forward chaining fixed point state loop" --note "Definite Horn clauses; state_valid from pgvector hit and hash verified; drift halts and audits." --tags "horn,logic,fixed-point"
php retrieval/retrieve.php add --content "pgvector similarity search semantic tags noted strings" --note "PostgreSQL pgvector HNSW cosine search over deterministic 512-dim sparse embeddings with semantic tags." --tags "pgvector,retrieval,embedding"
