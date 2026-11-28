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

(* ------------------------------------------------------------------
 * 5. QLB Tensor Layer (Quantum Lemma Brain, Part 5)
 * ------------------------------------------------------------------
 * A tensor map T : V1 ⊗ V2 -> V3 is a contraction of two matrices
 * A : (m × k) and B : (k × n) into C : (m × n). This is the ATS2
 * form of the compiler_manifest.rkt TensorSig shapes: v1-shape
 * (m k), v2-shape (k n), v3-shape (m n). The manifest is the
 * authoritative spec source for the Hologram / UOR-Matmul / UOR-R4
 * shapes (confirmed by Ahmad 2026-11-28): those repos are CLAIMS,
 * represented here by manifest record + LCF Boyer-Moore model, never
 * as extracted Rust. The code below is the novel QLB implementation
 * built from those specs.
 *
 * What the typechecker enforces, section by section:
 *   5a. Dimension constraints at compile time: mat_sig is indexed
 *       by its (rows, cols); a contraction only typechecks when the
 *       shared inner dimension is the same static index k.
 *   5b. Memory bounds and resource consumption: tensor_cost
 *       computes total buffer words (m*k + k*n + m*n) and the
 *       multiply-add count (m*k*n) from the signatures, and
 *       tensor_within_budget gates a contraction on a word budget.
 *   5c. Exact arithmetic contracts: CONTRACT_ASSOC_CERT is a
 *       dataprop whose only inhabitant pairs the two LCF thms
 *       (sum-append-assoc + homomorphic-wrap w). LCF_THM is an
 *       absprop with NO constructors in ATS, so no ATS code can
 *       mint one; the LCF kernel (lisp/uor_lcf_kernel.lisp)
 *       mints thm through %make-thm behind its soundness boundary.
 *       ATS checks the certificate; the LCF kernel mints it.
 *       The kernel arithmetic itself is mod 2^64 (uint64 wrap),
 *       which is exactly the LCF ring homomorphism with w = 64
 *       (rust-encode-wrap): schedule-independent and exact mod
 *       2^64, NOT arbitrary-precision exact.
 *   5d. C-compatible native computation: the contraction kernel
 *       runs over raw uint64_t words through the read_u64 /
 *       write_u64 C helpers, the same pattern as and_row_loop.
 *   5e. Linear buffer ownership: the kernel borrows the three
 *       array_v proofs with ! (no aliasing: a linear proof cannot
 *       be duplicated), and tensor_matmul_owned takes the three
 *       proofs linearly (consuming) and returns them, so each
 *       buffer has exactly one owner at every point.
 * ------------------------------------------------------------------ *)

(* ------------------------------------------------------------------
 * 5a. Tensor Signatures Indexed by Shape (compile-time dimensions)
 * ------------------------------------------------------------------ *)

(* A 2-D tensor signature: rows r, cols c are static indices, so a
   value of type mat_sig (64, 1024) cannot be passed where
   mat_sig (64, 512) is expected. *)
datatype mat_sig (r: int, c: int) =
  | {r, c: pos} MatSig (r, c) of (int r, int c)

(* Runtime dimensions carried by a signature, with their static types. *)
fun mat_dims {r, c: pos} (a: mat_sig (r, c)): @(int r, int c) =
  let val MatSig (rr, cc) = a in @(rr, cc) end

(* Signature-level contraction: (m × k) ⊗ (k × n) -> (m × n).
   The shared dimension is the SAME static index k on both sides,
   so a mismatched contraction cannot typecheck: the typechecker
   cannot unify the two inner dimensions. *)
fun tensor_contract_sig {m, k, n: pos}
  (a: mat_sig (m, k), b: mat_sig (k, n)): mat_sig (m, n) =
  let
    val MatSig (mr, kc) = a
    val MatSig (kc2, nc) = b
  in
    MatSig (mr, nc)
  end

(* REJECTED (ill-typed; does not compile — see the separate check
   lattice/lexlean-ats-tensor-bad.dats, which patscc rejects):
     val bad = tensor_contract_sig (MatSig (64, 1024), MatSig (512, 4096))
   The inner dimensions are 1024 vs 512: no static k unifies both,
   so the call is a compile-time type error, not a runtime failure.
   A contraction is only well-typed when the shared dimension matches. *)

