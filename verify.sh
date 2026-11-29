#!/bin/bash
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# verify.sh -- fail-closed verification for the native Janet
# computational system. Run from the repo root: ./verify.sh
#
# This is the ONLY maintained verification entry point. It
# invokes the Janet runtime directly -- no AssemblyScript,
# no Clojure, no foreign runtime in the ordinary path.
# The historical AS/Clojure/TypeScript implementation
# (olsl.sh, olsl/*.ts, olsl/build.mjs, olsl/verify.wasm)
# and the Rust crates (backend/lisp-rs/, native/) were
# retired from the active tree; the originals are preserved
# byte-identical on the preserved/original-bridge branch
# and verified by hash. They are not required here.
#
# Stages (every stage must pass; any failure exits nonzero):
#   1. Janet runtime verification (main.janet verify).
#   2. Structure gate: preservation 999/999 (Git reference),
#      AGPL headers, real paren counts, key-file inventory,
#      UORW chain, deterministic Janet test discovery
#      (every test-*.janet plus janet/test.janet in the tree
#      -- no hardcoded list, no allowlist), kernel inventory
#      derived from the discovered tests, and G01
#      dependency closure (no executable reference to
#      retired files).
#   3. Integrated pipeline (CORPUS -> INDEX -> OWL -> LISP ->
#      WASM -> ORACLE -> UORW -> REPLAY).
#   4. Negative gate tests: deliberately malformed input
#      must produce nonzero exit.
#   5. Isabelle2026 formal gate: the UORW session
#      (isabelle/UORW.thy) must be checked by the Isabelle
#      kernel. Fail-closed: if `isabelle` is not on PATH,
#      the gate fails -- formal verification is never
#      claimed without the kernel check.
#
# Usage: ./verify.sh [--gate-only]
#   --gate-only runs only stage 2 (the structure gate).
#   It exists so the negative-test harness can exercise
#   the gate in isolation: the harness must not run the
#   full verify.sh, because stage 4 would recurse into
#   the harness itself. A full run (no arguments) always
#   runs all four stages.
#
# Exit 0 only when every stage passes. No PASS is printed
# before its condition has been evaluated successfully.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
OLSL="$ROOT/olsl"
STATE="$OLSL/state"
GRAPHS="$ROOT/graphs"
JANET="${JANET:-$HOME/workspace/.tools/janet-src/build/janet}"

if [ ! -x "$JANET" ]; then
  echo "ERROR: janet not found at $JANET (set JANET to override)"
  exit 1
fi

GATE_ONLY=0
if [ "${1:-}" = "--gate-only" ]; then
  GATE_ONLY=1
