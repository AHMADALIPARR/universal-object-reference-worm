-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only
-- Bridge from the UORW Skclisp machine to the Lean2M2 Universal Word IR.
-- The WordDialect IR (lean2m2/formal/WordDialect/Machine.lean) is the clean
-- semantic opcode set; this module proves the import resolves and exposes
-- the IR's core types for the UORW Lean code.

import WordDialect

namespace Skclisp.WordDialectBridge

/-- The Universal Word IR instruction at width 64. -/
abbrev Instr64 := WordDialect.Instr 64

/-- The Universal Word IR machine state at width 64. -/
abbrev State64 := WordDialect.State 64

/-- A Universal Word IR program at width 64. -/
abbrev Prog64 := WordDialect.Prog 64

/-- Run one WordDialect instruction on a state. -/
def stepInstr (i : Instr64) (s : State64) : WordDialect.Outcome 64 :=
  WordDialect.exec i s

/-- Run a whole WordDialect program on a state. -/
def runProg (p : Prog64) (s : State64) : WordDialect.Outcome 64 :=
  WordDialect.step p s

end Skclisp.WordDialectBridge
