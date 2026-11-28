# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Every event CID is the SHA-256 of its canonical envelope bytes, and a WORM blob once sealed can never be overwritten -- re-reading it re-checks that its bytes still hash to its CID.

# kernels/constraints/bifrost-audit.janet — K77: Bifrost
# audit chain (CID / seal / DAG / WORM / verify).
#
# Native Janet synthesis of the originals:
#   backend/snap-os/bifrost/src/event.rs
#     (Cid / Sig / PubKey / EventPayload /
#      CanonicalEnvelope / Event::verify_cid /
#      verify_sig / verify)
#   backend/snap-os/bifrost/src/dag.rs (DagStore)
#   backend/snap-os/bifrost/src/worm.rs (WormFs / BlobMeta)
#   backend/snap-os/bifrost/src/seal.rs (Bifrost commit
#     protocol: seal_genesis / seal_cap_transfer /
#     seal_jit_compile / seal_context_handoff / seal_payload)
#   backend/snap-os/bifrost/src/verify.rs (verify_chain /
#     verify_event / VerifyReport)
#   backend/snap-os/bifrost/src/append.rs (AppendQueue /
#     BifrostWriter / drain_loop)
#   backend/snap-os/bifrost/src/bin/bifrost.rs (CLI:
#     seal / verify / head, parse_flags, defaults)
#   backend/snap-os/bifrost/src/error.rs (BifrostError)
# See audit/kernels.md K77.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: the DAG and WORM stores are Janet tables (no
# sled, no filesystem — see D3); events are structs;
# CIDs are 64-char lowercase hex strings.
#
# Relationship to K41/K64 seal chains (audit K77 point
# 13d): K41 (arithmetic/worm-seal.janet) seals governance
# events with djb2 + SHA-256 and a recomputing verifier;
# K64 (arithmetic/gitlab-worm-chain.janet) seals GitLab
# events with a SHA-256 chain and restart-resume. This
# kernel implements the BIFROST chain from ITS OWN
# source: the canonical-envelope field order
# (height/timestamp/prev/pubkey/payload), the
# __head__/__height__ DAG keys, the blobs/<xx>/<hex>.bin
# sharding, and the BlobMeta fields. It shares only the
# hash primitive (the repo's worm_sha256 module) with
# K41/K64 — the chain format is not consolidated with
# them, because the formats differ (envelope JSON vs
# ordered-pairs JSON vs GitLab entries).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. CID = SHA-256, not blake3. The original hashes
#      with blake3-256; this Janet build has no blake3.
#      The hash comes from the repo's own worm_sha256
#      native module (the same module the UORW chain
#      uses). The CID is still 32 bytes, hex-encoded,
#      computed over the same canonical JSON bytes; only
#      the hash function differs, so a Janet CID does not
#      equal the Rust CID for the same bytes.
#  D2. Ed25519 is a retained native interface. Signing
#      and verification go through an injected signer
#      table {:pubkey <hex> :sign <fn [cid] -> sig-hex>
#      :verify <fn [pubkey cid sig] -> bool>}. The
#      default signer (make-test-signer) is a
#      deterministic SHA-256 keyed scheme (sig =
#      sha256(pubkey || ":" || cid)) for testing — it is
#      NOT Ed25519 and must not be presented as such.
#  D3. sled + filesystem are retained interfaces. The
#      DAG and WORM stores are in-memory Janet tables
#      with the same keys, ids and semantics (idempotent
#      insert, head/height tracking, duplicate-seal
#      rejection, CID check on read). No files are
#      written; blob-path returns the layout path string.
#  D4. Timestamps are injected (a :now fn returning unix
#      seconds, default os/time); the tests pass a fixed
#      clock so CIDs are deterministic.
#  D5. The append queue is synchronous. Rust drains on a
#      background thread (flush at 1024 events or
#      100 ms, 1 ms idle sleep). Janet has no threads
#      here: push queues, push-sync and shutdown drain
#      immediately, and drain! flushes on demand. The
#      batch constants (1024 / 100 ms) are preserved as
#      data; the timeout is not enforced.
#  D6. seal_payload's precondition bypass is preserved:
#      it seals any payload with no checks and height 0
#      when there is no prev (audit K77 point 3). Call
#      the checked seal_* fns instead.
#  D7. make_immutable is chmod a-w in Rust (the
#      documented ext4 FS_IMMUTABLE_FL is NOT
#      implemented there either); there is no filesystem
#      here, so immutability is the CID check alone.
#  D8. The per-open fresh key is preserved as a
#      behaviour: make-bifrost with no signer generates a
#      fresh test signer (a new identity each open), like
#      Rust's SigningKey::generate on every open. Pass
#      an explicit signer for a stable identity.

