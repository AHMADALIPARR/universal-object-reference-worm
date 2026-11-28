# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The gate passes (error 255) iff all 8 checks pass in order, and the first failing check determines the error code.

# kernels/memory/native-mutation-gate.janet — K27: NASM native
# mutation gate + Blake3/Ed25519 bindings.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/native.cljs
#     (load-native-library! / validate-mutation! /
#      verify-blake3! / verify-ed25519! / native-api)
# See audit/kernels.md K27 and the 13-point analysis there.
#
# The 8-point gate LOGIC is implemented here in Janet (the
# NASM internals are opaque to the CLJS side — it only packs
# buffers and decodes a 2-byte result). Blake3 and Ed25519
# are native interfaces: injected as function arguments, NOT
# reimplemented here (another batch implements pure-Janet
# Blake3/Ed25519).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The CLJS buffer-packing loop is garbled as written
#      (audit K27 point 6): it maps over {offset value}
#      pairs with `(fn [[offset v]] [(offset 0) v])`, which
#      calls the offset as a function of 0 and drops the
#      value's byte width entirely. The packing here is
#      rewritten from the layout comment in the original
#      (audit K27 point 13): u64 LE scalars at offsets
#      0/8/16/24/32, u32 LE operation at 40, reserved zeros
#      at 44-48, digest pointers at 48/56.
#  D2. Digest pointers (offsets 48-56 and 56-64) have no
#      Janet equivalent — there are no raw pointers. The
#      buffer carries zeros there; the gate reads the
#      digests from the event map directly.
#  D3. Error-code table: the original maps code 7 to
#      "Check 8 failed" (codes 0-7 map to checks 1-8, 255
#      is pass). The integration test expects code 8 for a
#      check-8 failure, which contradicts the code (audit
#      K27 point 3). The code's mapping is kept: code 7
#      means check 8 failed; code 8 is never produced.
#  D4. The 8 checks are reconstructed from the error-code
#      table (the NASM check bodies are not in scope):
#        1 target exists in the object store
#        2 old-digest matches the stored digest
#        3 new-digest differs from old-digest (the mutation
#          actually changes the object)
#        4 replacement is well-formed (a table with a
#          non-empty :value)
#        5 every reference in the replacement exists in the
#          store
#        6 replacement code, when present, is a non-empty
#          string
#        7 invariants preserved (the target is not sealed)
#        8 generation is monotonic: generation-after >
#          generation-before and generation-before equals
#          the stored generation.
#      The first failing check (in order 1-8) determines the
#      error code; all pass gives 255.
#  D5. The CLJS functions return promises and reject when
#      the library is not loaded. Janet has no promises;
#      the load state lives in a `native` table and the
#      not-loaded case raises "Native library not loaded",
#      matching the rejection message.
#  D6. `merge` returns a table; struct literals are written
#      out where a result is compared with `=` against a
#      struct.

# --- error-code tables (exact strings from the original) ---

(def mutation-error-messages
  {0 "Check 1 failed: target does not exist"
   1 "Check 2 failed: old_digest mismatch"
   2 "Check 3 failed: new_digest mismatch"
   3 "Check 4 failed: replacement not well-formed"
   4 "Check 5 failed: invalid references"
   5 "Check 6 failed: invalid code"
   6 "Check 7 failed: invariants not preserved"
   7 "Check 8 failed: generation not monotonic"
   255 "All checks passed"})

(defn mutation-error-message [code]
  (get mutation-error-messages code "Unknown error"))

(def blake3-error-messages
  {0 "Digest matches"
   1 "Digest mismatch"
   2 "Invalid input (null or malformed)"})

(defn blake3-error-message [code]
  (get blake3-error-messages code "Unknown error"))

(def ed25519-error-messages
  {0 "Signature is valid"
   1 "Signature is invalid"
   2 "Invalid input"})

(defn ed25519-error-message [code]
  (get ed25519-error-messages code "Unknown error"))

# --- 64-byte mutation buffer packing (layout from the original) ---

(defn u64-byte [v i]
  # i-th little-endian byte of the int/s64 v, as a plain int.
  (scan-number (string (band (brshift v (* 8 i)) 255))))

(defn u32-byte [v i]
  (scan-number (string (band (brshift v (* 8 i)) 255))))

(defn write-u64-le [buf offset v]
  (for i 0 8
    (put buf (+ offset i) (u64-byte (int/s64 v) i)))
  buf)

(defn write-u32-le [buf offset v]
  (for i 0 4
    (put buf (+ offset i) (u32-byte (int/s64 v) i)))
  buf)

(defn pack-mutation-buffer [event]
  # Pack a mutation event into the 64-byte buffer the NASM
  # gate expects. Scalar fields only (see D1/D2).
  (let [buf (buffer/new-filled 64 0)]
    (write-u64-le buf 0 (or (event :mutation-id) 0))
    (write-u64-le buf 8 (or (event :generation-before) 0))
    (write-u64-le buf 16 (or (event :generation-after) 0))
    (write-u64-le buf 24 (or (event :actor) 0))
    (write-u64-le buf 32 (or (event :target) 0))
    (write-u32-le buf 40 (or (event :operation) 0))
    buf))

