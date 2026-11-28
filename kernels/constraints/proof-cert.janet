# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: validate-proof-cert accepts only when the signature verifies, every bytecode-required theorem is covered, invariant bits 0-2 are all set, and the backend is x86_64 or aarch64.

# kernels/constraints/proof-cert.janet — K29: proof-certificate
# validation + theorem bitmask + JIT cost model.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/jit.cljs
#     (compile-with-proof / validate-proof-cert /
#      extract-required-ops / get-covered-operations /
#      check-machine-state-invariants /
#      jit-compile-cranelift / estimate-execution-time /
#      mcp-compile-with-proof / deserialize-proof-certificate /
#      run-jit-tests)
# See audit/kernels.md K29 and the 13-point analysis there.
#
# The validation, bitmask, cost-model, and certificate
# parsing logic are translated directly (pure). The
# Cranelift compile step is a retained native interface:
# injected as a function argument, with the 157-byte cert
# as its contract. Ed25519 verification is injected too
# (another batch implements pure-Janet Ed25519).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. `extract-required-ops` is FIXED before translating
#      (audit K29 point 13). The original iterates the
#      bytecode as if it were a sequence of byte values,
#      but the bytecode is a sequence of op MAPS, so its
#      `case` never matches a map form. The Janet version
#      accepts both: plain byte values (the form the
#      original's in-file tests use, e.g. [0x01 0x02]) and
#      op maps {:op <byte>} / {:opcode <byte>}. The byte
#      -> theorem mapping is the original's:
#        0x01-0x04, 0x10-0x13 -> :T01
#        0x20, 0x21, 0x30, 0x31 -> :T01 + :T04
#        0x40-0x43 -> :T08 + :T10
#      Unknown bytes contribute nothing. Results are
#      returned as a tuple in theorem-list order (the
#      original returns a set; order is unspecified there).
#  D2. The theorem list has NO :T07 (audit K29 point 2):
#      [:T01 :T02 :T03 :T04 :T05 :T06 :T08 :T09 :T10 :T11].
#      Bit i of the bitmask covers theorems[i].
#  D3. `deserialize-proof-certificate` strips trailing NUL
#      padding from the 16-byte backend string. The
#      original keeps the raw string (NULs included), so
#      its own backend set-membership check
#      `(contains? #{"x86_64" "aarch64"} ...)` can never
#      succeed on a deserialized cert — a latent bug. The
#      Janet version strips the padding so validation can
#      pass; the raw bytes are preserved by
#      `serialize-proof-certificate`.
#  D4. `compile-with-proof` calls `crypto/ed25519-sign`
#      with the certificate's PUBLIC key as written in the
#      original (signing normally needs a private key).
#      The injected sign fn keeps that contract:
#      (sign-fn native-code key) -> signature.
#  D5. `estimate-execution-time` returns a double
#      (math/floor of the model); the original returns a
#      long. Janet `=` compares numbers across int/double,
#      so the value is identical.
#  D6. `mcp-compile-with-proof` (base64 transport) is not
#      translated: there is no base64 in this Janet build
#      and transport is not computation. The cert map the
#      MCP wrapper would decode is the input here.

# --- theorem bitmask ---

(def theorem-list
  [:T01 :T02 :T03 :T04 :T05 :T06 :T08 :T09 :T10 :T11])

(defn bit-set? [n i]
  (not= 0 (band (brshift n i) 1)))

(defn get-covered-theorems [bitmask]
  # Decode the bitmask to the covered theorems, in
  # theorem-list order.
  (tuple ;(map (fn [[_ thm]] thm)
               (filter (fn [[idx _]] (bit-set? bitmask idx))
                       (map (fn [i] [i (get theorem-list i)])
                            (range (length theorem-list)))))))

(defn check-machine-state-invariants [invariants]
  # Bits 0-2: stack bounds, heap bounds, generation valid.
  (and (bit-set? invariants 0)
       (bit-set? invariants 1)
       (bit-set? invariants 2)))

# --- bytecode operation extraction ---

(def op-theorem-map
  {0x01 :T01 0x02 :T01 0x03 :T01 0x04 :T01
   0x10 :T01 0x11 :T01 0x12 :T01 0x13 :T01
   0x20 [:T01 :T04] 0x21 [:T01 :T04]
   0x30 [:T01 :T04] 0x31 [:T01 :T04]
   0x40 [:T08 :T10] 0x41 [:T08 :T10]
   0x42 [:T08 :T10] 0x43 [:T08 :T10]})

(defn op-byte [item]
  # A bytecode item is a byte value or an op map.
  (cond
    (number? item) item
    (dictionary? item) (or (item :op) (item :opcode))
    nil))

(defn extract-required-ops [bytecode]
  # The set of theorems the bytecode needs, as a tuple in
  # theorem-list order.
  (let [needed @{}]
    (each item bytecode
      (let [b (op-byte item)
            thms (get op-theorem-map b)]
        (when thms
          (if (tuple? thms)
            (each t thms (put needed t true))
            (put needed thms true)))))
    (tuple ;(filter (fn [t] (get needed t)) theorem-list))))

(defn missing-theorems-str [missing]
  # Render the missing set the way Clojure prints a set:
  # #{:T01 :T04}.
  (string "#{" (string/join (map (fn [t] (string ":" t)) missing) " ") "}"))

