<?php
// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
//
// UORW retrieval subsystem: PHP shell feedback loop (CLI).
//
// Extends Ahmad's deterministic Horn-clause fixed-point script
// (pasted 2026-11-28) into a retrieval CLI over PostgreSQL + pgvector.
// The Horn engine (3 rules, fixed-point loop, lexicon) is intact;
// the CLI adds a query/add shell around it and a feedback UPDATE.
//
// Commands:
//   php retrieval/retrieve.php add --content "..." --note "..." --tags "a,b"
//   php retrieval/retrieve.php query --q "..." [--tags "a,b"] [--limit N]
//
// Connection: PDO pgsql over the local Unix socket with peer auth.
// No password anywhere. Env overrides: PGHOST, PGPORT, PGDATABASE, PGUSER.

require __DIR__ . '/embed.php';
require __DIR__ . '/lookup.php';

// ---- Horn engine (Ahmad's script, intact) ----

function horn_fixed_point(array $facts, array $rules): array {
    do {
        $added = false;
        foreach ($rules as [$body, $head]) {
            if (isset($facts[$head]) && $facts[$head] === true) continue;
            $satisfied = true;
            foreach ($body as $atom) {
                if ($atom[0] === '!') {
                    $key = substr($atom, 1);
                    if (!empty($facts[$key])) { $satisfied = false; break; }
                } else {
                    if (empty($facts[$atom])) { $satisfied = false; break; }
                }
            }
            if ($satisfied) {
                $facts[$head] = true;
                $added = true;
            }
        }
    } while ($added);
    return $facts;
}

$HORN_RULES = [
    [['has_pgvector_hit', 'hash_verified'], 'state_valid'],
    [['state_valid', '!drift_detected'],    'emit_cached_response'],
    [['drift_detected'],                    'halt_and_audit'],
];

$HORN_LEXICON = [
    'emit_cached_response' => 'State verified against Merkle digest; serving cached vector projection.',
    'halt_and_audit'       => 'Invariant violation detected; locking append-only log for inspection.',
];

// Maximum cosine distance for a row to count as a pgvector hit.
// Sparse 512-dim embeddings: identical content scores ~0.24 (the
// stored vector carries tag features the query lacks); related content
// scores ~0.5-0.7; unrelated content scores ~0.85-1.0 (near-orthogonal).
// 0.8 separates related from unrelated on the seeded corpus. Tunable.
define('HIT_MAX_DISTANCE', 0.8);

