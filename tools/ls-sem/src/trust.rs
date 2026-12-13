//! S1-2 (09 plan): trusted.lock failure-closed trust face (spec/trust.md §1).
//!
//! Minimal v0 schema (the spike format, frozen by trust.md): one `[[trusted]]`
//! table per entry plus `[[revoked]]` advisory entries (crate/version/
//! content_hash → unsound); lookup order: `LS_TRUSTED_LOCK` env →
//! the source file's directory → the current directory. Failure-closed:
//! a `#[trusted(...)]`-annotated function with no matching entry, a
//! content-hash mismatch, or an advisory revocation is `E-LS-TRUST`
//! (the Safe closure does not hold).

use std::path::{Path, PathBuf};

use crate::frontend;

/// FNV-1a 64 (the spike's hash; the final format should move to SHA-256 -
/// trust.md §1 - the v0 face keeps the frozen spike format).
pub fn fnv1a64(data: &[u8]) -> u64 {
    let mut h: u64 = 0xcbf29ce484222325;
    for &b in data {
        h ^= b as u64;
        h = h.wrapping_mul(0x100000001b3);
    }
    h
}

/// One `[[trusted]]` entry.
#[derive(Clone, Debug)]
pub struct TrustedEntry {
    pub crate_name: String,
    pub version: String,
    /// "fnv1a64:<16 hex>" of the current source (CRLF normalized to LF).
    pub content_hash: String,
    pub audit_report_hash: String,
    /// "public-api" covers the whole crate; "<fn>" covers one function.
    pub scope: String,
}

/// One `[[revoked]]` entry: (crate, version, hash) → unsound.  An advisory
/// revocation (trust.md §接口: advisory 与吊销): a trusted entry matching
/// this triple is unsound - the Safe closure fails closed.
#[derive(Clone, Debug)]
pub struct RevokedEntry {
    pub crate_name: String,
    pub version: String,
    pub content_hash: String,
}

/// Parse the spike TOML subset (zero-dependency: line-based `key = "value"`
/// pairs grouped by `[[trusted]]` / `[[revoked]]` headers; comments and blank
/// lines skipped).
pub fn parse_lock(src: &str) -> Vec<TrustedEntry> {
    let mut entries = Vec::new();
    let mut cur: Option<TrustedEntry> = None;
    for line in src.lines() {
        let line = line.trim();
        if line.starts_with('#') || line.is_empty() {
            continue;
        }
        if line == "[[trusted]]" {
            if let Some(e) = cur.take() {
                entries.push(e);
            }
            cur = Some(TrustedEntry {
                crate_name: String::new(),
                version: String::new(),
                content_hash: String::new(),
                audit_report_hash: String::new(),
                scope: String::new(),
            });
            continue;
        }
        if line == "[[revoked]]" {
            // the revocation blocks belong to parse_revoked - but a
            // pending trusted entry must be flushed first (it is complete).
            if let Some(e) = cur.take() {
                entries.push(e);
            }
            cur = None;
            continue;
        }
        let Some(cur) = cur.as_mut() else { continue };
        if let Some(rest) = line.strip_prefix("crate = ") {
            cur.crate_name = strip_quotes(rest);
        } else if let Some(rest) = line.strip_prefix("version = ") {
            cur.version = strip_quotes(rest);
        } else if let Some(rest) = line.strip_prefix("content_hash = ") {
            cur.content_hash = strip_quotes(rest);
        } else if let Some(rest) = line.strip_prefix("audit_report_hash = ") {
            cur.audit_report_hash = strip_quotes(rest);
        } else if let Some(rest) = line.strip_prefix("scope = ") {
            cur.scope = strip_quotes(rest);
        }
    }
    if let Some(e) = cur.take() {
        entries.push(e);
    }
    entries
}

fn strip_quotes(s: &str) -> String {
    let s = s.trim();
    if s.starts_with('"') && s.ends_with('"') && s.len() >= 2 {
        s[1..s.len() - 1].to_string()
    } else {
        s.to_string()
    }
}

/// Parse the `[[revoked]]` advisory entries (the revocation face).
pub fn parse_revoked(src: &str) -> Vec<RevokedEntry> {
    let mut entries = Vec::new();
    let mut cur: Option<RevokedEntry> = None;
    for line in src.lines() {
        let line = line.trim();
        if line.starts_with('#') || line.is_empty() {
            continue;
        }
        if line == "[[revoked]]" {
            if let Some(e) = cur.take() {
                entries.push(e);
            }
            cur = Some(RevokedEntry {
                crate_name: String::new(),
                version: String::new(),
                content_hash: String::new(),
            });
            continue;
        }
        let Some(cur) = cur.as_mut() else { continue };
        if let Some(rest) = line.strip_prefix("crate = ") {
            cur.crate_name = strip_quotes(rest);
        } else if let Some(rest) = line.strip_prefix("version = ") {
            cur.version = strip_quotes(rest);
        } else if let Some(rest) = line.strip_prefix("content_hash = ") {
            cur.content_hash = strip_quotes(rest);
        }
    }
    if let Some(e) = cur.take() {
        entries.push(e);
    }
    entries
}

