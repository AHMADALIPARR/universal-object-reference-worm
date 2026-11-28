# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-sha1.janet — FIPS 180-1 test vectors for the
# native Janet SHA-1 (janet/sha1.janet), plus K5 (uuid-v5).
#
# References:
#  R1 — FIPS 180-1 test vectors (the standard SHA-1 vectors).
#  R2 — the original ClojureScript (util.cljs uuid-v5), audit
#       K5. The uuid-v5 layout is verified against an
#       independent SHA-1 (the system sha1sum, used only as a
#       test oracle, never in the implementation).
#
# Run: janet test-sha1.janet   (from janet/).

(import ./sha1 :as sha1)
(import ./uuid-v5 :as u)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- FIPS 180-1 vectors (R1) ---
  (check "sha1-empty" (sha1/sha1-hex "") "da39a3ee5e6b4b0d3255bfef95601890afd80709")
  (check "sha1-abc" (sha1/sha1-hex "abc") "a9993e364706816aba3e25717850c26c9cd0d89d")
  (check "sha1-56byte" (sha1/sha1-hex "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
         "84983e441c3bd26ebaae4aa1f95129e5e54670f1")
  (check "sha1-fox" (sha1/sha1-hex "The quick brown fox jumps over the lazy dog")
         "2fd4e1c67a2d28fced849ee1bb76e7391b93eb12")
  # A multi-block message (1000 'a's = 16 blocks). The expected
  # value is from the system sha1sum (test oracle).
  (check "sha1-1000a" (sha1/sha1-hex (string/repeat "a" 1000))
         "291e9a6c66994949b57ba5e650361e98fc36b1ba")
  # --- uuid-v5 (R2) ---
  # The layout is hash[0:8]-hash[8:12]-5+hash[13:16]-hash[16:20]-
  # hash[20:32] of SHA-1("doc-id:chunk-index"). Verify it by
  # recomputing the layout from the hash directly.
  (each [docid idx] [["doc1" 0] ["doc1" 1] ["my-doc" 42] ["" 0]]
    (let [input (string docid ":" idx)
          h (sha1/sha1-hex input)
          want (string (string/slice h 0 8) "-"
                       (string/slice h 8 12) "-"
                       "5" (string/slice h 13 16) "-"
                       (string/slice h 16 20) "-"
                       (string/slice h 20 32))]
      (check (string "uuid-v5-" docid "-" idx) (u/uuid-v5 docid idx) want)))
  # Explicit oracle values (SHA-1 from the system sha1sum):
  # "doc1:0" -> 04b7b82ac1f97713132fe1fb8ce92b0ccf9e740b
  (check "uuid-v5-doc1-0" (u/uuid-v5 "doc1" 0) "04b7b82a-c1f9-5713-132f-e1fb8ce92b0c")
  # "doc1:1" -> dc133ca225341ecc805b0bda56779e4f4f9b165c
  (check "uuid-v5-doc1-1" (u/uuid-v5 "doc1" 1) "dc133ca2-2534-5ecc-805b-0bda56779e4f")
  # "my-doc:42" -> 9f6a426c39931f0ccb4cb5cb33216a926107fb0c
  (check "uuid-v5-mydoc-42" (u/uuid-v5 "my-doc" 42) "9f6a426c-3993-5f0c-cb4c-b5cb33216a92")
  # Determinism: same inputs give the same id.
  (check "uuid-v5-deterministic"
         (= (u/uuid-v5 "doc1" 0) (u/uuid-v5 "doc1" 0)) true)
  # Different index gives a different id.
  (check "uuid-v5-differs"
         (not= (u/uuid-v5 "doc1" 0) (u/uuid-v5 "doc1" 1)) true)
  # Format: 8-4-4-4-12 with a 5 in the version position.
  (let [id (u/uuid-v5 "doc1" 0)]
    (check "uuid-v5-format" (length id) 36)
    (check "uuid-v5-version" (get id 14) 53)) # 53 is ASCII "5"
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
