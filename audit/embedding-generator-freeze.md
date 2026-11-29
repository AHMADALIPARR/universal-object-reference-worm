% Copyright (C) 2026 AHMADALIPARR
% SPDX-License-Identifier: AGPL-3.0-only

# Embedding generator freeze — Option 1, step 3

Frozen: 2026-11-29. Generator file `proofs/grh-graph/uorw-embeddings.pl`,
SHA-256 `9a2204701285cfccd8cec0c60ffc7d4d05e6f69304fc7c4c5a27fc6a65c7571d`.
Encoding directive `:- encoding(utf8).` present at line 4 (applied 2026-11-29;
fixes the Fréchet mangling that gave ZM-06 6 extra diffs).

This freeze records the generator and its parameters as they stand after the
UTF-8 correction. The generator is authoritative (Ahmad, Option 1,
2026-11-29). The mathematical specification below is the ultimate authority,
not either implementation artifact.

## Frozen parameters

- Hash: `h <- (131*h + code) mod 65521`, accumulator starts at the seed.
- Coordinate seed: 17. Sign seed: 37.
- Multiplier: 131. Modulus: 65521.
- Prefixes: `u:` (unigram), `b:` (bigram), `out` / `out_degree` (structural).
- Coordinate: `I = Offset + (H mod 256)` where `H = ue_hash(C, 17)`.
- Sign: `V = +Weight` if `G mod 2 =:= 0`, else `V = -Weight`, where
  `G = ue_hash(C, 37)`.
- Lex feature space: coordinates 0..255 (Offset 0).
- Structural feature space: coordinates 256..511 (Offset 256).
- Unigram weight: 2. Bigram weight: 1. Structural token weight: 1.
  Out-degree bucket weight: 2.

## Mathematical specification (the frozen spec)

### Tokenizer (ue_tokens / ue_scan)

Input: a string. Output: a list of tokens.

- Convert the string to character codes. Scan left to right.
- Word character `ue_word(C)`: digit 48-57, uppercase 65-90, lowercase
  97-122, or code >= 128 (non-ASCII).
- Operator character `ue_op(C)`: one of 33 (!), 37 (%), 38 (&), 42 (*),
  43 (+), 45 (-), 47 (/), 58 (:), 60 (<), 61 (=), 62 (>), 94 (^),
  124 (|), 126 (~).
- Lowercasing `ue_lower(C,L)`: if 65 <= C <= 90 then L = C+32, else L = C.
- A word starts at a word character: lowercase it, then keep consuming
  word characters (lowercasing each) EXCEPT stop the word when the previous
  character was lowercase (97-122) and the current character is uppercase
  (65-90) — i.e. split on camelCase lower-to-Upper boundaries.
- An operator character is a single-character token (the code itself).
- Any other character (space, underscore, punctuation not in the op list)
  is a delimiter: skipped, ends the current word.
- Each word token is the lowercased codes; each operator token is one code.

### Lex features (ue_lex / ue_lex_tokens)

- Tokenize the string into a token list T.
- If T = [X] (single token): one feature `ue_feature(0, u, X, 2)`.
- If T = [X, Y | Xs]: feature `ue_feature(0, u, X, 2)` (unigram, weight 2)
  plus a bigram: Bi = "X/Y" (X, '/', Y concatenated),
  feature `ue_feature(0, b, Bi, 1)` (bigram, weight 1). Recurse on [Y|Xs].
- So a token list of length n yields n unigrams (weight 2) and n-1 bigrams
  (weight 1). Each Part string is lexed independently; bigrams do not cross
  Part boundaries. Features from all Parts are concatenated.

### Feature (ue_feature)

- Input: (Offset, Namespace, Token, Weight).
- Form the string S = "Namespace:Token" (e.g. "u:in", "b:of/zeta").
- Codes = character codes of S.
- H = ue_hash(Codes, 17). G = ue_hash(Codes, 37).
- Coordinate I = Offset + (H mod 256).
- Value V = +Weight if G is even, else -Weight.
- Output: the pair (I, V).

### Hash (ue_hash)

- ue_hash(Codes, Seed, Result): fold left over Codes starting with
  accumulator = Seed. For each code C: acc = (131*acc + C) mod 65521.
- Result is the final accumulator.

### Aggregation (ue_sparse / ue_collapse)

- Collect all (I, V) pairs from lex features (Offset 0) and structural
  features (Offset 256).
- Sort by coordinate I. Sum values at the same coordinate.
- Drop coordinates whose sum is 0.
- Result: a sparse vector, a sorted list of (I, V) with V != 0.

### Document (ue_document, candidate)

- Parts = Domains ++ [Expr] ++ Assumptions ++ Analysis ++ Questions
  (each a list of strings; concatenated in that order).
- Lex features = for each Part, tokenize + lex_tokens, concatenated.
- Structural features = out-degree bucket (Offset 256, weight 2) plus one
  feature per neighbor token (Offset 256, namespace `out`, weight 1).
- The 5 disputed coordinates (179, 163, 54, 161, 163) are all < 256, so
  they are pure lex features; structural features cannot contribute to them.

## The 5 disputed coordinates (for the independent derivation, step 4)

| Candidate | Coord | Generator (out.pl) | Reference (original) | Contributors (Part 5 trace) |
|---|---|---|---|---|
| ZM-01 | 179 | +10 | -10 | u:in x2, u:same x2, u:restricted x1 (unigrams, wt 2) |
| ZM-05 | 163 | +10 | -10 | u:tensor x3, u:rank x2 |
| ZM-06 | 54 | +7 | -7 | u:antipodal x3, b:angular/velocity x1 |
| ZM-11 | 161 | +6 | -6 | u:uniform x2, b:of/zeta x2 |
| ZM-13 | 163 | +25 | -25 | u:tensor x5, u:rank x7, u:cp x1, b:false/tensor x1 (built -1) |

## Prohibitions (Option 1)

No per-candidate overrides. No undocumented sign corrections. No seed
manipulation. No silent reference replacement. No circular verification
(the independent derivation must not use the generator). No PASS declared
without independent evidence. If the independent derivation disagrees with
the generator, stop and report the discrepancy.
