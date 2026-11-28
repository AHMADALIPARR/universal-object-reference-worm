# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: The verify endpoint always returns valid false, so an unverified claim is never reported valid, and a seal is reported verified true only when the injected bifrost spawn succeeds.

# kernels/runtime/jit-gateway.janet — K63: JIT HTTP gateway.
#
# Native Janet synthesis of:
#   backend/snap-os-bridge/jit-gateway.mjs
#     (createServer routes, readBody, sealToBifrost,
#      respond; PORT / SNAP_OS_BIN from env)
#
# The HTTP transport is NOT reimplemented here: route-request
# is a pure function over (method, pathname, parsed body)
# returning {:status :body}, and the seal step is injected
# as a function (bytecode, soul-id) -> seal receipt. A real
# server wires route-request to its listener; a real bifrost
# spawn wires seal-via-bifrost.
#
# Deviations from the original (each documented):
#  D1. The verify stub FAILS CLOSED. The original returns
#      {valid: true, note: "awaiting snap-os binary"} for
#      an UNVERIFIED claim. The Janet port returns
#      {valid: false, note: "awaiting snap-os binary —
#      NOT verified"} — an unverified claim must never be
#      reported valid (audit K63 point 13).
#  D2. The fallback seal string "blake3:<cid>" is preserved
#      verbatim as the deterministic receipt, but the cid
#      is SHA-256, not blake3 (audit K63 point 2). The
#      label is wrong in the original; it is kept here only
#      so a caller comparing receipts byte-for-byte still
#      matches, and it is NOT presented as a blake3 digest.
#  D3. The bifrost spawn is a retained native interface:
#      seal-via-bifrost takes a spawn function
#      (bytecode, soul-id) -> {:ok bool :stdout string}.
#      The built-in default seal function is seal-fallback
#      (the deterministic receipt); no subprocess is
#      spawned from this module.
#  D4. Body parsing (JSON) is the caller's job: route-request
#      takes the already-parsed body struct. An unparseable
#      body parses to {} in the original (readBody catch),
#      which then fails the bytecode check with 400.
#  D5. The soul id comes from body :soul-id (the original
#      reads body.soul_id). The gateway defaults it to
#      "anonymous" when the seal function is invoked.
#  D6. Query strings are stripped by the caller: route-request
#      takes the pathname only (the original uses
#      new URL(req.url).pathname).

(import ../../worm/worm_sha256 :as crypto)

(def default-port 8001)
(def default-snap-os-bin "../snap-os/target/release/bifrost")
(def fallback-note "snap-os not compiled yet")

# cid = SHA-256(bytecode), hex.
(defn bytecode-cid [bytecode] (crypto/sha256 bytecode))

# The deterministic fallback receipt (D2).
(defn fallback-receipt [cid]
  {:cid cid
   :seal (string "blake3:" cid)
   :verified false
   :note fallback-note})

# Default seal function: cid + deterministic fallback (D3).
(defn seal-fallback [bytecode soul-id]
  (fallback-receipt (bytecode-cid bytecode)))

# Seal via an injected bifrost spawn (D3). spawn-fn takes
# (bytecode, soul-id) and returns {:ok bool :stdout string};
# a spawn error is reported as {:ok false} by the caller.
# On success the receipt is {cid, seal: stdout, verified:
# true}; on failure the deterministic fallback is returned.
(defn seal-via-bifrost [spawn-fn bytecode soul-id]
  (let [cid (bytecode-cid bytecode)
        res (try (spawn-fn bytecode (or soul-id "anonymous"))
                 ([e] {:ok false}))]
    (if (res :ok)
      {:cid cid :seal (string/trim (res :stdout)) :verified true}
      (fallback-receipt cid))))

# --- Routing (original: the createServer callback) ---

(defn route-request [method pathname body &opt seal-fn]
  (default seal-fn seal-fallback)
  (cond
    (and (= method "POST") (= pathname "/api/snap-os/jit"))
    (let [bytecode (get body :bytecode)]
      (if (or (nil? bytecode) (= bytecode ""))
        {:status 400 :body {:error "bytecode required"}}
        (let [seal (seal-fn bytecode (get body :soul-id))]
          {:status 200
           :body (struct :result bytecode ;(kvs seal))})))
    (and (= method "GET") (string/has-prefix? "/api/snap-os/worm/" pathname))
    {:status 200
     :body {:cid (string/slice pathname (length "/api/snap-os/worm/"))
            :status "lookup not yet wired to snap-os binary"}}
    (and (= method "POST") (string/has-prefix? "/api/snap-os/verify/" pathname))
    # D1: fail closed — never valid:true for an unverified claim.
    {:status 200
     :body {:cid (string/slice pathname (length "/api/snap-os/verify/"))
            :valid false
            :note "awaiting snap-os binary — NOT verified"}}
    {:status 404 :body {:error "not found"}}))
