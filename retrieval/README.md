<!-- Copyright (C) 2026 AHMADALIPARR
     SPDX-License-Identifier: AGPL-3.0-only -->

# Retrieval subsystem

UORW retrieval: PostgreSQL + pgvector similarity search over deterministic
sparse embeddings, with semantic tags and a Horn-clause feedback loop.

License: AGPL-3.0-only. Copyright (C) 2026 AHMADALIPARR. See the root
LICENSE. Every source file in this directory carries the AGPL header.

## Scope

This subsystem is the **pgvector side**: approximate nearest-neighbor
similarity search over dense embeddings. It is complementary to, not a
duplicate of, the lookup table (exact deterministic dispatch: hash/key
lookup + schema-validated routing), which lives elsewhere in the repo.
Do not build a lookup table or an intent manifest here.

## Files

| File | Purpose |
|---|---|
| `schema.sql` | Full DDL: extension, table, HNSW index. |
| `embed.php` | Deterministic sparse embedding (the retrieval canonical). |
| `retrieve.php` | CLI: `add` and `query` with the Horn feedback loop. |
| `seed.sh` | Seeds the 10 noted strings via the `add` command. |
| `README.md` | This file. |

## Setup

PostgreSQL 16 + pgvector 0.6.0 (measured on this host; `apt install
postgresql-16 postgresql-16-pgvector php8.3-pgsql`). Start the cluster
(`service postgresql start`), then:

```sh
psql -d uorw_retrieval -f retrieval/schema.sql   # extension + table
sh retrieval/seed.sh                              # 10 rows via add
psql -d uorw_retrieval -c "CREATE INDEX IF NOT EXISTS noted_strings_embedding_hnsw_idx ON noted_strings USING hnsw (embedding vector_cosine_ops);"
```

The HNSW index is created after seeding. HNSW needs no training data
(unlike IVFFlat, which requires enough rows to fill its lists) and
behaves well on small corpora.

Connection is via the local Unix socket with peer auth. No password is
stored anywhere. Env overrides: `PGHOST` (socket dir or host),
`PGPORT` (default 5432), `PGDATABASE` (default `uorw_retrieval`),
`PGUSER` (default: the process OS user, via posix).

## Schema

Table `noted_strings`:

| Column | Type | Meaning |
|---|---|---|
| `id` | SERIAL PRIMARY KEY | Row id. |
| `content` | TEXT NOT NULL | The string. |
| `note` | TEXT | Attached free-text note. |
| `tags` | TEXT[] | Semantic tags. |
| `embedding` | VECTOR(512) | L2-normalized deterministic embedding. |
| `content_hash` | CHAR(64) NOT NULL | SHA-256 hex of `content`. |
| `last_query_tags` | TEXT[] | Tags from the last query that served this row (feedback). |
| `created_at`, `updated_at` | TIMESTAMPTZ | Timestamps; `updated_at` is bumped by feedback. |

Index: `noted_strings_embedding_hnsw_idx`, HNSW, `vector_cosine_ops`.

## Embedding rule

Same hash rule as `proofs/grh-graph/uorw-embeddings.pl`:

```
hash h <- (131*h + code) mod 65521, seeded; a second seed gives the sign.
ue_hash(C,17,H), ue_hash(C,37,G), I is Offset+(H mod 256),
(G mod 2 =:= 0 -> V=Weight ; V is -Weight).
```

Input string is `"namespace:token"` (Unicode code points).
- Lexical: offset 0, namespace `u`, weight 1 per content token.
- Structural: offset 256, namespace `t`, weight 1 per semantic tag.
- Tokens: whitespace-split words, lowercased, non-alphanumeric edge
  characters trimmed. Signed weights accumulate per coordinate; zero
  sums are dropped. The 512-dim vector is L2-normalized to unit
  length before storing (pgvector cosine similarity expects
  normalized vectors).

### PHP vs Prolog comparison (measured)

Test string: `frozen kernel substrate seal`.

| | Prolog `ue_lex` | PHP `ue_embed_sparse` |
|---|---|---|
| Unigram coordinates | 245, 222, 163, 201 | 245, 222, 163, 201 |
| Unigram signs | +, +, -, + | +, +, -, + |
| Unigram weights | ±2 | ±1 |
| Bigrams | 3 (218:1, 150:-1, 196:-1) | omitted |

