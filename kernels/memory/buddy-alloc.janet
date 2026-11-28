# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: Allocated blocks are pairwise disjoint and size-aligned, and freeing a block returns it to the free set where buddy pairs coalesce into larger blocks.

# kernels/memory/buddy-alloc.janet — K82: Buddy allocator.
#
# Native Janet synthesis of the original:
#   backend/snap-os/silverback/src/memory/buddy.rs
#     (BuddyAllocator over a static 16 KiB pool)
# See audit/kernels.md K82.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: this is an allocator SIMULATION over Janet data,
# not a Janet allocation path (audit K82 point 13: Janet
# GC owns real memory). The pool is a Janet byte array of
# 16384 bytes; free lists are arrays of head offsets (nil
# = empty) per order, mirroring the Rust intrusive lists
# whose next pointers also live in the pool bytes (the
# pool's first 4 bytes of each free block hold the next
# offset, little-endian, NULL_OFFSET = u32::MAX).
#
# Translation notes (deviations from the original, each
# documented):
#  D1. Free-list heads are Janet values (nil = empty)
#      instead of u32::MAX sentinels, but the intrusive
#      next pointers ARE written into the pool bytes in
#      the Rust layout (LE u32, NULL_OFFSET = 4294967295
#      as the terminator), so read-next/write-next match
#      the original byte-for-byte.
#  D2. free() with a wrong size silently corrupts the
#      free lists in Rust (audit K82 point 9: it
#      recomputes the order from the caller's size and
#      merges on that basis). The Janet version
#      reproduces the same rule — free() with a size
#      whose order is None returns silently, and a
#      wrong-but-valid size merges on that (wrong) order
#      — and the tests pin the silent-return case. The
#      hazard is a native-side correctness note, not a
#      Janet behaviour to fix.
#  D3. ptr() is modelled as pool-byte access
#      (pool-read-byte / pool-write-byte) rather than a
#      raw pointer: same bytes, no unsafe.

(def min-order 5)
(def max-order 14)
(def num-orders 10)
(def pool-size 16384)
(def null-offset 4294967295)

(defn order-block-size [order]
  (blshift 1 (+ order min-order)))

(defn order-for-size [size]
  (if (= size 0)
    nil
    (let [size (max size (blshift 1 min-order))
          # ceil(log2(size)): smallest order_abs with
          # 2^order_abs >= size, via bit length of size-1.
          order-abs (do
                      (var n (- size 1))
                      (var bits 0)
                      (while (> n 0)
                        (set n (brshift n 1))
                        (++ bits))
                      bits)]
      (if (or (< order-abs min-order) (> order-abs max-order))
        nil
        (- order-abs min-order)))))

(defn buddy-offset [offset order]
  (bxor offset (order-block-size order)))

(defn- write-next [a offset next]
  # LE u32 at pool[offset..offset+4]; nil next writes
  # NULL_OFFSET, matching the Rust sentinel.
  (let [v (if (nil? next) null-offset next)
        pool (a :pool)]
    # Plain arithmetic, not band/brshift: v can be
    # NULL_OFFSET (4294967295), which is out of range for
    # Janet's 32-bit signed bit ops. Doubles are exact
    # below 2^53, so the four bytes are exact.
    (put pool offset (% v 256))
    (put pool (+ offset 1) (% (div v 256) 256))
    (put pool (+ offset 2) (% (div v 65536) 256))
    (put pool (+ offset 3) (div v 16777216))))

(defn- read-next [a offset]
  (let [pool (a :pool)
        v (+ (get pool offset)
             (* (get pool (+ offset 1)) 256)
             (* (get pool (+ offset 2)) 65536)
             (* (get pool (+ offset 3)) 16777216))]
    (if (= v null-offset) nil v)))

(defn buddy-push-free [a order offset]
  (let [old-head (get (a :free-lists) order)]
    (write-next a offset old-head)
    (put (a :free-lists) order offset)))

(defn make-buddy-allocator []
  (let [a @{:pool (array/new-filled pool-size 0)
            :free-lists (array/new-filled num-orders nil)
            :allocated 0}]
    (buddy-push-free a (- num-orders 1) 0)
    a))

(defn- buddy-pop-free [a order]
  (let [head (get (a :free-lists) order)]
    (when (nil? head)
      (break nil))
    (put (a :free-lists) order (read-next a head))
    head))

(defn- buddy-remove-from-free-list [a order target]
  (var prev nil)
  (var cur (get (a :free-lists) order))
  (var found false)
  (while (and (not (nil? cur)) (not found))
    (let [nxt (read-next a cur)]
      (if (= cur target)
        (do
          (if (nil? prev)
            (put (a :free-lists) order nxt)
            (write-next a prev nxt))
          (set found true))
        (do (set prev cur) (set cur nxt)))))
  found)

(defn buddy-alloc [a size]
  (let [target-order (order-for-size size)]
    (when (nil? target-order)
      (break nil))
    (var split-order nil)
    (each o (range target-order num-orders)
      (when (and (nil? split-order)
                 (not (nil? (get (a :free-lists) o))))
        (set split-order o)))
    (when (nil? split-order)
      (break nil))
    (let [offset (buddy-pop-free a split-order)]
      (var so split-order)
      (while (> so target-order)
        (-= so 1)
        (buddy-push-free a so (+ offset (order-block-size so))))
      (let [bs (order-block-size target-order)
            pool (a :pool)]
        (each i (range bs)
          (put pool (+ offset i) 0)))
      (put a :allocated (+ (a :allocated) (order-block-size target-order)))
      offset)))

(defn buddy-free [a offset size]
  (let [order (order-for-size size)]
    (when (nil? order)
      (break nil))
    (let [bs (order-block-size order)]
      (put a :allocated
           (max 0 (- (a :allocated) bs)))
      (var cur offset)
      (var ord order)
      (while (< ord (- num-orders 1))
        (let [buddy (buddy-offset cur ord)]
          (when (> (+ buddy (order-block-size ord)) pool-size)
            (break))
          (if (buddy-remove-from-free-list a ord buddy)
            (do (set cur (min cur buddy))
                (++ ord))
            (break))))
      (buddy-push-free a ord cur))))

(defn buddy-allocated-bytes [a] (a :allocated))

(defn buddy-free-list-head [a order]
  (get (a :free-lists) order))

(defn buddy-pool-byte [a offset]
  (get (a :pool) offset))

(defn buddy-pool-write-byte! [a offset v]
  (put (a :pool) offset (band v 255)))

(defn buddy-free-list [a order]
  # The free offsets at `order`, head-first.
  (let [out @[]
        cur (get (a :free-lists) order)]
    (var c cur)
    (while (not (nil? c))
      (array/push out c)
      (set c (read-next a c)))
    (tuple ;out)))
