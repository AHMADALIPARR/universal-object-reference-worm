<?php
// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// UORW retrieval subsystem: exact deterministic lookup table + dispatch.
//
// This is the deterministic core of retrieval. It is NOT pgvector RAG.
// pgvector is only a fuzzy normalizer front-end: it maps raw natural
// language onto a finite set of canonical intent IDs (ZM-01..ZM-16).
// Once an intent ID is selected, execution switches HERE — to this
// table — and never goes back to similarity search.
//
// Matching is exact only:
//   - intent ID: exact key equality (case-insensitive, hyphen optional)
//   - content hash: exact SHA-256 equality over the canonical record
//   - normalized key: exact key equality after lowercasing + stripping
//     non-alphanumerics
// Lookup is O(1) (PHP associative array). A miss is explicit: the
// function returns null and dispatch returns `unmatched_intent` —
// never a "closest" wrong intent with a plausible score.
//
// Source of truth: retrieval/intent-manifest.json (generated from
// zeta-mirror.owl). This file loads it at runtime and builds the
// indexes; it embeds no copy of the data, so the table and the
// manifest cannot drift apart.
//
// Dispatch (Horn-clause preconditions, same pattern as the PHP
// fixed-point engine: hash verified + no drift -> serve; drift ->
// halt and audit):
//   unmatched_intent    no intent with that ID / hash / key
//   hash_mismatch       facts['hash_verified'] is not true
//   halt_and_audit      facts['drift_detected'] is true
//   gate_failed         a required oracle gate is not in facts['gates']
//   dependency_unresolved
//                       a dependency is neither in facts['resolved']
//                       nor in the same dependency cycle as the intent
//   rejected_intent     verdict REJECT — the candidate is refuted;
//                       it is never served, by design
//   report_unresolved   verdict UNRESOLVED — serve the evidence and
//                       open questions, not a verification
//   serve               verdict ADMIT and every precondition holds —
//                       the handler (reproduction method) may run
//
// Equivalence classes (FCA collapse): intents sharing a verdict and
// a gate set form one dispatch class; the rule is defined once per
// class in the manifest, not once per intent. Cycles dispatch as a
// unit: a dependency inside the intent's own cycle counts as resolved.

// Manifest path: this file lives in retrieval/, next to the manifest.
define('UORW_MANIFEST_PATH', __DIR__ . '/intent-manifest.json');

function uorw_load_manifest(): array {
    $raw = file_get_contents(UORW_MANIFEST_PATH);
    if ($raw === false) {
        throw new RuntimeException('cannot read manifest: ' . UORW_MANIFEST_PATH);
    }
    $m = json_decode($raw, true);
    if (!is_array($m) || !isset($m['intents']) || !is_array($m['intents'])) {
        throw new RuntimeException('manifest is not a valid intent manifest');
    }
    return $m;
}

// Build the O(1) indexes from the manifest. Called once per process.
function uorw_build_indexes(array $manifest): array {
    $by_id = [];
    $by_hash = [];
    $by_key = [];
    foreach ($manifest['intents'] as $id => $rec) {
        $by_id[$id] = $rec;
        $hash = $rec['content_hash'] ?? '';
        if ($hash !== '') {
            $by_hash[$hash] = $id;
            $by_hash[ltrim($hash, 'sha256:')] = $id;
            $by_hash[substr($hash, 7)] = $id; // bare 64-hex
        }
        // Normalized keys: lowercase ID, and ID without the hyphen.
        $by_key[strtolower($id)] = $id;
        $by_key[strtolower(str_replace('-', '', $id))] = $id;
    }
    return ['by_id' => $by_id, 'by_hash' => $by_hash, 'by_key' => $by_key];
}

// Normalize an intent ID to canonical form: uppercase, hyphen after ZM.
// Returns null when the string is not an intent-ID shape.
function uorw_norm_intent_id(string $id): ?string {
    $t = strtoupper(trim($id));
    if (preg_match('/^ZM-?(\d{2})$/', $t, $m)) {
        return 'ZM-' . $m[1];
    }
    return null;
}

// Exact lookup by intent ID. Returns the intent record, or null on miss.
function uorw_lookup_by_intent(array $idx, string $id): ?array {
    $norm = uorw_norm_intent_id($id);
    if ($norm === null) return null;
    return $idx['by_id'][$norm] ?? null;
}

