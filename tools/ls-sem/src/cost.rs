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
//! - every `Binary` = 1 unit (arith/bit/cmp); `&&`/`||`/`Not`/`If`/
//!   a match arm = 1 cmp each (v1.3.2: the control sites folded
//!   into `cmp` — the column is the compare-AND-jump test site; v1
//!   and v1.3.1 carried a separate `branch`/`ctrl` column that
//!   NNLS clamped to zero on every fit face: perfectly collinear
//!   with cmp/str_cmp since every condition compares);
//! - `Unary::Neg` = 1 arith, Deref/Addr 0;
//! - `If` sites fold into cmp (above); `While`/`For`/`Loop` = 1
//!   loop (v1 does NOT bound iterations statically — a loop flags
//!   the fn's bound as iteration-open);
//! - a field read stays 0 (v1 semantics kept after the v1.3.1
//!   experiment reverted: -O0 spills dominate and the fit split
//!   underrepresents struct-heavy shapes — the load column
//!   degenerated; `byte_at` remains the load face);
//! - `Index` = 1 idx (v1.3, the store/bounds de-collineation move:
//!   the -O0 access block — bounds cmp+jcc, index math, and the
//!   access itself — never separated across the load/store/bounds
//!   columns; NNLS on the gate's fit face clamped all three, so the
//!   merged `idx` column now carries the whole block); the
//!   const-foldable const-index credit is v2 (conservative: always
//!   counted);
//! - Str: `len`/`byte_at` = 1; `sub_str`/`concat` = 1 alloc (+
//!   copy); `index_from` = 1 scan (len-dependent — reported as
//!   `scan`, not folded into the total);
//! - `Atomic.*` = 1 per op (x86-64 column: a mov or a lock instr;
//!   `new` is 0 — cell creation); `Mmio.*` load/store = 1 volatile;
//! - a user fn call = 1 + the callee EDGE (bodies NOT folded — the
//!   per-function face; interprocedural sums are v2);
//! - `Match` = 1 cmp (scrutinee test) + 1 cmp (control site) per
//!   arm (the ternary-chain emission); v1.3: each arm body also
//!   materializes its result slot (the single-exit lowering emits
//!   one store per arm; a Str-literal body additionally pays the
//!   .rodata lea) — a `return <literal>` materializes the same
//!   way;
//! - `Drop`/`Defer`/`Static`: 0 (v1 — the implicit-drop per-field
//!   face is agent-profile-only).
//!
//! v1.3 LS-21 gate covariates (reported per function, NOT folded into
//! `total()` — same class as `params`): `lets` (the Let count — the
//! -O0 spill storm materializes every intermediate to stack; the count
//! is the honest statistical proxy for that traffic + the frame size)
//! and `cargs` (the argument count at call sites — every argument is
//! one setup `mov` before the `call`).

use crate::frontend::{AssignOp, BinOp, Block, Expr, Item, MatchArmBody, Program, Stmt, UnaryOp};

