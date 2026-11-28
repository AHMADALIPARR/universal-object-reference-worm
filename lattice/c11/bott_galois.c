// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// Bott-Galois symbolic tensor kernel (C11) -- implementation.
// Exact integer / exact rational paths are strictly separate from the
// approximate float path. Overflow is reported, never wrapped.

#include "bott_galois.h"

#include <string.h>

// ------------------------------------------------------------------
// Counting allocator
// ------------------------------------------------------------------
static size_t g_heap_current = 0;
static size_t g_heap_peak = 0;

void *bg_malloc(size_t size)
{
    void *p = malloc(size == 0 ? 1 : size);
    if (p != NULL) {
        g_heap_current += size;
        if (g_heap_current > g_heap_peak) {
            g_heap_peak = g_heap_current;
        }
    }
    return p;
}

void bg_free(void *ptr, size_t size)
{
    if (ptr != NULL) {
        free(ptr);
        if (g_heap_current >= size) {
            g_heap_current -= size;
        } else {
            g_heap_current = 0;
        }
    }
}

size_t bg_heap_current_bytes(void) { return g_heap_current; }
size_t bg_heap_peak_bytes(void) { return g_heap_peak; }

// ------------------------------------------------------------------
// Exact integer matmul (BM1)
// ------------------------------------------------------------------
int bg_dense_matmul_i64(const int64_t *a, const int64_t *b, int64_t *c,
                        size_t m, size_t n, size_t k, uint64_t *ops_out)
{
    if (a == NULL || b == NULL || c == NULL || ops_out == NULL) {
        return BG_ERR_NULL;
    }
    // Loop order i,k,j (row of B streamed once per k): each output
    // element still accumulates over t in increasing order, so the
    // exact result is identical to the ijk order; only the cache
    // behaviour differs. C is zeroed first, then accumulated into.
    uint64_t ops = 0;
    for (size_t idx = 0; idx < m * n; idx++) {
        c[idx] = 0;
    }
    for (size_t i = 0; i < m; i++) {
        for (size_t t = 0; t < k; t++) {
            int64_t aik = a[i * k + t];
            for (size_t j = 0; j < n; j++) {
                int64_t prod = 0;
                if (__builtin_mul_overflow(aik, b[t * n + j], &prod)) {
                    return BG_ERR_OVERFLOW;
                }
                if (__builtin_add_overflow(c[i * n + j], prod,
                                           &c[i * n + j])) {
                    return BG_ERR_OVERFLOW;
                }
                ops++;
            }
        }
    }
    *ops_out = ops;
    return BG_OK;
}

void bg_dense_matmul_f64(const double *a, const double *b, double *c,
                         size_t m, size_t n, size_t k, uint64_t *ops_out)
{
    // APPROXIMATE path: double arithmetic, no exactness claim.
    uint64_t ops = 0;
    if (a == NULL || b == NULL || c == NULL) {
        if (ops_out != NULL) {
            *ops_out = 0;
        }
        return;
    }
    // Same i,k,j order as the exact path: each output element still
    // accumulates over t in increasing order.
    for (size_t idx = 0; idx < m * n; idx++) {
        c[idx] = 0.0;
    }
    for (size_t i = 0; i < m; i++) {
        for (size_t t = 0; t < k; t++) {
            double aik = a[i * k + t];
            for (size_t j = 0; j < n; j++) {
                c[i * n + j] += aik * b[t * n + j];
                ops++;
            }
        }
    }
    if (ops_out != NULL) {
        *ops_out = ops;
    }
}

