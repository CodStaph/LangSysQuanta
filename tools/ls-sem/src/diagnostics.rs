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
    /// Suggest correcting a name (field / type / function): machine-applicable
    /// when the misspelling itself is the defect (fix the name `haed` …).
    /// Added 2026-12-06 for the DoD4 fix-it coverage round.
    FixName { old: String, span: Span },
    /// Suggest declaring an unbound name before use.
    AddDecl { name: String, span: Span },
    /// Suggest removing an operator / a declaration (e.g. a stray `?`).
    RemoveOp { what: String, span: Span },
    /// S4-18: the kernel-profile implicit drop's structured fix - insert
    /// `drop <name>;` before the end of the function (the fix-it text is
    /// "add `drop <name>;` before the end of the function").
    AddDrop { name: String, span: Span },
    /// SD2 (REQ-020): suggest adding the missing match arm(s).
    AddMatchArm { names: String, span: Span },
    /// SD2 (REQ-039): the structured form of an unsafe-wrapping fix (the
    /// natural fix for a rawptr deref outside `unsafe`). NEVER
    /// machine-applicable: validate() rejects it, and that refusal is
    /// the event the checker surfaces as W-LS-FIXIT-UNSAFE.
    WrapUnsafe { span: Span },
}

impl FixIt {
    /// S4-6: the patch's span (the repair pipeline's edit location).
    pub fn span(&self) -> Span {
        match self {
            FixIt::AddAnnotation { span, .. } => *span,
            FixIt::AddMut { span, .. } => *span,
            FixIt::CopyValue { span, .. } => *span,
            FixIt::PromoteToHeap { span, .. } => *span,
            FixIt::NarrowRegion { span, .. } => *span,
            FixIt::AddRequires { span, .. } => *span,
            FixIt::AddDefer { span, .. } => *span,
            FixIt::UseRecover { span, .. } => *span,
            FixIt::FixName { span, .. } => *span,
            FixIt::AddDecl { span, .. } => *span,
            FixIt::RemoveOp { span, .. } => *span,
            FixIt::AddDrop { span, .. } => *span,
            FixIt::AddMatchArm { span, .. } => *span,
            FixIt::WrapUnsafe { span, .. } => *span,
        }
    }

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
            FixIt::FixName { .. } => Ok(()),
            FixIt::AddDecl { .. } => Ok(()),
            FixIt::RemoveOp { .. } => Ok(()),
            FixIt::AddDrop { .. } => Ok(()),
            FixIt::AddMatchArm { .. } => Ok(()),
            // LS-P17: a machine-applied fix must never introduce `unsafe`.
            // First variant whose validate() REJECTS — the refusal is
            // reportable (W-LS-FIXIT-UNSAFE), not silent.
            FixIt::WrapUnsafe { .. } => Err(
                "fix-it would introduce `unsafe` (LS-P17: machine-applied fixes never add unsafe)"
                    .to_string(),
            ),
        }
    }

    /// Render as human-readable text.
    pub fn to_text(&self) -> String {
        match self {
            FixIt::AddAnnotation { ty, .. } => format!("add type annotation `{}`", ty),
            FixIt::AddMut { .. } => "add `mut` to allow reassignment".to_string(),
            FixIt::CopyValue { .. } => "copy the value instead of moving".to_string(),
            FixIt::PromoteToHeap { .. } => {
                "allocate in `heap` instead of the local region".to_string()
            }
            FixIt::NarrowRegion { .. } => "narrow the region scope or copy the value".to_string(),
            FixIt::AddRequires { clause, .. } => format!("add `requires {}`", clause),
            FixIt::AddDefer { .. } => "add `defer` for cleanup".to_string(),
            FixIt::UseRecover { .. } => "use `recover` to restore ownership".to_string(),
            FixIt::FixName { old, .. } => format!("fix the name `{}`", old),
            FixIt::AddDecl { name, .. } => format!("declare `{}` before use", name),
            FixIt::RemoveOp { what, .. } => format!("remove {}", what),
            FixIt::AddDrop { name, .. } => {
                format!("add `drop {};` before the end of the function", name)
            }
            FixIt::AddMatchArm { names, .. } => format!("add a match arm for: {}", names),
            FixIt::WrapUnsafe { .. } => "wrap the site in `unsafe { … }`".to_string(),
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
        let fixit = d
            .fixit
            .as_deref()
            .and_then(|text| parse_fixit_text(text, d.span));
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
        Some(FixIt::AddRequires {
            clause: text.to_string(),
            span,
        })
    } else if t.contains("defer") {
        Some(FixIt::AddDefer { span })
    } else if t.contains("recover") {
        Some(FixIt::UseRecover { span })
    } else if t.contains("declare `") {
        // "declare `p` before use" (an unbound name whose fix is the
        // declaration itself); checked before FixName so a combined
        // "declare `p` … or fix the name" maps to the primary action.
        let name = text.split('`').nth(1).unwrap_or("").to_string();
        if name.is_empty() {
            None
        } else {
            Some(FixIt::AddDecl { name, span })
        }
    } else if t.contains("fix the type name")
        || t.contains("fix the field name")
        || t.contains("fix the name")
    {
        let old = text.split('`').nth(1).unwrap_or("").to_string();
        if old.is_empty() {
            None
        } else {
            Some(FixIt::FixName { old, span })
        }
    } else if t.contains("add `drop ") {
        // S4-18: the kernel-profile implicit drop fix - "add `drop <name>;`
        // before the end of the function". Extract the name between the
        // backticks (the original text - preserve case).
        let name = text
            .split("`drop ")
            .nth(1)
            .and_then(|rest| rest.split(';').next())
            .unwrap_or("")
            .trim()
            .to_string();
        if name.is_empty() {
            None
        } else {
            Some(FixIt::AddDrop { name, span })
        }
    } else if t.contains("remove") {
        Some(FixIt::RemoveOp {
            what: text.to_string(),
            span,
        })
    } else if t.contains("add a match arm") {
        let names = text
            .split(|c| c == ':')
            .nth(1)
            .unwrap_or("")
            .trim()
            .to_string();
        Some(FixIt::AddMatchArm { names, span })
    } else if t.contains("wrap") && t.contains("unsafe") {
        // SD2 (REQ-039): the natural fix for a rawptr deref outside an
        // `unsafe` block parses into WrapUnsafe — the one structured fix
        // validate() rejects (LS-P17). Refusal surfacing = W-LS-FIXIT-UNSAFE.
        Some(FixIt::WrapUnsafe { span })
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
pub fn render_sarif(diagnostics: &[Diagnostic], src: &str, file_path: &str) -> String {
    render_sarif_with_warnings(diagnostics, &[], src, file_path)
}

/// SD2: warnings ride along at level "warning" (W-LS-* never flip rc).
pub fn render_sarif_with_warnings(
    diagnostics: &[Diagnostic],
    warnings: &[Diagnostic],
    src: &str,
    file_path: &str,
) -> String {
    let mut results = Vec::new();
    let mut push = |d: &Diagnostic, level: &str| {
        let (line, col) = crate::surface::line_col(src, d.span.start);
        let fixit_text = d
            .fixit
            .as_deref()
            .map(|f| format!(" [fix-it: {}]", f))
            .unwrap_or_default();
        results.push(format!(
            r#"{{"ruleId":"{}","level":"{}","message":{{"text":"{}"}},"locations":[{{"physicalLocation":{{"artifactLocation":{{"uri":"{}"}},"region":{{"startLine":{},"startColumn":{}}}}}}}]}}"#,
            escape_json(d.code),
            level,
            escape_json(&format!("{}: {}{}", d.code, d.message, fixit_text)),
            escape_json(file_path),
            line,
            col,
        ));
    };
    for d in diagnostics {
        push(d, "error");
    }
    for w in warnings {
        push(w, "warning");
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
        FixIt::AddAnnotation {
            ty: "Int".to_string(),
            span: Span::new(0, 0),
        },
        FixIt::AddMut {
            span: Span::new(0, 0),
        },
        FixIt::CopyValue {
            span: Span::new(0, 0),
        },
        FixIt::PromoteToHeap {
            span: Span::new(0, 0),
        },
        FixIt::NarrowRegion {
            span: Span::new(0, 0),
        },
        FixIt::AddRequires {
            clause: "x > 0".to_string(),
            span: Span::new(0, 0),
        },
        FixIt::AddDefer {
            span: Span::new(0, 0),
        },
        FixIt::UseRecover {
            span: Span::new(0, 0),
        },
        FixIt::FixName {
            old: "haed".to_string(),
            span: Span::new(0, 0),
        },
        FixIt::AddDecl {
            name: "p".to_string(),
            span: Span::new(0, 0),
        },
        FixIt::RemoveOp {
            what: "`?`".to_string(),
            span: Span::new(0, 0),
        },
    ];
    for f in &fixes {
        f.validate()
            .map_err(|e| format!("fix-it {} should be valid: {}", f, e))?;
    }

    // DoD4 round: the new patterns must parse into structured patches
    let probe = |text: &str| {
        let d = Diagnostic {
            code: "E-LS-INIT",
            span: Span::new(0, 0),
            message: String::new(),
            fixit: Some(text.to_string()),
        };
        StructuredDiagnostic::from_diagnostic(&d).fixit.is_some()
    };
    // SD2 (REQ-020): the missing-arm fix parses into AddMatchArm.
    if !probe("add a match arm for: `Irq.Uart`") {
        return Err("AddMatchArm pattern not parsed".into());
    }
    // SD2 (REQ-039): WrapUnsafe is the LS-P17 refusal face — validate()
    // MUST reject it, and that refusal is what the checker reports as
    // W-LS-FIXIT-UNSAFE (never machine-applicable). It must still parse
    // into a structured FixIt so the refusal is observable.
    let refused = FixIt::WrapUnsafe {
        span: Span::new(0, 0),
    };
    if refused.validate().is_ok() {
        return Err("WrapUnsafe must be rejected by validate() (LS-P17)".into());
    }
    if !probe("wrap the dereference in `unsafe { ... }`") {
        return Err("WrapUnsafe pattern not parsed".into());
    }
    if !probe("declare `p` before use, or fix the name") {
        return Err("AddDecl pattern not parsed".into());
    }
    if !probe("fix the field name `haed` or add the field") {
        return Err("FixName pattern not parsed".into());
    }
    if !probe("remove the `?` or wrap the value") {
        return Err("RemoveOp pattern not parsed".into());
    }
    if !probe("add type annotation `Int` or fix the initializer") {
        return Err("AddAnnotation pattern not parsed".into());
    }
    // S4-18: the kernel-profile implicit drop fix parses into AddDrop.
    if !probe("add `drop r;` before the end of the function") {
        return Err("AddDrop pattern not parsed".into());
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
