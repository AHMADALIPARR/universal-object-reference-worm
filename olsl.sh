#!/bin/bash
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# olsl.sh -- the headless OLSL computational engine CLI.
# (Named olsl.sh because olsl/ is the engine directory; invoke as ./olsl.sh.)
#   ./olsl.sh ingest zeta-mirror.owl
#   ./olsl.sh graph validate | topo | inspect <ID>
#   ./olsl.sh tensor inspect | export
#   ./olsl.sh compile <ID> | run <ID>
#   ./olsl.sh verify [--all]
#   ./olsl.sh spectral inspect
#   ./olsl.sh search --seed zeta|sobol --epochs N
#   ./olsl.sh compare | evidence export | replay | dot | build
#
# Every command performs its advertised computation against the real
# backend. Clojure owns graph ingestion, orchestration and scheduling;
# AssemblyScript/WASM owns numerical computation and typed memory;
# Lisp owns symbolic expressions and oracle instruction semantics.
# No JavaScript runs at runtime. Build-time tools (asc, wat2wasm,
# lower.py) are used only by `olsl.sh build`.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
OLSL="$ROOT/olsl"
STATE="$OLSL/state"
GRAPHS="$ROOT/graphs"

# --- tool resolution (PATH first, then the known local installs) ---
resolve_wasmtime() {
  if command -v wasmtime >/dev/null 2>&1; then command -v wasmtime; return 0; fi
  if [ -x "$HOME/workspace/.tools/wasmtime/wasmtime" ]; then
    echo "$HOME/workspace/.tools/wasmtime/wasmtime"; return 0
  fi
  echo "olsl: wasmtime not found (need wasmtime on PATH or in ~/.tools/wasmtime)" >&2
  return 1
}
resolve_java() {
  if command -v java >/dev/null 2>&1; then command -v java; return 0; fi
  local j="$HOME/workspace/.tools/java/jdk-21.0.13.1+2-jre/bin/java"
  if [ -x "$j" ]; then echo "$j"; return 0; fi
  echo "olsl: java not found (need a JRE 21 on PATH or in ~/.tools/java)" >&2
  return 1
}
resolve_clj_cp() {
  if [ -n "${CLJ_CP:-}" ]; then echo "$CLJ_CP"; return 0; fi
  if [ -f /usr/share/java/clojure.jar ]; then
    echo "/usr/share/java/clojure.jar"; return 0
  fi
  local base="$HOME/workspace/.tools/clojure/usr/share/java"
  if [ -f "$base/clojure-1.11.1.jar" ]; then
    echo "$base/clojure-1.11.1.jar:$base/spec.alpha.jar:$base/core.specs.alpha.jar"
    return 0
  fi
  echo "olsl: clojure jars not found (need /usr/share/java/clojure.jar or ~/.tools/clojure)" >&2
  return 1
}
resolve_dot() {
  if command -v dot >/dev/null 2>&1; then command -v dot; return 0; fi
  local d="$HOME/workspace/.tools/graphviz/usr/bin/dot"
  if [ -x "$d" ]; then echo "$d"; return 0; fi
  echo "olsl: dot (graphviz) not found (need graphviz on PATH or in ~/.tools/graphviz)" >&2
  return 1
}
resolve_janet() {
  if command -v janet >/dev/null 2>&1; then command -v janet; return 0; fi
  local j="$HOME/workspace/.tools/janet-src/build/janet"
  if [ -x "$j" ]; then echo "$j"; return 0; fi
  echo "olsl: janet not found (need janet on PATH or in ~/.tools/janet-src)" >&2
  return 1
}
WASMTIME="$(resolve_wasmtime)" || exit 1
JAVA="$(resolve_java)" || exit 1
CLJ_CP="$(resolve_clj_cp)" || exit 1
DOT="$(resolve_dot)" || exit 1
JANET="$(resolve_janet)" || exit 1
# The extracted graphviz carries its own libs beside the binary.
if [[ "$DOT" == *".tools/graphviz"* ]]; then
  export LD_LIBRARY_PATH="$HOME/workspace/.tools/graphviz/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  # The plugin config (config6a) is generated once by `dot -c`; without
  # it the svg device is not recognized.
  if [ ! -f "$HOME/workspace/.tools/graphviz/usr/lib/x86_64-linux-gnu/graphviz/config6a" ]; then
    "$DOT" -c 2>/dev/null || true
  fi
