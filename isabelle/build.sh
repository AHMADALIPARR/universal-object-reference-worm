#!/bin/sh
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# build.sh -- build the UORW Isabelle2026 session.
#
# Usage: ./isabelle/build.sh
#   Runs from the repository root (or anywhere; it resolves its own dir).
#   Requires `isabelle` (Isabelle2026) on PATH.
#   Exit 0 exactly when every .thy theory in the UORW session is checked
#   by the Isabelle kernel. Any failure (including a `sorry`, `oops`, or
#   unproved lemma) makes the build fail.
#
# The session uses the prebuilt HOL heap from the Isabelle bundle; it does
# not rebuild HOL. On a small machine, pass -j1 (default here) to keep
# memory use down.

set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(dirname -- "$DIR")

if ! command -v isabelle >/dev/null 2>&1; then
  echo "isabelle: not found on PATH (Isabelle2026 required)" >&2
  echo "Install: tar -xzf Isabelle2026_linux.tar.gz, then add Isabelle2026/bin to PATH." >&2
  exit 1
fi

# Fail-closed: a stale heap or a changed theory must be rebuilt, never skipped.
isabelle build -d "$DIR" -j1 UORW