**Result: unigram coordinates 4/4 match, signs 4/4 match.** The weight
scale (2 vs 1) cancels under L2 normalization. Prolog adds bigrams
(`b:tok1/tok2`, weight 1); the PHP rule omits them by design. Prolog
structural features come from graph neighbors (namespace `out`);
retrieval structural features come from the row's semantic tags
(namespace `t`). The PHP rule is the retrieval canonical; any
reconciliation with the Prolog rule is explicit, not silent.

## Horn rules

The CLI runs Ahmad's 3-rule fixed point, unchanged:

```
state_valid          <- has_pgvector_hit, hash_verified
emit_cached_response <- state_valid, !drift_detected
halt_and_audit       <- drift_detected
```

Lexicon lines (unchanged):
- `emit_cached_response`: "State verified against Merkle digest; serving cached vector projection."
- `halt_and_audit`: "Invariant violation detected; locking append-only log for inspection."

## CLI usage

```sh
php retrieval/retrieve.php add --content "..." [--note "..."] [--tags "a,b"]
php retrieval/retrieve.php query --q "..." [--tags "a,b"] [--limit N]
```

`add` computes the embedding + SHA-256, inserts the row, prints
`added id=<id> hash=<hash>`.

`query` runs the feedback loop:
1. Compute the query embedding (content tokens only).
2. Query pgvector for nearest neighbors by cosine distance, optionally
   filtered to rows whose `tags` overlap `--tags`.
3. Set facts: `has_pgvector_hit` (a row within the hit threshold),
   `hash_verified` (top hit's stored `content_hash` equals SHA-256 of
   its stored `content`), `drift_detected` (recomputed embedding of
   the top hit's content+tags differs from its stored embedding by
   cosine distance > 1e-4, or the hash check fails).
4. Run the Horn fixed point.
5. On `emit_cached_response`: print the hits (id, content, note, tags,
   cosine distance) + the verified line, then feed back with a single
   UPDATE on the top hit (bump `updated_at`; record `last_query_tags`
   when a `--tags` filter was given).
6. On `halt_and_audit`: print the audit line + offending id + reason,
   exit 1, serve nothing.

Hit threshold: a row counts as a hit only when its cosine distance is
<= 0.8 (`HIT_MAX_DISTANCE` in `retrieve.php`). Measured on the seeded
corpus: identical content scores ~0.24 (the stored vector carries tag
features the query lacks), related content ~0.5-0.7, unrelated content
~0.85-1.0. The threshold is tunable.

## Verification results (measured, 2026-11-28)

PostgreSQL 16.15, pgvector 0.6.0, PHP 8.3.6, 10 seeded rows (ids 2-11).

**Query hit** — `query --q "frozen kernel substrate seal" --limit 3`:
```
hit id=3 distance=0.244071 tags=[freeze,kernel,substrate] content=frozen kernel substrate seal
  note: K1-K124 computational substrate frozen: 126 test files, 5774 checks, 0 failures, sealed into the ledger.
State verified against Merkle digest; serving cached vector projection.
feedback: updated id=3 (updated_at bumped)
```
Exit 0. Correct top hit, small distance, verified line, feedback applied.

**Tag-filtered query** — `query --q "quantum search" --tags "grover" --limit 5`:
```
hit id=6 distance=0.573599 tags=[qlb,grover,quantum,oracle] content=quantum lemma brain Grover search oracle amplification
  note: 27 qubits, Grover k_opt 7, measured P 0.9998420611002559; classical lookup is 93 comparisons.
State verified against Merkle digest; serving cached vector projection.
feedback: updated id=6 (updated_at bumped, last_query_tags recorded)
```
Exit 0. Only the grover-tagged row returned.

**No-hit query** — `query --q "zebra giraffe savanna photosynthesis chlorophyll" --limit 3`:
```
no pgvector hit; nothing to serve.
```
Exit 0. No verified line, nothing served. (The nearest row scored
0.865, above the 0.8 hit threshold.)

**Drift halt** — a scratch row's stored embedding was corrupted by
negating its largest component (coordinate 106), then queried:
```
Invariant violation detected; locking append-only log for inspection.
offending id=12 reason: embedding drift (cosine distance recomputed vs stored = 0.333333)
```
Exit 1. Nothing served. The corrupted row was deleted afterward;
the table is back to the 10 seed rows.

**Embedding comparison** — see the table above (unigrams 4/4 match).