(import ../../worm/worm_sha256 :as crypto)

(def zero-cid (string/repeat "0" 64))
(def flush-batch 1024)
(def flush-timeout-ms 100)
(def key-head "__head__")
(def key-height "__height__")

(defn cid-of [bytes]
  (crypto/sha256 bytes))

(defn cid-zero? [cid] (= cid zero-cid))

(defn cid-from-hex [s]
  (when (not= (length s) 64)
    (error (string "CID hex must be 64 chars, got " (length s))))
  (var ok true)
  (each b (string/bytes s)
    (when (not (or (and (>= b 48) (<= b 57))
                   (and (>= b 97) (<= b 102))
                   (and (>= b 65) (<= b 70))))
      (set ok false)))
  (when (not ok)
    (error (string "CID hex must be 64 chars, got " (length s))))
  (string/ascii-lower s))

# --- minimal ordered JSON encoder ---

(defn- json-escape [s]
  (let [buf @""]
    (each b (string/bytes s)
      (cond
        (= b 34) (buffer/push-string buf "\\\"")
        (= b 92) (buffer/push-string buf "\\\\")
        (= b 10) (buffer/push-string buf "\\n")
        (= b 13) (buffer/push-string buf "\\r")
        (= b 9) (buffer/push-string buf "\\t")
        (< b 32) (buffer/push-string buf (string/format "\\u%04x" b))
        (buffer/push-byte buf b)))
    (string buf)))

(defn- json-str [s]
  (string "\"" (json-escape s) "\""))

(defn payload-json [payload]
  (let [kind (payload :kind)]
    (cond
      (= kind :cap-transfer)
      (string "{\"type\":\"cap_transfer\",\"from\":" (json-str (payload :from))
              ",\"to\":" (json-str (payload :to))
              ",\"cap_hash\":" (json-str (payload :cap-hash))
              ",\"policy_cid\":" (json-str (payload :policy-cid)) "}")

      (= kind :jit-compile)
      (string "{\"type\":\"jit_compile\",\"soulir_cid\":" (json-str (payload :soulir-cid))
              ",\"wasm_cid\":" (json-str (payload :wasm-cid))
              ",\"opt_level\":" (payload :opt-level)
              ",\"gas_estimate\":" (payload :gas-estimate) "}")

      (= kind :context-handoff)
      (string "{\"type\":\"context_handoff\",\"from_agent\":" (json-str (payload :from-agent))
              ",\"to_agent\":" (json-str (payload :to-agent))
              ",\"context_cid\":" (json-str (payload :context-cid))
              ",\"epoch\":" (payload :epoch)
              ",\"schema_version\":" (payload :schema-version)
              ",\"summary_cid\":" (if (nil? (payload :summary-cid))
                                    "null"
                                    (json-str (payload :summary-cid))) "}")

      (error (string "unknown payload kind: " kind)))))

(defn canonical-envelope-json [height timestamp prev pubkey payload]
  (string "{\"height\":" height
          ",\"timestamp\":" timestamp
          ",\"prev\":" (if (nil? prev) "null" (json-str prev))
          ",\"pubkey\":" (json-str pubkey)
          ",\"payload\":" (payload-json payload) "}"))

(defn event-json [event]
  (string "{\"cid\":" (json-str (event :cid))
          ",\"prev\":" (if (nil? (event :prev)) "null" (json-str (event :prev)))
          ",\"payload\":" (payload-json (event :payload))
          ",\"sig\":" (json-str (event :sig))
          ",\"pubkey\":" (json-str (event :pubkey))
          ",\"height\":" (event :height)
          ",\"timestamp\":" (event :timestamp) "}"))

(defn cap-transfer-payload [from to cap-hash policy-cid]
  {:kind :cap-transfer :from from :to to
   :cap-hash cap-hash :policy-cid policy-cid})

(defn jit-compile-payload [soulir-cid wasm-cid opt-level gas-estimate]
  {:kind :jit-compile :soulir-cid soulir-cid :wasm-cid wasm-cid
   :opt-level opt-level :gas-estimate gas-estimate})

(defn context-handoff-payload [from-agent to-agent context-cid epoch schema-version summary-cid]
  {:kind :context-handoff :from-agent from-agent :to-agent to-agent
   :context-cid context-cid :epoch epoch
   :schema-version schema-version :summary-cid summary-cid})

