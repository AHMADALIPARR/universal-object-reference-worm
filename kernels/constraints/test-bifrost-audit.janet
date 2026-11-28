# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/constraints/test-bifrost-audit.janet — reference
# equivalence tests for K77 (Bifrost audit chain).
#
# References:
#  R1 — backend/snap-os/bifrost/src/event.rs tests:
#       cid_deterministic, cid_hex_roundtrip,
#       event_verify_cid_passes, event_verify_sig_passes,
#       event_verify_cid_fails_on_tamper,
#       event_serialise_roundtrip.
#  R2 — backend/snap-os/bifrost/src/worm.rs tests:
#       seal_and_read_roundtrip, cid_is_deterministic,
#       worm_violation_on_duplicate, not_found_on_unknown_cid,
#       meta_records_length, is_sealed_reflects_state.
#  R3 — backend/snap-os/bifrost/src/dag.rs tests:
#       insert_and_get, head_tracks_latest,
#       walk_reconstructs_chain, idempotent_insert.
#  R4 — backend/snap-os/bifrost/src/seal.rs tests:
#       seal_genesis_succeeds, double_genesis_fails,
#       cap_transfer_requires_policy_in_worm,
#       cap_transfer_succeeds_with_sealed_policy,
#       jit_compile_seals_chain, chain_grows_monotonically,
#       event_is_worm_sealed_after_commit, the four
#       context_handoff tests.
#  R5 — backend/snap-os/bifrost/src/verify.rs tests:
#       verify_clean_chain_passes, verify_genesis_only,
#       chain_order_is_newest_first, verify_single_event_clean.
#  R6 — backend/snap-os/bifrost/src/append.rs tests:
#       writer_seals_genesis_on_start, push_sync_commits_event,
#       push_fire_and_forget_eventually_commits,
#       shutdown_flushes_remaining.
#  R7 — backend/snap-os/bifrost/src/bin/bifrost.rs:
#       parse_flags pairs, CLI defaults (chain ./chain,
#       type cap_transfer, opt-level 1, gas 0).
#
# Run: janet test-bifrost-audit.janet (from kernels/constraints/).

(import ./bifrost-audit :as bf)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn check-err [name f want-substr]
  (let [[ok res] (protect (f))]
    (if (and (not ok) (string/find want-substr res))
      (do (++ passed) (print "PASS " name))
      (do (++ failed) (print "FAIL " name " — got " (if ok (string "no error: " res) res))))))

(defn fixed-clock [t]
  (let [cell @{:t t}]
    (fn [] (cell :t))))

(defn make-chain [&opt ts]
  (default ts 1000000)
  (bf/make-bifrost (bf/make-test-signer "test-seed") (fixed-clock ts)))

(defn seal-policy [b bytes]
  (bf/worm-seal-blob! (b :worm) bytes nil))

(defn build-chain [n]
  (let [b (make-chain)]
    (bf/bifrost-seal-genesis! b)
    (when (> n 0)
      (let [policy (seal-policy b "prolog_policy")]
        (each i (range n)
          (bf/bifrost-seal-cap-transfer!
            b (bf/cid-of (string "from" i)) (bf/cid-of (string "to" i))
            (bf/cid-of (string "cap" i)) policy))))
    b))

