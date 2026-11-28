# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/memory/test-lisp-heap.janet — reference
# equivalence tests for K53 (agent heap, mark-and-sweep).
#
# References:
#  R1 — backend/lisp-rs/heap.rs: alloc (free-list LIFO
#       reuse, alloc_count increments on reuse), get
#       (None out of range), mark (recursive over Cons
#       car/cdr and Closure params/body, env_id skipped),
#       sweep (unmarked non-Nil -> Nil + free list,
#       marks cleared, returns freed count), stats
#       (live = total - free).
#
# Run: janet test-lisp-heap.janet (from kernels/memory/).

(import ./lisp-heap :as h)
(import ../symbolic/lisp-word :as w)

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
  # --- alloc / get (R1) ---
  (let [hp (h/make-heap)]
    (check "alloc-first-idx" (h/heap-alloc hp (w/int-word 42)) 0)
    (check "alloc-second-idx" (h/heap-alloc hp (w/int-word 7)) 1)
    (check "get-0" (h/heap-get hp 0) (w/int-word 42))
    (check "get-1" (h/heap-get hp 1) (w/int-word 7))
    (check "get-out-of-range" (h/heap-get hp 99) nil)
    (check "len-2" (h/heap-len hp) 2)
    (check "alloc-count-2" (h/heap-alloc-count hp) 2)
    (check "gc-count-0" (h/heap-gc-count hp) 0)
    # heap-set! is get_mut: true in range, false outside.
    (check "set-in-range" (h/heap-set! hp 1 (w/int-word 8)) true)
    (check "get-after-set" (h/heap-get hp 1) (w/int-word 8))
    (check "set-out-of-range" (h/heap-set! hp 99 (w/int-word 1)) false))
  # --- sweep frees unmarked, keeps marked (R1) ---
  (let [hp (h/make-heap)
        a (h/heap-alloc hp (w/int-word 1))
        b (h/heap-alloc hp (w/int-word 2))
        c (h/heap-alloc hp (w/int-word 3))]
    (h/heap-mark hp a)
    (check "sweep-freed-2" (h/heap-sweep hp) 2)
    (check "marked-survives" (h/heap-get hp a) (w/int-word 1))
    (check "swept-is-nil-b" (h/heap-get hp b) (w/nil-word))
    (check "swept-is-nil-c" (h/heap-get hp c) (w/nil-word))
    (check "free-count-2" (h/heap-free-count hp) 2)
    (check "gc-count-1" (h/heap-gc-count hp) 1)
    # D5: marks are cleared by sweep — a second sweep
    # with no intervening mark frees the survivor too.
    (check "second-sweep-frees-survivor" (h/heap-sweep hp) 1)
    (check "survivor-now-nil" (h/heap-get hp a) (w/nil-word))
    # D4: alloc_count increments even on free-list reuse,
    # and reuse pops the free list LIFO (highest index
    # first: sweep pushed 1, 2, then 0, so pop gives 0).
    (let [before (h/heap-alloc-count hp)
          idx (h/heap-alloc hp (w/int-word 9))]
      (check "reuse-idx-lifo" idx 0)
      (check "alloc-count-increments-on-reuse"
             (h/heap-alloc-count hp) (+ before 1))
      (check "reused-cell-value" (h/heap-get hp 0) (w/int-word 9))
      (check "free-count-after-reuse" (h/heap-free-count hp) 2)))
  # --- mark follows Cons chains and Closure ptrs (R1) ---
  (let [hp (h/make-heap)
        v1 (h/heap-alloc hp (w/int-word 10))
        v2 (h/heap-alloc hp (w/int-word 20))
        tail (h/heap-alloc hp (w/nil-word))
        c2 (h/heap-alloc hp (w/cons-ptr-word v2 tail))
        c1 (h/heap-alloc hp (w/cons-ptr-word v1 c2))
        stray (h/heap-alloc hp (w/int-word 99))]
    (h/heap-mark hp c1)
    (check "mark-chain-frees-only-stray" (h/heap-sweep hp) 1)
    (check "chain-head-survives" (h/heap-get hp c1)
           (w/cons-ptr-word v1 c2))
    (check "chain-leaf-survives" (h/heap-get hp v1) (w/int-word 10))
    (check "stray-swept" (h/heap-get hp stray) (w/nil-word)))
  (let [hp (h/make-heap)
        p (h/heap-alloc hp (w/nil-word))
        b (h/heap-alloc hp (w/nil-word))
        cl (h/heap-alloc hp (w/closure-word p b 0))
        other (h/heap-alloc hp (w/int-word 5))]
    # env_id is skipped by mark (not a heap ptr) — no
    # error even though frame 0 is not a cell index here
    # beyond the closure's own params/body.
    (h/heap-mark hp cl)
    (check "mark-closure-frees-only-other" (h/heap-sweep hp) 1)
    (check "closure-survives" (h/heap-get hp cl)
           (w/closure-word p b 0)))
  # --- mark ignores out-of-range ptrs (R1, D6) ---
  (let [hp (h/make-heap)]
    (h/heap-mark hp 12345)
    (check "mark-oob-no-crash-sweep-0" (h/heap-sweep hp) 0))
  # --- cycles terminate via the mark bit (R1) ---
  (let [hp (h/make-heap)
        self (h/heap-alloc hp (w/nil-word))]
    (h/heap-set! hp self (w/cons-ptr-word self self))
    (h/heap-mark hp self)
    (check "cyclic-mark-frees-0" (h/heap-sweep hp) 0)
    (check "cyclic-cell-survives"
           (h/heap-get hp self) (w/cons-ptr-word self self)))
  # --- stats, incl. the live_cells over-count (D2) ---
  (let [hp (h/make-heap)]
    (h/heap-alloc hp (w/int-word 1))
    (h/heap-alloc hp (w/int-word 2))
    (check "stats-fresh"
           (h/heap-stats hp)
           {:total-cells 2 :free-cells 0 :live-cells 2
            :alloc-count 2 :gc-count 0})
    # A cell allocated holding Nil is never freed by
    # sweep (it is already Nil) and never joins the free
    # list — yet live_cells counts it as live (D2): the
    # two int cells are freed, the Nil cell remains, and
    # live = 3 - 2 = 1 is exactly that Nil placeholder.
    (h/heap-alloc hp (w/nil-word))
    (h/heap-sweep hp)
    (check "stats-nil-cell-counted-live"
           ((h/heap-stats hp) :live-cells) 1)
    (check "stats-free-after-sweep"
           ((h/heap-stats hp) :free-cells) 2))
  # --- alloc-list / list->values / word->value (R1) ---
  (let [hp (h/make-heap)
        lst (h/heap-alloc-list hp [(w/int-word 1) (w/int-word 2)
                                   (w/int-word 3)])]
    (check "alloc-list-roundtrip"
           (h/heap-list->values hp lst)
           [(w/int-word 1) (w/int-word 2) (w/int-word 3)])
    (check "alloc-list-empty"
           (h/heap-alloc-list hp []) (w/nil-word))
    (check "heap-word->value-list"
           (w/word->sexp (h/heap-word->value hp lst) nil)
           [(int/s64 1) (int/s64 2) (int/s64 3)])
    (check-err "heap-word->value-badptr"
               (fn [] (h/heap-word->value hp (w/cons-ptr-word 77 78)))
               "invalid heap pointer: 77")
    (check-err "list->values-improper"
               (fn [] (h/heap-list->values hp
                        (w/cons-ptr-word
                          (h/heap-alloc hp (w/int-word 1))
                          (h/heap-alloc hp (w/int-word 2)))))
               "improper list"))

  (print (string "CHECKS " passed "/" (+ passed failed)
                 " FAILURES " failed))
  (os/exit (if (= failed 0) 0 1)))
