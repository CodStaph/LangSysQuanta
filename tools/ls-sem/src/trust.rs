//! S1-2 (09 plan): trusted.lock failure-closed trust face (spec/trust.md §1).
//!
//! Minimal v0 schema (the spike format, frozen by trust.md): one `[[trusted]]`
//! table per entry with crate / version / content_hash / audit_report_hash /
//! scope / assumptions / auditor / date. Lookup order: `LS_TRUSTED_LOCK` env
//! → the source file's directory → the current directory. Failure-closed:
//! a `#[trusted(...)]`-annotated function with no matching entry, or a
//! content-hash mismatch, is `E-LS-TRUST` (the Safe closure does not hold).

use std::path::{Path, PathBuf};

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

/// Parse the spike TOML subset (zero-dependency: line-based `key = "value"`
/// pairs grouped by `[[trusted]]` headers; comments and blank lines skipped).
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
/// Returns `None` when the function is trusted (entry found, hash matches);
/// returns an error message otherwise (failure-closed: missing entry,
/// hash mismatch, missing lock file, malformed hash).
pub fn verify(
    entries: &[TrustedEntry],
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
    pub source: String,
}

pub fn audit(src: &str, lock_src: &str) -> AuditReport {
    let entries = parse_lock(lock_src);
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
    AuditReport {
        entries: entries.len(),
        mismatches,
        source: want,
    }
}

/// Unused today (kept for the CLI's path plumbing).
#[allow(dead_code)]
pub fn lock_path_default() -> PathBuf {
    PathBuf::from("trusted.lock")
}
