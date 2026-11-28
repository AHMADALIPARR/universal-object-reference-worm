<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Placeholder audit & replacement log

Audit of `isabelle/*.thy` for every placeholder, stub, `sorry`, `oops`,
dummy constant, placeholder predicate, and unproved shortcut, and what
concrete `.thy` construct replaced it. Audited 2026-11-27 against the
session as built by `isabelle build -d isabelle -j1 UORW`.

## Grep results (the whole session)

| Pattern | Matches | Verdict |
|---|---|---|
| `sorry` | 0 as a proof command. The word appears only in `UORW.thy` lines 14–16, inside doc text stating there are no `sorry` placeholders. | No placeholder. |
| `oops` | 0 as a proof command. Appears only in the same `UORW.thy` doc text. | No placeholder. |
| `axiomatization` / `axiom` | 0. No `axiomatization`, no `axiom`, no `locale`, no `context` declarations anywhere. | No ungrounded axiom. |
| `undefined` | 0. | No dummy constant. |
| `arbitrary` (constant) | 0. The word appears only as the `induction ... arbitrary:` syntax (a legitimate induction generalization) in `UORW_Canon.thy:70`, `UORW_Machine.thy:261,299`, `UORW_Search.thy:151`. | No placeholder. |
| `SOME` / `THE` | 0. | No indefinite description used as a placeholder. |
| `admit` (tactic) | 0. The word appears only as the lemma name `admit_iff` (the ADMIT verdict equivalence, `UORW_Pipeline.thy:137`) and in doc text. | No placeholder. |
| `sledgehammer` / `nitpick` / `quickcheck` | 0. | No automated-prover shortcut left unproved. |

**Result: zero placeholders, zero `sorry`/`oops`, zero ungrounded
axioms, zero dummy constants in the session.**

## Replacements made earlier in this session (what was removed)

These were the placeholders that existed before this audit; each was
replaced by a concrete construct, not by a weaker statement.

| What was there | Where | What replaced it |
|---|---|---|
| `urecord` as an extensible `record` | `UORW_Chain.thy` | `datatype URecord nat nat hash hash hash` plus `fun` accessors `useq/ukind/uprev/upayload/uentry`. A record's extensible `more` field meant field-equality did not prove record equality, so the chain-determination proof could not go through. Datatype equality is by constructor injectivity, and `urecord_eq` is proved from it. |
| A decoder draft with a `sorry` placeholder for the mutually recursive parser's termination argument | `UORW_Canon.thy` (earlier draft) | The whole decoder was removed and the file rewritten decoder-free. Full injectivity (CANON-001) and round-trip (CANON-002) are marked UNVERIFIED in the theory text, with the proved supporting lemma `enc_inj_flat` recorded under its own name. No `sorry` exists anywhere in the session. |
| The invalid `by (...) (use True)` proof form | `UORW_Chain.thy` (4 occurrences) | The facts were added to the `simp add:` set of the proof. |
| `omega` (undefined method in this Isabelle2026 setup) | `UORW_Machine.thy` | `arith`. |
| `proof (intro impI)` on a `⟹` meta-implication goal | `UORW_Chain.thy` (`chain_determined`) | `proof -` plus explicit `assume` steps. `impI` is only for `⟶`, never for `⟹`. |
| A literal `¬` character in a lemma statement (lexical error) | `UORW_Pipeline.thy` | The `\<not>` escape. |
| `hash` used but undefined (imported only `Main`) | `UORW_Canon.thy` (`resolve` signature) | `imports UORW_Chain`, which defines `type_synonym hash = nat`. Fixed 2026-11-27 during this audit. |
| `#` comments in `ROOT` (Isabelle ROOT files reject them) | `isabelle/ROOT` | `(* ... *)` comments. |
| The false lemma `genuine_orchestrator_sealed` (`orchestrator/PROVENANCE.md` claimed sealed, but `.md` is not a sealable extension) | `UORW_Quarantine.thy` | Replaced by `genesis_object_sealed` (`backend/relational-engine/Refinement.hs` is sealed) plus `provenance_doc_not_sealed` (the document is not quarantined but is also not a sealed object). |

## Explicit hypotheses (not placeholders)

These `assumes` are legitimate lemma hypotheses, not unproved shortcuts.
Each is an explicit, named condition the theorem is proved *under*:

- **Envelope/digest injectivity** — `inj_payload` (`UORW_Chain.thy`)
  and `inj_sdigest` (`UORW_Pipeline.thy`). These are the formal shadow
  of SHA-256 collision resistance. Only the tamper and digest-difference
  theorems depend on them; the structural theorems hold for any
  envelope/digest function. They are stated as explicit hypotheses
  wherever used, never as axioms.
- **Bounds** — e.g. `n < 256 ^ k` in `be_inj`, `abs i < 2 ^ 63` in
  `i64be_inj`, `flat v` / `in_range v` in `enc_inj_flat`. These are the
  input domains the injectivity statements are proved over, not
  assumptions smuggled in.
- **Validity conditions** — e.g. `valid_chain env cs`, `valid_state s`,
  `valid_event e`, `\<not> jsealed j`. These are the preconditions the
  theorems are proved under, matching the runtime's own checks.

## What is UNVERIFIED (stated explicitly, never faked)

Per the shared spec's no-weakening rule, these identifiers are marked
UNVERIFIED in the theories and in `LEAN_TO_ISABELLE.md`, with the proved
supporting lemmas recorded under their own names:

| ID | Why UNVERIFIED | Supporting lemmas (proved) |
|---|---|---|
| UORW-CANON-001 | Full encoding injectivity over nested tables/sequences needs a decoder with a termination argument for the mutually recursive parser. | `be_inj`, `u32be_inj`, `i64be_inj`, `f64be_inj`, `enc_inj_flat` (flat values). |
| UORW-CANON-002 | Serialization round-trip needs the same decoder; the 157-byte certificate codec round-trip is not covered (its `serialize` returns a zero buffer, `deserialize` returns `none` — placeholders in `ProofCertificate.lean`). | — |
| UORW-CANON-003 | The resolution function is proved sound in the abstract-digest model, but the spec also requires the `:bytes` length and the `:ref` resolution, which are not modelled. | `resolve_sound`, `resolve_unique`, `resolve_none`. |
| UORW-REF-001 | Needs the machine reference/alloc model; the minimal machine here has no references. | — |
| UORW-GENESIS-001 | Needs the full 7-component transition/state model. The runtime cold reconstruction ADMITs (computationally tested), but the formal proof is not done. | `replay_chained_success`, `admit_iff`. |
| UORW-REPLAY-001 | Same reason as GENESIS-001. | `replay_preserves_rest`, `state_digest_differs`. |

## Build & receipt check

```sh
export PATH=~/workspace/.tools/isabelle/Isabelle2026/bin:$PATH
cd ~/workspace/zeta-mirror
./isabelle/build.sh
# exact invocation: isabelle build -d isabelle -j1 UORW
```

Exit 0 means every theory is kernel-checked. Then:

```sh
cd ~/workspace/zeta-mirror/isabelle
grep -rn "sorry\|oops\|axiomatization" *.thy | grep -v "no @{text" || echo "ZERO"
ls receipt.json
```

`receipt.json` is emitted by `isabelle/build.sh` only on exit 0, per
`isabelle/RECEIPT.md`. A missing prover or a failed build produces no
receipt — the obligation is reported UNVERIFIED.
