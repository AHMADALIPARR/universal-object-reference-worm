/* Copyright (C) 2026 AHMADALIPARR */
/* SPDX-License-Identifier: AGPL-3.0-only */

/* SHA-256 (FIPS 180-4), streaming, dependency-free.
 * Written from the specification; verified against the FIPS
 * test vectors (empty string, "abc", 56-byte and 64-byte inputs). */
#ifndef WORM_SHA256_H
#define WORM_SHA256_H
#include <stdint.h>
#include <stddef.h>
typedef struct {
    uint32_t h[8];
    uint64_t len;          /* total bytes fed */
    uint8_t buf[64];
    size_t buflen;
} sha256_ctx;
void sha256_init(sha256_ctx *c);
void sha256_update(sha256_ctx *c, const uint8_t *data, size_t n);
void sha256_final(sha256_ctx *c, uint8_t out[32]);
/* One-shot convenience. */
void sha256(const uint8_t *data, size_t n, uint8_t out[32]);
#endif
