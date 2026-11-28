# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-blake3-verify-prod.janet — tests for K91.
#
# Original: native/digest-verifier-prod.asm (blake3_verify),
#   real verification via libblake3. The Janet version uses
#   the pure-Janet K88 hash and the prod's early-exit compare
#   shape. Tests prove accept/reject/wrong-length, and prove
#   EQUIVALENCE with K89 (the WASM variant): identical
#   verdicts on every shared vector, so the two variants may
#   be consolidated (same contract, same results; only the
#   compare loop's exit timing differs, which is unobservable
#   in the verdict).
#
# Run: janet test-blake3-verify-prod.janet   (from kernels/arithmetic/).

(import ./blake3 :as b3)
(import ./blake3-verify :as w)
(import ./blake3-verify-prod :as p)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn flip-byte [digest i]
  (let [b (string/bytes digest)
        buf @""]
    (for j 0 32
      (buffer/push-byte buf (if (= j i) (bxor (get b j) 255) (get b j))))
    (string buf)))

(defn main [& args]
  (let [payload "test payload"
        digest (b3/blake3 payload)]
    (check "accept" (p/verify-blake3-prod payload digest)
           {:valid true :error-code 0})
    (check "reject-first-byte" (p/verify-blake3-prod payload (flip-byte digest 0))
           {:valid false :error-code 1})
    (check "reject-last-byte" (p/verify-blake3-prod payload (flip-byte digest 31))
           {:valid false :error-code 1})
    (check "reject-empty-payload" (p/verify-blake3-prod "" digest)
           {:valid false :error-code 2})
    (check "reject-empty-digest" (p/verify-blake3-prod payload "")
           {:valid false :error-code 2})
    (check "reject-digest-31" (p/verify-blake3-prod payload (string/slice digest 0 31))
           {:valid false :error-code 2})
    (check "reject-digest-33" (p/verify-blake3-prod payload (string digest "x"))
           {:valid false :error-code 2})
    # --- equivalence with K89 on shared vectors ---
    (check "equiv-accept" (p/verify-blake3-prod payload digest)
           (w/verify-blake3 payload digest))
    (check "equiv-reject" (p/verify-blake3-prod payload (flip-byte digest 17))
           (w/verify-blake3 payload (flip-byte digest 17)))
    (check "equiv-empty" (p/verify-blake3-prod "" digest)
           (w/verify-blake3 "" digest))
    (check "equiv-short" (p/verify-blake3-prod payload (string/slice digest 0 5))
           (w/verify-blake3 payload (string/slice digest 0 5)))
    (check "equiv-abc" (p/verify-blake3-prod "abc" (b3/blake3 "abc"))
           (w/verify-blake3 "abc" (b3/blake3 "abc")))
    # --- the prod evidence is recorded ---
    (check "evidence-file" [(p/prod-evidence :branch) (p/prod-evidence :dir) (p/prod-evidence :file)] ["preserved/original-bridge" "native" "digest-verifier-prod.asm"])
    (check "evidence-defects" (length (p/prod-evidence :defects)) 4))
  (print (string/format "CHECKS %d/%d FAILURES %d" passed (+ passed failed) failed))
  (os/exit (if (= failed 0) 0 1)))
