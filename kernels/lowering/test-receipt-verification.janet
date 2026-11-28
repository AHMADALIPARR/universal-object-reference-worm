# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/test-receipt-verification.janet — reference
# equivalence tests for K109 (receipt-verification.janet).
#
# References:
#  R1 — dsssl-synthesis/verify_receipt.mjs: the three
#       checks (signature, receipt-content hash, Lean
#       certificate hash) and the exit 0/1 verdict.
#  R2 — kernels/lowering/receipt-signing.janet (K108):
#       the receipts under verification are built by
#       the real signer, then verified here — the
#       round trip is the test.
#  R3 — audit/kernels.md K109 points 2, 3, 9, 13.
#
# Run: janet test-receipt-verification.janet
#      (from kernels/lowering/).

(import ./receipt-signing :as s)
(import ./receipt-verification :as v)
(import ../transforms/append-synthesis :as a)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# The stub signer/verifier pair (test doubles, NOT
# Ed25519): sign appends the stub key to the message
# and hashes; verify recomputes and compares.
(def stub-key "stub-key")
(def stub-keypair
  {:public-key "stub-public-key-hex"
   :sign-fn (fn [msg] (crypto/sha256 (string stub-key ":" msg)))})

(defn stub-verify [public-key message signature]
  (and (= public-key "stub-public-key-hex")
       (= signature (crypto/sha256 (string stub-key ":" message)))))

(def candidate-fixed
  {:id "candidate_fixed"
   :name "Corrected Append"
   :code "(defun append (x y z)\n  (if (null x)\n    (eq y z)\n    (and (eq (car z) (car x))\n         (append (cdr x) y (cdr z)))))"
   :ast {:type "if"
         :test ["null" "_x"]
         :then ["eq" "_y" "_z"]
         :else ["and"
                ["eq" ["car" "_z"] ["car" "_x"]]
                ["append" ["cdr" "_x"] "_y" ["cdr" "_z"]]]}
   :is-correct true
   :validation-reason "head matches, tail recurses"})

(def fixed-timestamp "2026-07-31T16:43:01.862Z")

(defn make-good []
  # A genuine receipt + certificate + sources, built by
  # the real K108 signer over the real K107 validation.
  (let [validation (a/validate-candidate candidate-fixed a/default-examples)
        synthesis-info {:total-candidates 3
                        :successful "candidate_fixed"
                        :failures ["candidate_1" "candidate_2"]
                        :failure-details
                        [{:candidate-id "candidate_1"
                          :reason "structural validation failed"
                          :unsat-core ["Base case structure mismatch"
                                       "Expected: eq(_y, _z)"
                                       "Found: cons(...)"]
                          :timestamp fixed-timestamp}
                         {:candidate-id "candidate_2"
                          :reason "structural validation failed"
                          :unsat-core ["Example failed: append([1,2], [3]) — candidate predicate is false for Z=[1,2,3]"]
                          :timestamp fixed-timestamp}]}
        built (s/build-receipt candidate-fixed validation synthesis-info
                                stub-keypair fixed-timestamp 10)]
    {:receipt (built :receipt)
     :certificate (built :certificate)
     :ast (candidate-fixed :ast)
     :code (candidate-fixed :code)}))

(defn main [& args]
  (let [good (make-good)
        receipt (good :receipt)
        cert (good :certificate)
        ast (good :ast)
        code (good :code)]
    # --- R1/R2: the genuine receipt verifies ---
    (check "genuine receipt verifies"
           (v/verify-receipt receipt cert ast code stub-verify)
           {:signature true :receipt-hash true :cert-hash true
            :ast-hash true :code-hash true :all true :error nil})

    # --- tamper with the signature ---
    (let [bad (struct ;(kvs receipt)
                      :cryptographic-proof
                      (struct ;(kvs (receipt :cryptographic-proof))
                              :signature "00"))]
      (check "bad signature fails only signature"
             (v/verify-receipt bad cert ast code stub-verify)
             {:signature false :receipt-hash true :cert-hash true
              :ast-hash true :code-hash true :all false :error nil}))

    # --- tamper with the signed message (D6) ---
    (let [bad (struct ;(kvs receipt)
                      :cryptographic-proof
                      (struct ;(kvs (receipt :cryptographic-proof))
                              :message "00"))]
      (check "wrong message fails signature"
             ((v/verify-receipt bad cert ast code stub-verify) :signature)
             false)
      (check "wrong message fails all"
             ((v/verify-receipt bad cert ast code stub-verify) :all)
             false))

    # --- tamper with the certificate text ---
    (check "tampered cert fails only cert-hash"
           (v/verify-receipt receipt (string cert "\n-- tampered") ast code stub-verify)
           {:signature true :receipt-hash true :cert-hash false
            :ast-hash true :code-hash true :all false :error nil})

    # --- tamper with the ast hash claim (D2) ---
    (let [bad (struct ;(kvs receipt)
                      :hashes (struct ;(kvs (receipt :hashes)) :ast "00"))]
      (check "wrong ast hash fails ast-hash and receipt-hash"
             (v/verify-receipt bad cert ast code stub-verify)
             {:signature true :receipt-hash false :cert-hash true
              :ast-hash false :code-hash true :all false :error nil}))

    # --- tamper with the code hash claim (D2) ---
    (let [bad (struct ;(kvs receipt)
                      :hashes (struct ;(kvs (receipt :hashes)) :code "00"))]
      (check "wrong code hash fails code-hash and receipt-hash"
             (v/verify-receipt bad cert ast code stub-verify)
             {:signature true :receipt-hash false :cert-hash true
              :ast-hash true :code-hash false :all false :error nil}))

    # --- verify against DIFFERENT sources than signed ---
    (check "different ast fails ast-hash"
           ((v/verify-receipt receipt cert (a/candidate-1 :ast) code stub-verify)
            :ast-hash)
           false)
    (check "different code fails code-hash"
           ((v/verify-receipt receipt cert ast "(different code)" stub-verify)
            :code-hash)
           false)

    # --- tamper with the receipt content (D2) ---
    (let [bad (struct ;(kvs receipt)
                      :synthesis (struct ;(kvs (receipt :synthesis))
                                         :successful "candidate_1"))]
      (check "tampered synthesis fails receipt-hash"
             ((v/verify-receipt bad cert ast code stub-verify) :receipt-hash)
             false))

    # --- D3: missing inputs are error values, not throws ---
    (check "nil receipt"
           (v/verify-receipt nil cert ast code stub-verify)
           {:signature false :receipt-hash false :cert-hash false
            :ast-hash false :code-hash false :all false
            :error :missing-receipt})
    (check "nil certificate"
           (v/verify-receipt receipt nil ast code stub-verify)
           {:signature false :receipt-hash false :cert-hash false
            :ast-hash false :code-hash false :all false
            :error :missing-cert})
    (check "nil verifier"
           (v/verify-receipt receipt cert ast code nil)
           {:signature false :receipt-hash false :cert-hash false
            :ast-hash false :code-hash false :all false
            :error :missing-verifier})

    # --- a verifier that always says yes still needs
    #     the hashes to match (D5: the verifier does
    #     not bless content, only linkage) ---
    (check "always-yes verifier, genuine receipt"
           ((v/verify-receipt receipt cert ast code (fn [& args] true)) :all)
           true)
    (check "always-yes verifier, tampered cert"
           ((v/verify-receipt receipt (string cert "x") ast code (fn [& args] true)) :all)
           false))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
