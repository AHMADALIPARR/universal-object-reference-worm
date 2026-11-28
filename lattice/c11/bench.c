// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// Bott-Galois benchmark driver (C11).
// Runs BM1/BM2/BM3 on fixed deterministic data (entries in {-2..2}
// from a fixed formula, no unseeded randomness) and prints a table.
// Exit 0 only if every exact check passes; the float path is
// APPROXIMATE and is reported separately, never as exact.

#define _POSIX_C_SOURCE 199309L
#define _DEFAULT_SOURCE

#include "bott_galois.h"

#include <float.h>
#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <time.h>

// BM1 shapes from lattice/compiler_manifest.rkt (op-uor-matmul).
#define BM1_M 64
#define BM1_K 1024
#define BM1_N 4096

static double elapsed_sec(struct timespec start, struct timespec end)
{
    double s = (double)(end.tv_sec - start.tv_sec);
    double ns = (double)(end.tv_nsec - start.tv_nsec) / 1e9;
    return s + ns;
}

static long peak_rss_kb(void)
{
    struct rusage ru;
    if (getrusage(RUSAGE_SELF, &ru) != 0) {
        return -1;
    }
    return ru.ru_maxrss; // KiB on Linux
}

static double dabs(double x) { return x < 0.0 ? -x : x; }

// Deterministic entries in {-2..2}: ((a*31 + b*17 + c*7 + seed) % 5) - 2.
static int64_t det_entry(int a, int b, int c, int seed)
{
    int v = (a * 31 + b * 17 + c * 7 + seed) % 5;
    return (int64_t)(v - 2);
}

static void print_rat(bg_rat r)
{
    if (r.den == 1) {
        printf("%" PRId64, r.num);
    } else {
        printf("%" PRId64 "/%" PRId64, r.num, r.den);
    }
}

static void print_mv_nonzero(const bg_mv *mv)
{
    int first = 1;
    for (int i = 0; i < BG_CL_BLADES; i++) {
        if (!bg_rat_is_zero(mv->c[i])) {
            printf("%s", first ? "" : " + ");
            print_rat(mv->c[i]);
            printf("*e[mask=%d]", i);
            first = 0;
        }
    }
    if (first) {
        printf("0");
    }
}

