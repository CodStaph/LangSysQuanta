//! ls-sem: L-Sys semantic checker skeleton.
//!
//! First slice: Σ = (Γ, Λ, M, H), place paths, aliases*, Q2 cap context,
//! Q6 C ABI scalar mapping, and the Q7 target matrix.

pub mod abi;
pub mod arena;
pub mod cap_context;
pub mod codegen;
pub mod cost;
pub mod diagnostics;
pub mod frontend;
pub mod interpreter;
pub mod obligations;
pub mod runtime;
pub mod state;
pub mod surface;
pub mod target;
pub mod trust;

pub use abi::{check_signature, layout, map_scalar, CType, LSysType};
pub use arena::{AllocError, Allocation, Arena, ArenaReport};
pub use cap_context::{CapDiagnostic, Capability, Knobs, Module, ModuleTree};
pub use diagnostics::{render_sarif, DiagnosticBudget, FixIt, StructuredDiagnostic};
pub use frontend::{
    parse as fe_parse, parse_source as fe_parse_source, Item as FItem, Program as FProgram,
};
pub use interpreter::{
    check_agreement, differential_report, differential_test, DiffOutcome, InterpResult,
    Interpreter, Vacuous, Value,
};
pub use runtime::{RuntimeArena, RuntimeBuffer, RuntimeError, RuntimeSlice};
pub use state::{
    demo_bad, selftest, AliasOccurrence, Bid, Binding, Borrow, Buffer, BufferFull, DemoResult,
    Mode, PathSeg, Place, RecoverError, Region, RegionError, RegionTree, Sigma,
};
pub use surface::{
    check_source, line_col, parse_source, CheckOptions, CheckReport, Diagnostic, RegionStats, Span,
};
pub use target::{by_triple, Atomics, DataModel, Endian, FloatAbi, Target};
