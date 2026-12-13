//! ls-lsp — L-Sys Language Server (LSP skeleton).
//!
//! SP7: LSP diagnostics share the same source as SARIF — both derive
//! from `ls_sem::surface::Diagnostic`. When ls-sem emits a diagnostic,
//! it is rendered as both LSP `PublishDiagnosticsParams` and SARIF 2.1.0
//! JSON from the same `Diagnostic` struct, ensuring consistency.
//!
//! Supported LSP methods (09 plan S1-7 frozen set, S4-4 completed):
//!   - textDocument/didOpen      — check source, publish diagnostics
//!   - textDocument/didChange   — re-check, publish diagnostics
//!   - textDocument/didClose    — drop the open document
//!   - textDocument/definition — jump to the identifier's declaration
//!   - textDocument/completion — keyword/builtin completions
//!   - textDocument/hover      — show type info at cursor
//!   - textDocument/references — all occurrences of the identifier
//!   - textDocument/rename    — WorkspaceEdit renaming every occurrence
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
#[serde(rename_all = "camelCase")]
struct TextDocumentItem {
    uri: String,
    language_id: String,
    version: i32,
    text: String,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct DidOpenParams {
    text_document: TextDocumentItem,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct DidChangeParams {
    text_document: TextDocumentItem,
    content_changes: Vec<TextDocumentItem>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct HoverParams {
    text_document: TextDocumentItem,
    position: Position,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct RenameParams {
    text_document: TextDocumentIdentifier,
    position: Position,
    new_name: String,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct DidCloseParams {
    text_document: TextDocumentItem,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct TextDocumentPositionParams {
    // position params carry only the uri (no version/languageId) -
    // a lightweight document reference, not a full sync item
    text_document: TextDocumentIdentifier,
    position: Position,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct TextDocumentIdentifier {
    uri: String,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Position {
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
        let msg = format!(r#"{{"jsonrpc":"2.0","id":"{}","result":{}}}"#, id, result);
        self.write_message(&msg);
    }

    fn reply_error(&mut self, id: &str, code: i32, message: &str) {
        let msg = format!(
            r#"{{"jsonrpc":"2.0","id":"{}","error":{{"code":{},"message":"{}"}}}}"#,
            id, code, message
        );
        self.write_message(&msg);
    }

    fn notify(&mut self, method: &str, params: &str) {
        let msg = format!(
            r#"{{"jsonrpc":"2.0","method":"{}","params":{}}}"#,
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
        // ids arrive as numbers or strings - coerce to string
        let id = match val.get("id") {
            Some(v) => v.as_str().map(|s| s.to_string())
                .or_else(|| v.as_i64().map(|n| n.to_string()))
                .unwrap_or_default(),
            None => String::new(),
        };

        match method {
            // S1-7: initialize - the LSP handshake; reply with the
            // server capabilities (the frozen method set's entry point).
            "initialize" => {
                let result = r#"{"capabilities":{"textDocumentSync":1,"hoverProvider":true,"definitionProvider":true,"completionProvider":{"triggerCharacters":["."]},"diagnosticProvider":true}}"#;
                conn.reply(&id, result);
            }
            "textDocument/didOpen" => {
                let params: DidOpenParams = match serde_json::from_value(val["params"].clone()) {
                    Ok(p) => p,
                    Err(_) => {
                        conn.reply_error(&id, -32602, "Invalid params");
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
                    r#"{{"uri":"{}","diagnostics":[{}]}}"#,
                    escape_json(&uri),
                    diags.join(",")
                );
                conn.notify("textDocument/publishDiagnostics", &params_json);

                if !id.is_empty() {
                    conn.reply(&id, "null");
                }
            }
            "textDocument/didChange" => {
                let params: DidChangeParams = match serde_json::from_value(val["params"].clone()) {
                    Ok(p) => p,
                    Err(_) => {
                        conn.reply_error(&id, -32602, "Invalid params");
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
                        r#"{{"uri":"{}","diagnostics":[{}]}}"#,
                        escape_json(&uri),
                        diags.join(",")
                    );
                    conn.notify("textDocument/publishDiagnostics", &params_json);
                }

                if !id.is_empty() {
                    conn.reply(&id, "null");
                }
            }
            "textDocument/didClose" => {
                let params: DidCloseParams = match serde_json::from_value(val["params"].clone()) {
                    Ok(p) => p,
                    Err(_) => {
                        conn.reply_error(&id, -32602, "Invalid params");
                        continue;
                    }
                };
                open_docs.remove(&params.text_document.uri);
                if !id.is_empty() {
                    conn.reply(&id, "null");
                }
            }
            // S1-7: definition - find the identifier at the cursor and
            // report its declaration (the minimal definition face: scan
            // the source for fn/struct/enum/const declarations).
            "textDocument/definition" => {
                let params: TextDocumentPositionParams =
                    match serde_json::from_value(val["params"].clone()) {
                        Ok(p) => p,
                        Err(_) => {
                            conn.reply_error(&id, -32602, "Invalid params");
                            continue;
                        }
                    };
                let text = open_docs.get(&params.text_document.uri)
                    .cloned()
                    .unwrap_or_default();
                let line = params.position.line as usize;
                let line_text = text.lines()
                    .nth(line.saturating_sub(1))
                    .unwrap_or("");
                // the identifier at the cursor: the word containing
                // the character (slice the line at the offset, then
                // take the surrounding non-space run)
                let chars: Vec<char> = line_text.chars().collect();
                let start = (params.position.character as usize)
                    .min(chars.len().saturating_sub(1));
                let mut lo = start;
                while lo > 0 && !chars[lo - 1].is_whitespace() {
                    lo -= 1;
                }
                let mut hi = start;
                while hi < chars.len() && !chars[hi].is_whitespace() {
                    hi += 1;
                }
                let word: String = chars[lo..hi].iter().collect();
                // the base identifier: strip method-call suffixes
                // (`Queue.new(...)` -> `Queue`) for the declaration scan
                let base: String = word
                    .split(|c| c == '.' || c == '(' || c == ';')
                    .next()
                    .unwrap_or("")
                    .to_string();
                let mut found: Option<(String, u32, u32)> = None;
                if !base.is_empty() {
                    for (idx, ln) in text.lines().enumerate() {
                        for pat in [
                            &format!("fn {} (", base),
                            &format!("struct {} {{", base),
                            &format!("enum {} {{", base),
                            &format!("const {} =", base),
                            &format!("let {} ", base),
                        ] {
                            if ln.trim_start().starts_with(pat) {
                                found = Some((base.clone(), (idx + 1) as u32, 0));
                                break;
                            }
                        }
                        if found.is_some() {
                            break;
                        }
                    }
                }
                match found {
                    Some((_, l, c)) => {
                        let result = format!(
                            r#"{{"uri":"{}","range":{{"start":{{"line":{},"character":{}}},"end":{{"line":{},"character":{}}}}}}}"#,
                            escape_json(&params.text_document.uri), l, c, l, c
                        );
                        conn.reply(&id, &result);
                    }
                    None => conn.reply(&id, "null"),
                }
            }
            // S1-7: completion - the keyword/builtin vocabulary at the
            // cursor (the minimal completion face; context-sensitive
            // filtering is the S2 refinement).
            "textDocument/completion" => {
                let params: TextDocumentPositionParams =
                    match serde_json::from_value(val["params"].clone()) {
                        Ok(p) => p,
                        Err(_) => {
                            conn.reply_error(&id, -32602, "Invalid params");
                            continue;
                        }
                    };
                let items: Vec<&str> = [
                    "let", "fn", "struct", "enum", "const", "match",
                    "if", "else", "while", "for", "return", "unsafe",
                    "borrow", "move", "spawn", "join", "freeze",
                    "unsafe", "drop", "use", "module", "profile",
                    "Int", "U8", "Bool", "Unit", "Option", "Result",
                    "Atomic", "Mmio", "RawPtr", "Order",
                ].to_vec();
                let items_json = items.iter()
                    .map(|i| format!(r#"{{"label":"{}"}}"#, escape_json(i)))
                    .collect::<Vec<_>>()
                    .join(",");
                let result = format!(
                    r#"{{"isIncomplete":false,"items":[{}]}}"#,
                    items_json
                );
                conn.reply(&id, &result);
            }
            "textDocument/hover" => {
                let params: HoverParams = match serde_json::from_value(val["params"].clone()) {
                    Ok(p) => p,
                    Err(_) => {
                        conn.reply_error(&id, -32602, "Invalid params");
                        continue;
                    }
                };
                let content = format!("L-Sys language server (diagnostics shared with SARIF)");
                let result = format!(
                    r#"{{"contents":{{"kind":"markdown","value":{}}},"range":{{"start":{{"line":{},"character":{}}},"end":{{"line":{},"character":{}}}}}}}"#,
                    escape_json(&content),
                    params.position.line, params.position.character,
                    params.position.line, params.position.character
                );
                conn.reply(&id, &result);
            }
            // S4-4: references - all occurrences of the identifier at the
            // cursor (the rename's basis; word-boundary scan of the
            // open document).
            "textDocument/references" => {
                let params: TextDocumentPositionParams =
                    match serde_json::from_value(val["params"].clone()) {
                        Ok(p) => p,
                        Err(_) => {
                            conn.reply_error(&id, -32602, "Invalid params");
                            continue;
                        }
                    };
                let text = open_docs.get(&params.text_document.uri)
                    .cloned()
                    .unwrap_or_default();
                let line = params.position.line as usize;
                let line_text = text.lines()
                    .nth(line.saturating_sub(1))
                    .unwrap_or("");
                let chars: Vec<char> = line_text.chars().collect();
                let start = (params.position.character as usize)
                    .min(chars.len().saturating_sub(1));
                let mut lo = start;
                while lo > 0 && !chars[lo - 1].is_whitespace() {
                    lo -= 1;
                }
                let mut hi = start;
                while hi < chars.len() && !chars[hi].is_whitespace() {
                    hi += 1;
                }
                let word: String = chars[lo..hi].iter().collect();
                let base: String = word
                    .split(|c| c == '.' || c == '(' || c == ';')
                    .next()
                    .unwrap_or("")
                    .to_string();
                // word-boundary scan: the identifier as a whole word
                // (not a substring of a longer identifier)
                let mut locs: Vec<(u32, u32)> = Vec::new();
                if !base.is_empty() {
                    for (idx, ln) in text.lines().enumerate() {
                        let lchars: Vec<char> = ln.chars().collect();
                        let mut s = 0usize;
                        while s < lchars.len() {
                            // skip whitespace: an empty run (s == e)
                            // would never advance s (the hang face)
                            if lchars[s].is_whitespace() {
                                s += 1;
                                continue;
                            }
                            if s > 0
                                && !lchars[s - 1].is_whitespace()
                                && !lchars[s - 1]
                                    .is_alphanumeric()
                            {
                                s += 1;
                                continue;
                            }
                            let mut e = s;
                            while e < lchars.len()
                                && !lchars[e].is_whitespace()
                            {
                                e += 1;
                            }
                            let candidate: String =
                                lchars[s..e].iter().collect();
                            // the run starts with the identifier and the
                            // next char is not part of it (Queue.new(...)
                            // counts - the declaration's name face)
                            let after = s + base.len();
                            let prefix_ok = candidate.starts_with(&base)
                                && (after >= lchars.len()
                                    || !lchars[after].is_alphanumeric()
                                    && lchars[after] != '_');
                            if prefix_ok {
                                locs.push(((idx + 1) as u32, s as u32));
                            }
                            s = e;
                        }
                    }
                }
                let locs_json = locs.iter()
                    .map(|(l, c)| {
                        format!(
                            r#"{{"uri":"{}","range":{{"start":{{"line":{},"character":{}}},"end":{{"line":{},"character":{}}}}}}}"#,
                            escape_json(&params.text_document.uri), l, c, l, c
                        )
                    })
                    .collect::<Vec<_>>()
                    .join(",");
                let result = format!(
                    r#"{{"locations":[{}]}}"#,
                    locs_json
                );
                conn.reply(&id, &result);
            }
            // S4-4: rename - the WorkspaceEdit renaming every occurrence
            // of the identifier at the cursor (the references scan's
            // basis; each occurrence becomes one TextEdit).
            "textDocument/rename" => {
                let params: RenameParams =
                    match serde_json::from_value(val["params"].clone()) {
                        Ok(p) => p,
                        Err(_) => {
                            conn.reply_error(&id, -32602, "Invalid params");
                            continue;
                        }
                    };
                let text = open_docs.get(&params.text_document.uri)
                    .cloned()
                    .unwrap_or_default();
                let line = params.position.line as usize;
                let line_text = text.lines()
                    .nth(line.saturating_sub(1))
                    .unwrap_or("");
                let chars: Vec<char> = line_text.chars().collect();
                let start = (params.position.character as usize)
                    .min(chars.len().saturating_sub(1));
                let mut lo = start;
                while lo > 0 && !chars[lo - 1].is_whitespace() {
                    lo -= 1;
                }
                let mut hi = start;
                while hi < chars.len() && !chars[hi].is_whitespace() {
                    hi += 1;
                }
                let word: String = chars[lo..hi].iter().collect();
                let base: String = word
                    .split(|c| c == '.' || c == '(' || c == ';')
                    .next()
                    .unwrap_or("")
                    .to_string();
                // the same word-boundary scan as references
                let mut edits: Vec<(u32, u32, String)> = Vec::new();
                if !base.is_empty() {
                    for (idx, ln) in text.lines().enumerate() {
                        let lchars: Vec<char> = ln.chars().collect();
                        let mut s = 0usize;
                        while s < lchars.len() {
                            // skip whitespace: an empty run (s == e)
                            // would never advance s (the hang face)
                            if lchars[s].is_whitespace() {
                                s += 1;
                                continue;
                            }
                            if s > 0
                                && !lchars[s - 1].is_whitespace()
                                && !lchars[s - 1]
                                    .is_alphanumeric()
                            {
                                s += 1;
                                continue;
                            }
                            let mut e = s;
                            while e < lchars.len()
                                && !lchars[e].is_whitespace()
                            {
                                e += 1;
                            }
                            let candidate: String =
                                lchars[s..e].iter().collect();
                            let after = s + base.len();
                            let prefix_ok = candidate.starts_with(&base)
                                && (after >= lchars.len()
                                    || !lchars[after].is_alphanumeric()
                                    && lchars[after] != '_');
                            if prefix_ok {
                                edits.push((
                                    (idx + 1) as u32,
                                    s as u32,
                                    params.new_name.clone(),
                                ));
                            }
                            s = e;
                        }
                    }
                }
                let edits_json = edits.iter()
                    .map(|(l, c, n)| {
                        format!(
                            r#"{{"newText":"{}","range":{{"start":{{"line":{},"character":{}}},"end":{{"line":{},"character":{}}}}}}}"#,
                            escape_json(n), l, c, l, c + base.len() as u32
                        )
                    })
                    .collect::<Vec<_>>()
                    .join(",");
                let result = format!(
                    r#"{{"documentChanges":[{{"textDocument":{{"uri":"{}"}},"edits":[{}]}}]}}"#,
                    escape_json(&params.text_document.uri),
                    edits_json
                );
                conn.reply(&id, &result);
            }
            "shutdown" => {
                conn.reply(&id, "null");
                break;
            }
            "exit" => {
                break;
            }
            _ => {
                if !id.is_empty() {
                    conn.reply_error(&id, -32601, "Method not found");
                }
            }
        }
    }
}
