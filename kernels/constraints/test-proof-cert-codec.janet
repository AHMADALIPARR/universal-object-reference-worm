# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-proof-cert-codec.janet — K118 tests.
#
# References:
#  R1 — lean-formalization/skclisp/Skclisp/ProofCertificate.lean
#       (185 lines): the 157-byte layout, isValid,
#       serialize/deserialize, base64, validate_against_bytecode,
#       verify_proof_hash, verify_signature, TheoremCoverage.
#  R2 — kernels/arithmetic/ed25519-verify.janet (K92):
#       RFC 8032 verification used by verify-signature;
#       RFC 8032 test vector 2 is the positive control.
#  R3 — kernels/arithmetic/blake3.janet (K88): the proof-hash
#       function used by compute-proof-hash.
#  R4 — kernels/arithmetic/proof-cert-wasm.janet (K98): the
#       same 157-byte layout from the Rust side; the
#       comparison section proves where the two readers agree
#       and documents each difference exactly.
#
# Run: janet test-proof-cert-codec.janet (from kernels/constraints/).

(import ./proof-cert-codec :as pc)
(import ../arithmetic/blake3 :as blake)
(import ../arithmetic/ed25519-verify :as ed)
(import ../arithmetic/proof-cert-wasm :as k98)
(import ../memory/world-construction :as wc)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f substr]
  (let [res (try (do (f) nil) ([e] (string e)))]
    (if (and res (string/find substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed)
          (print "FAIL " name " — got " res ", want error containing " substr)))))