(defn genesis-payload []
  (cap-transfer-payload zero-cid zero-cid zero-cid zero-cid))

# --- Signer (D2) ---

(defn make-test-signer [seed]
  # Deterministic SHA-256 keyed scheme for tests. The
  # pubkey is sha256("pubkey:" + seed); the signature is
  # sha256(pubkey + ":" + cid). NOT Ed25519.
  (let [pubkey (crypto/sha256 (string "pubkey:" seed))]
    {:pubkey pubkey
     :sign (fn [cid] (crypto/sha256 (string pubkey ":" cid)))
     :verify (fn [pk cid sig]
               (= sig (crypto/sha256 (string pk ":" cid))))}))

(defn signer-pubkey [signer] (signer :pubkey))

(defn signer-sign [signer cid] ((signer :sign) cid))

(defn signer-verify [signer pubkey cid sig]
  ((signer :verify) pubkey cid sig))

# --- Event construction / verification ---

(defn make-signed-event [signer payload prev height timestamp]
  (let [pubkey (signer :pubkey)
        canonical (canonical-envelope-json
                    height timestamp prev pubkey payload)
        cid (cid-of canonical)
        sig (signer-sign signer cid)]
    {:cid cid :prev prev :payload payload :sig sig
     :pubkey pubkey :height height :timestamp timestamp}))

(defn event-canonical-bytes [event]
  (canonical-envelope-json
    (event :height) (event :timestamp) (event :prev)
    (event :pubkey) (event :payload)))

(defn event-verify-cid [event]
  (let [computed (cid-of (event-canonical-bytes event))]
    (when (not= computed (event :cid))
      (error (string "CID mismatch — expected " (event :cid)
                     ", computed " computed)))))

(defn event-verify-sig [event signer]
  (when (not (signer-verify signer (event :pubkey) (event :cid) (event :sig)))
    (error (string "signature verification failed on event " (event :cid)))))

(defn event-verify [event signer]
  (event-verify-cid event)
  (event-verify-sig event signer))

# --- WORM store (D3) ---

(defn make-worm []
  @{:blobs @{} :meta @{}})

(defn worm-blob-path [cid]
  (string "blobs/" (string/slice cid 0 2) "/" cid ".bin"))

(defn worm-seal-blob! [worm bytes sealed-by &opt sealed-at]
  (default sealed-at (os/time))
  (let [cid (cid-of bytes)]
    (when (get (worm :meta) cid)
      (error (string "WORM violation — attempted overwrite of sealed blob " cid)))
    (put (worm :blobs) cid bytes)
    (put (worm :meta) cid
         {:cid cid :len (length bytes) :sealed-at sealed-at
          :sealed-by-pubkey (or sealed-by zero-cid)})
    cid))

(defn worm-read-blob [worm cid]
  (when (nil? (get (worm :meta) cid))
    (error (string "blob not found: " cid)))
  (let [bytes (get (worm :blobs) cid)
        computed (cid-of bytes)]
    (when (not= computed cid)
      (error (string "CID mismatch — expected " cid ", computed " computed)))
    bytes))

(defn worm-meta [worm cid]
  (get (worm :meta) cid))

(defn worm-is-sealed? [worm cid]
  (not (nil? (get (worm :meta) cid))))

(defn worm-blob-count [worm]
  (length (worm :meta)))

# --- DAG store (D3) ---

(defn make-dag []
  @{:events @{} :head nil :height 0})

(defn dag-insert! [dag event]
  (let [key (event :cid)]
    (when (nil? (get (dag :events) key))
      (put (dag :events) key event)
      (put dag :head key)
      (put dag :height (event :height))))
  nil)

(defn dag-get [dag cid]
  (get (dag :events) cid))

(defn dag-head [dag] (dag :head))

(defn dag-height [dag] (dag :height))

(defn dag-contains? [dag cid]
  (not (nil? (get (dag :events) cid))))

(defn dag-walk-from [dag head]
  (let [chain @[]]
    (var cur head)
    (while (not (nil? cur))
      (array/push chain cur)
      (let [ev (dag-get dag cur)]
        (if (nil? ev)
          (set cur nil)
          (set cur (ev :prev)))))
    (tuple ;chain)))

(defn dag-event-count [dag]
  (length (dag :events)))

# --- Verification (verify.rs) ---

