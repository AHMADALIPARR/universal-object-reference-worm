# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/lowering/test-receipt-signing.janet — reference
# equivalence tests for K108 (receipt-signing.janet).
#
# References:
#  R1 — dsssl-synthesis/refine-eval-append.mjs:
#       blake3Hash / ed25519Sign / ed25519KeyPair /
#       generateLean4Certificate / synthesizeAppend
#       (Phases 3–4).
#  R2 — dsssl-synthesis/lean/append_certificate.lean
#       (the committed expected output, read from
#       disk; the test passes the committed date and
#       ast-hash so the template can be asserted byte
#       for byte).
#  R3 — dsssl-synthesis/synthesis_receipt.json (the
#       committed sample receipt: field names and
#       shapes).
#  R4 — kernels/transforms/append-synthesis.janet
#       (K107): the real validation result that feeds
#       the receipt.
#  R5 — audit/kernels.md K108 points 2, 12, 13.
#
# Run: janet test-receipt-signing.janet
#      (from kernels/lowering/).

(import ./receipt-signing :as s)
(import ../transforms/append-synthesis :as a)
(import ../../worm/worm_sha256 :as crypto)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

# The stub signer: a deterministic test double, NOT
# Ed25519 (D2). It signs the hex message with a fixed
# stub key via SHA-256.
(def stub-keypair
  {:public-key "stub-public-key-hex"
   :sign-fn (fn [msg] (crypto/sha256 (string "stub-key:" msg)))})

# The genuinely correct append AST (same fixture as
# the K107 test): the only candidate that validates.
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

