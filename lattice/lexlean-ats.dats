// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

(* LexLean lattice in ATS2: inductive VALID_ISSUE as a dataprop,
   QTT 0-weight proof erasure (the proof sits left of | and compiles
   away to zero bytes), and linear mmap views (absview + array_v)
   wrapping an mmap'd issues.bin buffer so the compiler statically
   forbids out-of-bounds reads, memory leaks, and use-after-munmap,
   while every prval proof erases to zero instructions in the
   emitted C11. The Galois closure (↑, ↓) and sparse kernel K(x, y)
   then run over raw uint64_t bitset words only. *)

#include "share/atspre_staload.hats"
staload "prelude/SATS/array.sats"
staload "prelude/DATS/array.dats"

(* ------------------------------------------------------------------
 * 1. Inductive VALID_ISSUE (dataprop) + QTT 0-Weight Erasure
 * ------------------------------------------------------------------ *)

(* Static sorts: CLAIM_OPEN = 0, CLAIM_SPEC = 1; BUILD_FAIL = 0, BUILD_PASS = 1 *)
dataprop VALID_ISSUE (c: int, b: int) =
  | Verified (1, 1) of ()             (* SpecMet + BuildPassed *)
  (* OpenIssue + any BuildState — two fixed constructors so the build
     index is never a free variable to be determined from a runtime
     value. (1, 0) has NO constructor -> uninhabited (⊥) *)
  | Tracked0 (0, 0) of ()
  | Tracked1 (0, 1) of ()

(* QTT 0-weight equivalent: erased completely in C11 output *)
prfn absurd_bot {a: viewtype} (pf: VALID_ISSUE (1, 0)): a =
  case+ pf of
  | Verified () =/=> ()  (* Statically impossible: compiler proves ⊥ *)
  | Tracked0 () =/=> ()
  | Tracked1 () =/=> ()

(* Universal {...} + Existential [...] (Σ-type) over runtime uint64_t atoms *)
(* Valid carries the proof + the word only. The claim/build values are
   determined by WHICH proof constructor was used (Verified=(1,1),
   Tracked0=(0,0), Tracked1=(0,1)), so they are not carried as runtime
   dependent ints — a runtime int cannot be given a singleton type
   int c / int b from a dynamic value in ATS2. *)
datatype classified_atom =
  | {c, b: int}
    Valid of (VALID_ISSUE (c, b) | uint64)
  | BotTrash of (uint64)

fun classify_atom (claim: int, build: int, word: uint64): classified_atom =
  if claim = 1 && build = 1 then
    Valid (Verified () | word)
  else if claim = 0 && build = 0 then
    Valid (Tracked0 () | word)
  else if claim = 0 && build = 1 then
    Valid (Tracked1 () | word)
  else
    BotTrash (word)  (* (1, 0) routed to ⊥; no VALID_ISSUE proof allocated *)

(* ------------------------------------------------------------------
 * 2. Linear mmap Capability + array_v Over Flat uint64_t Words
 * ------------------------------------------------------------------ *)

absview mmap_v (l: addr, n: int)

(* Returns existential address l > null, linear mmap_v + array_v, or null *)
extern fun mmap_issues {n: pos} (fd: int, nwords: size_t n)
  : [l: addr | l > null] [b: bool] (option_v (@(mmap_v (l, n), array_v (uint64, l, n)), b) | ptr l)
  = "mac#lex_mmap_issues"

(* Consumes both linear views: use-after-munmap is a compile-time error *)
extern fun munmap_issues {l: addr | l > null} {n: pos}
  (pf_map: mmap_v (l, n), pf_arr: array_v (uint64, l, n) | p: ptr l, nwords: size_t n)
  : void = "mac#lex_munmap_issues"

(* ------------------------------------------------------------------
 * 3. Zero-Copy Row Borrow (array_v_split) + Stack Accumulator (view@)
 * ------------------------------------------------------------------ *)

#define W 4 (* e.g. 256 attributes = 4 x uint64_t words per issue *)

(* Non-destructive word read from an array_v row. array_get_at_guint is
   for stack @[a][n], not array_v + ptr, and ptr_get TAKES the value
   (invalidating the view). This C helper just loads the word; the
   array_v proof in scope at every call site guarantees the address is
   valid and the index is in bounds, so the load is safe. Defined here,
   before and_row_loop, because and_row_loop uses it. *)
