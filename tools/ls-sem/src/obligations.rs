//! obligations.rs - S3-4 (11 plan): the unsafe proof-obligation extractor.
//!
//! S17 (`spec/semantics.md`): an `unsafe` block's exit records an audit
//! entry `τ += (Audit, site, obligations)` - the block position and the
//! proof-obligation list. This module surfaces those entries for `ls
//! audit`: every raw dereference inside an `unsafe` block is a
//! `W(l, o, T)` witness site (S18: aligned ∧ `0 ≤ o < size(l,T)` ∧
//! `LIVE(l)` ∧ provenance tag valid) - the four obligation fields the
//! contract must carry (UB-8/9/10's runtime face - **S3-7: the runtime
//! enforcement is delivered**: `runtime.rs` enforces all four W fields at
//! runtime (bounds/live/align/tag - a violation is a defined error, never
//! UB); the static decidable subset rides the checker, the rest is the
//! contract's job).
//!
//! The extraction is syntactic (frontend AST): a `Deref` unary inside an
//! `Unsafe` block. Typing is the checker's authority (a non-rawptr deref
//! is already `E-LS-TYPE`); here we list what each site owes.

use crate::frontend::{self, Expr, Item, Program, Stmt};

/// One witness site: the function, the span, the W-fields owed.
#[derive(Debug, Clone)]
pub struct ObligationSite {
    pub fn_name: String,
    pub span: String,
    pub obligations: Vec<String>,
}

/// The four `W(l, o, T)` fields (S18 / `spec/ub.md` §2.4).
pub const W_FIELDS: [&str; 4] = ["align", "bounds", "live", "tag"];

/// Collect the raw-deref sites of a block body (a `Deref` unary anywhere
/// inside the block - the unsafe context is the caller's).
fn collect_deref(block: &frontend::Block, v: &mut Vec<(Expr, frontend::Span)>) {
    for stmt in &block.stmts {
        match stmt {
            Stmt::ExprStmt(e, _, _) => collect_deref_expr(e, v),
            Stmt::Let { init, .. } => {
                if let Some(e) = init {
                    collect_deref_expr(e, v);
                }
            }
            Stmt::BlockStmt(b, _) => collect_deref(b, v),
            Stmt::Region { body, .. } => collect_deref(body, v),
            _ => {}
        }
    }
    if let Some(tail) = &block.tail {
        collect_deref_expr(tail, v);
    }
}

fn collect_deref_expr(expr: &Expr, v: &mut Vec<(Expr, frontend::Span)>) {
    use Expr::*;
    match expr {
        Unary { op: frontend::UnaryOp::Deref, value, span } => {
            v.push(((**value).clone(), *span));
        }
        Binary { left, right, .. } => {
            collect_deref_expr(left, v);
            collect_deref_expr(right, v);
        }
        Call { callee, args, .. } => {
            collect_deref_expr(callee, v);
            for a in args {
                collect_deref_expr(a, v);
            }
        }
        Field(base, _, _) => collect_deref_expr(base, v),
        Index(base, idx, _) => {
            collect_deref_expr(base, v);
            collect_deref_expr(idx, v);
        }
        If { cond, then_blk, else_blk, .. } => {
            collect_deref_expr(cond, v);
            collect_deref(then_blk, v);
            if let Some(eb) = else_blk {
                collect_deref(eb, v);
            }
        }
        While { cond, body, .. } => {
            collect_deref_expr(cond, v);
            collect_deref(body, v);
        }
        For { iter, body, .. } => {
            collect_deref_expr(iter, v);
            collect_deref(body, v);
        }
        Loop { body, .. } => collect_deref(body, v),
        Match { scrutinee, arms, .. } => {
            collect_deref_expr(scrutinee, v);
            for arm in arms {
                match &arm.body {
                    frontend::MatchArmBody::Expr(e) => collect_deref_expr(e, v),
                    frontend::MatchArmBody::Block(b) => collect_deref(b, v),
                }
                if let Some(g) = &arm.guard {
                    collect_deref_expr(g, v);
                }
            }
        }
        Borrow { place, body, .. } => {
            collect_deref_expr(place, v);
            collect_deref(body, v);
        }
        Recover(body, _) => collect_deref(body, v),
        Freeze(inner, _) => collect_deref_expr(inner, v),
        _ => {}
    }
}

/// Extract the obligation sites of a program (item order): every raw
/// deref inside an `unsafe` block, with its function and span.
pub fn extract(fprog: &Program) -> Vec<ObligationSite> {
    let mut out = Vec::new();
    for item in &fprog.items {
        if let Item::Fn(f) = item {
            for stmt in &f.body.stmts {
                if let Stmt::Unsafe { body, .. } = stmt {
                    for site in deref_sites_of(body) {
                        out.push(ObligationSite {
                            fn_name: f.name.clone(),
                            span: format!("{}:{}", site.1.start, site.1.end),
                            obligations: W_FIELDS.iter().map(|f| format!("W.{}", f)).collect(),
                        });
                    }
                }
            }
        }
    }
    out
}

/// The deref sites of an unsafe block body: (expr, span) pairs.
fn deref_sites_of(block: &frontend::Block) -> Vec<(Expr, frontend::Span)> {
    let mut v = Vec::new();
    collect_deref(block, &mut v);
    v
}
