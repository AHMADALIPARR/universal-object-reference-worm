# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: deserialize(serialize(cert)) is the identity on a valid 157-byte certificate, and valid? holds exactly when the hash is 32 bytes, the signature 64, the public key 32, coverage is non-zero, the backend is x86_64 or aarch64, and the opt level is in 0..2.

# kernels/constraints/proof-cert-codec.janet — K118: Lean
# proof-certificate codec (157-byte binary format).
#
# Native Janet synthesis of the original:
#   lean-formalization/skclisp/Skclisp/ProofCertificate.lean
#     (185 lines)
#     TheoremId / ProofCertificate / isValid /
#     serialize / deserialize / toBase64String /
#     fromBase64String / validate_against_bytecode /
#     verify_proof_hash / verify_signature /
#     TheoremCoverage.isCovered / coveredTheorems /
#     certificate_matches_equivalence
# See audit/kernels.md K118.
#
# Contracts:
#   (make-proof-certificate theorem-id proof-hash
#     theorems-covered machine-state-invariants
#     cranelift-backend optimization-level signature
#     public-key) -> certificate struct.
#   (serialize cert) -> 157-byte string.
#   (deserialize bytes) -> cert struct, or nil when the
#     length is not 157.
#   (valid? cert) -> bool (the Lean isValid conjunction).
#   (to-base64-string cert) -> string;
#     (from-base64-string s) -> cert or nil.
#   (validate-against-bytecode cert bytecode) -> bool.
#   (verify-proof-hash stored computed) -> bool;
#     (compute-proof-hash proof-term) -> 32-byte string.
#   (verify-signature cert message) -> bool.
#   (signed-message cert) -> the 61-byte prefix (D3).
#   (is-covered? cert theorem-bit) -> bool;
#     (covered-theorems cert) -> tuple of name strings.
#   (certificate-matches-equivalence cert eq) -> bool.
#
# Binary layout (157 bytes, little-endian u32s — D8):
#   [0:4]   theorem_id u32 LE
#   [4:36]  proof_hash (32 bytes)
#   [36:40] theorems_covered u32 LE
#   [40:44] machine_state_invariants u32 LE
#   [44:60] backend string (16 bytes, null-padded)
#   [60:61] optimization_level u8
#   [61:125] signature (64 bytes)
#   [125:157] public_key (32 bytes)
#
# Theorem IDs (T07 is absent — D5):
#   T01 0x0001  T02 0x0002  T03 0x0003  T04 0x0004
#   T05 0x0005  T06 0x0006  T08 0x0008  T09 0x0009
#   T10 0x000A  T11 0x000B
#
# Translation notes (deviations from the original, each
# documented):
#  D1. serialize/deserialize are REAL. The Lean serialize
#      returns 157 zero bytes and deserialize always
#      returns none (both placeholders). The Janet versions
#      implement the layout exactly as the source's comment
#      defines it.
#  D2. toBase64String/fromBase64String are REAL. The Lean
#      versions return "" and none. Pure-Janet base64 (no
#      base64 module exists in this build).
#  D3. verify_signature is REAL, via K92 ed25519-verify
#      (the Lean version returns true unconditionally).
#      SIGNED MESSAGE: the Lean file never defines what is
#      signed. The Janet signed-message is the 61-byte
#      prefix of the serialization (bytes [0:61] —
#      everything before the signature field). That is the
#      defined choice for this format.
#  D4. validate_against_bytecode check 2 is REAL (the Lean
#      version is literal `true`). The opcode -> theorem-bit
#      table below is defined here, since Lean never defines
#      it. Bytecode is a sequence of K114 instruction
#      structs (:opcode keywords); an unknown opcode counts
#      as uncovered, so the check fails rather than
#      throwing (the Lean function returns Bool).
#  D5. T07 is absent from the theorem-id table: the source
#      lists T01-T06 and T08-T11 only. coveredTheorems
#      omits T05/T06 too — the source's list has only 8
#      entries (T01-T04, T08-T11) — so bits 0x0005/0x0006
#      never appear in covered-theorems even when set.
#  D6. isValid is a Prop in Lean; the Janet valid? is the
#      same conjunction as a boolean. Lean's isValid does
#      NOT check the theorem-id range (K98's Rust validator
#      does, 1..11) — valid? follows Lean; the u32 field
#      range is enforced at serialize time.
#  D7. certificate_matches_equivalence: the Lean
#      EquivalenceCertificate structure has NO T01_verified
#      / T04_verified fields (it carries leanModules,
#      coqModules, theoremsMapped, preservationProof,
#      soundnessProof, deterministicExecution), so the Lean
#      function as written references fields that do not
#      exist on the structure it names. The Janet version
#      takes an eq map carrying exactly the two booleans
#      the function needs (:T01-verified :T04-verified).
#  D8. ENDIANNESS: the layout is little-endian u32s, per
#      the source's comment. This disagrees with K115's
#      big-endian claim — the two formats are different by
#      design.
#  D9. BACKEND: Lean's isValid allows only "x86_64" and
#      "aarch64"; K98's Rust validator additionally allows
#      "wasm32". K118 follows Lean; the test demonstrates
#      the difference against K98.
#  D10. deserialize accepts any 157-byte input (the format
#       has no magic); structural validity is valid?'s job,
#       not deserialize's — mirroring the Lean shape, where
#       deserialize returns a certificate and isValid is a
#       separate proposition.
#  D11. THE IDS ARE MASKS, NOT BIT POSITIONS. The comment
#       says "bit N = theorem T0N+1 covered", but the
#       TheoremId defs are sequential numbers (T03 = 0x0003,
#       T05 = 0x0005, T11 = 0x000B), and isCovered tests
#       (covered & theorem-id) != 0 with the ID as the
#       mask. So coverage overlaps: a cert covering only
#       T01 (bit 0) also "covers" T03, T05, T09 and T11 by
#       the mask test, since their IDs all include bit 0.
#       The Janet is-covered? and the opcode table follow
#       the executable Lean semantics (IDs as masks), not
#       the comment's bit-position reading.