%{^
static inline uint64_t lex_read_u64 (void *p) { return *(uint64_t *)p; }
%}
extern fun read_u64 {l: addr} (p: ptr l): uint64 = "mac#lex_read_u64"

(* ANDs one W-word row (array_v + ptr) into the stack accumulator.
   Top-level, no G: it only sees a single row of W words, so there is
   no issue-count constraint to thread across a call. *)
fun and_row_loop {l2: addr} {k: nat | k <= W}
  (pf_r: !array_v (uint64, l2, W) | p_r: ptr l2, acc: &(@[uint64][W]), k: size_t k): void =
  if k < i2sz(W) then let
    (* read_u64 load: the array_v proof pf_r in scope guarantees the
       row is W valid uint64 words at l2 and k < W, so this is in-bounds.
       array_get_at_guint is for stack @[a][n], not array_v. *)
    val word = read_u64 (ptr_add<uint64> (p_r, k))
    val () = acc.[k] := acc.[k] land word
  in
    and_row_loop (pf_r | p_r, acc, succ(k))
  end

(* ------------------------------------------------------------------
 * 4. Galois Intent A↑ Using view@ on a Stack-Allocated Bitset
 * ------------------------------------------------------------------ *)

(* Galois intent A↑: ANDs the rows for `issues` into `out`.
   Takes `out` as a caller-provided buffer and returns void: this ATS2
   C backend cannot return a stack array @[uint64][W] by value (it
   emits a malformed atstyarr_type prototype), so the intent is written
   into `out` instead. Semantics unchanged: out starts at all 1s and
   each listed row is ANDed into it. *)
fun intent_up_mmap {l: addr} {G: pos}
  (pf_arr: !array_v (uint64, l, G * W) |
   p_base: ptr l,
   issues: List0 (sizeLt G),
   out: &(@[uint64][W])): void =
let
  fun init_ones {k: nat | k <= W} (B: &(@[uint64][W]), k: size_t k): void =
    if k < i2sz(W) then let
      val () = B.[k] := $UNSAFE.cast{uint64}(~1)
    in
      init_ones (B, succ(k))
    end

  (* ANDs row g into acc. Nested inside intent_up_mmap so it shares the
     enclosing G and l (no separate G to thread across a call); g is
     this function's own static parameter, inferred from the size_t
     argument — the same pattern as row_subset_and_fold in
     close_intent_mmap, whose splits compile. *)
  fun and_row {g: nat | g < G}
    (pf_a: !array_v (uint64, l, G * W) | p: ptr l, g: size_t g, acc: &(@[uint64][W])): void =
  let
    val offset = g * i2sz(W)
    prval (pf_pre, pf_suf) = array_v_split_at (pf_a | offset)
    prval (pf_row, pf_rst) = array_v_split_at (pf_suf | i2sz(W))
    val p_row = ptr_add<uint64> (p, offset)
    val () = and_row_loop (pf_row | p_row, acc, i2sz(0))
    prval () = pf_a := array_v_unsplit (pf_pre, array_v_unsplit (pf_row, pf_rst))
  in
  end

  fun walk (pf_a: !array_v (uint64, l, G * W) |
            p: ptr l, xs: List0 (sizeLt G), acc: &(@[uint64][W])): void =
    case+ xs of
    | list_nil () => ()
    | list_cons (g, rest) => let
        val () = and_row (pf_a | p, g, acc)
      in
        walk (pf_a | p, rest, acc)
      end

  val () = init_ones (out, i2sz(0))
  val () = walk (pf_arr | p_base, issues, out)
in
end

(* ------------------------------------------------------------------
 * 3. Fused Zero-Allocation Closure B↓↑ Over Borrowed mmap array_v
 *    + NextClosure Loop + Hardware POPCNT Jaccard Kernel
 * ------------------------------------------------------------------
 * Fuses extent_down and intent_up into a single pass over the borrowed
 * array_v: NextClosure runs with zero heap allocations — every
 * candidate, closure, and POPCNT Jaccard score stays in stack
 * @[uint64][W] arrays (view@) and registers.
 * (ATS2 counterpart of close-intent! in next-closure.rkt.) *)

(* M = number of attributes; W words of 64 bits cover it: M <= W * 64 *)
#define M 256

