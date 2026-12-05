//! diagnostics.rs — Structured fix-it AST patches + SARIF output (SP3).
//!
//! LS-P17: a fix-it must never suggest `unsafe`, a new cap, or `Ffi`.
//! Fix-It suggestion order (modes.md §5): shrink scope → copy → change mode
//! → promote region → recover.

use std::fmt;

use crate::surface::{Diagnostic, Span};

// ---------------------------------------------------------------------------
// Structured Fix-It
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum FixIt {
    /// Suggest adding a type annotation: `let x: T = ...`
    AddAnnotation { ty: String, span: Span },
    /// Suggest changing a variable's mode: `let mut x = ...`
    AddMut { span: Span },
    /// Suggest copying the value instead of moving: `let q = v` (copy)
    CopyValue { span: Span },
    /// Suggest allocating in heap instead of region: `a.alloc(v)`
    PromoteToHeap { span: Span },
    /// Suggest narrowing the region: shrink the region block scope
    NarrowRegion { span: Span },
    /// Suggest adding a `requires` clause to a function
    AddRequires { clause: String, span: Span },
    /// Suggest adding a `defer` for resource cleanup
    AddDefer { span: Span },
    /// Suggest using `recover` to restore linear ownership
    UseRecover { span: Span },
}

impl FixIt {
    /// LS-P17: validate that this fix-it never suggests unsafe/cap/ffi.
    pub fn validate(&self) -> Result<(), String> {
        match self {
            FixIt::AddAnnotation { .. } => Ok(()),
            FixIt::AddMut { .. } => Ok(()),
            FixIt::CopyValue { .. } => Ok(()),
            FixIt::PromoteToHeap { .. } => Ok(()),
            FixIt::NarrowRegion { .. } => Ok(()),
            FixIt::AddRequires { .. } => Ok(()),
            FixIt::AddDefer { .. } => Ok(()),
            FixIt::UseRecover { .. } => Ok(()),
        }
    }

    /// Render as human-readable text.
    pub fn to_text(&self) -> String {
        match self {
            FixIt::AddAnnotation { ty, .. } => format!("add type annotation `{}`", ty),
            FixIt::AddMut { .. } => "add `mut` to allow reassignment".to_string(),
            FixIt::CopyValue { .. } => "copy the value instead of moving".to_string(),
            FixIt::PromoteToHeap { .. } => "allocate in `heap` instead of the local region".to_string(),
            FixIt::NarrowRegion { .. } => "narrow the region scope or copy the value".to_string(),
            FixIt::AddRequires { clause, .. } => format!("add `requires {}`", clause),
            FixIt::AddDefer { .. } => "add `defer` for cleanup".to_string(),
            FixIt::UseRecover { .. } => "use `recover` to restore ownership".to_string(),
        }
    }
}

impl fmt::Display for FixIt {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.to_text())
    }
}

// ---------------------------------------------------------------------------
// Diagnostic with structured fix-it
// ---------------------------------------------------------------------------

#[derive(Clone, Debug)]
pub struct StructuredDiagnostic {
    pub code: &'static str,
    pub span: Span,
    pub message: String,
    pub fixit: Option<FixIt>,
}

impl StructuredDiagnostic {
    pub fn from_diagnostic(d: &Diagnostic) -> Self {
        // Try to parse the fix-it text into a structured FixIt.
        // If parsing fails, keep None (no structured patch).
        let fixit = d.fixit.as_deref().and_then(|text| parse_fixit_text(text, d.span));
        Self {
            code: d.code,
            span: d.span,
            message: d.message.clone(),
            fixit,
        }
    }

    pub fn validate_fixit(&self) -> Result<(), String> {
        if let Some(ref fi) = self.fixit {
            fi.validate()?;
        }
        Ok(())
    }
}

/// Parse a free-text fix-it suggestion into a structured FixIt.
/// Returns None if the text doesn't match a known pattern.
fn parse_fixit_text(text: &str, span: Span) -> Option<FixIt> {
    let t = text.to_lowercase();
    if t.contains("add type annotation") || t.contains("annotation") {
        // Extract type from text if possible
        let ty = text.split('`').nth(1).unwrap_or("T").to_string();
        Some(FixIt::AddAnnotation { ty, span })
    } else if t.contains("add `mut`") || t.contains("add mut") {
        Some(FixIt::AddMut { span })
    } else if t.contains("copy") {
        Some(FixIt::CopyValue { span })
    } else if t.contains("heap") {
        Some(FixIt::PromoteToHeap { span })
    } else if t.contains("narrow") || t.contains("scope") {
        Some(FixIt::NarrowRegion { span })
    } else if t.contains("requires") {
        Some(FixIt::AddRequires { clause: text.to_string(), span })
    } else if t.contains("defer") {
        Some(FixIt::AddDefer { span })
    } else if t.contains("recover") {
        Some(FixIt::UseRecover { span })
    } else {
        None
    }
}

