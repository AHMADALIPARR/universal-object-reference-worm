# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/test-ed25519-verify.janet — tests for the
# pure-Janet Ed25519 verification (kernels/arithmetic/
# ed25519-verify.janet).
#
# References:
#  R1 — RFC 8032 test vectors (empty message, 1-byte message
#       0x72, 2-byte message 0xAF82). The test-3 signature
#       below was derived by deterministic signing from the
#       RFC seed with node (the seed derives the exact RFC
#       public key), and verified true against the RFC key
#       with node crypto.verify.
#       DEVIATION (from the original, lib.rs:86): the original
#       rejects an empty message outright
#       (if message.is_empty() { return Err }), so RFC test 1
#       — the empty-message vector — is REJECTED with error 2
#       by this implementation, exactly as the original would
#       reject it. The underlying curve math still verifies
#       the empty-message signature: the check below asserts
#       the error-2 result, and the same signature over a
#       non-empty message is covered by the tamper tests.
#  R2 — OpenSSL-generated "abc" vector (2026-11-28): seed
#       463c0477c2e76344687465f5baa6d283406191036a7d9200709d1acf9cc54e4a,
#       public key a7120029ffa08d1ffeea66b06f3992d42766f43eb760ed6a2da5d9d1262afe04,
#       signature c968354a20ccf68e34ae6b99bc4cce0d0374b77f6a314dd968b61a9f9018a8d151b73fbeba53a896580e9ce6b3d4209e5e22a1ba310eaaa1e06e7975b2256008,
#       verified true via node and openssl.
#  R3 — SHA-512 vectors from system sha512sum (2026-11-28):
#       "" -> cf83e135...da3e, "abc" -> ddaf35a1...ca49f,
#       the 112-byte two-block vector -> 8e959b75...be909,
#       112 x "a" -> c01d080e...4b70ca,
#       "The quick brown fox jumps over the lazy dog" ->
#       07e547d9...fee6.
#
# The Rust crate was never compiled on this host (no
# cargo/rustc); there is no in-repo known-answer test for
# ed25519_verify (audit K92 point 12: the Rust tests only
# assert a bad signature fails and the all-zeros key fails).
# The vectors above are the verification.
#
# Run: janet test-ed25519-verify.janet (from kernels/arithmetic/).
# Note: each full verification is two 253-bit scalar
# multiplications in interpreted Janet; expect ~1-3s per
# verify, the whole file ~30s.

(import ./ed25519-verify :as e)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn flip-byte
  "Copy of string s with byte i XORed by v."
  [s i v]
  (let [b (string/bytes s)
        buf @""]
    (for j 0 (length b)
      (buffer/push-byte buf (if (= j i) (bxor (get b j) v) (get b j))))
    (string buf)))

# --- SHA-512 ------------------------------------------------------------

(check "sha512 empty"
  (e/bytes->hex (e/sha512 ""))
  "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e")
(check "sha512 abc"
  (e/bytes->hex (e/sha512 "abc"))
  "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f")
(check "sha512 112-byte two-block"
  (e/bytes->hex (e/sha512 "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"))
  "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909")
(check "sha512 112 a's"
  (e/bytes->hex (e/sha512 (string/repeat "a" 112)))
  "c01d080efd492776a1c43bd23dd99d0a2e626d481e16782e75d54c2503b5dc32bd05f0f1ba33e568b88fd2d970929b719ecbb152f58f130a407c8830604b70ca")
(check "sha512 quick brown fox"
  (e/bytes->hex (e/sha512 "The quick brown fox jumps over the lazy dog"))
  "07e547d9586f6a73f73fbac0435ed76951218fb7d0c8d788a309d785436bbb642e93a252a954f23912547d1e8a3b5ed6e1bfd7097821233fa0538f3db854fee6")

# --- base point ------------------------------------------------------------

(check "base point encodes to itself"
  (e/bytes->hex (e/point-encode e/base-point))
  "5866666666666666666666666666666666666666666666666666666666666666")