/// Lookup order (trust.md §1): `LS_TRUSTED_LOCK` env → the source file's
/// directory → the current directory. Returns the resolved lock path.
pub fn resolve_lock_path(src_path: &Path) -> Option<PathBuf> {
    if let Ok(p) = std::env::var("LS_TRUSTED_LOCK") {
        if !p.is_empty() {
            return Some(PathBuf::from(p));
        }
    }
    let dir = src_path.parent()?;
    for d in [dir, Path::new(".")] {
        let cand = d.join("trusted.lock");
        if cand.is_file() {
            return Some(cand);
        }
    }
    None
}

/// Read the lock at the resolved path (content).
pub fn read_lock(src_path: &Path) -> Option<String> {
    resolve_lock_path(src_path).and_then(|p| std::fs::read_to_string(&p).ok())
}

/// Verify one `#[trusted(...)]`-annotated function against the lock.
///
/// Returns `None` when the function is trusted (entry found, hash matches,
/// not revoked); returns an error message otherwise (failure-closed: missing
/// entry, hash mismatch, advisory revocation, missing lock file, malformed
/// hash).  A revoked entry (crate, version, hash) → unsound fails closed.
pub fn verify(
    entries: &[TrustedEntry],
    revoked: &[RevokedEntry],
    crate_name: &str,
    fn_name: &str,
    src: &str,
) -> Option<String> {
    let normalized = src.replace("\r\n", "\n");
    let want = format!("fnv1a64:{:016x}", fnv1a64(normalized.as_bytes()));
    for e in entries {
        let covers = e.scope == "public-api" || e.scope == fn_name;
        if !covers || e.crate_name != crate_name {
            continue;
        }
        if e.content_hash.is_empty() {
            return Some(
                "trusted.lock entry for this function has an empty content_hash (failure-closed)"
                    .to_string(),
            );
        }
        if e.content_hash != want {
            return Some(format!(
                "trusted.lock content_hash mismatch for `{}`: lock says `{}`, the source hashes to `{}` (failure-closed)",
                fn_name, e.content_hash, want
            ));
        }
        // advisory revocation (trust.md §接口): the (crate, version, hash)
        // triple is marked unsound - the Safe closure fails closed.
        for r in revoked {
            if r.crate_name == crate_name
                && r.version == e.version
                && r.content_hash == want
            {
                return Some(format!(
                    "trusted.lock advisory revocation: `{}` (crate `{}` `{}`) is marked unsound (failure-closed)",
                    fn_name, crate_name, e.version
                ));
            }
        }
        return None;
    }
    Some(format!(
        "`{}` is marked `#[trusted(...)]` but trusted.lock has no matching entry (failure-closed)",
        fn_name
    ))
}

/// S1-2 `ls audit` minimal face: verify every entry in the lock against the
/// source (content-hash verification) and report the audit picture:
/// entries checked, mismatches, and the unsafe-area summary count.
pub struct AuditReport {
    pub entries: usize,
    pub mismatches: Vec<String>,
    pub revoked: Vec<String>,
    /// The trust items whose BACKEND evidence is not yet collected
    /// (trust.md 待办: HonorsVolatile / HonorsNounwind).  Reported honestly -
    /// not a failure (the language-side model is verified; the backend
    /// callee/volatile evidence is pending the backend's existence).
    pub honors_pending: Vec<String>,
    pub source: String,
}

