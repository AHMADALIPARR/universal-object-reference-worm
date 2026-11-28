/* Copyright (C) 2026 AHMADALIPARR */
/* SPDX-License-Identifier: AGPL-3.0-only */

/* worm_sha256.c — Janet native module exposing FIPS 180-4 SHA-256.
 * Zero OpenSSL, zero crates, zero external libraries. The hash
 * implementation lives in sha256.c/sha256.h; this file is only the
 * Janet binding. Registered function: (sha256 bytes) -> 64-char
 * lowercase hex string of the SHA-256 digest.
 *
 * Compile (no jpm, no Makefile):
 *   cc -O2 -shared -fPIC -I<janet-include> worm_sha256.c sha256.c -o worm_sha256.so
 * where <janet-include> is the directory holding the built janet.h. */
#include <janet.h>
#include <stdint.h>
#include "sha256.h"

static Janet worm_sha256_fn(int32_t argc, Janet *argv) {
    janet_fixarity(argc, 1);
    JanetByteView view = janet_getbytes(argv, 0);
    uint8_t digest[32];
    char hex[65];
    static const char hexd[] = "0123456789abcdef";
    int i;
    sha256(view.bytes, (size_t)view.len, digest);
    for (i = 0; i < 32; i++) {
        hex[2 * i] = hexd[digest[i] >> 4];
        hex[2 * i + 1] = hexd[digest[i] & 0x0f];
    }
    hex[64] = '\0';
    return janet_cstringv(hex);
}

static const JanetReg cfuns[] = {
    {"sha256", worm_sha256_fn, NULL},
    {NULL, NULL, NULL}
};

JANET_MODULE_ENTRY(JanetTable *env) {
    janet_cfuns(env, "worm_sha256", cfuns);
}