extern fun popcount64 (x: uint64): int = "mac#__builtin_popcountll"

(* Shift-left for uint64 with a plain int amount. The amount is always
   a bit index in [0, 63] here (j mod 64), so the intGte(0) cast is safe;
   g0uint_lsl / << requires intGte(0), not a plain int. *)
fun shl64 (x: uint64, b: int): uint64 =
  g0uint_lsl_uint64 (x, $UNSAFE.cast{intGte(0)}(b))

(* ------------------------------------------------------------------
 * 3a. Bitset Helpers on Stack-Allocated @[uint64][W]
 * ------------------------------------------------------------------ *)

fun bit_test {j: nat | j < M}
  (A: &(@[uint64][W]), j: size_t j): bool =
let
  val w = j / i2sz(64)
  val b = g0uint2int_size_int (j mod i2sz(64))
  val mask = shl64 ($UNSAFE.cast{uint64}(1), b)
in
  (A.[w] land mask) <> $UNSAFE.cast{uint64}(0)
end

fun lectic_cand {j: nat | j < M}
  (A: &(@[uint64][W]), j: size_t j, cand: &(@[uint64][W])): void =
let
  val w_j = j / i2sz(64)
  val b_j = g0uint2int_size_int (j mod i2sz(64))
  val low_mask = shl64 ($UNSAFE.cast{uint64}(1), b_j) - $UNSAFE.cast{uint64}(1)
  val bit_j    = shl64 ($UNSAFE.cast{uint64}(1), b_j)
  fun fill {k: nat | k <= W}
    (A: &(@[uint64][W]), cand: &(@[uint64][W]), k: size_t k): void =
    if k < i2sz(W) then let
      val () =
        if k < w_j then cand.[k] := A.[k]
        else if k = w_j then cand.[k] := (A.[k] land low_mask) lor bit_j
        else cand.[k] := $UNSAFE.cast{uint64}(0)
    in
      fill (A, cand, succ(k))
    end
in
  fill (A, cand, i2sz(0))
end

fun lectic_valid {j: nat | j < M}
  (cand: &(@[uint64][W]), B: &(@[uint64][W]), j: size_t j): bool =
let
  val w_j = j / i2sz(64)
  val b_j = g0uint2int_size_int (j mod i2sz(64))
  val low_mask = shl64 ($UNSAFE.cast{uint64}(1), b_j) - $UNSAFE.cast{uint64}(1)
  fun chk {k: nat | k <= W}
    (cand: &(@[uint64][W]), B: &(@[uint64][W]), k: size_t k): bool =
    if k < w_j then
      if cand.[k] = B.[k] then chk (cand, B, succ(k)) else false
    else if k = w_j then
      (cand.[k] land low_mask) = (B.[k] land low_mask)
    else true
in
  chk (cand, B, i2sz(0))
end

(* ------------------------------------------------------------------
 * 3b. Fused Zero-Allocation Closure B↓↑ Over Borrowed mmap array_v
 * ------------------------------------------------------------------ *)

fun close_intent_mmap {l: addr} {G: pos}
  (pf_arr: !array_v (uint64, l, G * W) |
   p_base: ptr l,
   G_cnt: size_t G,
   cand: &(@[uint64][W]),
   out_B: &(@[uint64][W])): void =
