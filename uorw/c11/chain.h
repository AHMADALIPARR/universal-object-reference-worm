// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// chain.h — UORW v1 hash-chain entry hashing (C11).
// Janet owns the record lifecycle; C11 owns the byte-level
// hashing contract. The SHA-256 implementation is the repo's
// own (sha256.c/sha256.h, copied byte-identical from worm/);
// this file does NOT reimplement SHA-256. The chain function
// accepts the hash through a callback so no second
// cryptographic dependency exists.
//
// Envelope (113 bytes, big-endian where numeric):
//   bytes  0-7   "UORWv001" (domain separator)
//   bytes  8-39  chain identifier (32 bytes)
//   bytes 40-47  sequence number, big-endian u64
//   byte  48     record opcode (0x00-0x0A)
//   bytes 49-80  previous entry digest (32 bytes; zeros at genesis)
//   bytes 81-112 canonical payload digest (32 bytes)
// Entry hash: H_i = SHA256(envelope).
//
// Record opcodes:
//   0x00 GENESIS  0x01 ARTIFACT  0x02 THEOREM  0x03 LEMMA
//   0x04 EMBEDDING 0x05 SEARCH   0x06 ORACLE  0x07 GRAPH
//   0x08 WASM     0x09 CHECKPOINT 0x0A REJECTION
#ifndef UORW_CHAIN_H
#define UORW_CHAIN_H
#include <stdint.h>
#include <stddef.h>

#define UORW_DIGEST_SIZE 32u
#define UORW_ENVELOPE_SIZE 113u

/* Callback: zero indicates successful hashing. */
typedef int (*sha256_fn)(
    const uint8_t *,
    size_t,
    uint8_t *
);

/* Compute the entry hash for sequence `sequence`, opcode
 * `kind`, previous digest `prev`, payload digest `payload`
 * under chain identifier `chain_id`. Returns 0 on success
 * and writes the 32-byte digest to `out`. Returns -1 if
 * any pointer is NULL or kind > 0x0A. */
int uorw_entry_hash(
    sha256_fn sha256,
    const uint8_t chain_id[32],
    uint64_t sequence,
    uint8_t kind,
    const uint8_t prev[32],
    const uint8_t payload[32],
    uint8_t out[32]
);

#endif