// ------------------------------------------------------------------
// BM2 contraction chain (exact int64, overflow-checked)
// Layouts: T1[i][j][k] index ((i*8)+j)*8+k; T2[k][l] index k*8+l;
// R[i][j][l] index ((i*8)+j)*8+l; V[k] index k; S[i][j] index i*8+j.
// ------------------------------------------------------------------
int bg_contract_t1_t2_i64(const int64_t *t1, const int64_t *t2,
                          int64_t *r, uint64_t *ops_out)
{
    if (t1 == NULL || t2 == NULL || r == NULL || ops_out == NULL) {
        return BG_ERR_NULL;
    }
    uint64_t ops = 0;
    for (size_t i = 0; i < BG_BM2_DIM; i++) {
        for (size_t j = 0; j < BG_BM2_DIM; j++) {
            for (size_t l = 0; l < BG_BM2_DIM; l++) {
                int64_t acc = 0;
                for (size_t k = 0; k < BG_BM2_DIM; k++) {
                    int64_t prod = 0;
                    if (__builtin_mul_overflow(
                            t1[(i * BG_BM2_DIM + j) * BG_BM2_DIM + k],
                            t2[k * BG_BM2_DIM + l], &prod)) {
                        return BG_ERR_OVERFLOW;
                    }
                    if (__builtin_add_overflow(acc, prod, &acc)) {
                        return BG_ERR_OVERFLOW;
                    }
                    ops++;
                }
                r[(i * BG_BM2_DIM + j) * BG_BM2_DIM + l] = acc;
            }
        }
    }
    *ops_out = ops;
    return BG_OK;
}

int bg_contract_r_t3_i64(const int64_t *r, const int64_t *t3,
                         int64_t *s, uint64_t *ops_out)
{
    if (r == NULL || t3 == NULL || s == NULL || ops_out == NULL) {
        return BG_ERR_NULL;
    }
    uint64_t ops = 0;
    for (size_t i = 0; i < BG_BM2_DIM; i++) {
        for (size_t j = 0; j < BG_BM2_DIM; j++) {
            int64_t acc = 0;
            for (size_t l = 0; l < BG_BM2_DIM; l++) {
                int64_t prod = 0;
                if (__builtin_mul_overflow(
                        r[(i * BG_BM2_DIM + j) * BG_BM2_DIM + l],
                        t3[l], &prod)) {
                    return BG_ERR_OVERFLOW;
                }
                if (__builtin_add_overflow(acc, prod, &acc)) {
                    return BG_ERR_OVERFLOW;
                }
                ops++;
            }
            s[i * BG_BM2_DIM + j] = acc;
        }
    }
    *ops_out = ops;
    return BG_OK;
}

int bg_contract_t2_t3_i64(const int64_t *t2, const int64_t *t3,
                          int64_t *v, uint64_t *ops_out)
{
    if (t2 == NULL || t3 == NULL || v == NULL || ops_out == NULL) {
        return BG_ERR_NULL;
    }
    uint64_t ops = 0;
    for (size_t k = 0; k < BG_BM2_DIM; k++) {
        int64_t acc = 0;
        for (size_t l = 0; l < BG_BM2_DIM; l++) {
            int64_t prod = 0;
            if (__builtin_mul_overflow(t2[k * BG_BM2_DIM + l], t3[l],
                                       &prod)) {
                return BG_ERR_OVERFLOW;
            }
            if (__builtin_add_overflow(acc, prod, &acc)) {
                return BG_ERR_OVERFLOW;
            }
            ops++;
        }
        v[k] = acc;
    }
    *ops_out = ops;
    return BG_OK;
}

int bg_contract_t1_v_i64(const int64_t *t1, const int64_t *v,
                         int64_t *s, uint64_t *ops_out)
{
    if (t1 == NULL || v == NULL || s == NULL || ops_out == NULL) {
        return BG_ERR_NULL;
    }
    uint64_t ops = 0;
    for (size_t i = 0; i < BG_BM2_DIM; i++) {
        for (size_t j = 0; j < BG_BM2_DIM; j++) {
            int64_t acc = 0;
            for (size_t k = 0; k < BG_BM2_DIM; k++) {
                int64_t prod = 0;
                if (__builtin_mul_overflow(
                        t1[(i * BG_BM2_DIM + j) * BG_BM2_DIM + k],
                        v[k], &prod)) {
                    return BG_ERR_OVERFLOW;
                }
                if (__builtin_add_overflow(acc, prod, &acc)) {
                    return BG_ERR_OVERFLOW;
                }
                ops++;
            }
            s[i * BG_BM2_DIM + j] = acc;
        }
    }
    *ops_out = ops;
    return BG_OK;
}

