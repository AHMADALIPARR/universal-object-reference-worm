# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/runtime/test-soul-narrator.janet — reference
# equivalence tests for K84 (soul narrator).
#
# References:
#  R1 — backend/snap-os/soul-narrator/src/lib.rs tests:
#       narrate_each_variant,
#       narrate_flux_consultation_mentions_instrument,
#       narrate_chain_seal_mentions_record.
#
# Run: janet test-soul-narrator.janet (from kernels/runtime/).

(import ./soul-narrator :as nar)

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

(defn main [& args]
  # --- R1: narrate each variant (exact strings) ---
  (check "spawned"
         (nar/narrate (nar/soul-spawned 1))
         "Soul 1 has come online and is ready.")
  (check "despawned"
         (nar/narrate (nar/soul-despawned 2))
         "Soul 2 has gone offline.")
  (check "func-loaded"
         (nar/narrate (nar/func-loaded 3 "my_fn"))
         "Soul 3 loaded a new program called my_fn.")
  (check "func-called"
         (nar/narrate (nar/func-called 1 "emoji_fn_abc" 42))
         "Soul 1 ran a program and got 42.")
  # D1: FuncCalled ignores func_name.
  (check "func-called-ignores-name"
         (nar/narrate (nar/func-called 1 "anything_at_all" 42))
         "Soul 1 ran a program and got 42.")
  (check "func-called-negative"
         (nar/narrate (nar/func-called 9 "f" -7))
         "Soul 9 ran a program and got -7.")
  (check "health-signal"
         (nar/narrate (nar/health-signal "all good"))
         "System health: all good")
  (check "health-signal-contains"
         (string/find
           "all good"
           (nar/narrate (nar/health-signal "all good")))
         15)
  (check "chain-sealed"
         (nar/narrate (nar/chain-sealed "abc123" "JitCompile"))
         "A new JitCompile was sealed to the permanent record.")
  # D1: ChainSealed ignores cid.
  (check "chain-sealed-ignores-cid"
         (nar/narrate (nar/chain-sealed "zzz999" "JitCompile"))
         "A new JitCompile was sealed to the permanent record.")
  (check "chain-sealed-cap-transfer"
         (nar/narrate (nar/chain-sealed "c" "CapTransfer"))
         "A new CapTransfer was sealed to the permanent record.")

  # --- R1: flux consultation ---
  (let [s (nar/narrate
            (nar/flux-consultation 5 "Basic Bank Account" 4))]
    (check "flux-soul" (string/find "Soul 5" s) 0)
    (check "flux-steps" (not (nil? (string/find "4 steps" s))) true)
    (check "flux-instrument-lower"
           (not (nil? (string/find "basic bank account" s))) true)
    (check "flux-exact" s
           "Soul 5 received a financial plan with 4 steps to basic bank account."))
  # D2: singular "step" iff steps == 1.
  (check "flux-singular"
         (nar/narrate (nar/flux-consultation 5 "ISA" 1))
         "Soul 5 received a financial plan with 1 step to isa.")
  (check "flux-zero-steps"
         (nar/narrate (nar/flux-consultation 5 "ISA" 0))
         "Soul 5 received a financial plan with 0 steps to isa.")
  (check "flux-already-lower"
         (nar/narrate (nar/flux-consultation 2 "cash isa" 2))
         "Soul 2 received a financial plan with 2 steps to cash isa.")

  (check-err "unknown-event"
             (fn [] (nar/narrate {:kind :nope}))
             "unknown machine event")

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