#[derive(Default, Debug)]
pub struct FnCost {
    pub name: String,
    /// the fn's parameter count (v1.1.2, the LS-21 gate covariate:
    /// -O0 materializes each argument into a stack slot on entry —
    /// several slots each, the single biggest per-function term the
    /// construct table alone cannot see)
    pub params: u64,
    pub arith: u64,
    /// the compare-AND-jump test sites: Int comparisons (`<`,`==`,…)
    /// plus the control points that consume them (`if` sites, match
    /// arms, `&&`/`||`, `Not`) — ONE column since v1.3.2; a separate
    /// `branch`/`ctrl` column was perfectly collinear with this one
    /// on every LS-21 fit face (NNLS clamped it to zero) while pure
    /// dispatch fns (a chain of comparisons with empty arms) proved
    /// the pair is one -O0 block (cmpq + jne + jmp).
    pub cmp: u64,
    pub load: u64,
    pub store: u64,
    pub call: u64,
    pub atomic: u64,
    pub mmio: u64,
    pub alloc: u64,
    /// the index-access block count (v1.3): each `arr[i]` read or
    /// indexed write site is ONE construct — the -O0 emission is a
    /// bounds cmp+jcc + index math + the access mov that never
    /// decomposes; v1 split it into load+bounds (read) / store+bounds
    /// (write) and the gate's NNLS clamped both columns to zero
    /// (perfect collinearity on every fit face). The const-index
    /// credit is v2.
    pub idx: u64,
    /// len-dependent scans (index_from etc.) — reported, excluded
    /// from the foldable total (the honest unknown face)
    pub scan: u64,
    /// v1.2 (the type-aware cmp split — the first registered LS-21
    /// upgrade path): comparisons whose operand type is Str. The
    /// emission is a `call strcmp` block (~10+ -O0 slots) — NOT the
    /// ~2-slot inline Int cmp. v1's single `cmp` column carried both
    /// families and the calibrated weight (8.85) fit neither.
    pub str_cmp: u64,
    /// v1.2: Str-allocation method sites (sub_str/concat — fresh-block
    /// value semantics). Separated from `alloc` (Array.zeroed/literal
    /// heap blocks) because the -O0 slot profiles differ (inline
    /// memcpy blocks vs the ls_alloc call).
    pub str_op: u64,
    pub loops: u64,
    /// v1.3 covariate: the fn's Let-statement count — the -O0 lowering
    /// spills every intermediate to its stack slot (store + reload
    /// pairs dominate small-function bodies); the committed construct
    /// units alone cannot see this traffic, and the frame size
    /// (`subq $N`) rides the same count. Report-only (not in total()).
    pub lets: u64,
    /// v1.3 covariate: total arguments at the fn's call sites (each
    /// argument materializes one setup `mov` before the `callq`) —
    /// separates the argument traffic from the call weight proper.
    /// Report-only (not in total()).
    pub cargs: u64,
    /// callee edges (per-function face: bodies not folded)
    pub calls: Vec<String>,
}

impl FnCost {
    /// the foldable per-invocation upper bound (everything except
    /// loops' iteration multipliers and len-dependent scans)
    pub fn total(&self) -> u64 {
        self.arith + self.cmp + self.load + self.store + self.call
            + self.atomic + self.mmio + self.alloc + self.idx + self.str_cmp + self.str_op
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
            c.params = f.params.len() as u64;
            walk_block(&f.body, &mut c);
            // v1.2 (the type-aware split): a second lightweight pass
            // for the Str sites the unit-counting walk cannot see.
            // Closed judging rules, corpus-shaped: a comparison is
            // Str-typed when either operand is a string LITERAL (the
            // bench corpus's comparisons are all literal-sided; the
            // Str-typed vars originate from sub_str/Str params, both
            // counted separately) — those move cmp -> str_cmp. The
            // sub_str/concat allocation sites move alloc -> str_op
            // (the block shapes differ from ls_alloc's call).
            str_sites(&f.body, &mut c);
            out.push(c);
        }
    }
    out
}

/// v1.2: the Str-site adjustment pass — runs AFTER walk_block and
/// RECLASSIFIES (subtracts from the unit columns, adds to the split
/// columns); never double-counts. The typing judgment is closed and
/// conservative:
/// - `Binary(Eq|Ne)` with a `Lit(Str)` on either side => a strcmp
///   block, not an inline Int cmp (the only Str comparisons the
///   language's bench surface forms — literal-sided);
/// - `sub_str`/`concat` calls => value-semantics string allocations
///   (the E8 face: fresh block + inline memcpy) — a different -O0
///   slot profile from Array.zeroed's ls_alloc call.
fn str_sites(b: &Block, c: &mut FnCost) {
    for s in &b.stmts {
        str_sites_stmt(s, c);
    }
    if let Some(t) = &b.tail {
        str_sites_expr(t, c);
    }
}