(defn decode-gate-result [result-buf]
  # A 2-byte result: byte 0 = pass flag, byte 1 = error code.
  # Accepts a buffer or a [pass error-code] tuple.
  (if (tuple? result-buf)
    {:passes? (= (get result-buf 0) 1)
     :error-code (get result-buf 1)}
    {:passes? (= (get result-buf 0) 1)
     :error-code (get result-buf 1)}))

# --- the 8-point gate (Janet implementation, see D4) ---

(defn run-mutation-gate [event object-store]
  # Run the 8 checks in order against the object store.
  # object-store maps target -> {:digest :generation :sealed?}.
  # event: {:mutation-id :generation-before :generation-after
  #         :actor :target :operation :old-digest :new-digest
  #         :replacement {:value :code :references}}.
  # Returns {:passes-gate :error-code :details}.
  (let [target (event :target)
        stored (get object-store target)
        repl (or (event :replacement) {})
        code (cond
               (nil? stored)
               0
               (not= (event :old-digest) (stored :digest))
               1
               (= (event :new-digest) (event :old-digest))
               2
               (or (not (dictionary? repl))
                   (nil? (repl :value))
                   (and (string? (repl :value)) (empty? (repl :value))))
               3
               (not (all (fn [ref] (get object-store ref))
                         (or (repl :references) [])))
               4
               (and (not (nil? (repl :code)))
                    (or (not (string? (repl :code)))
                        (empty? (repl :code))))
               5
               (stored :sealed?)
               6
               (or (<= (event :generation-after)
                       (event :generation-before))
                   (not= (event :generation-before)
                         (stored :generation)))
               7
               255)]
    {:passes-gate (= code 255)
     :error-code code
     :details (mutation-error-message code)}))

# --- native library handle (load state + injected crypto) ---

(defn make-native []
  # A native handle: :loaded? plus the injected crypto fns.
  # :blake3-fn takes a payload and returns a digest string.
  # :ed25519-fn takes (message signature public-key) and
  # returns a boolean. :gate-fn defaults to run-mutation-gate
  # (see D4); a real NASM gate can be substituted.
  @{:loaded? false
    :blake3-fn nil
    :ed25519-fn nil
    :gate-fn run-mutation-gate})

(defn load-native-library! [native blake3-fn ed25519-fn]
  # Record the injected crypto fns and mark the library loaded.
  # Returns true, matching the original's resolved value.
  (put native :blake3-fn blake3-fn)
  (put native :ed25519-fn ed25519-fn)
  (put native :loaded? true)
  true)

(defn lib-loaded? [native]
  (native :loaded?))

(defn ensure-loaded [native]
  (if-not (native :loaded?)
    (error "Native library not loaded")))

# --- the three exported verifications ---

(defn validate-mutation [native mutation-event object-store]
  # Pack the event, run the gate, decode the result.
  # Returns {:passes-gate :error-code :details :native-result}
  # where :native-result is the 2-byte result [pass code].
  (ensure-loaded native)
  (let [buf (pack-mutation-buffer mutation-event)
        gate (or (native :gate-fn) run-mutation-gate)
        result (gate mutation-event object-store)
        code (result :error-code)]
    {:passes-gate (result :passes-gate)
     :error-code code
     :details (result :details)
     :native-result [(if (result :passes-gate) 1 0) code]
     :packed-buffer buf}))

(defn verify-blake3 [native payload expected-digest]
  # hash-fn(payload) is compared with expected-digest.
  # Returns {:digest-valid :error-code :details :native-result}.
  (ensure-loaded native)
  (let [invalid? (or (nil? payload) (nil? expected-digest)
                     (and (string? expected-digest)
                          (empty? expected-digest)))
        code (cond
               invalid? 2
               (= ((native :blake3-fn) payload) expected-digest) 0
               1)]
    {:digest-valid (= code 0)
     :error-code code
     :details (blake3-error-message code)
     :native-result [(if (= code 0) 1 0) code]}))

(defn verify-ed25519 [native message signature public-key]
  # verify-fn(message signature public-key) -> bool.
  # Returns {:signature-valid :error-code :details :native-result}.
  (ensure-loaded native)
  (let [invalid? (or (nil? message) (nil? signature) (nil? public-key)
                     (and (string? signature) (empty? signature))
                     (and (string? public-key) (empty? public-key)))
        code (cond
               invalid? 2
               ((native :ed25519-fn) message signature public-key) 0
               1)]
    {:signature-valid (= code 0)
     :error-code code
     :details (ed25519-error-message code)
     :native-result [(if (= code 0) 1 0) code]}))