(import ../arithmetic/blake3 :as blake)
(import ../arithmetic/ed25519-verify :as ed)

# --- theorem ids ---------------------------------------------------------------

(def theorem-ids
  {:T01 0x0001 :T02 0x0002 :T03 0x0003 :T04 0x0004
   :T05 0x0005 :T06 0x0006 :T08 0x0008 :T09 0x0009
   :T10 0x000A :T11 0x000B})

# The coveredTheorems list, exactly as the source defines
# it (8 entries — D5: no T05/T06).
(def covered-theorem-names
  [["T01_StepDeterminism" 0x0001]
   ["T02_ExecutableStepSoundness" 0x0002]
   ["T03_ExecutableStepCompleteness" 0x0003]
   ["T04_WellFormedStatePreservation" 0x0004]
   ["T08_MutationJournalCompleteness" 0x0008]
   ["T09_ReplayDeterminism" 0x0009]
   ["T10_RollbackSoundness" 0x000A]
   ["T11_GenerationMonotonicity" 0x000B]])

(def cert-size 157)
(def backend-field-size 16)

# --- little-endian u32 helpers ---------------------------------------------------

(defn- u32le-range-check [n what]
  (when (or (not (number? n)) (not= n (math/floor n))
            (< n 0) (> n 4294967295))
    (error (string what ": value out of range 0..2^32-1"))))

(defn encode-u32-le [n]
  # 4-byte little-endian unsigned.
  (u32le-range-check n "encode-u32-le")
  (let [buf @""]
    (each i (range 4)
      (buffer/push-byte
        buf (mod (math/floor (/ n (math/pow 2 (* 8 i)))) 256)))
    (string buf)))

