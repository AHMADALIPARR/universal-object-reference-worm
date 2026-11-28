# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-receipt reports :all true iff all five checks hold -- signature (over the message that must equal the claimed receipt-content hash), receipt-content hash, Lean certificate hash, AST hash and code hash.

# kernels/lowering/receipt-verification.janet — K109:
# Receipt verification (independent checker).
#
# Native Janet synthesis of the original:
#   dsssl-synthesis/verify_receipt.mjs (the whole
#   file: signature check + receipt-content hash
#   check + Lean certificate hash check, exit 0/1)
# See audit/kernels.md K109.
#
# Model: verify-receipt takes the receipt struct, the
# Lean certificate TEXT, the candidate AST + code
# string, and an injected verify function — and
# returns a result table instead of exiting the
# process. The verify function is the counterpart of
# K108's injected sign function: (fn [public-key
# message-hex signature-hex] -> bool). Ed25519 itself
# is an injected native interface (as in K47/K108);
# no signature algorithm is reimplemented here.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Returns a result table {:signature :receipt-hash
#      :cert-hash :ast-hash :code-hash :all :error}
#      instead of exiting the process (audit K109
#      point 13). :all is true only when every check
#      passes. :error is nil on a completed run.
#  D2. TWO CHECKS ADDED (audit K109 point 13): the
#      ast hash and the code hash are recomputed from
#      the candidate sources and compared with
#      hashes.ast / hashes.code. The original verifies
#      only receipt_content and lean4_cert, so a
#      receipt whose ast/code hashes match nothing
#      would still pass there.
#  D3. Missing inputs are ERROR VALUES, not throws:
#      a nil receipt returns {:all false :error
#      :missing-receipt}, a nil certificate returns
#      {:all false :error :missing-cert}, a nil
#      verify function returns {:all false :error
#      :missing-verifier}. The original throws
#      (uncaught) on a missing file or malformed JSON
#      (audit K109 point 9).
#  D4. The receipt-content reconstruction uses K108's
#      receipt-content-json, so signer and verifier
#      agree by construction — including the timestamp
#      exclusion (K108 D3) and the hex-text signing
#      convention (K108 D2: the message is the hex
#      receipt-content hash, not the raw hash bytes).
#  D5. NO check is made that the receipt's synthesis
#      names a real candidate, that the structural
#      verdict is genuine, or that the Lean
#      certificate type-checks — exactly as in the
#      original (audit K109 point 3). The verifier
#      checks the cryptographic linkage and the hash
#      reproducibility only; the certificate text is
#      still only hashed, never type-checked.
#  D6. The signature check ALSO requires the signed
#      message to equal the claimed receipt-content
#      hash. The original never checks that binding
#      (it verifies the signature over whatever
#      message the receipt carries); without it, a
#      receipt could carry a valid signature over an
#      unrelated message.

(import ./receipt-signing :as sign)

(defn verify-receipt [receipt certificate ast code verify-fn]
  # Verify a K108 receipt against the certificate text
  # and the candidate sources. verify-fn is
  # (fn [public-key message-hex signature-hex] -> bool).
  (cond
    (nil? receipt)
    {:signature false :receipt-hash false :cert-hash false
     :ast-hash false :code-hash false :all false
     :error :missing-receipt}
    (nil? certificate)
    {:signature false :receipt-hash false :cert-hash false
     :ast-hash false :code-hash false :all false
     :error :missing-cert}
    (nil? verify-fn)
    {:signature false :receipt-hash false :cert-hash false
     :ast-hash false :code-hash false :all false
     :error :missing-verifier}
    (do
      (let [proof (receipt :cryptographic-proof)
            hashes (receipt :hashes)
            # The signed message must BE the claimed
            # receipt-content hash; the signature check
            # alone does not bind the message to the
            # receipt (the original never checks this
            # either, but the binding is the point of
            # the field).
            message-ok (= (proof :message) (hashes :receipt-content))
            sig-ok (and message-ok
                        (verify-fn (proof :public-key)
                                   (proof :message)
                                   (proof :signature)))
            content-json (sign/receipt-content-json
                           (receipt :version)
                           (receipt :algorithm)
                           (receipt :synthesis)
                           {:ast (hashes :ast)
                            :code (hashes :code)
                            :lean4-cert (hashes :lean4-cert)})
            receipt-ok (= (sign/sha256-hex content-json)
                          (hashes :receipt-content))
            cert-ok (= (sign/hash-cert certificate)
                       (hashes :lean4-cert))
            ast-ok (= (sign/hash-ast ast) (hashes :ast))
            code-ok (= (sign/hash-code code) (hashes :code))
            all (and sig-ok receipt-ok cert-ok ast-ok code-ok)]
        {:signature sig-ok
         :receipt-hash receipt-ok
         :cert-hash cert-ok
         :ast-hash ast-ok
         :code-hash code-ok
         :all all
         :error nil}))))