(defn- check-worm-containment [event worm errors]
  (let [payload (event :payload)
        kind (payload :kind)]
    (cond
      (= kind :cap-transfer)
      (let [pc (payload :policy-cid)]
        (when (and (not (cid-zero? pc)) (not (worm-is-sealed? worm pc)))
          (array/push errors
            (string "CapTransfer " (event :cid)
                    ": policy_cid " pc " not in WORM_FS"))))

      (= kind :jit-compile)
      (let [sc (payload :soulir-cid)]
        (when (not (worm-is-sealed? worm sc))
          (array/push errors
            (string "JitCompile " (event :cid)
                    ": soulir_cid " sc " not in WORM_FS"))))

      (= kind :context-handoff)
      (do
        (let [cc (payload :context-cid)]
          (when (not (worm-is-sealed? worm cc))
            (array/push errors
              (string "ContextHandoff " (event :cid)
                      ": context_cid " cc " not in WORM_FS"))))
        (let [sc (payload :summary-cid)]
          (when (and (not (nil? sc)) (not (worm-is-sealed? worm sc)))
            (array/push errors
              (string "ContextHandoff " (event :cid)
                      ": summary_cid " sc " not in WORM_FS"))))))))

(defn verify-event-errors [event worm signer]
  (let [errors @[]]
    (let [[ok err] (protect (event-verify-cid event))]
      (when (not ok) (array/push errors err)))
    (let [[ok err] (protect (event-verify-sig event signer))]
      (when (not ok) (array/push errors err)))
    (check-worm-containment event worm errors)
    (tuple ;errors)))

(defn verify-chain [head dag worm signer]
  (let [chain @[]
        errors @[]]
    (var expected-height nil)
    (var cur-cid head)
    (while (not (nil? cur-cid))
      (let [event (dag-get dag cur-cid)]
        (when (nil? event)
          (array/push errors (string "DAG missing event " cur-cid))
          (break))
        (array/push chain cur-cid)
        (let [[ok err] (protect (event-verify-cid event))]
          (when (not ok) (array/push errors err)))
        (let [[ok err] (protect (event-verify-sig event signer))]
          (when (not ok) (array/push errors err)))
        (let [prev (event :prev)
              h (event :height)]
          (cond
            (and (nil? prev) (= h 0)) nil
            (nil? prev)
            (array/push errors
              (string "event " cur-cid " has no prev but height=" h " (expected 0)"))
            (do
              (when (not (dag-contains? dag prev))
                (array/push errors
                  (string "broken chain at " cur-cid ": prev " prev " not in DAG")))
              (when (and (not (nil? expected-height)) (not= h expected-height))
                (array/push errors
                  (string "non-monotone height: event " cur-cid
                          " height=" h " expected=" expected-height))))))
        (check-worm-containment event worm errors)
        (set expected-height (if (= (event :height) 0) nil (- (event :height) 1)))
        (set cur-cid (event :prev))))
    (let [height (if (empty? chain)
                   0
                   (let [ev (dag-get dag (get chain 0))]
                     (if (nil? ev) 0 (ev :height))))]
      {:head head
       :event-count (length chain)
       :height height
       :chain (tuple ;chain)
       :errors (tuple ;errors)
       :ok (empty? errors)})))

# --- Sealing engine (seal.rs) ---

(var open-count 0)

(defn make-bifrost [&opt signer now-fn]
  (default signer
    (do (++ open-count)
        (make-test-signer (string "bifrost-open-" open-count "-" (os/time)))))
  (default now-fn os/time)
  @{:dag (make-dag)
    :worm (make-worm)
    :signer signer
    :now now-fn})

(defn bifrost-pubkey [b] (signer-pubkey (b :signer)))

(defn bifrost-pubkey-cid [b]
  (cid-of (bifrost-pubkey b)))

(defn- bifrost-commit! [b payload prev height]
  (let [timestamp ((b :now))
        event (make-signed-event (b :signer) payload prev height timestamp)]
    (event-verify event (b :signer))
    (let [[ok err] (protect (worm-seal-blob!
                              (b :worm) (event-json event)
                              (bifrost-pubkey b) timestamp))]
      (when (and (not ok)
                 (nil? (string/find "WORM violation" err)))
        (error err)))
    (dag-insert! (b :dag) event)
    (event :cid)))

(defn- bifrost-require-head [b]
  (let [head (dag-head (b :dag))]
    (when (nil? head)
      (error "no genesis event — chain is empty"))
    head))

(defn bifrost-seal-genesis! [b]
  (when (not (nil? (dag-head (b :dag))))
    (error "genesis event already exists"))
  (bifrost-commit! b (genesis-payload) nil 0))

