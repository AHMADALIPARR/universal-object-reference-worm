# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-immix-gc.janet — reference equivalence
# tests for K86 (Immix GC heap).
#
# References:
#  R1 — backend/snap-os/soulvm/src/gc/immix.rs tests:
#       alloc_and_read_back, gc_reclaims_unreachable,
#       gc_retains_roots, alloc_many_triggers_grow,
#       payload_pointer_is_past_header.
#  R2 — audit K86 points 2/3/12: shallow mark, no payload
#       zeroing on fresh alloc, recyclable-block bump-only
#       reuse.
#
# Run: janet test-immix-gc.janet (from kernels/memory/).

(import ./immix-gc :as gc)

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
  # --- constants ---
  (check "line-size" gc/line-size 128)
  (check "lines-per-block" gc/lines-per-block 256)
  (check "block-size" gc/block-size 32768)
  (check "header-size" gc/header-size 16)

  # --- R1: alloc and read back ---
  (let [heap (gc/make-immix-heap)
        ptr (gc/heap-alloc heap 64 42)]
    (check "alloc-not-null" (gc/ptr-is-null? ptr) false)
    (check "alloc-type-tag" (gc/ptr-type-tag heap ptr) 42)
    (check "alloc-payload-size" (gc/ptr-payload-size heap ptr) 64)
    (check "payload-off-is-16" (gc/ptr-payload-off ptr) 16)
    (gc/heap-write-payload-i64! heap ptr 0 (int/s64 123456789))
    (check "payload-read-back"
           (gc/heap-read-payload-i64 heap ptr 0) (int/s64 123456789))
    (gc/heap-write-payload-i64! heap ptr 8 (int/s64 -7))
    (check "payload-read-back-negative"
           (gc/heap-read-payload-i64 heap ptr 8) (int/s64 -7)))

  # --- R1: gc reclaims unreachable ---
  (let [heap (gc/make-immix-heap)]
    (gc/heap-alloc heap 32 1)
    (gc/heap-collect heap)
    (check "gc-reclaims-unreachable" (gc/heap-block-state heap 0) :free)
    (check "gc-frees-bump" (gc/heap-bytes-used heap) 0))

  # --- R1: gc retains roots ---
  (let [heap (gc/make-immix-heap)
        ptr (gc/heap-alloc heap 32 7)]
    (gc/heap-add-root! heap ptr)
    (gc/heap-collect heap)
    (check "gc-retains-root-tag" (gc/ptr-type-tag heap ptr) 7)
    # One live object fills the block's only used line, so
    # is_full() is true by the Rust definition.
    (check "gc-retains-root-state" (gc/heap-block-state heap 0) :full)
    (gc/heap-remove-root! heap ptr)
    (gc/heap-collect heap)
    (check "root-removal-reclaims" (gc/heap-block-state heap 0) :free))
  # A block with a live line and a reclaimed line is recyclable.
  (let [heap (gc/make-immix-heap)
        live (gc/heap-alloc heap 112 1)
        dead (gc/heap-alloc heap 112 2)]
    (gc/heap-add-root! heap live)
    (gc/heap-collect heap)
    (check "live-plus-dead-recyclable" (gc/heap-block-state heap 0) :recyclable))

  # --- R1: alloc many triggers grow ---
  (let [heap (gc/make-immix-heap)
        objects-per-block (div gc/block-size (+ gc/header-size 64))
        target (+ objects-per-block 10)
        count (var count 0)]
    (var n 0)
    (each _ (range target)
      (let [ptr (gc/heap-alloc heap 64 0)]
        (when ptr
          (gc/heap-add-root! heap ptr)
          (++ n))))
    (check "alloc-many-count" n target)
    (check "alloc-many-grows" (>= (gc/heap-block-count heap) 2) true))

  # --- oversize alloc returns nil ---
  (let [heap (gc/make-immix-heap)]
    (check "oversize-alloc-nil"
           (gc/heap-alloc heap gc/block-size 1) nil)
    (check "max-fitting-alloc"
           (nil? (gc/heap-alloc heap (- gc/block-size gc/header-size) 1))
           false))

  # --- R2: shallow mark — a pointer stored in a payload
  # is NOT traced; only registered roots survive. Each
  # object is exactly one line (112 payload + 16 header),
  # so the live and dead objects do not share a line. ---
  (let [heap (gc/make-immix-heap)
        child (gc/heap-alloc heap 112 9)
        parent (gc/heap-alloc heap 112 8)]
    # Store the child's header offset in the parent payload.
    (gc/heap-write-payload-i64! heap parent 0 (int/s64 (child :off)))
    (gc/heap-add-root! heap parent)
    (gc/heap-collect heap)
    (check "shallow-mark-parent-survives"
           (gc/ptr-type-tag heap parent) 8)
    # The child was never a root, so it is reclaimed even
    # though the parent points at it (D2).
    (check "shallow-mark-child-reclaimed"
           (gc/heap-block-state heap 0) :recyclable)
    (check "shallow-mark-child-zeroed"
           (gc/ptr-type-tag heap child) 0))

  # --- R2: fresh alloc payload is NOT zeroed on a
  # recycled block unless the sweep zeroed it. A swept
  # dead object IS zeroed, so re-alloc over it reads 0. ---
  (let [heap (gc/make-immix-heap)
        ptr (gc/heap-alloc heap 32 3)]
    (gc/heap-write-payload-i64! heap ptr 0 (int/s64 999))
    (gc/heap-collect heap) # ptr unrooted: swept + zeroed
    (let [ptr2 (gc/heap-alloc heap 32 3)]
      (check "realloc-same-offset" (ptr2 :off) (ptr :off))
      (check "swept-payload-zeroed"
             (gc/heap-read-payload-i64 heap ptr2 0) (int/s64 0))))

  # --- R2: recyclable block reuse is bump-only (D4).
  # After a GC that leaves one live object at the start,
  # the next alloc bumps past it instead of reusing the
  # freed middle lines. Line-sized objects keep the live
  # and dead objects on separate lines. ---
  (let [heap (gc/make-immix-heap)
        live (gc/heap-alloc heap 112 1)
        dead (gc/heap-alloc heap 112 2)]
    (gc/heap-add-root! heap live)
    (gc/heap-collect heap)
    (let [used-before (gc/heap-bytes-used heap)
          ptr2 (gc/heap-alloc heap 32 4)]
      (check "recyclable-bump-only"
             (> (ptr2 :off) (dead :off)) true)
      (check "recyclable-bytes-grow"
             (> (gc/heap-bytes-used heap) used-before) true)))

  # --- block states: free lines / bytes used ---
  (let [heap (gc/make-immix-heap)]
    (check "fresh-block-free" (gc/heap-block-state heap 0) :free)
    (check "fresh-free-lines" (gc/heap-block-free-lines heap 0) 256)
    (check "fresh-bytes-used" (gc/heap-bytes-used heap) 0)
    (let [ptr (gc/heap-alloc heap 112 1)]
      (check "used-after-alloc" (gc/heap-bytes-used heap) 128)
      (gc/heap-add-root! heap ptr)
      (gc/heap-collect heap)
      # One live object on the block's only used line:
      # is_full() by the Rust definition.
      (check "one-live-full" (gc/heap-block-state heap 0) :full)
      (let [dead (gc/heap-alloc heap 112 2)]
        (gc/heap-collect heap)
        (check "live-plus-dead-recyclable-2"
               (gc/heap-block-state heap 0) :recyclable))))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
