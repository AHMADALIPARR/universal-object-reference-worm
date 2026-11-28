# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# replay.janet -- UORW v1 deterministic replay.
#
# Re-reads chain.bin from scratch and recomputes every
# entry hash in order. Identical canonical inputs must
# produce identical digests: replay is identical only
# when the recomputed chain is byte-identical (the same
# entry hashes in the same order) to the stored chain.
# Any mismatch is listed with its sequence and reason.

(import ./uorw :as u)
(import ./ledger :as led)
(import ./canonical :as can)

(defn replay [dir]
  # Returns {:objects N :head <hex> :replayed true
  # :identical bool :mismatches [{:sequence N :reason ...}]}.
  (let [stored (led/read-chain dir)
        cid (u/chain-id)
        recomputed @[]
        mismatches @[]
        expected-prev u/zero-hash]
    (var prev expected-prev)
    (each rec stored
      (let [s (get rec :sequence)
            kind (u/kind-code (get rec :kind))
            pd (can/payload-digest (get rec :payload))
            eh (u/entry-hash cid s kind
                             (can/hex->bytes (get rec :prev-hash))
                             (can/hex->bytes pd))]
        (array/push recomputed eh)
        (when (not= pd (get rec :payload-hash))
          (array/push mismatches {:sequence s :reason "recomputed payload-hash differs"}))
        (when (not= eh (get rec :entry-hash))
          (array/push mismatches {:sequence s :reason "recomputed entry-hash differs"}))
        (when (not= (get rec :prev-hash) prev)
          (array/push mismatches {:sequence s :reason "prev-hash link broken"}))
        (set prev (get rec :entry-hash))))
    (let [stored-hashes (map (fn [r] (get r :entry-hash)) stored)]
      {:objects (length stored)
       :head (if (> (length stored) 0) (get (last stored) :entry-hash) u/zero-hash)
       :replayed true
       :identical (and (= (length mismatches) 0)
                       (= (tuple ;recomputed) (tuple ;stored-hashes)))
       :mismatches (tuple ;mismatches)})))