(defn bifrost-seal-cap-transfer! [b from to cap-hash policy-cid]
  (when (not (worm-is-sealed? (b :worm) policy-cid))
    (error (string "blob not found: " policy-cid)))
  (let [prev (bifrost-require-head b)
        height (+ (dag-height (b :dag)) 1)]
    (bifrost-commit! b (cap-transfer-payload from to cap-hash policy-cid)
                     prev height)))

(defn bifrost-seal-jit-compile! [b soulir-cid wasm-cid opt-level gas-estimate]
  (when (not (worm-is-sealed? (b :worm) soulir-cid))
    (error (string "blob not found: " soulir-cid)))
  (let [prev (bifrost-require-head b)
        height (+ (dag-height (b :dag)) 1)]
    (bifrost-commit! b (jit-compile-payload soulir-cid wasm-cid opt-level gas-estimate)
                     prev height)))

(defn bifrost-seal-context-handoff! [b from-agent to-agent context-cid epoch schema-version summary-cid]
  (when (not (worm-is-sealed? (b :worm) context-cid))
    (error (string "blob not found: " context-cid)))
  (when (and (not (nil? summary-cid))
             (not (worm-is-sealed? (b :worm) summary-cid)))
    (error (string "blob not found: " summary-cid)))
  (let [prev (bifrost-require-head b)
        height (+ (dag-height (b :dag)) 1)]
    (bifrost-commit!
      b (context-handoff-payload from-agent to-agent context-cid
                                 epoch schema-version summary-cid)
      prev height)))

(defn bifrost-seal-payload! [b payload]
  # D6: no preconditions; height 0 when there is no prev.
  (let [prev (dag-head (b :dag))
        height (if (nil? prev) 0 (+ (dag-height (b :dag)) 1))]
    (bifrost-commit! b payload prev height)))

# --- Append queue (append.rs, D5) ---

(defn make-append-queue [b]
  (let [q @{:bifrost b :queue @[] :head (dag-head (b :dag)) :stopped false}]
    (when (nil? (q :head))
      (put q :head (bifrost-seal-genesis! b)))
    q))

(defn append-drain! [q]
  # Commit every queued payload in order via seal_payload
  # (the Rust drain_loop calls bifrost.seal_payload).
  (var last-result nil)
  (each req (tuple ;(q :queue))
    (let [[ok res] (protect (bifrost-seal-payload! (q :bifrost) (req :payload)))]
      (set last-result (if ok [:ok res] [:err res]))
      (when ok
        (put q :head res))
      (when (req :reply)
        ((req :reply) (if ok [:ok res] [:err res])))))
  (array/clear (q :queue))
  last-result)

(defn append-push! [q payload]
  (array/push (q :queue) {:payload payload :reply nil})
  nil)

(defn append-push-sync! [q payload]
  # Push and drain immediately (D5: no background thread).
  (let [result-box @{:result nil}]
    (array/push (q :queue)
                {:payload payload
                 :reply (fn [r] (put result-box :result r))})
    (append-drain! q)
    (let [r (result-box :result)]
      (if (= (get r 0) :ok)
        (get r 1)
        (error (get r 1))))))

(defn append-head [q] (q :head))

(defn append-queue-depth [q] (length (q :queue)))

(defn append-shutdown! [q]
  # Flush remaining work, then stop (D5).
  (append-drain! q)
  (put q :stopped true)
  nil)

# --- CLI (bin/bifrost.rs) ---

(defn parse-flags [args]
  (let [flags @{}]
    (var i 0)
    (while (< (+ i 1) (length args))
      (if (string/has-prefix? "--" (get args i))
        (do (put flags (string/slice (get args i) 2) (get args (+ i 1)))
            (+= i 2))
        (++ i)))
    flags))

(defn verify-report-text [report]
  (let [buf @""]
    (buffer/push-string buf (string "head:   " (report :head) "\n"))
    (buffer/push-string buf (string "height: " (report :height) "\n"))
    (buffer/push-string buf (string "events: " (report :event-count) "\n"))
    (if (report :ok)
      (buffer/push-string buf "status: OK\n")
      (do
        (buffer/push-string buf
          (string "status: FAIL (" (length (report :errors)) " errors)\n"))
        (each e (report :errors)
          (buffer/push-string buf (string "  - " e "\n")))))
    (string buf)))

(def cli-default-chain "./chain")
(def cli-default-type "cap_transfer")
(def cli-default-opt-level 1)
(def cli-default-gas 0)
