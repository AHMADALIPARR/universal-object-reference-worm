# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: compile-with-proof-browser returns "compiled" iff the proof certificate, the Blake3 digest, and the Ed25519 signature all validate.

# kernels/memory/wasm-crypto-bridge.janet — K28: WASM crypto
# bridge: Blake3 / Ed25519 / proof certificates.
#
# Native Janet synthesis of the original ClojureScript:
#   src/snapkitty/lisp/wasm-bridge.cljs
#     (init-wasm! / ensure-wasm-ready / blake3-hash /
#      blake3-verify / ed25519-verify / validate-mutation /
#      validate-proof-certificate / compile-with-proof-browser /
#      update-dashboard-metrics! / diagnostic-report)
# See audit/kernels.md K28 and the 13-point analysis there.
#
# The bridge / marshalling logic is implemented here. The
# crypto itself (Blake3, Ed25519, the 8-point mutation gate,
# the 157-byte certificate structure check) runs in the
# WASM module in the original and is a native interface
# here: the WASM functions are injected as a table of fns
# on the bridge, NOT reimplemented (another batch
# implements pure-Janet Blake3/Ed25519).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The WASM module is injected, not loaded from a JS
#      file. `init-wasm!` takes a loader fn that returns
#      the table of WASM fns (or throws); on success the
#      bridge is marked ready, on failure the error
#      rethrows — matching the original's .then/.catch.
#  D2. Buffer marshalling: the original converts inputs to
#      JS Buffers (arrays pass through, anything else goes
#      through Buffer.from of a string). `to-bytes` does the
#      same for Janet values: strings become byte buffers,
#      buffers pass through, arrays/tuples of byte values
#      become buffers.
#  D3. The injected WASM fns return tables shaped like the
#      WASM result objects: {:valid bool :error-code int}
#      for verify calls, plus :theorem-id /
#      :theorems-covered / :message where the original
#      reads those fields. The error-code -> message
#      mapping stays on the Janet side, exactly as in the
#      original.
#  D4. `compile-with-proof-browser` keeps the original's
#      four steps and error accumulation order (cert,
#      Blake3, Ed25519) and returns "compiled" only when
#      all three validate. The EmojiScript compile step is
#      injected as a fn (source -> {:bytecode ...}).
#      The byte source for the Blake3/Ed25519 checks is
#      the source string itself, as in the original
#      (Buffer.from(.getBytes source)).
#  D5. Browser-only parts are NOT translated: the
#      dashboard DOM write (`update-dashboard-metrics!`)
#      and the browser diagnostics (`diagnostic-report`:
#      userAgent, localStorage, Worker, crypto.subtle)
#      have no meaning outside a browser. The bridge state
#      (:ready?) is still inspectable via `bridge-status`.

# --- error-code messages (exact strings from the original) ---

(def blake3-messages
  {0 "Digest match"
   1 "Digest mismatch"
   2 "Invalid input"})

(def ed25519-messages
  {0 "Signature valid"
   1 "Signature invalid"
   2 "Invalid input"})

(defn blake3-message [code]
  (get blake3-messages code "Unknown error"))

(defn ed25519-message [code]
  (get ed25519-messages code "Unknown error"))

# --- bridge lifecycle ---

(defn make-bridge []
  # A bridge holds the ready flag and the injected WASM fns.
  # :wasm keys: :blake3-hash :blake3-verify :ed25519-verify
  #             :validate-mutation :validate-proof-certificate
  @{:ready? false :wasm nil})

(defn bridge-ready? [bridge]
  (bridge :ready?))

(defn bridge-status [bridge]
  {:wasm-ready? (bridge :ready?)})

(defn init-wasm! [bridge loader-fn]
  # Run the loader; on success store the WASM fns and mark
  # ready; on failure rethrow (the original rethrows after
  # logging). Returns true on success.
  (let [wasm (loader-fn)]
    (put bridge :wasm wasm)
    (put bridge :ready? true)
    true))

(defn ensure-wasm-ready [bridge]
  (if-not (bridge :ready?)
    (error "WASM module not initialized. Call init-wasm! first.")))

# --- marshalling ---

(defn to-bytes [input]
  # Normalize a payload to a byte buffer: buffers pass
  # through, strings become their UTF-8 bytes, arrays/tuples
  # of byte values become buffers.
  (cond
    (buffer? input) input
    (string? input) (buffer input)
    (or (array? input) (tuple? input))
    (let [buf (buffer/new (length input))]
      (each b input (buffer/push-byte buf b))
      buf)
    (error "Cannot convert input to bytes")))