pub fn audit(src: &str, lock_src: &str) -> AuditReport {
    let entries = parse_lock(lock_src);
    let revoked = parse_revoked(lock_src);
    let normalized = src.replace("\r\n", "\n");
    let want = format!("fnv1a64:{:016x}", fnv1a64(normalized.as_bytes()));
    let mut mismatches = Vec::new();
    for e in &entries {
        if e.content_hash.is_empty() {
            mismatches.push(format!("{}: empty content_hash", e.crate_name));
        } else if e.content_hash != want {
            mismatches.push(format!(
                "{}: content_hash mismatch (lock `{}`, source `{}`)",
                e.crate_name, e.content_hash, want
            ));
        }
    }
    // advisory revocation: a (crate, version, hash) triple marked unsound
    // (the audit face of the revocation - the closure fails closed).
    let mut revoked_out = Vec::new();
    for r in &revoked {
        if r.content_hash.is_empty() {
            revoked_out.push(format!("{}: revoked entry with an empty hash", r.crate_name));
        } else if r.content_hash == want {
            revoked_out.push(format!(
                "{}: ADVISORY REVOKED (crate {} `{}` is unsound)",
                r.crate_name, r.crate_name, r.version
            ));
        }
    }
    // The Honors trust items: their backend evidence is pending (trust.md
    // 待办).  Reported honestly - not a failure: the language-side models
    // are verified; the backend callee/volatile evidence awaits the backend.
    let honors_pending: Vec<String> = vec![
        "HonorsNounwind (UB-15): callee audit evidence pending - every reachable\n     extern \"C\" callee ret/abort-only (trust.md §3)".to_string(),
        "HonorsVolatile (UB-11): backend volatile-order evidence pending -\n     keep accesses / drop non-volatile / swap non-all-volatile pairs (trust.md §2)".to_string(),
    ];
    AuditReport {
        entries: entries.len(),
        mismatches,
        revoked: revoked_out,
        honors_pending,
        source: want,
    }
}

/// Unused today (kept for the CLI's path plumbing).
#[allow(dead_code)]
pub fn lock_path_default() -> PathBuf {
    PathBuf::from("trusted.lock")
}

/// S3-5 (11 plan): the link-level Safe closure verdict of one function
/// (trust.md §接口: Safe(P) ⇔ P 无 unsafe/rawptr/Ffi/Asm ∧ ∀q ∈ Reach(P):
/// Safe(q) ∨ Trusted(q)).  `Trusted` = `#[trusted(...)]`-annotated (lock
/// validation rides the S1-2 audit face); `Safe` = no unsafe block and no
/// Ffi/Asm effect in the body; `Unsafe` = the surface the closure must
/// justify.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ClosureVerdict {
    Trusted,
    Safe,
    Unsafe,
}

/// Does the function body contain an `unsafe` block (transitively)?
pub fn body_has_unsafe(block: &frontend::Block) -> bool {
    for stmt in &block.stmts {
        match stmt {
            // the unsafe block itself is the surface (its body is already
            // inside the contract's jurisdiction).
            frontend::Stmt::Unsafe { .. } => return true,
            frontend::Stmt::BlockStmt(b, _) => {
                if body_has_unsafe(b) {
                    return true;
                }
            }
            frontend::Stmt::Region { body, .. } => {
                if body_has_unsafe(body) {
                    return true;
                }
            }
            frontend::Stmt::ExprStmt(e, _, _) => {
                if expr_has_unsafe(e) {
                    return true;
                }
            }
            _ => {}
        }
    }
    if let Some(tail) = &block.tail {
        if expr_has_unsafe(tail) {
            return true;
        }
    }
    false
}

fn expr_has_unsafe(expr: &frontend::Expr) -> bool {
    use frontend::Expr::*;
    match expr {
        If { then_blk, else_blk, .. } => {
            body_has_unsafe(then_blk)
                || else_blk.as_ref().is_some_and(|eb| body_has_unsafe(eb))
        }
        While { body, .. } => body_has_unsafe(body),
        For { body, .. } => body_has_unsafe(body),
        Loop { body, .. } => body_has_unsafe(body),
        Borrow { body, .. } => body_has_unsafe(body),
        Recover(body, _) => body_has_unsafe(body),
        _ => false,
    }
}

/// Does the function declare a `Ffi` or `Asm` effect (the boundary effects)?
pub fn fn_has_boundary_effects(fdef: &frontend::FnDef) -> bool {
    fdef.effects.iter().any(|e| e == "Ffi" || e == "Asm")
}

/// The link-level Safe closure: from the `#[trusted]`-annotated roots, the
/// transitive callee closure (BFS over `Call` callees resolved in the fn
/// table), each with its verdict.  Functions outside the closure are not
/// reported (the closure is the audit face).
pub fn safe_closure(fprog: &frontend::Program) -> Vec<(String, ClosureVerdict)> {
    use frontend::{Expr, Item};
    let mut table: Vec<(&str, &frontend::FnDef)> = Vec::new();
    for item in &fprog.items {
        if let Item::Fn(f) = item {
            table.push((&f.name, f));
        }
    }
    let is_trusted = |f: &frontend::FnDef| {
        f.attrs.iter().any(|a| a.name == "trusted")
    };
    let mut out: Vec<(String, ClosureVerdict)> = Vec::new();
    let mut seen: Vec<String> = Vec::new();
    let mut queue: Vec<String> = Vec::new();
    for (_, f) in &table {
        if is_trusted(f) {
            queue.push(f.name.clone());
        }
    }
    while let Some(name) = queue.pop() {
        if seen.contains(&name) {
            continue;
        }
        seen.push(name.clone());
        let Some(f) = table.iter().find(|(n, _)| n == &name).map(|(_, f)| *f) else { continue };
        let verdict = if is_trusted(f) {
            ClosureVerdict::Trusted
        } else if body_has_unsafe(&f.body) || fn_has_boundary_effects(f) {
            ClosureVerdict::Unsafe
        } else {
            ClosureVerdict::Safe
        };
        out.push((name.clone(), verdict));
        // enqueue the callees
        walk_block_callees(&f.body, &table, &mut queue);
    }
    out
}

