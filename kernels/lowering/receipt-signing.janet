# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The receipt-content hash is SHA-256 over version, algorithm, synthesis and hashes with the timestamp excluded, and the signature is over that hash -- so the same content always yields the same hash and signature message regardless of when it was built.

# kernels/lowering/receipt-signing.janet — K108:
# Receipt signing + Lean certificate generation.
#
# Native Janet synthesis of the originals:
#   dsssl-synthesis/refine-eval-append.mjs
#     blake3Hash / ed25519Sign / ed25519KeyPair /
#     generateLean4Certificate / synthesizeAppend
#     (Phases 3–4)
#   dsssl-synthesis/dsssl-synthesis.mjs +
#     dsssl-synthesis-fixed.mjs (Phase 6)
#   dsssl-synthesis/lean/append_certificate.lean
#     (the committed expected output)
# See audit/kernels.md K108.
#
# Model: a receipt is a struct with :version
# :timestamp :algorithm :synthesis :hashes
# :structural-validation :execution
# :cryptographic-proof. The Lean certificate is
# GENERATED TEXT (a string template), not a checked
# proof.
#
# Translation notes (deviations from the originals, each
# documented):
#  D1. HASHES ARE SHA-256, CORRECTLY LABELLED. The
#      original's blake3Hash is SHA3-256 mislabelled
#      as BLAKE3 (BLAKE3 != SHA3-256, audit K108 point
#      2). This Janet build has no SHA3-256 and no
#      BLAKE3; the hashes here are SHA-256 from the
#      repo's own worm_sha256 module (the same module
#      the UORW chain uses), called sha256-hex. No
#      hash in this module is ever called "blake3".
#  D2. Ed25519 is an INJECTED native interface (like
#      K47): the signing key is a function argument —
#      build-receipt takes a keypair {:public-key
#      <hex> :sign-fn <fn>} where sign-fn takes the
#      hex receipt-content hash and returns a hex
#      signature. No key is generated here, no key
#      file is read, no real Ed25519 is claimed: the
#      test uses a deterministic stub signer, labelled
#      as a test double. The SIGNING CONVENTION is
#      kept: the signature is over the UTF-8 bytes of
#      the hex receipt-content hash (audit K108 point
#      13 allows keeping it as long as signer and
#      verifier agree — K109 agrees).
#  D3. TIMESTAMP IS EXCLUDED from the hashed receipt
#      content (audit K108 point 13): the original
#      includes it, so its receipts are not
#      reproducible across runs. The receipt still
#      carries a timestamp field; only the hash input
#      drops it. Precision: the exclusion removes the
#      DIRECT dependence. The certificate embeds the
#      date (D5/D6), so the lean4-cert hash — and
#      therefore the receipt-content hash — still
#      varies when the timestamp varies. What the
#      exclusion buys is determinism given identical
#      inputs: build the same receipt twice and the
#      content hash and signature are identical.
#      K109 reconstructs the same content.
#  D4. NO "Z3" IN THE RECEIPT. The original's
#      algorithm field ('miniKanren+Z3+Lean4'),
#      validation_backend ('miniKanren + Z3
#      semantics') and z3_validation section name the
#      pseudo-Z3 checker as Z3. The receipt here uses
#      'miniKanren+structural+Lean4', 'miniKanren +
#      structural validation', and a
#      :structural-validation section. The verdict
#      strings SAT/UNSAT are kept (they are the
#      structural checker's verdict labels).
#  D5. THE LEAN CERTIFICATE TEMPLATE IS BYTE-FAITHFUL
#      to the source's generator, INCLUDING its
#      defects, so it can be asserted against the
#      committed dsssl-synthesis/lean/append_certificate.lean:
#      the "Z3 Result:" / "Z3 Model" labels are the
#      SOURCE's wording for its structural checker
#      (not the Z3 solver), and the theorem statement
#      is ILL-TYPED as written (ternary `append`
#      applied where binary `List.append` is meant —
#      audit K108 point 12). The certificate is
#      generated TEXT, not a verified proof; the
#      template is preserved for byte-equivalence and
#      the defects are recorded here, not silently
#      fixed (a fixed statement would not match the
#      source's expected output).
#  D6. The date is a PARAMETER (the original calls
#      new Date().toISOString() inside the generator,
#      so its output is never reproducible). The test
#      passes the committed certificate's date and
#      ast-hash and asserts byte equality.
#  D7. node_version is DROPPED from :execution (a
#      Node.js runtime field with no Janet meaning).
#      duration-ms is a parameter (default 0).

