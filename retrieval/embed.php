<?php
// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// UORW retrieval subsystem: deterministic sparse embedding.
// Implements the SAME rule as proofs/grh-graph/uorw-embeddings.pl:
//
//   hash h <- (131*h + code) mod 65521, seeded; a second seed gives the sign.
//   ue_hash(C,17,H), ue_hash(C,37,G), I is Offset+(H mod 256),
//   (G mod 2 =:= 0 -> V=Weight ; V is -Weight).
//
// Input string is "namespace:token" (codes = Unicode code points).
// Lexical features: offset 0, namespace "u", weight 1 per token.
// Structural features: offset 256, namespace "t", weight 1 per tag.
// Retrieval-canonical divergences from the Prolog ue_lex (documented):
//   - Prolog unigrams carry weight 2 and Prolog adds bigrams
//     (b:tok1/tok2, weight 1); retrieval uses weight 1 and no bigrams.
//     Coordinate and sign sets agree for unigrams; the weight scale
//     cancels under L2 normalization. PHP is the retrieval canonical.
//   - Prolog structural features come from graph neighbors (out_degree
//     bucket + neighbor tokens, namespace "out"); retrieval structural
//     features come from the row's semantic tags (namespace "t").
// Tokens are whitespace-split words, lowercased, with non-alphanumeric
// edge characters trimmed. All operations are deterministic.

// Hash the code points of $s starting from $seed.
// Returns h after folding every code point: h <- (131*h + code) mod 65521.
function ue_hash(string $s, int $seed): int {
    $h = $seed;
    foreach (ue_codepoints($s) as $c) {
        $h = (131 * $h + $c) % 65521;
    }
    return $h;
}

// Unicode code points of a UTF-8 string (pure PHP, no extension).
// Returns an array of ints. Invalid bytes are skipped.
function ue_codepoints(string $s): array {
    $out = [];
    $len = strlen($s);
    $i = 0;
    while ($i < $len) {
        $b = ord($s[$i]);
        if ($b < 0x80) {
            $out[] = $b;
            $i += 1;
        } elseif (($b & 0xE0) === 0xC0 && $i + 1 < $len) {
            $out[] = (($b & 0x1F) << 6) | (ord($s[$i + 1]) & 0x3F);
            $i += 2;
        } elseif (($b & 0xF0) === 0xE0 && $i + 2 < $len) {
            $out[] = (($b & 0x0F) << 12) | ((ord($s[$i + 1]) & 0x3F) << 6) | (ord($s[$i + 2]) & 0x3F);
            $i += 3;
        } elseif (($b & 0xF8) === 0xF0 && $i + 3 < $len) {
            $out[] = (($b & 0x07) << 18) | ((ord($s[$i + 1]) & 0x3F) << 12) | ((ord($s[$i + 2]) & 0x3F) << 6) | (ord($s[$i + 3]) & 0x3F);
            $i += 4;
        } else {
            $i += 1; // skip invalid byte
        }
    }
    return $out;
}

// One feature: [coordinate, signed weight] for a namespaced token.
// Coordinate = offset + (hash17("ns:token") mod 256).
// Sign = +1 when hash37("ns:token") is even, -1 when odd.
function ue_feature(int $offset, string $ns, string $token, int $weight): array {
    $a = $ns . ':' . $token;
    $h = ue_hash($a, 17);
    $g = ue_hash($a, 37);
    $coord = $offset + ($h % 256);
    $v = ($g % 2 === 0) ? $weight : -$weight;
    return [$coord, $v];
}

// Tokenize content: lowercase (ASCII), split on whitespace, trim
// non-alphanumeric edge characters, drop empties.
function ue_tokenize(string $content): array {
    $content = strtolower($content);
    $raw = preg_split('/\s+/', $content, -1, PREG_SPLIT_NO_EMPTY);
    $out = [];
    foreach ($raw as $t) {
        $t = preg_replace('/^[^a-z0-9]+|[^a-z0-9]+$/', '', $t);
        if ($t !== '' && $t !== null) {
            $out[] = $t;
        }
    }
    return $out;
}

// Normalize a tag the same way (lowercase, trim edges).
function ue_norm_tag(string $tag): string {
    $t = strtolower(trim($tag));
    $t = preg_replace('/^[^a-z0-9]+|[^a-z0-9]+$/', '', $t);
    return ($t === null) ? '' : $t;
}

// Sparse embedding: [coordinate => accumulated signed weight].
// Unnormalized. Lexical (u:token, offset 0, weight 1) from content
// tokens; structural (t:tag, offset 256, weight 1) from tags.
function ue_embed_sparse(string $content, array $tags = []): array {
    $sparse = [];
    foreach (ue_tokenize($content) as $tok) {
        [$coord, $v] = ue_feature(0, 'u', $tok, 1);
        $sparse[$coord] = ($sparse[$coord] ?? 0) + $v;
    }
    foreach ($tags as $tag) {
        $t = ue_norm_tag((string)$tag);
        if ($t === '') continue;
        [$coord, $v] = ue_feature(256, 't', $t, 1);
        $sparse[$coord] = ($sparse[$coord] ?? 0) + $v;
    }
    // Drop zero sums (a coordinate whose signed weights cancel).
    foreach ($sparse as $c => $v) {
        if ($v === 0) unset($sparse[$c]);
    }
    ksort($sparse);
    return $sparse;
}

// Dense 512-dim embedding, L2-normalized to unit length.
// Returns an array of 512 floats.
function ue_embed_dense(string $content, array $tags = []): array {
    $sparse = ue_embed_sparse($content, $tags);
    $norm2 = 0.0;
    foreach ($sparse as $v) {
        $norm2 += $v * $v;
    }
    $norm = sqrt($norm2);
    $dense = array_fill(0, 512, 0.0);
    if ($norm > 0.0) {
        foreach ($sparse as $c => $v) {
            $dense[$c] = $v / $norm;
        }
    }
    return $dense;
}

// pgvector literal: "[v0,v1,...,v511]" with full float precision.
function ue_embed_pgvector(string $content, array $tags = []): string {
    $dense = ue_embed_dense($content, $tags);
    $parts = [];
    foreach ($dense as $v) {
        $parts[] = sprintf('%.17g', $v);
    }
    return '[' . implode(',', $parts) . ']';
}
