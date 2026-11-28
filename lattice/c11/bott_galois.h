// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// Bott-Galois symbolic tensor kernel (C11).
// Exact integer / exact rational paths are kept strictly separate from
// the approximate float (f64) path: they are different functions with
// different outputs and are never mixed inside a kernel.
// Invariant bitmask conventions (manifest lattice/compiler_manifest.rkt):
//   bit 0 linearity, bit 5 contraction-assoc. The exact paths preserve
//   both (mask 0x21); the float path preserves only linearity (mask 0x01)
//   because it lacks schedule-independent exactness.

#ifndef BOTT_GALOIS_H
#define BOTT_GALOIS_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

#ifdef __cplusplus
extern "C" {
#endif

// Error codes. Overflow is reported, never wrapped silently.
#define BG_OK 0
#define BG_ERR_NULL 1
#define BG_ERR_OVERFLOW 2
#define BG_ERR_BAD_SHAPE 3
#define BG_ERR_DIV_ZERO 4

// ------------------------------------------------------------------
// Counting allocator: tracks current and peak heap bytes allocated
// through bg_malloc / bg_free. Callers must pass the same size to
// bg_free that was passed to bg_malloc.
// ------------------------------------------------------------------
void *bg_malloc(size_t size);
void bg_free(void *ptr, size_t size);
size_t bg_heap_current_bytes(void);
size_t bg_heap_peak_bytes(void);

// ------------------------------------------------------------------
// Exact integer path: dense matmul over int64, overflow-checked.
//   A: M x K, B: K x N, C: M x N, all row-major.
//   *ops_out counts scalar multiply-adds (M*N*K on success).
// Returns BG_OK or BG_ERR_OVERFLOW (C is left partially written on
// overflow; the caller must treat the result as invalid).
// ------------------------------------------------------------------
int bg_dense_matmul_i64(const int64_t *a, const int64_t *b, int64_t *c,
                        size_t m, size_t n, size_t k, uint64_t *ops_out);

// ------------------------------------------------------------------
// Approximate float path (SEPARATE from exact): dense matmul in double.
//   A: M x K, B: K x N, C: M x N, all row-major.
//   *ops_out counts scalar multiply-adds (M*N*K).
// Labelled APPROXIMATE in every output; never compared as exact.
// ------------------------------------------------------------------
void bg_dense_matmul_f64(const double *a, const double *b, double *c,
                         size_t m, size_t n, size_t k, uint64_t *ops_out);

// ------------------------------------------------------------------
// BM2 contraction chain. Shapes (fixed, per manifest task):
//   T1: 8x8x8  [i][j][k], T2: 8x8 [k][l], T3: 8 [l]
//   Result S: 8x8 [i][j].
// Contraction indices: T1.k with T2.k, then result.l with T3.l.
// Order 0 (naive left-to-right): (T1 x T2) -> R(8x8x8), then R x T3.
// Order 1 (optimal / smallest-first): (T2 x T3) -> V(8), then T1 x V.
// Op counts: order 0 = 4096 + 512 = 4608; order 1 = 64 + 512 = 576.
// ------------------------------------------------------------------
#define BG_BM2_DIM 8
#define BG_ORDER_NAIVE 0
#define BG_ORDER_OPTIMAL 1

int bg_contract_t1_t2_i64(const int64_t *t1, const int64_t *t2,
                          int64_t *r, uint64_t *ops_out);
int bg_contract_r_t3_i64(const int64_t *r, const int64_t *t3,
                         int64_t *s, uint64_t *ops_out);
int bg_contract_t2_t3_i64(const int64_t *t2, const int64_t *t3,
                          int64_t *v, uint64_t *ops_out);
int bg_contract_t1_v_i64(const int64_t *t1, const int64_t *v,
                         int64_t *s, uint64_t *ops_out);
int bg_dense_contract_chain_i64(const int64_t *t1, const int64_t *t2,
                                const int64_t *t3, int64_t *s, int order,
                                uint64_t *ops_out);

// ------------------------------------------------------------------
// Memoized canonical-form cache for repeated sub-contractions.
// Fixed-size (64-entry) open-addressing hash table. Key encodes
// (tensor-id pair, contracted index, result length) so a cached
// intermediate is reused only for the identical contraction.
// ------------------------------------------------------------------
#define BG_MEMO_SLOTS 64
#define BG_MEMO_MAX_LEN 512

typedef struct {
    int valid;
    uint64_t key;
    size_t len;
    int64_t data[BG_MEMO_MAX_LEN];
} bg_memo_entry;

typedef struct {
    bg_memo_entry slots[BG_MEMO_SLOTS];
    uint64_t hits;
    uint64_t misses;
} bg_memo_cache;

uint64_t bg_memo_key(uint32_t id_a, uint32_t id_b, uint32_t contract_idx,
                     size_t len);
void bg_memo_init(bg_memo_cache *cache);
int bg_memo_lookup(bg_memo_cache *cache, uint64_t key, int64_t *out,
                   size_t len);
void bg_memo_store(bg_memo_cache *cache, uint64_t key, const int64_t *data,
                   size_t len);

// Factorized BM2 contraction: contracts the smallest intermediate
// first (T2 x T3 -> V) and reuses V from the memo cache on repeat
// calls. The full 8x8x8 intermediate R is never materialized.
// Tensor ids: T1=1, T2=2, T3=3.
int bg_contract_chain_factorized_i64(const int64_t *t1, const int64_t *t2,
                                     const int64_t *t3, int64_t *s,
                                     bg_memo_cache *cache,
                                     uint64_t *ops_out);

// ------------------------------------------------------------------
// Exact rational path: numerator/denominator as int64, gcd-reduced,
// overflow-checked. Denominator is always > 0 after normalization.
// ------------------------------------------------------------------
typedef struct {
    int64_t num;
    int64_t den;
} bg_rat;

int bg_rat_make(int64_t num, int64_t den, bg_rat *out);
int bg_rat_add(bg_rat a, bg_rat b, bg_rat *out);
int bg_rat_mul(bg_rat a, bg_rat b, bg_rat *out);
int bg_rat_neg(bg_rat a, bg_rat *out);
int bg_rat_equal(bg_rat a, bg_rat b);
int bg_rat_is_zero(bg_rat a);

// ------------------------------------------------------------------
// Cl(4,1) multivector: 32 rational coefficients, one per blade.
// Blade index is the 5-bit mask of basis vectors e0..e4.
// Metric: e_i^2 = +1 for i < 4, e_4^2 = -1. e_i e_j = -e_j e_i (i != j).
// ------------------------------------------------------------------
#define BG_CL_DIM 5
#define BG_CL_BLADES 32

typedef struct {
    bg_rat c[BG_CL_BLADES];
} bg_mv;

void bg_mv_zero(bg_mv *mv);
int bg_mv_from_blade(int mask, bg_rat coeff, bg_mv *out);
int bg_mv_from_scalar(bg_rat coeff, bg_mv *out);
// Blade multiply: returns out_mask and out_sign (+1/-1) for e_a * e_b.
void bg_blade_mul(int a, int b, int *out_mask, int *out_sign);
// Graded geometric product, exact. *ops_out counts the number of
// nonzero-coefficient blade-pair products evaluated.
int bg_mv_geometric_product(const bg_mv *x, const bg_mv *y, bg_mv *out,
                            uint64_t *ops_out);
int bg_mv_add(const bg_mv *x, const bg_mv *y, bg_mv *out);
int bg_mv_equal(const bg_mv *x, const bg_mv *y);
int bg_mv_is_zero(const bg_mv *mv);

#ifdef __cplusplus
}
#endif

#endif // BOTT_GALOIS_H