(defn decode-u32-le [bytes pos]
  # -> [value new-pos]. Bounds-checked.
  (when (> (+ pos 4) (length bytes))
    (error "decode-u32-le: truncated input"))
  (var acc 0)
  (each i (range 4)
    (set acc (+ acc (* (get bytes (+ pos i)) (math/pow 2 (* 8 i))))))
  [acc (+ pos 4)])

# --- certificate constructor ------------------------------------------------------

(defn make-proof-certificate
  [theorem-id proof-hash theorems-covered machine-state-invariants
   cranelift-backend optimization-level signature public-key]
  # Types only — sizes, ranges and backend membership are
  # valid?'s job (D6), so an invalid certificate can still
  # be built and judged. serialize enforces the field sizes.
  (when (not (number? theorem-id))
    (error "make-proof-certificate: theorem-id must be a number"))
  (when (not (string? proof-hash))
    (error "make-proof-certificate: proof-hash must be a byte string"))
  (when (not (number? theorems-covered))
    (error "make-proof-certificate: theorems-covered must be a number"))
  (when (not (number? machine-state-invariants))
    (error "make-proof-certificate: machine-state-invariants must be a number"))
  (when (not (string? cranelift-backend))
    (error "make-proof-certificate: cranelift-backend must be a string"))
  (when (not (number? optimization-level))
    (error "make-proof-certificate: optimization-level must be a number"))
  (when (not (string? signature))
    (error "make-proof-certificate: signature must be a byte string"))
  (when (not (string? public-key))
    (error "make-proof-certificate: public-key must be a byte string"))
  {:theorem-id theorem-id
   :proof-hash proof-hash
   :theorems-covered theorems-covered
   :machine-state-invariants machine-state-invariants
   :cranelift-backend cranelift-backend
   :optimization-level optimization-level
   :signature signature
   :public-key public-key})

# --- isValid ---------------------------------------------------------------------

(defn valid? [cert]
  # The Lean isValid conjunction, as a boolean (D6).
  (and (= (length (cert :proof-hash)) 32)
       (= (length (cert :signature)) 64)
       (= (length (cert :public-key)) 32)
       (not= (cert :theorems-covered) 0)
       (or (= (cert :cranelift-backend) "x86_64")
           (= (cert :cranelift-backend) "aarch64"))
       (<= (cert :optimization-level) 2)
       (>= (cert :optimization-level) 0)))

# --- serialization ---------------------------------------------------------------

(defn- pad-backend [backend]
  (when (> (length backend) backend-field-size)
    (error "serialize: cranelift-backend longer than 16 bytes"))
  (string backend (string (buffer/new-filled (- backend-field-size (length backend)) 0))))

(defn serialize [cert]
  # Pack into the 157-byte layout (D1).
  (when (not= (length (cert :proof-hash)) 32)
    (error "serialize: proof-hash must be 32 bytes"))
  (when (not= (length (cert :signature)) 64)
    (error "serialize: signature must be 64 bytes"))
  (when (not= (length (cert :public-key)) 32)
    (error "serialize: public-key must be 32 bytes"))
  (when (or (< (cert :optimization-level) 0) (> (cert :optimization-level) 255))
    (error "serialize: optimization-level must fit in a byte"))
  (string (encode-u32-le (cert :theorem-id))
          (cert :proof-hash)
          (encode-u32-le (cert :theorems-covered))
          (encode-u32-le (cert :machine-state-invariants))
          (pad-backend (cert :cranelift-backend))
          (string (buffer/new-filled 1 (cert :optimization-level)))
          (cert :signature)
          (cert :public-key)))

(defn- trim-trailing-nul [s]
  # Strip trailing NUL bytes (K98's backend-string shape).
  (var end (length s))
  (while (and (> end 0) (= (get s (- end 1)) 0))
    (-- end))
  (string/slice s 0 end))