(defn validate-proof-cert [cert bytecode verify-fn]
  # verify-fn: (message signature public-key) -> bool.
  # Returns {:valid? :missing-theorems :errors}; the error
  # list is in check order (structure, signature, coverage,
  # invariants, backend), as in the original.
  (let [errors @[]
        hash-ok? (= (length (or (cert :proof-hash) [])) 32)]
    (when (not hash-ok?)
      (array/push errors "Invalid proof_hash size (expected 32 bytes)"))
    (let [sig-ok? (verify-fn bytecode (cert :signature) (cert :public-key))]
      (when (not sig-ok?)
        (array/push errors "Ed25519 signature invalid"))
      (let [required (extract-required-ops bytecode)
            covered (if (= (cert :theorems-covered) 0)
                      []
                      (get-covered-theorems (cert :theorems-covered)))
            missing (tuple ;(filter (fn [t] (nil? (index-of t covered)))
                                     required))]
        (when (not (empty? missing))
          (array/push errors
                      (string "Missing theorem coverage for: "
                              (missing-theorems-str missing))))
        (let [inv-ok? (check-machine-state-invariants
                        (or (cert :machine-state-invariants) 0))]
          (when (not inv-ok?)
            (array/push errors "Machine state invariants not satisfied"))
          (let [backend (cert :cranelift-backend)
                platform-ok? (or (= backend "x86_64") (= backend "aarch64"))]
            (when (not platform-ok?)
              (array/push errors (string "Unsupported target: " backend)))
            {:valid? (and sig-ok? inv-ok? platform-ok? (empty? errors))
             :missing-theorems missing
             :errors (tuple ;errors)}))))))

# --- 157-byte certificate codec ---

(defn read-u32-le [buf offset]
  # Little-endian u32 from a buffer at offset.
  (var v 0)
  (for i 0 4
    (set v (+ v (* (get buf (+ offset i)) (math/pow 256 i)))))
  v)

(defn write-u32-le [buf offset v]
  (for i 0 4
    (put buf (+ offset i)
         (scan-number (string (band (brshift (int/s64 v) (* 8 i)) 255)))))
  buf)

(defn strip-nul-padding [s]
  # Cut a null-padded string at the first NUL byte.
  (let [idx (string/find "\0" s)]
    (if idx (slice s 0 idx) s)))

(defn deserialize-proof-certificate [buf]
  # 157-byte layout (from the original's comment):
  #   [0:4]   theorem-id (u32 LE)
  #   [4:36]  proof-hash (32 bytes)
  #   [36:40] theorems-covered (u32 LE)
  #   [40:44] machine-state-invariants (u32 LE)
  #   [44:60] cranelift-backend (16 bytes, null-padded)
  #   [60:61] optimization-level (u8)
  #   [61:125] signature (64 bytes)
  #   [125:157] public-key (32 bytes)
  (if (not= (length buf) 157)
    (error "Invalid certificate length (expected 157 bytes)"))
  {:theorem-id (read-u32-le buf 0)
   :proof-hash (slice buf 4 36)
   :theorems-covered (read-u32-le buf 36)
   :machine-state-invariants (read-u32-le buf 40)
   :cranelift-backend (strip-nul-padding (string (slice buf 44 60)))
   :optimization-level (get buf 60)
   :signature (slice buf 61 125)
   :public-key (slice buf 125 157)})

(defn serialize-proof-certificate [cert]
  # Inverse of deserialize: build the 157-byte buffer.
  # proof-hash/signature/public-key are buffers or strings
  # of the exact field length.
  (let [buf (buffer/new-filled 157 0)]
    (write-u32-le buf 0 (cert :theorem-id))
    (buffer/blit buf (cert :proof-hash) 4)
    (write-u32-le buf 36 (cert :theorems-covered))
    (write-u32-le buf 40 (cert :machine-state-invariants))
    (let [backend (buffer (cert :cranelift-backend))]
      (buffer/blit buf backend 44))
    (put buf 60 (or (cert :optimization-level) 0))
    (buffer/blit buf (cert :signature) 61)
    (buffer/blit buf (cert :public-key) 125)
    buf))

# --- cost model ---

(defn estimate-execution-time [bytecode target]
  # factor * (50 + 10 * op-count) ns. x86_64 1.0, aarch64 1.1,
  # anything else 1.0 (the original's case default).
  (let [factor (cond (= target "x86_64") 1.0
                     (= target "aarch64") 1.1
                     1.0)]
    (math/floor (* factor (+ 50 (* (length bytecode) 10))))))

# --- compile pipeline ---

(defn compile-with-proof [source cert target deps]
  # deps: {:compile-fn (source -> bytecode)
  #        :verify-fn (message signature public-key -> bool)
  #        :compile-native-fn (bytecode target -> native-code)
  #        :sign-fn (native-code key -> signature)}.
  # Throws "Proof does not cover bytecode" when invalid.
  # Returns {:native-code :proof-id :theorems-covered
  #          :signature :performance-estimate :target}.
  (let [bytecode ((deps :compile-fn) source)
        validity (validate-proof-cert cert bytecode (deps :verify-fn))]
    (when (not (validity :valid?))
      (error "Proof does not cover bytecode"))
    (let [native-code ((deps :compile-native-fn) bytecode target)
          signature ((deps :sign-fn) native-code (cert :public-key))
          perf (estimate-execution-time bytecode target)]
      {:native-code native-code
       :proof-id (cert :theorem-id)
       :theorems-covered (cert :theorems-covered)
       :signature signature
       :performance-estimate perf
       :target target})))