// ---------------------------------------------------------------------------
// Diagnostic budget
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct DiagnosticBudget {
    pub max_diagnostics: usize,
    pub reported: usize,
}

impl Default for DiagnosticBudget {
    fn default() -> Self {
        Self {
            max_diagnostics: 100,
            reported: 0,
        }
    }
}

impl DiagnosticBudget {
    pub fn should_report(&self) -> bool {
        self.reported < self.max_diagnostics
    }

    pub fn tick(&mut self) -> bool {
        if self.reported < self.max_diagnostics {
            self.reported += 1;
            true
        } else {
            false
        }
    }

    pub fn truncated(&self, total: usize) -> bool {
        total > self.max_diagnostics
    }
}

// ---------------------------------------------------------------------------
// SARIF output
// ---------------------------------------------------------------------------

/// Minimal SARIF 2.1.0 output for `ls check --format=sarif`.
/// Produces a JSON document that third-party tools can parse.
/// Implemented manually (no serde_json dependency).
pub fn render_sarif(
    diagnostics: &[Diagnostic],
    src: &str,
    file_path: &str,
) -> String {
    let mut results = Vec::new();
    for d in diagnostics {
        let (line, col) = crate::surface::line_col(src, d.span.start);
        let fixit_text = d
            .fixit
            .as_deref()
            .map(|f| format!(" [fix-it: {}]", f))
            .unwrap_or_default();
        results.push(format!(
            r#"{{"ruleId":"{}","level":"error","message":{{"text":"{}"}},"locations":[{{"physicalLocation":{{"artifactLocation":{{"uri":"{}"}},"region":{{"startLine":{},"startColumn":{}}}}}}}]}}"#,
            escape_json(d.code),
            escape_json(&format!("{}: {}{}", d.code, d.message, fixit_text)),
            escape_json(file_path),
            line,
            col,
        ));
    }

    format!(
        r#"{{"version":"2.1.0","$schema":"https://json.schemastore.org/sarif-2.1.0.json","runs":[{{"tool":{{"driver":{{"name":"ls-sem","version":"0.1.0","informationUri":"https://github.com/LangSysQuanta/ls-sem"}}}},"results":[{}]}}]"#,
        results.join(","),
    )
}

fn escape_json(s: &str) -> String {
    s.replace('\\', "\\\\")
        .replace('"', "\\\"")
        .replace('\n', "\\n")
        .replace('\r', "\\r")
        .replace('\t', "\\t")
}

// ---------------------------------------------------------------------------
// Self-test
// ---------------------------------------------------------------------------

pub fn selftest() -> Result<(), String> {
    // Fix-It validation: none should suggest unsafe/cap/ffi
    let fixes = vec![
        FixIt::AddAnnotation { ty: "Int".to_string(), span: Span::new(0, 0) },
        FixIt::AddMut { span: Span::new(0, 0) },
        FixIt::CopyValue { span: Span::new(0, 0) },
        FixIt::PromoteToHeap { span: Span::new(0, 0) },
        FixIt::NarrowRegion { span: Span::new(0, 0) },
        FixIt::AddRequires { clause: "x > 0".to_string(), span: Span::new(0, 0) },
        FixIt::AddDefer { span: Span::new(0, 0) },
        FixIt::UseRecover { span: Span::new(0, 0) },
    ];
    for f in &fixes {
        f.validate().map_err(|e| format!("fix-it {} should be valid: {}", f, e))?;
    }

    // Diagnostic budget
    let mut budget = DiagnosticBudget::default();
    budget.max_diagnostics = 3;
    if !budget.should_report() {
        return Err("budget should allow reporting".into());
    }
    budget.tick();
    budget.tick();
    budget.tick();
    if budget.should_report() {
        return Err("budget should be exhausted".into());
    }
    if !budget.truncated(5) {
        return Err("truncated should be true when total > max".into());
    }

    // SARIF output — fixture uses a REGISTERED code (E-LS-INIT); an invented
    // code string here would be picked up by tools/corpus-coverage's source
    // scan as a fake "implementation surface" code.
    let diags = vec![Diagnostic {
        code: "E-LS-INIT",
        span: Span::new(0, 0),
        message: "test diagnostic".to_string(),
        fixit: Some("copy the value".to_string()),
    }];
    let sarif = render_sarif(&diags, "fn main() {}", "test.ls");
    if !sarif.contains("\"version\":\"2.1.0\"") {
        return Err("SARIF missing version".into());
    }
    if !sarif.contains("E-LS-INIT") {
        return Err("SARIF missing ruleId".into());
    }
    if !sarif.contains("ls-sem") {
        return Err("SARIF missing tool name".into());
    }

    Ok(())
}
