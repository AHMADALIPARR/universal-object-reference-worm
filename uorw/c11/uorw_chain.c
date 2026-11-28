// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// uorw_chain.c — Janet native module exposing the UORW v1
// hash-chain entry hashing (C11). Zero OpenSSL, zero crates,
// zero external libraries. The SHA-256 implementation lives
// in sha256.c/sha256.h (copied byte-identical from worm/);
// the envelope construction lives in chain.c/chain.h; this
// file is only the Janet binding.
//
// Registered functions:
//   (uorw-entry-hash chain-id sequence kind prev payload)
//       -> 64-char lowercase hex string of the entry digest.
//       chain-id, prev, payload are 32-byte buffers/strings;
//       sequence is a non-negative integer; kind is 0-10.
//   (uorw-chain-id) -> the 32-byte chain id as a buffer:
//       SHA-256 of "universal-object-reference-worm:uorw-v1".
//   (uorw-envelope-size) -> 113.
//
// Compile (no jpm, no Makefile):
//   cc -O2 -shared -fPIC -I<janet-build> -I<janet-src-include> \
//      -I<janet-src-conf> uorw_chain.c chain.c sha256.c \
//      -o uorw_chain.so
#include <janet.h>
#include <stdint.h>
#include <string.h>
#include "sha256.h"
#include "chain.h"

/* Adapter: the repo's sha256() returns void; the chain
 * callback contract returns zero on success. */
static int sha256_cb(const uint8_t *data, size_t n, uint8_t out[32]) {
    sha256(data, n, out);
    return 0;
}

static void digest_to_hex(const uint8_t digest[32], char hex[65]) {
    static const char hexd[] = "0123456789abcdef";
    int i;
    for (i = 0; i < 32; i++) {
        hex[2 * i] = hexd[digest[i] >> 4];
        hex[2 * i + 1] = hexd[digest[i] & 0x0f];
    }
    hex[64] = '\0';
}

static Janet uorw_entry_hash_fn(int32_t argc, Janet *argv) {
    janet_fixarity(argc, 5);
    JanetByteView chain_id = janet_getbytes(argv, 0);
    int64_t sequence = janet_getinteger(argv, 1);
    int64_t kind = janet_getinteger(argv, 2);
    JanetByteView prev = janet_getbytes(argv, 3);
    JanetByteView payload = janet_getbytes(argv, 4);
    uint8_t digest[32];
    char hex[65];
    int rc;
    if (chain_id.len != 32)
        janet_panic("uorw-entry-hash: chain-id must be 32 bytes");
    if (sequence < 0)
        janet_panic("uorw-entry-hash: sequence must be non-negative");
    if (kind < 0 || kind > 0x0A)
        janet_panic("uorw-entry-hash: kind must be 0-10");
    if (prev.len != 32)
        janet_panic("uorw-entry-hash: prev must be 32 bytes");
    if (payload.len != 32)
        janet_panic("uorw-entry-hash: payload must be 32 bytes");
    rc = uorw_entry_hash(sha256_cb,
                         chain_id.bytes,
                         (uint64_t)sequence,
                         (uint8_t)kind,
                         prev.bytes,
                         payload.bytes,
                         digest);
    if (rc != 0)
        janet_panic("uorw-entry-hash: chain hash failed");
    digest_to_hex(digest, hex);
    return janet_cstringv(hex);
}

static Janet uorw_chain_id_fn(int32_t argc, Janet *argv) {
    janet_fixarity(argc, 0);
    static const char label[] = "universal-object-reference-worm:uorw-v1";
    uint8_t digest[32];
    JanetBuffer *buf;
    sha256((const uint8_t *)label, strlen(label), digest);
    buf = janet_buffer(32);
    janet_buffer_push_bytes(buf, digest, 32);
    return janet_wrap_buffer(buf);
}

static Janet uorw_envelope_size_fn(int32_t argc, Janet *argv) {
    janet_fixarity(argc, 0);
    return janet_wrap_integer(UORW_ENVELOPE_SIZE);
}

static const JanetReg cfuns[] = {
    {"uorw-entry-hash", uorw_entry_hash_fn, NULL},
    {"uorw-chain-id", uorw_chain_id_fn, NULL},
    {"uorw-envelope-size", uorw_envelope_size_fn, NULL},
    {NULL, NULL, NULL}
};

JANET_MODULE_ENTRY(JanetTable *env) {
    janet_cfuns(env, "uorw_chain", cfuns);
}
