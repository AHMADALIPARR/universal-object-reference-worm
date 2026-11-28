#!/bin/bash
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# build.sh -- build the native Janet computational system.
# Run from the repo root: ./build.sh
#
# This is the ONLY maintained build entry point. The old
# AssemblyScript/Python/Node build (lower.py, asc, wat2wasm,
# node build.mjs) is retired; the native/build*.sh scripts
# under native/ are preserved originals, not maintained entry
# points, and are never invoked by this build.
#
# Steps (all Janet, no Python, no Node, no TypeScript):
#   1. Lower the OWL ontology to Janet data
#      (kernels/lowering/owl-lower.janet): reads
#      zeta-mirror.owl, emits kernels/data/graph-data.janet.
#   2. Build the zeta-zeros WASM module
#      (kernels/lowering/wasm-build.janet): reads the
#      defparameter from olsl/zeta-zeros.lisp, emits
#      kernels/data/zeta-zeros.wasm (215 bytes, sha256
#      79387f5e...) and kernels/data/zeta-zeros.wat.
#   3. Verify the generated data parses back to the same
#      values (the lowering test suite).
#
# Tools (build-time only): janet (1.43.1). Runtime needs
# only janet. No Python, no Node, no asc, no wat2wasm.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
JANET="${JANET:-$HOME/workspace/.tools/janet-src/build/janet}"

if [ ! -x "$JANET" ]; then
  echo "ERROR: janet not found at $JANET (set JANET to override)"
  exit 1
fi

echo "== lower: OWL -> kernels/data/graph-data.janet =="
cd "$ROOT/kernels/lowering"
"$JANET" owl-lower.janet

echo "== wasm: defparameter -> kernels/data/zeta-zeros.wasm =="
"$JANET" wasm-build.janet

echo "== test: lowering suite =="
"$JANET" test-lowering.janet

echo "build OK"