# --- Blake3 ---

(defn blake3-hash [bridge input]
  # Compute the Blake3 digest (32-byte buffer) via the WASM fn.
  (ensure-wasm-ready bridge)
  (let [hash-fn (get-in bridge [:wasm :blake3-hash])
        digest (hash-fn (to-bytes input))]
    (to-bytes digest)))

(defn blake3-verify [bridge payload expected-digest]
  # Returns {:valid? :error-code :message}.
  (ensure-wasm-ready bridge)
  (let [verify-fn (get-in bridge [:wasm :blake3-verify])
        result (verify-fn (to-bytes payload) (to-bytes expected-digest))
        code (result :error-code)]
    {:valid? (result :valid?)
     :error-code code
     :message (blake3-message code)}))

# --- Ed25519 ---

(defn ed25519-verify [bridge message signature public-key]
  # Returns {:valid? :error-code :message}.
  (ensure-wasm-ready bridge)
  (let [verify-fn (get-in bridge [:wasm :ed25519-verify])
        result (verify-fn (to-bytes message) (to-bytes signature)
                          (to-bytes public-key))
        code (result :error-code)]
    {:valid? (result :valid?)
     :error-code code
     :message (ed25519-message code)}))

# --- mutation gate (WASM version) ---

(defn validate-mutation [bridge event-id generation source-hash
                          bytecode-hash native-code-hash actor-signature]
  # Returns {:valid? :error-code :message}; the message is
  # passed through from the WASM result, as in the original.
  (ensure-wasm-ready bridge)
  (let [gate-fn (get-in bridge [:wasm :validate-mutation])
        result (gate-fn event-id generation
                        (to-bytes source-hash) (to-bytes bytecode-hash)
                        (to-bytes native-code-hash)
                        (to-bytes actor-signature))]
    {:valid? (result :valid?)
     :error-code (result :error-code)
     :message (result :message)}))

# --- proof certificates ---

(defn validate-proof-certificate [bridge cert-bytes]
  # Returns {:valid? :theorem-id :theorems-covered
  #          :error-code :message}.
  (ensure-wasm-ready bridge)
  (let [cert-fn (get-in bridge [:wasm :validate-proof-certificate])
        result (cert-fn (to-bytes cert-bytes))]
    {:valid? (result :valid?)
     :theorem-id (result :theorem-id)
     :theorems-covered (result :theorems-covered)
     :error-code (result :error-code)
     :message (result :message)}))

# --- high-level compile pipeline ---

(defn compile-with-proof-browser [bridge source proof-cert compile-fn]
  # source: EmojiScript source string.
  # proof-cert: {:bytes :expected-source-digest :signature
  #              :public-key} — the cert bytes plus the fields
  #              the checks need.
  # compile-fn: source -> {:bytecode ...} (injected compiler).
  # Returns {:status "compiled"|"error" :bytecode :proof-id
  #          :blake3-verified? :ed25519-verified? :errors}
  # or {:status "error" :error <msg>} when a step throws.
  (ensure-wasm-ready bridge)
  (let [[ok result]
        (protect
          (let [compiled (compile-fn source)
                cert-check (validate-proof-certificate
                             bridge (proof-cert :bytes))
                blake3-check (blake3-verify
                               bridge source
                               (proof-cert :expected-source-digest))
                ed25519-check (ed25519-verify
                                bridge source
                                (proof-cert :signature)
                                (proof-cert :public-key))
                errors (let [errs @[]]
                         (when (not (cert-check :valid?))
                           (array/push errs (cert-check :message)))
                         (when (not (blake3-check :valid?))
                           (array/push errs (blake3-check :message)))
                         (when (not (ed25519-check :valid?))
                           (array/push errs (ed25519-check :message)))
                         (tuple ;errs))]
            {:status (if (and (cert-check :valid?)
                              (blake3-check :valid?)
                              (ed25519-check :valid?))
                       "compiled"
                       "error")
             :bytecode (compiled :bytecode)
             :proof-id (cert-check :theorem-id)
             :blake3-verified? (blake3-check :valid?)
             :ed25519-verified? (ed25519-check :valid?)
             :errors errors}))]
    (if ok
      result
      {:status "error" :error (string result)})))