(defn main [& args]
  # --- json-encode: compact + pretty ---
  (check "json compact struct"
         (s/json-encode {:b 2 :a 1} false 0 {:a 0 :b 1})
         "{\"a\":1,\"b\":2}")
  (check "json compact nested"
         (s/json-encode {:x [1 "a" nil true]} false 0 {:x 0})
         "{\"x\":[1,\"a\",null,true]}")
  (check "json compact sorted keys"
         (s/json-encode {:z 1 :a 2}) "{\"a\":2,\"z\":1}")
  (check "json pretty struct"
         (s/json-encode {:a 1 :b [1 2]} true 0 {:a 0 :b 1})
         (string "{\n"
                 "  \"a\": 1,\n"
                 "  \"b\": [\n"
                 "    1,\n"
                 "    2\n"
                 "  ]\n"
                 "}"))
  (check "json string escapes"
         (s/json-encode "a\"b\\c\nd") "\"a\\\"b\\\\c\\nd\"")
  (check "json empty" (s/json-encode {:a [] :b {}}) "{\"a\":[],\"b\":{}}")

  # --- D1: hashes are SHA-256, not SHA3-256/blake3 ---
  (let [ast (a/candidate-2 :ast)]
    (check "hash-ast is sha256 of compact json"
           (s/hash-ast ast)
           (crypto/sha256 (s/json-encode ast false 0 s/ast-key-order)))
    (check "hash-ast is NOT the committed sha3 value"
           (not= (s/hash-ast ast)
                 "a4b7e616bf28ed0f1317285c4103978086f7725cdc13f2924f785b10dd0c9f46")
           true)
    (check "hash-code is sha256 of code"
           (s/hash-code (a/candidate-2 :code))
           (crypto/sha256 (a/candidate-2 :code)))
    (check "hash-cert is sha256 of text"
           (s/hash-cert "abc") (crypto/sha256 "abc")))

  # --- R2/D5/D6: the Lean certificate, byte for byte ---
  # Feed the generator the SOURCE's claimed inputs (the
  # committed date + the committed SHA3 ast-hash + the
  # SAT verdict the original claimed) and assert the
  # output is byte-identical to the committed file.
  (let [committed (string (slurp "../../dsssl-synthesis/lean/append_certificate.lean"))
        claimed {:sat true
                 :model "Z = [1,2,3]"
                 :unsat-core nil
                 :semantic-analysis {:base-case "eq" :validation "VALID"}}
        cert (s/generate-lean4-certificate
               "candidate_2" (a/candidate-2 :ast) claimed
               "a4b7e616bf28ed0f1317285c4103978086f7725cdc13f2924f785b10dd0c9f46"
               "2026-07-31T16:43:01.862Z")]
    (check "lean cert byte-identical to committed" cert committed)
    (check "lean cert length" (length cert) 1374))
  # The UNSAT variant: the model line carries the core.
  (let [res {:sat false
             :model nil
             :unsat-core ["Base case structure mismatch"
                          "Expected: eq(_y, _z)"
                          "Found: cons(...)"]
             :semantic-analysis {:base-case "cons" :validation "INVALID"}}
        cert (s/generate-lean4-certificate
               "candidate_1" (a/candidate-1 :ast) res "deadbeef" fixed-timestamp)]
    (check "lean cert unsat result"
           (not (nil? (string/find "-- Z3 Result: UNSAT" cert))) true)
    (check "lean cert unsat core line"
           (not (nil? (string/find
                        "-- UNSAT Core: [\"Base case structure mismatch\",\"Expected: eq(_y, _z)\",\"Found: cons(...)\"]"
                        cert)))
           true)
    (check "lean cert unsat validation"
           (not (nil? (string/find "-- Validation: INVALID" cert))) true))

  # --- receipt-content-json: exact string (D3) ---
  (let [synthesis-info {:total-candidates 2
                        :successful "candidate_2"
                        :failures ["candidate_1"]
                        :failure-details
                        [{:candidate-id "candidate_1"
                          :reason "structural validation failed"
                          :unsat-core ["Base case structure mismatch"
                                       "Expected: eq(_y, _z)"
                                       "Found: cons(...)"]
                          :timestamp "2026-07-31T16:43:01.861Z"}]}
        hashes {:ast "aa" :code "bb" :lean4-cert "cc"}]
    (check "receipt-content-json exact"
           (s/receipt-content-json "1.0.0" s/receipt-algorithm
                                   synthesis-info hashes)
           (string "{\"version\":\"1.0.0\","
                   "\"algorithm\":\"miniKanren+structural+Lean4\","
                   "\"synthesis\":{\"totalCandidates\":2,"
                   "\"successful\":\"candidate_2\","
                   "\"failures\":[\"candidate_1\"],"
                   "\"failureDetails\":[{\"candidateId\":\"candidate_1\","
                   "\"reason\":\"structural validation failed\","
                   "\"unsat_core\":[\"Base case structure mismatch\","
                   "\"Expected: eq(_y, _z)\",\"Found: cons(...)\"],"
                   "\"timestamp\":\"2026-07-31T16:43:01.861Z\"}]},"
                   "\"hashes\":{\"ast\":\"aa\",\"code\":\"bb\","
                   "\"lean4_cert\":\"cc\"}}")))

  # --- R4: build-receipt over the real K107 pipeline ---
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
                                stub-keypair fixed-timestamp 10)
        receipt (built :receipt)]
    (check "receipt validation sat" (validation :sat) true)
    (check "receipt version" (receipt :version) "1.0.0")
    (check "receipt algorithm" (receipt :algorithm)
           "miniKanren+structural+Lean4")
    (check "receipt timestamp" (receipt :timestamp) fixed-timestamp)
    (check "receipt successful"
           ((receipt :synthesis) :successful) "candidate_fixed")
    (check "receipt ast hash"
           ((receipt :hashes) :ast) (s/hash-ast (candidate-fixed :ast)))
    (check "receipt code hash"
           ((receipt :hashes) :code) (s/hash-code (candidate-fixed :code)))
    (check "receipt cert hash"
           ((receipt :hashes) :lean4-cert) (s/hash-cert (built :certificate)))
    (check "receipt content hash"
           ((receipt :hashes) :receipt-content)
           (crypto/sha256
             (s/receipt-content-json "1.0.0" s/receipt-algorithm
                                     synthesis-info
                                     {:ast ((receipt :hashes) :ast)
                                      :code ((receipt :hashes) :code)
                                      :lean4-cert ((receipt :hashes) :lean4-cert)})))
    (check "receipt signature is stub over content hash"
           ((receipt :cryptographic-proof) :signature)
           (crypto/sha256 (string "stub-key:" ((receipt :hashes) :receipt-content))))
    (check "receipt proof message"
           ((receipt :cryptographic-proof) :message)
           ((receipt :hashes) :receipt-content))
    (check "receipt proof public key"
           ((receipt :cryptographic-proof) :public-key) "stub-public-key-hex")
    (check "receipt structural validation"
           (receipt :structural-validation)
           {:sat-status "SAT"
            :model "Z = [1,2,3]"
            :test-case s/append-test-case
            :semantic-validation "PASSED"})
    (check "receipt execution"
           (receipt :execution)
           {:duration-ms 10
            :candidates-evaluated 3
            :validation-backend "miniKanren + structural validation"})
    (check "receipt cert is the template output"
           (built :certificate)
           (s/generate-lean4-certificate
             "candidate_fixed" (candidate-fixed :ast) validation
             (s/hash-ast (candidate-fixed :ast)) fixed-timestamp))
    # D3: identical inputs give identical content
    # hash and signature (deterministic build).
    (let [built2 (s/build-receipt candidate-fixed validation synthesis-info
                                   stub-keypair fixed-timestamp 10)]
      (check "receipt content hash deterministic"
             (((built2 :receipt) :hashes) :receipt-content)
             ((receipt :hashes) :receipt-content))
      (check "receipt signature deterministic"
             (((built2 :receipt) :cryptographic-proof) :signature)
             ((receipt :cryptographic-proof) :signature))))

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
