# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-blake3.janet — reference equivalence
# tests for the pure-Janet BLAKE3 (kernels/arithmetic/blake3.janet).
#
# References:
#  R1 — the OFFICIAL BLAKE3 test vectors
#       (BLAKE3-team/BLAKE3 test_vectors/test_vectors.json):
#       each case's input is the repeating byte sequence
#       0, 1, 2, ..., 249, 250, 0, 1, ... of the given length;
#       the expected value below is the first 32 bytes (first
#       64 hex chars) of the case's "hash" output. Cases cover
#       the empty input, single-block, block boundaries (63 /
#       64 / 65), chunk boundaries (1023 / 1024 / 1025) and
#       multi-chunk trees (2048 / 2049 / 4096 / 8192).
#  R2 — the task vectors: empty input ->
#       af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262
#       (identical to the R1 length-0 case) and "abc".
#       DISCREPANCY (verified, 2026-11-28): the task-supplied
#       "abc" digest
#       6437b3ac38465133ffb63b75273a8db5489bcaab46d8b9b3ba1f5b3b1f6a5f1e
#       is WRONG in bytes 16..31. The committed WASM artifact
#       itself (native/pkg/skclisp_crypto_wasm_bg.wasm — the
#       compiled blake3 crate, run under node) returns
#       6437b3ac38465133ffb63b75273a8db548c558465d79db03fd359c6cd5bd9d85
#       for "abc", which is exactly what this implementation
#       computes; the first 16 bytes agree, the last 16 do
#       not. The WASM oracle agrees with this implementation
#       on every length below, and the R1 vectors agree too,
#       so the implementation follows the crate and the
#       official vectors, and the task string is recorded here
#       as incorrect rather than asserted. The test asserts the
#       crate-confirmed value.
#
# The Rust crate was never compiled on this host (no
# cargo/rustc); there is no in-repo known-answer test for
# blake3_hash (audit K88 point 12: the Rust test only asserts
# length 32). The vectors above are the verification, and the
# committed WASM was used as a second oracle for every case
# (see the "abc" note above).
#
# Run: janet test-blake3.janet   (from kernels/arithmetic/).

(import ./blake3 :as b)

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

(defn pattern-input
  "The official-vector input: bytes 0..250 repeating, length n."
  [n]
  (let [buf @""]
    (for i 0 n (buffer/push-byte buf (mod i 251)))
    (string buf)))

(defn main [& args]
  # --- R2 task vectors ---
  (check "empty" (b/blake3-hex "") "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262")
  (check "abc" (b/blake3-hex "abc") "6437b3ac38465133ffb63b75273a8db548c558465d79db03fd359c6cd5bd9d85")
  # --- R1 official vectors (first 32 bytes; values confirmed
  #     against the committed WASM oracle as well) ---
  (check "len-0" (b/blake3-hex (pattern-input 0)) "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262")
  (check "len-1" (b/blake3-hex (pattern-input 1)) "2d3adedff11b61f14c886e35afa036736dcd87a74d27b5c1510225d0f592e213")
  (check "len-2" (b/blake3-hex (pattern-input 2)) "7b7015bb92cf0b318037702a6cdd81dee41224f734684c2c122cd6359cb1ee63")
  (check "len-3" (b/blake3-hex (pattern-input 3)) "e1be4d7a8ab5560aa4199eea339849ba8e293d55ca0a81006726d184519e647f")
  (check "len-63" (b/blake3-hex (pattern-input 63)) "e9bc37a594daad83be9470df7f7b3798297c3d834ce80ba85d6e207627b7db7b")
  (check "len-64" (b/blake3-hex (pattern-input 64)) "4eed7141ea4a5cd4b788606bd23f46e212af9cacebacdc7d1f4c6dc7f2511b98")
  (check "len-65" (b/blake3-hex (pattern-input 65)) "de1e5fa0be70df6d2be8fffd0e99ceaa8eb6e8c93a63f2d8d1c30ecb6b263dee")
  (check "len-127" (b/blake3-hex (pattern-input 127)) "d81293fda863f008c09e92fc382a81f5a0b4a1251cba1634016a0f86a6bd640d")
  (check "len-128" (b/blake3-hex (pattern-input 128)) "f17e570564b26578c33bb7f44643f539624b05df1a76c81f30acd548c44b45ef")
  (check "len-129" (b/blake3-hex (pattern-input 129)) "683aaae9f3c5ba37eaaf072aed0f9e30bac0865137bae68b1fde4ca2aebdcb12")
  (check "len-1023" (b/blake3-hex (pattern-input 1023)) "10108970eeda3eb932baac1428c7a2163b0e924c9a9e25b35bba72b28f70bd11")
  (check "len-1024" (b/blake3-hex (pattern-input 1024)) "42214739f095a406f3fc83deb889744ac00df831c10daa55189b5d121c855af7")
  (check "len-1025" (b/blake3-hex (pattern-input 1025)) "d00278ae47eb27b34faecf67b4fe263f82d5412916c1ffd97c8cb7fb814b8444")
  (check "len-2048" (b/blake3-hex (pattern-input 2048)) "e776b6028c7cd22a4d0ba182a8bf62205d2ef576467e838ed6f2529b85fba24a")
  (check "len-2049" (b/blake3-hex (pattern-input 2049)) "5f4d72f40d7a5f82b15ca2b2e44b1de3c2ef86c426c95c1af0b6879522563030")
  (check "len-3072" (b/blake3-hex (pattern-input 3072)) "b98cb0ff3623be03326b373de6b9095218513e64f1ee2edd2525c7ad1e5cffd2")
  (check "len-4096" (b/blake3-hex (pattern-input 4096)) "015094013f57a5277b59d8475c0501042c0b642e531b0a1c8f58d2163229e969")
  (check "len-8192" (b/blake3-hex (pattern-input 8192)) "aae792484c8efe4f19e2ca7d371d8c467ffb10748d8a5a1ae579948f718a2a63")
  # --- shape / determinism / helpers ---
  (check "digest-len" (length (b/blake3 "test payload")) 32)
  (check "deterministic" (b/blake3 "test payload") (b/blake3 "test payload"))
  (check "differs" (not= (b/blake3 "test payload") (b/blake3 "test payloae")) true)
  (check "hex-roundtrip" (b/hex->bytes (b/bytes->hex "abc")) "abc")
  (check "hex-empty" (b/bytes->hex "") "")
  (check "blake3-matches-hex" (b/bytes->hex (b/blake3 "abc")) (b/blake3-hex "abc"))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
