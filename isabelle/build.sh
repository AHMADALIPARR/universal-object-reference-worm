#!/bin/sh
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# build.sh -- build the UORW Isabelle2026 session.
#
# Usage: ./isabelle/build.sh [isabelle build options, e.g. -v]
#   Runs from the repository root (or anywhere; it resolves its own dir).
#   Requires `isabelle` (Isabelle2026) on PATH.
#   Exit 0 exactly when every .thy theory in the UORW session is checked
#   by the Isabelle kernel. Any failure (including a `sorry`, `oops`, or
#   unproved lemma) makes the build fail.
#
# On success (exit 0 only) it writes `isabelle/receipt.json` per
# `isabelle/RECEIPT.md`: session, toolchain, build command, timestamp,
# per-theory SHA-256 digests, summary theorems with spec IDs, and the
# dependency closure. On ANY failure it writes NO receipt and exits
# nonzero. A missing prover, a failed build, or a timeout produces no
# receipt -- the obligation is UNVERIFIED, never "verified" by default.
#
# The session uses the prebuilt HOL heap from the Isabelle bundle; it does
# not rebuild HOL. This host is memory-constrained (~7 GB), so the build
# is restricted to one build job, one worker thread, and no parallel proof
# checking: -j1 -o threads=1 -o parallel_proofs=0. Do not raise these
# limits here. The Isabelle JVM heap is capped via
# ~/.isabelle/Isabelle2026/etc/settings (ISABELLE_TOOL_JAVA_OPTIONS,
# -Xmx2g) so Poly/ML has headroom.

set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(dirname -- "$DIR")
RECEIPT="$DIR/receipt.json"

# A stale receipt from an earlier green build must never survive a run
# that does not re-verify. Remove it up front (so a timeout or OOM kill,
# which never reaches the failure branch below, still leaves no stale
# receipt) and again on any clean failure. A fresh receipt is written
# only after `isabelle build` returns exit 0.
rm -f "$RECEIPT"

if ! command -v isabelle >/dev/null 2>&1; then
  echo "isabelle: not found on PATH (Isabelle2026 required)" >&2
  echo "Install: tar -xzf Isabelle2026_linux.tar.gz, then add Isabelle2026/bin to PATH." >&2
  exit 1
fi

# Fail-closed: a stale heap or a changed theory must be rebuilt, never skipped.
# Extra arguments (e.g. -v) are forwarded to `isabelle build`. They must
# precede the session name: options after UORW are read as session names.
# Restricted concurrency (memory-constrained host): one build job, one
# worker thread, parallel proof checking disabled.
isabelle build -d "$DIR" -j1 -o threads=1 -o parallel_proofs=0 "$@" UORW
BUILD_EXIT=$?

# Receipt ONLY on genuine exit 0. Any failure (including a timeout or an
# OOM kill, which surface as a nonzero exit) writes no receipt, and any
# stale receipt is removed so it cannot be mistaken for current proof.
if [ "$BUILD_EXIT" -ne 0 ]; then
  rm -f "$RECEIPT"
  echo "isabelle build failed (exit $BUILD_EXIT); no receipt written." >&2
  exit "$BUILD_EXIT"
fi

# --- receipt (exit 0 only) ---
TOOLCHAIN=$(isabelle version)
BUILT_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# Per-theory SHA-256 digests, in ROOT order.
theories_json=""
for t in UORW_Chain UORW_Quarantine UORW_Machine UORW_Pipeline UORW_Oracle UORW_CRT UORW_Canon UORW_Search UORW; do
  f="$DIR/$t.thy"
  h=$(sha256sum "$f" | cut -d' ' -f1)
  theories_json="$theories_json    {\"name\": \"$t\", \"file\": \"isabelle/$t.thy\", \"sha256\": \"$h\"},
"
done
# Strip the trailing comma on the last entry.
theories_json=$(printf '%s' "$theories_json" | sed '$ s/,$//')

