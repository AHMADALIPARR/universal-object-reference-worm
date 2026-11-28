-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only
--
-- UORW retrieval subsystem: PostgreSQL + pgvector schema.
-- Database: uorw_retrieval. Connection is via the local Unix socket
-- with peer auth (no password stored anywhere); see retrieval/README.md.
--
-- Apply in order:
--   1. psql -d uorw_retrieval -f retrieval/schema.sql   (extension + table)
--   2. Seed rows with: php retrieval/retrieve.php add ...
--   3. Create the HNSW index (step 3 below) after seeding.
-- The index is included here for reproducibility; HNSW needs no
-- training data, so applying it after seeding is a convention, not
-- a requirement.

CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE IF NOT EXISTS noted_strings (
    id            SERIAL PRIMARY KEY,
    content       TEXT NOT NULL,
    note          TEXT,
    tags          TEXT[],
    embedding     VECTOR(512),
    content_hash  CHAR(64) NOT NULL,
    last_query_tags TEXT[],
    created_at    TIMESTAMPTZ DEFAULT now(),
    updated_at    TIMESTAMPTZ DEFAULT now()
);

-- Similarity index (cosine distance). pgvector >= 0.5 supports HNSW;
-- HNSW needs no training data and behaves well on small corpora,
-- unlike IVFFlat which requires enough rows to fill its lists.
-- Apply after seeding (see retrieval/README.md).
CREATE INDEX IF NOT EXISTS noted_strings_embedding_hnsw_idx
    ON noted_strings USING hnsw (embedding vector_cosine_ops);