fi
ENGINE="$OLSL/verify.wasm"

clj() { "$JAVA" -cp "$CLJ_CP" clojure.main "$@"; }
wasm() { "$WASMTIME" run "$ENGINE" "$@"; }

fail() { echo "olsl: $*" >&2; exit 1; }

# --- structure gate: the structural assertions that cannot run
# inside WASM (no filesystem there). Headers, paren balance, inventory.
structure_gate() {
  local fail_count=0
  echo "== structure gate =="
  # 0. Preservation: the 999 original bridge files are byte-identical
  # to the authoritative HEAD (6a631b18). They are an immutable
  # reference and are exempt from the header check below; a missing
  # file or a hash mismatch fails the gate. Manifests:
  # original-manifest.txt (paths), original-hashes.txt (SHA-256).
  local pmiss=0 pbad=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    local want="${line%%  *}" rel="${line#*  }"
    if [ ! -f "$ROOT/$rel" ]; then pmiss=$((pmiss + 1)); continue; fi
    local got
    got=$(sha256sum "$ROOT/$rel" | cut -d' ' -f1)
    [ "$got" = "$want" ] || pbad=$((pbad + 1))
  done < "$ROOT/original-hashes.txt"
  if [ "$pmiss" -eq 0 ] && [ "$pbad" -eq 0 ]; then
    echo "PASS structure: all 999 original files preserved byte-identical"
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
      */LICENSE|*.owl|*.wasm|*.wat|*.json|*.edn|*.dot|*.svg|*.txt|*/Cargo.lock|*.gyp|*.so|*.jdn)
        # Data, generated, binary, or comment-less formats that take no header.
        # (Cargo.lock is generated by Cargo; .gyp is JSON, which has no
        # comments. README/BUILD_SEQUENCE carry the notice in text.)
        skipped=$((skipped + 1)); continue;;
    esac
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
  # 3. Inventory: the key files exist.
  local want=(olsl.sh build.sh verify.sh olsl/engine.ts olsl/lisp.ts olsl/crt.ts olsl/graph.ts
    olsl/wasi.ts olsl/zeta-zeros.lisp olsl/semantic-ir.lisp olsl/operator-registry.lisp
    olsl/type-checker.lisp olsl/oracle.lisp olsl/owl-reader.clj olsl/graph-normalizer.clj
    olsl/dag-scheduler.clj olsl/wasm-abi.clj olsl/writeback.clj olsl/verify.clj
    olsl/integrate.clj olsl/graph.clj olsl/evidence-dot.clj olsl/build.mjs
    olsl/zeta-zeros.wasm olsl/verify.wasm zeta-mirror.owl LICENSE ENGINE.md
    original-manifest.txt original-hashes.txt
    kernels/arithmetic/crt.janet kernels/arithmetic/test-crt.janet
    kernels/runtime/graph.janet kernels/runtime/test-graph.janet
    kernels/lowering/xml.janet kernels/lowering/owl-lower.janet
    kernels/lowering/wasm-build.janet kernels/lowering/test-lowering.janet
    kernels/data/graph-data.janet kernels/data/zeta-zeros.wasm
    tests/test-gate-negative.sh audit/migration-accounting.md
    audit/baseline-reproduction.md)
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
  # gate. (ledger.jdn is the earlier 173-file chain, kept as a
  # historical artifact; uorw.jdn is the current chain.)
  if [ -f "$ROOT/worm/uorw.jdn" ] && [ -f "$ROOT/worm/worm_sha256.so" ]; then
    local worm_out
    if worm_out=$(cd "$ROOT/worm" && "$JANET" worm.janet verify .. uorw.jdn 2>&1); then
      echo "PASS structure: UORW chain verified ($worm_out)"
    else
      echo "FAIL structure: UORW chain verification failed:"
      echo "$worm_out" | sed 's/^/  /'
      fail_count=$((fail_count + 1))
    fi
  else
    echo "FAIL structure: UORW chain files missing (worm/uorw.jdn or worm/worm_sha256.so)"
    fail_count=$((fail_count + 1))
  fi

  # 5. Janet synthesis: the native Janet equivalence tests (K1
  # Lisp machine, 37 checks; K2 resonance, 36 checks; K3
  # chunking, 13 checks; K4 dedup, 17 checks; K5 SHA-1/uuid,
  # 16 checks; K6 SHA-256, 10 checks; K7 embedding, 19
  # checks; K8 ONNX embedding, 13 checks; K9 Qdrant search,
  # 25 checks) plus the kernels/ native Janet tests (CRT
  # oracle, 35 checks; graph/SCC/topo/search, 87 checks;
  # lowering/XML/WASM, 40 checks) must pass. A failing test
  # fails the gate.
  if [ -f "$ROOT/janet/test.janet" ] && [ -f "$ROOT/janet/test-resonance.janet" ] && [ -f "$ROOT/janet/test-chunking.janet" ] && [ -f "$ROOT/janet/test-dedup.janet" ] && [ -f "$ROOT/janet/test-sha1.janet" ] && [ -f "$ROOT/janet/test-sha256.janet" ] && [ -f "$ROOT/janet/test-embedding.janet" ] && [ -f "$ROOT/janet/test-onnx-embedding.janet" ] && [ -f "$ROOT/janet/test-qdrant-search.janet" ] && [ -f "$ROOT/kernels/arithmetic/test-crt.janet" ] && [ -f "$ROOT/kernels/runtime/test-graph.janet" ] && [ -f "$ROOT/kernels/lowering/test-lowering.janet" ]; then
    local janet_out janet_out2 janet_out3 janet_out4 janet_out5 janet_out6 janet_out7 janet_out8 janet_out9 kern_out kern_out2 kern_out3
    if janet_out=$(cd "$ROOT/janet" && "$JANET" test.janet 2>&1) \
       && janet_out2=$(cd "$ROOT/janet" && "$JANET" test-resonance.janet 2>&1) \
       && janet_out3=$(cd "$ROOT/janet" && "$JANET" test-chunking.janet 2>&1) \
       && janet_out4=$(cd "$ROOT/janet" && "$JANET" test-dedup.janet 2>&1) \
       && janet_out5=$(cd "$ROOT/janet" && "$JANET" test-sha1.janet 2>&1) \
       && janet_out6=$(cd "$ROOT/janet" && "$JANET" test-sha256.janet 2>&1) \
       && janet_out7=$(cd "$ROOT/janet" && "$JANET" test-embedding.janet 2>&1) \
       && janet_out8=$(cd "$ROOT/janet" && "$JANET" test-onnx-embedding.janet 2>&1) \
       && janet_out9=$(cd "$ROOT/janet" && "$JANET" test-qdrant-search.janet 2>&1) \
       && kern_out=$(cd "$ROOT/kernels/arithmetic" && "$JANET" test-crt.janet 2>&1) \
       && kern_out2=$(cd "$ROOT/kernels/runtime" && "$JANET" test-graph.janet 2>&1) \
       && kern_out3=$(cd "$ROOT/kernels/lowering" && "$JANET" test-lowering.janet 2>&1); then
      echo "PASS structure: Janet synthesis tests green ($(echo "$janet_out" | tail -1); $(echo "$janet_out2" | tail -1); $(echo "$janet_out3" | tail -1); $(echo "$janet_out4" | tail -1); $(echo "$janet_out5" | tail -1); $(echo "$janet_out6" | tail -1); $(echo "$janet_out7" | tail -1); $(echo "$janet_out8" | tail -1); $(echo "$janet_out9" | tail -1); kernels: $(echo "$kern_out" | tail -1); $(echo "$kern_out2" | tail -1); $(echo "$kern_out3" | tail -1))"
    else
      echo "FAIL structure: Janet synthesis tests failed:"
      echo "$janet_out" | sed 's/^/  /'
      echo "$janet_out2" | sed 's/^/  /'
      echo "$janet_out3" | sed 's/^/  /'
      echo "$janet_out4" | sed 's/^/  /'
      echo "$janet_out5" | sed 's/^/  /'
      echo "$janet_out6" | sed 's/^/  /'
      echo "$janet_out7" | sed 's/^/  /'
      echo "$janet_out8" | sed 's/^/  /'
      echo "$janet_out9" | sed 's/^/  /'
      echo "$kern_out" | sed 's/^/  /'
      echo "$kern_out2" | sed 's/^/  /'
      echo "$kern_out3" | sed 's/^/  /'
      fail_count=$((fail_count + 1))
    fi
  else
    echo "FAIL structure: Janet synthesis tests missing (janet/test*.janet or kernels/*/test-*.janet)"
    fail_count=$((fail_count + 1))
  fi
  return "$fail_count"
}

