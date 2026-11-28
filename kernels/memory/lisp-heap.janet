# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# INVARIANT: A sweep frees exactly the unmarked non-nil cells, every marked cell survives, and freed indices return to the free list for reuse.

# kernels/memory/lisp-heap.janet — K53: Lisp agent heap,
# mark-and-sweep.
#
# Native Janet synthesis of the original:
#   backend/lisp-rs/heap.rs (115 lines)
#     Heap / HeapStats
# See audit/kernels.md K53.
#
# The Rust crate was NEVER compiled on this host (no
# cargo/rustc); this is a translation from the Rust SOURCE
# as read. No Rust verification is claimed.
#
# Model: a heap is a table
#   {:cells @[<Word>] :marks @[<bool>] :free-list @[<int>]
#    :alloc-count <int> :gc-count <int>}
# Cells hold K54 words. A :cons-ptr word's car/cdr are
# cell indices (the Rust Word::Cons(u32, u32)); a
# :closure word's params/body are cell indices and its
# env-id is an env frame id, NOT a heap pointer.
#
# Translation notes (deviations from the original, each
# documented):
#  D1. The heap is a Janet model of the Rust heap, not a
#      replacement for Janet's own GC: Janet values are
#      GC-managed, so this heap exists to preserve the
#      mark/sweep + free-list semantics (audit K53 point
#      13) for the snapshot/checkpoint layer (K55), not to
#      manage memory. Cells are never compacted; the cell
#      vector only grows, as in Rust.
#  D2. live_cells over-counts, exactly as in Rust (audit
#      K53 point 11): live = total_cells - free_list.len(),
#      which counts Nil placeholders as live when they were
#      never swept (e.g. a cell allocated holding Nil, or a
#      swept-then-reused cell's history). The formula is
#      reproduced, not fixed.
#  D3. mark recursion is recursive, as in Rust (audit K53
#      point 10): depth = longest Cons/Closure chain. The
#      mark bit itself prevents re-marking, so cycles
#      terminate. No visited set beyond the mark bit.
#  D4. alloc_count increments even on free-list reuse,
#      exactly as in Rust (audit K53 point 4).
#  D5. sweep clears ALL marks (marked and unmarked alike)
#      after the pass, as in Rust; a second sweep with no
#      intervening mark frees everything non-Nil.
#  D6. get returns nil for out-of-range pointers and mark
#      silently ignores them, as in Rust (audit K53
#      point 9); callers map nil to BadPtr.

(import ../symbolic/lisp-word :as w)

(defn make-heap []
  @{:cells @[] :marks @[] :free-list @[]
    :alloc-count 0 :gc-count 0})

(defn heap-alloc [h word]
  # Original: alloc_count += 1; reuse a free-list index
  # (LIFO pop, mark cleared) or append.
  (put h :alloc-count (+ (h :alloc-count) 1))
  (if (not (empty? (h :free-list)))
    (let [idx (array/pop (h :free-list))]
      (put-in h [:cells idx] word)
      (put-in h [:marks idx] false)
      idx)
    (let [idx (length (h :cells))]
      (array/push (h :cells) word)
      (array/push (h :marks) false)
      idx)))

(defn heap-get [h ptr]
  (get (h :cells) ptr))

(defn heap-set! [h ptr word]
  # Original: get_mut — nil (false here) out of range.
  (if (< ptr (length (h :cells)))
    (do (put-in h [:cells ptr] word) true)
    false))

(defn heap-mark [h ptr]
  # Original: mark(ptr) — ignore out-of-range ptrs;
  # skip already-marked cells (cycle guard); recurse
  # over Cons car/cdr and Closure params/body; env_id is
  # skipped (not a heap ptr).
  (when (and (< ptr (length (h :marks)))
             (not (get (h :marks) ptr)))
    (put-in h [:marks ptr] true)
    (let [cell (get (h :cells) ptr)]
      (cond
        (= (cell :tag) :cons-ptr)
        (do (heap-mark h (cell :car)) (heap-mark h (cell :cdr)))
        (= (cell :tag) :closure)
        (do (heap-mark h (cell :params)) (heap-mark h (cell :body)))))))