(defn main [& args]
  # --- R1: CID ---
  (check "cid-deterministic"
         (= (bf/cid-of "hello bifrost") (bf/cid-of "hello bifrost")) true)
  (check "cid-known-sha256"
         (bf/cid-of "abc")
         "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  (check "cid-empty-sha256"
         (bf/cid-of "")
         "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
  (let [c (bf/cid-of "snap-os")]
    (check "cid-hex-roundtrip" (bf/cid-from-hex c) c)
    (check "cid-hex-len" (length c) 64))
  (check-err "cid-from-hex-short"
             (fn [] (bf/cid-from-hex "abc")) "CID hex must be 64 chars, got 3")
  (check "zero-cid" bf/zero-cid (string/repeat "0" 64))

  # --- R1: event verify ---
  (let [b (make-chain)
        signer (b :signer)
        payload (bf/cap-transfer-payload
                  (bf/cid-of "a") (bf/cid-of "b")
                  (bf/cid-of "cap") (bf/cid-of "policy"))
        ev (bf/make-signed-event signer payload (bf/cid-of "prev") 1 1000000)]
    (check "event-verify-cid-passes"
           (let [[ok _] (protect (bf/event-verify-cid ev))] ok) true)
    (check "event-verify-sig-passes"
           (let [[ok _] (protect (bf/event-verify-sig ev signer))] ok) true)
    (check "event-verify-passes"
           (let [[ok _] (protect (bf/event-verify ev signer))] ok) true)
    (let [tampered (merge ev {:height 999})]
      (check-err "event-verify-cid-fails-on-tamper"
                 (fn [] (bf/event-verify-cid tampered)) "CID mismatch"))
    (let [bad-sig (merge ev {:sig (string/repeat "0" 64)})]
      (check-err "event-verify-sig-fails"
                 (fn [] (bf/event-verify-sig bad-sig signer))
                 "signature verification failed"))
    (check "event-json-roundtrip-shape"
           (not (nil? (string/find "\"height\":1" (bf/event-json ev)))) true)
    (check "canonical-envelope-order"
           (bf/canonical-envelope-json 1 1000000 (bf/cid-of "prev")
                                       (signer :pubkey) payload)
           (string "{\"height\":1,\"timestamp\":1000000,\"prev\":\""
                   (bf/cid-of "prev") "\",\"pubkey\":\"" (signer :pubkey)
                   "\",\"payload\":" (bf/payload-json payload) "}")))

  # --- R2: worm ---
  (let [w (bf/make-worm)]
    (check "worm-blob-path"
           (bf/worm-blob-path
             "ab12345678901234567890123456789012345678901234567890123456789012")
           "blobs/ab/ab12345678901234567890123456789012345678901234567890123456789012.bin")
    (let [cid (bf/worm-seal-blob! w "bifrost genesis blob" nil 42)]
      (check "worm-seal-read"
             (bf/worm-read-blob w cid) "bifrost genesis blob")
      (check "worm-cid-is-sha256" cid (bf/cid-of "bifrost genesis blob"))
      (check "worm-is-sealed" (bf/worm-is-sealed? w cid) true)
      (check "worm-meta-len" ((bf/worm-meta w cid) :len) 20)
      (check "worm-meta-sealed-at" ((bf/worm-meta w cid) :sealed-at) 42)
      (check "worm-meta-system-pubkey"
             ((bf/worm-meta w cid) :sealed-by-pubkey) bf/zero-cid)
      (check "worm-blob-count" (bf/worm-blob-count w) 1)
      (check-err "worm-violation-on-duplicate"
                 (fn [] (bf/worm-seal-blob! w "bifrost genesis blob" nil))
                 "WORM violation"))
    (check "worm-not-sealed" (bf/worm-is-sealed? w (bf/cid-of "nope")) false)
    (check-err "worm-not-found"
               (fn [] (bf/worm-read-blob w (bf/cid-of "not in worm")))
               "blob not found"))

  # --- R3: dag ---
  (let [b (make-chain)
        dag (b :dag)
        signer (b :signer)
        g (bf/make-signed-event signer (bf/genesis-payload) nil 0 1)
        e1 (bf/make-signed-event signer
             (bf/jit-compile-payload (bf/cid-of "soulir") (bf/cid-of "wasm") 1 1000)
             (g :cid) 1 1000)
        e2 (bf/make-signed-event signer
             (bf/jit-compile-payload (bf/cid-of "soulir") (bf/cid-of "wasm") 1 1000)
             (e1 :cid) 2 2000)]
    (bf/dag-insert! dag g)
    (check "dag-get" ((bf/dag-get dag (g :cid)) :cid) (g :cid))
    (bf/dag-insert! dag e1)
    (bf/dag-insert! dag e2)
    (check "dag-head" (bf/dag-head dag) (e2 :cid))
    (check "dag-height" (bf/dag-height dag) 2)
    (check "dag-walk" (bf/dag-walk-from dag (e2 :cid))
           [(e2 :cid) (e1 :cid) (g :cid)])
    (bf/dag-insert! dag g)
    (check "dag-idempotent-insert" (bf/dag-event-count dag) 3)
    (check "dag-contains" (bf/dag-contains? dag (g :cid)) true)
    (check "dag-missing" (bf/dag-contains? dag (bf/cid-of "nope")) false))

  # --- R4: sealing engine ---
  (let [b (make-chain)
        cid (bf/bifrost-seal-genesis! b)]
    (check "seal-genesis-head" (bf/dag-head (b :dag)) cid)
    (check "seal-genesis-height" (bf/dag-height (b :dag)) 0)
    (check-err "double-genesis-fails"
               (fn [] (bf/bifrost-seal-genesis! b))
               "genesis event already exists"))
  (let [b (make-chain)]
    (bf/bifrost-seal-genesis! b)
    (check-err "cap-transfer-requires-policy"
               (fn [] (bf/bifrost-seal-cap-transfer!
                        b (bf/cid-of "soul_a") (bf/cid-of "soul_b")
                        (bf/cid-of "cap_x") (bf/cid-of "policy_not_in_worm")))
               "blob not found"))
  (let [b (make-chain)]
    (bf/bifrost-seal-genesis! b)
    (let [policy (seal-policy b "policy")]
      (bf/bifrost-seal-cap-transfer!
        b (bf/cid-of "soul_a") (bf/cid-of "soul_b")
        (bf/cid-of "cap_x") policy)
      (check "cap-transfer-height" (bf/dag-height (b :dag)) 1)))
  (let [b (make-chain)]
    (bf/bifrost-seal-genesis! b)
    (let [soulir (seal-policy b "SoulIR bytecode payload")
          wasm (bf/cid-of "compiled native code")
          cid (bf/bifrost-seal-jit-compile! b soulir wasm 1 42000)
          ev (bf/dag-get (b :dag) cid)]
      (check "jit-compile-height" (ev :height) 1)
      (check "jit-compile-opt" ((ev :payload) :opt-level) 1)
      (check "jit-compile-gas" ((ev :payload) :gas-estimate) 42000)))
  (let [b (make-chain)]
    (bf/bifrost-seal-genesis! b)
    (let [policy (seal-policy b "pol")]
      (each i (range 1 6)
        (bf/bifrost-seal-cap-transfer!
          b (bf/cid-of (string i)) (bf/cid-of (string (+ i 1)))
          (bf/cid-of (string (+ i 2))) policy)
        (check (string "chain-grows-" i) (bf/dag-height (b :dag)) i))))
  (let [b (make-chain)
        head (bf/bifrost-seal-genesis! b)
        ev (bf/dag-get (b :dag) head)]
    (check "event-worm-sealed-after-commit"
           (bf/worm-is-sealed? (b :worm) (bf/cid-of (bf/event-json ev))) true))
  (let [b (make-chain)]
    (bf/bifrost-seal-genesis! b)
    (check-err "handoff-requires-context"
               (fn [] (bf/bifrost-seal-context-handoff!
                        b (bf/cid-of "a") (bf/cid-of "b")
                        (bf/cid-of "context_not_in_worm") 0 1 nil))
               "blob not found")
    (let [ctx (seal-policy b "full session state")]
      (check-err "handoff-requires-summary"
                 (fn [] (bf/bifrost-seal-context-handoff!
                          b (bf/cid-of "a") (bf/cid-of "b")
                          ctx 0 1 (bf/cid-of "summary_not_in_worm")))
                 "blob not found")
      (bf/bifrost-seal-context-handoff!
        b (bf/cid-of "a") (bf/cid-of "b") ctx 1 1 nil)
      (check "handoff-height" (bf/dag-height (b :dag)) 1)))
  (let [b (make-chain)]
    # D6: seal_payload bypasses preconditions and starts at 0.
    (let [cid (bf/bifrost-seal-payload!
                b (bf/cap-transfer-payload bf/zero-cid bf/zero-cid
                                           bf/zero-cid bf/zero-cid))]
      (check "seal-payload-height-0"
             ((bf/dag-get (b :dag) cid) :height) 0)))

  # --- R5: verify chain ---
  (let [b (build-chain 3)
        head (bf/dag-head (b :dag))
        report (bf/verify-chain head (b :dag) (b :worm) (b :signer))]
    (check "verify-clean-ok" (report :ok) true)
    (check "verify-clean-count" (report :event-count) 4)
    (check "verify-clean-height" (report :height) 3)
    (check "verify-clean-chain-head" (get (report :chain) 0) head))
  (let [b (build-chain 0)
        head (bf/dag-head (b :dag))
        report (bf/verify-chain head (b :dag) (b :worm) (b :signer))]
    (check "verify-genesis-ok" (report :ok) true)
    (check "verify-genesis-count" (report :event-count) 1)
    (check "verify-genesis-height" (report :height) 0))
  (let [b (build-chain 1)
        head (bf/dag-head (b :dag))
        ev (bf/dag-get (b :dag) head)]
    (check "verify-single-event-clean"
           (bf/verify-event-errors ev (b :worm) (b :signer)) []))
  # Tampered height: CID mismatch lands in the report.
  (let [b (build-chain 1)
        head (bf/dag-head (b :dag))
        ev (bf/dag-get (b :dag) head)
        tampered (merge ev {:height 999})]
    (put (b :dag) :events
         (do (let [t @{}]
               (each [k v] (pairs ((b :dag) :events)) (put t k v))
               (put t head tampered)
               t)))
    (let [report (bf/verify-chain head (b :dag) (b :worm) (b :signer))]
      (check "verify-tamper-not-ok" (report :ok) false)
      (check "verify-tamper-cid-error"
             (not (nil? (string/find "CID mismatch" (get (report :errors) 0)))) true)))
  # Broken chain: prev missing from the DAG.
  (let [b (build-chain 1)
        head (bf/dag-head (b :dag))
        ev (bf/dag-get (b :dag) head)
        orphan (merge ev {:prev (bf/cid-of "ghost")})]
    (put (b :dag) :events
         (do (let [t @{}]
               (each [k v] (pairs ((b :dag) :events)) (put t k v))
               (put t head orphan)
               t)))
    # The orphan's CID no longer matches (prev changed), so
    # the report carries both the CID error and the break.
    (let [report (bf/verify-chain head (b :dag) (b :worm) (b :signer))]
      (check "verify-broken-not-ok" (report :ok) false)
      (var found false)
      (each e (report :errors)
        (when (string/find "broken chain" e) (set found true)))
      (check "verify-broken-error" found true)))
  # WORM containment: a well-signed event whose policy CID
  # was never sealed fails verify_event.
  (let [b (make-chain)
        signer (b :signer)
        payload (bf/cap-transfer-payload
                  (bf/cid-of "a") (bf/cid-of "b")
                  (bf/cid-of "cap") (bf/cid-of "unseealed-policy"))
        ev (bf/make-signed-event signer payload nil 0 1000000)
        errors (bf/verify-event-errors ev (b :worm) signer)]
    (check "verify-worm-containment-count" (length errors) 1)
    (check "verify-worm-containment-msg"
           (not (nil? (string/find "not in WORM_FS" (get errors 0)))) true))
  # Genesis zero-CID policy is skipped by containment.
  (let [b (make-chain)
        signer (b :signer)
        ev (bf/make-signed-event signer (bf/genesis-payload) nil 0 1000000)]
    (check "verify-genesis-zero-policy-skipped"
           (bf/verify-event-errors ev (b :worm) signer) []))

  # --- R6: append queue ---
  (let [b (make-chain)
        q (bf/make-append-queue b)]
    (check "writer-seals-genesis" (nil? (bf/append-head q)) false)
    (let [head-before (bf/append-head q)
          cid (bf/append-push-sync!
                q (bf/cap-transfer-payload bf/zero-cid bf/zero-cid
                                           bf/zero-cid bf/zero-cid))]
      (check "push-sync-advances-head" (= cid head-before) false)
      (check "push-sync-head" (bf/append-head q) cid)
      (check "push-sync-depth" (bf/append-queue-depth q) 0))
    (bf/append-shutdown! q)
    (check "shutdown-stopped" (q :stopped) true))
  (let [b (make-chain)
        q (bf/make-append-queue b)
        head-before (bf/append-head q)]
    (bf/append-push! q (bf/cap-transfer-payload bf/zero-cid bf/zero-cid
                                                bf/zero-cid bf/zero-cid))
    (check "push-queues" (bf/append-queue-depth q) 1)
    (check "push-no-commit-yet" (bf/append-head q) head-before)
    (bf/append-drain! q)
    (check "drain-commits" (= (bf/append-head q) head-before) false)
    (bf/append-shutdown! q))
  (let [b (make-chain)
        q (bf/make-append-queue b)]
    (each _ (range 10)
      (bf/append-push! q (bf/cap-transfer-payload bf/zero-cid bf/zero-cid
                                                  bf/zero-cid bf/zero-cid)))
    (let [last (bf/append-push-sync!
                 q (bf/cap-transfer-payload bf/zero-cid bf/zero-cid
                                            bf/zero-cid bf/zero-cid))]
      (check "shutdown-flush-last" (= last bf/zero-cid) false)
      (check "shutdown-flush-depth" (bf/append-queue-depth q) 0))
    (bf/append-shutdown! q))

  # --- R7: CLI ---
  (let [flags (bf/parse-flags ["--chain" "./chain" "--type" "jit_compile"
                               "--gas" "42000" "--opt-level" "1"])]
    (check "parse-flags-chain" (flags "chain") "./chain")
    (check "parse-flags-type" (flags "type") "jit_compile")
    (check "parse-flags-gas" (flags "gas") "42000")
    (check "parse-flags-opt" (flags "opt-level") "1"))
  (check "parse-flags-skips-positional"
         (table/to-struct (bf/parse-flags ["seal" "--chain" "x"])) {"chain" "x"})
  (check "cli-defaults"
         [bf/cli-default-chain bf/cli-default-type
          bf/cli-default-opt-level bf/cli-default-gas]
         ["./chain" "cap_transfer" 1 0])
  (let [b (build-chain 1)
        head (bf/dag-head (b :dag))
        report (bf/verify-chain head (b :dag) (b :worm) (b :signer))
        text (bf/verify-report-text report)]
    (check "report-text-ok"
           (not (nil? (string/find "status: OK" text))) true)
    (check "report-text-head"
           (not (nil? (string/find (string "head:   " head) text))) true)
    (check "report-text-height"
           (not (nil? (string/find "height: 1" text))) true))
  (check "flush-constants" [bf/flush-batch bf/flush-timeout-ms] [1024 100])
  (check "dag-keys" [bf/key-head bf/key-height] ["__head__" "__height__"])

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
