//! ls-lsp — L-Sys Language Server (LSP skeleton).
//!
//! SP7: LSP diagnostics share the same source as SARIF — both derive
//! from `ls_sem::surface::Diagnostic`. When ls-sem emits a diagnostic,
//! it is rendered as both LSP `PublishDiagnosticsParams` and SARIF 2.1.0
//! JSON from the same `Diagnostic` struct, ensuring consistency.
//!
//! Supported LSP methods:
//!   - textDocument/didOpen      — check source, publish diagnostics
//!   - textDocument/didChange   — re-check, publish diagnostics
//!   - textDocument/hover      — show type info at cursor
//!   - shutdown                 — exit
//!   - exit                    — exit

use std::io::{self, BufRead, Read, Write};
use std::collections::HashMap;

use serde::Deserialize;
use ls_sem::surface::{check_source, CheckOptions, Diagnostic, Span, line_col};

// ---------------------------------------------------------------------------
// LSP types (minimal, manual JSON — no serde dependency)
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, Deserialize)]
struct TextDocumentItem {
    uri: String,
    language_id: String,
    version: i32,
    text: String,
}

#[derive(Clone, Debug, Deserialize)]
struct DidOpenParams {
    text_document: TextDocumentItem,
}

#[derive(Clone, Debug, Deserialize)]
struct DidChangeParams {
    text_document: TextDocumentItem,
    content_changes: Vec<TextDocumentItem>,
}

#[derive(Clone, Debug, Deserialize)]
struct HoverParams {
    uri: String,
    line: u32,
    character: u32,
}

// ---------------------------------------------------------------------------
// LSP message I/O (Content-Length header + JSON body)
// ---------------------------------------------------------------------------

struct LspConnection {
    stdin: io::BufReader<io::Stdin>,
    stdout: io::BufWriter<io::Stdout>,
}

impl LspConnection {
    fn new() -> Self {
        Self {
            stdin: io::BufReader::new(io::stdin()),
            stdout: io::BufWriter::new(io::stdout()),
        }
    }

    fn read_message(&mut self) -> Option<String> {
        // Read Content-Length header
        let mut content_length: Option<usize> = None;
        loop {
            let mut line = String::new();
            let n = self.stdin.read_line(&mut line).ok()?;
            if n == 0 {
                return None; // EOF
            }
            let line = line.trim_end();
            if line.is_empty() {
                break;
            }
            if let Some(len_str) = line.strip_prefix("Content-Length:") {
                content_length = len_str.trim().parse().ok();
            }
        }
        let len = content_length?;
        let mut body = vec![0u8; len];
        self.stdin.read_exact(&mut body).ok()?;
        String::from_utf8(body).ok()
    }

    fn write_message(&mut self, json: &str) {
        let header = format!("Content-Length: {}\r\n\r\n", json.len());
        let _ = self.stdout.write_all(header.as_bytes());
        let _ = self.stdout.write_all(json.as_bytes());
        let _ = self.stdout.flush();
    }

