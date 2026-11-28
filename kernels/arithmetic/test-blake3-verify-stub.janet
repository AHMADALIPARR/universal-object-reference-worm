# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-blake3-verify-stub.janet — tests for K90.
#
# The original (native/digest-verifier.asm blake3_verify) is a
# STUB that always passes: no hash, no comparison. This file
# proves the Janet implementation is REAL verification and
# that it REJECTS exactly the digests the stub would have
# accepted (via the stub-verdict model, which is documentation
# only — never a verifier).
#
# Run: janet test-blake3-verify-stub.janet   (from kernels/arithmetic/).

(import ./blake3 :as b3)
(import ./blake3-verify-stub :as s)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn flip-first [digest]
  (let [b (string/bytes digest)
        buf @""]
    (for i 0 32
      (buffer/push-byte buf (if (= i 0) (bxor (get b i) 255) (get b i))))
    (string buf)))

(defn main [& args]
  (let [payload "test payload"
        digest (b3/blake3 payload)
        bad (flip-first digest)]
    # --- the real implementation ---
    (check "real-accept" (s/verify-blake3-stub payload digest)
           {:valid true :error-code 0})
    (check "real-reject-bad" (s/verify-blake3-stub payload bad)
           {:valid false :error-code 1})
    (check "real-reject-empty-payload" (s/verify-blake3-stub "" digest)
           {:valid false :error-code 2})
    (check "real-reject-short-digest" (s/verify-blake3-stub payload (string/slice digest 0 16))
           {:valid false :error-code 2})
    # --- the stub model accepts what the real one rejects ---
    (check "stub-accepts-bad" (s/stub-verdict payload (length payload) bad)
           {:valid true :error-code 0})
    (check "stub-accepts-garbage" (s/stub-verdict payload (length payload) (string/repeat "z" 32))
           {:valid true :error-code 0})
    (check "stub-rejects-zero-len" (s/stub-verdict payload 0 digest)
           {:valid false :error-code 2})
    (check "stub-rejects-null-digest" (s/stub-verdict payload (length payload) nil)
           {:valid false :error-code 2})
    # --- the stub's null-payload hole, modeled exactly ---
    (check "stub-null-payload-passes" (s/stub-verdict nil 12 digest)
           {:valid true :error-code 0})
    # --- the evidence is present and cites the stub lines ---
    (check "evidence-file" [(s/stub-evidence :branch) (s/stub-evidence :dir) (s/stub-evidence :file)] ["preserved/original-bridge" "native" "digest-verifier.asm"])
    (check "evidence-symbol" (s/stub-evidence :symbol) "blake3_verify")
    (check "evidence-defect" (s/stub-evidence :defect)
           "always passes: no hash computed, no comparison performed")
    (check "evidence-lines" (length (s/stub-evidence :lines)) 6))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