(defn heap-sweep [h]
  # Original: gc_count += 1; every unmarked non-Nil cell
  # becomes Nil, its index joins the free list; all marks
  # cleared; returns the freed count.
  (put h :gc-count (+ (h :gc-count) 1))
  (var freed 0)
  (each i (range (length (h :marks)))
    (when (not (get (h :marks) i))
      (when (not (= ((get (h :cells) i) :tag) :nil))
        (put-in h [:cells i] (w/nil-word))
        (array/push (h :free-list) i)
        (++ freed)))
    (put-in h [:marks i] false))
  freed)

(defn heap-len [h] (length (h :cells)))
(defn heap-free-count [h] (length (h :free-list)))
(defn heap-alloc-count [h] (h :alloc-count))
(defn heap-gc-count [h] (h :gc-count))

(defn heap-stats [h]
  # D2: live_cells = total - free (over-counts Nil
  # placeholders, as in Rust).
  {:total-cells (length (h :cells))
   :free-cells (length (h :free-list))
   :live-cells (- (length (h :cells)) (length (h :free-list)))
   :alloc-count (h :alloc-count)
   :gc-count (h :gc-count)})

(defn heap-alloc-cons [h car-ptr cdr-ptr]
  (heap-alloc h (w/cons-ptr-word car-ptr cdr-ptr)))

(defn heap-alloc-list [h items]
  # Build a proper list from value words: (a b c) ->
  # Cons(a, Cons(b, Cons(c, Nil))). Returns the head word
  # (:cons-ptr, or :nil for the empty list). Each element
  # and each rest is its own cell, as in the Rust parser
  # (K52 parse_and_alloc_list).
  (var result (w/nil-word))
  (each item (reverse items)
    (let [item-ptr (heap-alloc h item)
          rest-ptr (heap-alloc h result)]
      (set result (w/cons-ptr-word item-ptr rest-ptr))))
  result)

(defn heap-word->value [h word]
  # Dereference a heap word into a native value word
  # (K54 :cons): :cons-ptr chains become :cons chains,
  # :closure params/body are dereferenced the same way.
  # Out-of-range pointers error (the evaluator maps this
  # to BadPtr).
  (cond
    (= (word :tag) :cons-ptr)
    (let [car-word (heap-get h (word :car))
          cdr-word (heap-get h (word :cdr))]
      (when (nil? car-word)
        (error (string "invalid heap pointer: " (word :car))))
      (when (nil? cdr-word)
        (error (string "invalid heap pointer: " (word :cdr))))
      (w/cons-word (heap-word->value h car-word)
                   (heap-word->value h cdr-word)))
    (= (word :tag) :closure)
    (let [params-word (heap-get h (word :params))
          body-word (heap-get h (word :body))]
      (when (nil? params-word)
        (error (string "invalid heap pointer: " (word :params))))
      (when (nil? body-word)
        (error (string "invalid heap pointer: " (word :body))))
      (w/closure-word (heap-word->value h params-word)
                      (heap-word->value h body-word)
                      (word :env-id)))
    word))

(defn heap-list->values [h list-word]
  # Read a heap list back as a tuple of value words.
  (let [vals @[]]
    (var cur list-word)
    (while (= (cur :tag) :cons-ptr)
      (let [car-word (heap-get h (cur :car))]
        (when (nil? car-word)
          (error (string "invalid heap pointer: " (cur :car))))
        (array/push vals (heap-word->value h car-word))
        (let [cdr-word (heap-get h (cur :cdr))]
          (when (nil? cdr-word)
            (error (string "invalid heap pointer: " (cur :cdr))))
          (set cur cdr-word))))
    (when (not (= (cur :tag) :nil))
      (error "heap-list->values: improper list"))
    (tuple ;vals)))
