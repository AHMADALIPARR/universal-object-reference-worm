# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Rights never amplify: restrict, mint, and seal only remove rights, never add one the source lacked.

# kernels/memory/capability-system.janet — K87: Silverback
# capability system.
#
# Native Janet synthesis of the originals:
#   backend/snap-os/silverback/src/capability/rights.rs
#     (Rights bitfield + has/restrict/union/predicates)
#   backend/snap-os/silverback/src/capability/cnode.rs
#     (Cap, CapType, CapError, CNode, CSpace)
#   backend/snap-os/silverback/src/capability/mint.rs
#     (mint / copy / transfer / revoke / seal)
# See audit/kernels.md K87.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: rights are plain ints (5 bits used); a Cap is a
# struct {:type <keyword> :object-id <int> :rights <int>
# :badge <int> :sealed <bool>}; a CNode/CSpace is a table
# {:soul-id <int> :size <int> :slots <array of Cap>}.
# Errors are thrown as strings holding the exact Rust
# CapError variant name ("InvalidSlot", "SlotOccupied",
# "NullCap", "InsufficientRights", "AlreadySealed").
#
# Translation notes (deviations from the original, each
# documented):
#  D1. copy-without-DELEGATE preserved. Rust copy() does
#      NOT require DELEGATE on the source (audit K87
#      point 12) while mint() does. Both are ported as
#      written; the difference is flagged, not unified.
#  D2. transfer restore-on-failure preserved with its
#      ignored-result caveat: on a failed destination
#      insert the source slot is re-inserted and the
#      restore result is ignored, exactly as Rust does
#      (`let _ = space.insert(src, cap)`).
#  D3. Rights are plain ints, not a newtype. Janet has no
#      u8 newtype; bit ops (band/bor) are exact on the 5
#      bits used. Values with bits above 0b11111 are not
#      masked on input, matching Rust (Rights(pub u8)
#      holds any u8); the named constants are the 5-bit
#      values.
#  D4. CSpace size is a runtime value, not a const
#      generic. Rust CSpace<const N> is fixed at compile
#      time (SoulRuntime uses 256); make-cspace takes the
#      size as an argument (default 256) and cnode-size
#      returns it.

(def rights-none 0)
(def rights-read 1)
(def rights-write 2)
(def rights-invoke 4)
(def rights-delegate 8)
(def rights-seal 16)
(def rights-all 31)

(defn rights-has [r mask]
  (= (band r mask) mask))

(defn rights-restrict [r mask]
  (band r mask))

(defn rights-union [r other]
  (bor r other))

(defn rights-is-read [r] (rights-has r rights-read))
(defn rights-is-write [r] (rights-has r rights-write))
(defn rights-is-invoke [r] (rights-has r rights-invoke))
(defn rights-can-delegate [r] (rights-has r rights-delegate))
(defn rights-can-seal [r] (rights-has r rights-seal))

(def cap-types
  [:null :untyped :cnode :tcb :endpoint :notification
   :frame :page-table :asid-pool :irq-control :irq-handler
   :soul-cap :bifrost-cap :device-cap])

(defn cap-type-number [t]
  (var found nil)
  (each i (range (length cap-types))
    (when (= (get cap-types i) t) (set found i)))
  (if (nil? found)
    (error (string "unknown cap type: " t))
    found))

(defn cap-type-name [n]
  (if (or (< n 0) (>= n (length cap-types)))
    (error (string "unknown cap type number: " n))
    (get cap-types n)))

(defn null-cap []
  {:type :null :object-id 0 :rights rights-none :badge 0 :sealed false})

(defn make-cap [cap-type object-id rights badge]
  {:type cap-type :object-id object-id :rights rights
   :badge badge :sealed false})

(defn cap-is-null? [cap]
  (= (cap :type) :null))

# --- CNode / CSpace ---

(defn make-cnode [n]
  @{:size n :slots (array/new-filled n (null-cap))})

(defn cnode-size [node] (node :size))

(defn- check-slot [node ptr]
  (when (or (< ptr 0) (>= ptr (node :size)))
    (error "InvalidSlot")))

(defn cnode-get [node ptr]
  (check-slot node ptr)
  (get (node :slots) ptr))

(defn cnode-insert! [node ptr cap]
  (check-slot node ptr)
  (when (not (cap-is-null? (get (node :slots) ptr)))
    (error "SlotOccupied"))
  (put (node :slots) ptr cap)
  nil)

(defn cnode-delete! [node ptr]
  (check-slot node ptr)
  (let [slot (get (node :slots) ptr)]
    (when (cap-is-null? slot)
      (error "NullCap"))
    (put (node :slots) ptr (null-cap))
    slot))

(defn make-cspace [soul-id &opt n]
  (default n 256)
  @{:soul-id soul-id :root (make-cnode n)})

(defn cspace-soul-id [space] (space :soul-id))
(defn cspace-size [space] (cnode-size (space :root)))

(defn cspace-lookup [space ptr]
  (cnode-get (space :root) ptr))

(defn cspace-insert! [space ptr cap]
  (cnode-insert! (space :root) ptr cap))

(defn cspace-delete! [space ptr]
  (cnode-delete! (space :root) ptr))

# --- mint / copy / transfer / revoke / seal ---

(defn mint-cap [parent args]
  # args: {:type :object-id :rights :badge}
  (when (cap-is-null? parent)
    (error "NullCap"))
  (when (parent :sealed)
    (error "AlreadySealed"))
  (when (not (rights-can-delegate (parent :rights)))
    (error "InsufficientRights"))
  {:type (args :type)
   :object-id (args :object-id)
   :rights (rights-restrict (args :rights) (parent :rights))
   :badge (args :badge)
   :sealed false})

(defn copy-cap! [src-space src-ptr dst-space dst-ptr rights-mask]
  (let [src-cap (cspace-lookup src-space src-ptr)]
    (when (cap-is-null? src-cap)
      (error "NullCap"))
    (cspace-insert!
      dst-space dst-ptr
      {:type (src-cap :type)
       :object-id (src-cap :object-id)
       :rights (rights-restrict (src-cap :rights) rights-mask)
       :badge (src-cap :badge)
       :sealed false})))

(defn transfer-cap! [space src-ptr dst-ptr]
  (let [cap (cspace-delete! space src-ptr)]
    (let [[ok err] (protect (cspace-insert! space dst-ptr cap))]
      (when (not ok)
        # Restore the source slot; the restore result is
        # ignored, exactly as in Rust (D2).
        (protect (cspace-insert! space src-ptr cap))
        (error err)))))

(defn revoke-cap! [space ptr]
  (cspace-delete! space ptr)
  nil)

(defn seal-cap! [space ptr]
  (let [existing (cspace-lookup space ptr)]
    (when (cap-is-null? existing)
      (error "NullCap"))
    (when (existing :sealed)
      (error "AlreadySealed"))
    (cspace-delete! space ptr)
    (cspace-insert!
      space ptr
      {:type (existing :type)
       :object-id (existing :object-id)
       :rights (rights-restrict
                 (existing :rights)
                 (bor rights-read rights-invoke))
       :badge (existing :badge)
       :sealed true})))
