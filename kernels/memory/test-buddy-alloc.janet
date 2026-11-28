# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-buddy-alloc.janet — reference
# equivalence tests for K82 (buddy allocator).
#
# References:
#  R1 — backend/snap-os/silverback/src/memory/buddy.rs
#       tests: alloc_and_free_small, alloc_many_disjoint,
#       zero_on_alloc, coalesce_after_free, alloc_max_order.
#  R2 — audit K82 points 2/9: order_for_size edges,
#       split/coalesce mechanics, wrong-size free hazard.
#
# Run: janet test-buddy-alloc.janet (from kernels/memory/).

(import ./buddy-alloc :as buddy)

(var passed 0)
(var failed 0)

(defn check [name got want]
  (if (= got want)
    (do (++ passed) (print "PASS " name))
    (do (++ failed) (print "FAIL " name " — got " got ", want " want))))

(defn main [& args]
  # --- constants ---
  (check "pool-size" buddy/pool-size 16384)
  (check "min-order" buddy/min-order 5)
  (check "max-order" buddy/max-order 14)
  (check "num-orders" buddy/num-orders 10)
  (check "null-offset" buddy/null-offset 4294967295)

  # --- order_for_size edges ---
  (check "order-0" (buddy/order-for-size 0) nil)
  (check "order-1" (buddy/order-for-size 1) 0)
  (check "order-32" (buddy/order-for-size 32) 0)
  (check "order-33" (buddy/order-for-size 33) 1)
  (check "order-64" (buddy/order-for-size 64) 1)
  (check "order-65" (buddy/order-for-size 65) 2)
  (check "order-16k" (buddy/order-for-size 16384) 9)
  (check "order-too-big" (buddy/order-for-size 16385) nil)
  (check "block-size-0" (buddy/order-block-size 0) 32)
  (check "block-size-9" (buddy/order-block-size 9) 16384)
  (check "buddy-offset" (buddy/buddy-offset 0 0) 32)
  (check "buddy-offset-xor" (buddy/buddy-offset 32 0) 0)

  # --- R1: alloc and free small ---
  (let [ba (buddy/make-buddy-allocator)
        off (buddy/buddy-alloc ba 64)]
    (check "alloc-64-aligned" (% off 64) 0)
    (check "alloc-64-count" (buddy/buddy-allocated-bytes ba) 64)
    (buddy/buddy-free ba off 64)
    (check "free-64-count" (buddy/buddy-allocated-bytes ba) 0))

  # --- R1: alloc many disjoint ---
  (let [ba (buddy/make-buddy-allocator)
        a (buddy/buddy-alloc ba 32)
        b (buddy/buddy-alloc ba 32)]
    (check "disjoint-offsets" (= a b) false)
    (check "disjoint-ranges" (or (<= (+ a 32) b) (<= (+ b 32) a)) true)
    (check "first-alloc-at-0" a 0)
    (check "second-alloc-at-32" b 32))

  # --- R1: zero on alloc ---
  (let [ba (buddy/make-buddy-allocator)
        off (buddy/buddy-alloc ba 32)]
    (var all-zero true)
    (each i (range 32)
      (when (not= (buddy/buddy-pool-byte ba (+ off i)) 0)
        (set all-zero false)))
    (check "zero-on-alloc" all-zero true)
    # Write garbage, free, re-alloc: the block is zeroed again.
    (buddy/buddy-pool-write-byte! ba off 77)
    (buddy/buddy-free ba off 32)
    (let [off2 (buddy/buddy-alloc ba 32)]
      (check "realloc-zeroed" (buddy/buddy-pool-byte ba off2) 0)))

  # --- split behavior: one 32B alloc leaves the buddy
  # chain 8192/4096/.../32 in the free lists. ---
  (let [ba (buddy/make-buddy-allocator)]
    (buddy/buddy-alloc ba 32)
    (check "split-free-8" (buddy/buddy-free-list ba 8) [8192])
    (check "split-free-7" (buddy/buddy-free-list ba 7) [4096])
    (check "split-free-1" (buddy/buddy-free-list ba 1) [64])
    (check "split-free-0" (buddy/buddy-free-list ba 0) [32])
    (check "split-allocated" (buddy/buddy-allocated-bytes ba) 32))

  # --- R1: coalesce after free ---
  (let [ba (buddy/make-buddy-allocator)
        a (buddy/buddy-alloc ba 32)
        b (buddy/buddy-alloc ba 32)]
    (buddy/buddy-free ba a 32)
    (buddy/buddy-free ba b 32)
    (check "coalesced-to-top" (buddy/buddy-free-list ba 9) [0])
    (let [big (buddy/buddy-alloc ba (/ buddy/pool-size 2))]
      (check "coalesce-big-allocatable" (nil? big) false)
      (check "coalesce-big-offset" big 0)))

  # --- R1: alloc max order ---
  (let [ba (buddy/make-buddy-allocator)
        off (buddy/buddy-alloc ba buddy/pool-size)]
    (check "alloc-max-offset" off 0)
    (check "alloc-max-exhausted" (buddy/buddy-alloc ba 32) nil)
    (buddy/buddy-free ba off buddy/pool-size)
    (check "alloc-max-recovered" (nil? (buddy/buddy-alloc ba 32)) false))

  # --- invalid sizes ---
  (let [ba (buddy/make-buddy-allocator)]
    (check "alloc-zero-nil" (buddy/buddy-alloc ba 0) nil)
    (check "alloc-too-big-nil" (buddy/buddy-alloc ba 16385) nil))

  # --- R2: free with a size whose order is None returns
  # silently and changes nothing (D2). ---
  (let [ba (buddy/make-buddy-allocator)
        off (buddy/buddy-alloc ba 32)]
    (buddy/buddy-free ba off 0)
    (check "free-zero-size-noop" (buddy/buddy-allocated-bytes ba) 32)
    (buddy/buddy-free ba off 16385)
    (check "free-too-big-noop" (buddy/buddy-allocated-bytes ba) 32))

  # --- free merges only with a free buddy: freeing one
  # of two 32B blocks leaves a 64B block, not the pool. ---
  (let [ba (buddy/make-buddy-allocator)
        a (buddy/buddy-alloc ba 32)
        b (buddy/buddy-alloc ba 32)]
    (buddy/buddy-free ba a 32)
    # Block 0 cannot merge: its buddy 32 is still allocated.
    # The split left a free 64-byte block at 64.
    (check "half-merge-free-0" (buddy/buddy-free-list ba 0) [0])
    (check "half-merge-free-1" (buddy/buddy-free-list ba 1) [64])
    (check "half-merge-top-empty" (buddy/buddy-free-list ba 9) [])
    (check "half-merge-alloc-64" (buddy/buddy-alloc ba 64) 64)
    (check "half-merge-other-intact" (buddy/buddy-allocated-bytes ba) 96))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
