#!/usr/bin/env bash
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# bench_compare.sh — deterministic benchmark: compute churn, deletion rate,
# doc/fixture-vs-source split, and top-10 most-touched files directly from
# raw git history. No GitHub API, no cached /stats/contributors endpoint.
#
# Usage:
#   sh audit/bench_compare.sh /path/to/repo [label]
#
# Run against a local clone of zeta-mirror / UORW (3aad0ac) and a local clone
# of lexlean (8d3ab0a5). Requires gawk (asorti). On this host, invoke with
# gawk explicitly if `awk` is mawk.
set -euo pipefail

REPO_PATH="${1:?Usage: $0 /path/to/repo [label]}"
LABEL="${2:-$(basename "$REPO_PATH")}"

git -C "$REPO_PATH" rev-parse --verify HEAD >/dev/null

echo "=== BENCHMARK: $LABEL ==="
echo "HEAD: $(git -C "$REPO_PATH" rev-parse --short HEAD)"
echo "Total commits (HEAD): $(git -C "$REPO_PATH" rev-list --count HEAD)"
echo "First-parent commits: $(git -C "$REPO_PATH" rev-list --first-parent --count HEAD)"

git -C "$REPO_PATH" log --numstat --pretty=format:"COMMIT %H %an <%ae>" | awk '
  /^COMMIT / { next }
  NF == 3 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ {
    add += $1; del += $2;
    # Flag generated/expected/doc/workflow paths vs proof/code paths
    if ($3 ~ /\.(md|toml|json|txt|yml|yaml)$/ || $3 ~ /(expected|fixtures|workflow)/) {
      gen_add += $1; gen_del += $2; gen_files[$3]++
    } else {
      src_add += $1; src_del += $2; src_files[$3]++
    }
    touches[$3]++
  }
  END {
    net = add - del;
    churn = (net > 0) ? (add + del) / net : 0;
    del_rate = (add > 0) ? (del * 100.0) / add : 0;
    printf "Gross Added: %d | Gross Deleted: %d | Net Lines: %d\n", add, del, net;
    printf "Deletion Rate (del/add): %.2f%% | Churn Ratio ((add+del)/net): %.2f\n", del_rate, churn;
    printf "Doc/Fixture/CI Added: %d / Del: %d | Non-Doc/Non-Fixture Added: %d / Del: %d\n", gen_add, gen_del, src_add, src_del;
    n = asorti(touches, sorted_files, "@val_num_desc");
    print "--- Top 10 Most-Touched Files ---";
    for (i = 1; i <= (n < 10 ? n : 10); i++) {
      f = sorted_files[i];
      printf "  %4d  %s\n", touches[f], f;
    }
  }
'
