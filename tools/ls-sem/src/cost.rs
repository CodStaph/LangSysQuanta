//! cost.rs — the construct-cost summarizer (00 §6.10, decision D21;
//! spec/cost.md's `ls cost` minimal face).
//!
//! `ls-sem cost <file>` reports a PER-FUNCTION STATIC upper bound
//! built from the construct-cost table — every counted unit is a
//! committed construct cost, NOT a generated-instruction count
//! (clang folds and unrolls; the LS-21 10% deviation gate compares
//! the two faces on the same inputs — the next spec/cost.md todo).
//!
//! v1 face (00 §6.10 first table + the E9 value emissions):
//! - ref borrow / iso-box move / freeze / recover: 0 (compile-time);
//! - every `Binary` = 1 unit (arith/bit/cmp); `&&`/`||` add 1 branch
//!   (short-circuit);
//! - `Unary::Neg` = 1 arith, `Not` = 1 branch; Deref/Addr 0;
//! - `If` = 1 branch; `While`/`For`/`Loop` = 1 loop (v1 does NOT
//!   bound iterations statically — a loop flags the fn's bound as
//!   iteration-open);
//! - `Index` = 1 load (or store, under Assign) + 1 bounds cmp; the
//!   const-foldable const-index credit is v2 (conservative: always
//!   counted);
//! - array literal = 1 alloc + N stores; `Array.zeroed(n)` =
//!   1 alloc + n stores (the E9 emission shape);
//! - Str: `len`/`byte_at` = 1; `sub_str`/`concat` = 1 alloc (+
//!   copy); `index_from` = 1 scan (len-dependent — reported as
//!   `scan`, not folded into the total);
//! - `Atomic.*` = 1 per op (x86-64 column: a mov or a lock instr;
//!   `new` is 0 — cell creation); `Mmio.*` load/store = 1 volatile;
//! - a user fn call = 1 + the callee EDGE (bodies NOT folded — the
//!   per-function face; interprocedural sums are v2);
//! - `Match` = 1 cmp+branch per arm (the ternary-chain emission);
//! - `Drop`/`Defer`/`Static`: 0 (v1 — the implicit-drop per-field
//!   face is agent-profile-only).

use crate::frontend::{AssignOp, BinOp, Block, Expr, Item, MatchArmBody, Program, Stmt, UnaryOp};

#[derive(Default, Debug)]
pub struct FnCost {
    pub name: String,
    pub arith: u64,
    pub cmp: u64,
    pub branch: u64,
    pub load: u64,
    pub store: u64,
    pub call: u64,
    pub atomic: u64,
    pub mmio: u64,
    pub alloc: u64,
    pub bounds: u64,
    /// len-dependent scans (index_from etc.) — reported, excluded
    /// from the foldable total (the honest unknown face)
    pub scan: u64,
    pub loops: u64,
    /// callee edges (per-function face: bodies not folded)
    pub calls: Vec<String>,
}

impl FnCost {
    /// the foldable per-invocation upper bound (everything except
    /// loops' iteration multipliers and len-dependent scans)
    pub fn total(&self) -> u64 {
        self.arith + self.cmp + self.branch + self.load + self.store + self.call
            + self.atomic + self.mmio + self.alloc + self.bounds
    }
}

/// Summarize every function in the program (fn items + ISR fns —
/// every FnDef item contributes its own row).
pub fn summary(fprog: &Program) -> Vec<FnCost> {
    let mut out = Vec::new();
    for item in &fprog.items {
        if let Item::Fn(f) = item {
            let mut c = FnCost::default();
            c.name = f.name.clone();
            walk_block(&f.body, &mut c);
            out.push(c);
        }
    }
    out
}

fn walk_block(b: &Block, c: &mut FnCost) {
    for s in &b.stmts {
        walk_stmt(s, c);
    }
    if let Some(t) = &b.tail {
        walk_expr(t, c);
    }
}

fn walk_stmt(s: &Stmt, c: &mut FnCost) {
    match s {
        Stmt::Let { init, .. } => {
            if let Some(e) = init {
                walk_expr(e, c);
            }
        }
        Stmt::ExprStmt(e, _, _) => walk_expr(e, c),
        Stmt::BlockStmt(b, _) => walk_block(b, c),
        Stmt::Region { quota, body, .. } => {
            if let Some(q) = quota {
                walk_expr(q, c);
            }
            walk_block(body, c);
        }
        Stmt::Unsafe { body, .. } | Stmt::ComptimeBlock(body, _) => walk_block(body, c),
        // Defer / Drop / Static: 0 (v1 — see the module doc)
        _ => {}
    }
}

