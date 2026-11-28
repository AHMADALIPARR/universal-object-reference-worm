-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only

/-- Lattice source of truth: registry / claim / build issue model.
    Only valid architectural invariants can inhabit `ValidIssue`.
    Any `specMet` paired with `failed` is uninhabited (routes to ⊥).
    No `simp`, no `by decide` — definitional only. -/

inductive RegId | ob01 | sm23 | sp07 deriving DecidableEq
inductive BuildState | passed (commit : UInt64) | failed (errClass : UInt16)
inductive ClaimState | specMet (sec : UInt16) | openIssue

/-- Only valid architectural invariants can inhabit `ValidIssue`.
    Any `specMet` paired with `failed` is uninhabited (routes to ⊥). -/
inductive ValidIssue : RegId → ClaimState → BuildState → Type where
  | verified : (r : RegId) → (sec : UInt16) → (c : UInt64) →
      ValidIssue r (.specMet sec) (.passed c)
  | tracked  : (r : RegId) → (b : BuildState) →
      ValidIssue r .openIssue b

def classify (r : RegId) (c : ClaimState) (b : BuildState)
    : Except (ClaimState × BuildState) (ValidIssue r c b) :=
  match c, b with
  | .specMet sec, .passed hash => .ok (.verified r sec hash)
  | .openIssue,   b            => .ok (.tracked r b)
  | .specMet _,   .failed _    => .error (c, b)  -- Contradiction -> ⊥ trash partition
