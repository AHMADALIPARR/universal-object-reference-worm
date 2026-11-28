# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: verify-blake3-prod returns valid iff BLAKE3(payload) equals the expected 32-byte digest byte-for-byte (error 0 = match, 1 = mismatch, 2 = invalid input).

# kernels/arithmetic/blake3-verify-prod.janet — BLAKE3 verification
# for the NASM PRODUCTION variant (K91), implemented in Janet.
#
# Original: native/digest-verifier-prod.asm (blake3_verify),
#   real verification via libblake3 (extern
#   blake3_hasher_init / update / finalize). The NASM was
#   never assembled or linked on this host (no .o, no
#   binding-prod.so in the tree); the hash here is the
#   pure-Janet BLAKE3 (K88), verified against the official
#   test vectors and the committed WASM oracle.
#
# Production defects DOCUMENTED here (exact source evidence;
# the Janet version does not reproduce them):
#  D1 — stack-layout overlap (audit K91 point 7):
#       digest-verifier-prod.asm:61
#         "lea rax, [rbp - 64]  ; rax = hasher_buffer*"
#       digest-verifier-prod.asm:73
#         "lea rsi, [rbp - 32]  ; rsi = output_buffer*"
#       with only "sub rsp, 64" of stack: the hasher occupies
#       [rbp-64..rbp] and the output [rbp-32..rbp] — the
#       output buffer overlaps the hasher's upper 32 bytes,
#       so finalize writes the digest over the hasher struct.
#       (The hasher is dead after finalize, so the compare
#       still reads the intended bytes, but the layout is
#       wrong as written.) Janet has no stack buffers; there
#       is nothing to overlap.
#  D2 — callee-saved registers: the prod variant uses r12/r13
#       as saved parameters without preserving them (SysV
#       violation; audit K91 point 7). Janet has no registers.
#  D3 — unsafe null-r8 write: the invalid-input path writes
#       via r12 (the saved r8), so a NULL result pointer
#       faults instead of returning error 2 (audit K91
#       point 9). The Janet version takes values, not
#       pointers; there is no null-result fault.
#  D4 — no 32-byte length check on the expected digest (the
#       length is assumed by convention; audit K91 point 9).
#       The Janet version ADDS the check: a digest != 32
#       bytes returns error 2, as K89 does.
#  D5 — the prod compare loop EARLY-EXITS on the first
#       differing byte (digest-verifier-prod.asm:92
#       "jne .blake3_mismatch" inside the loop), unlike the
#       WASM variant's full loop (audit K89 point 12). The
#       Janet version keeps the prod's early-exit shape (the
#       while loop stops at the first mismatch); the VERDICT
#       is identical to K89's full-loop verdict on every
#       input, which the tests prove (equivalence).
#
# Public API:
#   (verify-blake3-prod payload expected-digest)
#     -> {:valid bool :error-code int}

(import ./blake3 :as b3)

# Provenance is branch-qualified: the original lives on
# preserved/original-bridge (dir native), not in the working tree.
(def prod-evidence
  {:branch "preserved/original-bridge"
   :dir "native"
   :file "digest-verifier-prod.asm"
   :symbol "blake3_verify"
   :lines
   ["61: lea rax, [rbp - 64]  ; rax = hasher_buffer*"
    "73: lea rsi, [rbp - 32]  ; rsi = output_buffer* (overlaps hasher)"
    "92: jne .blake3_mismatch  (compare loop early-exits)"
    "98: mov byte [r12 + 0], 1  ; digest_valid = 1"]
   :defects ["stack overlap: output [rbp-32] inside hasher [rbp-64]"
             "r12/r13 callee-saved not preserved"
             "null-r8 invalid-input write faults"
             "no 32-byte digest length check (added in Janet)"]})

(defn verify-blake3-prod
  "BLAKE3 verification with the production variant's contract
   and early-exit compare shape. Error 0 = match, 1 =
   mismatch, 2 = invalid input (empty payload, empty digest,
   or digest != 32 bytes — the length check is added here,
   see D4)."
  [payload expected-digest]
  (if (or (= (length payload) 0)
          (= (length expected-digest) 0)
          (not= (length expected-digest) 32))
    {:valid false :error-code 2}
    (let [computed (b3/blake3 payload)
          cb (string/bytes computed)
          eb (string/bytes expected-digest)]
      (var i 0)
      (var ok true)
      (while (and ok (< i 32))
        (when (not= (get cb i) (get eb i))
          (set ok false))
        (++ i))
      {:valid ok
       :error-code (if ok 0 1)})))