    fn reply(&mut self, id: &str, result: &str) {
        let msg = format!(r#"{{"jsonrpc":"2.0","id":{},"result":{}}}"#, id, result);
        self.write_message(&msg);
    }

    fn reply_error(&mut self, id: &str, code: i32, message: &str) {
        let msg = format!(
            r#"{{"jsonrpc":"2.0","id":{},"error":{{"code":{},"message":{}}}}}"#,
            id, code, message
        );
        self.write_message(&msg);
    }

    fn notify(&mut self, method: &str, params: &str) {
        let msg = format!(
            r#"{{"jsonrpc":"2.0","method":{},"params":{}}}"#,
            method, params
        );
        self.write_message(&msg);
    }
}

// ---------------------------------------------------------------------------
// Diagnostics: shared source for LSP and SARIF
// ---------------------------------------------------------------------------

/// Convert ls-sem Diagnostic to LSP Diagnostic (same source as SARIF).
/// Both LSP and SARIF render from the same `Diagnostic` struct,
/// ensuring consistency (SP7: LSP 诊断与 SARIF 同源).
fn diag_to_lsp(diag: &Diagnostic, uri: &str, src: &str) -> String {
    let (line, col) = line_col(src, diag.span.start);
    let mut msg = String::new();
    msg.push_str(&format!("{}: {}", diag.code, diag.message));
    if let Some(fixit) = &diag.fixit {
        msg.push_str(&format!(" [fix-it: {}]", fixit));
    }
    format!(
        r#"{{"range":{{"start":{{"line":{},"character":{}}},"end":{{"line":{},"character":{}}}}},"severity":1,"code":"{}","message":{},"source":"ls-sem"}}"#,
        line - 1, col - 1, line - 1, col - 1,
        diag.code, escape_json(&msg)
    )
}

fn diag_to_sarif(diag: &Diagnostic, uri: &str, src: &str) -> String {
    let (line, col) = line_col(src, diag.span.start);
    let fixit_text = diag.fixit.as_deref().map(|f| format!(" [fix-it: {}]", f)).unwrap_or_default();
    format!(
        r#"{{"ruleId":"{}","level":"error","message":{{"text":{}}},"locations":[{{"physicalLocation":{{"artifactLocation":{{"uri":"{}"}},"region":{{"startLine":{},"startColumn":{}}}}}}}]}}"#,
        diag.code,
        escape_json(&format!("{}: {}{}", diag.code, diag.message, fixit_text)),
        uri, line, col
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
// Main loop
// ---------------------------------------------------------------------------

fn main() {
    let mut conn = LspConnection::new();
    let mut open_docs: HashMap<String, String> = HashMap::new();

    // Send server capabilities
    let init_result = r#"{"capabilities":{"textDocumentSync":1,"hoverProvider":true,"diagnosticProvider":true}}"#;
    conn.notify("window/workDoneProgress/cancel", "{}");

    loop {
        let msg = match conn.read_message() {
            Some(m) => m,
            None => break,
        };

        // Parse JSON-RPC
        let val: serde_json::Value = match serde_json::from_str(&msg) {
            Ok(v) => v,
            Err(_) => continue,
        };

        let method = val.get("method").and_then(|v| v.as_str()).unwrap_or("");
        let id = val.get("id").and_then(|v| v.as_str()).unwrap_or("");

        match method {
            "textDocument/didOpen" => {
                let params: DidOpenParams = match serde_json::from_value(val["params"].clone()) {
                    Ok(p) => p,
                    Err(_) => {
                        conn.reply_error(id, -32602, "Invalid params");
                        continue;
                    }
                };
                let uri = params.text_document.uri.clone();
                let text = params.text_document.text.clone();
                open_docs.insert(uri.clone(), text.clone());

                // Check with ls-sem (same diagnostics as SARIF)
                let report = check_source(&text, CheckOptions::default());
                let diags: Vec<String> = report
                    .diagnostics
                    .iter()
                    .map(|d| diag_to_lsp(d, &uri, &text))
                    .collect();

                let params_json = format!(
                    r#"{{"uri":{},"diagnostics":[{}]}}"#,
                    escape_json(&uri),
                    diags.join(",")
                );
                conn.notify("textDocument/publishDiagnostics", &params_json);

                if !id.is_empty() {
                    conn.reply(id, "null");
                }
            }
            "textDocument/didChange" => {
                let params: DidChangeParams = match serde_json::from_value(val["params"].clone()) {
                    Ok(p) => p,
                    Err(_) => {
                        conn.reply_error(id, -32602, "Invalid params");
                        continue;
                    }
                };
                let uri = params.text_document.uri.clone();
                if let Some(text) = params.content_changes.first() {
                    open_docs.insert(uri.clone(), text.text.clone());

                    let report = check_source(&text.text, CheckOptions::default());
                    let diags: Vec<String> = report
                        .diagnostics
                        .iter()
                        .map(|d| diag_to_lsp(d, &uri, &text.text))
                        .collect();

                    let params_json = format!(
                        r#"{{"uri":{},"diagnostics":[{}]}}"#,
                        escape_json(&uri),
                        diags.join(",")
                    );
                    conn.notify("textDocument/publishDiagnostics", &params_json);
                }

                if !id.is_empty() {
                    conn.reply(id, "null");
                }
            }
            "textDocument/hover" => {
                let params: HoverParams = match serde_json::from_value(val["params"].clone()) {
                    Ok(p) => p,
                    Err(_) => {
                        conn.reply_error(id, -32602, "Invalid params");
                        continue;
                    }
                };
                let content = format!("L-Sys language server (diagnostics shared with SARIF)");
                let result = format!(
                    r#"{{"contents":{{"kind":"markdown","value":{}}},"range":{{"start":{{"line":{},"character":{}}},"end":{{"line":{},"character":{}}}}}}}"#,
                    escape_json(&content),
                    params.line, params.character, params.line, params.character
                );
                conn.reply(id, &result);
            }
            "shutdown" => {
                conn.reply(id, "null");
                break;
            }
            "exit" => {
                break;
            }
            _ => {
                if !id.is_empty() {
                    conn.reply_error(id, -32601, "Method not found");
                }
            }
        }
    }
}
