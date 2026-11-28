<?php
// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// UORW retrieval subsystem: lookup-table tests.
// Proves the dispatch is exact and deterministic:
//   - every canonical intent resolves by ID, by hash, and by key
//   - unknown IDs / hashes / keys miss explicitly (null, never a guess)
//   - REJECT intents refuse, UNRESOLVED intents report, ADMIT serves
//   - each precondition failure has its own explicit status
//   - the same dispatch twice gives byte-identical output
//   - the manifest is self-consistent (classes, cycles, dependencies)
// Run: php retrieval/test-lookup.php   (exit 0 = all pass)

require __DIR__ . '/lookup.php';

$pass = 0;
$fail = 0;
function check(bool $ok, string $name): void {
    global $pass, $fail;
    if ($ok) { $pass++; echo "PASS $name\n"; }
    else { $fail++; echo "FAIL $name\n"; }
}

$manifest = uorw_load_manifest();
$idx = uorw_build_indexes($manifest);
$ids = ['ZM-01','ZM-02','ZM-03','ZM-04','ZM-05','ZM-06','ZM-07','ZM-08',
        'ZM-09','ZM-10','ZM-11','ZM-12','ZM-13','ZM-14','ZM-15','ZM-16'];

// 1. Manifest shape.
check(count($manifest['intents']) === 16, 'manifest has 16 intents');
check(count($manifest['equivalence_classes']) === 4, 'manifest has 4 equivalence classes');
check(count($manifest['cycles']) === 3, 'manifest has 3 cycles');
$verdicts = [];
foreach ($manifest['intents'] as $r) { $verdicts[$r['verdict']] = ($verdicts[$r['verdict']] ?? 0) + 1; }
check(($verdicts['ADMIT'] ?? 0) === 10, 'verdicts: 10 ADMIT');
check(($verdicts['REJECT'] ?? 0) === 3, 'verdicts: 3 REJECT');
check(($verdicts['UNRESOLVED'] ?? 0) === 3, 'verdicts: 3 UNRESOLVED');

// 2. Every intent resolves by ID, by hash, and by normalized key.
foreach ($ids as $id) {
    $by_id = uorw_lookup_by_intent($idx, $id);
    check($by_id !== null && $by_id['id'] === $id, "lookup_by_intent $id");
    $by_hash = uorw_lookup_by_hash($idx, $by_id['content_hash']);
    check($by_hash !== null && $by_hash['id'] === $id, "lookup_by_hash $id");
    $by_key = uorw_lookup_by_key($idx, strtolower($id));
    check($by_key !== null && $by_key['id'] === $id, "lookup_by_key $id");
    // Case-insensitive ID and hyphen-less key resolve to the same intent.
    $alt = uorw_lookup_by_intent($idx, strtolower(str_replace('-', '', $id)));
    check($alt !== null && $alt['id'] === $id, "lookup_by_intent alt-key $id");
}

// 3. Unknown IDs / hashes / keys miss explicitly — null, never a guess.
check(uorw_lookup_by_intent($idx, 'ZM-99') === null, 'miss: ZM-99 by ID');
check(uorw_lookup_by_intent($idx, 'foo') === null, 'miss: foo by ID');
check(uorw_lookup_by_intent($idx, '') === null, 'miss: empty by ID');
check(uorw_lookup_by_hash($idx, 'sha256:' . str_repeat('0', 64)) === null, 'miss: zero hash');
check(uorw_lookup_by_key($idx, 'not-an-intent') === null, 'miss: not-an-intent by key');

// 4. Dispatch with good facts.
$good = ['hash_verified' => true, 'drift_detected' => false,
         'gates' => ['G01','G02','G03','G04','G05','G06','G07'],
         'resolved' => ['ZM-03','ZM-10']];
