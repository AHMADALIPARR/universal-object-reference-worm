#!/bin/sh
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# Re-run every Alloy 6 check in proofs/formal/alloy/ and print the
# SAT (counterexample found) / UNSAT (no counterexample within scope)
# verdict per command. Requires Temurin JRE 21 at
# ~/workspace/.tools/java/jdk-21.0.13.1+2-jre/bin/java and the Alloy
# 6.2.0 jar at ~/workspace/.tools/alloy/org.alloytools.alloy.dist.jar
# (sha256 6b8c1cb5bc93bedfc7c61435c4e1ab6e688a242dc702a394628d9a9801edb78d).
# Outputs go under /tmp/alloy-rerun/<model>/ (XML solutions + receipt.json);
# nothing is written into the repo. Exit status is 0 only if every
# Alloy invocation itself succeeds (a SAT counterexample is a successful
# run, not a failure).
set -eu
JAVA="${JAVA:-$HOME/workspace/.tools/java/jdk-21.0.13.1+2-jre/bin/java}"
JAR="${ALLOY_JAR:-$HOME/workspace/.tools/alloy/org.alloytools.alloy.dist.jar}"
DIR="$(dirname "$0")"
OUT="${ALLOY_OUT:-/tmp/alloy-rerun}"
[ -x "$JAVA" ] || { echo "missing java: $JAVA" >&2; exit 1; }
[ -f "$JAR" ] || { echo "missing Alloy jar: $JAR" >&2; exit 1; }
for model in lexlean-fca-lattice lexlean-architecture lexlean-search; do
  echo "=== $model ==="
  rm -rf "$OUT/$model"
  "$JAVA" -jar "$JAR" exec -c "*" -t xml -o "$OUT/$model" "$DIR/$model.als"
done
echo "done: solutions + receipt.json under $OUT"
