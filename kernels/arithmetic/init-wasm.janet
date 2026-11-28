# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# kernels/arithmetic/init-wasm.janet — WASM module
# initialization (K101).
#
# Original: native/src/lib.rs:340-345 + native/crypto-wasm.rs
#   :353-357 (identical in both files):
#     #[wasm_bindgen(start)]
#     pub fn init_wasm() {
#         // Initialize panic hook for better error messages
#         // in browser console
#         #[cfg(feature = "console_error_panic_hook")]
#         console_error_panic_hook::set_once();
#     }
#   The function runs at module instantiation
#   (#[wasm_bindgen(start)]). The Rust crate was NEVER
#   compiled on this host (no cargo/rustc); this is
#   translated from the source as read.
#
# The `console_error_panic_hook` feature is optional in
# native/Cargo.toml:13 but enabled by DEFAULT
# (Cargo.toml:19 `default = ["console_error_panic_hook"]`),
# so in the default build the hook IS installed. With the
# feature disabled the function body is empty.
#
# Deviations from the original (each documented):
#  D1 — there is no browser console and no panic hook in
#       Janet. The installation is modeled as state: the
#       module-level table wasm-state records
#       :initialized and :panic-hook-installed. Installing
#       the hook here means recording that it is installed;
#       there is no observable behavior beyond the state.
#  D2 — set_once() installs exactly once; later calls are
#       no-ops. This file reproduces that: a second
#       (init-wasm) returns the same state unchanged.
#  D3 — the original runs automatically at instantiation.
#       In Janet the module only defines the state; the
#       caller runs (init-wasm) explicitly. Nothing else
#       in this batch depends on initialization order.
#
# Public API:
#   (init-wasm) -> {:initialized bool :panic-hook-installed bool}
#   (wasm-initialized?) -> bool
#   wasm-state — the module-level state table

(def wasm-state
  @{:initialized false :panic-hook-installed false})

(defn init-wasm
  "Run module initialization once (#[wasm_bindgen(start)]).
   Installs the console-error panic hook (the feature is
   default-enabled) and records it; a second call is a
   no-op (set_once semantics). Returns the state struct."
  []
  (when (not (get wasm-state :initialized))
    (put wasm-state :initialized true)
    (put wasm-state :panic-hook-installed true))
  {:initialized (get wasm-state :initialized)
   :panic-hook-installed (get wasm-state :panic-hook-installed)})

(defn wasm-initialized?
  "True once (init-wasm) has run."
  []
  (get wasm-state :initialized))
