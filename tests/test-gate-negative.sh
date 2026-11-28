# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# tests/test-gate-negative.sh -- negative tests for the
# verification gate.
#
# The gate must FAIL CLOSED: a parser error, a failed
# subprocess, a missing result, an empty measurement, or an
# invalid output must produce a nonzero exit status, never a
# PASS. These tests deliberately break the tree in a scratch
# copy and assert the gate fails.
#
# Each test:
#   1. copies the repo (excluding .git) to a scratch dir,
#   2. introduces one fault,
#   3. runs ./olsl.sh verify --all in the scratch dir,
#   4. asserts the exit status is nonzero AND the output
#      names the fault (not a silent pass).
#
# Run: bash tests/test-gate-negative.sh
# Requires: the repo tools (wasmtime, java, clojure, janet,
# graphviz) already resolved by olsl.sh.

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="/tmp/gate-negative-$$"
PASS=0
FAIL=0

note() { echo "== $1 =="; }

# Copy the repo (no .git) to a scratch dir and run verify there.
# Prints the verify output to stdout; returns verify's exit code.
run_verify() {
  local dir="$1"
  (cd "$dir" && ./olsl.sh verify --all 2>&1)
  return $?
}

setup() {
  rm -rf "$SCRATCH"
  mkdir -p "$SCRATCH"
  # Copy everything except .git (the gate does not need history).
  (cd "$ROOT" && tar --exclude=.git -cf - .) | (cd "$SCRATCH" && tar -xf -)
}

check_fails() {
  # $1 = test name, $2 = expected substring in output
  local name="$1" want="$2" out rc
  out=$(run_verify "$SCRATCH"); rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "FAIL $name — verify exited 0 (expected nonzero)"
    echo "$out" | tail -5
    FAIL=$((FAIL + 1))
  elif ! echo "$out" | grep -q "$want"; then
    echo "FAIL $name — exit nonzero but output lacks '$want'"
    echo "$out" | tail -5
    FAIL=$((FAIL + 1))
  else
    echo "PASS $name (exit $rc, names the fault)"
    PASS=$((PASS + 1))
  fi
}

# --- Test 1: unbalanced parens must fail the gate ---
note "test 1: unbalanced parens"
setup
printf '(defun broken (x)\n  (+ x 1)\n' >> "$SCRATCH/olsl/oracle.lisp"
check_fails "unbalanced-parens" "paren imbalance"

# --- Test 2: a missing key file must fail the gate ---
note "test 2: missing key file"
setup
rm "$SCRATCH/olsl/verify.clj"
check_fails "missing-key-file" "missing olsl/verify.clj"

# --- Test 3: a corrupted UORW record must fail the gate ---
note "test 3: corrupted UORW chain"
setup
# Corrupt the head block-hash in the ledger copy: replace the
# first hex char after :block-hash " on the last line with 0.
# (sed, not Python — the test harness is Python-free too.)
sed -i '$ s/:block-hash "\([0-9a-f]\)/:block-hash "0/' "$SCRATCH/worm/uorw.jdn"
check_fails "corrupted-uorw" "UORW"

# --- Test 4: a missing AGPL header must fail the gate ---
note "test 4: missing AGPL header"
setup
# Strip the header from one additive Janet file.
sed -i '1,2d' "$SCRATCH/janet/dedup.janet"
check_fails "missing-header" "AGPL header missing"

# --- Test 5: a deleted original file must fail the gate ---
note "test 5: deleted original file"
setup
rm "$SCRATCH/backend/lisp-rs/parser.rs"
check_fails "deleted-original" "preservation broken"

rm -rf "$SCRATCH"
echo "NEGATIVE GATE TESTS: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
