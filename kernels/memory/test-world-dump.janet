# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-world-dump.janet — reference
# equivalence tests for K55 (world dump / vault /
# checkpoint chain).
#
# References:
#  R1 — backend/lisp-rs/world.rs: WorldDump::new (seal,
#       verify), WorldVault::seal_dump / latest / at_tick
#       / chain_length / verify_chain / tick_count; the
#       Rust tests test_world_dump_seal and
#       test_vault_chain (seal 64 hex chars).
#  R2 — backend/lisp-rs/machine.rs checkpoint/restore:
#       checkpoint chains prev_seal, formats the agent id
#       "<agent> (<reason>)", ticks +1 after sealing;
#       restore sets tick = dump.tick + 1 with a fresh
#       vault; gc marks env roots and sweeps.
#  R3 — K21/K22 overlap (D6): the seal payload uses
#       K21's canonical encoding and verifies through
#       K22's stage-4-verify-integrity; a K21 dump of the
#       same world is deterministic across restore.
#
# Run: janet test-world-dump.janet (from kernels/memory/).

(import ./world-dump :as wd)
(import ./lisp-heap :as heap)
(import ../symbolic/lisp-word :as w)
(import ./world-serializer :as ser)
(import ./world-restore :as restore)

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

(defn hex64? [s]
  (and (= (length s) 64)
       (all (fn [b] (or (and (>= b 48) (<= b 57))
                        (and (>= b 97) (<= b 102))))
            (string/bytes s))))

(defn fresh-state []
  (let [m (wd/make-machine-state "METATRON")]
    # One binding, heap-allocated the Rust way: the env
    # holds a :cons-ptr word so GC marking can follow it.
    (let [hp (m :heap)
          cell (heap/heap-alloc hp (w/int-word 99))
          lst (heap/heap-alloc-list hp [(w/int-word 1) (w/int-word 2)])]
      (w/env-define! (m :env) 0 (w/intern! (m :symbols) "x")
                     (w/cons-ptr-word cell (heap/heap-alloc hp (w/nil-word))))
      (w/env-define! (m :env) 0 (w/intern! (m :symbols) "p") lst))
    m))