(import ../../worm/worm_sha256 :as crypto)

(def receipt-algorithm "miniKanren+structural+Lean4")
(def append-test-case "append([1,2], [3], Z) => Z=[1,2,3]")
(def ast-key-order {:type 0 :test 1 :then 2 :else 3})

(defn sha256-hex [s]
  # SHA-256 of a string, lowercase hex (D1).
  (crypto/sha256 (if (string? s) s (string s))))

(defn json-string [s]
  # JSON string literal (escapes " \ newline CR tab;
  # other bytes pass through raw, as in JS).
  (let [out @""]
    (buffer/push out "\"")
    (each ch (string/bytes s)
      (cond
        (= ch 34) (buffer/push out "\\\"")
        (= ch 92) (buffer/push out "\\\\")
        (= ch 10) (buffer/push out "\\n")
        (= ch 13) (buffer/push out "\\r")
        (= ch 9) (buffer/push out "\\t")
        (buffer/push-byte out ch)))
    (buffer/push out "\"")
    (string out)))

(defn json-encode [v &opt pretty indent key-order]
  # JSON encoding. Compact by default; pretty uses
  # 2-space indent exactly as JS JSON.stringify(v,
  # null, 2). Struct keys encode in key-order (a table
  # key -> position) when given, else sorted by name.
  # Keyword keys lose the colon; string keys are used
  # as-is.
  (default pretty false)
  (default indent 0)
  (cond
    (nil? v) "null"
    (string? v) (json-string v)
    (boolean? v) (if v "true" "false")
    (number? v) (string v)
    (or (tuple? v) (array? v))
    (if (empty? v)
      "[]"
      (if pretty
        (string "[\n"
                (string/join
                  (map (fn [x]
                         (string (string/repeat "  " (+ indent 1))
                                 (json-encode x true (+ indent 1) key-order)))
                       v)
                  ",\n")
                "\n" (string/repeat "  " indent) "]")
        (string "[" (string/join
                      (map (fn [x] (json-encode x false 0 key-order)) v)
                      ",") "]")))
    (or (struct? v) (table? v))
    (let [ks (if key-order
               (filter (fn [k] (has-key? v k))
                       (sorted-by (fn [k] (get key-order k 999)) (keys v)))
               (sorted-by (fn [k] (string k)) (keys v)))]
      (if (empty? ks)
        "{}"
        (if pretty
          (string "{\n"
                  (string/join
                    (map (fn [k]
                           (string (string/repeat "  " (+ indent 1))
                                   (json-string (string k)) ": "
                                   (json-encode (get v k) true (+ indent 1) key-order)))
                         ks)
                    ",\n")
                  "\n" (string/repeat "  " indent) "}")
          (string "{" (string/join
                        (map (fn [k]
                               (string (json-string (string k)) ":"
                                       (json-encode (get v k) false 0 key-order)))
                             ks)
                        ",") "}"))))
    (string v)))

(defn hash-ast [ast]
  # SHA-256 of the compact JSON of the AST (key order
  # type/test/then/else, as in JS insertion order).
  (sha256-hex (json-encode ast false 0 ast-key-order)))

(defn hash-code [code]
  (sha256-hex code))

(defn hash-cert [cert]
  (sha256-hex cert))

(defn generate-lean4-certificate [candidate-id ast validation-result ast-hash date]
  # The Lean 4 certificate TEMPLATE, byte-faithful to
  # the source's generateLean4Certificate (D5/D6).
  # validation-result is {:sat :model :unsat-core
  # :semantic-analysis {:validation}}.
  (let [sat (validation-result :sat)
        validation ((validation-result :semantic-analysis) :validation)
        model-line (if sat
                     (string "Model: " (validation-result :model))
                     (string "UNSAT Core: "
                             (json-encode (validation-result :unsat-core))))
        ast-json (json-encode ast true 0 ast-key-order)
        ast-comment (string/join
                      (map (fn [line] (string "-- " line))
                           (string/split "\n" ast-json))
                      "\n")]
    (string
      "-- Lean 4 Formal Certificate for " candidate-id "\n"
      "-- Generated by Relational Lisp Synthesis Engine\n"
      "-- Date: " date "\n"
      "-- AST Hash: " ast-hash "\n"
      "\n"
      "theorem append_correct : ∀ (x y z : List ℕ),\n"
      "  append x y z ↔ z = x ++ y := by\n"
      "  intro x y z\n"
      "  constructor\n"
      "  · intro h\n"
      "    induction h with\n"
      "    | nil => rfl\n"
      "    | cons h ih =>\n"
      "      simp [List.cons_append]\n"
      "      exact ih\n"
      "  · intro h\n"
      "    rw [h]\n"
      "    induction x with\n"
      "    | nil => constructor\n"
      "    | cons h t ih =>\n"
      "      constructor\n"
      "      · simp [List.cons_append]\n"
      "        exact ih\n"
      "\n"
      "-- Synthesis Trace\n"
      "-- Candidate: " candidate-id "\n"
      "-- Z3 Result: " (if sat "SAT" "UNSAT") "\n"
      "-- Validation: " validation "\n"
      "\n"
      "-- Z3 Model (if SAT)\n"
      "-- " model-line "\n"
      "\n"
      "-- Generated AST\n"
      ast-comment "\n"
      "\n"
      "-- Verified signature below\n")))

