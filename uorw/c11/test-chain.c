// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// test-chain.c — C tests for the UORW v1 hash-chain bridge.
// No Janet, no dependencies beyond the repo's own SHA-256.
// Compile: cc -O2 test-chain.c chain.c sha256.c -o test-chain
// Run: ./test-chain
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include "sha256.h"
#include "chain.h"

static int passed = 0;
static int failed = 0;

static void check(const char *name, int ok) {
    if (ok) {
        passed++;
        printf("PASS %s\n", name);
    } else {
        failed++;
        printf("FAIL %s\n", name);
    }
}

static void to_hex(const uint8_t d[32], char out[65]) {
    static const char hexd[] = "0123456789abcdef";
    int i;
    for (i = 0; i < 32; i++) {
        out[2 * i] = hexd[d[i] >> 4];
        out[2 * i + 1] = hexd[d[i] & 0x0f];
    }
    out[64] = '\0';
}

/* Adapter: the repo's sha256() returns void; the chain
 * callback contract returns zero on success. */
static int sha256_cb(const uint8_t *data, size_t n, uint8_t out[32]) {
    sha256(data, n, out);
    return 0;
}

int main(void) {
    uint8_t digest[32];
    char hex[65];

    /* --- FIPS 180-4 vectors --- */
    sha256((const uint8_t *)"", 0, digest);
    to_hex(digest, hex);
    check("sha256 empty",
          strcmp(hex, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855") == 0);
    sha256((const uint8_t *)"abc", 3, digest);
    to_hex(digest, hex);
    check("sha256 abc",
          strcmp(hex, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad") == 0);
    {
        /* 1,000,000 x "a", fed in 4096-byte chunks. */
        static uint8_t chunk[4096];
        sha256_ctx ctx;
        size_t i;
        memset(chunk, 'a', sizeof(chunk));
        sha256_init(&ctx);
        for (i = 0; i < 1000000; i += sizeof(chunk)) {
            size_t n = 1000000 - i;
            if (n > sizeof(chunk)) n = sizeof(chunk);
            sha256_update(&ctx, chunk, n);
        }
        sha256_final(&ctx, digest);
        to_hex(digest, hex);
        check("sha256 1M a",
              strcmp(hex, "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0") == 0);
    }

    /* --- rejection cases --- */
    {
        uint8_t chain_id[32] = {0};
        uint8_t prev[32] = {0};
        uint8_t payload[32] = {0};
        uint8_t out[32];
        int rc;
        rc = uorw_entry_hash(sha256_cb, chain_id, 0, 0x0B, prev, payload, out);
        check("entry_hash rejects kind 0x0B", rc == -1);
        rc = uorw_entry_hash(NULL, chain_id, 0, 0x00, prev, payload, out);
        check("entry_hash rejects NULL callback", rc == -1);
        rc = uorw_entry_hash(sha256_cb, NULL, 0, 0x00, prev, payload, out);
        check("entry_hash rejects NULL chain_id", rc == -1);
        rc = uorw_entry_hash(sha256_cb, chain_id, 0, 0x00, NULL, payload, out);
        check("entry_hash rejects NULL prev", rc == -1);
        rc = uorw_entry_hash(sha256_cb, chain_id, 0, 0x00, prev, NULL, out);
        check("entry_hash rejects NULL payload", rc == -1);
        rc = uorw_entry_hash(sha256_cb, chain_id, 0, 0x00, prev, payload, NULL);
        check("entry_hash rejects NULL out", rc == -1);
        rc = uorw_entry_hash(sha256_cb, chain_id, 0, 0x0A, prev, payload, out);
        check("entry_hash accepts kind 0x0A", rc == 0);
    }

    /* --- determinism --- */
    {
        uint8_t chain_id[32];
        uint8_t prev[32];
        uint8_t payload[32];
        uint8_t out1[32], out2[32];
        int i;
        for (i = 0; i < 32; i++) {
            chain_id[i] = (uint8_t)i;
            prev[i] = (uint8_t)(0xA0 + i);
            payload[i] = (uint8_t)(0x50 + i);
        }
        check("entry_hash deterministic run 1",
              uorw_entry_hash(sha256_cb, chain_id, 7, 0x05, prev, payload, out1) == 0);
        check("entry_hash deterministic run 2",
              uorw_entry_hash(sha256_cb, chain_id, 7, 0x05, prev, payload, out2) == 0);
        check("entry_hash same inputs same output",
              memcmp(out1, out2, 32) == 0);
        /* A different sequence must change the digest. */
        check("entry_hash sequence changes output",
              uorw_entry_hash(sha256_cb, chain_id, 8, 0x05, prev, payload, out2) == 0 &&
              memcmp(out1, out2, 32) != 0);
    }

    /* --- envelope layout, hand-built --- */
    {
        uint8_t envelope[UORW_ENVELOPE_SIZE];
        uint8_t chain_id[32] = {0};
        uint8_t prev[32] = {0};
        uint8_t payload[32] = {0};
        uint8_t want[32], got[32];
        int i, ok = 1;
        memset(envelope, 0, sizeof(envelope));
        memcpy(envelope, "UORWv001", 8);
        memcpy(envelope + 8, chain_id, 32);
        /* sequence 0: bytes 40-47 already zero. */
        envelope[48] = 0x00;
        memcpy(envelope + 49, prev, 32);
        memcpy(envelope + 81, payload, 32);
        if (memcmp(envelope, "UORWv001", 8) != 0) ok = 0;
        if (envelope[48] != 0x00) ok = 0;
        for (i = 49; i < 113; i++)
            if (envelope[i] != 0) ok = 0;
        check("envelope layout: separator, kind, zero fields", ok);
        sha256(envelope, sizeof(envelope), want);
        check("entry_hash equals sha256 of hand-built envelope",
              uorw_entry_hash(sha256_cb, chain_id, 0, 0x00, prev, payload, got) == 0 &&
              memcmp(want, got, 32) == 0);
    }

    /* --- big-endian sequence encoding --- */
    {
        uint8_t chain_id[32] = {0};
        uint8_t prev[32] = {0};
        uint8_t payload[32] = {0};
        uint8_t envelope[UORW_ENVELOPE_SIZE];
        uint8_t want[32], got[32];
        memset(envelope, 0, sizeof(envelope));
        memcpy(envelope, "UORWv001", 8);
        /* sequence 0x0102030405060708 -> bytes 40-47. */
        envelope[40] = 0x01; envelope[41] = 0x02; envelope[42] = 0x03; envelope[43] = 0x04;
        envelope[44] = 0x05; envelope[45] = 0x06; envelope[46] = 0x07; envelope[47] = 0x08;
        envelope[48] = 0x02;
        sha256(envelope, sizeof(envelope), want);
        check("entry_hash big-endian sequence",
              uorw_entry_hash(sha256_cb, chain_id, 0x0102030405060708ULL, 0x02, prev, payload, got) == 0 &&
              memcmp(want, got, 32) == 0);
    }

    printf("CHAIN TESTS %d/%d PASS\n", passed, passed + failed);
    return failed == 0 ? 0 : 1;
}
