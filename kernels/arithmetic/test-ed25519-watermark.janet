# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-ed25519-watermark.janet —
# reference equivalence tests for K47 (Ed25519 signing +
# SHA-256 content hash, watermarking).
#
# References:
#  R1 — governance/agents/watermark.mjs: getOrCreateKey,
#       contentHash, sign, buildWatermarkBlock,
#       watermarkFile, runtimeCheckJS, run.
#  R2 — FIPS 180-4 SHA-256 vectors (empty, "abc").
#  R3 — RFC 6455 is NOT involved; the stub signer below
#       is a test double, not an Ed25519 implementation:
#       sign = SHA-256("stub-sign:" key ":" data), verify
#       recomputes it. It proves the watermark plumbing
#       (hash, sign-data string, block, truncation, skip
#       rules, verify) without claiming Ed25519 itself.
#
# Run: janet test-ed25519-watermark.janet (from
# kernels/arithmetic/).

(import ./ed25519-watermark :as w)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-contains [name haystack needle]
  (if (not (nil? (string/find needle haystack)))
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — " needle " not found in " haystack))))

# --- stub signer (R3): deterministic, known vectors ---
(defn stub-sign [priv data]
  (crypto/sha256 (string "stub-sign:" priv ":" data)))

(defn stub-verify [pub data sig]
  (= sig (crypto/sha256 (string "stub-sign:" pub ":" data))))

(def key {:private "stub-key" :public "stub-key"})
(def ts "2026-11-27T00:00:00.000Z")

(defn main [& args]
  # --- content hash is real SHA-256 (R2) ---
  (check "hash-empty"
         (w/content-hash "")
         "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
  (check "hash-abc"
         (w/content-hash "abc")
         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  # --- sign-data string (R1) ---
  (check "sign-data"
         (w/sign-data "src/foo.mjs" "ab12" ts)
         (string w/entity ":src/foo.mjs:ab12:" ts))
  # --- block lines (R1) ---
  (let [sig (string/repeat "a" 64)
        block (w/build-watermark-block "src/foo.mjs" "ab12" sig ts)]
    (check "block-lines" (length block) 10)
    (check "block-begin" (first block) "SOVEREIGN_FINGERPRINT_BEGIN")
    (check "block-entity" (get block 1) (string "  ENTITY   : " w/entity))
    (check "block-file" (get block 2) "  FILE     : foo.mjs")
    (check "block-sha" (get block 3) "  SHA256   : ab12")
    (check "block-sig-truncated" (get block 4)
           (string "  SIGNED   : " (string/repeat "a" 32) "..."))
    (check "block-ts" (get block 5) (string "  TIMESTAMP: " ts))
    (check "block-end" (last block) "SOVEREIGN_FINGERPRINT_END"))
  # --- extension handling (R1) ---
  (check "ext-mjs" (w/ext-of "src/foo.mjs") ".mjs")
  (check "ext-upper" (w/ext-of "src/FOO.TS") ".ts")
  (check "ext-none" (w/ext-of "Makefile") "")
  (check "ext-dir-dot" (w/ext-of "dir.with.dot/file") "")
  (check "ext-apl" (w/ext-of "x.apl") ".apl")
  (check "supported-js" (w/supported-ext? ".js") true)
  (check "supported-pl" (w/supported-ext? ".pl") true)
  (check "unsupported-txt" (w/supported-ext? ".txt") false)
  (check "unsupported-empty" (w/supported-ext? "") false)
  # --- watermark-file: happy path (R1) ---
  (let [content "export const x = 1;\n"
        res (w/watermark-file "src/foo.mjs" content key ts stub-sign)]
    (check "mark-not-nil" (nil? res) false)
    (check "mark-sha" (res :content-sha) (w/content-hash content))
    (check "mark-sig-full"
           (res :sig-full)
           (stub-sign "stub-key" (w/sign-data "src/foo.mjs" (w/content-hash content) ts)))
    (check "mark-sig-truncated"
           (res :sig) (string (string/slice (res :sig-full) 0 32) "..."))
    (check "mark-sig-len" (length (res :sig)) 35)
    (check-contains "mark-has-begin" (res :marked-content) "SOVEREIGN_FINGERPRINT_BEGIN")
    (check-contains "mark-has-end" (res :marked-content) "SOVEREIGN_FINGERPRINT_END")
    (check-contains "mark-has-comment" (res :marked-content) "// SOVEREIGN_FINGERPRINT_BEGIN")
    (check-contains "mark-has-guard" (res :marked-content) "SOVEREIGN RUNTIME GUARD")
    (check-contains "mark-has-original" (res :marked-content) "export const x = 1;")
    # The marked content starts with the block and ends
    # with the original content.
    (check "mark-starts-block"
           (string/has-prefix? "// SOVEREIGN_FINGERPRINT_BEGIN" (res :marked-content)) true)
    (check "mark-ends-content"
           (string/has-suffix? "export const x = 1;\n" (res :marked-content)) true)
    # --- verify (D4): the new function ---
    (check "verify-good" (w/verify-mark res stub-verify "stub-key") true)
    # Tampered content hash fails.
    (let [bad (merge res {:content-sha "00"})]
      (check "verify-bad-sha" (w/verify-mark bad stub-verify "stub-key") false))
    # Tampered signature fails.
    (let [bad (merge res {:sig-full (string/repeat "0" 64)})]
      (check "verify-bad-sig" (w/verify-mark bad stub-verify "stub-key") false))
    # Wrong key fails.
    (check "verify-wrong-key" (w/verify-mark res stub-verify "other-key") false)
    # An original-style entry with only the truncated sig
    # cannot verify (D4 / audit K47 point 6).
    (let [trunc-only {:file-path (res :file-path) :content-sha (res :content-sha)
                      :sig (res :sig) :ts (res :ts)}]
      (check "verify-trunc-only" (w/verify-mark trunc-only stub-verify "stub-key") false)))
  # --- skip rules (R1) ---
  (check "skip-unsupported"
         (w/watermark-file "notes.txt" "hello" key ts stub-sign) nil)
  (check "skip-already-marked"
         (w/watermark-file "src/a.mjs"
                           "// SOVEREIGN_FINGERPRINT_BEGIN\ncode\n"
                           key ts stub-sign) nil)
  # --- comment styles per language (R1) ---
  (let [hs (w/watermark-file "src/Main.hs" "main = pure ()\n" key ts stub-sign)]
    (check-contains "hs-comment" (hs :marked-content) "-- SOVEREIGN_FINGERPRINT_BEGIN")
    (check "hs-no-js-guard"
           (nil? (string/find "sovereignGuard" (hs :marked-content))) true))
  (let [rs (w/watermark-file "src/lib.rs" "fn main() {}\n" key ts stub-sign)]
    (check-contains "rs-comment" (rs :marked-content) "// SOVEREIGN_FINGERPRINT_BEGIN")
    (check-contains "rs-guard" (rs :marked-content) "SOVEREIGN RUNTIME GUARD"))
  (let [py (w/watermark-file "x.py" "x = 1\n" key ts stub-sign)]
    (check-contains "py-comment" (py :marked-content) "# SOVEREIGN_FINGERPRINT_BEGIN")
    (check "py-no-guard"
           (nil? (string/find "SOVEREIGN RUNTIME GUARD" (py :marked-content))) true))
  # --- batch: marks + skipped (R1 run) ---
  (let [files [{:path "a.mjs" :content "1\n"}
               {:path "b.txt" :content "2\n"}
               {:path "c.hs" :content "-- SOVEREIGN_FINGERPRINT_BEGIN\n3\n"}]
        res (w/watermark-files files key ts stub-sign)]
    (check "batch-marks" (length (res :marks)) 1)
    (check "batch-skipped" (res :skipped) ["b.txt" "c.hs"]))
  # --- collect-eligible (D6) ---
  (check "collect-eligible"
         (w/collect-eligible [{:path "a.mjs" :content ""}
                              {:path "b.txt" :content ""}
                              {:path "c.pl" :content ""}])
         [{:path "a.mjs" :content ""} {:path "c.pl" :content ""}])
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