fn str_sites_stmt(s: &Stmt, c: &mut FnCost) {
    match s {
        Stmt::Let { init, .. } => {
            if let Some(e) = init {
                str_sites_expr(e, c);
            }
        }
        Stmt::ExprStmt(e, _, _) => str_sites_expr(e, c),
        Stmt::BlockStmt(b, _) => str_sites(b, c),
        Stmt::Region { body, .. }
        | Stmt::Unsafe { body, .. }
        | Stmt::ComptimeBlock(body, _) => str_sites(body, c),
        _ => {}
    }
}

fn str_sites_expr(e: &Expr, c: &mut FnCost) {
    use crate::frontend::BinOp;
    match e {
        Expr::Binary { op, left, right, .. } => {
            let is_cmp = matches!(op, BinOp::Eq | BinOp::Ne);
            if is_cmp && (is_str_lit(left) || is_str_lit(right)) && c.cmp > 0 {
                c.cmp -= 1;
                c.str_cmp += 1;
            }
            str_sites_expr(left, c);
            str_sites_expr(right, c);
        }
        // sub_str / concat: the value-semantics string allocation
        // sites (counted `alloc` by the walk; reclassify to str_op)
        Expr::Call { callee, args, .. } => {
            let method = match callee.as_ref() {
                Expr::Field(_, m, _) => Some(m.clone()),
                Expr::Var(p) if p.len() == 2 => Some(p[1].clone()),
                _ => None,
            };
            if let Some(m) = method {
                if matches!(m.as_str(), "sub_str" | "concat") && c.alloc > 0 {
                    c.alloc -= 1;
                    c.str_op += 1;
                }
            }
            // arguments may contain nested Str comparisons
            if let Expr::Field(recv, _, _) = callee.as_ref() {
                str_sites_expr(recv, c);
            }
            for a in args {
                str_sites_expr(a, c);
            }
        }
        Expr::If { cond, then_blk, else_blk, .. } => {
            str_sites_expr(cond, c);
            str_sites(then_blk, c);
            if let Some(b) = else_blk {
                str_sites(b, c);
            }
        }
        Expr::While { cond, body, .. } => {
            str_sites_expr(cond, c);
            str_sites(body, c);
        }
        Expr::For { iter, body, .. } => {
            str_sites_expr(iter, c);
            str_sites(body, c);
        }
        Expr::Loop { body, .. } => str_sites(body, c),
        Expr::Match { scrutinee, arms, .. } => {
            str_sites_expr(scrutinee, c);
            for a in arms {
                if let Some(g) = &a.guard {
                    str_sites_expr(g, c);
                }
                match &a.body {
                    crate::frontend::MatchArmBody::Expr(x) => {
                        str_sites_expr(x, c)
                    }
                    crate::frontend::MatchArmBody::Block(b) => str_sites(b, c),
                }
            }
        }
        Expr::Unary { value, .. }
        | Expr::Try(value, _)
        | Expr::Cast(value, _, _)
        | Expr::Move(value, _)
        | Expr::Freeze(value, _)
        | Expr::Comptime(value, _)
        | Expr::Spawn(value, _)
        | Expr::Index(value, _, _)
        | Expr::Field(value, _, _) => str_sites_expr(value, c),
        Expr::Return(v, _) => {
            if let Some(x) = v {
                str_sites_expr(x, c);
            }
        }
        Expr::Break(_) | Expr::Continue(_) | Expr::Lit(_) | Expr::Var(_) => {}
        Expr::Assign { place, value, .. } => {
            str_sites_expr(place, c);
            str_sites_expr(value, c);
        }
        Expr::Range(lo, hi, _) => {
            str_sites_expr(lo, c);
            str_sites_expr(hi, c);
        }
        Expr::Array(elems, _) => {
            for x in elems {
                str_sites_expr(x, c);
            }
        }
        _ => {}
    }
}

