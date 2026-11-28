# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# janet/test-sha256.janet — reference equivalence tests for
# K6 (SHA-256 digest helpers).
#
# References:
#  R1 — the FIPS 180-4 SHA-256 test vectors (the standard
#       vectors; the repo's worm_sha256 module already passes
#       all three through its Janet binding).
#  R2 — the original ClojureScript (mcp/util.cljs sha256,
#       serializer compute-payload-digest, restore
#       stage-4-verify-integrity), audit K6. The round-trip
#       break is asserted explicitly (D2): the serializer
#       encoding and the restore encoding give different
#       digests for the same sections.
#
# Run: janet test-sha256.janet   (from janet/).

(import ./sha256-digest :as d)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn main [& args]
  # --- FIPS 180-4 vectors (R1) ---
  (check "sha256-empty" (d/sha256 "")
         "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
  (check "sha256-abc" (d/sha256 "abc")
         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  (check "sha256-56byte" (d/sha256 "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
         "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
  # --- compute-payload-digest is sha256 of the payload (R2) ---
  (check "digest-eq-sha256"
         (d/compute-payload-digest "hello")
         (d/sha256 "hello"))
  # --- stage-4-verify-integrity (R2) ---
  (check "stage4-match"
         (d/stage-4-verify-integrity "hello" (d/sha256 "hello")) true)
  (check-err "stage4-mismatch"
             (fn [] (d/stage-4-verify-integrity "hello" (d/sha256 "world")))
             "Stage 4: Digest mismatch")
  # --- D2: the round-trip break, asserted explicitly ---
  # The serializer hashes the concatenation of the sections;
  # the restore hashes the stringification of the sections
  # vector. Same sections, different strings, different
  # digests — so the round-trip as written cannot verify.
  (let [s1 "alpha" s2 "beta" s3 "gamma"
        concat-payload (string s1 s2 s3)
        vector-payload (string [s1 s2 s3])]
    (check "roundtrip-encodings-differ"
           (not= concat-payload vector-payload) true)
    (check "roundtrip-digests-differ"
           (not= (d/compute-payload-digest concat-payload)
                 (d/compute-payload-digest vector-payload)) true)
    # And the restore-style verify of a serializer digest
    # fails, as it must.
    (check-err "roundtrip-verify-fails"
               (fn [] (d/stage-4-verify-integrity
                        vector-payload
                        (d/compute-payload-digest concat-payload)))
               "Stage 4: Digest mismatch")
    # With the SAME encoding on both sides, it verifies.
    (check "same-encoding-verifies"
           (d/stage-4-verify-integrity
             concat-payload
             (d/compute-payload-digest concat-payload)) true))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
