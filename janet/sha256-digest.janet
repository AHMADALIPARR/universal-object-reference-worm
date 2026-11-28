# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: sha256 is deterministic (same input always yields the same 256-bit hex digest) and stage-4-verify-integrity passes exactly when the recomputed digest equals the expected digest.

# janet/sha256-digest.janet — K6: SHA-256 digest helpers.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/mcp/util.cljs (sha256)
#   src/snapkitty/lisp/dump/serializer.cljs
#     (compute-payload-digest)
#   src/snapkitty/lisp/dump/restore.cljs
#     (stage-4-verify-integrity)
# See audit/kernels.md K6 and janet/README.md for the
# per-function record.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. SHA-256 comes from the repo's own native module
#      (worm/worm_sha256.so — the same module the UORW chain
#      uses). This Janet build has no `crypto` module, so
#      there is no built-in sha256 to use; the repo's own
#      module is the correct dependency, not an external one.
#  D2. The round-trip is BROKEN as written (audit K6 point
#      12), and the Janet version does not hide it. The
#      serializer hashes the CONCATENATION of the nine
#      sections, `(str s1 s2 ... s9)`. The restore hashes the
#      stringification of the sections VECTOR, `(str
#      sections)`, which prints with brackets and separators.
#      Those are different strings, so the digests can never
#      match. The functions below are translated faithfully;
#      a caller that wants the round-trip to verify must use
#      the SAME payload encoding on both sides. The test
#      asserts the mismatch explicitly (both digests are
#      computed, and they differ), rather than pretending the
#      round-trip works.

(import ../worm/worm_sha256 :as crypto)

(defn sha256 [data]
  # SHA-256 of a string, lowercase hex. The original also
  # accepts a Buffer; the Janet version takes a string (the
  # call sites pass strings).
  (crypto/sha256 (if (string? data) data (string data))))

(defn compute-payload-digest [payload]
  # SHA-256 of the payload string.
  (sha256 payload))

(defn stage-4-verify-integrity [payload expected-digest]
  # Recompute SHA-256 and compare. Throws on mismatch.
  (let [computed (sha256 payload)]
    (if (not= computed expected-digest)
      (error "Stage 4: Digest mismatch"))
    true))