int main(void)
{
    int failures = 0;
    struct timespec ts0;
    struct timespec ts1;
    double secs = 0.0;

    printf("Bott-Galois symbolic tensor kernel -- benchmarks\n");
    printf("gcc: see build log; C11 -O2 -Wall -Wextra, zero warnings\n");
    printf("Invariant mask: exact paths 0x21 (linearity + contraction-assoc);\n");
    printf("  float path 0x01 (linearity only) -- APPROXIMATE, never exact.\n");
    printf("Data: deterministic formula entries in {-2..2}, no unseeded RNG.\n\n");
    printf("%-28s %-12s %12s %10s %12s %s\n", "kernel", "order",
           "ops", "time_s", "peakRSS_KiB", "notes");
    printf("%-28s %-12s %12s %10s %12s %s\n", "----------------------------",
           "------------", "------------", "----------", "------------",
           "-----");

    // ================================================================
    // BM1: dense matmul 64x1024 @ 1024x4096, exact int64 + float f64
    // ================================================================
    size_t a_sz = (size_t)BM1_M * BM1_K * sizeof(int64_t);
    size_t b_sz = (size_t)BM1_K * BM1_N * sizeof(int64_t);
    size_t c_sz = (size_t)BM1_M * BM1_N * sizeof(int64_t);
    int64_t *a_i = (int64_t *)bg_malloc(a_sz);
    int64_t *b_i = (int64_t *)bg_malloc(b_sz);
    int64_t *c_i = (int64_t *)bg_malloc(c_sz);
    double *a_f = (double *)bg_malloc(a_sz);
    double *b_f = (double *)bg_malloc(b_sz);
    double *c_f = (double *)bg_malloc(c_sz);
    if (a_i == NULL || b_i == NULL || c_i == NULL || a_f == NULL ||
        b_f == NULL || c_f == NULL) {
        printf("BM1 allocation failed\n");
        return 1;
    }
    for (size_t i = 0; i < BM1_M; i++) {
        for (size_t k = 0; k < BM1_K; k++) {
            int64_t v = det_entry((int)i, (int)k, 0, 1);
            a_i[i * BM1_K + k] = v;
            a_f[i * BM1_K + k] = (double)v;
        }
    }
    for (size_t k = 0; k < BM1_K; k++) {
        for (size_t j = 0; j < BM1_N; j++) {
            int64_t v = det_entry((int)k, (int)j, 0, 2);
            b_i[k * BM1_N + j] = v;
            b_f[k * BM1_N + j] = (double)v;
        }
    }

    uint64_t ops_i64 = 0;
    clock_gettime(CLOCK_MONOTONIC, &ts0);
    int rc = bg_dense_matmul_i64(a_i, b_i, c_i, BM1_M, BM1_N, BM1_K,
                                 &ops_i64);
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    secs = elapsed_sec(ts0, ts1);
    if (rc != BG_OK) {
        printf("BM1 exact matmul FAILED rc=%d\n", rc);
        failures++;
    }
    uint64_t expect_ops_bm1 = (uint64_t)BM1_M * BM1_N * BM1_K;
    if (ops_i64 != expect_ops_bm1) {
        printf("BM1 ops mismatch: got %" PRIu64 " want %" PRIu64 "\n",
               ops_i64, expect_ops_bm1);
        failures++;
    }
    printf("%-28s %-12s %12" PRIu64 " %10.6f %12ld %s\n", "BM1 matmul_i64",
           "dense", ops_i64, secs, peak_rss_kb(),
           "exact, 64x1024 @ 1024x4096");

    // Spot-checks against an independent __int128 reference in driver.
    static const size_t spot_i[8] = {0, 0, 63, 63, 32, 17, 63, 1};
    static const size_t spot_j[8] = {0, 4095, 0, 4095, 2048, 999, 1234, 2};
    int spot_ok = 1;
    for (int s = 0; s < 8; s++) {
        size_t i = spot_i[s];
        size_t j = spot_j[s];
        __int128 ref = 0;
        for (size_t k = 0; k < BM1_K; k++) {
            ref += (__int128)a_i[i * BM1_K + k] * b_i[k * BM1_N + j];
        }
        if (ref != (__int128)c_i[i * BM1_N + j]) {
            printf("BM1 spot-check FAIL at (%" PRIu64 ",%" PRIu64 ")\n",
                   (uint64_t)i, (uint64_t)j);
            spot_ok = 0;
        }
    }
    if (!spot_ok) {
        failures++;
    }
    printf("BM1 spot-checks (8 entries, __int128 reference): %s\n",
           spot_ok ? "PASS" : "FAIL");

    // Overflow check: 1x1 matmul INT64_MAX * 2 must report, not wrap.
    {
        int64_t oa = INT64_MAX;
        int64_t ob = 2;
        int64_t oc = 0;
        uint64_t oops = 0;
        int orc = bg_dense_matmul_i64(&oa, &ob, &oc, 1, 1, 1, &oops);
        int ov_ok = (orc == BG_ERR_OVERFLOW);
        printf("BM1 overflow check (INT64_MAX*2): %s (rc=%d)\n",
               ov_ok ? "PASS (error returned, no wrap)" : "FAIL", orc);
        if (!ov_ok) {
            failures++;
        }
    }

    // BM1 float path (APPROXIMATE, separate function/output).
    uint64_t ops_f64 = 0;
    clock_gettime(CLOCK_MONOTONIC, &ts0);
    bg_dense_matmul_f64(a_f, b_f, c_f, BM1_M, BM1_N, BM1_K, &ops_f64);
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    double secs_f = elapsed_sec(ts0, ts1);
    double max_err = 0.0;
    double max_abs_exact = 0.0;
    for (size_t idx = 0; idx < (size_t)BM1_M * BM1_N; idx++) {
        double exact = (double)c_i[idx];
        double err = dabs(c_f[idx] - exact);
        if (err > max_err) {
            max_err = err;
        }
        if (dabs(exact) > max_abs_exact) {
            max_abs_exact = dabs(exact);
        }
    }
    // Theoretical bound: n * eps * S_max, S_max <= n * max|term|,
    // max|term| = 2*2 = 4, n = 1024, so S_max <= 4096.
    // bound = 1024 * DBL_EPSILON * 4096.
    double bound = (double)BM1_K * DBL_EPSILON * 4096.0;
    int float_ok = (max_err <= bound);
    printf("%-28s %-12s %12" PRIu64 " %10.6f %12ld %s\n",
           "BM1 matmul_f64", "dense", ops_f64, secs_f, peak_rss_kb(),
           "APPROXIMATE float (double)");
    printf("BM1 float: max_abs_error=%.3e  bound=%.3e  "
           "max|exact|=%.1f  error<=bound: %s\n",
           max_err, bound, max_abs_exact, float_ok ? "PASS" : "FAIL");
    printf("BM1 exact-vs-float agreement: max error %.3e vs bound %.3e "
           "(float is approximate; exact result unchanged)\n",
           max_err, bound);
    if (!float_ok) {
        failures++;
    }
    if (ops_f64 != expect_ops_bm1) {
        printf("BM1 float ops mismatch\n");
        failures++;
    }

    bg_free(a_i, a_sz);
    bg_free(b_i, b_sz);
    bg_free(c_i, c_sz);
    bg_free(a_f, a_sz);
    bg_free(b_f, b_sz);
    bg_free(c_f, c_sz);

    // ================================================================
    // BM2: contraction chain T1(8x8x8) x T2(8x8) x T3(8) -> S(8x8)
    // ================================================================
    int64_t t1[512];
    int64_t t2[64];
    int64_t t3[8];
    int64_t s_naive[64];
    int64_t s_opt[64];
    int64_t s_fact1[64];
    int64_t s_fact2[64];
    for (int i = 0; i < 8; i++) {
        for (int j = 0; j < 8; j++) {
            for (int k = 0; k < 8; k++) {
                t1[(i * 8 + j) * 8 + k] = det_entry(i, j, k, 3);
            }
        }
    }
    for (int k = 0; k < 8; k++) {
        for (int l = 0; l < 8; l++) {
            t2[k * 8 + l] = det_entry(k, l, 0, 4);
        }
    }
    for (int l = 0; l < 8; l++) {
        t3[l] = det_entry(l, 0, 0, 5);
    }

    uint64_t ops_naive = 0;
    clock_gettime(CLOCK_MONOTONIC, &ts0);
    rc = bg_dense_contract_chain_i64(t1, t2, t3, s_naive, BG_ORDER_NAIVE,
                                     &ops_naive);
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    secs = elapsed_sec(ts0, ts1);
    if (rc != BG_OK) {
        printf("BM2 naive chain FAILED rc=%d\n", rc);
        failures++;
    }
    printf("%-28s %-12s %12" PRIu64 " %10.6f %12ld %s\n",
           "BM2 contract_chain_i64", "naive L-to-R", ops_naive, secs,
           peak_rss_kb(), "R(8x8x8) materialized; expect 4608 ops");
    if (ops_naive != 4608) {
        printf("BM2 naive ops mismatch: got %" PRIu64 " want 4608\n",
               ops_naive);
        failures++;
    }

    uint64_t ops_opt = 0;
    clock_gettime(CLOCK_MONOTONIC, &ts0);
    rc = bg_dense_contract_chain_i64(t1, t2, t3, s_opt, BG_ORDER_OPTIMAL,
                                     &ops_opt);
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    secs = elapsed_sec(ts0, ts1);
    if (rc != BG_OK) {
        printf("BM2 optimal chain FAILED rc=%d\n", rc);
        failures++;
    }
    printf("%-28s %-12s %12" PRIu64 " %10.6f %12ld %s\n",
           "BM2 contract_chain_i64", "optimal", ops_opt, secs,
           peak_rss_kb(), "V(8) first, no R; expect 576 ops");
    if (ops_opt != 576) {
        printf("BM2 optimal ops mismatch: got %" PRIu64 " want 576\n",
               ops_opt);
        failures++;
    }
    int chain_eq = (memcmp(s_naive, s_opt, sizeof(s_naive)) == 0);
    printf("BM2 naive == optimal elementwise: %s\n",
           chain_eq ? "PASS" : "FAIL");
    if (!chain_eq) {
        failures++;
    }

    // Factorized + memo cache: run twice, second run must hit.
    bg_memo_cache cache;
    bg_memo_init(&cache);
    uint64_t ops_fact1 = 0;
    clock_gettime(CLOCK_MONOTONIC, &ts0);
    rc = bg_contract_chain_factorized_i64(t1, t2, t3, s_fact1, &cache,
                                          &ops_fact1);
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    secs = elapsed_sec(ts0, ts1);
    if (rc != BG_OK) {
        printf("BM2 factorized run1 FAILED rc=%d\n", rc);
        failures++;
    }
    printf("%-28s %-12s %12" PRIu64 " %10.6f %12ld %s\n",
           "BM2 factorized+memo", "run1 (miss)", ops_fact1, secs,
           peak_rss_kb(), "expect 576 ops, 0 hits / 1 miss");
    uint64_t hits1 = cache.hits;
    uint64_t misses1 = cache.misses;

    uint64_t ops_fact2 = 0;
    clock_gettime(CLOCK_MONOTONIC, &ts0);
    rc = bg_contract_chain_factorized_i64(t1, t2, t3, s_fact2, &cache,
                                          &ops_fact2);
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    secs = elapsed_sec(ts0, ts1);
    if (rc != BG_OK) {
        printf("BM2 factorized run2 FAILED rc=%d\n", rc);
        failures++;
    }
    printf("%-28s %-12s %12" PRIu64 " %10.6f %12ld %s\n",
           "BM2 factorized+memo", "run2 (hit)", ops_fact2, secs,
           peak_rss_kb(), "expect 512 ops (V cached), 1 hit / 1 miss");
    int fact_eq = (memcmp(s_naive, s_fact1, sizeof(s_naive)) == 0) &&
                  (memcmp(s_naive, s_fact2, sizeof(s_naive)) == 0);
    printf("BM2 factorized == dense elementwise: %s\n",
           fact_eq ? "PASS" : "FAIL");
    printf("BM2 memo: run1 hits=%" PRIu64 " misses=%" PRIu64
           "; cumulative hits=%" PRIu64 " misses=%" PRIu64 "\n",
           hits1, misses1, cache.hits, cache.misses);
    if (!fact_eq) {
        failures++;
    }
    if (!(hits1 == 0 && misses1 == 1 && cache.hits == 1 &&
          cache.misses == 1)) {
        printf("BM2 memo hit/miss mismatch\n");
        failures++;
    }
    if (!(ops_fact1 == 576 && ops_fact2 == 512)) {
        printf("BM2 factorized ops mismatch: run1=%" PRIu64
               " run2=%" PRIu64 "\n",
               ops_fact1, ops_fact2);
        failures++;
    }
    printf("BM2 S[0][0]=%" PRId64 " S[7][7]=%" PRId64
           " (dense result, first/last)\n",
           s_naive[0], s_naive[63]);

    // ================================================================
    // BM3: Clifford product in Cl(4,1), exact rational arithmetic
    // ================================================================
    // Rational sanity: 1/2 + 1/3 = 5/6, (2/3)*(3/2) = 1.
    {
        bg_rat half;
        bg_rat third;
        bg_rat sum;
        bg_rat p;
        bg_rat q;
        bg_rat prod;
        int ok = 1;
        if (bg_rat_make(1, 2, &half) != BG_OK ||
            bg_rat_make(1, 3, &third) != BG_OK ||
            bg_rat_add(half, third, &sum) != BG_OK) {
            ok = 0;
        } else {
            bg_rat want;
            if (bg_rat_make(5, 6, &want) != BG_OK ||
                !bg_rat_equal(sum, want)) {
                ok = 0;
            }
        }
        if (bg_rat_make(2, 3, &p) != BG_OK ||
            bg_rat_make(3, 2, &q) != BG_OK ||
            bg_rat_mul(p, q, &prod) != BG_OK || !bg_rat_equal(prod,
                (bg_rat){1, 1})) {
            ok = 0;
        }
        printf("Rational sanity 1/2+1/3=5/6, (2/3)*(3/2)=1: %s\n",
               ok ? "PASS" : "FAIL");
        if (!ok) {
            failures++;
        }
    }

    // e_i^2 and anticommutation, verified by computation.
    int clifford_id_ok = 1;
    for (int i = 0; i < BG_CL_DIM; i++) {
        bg_mv ei;
        bg_mv prod;
        uint64_t o = 0;
        bg_rat one;
        if (bg_rat_make(1, 1, &one) != BG_OK ||
            bg_mv_from_blade(1 << i, one, &ei) != BG_OK ||
            bg_mv_geometric_product(&ei, &ei, &prod, &o) != BG_OK) {
            clifford_id_ok = 0;
            continue;
        }
        bg_mv want;
        bg_rat metric;
        if (bg_rat_make(i == 4 ? -1 : 1, 1, &metric) != BG_OK ||
            bg_mv_from_scalar(metric, &want) != BG_OK ||
            !bg_mv_equal(&prod, &want)) {
            printf("  e%d^2 FAIL: got ", i);
            print_mv_nonzero(&prod);
            printf(", want ");
            print_mv_nonzero(&want);
            printf("\n");
            clifford_id_ok = 0;
        }
    }
    for (int i = 0; i < BG_CL_DIM; i++) {
        for (int j = i + 1; j < BG_CL_DIM; j++) {
            bg_mv ei;
            bg_mv ej;
            bg_mv pij;
            bg_mv pji;
            bg_mv sum;
            bg_mv neg;
            uint64_t o = 0;
            bg_rat one;
            if (bg_rat_make(1, 1, &one) != BG_OK ||
                bg_mv_from_blade(1 << i, one, &ei) != BG_OK ||
                bg_mv_from_blade(1 << j, one, &ej) != BG_OK ||
                bg_mv_geometric_product(&ei, &ej, &pij, &o) != BG_OK ||
                bg_mv_geometric_product(&ej, &ei, &pji, &o) != BG_OK ||
                bg_mv_add(&pij, &pji, &sum) != BG_OK ||
                !bg_mv_is_zero(&sum)) {
                printf("  anticomm e%d e%d FAIL\n", i, j);
                clifford_id_ok = 0;
            }
            // Also e_i e_j == -(e_j e_i): negate pji and compare.
            int neg_ok = 1;
            for (int b = 0; b < BG_CL_BLADES; b++) {
                bg_rat n;
                if (bg_rat_neg(pji.c[b], &n) != BG_OK) {
                    neg_ok = 0;
                    break;
                }
                neg.c[b] = n;
            }
            if (!neg_ok || !bg_mv_equal(&pij, &neg)) {
                printf("  anticomm sign e%d e%d FAIL\n", i, j);
                clifford_id_ok = 0;
            }
        }
    }
    printf("Clifford identities e_i^2 (metric +1 i<4, -1 i=4) and "
           "e_i e_j = -e_j e_i, computed exactly: %s\n",
           clifford_id_ok ? "PASS" : "FAIL");
    if (!clifford_id_ok) {
        failures++;
    }

    // BM3: product of two grade-2 blades, exact rational coefficients.
    // Pair 1: X = (3/2) e0e1, Y = (2/3) e1e4  ->  1 * e0e4.
    // Pair 2: X = e0e4, Y = e1e4 (mask 0x12 is canonically e1∧e4)
    //   ->  +1 * e0e1: one swap (-1) times e4^2 (-1) = +1.
    uint64_t ops_bm3 = 0;
    clock_gettime(CLOCK_MONOTONIC, &ts0);
    bg_mv x1;
    bg_mv y1;
    bg_mv r1;
    bg_mv want1;
    bg_rat c32;
    bg_rat c23;
    bg_rat one;
    int bm3_ok = 1;
    if (bg_rat_make(3, 2, &c32) != BG_OK ||
        bg_rat_make(2, 3, &c23) != BG_OK ||
        bg_rat_make(1, 1, &one) != BG_OK ||
        bg_mv_from_blade(0x03, c32, &x1) != BG_OK || // e0 e1
        bg_mv_from_blade(0x12, c23, &y1) != BG_OK || // e1 e4
        bg_mv_geometric_product(&x1, &y1, &r1, &ops_bm3) != BG_OK ||
        bg_mv_from_blade(0x11, one, &want1) != BG_OK || // e0 e4
        !bg_mv_equal(&r1, &want1)) {
        bm3_ok = 0;
    }
    bg_mv x2;
    bg_mv y2;
    bg_mv r2;
    bg_mv want2;
    bg_rat mone;
    uint64_t ops_bm3b = 0;
    if (bg_rat_make(-1, 1, &mone) != BG_OK ||
        bg_mv_from_blade(0x11, one, &x2) != BG_OK || // e0 e4
        bg_mv_from_blade(0x12, one, &y2) != BG_OK || // e1 e4
        bg_mv_geometric_product(&x2, &y2, &r2, &ops_bm3b) != BG_OK ||
        bg_mv_from_blade(0x03, one, &want2) != BG_OK || // +e0 e1
        !bg_mv_equal(&r2, &want2)) {
        bm3_ok = 0;
    }
    (void)mone; // -1 coefficient kept for the metric-sign record above.
    clock_gettime(CLOCK_MONOTONIC, &ts1);
    secs = elapsed_sec(ts0, ts1);
    printf("%-28s %-12s %12" PRIu64 " %10.6f %12ld %s\n",
           "BM3 clifford_product", "grade-2 x 2", ops_bm3 + ops_bm3b,
           secs, peak_rss_kb(), "exact rational, Cl(4,1)");
    printf("BM3 pair1 (3/2)e0e1 * (2/3)e1e4 = ");
    print_mv_nonzero(&r1);
    printf(" (want 1*e0e4)\n");
    printf("BM3 pair2 e0e4 * e1e4 = ");
    print_mv_nonzero(&r2);
    printf(" (want +1*e0e1: swap -1 x e4^2 -1)\n");
    printf("BM3 grade-2 blade products exact: %s\n",
           bm3_ok ? "PASS" : "FAIL");
    if (!bm3_ok) {
        failures++;
    }

    printf("\nPeak heap (counting allocator): %" PRIu64
           " bytes (%.2f MiB); current: %" PRIu64 " bytes\n",
           (uint64_t)bg_heap_peak_bytes(),
           (double)bg_heap_peak_bytes() / (1024.0 * 1024.0),
           (uint64_t)bg_heap_current_bytes());
    printf("Peak RSS (getrusage): %ld KiB\n", peak_rss_kb());
    if (bg_heap_current_bytes() != 0) {
        printf("Heap leak check: current != 0 -- FAIL\n");
        failures++;
    }

    if (failures == 0) {
        printf("\nALL EXACT CHECKS PASS\n");
        return 0;
    }
    printf("\nFAILURES: %d exact check(s) failed\n", failures);
    return 1;
}