(defn- failure-detail-json [fd]
  # One failureDetails entry, camelCase keys in the
  # source's order.
  (string "{\"candidateId\":" (json-string (fd :candidate-id))
          ",\"reason\":" (json-string (fd :reason))
          ",\"unsat_core\":" (json-encode (fd :unsat-core))
          ",\"timestamp\":" (json-string (fd :timestamp))
          "}"))

(defn- synthesis-json [s]
  (string "{\"totalCandidates\":" (json-encode (s :total-candidates))
          ",\"successful\":" (json-encode (s :successful))
          ",\"failures\":" (json-encode (s :failures))
          ",\"failureDetails\":["
          (string/join (map failure-detail-json (s :failure-details)) ",")
          "]}"))

(defn- hashes-json [h]
  (string "{\"ast\":" (json-string (h :ast))
          ",\"code\":" (json-string (h :code))
          ",\"lean4_cert\":" (json-string (h :lean4-cert))
          "}"))

(defn receipt-content-json [version algorithm synthesis-info hashes]
  # The exact JSON string the receipt-content hash is
  # computed over (D3): version, algorithm, synthesis,
  # hashes — timestamp EXCLUDED. K109 reconstructs
  # this string from the receipt to verify it.
  (string "{\"version\":" (json-string version)
          ",\"algorithm\":" (json-string algorithm)
          ",\"synthesis\":" (synthesis-json synthesis-info)
          ",\"hashes\":" (hashes-json hashes)
          "}"))

(defn build-receipt [candidate validation-result synthesis-info keypair timestamp
                     &opt duration-ms]
  # Build the signed receipt + Lean certificate.
  # candidate: {:id :code :ast} (the successful one).
  # validation-result: {:sat :model :unsat-core
  #   :semantic-analysis} (K107's validate-candidate).
  # synthesis-info: {:total-candidates :successful
  #   :failures :failure-details} (K107's driver shape).
  # keypair: {:public-key <hex> :sign-fn <fn>} (D2).
  # timestamp: ISO string (a parameter, D6).
  # Returns {:receipt {...} :certificate <string>}.
  (default duration-ms 0)
  (let [ast-hash (hash-ast (candidate :ast))
        code-hash (hash-code (candidate :code))
        cert (generate-lean4-certificate (candidate :id) (candidate :ast)
                                         validation-result ast-hash timestamp)
        cert-hash (hash-cert cert)
        hashes {:ast ast-hash :code code-hash :lean4-cert cert-hash}
        content-hash (sha256-hex
                       (receipt-content-json "1.0.0" receipt-algorithm
                                             synthesis-info hashes))
        signature ((keypair :sign-fn) content-hash)]
    {:receipt {:version "1.0.0"
               :timestamp timestamp
               :algorithm receipt-algorithm
               :synthesis synthesis-info
               :hashes (struct ;(kvs hashes) :receipt-content content-hash)
               :structural-validation
               {:sat-status (if (validation-result :sat) "SAT" "UNSAT")
                :model (validation-result :model)
                :test-case append-test-case
                :semantic-validation (if (validation-result :sat) "PASSED" "FAILED")}
               :execution {:duration-ms duration-ms
                           :candidates-evaluated (synthesis-info :total-candidates)
                           :validation-backend "miniKanren + structural validation"}
               :cryptographic-proof {:public-key (keypair :public-key)
                                     :signature signature
                                     :algorithm "Ed25519"
                                     :message content-hash}}
     :certificate cert}))