cmd_build() { "$ROOT/build.sh"; }

cmd_ingest() {
  local owl="${1:-$ROOT/zeta-mirror.owl}"
  [ -f "$owl" ] || fail "no such file: $owl"
  clj "$OLSL/graph.clj" ingest
}

cmd_graph() {
  case "${1:-}" in
    validate) clj "$OLSL/graph.clj" validate ;;
    topo) clj "$OLSL/graph.clj" topo ;;
    inspect)
      [ -n "${2:-}" ] || fail "usage: olsl graph inspect <ID>"
      clj "$OLSL/graph.clj" inspect "$2" ;;
    *) fail "usage: olsl graph validate|topo|inspect <ID>" ;;
  esac
}

cmd_tensor() {
  case "${1:-}" in
    inspect) wasm tensor ;;
    export)
      mkdir -p "$STATE"
      wasm tensor-export > "$STATE/tensors.edn"
      echo "tensor export: $STATE/tensors.edn"
      wc -l < "$STATE/tensors.edn" | xargs echo "lines:"
      ;;
    *) fail "usage: olsl tensor inspect|export" ;;
  esac
}

cmd_compile() {
  local id="${1:-}"
  [ -n "$id" ] || fail "usage: olsl compile <ID>"
  local out rc
  out=$(wasm compile "$id" 2>&1); rc=$?
  printf '%s\n' "$out"
  if printf '%s' "$out" | grep -q "no lowered IR program"; then
    echo "olsl: $id has no lowered IR program (only ZM-02 has one)" >&2
    return 1
  fi
  return "$rc"
}