int bg_dense_contract_chain_i64(const int64_t *t1, const int64_t *t2,
                                const int64_t *t3, int64_t *s, int order,
                                uint64_t *ops_out)
{
    if (t1 == NULL || t2 == NULL || t3 == NULL || s == NULL ||
        ops_out == NULL) {
        return BG_ERR_NULL;
    }
    if (order != BG_ORDER_NAIVE && order != BG_ORDER_OPTIMAL) {
        return BG_ERR_BAD_SHAPE;
    }
    uint64_t ops1 = 0;
    uint64_t ops2 = 0;
    int rc = BG_OK;
    if (order == BG_ORDER_NAIVE) {
        // (T1 x T2) -> R (512 int64, materialized), then R x T3.
        int64_t r[BG_MEMO_MAX_LEN];
        rc = bg_contract_t1_t2_i64(t1, t2, r, &ops1);
        if (rc != BG_OK) {
            return rc;
        }
        rc = bg_contract_r_t3_i64(r, t3, s, &ops2);
        if (rc != BG_OK) {
            return rc;
        }
    } else {
        // (T2 x T3) -> V (8 int64), then T1 x V. No 512 intermediate.
        int64_t v[BG_BM2_DIM];
        rc = bg_contract_t2_t3_i64(t2, t3, v, &ops1);
        if (rc != BG_OK) {
            return rc;
        }
        rc = bg_contract_t1_v_i64(t1, v, s, &ops2);
        if (rc != BG_OK) {
            return rc;
        }
    }
    *ops_out = ops1 + ops2;
    return BG_OK;
}

// ------------------------------------------------------------------
// Memo cache
// ------------------------------------------------------------------
uint64_t bg_memo_key(uint32_t id_a, uint32_t id_b, uint32_t contract_idx,
                     size_t len)
{
    uint64_t key = ((uint64_t)id_a << 40) | ((uint64_t)id_b << 24) |
                   ((uint64_t)contract_idx << 16) | (uint64_t)len;
    // Finalizer mix so neighbouring ids do not collide in low bits.
    key ^= key >> 33;
    key *= 0xff51afd7ed558ccdULL;
    key ^= key >> 33;
    return key;
}

void bg_memo_init(bg_memo_cache *cache)
{
    if (cache == NULL) {
        return;
    }
    memset(cache, 0, sizeof(*cache));
}

static size_t bg_memo_slot(uint64_t key)
{
    return (size_t)(key % BG_MEMO_SLOTS);
}

int bg_memo_lookup(bg_memo_cache *cache, uint64_t key, int64_t *out,
                   size_t len)
{
    if (cache == NULL || out == NULL || len > BG_MEMO_MAX_LEN) {
        return 0;
    }
    size_t slot = bg_memo_slot(key);
    for (size_t probe = 0; probe < BG_MEMO_SLOTS; probe++) {
        bg_memo_entry *e = &cache->slots[(slot + probe) % BG_MEMO_SLOTS];
        if (!e->valid) {
            cache->misses++;
            return 0;
        }
        if (e->key == key && e->len == len) {
            memcpy(out, e->data, len * sizeof(int64_t));
            cache->hits++;
            return 1;
        }
    }
    cache->misses++;
    return 0;
}

void bg_memo_store(bg_memo_cache *cache, uint64_t key, const int64_t *data,
                   size_t len)
{
    if (cache == NULL || data == NULL || len > BG_MEMO_MAX_LEN) {
        return;
    }
    size_t slot = bg_memo_slot(key);
    for (size_t probe = 0; probe < BG_MEMO_SLOTS; probe++) {
        bg_memo_entry *e = &cache->slots[(slot + probe) % BG_MEMO_SLOTS];
        if (!e->valid || e->key == key) {
            e->valid = 1;
            e->key = key;
            e->len = len;
            memcpy(e->data, data, len * sizeof(int64_t));
            return;
        }
    }
    // Table full: overwrite the home slot (fixed-size cache, no growth).
    bg_memo_entry *e = &cache->slots[slot];
    e->valid = 1;
    e->key = key;
    e->len = len;
    memcpy(e->data, data, len * sizeof(int64_t));
}