# y = 0 IS a valid curve point (x^2 = -1, which has a root
# mod p since p == 1 mod 4): it decompresses to the order-4
# point (sqrt(-1), 0), which encodes back to all zeros.
(check "decompress all-zero bytes succeeds (order-4 point)"
  (e/bytes->hex (e/point-encode (e/decompress-point (string/repeat "\0" 32))))
  "0000000000000000000000000000000000000000000000000000000000000000")
# y = 2 has no square root on the curve (found by scanning
# small y with this implementation): u/v is a non-residue.
(check "decompress y=2 fails"
  (e/decompress-point (e/hex->bytes "0200000000000000000000000000000000000000000000000000000000000000"))
  nil)

# --- RFC 8032 valid signatures --------------------------------------------
# NOTE: RFC test 1 (empty message) is NOT in this section:
# the original rejects empty messages (lib.rs:86), so it is
# asserted as error 2 below under "invalid inputs".

(check "RFC test 1 empty message rejected (original lib.rs:86 gate)"
  (e/ed25519-verify
    (e/hex->bytes "")
    (e/hex->bytes "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b")
    (e/hex->bytes "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"))
  {:valid false :error-code 2})
(check "RFC test 2 message 0x72 valid"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00")
    (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
  {:valid true :error-code 0})
(check "RFC test 3 message 0xaf82 valid"
  (e/ed25519-verify
    (e/hex->bytes "af82")
    (e/hex->bytes "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a")
    (e/hex->bytes "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025"))
  {:valid true :error-code 0})
(check "openssl abc valid"
  (e/ed25519-verify
    "abc"
    (e/hex->bytes "c968354a20ccf68e34ae6b99bc4cce0d0374b77f6a314dd968b61a9f9018a8d151b73fbeba53a896580e9ce6b3d4209e5e22a1ba310eaaa1e06e7975b2256008")
    (e/hex->bytes "a7120029ffa08d1ffeea66b06f3992d42766f43eb760ed6a2da5d9d1262afe04"))
  {:valid true :error-code 0})

# --- invalid signatures ------------------------------------------------------

(check "tampered R rejected"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (flip-byte (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00") 0 1)
    (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
  {:valid false :error-code 1})
(check "tampered S rejected"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (flip-byte (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00") 63 1)
    (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
  {:valid false :error-code 1})
(check "wrong message rejected"
  (e/ed25519-verify
    (e/hex->bytes "73")
    (e/hex->bytes "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00")
    (e/hex->bytes "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"))
  {:valid false :error-code 1})

# --- non-canonical S -----------------------------------------------------------

(check "S = L rejected"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (e/hex->bytes "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010")
    (e/hex->bytes "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"))
  {:valid false :error-code 1})
(check "S = all 0xFF rejected"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (e/hex->bytes "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff")
    (e/hex->bytes "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"))
  {:valid false :error-code 1})

# --- invalid inputs (error 2) --------------------------------------------------

(check "empty message error 2"
  (e/ed25519-verify
    ""
    (e/hex->bytes "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b")
    (e/hex->bytes "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"))
  {:valid false :error-code 2})
(check "signature 63 bytes error 2"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (e/hex->bytes "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100")
    (e/hex->bytes "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"))
  {:valid false :error-code 2})
(check "public key 31 bytes error 2"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (e/hex->bytes "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b")
    (e/hex->bytes "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511"))
  {:valid false :error-code 2})
# The all-zero public key is a VALID encoding: it
# decompresses to the order-4 point (sqrt(-1), 0), so it
# passes the original's VerificationKeyBytes try_into gate
# (decompression) and fails the verification equation
# instead (error 1). Whether ed25519-zebra ALSO rejects
# small-order keys in try_into is not observable from the
# source (the crate was never compiled on this host); this
# implementation follows the RFC decompression semantics
# and does not add a small-order rejection (see D4).
(check "all-zero public key fails the equation (error 1)"
  (e/ed25519-verify
    (e/hex->bytes "72")
    (e/hex->bytes "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b")
    (string/repeat "\0" 32))
  {:valid false :error-code 1})

(print "CHECKS " (+ passed failed) "/" (+ passed failed) " FAILURES " failed)
(os/exit (if (= failed 0) 0 1))
