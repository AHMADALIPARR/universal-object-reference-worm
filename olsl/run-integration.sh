#!/usr/bin/env bash
# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
#
# run-integration.sh -- The single end-to-end oracle integration driver.
#   1. node oracle-receipt.mjs runs the independent CRT oracle for ZM-02
#      and writes the verification receipt (receipt.edn).
#   2. java clojure.main integrate.clj reads that receipt, appends it to
#      a COPY of the ontology with the writeback, and re-reads the copy
#      to prove the status triple and the receipt triples landed.
# The original zeta-mirror.owl is never written. Exit 0 only when both
# halves pass. Run from olsl/: ./run-integration.sh
set -euo pipefail
cd "$(dirname "$0")"
node oracle-receipt.mjs
java -cp /usr/share/java/clojure.jar clojure.main integrate.clj
echo "INTEGRATION: oracle verdict -> receipt -> writeback -- ALL GREEN"
