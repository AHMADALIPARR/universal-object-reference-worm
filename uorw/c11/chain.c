// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// chain.c — UORW v1 hash-chain entry hashing (C11).
// Implements uorw_entry_hash exactly as specified: build the
// 113-byte envelope, then hash it through the callback.
// The callback returns zero on success; any other return
// propagates as the function's return value.
#include "chain.h"
#include <string.h>

int uorw_entry_hash(
    sha256_fn sha256,
    const uint8_t chain_id[32],
    uint64_t sequence,
    uint8_t kind,
    const uint8_t prev[32],
    const uint8_t payload[32],
    uint8_t out[32]
) {
    uint8_t buf[UORW_ENVELOPE_SIZE];
    unsigned i;
    if (!sha256 || !chain_id || !prev ||
        !payload || !out || kind > 0x0A)
        return -1;
    memcpy(buf, "UORWv001", 8);
    memcpy(buf + 8, chain_id, 32);
    for (i = 0; i < 8; ++i)
        buf[40 + i] =
            (uint8_t)(sequence >> (56 - 8 * i));
    buf[48] = kind;
    memcpy(buf + 49, prev, 32);
    memcpy(buf + 81, payload, 32);
    return sha256(buf, sizeof(buf), out);
}
