# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-capability-system.janet — reference
# equivalence tests for K87 (Silverback capability system).
#
# References:
#  R1 — backend/snap-os/silverback/src/capability/rights.rs:
#       restrict never amplifies, delegate check, bitwise ops.
#  R2 — backend/snap-os/silverback/src/capability/cnode.rs:
#       insert/lookup, double insert fails, delete clears,
#       out-of-bounds slot, null cap is null.
#  R3 — backend/snap-os/silverback/src/capability/mint.rs:
#       mint restricts rights, blocked without delegate,
#       blocked when sealed, seal strips delegate+write,
#       double seal fails, copy across spaces, transfer
#       moves and clears source, revoke zeroes slot.
#
# Run: janet test-capability-system.janet (from kernels/memory/).

(import ./capability-system :as cap)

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

(defn ep [rights]
  (cap/make-cap :endpoint 1 rights 0))

(defn main [& args]
  # --- R1: rights ---
  (check "restrict-never-amplifies"
         (cap/rights-restrict cap/rights-read cap/rights-all)
         cap/rights-read)
  (check "delegate-check-all" (cap/rights-can-delegate cap/rights-all) true)
  (check "delegate-check-read" (cap/rights-can-delegate cap/rights-read) false)
  (check "bitwise-or"
         (cap/rights-is-read (cap/rights-union cap/rights-read cap/rights-write)) true)
  (check "bitwise-or-write"
         (cap/rights-is-write (cap/rights-union cap/rights-read cap/rights-write)) true)
  (check "bitwise-or-no-invoke"
         (cap/rights-is-invoke (cap/rights-union cap/rights-read cap/rights-write)) false)
  (check "bitwise-and"
         (cap/rights-is-read (cap/rights-restrict
                               (cap/rights-union cap/rights-read cap/rights-write)
                               cap/rights-read)) true)
  (check "bitwise-and-no-write"
         (cap/rights-is-write (cap/rights-restrict
                                (cap/rights-union cap/rights-read cap/rights-write)
                                cap/rights-read)) false)
  (check "has-multi-bit"
         (cap/rights-has cap/rights-all (bor cap/rights-read cap/rights-invoke)) true)
  (check "has-missing-bit"
         (cap/rights-has cap/rights-read (bor cap/rights-read cap/rights-invoke)) false)
  (check "can-seal" (cap/rights-can-seal cap/rights-all) true)
  (check "can-seal-read" (cap/rights-can-seal cap/rights-read) false)
  (check "cap-type-numbers"
         [(cap/cap-type-number :null) (cap/cap-type-number :endpoint)
          (cap/cap-type-number :device-cap)]
         [0 4 13])
  (check "cap-type-names"
         [(cap/cap-type-name 0) (cap/cap-type-name 4) (cap/cap-type-name 13)]
         [:null :endpoint :device-cap])

  # --- R2: cnode / cspace ---
  (let [cs (cap/make-cspace 1 16)]
    (cap/cspace-insert! cs 0 (cap/make-cap :endpoint 42 cap/rights-all 0))
    (check "insert-and-lookup"
           ((cap/cspace-lookup cs 0) :object-id) 42)
    (check "cspace-soul-id" (cap/cspace-soul-id cs) 1)
    (check "cnode-size" (cap/cspace-size cs) 16))
  (let [cs (cap/make-cspace 1 16)]
    (cap/cspace-insert! cs 0 (ep cap/rights-all))
    (check-err "double-insert-fails"
               (fn [] (cap/cspace-insert! cs 0 (ep cap/rights-all)))
               "SlotOccupied"))
  (let [cs (cap/make-cspace 1 16)]
    (cap/cspace-insert! cs 3 (cap/make-cap :endpoint 99 cap/rights-all 0))
    (check "delete-returns-cap"
           ((cap/cspace-delete! cs 3) :object-id) 99)
    (check-err "delete-empty-is-null"
               (fn [] (cap/cspace-delete! cs 3)) "NullCap"))
  (let [cs (cap/make-cspace 1 4)]
    (check-err "out-of-bounds-slot"
               (fn [] (cap/cspace-lookup cs 4)) "InvalidSlot"))
  (check "null-cap-is-null" (cap/cap-is-null? (cap/null-cap)) true)
  (check "default-cspace-size" (cap/cspace-size (cap/make-cspace 7)) 256)

  # --- R3: mint / copy / transfer / revoke / seal ---
  (let [child (cap/mint-cap (ep cap/rights-all)
                            {:type :endpoint :object-id 1
                             :rights (bor cap/rights-read cap/rights-invoke)
                             :badge 0})]
    (check "mint-restricts-read" (cap/rights-is-read (child :rights)) true)
    (check "mint-restricts-invoke" (cap/rights-is-invoke (child :rights)) true)
    (check "mint-no-delegate" (cap/rights-can-delegate (child :rights)) false)
    (check "mint-unsealed" (child :sealed) false))
  (let [child (cap/mint-cap (ep cap/rights-all)
                            {:type :endpoint :object-id 1
                             :rights cap/rights-all :badge 5})]
    # Child rights are args AND parent rights: ALL & ALL.
    (check "mint-all-keeps-all" (child :rights) cap/rights-all)
    (check "mint-badge" (child :badge) 5))
  (let [child (cap/mint-cap (ep (bor cap/rights-read cap/rights-delegate))
                            {:type :endpoint :object-id 1
                             :rights cap/rights-all :badge 0})]
    # Parent has only READ|DELEGATE, so ALL is restricted down.
    (check "mint-restricted-by-parent"
           (child :rights) (bor cap/rights-read cap/rights-delegate)))
  (check-err "mint-blocked-without-delegate"
             (fn [] (cap/mint-cap (ep (bor cap/rights-read cap/rights-invoke))
                                  {:type :endpoint :object-id 1
                                   :rights cap/rights-read :badge 0}))
             "InsufficientRights")
  (check-err "mint-blocked-when-null"
             (fn [] (cap/mint-cap (cap/null-cap)
                                  {:type :endpoint :object-id 1
                                   :rights cap/rights-read :badge 0}))
             "NullCap")
  (let [parent (merge (ep cap/rights-all) {:sealed true})]
    (check-err "mint-blocked-when-sealed"
               (fn [] (cap/mint-cap parent
                                    {:type :endpoint :object-id 1
                                     :rights cap/rights-read :badge 0}))
               "AlreadySealed"))
  (let [space (cap/make-cspace 0 8)]
    (cap/cspace-insert! space 0 (ep cap/rights-all))
    (cap/seal-cap! space 0)
    (let [c (cap/cspace-lookup space 0)]
      (check "seal-sets-sealed" (c :sealed) true)
      (check "seal-keeps-invoke" (cap/rights-is-invoke (c :rights)) true)
      (check "seal-keeps-read" (cap/rights-is-read (c :rights)) true)
      (check "seal-strips-delegate" (cap/rights-can-delegate (c :rights)) false)
      (check "seal-strips-write" (cap/rights-is-write (c :rights)) false)
      (check "seal-strips-seal" (cap/rights-can-seal (c :rights)) false))
    (check-err "double-seal-fails"
               (fn [] (cap/seal-cap! space 0)) "AlreadySealed"))
  (let [src (cap/make-cspace 0 8)
        dst (cap/make-cspace 1 8)]
    (cap/cspace-insert! src 0 (ep cap/rights-all))
    (cap/copy-cap! src 0 dst 2 cap/rights-read)
    (check "copy-across-spaces"
           ((cap/cspace-lookup dst 2) :rights) cap/rights-read)
    (check "copy-keeps-source"
           (cap/cap-is-null? (cap/cspace-lookup src 0)) false)
    (check "copy-unsealed" ((cap/cspace-lookup dst 2) :sealed) false))
  # D1: copy does NOT require DELEGATE on the source.
  (let [src (cap/make-cspace 0 8)
        dst (cap/make-cspace 1 8)]
    (cap/cspace-insert! src 0 (ep cap/rights-read))
    (cap/copy-cap! src 0 dst 1 cap/rights-read)
    (check "copy-without-delegate-ok"
           ((cap/cspace-lookup dst 1) :rights) cap/rights-read))
  (let [space (cap/make-cspace 0 8)]
    (cap/cspace-insert! space 0 (ep cap/rights-all))
    (cap/transfer-cap! space 0 5)
    (check "transfer-clears-source"
           (cap/cap-is-null? (cap/cspace-lookup space 0)) true)
    (check "transfer-fills-dest"
           (cap/cap-is-null? (cap/cspace-lookup space 5)) false))
  # Transfer onto an occupied slot fails and restores source.
  (let [space (cap/make-cspace 0 8)]
    (cap/cspace-insert! space 0 (cap/make-cap :endpoint 1 cap/rights-all 0))
    (cap/cspace-insert! space 5 (cap/make-cap :endpoint 2 cap/rights-all 0))
    (check-err "transfer-to-occupied-fails"
               (fn [] (cap/transfer-cap! space 0 5)) "SlotOccupied")
    (check "transfer-failure-restores-source"
           ((cap/cspace-lookup space 0) :object-id) 1)
    (check "transfer-failure-keeps-dest"
           ((cap/cspace-lookup space 5) :object-id) 2))
  (let [space (cap/make-cspace 0 8)]
    (cap/cspace-insert! space 1 (ep cap/rights-all))
    (cap/revoke-cap! space 1)
    (check "revoke-zeroes-slot"
           (cap/cap-is-null? (cap/cspace-lookup space 1)) true))
  (check-err "seal-null-fails"
             (fn []
               (let [space (cap/make-cspace 0 8)]
                 (cap/seal-cap! space 0)))
             "NullCap")

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