int bg_contract_chain_factorized_i64(const int64_t *t1, const int64_t *t2,
                                     const int64_t *t3, int64_t *s,
                                     bg_memo_cache *cache,
                                     uint64_t *ops_out)
{
    if (t1 == NULL || t2 == NULL || t3 == NULL || s == NULL ||
        cache == NULL || ops_out == NULL) {
        return BG_ERR_NULL;
    }
    // Contracted index for T2 x T3 is l (T2 col 1 / T3 index 0);
    // encode it as 1. Tensor ids T2=2, T3=3, result length 8.
    uint64_t key = bg_memo_key(2, 3, 1, BG_BM2_DIM);
    int64_t v[BG_BM2_DIM];
    uint64_t ops_v = 0;
    if (!bg_memo_lookup(cache, key, v, BG_BM2_DIM)) {
        int rc = bg_contract_t2_t3_i64(t2, t3, v, &ops_v);
        if (rc != BG_OK) {
            return rc;
        }
        bg_memo_store(cache, key, v, BG_BM2_DIM);
    }
    uint64_t ops_s = 0;
    int rc = bg_contract_t1_v_i64(t1, v, s, &ops_s);
    if (rc != BG_OK) {
        return rc;
    }
    *ops_out = ops_v + ops_s;
    return BG_OK;
}

// ------------------------------------------------------------------
// Exact rational arithmetic
// ------------------------------------------------------------------
static int64_t bg_abs_i64(int64_t x, int *overflow)
{
    if (x == INT64_MIN) {
        *overflow = 1;
        return 0;
    }
    return x < 0 ? -x : x;
}

static int64_t bg_gcd_i64(int64_t a, int64_t b, int *overflow)
{
    int ov = 0;
    int64_t x = bg_abs_i64(a, &ov);
    int64_t y = bg_abs_i64(b, &ov);
    if (ov) {
        *overflow = 1;
        return 0;
    }
    while (y != 0) {
        int64_t t = x % y;
        x = y;
        y = t;
    }
    *overflow = 0;
    return x;
}

int bg_rat_make(int64_t num, int64_t den, bg_rat *out)
{
    if (out == NULL) {
        return BG_ERR_NULL;
    }
    if (den == 0) {
        return BG_ERR_DIV_ZERO;
    }
    if (den < 0) {
        if (num == INT64_MIN || den == INT64_MIN) {
            return BG_ERR_OVERFLOW;
        }
        num = -num;
        den = -den;
    }
    int ov = 0;
    int64_t g = bg_gcd_i64(num, den, &ov);
    if (ov || g == 0) {
        return BG_ERR_OVERFLOW;
    }
    out->num = num / g;
    out->den = den / g;
    return BG_OK;
}

int bg_rat_add(bg_rat a, bg_rat b, bg_rat *out)
{
    if (out == NULL) {
        return BG_ERR_NULL;
    }
    int64_t n1 = 0;
    int64_t n2 = 0;
    int64_t d = 0;
    int64_t n = 0;
    if (__builtin_mul_overflow(a.num, b.den, &n1) ||
        __builtin_mul_overflow(b.num, a.den, &n2) ||
        __builtin_mul_overflow(a.den, b.den, &d) ||
        __builtin_add_overflow(n1, n2, &n)) {
        return BG_ERR_OVERFLOW;
    }
    return bg_rat_make(n, d, out);
}

int bg_rat_mul(bg_rat a, bg_rat b, bg_rat *out)
{
    if (out == NULL) {
        return BG_ERR_NULL;
    }
    int64_t n = 0;
    int64_t d = 0;
    if (__builtin_mul_overflow(a.num, b.num, &n) ||
        __builtin_mul_overflow(a.den, b.den, &d)) {
        return BG_ERR_OVERFLOW;
    }
    return bg_rat_make(n, d, out);
}

int bg_rat_neg(bg_rat a, bg_rat *out)
{
    if (out == NULL) {
        return BG_ERR_NULL;
    }
    if (a.num == INT64_MIN) {
        return BG_ERR_OVERFLOW;
    }
    out->num = -a.num;
    out->den = a.den;
    return BG_OK;
}

int bg_rat_equal(bg_rat a, bg_rat b)
{
    return a.num == b.num && a.den == b.den;
}

