//! Surface parser and semantic checker for the checked L-Sys subset.
//!
//! The subset is deliberately small but exercises the Stage-2 obligations this
//! milestone targets:
//!
//! * `region R { ... }` scopes and `Buffer[T]` ownership/lifetime checks;
//! * generic functions/types with several parameters, trait bounds and full
//!   (nested, occurs-checked) unification;
//! * `val`/`ref` parameter modes, `eff(...)` effects, `requires`/`ensures`
//!   contracts and `comptime` blocks;
//! * fallible `Buffer.try_new` plus a statically simulated arena budget with
//!   LIFO reclamation at region/function exit.
//!
//! It is intentionally *not* a full L-Sys parser: no modules, traits/impls,
//! match, loops over generic collections, or code generation.

use std::collections::{BTreeMap, BTreeSet};
use std::fmt;

use crate::arena::{Allocation, Arena, ArenaReport};
use crate::state::Place;
use crate::state::{Region, RegionTree};

// ---------------------------------------------------------------------------
// Diagnostics and public entry points
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Span {
    pub start: usize,
    pub end: usize,
}

impl Span {
    pub fn new(start: usize, end: usize) -> Self {
        Self { start, end }
    }
    fn join(self, other: Span) -> Span {
        Span::new(self.start.min(other.start), self.end.max(other.end))
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Diagnostic {
    pub code: &'static str,
    pub span: Span,
    pub message: String,
    /// LS-P17: a fix-it must never suggest `unsafe`, a new cap, or `Ffi`.
    pub fixit: Option<String>,
}

impl fmt::Display for Diagnostic {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}: {}", self.code, self.message)?;
        if let Some(fixit) = &self.fixit {
            write!(f, " [fix-it: {}]", fixit)?;
        }
        Ok(())
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct CheckOptions {
    /// Simulated arena budget in bytes.
    pub arena_budget: usize,
    /// SP3: maximum diagnostics to report before truncating.
    pub max_diagnostics: usize,
    /// S1-2 (09 plan): resolved trusted.lock path (the CLI resolves the
    /// trust.md ﾧ1 lookup order: LS_TRUSTED_LOCK -> source dir -> cwd).
    /// None + a `#[trusted(...)]`-annotated function => failure-closed
    /// E-LS-TRUST (the Safe closure does not hold without a lock).
    pub trusted_lock_path: Option<std::path::PathBuf>,
}

/// 06 DoD item 5 measurement: region-subordination constraint statistics
/// at site granularity (00 §4.5 — each borrow/spawn/store/return event
/// generates one `ρ_src ⊑ ρ_dst` constraint; a site that lands in an
/// unsatisfiable core is a failure). The failure rate over the
/// pilots + dossiers face must stay <= 30% (else LS-14).
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct RegionStats {
    pub constraints: usize,
    pub failed: usize,
}

impl RegionStats {
    pub fn rate(&self) -> Option<f64> {
        if self.constraints == 0 {
            None
        } else {
            Some(self.failed as f64 / self.constraints as f64)
        }
    }
}

impl Default for CheckOptions {
    fn default() -> Self {
        Self {
            arena_budget: 1 << 20,
            max_diagnostics: 100,
            trusted_lock_path: None,
        }
    }
}

#[derive(Clone, Debug)]
pub struct CheckReport {
    pub diagnostics: Vec<Diagnostic>,
    /// SD2 (REQ-039): warning-severity diagnostics (W-LS-*). Never flip
    /// rc (`ok()` reads errors only); CLI prints them after errors and
    /// SARIF carries them at level "warning". First producer:
    /// W-LS-FIXIT-UNSAFE (LS-P17 fix-it refusal surfacing).
    pub warnings: Vec<Diagnostic>,
    pub arena: ArenaReport,
    pub functions: usize,
    pub regions: usize,
    /// 06 DoD 5: region constraint statistics (site granularity).
    pub region: RegionStats,
}

impl CheckReport {
    pub fn ok(&self) -> bool {
        self.diagnostics.is_empty()
    }
}

/// S1-1 (09 plan): walk a surface AST collecting call callees (the
/// monomorphization-volume and stack-bound passes consume it).
/// `guarded` marks calls nested under an if/while guard (those may
/// terminate; unconditional self-calls cannot).
fn walk_calls<F: FnMut(Option<&str>)>(block: &Block, f: &mut F) {
    for stmt in &block.stmts {
        walk_stmt(stmt, f);
    }
}

fn walk_stmt<F: FnMut(Option<&str>)>(stmt: &Stmt, f: &mut F) {
    match stmt {
        Stmt::Let { init, .. } => {
            if let Some(e) = init {
                walk_expr(e, f);
            }
        }
        Stmt::Expr(e) => walk_expr(e, f),
        Stmt::If {
            cond,
            then_block,
            else_block,
            ..
        } => {
            walk_expr(cond, f);
            walk_calls(then_block, f);
            if let Some(eb) = else_block {
                walk_calls(eb, f);
            }
        }
        Stmt::While { cond, body, .. } => {
            walk_expr(cond, f);
            walk_calls(body, f);
        }
        Stmt::For { iterable, body, .. } => {
            walk_expr(iterable, f);
            walk_calls(body, f);
        }
        Stmt::Comptime { body, .. } => walk_calls(body, f),
        Stmt::Assign { place, value, .. } => {
            walk_expr(place, f);
            walk_expr(value, f);
        }
        Stmt::Unsafe { body, .. } => walk_calls(body, f),
        Stmt::Drop { value, .. } => walk_expr(value, f),
        Stmt::Borrow { place, body, .. } => {
            walk_expr(place, f);
            walk_calls(body, f);
        }
        Stmt::Return { value, .. } => {
            if let Some(v) = value {
                walk_expr(v, f);
            }
        }
        Stmt::Region { body, .. } => walk_calls(body, f),
        // F1: loop-control statements carry no calls/reads
        Stmt::Break(_) | Stmt::Continue(_) => {}
    }
}

fn walk_expr<F: FnMut(Option<&str>)>(expr: &Expr, f: &mut F) {
    match &expr.kind {
        ExprKind::Call { callee, .. } => {
            if let ExprKind::Var(name) = &callee.kind {
                f(Some(name));
            }
        }
        ExprKind::Binary { left, right, .. } => {
            walk_expr(left, f);
            walk_expr(right, f);
        }
        ExprKind::Unary { value, .. } => walk_expr(value, f),
        ExprKind::Field(base, _) => walk_expr(base, f),
        ExprKind::Index { base, index } => {
            walk_expr(base, f);
            walk_expr(index, f);
        }
        ExprKind::StructLit { fields, .. } => {
            for (_, v) in fields {
                walk_expr(v, f);
            }
        }
        ExprKind::Match { scrutinee, arms } => {
            walk_expr(scrutinee, f);
            for arm in arms {
                walk_calls(&arm.body, f);
            }
        }
        _ => {}
    }
}

/// S1-1 (09 plan): walk the frontend AST collecting unconditional
/// direct self-calls (guarded_depth > 0 means we are inside an
/// Expr::If / While / For guard - those calls may terminate).
/// Returns whether the block contains ANY direct self-call (guarded or
/// not); sets `unconditional` when the call sits at guarded_depth == 0.
fn walk_frontend_calls(
    block: &crate::frontend::Block,
    self_name: &str,
    guarded_depth: usize,
    unconditional: &mut bool,
) -> bool {
    let mut found = false;
    for stmt in &block.stmts {
        match stmt {
            crate::frontend::Stmt::Let { init: Some(e), .. } => {
                if walk_frontend_expr(e, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            crate::frontend::Stmt::ExprStmt(e, _, _) => {
                if walk_frontend_expr(e, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            crate::frontend::Stmt::BlockStmt(b, _) => {
                if walk_frontend_calls(b, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            crate::frontend::Stmt::Unsafe { body, .. } => {
                if walk_frontend_calls(body, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            crate::frontend::Stmt::ComptimeBlock(b, _) => {
                if walk_frontend_calls(b, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            crate::frontend::Stmt::Region { body, .. } => {
                if walk_frontend_calls(body, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            crate::frontend::Stmt::Defer(e, _) => {
                if walk_frontend_expr(e, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            crate::frontend::Stmt::Drop(_, _) => {}
            _ => {}
        }
    }
    if let Some(tail) = &block.tail {
        if walk_frontend_expr(tail, self_name, guarded_depth, unconditional) {
            found = true;
        }
    }
    found
}

fn walk_frontend_expr(
    e: &crate::frontend::Expr,
    self_name: &str,
    guarded_depth: usize,
    unconditional: &mut bool,
) -> bool {
    match e {
        crate::frontend::Expr::Call { callee, args, .. } => {
            if let crate::frontend::Expr::Var(path) = &**callee {
                if path.last().map(|s| s == self_name).unwrap_or(false) && guarded_depth == 0 {
                    *unconditional = true;
                }
            }
            let mut found = false;
            if let crate::frontend::Expr::Var(path) = &**callee {
                if path.last().map(|s| s == self_name).unwrap_or(false) {
                    found = true;
                    if guarded_depth == 0 {
                        *unconditional = true;
                    }
                }
            }
            for a in args {
                if walk_frontend_expr(a, self_name, guarded_depth, unconditional) {
                    found = true;
                }
            }
            found
        }
        crate::frontend::Expr::If {
            then_blk, else_blk, ..
        } => {
            let mut found = false;
            if walk_frontend_calls(then_blk, self_name, guarded_depth + 1, unconditional) {
                found = true;
            }
            if let Some(eb) = else_blk {
                if walk_frontend_calls(eb, self_name, guarded_depth + 1, unconditional) {
                    found = true;
                }
            }
            found
        }
        crate::frontend::Expr::While { body, .. } => {
            walk_frontend_calls(body, self_name, guarded_depth + 1, unconditional)
        }
        crate::frontend::Expr::For { body, .. } => {
            walk_frontend_calls(body, self_name, guarded_depth + 1, unconditional)
        }
        crate::frontend::Expr::Match { arms, .. } => {
            let mut found = false;
            for arm in arms {
                match &arm.body {
                    crate::frontend::MatchArmBody::Expr(e) => {
                        if walk_frontend_expr(e, self_name, guarded_depth, unconditional) {
                            found = true;
                        }
                    }
                    crate::frontend::MatchArmBody::Block(b) => {
                        if walk_frontend_calls(b, self_name, guarded_depth, unconditional) {
                            found = true;
                        }
                    }
                }
            }
            found
        }
        crate::frontend::Expr::Binary { left, right, .. } => {
            walk_frontend_expr(left, self_name, guarded_depth, unconditional)
                || walk_frontend_expr(right, self_name, guarded_depth, unconditional)
        }
        crate::frontend::Expr::Unary { value, .. } => {
            walk_frontend_expr(value, self_name, guarded_depth, unconditional)
        }
        crate::frontend::Expr::Field(base, _, _) => {
            walk_frontend_expr(base, self_name, guarded_depth, unconditional)
        }
        crate::frontend::Expr::Index(base, idx, _) => {
            walk_frontend_expr(base, self_name, guarded_depth, unconditional)
                || walk_frontend_expr(idx, self_name, guarded_depth, unconditional)
        }
        crate::frontend::Expr::Try(v, _) => {
            walk_frontend_expr(v, self_name, guarded_depth, unconditional)
        }
        _ => false,
    }
}

/// S1-2 (09 plan): count `unsafe` blocks in a surface body.
fn count_unsafe(block: &Block, n: &mut usize) {
    for stmt in &block.stmts {
        match stmt {
            Stmt::Unsafe { body, .. } => {
                *n += 1;
                count_unsafe(body, n);
            }
            Stmt::If {
                then_block,
                else_block,
                ..
            } => {
                count_unsafe(then_block, n);
                if let Some(eb) = else_block {
                    count_unsafe(eb, n);
                }
            }
            Stmt::While { body, .. } => count_unsafe(body, n),
            Stmt::For { body, .. } => count_unsafe(body, n),
            Stmt::Region { body, .. } => count_unsafe(body, n),
            Stmt::Borrow { body, .. } => count_unsafe(body, n),
            _ => {}
        }
    }
}

/// S1-2 (09 plan): does the frontend body contain a loop (the WCET
/// heuristic)? The surface conv layer drops top-level While statements,
/// so the loop detection runs on the frontend AST.
fn body_has_frontend_loop(block: &crate::frontend::Block) -> bool {
    for stmt in &block.stmts {
        match stmt {
            crate::frontend::Stmt::BlockStmt(b, _) => {
                if body_has_frontend_loop(b) {
                    return true;
                }
            }
            crate::frontend::Stmt::Unsafe { body, .. } => {
                if body_has_frontend_loop(body) {
                    return true;
                }
            }
            crate::frontend::Stmt::Region { body, .. } => {
                if body_has_frontend_loop(body) {
                    return true;
                }
            }
            crate::frontend::Stmt::ComptimeBlock(b, _) => {
                if body_has_frontend_loop(b) {
                    return true;
                }
            }
            _ => {}
        }
    }
    if let Some(tail) = &block.tail {
        if matches!(
            tail.as_ref(),
            crate::frontend::Expr::While { .. } | crate::frontend::Expr::For { .. }
        ) {
            return true;
        }
    }
    false
}

pub fn check_source(src: &str, options: CheckOptions) -> CheckReport {
    // SD2 (REQ-033): E-LS-ATTR closed-set check — a pre-conv walk over the
    // frontend AST (same pattern as the C-1 cap pass below). Attrs on
    // non-module top items were previously parsed and dropped by the
    // frontend, so `#[repr(C)] struct …` was invisible; top_attrs now
    // carries them and any name outside the frozen builtin_attr closed
    // set is rejected (00 §5.10 / EBNF L172-177).
    // The closed attribute set — exactly the 28 names of EBNF v2.3
    // builtin_attr (L172-177); anything else is E-LS-ATTR.
    const CLOSED_ATTRS: [&str; 28] = [
        "repr",
        "align",
        "bitfield",
        "register",
        "nondet",
        "irq",
        "test",
        "prop",
        "trusted",
        "forbid",
        "boundary",
        "fault",
        "cap",
        "stack",
        "recursion",
        "no_mangle",
        "link_section",
        "used",
        "naked",
        "link",
        "bounds",
        "overflow",
        "fp",
        "must_release",
        "error_domain",
        "open",
        "sealed",
        "orphan",
    ];
    let mut attr_diags: Vec<Diagnostic> = Vec::new();
    // S1-1 (09 plan): per-function `#[stack(n)]` annotation presence
    // (the stack-bound pass below consumes it; attrs on fns are not
    // carried by conv, so collect them here from the frontend AST).
    // Also collected here: unconditional direct self-calls (the conv
    // layer flattens an if-expression tail into its then-value, so the
    // surface AST cannot distinguish a guarded call from a bare one -
    // the frontend Expr::If boundary can).
    let mut stack_annotated: BTreeMap<String, bool> = BTreeMap::new();
    let mut unconditional_self: BTreeMap<String, bool> = BTreeMap::new();
    // S1-2 (09 plan): `#[trusted(...)]` / `#[nondet]` annotation presence
    // (attrs on fns are not carried by conv).
    let mut trusted_annotated: BTreeMap<String, bool> = BTreeMap::new();
    let mut nondet_annotated: BTreeSet<String> = BTreeSet::new();
    let mut recursive_fns: BTreeSet<String> = BTreeSet::new();
    let mut loop_fns: BTreeSet<String> = BTreeSet::new();
    if let Ok(fprog) = crate::frontend::parse(src) {
        for item in &fprog.items {
            if let crate::frontend::Item::Fn(f) = item {
                stack_annotated.insert(f.name.clone(), f.attrs.iter().any(|a| a.name == "stack"));
                trusted_annotated
                    .insert(f.name.clone(), f.attrs.iter().any(|a| a.name == "trusted"));
                if f.attrs.iter().any(|a| a.name == "nondet") {
                    nondet_annotated.insert(f.name.clone());
                }
                let mut unconditional = false;
                let recursive = walk_frontend_calls(&f.body, &f.name, 0, &mut unconditional);
                unconditional_self.insert(f.name.clone(), unconditional);
                if recursive {
                    recursive_fns.insert(f.name.clone());
                }
                if body_has_frontend_loop(&f.body) {
                    loop_fns.insert(f.name.clone());
                }
            }
        }
        for (idx, attrs) in fprog.top_attrs.iter().enumerate() {
            // Module attrs stay in the C-1 domain (knob semantics); the
            // closed-set face would double-report them here.
            if matches!(
                fprog.items.get(idx),
                Some(crate::frontend::Item::Module { .. })
            ) {
                continue;
            }
            for attr in attrs {
                if !CLOSED_ATTRS.contains(&attr.name.as_str()) {
                    attr_diags.push(Diagnostic {
                        code: "E-LS-ATTR",
                        span: Span::new(attr.span.start, attr.span.end),
                        message: format!(
                            "unknown attribute `#[{}]` (not in the closed builtin_attr set)",
                            attr.name
                        ),
                        fixit: Some(
                            "remove the attribute or use a closed-set name (builtin_attr)"
                                .to_string(),
                        ),
                    });
                }
                // S1-1 (REQ-012): `#[repr(...)]` arg validation — the
                // frozen repr vocabulary is C / packed / align; anything
                // else is a layout/ABI mismatch (E-LS-LAYOUT).
                if attr.name == "repr" {
                    if let crate::frontend::AttrKind::Paren(args) = &attr.kind {
                        for arg in args {
                            let known = match &arg.value {
                                crate::frontend::AttrArgValue::Ty(crate::frontend::Ty::Path {
                                    segments,
                                    ..
                                }) => segments
                                    .last()
                                    .map(|s| s == "C" || s == "packed" || s == "align")
                                    .unwrap_or(false),
                                crate::frontend::AttrArgValue::Expr(
                                    crate::frontend::Expr::Var(path),
                                ) => path
                                    .last()
                                    .map(|s| s == "C" || s == "packed" || s == "align")
                                    .unwrap_or(false),
                                _ => false,
                            };
                            if !known {
                                attr_diags.push(Diagnostic {
                                    code: "E-LS-LAYOUT",
                                    span: Span::new(arg.span.start, arg.span.end),
                                    message: format!(
                                        "unknown `#[repr]` argument (frozen vocabulary: C / packed / align)"
                                    ),
                                    fixit: Some(
                                        "use `#[repr(C)]`, `#[repr(packed)]` or `#[repr(align)]`".to_string(),
                                    ),
                                });
                            }
                        }
                    }
                }
            }
        }
    }
    // C-1: module cap machine check. The frontend parses the module's
    // attributes; they are loaded into a ModuleTree (caps / forbid /
    // knobs), and validate() diagnostics join the report (they used to
    // be computed and dropped — the C-1 stub fixed 2026-12-06).
    let mut cap_diags: Vec<Diagnostic> = Vec::new();
    if let Ok(fprog) = crate::frontend::parse(src) {
        let mut tree = crate::cap_context::ModuleTree::new();
        let mut last_module_span = Span::new(0, 0);
        for item in &fprog.items {
            if let crate::frontend::Item::Module { path, attrs, span } = item {
                let mut module = crate::cap_context::Module::new(path.join("."));
                load_module_attrs(attrs, &mut module);
                tree.add(module);
                last_module_span = Span::new(span.start, span.end);
            }
        }
        for d in tree.validate() {
            let fixit = match d.code {
                "E-LS-CAP" => Some("fix the Mmio range so that lo <= hi".to_string()),
                "E-LS-CAPCTX" => Some(
                    "remove the conflicting declaration (forbid(unsafe) vs cap(Unsafe))"
                        .to_string(),
                ),
                "E-LS-DIAL" => {
                    Some("remove the loosening knob; a child module may only tighten".to_string())
                }
                _ => None,
            };
            cap_diags.push(Diagnostic {
                code: d.code,
                span: last_module_span,
                message: d.message,
                fixit,
            });
        }
    }
    let program = match parse(src) {
        Ok(p) => p,
        Err(d) => {
            let mut checker = Checker::new(options.clone());
            checker.diagnostics.push(d);
            checker.diagnostics.extend(cap_diags);
            checker.diagnostics.extend(attr_diags);
            return checker.finish(0);
        }
    };
    let mut checker = Checker::new(options.clone());
    checker.check_program(&program);
    checker.diagnostics.extend(cap_diags);
    checker.diagnostics.extend(attr_diags);
    let mut report = checker.finish(program.functions.len());
    // S1-1 (09 plan): profile / layout / bounds static passes (REQ-012/
    // REQ-014/REQ-015/REQ-024/REQ-026/REQ-101/REQ-106). Errors join
    // report.diagnostics; warnings join report.warnings (never flip rc).
    {
        // (a) REQ-026: module error-domain size — an enum with more
        // than 64 variants exceeds the budget (merge / Other(u16)).
        for e in &program.enums {
            if e.variants.len() > 64 {
                report.diagnostics.push(Diagnostic {
                    code: "E-LS-ERROR-SIZE",
                    span: e.span,
                    message: format!(
                        "enum `{}` has {} variants (budget 64) - merge or use Other(u16)",
                        e.name,
                        e.variants.len()
                    ),
                    fixit: Some("merge variants or fall back to Other(u16)".to_string()),
                });
            }
        }
        // (b) REQ-024: monomorphization volume heuristic — a generic
        // function called from many distinct sites monomorphizes many
        // copies; v0 counts call sites (type inference resolves the
        // instantiation) and reports beyond 12 (use dyn / split).
        let generic_names: BTreeSet<String> = program
            .functions
            .iter()
            .filter(|f| !f.generics.is_empty())
            .map(|f| f.name.clone())
            .collect();
        let mut call_counts: BTreeMap<String, usize> = BTreeMap::new();
        for f in &program.functions {
            walk_calls(&f.body, &mut |callee| {
                if let Some(c) = callee {
                    if generic_names.contains(c) {
                        *call_counts.entry(c.to_string()).or_insert(0) += 1;
                    }
                }
            });
        }
        for (name, n) in &call_counts {
            if *n > 12 {
                report.warnings.push(Diagnostic {
                    code: "E-LS-MONO-SIZE",
                    span: Span::new(0, 0),
                    message: format!(
                        "generic function `{}` is called from {} sites - monomorphization volume budget exceeded",
                        name, n
                    ),
                    fixit: Some(
                        "use dyn / split the generic function".to_string(),
                    ),
                });
            }
        }
        // (d) REQ-027: trusted closure (trust.md ﾧ1, failure-closed).
        // A `#[trusted(...)]`-annotated function needs a matching
        // trusted.lock entry whose content_hash == fnv1a64(src). Missing
        // entry / hash mismatch / no lock resolved => E-LS-TRUST.
        if let Some(trusted_fn) = program
            .functions
            .iter()
            .find(|f| trusted_annotated.get(&f.name).copied().unwrap_or(false))
        {
            let lock_src = match &options.trusted_lock_path {
                Some(p) => {
                    let s = std::fs::read_to_string(p).unwrap_or_default();
                    let entries = crate::trust::parse_lock(&s);
                    let revoked = crate::trust::parse_revoked(&s);
                    (entries, revoked)
                }
                None => (Vec::new(), Vec::new()),
            };
            if let Some(problem) = crate::trust::verify(&lock_src.0, &lock_src.1, "main", &trusted_fn.name, src) {
                report.diagnostics.push(Diagnostic {
                    code: "E-LS-TRUST",
                    span: trusted_fn.span,
                    message: problem,
                    fixit: Some(
                        "refresh trusted.lock (content_hash must match the source) or remove the annotation".to_string(),
                    ),
                });
            }
        }
        // (e) REQ-036: implicit nondeterminism - a hardware-effect
        // function (Hw/Dma/Irq) without `#[nondet]` is implicitly
        // nondeterministic (00 ﾧ1211: time/random/hardware must be
        // marked + effects explicit).
        for f in &program.functions {
            let hw = f
                .effects
                .iter()
                .any(|e| e == "Hw" || e == "Dma" || e == "Irq");
            if hw && !nondet_annotated.contains(&f.name) {
                report.warnings.push(Diagnostic {
                    code: "W-LS-NONDET",
                    span: f.span,
                    message: format!(
                        "function `{}` has hardware effects but no `#[nondet]` marking (implicit nondeterminism)",
                        f.name
                    ),
                    fixit: Some("mark the function `#[nondet]` or declare the effect".to_string()),
                });
            }
        }
        // (f) REQ-037: unsafe density (00 ﾧ1518: CI counts unsafe
        // primitive kinds first, density second). v0: unsafe blocks /
        // functions over 25% of the module.
        let mut unsafe_blocks = 0usize;
        for f in &program.functions {
            count_unsafe(&f.body, &mut unsafe_blocks);
        }
        // v0: density is meaningless on tiny modules - the budget
        // applies from 4 functions up (small pilot modules exempt).
        if program.functions.len() >= 4 && unsafe_blocks * 4 > program.functions.len() {
            report.warnings.push(Diagnostic {
                code: "W-LS-UNSAFE-DENSITY",
                span: Span::new(0, 0),
                message: format!(
                    "unsafe density over threshold: {} unsafe blocks in {} functions (v0 budget 25%)",
                    unsafe_blocks, program.functions.len()
                ),
                fixit: Some("review the unsafe area / refactor".to_string()),
            });
        }
        // (g) REQ-040: WCET face (00 ﾧ1245: MMIO volatile counts +
        // interrupt-masked intervals). v0 heuristic: a hardware-effect
        // function containing a loop - the worst-case bound is not
        // statically computable; the co-occurrence warns.
        for f in &program.functions {
            let hw = f
                .effects
                .iter()
                .any(|e| e == "Hw" || e == "Dma" || e == "Irq");
            if hw && loop_fns.contains(&f.name) {
                report.warnings.push(Diagnostic {
                    code: "W-LS-WCET",
                    span: f.span,
                    message: format!(
                        "function `{}` combines hardware effects with a loop - worst-case bound not statically computable",
                        f.name
                    ),
                    fixit: Some("shorten the critical section / split the function".to_string()),
                });
            }
        }
        // (c) REQ-015/REQ-106: stack-bound recursion face (agent
        // profile; kernel recursion is already E-LS-RECURSION). A
        // recursive function without #[stack(n)] gets W-LS-STACK
        // (bound not statically declared); an annotated function whose
        // self-call is unconditional (a direct statement-level call,
        // not under an if/while guard) exceeds any finite bound =>
        // E-LS-STACK.
        if program.profile_agent {
            for f in &program.functions {
                let annotated = stack_annotated.get(&f.name).copied().unwrap_or(false);
                let recursive = recursive_fns.contains(&f.name);
                if recursive && !annotated {
                    report.warnings.push(Diagnostic {
                        code: "W-LS-STACK",
                        span: f.span,
                        message: format!(
                            "function `{}` is recursive but has no `#[stack(n)]` bound",
                            f.name
                        ),
                        fixit: Some("declare `#[stack(n)]` or convert to iteration".to_string()),
                    });
                } else if recursive && annotated {
                    // Unconditional self-call: computed on the frontend
                    // AST (the conv layer flattens if-expression tails,
                    // so the surface AST cannot see the guard boundary).
                    if *unconditional_self.get(&f.name).unwrap_or(&false) {
                        report.diagnostics.push(Diagnostic {
                            code: "E-LS-STACK",
                            span: f.span,
                            message: format!(
                                "function `{}` has an unconditional self-call - any finite `#[stack(n)]` bound is exceeded",
                                f.name
                            ),
                            fixit: Some(
                                "convert to iteration / add a terminating guard".to_string(),
                            ),
                        });
                    }
                }
            }
        }
    }
    // SD2 (REQ-039): LS-P17 refusal surfacing — when an error's fix-it
    // parses into a structured FixIt that validate() REJECTS (the only
    // rejected class today: WrapUnsafe — a fix that would introduce
    // `unsafe`), the auto-fix is dropped from the machine-applicable set
    // and the refusal is reported as W-LS-FIXIT-UNSAFE (warnings never
    // flip rc).
    for d in report.diagnostics.clone() {
        let sd = crate::diagnostics::StructuredDiagnostic::from_diagnostic(&d);
        if let Some(fi) = sd.fixit {
            if fi.validate().is_err() {
                report.warnings.push(Diagnostic {
                    code: "W-LS-FIXIT-UNSAFE",
                    span: d.span,
                    message: format!(
                        "auto-fix for {} was refused: it would introduce `unsafe` (LS-P17); handle manually",
                        d.code
                    ),
                    fixit: None,
                });
            }
        }
    }
    // SP3: diagnostic budget truncation
    let budget = crate::diagnostics::DiagnosticBudget {
        max_diagnostics: options.max_diagnostics,
        reported: report.diagnostics.len(),
    };
    if budget.truncated(report.diagnostics.len()) {
        report.diagnostics.truncate(options.max_diagnostics);
    }
    report
}

pub fn parse_source(src: &str) -> Result<(), Diagnostic> {
    parse(src).map(|_| ())
}

/// 1-based line/column for a byte offset (Unicode scalar columns).
pub fn line_col(src: &str, offset: usize) -> (usize, usize) {
    let offset = offset.min(src.len());
    let mut line = 1;
    let mut col = 1;
    for ch in src[..offset].chars() {
        if ch == '\n' {
            line += 1;
            col = 1;
        } else {
            col += 1;
        }
    }
    (line, col)
}

// ---------------------------------------------------------------------------
// Lexer
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, PartialEq)]
enum TokKind {
    Ident(String),
    Int(i64),
    Str(String),
    Punct(String),
    Eof,
}

#[derive(Clone, Debug)]
struct Token {
    kind: TokKind,
    span: Span,
}

fn lex(src: &str) -> Result<Vec<Token>, Diagnostic> {
    let bytes = src.as_bytes();
    let mut i = 0;
    let mut out = Vec::new();
    while i < bytes.len() {
        let ch = src[i..].chars().next().unwrap();
        if ch.is_whitespace() {
            i += ch.len_utf8();
            continue;
        }
        if ch == '/' && bytes.get(i + 1) == Some(&b'/') {
            i += 2;
            while i < bytes.len() && bytes[i] != b'\n' {
                i += 1;
            }
            continue;
        }
        if ch == '/' && bytes.get(i + 1) == Some(&b'*') {
            let start = i;
            i += 2;
            let mut depth = 1;
            while i < bytes.len() && depth > 0 {
                if bytes[i] == b'/' && bytes.get(i + 1) == Some(&b'*') {
                    depth += 1;
                    i += 2;
                } else if bytes[i] == b'*' && bytes.get(i + 1) == Some(&b'/') {
                    depth -= 1;
                    i += 2;
                } else {
                    i += 1;
                }
            }
            if depth > 0 {
                return Err(err("E-LS-PARSE", start, i, "unterminated block comment"));
            }
            continue;
        }
        let start = i;
        if ch.is_ascii_digit() {
            i += 1;
            while i < bytes.len() && bytes[i].is_ascii_digit() {
                i += 1;
            }
            if i < bytes.len() && (bytes[i].is_ascii_alphabetic() || bytes[i] == b'_') {
                return Err(err(
                    "E-LS-PARSE",
                    start,
                    i,
                    "invalid integer literal suffix",
                ));
            }
            let text = &src[start..i];
            let value = text.parse::<i64>().map_err(|_| {
                err(
                    "E-LS-PARSE",
                    start,
                    i,
                    format!("integer literal out of range: {}", text),
                )
            })?;
            out.push(Token {
                kind: TokKind::Int(value),
                span: Span::new(start, i),
            });
            continue;
        }
        if ch == '"' {
            i += 1;
            let mut value = String::new();
            let mut closed = false;
            while i < bytes.len() {
                let c = src[i..].chars().next().unwrap();
                if c == '"' {
                    i += 1;
                    closed = true;
                    break;
                }
                if c == '\\' {
                    i += 1;
                    if i >= bytes.len() {
                        break;
                    }
                    let esc = src[i..].chars().next().unwrap();
                    i += esc.len_utf8();
                    match esc {
                        'n' => value.push('\n'),
                        't' => value.push('\t'),
                        'r' => value.push('\r'),
                        '0' => value.push('\0'),
                        '\\' => value.push('\\'),
                        '"' => value.push('"'),
                        'u' => {
                            if i >= bytes.len() || bytes[i] != b'{' {
                                return Err(err("E-LS-PARSE", start, i, "expected `{` after \\u"));
                            }
                            i += 1;
                            let hex_start = i;
                            while i < bytes.len() && bytes[i] != b'}' {
                                i += 1;
                            }
                            if i >= bytes.len() {
                                return Err(err("E-LS-PARSE", start, i, "unterminated \\u escape"));
                            }
                            let hex = &src[hex_start..i];
                            i += 1;
                            let cp = u32::from_str_radix(hex, 16).map_err(|_| {
                                err("E-LS-PARSE", hex_start, i, "invalid \\u escape")
                            })?;
                            let c = char::from_u32(cp).ok_or_else(|| {
                                err("E-LS-PARSE", hex_start, i, "invalid Unicode scalar")
                            })?;
                            value.push(c);
                        }
                        other => {
                            return Err(err(
                                "E-LS-PARSE",
                                i - other.len_utf8(),
                                i,
                                format!("unknown escape `\\{}`", other),
                            ))
                        }
                    }
                    continue;
                }
                if c == '\n' {
                    return Err(err("E-LS-PARSE", start, i, "newline in string literal"));
                }
                value.push(c);
                i += c.len_utf8();
            }
            if !closed {
                return Err(err("E-LS-PARSE", start, i, "unterminated string literal"));
            }
            out.push(Token {
                kind: TokKind::Str(value),
                span: Span::new(start, i),
            });
            continue;
        }
        if ch == '_' || ch.is_alphabetic() {
            i += ch.len_utf8();
            while i < bytes.len() {
                let c = src[i..].chars().next().unwrap();
                if c == '_' || c.is_alphanumeric() {
                    i += c.len_utf8();
                } else {
                    break;
                }
            }
            out.push(Token {
                kind: TokKind::Ident(src[start..i].to_string()),
                span: Span::new(start, i),
            });
            continue;
        }
        // Both bytes must be ASCII — slicing src[i..i+2] inside a
        // multi-byte scalar (BOM) panics at a non-char boundary
        // (same class as the frontend lexer fixed 2026-12-06).
        let two = if i + 1 < bytes.len() && bytes[i].is_ascii() && bytes[i + 1].is_ascii() {
            Some(&src[i..i + 2])
        } else {
            None
        };
        if let Some(p) = two {
            if matches!(
                p,
                "->" | "==" | "!=" | "<=" | ">=" | "&&" | "||" | "+=" | "-=" | "*=" | "/=" | "%="
            ) {
                i += 2;
                out.push(Token {
                    kind: TokKind::Punct(p.to_string()),
                    span: Span::new(start, i),
                });
                continue;
            }
        }
        if "(){}[],:;.+-*/%<>=!?&|".contains(ch) {
            i += ch.len_utf8();
            out.push(Token {
                kind: TokKind::Punct(ch.to_string()),
                span: Span::new(start, i),
            });
            continue;
        }
        return Err(err(
            "E-LS-PARSE",
            start,
            i + ch.len_utf8(),
            format!("unexpected character U+{:04X} `{}`", ch as u32, ch),
        ));
    }
    out.push(Token {
        kind: TokKind::Eof,
        span: Span::new(src.len(), src.len()),
    });
    Ok(out)
}

/// S1-4 (09 plan): the ﾧ6.4 fix-it hint table - one hint per
/// registered diagnostic code (diagnostics.md / bls.md rows).
/// `err()` looks this up and attaches the hint automatically, so
/// every emitted code carries its ﾧ6.4 fix-it (LS-P12/LS-P17:
/// common errors carry at least one fix-it).
static FIXIT_HINTS: &[(&str, &str)] = &[
    ("E-LS-REGION-ESCAPE", "改 `val`/复制/改 `Alloc[Heap]`"),
    ("E-LS-ALIAS", "缩短借用/改 `val`/`cell`"),
    ("E-LS-ESCAPE", "提升 region/复制"),
    ("E-LS-RACE", "改 `iso`/`val`/`shared`"),
    ("E-LS-CAP", "补 `Cap[...]`/缩小范围"),
    ("E-LS-UNSAFE", "包 `unsafe`"),
    ("E-LS-INIT", "初始化/`MaybeUninit`"),
    ("E-LS-MOVE", "复制/重排/改 `iso`"),
    ("E-LS-MODE", "改 `val`/复制/返回所有权值"),
    ("E-LS-UNIQ", "`recover`/复制"),
    ("E-LS-DROP", "显式 `release`"),
    ("E-LS-EFFECT", "补 `eff(...)`"),
    ("E-LS-LAYOUT", "改 `#[repr]`"),
    ("E-LS-ABI", "改 `extern \"C\"` 签名/ABI 字符串"),
    ("E-LS-BOUNDS", "加长度检查/契约"),
    ("E-LS-OVERFLOW", "`wrapping_*`/`checked_*`"),
    ("E-LS-RECURSION", "改迭代/展开"),
    ("E-LS-COMPTIME", "结构化递归/移出运行时"),
    ("E-LS-PROV", "补契约/`Witness`"),
    ("E-LS-IRQ", "调整 rank/移出 ISR"),
    ("E-LS-MATCH", "补分支/改模式"),
    ("E-LS-FOR", "换迭代协议对象/改索引遍历"),
    ("E-LS-TYPE", "修正注解或实参类型"),
    ("E-LS-UNBOUND", "先声明或修正名称"),
    ("E-LS-UNKNOWN-TYPE", "改用已定义类型或先定义"),
    ("E-LS-UNKNOWN-FIELD", "修正字段名或补字段"),
    ("E-LS-TRAIT", "使用已知 bound"),
    ("E-LS-REGION", "内层 region 改名"),
    ("E-LS-QUESTION", "修正传播链或返回类型"),
    ("E-LS-INFER", "补类型注解或推断上下文"),
    ("E-LS-ALLOC", "降低容量或调整 `--arena-budget`"),
    ("E-LS-PARSE", "修正语法"),
    ("E-LS-SLICE", "修正边界/延长生命周期"),
    ("E-LS-ARITY", "修正实参/签名"),
    ("E-LS-DUP", "改名/合并"),
    ("E-LS-BUFFER-CAP", "扩容 / `push` 前检查 `len < cap`"),
    ("E-LS-MONO-SIZE", "用 `dyn`/拆分泛型"),
    ("E-LS-STATIC", "改 `val`/`shared`/`cell`"),
    ("E-LS-ERROR-SIZE", "合并/`Other(u16)`"),
    ("E-LS-TRUST", "补审计元数据/重新审计"),
    ("E-LS-PROFILE", "改依赖/加 `#[boundary]`"),
    ("E-LS-COHERENCE", "用 newtype/本地 trait/`#[sealed]`"),
    ("E-LS-LEAK", "加 `defer`/显式 `release`"),
    ("E-LS-STACK", "降低 bound/改显式栈"),
    ("E-LS-CAPCTX", "收紧 `#[cap]`/显式参数"),
    ("E-LS-ATTR", "删除属性或改用封闭集内的属性"),
    ("E-LS-DIAL", "补 `requires`/CI 证据"),
    ("W-LS-STACK", "改迭代/加 `#[stack(n)]`"),
    ("W-LS-UNSAFE-DENSITY", "审查/重构"),
    ("W-LS-NONDET", "标 `#[nondet]`"),
    ("W-LS-OVERFLOW", "`checked_*`"),
    ("W-LS-FIXIT-UNSAFE", "人工处理"),
    ("W-LS-WCET", "缩短临界区/拆分函数"),
    ("E-LS-UNSUPPORTED", "改用 B-LS 子集 / 等待实现"),
    ("E-LS-MAIN", "修正 `main` 签名"),
    (
        "E-LS-NO-IMPL",
        "为该类型写 `impl Eq/Ord/Add for T`（R3.6 两行机读：位置 + fix-it）",
    ),
];

fn err(code: &'static str, start: usize, end: usize, msg: impl Into<String>) -> Diagnostic {
    let fixit = FIXIT_HINTS
        .iter()
        .find(|(c, _)| *c == code)
        .map(|(_, h)| h.to_string());
    Diagnostic {
        code,
        span: Span::new(start, end),
        message: msg.into(),
        fixit,
    }
}

fn err_fix(
    code: &'static str,
    start: usize,
    end: usize,
    msg: impl Into<String>,
    fixit: impl Into<String>,
) -> Diagnostic {
    Diagnostic {
        code,
        span: Span::new(start, end),
        message: msg.into(),
        fixit: Some(fixit.into()),
    }
}

// ---------------------------------------------------------------------------
// AST
// ---------------------------------------------------------------------------

#[derive(Clone, Debug)]
struct Program {
    structs: Vec<StructDef>,
    enums: Vec<EnumDef>,
    functions: Vec<FnDef>,
    statics: Vec<StaticDef>,
    consts: Vec<ConstDef>,
    externs: Vec<ExternDef>,
    /// A-11 (s0-prime-review #11): true when the file declares
    /// `profile kernel;` — the kernel profile forbids implicit drops.
    profile_kernel: bool,
    /// S1-1 (09 plan): true when the file declares `profile agent;`
    /// — the agent profile checks integer overflow statically
    /// (E-LS-OVERFLOW / W-LS-OVERFLOW, UB-6).
    profile_agent: bool,
}

#[derive(Clone, Debug)]
struct ExternDef {
    name: String,
    abi: String,
    params: Vec<ParamDef>,
    ret: Option<Ty>,
    span: Span,
}

#[derive(Clone, Debug)]
struct ParamDef {
    mode: ParamMode,
    name: String,
    ty: Ty,
    span: Span,
}

#[derive(Clone, Debug)]
struct ConstDef {
    name: String,
    ty: Ty,
    init: Expr,
    span: Span,
}

#[derive(Clone, Debug)]
struct StaticDef {
    name: String,
    ty: Ty,
    init: Expr,
    span: Span,
}

#[derive(Clone, Debug)]
struct GenericParam {
    name: String,
    bounds: Vec<String>,
    span: Span,
}

#[derive(Clone, Debug)]
struct StructDef {
    name: String,
    generics: Vec<GenericParam>,
    fields: Vec<(String, Ty, Span)>,
    span: Span,
}

#[derive(Clone, Debug)]
struct EnumDef {
    name: String,
    generics: Vec<GenericParam>,
    variants: Vec<VariantDef>,
    span: Span,
}

#[derive(Clone, Debug)]
struct VariantDef {
    name: String,
    payload: Vec<Ty>,
    span: Span,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum ParamMode {
    Owned,
    Val,
    Ref,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Hash)]
enum ModeTag {
    Boxed,
    Iso,
    Val,
    Ref,
    Shared,
    Atom,
    Raw,
}

impl fmt::Display for ModeTag {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            ModeTag::Boxed => "box",
            ModeTag::Iso => "iso",
            ModeTag::Val => "val",
            ModeTag::Ref => "ref",
            ModeTag::Shared => "shared",
            ModeTag::Atom => "atom",
            ModeTag::Raw => "rawptr",
        })
    }
}

#[derive(Clone, Debug)]
struct FnDef {
    name: String,
    generics: Vec<GenericParam>,
    params: Vec<ParamDef>,
    ret: Ty,
    effects: Vec<String>,
    /// SD5 (08 s1): ISR declaration level from #[irq(level = N)];
    /// None = ordinary function.
    isr_level: Option<u64>,
    requires: Vec<Expr>,
    ensures: Vec<Expr>,
    body: Block,
    span: Span,
}

#[derive(Clone, Debug)]
struct Block {
    stmts: Vec<Stmt>,
    span: Span,
}

#[derive(Clone, Debug)]
enum Stmt {
    Let {
        name: String,
        ann: Option<Ty>,
        init: Option<Expr>,
        span: Span,
    },
    Region {
        name: String,
        body: Block,
        span: Span,
    },
    Return {
        value: Option<Expr>,
        span: Span,
    },
    If {
        cond: Expr,
        then_block: Block,
        else_block: Option<Block>,
        span: Span,
    },
    While {
        cond: Expr,
        body: Block,
        span: Span,
    },
    For {
        pattern: String,
        iterable: Expr,
        body: Block,
        span: Span,
    },
    Comptime {
        body: Block,
        span: Span,
    },
    Drop {
        value: Expr,
        span: Span,
    },
    Borrow {
        mutable: bool,
        place: Expr,
        alias: String,
        body: Block,
        span: Span,
    },
    Assign {
        place: Expr,
        op: String,
        value: Expr,
        span: Span,
    },
    Unsafe {
        body: Block,
        span: Span,
    },
    /// F1 (14-plan G0 ledger, the E9-registered checker defect):
    /// loop-control statements. Legacy previously parsed `break;`/
    /// `continue;` as identifiers (dying as E-LS-UNBOUND at name
    /// resolution inside every legacy-parsed loop body); now they are
    /// first-class statements and the checker validates loop
    /// membership (While/For bodies run at loop_depth+1).
    Break(Span),
    Continue(Span),
    Expr(Expr),
}

#[derive(Clone, Debug)]
struct Expr {
    kind: ExprKind,
    span: Span,
}

#[derive(Clone, Debug)]
#[allow(dead_code)]
enum ExprKind {
    Int(i64),
    Bool(bool),
    Str(String),
    Var(String),
    Field(Box<Expr>, String),
    Call {
        callee: Box<Expr>,
        type_args: Vec<Ty>,
        args: Vec<Expr>,
    },
    Unary {
        op: String,
        value: Box<Expr>,
    },
    Binary {
        op: String,
        left: Box<Expr>,
        right: Box<Expr>,
    },
    Try(Box<Expr>),
    Index {
        base: Box<Expr>,
        index: Box<Expr>,
    },
    StructLit {
        mode: Option<ModeTag>,
        name: String,
        fields: Vec<(String, Expr)>,
    },
    Freeze(Box<Expr>),
    Spawn(Box<Expr>),
    Move(Box<Expr>),
    /// SD2 (REQ-020): `match` was previously dropped by the conv layer
    /// (`_ => Int(0)` placeholder — never visible to the Checker), which
    /// is exactly why E-LS-MATCH stayed spec-only. The arm bodies surface
    /// as blocks; exhaustiveness is checked for program-declared enums
    /// only (built-in parametric enums like Option/Result defer to S1).
    Match {
        scrutinee: Box<Expr>,
        arms: Vec<SurfaceArm>,
    },
    /// E5: Range expression (lo..hi) — for loop iterable
    Range(Box<Expr>, Box<Expr>),
    /// E9-fix (array value face): the array literal `[a, b, c]` —
    /// previously dropped by the conv layer's `Int(0)` catch-all, so
    /// the checker saw the literal as an Int (the annotated-literal
    /// `E-LS-TYPE` misfire: `let p: Array[Int, 4] = [1,2,3,4];` was
    /// rejected with "initializer `Int`").
    Array(Vec<Expr>),
}

/// SD2 (REQ-020): surface-level match arm (pattern fidelity kept minimal:
/// variant path, wildcard, opaque literal — enough for the exhaustiveness
/// face; the value-unification face is S1 scope).
#[derive(Clone, Debug)]
struct SurfaceArm {
    pattern: SurfacePattern,
    body: Block,
}

#[derive(Clone, Debug)]
enum SurfacePattern {
    Wildcard,
    Variant { ty: String, name: String, args: Vec<SurfacePattern> },
    Opaque,
}

#[derive(Clone, Debug, Eq, PartialEq, Hash)]
enum Ty {
    Unit,
    Int,
    U8,
    Bool,
    Str,
    Slice(Box<Ty>),
    Buffer(Box<Ty>),
    Option(Box<Ty>),
    Result(Box<Ty>, Box<Ty>),
    Named(String, Vec<Ty>),
    Mode(ModeTag, Box<Ty>),
    Atomic(Box<Ty>),
    Array(Box<Ty>, u32),
    Lock(Box<Ty>, u32),
    Guard(Box<Ty>, u32),
    Const(u32),
    JoinHandle,
    Param(String),
    Var(u32),
    Error,
}

impl fmt::Display for Ty {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Ty::Unit => f.write_str("Unit"),
            Ty::Int => f.write_str("Int"),
            Ty::U8 => f.write_str("U8"),
            Ty::Bool => f.write_str("Bool"),
            Ty::Str => f.write_str("Str"),
            Ty::Slice(t) => write!(f, "Slice[{}]", t),
            Ty::Buffer(t) => write!(f, "Buffer[{}]", t),
            Ty::Option(t) => write!(f, "Option[{}]", t),
            Ty::Result(t, e) => write!(f, "Result[{}, {}]", t, e),
            Ty::Named(n, args) => {
                if args.is_empty() {
                    f.write_str(n)
                } else {
                    write!(
                        f,
                        "{}[{}]",
                        n,
                        args.iter()
                            .map(|t| t.to_string())
                            .collect::<Vec<_>>()
                            .join(", ")
                    )
                }
            }
            Ty::Mode(m, t) => write!(f, "{}[{}]", m, t),
            Ty::Atomic(t) => write!(f, "Atomic[{}]", t),
            Ty::Array(t, n) => write!(f, "Array[{}, {}]", t, n),
            Ty::Lock(t, r) => write!(f, "Lock[{}, {}]", t, r),
            Ty::Guard(t, r) => write!(f, "Guard[{}, {}]", t, r),
            Ty::Const(n) => write!(f, "{}", n),
            Ty::JoinHandle => f.write_str("JoinHandle"),
            Ty::Param(n) => f.write_str(n),
            Ty::Var(v) => write!(f, "?{}", v),
            Ty::Error => f.write_str("<error>"),
        }
    }
}

// ---------------------------------------------------------------------------
// Parser
// ---------------------------------------------------------------------------

#[allow(dead_code)]
struct Parser<'a> {
    src: &'a str,
    toks: Vec<Token>,
    pos: usize,
    type_params: Vec<String>,
    // `if x { ... }` must not parse `x { ... }` as a struct literal.
    struct_lit_ok: bool,
}

// ---------------------------------------------------------------------------
// Parser — SP1: frontend (EBNF v2.3) first, fallback to legacy parser
// ---------------------------------------------------------------------------

fn conv_span(s: crate::frontend::Span) -> Span {
    Span::new(s.start, s.end)
}

fn conv_ty(t: &crate::frontend::Ty) -> Ty {
    match t {
        crate::frontend::Ty::Mode(kind, inner) => {
            let tag = match kind {
                crate::frontend::ModeKind::Val => ModeTag::Val,
                crate::frontend::ModeKind::Ref => ModeTag::Ref,
                crate::frontend::ModeKind::Box => ModeTag::Boxed,
                crate::frontend::ModeKind::Iso => ModeTag::Iso,
                crate::frontend::ModeKind::Shared => ModeTag::Shared,
                crate::frontend::ModeKind::RawPtr => ModeTag::Raw,
                crate::frontend::ModeKind::Atom => ModeTag::Atom,
                crate::frontend::ModeKind::Uniq => ModeTag::Iso,
                crate::frontend::ModeKind::Frozen => ModeTag::Val,
            };
            Ty::Mode(tag, Box::new(conv_ty(inner)))
        }
        crate::frontend::Ty::Tuple(tys) => {
            if tys.is_empty() {
                Ty::Unit
            } else {
                Ty::Named("Tuple".to_string(), tys.iter().map(conv_ty).collect())
            }
        }
        crate::frontend::Ty::Fn { params, ret, .. } => {
            let mut args: Vec<Ty> = params.iter().map(conv_ty).collect();
            args.push(conv_ty(ret));
            Ty::Named("Fn".to_string(), args)
        }
        crate::frontend::Ty::Path { segments, args } => {
            let name = segments.join(".");
            // Collect type args and int args separately
            let mut tys: Vec<Ty> = Vec::new();
            let mut int_args: Vec<i64> = Vec::new();
            for a in args {
                match a {
                    crate::frontend::TyArg::Ty(t) => tys.push(conv_ty(t)),
                    crate::frontend::TyArg::Int(n) => int_args.push(*n),
                    _ => {}
                }
            }
            match name.as_str() {
                // SD2: scalar type fidelity on the frontend/conv path. The
                // legacy-native parser carries this table (parse ty, L1654+);
                // conv used to fall through to Ty::Named("Int"), which Display's
                // as `Int` but satisfies() rejects — every file that reaches
                // the conv path (any construct the legacy parser lacks, e.g.
                // `match`) got phantom TRAIT/TYPE errors on scalar annotations.
                "Unit" if tys.is_empty() => Ty::Unit,
                "Int" if tys.is_empty() => Ty::Int,
                "U8" if tys.is_empty() => Ty::U8,
                "Bool" if tys.is_empty() => Ty::Bool,
                "Str" if tys.is_empty() => Ty::Str,
                "Array" if tys.len() == 1 && int_args.len() == 1 => {
                    Ty::Array(Box::new(tys[0].clone()), int_args[0] as u32)
                }
                "Slice" if tys.len() == 1 => Ty::Slice(Box::new(tys[0].clone())),
                "Option" if tys.len() == 1 => Ty::Option(Box::new(tys[0].clone())),
                "Result" if tys.len() == 2 => {
                    Ty::Result(Box::new(tys[0].clone()), Box::new(tys[1].clone()))
                }
                "Buffer" if tys.len() == 1 => Ty::Buffer(Box::new(tys[0].clone())),
                "Atomic" if tys.len() == 1 => Ty::Atomic(Box::new(tys[0].clone())),
                "Lock" if tys.len() == 1 && int_args.len() == 1 => {
                    Ty::Lock(Box::new(tys[0].clone()), int_args[0] as u32)
                }
                _ => Ty::Named(name, tys),
            }
        }
    }
}

fn conv_expr(e: &crate::frontend::Expr) -> Expr {
    Expr {
        kind: conv_expr_kind(e),
        span: Span::new(0, 0),
    }
}

fn conv_expr_kind(e: &crate::frontend::Expr) -> ExprKind {
    match e {
        crate::frontend::Expr::Lit(lit) => match lit {
            crate::frontend::Literal::Unit => ExprKind::Int(0),
            crate::frontend::Literal::Int(n) => ExprKind::Int(*n),
            crate::frontend::Literal::Float(n) => ExprKind::Int(*n as i64),
            crate::frontend::Literal::Str(s) => ExprKind::Str(s.clone()),
            crate::frontend::Literal::Char(c) => ExprKind::Str(c.to_string()),
            crate::frontend::Literal::Bool(b) => ExprKind::Int(if *b { 1 } else { 0 }),
        },
        crate::frontend::Expr::Var(path) => {
            ExprKind::Var(path.last().map(|s| s.clone()).unwrap_or_default())
        }
        crate::frontend::Expr::Field(base, name, _) => {
            ExprKind::Field(Box::new(conv_expr(base)), name.clone())
        }
        crate::frontend::Expr::Call { callee, args, .. } => ExprKind::Call {
            callee: Box::new(conv_expr(callee)),
            type_args: Vec::new(),
            args: args.iter().map(conv_expr).collect(),
        },
        crate::frontend::Expr::Unary { op, value, .. } => ExprKind::Unary {
            op: match op {
                crate::frontend::UnaryOp::Not => "!".to_string(),
                crate::frontend::UnaryOp::Neg => "-".to_string(),
                crate::frontend::UnaryOp::Deref => "*".to_string(),
                crate::frontend::UnaryOp::Addr => "&".to_string(),
            },
            value: Box::new(conv_expr(value)),
        },
        crate::frontend::Expr::Binary {
            op, left, right, ..
        } => ExprKind::Binary {
            op: match op {
                crate::frontend::BinOp::Or => "||",
                crate::frontend::BinOp::And => "&&",
                crate::frontend::BinOp::BitOr => "|",
                crate::frontend::BinOp::BitXor => "^",
                crate::frontend::BinOp::BitAnd => "&",
                crate::frontend::BinOp::Eq => "==",
                crate::frontend::BinOp::Ne => "!=",
                crate::frontend::BinOp::Lt => "<",
                crate::frontend::BinOp::Le => "<=",
                crate::frontend::BinOp::Gt => ">",
                crate::frontend::BinOp::Ge => ">=",
                crate::frontend::BinOp::Shl => "<<",
                crate::frontend::BinOp::Shr => ">>",
                crate::frontend::BinOp::Add => "+",
                crate::frontend::BinOp::Sub => "-",
                crate::frontend::BinOp::Mul => "*",
                crate::frontend::BinOp::Div => "/",
                crate::frontend::BinOp::Rem => "%",
            }
            .to_string(),
            left: Box::new(conv_expr(left)),
            right: Box::new(conv_expr(right)),
        },
        crate::frontend::Expr::Try(inner, _) => ExprKind::Try(Box::new(conv_expr(inner))),
        crate::frontend::Expr::Index(base, idx, _) => ExprKind::Index {
            base: Box::new(conv_expr(base)),
            index: Box::new(conv_expr(idx)),
        },
        crate::frontend::Expr::StructLit {
            mode, path, fields, ..
        } => {
            let mode_tag = mode.map(|m| match m {
                crate::frontend::ModeKind::Val => ModeTag::Val,
                crate::frontend::ModeKind::Ref => ModeTag::Ref,
                crate::frontend::ModeKind::Box => ModeTag::Boxed,
                crate::frontend::ModeKind::Iso => ModeTag::Iso,
                _ => ModeTag::Val,
            });
            ExprKind::StructLit {
                mode: mode_tag,
                name: path.last().map(|s| s.clone()).unwrap_or_default(),
                fields: fields
                    .iter()
                    .map(|f| {
                        let v = f.value.as_ref().map(conv_expr).unwrap_or(Expr {
                            kind: ExprKind::Var(f.name.clone()),
                            span: Span::new(0, 0),
                        });
                        (f.name.clone(), v)
                    })
                    .collect(),
            }
        }
        crate::frontend::Expr::Freeze(e, _) => ExprKind::Freeze(Box::new(conv_expr(e))),
        crate::frontend::Expr::Spawn(e, _) => ExprKind::Spawn(Box::new(conv_expr(e))),
        crate::frontend::Expr::Move(e, _) => ExprKind::Move(Box::new(conv_expr(e))),
        // SD2 (REQ-020): match surfaces with arm-body fidelity (previously
        // the whole match collapsed to `Int(0)` — the exhaustiveness face
        // had nothing to run on). Value-type unification of arms is S1.
        crate::frontend::Expr::Match {
            scrutinee, arms, ..
        } => ExprKind::Match {
            scrutinee: Box::new(conv_expr(scrutinee)),
            arms: arms
                .iter()
                .map(|a| SurfaceArm {
                    pattern: match &a.pattern {
                        crate::frontend::Pattern::Wildcard => SurfacePattern::Wildcard,
                        crate::frontend::Pattern::Variant { path, args, .. } => {
                            // Type.Variant is the canonical two-segment form
                            // (00 ﾧ5.11 rule 1); a one-segment path keeps
                            // whatever appeared, the checker reports the
                            // shape mismatch.
                            let conv_args: Vec<SurfacePattern> = args
                                .iter()
                                .map(|a| match a {
                                    crate::frontend::Pattern::Wildcard => SurfacePattern::Wildcard,
                                    crate::frontend::Pattern::Lit(_) => SurfacePattern::Opaque,
                                    crate::frontend::Pattern::Variant { path, args: inner_args, .. } => {
                                        let inner_conv: Vec<SurfacePattern> = inner_args
                                            .iter()
                                            .map(|ia| match ia {
                                                crate::frontend::Pattern::Wildcard => SurfacePattern::Wildcard,
                                                _ => SurfacePattern::Opaque,
                                            })
                                            .collect();
                                        if path.len() == 1 {
                                            // one-segment variant = binding name
                                            SurfacePattern::Variant {
                                                ty: String::new(),
                                                name: path[0].clone(),
                                                args: inner_conv,
                                            }
                                        } else {
                                            SurfacePattern::Opaque
                                        }
                                    }
                                    crate::frontend::Pattern::Paren(_, _) => SurfacePattern::Opaque,
                                })
                                .collect();
                            if path.len() >= 2 {
                                SurfacePattern::Variant {
                                    ty: path[0].clone(),
                                    name: path[1].clone(),
                                    args: conv_args,
                                }
                            } else if path.len() == 1 {
                                SurfacePattern::Variant {
                                    ty: String::new(),
                                    name: path[0].clone(),
                                    args: conv_args,
                                }
                            } else {
                                SurfacePattern::Opaque
                            }
                        }
                        other => match other {
                            crate::frontend::Pattern::Wildcard => SurfacePattern::Wildcard,
                            _ => SurfacePattern::Opaque,
                        },
                    },
                    body: match &a.body {
                        crate::frontend::MatchArmBody::Block(b) => conv_block(b),
                        crate::frontend::MatchArmBody::Expr(e) => Block {
                            stmts: vec![Stmt::Expr(conv_expr(e))],
                            span: Span::new(0, 0),
                        },
                    },
                })
                .collect(),
        },
        crate::frontend::Expr::If { then_blk, .. } => {
            let then = conv_block(then_blk);
            then.stmts
                .last()
                .and_then(|s| match s {
                    Stmt::Expr(e) => Some(e.kind.clone()),
                    _ => None,
                })
                .unwrap_or(ExprKind::Int(0))
        }
        crate::frontend::Expr::Return(v, _) => match v {
            Some(e) => conv_expr_kind(e),
            None => ExprKind::Int(0),
        },
        crate::frontend::Expr::Range(lo, hi, _) => ExprKind::Range(
            Box::new(conv_expr(lo)),
            Box::new(conv_expr(hi)),
        ),
        // E9-fix: the array literal surfaces with element fidelity
        // (previously the `Int(0)` catch-all swallowed it — see
        // ExprKind::Array)
        crate::frontend::Expr::Array(elems, _) => ExprKind::Array(
            elems.iter().map(conv_expr).collect(),
        ),
        _ => ExprKind::Int(0),
    }
}

fn conv_block(b: &crate::frontend::Block) -> Block {
    // A-7 fix: the frontend keeps a block's tail expression separate
    // from its statements; converting only `stmts` silently dropped
    // expression-bodied functions (e.g. `fn bad() -> U8 { *p }`), so
    // no diagnostic could ever fire on the tail.  Surface `Block` has
    // no tail slot, so the tail becomes a trailing `Stmt::Expr`.
    let mut stmts: Vec<Stmt> = b.stmts.iter().filter_map(conv_stmt).collect();
    if let Some(tail) = &b.tail {
        stmts.push(Stmt::Expr(conv_expr(tail)));
    }
    Block {
        stmts,
        span: conv_span(b.span),
    }
}

fn conv_stmt(s: &crate::frontend::Stmt) -> Option<Stmt> {
    match s {
        crate::frontend::Stmt::Let {
            name,
            ty,
            init,
            span,
            ..
        } => Some(Stmt::Let {
            name: name.clone(),
            ann: ty.as_ref().map(conv_ty),
            init: init.as_ref().map(conv_expr),
            span: conv_span(*span),
        }),
        crate::frontend::Stmt::Region {
            name, body, span, ..
        } => Some(Stmt::Region {
            name: name.clone(),
            body: conv_block(body),
            span: conv_span(*span),
        }),
        crate::frontend::Stmt::ExprStmt(expr, _, _) => {
            // F1: statement-position break/continue surface as loop
            // control, not expressions (the checker's loop-membership
            // face sees them on the frontend-conversion path too —
            // e.g. a for-body's `if { break; }`). Expression-position
            // break/continue keep the old invisible placeholder.
            match expr {
                crate::frontend::Expr::Break(bs) => Some(Stmt::Break(conv_span(*bs))),
                crate::frontend::Expr::Continue(cs) => Some(Stmt::Continue(conv_span(*cs))),
                _ => Some(Stmt::Expr(conv_expr(expr))),
            }
        }
        crate::frontend::Stmt::BlockStmt(b, span) => {
            // G4-6: check if tail is a For expression
            if let Some(tail_expr) = &b.tail {
                if let crate::frontend::Expr::For {
                    pattern,
                    iter,
                    body,
                    span: fspan,
                } = tail_expr.as_ref()
                {
                    return Some(Stmt::For {
                        pattern: match pattern {
                            crate::frontend::Pattern::Wildcard => "_".to_string(),
                            crate::frontend::Pattern::Lit(lit) => format!("{:?}", lit),
                            crate::frontend::Pattern::Variant { path, .. } => path.join("."),
                            crate::frontend::Pattern::Paren(_, _) => "?".to_string(),
                        },
                        iterable: conv_expr(iter),
                        body: conv_block(body),
                        span: conv_span(*fspan),
                    });
                }
            }
            let block = conv_block(b);
            let tail = block
                .stmts
                .last()
                .and_then(|s| match s {
                    Stmt::Expr(e) => Some(e.clone()),
                    _ => None,
                })
                .unwrap_or(Expr {
                    kind: ExprKind::Int(0),
                    span: conv_span(*span),
                });
            Some(Stmt::Expr(tail))
        }
        crate::frontend::Stmt::Drop(name, span) => Some(Stmt::Drop {
            // A-11 fix: the drop target name was replaced by a placeholder
            // Int(0) — the drop check ran on a literal and could never
            // mark the dropped binding as consumed.  Restore the name so
            // `drop b;` really moves `b` (kernel implicit-drop positive
            // relies on the moved flag).
            value: Expr {
                kind: ExprKind::Var(name.clone()),
                span: conv_span(*span),
            },
            span: conv_span(*span),
        }),
        crate::frontend::Stmt::Defer(expr, span) => Some(Stmt::Expr(conv_expr(expr))),
        crate::frontend::Stmt::Unsafe { body, span, .. } => Some(Stmt::Unsafe {
            body: conv_block(body),
            span: conv_span(*span),
        }),
        _ => None,
    }
}

/// SD5 (08 s1): extract the ISR level from `#[irq(level = N)]` attrs.
fn conv_isr_level(attrs: &[crate::frontend::Attr]) -> Option<u64> {
    for attr in attrs {
        if attr.name != "irq" {
            continue;
        }
        if let crate::frontend::AttrKind::Paren(args) = &attr.kind {
            for arg in args {
                if arg.name.as_deref() == Some("level") {
                    if let crate::frontend::AttrArgValue::Expr(crate::frontend::Expr::Lit(
                        crate::frontend::Literal::Int(n),
                    )) = &arg.value
                    {
                        if *n >= 0 {
                            return Some(*n as u64);
                        }
                    }
                }
            }
        }
    }
    None
}

fn conv_program(fprog: crate::frontend::Program) -> Program {
    let mut program = Program {
        structs: Vec::new(),
        enums: Vec::new(),
        functions: Vec::new(),
        statics: Vec::new(),
        consts: Vec::new(),
        externs: Vec::new(),
        profile_kernel: false,
        profile_agent: false,
    };
    for item in fprog.items {
        match item {
            crate::frontend::Item::Struct(s) => program.structs.push(StructDef {
                name: s.name,
                generics: s
                    .generics
                    .iter()
                    .map(|g| GenericParam {
                        name: g.name.clone(),
                        bounds: g
                            .constraint
                            .as_ref()
                            .map(|t| vec![format!("{}", conv_ty(t))])
                            .unwrap_or_default(),
                        span: conv_span(g.span),
                    })
                    .collect(),
                fields: s
                    .fields
                    .iter()
                    .filter_map(|f| match f {
                        crate::frontend::Field::Named { name, ty, span } => {
                            Some((name.clone(), conv_ty(ty), conv_span(*span)))
                        }
                        _ => None,
                    })
                    .collect(),
                span: conv_span(s.span),
            }),
            crate::frontend::Item::Enum(e) => program.enums.push(EnumDef {
                name: e.name,
                generics: e
                    .generics
                    .iter()
                    .map(|g| GenericParam {
                        name: g.name.clone(),
                        bounds: g
                            .constraint
                            .as_ref()
                            .map(|t| vec![format!("{}", conv_ty(t))])
                            .unwrap_or_default(),
                        span: conv_span(g.span),
                    })
                    .collect(),
                variants: e
                    .variants
                    .iter()
                    .map(|v| VariantDef {
                        name: v.name.clone(),
                        payload: v.payload.iter().map(conv_ty).collect(),
                        span: conv_span(v.span),
                    })
                    .collect(),
                span: conv_span(e.span),
            }),
            crate::frontend::Item::Fn(f) => program.functions.push(FnDef {
                name: f.name,
                isr_level: conv_isr_level(&f.attrs),
                generics: f
                    .generics
                    .iter()
                    .map(|g| GenericParam {
                        name: g.name.clone(),
                        bounds: g
                            .constraint
                            .as_ref()
                            .map(|t| vec![format!("{}", conv_ty(t))])
                            .unwrap_or_default(),
                        span: conv_span(g.span),
                    })
                    .collect(),
                params: f
                    .params
                    .iter()
                    .map(|p| ParamDef {
                        mode: match p.modifier {
                            crate::frontend::ParamModifier::Mut => ParamMode::Owned,
                            crate::frontend::ParamModifier::Ref => ParamMode::Ref,
                            crate::frontend::ParamModifier::Val => ParamMode::Val,
                            crate::frontend::ParamModifier::Owned => ParamMode::Owned,
                        },
                        name: p.name.clone(),
                        ty: conv_ty(&p.ty),
                        span: conv_span(p.span),
                    })
                    .collect(),
                ret: f.ret.as_ref().map(conv_ty).unwrap_or(Ty::Unit),
                effects: f.effects.clone(),
                requires: f
                    .contracts
                    .iter()
                    .filter_map(|c| match c.kind {
                        crate::frontend::ContractKind::Requires => Some(conv_expr(&c.expr)),
                        _ => None,
                    })
                    .collect(),
                ensures: f
                    .contracts
                    .iter()
                    .filter_map(|c| match c.kind {
                        crate::frontend::ContractKind::Ensures => Some(conv_expr(&c.expr)),
                        _ => None,
                    })
                    .collect(),
                body: conv_block(&f.body),
                span: conv_span(f.span),
            }),
            crate::frontend::Item::ComptimeFn(f) => program.functions.push(FnDef {
                name: f.name,
                isr_level: None,
                generics: f
                    .generics
                    .iter()
                    .map(|g| GenericParam {
                        name: g.name.clone(),
                        bounds: g
                            .constraint
                            .as_ref()
                            .map(|t| vec![format!("{}", conv_ty(t))])
                            .unwrap_or_default(),
                        span: conv_span(g.span),
                    })
                    .collect(),
                params: f
                    .params
                    .iter()
                    .map(|p| ParamDef {
                        mode: match p.modifier {
                            crate::frontend::ParamModifier::Mut => ParamMode::Owned,
                            crate::frontend::ParamModifier::Ref => ParamMode::Ref,
                            crate::frontend::ParamModifier::Val => ParamMode::Val,
                            crate::frontend::ParamModifier::Owned => ParamMode::Owned,
                        },
                        name: p.name.clone(),
                        ty: conv_ty(&p.ty),
                        span: conv_span(p.span),
                    })
                    .collect(),
                ret: f.ret.as_ref().map(conv_ty).unwrap_or(Ty::Unit),
                effects: f.effects.clone(),
                requires: Vec::new(),
                ensures: Vec::new(),
                body: conv_block(&f.body),
                span: conv_span(f.span),
            }),
            crate::frontend::Item::Static(s) => program.statics.push(StaticDef {
                name: s.name,
                ty: conv_ty(&s.ty),
                init: conv_expr(&s.init),
                span: conv_span(s.span),
            }),
            crate::frontend::Item::Const(c) => program.consts.push(ConstDef {
                name: c.name,
                ty: conv_ty(&c.ty),
                init: conv_expr(&c.init),
                span: conv_span(c.span),
            }),
            crate::frontend::Item::Extern(e) => program.externs.push(ExternDef {
                name: e.name.clone(),
                abi: e.abi.clone(),
                params: e
                    .params
                    .iter()
                    .map(|p| ParamDef {
                        mode: match p.modifier {
                            crate::frontend::ParamModifier::Mut => ParamMode::Owned,
                            crate::frontend::ParamModifier::Ref => ParamMode::Ref,
                            crate::frontend::ParamModifier::Val => ParamMode::Val,
                            crate::frontend::ParamModifier::Owned => ParamMode::Owned,
                        },
                        name: p.name.clone(),
                        ty: conv_ty(&p.ty),
                        span: conv_span(p.span),
                    })
                    .collect(),
                ret: e.ret.as_ref().map(conv_ty),
                span: conv_span(e.span),
            }),
            // A-11: profile wiring — `profile kernel;` marks the whole
            // file (previously dropped by conv, invisible to the Checker).
            crate::frontend::Item::Profile { kind, .. } => {
                program.profile_kernel = matches!(kind, crate::frontend::ProfileKind::Kernel);
                program.profile_agent = matches!(kind, crate::frontend::ProfileKind::Agent);
            }
            _ => {}
        }
    }
    program
}

fn parse(src: &str) -> Result<Program, Diagnostic> {
    // SP1: try legacy parser first (produces precise AST for B-LS subset),
    // fall back to frontend (EBNF v2.3) for constructs legacy can't handle.
    let toks = match lex(src) {
        Ok(t) => t,
        Err(d) => {
            // Lex failed — try frontend which has a more complete lexer
            if let Ok(fprog) = crate::frontend::parse(src) {
                return Ok(conv_program(fprog));
            }
            return Err(d);
        }
    };
    let result = Parser {
        src,
        toks,
        pos: 0,
        type_params: Vec::new(),
        struct_lit_ok: true,
    }
    .program();
    match result {
        Ok(p) => Ok(p),
        Err(_) => {
            // Legacy parser failed — try frontend (EBNF v2.3)
            match crate::frontend::parse(src) {
                Ok(fprog) => Ok(conv_program(fprog)),
                Err(e) => {
                    let (line, col) = line_col(src, e.span.start);
                    Err(Diagnostic {
                        code: "E-LS-PARSE",
                        span: Span::new(e.span.start, e.span.end),
                        message: format!("{}:{}: {}", line, col, e.message),
                        fixit: None,
                    })
                }
            }
        }
    }
}

impl<'a> Parser<'a> {
    fn peek(&self) -> &Token {
        &self.toks[self.pos]
    }

    fn bump(&mut self) -> Token {
        let t = self.toks[self.pos].clone();
        if self.pos + 1 < self.toks.len() {
            self.pos += 1;
        }
        t
    }

    fn at_punct(&self, p: &str) -> bool {
        matches!(&self.peek().kind, TokKind::Punct(x) if x == p)
    }

    fn at_ident(&self, name: &str) -> bool {
        matches!(&self.peek().kind, TokKind::Ident(x) if x == name)
    }

    fn eat_punct(&mut self, p: &str) -> bool {
        if self.at_punct(p) {
            self.bump();
            true
        } else {
            false
        }
    }

    fn expect_punct(&mut self, p: &str) -> Result<Token, Diagnostic> {
        if self.at_punct(p) {
            Ok(self.bump())
        } else {
            let t = self.peek();
            Err(err(
                "E-LS-PARSE",
                t.span.start,
                t.span.end,
                format!("expected `{}`, found {}", p, describe(&t.kind)),
            ))
        }
    }

    fn expect_ident(&mut self) -> Result<(String, Span), Diagnostic> {
        let t = self.peek().clone();
        match t.kind {
            TokKind::Ident(name) => {
                self.bump();
                Ok((name, t.span))
            }
            _ => Err(err(
                "E-LS-PARSE",
                t.span.start,
                t.span.end,
                format!("expected identifier, found {}", describe(&t.kind)),
            )),
        }
    }

    fn peek_is_ident(&self) -> bool {
        matches!(self.peek().kind, TokKind::Ident(_))
    }

    fn next_is_ident(&self) -> bool {
        matches!(
            self.toks.get(self.pos + 1).map(|t| &t.kind),
            Some(TokKind::Ident(_))
        )
    }

    fn expect_keyword(&mut self, kw: &str) -> Result<Span, Diagnostic> {
        if self.at_ident(kw) {
            Ok(self.bump().span)
        } else {
            let t = self.peek();
            Err(err(
                "E-LS-PARSE",
                t.span.start,
                t.span.end,
                format!("expected `{}`, found {}", kw, describe(&t.kind)),
            ))
        }
    }

    fn program(mut self) -> Result<Program, Diagnostic> {
        let mut out = Program {
            structs: Vec::new(),
            enums: Vec::new(),
            functions: Vec::new(),
            statics: Vec::new(),
            consts: Vec::new(),
            externs: Vec::new(),
            profile_kernel: false,
            profile_agent: false,
        };
        while !matches!(self.peek().kind, TokKind::Eof) {
            if self.eat_punct(";") {
                continue;
            }
            if self.at_ident("struct") {
                out.structs.push(self.struct_def()?);
            } else if self.at_ident("enum") {
                out.enums.push(self.enum_def()?);
            } else if self.at_ident("fn") {
                out.functions.push(self.fn_def()?);
            } else if self.at_ident("static") {
                out.statics.push(self.static_def()?);
            } else {
                let t = self.peek();
                return Err(err(
                    "E-LS-PARSE",
                    t.span.start,
                    t.span.end,
                    "expected `struct`, `enum`, `fn` or `static` item",
                ));
            }
        }
        Ok(out)
    }

    fn generics(&mut self) -> Result<Vec<GenericParam>, Diagnostic> {
        let mut out = Vec::new();
        if !self.eat_punct("[") {
            return Ok(out);
        }
        loop {
            let (name, span) = self.expect_ident()?;
            let mut bounds = Vec::new();
            if self.eat_punct(":") {
                loop {
                    let (bound, _) = self.expect_ident()?;
                    bounds.push(bound);
                    if !self.eat_punct("+") {
                        break;
                    }
                }
            }
            out.push(GenericParam { name, bounds, span });
            if !self.eat_punct(",") {
                break;
            }
        }
        self.expect_punct("]")?;
        Ok(out)
    }

    fn struct_def(&mut self) -> Result<StructDef, Diagnostic> {
        let start = self.expect_keyword("struct")?;
        let (name, _) = self.expect_ident()?;
        let generics = self.generics()?;
        let saved = self.type_params.len();
        self.type_params
            .extend(generics.iter().map(|g| g.name.clone()));
        let result = self.struct_body(&name, generics, start);
        self.type_params.truncate(saved);
        result
    }

    fn static_def(&mut self) -> Result<StaticDef, Diagnostic> {
        let start = self.expect_keyword("static")?;
        let (name, _) = self.expect_ident()?;
        self.expect_punct(":")?;
        let ty = self.ty()?;
        self.expect_punct("=")?;
        let init = self.expr()?;
        let semi = self.expect_punct(";")?;
        Ok(StaticDef {
            name,
            ty,
            init,
            span: start.join(semi.span),
        })
    }

    fn struct_body(
        &mut self,
        name: &str,
        generics: Vec<GenericParam>,
        start: Span,
    ) -> Result<StructDef, Diagnostic> {
        self.expect_punct("{")?;
        let mut fields = Vec::new();
        while !self.eat_punct("}") {
            let (fname, fspan) = self.expect_ident()?;
            self.expect_punct(":")?;
            let ty = self.ty()?;
            fields.push((fname, ty, fspan));
            if !self.eat_punct(",") {
                self.expect_punct("}")?;
                break;
            }
        }
        Ok(StructDef {
            name: name.to_string(),
            generics,
            fields,
            span: start.join(self.toks[self.pos.saturating_sub(1)].span),
        })
    }

    fn enum_def(&mut self) -> Result<EnumDef, Diagnostic> {
        let start = self.expect_keyword("enum")?;
        let (name, _) = self.expect_ident()?;
        let generics = self.generics()?;
        let saved = self.type_params.len();
        self.type_params
            .extend(generics.iter().map(|g| g.name.clone()));
        let result = self.enum_body(&name, generics, start);
        self.type_params.truncate(saved);
        result
    }

    fn enum_body(
        &mut self,
        name: &str,
        generics: Vec<GenericParam>,
        start: Span,
    ) -> Result<EnumDef, Diagnostic> {
        self.expect_punct("{")?;
        let mut variants = Vec::new();
        while !self.eat_punct("}") {
            let (vname, vspan) = self.expect_ident()?;
            let mut payload = Vec::new();
            if self.eat_punct("(") {
                if !self.eat_punct(")") {
                    loop {
                        payload.push(self.ty()?);
                        if !self.eat_punct(",") {
                            break;
                        }
                    }
                    self.expect_punct(")")?;
                }
            }
            let span = vspan.join(self.toks[self.pos.saturating_sub(1)].span);
            variants.push(VariantDef {
                name: vname,
                payload,
                span,
            });
            if !self.eat_punct(",") {
                self.expect_punct("}")?;
                break;
            }
        }
        Ok(EnumDef {
            name: name.to_string(),
            generics,
            variants,
            span: start.join(self.toks[self.pos.saturating_sub(1)].span),
        })
    }

    fn fn_def(&mut self) -> Result<FnDef, Diagnostic> {
        let start = self.expect_keyword("fn")?;
        let (name, _) = self.expect_ident()?;
        let generics = self.generics()?;
        let saved = self.type_params.len();
        self.type_params
            .extend(generics.iter().map(|g| g.name.clone()));
        let result = self.fn_body(&name, generics, start);
        self.type_params.truncate(saved);
        result
    }

    fn fn_body(
        &mut self,
        name: &str,
        generics: Vec<GenericParam>,
        start: Span,
    ) -> Result<FnDef, Diagnostic> {
        self.expect_punct("(")?;
        let mut params = Vec::new();
        if !self.eat_punct(")") {
            loop {
                let mode = if self.at_ident("val") && self.next_is_ident() {
                    self.bump();
                    ParamMode::Val
                } else if self.at_ident("ref") && self.next_is_ident() {
                    self.bump();
                    ParamMode::Ref
                } else {
                    ParamMode::Owned
                };
                let (pname, pspan) = self.expect_ident()?;
                self.expect_punct(":")?;
                let ty = self.ty()?;
                params.push(ParamDef {
                    mode,
                    name: pname,
                    ty,
                    span: pspan,
                });
                if !self.eat_punct(",") {
                    break;
                }
            }
            self.expect_punct(")")?;
        }
        let ret = if self.eat_punct("->") {
            self.ty()?
        } else {
            Ty::Unit
        };
        let mut effects = Vec::new();
        let mut requires = Vec::new();
        let mut ensures = Vec::new();
        loop {
            if self.at_ident("eff") {
                self.bump();
                self.expect_punct("(")?;
                if !self.eat_punct(")") {
                    loop {
                        let (e, _) = self.expect_ident()?;
                        effects.push(e);
                        if !self.eat_punct(",") {
                            break;
                        }
                    }
                    self.expect_punct(")")?;
                }
            } else if self.at_ident("requires") {
                self.bump();
                let saved = self.struct_lit_ok;
                self.struct_lit_ok = false;
                let e = self.expr()?;
                self.struct_lit_ok = saved;
                requires.push(e);
            } else if self.at_ident("ensures") {
                self.bump();
                let saved = self.struct_lit_ok;
                self.struct_lit_ok = false;
                let e = self.expr()?;
                self.struct_lit_ok = saved;
                ensures.push(e);
            } else {
                break;
            }
        }
        let body = self.block()?;
        Ok(FnDef {
            name: name.to_string(),
            generics,
            params,
            ret,
            effects,
            isr_level: None,
            requires,
            ensures,
            span: start.join(body.span),
            body,
        })
    }

    fn ty(&mut self) -> Result<Ty, Diagnostic> {
        let (name, span) = self.expect_ident()?;
        let mode = match name.as_str() {
            "box" => Some(ModeTag::Boxed),
            "iso" => Some(ModeTag::Iso),
            "val" => Some(ModeTag::Val),
            "ref" => Some(ModeTag::Ref),
            "shared" => Some(ModeTag::Shared),
            "atom" => Some(ModeTag::Atom),
            "rawptr" => Some(ModeTag::Raw),
            _ => None,
        };
        let mut args = Vec::new();
        if self.eat_punct("[") {
            if !self.eat_punct("]") {
                loop {
                    match self.peek().kind {
                        TokKind::Int(n) => {
                            self.bump();
                            args.push(Ty::Const(n as u32));
                        }
                        _ => args.push(self.ty()?),
                    }
                    if !self.eat_punct(",") {
                        break;
                    }
                }
                self.expect_punct("]")?;
            }
        }
        if let Some(m) = mode {
            let mut args = args.into_iter();
            let Some(inner) = args.next() else {
                return Err(err(
                    "E-LS-PARSE",
                    span.start,
                    span.end,
                    format!("`{}` requires a type argument", name),
                ));
            };
            return Ok(Ty::Mode(m, Box::new(inner)));
        }
        let builtin = match (name.as_str(), args.len()) {
            ("Unit", 0) => Some(Ty::Unit),
            ("Int", 0) => Some(Ty::Int),
            ("U8", 0) => Some(Ty::U8),
            ("Bool", 0) => Some(Ty::Bool),
            ("Str", 0) => Some(Ty::Str),
            ("Slice", 1) => Some(Ty::Slice(Box::new(args.remove(0)))),
            ("Buffer", 1) => Some(Ty::Buffer(Box::new(args.remove(0)))),
            ("Option", 1) => Some(Ty::Option(Box::new(args.remove(0)))),
            ("Result", 2) => {
                let e = args.remove(1);
                let t = args.remove(0);
                Some(Ty::Result(Box::new(t), Box::new(e)))
            }
            ("Atomic", 1) => Some(Ty::Atomic(Box::new(args.remove(0)))),
            ("Array", 2) => {
                let n = args.remove(1);
                let t = args.remove(0);
                match n {
                    Ty::Const(n) => Some(Ty::Array(Box::new(t), n)),
                    _ => None,
                }
            }
            ("Lock", 2) => {
                let r = args.remove(1);
                let t = args.remove(0);
                match r {
                    Ty::Const(r) => Some(Ty::Lock(Box::new(t), r)),
                    _ => None,
                }
            }
            _ => None,
        };
        if let Some(ty) = builtin {
            return Ok(ty);
        }
        if args.is_empty() && self.type_params.iter().any(|p| p == &name) {
            return Ok(Ty::Param(name));
        }
        if name == "AllocError" || name == "Error" {
            if args.is_empty() {
                return Ok(Ty::Named(name, Vec::new()));
            }
        }
        Ok(Ty::Named(name, args))
    }

    fn block(&mut self) -> Result<Block, Diagnostic> {
        let start = self.expect_punct("{")?.span;
        let mut stmts = Vec::new();
        while !self.eat_punct("}") {
            if self.eat_punct(";") {
                continue;
            }
            if matches!(self.peek().kind, TokKind::Eof) {
                return Err(err(
                    "E-LS-PARSE",
                    start.start,
                    start.end,
                    "unterminated block",
                ));
            }
            stmts.push(self.stmt()?);
        }
        Ok(Block {
            stmts,
            span: start.join(self.toks[self.pos.saturating_sub(1)].span),
        })
    }

    fn stmt(&mut self) -> Result<Stmt, Diagnostic> {
        let t = self.peek().clone();
        if self.at_ident("let") {
            self.bump();
            if self.at_ident("mut") {
                self.bump();
            }
            let (name, nspan) = self.expect_ident()?;
            let ann = if self.eat_punct(":") {
                Some(self.ty()?)
            } else {
                None
            };
            self.expect_punct("=")?;
            let init = self.expr()?;
            let semi = self.expect_punct(";")?;
            return Ok(Stmt::Let {
                name,
                ann,
                init: Some(init),
                span: t.span.join(semi.span).join(nspan),
            });
        }
        if self.at_ident("region") {
            self.bump();
            let (name, _) = self.expect_ident()?;
            let body = self.block()?;
            return Ok(Stmt::Region {
                name,
                span: t.span.join(body.span),
                body,
            });
        }
        if self.at_ident("return") {
            self.bump();
            let value = if self.at_punct(";") {
                None
            } else {
                Some(self.expr()?)
            };
            let semi = self.expect_punct(";")?;
            return Ok(Stmt::Return {
                value,
                span: t.span.join(semi.span),
            });
        }
        if self.at_ident("if") {
            self.bump();
            let saved = self.struct_lit_ok;
            self.struct_lit_ok = false;
            let cond = self.expr()?;
            self.struct_lit_ok = saved;
            let then_block = self.block()?;
            let else_block = if self.at_ident("else") {
                self.bump();
                if self.at_ident("if") {
                    let nested = self.stmt()?;
                    let span = nested_span(&nested);
                    Some(Block {
                        stmts: vec![nested],
                        span,
                    })
                } else {
                    Some(self.block()?)
                }
            } else {
                None
            };
            return Ok(Stmt::If {
                cond,
                then_block,
                else_block,
                span: t.span,
            });
        }
        if self.at_ident("while") {
            self.bump();
            let saved = self.struct_lit_ok;
            self.struct_lit_ok = false;
            let cond = self.expr()?;
            self.struct_lit_ok = saved;
            let body = self.block()?;
            let span = t.span.join(body.span);
            return Ok(Stmt::While { cond, body, span });
        }
        if self.at_ident("comptime") {
            self.bump();
            let body = self.block()?;
            return Ok(Stmt::Comptime {
                span: t.span.join(body.span),
                body,
            });
        }
        if self.at_ident("drop") {
            self.bump();
            let value = self.expr()?;
            let semi = self.expect_punct(";")?;
            return Ok(Stmt::Drop {
                value,
                span: t.span.join(semi.span),
            });
        }
        if self.at_ident("borrow") {
            self.bump();
            let mutable = if self.at_ident("mut") {
                self.bump();
                true
            } else {
                false
            };
            let place = self.expr()?;
            self.expect_keyword("as")?;
            let (alias, _) = self.expect_ident()?;
            let body = self.block()?;
            let span = t.span.join(body.span);
            return Ok(Stmt::Borrow {
                mutable,
                place,
                alias,
                body,
                span,
            });
        }
        // F1: break/continue are loop-control statements — previously
        // they fell to the expression fallthrough, parsed as bare
        // identifiers and died as E-LS-UNBOUND "unknown name break"
        // inside every legacy-parsed loop body (the R5 slab probe face;
        // such a file only checked clean when legacy FAILED and the
        // frontend fallback silently dropped the whole while body).
        if self.at_ident("break") {
            let semi = self.expect_punct(";")?;
            return Ok(Stmt::Break(t.span.join(semi.span)));
        }
        if self.at_ident("continue") {
            let semi = self.expect_punct(";")?;
            return Ok(Stmt::Continue(t.span.join(semi.span)));
        }
        let expr = self.expr()?;
        for op in ["=", "+=", "-=", "*=", "/=", "%="] {
            if self.at_punct(op) {
                self.bump();
                let value = self.expr()?;
                let semi = self.expect_punct(";")?;
                let span = expr.span.join(semi.span);
                return Ok(Stmt::Assign {
                    place: expr,
                    op: op.to_string(),
                    value,
                    span,
                });
            }
        }
        if self.eat_punct(";") {
            return Ok(Stmt::Expr(expr));
        }
        if self.at_punct("}") {
            return Ok(Stmt::Expr(expr)); // tail expression
        }
        Err(err(
            "E-LS-PARSE",
            self.peek().span.start,
            self.peek().span.end,
            "expected `;` or `}` after expression statement",
        ))
    }

    fn expr(&mut self) -> Result<Expr, Diagnostic> {
        self.binary(0)
    }

    fn binary(&mut self, min_prec: u8) -> Result<Expr, Diagnostic> {
        let mut left = self.unary()?;
        loop {
            let (op, prec) = match &self.peek().kind {
                TokKind::Punct(p) => match p.as_str() {
                    "||" => ("||".to_string(), 1),
                    "&&" => ("&&".to_string(), 2),
                    "==" | "!=" => (p.clone(), 3),
                    "<" | "<=" | ">" | ">=" => (p.clone(), 4),
                    "+" | "-" => (p.clone(), 5),
                    "*" | "/" | "%" => (p.clone(), 6),
                    _ => break,
                },
                _ => break,
            };
            if prec < min_prec {
                break;
            }
            let opt = self.bump();
            let right = self.binary(prec + 1)?;
            left = Expr {
                span: left.span.join(right.span),
                kind: ExprKind::Binary {
                    op,
                    left: Box::new(left),
                    right: Box::new(right),
                },
            };
            let _ = opt;
        }
        Ok(left)
    }

    fn unary(&mut self) -> Result<Expr, Diagnostic> {
        for (kw, make) in [("freeze", 0u8), ("spawn", 1u8), ("move", 2u8)] {
            if self.at_ident(kw) {
                let t = self.bump();
                let value = self.unary()?;
                let span = t.span.join(value.span);
                let kind = match make {
                    0 => ExprKind::Freeze(Box::new(value)),
                    1 => ExprKind::Spawn(Box::new(value)),
                    _ => ExprKind::Move(Box::new(value)),
                };
                return Ok(Expr { kind, span });
            }
        }
        if self.at_punct("!") || self.at_punct("-") {
            let t = self.bump();
            let op = match t.kind {
                TokKind::Punct(p) => p,
                _ => unreachable!(),
            };
            let value = self.unary()?;
            return Ok(Expr {
                span: t.span.join(value.span),
                kind: ExprKind::Unary {
                    op,
                    value: Box::new(value),
                },
            });
        }
        self.postfix()
    }

    fn postfix(&mut self) -> Result<Expr, Diagnostic> {
        let mut expr = self.primary()?;
        loop {
            if self.eat_punct(".") {
                let (name, nspan) = self.expect_ident()?;
                expr = Expr {
                    span: expr.span.join(nspan),
                    kind: ExprKind::Field(Box::new(expr), name),
                };
                continue;
            }
            if self.at_punct("[") {
                // Ambiguous: `f[T](x)` (type args + call) vs `p[i]` (index).
                // Try the type-argument form; fall back to indexing.
                let save = self.pos;
                let open = self.bump();
                let mut type_args: Vec<Ty> = Vec::new();
                let mut ok = true;
                if !self.eat_punct("]") {
                    loop {
                        match self.peek().kind {
                            TokKind::Int(n) => {
                                self.bump();
                                type_args.push(Ty::Const(n as u32));
                            }
                            _ => match self.ty() {
                                Ok(ty) => type_args.push(ty),
                                Err(_) => {
                                    ok = false;
                                    break;
                                }
                            },
                        }
                        if !self.eat_punct(",") {
                            break;
                        }
                    }
                    if ok {
                        ok = self.eat_punct("]");
                    }
                }
                if ok && self.at_punct("(") {
                    self.bump();
                    let (args, end) = self.args()?;
                    expr = Expr {
                        span: open.span.join(end),
                        kind: ExprKind::Call {
                            callee: Box::new(expr),
                            type_args,
                            args,
                        },
                    };
                    continue;
                }
                self.pos = save;
                let open = self.bump();
                let index = self.expr()?;
                let close = self.expect_punct("]")?;
                expr = Expr {
                    span: open.span.join(close.span),
                    kind: ExprKind::Index {
                        base: Box::new(expr),
                        index: Box::new(index),
                    },
                };
                continue;
            }
            if self.eat_punct("(") {
                let (args, end) = self.args()?;
                expr = Expr {
                    span: expr.span.join(end),
                    kind: ExprKind::Call {
                        callee: Box::new(expr),
                        type_args: Vec::new(),
                        args,
                    },
                };
                continue;
            }
            if self.eat_punct("?") {
                let span = expr.span.join(self.toks[self.pos.saturating_sub(1)].span);
                expr = Expr {
                    span,
                    kind: ExprKind::Try(Box::new(expr)),
                };
                continue;
            }
            break;
        }
        Ok(expr)
    }

    fn struct_fields(&mut self) -> Result<Vec<(String, Expr)>, Diagnostic> {
        self.expect_punct("{")?;
        let mut fields = Vec::new();
        if !self.eat_punct("}") {
            loop {
                let (fname, fspan) = self.expect_ident()?;
                let value = if self.eat_punct(":") {
                    self.expr()?
                } else {
                    Expr {
                        kind: ExprKind::Var(fname.clone()),
                        span: fspan,
                    }
                };
                fields.push((fname, value));
                if !self.eat_punct(",") {
                    break;
                }
            }
            self.expect_punct("}")?;
        }
        Ok(fields)
    }

    fn args(&mut self) -> Result<(Vec<Expr>, Span), Diagnostic> {
        let mut args = Vec::new();
        if self.eat_punct(")") {
            return Ok((args, self.toks[self.pos.saturating_sub(1)].span));
        }
        loop {
            args.push(self.expr()?);
            if !self.eat_punct(",") {
                break;
            }
        }
        let close = self.expect_punct(")")?;
        Ok((args, close.span))
    }

    fn primary(&mut self) -> Result<Expr, Diagnostic> {
        let t = self.peek().clone();
        match t.kind {
            TokKind::Int(v) => {
                self.bump();
                Ok(Expr {
                    kind: ExprKind::Int(v),
                    span: t.span,
                })
            }
            TokKind::Str(v) => {
                self.bump();
                Ok(Expr {
                    kind: ExprKind::Str(v),
                    span: t.span,
                })
            }
            TokKind::Ident(name) => {
                self.bump();
                if name == "true" {
                    return Ok(Expr {
                        kind: ExprKind::Bool(true),
                        span: t.span,
                    });
                }
                if name == "false" {
                    return Ok(Expr {
                        kind: ExprKind::Bool(false),
                        span: t.span,
                    });
                }
                // `Order.X` is a value path, not a type or local.
                if name == "Order" {
                    return Ok(Expr {
                        kind: ExprKind::Var(name),
                        span: t.span,
                    });
                }
                if self.struct_lit_ok {
                    if let Some(mode) = mode_keyword(&name) {
                        if self.peek_is_ident()
                            && matches!(
                                self.toks.get(self.pos + 1).map(|t| &t.kind),
                                Some(TokKind::Punct(p)) if p == "{"
                            )
                        {
                            let (struct_name, _) = self.expect_ident()?;
                            let fields = self.struct_fields()?;
                            let end = self.toks[self.pos.saturating_sub(1)].span;
                            return Ok(Expr {
                                span: t.span.join(end),
                                kind: ExprKind::StructLit {
                                    mode: Some(mode),
                                    name: struct_name,
                                    fields,
                                },
                            });
                        }
                    }
                    if self.at_punct("{") {
                        let fields = self.struct_fields()?;
                        let end = self.toks[self.pos.saturating_sub(1)].span;
                        return Ok(Expr {
                            span: t.span.join(end),
                            kind: ExprKind::StructLit {
                                mode: None,
                                name,
                                fields,
                            },
                        });
                    }
                }
                Ok(Expr {
                    kind: ExprKind::Var(name),
                    span: t.span,
                })
            }
            TokKind::Punct(ref p) if p == "(" => {
                self.bump();
                let e = self.expr()?;
                self.expect_punct(")")?;
                Ok(e)
            }
            _ => Err(err(
                "E-LS-PARSE",
                t.span.start,
                t.span.end,
                format!("expected expression, found {}", describe(&t.kind)),
            )),
        }
    }
}

fn nested_span(stmt: &Stmt) -> Span {
    match stmt {
        Stmt::Let { span, .. }
        | Stmt::Region { span, .. }
        | Stmt::Return { span, .. }
        | Stmt::If { span, .. }
        | Stmt::While { span, .. }
        | Stmt::For { span, .. }
        | Stmt::Comptime { span, .. }
        | Stmt::Drop { span, .. }
        | Stmt::Borrow { span, .. }
        | Stmt::Assign { span, .. }
        | Stmt::Unsafe { span, .. }
        | Stmt::Break(span)
        | Stmt::Continue(span) => *span,
        Stmt::Expr(e) => e.span,
    }
}

fn describe(kind: &TokKind) -> String {
    match kind {
        TokKind::Ident(s) => format!("`{}`", s),
        TokKind::Int(v) => format!("integer `{}`", v),
        TokKind::Str(_) => "string literal".to_string(),
        TokKind::Punct(p) => format!("`{}`", p),
        TokKind::Eof => "end of file".to_string(),
    }
}

// ---------------------------------------------------------------------------
// Type checker
// ---------------------------------------------------------------------------

#[derive(Clone, Debug)]
#[allow(dead_code)]
struct StructInfo {
    generics: Vec<GenericParam>,
    fields: Vec<(String, Ty)>,
    span: Span,
}

#[derive(Clone, Debug)]
#[allow(dead_code)]
struct EnumInfo {
    generics: Vec<GenericParam>,
    variants: Vec<VariantDef>,
    span: Span,
}

#[derive(Clone, Debug)]
#[allow(dead_code)]
struct FnInfo {
    generics: Vec<GenericParam>,
    params: Vec<ParamDef>,
    ret: Ty,
    effects: BTreeSet<String>,
    span: Span,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
struct BufferState {
    capacity: usize,
    len: usize,
    allocation: Option<Allocation>,
}

#[derive(Clone, Debug)]
struct VarInfo {
    ty: Ty,
    mode: ParamMode,
    region: Region,
    /// `Rgn*`: every region reachable through ref/val/box/slice fields.
    footprint: BTreeSet<Region>,
    moved: bool,
    borrowed: bool,
    buffer: Option<BufferState>,
    allocations: Vec<Allocation>,
    /// M-5: definite-assignment state (true = initialized, false = uninit).
    init: bool,
}

#[derive(Clone, Debug)]
struct Constraint {
    ty: Ty,
    trait_name: String,
    span: Span,
}

#[allow(dead_code)]
struct FnCtx {
    name: String,
    ret: Ty,
    ambient: Region,
    /// Innermost lexical region (region block or the function ambient).
    current_region: Region,
    generics: BTreeMap<String, BTreeSet<String>>,
    scopes: Vec<BTreeMap<String, VarInfo>>,
    region_names: Vec<Vec<(String, Region)>>,
    used_effects: BTreeSet<String>,
    constraints: Vec<Constraint>,
    comptime_depth: usize,
    /// A-7 (s0-prime-review #7): nesting depth of `unsafe` blocks;
    /// raw-memory operations (rawptr dereference) are rejected when 0.
    unsafe_depth: usize,
    /// F1 (14-plan G0 ledger): nesting depth of loop bodies — break/
    /// outside loops fire E-LS-UNBOUND (the E5-registered face).
    loop_depth: usize,
    frozen: BTreeSet<Place>,
    borrowed: BTreeSet<Place>,
    guards: Vec<(String, u32)>,
}

impl FnCtx {
    fn lookup(&self, name: &str) -> Option<&VarInfo> {
        for scope in self.scopes.iter().rev() {
            if let Some(v) = scope.get(name) {
                return Some(v);
            }
        }
        None
    }

    fn lookup_mut(&mut self, name: &str) -> Option<&mut VarInfo> {
        for scope in self.scopes.iter_mut().rev() {
            if let Some(v) = scope.get_mut(name) {
                return Some(v);
            }
        }
        None
    }

    fn insert(&mut self, name: String, info: VarInfo) {
        self.scopes.last_mut().unwrap().insert(name, info);
    }

    fn visible_region(&self, name: &str) -> Option<Region> {
        for scope in self.region_names.iter().rev() {
            for (n, r) in scope.iter().rev() {
                if n == name {
                    return Some(r.clone());
                }
            }
        }
        None
    }
}

struct Checker {
    structs: BTreeMap<String, StructInfo>,
    enums: BTreeMap<String, EnumInfo>,
    functions: BTreeMap<String, FnInfo>,
    regions: RegionTree,
    region_static: Region,
    region_heap: Region,
    region_thread: Region,
    diagnostics: Vec<Diagnostic>,
    /// S1-1: warning-severity diagnostics produced by the checker
    /// (W-LS-OVERFLOW / W-LS-STACK / E-LS-MONO-SIZE); merged by
    /// finish() into report.warnings (never flip rc).
    warnings: Vec<Diagnostic>,
    arena: Arena,
    next_var: u32,
    subst: BTreeMap<u32, Ty>,
    region_serial: usize,
    region_count: usize,
    statics: BTreeMap<String, VarInfo>,
    /// SD3 (08 §1, P-A): extern declarations (host-ABI table bindings),
    /// name -> decl. Call sites bind against this table (E-LS-ABI);
    /// the interpreter's built-in host table is the runtime twin.
    externs: BTreeMap<String, ExternDef>,
    /// G4-4: comptime evaluation fuel (max steps per comptime block)
    comptime_fuel: u32,
    /// A-11 (s0-prime-review #11): the file-level profile (`profile
    /// kernel;`) forbids implicit drops at the end of each function.
    profile_kernel: bool,
    /// S1-1 (09 plan): agent profile — statically checked integer
    /// overflow (E-LS-OVERFLOW) and stack-bound recursion faces.
    profile_agent: bool,
    /// A-11: true only while the function's own body block is checked;
    /// the implicit-drop scan runs once, at that block's end, before
    /// its scope is popped (bindings of nested region/if/borrow blocks
    /// die with their block — that is the explicit region/borrow model,
    /// not an implicit drop).
    in_fn_body: bool,
    /// 06 DoD 5: region constraint stats, accumulated at the three
    /// region-subordination check sites (spawn / escape / Buffer store).
    region_stats: RegionStats,
}

impl Checker {
    fn new(options: CheckOptions) -> Self {
        let mut regions = RegionTree::default();
        let region_static = regions.add_root("static").expect("fresh region tree");
        let region_heap = regions
            .add_child("heap", &region_static)
            .expect("fresh region tree");
        let region_thread = regions
            .add_child("thread", &region_heap)
            .expect("fresh region tree");
        Self {
            structs: BTreeMap::new(),
            enums: BTreeMap::new(),
            functions: BTreeMap::new(),
            regions,
            region_static,
            region_heap,
            region_thread,
            diagnostics: Vec::new(),
            warnings: Vec::new(),
            arena: Arena::new(options.arena_budget),
            next_var: 0,
            subst: BTreeMap::new(),
            region_serial: 0,
            region_count: 0,
            statics: BTreeMap::new(),
            externs: BTreeMap::new(),
            comptime_fuel: 10000,
            profile_kernel: false,
            profile_agent: false,
            in_fn_body: false,
            region_stats: RegionStats::default(),
        }
    }

    fn finish(self, functions: usize) -> CheckReport {
        CheckReport {
            diagnostics: self.diagnostics,
            warnings: self.warnings,
            arena: self.arena.report(),
            functions,
            regions: self.region_count,
            region: self.region_stats,
        }
    }

    fn error(&mut self, code: &'static str, span: Span, msg: impl Into<String>) {
        self.diagnostics.push(err(code, span.start, span.end, msg));
    }

    /// S1-1: warning-severity diagnostic (W-LS-*). Never flips rc.
    fn warn(&mut self, code: &'static str, span: Span, msg: impl Into<String>) {
        self.warnings.push(err(code, span.start, span.end, msg));
    }

    /// Like `error`, with a machine-applicable fix-it text (LS-P12/LS-P17:
    /// common errors carry at least one fix-it; the text must be parseable
    /// by diagnostics::parse_fixit_text into a structured FixIt).
    fn error_fix(
        &mut self,
        code: &'static str,
        span: Span,
        msg: impl Into<String>,
        fixit: impl Into<String>,
    ) {
        self.diagnostics
            .push(err_fix(code, span.start, span.end, msg, fixit));
    }

    fn check_program(&mut self, program: &Program) {
        self.profile_kernel = program.profile_kernel;
        self.profile_agent = program.profile_agent;
        // Register const names first
        for def in &program.consts {
            self.statics.insert(
                def.name.clone(),
                VarInfo {
                    ty: def.ty.clone(),
                    mode: ParamMode::Val,
                    region: self.region_static.clone(),
                    footprint: BTreeSet::new(),
                    moved: false,
                    borrowed: false,
                    buffer: None,
                    allocations: Vec::new(),
                    init: true,
                },
            );
        }
        for def in &program.structs {
            self.register_struct(def);
        }
        for def in &program.enums {
            self.register_enum(def);
        }
        for def in &program.functions {
            self.register_fn(def);
        }
        for def in &program.externs {
            self.register_extern(def);
        }
        for def in &program.functions {
            self.check_isr_decl(def);
        }
        self.check_decl_bounds(program);
        for def in &program.statics {
            self.check_static(def);
        }
        for def in &program.functions {
            self.check_fn(def);
        }
    }

    fn register_struct(&mut self, def: &StructDef) {
        if self.structs.contains_key(&def.name)
            || self.enums.contains_key(&def.name)
            || is_builtin_type(&def.name)
        {
            self.error(
                "E-LS-DUP",
                def.span,
                format!("type `{}` is already defined", def.name),
            );
            return;
        }
        self.check_generic_names(&def.generics, def.span);
        let mut seen = BTreeSet::new();
        for (name, _, span) in &def.fields {
            if !seen.insert(name.clone()) {
                self.error("E-LS-DUP", *span, format!("duplicate field `{}`", name));
            }
        }
        self.structs.insert(
            def.name.clone(),
            StructInfo {
                generics: def.generics.clone(),
                fields: def
                    .fields
                    .iter()
                    .map(|(n, t, _)| (n.clone(), t.clone()))
                    .collect(),
                span: def.span,
            },
        );
    }

    fn register_enum(&mut self, def: &EnumDef) {
        if self.structs.contains_key(&def.name)
            || self.enums.contains_key(&def.name)
            || is_builtin_type(&def.name)
        {
            self.error(
                "E-LS-DUP",
                def.span,
                format!("type `{}` is already defined", def.name),
            );
            return;
        }
        self.check_generic_names(&def.generics, def.span);
        let mut seen = BTreeSet::new();
        for v in &def.variants {
            if !seen.insert(v.name.clone()) {
                self.error(
                    "E-LS-DUP",
                    v.span,
                    format!("duplicate variant `{}`", v.name),
                );
            }
        }
        self.enums.insert(
            def.name.clone(),
            EnumInfo {
                generics: def.generics.clone(),
                variants: def.variants.clone(),
                span: def.span,
            },
        );
    }

    fn register_fn(&mut self, def: &FnDef) {
        if self.functions.contains_key(&def.name) {
            self.error(
                "E-LS-DUP",
                def.span,
                format!("function `{}` is already defined", def.name),
            );
            return;
        }
        self.check_generic_names(&def.generics, def.span);
        let mut seen = BTreeSet::new();
        for p in &def.params {
            if !seen.insert(p.name.clone()) {
                self.error(
                    "E-LS-DUP",
                    p.span,
                    format!("duplicate parameter `{}`", p.name),
                );
            }
        }
        self.functions.insert(
            def.name.clone(),
            FnInfo {
                generics: def.generics.clone(),
                params: def.params.clone(),
                ret: def.ret.clone(),
                effects: def.effects.iter().cloned().collect(),
                span: def.span,
            },
        );
    }

    fn check_generic_names(&mut self, generics: &[GenericParam], span: Span) {
        let mut seen = BTreeSet::new();
        for g in generics {
            if !seen.insert(g.name.clone()) {
                self.error(
                    "E-LS-DUP",
                    g.span,
                    format!("duplicate generic parameter `{}`", g.name),
                );
            }
            if !is_known_trait(&g.bounds) {
                self.error(
                    "E-LS-TRAIT",
                    g.span,
                    format!(
                        "unknown trait bound(s) on `{}`: {}",
                        g.name,
                        g.bounds.join(", ")
                    ),
                );
            }
        }
        let _ = span;
    }

    /// SD5 (08 s1): ISR declaration face - `#[irq(level = N)]` requires
    /// a well-formed level and the `Irq` effect on the signature
    /// (00 s4.7 rule 4: Irq effects must be on ISR signatures).
    fn check_isr_decl(&mut self, def: &FnDef) {
        if def.isr_level.is_none() {
            return;
        }
        match def.isr_level {
            Some(level) => {
                if level > 7 {
                    self.error(
                        "E-LS-IRQ",
                        def.span,
                        format!(
                            "ISR `{}` irq level {} out of range (0..=7)",
                            def.name, level
                        ),
                    );
                }
            }
            None => {
                self.error(
                    "E-LS-IRQ",
                    def.span,
                    "irq attribute without a well-formed level = N argument",
                );
            }
        }
        if !def.effects.iter().any(|e| e == "Irq") {
            self.error(
                "E-LS-IRQ",
                def.span,
                format!("ISR `{}` must declare eff(Irq) on its signature", def.name),
            );
        }
    }

    fn register_extern(&mut self, def: &ExternDef) {
        // SD3 (08 §1 P-A, §8 裁定 1): known-ABI set on the pilot surface.
        // "C" = stable C ABI (layout sites follow S1 bindgen); "host" =
        // the interpreter's built-in host table (the base host-ABI table's
        // isomorphic predecessor, 07 §3.1). Unknown strings are rejected
        // statically rather than silently mis-bound.
        if !matches!(def.abi.as_str(), "C" | "host") {
            self.error(
                "E-LS-ABI",
                def.span,
                format!("unknown ABI `{}` (known: \"C\", \"host\")", def.abi),
            );
        }
        if self.functions.contains_key(&def.name)
            || self.statics.contains_key(&def.name)
            || self.externs.contains_key(&def.name)
        {
            self.error(
                "E-LS-ABI",
                def.span,
                format!("extern `{}` clashes with a local definition", def.name),
            );
            return;
        }
        self.externs.insert(def.name.clone(), def.clone());
    }

    fn check_decl_bounds(&mut self, program: &Program) {
        for def in &program.structs {
            let map = param_map(&def.generics);
            let params = bound_map(&def.generics);
            for (_, ty, span) in &def.fields {
                let mut constraints = Vec::new();
                self.collect_type_constraints(ty, &map, &params, *span, &mut constraints);
                self.solve_constraints(&constraints, &params);
            }
        }
        for def in &program.enums {
            let map = param_map(&def.generics);
            let params = bound_map(&def.generics);
            for v in &def.variants {
                for ty in &v.payload {
                    let mut constraints = Vec::new();
                    self.collect_type_constraints(ty, &map, &params, v.span, &mut constraints);
                    self.solve_constraints(&constraints, &params);
                }
            }
        }
    }

    fn check_fn(&mut self, def: &FnDef) {
        let ambient_name = format!("fn@{}#{}", def.name, self.region_serial);
        self.region_serial += 1;
        let ambient = match self.regions.add_child(ambient_name, &self.region_thread) {
            Ok(r) => r,
            Err(e) => {
                self.error("E-LS-REGION", def.span, format!("region error: {:?}", e));
                return;
            }
        };
        let generics = def
            .generics
            .iter()
            .map(|g| (g.name.clone(), g.bounds.iter().cloned().collect()))
            .collect::<BTreeMap<_, BTreeSet<_>>>();
        let mut ctx = FnCtx {
            name: def.name.clone(),
            ret: def.ret.clone(),
            ambient: ambient.clone(),
            current_region: ambient.clone(),
            generics,
            scopes: vec![BTreeMap::new()],
            region_names: vec![vec![
                ("static".to_string(), self.region_static.clone()),
                ("heap".to_string(), self.region_heap.clone()),
                ("thread".to_string(), self.region_thread.clone()),
                ("$fn".to_string(), ambient.clone()),
            ]],
            used_effects: BTreeSet::new(),
            constraints: Vec::new(),
            comptime_depth: 0,
            unsafe_depth: 0,
            loop_depth: 0,
            frozen: BTreeSet::new(),
            borrowed: BTreeSet::new(),
            guards: Vec::new(),
        };
        for p in &def.params {
            ctx.insert(
                p.name.clone(),
                VarInfo {
                    ty: p.ty.clone(),
                    mode: p.mode,
                    region: ambient.clone(),
                    footprint: [ambient.clone()].into_iter().collect(),
                    moved: false,
                    borrowed: false,
                    buffer: None,
                    allocations: Vec::new(),
                    init: true,
                },
            );
        }
        // Requires clauses may only read parameters and must be pure.
        let mut contract_ctx_effects = BTreeSet::new();
        for req in &def.requires {
            let mut effects = BTreeSet::new();
            // Save diagnostic count to suppress unknown errors in requires
            // (audit primitives like is_aligned, contains are external)
            let diag_before = self.diagnostics.len();
            let ty = self.infer(req, &mut ctx, &mut effects);
            // Remove unknown-name/function diagnostics from requires
            let suppressed = self.diagnostics[diag_before..]
                .iter()
                .filter(|d| {
                    d.code == "E-LS-UNBOUND"
                        && (d.message.contains("unknown name")
                            || d.message.contains("unknown function"))
                })
                .count();
            self.diagnostics
                .truncate(self.diagnostics.len() - suppressed);
            // Enforce bool on requires, but skip if type is Error (from unknown audit primitives)
            if !matches!(self.resolve(&ty.ty), Ty::Bool | Ty::Error) {
                self.expect_bool(&ty.ty, req.span, "requires");
            }
            contract_ctx_effects.extend(effects);
        }
        if !contract_ctx_effects.is_empty() {
            self.error(
                "E-LS-EFFECT",
                def.span,
                format!(
                    "requires clauses must be pure, found {}",
                    join_set(&contract_ctx_effects)
                ),
            );
        }
        let save_effects = ctx.used_effects.clone();
        ctx.used_effects = BTreeSet::new();
        // Ensures clauses additionally see `result`.
        ctx.insert(
            "result".to_string(),
            VarInfo {
                ty: def.ret.clone(),
                mode: ParamMode::Val,
                region: ambient.clone(),
                footprint: [ambient.clone()].into_iter().collect(),
                moved: false,
                borrowed: false,
                buffer: None,
                allocations: Vec::new(),
                init: true,
            },
        );
        let mut ensures_effects = BTreeSet::new();
        for ens in &def.ensures {
            let mut effects = BTreeSet::new();
            // Save diagnostic count to suppress unknown-name errors in ensures
            // (pattern bindings like Ok(v) => v.len are not real variable lookups)
            let diag_before = self.diagnostics.len();
            let ty = self.infer(ens, &mut ctx, &mut effects);
            // Remove "unknown name" diagnostics from ensures pattern bindings
            let suppressed = self.diagnostics[diag_before..]
                .iter()
                .filter(|d| {
                    d.code == "E-LS-UNBOUND"
                        && (d.message.contains("unknown name")
                            || d.message.contains("unknown function"))
                })
                .count();
            self.diagnostics
                .truncate(self.diagnostics.len() - suppressed);
            // ensures clauses can be Bool, Result, or Option patterns
            match self.resolve(&ty.ty) {
                Ty::Bool => {}
                Ty::Result(_, _) | Ty::Option(_) => {}
                other => {
                    self.error(
                        "E-LS-TYPE",
                        ens.span,
                        format!("ensures must be `Bool` or `Result`, found `{}`", other),
                    );
                }
            }
            ensures_effects.extend(effects);
        }
        ctx.used_effects = save_effects;
        if !ensures_effects.is_empty() {
            self.error(
                "E-LS-EFFECT",
                def.span,
                format!(
                    "ensures clauses must be pure, found {}",
                    join_set(&ensures_effects)
                ),
            );
        }

        let mark = self.arena.mark();
        self.in_fn_body = true;
        self.check_block(&def.body, &mut ctx);
        self.in_fn_body = false;
        let _ = self.arena.reset_to(mark);
        if ctx.used_effects.iter().any(|e| !def.effects.contains(e)) {
            let missing = ctx
                .used_effects
                .iter()
                .filter(|e| !def.effects.contains(*e))
                .cloned()
                .collect::<BTreeSet<_>>();
            self.error(
                "E-LS-EFFECT",
                def.span,
                format!(
                    "function `{}` uses undeclared effect(s): {}",
                    def.name,
                    join_set(&missing)
                ),
            );
        }
        let constraints = std::mem::take(&mut ctx.constraints);
        self.solve_constraints(&constraints, &ctx.generics);
        for (name, info) in ctx.scopes.first().cloned().unwrap_or_default() {
            if name != "result" {
                self.check_binding_resolved(&info.ty, def.span, &format!("parameter `{}`", name));
            }
        }
    }

    // -- declarations / traits ------------------------------------------------

    fn check_static(&mut self, def: &StaticDef) {
        let generics = BTreeSet::new();
        self.check_type(&def.ty, def.span, &generics);
        let mut ctx = FnCtx {
            name: format!("static@{}", def.name),
            ret: Ty::Unit,
            ambient: self.region_static.clone(),
            current_region: self.region_static.clone(),
            generics: BTreeMap::new(),
            scopes: vec![BTreeMap::new()],
            region_names: vec![vec![
                ("static".to_string(), self.region_static.clone()),
                ("heap".to_string(), self.region_heap.clone()),
                ("thread".to_string(), self.region_thread.clone()),
            ]],
            used_effects: BTreeSet::new(),
            constraints: Vec::new(),
            comptime_depth: 0,
            unsafe_depth: 0,
            loop_depth: 0,
            frozen: BTreeSet::new(),
            borrowed: BTreeSet::new(),
            guards: Vec::new(),
        };
        let mut effects = BTreeSet::new();
        let init = self.infer(&def.init, &mut ctx, &mut effects);
        self.unify(&def.ty, &init.ty, def.span);
        self.statics.insert(
            def.name.clone(),
            VarInfo {
                ty: def.ty.clone(),
                mode: ParamMode::Val,
                region: self.region_static.clone(),
                footprint: [self.region_static.clone()].into_iter().collect(),
                moved: false,
                borrowed: false,
                buffer: None,
                allocations: Vec::new(),
                init: true,
            },
        );
    }

    fn check_binding_resolved(&mut self, ty: &Ty, span: Span, what: &str) {
        let ty = self.resolve(ty);
        if let Some(var) = first_unresolved(&ty) {
            self.error(
                "E-LS-INFER",
                span,
                format!(
                    "cannot infer type of {}: unresolved type variable ?{}",
                    what, var
                ),
            );
        }
    }

    fn type_exists(&mut self, ty: &Ty, span: Span) -> bool {
        if let Ty::Named(name, _) = ty {
            if is_builtin_type(name) {
                return true;
            }
        }
        match ty {
            Ty::Named(name, args) if name == "AllocError" || name == "Error" => {
                if args.is_empty() {
                    return true;
                }
                self.diagnostics.push(err(
                    "E-LS-ARITY",
                    span.start,
                    span.end,
                    format!("type `{}` expects no type arguments", name),
                ));
                false
            }
            Ty::Named(name, args) => {
                let Some(info) = self
                    .structs
                    .get(name)
                    .map(|s| s.generics.len())
                    .or_else(|| self.enums.get(name).map(|e| e.generics.len()))
                else {
                    self.error_fix(
                        "E-LS-UNKNOWN-TYPE",
                        span,
                        format!("unknown type `{}`", name),
                        format!("fix the type name `{}` or declare it at module level", name),
                    );
                    return false;
                };
                if info != args.len() {
                    self.diagnostics.push(err(
                        "E-LS-ARITY",
                        span.start,
                        span.end,
                        format!(
                            "type `{}` expects {} type argument(s), got {}",
                            name,
                            info,
                            args.len()
                        ),
                    ));
                    return false;
                }
                true
            }
            Ty::Slice(t) | Ty::Buffer(t) | Ty::Option(t) => self.type_exists(t, span),
            Ty::Result(t, e) => self.type_exists(t, span) && self.type_exists(e, span),
            Ty::Mode(_, t) | Ty::Atomic(t) | Ty::Array(t, _) | Ty::Lock(t, _) | Ty::Guard(t, _) => {
                self.type_exists(t, span)
            }
            Ty::Const(_) | Ty::JoinHandle => true,
            _ => true,
        }
    }

    fn check_type(&mut self, ty: &Ty, span: Span, generics: &BTreeSet<String>) {
        match ty {
            Ty::Param(name) => {
                if !generics.contains(name) {
                    self.error(
                        "E-LS-UNKNOWN-TYPE",
                        span,
                        format!("type parameter `{}` is not in scope", name),
                    );
                }
            }
            Ty::Named(_, args) => {
                if !self.type_exists(ty, span) {
                    return;
                }
                for a in args {
                    self.check_type(a, span, generics);
                }
            }
            Ty::Slice(t) | Ty::Buffer(t) | Ty::Option(t) => self.check_type(t, span, generics),
            Ty::Result(t, e) => {
                self.check_type(t, span, generics);
                self.check_type(e, span, generics);
            }
            Ty::Mode(_, t) | Ty::Atomic(t) | Ty::Array(t, _) | Ty::Lock(t, _) | Ty::Guard(t, _) => {
                self.check_type(t, span, generics)
            }
            _ => {}
        }
    }

    fn check_block(&mut self, block: &Block, ctx: &mut FnCtx) {
        ctx.scopes.push(BTreeMap::new());
        ctx.region_names.push(Vec::new());
        let guard_mark = ctx.guards.len();
        let mark = self.arena.mark();
        for stmt in &block.stmts {
            self.check_stmt(stmt, ctx);
        }
        // A-11 (s0-prime-review #11): at the end of the function's own
        // body block — before its scope is popped — scan the body's
        // bindings (plus the parameter layer) for non-Copy owned values
        // that were never moved or explicitly dropped.  `_` bindings are
        // deliberate sinks.  Nested blocks never run this scan: their
        // bindings die with the block, which is the explicit scope
        // model, not an implicit drop.
        if self.in_fn_body && self.profile_kernel {
            self.in_fn_body = false; // run once, at the function body only
            let mut body = ctx.scopes.last().cloned().unwrap_or_default();
            if ctx.scopes.len() >= 2 {
                if let Some(params) = ctx.scopes.first().cloned() {
                    for (n, v) in params {
                        body.entry(n).or_insert(v);
                    }
                }
            }
            let fn_span = block.span;
            for (name, info) in body {
                if name == "_" || !info.init {
                    continue;
                }
                if info.mode == ParamMode::Owned && !info.moved && !self.is_copy(&info.ty) {
                    self.error_fix(
                        "E-LS-DROP",
                        fn_span,
                        format!(
                            "kernel profile: `{}` is implicitly dropped at the end of the function; non-Copy owned values need an explicit `drop`",
                            name
                        ),
                        format!("add `drop {name};` before the end of the function"),
                    );
                }
            }
        }
        let _ = self.arena.reset_to(mark);
        ctx.guards.truncate(guard_mark);
        ctx.region_names.pop();
        ctx.scopes.pop();
    }

    fn check_stmt(&mut self, stmt: &Stmt, ctx: &mut FnCtx) {
        match stmt {
            Stmt::Let {
                name,
                ann,
                init,
                span,
            } => {
                let mut effects = BTreeSet::new();
                let (ty, region, footprint, buffer, allocations) = if let Some(expr) = init {
                    self.check_plain_shared(expr, expr.span, ctx);
                    let inferred = self.infer(expr, ctx, &mut effects);
                    self.check_move(expr, &inferred.ty, ctx, expr.span, "initializer");
                    let ty = if let Some(ann) = ann {
                        let set = self.generic_set(ctx);
                        self.check_type(ann, *span, &set);
                        if !self.unify(ann, &inferred.ty, *span) {
                            self.error_fix(
                                "E-LS-TYPE",
                                *span,
                                format!(
                                    "let `{}` annotation `{}` does not match initializer `{}`",
                                    name, ann, inferred.ty
                                ),
                                format!(
                                    "add type annotation `{}` or fix the initializer",
                                    inferred.ty
                                ),
                            );
                        }
                        ann.clone()
                    } else {
                        let resolved = self.resolve(&inferred.ty);
                        if first_unresolved(&resolved).is_some() {
                            self.error(
                                "E-LS-INFER",
                                *span,
                                format!("cannot infer type of `{}`: add a type annotation", name),
                            );
                        }
                        resolved
                    };
                    (
                        ty,
                        inferred.region,
                        inferred.footprint,
                        inferred.buffer,
                        inferred.allocations,
                    )
                } else {
                    // M-5: uninit declaration `let x: T;`
                    let ty = if let Some(ann) = ann {
                        let set = self.generic_set(ctx);
                        self.check_type(ann, *span, &set);
                        ann.clone()
                    } else {
                        self.error(
                            "E-LS-INFER",
                            *span,
                            format!(
                                "cannot infer type of `{}`: add a type annotation or initializer",
                                name
                            ),
                        );
                        Ty::Error
                    };
                    (
                        ty,
                        Some(ctx.current_region.clone()),
                        BTreeSet::new(),
                        None,
                        Vec::new(),
                    )
                };
                let region = region.unwrap_or_else(|| ctx.current_region.clone());
                ctx.insert(
                    name.clone(),
                    VarInfo {
                        ty: ty.clone(),
                        mode: ParamMode::Owned,
                        region,
                        footprint,
                        moved: false,
                        borrowed: false,
                        buffer,
                        allocations,
                        init: init.is_some(),
                    },
                );
                self.merge_effects(ctx, &effects);
                let _ = ty;
            }
            Stmt::Region { name, body, span } => {
                if ctx.visible_region(name).is_some() {
                    self.error(
                        "E-LS-REGION",
                        *span,
                        format!("region `{}` shadows an active region", name),
                    );
                }
                let parent = ctx
                    .region_names
                    .iter()
                    .rev()
                    .flat_map(|scope| scope.iter().rev())
                    .next()
                    .map(|(_, r)| r.clone())
                    .unwrap_or_else(|| ctx.current_region.clone());
                let unique = format!("{}#{}", name, self.region_serial);
                self.region_serial += 1;
                let region = match self.regions.add_child(unique, &parent) {
                    Ok(r) => r,
                    Err(e) => {
                        self.error("E-LS-REGION", *span, format!("region error: {:?}", e));
                        return;
                    }
                };
                self.region_count += 1;
                let mark = self.arena.mark();
                let saved_region = ctx.current_region.clone();
                ctx.current_region = region.clone();
                ctx.region_names.push(vec![(name.clone(), region)]);
                self.check_block(body, ctx);
                ctx.region_names.pop();
                ctx.current_region = saved_region;
                let reclaimed = self.arena.reset_to(mark).unwrap_or(0);
                let _ = reclaimed;
            }
            Stmt::Return { value, span } => {
                let mut effects = BTreeSet::new();
                if let Some(value) = value {
                    let inferred = self.infer(value, ctx, &mut effects);
                    let ret = self.resolve(&ctx.ret);
                    if !self.unify(&ret, &inferred.ty, *span) {
                        self.error(
                            "E-LS-TYPE",
                            *span,
                            format!(
                                "return type `{}` does not match value `{}`",
                                ret, inferred.ty
                            ),
                        );
                    }
                    self.check_escape(&inferred, ctx, *span, "return value");
                    self.check_move(value, &inferred.ty, ctx, *span, "return value");
                } else if !matches!(self.resolve(&ctx.ret), Ty::Unit) {
                    self.error(
                        "E-LS-TYPE",
                        *span,
                        format!("function must return `{}`", ctx.ret),
                    );
                }
                self.merge_effects(ctx, &effects);
            }
            // F1: loop-control statements — legal only inside a loop
            // body (While/For check their bodies at loop_depth+1). The
            // code keeps the E5-registered reject face (the corpus
            // negative's EXPECT line pins E-LS-UNBOUND).
            Stmt::Break(span) => {
                if ctx.loop_depth == 0 {
                    self.error_fix(
                        "E-LS-UNBOUND",
                        *span,
                        "`break` outside a loop".to_string(),
                        "move the `break` inside a `while`/`for` body or remove it".to_string(),
                    );
                }
            }
            Stmt::Continue(span) => {
                if ctx.loop_depth == 0 {
                    self.error_fix(
                        "E-LS-UNBOUND",
                        *span,
                        "`continue` outside a loop".to_string(),
                        "move the `continue` inside a `while`/`for` body or remove it".to_string(),
                    );
                }
            }
            Stmt::If {
                cond,
                then_block,
                else_block,
                span,
            } => {
                let mut effects = BTreeSet::new();
                let ty = self.infer(cond, ctx, &mut effects);
                self.expect_bool(&ty.ty, cond.span, "if condition");
                self.merge_effects(ctx, &effects);
                // M-5: path-sensitive definite-assignment merge
                let saved_scopes = ctx.scopes.clone();
                self.check_block(then_block, ctx);
                let then_scopes = ctx.scopes.clone();
                ctx.scopes = saved_scopes;
                let else_scopes = if let Some(block) = else_block {
                    self.check_block(block, ctx);
                    ctx.scopes.clone()
                } else {
                    // No else: variables not init in then are uninit after if
                    then_scopes.clone()
                };
                // Merge: init only if init in both branches
                if then_scopes.len() == else_scopes.len() {
                    for (i, (then_scope, else_scope)) in
                        then_scopes.iter().zip(else_scopes.iter()).enumerate()
                    {
                        for (name, then_info) in then_scope {
                            if let Some(else_info) = else_scope.get(name) {
                                let merged_init = then_info.init && else_info.init;
                                let mut merged = then_info.clone();
                                merged.init = merged_init;
                                ctx.scopes[i].insert(name.clone(), merged);
                            }
                            // else branch doesn't have the var: uninit after if
                        }
                    }
                }
                let _ = span;
            }
            Stmt::While { cond, body, .. } => {
                let mut effects = BTreeSet::new();
                let ty = self.infer(cond, ctx, &mut effects);
                self.expect_bool(&ty.ty, cond.span, "while condition");
                self.merge_effects(ctx, &effects);
                // F1: the body is a loop context (break/continue legal)
                ctx.loop_depth += 1;
                self.check_block(body, ctx);
                ctx.loop_depth -= 1;
            }
            Stmt::For {
                pattern,
                iterable,
                body,
                span,
            } => {
                // G4-6: for/Iterator protocol — iterable must be Range/Slice/Iterator
                let mut effects = BTreeSet::new();
                let inferred = self.infer(iterable, ctx, &mut effects);
                let iter_ty = self.resolve(&inferred.ty);
                let valid = matches!(iter_ty, Ty::Named(ref n, _) if n == "Range" || n == "Slice" || n == "Iterator")
                    || matches!(iter_ty, Ty::Slice(_));
                if !valid {
                    self.error(
                        "E-LS-FOR",
                        *span,
                        format!(
                            "for loop requires Range/Slice/Iterator, found `{}`",
                            iter_ty
                        ),
                    );
                }
                self.merge_effects(ctx, &effects);
                // Check pattern binding
                // F1: the body is a loop context (break/continue legal)
                ctx.loop_depth += 1;
                if pattern != "_" {
                    ctx.scopes.push(BTreeMap::new());
                    ctx.insert(
                        pattern.clone(),
                        VarInfo {
                            ty: Ty::Int,
                            mode: ParamMode::Owned,
                            region: ctx.current_region.clone(),
                            footprint: BTreeSet::new(),
                            moved: false,
                            borrowed: false,
                            buffer: None,
                            allocations: Vec::new(),
                            init: true,
                        },
                    );
                    self.check_block(body, ctx);
                    ctx.scopes.pop();
                } else {
                    self.check_block(body, ctx);
                }
                ctx.loop_depth -= 1;
            }
            Stmt::Comptime { body, span } => {
                // G4-4: comptime evaluation with fuel
                let fuel = self.comptime_fuel;
                if fuel == 0 {
                    self.error(
                        "E-LS-COMPTIME",
                        *span,
                        "comptime evaluation exceeded fuel limit",
                    );
                }
                self.comptime_fuel = fuel.saturating_sub(1);
                ctx.comptime_depth += 1;
                self.check_block(body, ctx);
                ctx.comptime_depth -= 1;
                self.comptime_fuel = fuel;
                let _ = span;
            }
            Stmt::Drop { value, span } => {
                let mut effects = BTreeSet::new();
                let inferred = self.infer(value, ctx, &mut effects);
                if self.is_copy(&inferred.ty) {
                    self.error(
                        "E-LS-TYPE",
                        *span,
                        format!(
                            "drop requires an owning non-Copy place, found `{}`",
                            inferred.ty
                        ),
                    );
                }
                self.check_live_use(value, ctx, *span, "drop");
                self.check_move(value, &inferred.ty, ctx, *span, "drop");
                if inferred.allocations.is_empty() {
                    if let Some(state) = inferred.buffer {
                        self.reclaim_buffer(&state);
                    }
                } else {
                    self.reclaim_allocations(&inferred.allocations);
                }
                self.merge_effects(ctx, &effects);
            }
            Stmt::Borrow {
                mutable,
                place,
                alias,
                body,
                span,
            } => {
                let mut effects = BTreeSet::new();
                let base = self.infer(place, ctx, &mut effects);
                self.merge_effects(ctx, &effects);
                let target = place_of(place);
                if target.is_none() {
                    self.error("E-LS-MODE", *span, "borrow requires a place");
                }
                if let Some(p) = &target {
                    ctx.borrowed.insert(p.clone());
                }
                let inner = match self.resolve(&base.ty) {
                    Ty::Mode(_, t) => *t,
                    t => t,
                };
                let alias_ty = Ty::Mode(
                    if *mutable { ModeTag::Ref } else { ModeTag::Val },
                    Box::new(inner),
                );
                ctx.scopes.push(BTreeMap::new());
                ctx.insert(
                    alias.clone(),
                    VarInfo {
                        ty: alias_ty,
                        mode: if *mutable {
                            ParamMode::Ref
                        } else {
                            ParamMode::Val
                        },
                        region: ctx.ambient.clone(),
                        // A borrow aliases the target place: its footprint is
                        // the target's region (A-5: nested refs are tracked).
                        footprint: base.footprint.clone(),
                        moved: false,
                        borrowed: false,
                        buffer: None,
                        allocations: Vec::new(),
                        init: true,
                    },
                );
                self.check_block(body, ctx);
                ctx.scopes.pop();
                if let Some(p) = target {
                    ctx.borrowed.remove(&p);
                }
            }
            Stmt::Assign {
                place,
                op,
                value,
                span,
            } => {
                let mut effects = BTreeSet::new();
                let base = self.infer(place, ctx, &mut effects);
                let target = place_of(place);
                if let Some(p) = &target {
                    let frozen = ctx.frozen.iter().any(|q| q.overlaps(p));
                    let borrowed = ctx.borrowed.iter().any(|q| q.overlaps(p));
                    if frozen || borrowed {
                        self.error(
                            "E-LS-ALIAS",
                            *span,
                            format!("cannot write `{}`: a live alias covers this place", p),
                        );
                    }
                    if let Some(info) = ctx.lookup(&p.root) {
                        if var_mode(info) == Some(ModeTag::Shared) && ctx.guards.is_empty() {
                            self.error(
                                "E-LS-RACE",
                                *span,
                                format!(
                                    "write to `{}` requires an atomic operation or a live Guard",
                                    p
                                ),
                            );
                        }
                    }
                }
                if op != "=" {
                    self.check_plain_shared(place, *span, ctx);
                }
                let v = self.infer(value, ctx, &mut effects);
                self.unify(&base.ty, &v.ty, value.span);
                // A-17 (s0-prime-review #17): store-site region escape
                // (E-LS-REGION-ESCAPE, third site next to return/Buffer.push).
                // A value whose footprint contains R may only be stored into
                // a field/element of a place whose root region outlives R, or
                // into a global static (which never does).  Plain local
                // rebinding is not checked here: that path is covered by the
                // let-binding/return/push sites.
                let store_target = match &place.kind {
                    ExprKind::Field(..) | ExprKind::Index { .. } => true,
                    ExprKind::Var(name) => ctx.lookup(name).is_none(),
                    _ => false,
                };
                if store_target {
                    let dst = base
                        .region
                        .clone()
                        .unwrap_or_else(|| ctx.current_region.clone());
                    // Region constraint `∃src ∈ footprint: src ⊑ dst` (06 DoD 5)
                    if !v.footprint.is_empty() {
                        self.region_stats.constraints += 1;
                    }
                    if let Some(src) = v
                        .footprint
                        .iter()
                        .find(|src| !self.regions.can_store(src, &dst))
                    {
                        self.region_stats.failed += 1;
                        // A-4 (s0-prime-review #4): a `ref`-typed value stored
                        // beyond the lifetime of what it borrows is a lifetime
                        // escape (E-LS-ESCAPE, 00 s4.9); every other
                        // footprint-bearing value escapes by region
                        // (E-LS-REGION-ESCAPE).
                        let (code, msg, fixit) = if self.ty_has_ref(&self.resolve(&v.ty), 4) {
                            (
                                    "E-LS-ESCAPE",
                                    format!(
                                        "ref with lifetime `{}` cannot be stored in a place of region `{}`; core (1 minimal): [store: `{}` ⊑ `{}`]",
                                        src.0, dst.0, dst.0, src.0
                                    ),
                                    "promote the value to a longer-lived region (e.g. `heap`), or copy it".to_string(),
                                )
                        } else {
                            (
                                    "E-LS-REGION-ESCAPE",
                                    format!(
                                        "value with region `{}` cannot be stored in a place of region `{}`; core (1 minimal): [store: `{}` ⊑ `{}`]",
                                        src.0, dst.0, dst.0, src.0
                                    ),
                                    "store the value in a region that outlives it (e.g. `heap`), or copy it".to_string(),
                                )
                        };
                        self.diagnostics.push(err_fix(
                            code,
                            value.span.start,
                            value.span.end,
                            msg,
                            fixit,
                        ));
                    }
                }
                self.check_move(value, &v.ty, ctx, value.span, "assignment");
                self.merge_effects(ctx, &effects);
            }
            Stmt::Unsafe { body, span } => {
                // A-7: the body of an `unsafe` block is checked like any
                // other block, but with the raw-memory allowance on.
                let _ = span;
                ctx.unsafe_depth += 1;
                self.check_block(body, ctx);
                ctx.unsafe_depth -= 1;
            }
            Stmt::Expr(expr) => {
                let mut effects = BTreeSet::new();
                self.check_plain_shared(expr, expr.span, ctx);
                let ty = self.infer(expr, ctx, &mut effects);
                let resolved = self.resolve(&ty.ty);
                if first_unresolved(&resolved).is_some() {
                    self.error(
                        "E-LS-INFER",
                        expr.span,
                        "cannot infer type of expression result",
                    );
                }
                self.merge_effects(ctx, &effects);
            }
        }
    }

    fn generic_set(&self, ctx: &FnCtx) -> BTreeSet<String> {
        ctx.generics.keys().cloned().collect()
    }

    fn merge_effects(&mut self, ctx: &mut FnCtx, effects: &BTreeSet<String>) {
        for e in effects {
            if !is_known_effect(e) {
                continue;
            }
            ctx.used_effects.insert(e.clone());
        }
    }

    fn expect_bool(&mut self, ty: &Ty, span: Span, what: &str) {
        if !self.unify(&Ty::Bool, ty, span) {
            self.error(
                "E-LS-TYPE",
                span,
                format!("{} must be `Bool`, found `{}`", what, ty),
            );
        }
    }

    fn check_plain_shared(&mut self, expr: &Expr, span: Span, ctx: &FnCtx) {
        if let Some(place) = place_of(expr) {
            if let Some(info) = ctx.lookup(&place.root) {
                if var_mode(info) == Some(ModeTag::Shared) && ctx.guards.is_empty() {
                    self.error(
                        "E-LS-RACE",
                        span,
                        format!(
                            "plain access to `{}` requires an atomic operation or a live Guard",
                            place
                        ),
                    );
                }
            }
        }
    }

    fn transfer_mode(&self, expr: &Expr, ctx: &FnCtx) -> (Option<ModeTag>, BTreeSet<Region>) {
        match &expr.kind {
            ExprKind::Move(inner) => self.transfer_mode(inner, ctx),
            _ => {
                if let Some(place) = place_of(expr) {
                    if let Some(info) = ctx
                        .lookup(&place.root)
                        .or_else(|| self.statics.get(&place.root))
                    {
                        return (var_mode(info), info.footprint.clone());
                    }
                }
                (None, BTreeSet::new())
            }
        }
    }

    fn check_spawn(&mut self, inner: &Expr, ctx: &FnCtx) {
        let args: &[Expr] = match &inner.kind {
            ExprKind::Call { args, .. } => args,
            _ => {
                self.error("E-LS-MODE", inner.span, "spawn requires a call expression");
                return;
            }
        };
        for arg in args {
            let (mode, footprint) = self.transfer_mode(arg, ctx);
            match mode {
                Some(ModeTag::Iso) | Some(ModeTag::Atom) => {}
                // S1-5 (09 plan): the shared-visibility model extension -
                // shared values cross spawn by design (that is the shared
                // visibility model: one declaration, aliases in every
                // domain see one location). The plain-access discipline
                // (atomic ops or live Guards) still applies inside the
                // child domain.
                Some(ModeTag::Shared) => {}
                Some(ModeTag::Val) => {
                    // Region constraint `∃r ∈ footprint: r ⊑ thread` (06 DoD 5)
                    self.region_stats.constraints += 1;
                    if let Some(r) = footprint
                        .iter()
                        .find(|r| !self.regions.outlives(r, &self.region_thread))
                    {
                        self.region_stats.failed += 1;
                        self.error(
                            "E-LS-RACE",
                            arg.span,
                            format!(
                                "`val` field in region `{}` cannot cross a domain (requires thread ⊑ Rgn*(v))",
                                r.0
                            ),
                        );
                    }
                }
                // S1-5: untracked args (literals, fresh constructions -
                // transfer_mode finds no aliased var) are fresh values:
                // copied across the domain boundary, no transfer concern.
                None => {}
                Some(_) => self.error(
                    "E-LS-RACE",
                    arg.span,
                    "cross-domain transfer requires `iso`, `atom`, a region-safe `val`, or `shared`",
                ),
            }
        }
    }

    /// A-4 (s0-prime-review #4): does this type mention a `ref` anywhere —
    /// directly, through mode/slice/option wrappers, or through struct
    /// fields?  Used to dispatch store-site violations between
    /// `E-LS-ESCAPE` (lifetime escape of a reference) and
    /// `E-LS-REGION-ESCAPE` (region escape of a value).
    fn ty_has_ref(&self, ty: &Ty, depth: usize) -> bool {
        match ty {
            Ty::Mode(ModeTag::Ref, _) => true,
            Ty::Mode(_, inner)
            | Ty::Slice(inner)
            | Ty::Buffer(inner)
            | Ty::Option(inner)
            | Ty::Atomic(inner)
            | Ty::Array(inner, _)
            | Ty::Lock(inner, _)
            | Ty::Guard(inner, _) => self.ty_has_ref(inner, depth),
            Ty::Result(a, b) => self.ty_has_ref(a, depth) || self.ty_has_ref(b, depth),
            Ty::Named(name, args) => {
                if depth == 0 {
                    return false;
                }
                if let Some(info) = self.structs.get(name) {
                    if info
                        .fields
                        .iter()
                        .any(|(_, fty)| self.ty_has_ref(fty, depth - 1))
                    {
                        return true;
                    }
                }
                args.iter().any(|t| self.ty_has_ref(t, depth - 1))
            }
            _ => false,
        }
    }

    fn check_escape(&mut self, value: &Inferred, ctx: &FnCtx, span: Span, what: &str) {
        if value.footprint.is_empty() {
            return;
        }
        // Region constraint `∃r ∈ footprint: r ⊑ ambient` (06 DoD 5)
        self.region_stats.constraints += 1;
        let offending = value
            .footprint
            .iter()
            .find(|r| !self.regions.outlives(r, &ctx.ambient));
        if let Some(region) = offending {
            self.region_stats.failed += 1;
            {
                // Core: return requires `ambient ⊑ value_region`; the region
                // tree says `value_region ⊑ ambient`.  The single required
                // constraint is already unsatisfiable because `ambient` is a
                // fixed site-bound region, so the 1-element core is minimal.
                let witness = if self.regions.outlives(&ctx.ambient, region) {
                    format!(
                        "; witness: `{}` ⊑ `{}` (region nesting)",
                        region.0, ctx.ambient.0
                    )
                } else {
                    String::new()
                };
                self.diagnostics.push(err_fix(
                    "E-LS-REGION-ESCAPE",
                    span.start,
                    span.end,
                    format!(
                        "{} escapes region `{}` (function ambient is `{}`); core (1 minimal): [return: `{}` ⊑ `{}`]{}",
                        what, region.0, ctx.ambient.0, ctx.ambient.0, region.0, witness
                    ),
                    "copy the value, allocate it in `heap`, or narrow the returned region",
                ));
            }
        }
    }

    fn check_move(&mut self, expr: &Expr, ty: &Ty, ctx: &mut FnCtx, span: Span, what: &str) {
        if self.is_copy(ty) {
            return;
        }
        // S1-5 (09 plan): the shared-visibility model - a shared var is
        // aliased, never moved (sharing duplicates the alias; the
        // plain-access discipline applies inside the receiving domain).
        // Exempting shared vars here (not the copy lattice - a struct
        // wrapping a shared cell stays non-copy: moving it is still a
        // move of the outer ownership) keeps E-LS-MOVE sound on owned
        // receivers while letting shared cells cross spawn repeatedly.
        if let ExprKind::Var(name) = &expr.kind {
            if let Some(info) = ctx.lookup(name) {
                if var_mode(info) == Some(ModeTag::Shared) {
                    return;
                }
            }
        }
        let mut blocked = false;
        if let Some(place) = place_of(expr) {
            let frozen = ctx.frozen.iter().any(|q| q.overlaps(&place));
            let borrowed = ctx.borrowed.iter().any(|q| q.overlaps(&place));
            if frozen || borrowed {
                self.error(
                    "E-LS-ALIAS",
                    span,
                    format!("cannot move `{}` while it is borrowed or frozen", place),
                );
                blocked = true;
            }
        }
        if let ExprKind::Var(name) = &expr.kind {
            if let Some(info) = ctx.lookup(name) {
                if info.borrowed {
                    self.error(
                        "E-LS-ALIAS",
                        span,
                        format!("cannot move {} while `{}` has live slices", what, name),
                    );
                    blocked = true;
                } else if info.mode != ParamMode::Owned {
                    self.error(
                        "E-LS-MODE",
                        span,
                        format!(
                            "cannot move {} from `{}` parameter `{}`",
                            what,
                            match info.mode {
                                ParamMode::Val => "val",
                                ParamMode::Ref => "ref",
                                ParamMode::Owned => "owned",
                            },
                            name
                        ),
                    );
                } else if info.moved {
                    self.error("E-LS-MOVE", span, format!("use of moved value `{}`", name));
                }
            }
            if !blocked {
                if let Some(info) = ctx.lookup_mut(name) {
                    if info.mode == ParamMode::Owned {
                        info.moved = true;
                    }
                }
            }
        }
    }

    fn reclaim_allocations(&mut self, allocations: &[Allocation]) {
        let mut i = allocations.len();
        while i > 0 {
            i -= 1;
            let allocation = allocations[i];
            if allocation.offset + allocation.size == self.arena.used() {
                let _ = self.arena.reset_to(allocation.offset);
            }
        }
    }

    fn reclaim_buffer(&mut self, state: &BufferState) {
        let Some(allocation) = state.allocation else {
            return;
        };
        if allocation.offset + allocation.size == self.arena.used() {
            let _ = self.arena.reset_to(allocation.offset);
        }
    }

    fn check_live_use(&mut self, expr: &Expr, ctx: &FnCtx, span: Span, what: &str) {
        if let ExprKind::Var(name) = &expr.kind {
            if let Some(info) = ctx.lookup(name) {
                if info.moved {
                    self.error(
                        "E-LS-MOVE",
                        span,
                        format!("use of moved value `{}` as {}", name, what),
                    );
                }
            }
        }
    }

    fn infer(&mut self, expr: &Expr, ctx: &mut FnCtx, effects: &mut BTreeSet<String>) -> Inferred {
        if ctx.comptime_depth > 0 && !is_const_expr(expr) {
            self.error(
                "E-LS-COMPTIME",
                expr.span,
                "comptime block may only contain constant expressions",
            );
        }
        match &expr.kind {
            // SD2 (REQ-020): E-LS-MATCH — exhaustiveness over
            // program-declared enums. Built-in parametric enums
            // (Option/Result — dedicated Ty variants) and value-type
            // scrutinees are out of scope here (S1 face): skipping them
            // keeps this check sound without false positives (e.g. the
            // slab dossier `match l.head { Option.Some… }` must stay 0-diag).
            ExprKind::Match { scrutinee, arms } => {
                let scrut = self.infer(scrutinee, ctx, effects);
                let enum_variants: Option<(String, Vec<String>)> =
                    if let Ty::Named(name, _) = &scrut.ty {
                        self.enums.get(name).map(|info| {
                            (
                                name.clone(),
                                info.variants.iter().map(|v| v.name.clone()).collect(),
                            )
                        })
                    } else {
                        None
                    };
                if let Some((enum_name, variants)) = enum_variants {
                    let mut covered: Vec<String> = Vec::new();
                    let mut has_catch_all = false;
                    for arm in arms {
                        match &arm.pattern {
                            SurfacePattern::Wildcard => has_catch_all = true,
                            SurfacePattern::Variant { ty, name, args } => {
                                if ty.is_empty() {
                                    self.error(
                                        "E-LS-MATCH",
                                        expr.span,
                                        format!(
                                            "variant pattern must be written `{}.…`, found bare `{}`",
                                            enum_name, name
                                        ),
                                    );
                                } else if ty != &enum_name {
                                    self.error(
                                        "E-LS-MATCH",
                                        expr.span,
                                        format!(
                                            "pattern `{}.{}` does not match the match scrutinee type `{}`",
                                            ty, name, enum_name
                                        ),
                                    );
                                } else if !variants.contains(name) {
                                    self.error(
                                        "E-LS-MATCH",
                                        expr.span,
                                        format!("`{}` has no variant `{}`", enum_name, name),
                                    );
                                } else {
                                    // E7 (parity with the constructor face's
                                    // E-LS-ARITY): the pattern's sub-patterns
                                    // must bind exactly the variant's payload
                                    // slots - Rect(w, h): Rect(w) and
                                    // Rect(w, h, x) are both rejected
                                    if let Some(info) = self.enums.get(&enum_name) {
                                        if let Some(v) =
                                            info.variants.iter().find(|v| &v.name == name)
                                        {
                                            if v.payload.len() != args.len() {
                                                self.error(
                                                    "E-LS-ARITY",
                                                    expr.span,
                                                    format!(
                                                        "pattern {}.{} binds {} payload slot(s); the variant declares {}",
                                                        ty,
                                                        name,
                                                        args.len(),
                                                        v.payload.len()
                                                    ),
                                                );
                                            }
                                        }
                                    }
                                    if !covered.contains(name) {
                                        covered.push(name.clone());
                                    }
                                }
                            }
                            SurfacePattern::Opaque => {
                                // 00 §5.11 rule 1: variant patterns are the
                                // only form on an enum scrutinee (Type.Variant)
                                self.error(
                                    "E-LS-MATCH",
                                    expr.span,
                                    format!(
                                        "literal patterns cannot match enum scrutinee `{}` (use `{}.Variant` or `_`)",
                                        enum_name, enum_name
                                    ),
                                );
                            }
                        }
                    }
                    if !has_catch_all {
                        let missing: Vec<String> = variants
                            .iter()
                            .filter(|v| !covered.contains(v))
                            .cloned()
                            .collect();
                        if !missing.is_empty() {
                            let arms_txt = missing
                                .iter()
                                .map(|m| format!("`{}.{}`", enum_name, m))
                                .collect::<Vec<_>>()
                                .join(", ");
                            self.error_fix(
                                "E-LS-MATCH",
                                expr.span,
                                format!(
                                    "match on `{}` is not exhaustive; missing arm(s): {}",
                                    enum_name, arms_txt
                                ),
                                format!("add a match arm for: {}", arms_txt),
                            );
                        }
                    }
                }
                // Arm bodies surface as blocks (previously invisible).
                for arm in arms {
                    // E-Payload: register payload binding names in FnCtx
                    // before checking the arm body (Rect(w, h) => w * h)
                    if let SurfacePattern::Variant { ty, name, args } = &arm.pattern {
                        if !ty.is_empty() && !args.is_empty() {
                            if let Some(enum_info) = self.enums.get(ty) {
                                if let Some(variant) = enum_info.variants.iter().find(|v| &v.name == name) {
                                    for (i, arg) in args.iter().enumerate() {
                                        // binding name = the variant arg pattern's name
                                        // (one-segment variant pattern = binding name)
                                        if let SurfacePattern::Variant { ty: _, name: binding_name, args: _ } = arg {
                                            let payload_ty = variant.payload.get(i).cloned().unwrap_or(Ty::Int);
                                            ctx.insert(
                                                binding_name.clone(),
                                                VarInfo {
                                                    ty: payload_ty,
                                                    mode: ParamMode::Owned,
                                                    region: ctx.current_region.clone(),
                                                    footprint: BTreeSet::new(),
                                                    moved: false,
                                                    borrowed: false,
                                                    buffer: None,
                                                    allocations: Vec::new(),
                                                    init: true,
                                                },
                                            );
                                        }
                                    }
                                }
                            }
                        }
                    }
                    self.check_block(&arm.body, ctx);
                }
                // Value unification of arms is S1 scope; the match
                // expression itself infers as Unit.
                Inferred::plain(Ty::Unit)
            }
            ExprKind::Int(_) => Inferred::plain(Ty::Int),
            ExprKind::Bool(_) => Inferred::plain(Ty::Bool),
            ExprKind::Str(_) => Inferred::new(Ty::Str, Some(self.region_static.clone())),
            ExprKind::Range(_, _) => Inferred::plain(Ty::Named("Range".to_string(), Vec::new())),
            // E9-fix (array value face): `[a, b, c]` infers
            // `Array[T, N]` — N is the literal's element count, and
            // unify carries N in equality (an annotated `Array[Int, 4]`
            // against a 3-element literal is the honest length
            // mismatch). Elements must share one type; a mismatched
            // element reports E-LS-TYPE at its own position. An empty
            // literal has no inferable element type.
            ExprKind::Array(elems) => {
                if elems.is_empty() {
                    self.error(
                        "E-LS-TYPE",
                        expr.span,
                        "cannot infer the element type of an empty array literal (build with Array.zeroed(n))",
                    );
                    return Inferred::plain(Ty::Error);
                }
                let first = self.infer(&elems[0], ctx, effects);
                let elem_ty = first.ty;
                for e in &elems[1..] {
                    let t = self.infer(e, ctx, effects);
                    if !self.unify(&elem_ty, &t.ty, e.span) {
                        self.error(
                            "E-LS-TYPE",
                            e.span,
                            format!(
                                "array literal elements must share one type: expected `{}`, found `{}`",
                                elem_ty, t.ty
                            ),
                        );
                    }
                }
                Inferred::plain(Ty::Array(
                    Box::new(elem_ty),
                    elems.len() as u32,
                ))
            }
            ExprKind::Var(name) => {
                if name == "_" {
                    // Wildcard: infers as fresh type variable
                    return Inferred::plain(self.fresh_var());
                }
                if name == "Order" {
                    return Inferred::plain(Ty::Named("Order".to_string(), Vec::new()));
                }
                // Type names used as values (e.g., USize.MAX): return the type
                if is_builtin_type(name) {
                    return Inferred::plain(Ty::Named(name.clone(), Vec::new()));
                }
                if ctx.comptime_depth > 0 {
                    self.error(
                        "E-LS-COMPTIME",
                        expr.span,
                        format!("`{}` is not a compile-time constant", name),
                    );
                }
                if let Some(info) = ctx.lookup(name) {
                    // M-5: check definite-assignment (struct types zero-init)
                    let is_struct = matches!(&info.ty,
                        Ty::Named(n, _)
                        if self.structs.contains_key(n));
                    if !info.init && !is_struct {
                        self.error(
                            "E-LS-INIT",
                            expr.span,
                            format!("use of possibly uninitialized variable `{}`", name),
                        );
                    }
                    let mut value = Inferred::new(info.ty.clone(), Some(info.region.clone()));
                    value.footprint = info.footprint.clone();
                    value.buffer = info.buffer;
                    value.allocations = info.allocations.clone();
                    value
                } else if let Some(info) = self.statics.get(name) {
                    Inferred::new(info.ty.clone(), Some(info.region.clone()))
                } else {
                    self.error_fix(
                        "E-LS-UNBOUND",
                        expr.span,
                        format!("unknown name `{}`", name),
                        format!("declare `{}` before use, or fix the name", name),
                    );
                    Inferred::plain(Ty::Error)
                }
            }
            ExprKind::Field(recv, field) => {
                let base = self.infer(recv, ctx, effects);
                self.check_live_use(recv, ctx, expr.span, "field access");
                if let Ty::Guard(inner, _) = self.resolve(&base.ty) {
                    let inner = self.resolve(&inner);
                    if let Ty::Named(name, args) = inner {
                        if let Some(info) = self.structs.get(&name).cloned() {
                            let map = type_param_map(&info.generics, &args);
                            if let Some((_, fty)) = info.fields.iter().find(|(n, _)| n == field) {
                                return Inferred::new(substitute(fty, &map), base.region.clone())
                                    .extend_footprint(base.footprint.clone());
                            }
                        }
                    }
                }
                let mut base_ty = self.resolve(&base.ty);
                if let Ty::Mode(_, inner) = base_ty.clone() {
                    base_ty = self.resolve(&inner);
                }
                // shared[T] field access: look up field on inner type T
                if let Ty::Named(n, args) = base_ty.clone() {
                    if n == "shared" && args.len() == 1 {
                        base_ty = self.resolve(&args[0]);
                    }
                }
                // Mmio[T] field access: status -> type with .read() method
                if let Ty::Named(n, _) = &base_ty {
                    if n == "Mmio" && field == "status" {
                        return Inferred::plain(Ty::Named("MmioStatus".to_string(), Vec::new()));
                    }
                }
                if let Ty::Named(n, _) = &base_ty {
                    if n == "Order" {
                        return Inferred::plain(Ty::Named("OrderValue".to_string(), Vec::new()));
                    }
                    // Type constants: USize.MAX, Int.MAX, etc.
                    if field == "MAX" && is_unsigned_int(n) {
                        return Inferred::plain(Ty::Named("USize".to_string(), Vec::new()));
                    }
                    if field == "MAX" && n == "Int" {
                        return Inferred::plain(Ty::Int);
                    }
                }
                // Try struct field lookup first (handles .len/.cap as regular fields)
                if let Ty::Named(name, args) = base_ty.clone() {
                    if let Some(info) = self.structs.get(&name).cloned() {
                        let map = type_param_map(&info.generics, &args);
                        if let Some((_, fty)) = info.fields.iter().find(|(n, _)| n == field) {
                            let fty = substitute(&fty, &map);
                            return Inferred::new(
                                fty,
                                Some(base.region.unwrap_or_else(|| ctx.ambient.clone())),
                            )
                            .extend_footprint(base.footprint.clone());
                        }
                        self.error_fix(
                            "E-LS-UNKNOWN-FIELD",
                            expr.span,
                            format!("type `{}` has no field `{}`", name, field),
                            format!(
                                "fix the field name `{}` or add the field to `{}`",
                                field, name
                            ),
                        );
                        return Inferred::plain(Ty::Error);
                    }
                    // Builtin type field access (e.g., shared[SensorState].pending):
                    // return fresh type variable for unknown fields on builtin types
                    if is_builtin_type(name.as_str()) {
                        return Inferred::plain(self.fresh_var());
                    }
                }
                // Then check .len/.cap as special methods on Buffer/Slice/Str
                if field == "len" || field == "cap" {
                    let resolved = base_ty.clone();
                    let ok = if field == "cap" {
                        matches!(resolved, Ty::Buffer(_))
                    } else {
                        matches!(resolved, Ty::Buffer(_) | Ty::Slice(_) | Ty::Str)
                    };
                    if ok {
                        return Inferred::plain(Ty::Int);
                    }
                    self.error(
                        "E-LS-TYPE",
                        expr.span,
                        format!("`.{}` is not available on `{}`", field, base.ty),
                    );
                    return Inferred::plain(Ty::Error);
                }
                self.error_fix(
                    "E-LS-TYPE",
                    expr.span,
                    format!("`{}` has no field `{}`", base.ty, field),
                    format!("fix the field name `{}` or add it to the type", field),
                );
                Inferred::plain(Ty::Error)
            }
            ExprKind::Call {
                callee,
                type_args,
                args,
            } => self.infer_call(expr, callee, type_args, args, ctx, effects),
            ExprKind::Unary { op, value } => {
                let v = self.infer(value, ctx, effects);
                match op.as_str() {
                    "!" => {
                        self.expect_bool(&v.ty, expr.span, "operand of `!`");
                        Inferred::plain(Ty::Bool)
                    }
                    "-" => {
                        if !self.unify(&Ty::Int, &v.ty, expr.span) {
                            self.error(
                                "E-LS-TYPE",
                                expr.span,
                                format!("unary `-` requires `Int`, found `{}`", v.ty),
                            );
                        }
                        Inferred::plain(Ty::Int)
                    }
                    "*" => {
                        // A-7 (s0-prime-review #7): dereferencing a rawptr is
                        // a raw-memory operation and is only legal inside an
                        // `unsafe` block (00 s4.9: E-LS-UNSAFE).
                        match self.resolve(&v.ty) {
                            Ty::Mode(ModeTag::Raw, inner) => {
                                if ctx.unsafe_depth == 0 {
                                    self.error_fix(
                                        "E-LS-UNSAFE",
                                        expr.span,
                                        "rawptr dereference outside an `unsafe` block",
                                        "wrap the dereference in `unsafe { ... }`".to_string(),
                                    );
                                }
                                Inferred::plain(*inner)
                            }
                            other => {
                                self.error(
                                    "E-LS-TYPE",
                                    expr.span,
                                    format!("unary `*` requires a rawptr, found `{}`", other),
                                );
                                Inferred::plain(Ty::Error)
                            }
                        }
                    }
                    _ => Inferred::plain(Ty::Error),
                }
            }
            ExprKind::Binary { op, left, right } => {
                let l = self.infer(left, ctx, effects);
                let r = self.infer(right, ctx, effects);
                match op.as_str() {
                    "&&" | "||" => {
                        self.expect_bool(&l.ty, left.span, "left operand");
                        self.expect_bool(&r.ty, right.span, "right operand");
                        Inferred::plain(Ty::Bool)
                    }
                    "==" | "!=" => {
                        if !self.unify(&l.ty, &r.ty, expr.span) {
                            self.error(
                                "E-LS-TYPE",
                                expr.span,
                                format!("cannot compare `{}` with `{}`", l.ty, r.ty),
                            );
                        }
                        ctx.constraints.push(Constraint {
                            ty: l.ty.clone(),
                            trait_name: "Eq".to_string(),
                            span: expr.span,
                        });
                        Inferred::plain(Ty::Bool)
                    }
                    "<" | "<=" | ">" | ">=" => {
                        if !self.unify(&l.ty, &r.ty, expr.span) {
                            self.error(
                                "E-LS-TYPE",
                                expr.span,
                                format!("cannot compare `{}` with `{}`", l.ty, r.ty),
                            );
                        }
                        ctx.constraints.push(Constraint {
                            ty: l.ty.clone(),
                            trait_name: "Ord".to_string(),
                            span: expr.span,
                        });
                        Inferred::plain(Ty::Bool)
                    }
                    "+" | "-" | "*" | "/" | "%" => {
                        let ty = if matches!(self.resolve(&l.ty), Ty::Var(_)) {
                            r.ty.clone()
                        } else {
                            l.ty.clone()
                        };
                        if !self.unify(&ty, &r.ty, expr.span) {
                            self.error(
                                "E-LS-TYPE",
                                expr.span,
                                format!("arithmetic operands differ: `{}` and `{}`", l.ty, r.ty),
                            );
                        }
                        ctx.constraints.push(Constraint {
                            ty: ty.clone(),
                            trait_name: "Arith".to_string(),
                            span: expr.span,
                        });
                        // S1-1 (REQ-015/REQ-106, UB-6): statically folded
                        // arithmetic overflow. Both sides const => the
                        // result is compile-time known: agent profile
                        // traps (E-LS-OVERFLOW), kernel profile wraps
                        // silently (W-LS-OVERFLOW advisory).
                        if is_const_expr(left) && is_const_expr(right) {
                            if let (Some(a), Some(b)) = (const_int(left), const_int(right)) {
                                let overflows = match op.as_str() {
                                    "+" => a.checked_add(b).is_none(),
                                    "-" => a.checked_sub(b).is_none(),
                                    "*" => a.checked_mul(b).is_none(),
                                    _ => false,
                                };
                                if overflows {
                                    if self.profile_agent {
                                        self.error(
                                            "E-LS-OVERFLOW",
                                            expr.span,
                                            "integer overflow in a statically folded expression (agent profile: checked)".to_string(),
                                        );
                                    } else if self.profile_kernel {
                                        self.warn(
                                            "W-LS-OVERFLOW",
                                            expr.span,
                                            "integer overflow in a statically folded expression wraps silently (kernel profile: use checked_*/wrapping_*)".to_string(),
                                        );
                                    }
                                }
                            }
                        }
                        Inferred::plain(self.resolve(&ty))
                    }
                    _ => Inferred::plain(Ty::Error),
                }
            }
            ExprKind::Index { base, index } => {
                let b = self.infer(base, ctx, effects);
                let i = self.infer(index, ctx, effects);
                self.unify(&Ty::Int, &i.ty, index.span);
                let mut cur = self.resolve(&b.ty);
                let mut static_len: Option<u32> = None;
                loop {
                    match cur.clone() {
                        Ty::Array(t, n) => {
                            static_len = Some(n);
                            cur = self.resolve(&t);
                            break;
                        }
                        Ty::Buffer(t) | Ty::Slice(t) => {
                            cur = self.resolve(&t);
                            break;
                        }
                        Ty::Mode(_, t) => cur = self.resolve(&t),
                        other => {
                            self.error(
                                "E-LS-TYPE",
                                expr.span,
                                format!("`{}` is not indexable", other),
                            );
                            return Inferred::plain(Ty::Error);
                        }
                    }
                }
                // S1-1 (REQ-014/REQ-101, UB-1 static subset): a const
                // index against a literal-length array is statically
                // bounds-checked (E-LS-BOUNDS). Runtime indices and
                // Buffer/Slice keep the runtime check face.
                if let Some(n) = static_len {
                    if is_const_expr(index) {
                        if let Some(v) = const_int(index) {
                            if v < 0 || v as u32 >= n {
                                self.error_fix(
                                    "E-LS-BOUNDS",
                                    expr.span,
                                    format!("index {} is out of bounds for `Array[_, {}]`", v, n),
                                    format!("check the index against the length {}", n),
                                );
                            }
                        }
                    }
                }
                Inferred::new(cur, b.region).extend_footprint(b.footprint.clone())
            }
            ExprKind::StructLit { mode, name, fields } => {
                let Some(info) = self.structs.get(name).cloned() else {
                    self.error_fix(
                        "E-LS-UNKNOWN-TYPE",
                        expr.span,
                        format!("unknown struct `{}`", name),
                        format!("fix the type name `{}` or declare the struct", name),
                    );
                    return Inferred::plain(Ty::Error);
                };
                let mut footprint = BTreeSet::new();
                for (fname, fexpr) in fields {
                    let v = self.infer(fexpr, ctx, effects);
                    footprint.extend(v.footprint.iter().cloned());
                    if let Some((_, fty)) = info.fields.iter().find(|(n, _)| n == fname) {
                        self.unify(fty, &v.ty, fexpr.span);
                    } else {
                        self.error_fix(
                            "E-LS-UNKNOWN-FIELD",
                            fexpr.span,
                            format!("struct `{}` has no field `{}`", name, fname),
                            "fix the field name or add the field to the struct",
                        );
                    }
                }
                let base = Ty::Named(name.clone(), Vec::new());
                let ty = match mode {
                    Some(m) => Ty::Mode(*m, Box::new(base)),
                    None => base,
                };
                Inferred::new(ty, Some(ctx.current_region.clone())).extend_footprint(footprint)
            }
            ExprKind::Freeze(inner) => {
                let base = self.infer(inner, ctx, effects);
                if let Some(p) = place_of(inner) {
                    ctx.frozen.insert(p);
                }
                let inner_ty = match self.resolve(&base.ty) {
                    Ty::Mode(_, t) => *t,
                    t => t,
                };
                Inferred::new(Ty::Mode(ModeTag::Val, Box::new(inner_ty)), base.region)
                    .extend_footprint(base.footprint.clone())
            }
            ExprKind::Spawn(inner) => {
                // The spawned function's effects run in the target domain;
                // requiring the spawner to declare them would be wrong.
                let mut spawned_effects = BTreeSet::new();
                let _ = self.infer(inner, ctx, &mut spawned_effects);
                self.check_spawn(inner, ctx);
                Inferred::plain(Ty::JoinHandle)
            }
            ExprKind::Move(inner) => {
                let v = self.infer(inner, ctx, effects);
                self.check_move(inner, &v.ty, ctx, expr.span, "move");
                v
            }
            ExprKind::Try(inner) => {
                let v = self.infer(inner, ctx, effects);
                match self.resolve(&v.ty) {
                    Ty::Result(ok, err) => {
                        match self.resolve(&ctx.ret) {
                            Ty::Result(_, fn_err) => {
                                if !self.unify(&err, &fn_err, expr.span) {
                                    self.error_fix(
                                        "E-LS-QUESTION",
                                        expr.span,
                                        format!(
                                            "`?` error type `{}` does not match function error type `{}`",
                                            err, fn_err
                                        ),
                                        "remove the `?` or align the error type with the function's",
                                    );
                                }
                            }
                            other => {
                                self.error_fix(
                                    "E-LS-QUESTION",
                                    expr.span,
                                    format!(
                                        "`?` requires a `Result` return type, found `{}`",
                                        other
                                    ),
                                    "remove the `?` or change the return type to `Result[.., ..]`",
                                );
                            }
                        }
                        Inferred {
                            ty: *ok,
                            region: v.region,
                            footprint: v.footprint,
                            buffer: v.buffer,
                            allocations: v.allocations,
                        }
                    }
                    other => {
                        self.error_fix(
                            "E-LS-QUESTION",
                            expr.span,
                            format!("`?` requires `Result`, found `{}`", other),
                            "remove the `?` or wrap the value in `Result[.., ..]`",
                        );
                        Inferred::plain(Ty::Error)
                    }
                }
            }
        }
    }

    fn infer_call(
        &mut self,
        whole: &Expr,
        callee: &Expr,
        type_args: &[Ty],
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
    ) -> Inferred {
        let path = callee_path(callee);
        let path_key = path.as_ref().map(|p| p.join("."));
        if path_key.as_deref() == Some("Buffer.slice") {
            return self.infer_buffer_slice(whole, type_args, args, ctx, effects);
        }
        // SD4 (08 §1): Atomic.new(v) builtin constructor — the surface
        // spelling of a fresh atomic cell (`shared[Atomic[T]]`); the
        // lock-free pilot needs one (otherwise atomic cells only enter
        // via FFI/params). Type: shared[Atomic[T-of-arg]].
        if path_key.as_deref() == Some("Atomic.new") {
            if args.len() != 1 {
                self.error(
                    "E-LS-ARITY",
                    whole.span,
                    "Atomic.new expects exactly one argument",
                );
                return Inferred::plain(Ty::Error);
            }
            let got = self.infer(&args[0], ctx, effects);
            return Inferred::plain(Ty::Mode(
                ModeTag::Shared,
                Box::new(Ty::Atomic(Box::new(got.ty))),
            ));
        }
        // u16_be: builtin function (big-endian U16 from two U8 bytes)
        if path_key.as_deref() == Some("u16_be") {
            if args.len() != 2 {
                self.error("E-LS-ARITY", whole.span, "u16_be expects two arguments");
                return Inferred::plain(Ty::Error);
            }
            let _ = self.infer(&args[0], ctx, effects);
            let _ = self.infer(&args[1], ctx, effects);
            return Inferred::plain(Ty::Named("U16".to_string(), Vec::new()));
        }
        // i16_le: builtin function (little-endian I16 from two U8 bytes)
        if path_key.as_deref() == Some("i16_le") {
            if args.len() != 2 {
                self.error("E-LS-ARITY", whole.span, "i16_le expects two arguments");
                return Inferred::plain(Ty::Error);
            }
            let _ = self.infer(&args[0], ctx, effects);
            let _ = self.infer(&args[1], ctx, effects);
            return Inferred::plain(Ty::Named("I16".to_string(), Vec::new()));
        }
        // dma_map: builtin function -> Result[DmaToken, Error]
        if path_key.as_deref() == Some("dma_map") {
            if args.len() != 1 {
                self.error("E-LS-ARITY", whole.span, "dma_map expects one argument");
                return Inferred::plain(Ty::Error);
            }
            let _ = self.infer(&args[0], ctx, effects);
            return Inferred::plain(Ty::Result(
                Box::new(Ty::Named("DmaToken".to_string(), Vec::new())),
                Box::new(Ty::Named("Error".to_string(), Vec::new())),
            ));
        }
        if path_key.as_deref() == Some("Buffer.new")
            || path_key.as_deref() == Some("Buffer.try_new")
        {
            let fallible = path_key.as_deref() == Some("Buffer.try_new");
            return self.infer_buffer_new(whole, type_args, args, ctx, effects, fallible);
        }
        if path_key.as_deref() == Some("Array.zeroed") {
            return Inferred::plain(self.fresh_var());
        }
        // SD6 (08 s1): Mmio.new(lo, hi) builtin constructor - a typed
        // MMIO window value (the surface spelling of an Mmio[T, lo..hi]
        // value; UB-11: typed MMIO access cannot alias-UB - the window
        // is the type-fixed volatile face).
        if path_key.as_deref() == Some("Mmio.new") {
            if args.len() != 2 {
                self.error("E-LS-ARITY", whole.span, "Mmio.new expects (lo, hi)");
                return Inferred::plain(Ty::Error);
            }
            let lo = self.infer(&args[0], ctx, effects);
            let hi = self.infer(&args[1], ctx, effects);
            if matches!(&lo.ty, Ty::Int) && matches!(&hi.ty, Ty::Int) {
                return Inferred::plain(Ty::Named("Mmio".to_string(), vec![lo.ty]));
            }
            self.error("E-LS-TYPE", whole.span, "Mmio.new expects (Int, Int)");
            return Inferred::plain(Ty::Error);
        }
        // SD5 (08 s1): raise_irq(level, arg) builtin - the interpreter's
        // injectable IRQ model: dispatches to the ISR registered for that
        // level (07 s3.2 R3 interrupt pilot; the single-threaded injection
        // is the hardware raise point's synchronous twin).
        if path_key.as_deref() == Some("raise_irq") {
            if args.len() != 2 {
                self.error("E-LS-ARITY", whole.span, "raise_irq expects (level, arg)");
                return Inferred::plain(Ty::Error);
            }
            for a in args {
                let _ = self.infer(a, ctx, effects);
            }
            return Inferred::plain(Ty::Unit);
        }
        // Ok(v) -> Result[T, E] where T inferred from v
        if path_key.as_deref() == Some("Ok") {
            if args.len() != 1 {
                self.error("E-LS-ARITY", whole.span, "Ok expects one value");
                return Inferred::plain(Ty::Error);
            }
            let v = self.infer(&args[0], ctx, effects);
            // T is inferred from v; E is fresh
            let e = self.fresh_var();
            return Inferred::plain(Ty::Result(Box::new(v.ty), Box::new(e)));
        }
        // Err(e) -> Result[T, E] where E inferred from e
        if path_key.as_deref() == Some("Err") {
            if args.len() != 1 {
                self.error("E-LS-ARITY", whole.span, "Err expects one value");
                return Inferred::plain(Ty::Error);
            }
            let v = self.infer(&args[0], ctx, effects);
            // T is fresh; E inferred from e
            let t = self.fresh_var();
            return Inferred::plain(Ty::Result(Box::new(t), Box::new(v.ty)));
        }
        // old(x): reference to pre-state in ensures clause — just returns x
        if path_key.as_deref() == Some("old") {
            if args.len() != 1 {
                self.error("E-LS-ARITY", whole.span, "old expects one argument");
                return Inferred::plain(Ty::Error);
            }
            return self.infer(&args[0], ctx, effects);
        }
        if path_key.as_deref() == Some("join") {
            if args.len() != 1 {
                self.error("E-LS-ARITY", whole.span, "join expects one handle");
            } else {
                let _ = self.infer(&args[0], ctx, effects);
            }
            return Inferred::plain(Ty::Unit);
        }
        if path_key.as_deref() == Some("write") {
            effects.insert("Io".to_string());
            if args.len() != 1 {
                self.error("E-LS-ARITY", whole.span, "write expects one argument");
            } else {
                let a = self.infer(&args[0], ctx, effects);
                if !self.unify(&Ty::Str, &a.ty, args[0].span) {
                    self.error(
                        "E-LS-TYPE",
                        args[0].span,
                        format!("write expects `Str`, found `{}`", a.ty),
                    );
                }
            }
            return Inferred::plain(Ty::Unit);
        }
        if let Some(p) = &path {
            if p.len() == 2 && (p[0] == "Option" || p[0] == "Result") {
                return self.infer_builtin_enum(whole, &p[0], &p[1], type_args, args, ctx, effects);
            }
        }
        // Method call: receiver.push(value) / receiver.release() / receiver.len.
        if let ExprKind::Field(recv, method) = &callee.kind {
            // SD6 (08 s1): MMIO builtin methods on typed Mmio receivers
            // (UB-11 face: typed MMIO access is the volatile-safe
            // surface - the window is type-fixed; the interpreter's
            // fake MMIO address space mirrors it at runtime).
            if method == "store_u8" || method == "load_u8" {
                let recv_ty = self.infer(recv, ctx, effects).ty;
                let is_mmio = matches!(&recv_ty, Ty::Named(n, _) if n == "Mmio");
                if !is_mmio {
                    self.error(
                        "E-LS-TYPE",
                        whole.span,
                        format!("`{}` receiver is not a typed MMIO window", method),
                    );
                    return Inferred::plain(Ty::Error);
                }
                if method == "store_u8" {
                    if args.len() != 2 {
                        self.error("E-LS-ARITY", whole.span, "store_u8 expects (offset, value)");
                        return Inferred::plain(Ty::Error);
                    }
                    let _ = self.infer(&args[0], ctx, effects);
                    let _ = self.infer(&args[1], ctx, effects);
                    effects.insert("Hw".to_string());
                    return Inferred::plain(Ty::Unit);
                }
                if args.len() != 1 {
                    self.error("E-LS-ARITY", whole.span, "load_u8 expects (offset)");
                    return Inferred::plain(Ty::Error);
                }
                let _ = self.infer(&args[0], ctx, effects);
                effects.insert("Hw".to_string());
                return Inferred::plain(Ty::Int);
            }
            // E1: Str method calls — s.len() -> Int, s.concat(other) -> Str
            if method == "len" || method == "concat" {
                let base = self.infer(recv, ctx, effects);
                if matches!(self.resolve(&base.ty), Ty::Str) {
                    if method == "len" {
                        if !args.is_empty() {
                            self.error("E-LS-ARITY", whole.span, "Str.len expects no arguments");
                            return Inferred::plain(Ty::Error);
                        }
                        return Inferred::plain(Ty::Int);
                    }
                    // concat: s.concat(other) -> Str
                    if args.len() != 1 {
                        self.error("E-LS-ARITY", whole.span, "Str.concat expects one argument");
                        return Inferred::plain(Ty::Error);
                    }
                    let _ = self.infer(&args[0], ctx, effects);
                    return Inferred::plain(Ty::Str);
                }
                self.error(
                    "E-LS-TYPE",
                    whole.span,
                    format!("`.{}` requires `Str`, found `{}`", method, base.ty),
                );
                return Inferred::plain(Ty::Error);
            }
            // E8: Str split vocabulary — s.byte_at(i) -> Int (raw byte,
            // the c-refs' `*p` / `req[m]` face), s.sub_str(lo, len) -> Str,
            // s.index_from(needle, from) -> Int (byte offset, -1 absent)
            if method == "byte_at" || method == "sub_str" || method == "index_from" {
                let base = self.infer(recv, ctx, effects);
                if matches!(self.resolve(&base.ty), Ty::Str) {
                    let want_arity = if method == "byte_at" { 1 } else { 2 };
                    if args.len() != want_arity {
                        self.error(
                            "E-LS-ARITY",
                            whole.span,
                            format!(
                                "Str.{} expects {} argument(s), found {}",
                                method, want_arity, args.len()
                            ),
                        );
                        return Inferred::plain(Ty::Error);
                    }
                    // parameter faces: byte_at(i: Int), sub_str(lo: Int, len: Int),
                    // index_from(needle: Str, from: Int)
                    let params: &[(usize, Ty)] = match method.as_str() {
                        "byte_at" => &[(0, Ty::Int)],
                        "sub_str" => &[(0, Ty::Int), (1, Ty::Int)],
                        _ => &[(0, Ty::Str), (1, Ty::Int)],
                    };
                    for (i, want) in params {
                        let got = self.infer(&args[*i], ctx, effects);
                        if !self.unify(want, &got.ty, args[*i].span) {
                            self.error(
                                "E-LS-TYPE",
                                args[*i].span,
                                format!(
                                    "Str.{} parameter {} expects `{}`, found `{}`",
                                    method, i, want, got.ty
                                ),
                            );
                        }
                    }
                    return Inferred::plain(if method == "sub_str" { Ty::Str } else { Ty::Int });
                }
                self.error(
                    "E-LS-TYPE",
                    whole.span,
                    format!("`.{}` requires `Str`, found `{}`", method, base.ty),
                );
                return Inferred::plain(Ty::Error);
            }
            // `Region.allocator()` yields an `Alloc[Region]` handle bound to
            // that region, so `handle.alloc(v)` can be attributed to it.
            if method == "allocator" {
                if let ExprKind::Var(region_name) = &recv.kind {
                    if let Some(region) = ctx.visible_region(region_name) {
                        return Inferred::new(
                            Ty::Named(
                                "Alloc".to_string(),
                                vec![Ty::Named("Region".to_string(), Vec::new())],
                            ),
                            Some(region),
                        );
                    }
                }
            }
            if method == "alloc" {
                let base = self.infer(recv, ctx, effects);
                if let Ty::Named(name, _) = self.resolve(&base.ty) {
                    if name == "Alloc" {
                        if args.len() != 1 {
                            self.error("E-LS-ARITY", whole.span, "alloc expects one value");
                            return Inferred::plain(Ty::Error);
                        }
                        let value = self.infer(&args[0], ctx, effects);
                        return Inferred::new(
                            Ty::Mode(ModeTag::Boxed, Box::new(value.ty)),
                            base.region,
                        );
                    }
                }
            }
            if method == "alloc_slice" {
                let base = self.infer(recv, ctx, effects);
                if let Ty::Named(name, _) = self.resolve(&base.ty) {
                    if name == "Alloc" {
                        if args.len() != 1 {
                            self.error("E-LS-ARITY", whole.span, "alloc_slice expects one value");
                            return Inferred::plain(Ty::Error);
                        }
                        let n = self.infer(&args[0], ctx, effects);
                        if !self.unify(&Ty::Int, &n.ty, args[0].span) {
                            self.error(
                                "E-LS-TYPE",
                                args[0].span,
                                format!("alloc_slice expects `Int`, found `{}`", n.ty),
                            );
                        }
                        let err_ty = Ty::Named("Error".to_string(), Vec::new());
                        let u8_ty = Ty::Named("U8".to_string(), Vec::new());
                        return Inferred::plain(Ty::Result(
                            Box::new(Ty::Mode(
                                ModeTag::Boxed,
                                Box::new(Ty::Slice(Box::new(u8_ty))),
                            )),
                            Box::new(err_ty),
                        ));
                    }
                }
            }
            if !is_type_path(callee) && method == "lock" {
                let base = self.infer(recv, ctx, effects);
                match self.resolve(&base.ty) {
                    Ty::Lock(inner, rank) => {
                        if let Some((_, last)) = ctx.guards.last() {
                            if rank < *last {
                                self.error(
                                    "E-LS-IRQ",
                                    whole.span,
                                    format!(
                                        "lock rank {} acquired while rank {} is live (monotonicity violated)",
                                        rank, last
                                    ),
                                );
                            }
                        }
                        ctx.guards
                            .push((format!("guard#{}", ctx.guards.len()), rank));
                        return Inferred::new(Ty::Guard(inner, rank), None);
                    }
                    other => {
                        self.error(
                            "E-LS-TYPE",
                            whole.span,
                            format!("`.lock` requires `Lock[T, rank]`, found `{}`", other),
                        );
                        return Inferred::plain(Ty::Error);
                    }
                }
            }
            if !is_type_path(callee) && is_atomic_method(method) {
                let base = self.infer(recv, ctx, effects);
                // Handle both Ty::Mode(Shared, t) and Ty::Named("shared", [t])
                // Also accept fresh type variables (from builtin field access)
                let base_ty = self.resolve(&base.ty);
                let base_ty = match base_ty {
                    Ty::Mode(_, t) => self.resolve(&t),
                    Ty::Named(n, args) if n == "shared" && args.len() == 1 => args[0].clone(),
                    Ty::Var(_) => {
                        // Fresh type variable — accept atomic method
                        for a in args {
                            let _ = self.infer(a, ctx, effects);
                        }
                        let ret = if method == "store" { Ty::Unit } else { Ty::Int };
                        return Inferred::plain(ret);
                    }
                    other => other,
                };
                let inner = base_ty;
                let elem = match self.resolve(&inner) {
                    Ty::Atomic(t) => *t,
                    other => {
                        self.error(
                            "E-LS-RACE",
                            whole.span,
                            format!("`{}` requires `Atomic[T]`, found `{}`", method, other),
                        );
                        return Inferred::plain(Ty::Error);
                    }
                };
                for a in args {
                    let _ = self.infer(a, ctx, effects);
                }
                let ret = if method == "store" { Ty::Unit } else { elem };
                return Inferred::plain(ret);
            }
            // I2cDev methods: read_reg, write_reg, read_burst, rx_buffer
            if !is_type_path(callee)
                && (method == "read_reg"
                    || method == "write_reg"
                    || method == "read_burst"
                    || method == "rx_buffer")
            {
                let base = self.infer(recv, ctx, effects);
                // Strip mode wrapper (ref[T], val[T], etc.) to get inner type
                let base_ty = self.resolve(&base.ty);
                let base_ty = match base_ty {
                    Ty::Mode(_, t) => self.resolve(&t),
                    other => other,
                };
                if let Ty::Named(name, _) = base_ty {
                    if name == "I2cDev" {
                        let ret = if method == "read_reg" {
                            Ty::Result(
                                Box::new(Ty::U8),
                                Box::new(Ty::Named("Error".to_string(), Vec::new())),
                            )
                        } else if method == "write_reg" {
                            Ty::Result(
                                Box::new(Ty::Unit),
                                Box::new(Ty::Named("Error".to_string(), Vec::new())),
                            )
                        } else if method == "read_burst" {
                            Ty::Result(
                                Box::new(Ty::Slice(Box::new(Ty::U8))),
                                Box::new(Ty::Named("Error".to_string(), Vec::new())),
                            )
                        } else {
                            Ty::Buffer(Box::new(Ty::U8))
                        };
                        for a in args {
                            let _ = self.infer(a, ctx, effects);
                        }
                        return Inferred::plain(ret);
                    }
                }
            }
            // DmaToken.wait
            if !is_type_path(callee) && method == "wait" {
                let base = self.infer(recv, ctx, effects);
                if let Ty::Named(name, _) = self.resolve(&base.ty) {
                    if name == "DmaToken" {
                        return Inferred::plain(Ty::Unit);
                    }
                }
            }
            // MmioStatus.read
            if !is_type_path(callee) && method == "read" {
                let base = self.infer(recv, ctx, effects);
                if let Ty::Named(name, _) = self.resolve(&base.ty) {
                    if name == "MmioStatus" {
                        return Inferred::plain(Ty::Int);
                    }
                }
            }
            // fetch_or / fetch_add: atomic operations on shared[Atomic[T]]
            // Accept on any type (fresh var from builtin field access)
            if !is_type_path(callee)
                && (method == "fetch_or"
                    || method == "fetch_add"
                    || method == "fetch_sub"
                    || method == "load"
                    || method == "store")
            {
                let base = self.infer(recv, ctx, effects);
                for a in args {
                    let _ = self.infer(a, ctx, effects);
                }
                let ret = if method == "store" { Ty::Unit } else { Ty::Int };
                return Inferred::plain(ret);
            }
            if !is_type_path(callee) && method == "release" {
                let base = self.infer(recv, ctx, effects);
                match self.resolve(&base.ty) {
                    Ty::Buffer(_) => {
                        if !args.is_empty() {
                            self.error(
                                "E-LS-ARITY",
                                whole.span,
                                "Buffer.release expects no arguments",
                            );
                        }
                        if !matches!(recv.kind, ExprKind::Var(_) | ExprKind::Field(..)) {
                            self.error("E-LS-MODE", whole.span, "Buffer.release requires a place");
                        }
                        self.check_move(recv, &base.ty, ctx, whole.span, "Buffer release");
                        if base.allocations.is_empty() {
                            if let Some(state) = base.buffer {
                                self.reclaim_buffer(&state);
                            }
                        } else {
                            self.reclaim_allocations(&base.allocations);
                        }
                        if let ExprKind::Var(name) = &recv.kind {
                            if let Some(info) = ctx.lookup_mut(name) {
                                info.buffer = None;
                            }
                        }
                        return Inferred::plain(Ty::Unit);
                    }
                    other => {
                        self.error(
                            "E-LS-TYPE",
                            whole.span,
                            format!("`.release` requires `Buffer[T]`, found `{}`", other),
                        );
                        return Inferred::plain(Ty::Error);
                    }
                }
            }
            if !is_type_path(callee) && method == "push" {
                let base = self.infer(recv, ctx, effects);
                self.check_live_use(recv, ctx, whole.span, "Buffer receiver");
                match self.resolve(&base.ty) {
                    Ty::Buffer(elem) => {
                        if args.len() != 1 {
                            self.error("E-LS-ARITY", whole.span, "Buffer.push expects one value");
                            return Inferred::plain(Ty::Unit);
                        }
                        if let Some(mut state) = base.buffer {
                            if state.len >= state.capacity {
                                self.error(
                                    "E-LS-BUFFER-CAP",
                                    whole.span,
                                    format!(
                                        "Buffer.push exceeds capacity {} (already {} element(s))",
                                        state.capacity, state.len
                                    ),
                                );
                            } else {
                                state.len += 1;
                                if let ExprKind::Var(name) = &recv.kind {
                                    if let Some(info) = ctx.lookup_mut(name) {
                                        info.buffer = Some(state);
                                    }
                                }
                            }
                        }
                        let value = self.infer(&args[0], ctx, effects);
                        if !self.unify(&elem, &value.ty, args[0].span) {
                            self.error(
                                "E-LS-TYPE",
                                args[0].span,
                                format!("Buffer.push expects `{}`, found `{}`", elem, value.ty),
                            );
                        }
                        let dst = base
                            .region
                            .clone()
                            .unwrap_or_else(|| ctx.current_region.clone());
                        // Region constraint `∃src ∈ footprint: src ⊑ dst` (06 DoD 5)
                        if !value.footprint.is_empty() {
                            self.region_stats.constraints += 1;
                        }
                        if let Some(src) = value
                            .footprint
                            .iter()
                            .find(|src| !self.regions.can_store(src, &dst))
                        {
                            self.region_stats.failed += 1;
                            self.diagnostics.push(err_fix(
                                "E-LS-REGION-ESCAPE",
                                args[0].span.start,
                                args[0].span.end,
                                format!(
                                    "field in region `{}` cannot be stored in Buffer of region `{}`; core (1 minimal): [store: `{}` ⊑ `{}`]",
                                    src.0, dst.0, dst.0, src.0
                                ),
                                "store the value in a region that outlives it (e.g. `heap`), or copy it".to_string(),
                            ));
                        }
                        self.check_move(
                            &args[0],
                            &value.ty,
                            ctx,
                            args[0].span,
                            "value into Buffer",
                        );
                        return Inferred::plain(Ty::Unit);
                    }
                    other => {
                        self.error(
                            "E-LS-TYPE",
                            whole.span,
                            format!("`.push` requires `Buffer[T]`, found `{}`", other),
                        );
                        return Inferred::plain(Ty::Error);
                    }
                }
            }
        }
        if let Some(path) = path {
            if let Some(info) = self.functions.get(&path[0]).cloned() {
                if path.len() != 1 {
                    self.error(
                        "E-LS-UNBOUND",
                        callee.span,
                        format!("unknown function `{}`", path.join(".")),
                    );
                    return Inferred::plain(Ty::Error);
                }
                return self.infer_user_fn(whole, &info, type_args, args, ctx, effects);
            }
            if let Some(info) = self.enums.get(&path[0]).cloned() {
                if path.len() != 2 {
                    self.error(
                        "E-LS-UNBOUND",
                        callee.span,
                        format!("unknown constructor `{}`", path.join(".")),
                    );
                    return Inferred::plain(Ty::Error);
                }
                return self.infer_user_enum(
                    whole, &path[0], &info, &path[1], type_args, args, ctx, effects,
                );
            }
            if let Some(info) = self.structs.get(&path[0]).cloned() {
                if path.len() != 2 || path[1] != "new" {
                    self.error(
                        "E-LS-UNBOUND",
                        callee.span,
                        format!("unknown constructor `{}`", path.join(".")),
                    );
                    return Inferred::plain(Ty::Error);
                }
                return self
                    .infer_struct_new(whole, &path[0], &info, type_args, args, ctx, effects);
            }
            // SD3 (08 §1 P-A): extern declaration — call sites bind against
            // the host table (arity + param types; E-LS-ABI on mismatch).
            if let Some(def) = self.externs.get(&path[0]).cloned() {
                if path.len() != 1 {
                    self.error(
                        "E-LS-UNBOUND",
                        callee.span,
                        format!("unknown function `{}`", path.join(".")),
                    );
                    return Inferred::plain(Ty::Error);
                }
                return self.infer_extern(whole, &def, args, ctx, effects);
            }
            self.error_fix(
                "E-LS-UNBOUND",
                callee.span,
                format!("unknown function `{}`", path.join(".")),
                format!("declare `{}` or fix the name", path.join(".")),
            );
            return Inferred::plain(Ty::Error);
        }
        let base = self.infer(callee, ctx, effects);
        self.error(
            "E-LS-TYPE",
            whole.span,
            format!("`{}` is not callable", base.ty),
        );
        Inferred::plain(Ty::Error)
    }

    fn infer_buffer_slice(
        &mut self,
        whole: &Expr,
        type_args: &[Ty],
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
    ) -> Inferred {
        if args.len() != 3 {
            self.error(
                "E-LS-ARITY",
                whole.span,
                "Buffer.slice expects (buffer, start, len)",
            );
            return Inferred::plain(Ty::Error);
        }
        let base = self.infer(&args[0], ctx, effects);
        self.check_live_use(&args[0], ctx, whole.span, "Buffer.slice receiver");
        let elem = match self.resolve(&base.ty) {
            Ty::Buffer(elem) => *elem,
            other => {
                self.error(
                    "E-LS-TYPE",
                    args[0].span,
                    format!("Buffer.slice requires Buffer[T], found `{}`", other),
                );
                return Inferred::plain(Ty::Error);
            }
        };
        if type_args.len() > 1 {
            self.error(
                "E-LS-ARITY",
                whole.span,
                "Buffer.slice accepts at most one type argument",
            );
        }
        if let Some(t) = type_args.first() {
            if !self.unify(t, &elem, whole.span) {
                self.error(
                    "E-LS-TYPE",
                    whole.span,
                    format!(
                        "Buffer.slice type argument `{}` does not match element `{}`",
                        t, elem
                    ),
                );
            }
        }
        let start = self.infer(&args[1], ctx, effects);
        let len = self.infer(&args[2], ctx, effects);
        if !self.unify(&Ty::Int, &start.ty, args[1].span) {
            self.error("E-LS-TYPE", args[1].span, "Buffer.slice start must be Int");
        }
        if !self.unify(&Ty::Int, &len.ty, args[2].span) {
            self.error("E-LS-TYPE", args[2].span, "Buffer.slice len must be Int");
        }
        if let Some(state) = base.buffer {
            if let (Some(s0), Some(n)) = (const_int(&args[1]), const_int(&args[2])) {
                if s0 < 0 || n < 0 || (s0 as usize).saturating_add(n as usize) > state.capacity {
                    self.error(
                        "E-LS-BUFFER-CAP",
                        whole.span,
                        format!(
                            "Buffer.slice range [{}, {}) exceeds capacity {}",
                            s0,
                            s0.saturating_add(n),
                            state.capacity
                        ),
                    );
                }
            }
        }
        if let ExprKind::Var(name) = &args[0].kind {
            if let Some(info) = ctx.lookup_mut(name) {
                info.borrowed = true;
            }
        }
        Inferred::new(Ty::Slice(Box::new(elem)), base.region)
    }

    fn infer_buffer_new(
        &mut self,
        whole: &Expr,
        type_args: &[Ty],
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
        fallible: bool,
    ) -> Inferred {
        effects.insert("Alloc".to_string());
        if args.len() != 2 {
            self.error(
                "E-LS-ARITY",
                whole.span,
                "Buffer allocation expects (capacity, region)",
            );
            return Inferred::plain(Ty::Error);
        }
        let elem = match type_args {
            [t] => t.clone(),
            [] => self.fresh_var(),
            _ => {
                self.error(
                    "E-LS-ARITY",
                    whole.span,
                    "Buffer allocation expects exactly one type argument",
                );
                return Inferred::plain(Ty::Error);
            }
        };
        let mut cap_effects = BTreeSet::new();
        let cap_value = match const_int(&args[0]) {
            Some(v) if v >= 0 => v as usize,
            Some(_) => {
                self.error(
                    "E-LS-ALLOC",
                    args[0].span,
                    "Buffer capacity must be a non-negative constant integer",
                );
                let _ = self.infer(&args[0], ctx, &mut cap_effects);
                0
            }
            None => {
                self.error(
                    "E-LS-ALLOC",
                    args[0].span,
                    "Buffer capacity must be a constant integer expression for static budget checking",
                );
                let _ = self.infer(&args[0], ctx, &mut cap_effects);
                0
            }
        };
        if cap_effects.iter().any(|e| e != "Alloc") {
            self.error(
                "E-LS-EFFECT",
                args[0].span,
                "capacity expression must be pure",
            );
        }
        let region = match &args[1].kind {
            ExprKind::Var(name) => match ctx.visible_region(name) {
                Some(r) => Some(r),
                None => {
                    self.error(
                        "E-LS-REGION",
                        args[1].span,
                        format!("unknown region `{}`", name),
                    );
                    None
                }
            },
            _ => {
                self.error(
                    "E-LS-REGION",
                    args[1].span,
                    "Buffer allocation requires a region name",
                );
                None
            }
        };
        let elem_size = self.size_of(&elem);
        let alloc = self
            .arena
            .alloc_elems(cap_value.max(1), elem_size.max(1), 8);
        let mut alloc_failed = false;
        match &alloc {
            Ok(_) => {}
            Err(_) => {
                alloc_failed = true;
                if !fallible {
                    self.error(
                        "E-LS-ALLOC",
                        whole.span,
                        format!(
                            "Buffer[{}] with capacity {} exceeds arena budget {}",
                            elem,
                            cap_value,
                            self.arena.budget()
                        ),
                    );
                }
            }
        }
        let buffer_ty = Ty::Buffer(Box::new(elem));
        if fallible {
            let result = Ty::Result(
                Box::new(buffer_ty),
                Box::new(Ty::Named("AllocError".to_string(), Vec::new())),
            );
            let _ = alloc_failed;
            Inferred::new(result, region).with_buffer(cap_value, alloc.as_ref().ok().copied())
        } else {
            Inferred::new(buffer_ty, region).with_buffer(cap_value, alloc.as_ref().ok().copied())
        }
    }

    fn infer_builtin_enum(
        &mut self,
        whole: &Expr,
        name: &str,
        variant: &str,
        type_args: &[Ty],
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
    ) -> Inferred {
        let (ok_ty, err_ty) = match name {
            "Option" => {
                let t = if type_args.len() == 1 {
                    type_args[0].clone()
                } else {
                    if !type_args.is_empty() {
                        self.error("E-LS-ARITY", whole.span, "Option expects one type argument");
                    }
                    self.fresh_var()
                };
                (t, None)
            }
            "Result" => {
                let (t, e) = if type_args.len() == 2 {
                    (type_args[0].clone(), type_args[1].clone())
                } else if type_args.is_empty() {
                    (self.fresh_var(), self.fresh_var())
                } else {
                    self.error(
                        "E-LS-ARITY",
                        whole.span,
                        "Result expects two type arguments",
                    );
                    (self.fresh_var(), self.fresh_var())
                };
                (t, Some(e))
            }
            _ => unreachable!(),
        };
        let payload_ty = match (name, variant) {
            ("Option", "Some") => Some(ok_ty.clone()),
            ("Option", "None") => None,
            ("Result", "Ok") => Some(ok_ty.clone()),
            ("Result", "Err") => Some(err_ty.clone().unwrap_or_else(|| self.fresh_var())),
            _ => {
                self.error(
                    "E-LS-UNBOUND",
                    whole.span,
                    format!("unknown constructor `{}.{}`", name, variant),
                );
                return Inferred::plain(Ty::Error);
            }
        };
        let expected_args = usize::from(payload_ty.is_some());
        if args.len() != expected_args {
            self.error(
                "E-LS-ARITY",
                whole.span,
                format!(
                    "{}.{} expects {} argument(s), got {}",
                    name,
                    variant,
                    expected_args,
                    args.len()
                ),
            );
        }
        let mut value_region = None;
        let mut allocations = Vec::new();
        let mut footprint = BTreeSet::new();
        if let (Some(want), Some(arg)) = (payload_ty, args.first()) {
            let got = self.infer(arg, ctx, effects);
            footprint.extend(got.footprint.iter().cloned());
            if !self.unify(&want, &got.ty, arg.span) {
                self.error(
                    "E-LS-TYPE",
                    arg.span,
                    format!("payload type `{}` does not match `{}`", got.ty, want),
                );
            }
            value_region = self.merge_value_region(value_region, &got);
            allocations.extend(got.allocations.iter().copied());
            self.check_move(arg, &got.ty, ctx, arg.span, "payload");
        }
        for extra in args.iter().skip(expected_args) {
            let _ = self.infer(extra, ctx, effects);
        }
        let ty = match name {
            "Option" => Ty::Option(Box::new(ok_ty)),
            _ => Ty::Result(Box::new(ok_ty), Box::new(err_ty.unwrap())),
        };
        let mut value = Inferred::new(
            ty,
            value_region.or_else(|| Some(ctx.current_region.clone())),
        );
        value.footprint.extend(footprint);
        value.allocations = allocations;
        value
    }

    fn infer_user_enum(
        &mut self,
        whole: &Expr,
        name: &str,
        info: &EnumInfo,
        variant: &str,
        type_args: &[Ty],
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
    ) -> Inferred {
        let map = self.instantiate_generics(&info.generics, type_args, whole.span);
        let vars = info
            .generics
            .iter()
            .map(|g| {
                map.get(&g.name)
                    .cloned()
                    .unwrap_or_else(|| self.fresh_var())
            })
            .collect::<Vec<_>>();
        let ty = Ty::Named(name.to_string(), vars.clone());
        let Some(v) = info.variants.iter().find(|v| v.name == variant) else {
            self.error(
                "E-LS-UNBOUND",
                whole.span,
                format!("enum `{}` has no variant `{}`", name, variant),
            );
            return Inferred::plain(Ty::Error);
        };
        if args.len() != v.payload.len() {
            self.error(
                "E-LS-ARITY",
                whole.span,
                format!(
                    "{}.{} expects {} payload value(s), got {}",
                    name,
                    variant,
                    v.payload.len(),
                    args.len()
                ),
            );
        }
        let mut value_region = None;
        let mut allocations = Vec::new();
        let mut footprint = BTreeSet::new();
        for (i, want) in v.payload.iter().enumerate() {
            let want = substitute(want, &map);
            if let Some(arg) = args.get(i) {
                let got = self.infer(arg, ctx, effects);
                if !self.unify(&want, &got.ty, arg.span) {
                    self.error(
                        "E-LS-TYPE",
                        arg.span,
                        format!("payload {} expects `{}`, found `{}`", i, want, got.ty),
                    );
                }
                value_region = self.merge_value_region(value_region, &got);
                allocations.extend(got.allocations.iter().copied());
                footprint.extend(got.footprint.iter().cloned());
                self.check_move(arg, &got.ty, ctx, arg.span, "payload");
            }
        }
        self.add_bound_constraints(&vars, &info.generics, &mut ctx.constraints, whole.span);
        let mut value = Inferred::new(
            ty,
            value_region.or_else(|| Some(ctx.current_region.clone())),
        );
        value.footprint.extend(footprint);
        value.allocations = allocations;
        value
    }

    fn infer_struct_new(
        &mut self,
        whole: &Expr,
        name: &str,
        info: &StructInfo,
        type_args: &[Ty],
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
    ) -> Inferred {
        let map = self.instantiate_generics(&info.generics, type_args, whole.span);
        let vars = info
            .generics
            .iter()
            .map(|g| {
                map.get(&g.name)
                    .cloned()
                    .unwrap_or_else(|| self.fresh_var())
            })
            .collect::<Vec<_>>();
        let ty = Ty::Named(name.to_string(), vars.clone());
        if args.len() != info.fields.len() {
            self.error(
                "E-LS-ARITY",
                whole.span,
                format!(
                    "{}::new expects {} argument(s), got {}",
                    name,
                    info.fields.len(),
                    args.len()
                ),
            );
        }
        let mut value_region = None;
        let mut allocations = Vec::new();
        for (i, (fname, fty)) in info.fields.iter().enumerate() {
            let want = substitute(fty, &map);
            if let Some(arg) = args.get(i) {
                let got = self.infer(arg, ctx, effects);
                if !self.unify(&want, &got.ty, arg.span) {
                    self.error(
                        "E-LS-TYPE",
                        arg.span,
                        format!("field `{}` expects `{}`, found `{}`", fname, want, got.ty),
                    );
                }
                value_region = self.merge_value_region(value_region, &got);
                allocations.extend(got.allocations.iter().copied());
                self.check_move(arg, &got.ty, ctx, arg.span, "field value");
            }
        }
        self.add_bound_constraints(&vars, &info.generics, &mut ctx.constraints, whole.span);
        let mut value = Inferred::new(
            ty,
            value_region.or_else(|| Some(ctx.current_region.clone())),
        );
        value.allocations = allocations;
        value
    }

    /// SD3 (08 §1 P-A): call-site binding against an extern declaration —
    /// the static half of the host-table call (the interpreter's built-in
    /// host table is the runtime twin). Arity + param-type binding;
    /// UB-15: extern fns are implicitly nounwind (no effect insertion).
    fn infer_extern(
        &mut self,
        whole: &Expr,
        def: &ExternDef,
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
    ) -> Inferred {
        if args.len() != def.params.len() {
            self.error(
                "E-LS-ABI",
                whole.span,
                format!(
                    "extern `{}` expects {} argument(s), got {}",
                    def.name,
                    def.params.len(),
                    args.len()
                ),
            );
        }
        for (i, param) in def.params.iter().enumerate() {
            if let Some(arg) = args.get(i) {
                let got = self.infer(arg, ctx, effects);
                if !self.unify(&param.ty, &got.ty, arg.span) {
                    self.error(
                        "E-LS-ABI",
                        arg.span,
                        format!(
                            "argument {} of extern `{}` expects `{}`, found `{}`",
                            i, def.name, param.ty, got.ty
                        ),
                    );
                }
            }
        }
        for extra in args.iter().skip(def.params.len()) {
            let _ = self.infer(extra, ctx, effects);
        }
        Inferred::new(
            def.ret.clone().unwrap_or_else(|| Ty::Unit),
            Some(ctx.ambient.clone()),
        )
    }

    fn infer_user_fn(
        &mut self,
        whole: &Expr,
        info: &FnInfo,
        type_args: &[Ty],
        args: &[Expr],
        ctx: &mut FnCtx,
        effects: &mut BTreeSet<String>,
    ) -> Inferred {
        let map = self.instantiate_generics(&info.generics, type_args, whole.span);
        if args.len() != info.params.len() {
            self.error(
                "E-LS-ARITY",
                whole.span,
                format!(
                    "function expects {} argument(s), got {}",
                    info.params.len(),
                    args.len()
                ),
            );
        }
        let vars = info
            .generics
            .iter()
            .map(|g| {
                map.get(&g.name)
                    .cloned()
                    .unwrap_or_else(|| self.fresh_var())
            })
            .collect::<Vec<_>>();
        for (i, param) in info.params.iter().enumerate() {
            let want = substitute(&param.ty, &map);
            if let Some(arg) = args.get(i) {
                let got = self.infer(arg, ctx, effects);
                if !self.unify(&want, &got.ty, arg.span) {
                    self.error(
                        "E-LS-TYPE",
                        arg.span,
                        format!("argument {} expects `{}`, found `{}`", i, want, got.ty),
                    );
                }
                match param.mode {
                    ParamMode::Ref => {
                        if !matches!(arg.kind, ExprKind::Var(_) | ExprKind::Field(..)) {
                            self.error(
                                "E-LS-MODE",
                                arg.span,
                                "`ref` parameter requires a place argument",
                            );
                        }
                    }
                    ParamMode::Owned => {
                        self.check_move(arg, &got.ty, ctx, arg.span, "argument");
                    }
                    ParamMode::Val => {}
                }
            }
        }
        for extra in args.iter().skip(info.params.len()) {
            let _ = self.infer(extra, ctx, effects);
        }
        for e in &info.effects {
            effects.insert(e.clone());
        }
        self.add_bound_constraints(&vars, &info.generics, &mut ctx.constraints, whole.span);
        Inferred::new(substitute(&info.ret, &map), Some(ctx.ambient.clone()))
    }

    fn instantiate_generics(
        &mut self,
        generics: &[GenericParam],
        explicit: &[Ty],
        span: Span,
    ) -> BTreeMap<String, Ty> {
        if !explicit.is_empty() && explicit.len() != generics.len() {
            self.error(
                "E-LS-ARITY",
                span,
                format!(
                    "expected {} type argument(s), got {}",
                    generics.len(),
                    explicit.len()
                ),
            );
        }
        let mut map = BTreeMap::new();
        for (i, g) in generics.iter().enumerate() {
            let ty = explicit.get(i).cloned().unwrap_or_else(|| self.fresh_var());
            map.insert(g.name.clone(), ty);
        }
        map
    }

    fn add_bound_constraints(
        &self,
        vars: &[Ty],
        generics: &[GenericParam],
        out: &mut Vec<Constraint>,
        span: Span,
    ) {
        for (v, g) in vars.iter().zip(generics) {
            for bound in &g.bounds {
                out.push(Constraint {
                    ty: v.clone(),
                    trait_name: bound.clone(),
                    span,
                });
            }
        }
    }

    fn fresh_var(&mut self) -> Ty {
        let v = self.next_var;
        self.next_var += 1;
        Ty::Var(v)
    }

    // -- unification ---------------------------------------------------------

    fn resolve(&self, ty: &Ty) -> Ty {
        match ty {
            Ty::Var(v) => self
                .subst
                .get(v)
                .map(|t| self.resolve(t))
                .unwrap_or_else(|| ty.clone()),
            Ty::Slice(t) => Ty::Slice(Box::new(self.resolve(t))),
            Ty::Buffer(t) => Ty::Buffer(Box::new(self.resolve(t))),
            Ty::Option(t) => Ty::Option(Box::new(self.resolve(t))),
            Ty::Result(t, e) => Ty::Result(Box::new(self.resolve(t)), Box::new(self.resolve(e))),
            Ty::Named(n, args) => {
                Ty::Named(n.clone(), args.iter().map(|a| self.resolve(a)).collect())
            }
            _ => ty.clone(),
        }
    }

    fn unify(&mut self, a: &Ty, b: &Ty, span: Span) -> bool {
        let a = self.resolve(a);
        let b = self.resolve(b);
        if a == b {
            return true;
        }
        match (&a, &b) {
            (Ty::Error, _) | (_, Ty::Error) => true,
            (Ty::Var(v), _) => self.bind_var(*v, &b, span),
            (_, Ty::Var(v)) => self.bind_var(*v, &a, span),
            (Ty::Slice(x), Ty::Slice(y))
            | (Ty::Buffer(x), Ty::Buffer(y))
            | (Ty::Option(x), Ty::Option(y)) => self.unify(x, y, span),
            (Ty::Result(x1, y1), Ty::Result(x2, y2)) => {
                self.unify(x1, x2, span) && self.unify(y1, y2, span)
            }
            (Ty::Mode(m1, x), Ty::Mode(m2, y)) if m1 == m2 => self.unify(x, y, span),
            // Mode erasure: `val[T]` / `iso[T]` are compatible with `T` at this
            // skeleton level (the mode is tracked separately in VarInfo).
            (Ty::Mode(_, x), y) if *x.as_ref() == *y => true,
            (x, Ty::Mode(_, y)) if *x == *y.as_ref() => true,
            (Ty::Atomic(x), Ty::Atomic(y)) => self.unify(x, y, span),
            (Ty::Array(x, n1), Ty::Array(y, n2)) if n1 == n2 => self.unify(x, y, span),
            (Ty::Lock(x, r1), Ty::Lock(y, r2)) if r1 == r2 => self.unify(x, y, span),
            (Ty::Guard(x, r1), Ty::Guard(y, r2)) if r1 == r2 => self.unify(x, y, span),
            (Ty::Const(a), Ty::Const(b)) => a == b,
            (Ty::Named(n1, a1), Ty::Named(n2, a2)) if n1 == n2 && a1.len() == a2.len() => {
                for (x, y) in a1.iter().zip(a2) {
                    if !self.unify(x, y, span) {
                        return false;
                    }
                }
                true
            }
            // Scalar skeleton equivalence: the builtin scalar names parse
            // to Named("Int"/"U8"/"Str"/"Bool"/"Unit") while literals infer
            // to the dedicated Ty variants; unify both spellings at the
            // skeleton level. (The Int case alone used to produce
            // `let x: Int = 0` / `let s: Str = "a"` false positives —
            // generalized 2026-12-06 in the DoD4 round.)
            (Ty::Named(n, _), Ty::Int) | (Ty::Int, Ty::Named(n, _))
                if is_int_family(n.as_str()) =>
            {
                true
            }
            (Ty::Named(n, _), Ty::Str) | (Ty::Str, Ty::Named(n, _)) if n == "Str" => true,
            (Ty::Named(n, _), Ty::Bool) | (Ty::Bool, Ty::Named(n, _)) if n == "Bool" => true,
            (Ty::Named(n, _), Ty::Unit) | (Ty::Unit, Ty::Named(n, _)) if n == "Unit" => true,
            (Ty::Named(n, _), Ty::U8) | (Ty::U8, Ty::Named(n, _))
                if is_unsigned_int(n.as_str()) =>
            {
                true
            }
            _ => {
                let _ = span;
                false
            }
        }
    }

    fn bind_var(&mut self, var: u32, ty: &Ty, span: Span) -> bool {
        if self.occurs(var, ty) {
            self.error(
                "E-LS-TYPE",
                span,
                format!("infinite type: ?{} occurs in `{}`", var, ty),
            );
            return false;
        }
        self.subst.insert(var, ty.clone());
        true
    }

    fn occurs(&self, var: u32, ty: &Ty) -> bool {
        match self.resolve(ty) {
            Ty::Var(v) => v == var,
            Ty::Slice(t) | Ty::Buffer(t) | Ty::Option(t) => self.occurs(var, &t),
            Ty::Result(t, e) => self.occurs(var, &t) || self.occurs(var, &e),
            Ty::Named(_, args) => args.iter().any(|a| self.occurs(var, a)),
            Ty::Mode(_, t) | Ty::Atomic(t) | Ty::Array(t, _) | Ty::Lock(t, _) | Ty::Guard(t, _) => {
                self.occurs(var, &t)
            }
            _ => false,
        }
    }

    fn solve_constraints(
        &mut self,
        constraints: &[Constraint],
        bounds: &BTreeMap<String, BTreeSet<String>>,
    ) {
        for c in constraints {
            let ty = self.resolve(&c.ty);
            match &ty {
                Ty::Var(v) => {
                    self.error(
                        "E-LS-INFER",
                        c.span,
                        format!(
                            "cannot prove `{}: {}`: unresolved type variable ?{}",
                            ty, c.trait_name, v
                        ),
                    );
                }
                Ty::Param(name) => {
                    let has = bounds
                        .get(name)
                        .map(|b| b.contains(&c.trait_name))
                        .unwrap_or(false);
                    if !has {
                        self.error(
                            "E-LS-TRAIT",
                            c.span,
                            format!(
                                "type parameter `{}` does not satisfy `{}`; add `{}: {}`",
                                name, c.trait_name, name, c.trait_name
                            ),
                        );
                    }
                }
                _ => {
                    if !self.satisfies(&ty, &c.trait_name) {
                        self.error(
                            "E-LS-TRAIT",
                            c.span,
                            format!("type `{}` does not implement `{}`", ty, c.trait_name),
                        );
                    }
                }
            }
        }
    }

    fn satisfies(&self, ty: &Ty, trait_name: &str) -> bool {
        let ty = match self.resolve(ty) {
            Ty::Mode(_, inner) => self.resolve(&inner),
            other => other,
        };
        match trait_name {
            "Copy" => self.is_copy(&ty),
            "Eq" => self.is_eq(&ty),
            "Ord" => self.is_ord(&ty),
            "Arith" => matches!(ty, Ty::Int | Ty::U8) || is_unsigned_int_named(&ty),
            "Alloc" => matches!(ty, Ty::Buffer(_)),
            _ => false,
        }
    }

    fn merge_value_region(&self, acc: Option<Region>, value: &Inferred) -> Option<Region> {
        if self.is_copy(&value.ty) {
            return acc;
        }
        match (&acc, &value.region) {
            (None, r) => r.clone(),
            (Some(a), Some(b)) => self.regions.common(a, b).or_else(|| Some(a.clone())),
            (Some(a), None) => Some(a.clone()),
        }
    }

    fn is_copy(&self, ty: &Ty) -> bool {
        match self.resolve(ty) {
            Ty::Unit | Ty::Int | Ty::U8 | Ty::Bool => true,
            Ty::Named(n, _) if is_unsigned_int(n.as_str()) => true,
            Ty::Str => true,
            Ty::Mode(ModeTag::Val, _) => true,
            Ty::Array(t, _) => self.is_copy(&t),
            Ty::Const(_) | Ty::JoinHandle => true,
            Ty::Mode(_, _) | Ty::Atomic(_) | Ty::Lock(_, _) | Ty::Guard(_, _) => false,
            Ty::Named(name, args) => {
                if let Some(s) = self.structs.get(&name) {
                    let map = type_param_map(&s.generics, &args);
                    s.fields
                        .iter()
                        .all(|(_, t)| self.is_copy(&substitute(t, &map)))
                } else if let Some(e) = self.enums.get(&name) {
                    let map = type_param_map(&e.generics, &args);
                    e.variants
                        .iter()
                        .all(|v| v.payload.iter().all(|t| self.is_copy(&substitute(t, &map))))
                } else {
                    name == "AllocError" || name == "Error"
                }
            }
            _ => false,
        }
    }

    fn is_eq(&self, ty: &Ty) -> bool {
        match self.resolve(ty) {
            Ty::Unit | Ty::Int | Ty::U8 | Ty::Bool | Ty::Str => true,
            Ty::Named(n, _) if is_unsigned_int(n.as_str()) => true,
            Ty::Slice(t) | Ty::Option(t) => self.is_eq(&t),
            Ty::Buffer(_) => false,
            Ty::Array(t, _) => self.is_eq(&t),
            Ty::Mode(_, _) | Ty::Atomic(_) | Ty::Lock(_, _) | Ty::Guard(_, _) => false,
            Ty::Result(t, e) => self.is_eq(&t) && self.is_eq(&e),
            Ty::Named(name, args) => {
                if let Some(s) = self.structs.get(&name) {
                    let map = type_param_map(&s.generics, &args);
                    s.fields
                        .iter()
                        .all(|(_, t)| self.is_eq(&substitute(t, &map)))
                } else if let Some(e) = self.enums.get(&name) {
                    let map = type_param_map(&e.generics, &args);
                    e.variants
                        .iter()
                        .all(|v| v.payload.iter().all(|t| self.is_eq(&substitute(t, &map))))
                } else {
                    false
                }
            }
            _ => false,
        }
    }

    fn is_ord(&self, ty: &Ty) -> bool {
        match self.resolve(ty) {
            Ty::Unit | Ty::Int | Ty::U8 | Ty::Bool | Ty::Str => true,
            Ty::Named(n, _) if is_unsigned_int(n.as_str()) => true,
            Ty::Slice(t) | Ty::Option(t) => self.is_ord(&t),
            Ty::Buffer(_) => false,
            Ty::Array(t, _) => self.is_ord(&t),
            Ty::Mode(_, _) | Ty::Atomic(_) | Ty::Lock(_, _) | Ty::Guard(_, _) => false,
            Ty::Result(t, e) => self.is_ord(&t) && self.is_ord(&e),
            Ty::Named(name, args) => {
                if let Some(s) = self.structs.get(&name) {
                    let map = type_param_map(&s.generics, &args);
                    s.fields
                        .iter()
                        .all(|(_, t)| self.is_ord(&substitute(t, &map)))
                } else if let Some(e) = self.enums.get(&name) {
                    let map = type_param_map(&e.generics, &args);
                    e.variants
                        .iter()
                        .all(|v| v.payload.iter().all(|t| self.is_ord(&substitute(t, &map))))
                } else {
                    false
                }
            }
            _ => false,
        }
    }

    fn size_of(&self, ty: &Ty) -> usize {
        match self.resolve(ty) {
            Ty::Unit => 0,
            Ty::U8 | Ty::Bool => 1,
            Ty::Int | Ty::Str => 8,
            Ty::Slice(_) => 16,
            Ty::Buffer(_) | Ty::Option(_) | Ty::Result(_, _) | Ty::Named(_, _) | Ty::Param(_) => 8,
            Ty::Mode(_, _)
            | Ty::Atomic(_)
            | Ty::Array(_, _)
            | Ty::Lock(_, _)
            | Ty::Guard(_, _)
            | Ty::Const(_)
            | Ty::JoinHandle => 8,
            Ty::Var(_) | Ty::Error => 8,
        }
    }

    fn collect_type_constraints(
        &self,
        ty: &Ty,
        map: &BTreeMap<String, Ty>,
        bounds: &BTreeMap<String, BTreeSet<String>>,
        span: Span,
        out: &mut Vec<Constraint>,
    ) {
        match ty {
            Ty::Param(name) => {
                if let Some(ty) = map.get(name) {
                    for b in bounds.get(name).cloned().unwrap_or_default() {
                        out.push(Constraint {
                            ty: ty.clone(),
                            trait_name: b,
                            span,
                        });
                    }
                }
            }
            Ty::Slice(t) | Ty::Buffer(t) | Ty::Option(t) => {
                self.collect_type_constraints(t, map, bounds, span, out)
            }
            Ty::Result(t, e) => {
                self.collect_type_constraints(t, map, bounds, span, out);
                self.collect_type_constraints(e, map, bounds, span, out);
            }
            Ty::Named(_, args) => {
                for a in args {
                    self.collect_type_constraints(a, map, bounds, span, out);
                }
            }
            _ => {}
        }
    }
}

#[derive(Clone, Debug)]
struct Inferred {
    ty: Ty,
    region: Option<Region>,
    /// `Rgn*`: every region reachable through ref/val/box/slice fields.
    footprint: BTreeSet<Region>,
    buffer: Option<BufferState>,
    allocations: Vec<Allocation>,
}

impl Inferred {
    fn plain(ty: Ty) -> Self {
        Self {
            ty,
            region: None,
            footprint: BTreeSet::new(),
            buffer: None,
            allocations: Vec::new(),
        }
    }
    fn new(ty: Ty, region: Option<Region>) -> Self {
        let footprint = region.iter().cloned().collect();
        Self {
            ty,
            region,
            footprint,
            buffer: None,
            allocations: Vec::new(),
        }
    }
    fn extend_footprint(mut self, fp: impl IntoIterator<Item = Region>) -> Self {
        self.footprint.extend(fp);
        self
    }
    fn with_buffer(mut self, capacity: usize, allocation: Option<Allocation>) -> Self {
        self.buffer = Some(BufferState {
            capacity,
            len: 0,
            allocation,
        });
        if let Some(a) = allocation {
            self.allocations.push(a);
        }
        self
    }
}

fn const_int(expr: &Expr) -> Option<i64> {
    match &expr.kind {
        ExprKind::Int(v) => Some(*v),
        ExprKind::Unary { op, value } if op == "-" => {
            const_int(value).and_then(|v| v.checked_neg())
        }
        ExprKind::Binary { op, left, right } => {
            let a = const_int(left)?;
            let b = const_int(right)?;
            match op.as_str() {
                "+" => a.checked_add(b),
                "-" => a.checked_sub(b),
                "*" => a.checked_mul(b),
                "/" => a.checked_div(b),
                "%" => a.checked_rem(b),
                _ => None,
            }
        }
        _ => None,
    }
}

fn is_const_expr(expr: &Expr) -> bool {
    match &expr.kind {
        ExprKind::Int(_) | ExprKind::Bool(_) | ExprKind::Str(_) => true,
        ExprKind::Unary { value, .. } => is_const_expr(value),
        ExprKind::Binary { left, right, .. } => is_const_expr(left) && is_const_expr(right),
        _ => false,
    }
}

fn mode_of_ty(ty: &Ty) -> Option<ModeTag> {
    match ty {
        Ty::Mode(m, _) => Some(*m),
        _ => None,
    }
}

fn var_mode(info: &VarInfo) -> Option<ModeTag> {
    mode_of_ty(&info.ty).or(match info.mode {
        ParamMode::Val => Some(ModeTag::Val),
        ParamMode::Ref => Some(ModeTag::Ref),
        ParamMode::Owned => None,
    })
}

fn place_of(expr: &Expr) -> Option<Place> {
    match &expr.kind {
        ExprKind::Var(name) => Some(Place::var(name)),
        ExprKind::Field(base, field) => place_of(base).map(|p| p.field(field)),
        ExprKind::Index { base, index } => {
            let idx = const_int(index)
                .map(|n| n.to_string())
                .unwrap_or_else(|| "_".to_string());
            place_of(base).map(|p| p.index(idx))
        }
        ExprKind::Move(inner) => place_of(inner),
        _ => None,
    }
}

fn is_atomic_method(method: &str) -> bool {
    matches!(
        method,
        "load"
            | "store"
            | "swap"
            | "fetch_add"
            | "fetch_sub"
            | "fetch_and"
            | "fetch_or"
            | "fetch_xor"
            | "compare_exchange"
    )
}

fn mode_keyword(name: &str) -> Option<ModeTag> {
    match name {
        "box" => Some(ModeTag::Boxed),
        "iso" => Some(ModeTag::Iso),
        "val" => Some(ModeTag::Val),
        "ref" => Some(ModeTag::Ref),
        "shared" => Some(ModeTag::Shared),
        "atom" => Some(ModeTag::Atom),
        "rawptr" => Some(ModeTag::Raw),
        _ => None,
    }
}

// ---------------------------------------------------------------------------
// C-1: module attribute loading (frontend attrs -> ModuleTree)
// ---------------------------------------------------------------------------

fn is_ty_word(value: &crate::frontend::AttrArgValue, word: &str) -> bool {
    matches!(
        value,
        crate::frontend::AttrArgValue::Ty(crate::frontend::Ty::Path { segments, .. })
            if segments.len() == 1 && segments[0] == word
    )
}

fn int_of_attr_expr(expr: &crate::frontend::Expr) -> Option<i64> {
    match expr {
        crate::frontend::Expr::Lit(crate::frontend::Literal::Int(n)) => Some(*n),
        _ => None,
    }
}

fn capability_of_attr_ty(ty: &crate::frontend::Ty) -> Option<crate::cap_context::Capability> {
    use crate::cap_context::Capability;
    let crate::frontend::Ty::Path { segments, args } = ty else {
        return None;
    };
    if segments.len() != 1 {
        return None;
    }
    match segments[0].as_str() {
        "Unsafe" => Some(Capability::Unsafe),
        "Alloc" => Some(Capability::Alloc),
        "Dma" => Some(Capability::Dma),
        "Ffi" => Some(Capability::Ffi),
        "Spawn" => Some(Capability::Spawn),
        "Irq" => Some(Capability::Irq),
        "Mmio" => {
            // `Mmio[lo..hi]` — single range arg of integer literals
            match args.first() {
                Some(crate::frontend::TyArg::Range(lo, hi)) => {
                    match (int_of_attr_expr(lo), int_of_attr_expr(hi)) {
                        (Some(lo), Some(hi)) => Some(Capability::Mmio {
                            lo: lo as u64,
                            hi: hi as u64,
                        }),
                        _ => None,
                    }
                }
                _ => None,
            }
        }
        _ => None,
    }
}

/// Load `#[cap(...)]` / `#[forbid(unsafe)]` / `#[bounds(off)]` /
/// `#[overflow(wrapping)]` / `#[fp(fast)]` module attributes into the
/// ModuleTree entry. Attribute list: `spec/langSysQuanta.ebnf` builtin_attr;
/// semantics: `spec/cap-context.md` (lexical, non-widening, knobs only tighten).
pub(crate) fn load_module_attrs(
    attrs: &[crate::frontend::Attr],
    module: &mut crate::cap_context::Module,
) {
    use crate::cap_context::Knobs;
    use crate::frontend::AttrKind;

    let mut knobs = Knobs::default();
    for attr in attrs {
        let AttrKind::Paren(args) = &attr.kind else {
            continue;
        };
        match attr.name.as_str() {
            "cap" => {
                for a in args {
                    if let crate::frontend::AttrArgValue::Ty(ty) = &a.value {
                        if let Some(cap) = capability_of_attr_ty(ty) {
                            module.caps.insert(cap);
                        }
                    }
                }
            }
            "forbid" => {
                if args.iter().any(|a| is_ty_word(&a.value, "unsafe")) {
                    module.forbid_unsafe = true;
                }
            }
            "bounds" => {
                if args.iter().any(|a| is_ty_word(&a.value, "off")) {
                    knobs.bounds_off = true;
                }
            }
            "overflow" => {
                if args.iter().any(|a| is_ty_word(&a.value, "wrapping")) {
                    knobs.overflow_wrapping = true;
                }
            }
            "fp" => {
                if args.iter().any(|a| is_ty_word(&a.value, "fast")) {
                    knobs.fp_fast = true;
                }
            }
            _ => {}
        }
    }
    module.knobs = knobs;
}

fn is_builtin_type(name: &str) -> bool {
    matches!(
        name,
        "Unit"
            | "Int"
            | "I8"
            | "I16"
            | "I32"
            | "I64"
            | "U8"
            | "U16"
            | "U32"
            | "U64"
            | "USize"
            | "Isize"
            | "F32"
            | "F64"
            | "Bool"
            | "Char"
            | "Str"
            | "Slice"
            | "Buffer"
            | "Option"
            | "Result"
            | "Alloc"
            | "Region"
            | "Heap"
            | "Cap"
            | "Sys"
            | "Error"
            | "AllocError"
            | "I2cDev"
            | "Mmio"
            | "DmaToken"
            | "SensorState"
            | "Sample"
            | "IntRegs"
            | "Atomic"
            | "Order"
    )
}

fn is_unsigned_int(name: &str) -> bool {
    matches!(name, "U8" | "U16" | "U32" | "U64" | "USize")
}

/// Integer-family builtin names that unify with `Ty::Int` at the skeleton
/// level: the spine itself plus the unsigned family (the old unsigned-only
/// rule generalised to include `Int`, which used to trigger a false
/// `E-LS-TYPE` on `let x: Int = 0`).
fn is_int_family(name: &str) -> bool {
    name == "Int" || is_unsigned_int(name)
}

fn is_unsigned_int_named(ty: &Ty) -> bool {
    matches!(ty, Ty::Named(n, _) if is_unsigned_int(n.as_str()))
}

fn is_known_trait(bounds: &[String]) -> bool {
    bounds
        .iter()
        .all(|b| matches!(b.as_str(), "Copy" | "Eq" | "Ord" | "Arith" | "Alloc"))
}

fn is_known_effect(effect: &str) -> bool {
    matches!(
        effect,
        "Pure"
            | "Io"
            | "Alloc"
            | "Block"
            | "Panic"
            | "Write"
            | "Read"
            | "Atomic"
            | "Spawn"
            | "Irq"
            | "Dma"
            | "Hw"
            | "Asm"
            | "Unsafe"
            | "Ffi"
            | "Local"
    )
}

fn param_map(generics: &[GenericParam]) -> BTreeMap<String, Ty> {
    generics
        .iter()
        .map(|g| (g.name.clone(), Ty::Param(g.name.clone())))
        .collect()
}

fn type_param_map(generics: &[GenericParam], args: &[Ty]) -> BTreeMap<String, Ty> {
    generics
        .iter()
        .zip(args)
        .map(|(g, t)| (g.name.clone(), t.clone()))
        .collect()
}

fn bound_map(generics: &[GenericParam]) -> BTreeMap<String, BTreeSet<String>> {
    generics
        .iter()
        .map(|g| (g.name.clone(), g.bounds.iter().cloned().collect()))
        .collect()
}

fn substitute(ty: &Ty, map: &BTreeMap<String, Ty>) -> Ty {
    match ty {
        Ty::Param(name) => map.get(name).cloned().unwrap_or_else(|| ty.clone()),
        Ty::Slice(t) => Ty::Slice(Box::new(substitute(t, map))),
        Ty::Buffer(t) => Ty::Buffer(Box::new(substitute(t, map))),
        Ty::Option(t) => Ty::Option(Box::new(substitute(t, map))),
        Ty::Result(t, e) => Ty::Result(Box::new(substitute(t, map)), Box::new(substitute(e, map))),
        Ty::Named(n, args) => {
            Ty::Named(n.clone(), args.iter().map(|a| substitute(a, map)).collect())
        }
        Ty::Mode(m, t) => Ty::Mode(*m, Box::new(substitute(t, map))),
        Ty::Atomic(t) => Ty::Atomic(Box::new(substitute(t, map))),
        Ty::Array(t, n) => Ty::Array(Box::new(substitute(t, map)), *n),
        Ty::Lock(t, r) => Ty::Lock(Box::new(substitute(t, map)), *r),
        Ty::Guard(t, r) => Ty::Guard(Box::new(substitute(t, map)), *r),
        _ => ty.clone(),
    }
}

fn first_unresolved(ty: &Ty) -> Option<u32> {
    match ty {
        Ty::Var(v) => Some(*v),
        Ty::Slice(t) | Ty::Buffer(t) | Ty::Option(t) => first_unresolved(t),
        Ty::Result(t, e) => first_unresolved(t).or_else(|| first_unresolved(e)),
        Ty::Named(_, args) => args.iter().find_map(first_unresolved),
        Ty::Mode(_, t) | Ty::Atomic(t) | Ty::Array(t, _) | Ty::Lock(t, _) | Ty::Guard(t, _) => {
            first_unresolved(t)
        }
        _ => None,
    }
}

fn callee_path(expr: &Expr) -> Option<Vec<String>> {
    match &expr.kind {
        ExprKind::Var(name) => Some(vec![name.clone()]),
        ExprKind::Field(recv, name) => {
            let mut p = callee_path(recv)?;
            p.push(name.clone());
            Some(p)
        }
        _ => None,
    }
}

fn is_type_path(expr: &Expr) -> bool {
    match &expr.kind {
        ExprKind::Var(name) => name
            .chars()
            .next()
            .map(|c| c.is_uppercase())
            .unwrap_or(false),
        ExprKind::Field(recv, _) => is_type_path(recv),
        _ => false,
    }
}

fn join_set(set: &BTreeSet<String>) -> String {
    set.iter().cloned().collect::<Vec<_>>().join(", ")
}