(defn deserialize [data]
  # Unpack the 157-byte layout (D1, D10). Nil unless the
  # length is exactly 157.
  (when (not (string? data))
    (error "deserialize: data must be a byte string"))
  (if (not= (length data) cert-size)
    nil
    (let [[theorem-id _] (decode-u32-le data 0)
          proof-hash (string/slice data 4 36)
          [covered _] (decode-u32-le data 36)
          [invariants _] (decode-u32-le data 40)
          backend (trim-trailing-nul (string/slice data 44 60))
          opt (get data 60)
          signature (string/slice data 61 125)
          public-key (string/slice data 125 157)]
      (make-proof-certificate theorem-id proof-hash covered
                              invariants backend opt
                              signature public-key))))

# --- base64 (pure Janet — D2) ------------------------------------------------------

(def base64-alphabet
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

(defn- base64-value [c]
  # -> 0..63, or nil for an invalid character.
  (cond
    (and (>= c 65) (<= c 90)) (- c 65)
    (and (>= c 97) (<= c 122)) (+ (- c 97) 26)
    (and (>= c 48) (<= c 57)) (+ (- c 48) 52)
    (= c 43) 62
    (= c 47) 63
    nil))

(defn base64-encode [bytes]
  # Plain-int arithmetic throughout (no brshift on doubles).
  (let [buf @""]
    (var i 0)
    (while (< i (length bytes))
      (let [b0 (get bytes i)
            b1 (if (< (+ i 1) (length bytes)) (get bytes (+ i 1)) 0)
            b2 (if (< (+ i 2) (length bytes)) (get bytes (+ i 2)) 0)
            n (+ (* b0 65536) (* b1 256) b2)
            remaining (- (length bytes) i)]
        (buffer/push-byte buf (get base64-alphabet (mod (math/floor (/ n 262144)) 64)))
        (buffer/push-byte buf (get base64-alphabet (mod (math/floor (/ n 4096)) 64)))
        (if (>= remaining 2)
          (buffer/push-byte buf (get base64-alphabet (mod (math/floor (/ n 64)) 64)))
          (buffer/push-byte buf 61)) # "="
        (if (>= remaining 3)
          (buffer/push-byte buf (get base64-alphabet (mod n 64)))
          (buffer/push-byte buf 61))) # "="
      (+= i 3))
    (string buf)))

(defn base64-decode [s]
  # -> byte string, or nil on invalid input.
  (if (or (not (string? s)) (not= (% (length s) 4) 0))
    nil
    (let [buf @""]
      (var i 0)
      (var bad false)
      (while (and (< i (length s)) (not bad))
        (let [c0 (get s i)
              c1 (get s (+ i 1))
              c2 (get s (+ i 2))
              c3 (get s (+ i 3))]
          (if (or (= c0 61) (= c1 61))
            (set bad true)
            (let [v0 (base64-value c0)
                  v1 (base64-value c1)
                  v2 (if (= c2 61) 0 (base64-value c2))
                  v3 (if (= c3 61) 0 (base64-value c3))]
              (if (or (nil? v0) (nil? v1) (nil? v2) (nil? v3)
                      (and (= c2 61) (not= c3 61)))
                (set bad true)
                (let [n (+ (* v0 262144) (* v1 4096) (* v2 64) v3)]
                  (buffer/push-byte buf (mod (math/floor (/ n 65536)) 256))
                  (when (not= c2 61)
                    (buffer/push-byte buf (mod (math/floor (/ n 256)) 256)))
                  (when (not= c3 61)
                    (buffer/push-byte buf (mod n 256))))))))
        (+= i 4))
      (if bad nil (string buf)))))

(defn to-base64-string [cert]
  (base64-encode (serialize cert)))

(defn from-base64-string [s]
  (let [bytes (base64-decode s)]
    (if (nil? bytes)
      nil
      (deserialize bytes))))

# --- theorem coverage ---------------------------------------------------------------

(defn is-covered? [cert theorem-bit]
  (not= (band (cert :theorems-covered) theorem-bit) 0))

(defn covered-theorems [cert]
  # The source's 8-entry list, filtered by coverage (D5).
  (tuple ;(map first
               (filter (fn [[name bit]] (is-covered? cert bit))
                       covered-theorem-names))))

# --- validation ----------------------------------------------------------------------

(defn verify-proof-hash [stored computed]
  # Blake3 comparison: both must be 32 bytes, then equal.
  (if (or (not= (length stored) 32) (not= (length computed) 32))
    false
    (= stored computed)))

(defn compute-proof-hash [proof-term]
  # Blake3(proof_term) via K88 (32 bytes).
  (blake/blake3 proof-term))

(defn signed-message [cert]
  # The 61-byte prefix of the serialization — the defined
  # signed message for this format (D3).
  (string/slice (serialize cert) 0 61))

(defn verify-signature [cert message]
  # Real Ed25519 verification via K92 (D3). The Lean
  # version returns true unconditionally.
  ((ed/ed25519-verify message (cert :signature) (cert :public-key)) :valid))

# The opcode -> theorem-bit table (D4, D11). Each K114
# opcode maps to its governing theorem's ID, used as the
# coverage mask exactly as the Lean isCovered does:
#   T01 step determinism — the pure step ops;
#   T02 executable step soundness — halt;
#   T03 executable step completeness — effect requests;
#   T04 well-formed state preservation — continuations,
#     handlers, raise;
#   T05 frame discipline — closures, calls, frames;
#   T06 reference integrity — cell/code mutation;
#   T08 mutation journal completeness — code install;
#   T10 rollback soundness — rollback;
#   T11 generation monotonicity — generation commit.
# T09 (replay determinism) has no direct opcode: replay is
# a journal property, not a step property. An opcode maps
# to exactly one bit.
(def opcode-theorem-bits
  {:const 0x0001 :lookup 0x0001 :bind 0x0001 :push 0x0001
   :pop 0x0001 :cons 0x0001 :car 0x0001 :cdr 0x0001
   :jump 0x0001 :jump-if-false 0x0001
   :halt 0x0002
   :request-effect 0x0003
   :capture-continuation 0x0004 :restore-continuation 0x0004
   :raise 0x0004 :install-handler 0x0004 :remove-handler 0x0004
   :make-closure 0x0005 :call 0x0005 :tail-call 0x0005
   :return 0x0005 :push-frame 0x0005 :pop-frame 0x0005
   :setcar 0x0006 :setcdr 0x0006 :patch-code 0x0006
   :replace-function 0x0006 :rewrite-dispatch 0x0006
   :define-code 0x0008
   :commit-generation 0x000B
   :rollback-generation 0x000A})

(defn validate-against-bytecode [cert bytecode]
  # Check 1: structure valid. Check 2 (D4): every opcode
  # in the bytecode is covered by the theorems bitmask.
  # Check 3: the stack/heap/generation invariant bits
  # (0x1, 0x2, 0x4) are all set.
  (and (valid? cert)
       (all (fn [instr]
              (let [bit (get opcode-theorem-bits (get instr :opcode))]
                (and (not (nil? bit)) (is-covered? cert bit))))
            bytecode)
       (not= (band (cert :machine-state-invariants) 0x1) 0)
       (not= (band (cert :machine-state-invariants) 0x2) 0)
       (not= (band (cert :machine-state-invariants) 0x4) 0)))

# --- equivalence ----------------------------------------------------------------------

(defn certificate-matches-equivalence [cert eq]
  # The Lean function needs eq.T01_verified and
  # eq.T04_verified (D7).
  (and (= (is-covered? cert (theorem-ids :T01)) (eq :T01-verified))
       (= (is-covered? cert (theorem-ids :T04)) (eq :T04-verified))))