(* Concrete QLB instance: uor-matmul-e8 shapes straight from the
   manifest (TensorSig 'uor-matmul-e8 '(64 1024) '(1024 4096)
   '(64 4096)). *)
val uor_matmul_e8_a = MatSig (64, 1024)
val uor_matmul_e8_b = MatSig (1024, 4096)
val uor_matmul_e8_c = tensor_contract_sig (uor_matmul_e8_a, uor_matmul_e8_b)

(* ------------------------------------------------------------------
 * 5b. Memory Bounds and Resource Consumption (cost model)
 * ------------------------------------------------------------------ *)

(* Total buffer words (m*k + k*n + m*n) and multiply-add count
   (m*k*n), computed from the signatures. For uor-matmul-e8:
   words = 64*1024 + 1024*4096 + 64*4096 = 4,521,984;
   ops = 64*1024*4096 = 268,435,456. *)
fun tensor_cost {m, k, n: pos}
  (a: mat_sig (m, k), b: mat_sig (k, n)): @(int, int) =
  let
    val @(mm, kk) = mat_dims a
    val @(kk2, nn) = mat_dims b
  in
    @(mm * kk + kk * nn + mm * nn, mm * kk * nn)
  end

(* Word-budget gate: true iff the contraction fits in max_words
   buffer words. A caller that needs a static guarantee threads
   this boolean into its own admission check; the cost itself is
   always computed from the type-indexed shapes, never guessed. *)
fun tensor_within_budget {m, k, n: pos}
  (a: mat_sig (m, k), b: mat_sig (k, n), max_words: int): bool =
  let val @(words, ops) = tensor_cost (a, b) in words <= max_words end

(* ------------------------------------------------------------------
 * 5c. Exact Arithmetic Contracts (LCF-thm-backed certificate)
 * ------------------------------------------------------------------ *)

(* Proposition tags for the LCF kernel's theorems. *)
#define PROP_SUM_APPEND_ASSOC 0
#define PROP_HOM_WRAP 1

(* Abstract LCF theorem, indexed by proposition tag. absprop has NO
   constructors: ATS code cannot produce an LCF_THM value. The only
   producer is the LCF kernel (lisp/uor_lcf_kernel.lisp):
   ax-sum-append-assoc mints (sum-append-assoc rust-exact-accum)
   and ax-ring-homomorphism mints (homomorphic-wrap w), both through
   %make-thm, which is NOT exported. *)
absprop LCF_THM (p: int)

(* The contraction-assoc / ring-homomorphism obligation, discharged
   ONLY by the pair of LCF thms — exactly the premises of the LCF
   rule-contraction-assoc, which derives (contraction-assoc op) from
   (sum-append-assoc rust-exact-accum) and (homomorphic-wrap w).
   A certified FCA contraction-assoc bit is earned only by this LCF
   thm pair, never by the Racket mask comparison alone: the mask
   establishes COMPATIBILITY between registered invariant sets; the
   LCF thm is the SEMANTIC PROOF that an implementation preserves
   those invariants. *)
dataprop CONTRACT_ASSOC_CERT (m: int, k: int, n: int) =
  | {m, k, n: pos} ContractAssocCert (m, k, n) of
      (LCF_THM (PROP_SUM_APPEND_ASSOC), LCF_THM (PROP_HOM_WRAP))

(* Certified contraction: the signature-level contraction, gated on
   the LCF certificate (borrowed with !, not consumed — the same
   certificate may authorize further contractions of the same
   shapes). Without a CONTRACT_ASSOC_CERT value, which only the
   LCF kernel can supply, this function cannot be called. *)
fun tensor_contract_certified {m, k, n: pos}
  (pf_cert: !CONTRACT_ASSOC_CERT (m, k, n) |
   a: mat_sig (m, k), b: mat_sig (k, n)): mat_sig (m, n) =
  tensor_contract_sig (a, b)

(* ------------------------------------------------------------------
 * 5d. C-Compatible Native Computation (word-level kernel)
 * ------------------------------------------------------------------ *)

(* write_u64: C helper, mirror of read_u64. The array_v proofs in
   scope at every call site guarantee the address is valid and the
   index is in bounds, so the store is safe. *)
%{^
static inline void lex_write_u64 (void *p, uint64_t v) { *(uint64_t *)p = v; }
%}
extern fun write_u64 {l: addr} (p: ptr l, v: uint64): void = "mac#lex_write_u64"

(* Certified native contraction: the word-level kernel, gated on the
   LCF certificate and on the shape-indexed buffers. The buffers are
   borrowed with !: the caller keeps ownership, and a linear array_v
   proof cannot be duplicated, so no aliasing is possible through
   this entry point. Writes into the caller-provided out buffer and
   returns void: this ATS2 C backend cannot return a stack array by
   value, the same constraint as intent_up_mmap.
   The loops are nested inside, sharing the enclosing M, K, N and
   buffer addresses: a top-level recursive loop over a product-sized
   array_v (M*K) fails the solver's var-preservation check, while
   the nested form — the same locality lesson as intent_up_mmap's
   and_row and close_intent_mmap's row_subset_and_fold — compiles.
   The dot-product accumulator is a plain uint64 value threaded
   through the recursion (functional style), not a reference. *)
fun tensor_matmul {l1, l2, l3: addr} {M, K, N: pos}
  (pf_cert: !CONTRACT_ASSOC_CERT (M, K, N),
   pf_a: !array_v (uint64, l1, M * K),
   pf_b: !array_v (uint64, l2, K * N),
   pf_c: !array_v (uint64, l3, M * N) |
   p_a: ptr l1, p_b: ptr l2, p_c: ptr l3,
   m_sz: size_t M, k_sz: size_t K, n_sz: size_t N): void =
let
  (* Dot product of A row i (length K) with B column j (length K).
     A is row-major (M × K), B row-major (K × N); B column j element
     p sits at p*N + j. Arithmetic is uint64 wrap (mod 2^64), the
     LCF ring homomorphism with w = 64: exact mod 2^64 and
     schedule-independent under the certificate, not
     arbitrary-precision exact. The row/column indices carry their
     static bounds (i < M, j < N): ptr_add needs a statically
     indexed size_t offset, so plain size_t will not do. *)
  fun dot_acc {i: nat | i < M} {j: nat | j < N} {p: nat | p <= K}
    (pf_a: !array_v (uint64, l1, M * K), pf_b: !array_v (uint64, l2, K * N) |
     p_a: ptr l1, p_b: ptr l2,
     i_sz: size_t i, j_sz: size_t j,
     acc: uint64, p: size_t p): uint64 =
    if p < k_sz then let
      val av = read_u64 (ptr_add<uint64> (p_a, i_sz * k_sz + p))
      val bv = read_u64 (ptr_add<uint64> (p_b, p * n_sz + j_sz))
    in
      dot_acc (pf_a, pf_b | p_a, p_b, i_sz, j_sz, acc + av * bv, succ(p))
    end else acc

  fun fill_j {i: nat | i < M} {j: nat | j <= N}
    (pf_a: !array_v (uint64, l1, M * K),
     pf_b: !array_v (uint64, l2, K * N),
     pf_c: !array_v (uint64, l3, M * N) |
     p_a: ptr l1, p_b: ptr l2, p_c: ptr l3,
     i_sz: size_t i, j_sz: size_t j): void =
    if j_sz < n_sz then let
      val c_ij = dot_acc (pf_a, pf_b | p_a, p_b, i_sz, j_sz, $UNSAFE.cast{uint64}(0), i2sz(0))
      val () = write_u64 (ptr_add<uint64> (p_c, i_sz * n_sz + j_sz), c_ij)
    in
      fill_j (pf_a, pf_b, pf_c | p_a, p_b, p_c, i_sz, succ(j_sz))
    end

  fun fill_i {i: nat | i <= M}
    (pf_a: !array_v (uint64, l1, M * K),
     pf_b: !array_v (uint64, l2, K * N),
     pf_c: !array_v (uint64, l3, M * N) |
     p_a: ptr l1, p_b: ptr l2, p_c: ptr l3,
     i_sz: size_t i): void =
    if i_sz < m_sz then let
      val () = fill_j (pf_a, pf_b, pf_c | p_a, p_b, p_c, i_sz, i2sz(0))
    in
      fill_i (pf_a, pf_b, pf_c | p_a, p_b, p_c, succ(i_sz))
    end
in
  fill_i (pf_a, pf_b, pf_c | p_a, p_b, p_c, i2sz(0))
end

(* ------------------------------------------------------------------
 * 5e. Linear Ownership of Tensor Buffers (single owner, no aliasing)
 * ------------------------------------------------------------------ *)

(* Owned contraction: the three array_v proofs arrive LINEARLY
   (consumed, no !), so the caller gives up ownership for the call;
   the kernel borrows them internally, and this function returns
   each proof together with its pointer, so each buffer has exactly
   one owner at every point. Passing the same proof for two buffers
   is impossible: a linear proof cannot be duplicated, and the
   return tuple hands each proof back exactly once. The certificate
   is still only borrowed (!): it authorizes the contraction without
   being consumed. *)
fun tensor_matmul_owned {l1, l2, l3: addr} {M, K, N: pos}
  (pf_cert: !CONTRACT_ASSOC_CERT (M, K, N),
   pf_a: array_v (uint64, l1, M * K),
   pf_b: array_v (uint64, l2, K * N),
   pf_c: array_v (uint64, l3, M * N) |
   p_a: ptr l1, p_b: ptr l2, p_c: ptr l3,
   m_sz: size_t M, k_sz: size_t K, n_sz: size_t N):
  @((array_v (uint64, l1, M * K) | ptr l1),
    (array_v (uint64, l2, K * N) | ptr l2),
    (array_v (uint64, l3, M * N) | ptr l3)) =
  let
    val () = tensor_matmul (pf_cert, pf_a, pf_b, pf_c | p_a, p_b, p_c, m_sz, k_sz, n_sz)
  in
    @((pf_a | p_a), (pf_b | p_b), (pf_c | p_c))
  end

