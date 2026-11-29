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
#   1. copies the repo (INCLUDING .git -- the Git-based
#      preservation check needs the preserved/original-bridge
#      branch) to a scratch dir,
#   2. introduces one fault,
#   3. runs ./verify.sh --gate-only in the scratch dir
#      (gate-only, not the full verify: stage 4 would
#      recurse into this harness itself, and every fault
#      here is a structure-gate fault),
#   4. asserts the exit status is nonzero AND the output
#      names the fault (not a silent pass).
#
# Run: bash tests/test-gate-negative.sh
# Requires: janet and git.

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Scratch dir MUST NOT be /tmp: /tmp is a small tmpfs (512M) and the repo
# copy alone is ~400M, so the gate's worktree checkout of the 999 originals
# runs out of space there and the preservation check fails with
# "cannot check out preserved/original-bridge" instead of detecting the
# fault. Use a spacious location under $HOME, and point TMPDIR there too
# so the gate's internal mktemp calls (refdir, worm_root) land on the
# same filesystem instead of /tmp.
SCRATCH_BASE="${HOME:-/tmp}/.cache"
mkdir -p "$SCRATCH_BASE"
export TMPDIR="$SCRATCH_BASE"
SCRATCH="$SCRATCH_BASE/gate-negative-$$"
PASS=0
FAIL=0

note() { echo "== $1 =="; }

# Copy the repo (with .git) to a scratch dir and run the gate there.
# Prints the gate output to stdout; returns the gate's exit code.
run_verify() {
  local dir="$1"
  (cd "$dir" && ./verify.sh --gate-only 2>&1)
  return $?
}

setup() {
  rm -rf "$SCRATCH"
  mkdir -p "$SCRATCH"
  # Copy everything including .git (the preservation check
  # checks out preserved/original-bridge from it).
  (cd "$ROOT" && tar -cf - .) | (cd "$SCRATCH" && tar -xf -)
}

check_fails() {
  # $1 = test name, $2 = expected substring in output
  local name="$1" want="$2" out rc
  out=$(run_verify "$SCRATCH"); rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "FAIL $name — gate exited 0 (expected nonzero)"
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

# --- Test 5: a corrupted original file must fail the gate ---
note "test 5: corrupted original file"
setup
# Flip the first character of a manifest-listed original that
# is still present in the working tree. The Git-based
# preservation check compares every present original against
# its recorded hash, so this must fail with a preservation
# error. (Deleting the file would not fail the check: the
# reference branch still holds it, and absence from the
# working tree is permitted by design.)
sed -i '1s/./X/' "$SCRATCH/clojure/ahmad_lisp_machine.clj"
check_fails "corrupted-original" "preservation broken"

# --- Test 6: a failing Janet test file must fail the gate ---
note "test 6: failing Janet test file"
setup
# Drop a minimal failing test into the scratch tree. Discovery
# must find it, run it, and fail the gate on its nonzero exit.
# (It carries the AGPL header so the failure is the test
# itself, not a missing header.)
cat > "$SCRATCH/kernels/runtime/test-deliberate-failure.janet" <<'EOF'
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# Negative-test fixture: this test deliberately fails.
# It exists only in the scratch copy, never in the repo.
(var passed 0)
(var failed 0)
(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name))))
(check "deliberate-failure" 1 2)
(print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
(os/exit (if (= failed 0) 0 1))
EOF
check_fails "failing-test-file" "test-deliberate-failure"

rm -rf "$SCRATCH"
echo "NEGATIVE GATE TESTS: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