// Exact lookup by SHA-256 content hash (with or without the sha256: prefix).
// Returns the intent record, or null on miss.
function uorw_lookup_by_hash(array $idx, string $hash): ?array {
    $h = strtolower(trim($hash));
    $id = $idx['by_hash'][$h] ?? null;
    if ($id === null && str_starts_with($h, 'sha256:')) {
        $id = $idx['by_hash'][substr($h, 7)] ?? null;
    }
    if ($id === null && !str_starts_with($h, 'sha256:')) {
        $id = $idx['by_hash']['sha256:' . $h] ?? null;
    }
    return ($id !== null) ? ($idx['by_id'][$id] ?? null) : null;
}

// Exact lookup by normalized key: lowercase, non-alphanumerics stripped.
// Returns the intent record, or null on miss.
function uorw_lookup_by_key(array $idx, string $key): ?array {
    $k = strtolower(preg_replace('/[^a-z0-9]/', '', $key) ?? '');
    $id = $idx['by_key'][$k] ?? null;
    return ($id !== null) ? ($idx['by_id'][$id] ?? null) : null;
}

// Is $dep satisfied for $intent? Satisfied when $dep is in the resolved
// set, or when $dep and $intent are members of the same dependency cycle
// (a cycle dispatches as a unit — neither member can be resolved first).
function uorw_dependency_satisfied(array $manifest, string $intent_id, string $dep, array $resolved): bool {
    if (in_array($dep, $resolved, true)) return true;
    foreach ($manifest['cycles'] ?? [] as $cycle) {
        $members = $cycle['members'] ?? [];
        if (in_array($intent_id, $members, true) && in_array($dep, $members, true)) {
            return true;
        }
    }
    return false;
}

// Dispatch an intent ID under Horn-clause preconditions.
// $facts: ['hash_verified' => bool, 'drift_detected' => bool,
//          'gates' => string[] (satisfied oracle gates),
//          'resolved' => string[] (intent IDs already resolved)]
// Returns ['status' => <one of the statuses above>, 'intent' => ?array,
//          'handler' => ?string, 'detail' => ?string].
function uorw_dispatch(array $manifest, array $idx, string $id, array $facts): array {
    $intent = uorw_lookup_by_intent($idx, $id);
    if ($intent === null) {
        return ['status' => 'unmatched_intent', 'intent' => null, 'handler' => null,
                'detail' => 'no intent with ID ' . $id];
    }
    if (empty($facts['hash_verified'])) {
        return ['status' => 'hash_mismatch', 'intent' => $intent, 'handler' => null,
                'detail' => 'content hash not verified for ' . $intent['id']];
    }
    if (!empty($facts['drift_detected'])) {
        return ['status' => 'halt_and_audit', 'intent' => $intent, 'handler' => null,
                'detail' => 'drift detected; halt and audit before serving ' . $intent['id']];
    }
    $have_gates = $facts['gates'] ?? [];
    foreach ($intent['gates'] as $g) {
        if (!in_array($g, $have_gates, true)) {
            return ['status' => 'gate_failed', 'intent' => $intent, 'handler' => null,
                    'detail' => 'required gate ' . $g . ' not satisfied for ' . $intent['id']];
        }
    }
    $resolved = $facts['resolved'] ?? [];
    foreach ($intent['dependencies'] as $dep) {
        if (!uorw_dependency_satisfied($manifest, $intent['id'], $dep, $resolved)) {
            return ['status' => 'dependency_unresolved', 'intent' => $intent, 'handler' => null,
                    'detail' => 'dependency ' . $dep . ' unresolved for ' . $intent['id']];
        }
    }
    $class = $manifest['equivalence_classes'][$intent['equivalence_class']] ?? null;
    $rule = $class['dispatch'] ?? null;
    if ($rule === 'refuse') {
        return ['status' => 'rejected_intent', 'intent' => $intent, 'handler' => null,
                'detail' => 'verdict REJECT — ' . $intent['id'] . ' is refuted and is never served'];
    }
    if ($rule === 'report_unresolved') {
        return ['status' => 'report_unresolved', 'intent' => $intent, 'handler' => null,
                'detail' => 'verdict UNRESOLVED — serve evidence and open questions, not a verification'];
    }
    if ($rule === 'serve') {
        return ['status' => 'serve', 'intent' => $intent, 'handler' => $intent['handler'],
                'detail' => 'all preconditions hold for ' . $intent['id']];
    }
    return ['status' => 'unmatched_intent', 'intent' => $intent, 'handler' => null,
            'detail' => 'no dispatch rule for class ' . $intent['equivalence_class']];
}