fn walk_block_callees(
    block: &frontend::Block,
    table: &[(&str, &frontend::FnDef)],
    queue: &mut Vec<String>,
) {
    use frontend::Expr;
    for stmt in &block.stmts {
        match stmt {
            frontend::Stmt::ExprStmt(e, _, _) => collect_callees(e, table, queue),
            frontend::Stmt::Let { init, .. } => {
                if let Some(e) = init {
                    collect_callees(e, table, queue);
                }
            }
            frontend::Stmt::BlockStmt(b, _) => walk_block_callees(b, table, queue),
            frontend::Stmt::Region { body, .. } => walk_block_callees(body, table, queue),
            _ => {}
        }
    }
    if let Some(tail) = &block.tail {
        collect_callees(tail, table, queue);
    }
}

fn collect_callees(expr: &frontend::Expr, table: &[(&str, &frontend::FnDef)], queue: &mut Vec<String>) {
    use frontend::Expr;
    match expr {
        Expr::Call { callee, .. } => {
            if let Some(name) = callee_name_of(callee) {
                if table.iter().any(|(n, _)| n == &name) {
                    queue.push(name);
                }
            }
        }
        Expr::Binary { left, right, .. } => {
            collect_callees(left, table, queue);
            collect_callees(right, table, queue);
        }
        Expr::Field(base, _, _) => collect_callees(base, table, queue),
        Expr::Index(base, idx, _) => {
            collect_callees(base, table, queue);
            collect_callees(idx, table, queue);
        }
        Expr::Unary { value, .. } => collect_callees(value, table, queue),
        Expr::Tuple(elems, _) => {
            for e in elems {
                collect_callees(e, table, queue);
            }
        }
        Expr::Array(elems, _) => {
            for e in elems {
                collect_callees(e, table, queue);
            }
        }
        Expr::Cast(inner, _, _) => collect_callees(inner, table, queue),
        Expr::Assign { place, value, .. } => {
            collect_callees(place, table, queue);
            collect_callees(value, table, queue);
        }
        Expr::If { then_blk, else_blk, .. } => {
            walk_block_callees(then_blk, table, queue);
            if let Some(eb) = else_blk {
                walk_block_callees(eb, table, queue);
            }
        }
        Expr::While { body, .. } => walk_block_callees(body, table, queue),
        Expr::For { body, .. } => walk_block_callees(body, table, queue),
        Expr::Loop { body, .. } => walk_block_callees(body, table, queue),
        Expr::Borrow { body, .. } => walk_block_callees(body, table, queue),
        Expr::Match { arms, .. } => {
            for arm in arms {
                match &arm.body {
                    frontend::MatchArmBody::Block(b) => walk_block_callees(b, table, queue),
                    frontend::MatchArmBody::Expr(e) => collect_callees(e, table, queue),
                }
            }
        }
        _ => {}
    }
}

fn callee_name_of(expr: &frontend::Expr) -> Option<String> {
    match expr {
        frontend::Expr::Var(path) => path.last().cloned(),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn audit_honors_pending() {
        // The Honors trust items report their backend evidence as pending
        // (honest - not a failure: the language-side models are verified).
        let lock = "[[trusted]]\ncrate = \"main\"\nversion = \"0.1.0\"\ncontent_hash = \"\"\n";
        let report = super::audit("fn main() {}\n", lock);
        assert_eq!(report.honors_pending.len(), 2);
        assert!(report.honors_pending[0].contains("HonorsNounwind"));
        assert!(report.honors_pending[1].contains("HonorsVolatile"));
    }

    #[test]
    fn audit_hash_mismatch() {
        let lock = "[[trusted]]\ncrate = \"main\"\nversion = \"0.1.0\"\ncontent_hash = \"fnv1a64:ffffffffffffffff\"\n";
        let report = super::audit("fn main() {}\n", lock);
        assert_eq!(report.mismatches.len(), 1);
        assert!(report.honors_pending.len() == 2);
    }
}