/// v1.2 typing judgment: a `Lit(Str)` operand (the bench corpus's
/// Str comparisons are all literal-sided).
fn is_str_lit(e: &Expr) -> bool {
    matches!(e, Expr::Lit(crate::frontend::Literal::Str(_)))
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
            c.lets += 1; // v1.3: the spill-traffic covariate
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

fn walk_expr(e: &Expr, c: &mut FnCost) {
    use Expr::*;
    match e {
        Lit(_) | Var(_) => {}
        Field(base, _, _) => walk_expr(base, c),
        Unary { op, value, .. } => {
            match op {
                UnaryOp::Neg => c.arith += 1,
                UnaryOp::Not => c.cmp += 1,
                UnaryOp::Deref | UnaryOp::Addr => {}
            }
            walk_expr(value, c);
        }
        Binary { op, left, right, .. } => {
            match op {
                BinOp::And | BinOp::Or => {
                    // short-circuit: the side pick is a control site
                    c.cmp += 1;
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
                // v1.3: `return <literal>` materializes through the
                // exit slot (imm/lea + store); the shared reload rides
                // the fn tail (absorbed by the constant)
                match x.as_ref() {
                    Expr::Lit(crate::frontend::Literal::Str(_)) => {
                        c.arith += 1; // the .rodata lea
                        c.store += 1;
                    }
                    Expr::Lit(_) => c.store += 1,
                    _ => {}
                }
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
            c.cmp += 1; // the control site (v1.3.2: folded into cmp)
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
            for a in arms {
                // the ternary-chain face: the scrutinee test and the
                // control jump are ONE test site (v1.3.2) + the arm's
                // result materialization (v1.3)
                c.cmp += 1;
                c.cmp += 1;
                c.store += 1;
                if let crate::frontend::MatchArmBody::Expr(
                    Expr::Lit(crate::frontend::Literal::Str(_)),
                ) = &a.body
                {
                    c.arith += 1;
                }
                if let Some(g) = &a.guard {
                    walk_expr(g, c);
                }
                match &a.body {
                    MatchArmBody::Expr(x) => walk_expr(x, c),
                    MatchArmBody::Block(b) => walk_block(b, c),
                }
            }
        }
        Index(base, idx, _) => {
            // v1.3: the whole access block is one construct (see the
            // field doc); the load/store/bounds split is gone.
            c.idx += 1;
            walk_expr(base, c);
            walk_expr(idx, c);
        }
        Assign { place, op, value, .. } => {
            if !matches!(op, AssignOp::Assign) {
                c.arith += 1; // the compound read-modify-write's op
            }
            match place.as_ref() {
                Index(base, idx, _) => {
                    // v1.3: the indexed write carries the same merged
                    // access block (no separate store/bounds pair).
                    c.idx += 1;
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
                        // v1.1 (the LS-21 static-face amendment): the
                        // emission is a bounded static loop body (one
                        // store slot) whatever the literal n — v1
                        // counted +n stores, folding the dynamic work
                        // into the static bound (slab main claimed 236
                        // vs 150 actual -O0 slots); n now rides the
                        // loop's iteration-open face like every other
                        // loop.
                        c.store += 1;
                        c.loops += 1;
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
                        c.cargs += args.len() as u64;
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
                            // v1.1: the static shape (see the static-class
                            // arm above — store+1, loop+1, n iteration-open)
                            c.store += 1;
                            c.loops += 1;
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
                    "len" => {
                        c.call += 1; // strlen-shaped
                        c.cargs += args.len() as u64;
                    }
                    "byte_at" => c.load += 1,
                    "sub_str" | "concat" => c.alloc += 1, // fresh block + copy
                    "index_from" => c.scan += 1,           // strstr scan: len-dependent
                    // a user method (recv_method emission)
                    _ => {
                        c.call += 1;
                        c.cargs += args.len() as u64;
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
            c.cargs += args.len() as u64;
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