/// a two-segment Var path's first segment (the `Class.method` faces:
/// Atomic.new, Array.zeroed, ...)
fn static_class(e: &Expr) -> Option<(&str, &str)> {
    if let Expr::Var(p) = e {
        if p.len() == 2 {
            return Some((p[0].as_str(), p[1].as_str()));
        }
    }
    None
}

fn lit_int(e: &Expr) -> Option<i64> {
    if let Expr::Lit(crate::frontend::Literal::Int(v)) = e {
        Some(*v)
    } else {
        None
    }
}

fn walk_expr(e: &Expr, c: &mut FnCost) {
    use Expr::*;
    match e {
        Lit(_) | Var(_) => {}
        Field(base, _, _) => walk_expr(base, c),
        Unary { op, value, .. } => {
            match op {
                UnaryOp::Neg => c.arith += 1,
                UnaryOp::Not => c.branch += 1,
                UnaryOp::Deref | UnaryOp::Addr => {}
            }
            walk_expr(value, c);
        }
        Binary { op, left, right, .. } => {
            match op {
                BinOp::And | BinOp::Or => {
                    // short-circuit: the side pick is a branch
                    c.branch += 1;
                }
                BinOp::Eq
                | BinOp::Ne
                | BinOp::Lt
                | BinOp::Le
                | BinOp::Gt
                | BinOp::Ge => c.cmp += 1,
                _ => c.arith += 1,
            }
            walk_expr(left, c);
            walk_expr(right, c);
        }
        Cast(inner, _, _) => walk_expr(inner, c),
        Range(lo, hi, _) => {
            walk_expr(lo, c);
            walk_expr(hi, c);
        }
        Tuple(es, _) => {
            for x in es {
                walk_expr(x, c);
            }
        }
        // the E9 value face: a heap block + one store per element
        Array(elems, _) => {
            c.alloc += 1;
            c.store += elems.len() as u64;
            for x in elems {
                walk_expr(x, c);
            }
        }
        Try(inner, _) => walk_expr(inner, c),
        Break(_) | Continue(_) => {}
        Return(v, _) => {
            if let Some(x) = v {
                walk_expr(x, c);
            }
        }
        Spawn(inner, _) => {
            c.call += 1;
            walk_expr(inner, c);
        }
        Asm { .. } => {
            // an asm block's cost is its template's — not modeled
            // (v1; a raw face, outside the committed table)
        }
        Move(inner, _) => {
            // 00 §6.10: move = 0 (ownership transfer)
            walk_expr(inner, c);
        }
        Freeze(inner, _) => walk_expr(inner, c),
        Comptime(inner, _) => walk_expr(inner, c),
        Closure { body, .. } => walk_expr(body, c),
        Recover(body, _) => walk_block(body, c),
        Borrow { place, body, .. } => {
            walk_expr(place, c);
            walk_block(body, c);
        }
        StructLit { fields, .. } => {
            for f in fields {
                if let Some(v) = &f.value {
                    walk_expr(v, c);
                }
            }
        }
        If { cond, then_blk, else_blk, .. } => {
            c.branch += 1;
            walk_expr(cond, c);
            walk_block(then_blk, c);
            if let Some(b) = else_blk {
                walk_block(b, c);
            }
        }
        While { cond, body, .. } => {
            c.loops += 1;
            walk_expr(cond, c);
            walk_block(body, c);
        }
        For { iter, body, .. } => {
            c.loops += 1;
            walk_expr(iter, c);
            walk_block(body, c);
        }
        Loop { body, .. } => {
            c.loops += 1;
            walk_block(body, c);
        }
        Match { scrutinee, arms, .. } => {
            walk_expr(scrutinee, c);
            for arm in arms {
                // the ternary-chain face: one cmp+branch per arm
                c.cmp += 1;
                c.branch += 1;
                if let Some(g) = &arm.guard {
                    walk_expr(g, c);
                }
                match &arm.body {
                    MatchArmBody::Expr(x) => walk_expr(x, c),
                    MatchArmBody::Block(b) => walk_block(b, c),
                }
            }
        }
        Index(base, idx, _) => {
            c.load += 1;
            c.bounds += 1; // conservative: the const-index credit is v2
            walk_expr(base, c);
            walk_expr(idx, c);
        }
        Assign { place, op, value, .. } => {
            if !matches!(op, AssignOp::Assign) {
                c.arith += 1; // the compound read-modify-write's op
            }
            match place.as_ref() {
                Index(base, idx, _) => {
                    c.store += 1;
                    c.bounds += 1; // conservative (v2: const credit)
                    walk_expr(base, c);
                    walk_expr(idx, c);
                }
                _ => {
                    c.store += 1;
                    walk_expr(place, c);
                }
            }
            walk_expr(value, c);
        }
        Call { callee, args, .. } => {
            // the builtin class faces (two-segment Var callees first)
            if let Some((cls, method)) = static_class(callee) {
                match (cls, method) {
                    ("Atomic", "new") => {}
                    ("Atomic", _) => c.atomic += 1, // x86-64 col: mov/lock x 1
                    ("Mmio", "new") => {}
                    ("Mmio", _) => c.mmio += 1, // volatile load/store
                    ("Array", "zeroed") => {
                        c.alloc += 1;
                        // the E9 emission: + n zero stores (literal n)
                        if let Some(n) = args.first().and_then(lit_int) {
                            c.store += n.max(0) as u64;
                        }
                        for a in args {
                            walk_expr(a, c);
                        }
                        return;
                    }
                    // a user struct's .new -> the compound-literal face
                    (_, "new") => {
                        for a in args {
                            walk_expr(a, c);
                        }
                        return;
                    }
                    _ => {
                        c.call += 1;
                        c.calls.push(method.to_string());
                        for a in args {
                            walk_expr(a, c);
                        }
                        return;
                    }
                }
                for a in args {
                    walk_expr(a, c);
                }
                return;
            }
            if let Expr::Field(recv, method, _) = callee.as_ref() {
                // the Class.method faces also arrive with a FIELD
                // receiver (Field(Var(["Array"]), "zeroed") — the
                // same split the codegen's recv/cls arms handle);
                // mirror the two-segment static_class table
                let recv_cls = match recv.as_ref() {
                    Expr::Var(p) if p.len() == 1 => Some(p[0].as_str()),
                    _ => None,
                };
                if let Some(cls) = recv_cls {
                    match (cls, method.as_str()) {
                        ("Atomic", "new") | ("Mmio", "new") => {}
                        ("Atomic", _) => {
                            c.atomic += 1; // x86-64 col: mov/lock x 1
                            walk_expr(recv, c);
                            for a in args {
                                walk_expr(a, c);
                            }
                            return;
                        }
                        ("Mmio", _) => {
                            c.mmio += 1; // volatile load/store
                            walk_expr(recv, c);
                            for a in args {
                                walk_expr(a, c);
                            }
                            return;
                        }
                        ("Array", "zeroed") => {
                            c.alloc += 1;
                            if let Some(n) = args.first().and_then(lit_int) {
                                c.store += n.max(0) as u64;
                            }
                            walk_expr(recv, c);
                            for a in args {
                                walk_expr(a, c);
                            }
                            return;
                        }
                        _ => {} // a user struct's .new / method: below
                    }
                }
                match method.as_str() {
                    "len" => c.call += 1, // strlen-shaped
                    "byte_at" => c.load += 1,
                    "sub_str" | "concat" => c.alloc += 1, // fresh block + copy
                    "index_from" => c.scan += 1,           // strstr scan: len-dependent
                    // a user method (recv_method emission)
                    _ => {
                        c.call += 1;
                        c.calls.push(method.clone());
                    }
                }
                walk_expr(recv, c);
                for a in args {
                    walk_expr(a, c);
                }
                return;
            }
            // plain user fn call
            c.call += 1;
            if let Expr::Var(p) = callee.as_ref() {
                if let Some(last) = p.last() {
                    c.calls.push(last.clone());
                }
            }
            walk_expr(callee, c);
            for a in args {
                walk_expr(a, c);
            }
        }
    }
}