cmd_run() {
  local id="${1:-}"
  [ -n "$id" ] || fail "usage: olsl run <ID>"
  local out rc
  out=$(wasm run "$id" 2>&1); rc=$?
  printf '%s\n' "$out"
  if printf '%s' "$out" | grep -q "no oracle implemented"; then
    echo "olsl: no oracle implemented for $id; conjecture retained as unresolved" >&2
    return 1
  fi
  return "$rc"
}

cmd_verify() {
  if [ "${1:-}" = "--all" ]; then
    echo "== AS engine verify =="
    wasm verify || return 1
    structure_gate || return 1
    echo "== Clojure verify (16 checks) =="
    clj "$OLSL/verify.clj" || return 1
    echo "== oracle integration (12 checks) =="
    cmd_evidence_export || return 1
    echo "VERIFY --all: all green"
  else
    wasm verify
  fi
}

cmd_spectral() {
  case "${1:-}" in
    inspect) wasm spectral ;;
    *) fail "usage: olsl spectral inspect" ;;
  esac
}

cmd_search() {
  local seed="zeta" epochs="12"
  while [ $# -gt 0 ]; do
    case "$1" in
      --seed) seed="$2"; shift 2 ;;
      --epochs) epochs="$2"; shift 2 ;;
      *) fail "usage: olsl search --seed zeta|sobol --epochs N" ;;
    esac
  done
  case "$seed" in zeta|sobol) ;; *) fail "seed must be zeta or sobol" ;; esac
  wasm search "$seed" "$epochs"
}

cmd_compare() { wasm compare; }

