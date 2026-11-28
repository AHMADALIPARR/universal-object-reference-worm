# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/uuid-v5.janet — K5: SHA-1 deterministic UUID-v5-style
# IDs.
#
# Native Janet synthesis of the original ClojureScript:
#   src/doomsun/solarium/util.cljs (uuid-v5)
# See audit/kernels.md K5 and janet/README.md for the
# per-function record.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. SHA-1 is implemented natively in janet/sha1.janet.
#      Janet's crypto module has no sha1, so the hash is a
#      pure-Janet FIPS 180-1 implementation, verified against
#      the standard test vectors (see test-sha1.janet).
#  D2. Not RFC 4122 v5. The original says so itself: no
#      namespace, no variant bits, the version nibble is
#      forced to 5. The Janet version keeps the exact same
#      layout (hash[0:8]-hash[8:12]-5+hash[13:16]-hash[16:20]-
#      hash[20:32]) and the same non-RFC status.

(import ./sha1 :as sha1)

(defn uuid-v5 [doc-id chunk-index]
  (let [input (string doc-id ":" chunk-index)
        hash (sha1/sha1-hex input)]
    (string (string/slice hash 0 8) "-"
            (string/slice hash 8 12) "-"
            "5" (string/slice hash 13 16) "-"
            (string/slice hash 16 20) "-"
            (string/slice hash 20 32))))