int bg_rat_is_zero(bg_rat a) { return a.num == 0; }

// ------------------------------------------------------------------
// Cl(4,1) geometric product
// ------------------------------------------------------------------
void bg_mv_zero(bg_mv *mv)
{
    if (mv == NULL) {
        return;
    }
    for (int i = 0; i < BG_CL_BLADES; i++) {
        mv->c[i].num = 0;
        mv->c[i].den = 1;
    }
}

int bg_mv_from_blade(int mask, bg_rat coeff, bg_mv *out)
{
    if (out == NULL || mask < 0 || mask >= BG_CL_BLADES) {
        return BG_ERR_BAD_SHAPE;
    }
    bg_mv_zero(out);
    out->c[mask] = coeff;
    return BG_OK;
}

int bg_mv_from_scalar(bg_rat coeff, bg_mv *out)
{
    return bg_mv_from_blade(0, coeff, out);
}

void bg_blade_mul(int a, int b, int *out_mask, int *out_sign)
{
    // Sign from reordering: each pair (i in A, j in B) with i > j
    // contributes one swap (-1); each shared basis vector contributes
    // its metric e_i^2 (+1 for i<4, -1 for i=4).
    int sign = 1;
    for (int i = 0; i < BG_CL_DIM; i++) {
        if ((a >> i) & 1) {
            for (int j = 0; j < BG_CL_DIM; j++) {
                if (((b >> j) & 1) && i > j) {
                    sign = -sign;
                }
            }
            if ((b >> i) & 1) {
                if (i == 4) {
                    sign = -sign;
                }
            }
        }
    }
    if (out_mask != NULL) {
        *out_mask = a ^ b;
    }
    if (out_sign != NULL) {
        *out_sign = sign;
    }
}

int bg_mv_geometric_product(const bg_mv *x, const bg_mv *y, bg_mv *out,
                            uint64_t *ops_out)
{
    if (x == NULL || y == NULL || out == NULL || ops_out == NULL) {
        return BG_ERR_NULL;
    }
    bg_mv acc;
    bg_mv_zero(&acc);
    uint64_t ops = 0;
    for (int a = 0; a < BG_CL_BLADES; a++) {
        if (bg_rat_is_zero(x->c[a])) {
            continue;
        }
        for (int b = 0; b < BG_CL_BLADES; b++) {
            if (bg_rat_is_zero(y->c[b])) {
                continue;
            }
            int mask = 0;
            int sign = 1;
            bg_blade_mul(a, b, &mask, &sign);
            bg_rat prod;
            int rc = bg_rat_mul(x->c[a], y->c[b], &prod);
            if (rc != BG_OK) {
                return rc;
            }
            if (sign < 0) {
                rc = bg_rat_neg(prod, &prod);
                if (rc != BG_OK) {
                    return rc;
                }
            }
            bg_rat sum;
            rc = bg_rat_add(acc.c[mask], prod, &sum);
            if (rc != BG_OK) {
                return rc;
            }
            acc.c[mask] = sum;
            ops++;
        }
    }
    *out = acc;
    *ops_out = ops;
    return BG_OK;
}

int bg_mv_add(const bg_mv *x, const bg_mv *y, bg_mv *out)
{
    if (x == NULL || y == NULL || out == NULL) {
        return BG_ERR_NULL;
    }
    for (int i = 0; i < BG_CL_BLADES; i++) {
        int rc = bg_rat_add(x->c[i], y->c[i], &out->c[i]);
        if (rc != BG_OK) {
            return rc;
        }
    }
    return BG_OK;
}

int bg_mv_equal(const bg_mv *x, const bg_mv *y)
{
    if (x == NULL || y == NULL) {
        return 0;
    }
    for (int i = 0; i < BG_CL_BLADES; i++) {
        if (!bg_rat_equal(x->c[i], y->c[i])) {
            return 0;
        }
    }
    return 1;
}

int bg_mv_is_zero(const bg_mv *mv)
{
    if (mv == NULL) {
        return 0;
    }
    for (int i = 0; i < BG_CL_BLADES; i++) {
        if (!bg_rat_is_zero(mv->c[i])) {
            return 0;
        }
    }
    return 1;
}
