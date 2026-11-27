// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only
pub mod bridge;
pub mod bytecode;
pub mod genesis;
pub mod gc;
pub mod jit;
pub mod runtime;

pub use bridge::BifrostBridge;
pub use bytecode::{Instruction, SoulFunc, ValType};
pub use genesis::{spawn_genesis_soul, GenesisSoulReport};
pub use gc::{GcPtr, ImmixHeap};
pub use jit::JitEngine;
pub use runtime::SoulRuntime;
