# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: restore(dump(w)) = w for every well-formed world, and any stage failure returns {:error ...} instead of a partial world.

# kernels/memory/world-restore.janet — K22: Defensive
# restore, 5-stage validation.
#
# Native Janet synthesis of the original:
#   src/snapkitty/lisp/dump/restore.cljs (62 lines)
#     stage-1-parse-untrusted / stage-2-validate-structure /
#     stage-3-validate-content / stage-4-verify-integrity /
#     stage-5-publish-world / restore
# See audit/kernels.md K22.
#
# Contracts: (restore dump-value) -> world map with keys
# :format-version :generation :symbol-table :object-store
# :environment-chain :code-registry :machine-state
# :mutation-journal :capability-registry :root-set, or
# {:error <message>} when any stage fails. The five stages
# run in order: 1 parse, 2 structure, 3 content, 4
# integrity, 5 publish. All exceptions are caught into
# {:error …}.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. PINNED wire format, shared with K21. The original's
#      stage 1 parses byte offsets out of a byte string
#      (magic from bytes 0-4, parseInt of 2-char
#      substrings for version/endianness) and its stage 3
#      runs JSON.parse on the same bytes, while the
#      serializer never produces that byte layout — so no
#      valid dump from the serializer can pass restore as
#      written (audit K22 point 12). The Janet restore
#      takes the K21 dump value {:header … :sections […]}
#      directly: stage 1 validates the header map's shape
#      and fields instead of byte offsets. The stage
#      boundaries (parse → structure → content → integrity
#      → publish) are the portable design; the byte offsets
#      are not.
#  D2. The header carries :payload-digest and
#      :world-generation into stage 4/5. In the original,
#      stage 1 extracts only magic/version/endianness, so
#      (:payload-digest header) is nil in stage 4 and
#      (:world-generation header) is nil in stage 5 — the
#      digest can never match and the published generation
#      is always nil. The Janet stage 1 returns the full
#      header, so both fields exist.
#  D3. Stage 4 uses the SAME payload encoding as the
#      serializer (K21's sections-payload: concatenation
#      of the canonical section encodings) and reuses
#      janet/sha256-digest.janet's stage-4-verify-integrity
#      (K6). This is the fix that makes the round-trip
#      verify: the original hashes the stringification of
#      the sections VECTOR in stage 4 while the serializer
#      hashes the CONCATENATION (audit K6 point 12). The
#      defect is asserted explicitly in the test via
#      legacy-sections-payload — a bracketed, space-joined
#      vector print in the style of CLJS (str sections) —
#      whose digest differs from the serializer's, and
#      whose verification of a serializer digest throws
#      "Stage 4: Digest mismatch". The defect is not
#      hidden; the corrected stage 4 is.
#  D4. Stage 3 checks the section COUNT (9) as well as
#      nil sections. The original's stage 5 uses (nth
#      sections 8), which throws on short sections in
#      CLJS; Janet indexing returns nil instead of
#      throwing, so the length check moves into stage 3
#      ("Stage 3: Wrong section count") to preserve the
#      throw-on-short-sections behavior.
#  D5. Stage 5 keeps the original's section mapping
#      exactly, including its skip: machine-state comes
#      from index 5 (section 6), not index 4 (section 5).
#      The two are identical in every K21 dump (D2 of the
#      serializer), so the mapping is equivalent — but it
#      is the original's mapping, not a renumbering.

(import ./world-serializer :as ser)
(import ../../janet/sha256-digest :as digest)

(defn stage-1-parse-untrusted [dump-value]
  # Parse the header (no world yet, untrusted data). The
  # wire format is the K21 dump value (D1).
  (when (not (or (struct? dump-value) (table? dump-value)))
    (error "Stage 1: Parse failed"))
  (let [header (get dump-value :header)
        sections (get dump-value :sections)]
    (when (or (nil? header) (nil? sections)
              (not (or (struct? header) (table? header)))
              (nil? (get header :magic))
              (nil? (get header :format-version))
              (nil? (get header :endianness-marker))
              (nil? (get header :payload-digest))
              (nil? (get header :world-generation)))
      (error "Stage 1: Parse failed"))
    header))

(defn stage-2-validate-structure [parsed]
  # Check magic and version.
  (when (not= (get parsed :magic) "LISP")
    (error "Stage 2: Invalid magic"))
  (when (not= (get parsed :format-version) 256)
    (error "Stage 2: Unsupported version"))
  true)

(defn stage-3-validate-content [sections]
  # Verify every section is present and non-nil (D4).
  (when (not (or (tuple? sections) (array? sections)))
    (error "Stage 3: Wrong section count"))
  (when (not= (length sections) 9)
    (error "Stage 3: Wrong section count"))
  (each section sections
    (when (nil? section)
      (error "Stage 3: Nil section")))
  true)

(defn stage-4-verify-integrity [payload expected-digest]
  # Recompute SHA-256 and compare (K6's helper, D3).
  (digest/stage-4-verify-integrity payload expected-digest))

(defn legacy-sections-payload [sections]
  # The ORIGINAL stage-4 encoding (D3): the stringification
  # of the sections vector, bracketed and space-joined in
  # the style of CLJS (str sections). This is what the
  # original restore hashes — and it can never match the
  # serializer's concatenation digest. Kept so the defect
  # stays asserted, not hidden.
  (string "[" (string/join (map ser/canonical sections) " ") "]"))

(defn stage-5-publish-world [header sections]
  # Only after all 4 stages pass. Mapping per the original
  # (D5): machine-state from index 5.
  {:format-version (get header :format-version)
   :generation (get header :world-generation)
   :symbol-table (get sections 0)
   :object-store (get sections 1)
   :environment-chain (get sections 2)
   :code-registry (get sections 3)
   :machine-state (get sections 5)
   :mutation-journal (get sections 6)
   :capability-registry (get sections 7)
   :root-set (get sections 8)})

(defn restore [dump-value]
  # Defensive restore with complete validation. Any stage
  # failure lands in {:error …}.
  (try
    (let [header (stage-1-parse-untrusted dump-value)]
      (stage-2-validate-structure header)
      (let [sections (get dump-value :sections)]
        (stage-3-validate-content sections)
        (stage-4-verify-integrity
          (ser/sections-payload sections)
          (get header :payload-digest))
        (stage-5-publish-world header sections)))
    ([e] {:error (string e)})))
