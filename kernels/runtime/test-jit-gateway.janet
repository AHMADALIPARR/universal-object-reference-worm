# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-jit-gateway.janet — reference
# equivalence tests for K63 (jit-gateway.janet).
#
# References:
#  R1 — backend/snap-os-bridge/jit-gateway.mjs: the three
#       routes, the 400 on missing bytecode, the fallback
#       receipt, the worm/verify stubs, the 404.
#  R2 — FIPS 180-4: SHA-256("abc") =
#       ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad.
#
# Run: janet test-jit-gateway.janet
#      (from kernels/runtime/).

(import ./jit-gateway :as gw)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (deep= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- cid is real SHA-256 (R1, R2) ---
  (check "cid abc" (gw/bytecode-cid "abc")
         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  (check "cid empty" (gw/bytecode-cid "")
         "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")

  # --- fallback receipt (R1; D2) ---
  (check "fallback receipt"
         (gw/fallback-receipt "deadbeef")
         {:cid "deadbeef" :seal "blake3:deadbeef"
          :verified false :note "snap-os not compiled yet"})
  (check "seal-fallback"
         (gw/seal-fallback "abc" "soul-1")
         {:cid "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
          :seal "blake3:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
          :verified false :note "snap-os not compiled yet"})

  # --- seal via injected spawn (R1; D3) ---
  (check "seal-via-bifrost ok"
         (gw/seal-via-bifrost (fn [bc soul] {:ok true :stdout "  SEALED-XYZ\n"}) "abc" "soul-1")
         {:cid "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
          :seal "SEALED-XYZ" :verified true})
  (check "seal-via-bifrost non-zero falls back"
         (gw/seal-via-bifrost (fn [bc soul] {:ok false :stdout ""}) "abc" nil)
         {:cid "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
          :seal "blake3:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
          :verified false :note "snap-os not compiled yet"})
  (check "seal-via-bifrost spawn error falls back"
         (gw/seal-via-bifrost (fn [bc soul] (error "ENOENT")) "abc" "soul-1")
         {:cid "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
          :seal "blake3:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
          :verified false :note "snap-os not compiled yet"})

  # --- POST /api/snap-os/jit (R1) ---
  (check "jit route ok"
         (gw/route-request "POST" "/api/snap-os/jit" {:bytecode "abc"})
         {:status 200
          :body {:result "abc"
                 :cid "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
                 :seal "blake3:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
                 :verified false :note "snap-os not compiled yet"}})
  (check "jit route with soul id + injected seal"
         (gw/route-request "POST" "/api/snap-os/jit" {:bytecode "abc" :soul-id "soul-9"}
                           (fn [bc soul] {:cid (gw/bytecode-cid bc) :seal (string "sealed-for-" soul) :verified true}))
         {:status 200
          :body {:result "abc"
                 :cid "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
                 :seal "sealed-for-soul-9" :verified true}})
  (check "jit route missing bytecode"
         (gw/route-request "POST" "/api/snap-os/jit" {})
         {:status 400 :body {:error "bytecode required"}})
  (check "jit route empty bytecode"
         (gw/route-request "POST" "/api/snap-os/jit" {:bytecode ""})
         {:status 400 :body {:error "bytecode required"}})
  (check "jit route wrong method"
         (gw/route-request "GET" "/api/snap-os/jit" {:bytecode "abc"})
         {:status 404 :body {:error "not found"}})

  # --- GET /api/snap-os/worm/:cid (R1) ---
  (check "worm route"
         (gw/route-request "GET" "/api/snap-os/worm/abc123" {})
         {:status 200
          :body {:cid "abc123" :status "lookup not yet wired to snap-os binary"}})
  (check "worm route empty cid"
         (gw/route-request "GET" "/api/snap-os/worm/" {})
         {:status 200
          :body {:cid "" :status "lookup not yet wired to snap-os binary"}})

  # --- POST /api/snap-os/verify/:cid (R1; D1) ---
  (check "verify route fails closed"
         (gw/route-request "POST" "/api/snap-os/verify/abc123" {})
         {:status 200
          :body {:cid "abc123" :valid false
                 :note "awaiting snap-os binary — NOT verified"}})

  # --- 404 + constants (R1) ---
  (check "unknown route" (gw/route-request "GET" "/nope" {})
         {:status 404 :body {:error "not found"}})
  (check "default port" gw/default-port 8001)
  (check "default bin" gw/default-snap-os-bin "../snap-os/target/release/bifrost")

  (print (string "CHECKS " passed "/" (+ passed failed) " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