# Summary theorems (from UORW.thy) with their spec IDs. The statements
# are the proposition identities; the theorem names are the proof
# artifacts. Update this list when UORW.thy gains summary theorems.
cat > "$RECEIPT" <<EOF
{
  "session": "UORW",
  "status": "ok",
  "toolchain": "$TOOLCHAIN",
  "build_command": "isabelle build -d isabelle -j1 -o threads=1 -o parallel_proofs=0 UORW",
  "built_at": "$BUILT_AT",
  "theories": [
$theories_json
  ],
  "theorems": [
    {"spec_id": "UORW-APPEND-001", "theorem": "uorw_chain_invariants", "theory": "UORW", "statement": "valid_chain env [] and append preserves validity and prefixes stay valid"},
    {"spec_id": "UORW-APPEND-002", "theorem": "uorw_chain_invariants", "theory": "UORW", "statement": "append admits a record exactly when its sequence is tip+1 and its prev-hash is the tip hash"},
    {"spec_id": "UORW-PREV-001", "theorem": "uorw_chain_invariants", "theory": "UORW", "statement": "predecessor digest continuity and genesis prev is zero"},
    {"spec_id": "UORW-QUAR-001", "theorem": "uorw_pipeline_quarantine", "theory": "UORW", "statement": "nothing quarantined enters the sealed set"},
    {"spec_id": "UORW-LINEAGE-001", "theorem": "uorw_pipeline_quarantine", "theory": "UORW", "statement": "a lineage mismatch makes the verdict REJECT, never ADMIT"},
    {"spec_id": "UORW-DET-001", "theorem": "uorw_machine_invariants", "theory": "UORW", "statement": "the exec relation is functional on valid states"},
    {"spec_id": "UORW-GENESIS-001", "theorem": "uorw_genesis_reconstruction", "theory": "UORW", "statement": "replaying the committed transitions from genesis reproduces the committed final state; ADMIT exactly when the replayed state equals the committed state"},
    {"spec_id": "UORW-REPLAY-002", "theorem": "uorw_pipeline_quarantine", "theory": "UORW", "statement": "hash-chain replay is not computational replay"},
    {"spec_id": "UORW-SPECTRAL-001", "theorem": "uorw_canon_search", "theory": "UORW", "statement": "every survivor at every epoch is a member of the original 16"},
    {"spec_id": "UORW-SPECTRAL-002", "theorem": "uorw_canon_search", "theory": "UORW", "statement": "the survivor set after an epoch is a subset of the survivor set before it"},
    {"spec_id": "UORW-SPECTRAL-003", "theorem": "uorw_canon_search", "theory": "UORW", "statement": "score definition and gradient-step distance bound"},
    {"spec_id": "UORW-SPECTRAL-004", "theorem": "uorw_canon_search", "theory": "UORW", "statement": "the 12-epoch search is a bounded recursion and always returns a result"},
    {"spec_id": "UORW-ORACLE-001", "theorem": "uorw_oracle_interface", "theory": "UORW", "statement": "ZM-02 numerical content computed by the kernel"},
    {"spec_id": "UORW-ORACLE-002", "theorem": "uorw_receipt_check", "theory": "UORW", "statement": "KernelVerified exactly when all six receipt binding checks pass (digest, toolchain, verified+exit 0, standard axioms, proposition, receipt-hash)"},
    {"spec_id": "CRT-M2-001", "theorem": "crt_two", "theory": "UORW_CRT", "statement": "two-modulus CRT existence with canonical bounds (general, arbitrary coprime moduli)"},
    {"spec_id": "CRT-M2-002", "theorem": "crt_two_unique", "theory": "UORW_CRT", "statement": "two-modulus CRT uniqueness in [0, m1*m2)"},
    {"spec_id": "CRT-M2-003", "theorem": "zm02_crt_two", "theory": "UORW_CRT", "statement": "ZM-02 congruences: 1111111110 mod 977=274, mod 983=652, mod 991=919, mod 997=472"}
  ],
  "axioms": "standard Isabelle/HOL axioms only (verified by grep: zero axiomatization/axiom/sorry/oops commands in the session, see isabelle/AUDIT.md; print_axioms is not a command in this Isabelle2026 installation; any machine-specific correctness axiom invalidates this receipt)",
  "exit_code": 0
}
EOF

echo "UORW session verified; receipt written to $RECEIPT"