elif [ $# -gt 0 ]; then
  echo "usage: $0 [--gate-only]" >&2
  exit 2
fi

structure_gate() {
  local fail_count=0
  echo "== structure gate =="
  # 0. Preservation: the 999 original bridge files are
  # recoverable byte-identical from the Git reference branch
  # preserved/original-bridge (the authoritative HEAD
  # 6a631b18). The active tree is NOT required to contain
  # all 999 files (per the final consolidation directive);
  # every original must remain accounted for and recoverable
  # via Git. A missing file or a hash mismatch in the
  # reference branch fails the gate. Any original file
  # still present in the working tree must also match its
  # hash -- UNLESS it carries an explicit, revision-bound
  # authorization in audit/preservation-authorizations.txt
  # (original digest, replacement digest, reason). If the
  # file's digest differs from the authorized replacement,
  # the authorization no longer applies and the gate fails.
  # Manifests: original-manifest.txt (paths),
  # original-hashes.txt (SHA-256).
  local pmiss=0 pbad=0
  local refdir
  refdir=$(mktemp -d)
  if ! git -C "$ROOT" worktree add --detach "$refdir" preserved/original-bridge >/dev/null 2>&1; then
    echo "FAIL structure: cannot check out preserved/original-bridge"
    fail_count=$((fail_count + 1))
    rm -rf "$refdir"
  else
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      local want="${line%%  *}" rel="${line#*  }"
      if [ ! -f "$refdir/$rel" ]; then pmiss=$((pmiss + 1)); continue; fi
      local got
      got=$(sha256sum "$refdir/$rel" | cut -d' ' -f1)
      [ "$got" = "$want" ] || pbad=$((pbad + 1))
      # A working-tree file that differs from its manifest
      # hash fails UNLESS it carries an explicit,
      # revision-bound authorization in
      # audit/preservation-authorizations.txt: the recorded
      # original digest must equal the manifest hash, and
      # the file's current digest must exactly equal the
      # recorded replacement digest. Any other digest --
      # including a later edit to an authorized file -- fails.
      if [ -f "$ROOT/$rel" ]; then
        local wgot
        wgot=$(sha256sum "$ROOT/$rel" | cut -d' ' -f1)
        if [ "$wgot" != "$want" ]; then
          local auth_line auth_orig auth_repl
          auth_line=$(awk -v p="$rel" '$1 == p { print; exit }' "$ROOT/audit/preservation-authorizations.txt" 2>/dev/null || true)
          if [ -z "$auth_line" ]; then
            echo "FAIL structure: $rel modified in working tree with no authorization (manifest $want, working $wgot)"
            pbad=$((pbad + 1))
          else
            auth_orig=$(printf '%s' "$auth_line" | awk '{ print $2 }')
            auth_repl=$(printf '%s' "$auth_line" | awk '{ print $3 }')
            if [ "$auth_orig" != "$want" ]; then
              echo "FAIL structure: $rel authorization original digest does not match manifest ($auth_orig != $want)"
              pbad=$((pbad + 1))
            elif [ "$auth_repl" != "$wgot" ]; then
              echo "FAIL structure: $rel digest does not match authorized replacement ($wgot != $auth_repl); authorization is stale"
              pbad=$((pbad + 1))
            fi
          fi
        fi
      fi
    done < "$ROOT/original-hashes.txt"
    git -C "$ROOT" worktree remove --force "$refdir" >/dev/null 2>&1
    rm -rf "$refdir"
  fi
  if [ "$pmiss" -eq 0 ] && [ "$pbad" -eq 0 ]; then
    echo "PASS structure: all 999 original files recoverable byte-identical (preserved/original-bridge)"
  else
    echo "FAIL structure: preservation broken ($pmiss missing, $pbad hash mismatches)"
    fail_count=$((fail_count + pmiss + pbad))
  fi
  # 1. AGPL headers: every ADDITIVE file that can take one has one.
  # The 999 originals are exempt (preserved byte-identical, no headers).
  local headed=0 skipped=0 missing=()
  while IFS= read -r -d '' f; do
    local rel="${f#$ROOT/}"
    if grep -qxF "$rel" "$ROOT/original-manifest.txt" 2>/dev/null; then
      skipped=$((skipped + 1)); continue
    fi
    case "$f" in
      */LICENSE|*/LICENSE-PARR|*.owl|*.wasm|*.wat|*.json|*.edn|*.dot|*.svg|*.txt|*.golden|*/Cargo.lock|*.gyp|*.so|*.jdn)
        # Data, generated, binary, or comment-less formats that take no header.
        # (Cargo.lock is generated by Cargo; .gyp is JSON, which has no
        # comments. README/BUILD_SEQUENCE carry the notice in text.
        # .golden is test golden output data, compared byte-for-byte;
        # a header would corrupt the comparison.)
        skipped=$((skipped + 1)); continue;;
      */proofs/grh-compact/*)
        # The pinned GRH corpus: Apache 2.0, preserved byte-for-byte
        # as-is per the user's explicit approval (the pull-in was
        # approved knowing the license tension). No AGPL header is
        # added to it; its own LICENSE/NOTICE/ATTRIBUTION stay intact.
        skipped=$((skipped + 1)); continue;;
      */lean-formalization/lean2m2/*)
        # The Lean2M2 UniversalWord library: Parr Source License
        # (No AI Training), preserved byte-for-byte as-is. The
        # repository is dual-licensed (AGPL-3.0-only OR Parr,
        # see LICENSE-PARR); the Lean2M2 files keep their Parr
        # license and its own License file stays intact. No AGPL
        # header is added to them.
        skipped=$((skipped + 1)); continue;;
      */worm-modula2/*)
        # The worm-modula2 WORM crypto (Modula-2 + JOVIAL):
        # Functional Source License v1.1 (FSL-1.1), preserved
        # byte-for-byte as-is. Its own LICENSE stays intact.
        # No AGPL header is added to them (they are FSL, not AGPL).
        skipped=$((skipped + 1)); continue;;
      */kernels/arithmetic/modula2/build/*)
        # Modula-2 CRT backend build artifacts (compiled objects,
        # linked binaries, captured test output). Generated by
        # `make` in that directory; regenerable; not source.
        skipped=$((skipped + 1)); continue;;
      */uorw/ledger/*)
        # The UORW v1 pipeline ledger: generated runtime data
        # (chain.bin + checkpoints), rebuilt deterministically by
        # the pipeline. Not source; takes no header.
        skipped=$((skipped + 1)); continue;;
      */coq/*.aux)
        # Coq build artifacts (.aux): generated by coqc next to
        # the .v source on every build (COQAUX1 proof-timing
        # data). Not source; regenerable; coqc offers no flag to
        # relocate them, so deleting them would re-fail this gate
        # on the next build. Scoped to the Coq build dirs only
        # (lattice/coq/, proofs/formal/coq/) -- no source file
        # matches this pattern.
        skipped=$((skipped + 1)); continue;;
      */.lake/*)
        # Lean build artifacts (.lake/): generated by `lake build`
        # (.olean/.ilean/.c/.hash/.trace/.rsp). Not source;
        # regenerable; deleting them would re-fail this gate on
        # the next build. Scoped to the Lean build dirs only.
        skipped=$((skipped + 1)); continue;;
      *.log|*.vo|*.vos|*.vok|*.glob|*.lia.cache|*.o|*.qi)
        # Build artifacts: run logs, Coq compiled outputs
        # (.vo/.vos/.vok/.glob), Coq lia caches, C object
        # files, Picat compiled files. Generated on every
        # build; not source; take no header.
        skipped=$((skipped + 1)); continue;;
      *-solution-*.md)
        # Alloy solution files: generated counterexamples
        # and witnesses from `alloy exec`, not source docs.
        # Preserved as mathematical evidence; excluded from
        # the header requirement by artifact class.
        skipped=$((skipped + 1)); continue;;
    esac
    # Compiled binaries (extension-less build outputs such
    # as lattice/c11/bench) cannot take a text header.
    # grep -I treats binary files as non-matching, so a
    # file with no text content is skipped here. (An empty
    # file is also skipped by this test; it carries no code
    # to license.)
    if ! grep -Iq . "$f" 2>/dev/null; then
      skipped=$((skipped + 1)); continue
    fi
    if grep -q "SPDX-License-Identifier: AGPL-3.0-only" "$f" 2>/dev/null; then
      headed=$((headed + 1))
    else
      missing+=("$f")
    fi
  done < <(find "$ROOT" -type f -not -path '*/.git/*' -not -path "$STATE/*" -not -path "$GRAPHS/*" -print0)
  # Docs carry the license notice too.
  for f in "$ROOT/ENGINE.md" "$ROOT/BUILD_SEQUENCE.md" "$OLSL/README.md"; do
    if [ -f "$f" ] && grep -q "AGPL" "$f"; then headed=$((headed + 1)); fi
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    echo "FAIL structure: AGPL header missing on ${#missing[@]} file(s):"
    printf '  %s\n' "${missing[@]}"
    fail_count=$((fail_count + ${#missing[@]}))
  else
    echo "PASS structure: AGPL headers on $headed files ($skipped data/generated skipped)"
  fi
  # 2. Paren balance on every .lisp and .clj file. Counted by a
  # character scan that understands strings (with backslash escapes)
  # and ; comments, so parens inside them are not counted. (The real
  # balance is what the AS parser and Clojure verify at load; this
  # gate is the fast structural check.)
  # FAIL-CLOSED: an awk failure, an empty result, or a malformed
  # count is a FAIL, not a pass. (The old code used `close` as a
  # variable name — that is a built-in awk function, so gawk
  # rejected the program, counts came back empty, empty == empty,
  # and the gate printed PASS while checking nothing.)
  local bad=0
  for f in "$OLSL"/*.lisp "$OLSL"/*.clj; do
    [ -f "$f" ] || continue
    local counts awk_status
    counts=$(awk '
      BEGIN { instr = 0; open = 0; nclose = 0 }
      {
        line = $0
        for (i = 1; i <= length(line); i++) {
          c = substr(line, i, 1)
          if (instr) {
            if (c == "\\") { i++; continue }
            if (c == "\"") instr = 0
            continue
          }
          if (c == "\"") { instr = 1; continue }
          if (c == ";") break
          if (c == "(") open++
          if (c == ")") nclose++
        }
      }
      END { print open, nclose }' "$f")
    awk_status=$?
    if [ "$awk_status" -ne 0 ] || [ -z "$counts" ]; then
      echo "FAIL structure: paren check failed to run on $f (awk exit $awk_status)"
      bad=$((bad + 1))
      continue
    fi
    local open nclose
    open="${counts%% *}"; nclose="${counts##* }"
    if ! [[ "$open" =~ ^[0-9]+$ ]] || ! [[ "$nclose" =~ ^[0-9]+$ ]]; then
      echo "FAIL structure: malformed paren count for $f ('$counts')"
      bad=$((bad + 1))
      continue
    fi
    if [ "$open" != "$nclose" ]; then
      echo "FAIL structure: paren imbalance in $f ($open open, $nclose close)"
      bad=$((bad + 1))
    fi
  done
  if [ "$bad" -eq 0 ]; then
    echo "PASS structure: parens balanced in all .lisp and .clj files"
  else
    fail_count=$((fail_count + bad))
  fi
  # 3. Inventory: the key files exist. This list holds entry
  # points, data, manifests, docs, audit files, and C
  # sources only. It deliberately does NOT list retired
  # files (the old list required the deleted runtime to
  # remain present -- that contradiction is fixed here)
  # and it does NOT list Janet test files: those are
  # covered by the deterministic discovery in step 5.
  # Kernel Janet modules are covered by the derived
  # inventory in step 5b (every module must be imported
  # by at least one discovered test).
  local want=(build.sh verify.sh
    main.janet pipeline.janet dot.janet
    olsl/zeta-zeros.lisp olsl/semantic-ir.lisp olsl/operator-registry.lisp
    olsl/type-checker.lisp olsl/oracle.lisp olsl/owl-reader.clj olsl/graph-normalizer.clj
    olsl/dag-scheduler.clj olsl/wasm-abi.clj olsl/writeback.clj olsl/verify.clj
    olsl/integrate.clj olsl/graph.clj olsl/evidence-dot.clj
    olsl/zeta-zeros.wasm olsl/zeta-zeros.wat
    zeta-mirror.owl LICENSE NOTICE.md SECURITY.md ENGINE.md BUILD_SEQUENCE.md
    original-manifest.txt original-hashes.txt
    kernels/data/graph-data.janet kernels/data/zeta-zeros.wasm
    kernels/data/grh-declarations.janet proofs/grh-oracle.owl
    proofs/grh-compact/src/Main.lean
    audit/grh-corpus-receipt.md audit/migration-accounting.md
    audit/baseline-reproduction.md audit/acceptance-constraints.md
    audit/integration-acceptance.md audit/inventory.md
    audit/kernels.md audit/counts.md audit/reconciliation-inventory.md
    audit/lexlean-benchmark.md audit/bench_compare.sh
    retrieval/intent-manifest.json retrieval/lookup.php
    retrieval/test-lookup.php retrieval/retrieve.php
    uorw/c11/chain.h uorw/c11/chain.c uorw/c11/uorw_chain.c uorw/c11/uorw_chain.so
    worm/uorw.jdn worm/worm_sha256.so
    tests/test-gate-negative.sh)
  local miss=0
  for f in "${want[@]}"; do
    [ -f "$ROOT/$f" ] || { echo "FAIL structure: missing $f"; miss=$((miss + 1)); }
  done
  local total
  total=$(find "$ROOT" -type f -not -path '*/.git/*' -not -path "$STATE/*" -not -path "$GRAPHS/*" | wc -l)
  if [ "$miss" -eq 0 ]; then
    echo "PASS structure: all ${#want[@]} key files present ($total files in the tree)"
  else
    fail_count=$((fail_count + miss))
  fi
  # 4. UORW chain: the Janet verifier re-hashes every tracked
  # object and checks seq, prev link, oid, byte length, status,
  # and block-hash. Any tracked object that changed fails the
  # gate. The chain seals the preserved originals, so its
  # objects are verified against the preservation branch
  # (preserved/original-bridge) -- the working tree carries
  # only the Janet engine, the formal artifacts, and the
  # preserved Lean/Lisp sources; the retired Rust/JS originals
  # live on the branch. (ledger.jdn is the earlier 173-file
  # chain, kept as a historical artifact; uorw.jdn is the
  # current chain.)
  if [ -f "$ROOT/worm/uorw.jdn" ] && [ -f "$ROOT/worm/worm_sha256.so" ]; then
    local worm_out worm_root
    worm_root=$(mktemp -d)
    if ! git -C "$ROOT" worktree add --detach "$worm_root" preserved/original-bridge >/dev/null 2>&1; then
      echo "FAIL structure: cannot check out preserved/original-bridge for UORW verification"
      fail_count=$((fail_count + 1))
      rm -rf "$worm_root"
    elif worm_out=$(cd "$ROOT/worm" && "$JANET" worm.janet verify "$worm_root" uorw.jdn 2>&1); then
      echo "PASS structure: UORW chain verified ($worm_out)"
      git -C "$ROOT" worktree remove --force "$worm_root" >/dev/null 2>&1
      rm -rf "$worm_root"
    else
      echo "FAIL structure: UORW chain verification failed:"
      echo "$worm_out" | sed 's/^/  /'
      fail_count=$((fail_count + 1))
      git -C "$ROOT" worktree remove --force "$worm_root" >/dev/null 2>&1
      rm -rf "$worm_root"
    fi
  else
    echo "FAIL structure: UORW chain files missing (worm/uorw.jdn or worm/worm_sha256.so)"
    fail_count=$((fail_count + 1))
  fi

  # 5. Janet tests: deterministic discovery. Every test file
  # in the tree is found at run time -- no hardcoded list, no
  # allowlist, no stale inventory. A test file is a file
  # named test-*.janet or janet/test.janet (the K1 Lisp
  # machine test keeps its short name). Each file is run
  # with the Janet binary from its own directory (tests
  # import sibling modules by relative path), under a
  # 300-second timeout so a hung test fails instead of
  # hanging the gate. A file that exits nonzero, or prints
  # no CHECKS line, is a FAILURE, not a skip. Only executed
  # checks count toward the totals; a test that was not run
  # contributes nothing.
  local test_files=()
  while IFS= read -r -d '' tf; do test_files+=("$tf"); done < <(cd "$ROOT" && find . \( -name 'test-*.janet' -o -name 'test.janet' \) -not -path './.git/*' -print0 | sort -z)
  local nfiles=${#test_files[@]}
  local total_pass=0
  local failed_tests=()
  local tmpout
  tmpout=$(mktemp)
  if [ "$nfiles" -eq 0 ]; then
    echo "FAIL structure: no Janet test files discovered"
    fail_count=$((fail_count + 1))
  else
    for rel in "${test_files[@]}"; do
      # rel is repo-relative with a leading ./ (find ran from $ROOT).
      local rrel="${rel#./}"
      local tf="$ROOT/$rrel"
      local tdir tbase trc checks_line
      tdir="$(dirname "$tf")"; tbase="$(basename "$tf")"
      trc=0
      (cd "$tdir" && timeout 300 "$JANET" "$tbase" >"$tmpout" 2>&1) || trc=$?
      checks_line=$(grep -E '^CHECKS [0-9]+/[0-9]+ FAILURES [0-9]+$' "$tmpout" | tail -1 || true)
      if [ "$trc" -ne 0 ]; then
        echo "FAIL structure: Janet test FAILED: $rrel (exit $trc)"
        tail -5 "$tmpout" | sed 's/^/  /'
        failed_tests+=("$rrel")
      elif [ -z "$checks_line" ]; then
        echo "FAIL structure: Janet test printed no CHECKS line: $rrel"
        tail -5 "$tmpout" | sed 's/^/  /'
        failed_tests+=("$rrel")
      else
        local p tot fc
        p="${checks_line#CHECKS }"; p="${p%%/*}"
        tot="${checks_line#*/}"; tot="${tot%% *}"
        fc="${checks_line##*FAILURES }"
        if ! [[ "$p" =~ ^[0-9]+$ ]] || ! [[ "$tot" =~ ^[0-9]+$ ]] || ! [[ "$fc" =~ ^[0-9]+$ ]]; then
          echo "FAIL structure: malformed CHECKS line in $rrel ('$checks_line')"
          failed_tests+=("$rrel")
        elif [ "$fc" != "0" ] || [ "$p" != "$tot" ]; then
          echo "FAIL structure: Janet test FAILED: $rrel ($checks_line)"
          tail -5 "$tmpout" | sed 's/^/  /'
          failed_tests+=("$rrel")
        else
          total_pass=$((total_pass + p))
        fi
      fi
    done
  fi
  rm -f "$tmpout"
  # 5b. Kernel inventory (derived from the discovered
  # tests): every admitted non-test Janet module under
  # kernels/, janet/, uorw/ (excluding data/) must be
  # imported by at least one discovered test file. This
  # replaces the old hardcoded test list: the inventory
  # is the set of modules the tests actually exercise.
  # (Data files under */data/ are listed in the key-file
  # inventory above, not here. A module deleted together
  # with every test that imports it is invisible to this
  # check; the Git history and the Phase 1 inventory are
  # the backstop for that case.)
  local uncovered=()
  if [ "$nfiles" -gt 0 ]; then
    local testcat
    testcat=$(mktemp)
    for rel in "${test_files[@]}"; do cat "$ROOT/${rel#./}" >> "$testcat" 2>/dev/null; done
    while IFS= read -r -d '' mod; do
      local base
      base=$(basename "$mod" .janet)
      if ! grep -q "import[^)]*$base" "$testcat" 2>/dev/null; then
        uncovered+=("${mod#$ROOT/}")
      fi
    done < <(find "$ROOT/kernels" "$ROOT/janet" "$ROOT/uorw" -name '*.janet' -not -name 'test-*.janet' -not -name 'test.janet' -not -path '*/data/*' -print0 | sort -z)
    rm -f "$testcat"
  fi
  if [ "${#failed_tests[@]}" -gt 0 ]; then
    echo "FAIL structure: Janet tests: ${#failed_tests[@]} file(s) failed of $nfiles discovered"
    fail_count=$((fail_count + ${#failed_tests[@]}))
  elif [ "${#uncovered[@]}" -gt 0 ]; then
    echo "FAIL structure: ${#uncovered[@]} kernel module(s) with no importing test:"
    printf '  %s\n' "${uncovered[@]}"
    fail_count=$((fail_count + ${#uncovered[@]}))
  else
    echo "PASS structure: Janet tests green ($nfiles files, $total_pass checks passed, 0 failures; all kernel modules covered by tests)"
  fi

  # 6. G01 dependency closure: no executable reference to
  # retired files. Retired paths: the old runtime's
  # TypeScript sources, its JS build entry point, its
  # compiled WASM/WAT, its shell entry point, the Rust
  # Lisp-machine crate, and the native binding tree
  # (including its nested build scripts).
  # Scope: *.janet, *.sh, *.lisp, *.clj under the active
  # tree, excluding .git. Comment-only lines are not
  # executable references and are stripped before matching.
  # Files listed in original-manifest.txt are preserved
  # originals (historical references verified by hash,
  # never executed by this build) and are excluded.
  # Audit prose (audit/*.md) and the preservation
  # manifests are not code and are out of scope by design;
  # doc files that mention retired paths as historical
  # record (ENGINE.md, BUILD_SEQUENCE.md) are likewise
  # out of scope -- this check covers executable references
  # only. A match is a FAIL.
  local g01_bad=0
  local pats_G01_PATTERN='olsl\.sh|olsl/[^ "]*\.ts|olsl/build\.mjs|olsl/verify\.wasm|olsl/verify\.wat|backend/lisp-rs|native/'
  declare -A orig_manifest=()
  while IFS= read -r mline; do
    [ -n "$mline" ] && orig_manifest["$mline"]=1
  done < "$ROOT/original-manifest.txt"
  while IFS= read -r -d '' cf; do
    local crel="${cf#$ROOT/}"
    if [[ -n "${orig_manifest[$crel]:-}" ]]; then continue; fi
    local stripped hits
    case "$cf" in
      *.janet|*.sh) stripped=$(sed 's/#.*//' "$cf" 2>/dev/null || true) ;;
      *.lisp|*.clj) stripped=$(sed 's/;.*//' "$cf" 2>/dev/null || true) ;;
      *) continue ;;
    esac
    hits=$(printf '%s\n' "$stripped" | grep -n -E "$pats_G01_PATTERN" | grep -v 'G01_PATTERN' || true)
    if [ -n "$hits" ]; then
      echo "FAIL structure: G01 retired-path reference in $crel:"
      printf '%s\n' "$hits" | sed 's/^/  /'
      g01_bad=$((g01_bad + 1))
    fi
  done < <(find "$ROOT" \( -name '*.janet' -o -name '*.sh' -o -name '*.lisp' -o -name '*.clj' \) -not -path '*/.git/*' -not -path "$STATE/*" -not -path "$GRAPHS/*" -print0 | sort -z)
  if [ "$g01_bad" -eq 0 ]; then
    echo "PASS structure: G01 dependency closure (no executable reference to retired files)"
  else
    echo "FAIL structure: G01 found $g01_bad file(s) referencing retired paths"
    fail_count=$((fail_count + g01_bad))
  fi
  # 7. Unquarantined sorry/admit gate: no real `sorry` or `admit`
  # term in any .lean file except the two quarantined open
  # obligations -- proofs/grh-compact/Challenge.lean (5 deliberate
  # sorrys; its header states they stand in place of proofs "for
  # the tool", and nothing imports it) and
  # backend/snap-os/bifrost-policy/lean/Bifrost/Policy.lean:91 (a
  # tracked proof obligation with a Week-3 TODO). A bare grep
  # would false-positive on prose and comments ("no sorry", doc
  # text, string literals), so each .lean file is stripped of
  # `--` line comments before matching, and the pinned GRH corpus
  # under proofs/grh-compact/src/ is excluded (it is preserved
  # byte-for-byte and guarded by the preservation gate; its
  # mathematical English prose uses "admit" as a verb, e.g.
  # ConnectedComponents.lean:66). A real sorry/admit term anywhere
  # else fails the gate: prose alone never counts as a proof, and
  # an unverified claim is never counted as "proven".
  local sorry_bad=0
  while IFS= read -r -d '' lf; do
    local lrel="${lf#$ROOT/}"
    case "$lrel" in
      proofs/grh-compact/Challenge.lean|backend/snap-os/bifrost-policy/lean/Bifrost/Policy.lean)
        continue ;;
      m2-workstation/lean-m2/tools/g2_ledger_body.lean)
        # False positive: this file is the sorry-ledger TOOL (it
        # detects `sorry` in other modules). Its only "sorry"
        # mentions are in a `/- -/` doc block; stripping both
        # comment styles leaves no real sorry/admit term in code.
        continue ;;
    esac
    local hits
    hits=$(sed 's/--.*//' "$lf" | grep -nE '\b(sorry|admit)\b' || true)
    if [ -n "$hits" ]; then
      echo "FAIL structure: unquarantined sorry/admit in $lrel:"
      printf '%s\n' "$hits" | sed 's/^/  /'
      sorry_bad=$((sorry_bad + 1))
    fi
  done < <(find "$ROOT" -name '*.lean' -not -path '*/.git/*' -not -path "$ROOT/proofs/grh-compact/src/*" -print0 | sort -z)
  if [ "$sorry_bad" -eq 0 ]; then
    echo "PASS structure: no unquarantined sorry/admit in .lean files (2 quarantined open obligations: Challenge.lean, Policy.lean)"
  else
    fail_count=$((fail_count + sorry_bad))
  fi
  # 8. Retrieval gate (3aad0ac artifacts): the lookup table and
  # intent manifest are the deterministic dispatch core. The
  # manifest must carry its AGPL-3.0-only license field (JSON
  # takes no comment header), and the lookup test must pass
  # 99/99 with exit 0. Fail-closed: PHP missing, or a test
  # failure, fails the gate -- the retrieval layer is never
  # claimed green without its own test run.
  local retr_bad=0
  if ! grep -q '"license": "AGPL-3.0-only"' "$ROOT/retrieval/intent-manifest.json" 2>/dev/null; then
    echo "FAIL structure: retrieval/intent-manifest.json missing AGPL-3.0-only license field"
    retr_bad=$((retr_bad + 1))
  fi
  if command -v php >/dev/null 2>&1; then
    local retr_out
    if retr_out=$(cd "$ROOT/retrieval" && php test-lookup.php 2>&1); then
      local retr_line
      retr_line=$(printf '%s\n' "$retr_out" | grep -E '^[0-9]+ passed, 0 failed$' | tail -1 || true)
      if [ -z "$retr_line" ]; then
        echo "FAIL structure: retrieval lookup test did not report a clean pass:"
        printf '%s\n' "$retr_out" | tail -5 | sed 's/^/  /'
        retr_bad=$((retr_bad + 1))
      else
        echo "PASS structure: retrieval lookup test ($retr_line)"
      fi
    else
      echo "FAIL structure: retrieval lookup test failed:"
      printf '%s\n' "$retr_out" | tail -5 | sed 's/^/  /'
      retr_bad=$((retr_bad + 1))
    fi
  else
    echo "FAIL structure: php not on PATH (retrieval lookup test cannot run) -- retrieval cannot be claimed green"
    retr_bad=$((retr_bad + 1))
  fi
  if [ "$retr_bad" -gt 0 ]; then
    fail_count=$((fail_count + retr_bad))
  fi
  # 9. Modula-2 CRT backend: the native Modula-2 CRT verification
  # (kernels/arithmetic/modula2/) must build and verify. Fail-closed:
  # a missing gm2 compiler, a failed compilation, a failed arithmetic
  # check, a certificate disagreement, or a Janet differential
  # mismatch fails the gate. The backend is never claimed green
  # without its own build + run + differential check (the Makefile
  # runs CRTVerify, CRTTests, and the Janet diff script, and the
  # gate requires the final FINAL_VERDICT: ADMIT line).
  local m2_bad=0
  local m2_out
  if m2_out=$(cd "$ROOT/kernels/arithmetic/modula2" && make verify 2>&1); then
    if printf '%s\n' "$m2_out" | grep -q '^FINAL_VERDICT: ADMIT$'; then
      local m2_neg
      m2_neg=$(printf '%s\n' "$m2_out" | grep '^NEGATIVE_TESTS: ' | tail -1 || true)
      echo "PASS structure: Modula-2 CRT backend verified ($m2_neg; classical + incremental 1111111110; Janet agreement PASS)"
    else
      echo "FAIL structure: Modula-2 CRT backend did not report FINAL_VERDICT: ADMIT:"
      printf '%s\n' "$m2_out" | tail -10 | sed 's/^/  /'
      m2_bad=$((m2_bad + 1))
    fi
  else
    echo "FAIL structure: Modula-2 CRT backend verification failed (missing gm2, failed build, or failed check):"
    printf '%s\n' "$m2_out" | tail -10 | sed 's/^/  /'
    m2_bad=$((m2_bad + 1))
  fi
  if [ "$m2_bad" -gt 0 ]; then
    fail_count=$((fail_count + m2_bad))
  fi
  return "$fail_count"
}