foreach (['ZM-02','ZM-04','ZM-07','ZM-10'] as $id) {
    $d = uorw_dispatch($manifest, $idx, $id, $good);
    check($d['status'] === 'serve' && $d['handler'] !== null, "dispatch serve $id");
}
// Cyclic ADMIT intents dispatch as a unit (dependency in the same cycle).
foreach (['ZM-01','ZM-06','ZM-03','ZM-08','ZM-05','ZM-09'] as $id) {
    $d = uorw_dispatch($manifest, $idx, $id, $good);
    check($d['status'] === 'serve', "dispatch serve (cycle unit) $id");
}

// 5. REJECT intents refuse — never served, by design.
foreach (['ZM-11','ZM-12','ZM-13'] as $id) {
    $d = uorw_dispatch($manifest, $idx, $id, $good);
    check($d['status'] === 'rejected_intent' && $d['handler'] === null, "dispatch refuse $id");
}

// 6. UNRESOLVED intents report — evidence + open questions, not a verification.
foreach (['ZM-14','ZM-15','ZM-16'] as $id) {
    $d = uorw_dispatch($manifest, $idx, $id, $good);
    check($d['status'] === 'report_unresolved' && $d['handler'] === null, "dispatch report $id");
}

// 7. Each precondition failure has its own explicit status.
$d = uorw_dispatch($manifest, $idx, 'ZM-02', ['hash_verified' => false, 'drift_detected' => false, 'gates' => ['G01','G02','G03','G04','G06','G07'], 'resolved' => []]);
check($d['status'] === 'hash_mismatch', 'dispatch hash_mismatch');
$d = uorw_dispatch($manifest, $idx, 'ZM-02', ['hash_verified' => true, 'drift_detected' => true, 'gates' => ['G01','G02','G03','G04','G06','G07'], 'resolved' => []]);
check($d['status'] === 'halt_and_audit', 'dispatch halt_and_audit');
$d = uorw_dispatch($manifest, $idx, 'ZM-02', ['hash_verified' => true, 'drift_detected' => false, 'gates' => ['G01','G03'], 'resolved' => []]);
check($d['status'] === 'gate_failed', 'dispatch gate_failed');
$d = uorw_dispatch($manifest, $idx, 'ZM-14', ['hash_verified' => true, 'drift_detected' => false, 'gates' => ['G01','G03','G05'], 'resolved' => []]);
check($d['status'] === 'dependency_unresolved', 'dispatch dependency_unresolved (ZM-14 dep ZM-03)');
$d = uorw_dispatch($manifest, $idx, 'ZM-99', $good);
check($d['status'] === 'unmatched_intent', 'dispatch unmatched_intent');

// 8. Determinism: the same dispatch twice gives byte-identical output.
$a = uorw_dispatch($manifest, $idx, 'ZM-02', $good);
$b = uorw_dispatch($manifest, $idx, 'ZM-02', $good);
check(json_encode($a) === json_encode($b), 'dispatch deterministic (ZM-02 twice)');
$a = uorw_dispatch($manifest, $idx, 'ZM-11', $good);
$b = uorw_dispatch($manifest, $idx, 'ZM-11', $good);
check(json_encode($a) === json_encode($b), 'dispatch deterministic (ZM-11 twice)');

// 9. Manifest self-consistency: every class exists, every dependency and
//    every cycle member is a real intent, every hash is a 64-hex sha256.
$ok = true;
foreach ($manifest['intents'] as $id => $r) {
    if (!isset($manifest['equivalence_classes'][$r['equivalence_class']])) $ok = false;
    foreach ($r['dependencies'] as $dep) {
        if (!isset($manifest['intents'][$dep])) $ok = false;
    }
    if (!preg_match('/^sha256:[0-9a-f]{64}$/', $r['content_hash'])) $ok = false;
}
foreach ($manifest['cycles'] as $c) {
    foreach ($c['members'] as $m) {
        if (!isset($manifest['intents'][$m])) $ok = false;
    }
}
check($ok, 'manifest self-consistent (classes, deps, cycles, hashes)');

echo "\n$pass passed, $fail failed\n";
exit($fail === 0 ? 0 : 1);
