#!/bin/bash
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# build.sh -- build the OLSL engine from source. Run from the repo root.
#   ./build.sh
#
# Steps (all build-time; nothing here runs at engine runtime):
#   1. lower.py regenerates the typed data (graph-data.ts, lisp-sources.ts,
#      zeros-bytes.ts) from zeta-mirror.owl, olsl/*.lisp and the committed
#      zeta-zeros.wasm.
#   2. asc compiles olsl/engine.ts to olsl/verify.wat (+ a raw .wasm).
#   3. The env.abort import is replaced by a local stub: AssemblyScript
#      imports env.abort for fatal runtime errors, but wasmtime does not
#      provide it. The stub calls proc_exit(98) instead. Abort is only
#      reached on a fatal runtime error; a passing run never calls it.
#      (The replacement is a mechanical, exact-string edit of the .wat,
#      asserted to match exactly once.)
#   4. wat2wasm assembles the patched .wat into olsl/verify.wasm.
#   5. node olsl/build.mjs rebuilds zeta-zeros.wasm from the defparameter
#      and the rebuild must be byte-identical to the committed module.
#
# Tools (build-time only): python3 (stdlib only), asc (npm, scratch),
# wat2wasm (wabt), node. Runtime needs only wasmtime + java/clojure.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
ASC="$HOME/workspace/.scratch/zeta-as/node_modules/.bin/asc"
WAT2WASM="$HOME/workspace/.tools/wabt/bin/wat2wasm"

echo "== lower: OWL + Lisp + zeros -> olsl/*.ts =="
python3 "$HOME/workspace/.scratch/zeta/lower.py"

echo "== asc: engine.ts -> verify.wat =="
cd "$ROOT/olsl"
"$ASC" engine.ts --outFile verify.wasm --textFile verify.wat \
  --initialMemory 32 --maximumMemory 256 --runtime stub --optimize

echo "== patch: env.abort import -> local stub =="
python3 - "$ROOT/olsl/verify.wat" <<'PYEOF'
import sys
path = sys.argv[1]
lines = open(path).read().split("\n")
old = ' (import "env" "abort" (func $~lib/builtins/abort (param i32 i32 i32 i32)))'
assert lines.count(old) == 1, f"expected exactly 1 abort import, found {lines.count(old)}"
lines.remove(old)
# Imports must precede all definitions: put the stub after the last import.
last_import = max(i for i, l in enumerate(lines) if l.strip().startswith("(import "))
stub = ' (func $~lib/builtins/abort (param i32 i32 i32 i32) (call $wasi/proc_exit (i32.const 98)))'
lines.insert(last_import + 1, stub)
open(path, "w").write("\n".join(lines))
print("patched 1 abort import -> local stub after the imports")
PYEOF

echo "== wat2wasm: verify.wat -> verify.wasm =="
"$WAT2WASM" verify.wat -o verify.wasm
ls -l verify.wasm verify.wat

echo "== zeros: rebuild and compare =="
node build.mjs
echo "build OK"