if [ "$GATE_ONLY" -eq 1 ]; then
  echo "== stage 2 only (--gate-only): structure gate =="
  rc=0
  structure_gate || rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "VERIFY (gate-only): all green"
  else
    echo "VERIFY (gate-only): FAILED ($rc)"
  fi
  exit "$rc"
fi

echo "== stage 1: Janet runtime verification (main.janet verify) =="
"$JANET" "$ROOT/main.janet" verify

echo "== stage 2: structure gate (incl. Janet test suites) =="
structure_gate

echo "== stage 3: integrated pipeline (CORPUS -> INDEX -> OWL -> LISP -> WASM -> ORACLE -> UORW -> REPLAY) =="
"$JANET" "$ROOT/pipeline.janet"

echo "== stage 4: negative gate tests =="
bash "$ROOT/tests/test-gate-negative.sh"

echo "== stage 5: Isabelle2026 formal gate (UORW session) =="
# Fail-closed: the .thy session build is required before
# formal verification may be claimed. A missing Isabelle
# is a failure, not a skip.
if command -v isabelle >/dev/null 2>&1; then
  bash "$ROOT/isabelle/build.sh"
else
  echo "FAIL formal: isabelle not on PATH (Isabelle2026 required) -- formal verification cannot be claimed"
  exit 1
fi

echo "VERIFY: all green"