let
  (* Initialize out_B = M (all 1s) *)
  fun init_ones {k: nat | k <= W} (B: &(@[uint64][W]), k: size_t k): void =
    if k < i2sz(W) then let
      val () = B.[k] := $UNSAFE.cast{uint64}(~1)
    in
      init_ones (B, succ(k))
    end

  fun row_subset_and_fold {g: nat | g <= G}
    (pf_a: !array_v (uint64, l, G * W) |
     p: ptr l, g: size_t g, cand: &(@[uint64][W]), B: &(@[uint64][W])): void =
    if g < G_cnt then let
      val offset = g * i2sz(W)
      prval (pf_pre, pf_suf) = array_v_split_at (pf_a | offset)
      prval (pf_row, pf_rst) = array_v_split_at (pf_suf | i2sz(W))
      val p_row = ptr_add<uint64> (p, offset)

      fun is_sub {l2: addr} {k: nat | k <= W}
        (pf_r: !array_v (uint64, l2, W) | pr: ptr l2, c: &(@[uint64][W]), k: size_t k): bool =
        if k < i2sz(W) then
          let
            val rw = read_u64 (ptr_add<uint64> (pr, k))
          in
            if (c.[k] land rw) = c.[k] then is_sub (pf_r | pr, c, succ(k)) else false
          end
        else true

      fun fold_and {l2: addr} {k: nat | k <= W}
        (pf_r: !array_v (uint64, l2, W) | pr: ptr l2, B: &(@[uint64][W]), k: size_t k): void =
        if k < i2sz(W) then let
          val rw = read_u64 (ptr_add<uint64> (pr, k))
          val () = B.[k] := B.[k] land rw
        in
          fold_and (pf_r | pr, B, succ(k))
        end

      val () = if is_sub (pf_row | p_row, cand, i2sz(0)) then
                 fold_and (pf_row | p_row, B, i2sz(0))
      prval () = pf_a := array_v_unsplit (pf_pre, array_v_unsplit (pf_row, pf_rst))
    in
      row_subset_and_fold (pf_a | p, succ(g), cand, B)
    end

  val () = init_ones (out_B, i2sz(0))
  val () = row_subset_and_fold (pf_arr | p_base, i2sz(0), cand, out_B)
in
end

(* ------------------------------------------------------------------
 * 3c. NextClosure Loop + Hardware POPCNT Jaccard Kernel
 * ------------------------------------------------------------------ *)

fun next_closure_mmap {l: addr} {G: pos}
  (pf_arr: !array_v (uint64, l, G * W) |
   p_base: ptr l,
   G_cnt: size_t G,
   on_concept: (&(@[uint64][W])) -<cloref1> void): void =
let
  var A    = @[uint64][W]($UNSAFE.cast{uint64}(0))
  var cand = @[uint64][W]($UNSAFE.cast{uint64}(0))
  var B    = @[uint64][W]($UNSAFE.cast{uint64}(0))

  (* Start at top concept T = empty-down-up *)
  val () = close_intent_mmap (pf_arr | p_base, G_cnt, cand, A)
  val () = on_concept (A)

  fun step_j {j: int | j < M}
    (pf_a: !array_v (uint64, l, G * W) |
     p: ptr l,
     A: &(@[uint64][W]), cand: &(@[uint64][W]), B: &(@[uint64][W]),
     j: int j): bool =
    if j < 0 then false
    else let
      val j_sz = g1int2uint_int_size (j)
    in
      if bit_test (A, j_sz) then step_j (pf_a | p, A, cand, B, j - 1)
      else let
        val () = lectic_cand (A, j_sz, cand)
        val () = close_intent_mmap (pf_a | p, G_cnt, cand, B)
      in
        if lectic_valid (cand, B, j_sz) then let
          fun copy_B {k: nat | k <= W}
            (src: &(@[uint64][W]), dst: &(@[uint64][W]), k: size_t k): void =
            if k < i2sz(W) then (dst.[k] := src.[k]; copy_B (src, dst, succ(k)))
          val () = copy_B (B, A, i2sz(0))
          val () = on_concept (A)
        in
          true
        end else
          step_j (pf_a | p, A, cand, B, j - 1)
      end
    end

  fun outer_loop
    (pf_a: !array_v (uint64, l, G * W) |
     p: ptr l, A: &(@[uint64][W]), cand: &(@[uint64][W]), B: &(@[uint64][W])): void =
    if step_j (pf_a | p, A, cand, B, M - 1) then outer_loop (pf_a | p, A, cand, B)
in
  outer_loop (pf_arr | p_base, A, cand, B)
end

fun jaccard_popcount (A: &(@[uint64][W]), B: &(@[uint64][W])): double =
let
  fun loop {k: nat | k <= W}
    (A: &(@[uint64][W]), B: &(@[uint64][W]), k: size_t k,
     inter: int, uni: int): @(int, int) =
    if k < i2sz(W) then let
      val wa = A.[k]
      val wb = B.[k]
    in
      loop (A, B, succ(k),
            inter + popcount64 (wa land wb),
            uni   + popcount64 (wa lor  wb))
    end else @(inter, uni)
  val @(inter, uni) = loop (A, B, i2sz(0), 0, 0)
in
  if uni = 0 then 0.0 else g0int2float_int_double(inter) / g0int2float_int_double(uni)
end