cmd_evidence_export() {
  echo "== independent oracle (AS native i64) =="
  local out
  out=$(wasm run ZM-02 2>&1) || { printf '%s\n' "$out"; return 1; }
  printf '%s\n' "$out"
  printf '%s' "$out" | grep -q "independent verdict PASS" \
    || fail "independent oracle did not pass"
  printf '%s' "$out" | grep -q "result 1111111110" \
    || fail "independent oracle result is not 1111111110"
  local compiler_hash wasm_hash input_hash
  compiler_hash=$(sha256sum "$OLSL/build.mjs" | cut -d' ' -f1)
  wasm_hash=$(sha256sum "$OLSL/zeta-zeros.wasm" | cut -d' ' -f1)
  input_hash=$(printf '%s' 'ZM-02:123456789+987654321 mod 948892238557 moduli 977x983x991x997' \
    | sha256sum | cut -d' ' -f1)
  {
    echo "; Copyright (C) 2026 AHMADALIPARR"
    echo "; SPDX-License-Identifier: AGPL-3.0-only"
    printf '{:candidate-id :ZM-02 :compiler-hash "%s" :wasm-module-hash "%s" :input-hash "%s" :result 1111111110 :tolerance 0 :verdict :pass}\n' \
      "$compiler_hash" "$wasm_hash" "$input_hash"
  } > "$OLSL/receipt.edn"
  echo "receipt: $OLSL/receipt.edn"
  echo "== writeback (Clojure, on a copy only) =="
  (cd "$OLSL" && clj "$OLSL/integrate.clj") || return 1
  echo "== evidence DOT =="
  mkdir -p "$GRAPHS"
  clj "$OLSL/evidence-dot.clj" > "$GRAPHS/evidence.dot"
  "$DOT" -Tsvg "$GRAPHS/evidence.dot" -o "$GRAPHS/evidence.svg" || return 1
  echo "evidence: $GRAPHS/evidence.dot + $GRAPHS/evidence.svg"
}

cmd_replay() { wasm replay; }

cmd_dot() {
  mkdir -p "$GRAPHS"
  local out
  out=$(wasm dot 2>&1) || { printf '%s\n' "$out"; return 1; }
  local name="" file=""
  while IFS= read -r line; do
    case "$line" in
      "=== DOT "*)
        name="${line#=== DOT }"
        name="${name% ===}"
        file="$GRAPHS/$name.dot"
        : > "$file"
        ;;
      # The engine appends a TIME/MEMORY footer after the last graph;
      # it is a run measurement, not DOT, so it is not written to a file.
      "TIME "*)
        ;;
      *)
        [ -n "$file" ] && printf '%s\n' "$line" >> "$file"
        ;;
    esac
  done <<EOF
$out
EOF
  clj "$OLSL/evidence-dot.clj" > "$GRAPHS/evidence.dot"
  local n=0
  for f in "$GRAPHS"/*.dot; do
    "$DOT" -Tsvg "$f" -o "${f%.dot}.svg" || fail "graphviz failed on $f"
    n=$((n + 1))
  done
  echo "dot: $n graphs in $GRAPHS (DOT + SVG)"
  ls "$GRAPHS"
}

usage() {
  cat <<'EOF'
usage: olsl.sh <command> [args]
  build
  ingest [zeta-mirror.owl]
  graph validate | topo | inspect <ID>
  tensor inspect | export
  compile <ID> | run <ID>
  verify [--all]
  spectral inspect
  search --seed zeta|sobol --epochs N
  compare | evidence export | replay | dot
EOF
  exit 2
}

case "${1:-}" in
  build) cmd_build ;;
  ingest) shift; cmd_ingest "$@" ;;
  graph) shift; cmd_graph "$@" ;;
  tensor) shift; cmd_tensor "$@" ;;
  compile) shift; cmd_compile "$@" ;;
  run) shift; cmd_run "$@" ;;
  verify) shift; cmd_verify "$@" ;;
  spectral) shift; cmd_spectral "$@" ;;
  search) shift; cmd_search "$@" ;;
  compare) cmd_compare ;;
  evidence) shift; [ "${1:-}" = "export" ] || fail "usage: olsl evidence export"; cmd_evidence_export ;;
  replay) cmd_replay ;;
  dot) cmd_dot ;;
  *) usage ;;
esac