# RFC 8032 test vector 2 (also K92's positive control).
(def rfc-msg "\x72")
(def rfc-pk (ed/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
(def rfc-sig (ed/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"))

(defn make-cert [&opt overrides]
  # A valid certificate; overrides is a struct of fields to
  # replace (merged last-wins — non-nil values only, since
  # structs drop nil keys).
  (let [base {:theorem-id 1
              :proof-hash (blake/blake3 "proof-term")
              :theorems-covered 0x000F
              :machine-state-invariants 0x0007
              :cranelift-backend "x86_64"
              :optimization-level 2
              :signature rfc-sig
              :public-key rfc-pk}]
    (pc/make-proof-certificate
      (get (or overrides {}) :theorem-id (base :theorem-id))
      (get (or overrides {}) :proof-hash (base :proof-hash))
      (get (or overrides {}) :theorems-covered (base :theorems-covered))
      (get (or overrides {}) :machine-state-invariants (base :machine-state-invariants))
      (get (or overrides {}) :cranelift-backend (base :cranelift-backend))
      (get (or overrides {}) :optimization-level (base :optimization-level))
      (get (or overrides {}) :signature (base :signature))
      (get (or overrides {}) :public-key (base :public-key)))))

(defn main [& args]
  # --- exact 157-byte layout (field offsets, sizes) ---
  (let [cert (pc/make-proof-certificate
               0x0001 (string (buffer/new-filled 32 0xAB))
               0x0000000B 0x00000007 "x86_64" 2
               (string (buffer/new-filled 64 0xCD))
               (string (buffer/new-filled 32 0xEF)))
        bytes (pc/serialize cert)]
    (check "layout-size" (length bytes) 157)
    (check "layout-theorem-id" (string/slice bytes 0 4) "\x01\x00\x00\x00")
    (check "layout-proof-hash" (string/slice bytes 4 36)
           (string (buffer/new-filled 32 0xAB)))
    (check "layout-covered" (string/slice bytes 36 40) "\x0B\x00\x00\x00")
    (check "layout-invariants" (string/slice bytes 40 44) "\x07\x00\x00\x00")
    (check "layout-backend" (string/slice bytes 44 50) "x86_64")
    (check "layout-backend-pad" (string/slice bytes 50 60)
           (string (buffer/new-filled 10 0)))
    (check "layout-opt" (get bytes 60) 2)
    (check "layout-signature" (string/slice bytes 61 125)
           (string (buffer/new-filled 64 0xCD)))
    (check "layout-public-key" (string/slice bytes 125 157)
           (string (buffer/new-filled 32 0xEF))))
  # Little-endian u32s (D8): a theorem id with high bytes.
  (let [cert (make-cert {:theorem-id 0x00000B0A})
        bytes (pc/serialize cert)]
    (check "layout-le-u32" (string/slice bytes 0 4) "\x0A\x0B\x00\x00"))
  # aarch64 backend (7 chars, 9 NULs of padding).
  (let [cert (make-cert {:cranelift-backend "aarch64"})
        bytes (pc/serialize cert)]
    (check "layout-aarch64" (string/slice bytes 44 51) "aarch64")
    (check "layout-aarch64-pad" (string/slice bytes 51 60)
           (string (buffer/new-filled 9 0)))
    (check "valid-aarch64" (pc/valid? cert) true))
  # A 16-byte backend fits exactly; 17 bytes errors.
  (let [cert (make-cert {:cranelift-backend "1234567890123456"})]
    (check "layout-backend-16" (length (pc/serialize cert)) 157))
  (check-err "serialize-backend-too-long"
             (fn [] (pc/serialize (make-cert {:cranelift-backend "12345678901234567"})))
             "longer than 16 bytes")
  (check-err "serialize-short-hash"
             (fn [] (pc/serialize (make-cert {:proof-hash "short"})))
             "proof-hash must be 32 bytes")
  (check-err "serialize-short-sig"
             (fn [] (pc/serialize (make-cert {:signature "short"})))
             "signature must be 64 bytes")
  (check-err "serialize-short-pk"
             (fn [] (pc/serialize (make-cert {:public-key "short"})))
             "public-key must be 32 bytes")

  # --- encode/decode round-trip ---
  (let [cert (make-cert)
        rt (pc/deserialize (pc/serialize cert))]
    (check "roundtrip" (deep= rt cert) true)
    (check "roundtrip-theorem-id" (rt :theorem-id) 1)
    (check "roundtrip-backend" (rt :cranelift-backend) "x86_64")
    (check "roundtrip-opt" (rt :optimization-level) 2)
    (check "roundtrip-hash" (rt :proof-hash) (blake/blake3 "proof-term")))
  (check "deserialize-short" (pc/deserialize (string (buffer/new-filled 156 0))) nil)
  (check "deserialize-long" (pc/deserialize (string (buffer/new-filled 158 0))) nil)
  (check "deserialize-empty" (pc/deserialize "") nil)
  # A 157-byte zero buffer deserializes (D10: no magic) but
  # is not valid (covered = 0, backend = "").
  (let [cert (pc/deserialize (string (buffer/new-filled 157 0)))]
    (check "deserialize-zeros-not-nil" (nil? cert) false)
    (check "deserialize-zeros-invalid" (pc/valid? cert) false))

  # --- isValid (D6) ---
  (check "valid-good" (pc/valid? (make-cert)) true)
  (check "valid-short-hash"
         (pc/valid? (make-cert {:proof-hash (string (buffer/new-filled 31 0))})) false)
  (check "valid-short-sig"
         (pc/valid? (make-cert {:signature (string (buffer/new-filled 63 0))})) false)
  (check "valid-short-pk"
         (pc/valid? (make-cert {:public-key (string (buffer/new-filled 31 0))})) false)
  (check "valid-covered-zero" (pc/valid? (make-cert {:theorems-covered 0})) false)
  (check "valid-backend-wasm32"
         (pc/valid? (make-cert {:cranelift-backend "wasm32"})) false)
  (check "valid-backend-riscv"
         (pc/valid? (make-cert {:cranelift-backend "riscv"})) false)
  (check "valid-opt-3" (pc/valid? (make-cert {:optimization-level 3})) false)
  (check "valid-opt-neg" (pc/valid? (make-cert {:optimization-level -1})) false)
  (check "valid-opt-0" (pc/valid? (make-cert {:optimization-level 0})) true)
  # D6: Lean's isValid does NOT check the theorem-id range.
  (check "valid-theorem-id-999" (pc/valid? (make-cert {:theorem-id 999})) true)
  (check "valid-theorem-id-0" (pc/valid? (make-cert {:theorem-id 0})) true)

  # --- base64 (D2): RFC 4648 vectors + round-trip ---
  (check "b64-empty" (pc/base64-encode "") "")
  (check "b64-f" (pc/base64-encode "f") "Zg==")
  (check "b64-fo" (pc/base64-encode "fo") "Zm8=")
  (check "b64-foo" (pc/base64-encode "foo") "Zm9v")
  (check "b64-foob" (pc/base64-encode "foob") "Zm9vYg==")
  (check "b64-fooba" (pc/base64-encode "fooba") "Zm9vYmE=")
  (check "b64-foobar" (pc/base64-encode "foobar") "Zm9vYmFy")
  (check "b64-decode-foo" (pc/base64-decode "Zm9v") "foo")
  (check "b64-decode-foobar" (pc/base64-decode "Zm9vYmFy") "foobar")
  (check "b64-decode-padded" (pc/base64-decode "Zg==") "f")
  (check "b64-decode-bad-length" (pc/base64-decode "Zg") nil)
  (check "b64-decode-bad-char" (pc/base64-decode "****") nil)
  (check "b64-decode-bad-pad" (pc/base64-decode "Zg=A") nil)
  (check "b64-decode-bad-pad2" (pc/base64-decode "Zm=v") nil)
  (check "b64-roundtrip-bytes"
         (pc/base64-decode (pc/base64-encode "\x00\x01\x02\xfe\xff")) "\x00\x01\x02\xfe\xff")
  (let [cert (make-cert)
        s (pc/to-base64-string cert)
        rt (pc/from-base64-string s)]
    (check "b64-cert-roundtrip" (deep= rt cert) true)
    (check "b64-cert-length" (length s) 212)) # ceil(157/3)*4 = 212
  (check "b64-from-garbage" (pc/from-base64-string "not!base64") nil)
  (check "b64-from-short" (pc/from-base64-string (pc/base64-encode "short")) nil)

  # --- theorem coverage (D5, D11) ---
  (let [cert (make-cert {:theorems-covered 0x0001})]
    (check "covered-t01" (pc/is-covered? cert 0x0001) true)
    (check "covered-t02-false" (pc/is-covered? cert 0x0002) false)
    # D11: the IDs are masks, not bit positions — covering
    # only T01 also "covers" T03/T05/T09/T11 by the mask test.
    (check "covered-t03-overlap" (pc/is-covered? cert 0x0003) true)
    (check "covered-t05-overlap" (pc/is-covered? cert 0x0005) true)
    (check "covered-t09-overlap" (pc/is-covered? cert 0x0009) true)
    (check "covered-t11-overlap" (pc/is-covered? cert 0x000B) true)
    (check "covered-list-t01-only"
           (pc/covered-theorems cert)
           ["T01_StepDeterminism" "T03_ExecutableStepCompleteness"
            "T09_ReplayDeterminism" "T11_GenerationMonotonicity"])
    # D5: T05/T06 never appear in covered-theorems — even
    # with every bit set, the list has exactly the source's
    # 8 entries.
    (check "covered-list-all-8"
           (pc/covered-theorems (make-cert {:theorems-covered 0xFFFF}))
           ["T01_StepDeterminism" "T02_ExecutableStepSoundness"
            "T03_ExecutableStepCompleteness" "T04_WellFormedStatePreservation"
            "T08_MutationJournalCompleteness" "T09_ReplayDeterminism"
            "T10_RollbackSoundness" "T11_GenerationMonotonicity"]))
  (let [cert (make-cert {:theorems-covered 0x000F})]
    # 0x000F = bits 0-3: every one of the 8 ids overlaps it.
    (check "covered-list-0x000F"
           (pc/covered-theorems cert)
           ["T01_StepDeterminism" "T02_ExecutableStepSoundness"
            "T03_ExecutableStepCompleteness" "T04_WellFormedStatePreservation"
            "T08_MutationJournalCompleteness" "T09_ReplayDeterminism"
            "T10_RollbackSoundness" "T11_GenerationMonotonicity"]))
  (let [cert (make-cert {:theorems-covered 0x0004})]
    # Bit 2 only: T04 (id 0x0004) is covered; T03 (id 0x0003)
    # is NOT, because 0x0004 & 0x0003 = 0.
    (check "covered-bit2-t03-false" (pc/is-covered? cert 0x0003) false)
    (check "covered-bit2-t04-true" (pc/is-covered? cert 0x0004) true)
    (check "covered-list-bit2"
           (pc/covered-theorems cert) ["T04_WellFormedStatePreservation"]))
  (check "theorem-ids-t07-absent" (get pc/theorem-ids :T07) nil)
  (check "theorem-ids-t01" (pc/theorem-ids :T01) 1)
  (check "theorem-ids-t11" (pc/theorem-ids :T11) 11)

  # --- verify-proof-hash / compute-proof-hash ---
  (check "verify-hash-ok"
         (pc/verify-proof-hash (blake/blake3 "x") (blake/blake3 "x")) true)
  (check "verify-hash-diff"
         (pc/verify-proof-hash (blake/blake3 "x") (blake/blake3 "y")) false)
  (check "verify-hash-short"
         (pc/verify-proof-hash "short" (blake/blake3 "x")) false)
  (check "compute-proof-hash"
         (pc/compute-proof-hash "proof-term") (blake/blake3 "proof-term"))
  (check "compute-proof-hash-len" (length (pc/compute-proof-hash "")) 32)

  # --- verify-signature (D3): RFC 8032 vector 2 ---
  (let [cert (make-cert)]
    (check "verify-sig-rfc" (pc/verify-signature cert rfc-msg) true)
    (check "verify-sig-wrong-msg" (pc/verify-signature cert "\x73") false)
    (check "verify-sig-empty-msg" (pc/verify-signature cert "") false)
    (check "signed-message-len" (length (pc/signed-message cert)) 61)
    (check "signed-message-prefix"
           (pc/signed-message cert)
           (string/slice (pc/serialize cert) 0 61)))
  (let [bad-sig (string (string/slice rfc-sig 0 63)
                        (string (buffer/new-filled 1
                                 (if (= (get rfc-sig 63) 0) 1 0))))
        cert (make-cert {:signature bad-sig})]
    (check "verify-sig-tampered" (pc/verify-signature cert rfc-msg) false))
  (let [bad-pk (string (string/slice rfc-pk 0 31)
                       (string (buffer/new-filled 1
                                (if (= (get rfc-pk 31) 0) 1 0))))
        cert (make-cert {:public-key bad-pk})]
    (check "verify-sig-bad-pk" (pc/verify-signature cert rfc-msg) false))

  # --- validate-against-bytecode (D4) ---
  (let [all-covered (make-cert {:theorems-covered 0xFFFF
                                :machine-state-invariants 0x0007})
        bc [(wc/make-instruction :push 1) (wc/make-instruction :halt)]]
    (check "validate-bc-ok" (pc/validate-against-bytecode all-covered bc) true)
    (check "validate-bc-empty" (pc/validate-against-bytecode all-covered []) true))
  (let [t01-only (make-cert {:theorems-covered 0x0001
                             :machine-state-invariants 0x0007})]
    (check "validate-bc-push-only"
           (pc/validate-against-bytecode
             t01-only [(wc/make-instruction :push 1)]) true)
    (check "validate-bc-halt-missing-t02"
           (pc/validate-against-bytecode
             t01-only [(wc/make-instruction :halt)]) false)
    # D11: T01's bit also "covers" request-effect (T03's
    # mask 0x0003 includes bit 0).
    (check "validate-bc-effect-overlap"
           (pc/validate-against-bytecode
             t01-only [(wc/make-instruction :request-effect 1)]) true))
  (let [no-t02 (make-cert {:theorems-covered 0xFFFD
                           :machine-state-invariants 0x0007})]
    (check "validate-bc-missing-halt"
           (pc/validate-against-bytecode
             no-t02 [(wc/make-instruction :push 1) (wc/make-instruction :halt)])
           false))
  (let [bad-invariants (make-cert {:theorems-covered 0xFFFF
                                   :machine-state-invariants 0x0003})]
    (check "validate-bc-invariants-missing-gen"
           (pc/validate-against-bytecode
             bad-invariants [(wc/make-instruction :push 1)])
           false))
  (let [bad-invariants (make-cert {:theorems-covered 0xFFFF
                                   :machine-state-invariants 0x0000})]
    (check "validate-bc-invariants-zero"
           (pc/validate-against-bytecode
             bad-invariants [(wc/make-instruction :push 1)])
           false))
  (let [invalid (make-cert {:theorems-covered 0})]
    (check "validate-bc-invalid-cert"
           (pc/validate-against-bytecode
             invalid [(wc/make-instruction :push 1)])
           false))
  (let [cert (make-cert {:theorems-covered 0xFFFF
                         :machine-state-invariants 0x0007})]
    (check "validate-bc-unknown-opcode"
           (pc/validate-against-bytecode
             cert [{:kind :instruction :opcode :frob :operands []}])
           false)
    (check "validate-bc-call-needs-t05"
           (pc/validate-against-bytecode
             # 0x0002 (T02 only) does not overlap T05's mask
             # 0x0005 — unlike 0x0001, which would (D11).
             (make-cert {:theorems-covered 0x0002
                         :machine-state-invariants 0x0007})
             [(wc/make-instruction :call 0)])
           false)
    (check "validate-bc-rollback-needs-t10"
           (pc/validate-against-bytecode
             cert [(wc/make-instruction :rollback-generation 1)])
           true))

  # --- certificate-matches-equivalence (D7) ---
  (let [cert (make-cert {:theorems-covered 0x0005})] # T01 + T04 bits
    (check "equiv-both-true"
           (pc/certificate-matches-equivalence
             cert {:T01-verified true :T04-verified true}) true)
    (check "equiv-t04-false"
           (pc/certificate-matches-equivalence
             cert {:T01-verified true :T04-verified false}) false)
    (check "equiv-t01-false"
           (pc/certificate-matches-equivalence
             cert {:T01-verified false :T04-verified true}) false))
  (let [cert (make-cert {:theorems-covered 0x0001})]
    (check "equiv-t04-uncovered"
           (pc/certificate-matches-equivalence
             cert {:T01-verified true :T04-verified false}) true))

  # --- K98 comparison: the same layout, a different reader ---
  (let [cert (make-cert)
        bytes (pc/serialize cert)
        r98 (k98/validate-proof-certificate bytes)]
    (check "k98-valid-agrees" (r98 :valid) true)
    (check "k98-theorem-id" (r98 :theorem-id) 1)
    (check "k98-covered" (r98 :theorems-covered) 0x000F)
    (check "k98-error-code" (r98 :error-code) 0))
  # D9: K98 allows wasm32; Lean's valid? does not.
  (let [cert (make-cert {:cranelift-backend "wasm32"})
        r98 (k98/validate-proof-certificate (pc/serialize cert))]
    (check "k98-wasm32-valid" (r98 :valid) true)
    (check "k118-wasm32-invalid" (pc/valid? cert) false))
  # D6: K98 checks the theorem-id range (1..11); Lean's
  # valid? does not.
  (let [cert (make-cert {:theorem-id 999})
        r98 (k98/validate-proof-certificate (pc/serialize cert))]
    (check "k98-id-999-invalid" (r98 :valid) false)
    (check "k118-id-999-valid" (pc/valid? cert) true))
  # K98's size gate agrees with deserialize's.
  (let [r98 (k98/validate-proof-certificate "short")]
    (check "k98-short-invalid" (r98 :valid) false)
    (check "k98-short-code" (r98 :error-code) 2)
    (check "k118-short-nil" (pc/deserialize "short") nil))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))

(main)
