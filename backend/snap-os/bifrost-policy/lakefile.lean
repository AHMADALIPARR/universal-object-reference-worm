-- Copyright (C) 2026 AHMADALIPARR
-- SPDX-License-Identifier: AGPL-3.0-only
import Lake
open Lake DSL

package «bifrostPolicy» where
  name    := "BifrostPolicy"
  srcDir  := "lean"

lean_lib «BifrostPolicy» where
  roots := #[`BifrostPolicy]