function db_connect(): PDO {
    $host = getenv('PGHOST');
    $port = getenv('PGPORT') ?: '5432';
    $db   = getenv('PGDATABASE') ?: 'uorw_retrieval';
    // Peer auth matches the OS user, so default to the process user
    // (posix), not $USER (often unset in non-interactive shells).
    $user = getenv('PGUSER') ?: null;
    if ($user === null || $user === '') {
        if (function_exists('posix_getpwuid') && function_exists('posix_getuid')) {
            $pw = posix_getpwuid(posix_getuid());
            $user = ($pw && isset($pw['name'])) ? $pw['name'] : 'postgres';
        } else {
            $user = getenv('USER') ?: 'postgres';
        }
    }
    // Empty host = default Unix socket (peer auth). A socket-dir path
    // in PGHOST also works (e.g. /var/run/postgresql).
    $dsn = 'pgsql:dbname=' . $db . ';port=' . $port;
    if ($host !== false && $host !== '') {
        $dsn .= ';host=' . $host;
    }
    $pdo = new PDO($dsn, $user, null, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    return $pdo;
}

// PostgreSQL text[] literal from a PHP string array.
function pg_text_array(array $tags): string {
    $parts = [];
    foreach ($tags as $t) {
        $parts[] = '"' . str_replace(['\\', '"'], ['\\\\', '\\"'], (string)$t) . '"';
    }
    return '{' . implode(',', $parts) . '}';
}

// Parse a comma-separated tag list into a clean array.
function parse_tags(string $s): array {
    $out = [];
    foreach (explode(',', $s) as $t) {
        $t = ue_norm_tag($t);
        if ($t !== '') $out[] = $t;
    }
    return array_values(array_unique($out));
}

// ---- CLI parsing ----

function cli_opts(array $argv): array {
    $opts = [];
    $n = count($argv);
    for ($i = 0; $i < $n; $i++) {
        $a = $argv[$i];
        if (str_starts_with($a, '--')) {
            $key = substr($a, 2);
            if ($i + 1 < $n && !str_starts_with($argv[$i + 1], '--')) {
                $opts[$key] = $argv[$i + 1];
                $i++;
            } else {
                $opts[$key] = true;
            }
        }
    }
    return $opts;
}

// Cosine distance between two dense vectors (1 - cosine similarity).
function cosine_distance(array $a, array $b): float {
    $dot = 0.0; $na = 0.0; $nb = 0.0;
    $n = count($a);
    for ($i = 0; $i < $n; $i++) {
        $dot += $a[$i] * $b[$i];
        $na += $a[$i] * $a[$i];
        $nb += $b[$i] * $b[$i];
    }
    if ($na <= 0.0 || $nb <= 0.0) return 1.0;
    $sim = $dot / (sqrt($na) * sqrt($nb));
    if ($sim > 1.0) $sim = 1.0;
    if ($sim < -1.0) $sim = -1.0;
    return 1.0 - $sim;
}

// Parse a pgvector literal "[v0,v1,...]" into a float array.
function parse_vector_literal(string $s): array {
    $s = trim($s, "[] \t\n\r\0\x0B");
    if ($s === '') return [];
    $parts = explode(',', $s);
    $out = [];
    foreach ($parts as $p) {
        $out[] = (float)$p;
    }
    return $out;
}

// ---- Deterministic dispatch (lookup table wiring) ----
//
// pgvector only selects the row. The lookup table decides what
// happens to it. These helpers bridge the two: a row's semantic tags
// carry the canonical intent key (e.g. tag "zm02" -> intent ZM-02);
// the lookup table resolves that key exactly, and uorw_dispatch
// applies the Horn preconditions. A tag is an intent key only when
// the lookup table recognizes it — anything else is an ordinary
// semantic tag, and a row with no intent key serves as before.

// First tag that resolves to a canonical intent ID, or null.
function uorw_intent_key_from_tags(array $tags, array $idx): ?string {
    foreach ($tags as $t) {
        $rec = uorw_lookup_by_key($idx, (string)$t);
        if ($rec !== null) return $rec['id'];
    }
    return null;
}

// Intent IDs with at least one seeded row in noted_strings (by tag).
// A dependency counts as resolved only when the retrieval store
// actually holds content for it — not by assertion from the manifest.
function uorw_resolved_intents(PDO $pdo, array $idx): array {
    $rows = $pdo->query('SELECT DISTINCT unnest(tags) AS tag FROM noted_strings')
                ->fetchAll(PDO::FETCH_COLUMN);
    $out = [];
    foreach ($rows as $tag) {
        $rec = uorw_lookup_by_key($idx, (string)$tag);
        if ($rec !== null) $out[] = $rec['id'];
    }
    return array_values(array_unique($out));
}

// ---- Commands ----

function cmd_add(PDO $pdo, array $opts): int {
    $content = $opts['content'] ?? null;
    if ($content === null || $content === '') {
        fwrite(STDERR, "add: --content is required\n");
        return 2;
    }
    $note = $opts['note'] ?? null;
    $tags = isset($opts['tags']) ? parse_tags((string)$opts['tags']) : [];
    $hash = hash('sha256', $content);
    $emb = ue_embed_pgvector($content, $tags);
    $stmt = $pdo->prepare(
        'INSERT INTO noted_strings (content, note, tags, embedding, content_hash) ' .
        'VALUES (:content, :note, :tags::text[], :emb::vector, :hash) RETURNING id'
    );
    $stmt->execute([
        ':content' => $content,
        ':note'    => $note,
        ':tags'    => pg_text_array($tags),
        ':emb'     => $emb,
        ':hash'    => $hash,
    ]);
    $id = $stmt->fetchColumn();
    echo 'added id=' . $id . ' hash=' . $hash . "\n";
    return 0;
}

function cmd_query(PDO $pdo, array $opts): int {
    global $HORN_RULES, $HORN_LEXICON;
    $q = $opts['q'] ?? null;
    if ($q === null || $q === '') {
        fwrite(STDERR, "query: --q is required\n");
        return 2;
    }
    $limit = isset($opts['limit']) ? max(1, (int)$opts['limit']) : 5;
    $filterTags = isset($opts['tags']) ? parse_tags((string)$opts['tags']) : [];
    $qemb = ue_embed_pgvector($q, []);

    // 1. Nearest neighbors by cosine distance, optional tag overlap.
    $sql = 'SELECT id, content, note, tags, embedding, content_hash, ' .
           'embedding <=> :emb::vector AS distance FROM noted_strings';
    $params = [':emb' => $qemb, ':limit' => $limit];
    if (!empty($filterTags)) {
        $sql .= ' WHERE tags && :tags::text[]';
        $params[':tags'] = pg_text_array($filterTags);
    }
    $sql .= ' ORDER BY distance ASC LIMIT :limit';
    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    $all = $stmt->fetchAll(PDO::FETCH_ASSOC);
    // A row counts as a hit only when it is close enough: an unrelated
    // query still has a nearest neighbor, but it is not a match.
    $hits = array_values(array_filter($all, fn($h) => (float)$h['distance'] <= HIT_MAX_DISTANCE));

    // 2. Facts from the top hit (verification by recomputation).
    $facts = ['has_pgvector_hit' => false, 'hash_verified' => false, 'drift_detected' => false];
    $failReason = '';
    $top = null;
    if (!empty($hits)) {
        $facts['has_pgvector_hit'] = true;
        $top = $hits[0];
        $reHash = hash('sha256', $top['content']);
        $hashOk = hash_equals((string)$top['content_hash'], $reHash);
        $facts['hash_verified'] = $hashOk;
        if (!$hashOk) {
            $facts['drift_detected'] = true;
            $failReason = 'content_hash mismatch (stored ' . $top['content_hash'] . ' != recomputed ' . $reHash . ')';
        } else {
            // Recompute the embedding from stored content + stored tags.
            $storedTags = [];
            if ($top['tags'] !== null) {
                $storedTags = parse_pg_array((string)$top['tags']);
            }
            $reEmb = ue_embed_dense((string)$top['content'], $storedTags);
            $storedEmb = parse_vector_literal((string)$top['embedding']);
            $dist = cosine_distance($reEmb, $storedEmb);
            // pgvector stores float32; float32 rounding is ~1e-7 relative.
            // 1e-4 is far above rounding noise and far below any real drift.
            if ($dist > 1e-4) {
                $facts['drift_detected'] = true;
                $failReason = 'embedding drift (cosine distance recomputed vs stored = ' . sprintf('%.6g', $dist) . ')';
            }
        }
    }

    // 3. Horn fixed point (same rules as Ahmad's script).
    $facts = horn_fixed_point($facts, $HORN_RULES);

    // 4. Surface realization.
    if (!empty($facts['halt_and_audit'])) {
        echo $HORN_LEXICON['halt_and_audit'] . "\n";
        if ($top !== null) {
            echo 'offending id=' . $top['id'] . ' reason: ' . $failReason . "\n";
        }
        return 1;
    }
    if (!empty($facts['emit_cached_response'])) {
        // 4a. Deterministic dispatch: if the top hit carries a canonical
        // intent key in its tags, the lookup table — not the similarity
        // score — decides what happens. The Horn engine already verified
        // the state (hash + no drift); dispatch adds the intent's own
        // preconditions. Gates are asserted from the manifest record
        // (the authority on which gates the candidate passed); the
        // dispatch requires them explicitly, never silently. Resolved
        // dependencies are read from the store, not asserted.
        // A REJECT intent is refused outright: nothing is served and no
        // feedback UPDATE runs. An UNRESOLVED intent is reported
        // (evidence + open questions), then served as a record.
        // A row with no intent key serves exactly as before.
        $dispatch = null;
        if ($top !== null) {
            $manifest = uorw_load_manifest();
            $lidx = uorw_build_indexes($manifest);
            $topTags = ($top['tags'] === null) ? [] : parse_pg_array((string)$top['tags']);
            $intentKey = uorw_intent_key_from_tags($topTags, $lidx);
            if ($intentKey !== null) {
                $intent = uorw_lookup_by_intent($lidx, $intentKey);
                $dispatch = uorw_dispatch($manifest, $lidx, $intentKey, [
                    'hash_verified' => !empty($facts['hash_verified']),
                    'drift_detected' => !empty($facts['drift_detected']),
                    'gates' => $intent['gates'] ?? [],
                    'resolved' => uorw_resolved_intents($pdo, $lidx),
                ]);
                if ($dispatch['status'] === 'rejected_intent') {
                    echo 'intent ' . $dispatch['intent']['id'] . ' refused: ' . $dispatch['detail'] . "\n";
                    return 1;
                }
                if (!in_array($dispatch['status'], ['serve', 'report_unresolved'], true)) {
                    echo 'dispatch ' . $dispatch['status'] . ': ' . $dispatch['detail'] . "\n";
                    return 1;
                }
                if ($dispatch['status'] === 'report_unresolved') {
                    echo 'intent ' . $dispatch['intent']['id'] . ' UNRESOLVED: ' . $dispatch['detail'] . "\n";
                    echo '  evidence: ' . ($dispatch['intent']['evidence'] ?? '') . "\n";
                } else {
                    echo 'intent ' . $dispatch['intent']['id'] . ' dispatched: ' . $dispatch['detail'] . "\n";
                    echo '  handler: ' . ($dispatch['handler'] ?? '') . "\n";
                }
            }
        }
        foreach ($hits as $h) {
            $tags = ($h['tags'] === null) ? '' : implode(',', parse_pg_array((string)$h['tags']));
            echo 'hit id=' . $h['id'] . ' distance=' . sprintf('%.6f', (float)$h['distance']) .
                 ' tags=[' . $tags . '] content=' . $h['content'] . "\n";
            if ($h['note'] !== null && $h['note'] !== '') {
                echo '  note: ' . $h['note'] . "\n";
            }
        }
        echo $HORN_LEXICON['emit_cached_response'] . "\n";
        // 5. Feedback: single UPDATE on the top hit (bump updated_at;
        // record the query tags when a --tags filter was given).
        if ($top !== null) {
            if (!empty($filterTags)) {
                $up = $pdo->prepare('UPDATE noted_strings SET updated_at = now(), last_query_tags = :tags::text[] WHERE id = :id');
                $up->execute([':tags' => pg_text_array($filterTags), ':id' => $top['id']]);
            } else {
                $up = $pdo->prepare('UPDATE noted_strings SET updated_at = now() WHERE id = :id');
                $up->execute([':id' => $top['id']]);
            }
            echo 'feedback: updated id=' . $top['id'] . ' (updated_at bumped'
                . (!empty($filterTags) ? ', last_query_tags recorded' : '') . ")\n";
        }
        return 0;
    }
    // No rule fired: no pgvector hit.
    echo "no pgvector hit; nothing to serve.\n";
    return 0;
}

// Parse a Postgres text[] literal "{a,b,\"c,d\"}" into a PHP array.
function parse_pg_array(string $s): array {
    $s = trim($s);
    if ($s === '' || $s === '{}') return [];
    if ($s[0] === '{') $s = substr($s, 1, -1);
    $out = [];
    $cur = '';
    $inQuote = false;
    $len = strlen($s);
    for ($i = 0; $i < $len; $i++) {
        $c = $s[$i];
        if ($inQuote) {
            if ($c === '\\' && $i + 1 < $len) {
                $cur .= $s[$i + 1];
                $i++;
            } elseif ($c === '"') {
                $inQuote = false;
            } else {
                $cur .= $c;
            }
        } else {
            if ($c === '"') {
                $inQuote = true;
            } elseif ($c === ',') {
                $out[] = $cur;
                $cur = '';
            } else {
                $cur .= $c;
            }
        }
    }
    $out[] = $cur;
    return array_values(array_filter($out, fn($v) => $v !== ''));
}

// ---- Main ----

$argv0 = array_shift($argv);
$cmd = $argv[0] ?? null;
if ($cmd !== null) array_shift($argv);
$opts = cli_opts($argv);

try {
    $pdo = db_connect();
} catch (Throwable $e) {
    fwrite(STDERR, 'db connect failed: ' . $e->getMessage() . "\n");
    exit(2);
}

try {
    if ($cmd === 'add') {
        exit(cmd_add($pdo, $opts));
    } elseif ($cmd === 'query') {
        exit(cmd_query($pdo, $opts));
    } else {
        fwrite(STDERR, "usage:\n  php retrieve.php add --content \"...\" [--note \"...\"] [--tags \"a,b\"]\n  php retrieve.php query --q \"...\" [--tags \"a,b\"] [--limit N]\n");
        exit(2);
    }
} catch (Throwable $e) {
    fwrite(STDERR, 'error: ' . $e->getMessage() . "\n");
    exit(2);
}