(defn main [& args]
  # --- dump seal + verify (R1) ---
  (let [m (fresh-state)
        dump (wd/make-world-dump 0 (m :heap) (m :symbols) (m :env)
                                 nil "METATRON" 1700000000000)]
    (check "dump-verify" (wd/dump-verify dump) true)
    (check "dump-seal-hex64" (hex64? (dump :seal)) true)
    (check "dump-tick" (dump :tick) 0)
    (check "dump-prev-nil" (dump :prev-seal) nil)
    (check "dump-agent" (dump :agent-id) "METATRON")
    (check "dump-stats-total" ((dump :stats) :total-cells) 6)
    # Determinism: same inputs (same fixed timestamp)
    # give the same seal.
    (let [m2 (fresh-state)
          dump2 (wd/make-world-dump 0 (m2 :heap) (m2 :symbols) (m2 :env)
                                    nil "METATRON" 1700000000000)]
      (check "dump-deterministic" (dump2 :seal) (dump :seal)))
    # D1: two heaps with IDENTICAL stats but different
    # contents seal DIFFERENTLY (the Rust stats-only seal
    # would collide here).
    (let [h1 (heap/make-heap)
          h2 (heap/make-heap)]
      (heap/heap-alloc h1 (w/int-word 1))
      (heap/heap-alloc h1 (w/int-word 2))
      (heap/heap-alloc h2 (w/int-word 1))
      (heap/heap-alloc h2 (w/int-word 3))
      (check "same-stats-heaps" (heap/heap-stats h1) (heap/heap-stats h2))
      (let [s1 (w/make-symbol-table)
            s2 (w/make-symbol-table)
            e1 (w/make-env-store)
            e2 (w/make-env-store)
            d1 (wd/make-world-dump 0 h1 s1 e1 nil "A" 1700000000000)
            d2 (wd/make-world-dump 0 h2 s2 e2 nil "A" 1700000000000)]
        (check "same-stats-different-seal" (= (d1 :seal) (d2 :seal)) false)))
    # Tampering with a snapshot cell breaks verify.
    (let [tampered (struct ;(kvs dump)
                           :snapshot
                           (struct ;(kvs (dump :snapshot))
                                   :heap
                                   (struct ;(kvs ((dump :snapshot) :heap))
                                           :cells [(w/int-word 123)])))]
      (check "dump-tamper-fails" (wd/dump-verify tampered) false)))
  # --- vault (R1) ---
  (let [vault (wd/make-vault)
        m (fresh-state)
        dump (wd/make-world-dump 0 (m :heap) (m :symbols) (m :env)
                                 nil "METATRON" 1700000000000)
        seal (wd/vault-seal-dump! vault dump)]
    (check "vault-seal-hex64" (hex64? seal) true)
    (check "vault-chain-length-1" (wd/vault-chain-length vault) 1)
    (check "vault-verify-chain" (wd/vault-verify-chain vault) true)
    (check "vault-tick-count-1" (wd/vault-tick-count vault) 1)
    (check "vault-latest" (wd/vault-latest vault) dump)
    (check "vault-at-tick" (wd/vault-at-tick vault 0) dump)
    (check "vault-at-tick-missing" (wd/vault-at-tick vault 9) nil)
    # A second dump chains its prev to the first seal.
    (let [dump2 (wd/make-world-dump 1 (m :heap) (m :symbols) (m :env)
                                    (dump :seal) "METATRON" 1700000001000)
          seal2 (wd/vault-seal-dump! vault dump2)]
      (check "vault-chain-length-2" (wd/vault-chain-length vault) 2)
      (check "vault-verify-chain-2" (wd/vault-verify-chain vault) true)
      (check "vault-second-prev" (dump2 :prev-seal) (dump :seal))
      (check "vault-seals-differ" (= seal seal2) false)
      # Corrupt a chain entry and verification fails.
      (let [entry (get (vault :chain) 0)]
        (put-in vault [:chain 0] (struct ;(kvs entry) :seal (string/repeat "a" 64)))
        (check "vault-tamper-fails" (wd/vault-verify-chain vault) false))))
  # --- checkpoint / restore (R2) ---
  (let [m (fresh-state)]
    (check "checkpoint-tick-before" (m :tick) 0)
    (let [seal (wd/checkpoint! m "test" 1700000000000)]
      (check "checkpoint-seal-hex64" (hex64? seal) true)
      (check "checkpoint-tick-after" (m :tick) 1)
      (check "checkpoint-chain-1" (wd/vault-chain-length (m :vault)) 1)
      (let [dump (wd/vault-latest (m :vault))]
        (check "checkpoint-agent-format" (dump :agent-id) "METATRON (test)")
        (check "checkpoint-dump-verify" (wd/dump-verify dump) true)
        # D4: restore at tick+1 with a FRESH vault.
        (let [m2 (wd/restore-machine dump)]
          (check "restore-tick" (m2 :tick) 1)
          (check "restore-fresh-vault" (wd/vault-chain-length (m2 :vault)) 0)
          (check "restore-agent" (m2 :agent-id) "METATRON (test)")
          # The env binding survives the round trip.
          (check "restore-env-x"
                 (w/env-get (m2 :env) 0 (w/intern! (m2 :symbols) "x"))
                 (w/cons-ptr-word 0 5))
          (check "restore-heap-cell"
                 (heap/heap-get (m2 :heap) 0) (w/int-word 99))
          # The restored machine checkpoints on its own
          # fresh chain.
          (wd/checkpoint! m2 "after-restore" 1700000002000)
          (check "restore-checkpoint-tick" (m2 :tick) 2)
          (check "restore-checkpoint-chain"
                 (wd/vault-chain-length (m2 :vault)) 1)))))
  # --- gc through the machine (R2) ---
  (let [m (fresh-state)
        hp (m :heap)
        stray (heap/heap-alloc hp (w/int-word 777))]
    (check "gc-frees-stray" (wd/machine-gc m) 1)
    (check "gc-stray-nil" (heap/heap-get hp stray) (w/nil-word))
    (check "gc-keeps-rooted" (heap/heap-get hp 0) (w/int-word 99)))
  # --- K21/K22 overlap (R3, D6) ---
  (let [m (fresh-state)
        dump (wd/make-world-dump 0 (m :heap) (m :symbols) (m :env)
                                 nil "METATRON" 1700000000000)
        payload (wd/seal-payload (dump :tick) (dump :snapshot)
                                 (dump :prev-seal) (dump :timestamp-ms)
                                 (dump :agent-id))]
    # The seal verifies through K22's stage 4 with the
    # same payload string (shared digest function).
    (check "k22-stage4-verifies-seal"
           (restore/stage-4-verify-integrity payload (dump :seal)) true)
    (check-err "k22-stage4-rejects-bad-digest"
               (fn [] (restore/stage-4-verify-integrity payload (string/repeat "0" 64)))
               "Stage 4: Digest mismatch")
    # A K21 dump of the same world is deterministic
    # across restore (shared canonical encoding).
    (let [world {:generation (dump :tick)
                 :root-set nil
                 :object-store nil
                 :code-registry nil
                 :mutation-journal nil
                 :symbol-table (map (fn [[i n]] [n i])
                                    (pairs (get-in (dump :snapshot) [:symbols :by-id])))
                 :environment-chain ((dump :snapshot) :env)
                 :machine-state ((dump :snapshot) :heap)
                 :capability-registry nil}
          m2 (wd/restore-machine dump)
          dump2 (wd/make-world-dump 1 (m2 :heap) (m2 :symbols) (m2 :env)
                                    (dump :seal) "METATRON (test)" 1700000002000)
          world2 {:generation (dump2 :tick)
                  :root-set nil
                  :object-store nil
                  :code-registry nil
                  :mutation-journal nil
                  :symbol-table (map (fn [[i n]] [n i])
                                     (pairs (get-in (dump2 :snapshot) [:symbols :by-id])))
                  :environment-chain ((dump2 :snapshot) :env)
                  :machine-state ((dump2 :snapshot) :heap)
                  :capability-registry nil}]
      # Same snapshot content (modulo generation/tick)
      # serializes identically through K21.
      (check "k21-dump-same-snapshot-sections"
             (get (ser/dump world) :sections)
             (get (ser/dump world2) :sections))
      (check "k21-dump-determinism"
             (ser/dump-determinism-check world world) true)))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
