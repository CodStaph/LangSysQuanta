//! lsfmt — L-Sys source formatter (idempotent token-level reformatting).
//!
//! SP5: Re-formats L-Sys source by tokenizing and re-emitting with
//! canonical whitespace rules. Two invariants make idempotency structural:
//!
//! 1. **Token preservation** — `lex(src) == lex(format_source(src))`
//!    (modulo whitespace, which the lexer never produces), so the second
//!    pass always processes the *same* token sequence;
//! 2. **Determinism** — the output is a pure function of that sequence.
//!
//! Therefore `fmt(fmt(x)) == fmt(x)` follows from preservation alone, which
//! is what `--idem` measures on the corpus.
//!
//! The lexer mirrors `tools/ls-sem/src/frontend.rs` (two-char operators incl.
//! `=>`, `#` punctuation, char-aware stepping for multi-byte UTF-8) with one
//! deliberate extension: comments are captured as trivia tokens so they can
//! be re-emitted, and literal tokens keep their RAW source text (`0xFF`,
//! `1_000`, `"a\nb"` survive verbatim instead of being re-encoded).

use std::env;
use std::fs;
use std::process::ExitCode;

// ---------------------------------------------------------------------------
// Token types (raw text for literals; comments as trivia)
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, PartialEq)]
enum Tok {
    /// Keywords and identifiers (raw text)
    Ident(String),
    /// Integer literal — RAW source text (keeps 0x/0b prefixes and `_`)
    Int(String),
    /// Float literal — RAW source text
    Float(String),
    /// String literal — RAW source text including both quotes/escapes
    Str(String),
    /// Char literal — RAW source text including both quotes/escapes
    Char(String),
    /// Punctuation/operators (1 or 2 chars)
    Punct(String),
    /// Line comment (`// ...`, no trailing newline; raw)
    LineComment(String),
    /// Block comment (`/* ... */`, raw)
    BlockComment(String),
    /// EOF
    Eof,
}

// ---------------------------------------------------------------------------
// Lexer (char-aware; mirrors ls-sem frontend + comment trivia)
// ---------------------------------------------------------------------------

fn is_ident_start(ch: char) -> bool {
    ch.is_alphabetic() || ch == '_'
}

fn is_ident_continue(ch: char) -> bool {
    ch.is_alphanumeric() || ch == '_'
}

fn is_keyword(name: &str) -> bool {
    matches!(
        name,
        "let" | "mut" | "val" | "ref" | "fn" | "struct" | "enum" | "union" | "trait" | "impl"
            | "module" | "profile" | "extern" | "static" | "const" | "comptime" | "unsafe"
            | "if" | "else" | "while" | "for" | "loop" | "match" | "return" | "break"
            | "continue" | "move" | "spawn" | "borrow" | "freeze" | "recover" | "defer"
            | "drop" | "region" | "asm" | "true" | "false" | "where" | "requires" | "ensures"
            | "eff" | "in" | "as" | "box" | "iso" | "shared" | "rawptr" | "atom" | "uniq"
            | "frozen" | "self"
    )
}

fn is_mode_keyword(name: &str) -> bool {
    matches!(
        name,
        "val" | "ref" | "box" | "iso" | "shared" | "rawptr" | "atom" | "uniq" | "frozen"
    )
}

/// Two-char operators — same set as `frontend.rs` (including `=>`).
const TWO_CHAR_OPS: &[&str] = &[
    "->", "==", "!=", "<=", ">=", "&&", "||", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=",
    "<<", ">>", "..", "=>",
];

fn lex(src: &str) -> Vec<Tok> {
    let bytes = src.as_bytes();
    let mut i = 0;
    let mut out = Vec::new();

    while i < bytes.len() {
        let ch = src[i..].chars().next().unwrap();

        // Whitespace — skip (canonical whitespace is re-emitted)
        if ch.is_whitespace() {
            i += ch.len_utf8();
            continue;
        }

        // Line comment — captured as trivia (raw, without newline or a
        // trailing CR from CRLF sources: both are line-ending housekeeping,
        // not comment content; stripping CR here keeps token streams stable
        // across format passes)
        if ch == '/' && bytes.get(i + 1) == Some(&b'/') {
            let start = i;
            i += 2;
            while i < bytes.len() && bytes[i] != b'\n' {
                i += 1;
            }
            let text = src[start..i].trim_end_matches('\r');
            out.push(Tok::LineComment(text.to_string()));
            continue;
        }

        // Block comment — captured as trivia (raw)
        if ch == '/' && bytes.get(i + 1) == Some(&b'*') {
            let start = i;
            i += 2;
            while i < bytes.len() {
                if bytes[i] == b'*' && bytes.get(i + 1) == Some(&b'/') {
                    i += 2;
                    break;
                }
                i += 1;
            }
            out.push(Tok::BlockComment(src[start..i].to_string()));
            continue;
        }

        // Integer / float — RAW text (prefixes, separators, exponents)
        if ch.is_ascii_digit() {
            let start = i;
            if ch == '0' && i + 1 < bytes.len() {
                let next = bytes[i + 1] as char;
                if next == 'x' || next == 'X' {
                    i += 2;
                    while i < bytes.len() && (bytes[i].is_ascii_hexdigit() || bytes[i] == b'_') {
                        i += 1;
                    }
                    out.push(Tok::Int(src[start..i].to_string()));
                    continue;
                }
                if next == 'b' || next == 'B' {
                    i += 2;
                    while i < bytes.len() && (bytes[i] == b'0' || bytes[i] == b'1' || bytes[i] == b'_') {
                        i += 1;
                    }
                    out.push(Tok::Int(src[start..i].to_string()));
                    continue;
                }
            }
            // Decimal, possibly float
            while i < bytes.len() && (bytes[i].is_ascii_digit() || bytes[i] == b'_') {
                i += 1;
            }
            if i < bytes.len()
                && bytes[i] == b'.'
                && i + 1 < bytes.len()
                && bytes[i + 1].is_ascii_digit()
            {
                i += 1;
                while i < bytes.len() && (bytes[i].is_ascii_digit() || bytes[i] == b'_') {
                    i += 1;
                }
                if i < bytes.len() && (bytes[i] == b'e' || bytes[i] == b'E') {
                    i += 1;
                    if i < bytes.len() && (bytes[i] == b'+' || bytes[i] == b'-') {
                        i += 1;
                    }
                    while i < bytes.len() && bytes[i].is_ascii_digit() {
                        i += 1;
                    }
                }
                out.push(Tok::Float(src[start..i].to_string()));
                continue;
            }
            out.push(Tok::Int(src[start..i].to_string()));
            continue;
        }

        // String literal — RAW (quotes + escapes verbatim); tolerant of newlines
        if ch == '"' {
            let start = i;
            i += 1;
            while i < bytes.len() {
                if bytes[i] == b'\\' && i + 1 < bytes.len() {
                    i += 2;
                    continue;
                }
                if bytes[i] == b'"' {
                    i += 1;
                    break;
                }
                i += 1;
            }
            out.push(Tok::Str(src[start..i].to_string()));
            continue;
        }

        // Char literal — RAW; char-aware stepping (frontend.rs parity: no
        // slicing inside multi-byte characters)
        if ch == '\'' {
            let start = i;
            i += 1; // opening quote
            if i < bytes.len() && bytes[i] == b'\\' && i + 1 < bytes.len() {
                i += 1;
                i += src[i..].chars().next().map(|c| c.len_utf8()).unwrap_or(1);
            } else if i < bytes.len() {
                i += src[i..].chars().next().map(|c| c.len_utf8()).unwrap_or(1);
            }
            if i < bytes.len() && bytes[i] == b'\'' {
                i += 1; // closing quote
            }
            out.push(Tok::Char(src[start..i].to_string()));
            continue;
        }

        // Identifier (ASCII + Unicode alphabetic)
        if is_ident_start(ch) {
            let start = i;
            i += ch.len_utf8();
            while i < bytes.len() {
                let c = src[i..].chars().next().unwrap();
                if is_ident_continue(c) {
                    i += c.len_utf8();
                } else {
                    break;
                }
            }
            out.push(Tok::Ident(src[start..i].to_string()));
            continue;
        }

        // Two-char operators (both bytes ASCII — no mid-char slicing)
        if ch.is_ascii() && i + 1 < bytes.len() && bytes[i + 1].is_ascii() {
            let two = &src[i..i + 2];
            if TWO_CHAR_OPS.contains(&two) {
                i += 2;
                out.push(Tok::Punct(two.to_string()));
                continue;
            }
        }

        // Single-char punctuation (same set as frontend.rs, incl. `#`)
        if "(){}[],:;.+-*/%<>=!?&|~^#".contains(ch) {
            i += ch.len_utf8();
            out.push(Tok::Punct(ch.to_string()));
            continue;
        }

        // Unknown char — skip (frontend errors; a formatter stays tolerant)
        i += ch.len_utf8();
    }

    out.push(Tok::Eof);
    out
}

// ---------------------------------------------------------------------------
// Formatter — token-level reformatting with canonical whitespace
// ---------------------------------------------------------------------------

struct Formatter {
    tokens: Vec<Tok>,
    pos: usize,
    indent: usize,
    output: String,
    /// struct/union body: statements are `field: ty` declarations
    in_struct: bool,
    /// struct_lit is only detected where a block is NOT expected next
    /// (if/while/for conditions, match scrutinee, contract expressions)
    /// — the same disambiguation `frontend.rs` applies.
    block_allowed: bool,
}

impl Formatter {
    fn new(tokens: Vec<Tok>) -> Self {
        Self {
            tokens,
            pos: 0,
            indent: 0,
            output: String::new(),
            in_struct: false,
            block_allowed: true,
        }
    }

    fn peek(&self) -> &Tok {
        &self.tokens[self.pos]
    }

    fn peek2_is_ident(&self, name: &str) -> bool {
        matches!(self.tokens.get(self.pos + 1), Some(Tok::Ident(s)) if s == name)
    }

    fn bump(&mut self) -> Tok {
        let t = self.tokens[self.pos].clone();
        if self.pos + 1 < self.tokens.len() {
            self.pos += 1;
        }
        t
    }

    fn at_punct(&self, p: &str) -> bool {
        matches!(self.peek(), Tok::Punct(s) if s == p)
    }

    fn at_ident(&self, name: &str) -> bool {
        matches!(self.peek(), Tok::Ident(s) if s == name)
    }

    /// Write a newline + indentation.
    fn newline(&mut self) {
        self.output.push('\n');
        for _ in 0..self.indent {
            self.output.push_str("    ");
        }
    }

    /// Write a space.
    fn space(&mut self) {
        self.output.push(' ');
    }

    /// Ensure the next token starts on a fresh line (item separation).
    fn ensure_item_sep(&mut self) {
        if !self.output.is_empty() && !self.output.ends_with('\n') {
            self.newline();
        }
    }

    // ------------------------------------------------------------------
    // Program
    // ------------------------------------------------------------------

    fn format(&mut self) -> String {
        while !matches!(self.peek(), Tok::Eof) {
            let before = self.pos;
            self.format_item_top();
            if self.pos == before {
                // Guaranteed progress even on unexpected input.
                self.emit_current_token();
            }
        }
        self.output.trim_end().to_string()
    }

    fn format_item_top(&mut self) {
        self.ensure_item_sep();
        self.format_item_core();
    }

    /// `#[...]` attributes — re-emitted with canonical spacing, each on its
    /// own line. Bracket-depth walk keeps nested `[...]`/`(...)` intact.
    fn format_attr(&mut self) {
        // at '#'
        self.bump();
        self.output.push('#');
        self.expect_punct("["); // emits '['
        let mut depth = 1usize;
        while !matches!(self.peek(), Tok::Eof) {
            if self.at_punct("]") {
                depth -= 1;
                if depth == 0 {
                    self.expect_punct("]"); // emits ']'
                    return;
                }
                self.emit_current_token();
                continue;
            }
            match self.peek().clone() {
                Tok::Punct(p) if p == "[" || p == "(" => {
                    depth += 1;
                    self.emit_current_token();
                }
                Tok::Punct(p) if p == ")" => {
                    depth -= 1;
                    self.emit_current_token();
                }
                Tok::Punct(p) if p == "," => {
                    self.bump();
                    self.output.push(',');
                    self.space();
                }
                Tok::Punct(p) if p == "=" => {
                    self.bump();
                    self.output.push_str(" = ");
                }
                Tok::Punct(p) if p == "." => {
                    self.bump();
                    self.output.push('.');
                }
                _ => {
                    self.emit_current_token();
                }
            }
        }
    }

    /// One item (attrs handled by caller via format_attr loop): never emits
    /// a trailing newline — block/separation handling belongs to callers.
    fn format_item_core(&mut self) {
        while self.at_punct("#") {
            self.ensure_item_sep();
            self.format_attr();
            self.newline();
        }
        if matches!(self.peek(), Tok::Eof) {
            return;
        }
        match self.peek().clone() {
            Tok::Ident(s) if s == "module" => {
                self.bump();
                self.output.push_str("module ");
                self.format_path();
                self.expect_punct(";");
            }
            Tok::Ident(s) if s == "profile" => {
                self.bump();
                self.output.push_str("profile ");
                self.format_ident();
                self.expect_punct(";");
            }
            Tok::Ident(s) if s == "struct" => {
                self.format_struct();
            }
            Tok::Ident(s) if s == "enum" => {
                self.format_enum();
            }
            Tok::Ident(s) if s == "union" => {
                self.bump();
                self.output.push_str("union ");
                self.format_ident();
                self.format_generics();
                let saved = self.in_struct;
                self.in_struct = true;
                self.format_block();
                self.in_struct = saved;
            }
            Tok::Ident(s) if s == "trait" => {
                self.bump();
                self.output.push_str("trait ");
                self.format_ident();
                self.format_generics();
                self.format_block();
            }
            Tok::Ident(s) if s == "impl" => {
                self.bump();
                self.output.push_str("impl ");
                self.format_generics();
                self.format_path();
                // `for` — keyword, consumed silently here and re-emitted
                if self.at_ident("for") {
                    self.bump();
                    self.output.push_str(" for ");
                }
                self.format_type();
                self.format_where_opt();
                self.format_block();
            }
            Tok::Ident(s) if s == "unsafe" && self.peek2_is_ident("fn") => {
                self.bump(); // `unsafe`
                self.output.push_str("unsafe ");
                self.bump(); // `fn` — guard ensured it is next
                self.output.push_str("fn ");
                self.format_fn();
            }
            Tok::Ident(s) if s == "fn" => {
                self.bump();
                self.output.push_str("fn ");
                self.format_fn();
            }
            Tok::Ident(s) if s == "comptime" && self.peek2_is_ident("fn") => {
                self.bump(); // `comptime`
                self.output.push_str("comptime ");
                self.bump(); // `fn` — guard ensured it is next
                self.output.push_str("fn ");
                self.format_fn();
            }
            Tok::Ident(s) if s == "extern" => {
                self.format_extern();
            }
            Tok::Ident(s) if s == "static" => {
                self.format_static();
            }
            Tok::Ident(s) if s == "const" => {
                self.format_const();
            }
            _ => {
                self.emit_current_token();
            }
        }
    }

    // ------------------------------------------------------------------
    // Items
    // ------------------------------------------------------------------

    fn format_struct(&mut self) {
        self.bump(); // struct
        self.output.push_str("struct ");
        self.format_ident();
        self.format_generics();
        if self.at_punct("{") {
            let saved = self.in_struct;
            self.in_struct = true;
            self.format_block();
            self.in_struct = saved;
        } else if self.at_punct("(") {
            // Tuple struct: struct H(Ty, Ty);
            self.bump();
            self.output.push('(');
            if !self.at_punct(")") {
                self.format_type();
                while self.eat_sep() {
                    if self.at_punct(")") {
                        break;
                    }
                    self.format_type();
                }
            }
            self.expect_punct(")");
            self.expect_punct(";");
        }
    }

    fn format_enum(&mut self) {
        self.bump(); // enum
        self.output.push_str("enum ");
        self.format_ident();
        self.format_generics();
        self.format_block();
    }

    fn format_fn(&mut self) {
        // caller consumed `fn` and emitted "fn "
        self.format_ident();
        self.format_generics();
        self.format_params();
        self.format_ret_opt();
        self.format_where_opt();
        self.format_contracts_eff();
        if self.at_punct(";") {
            self.bump();
            self.output.push(';'); // trait fn_sign — explicit terminator
        } else if self.at_punct("{") {
            self.format_block();
        }
        // otherwise: body-less signature WITHOUT `;` (test-corpus shorthand) —
        // do not open a phantom block; the enclosing body's closer follows.
    }

    fn format_extern(&mut self) {
        self.bump(); // extern
        self.output.push_str("extern ");
        if let Tok::Str(_) = self.peek() {
            self.emit_current_token();
            self.space();
        }
        if self.at_ident("fn") {
            self.bump();
            self.output.push_str("fn ");
        } else {
            self.format_ident();
        }
        self.format_generics();
        self.format_params();
        self.format_ret_opt();
        if self.at_ident("eff") {
            self.space();
            self.format_eff();
        }
        self.expect_punct(";");
    }

    fn format_static(&mut self) {
        self.bump(); // static
        if self.at_ident("mut") {
            self.bump();
            self.output.push_str("static mut ");
        } else {
            self.output.push_str("static ");
        }
        self.format_ident();
        if self.at_punct(":") {
            self.bump();
            self.output.push_str(": ");
        }
        self.format_type();
        if self.at_punct("=") {
            self.bump();
            self.output.push_str(" = ");
        }
        self.format_expr();
        self.expect_punct(";");
    }

    fn format_const(&mut self) {
        self.bump(); // const
        self.output.push_str("const ");
        self.format_ident();
        if self.at_punct(":") {
            self.bump();
            self.output.push_str(": ");
        }
        self.format_type();
        if self.at_punct("=") {
            self.bump();
            self.output.push_str(" = ");
        }
        self.format_expr();
        self.expect_punct(";");
    }

    // ------------------------------------------------------------------
    // Generics / params / where / contracts / eff
    // ------------------------------------------------------------------

    fn format_generics(&mut self) {
        if self.at_punct("[") {
            self.bump();
            self.output.push('[');
            if !self.at_punct("]") {
                self.format_generic_arg();
                while self.eat_sep() {
                    if self.at_punct("]") {
                        break;
                    }
                    self.format_generic_arg();
                }
            }
            self.expect_punct("]");
        }
    }

    fn format_generic_arg(&mut self) {
        self.format_ident();
        if self.at_punct(":") {
            self.bump();
            self.output.push_str(": ");
            self.format_path();
        }
    }

    fn format_params(&mut self) {
        if self.at_punct("(") {
            self.bump();
            self.output.push('(');
        }
        if !self.at_punct(")") {
            self.format_param();
            while self.eat_sep() {
                if self.at_punct(")") {
                    break;
                }
                self.format_param();
            }
        }
        self.expect_punct(")");
    }

    fn format_param(&mut self) {
        if self.at_ident("mut") {
            self.bump();
            self.output.push_str("mut ");
        } else if self.at_ident("ref") {
            self.bump();
            self.output.push_str("ref ");
        } else if self.at_ident("val") {
            self.bump();
            self.output.push_str("val ");
        }
        self.format_ident();
        if self.at_punct(":") {
            self.bump();
            self.output.push_str(": ");
        }
        self.format_type();
    }

    fn format_ret_opt(&mut self) {
        if self.at_punct("->") {
            self.bump();
            self.output.push_str(" -> ");
            self.format_type();
        }
    }

    fn format_where_opt(&mut self) {
        if self.at_ident("where") {
            self.bump();
            self.output.push_str(" where ");
            self.format_where_clause();
        }
    }

    fn format_where_clause(&mut self) {
        self.format_ident();
        if self.at_punct(":") {
            self.bump();
            self.output.push_str(": ");
        }
        self.format_type();
        while self.eat_sep() {
            if !matches!(self.peek(), Tok::Ident(_)) {
                break;
            }
            self.format_ident();
            if self.at_punct(":") {
                self.bump();
                self.output.push_str(": ");
            }
            self.format_type();
        }
    }

    /// requires/ensures/eff clauses in any EBNF order, each on its own line
    /// (leading newline if the signature has not already broken the line).
    fn format_contracts_eff(&mut self) {
        let mut any = false;
        loop {
            if self.at_ident("requires") || self.at_ident("ensures") {
                if !any {
                    self.newline();
                    any = true;
                }
                let kw = match self.bump() {
                    Tok::Ident(s) => s,
                    _ => break,
                };
                self.output.push_str(&kw);
                self.space();
                self.block_allowed = false;
                self.format_expr();
                if self.at_punct("=>") {
                    self.bump();
                    self.output.push_str(" => ");
                    self.format_expr();
                }
                self.block_allowed = true;
                self.newline();
                continue;
            }
            if self.at_ident("eff") {
                if !any {
                    self.newline();
                    any = true;
                }
                self.format_eff();
                self.newline();
                continue;
            }
            break;
        }
    }

    fn format_eff(&mut self) {
        // at "eff"
        self.bump(); // eff keyword
        self.output.push_str("eff");
        self.expect_punct("("); // consumes + emits "("
        if !self.at_punct(")") {
            self.format_ident();
            while self.eat_sep() {
                if self.at_punct(")") {
                    break;
                }
                self.format_ident();
            }
        }
        self.expect_punct(")");
    }

    // ------------------------------------------------------------------
    // Blocks and statements
    // ------------------------------------------------------------------

    /// Do blocks/impl/trait bodies hold item-like members (fn/struct/…)?
    /// NOTE: the guarded arms must precede the catch-all `Tok::Ident(_)`
    /// arm — arm order decides, and a catch-all first would shadow them.
    fn looks_like_item(&self) -> bool {
        match self.peek() {
            Tok::Ident(s) if s == "unsafe" => self.peek2_is_ident("fn"),
            Tok::Ident(s) if s == "comptime" => self.peek2_is_ident("fn"),
            Tok::Ident(s) => matches!(
                s.as_str(),
                "module" | "profile" | "struct" | "enum" | "union" | "trait" | "impl"
                    | "extern" | "static" | "const" | "fn"
            ),
            Tok::Punct(p) if p == "#" => true,
            _ => false,
        }
    }

    fn format_block(&mut self) {
        if !self.output.is_empty()
            && !self.output.ends_with('\n')
            && !self.output.ends_with(' ')
        {
            self.space();
        }
        self.expect_punct("{");
        self.indent += 1;
        while !self.at_punct("}") && !matches!(self.peek(), Tok::Eof) {
            if self.at_punct(",") {
                self.bump();
                self.output.push(',');
                continue;
            }
            if self.at_punct(";") {
                self.bump();
                self.output.push(';');
                continue;
            }
            self.newline();
            if matches!(self.peek(), Tok::LineComment(_) | Tok::BlockComment(_)) {
                self.emit_comment();
                continue;
            }
            let before = self.pos;
            if self.looks_like_item() {
                self.format_item_core();
            } else {
                self.format_stmt();
            }
            if self.pos == before {
                self.emit_current_token();
            }
        }
        self.indent -= 1;
        self.newline();
        self.expect_punct("}");
    }

    fn format_stmt(&mut self) {
        // struct/union field: ident : ty-or-int (only inside field bodies)
        if self.in_struct {
            if let Tok::Ident(name) = self.peek().clone() {
                if !is_keyword(&name) {
                    let save = self.pos;
                    self.format_ident();
                    if self.at_punct(":") {
                        self.bump();
                        self.output.push_str(": ");
                        self.format_type();
                        return;
                    }
                    self.pos = save;
                }
            }
        }
        // let stmt
        if self.at_ident("let") {
            self.bump();
            self.output.push_str("let ");
            if self.at_ident("mut") {
                self.bump();
                self.output.push_str("mut ");
            } else if self.at_ident("val") {
                self.bump();
                self.output.push_str("val ");
            } else if self.at_ident("ref") {
                self.bump();
                self.output.push_str("ref ");
            }
            self.format_ident();
            if self.at_punct(":") {
                self.bump();
                self.output.push_str(": ");
                self.format_type();
            }
            if self.at_punct("=") {
                self.bump();
                self.output.push_str(" = ");
                self.format_expr();
            }
            self.expect_punct(";");
            return;
        }
        // return stmt
        if self.at_ident("return") {
            self.bump();
            self.output.push_str("return");
            if !self.at_punct(";") && !self.at_punct("}") && !matches!(self.peek(), Tok::Eof) {
                self.space();
                self.format_expr();
            }
            self.expect_punct(";");
            return;
        }
        // defer / drop
        if self.at_ident("defer") {
            self.bump();
            self.output.push_str("defer ");
            self.format_expr();
            self.expect_punct(";");
            return;
        }
        if self.at_ident("drop") {
            self.bump();
            self.output.push_str("drop ");
            self.format_ident();
            self.expect_punct(";");
            return;
        }
        // region [ident ["(" expr ")"]] block
        if self.at_ident("region") {
            self.bump();
            self.output.push_str("region ");
            self.format_ident();
            if self.at_punct("(") {
                self.bump();
                self.output.push('(');
                self.format_expr();
                self.expect_punct(")");
            }
            self.format_block();
            return;
        }
        // unsafe ["(" ty ")"] block
        if self.at_ident("unsafe") {
            self.bump();
            self.output.push_str("unsafe");
            if self.at_punct("(") {
                self.bump();
                self.output.push('(');
                self.format_type();
                self.expect_punct(")");
            }
            self.space();
            self.format_block();
            return;
        }
        // comptime block | comptime expr;
        if self.at_ident("comptime") {
            self.bump();
            self.output.push_str("comptime");
            if self.at_punct("{") {
                self.space();
                self.format_block();
            } else {
                self.space();
                self.format_postfix();
                if self.at_punct(";") {
                    self.bump();
                    self.output.push(';');
                }
            }
            return;
        }
        // block_expr as statement (optional `;`)
        if self.at_ident("if")
            || self.at_ident("while")
            || self.at_ident("for")
            || self.at_ident("loop")
            || self.at_ident("match")
        {
            self.format_expr();
            if self.at_punct(";") {
                self.bump();
                self.output.push(';');
            }
            return;
        }
        // expression statement
        self.format_expr();
        if self.at_punct(";") {
            self.bump();
            self.output.push(';');
        }
    }

    // ------------------------------------------------------------------
    // Types
    // ------------------------------------------------------------------

    fn format_type(&mut self) {
        // mode type: val[T] / ref[T] / box[T] / iso[T] / …
        if let Tok::Ident(name) = self.peek().clone() {
            if is_mode_keyword(&name) {
                self.bump();
                self.output.push_str(&name);
                if self.at_punct("[") {
                    self.bump();
                    self.output.push('[');
                    self.format_type();
                    self.expect_punct("]");
                }
                return;
            }
        }
        // literal guard (bitfield widths, e.g. `flags: 4`)
        if matches!(
            self.peek(),
            Tok::Int(_) | Tok::Float(_) | Tok::Str(_) | Tok::Char(_)
        ) {
            self.emit_current_token();
            return;
        }
        // tuple type: (T, T, ...)
        if self.at_punct("(") {
            self.bump();
            self.output.push('(');
            if !self.at_punct(")") {
                self.format_type();
                while self.eat_sep() {
                    if self.at_punct(")") {
                        break;
                    }
                    self.format_type();
                }
            }
            self.expect_punct(")");
            return;
        }
        // fn type: Fn[A, B] -> T [eff(...)]
        if self.at_ident("Fn") {
            self.bump();
            self.output.push_str("Fn[");
            if !self.at_punct("]") {
                self.format_type();
                while self.eat_sep() {
                    if self.at_punct("]") {
                        break;
                    }
                    self.format_type();
                }
            }
            self.expect_punct("]");
            if self.at_punct("->") {
                self.bump();
                self.output.push_str(" -> ");
                self.format_type();
            }
            if self.at_ident("eff") {
                self.space();
                self.format_eff();
            }
            return;
        }
        // path type: ident.ident…[args]
        self.format_path();
        if self.at_punct("[") {
            self.bump();
            self.output.push('[');
            if !self.at_punct("]") {
                self.format_ty_arg();
                while self.eat_sep() {
                    if self.at_punct("]") {
                        break;
                    }
                    self.format_ty_arg();
                }
            }
            self.expect_punct("]");
        }
    }

    fn format_ty_arg(&mut self) {
        // int or range for type args (Array[U8, 256], Cap[Mmio[0x..0x]])
        if matches!(self.peek(), Tok::Int(_)) {
            self.emit_current_token();
            if self.at_punct("..") {
                self.bump();
                self.output.push_str("..");
                if matches!(self.peek(), Tok::Int(_) | Tok::Float(_)) {
                    self.emit_current_token();
                }
            }
            return;
        }
        self.format_type();
    }

    fn format_path(&mut self) {
        self.format_ident();
        while self.at_punct(".") {
            self.bump();
            self.output.push('.');
            self.format_ident();
        }
    }

    fn format_ident(&mut self) {
        // Only consume when the current token IS an identifier; never
        // swallow-and-drop other token kinds (that was the token-loss class
        // behind `eff(` derails, `...` folding, and cascading `}` loss).
        if let Tok::Ident(s) = self.peek().clone() {
            self.bump();
            self.output.push_str(&s);
        }
    }

    // ------------------------------------------------------------------
    // Expressions
    // ------------------------------------------------------------------

    fn format_expr(&mut self) {
        // if-expression
        if self.at_ident("if") {
            self.bump();
            self.output.push_str("if ");
            self.block_allowed = false;
            self.format_expr();
            self.block_allowed = true;
            self.format_block();
            while self.at_ident("else") {
                self.bump();
                self.output.push_str(" else ");
                if self.at_ident("if") {
                    self.format_expr();
                } else {
                    self.format_block();
                }
            }
            return;
        }
        // while-expression
        if self.at_ident("while") {
            self.bump();
            self.output.push_str("while ");
            self.block_allowed = false;
            self.format_expr();
            self.block_allowed = true;
            self.format_block();
            return;
        }
        // for-expression
        if self.at_ident("for") {
            self.bump();
            self.output.push_str("for ");
            self.format_pattern();
            if self.at_ident("in") {
                self.bump();
                self.output.push_str(" in ");
            }
            self.block_allowed = false;
            self.format_expr();
            self.block_allowed = true;
            self.format_block();
            return;
        }
        // loop-expression
        if self.at_ident("loop") {
            self.bump();
            self.output.push_str("loop ");
            self.format_block();
            return;
        }
        // match-expression with dedicated arm layout
        if self.at_ident("match") {
            self.bump();
            self.output.push_str("match ");
            self.block_allowed = false;
            self.format_expr();
            self.block_allowed = true;
            self.format_match_body();
            return;
        }
        // borrow expression
        if self.at_ident("borrow") {
            self.bump();
            self.output.push_str("borrow ");
            if self.at_ident("mut") {
                self.bump();
                self.output.push_str("mut ");
            }
            self.format_postfix();
            if self.at_ident("as") {
                self.bump();
                self.output.push_str(" as ");
            }
            self.format_ident();
            self.format_block();
            return;
        }
        // freeze expression
        if self.at_ident("freeze") {
            self.bump();
            self.output.push_str("freeze ");
            self.format_postfix();
            return;
        }
        // recover expression
        if self.at_ident("recover") {
            self.bump();
            self.output.push_str("recover ");
            self.format_block();
            return;
        }
        // comptime block / comptime expr
        if self.at_ident("comptime") {
            self.bump();
            self.output.push_str("comptime");
            if self.at_punct("{") {
                self.space();
                self.format_block();
            } else {
                self.space();
                self.format_postfix();
            }
            return;
        }
        // closure: |params| expr
        if self.at_punct("|") {
            self.bump();
            self.output.push('|');
            if !self.at_punct("|") {
                self.format_param();
                while self.eat_sep() {
                    if self.at_punct("|") {
                        break;
                    }
                    self.format_param();
                }
            }
            self.expect_punct("|");
            self.space();
            self.format_expr();
            return;
        }
        // break / continue
        if self.at_ident("break") || self.at_ident("continue") {
            let kw = match self.bump() {
                Tok::Ident(s) => s,
                _ => return,
            };
            self.output.push_str(&kw);
            return;
        }
        // return expression
        if self.at_ident("return") {
            self.bump();
            self.output.push_str("return");
            if !self.at_punct(";") && !self.at_punct("}") && !matches!(self.peek(), Tok::Eof) {
                self.space();
                self.format_expr();
            }
            return;
        }
        // move / spawn
        if self.at_ident("move") {
            self.bump();
            self.output.push_str("move ");
            self.format_expr();
            return;
        }
        if self.at_ident("spawn") {
            self.bump();
            self.output.push_str("spawn ");
            self.format_expr();
            return;
        }
        // asm("...", out("x0") => t)
        if self.at_ident("asm") {
            self.format_asm();
            return;
        }
        // everything else — parens/tuples/arrays/struct-lits are primaries;
        // the binary chain below continues their trailing operators
        // (`(a && b) || c` must NOT stop at the paren).
        self.format_binary_expr();
    }

    /// match body: `{ pattern [if expr] => (expr | block) , … }`
    fn format_match_body(&mut self) {
        if !self.output.is_empty()
            && !self.output.ends_with('\n')
            && !self.output.ends_with(' ')
        {
            self.space();
        }
        self.expect_punct("{");
        self.indent += 1;
        while !self.at_punct("}") && !matches!(self.peek(), Tok::Eof) {
            if self.at_punct(",") {
                self.bump();
                self.output.push(',');
                continue;
            }
            if self.at_punct(";") {
                self.bump();
                self.output.push(';');
                continue;
            }
            self.newline();
            if matches!(self.peek(), Tok::LineComment(_) | Tok::BlockComment(_)) {
                self.emit_comment();
                continue;
            }
            let before = self.pos;
            self.format_pattern();
            if self.at_ident("if") {
                self.bump();
                self.output.push_str(" if ");
                self.block_allowed = false;
                self.format_expr();
                self.block_allowed = true;
            }
            if self.at_punct("=>") {
                self.bump();
                self.output.push_str(" => ");
            }
            if self.at_punct("{") {
                self.format_block();
            } else if !self.at_punct(",") && !self.at_punct("}") {
                self.format_expr();
            }
            if self.at_punct(",") {
                self.bump();
                self.output.push(',');
            }
            if self.pos == before {
                self.emit_current_token();
            }
        }
        self.indent -= 1;
        self.newline();
        self.expect_punct("}");
    }

    fn format_asm(&mut self) {
        self.bump(); // asm
        self.output.push_str("asm");
        self.expect_punct("("); // consumes + emits "("
        if matches!(self.peek(), Tok::Str(_)) {
            self.emit_current_token();
        }
        while self.eat_sep() {
            if self.at_punct(")") {
                break;
            }
            // asm_operand: [(in|out|inout) "(" [str] ")" "=>"] ident
            if self.at_ident("in") || self.at_ident("out") || self.at_ident("inout") {
                self.emit_current_token();
                if self.at_punct("(") {
                    self.bump();
                    self.output.push('(');
                    if matches!(self.peek(), Tok::Str(_)) {
                        self.emit_current_token();
                    }
                    self.expect_punct(")");
                }
                if self.at_punct("=>") {
                    self.bump();
                    self.output.push_str(" => ");
                }
            }
            if matches!(self.peek(), Tok::Ident(_)) {
                self.format_ident();
            } else {
                self.emit_current_token();
            }
        }
        self.expect_punct(")");
    }

    fn format_binary_expr(&mut self) {
        self.format_unary();
        self.format_binary_suffix();
    }

    fn format_binary_suffix(&mut self) {
        loop {
            if let Tok::Punct(op) = self.peek().clone() {
                let known = matches!(
                    op.as_str(),
                    "||" | "&&"
                        | "|" | "^" | "&"
                        | "==" | "!=" | "<" | "<=" | ">" | ">="
                        | "<<" | ">>"
                        | "+" | "-" | "*" | "/" | "%"
                        | ".."
                        | "=" | "+=" | "-=" | "*=" | "/=" | "%=" | "&=" | "|=" | "^="
                );
                if known {
                    self.bump();
                    self.output.push(' ');
                    self.output.push_str(&op);
                    self.output.push(' ');
                    self.format_unary();
                    continue;
                }
            }
            // cast: `expr as Ty` (borrow's `as` is handled in borrow_expr)
            if self.at_ident("as") {
                self.bump();
                self.output.push_str(" as ");
                self.format_type();
                continue;
            }
            break;
        }
    }

    fn format_unary(&mut self) {
        if self.at_punct("!") || self.at_punct("-") || self.at_punct("*") || self.at_punct("&") {
            let op = match self.bump() {
                Tok::Punct(s) => s,
                _ => return,
            };
            self.output.push_str(&op);
            self.format_postfix();
            return;
        }
        self.format_postfix();
    }

    fn format_postfix(&mut self) {
        self.format_primary();
        loop {
            if self.at_punct("(") {
                self.format_paren_body();
                continue;
            }
            if self.at_punct(".") {
                self.bump();
                self.output.push('.');
                if matches!(self.peek(), Tok::Int(_)) {
                    self.emit_current_token(); // tuple index `.0`
                } else {
                    self.format_ident();
                }
                continue;
            }
            if self.at_punct("[") {
                // index or call-site generic bracket (Buffer.new[Int](…))
                self.bump();
                self.output.push('[');
                if !self.at_punct("]") {
                    self.format_expr();
                    while self.eat_sep() {
                        if self.at_punct("]") {
                            break;
                        }
                        self.format_expr();
                    }
                }
                self.expect_punct("]");
                continue;
            }
            if self.at_punct("?") {
                self.bump();
                self.output.push('?');
                continue;
            }
            break;
        }
    }

    /// `(arg, arg, …)` — call arguments or parenthesized/tuple expression.
    fn format_paren_body(&mut self) {
        self.bump(); // (
        self.output.push('(');
        if !self.at_punct(")") {
            self.format_expr();
            while self.eat_sep() {
                if self.at_punct(")") {
                    break;
                }
                self.format_expr();
            }
        }
        self.expect_punct(")");
    }

    fn format_primary(&mut self) {
        // struct literal: [mode] path { field_init, … }
        if self.block_allowed && self.try_struct_lit() {
            return;
        }
        match self.peek().clone() {
            Tok::Int(_) | Tok::Float(_) | Tok::Str(_) | Tok::Char(_) => {
                self.emit_current_token(); // raw text
            }
            Tok::Ident(s) if s == "true" || s == "false" => {
                self.bump();
                self.output.push_str(&s);
            }
            Tok::Ident(_) => {
                self.format_ident();
            }
            Tok::Punct(p) if p == "(" => {
                // unreachable via format_expr (handled there), kept for
                // nested primary positions reached through format_unary
                self.format_paren_body();
            }
            Tok::Punct(p) if p == "[" => {
                // array literal
                self.bump();
                self.output.push('[');
                if !self.at_punct("]") {
                    self.format_expr();
                    while self.eat_sep() {
                        if self.at_punct("]") {
                            break;
                        }
                        self.format_expr();
                    }
                }
                self.expect_punct("]");
            }
            Tok::Punct(p) if p == "{" => {
                // bare block expression
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.space();
                }
                self.format_block();
            }
            _ => {
                self.emit_current_token();
            }
        }
    }

    /// Lookahead match for `[mode] path {` — restores position when it does
    /// not match (mode keywords are reserved, so restoring is always safe).
    fn try_struct_lit(&mut self) -> bool {
        let save = self.pos;
        let mode = match self.peek().clone() {
            Tok::Ident(s) if is_mode_keyword(&s) => {
                self.bump();
                s
            }
            _ => String::new(),
        };
        if matches!(self.peek(), Tok::Ident(_)) {
            // walk path: ident (. ident)*
            let mut p = self.pos;
            loop {
                if matches!(&self.tokens[p], Tok::Ident(_)) {
                    p += 1;
                } else {
                    break;
                }
                if matches!(&self.tokens[p], Tok::Punct(s) if s == ".") {
                    p += 1;
                } else {
                    break;
                }
            }
            if matches!(&self.tokens[p], Tok::Punct(s) if s == "{") {
                if !mode.is_empty() {
                    self.output.push_str(&mode);
                    self.space();
                }
                self.format_path();
                self.bump(); // {
                self.output.push_str(" {");
                self.indent += 1;
                if !self.at_punct("}") {
                    loop {
                        self.newline();
                        if matches!(self.peek(), Tok::LineComment(_) | Tok::BlockComment(_)) {
                            self.emit_comment();
                            if self.at_punct("}") {
                                break;
                            }
                            continue;
                        }
                        let before = self.pos;
                        self.format_field_init();
                        if self.pos == before {
                            self.emit_current_token();
                        }
                        if self.at_punct(",") {
                            self.bump();
                            self.output.push(',');
                            if self.at_punct("}") {
                                break;
                            }
                            continue;
                        }
                        break;
                    }
                }
                self.indent -= 1;
                self.newline();
                self.expect_punct("}");
                return true;
            }
        }
        self.pos = save;
        false
    }

    fn format_field_init(&mut self) {
        self.format_ident();
        if self.at_punct(":") {
            self.bump();
            self.output.push_str(": ");
            self.format_expr();
        }
        // shorthand: field name is also a variable (already emitted)
    }

    fn format_pattern(&mut self) {
        if let Tok::Ident(s) = self.peek().clone() {
            if s == "_" {
                self.bump();
                self.output.push('_');
                return;
            }
        }
        if self.at_punct("(") {
            self.bump();
            self.output.push('(');
            self.format_pattern();
            while self.eat_sep() {
                if self.at_punct(")") {
                    break;
                }
                self.format_pattern();
            }
            self.expect_punct(")");
            return;
        }
        match self.peek().clone() {
            Tok::Int(_) | Tok::Float(_) | Tok::Str(_) | Tok::Char(_) => {
                self.emit_current_token();
            }
            Tok::Ident(s) if s == "true" || s == "false" => {
                self.bump();
                self.output.push_str(&s);
            }
            _ => {
                self.format_path();
                if self.at_punct("(") {
                    self.bump();
                    self.output.push('(');
                    if !self.at_punct(")") {
                        self.format_pattern();
                        while self.eat_sep() {
                            if self.at_punct(")") {
                                break;
                            }
                            self.format_pattern();
                        }
                    }
                    self.expect_punct(")");
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Token helpers
    // ------------------------------------------------------------------

    fn emit_comment(&mut self) {
        match self.bump() {
            Tok::LineComment(text) => self.output.push_str(&text),
            Tok::BlockComment(text) => self.output.push_str(&text),
            _ => {}
        }
    }

    /// List separator: consume `,` and RE-EMIT it (token preservation),
    /// with a space unless a closer/comment follows.
    fn eat_sep(&mut self) -> bool {
        if self.at_punct(",") {
            self.bump();
            self.output.push(',');
            match self.peek() {
                Tok::Punct(s)
                    if matches!(s.as_str(), "," | ")" | "]" | "}" | ";" | "{" | "}") => {}
                Tok::Eof | Tok::LineComment(_) | Tok::BlockComment(_) => {}
                _ => self.output.push(' '),
            }
            true
        } else {
            false
        }
    }

    fn eat_punct(&mut self, p: &str) -> bool {
        if self.at_punct(p) {
            self.bump();
            true
        } else {
            false
        }
    }

    fn expect_punct(&mut self, p: &str) {
        if self.at_punct(p) {
            self.bump();
            self.output.push_str(p);
        }
    }

    fn expect_ident(&mut self, name: &str) {
        if self.at_ident(name) {
            self.bump();
        }
    }

    /// Emit the current token as-is (raw literal text; fallback path).
    fn emit_current_token(&mut self) {
        match self.bump() {
            Tok::Ident(s)
            | Tok::Int(s)
            | Tok::Float(s)
            | Tok::Str(s)
            | Tok::Char(s)
            | Tok::Punct(s) => self.output.push_str(&s),
            Tok::LineComment(text) => self.output.push_str(&text),
            Tok::BlockComment(text) => self.output.push_str(&text),
            Tok::Eof => {}
        }
    }
}

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

pub fn format_source(src: &str) -> String {
    let tokens = lex(src);
    let mut fmt = Formatter::new(tokens);
    fmt.format()
}

pub fn is_idempotent(src: &str) -> bool {
    let once = format_source(src);
    let twice = format_source(&once);
    once == twice
}

/// Formatting must never alter the token stream (modulo whitespace):
/// `lex(src) == lex(format(src))` without the trailing Eof. This is the
/// invariant that makes idempotency structural.
pub fn tokens_preserved(src: &str) -> bool {
    let once = format_source(src);
    let a = lex(src);
    let b = lex(&once);
    a == b
}

// ---------------------------------------------------------------------------
// CLI
// ---------------------------------------------------------------------------

fn usage() {
    eprintln!(
        "lsfmt 0.2 (L-Sys formatter)\n\
         usage:\n\
           lsfmt <file.ls>              format a file (in-place)\n\
           lsfmt --check <file.ls>      check if file is already formatted\n\
           lsfmt --idem <file.ls>       check idempotency + token preservation\n\
           lsfmt --help"
    );
}

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() || args[0] == "--help" || args[0] == "-h" {
        usage();
        return ExitCode::SUCCESS;
    }

    let mode = if args[0] == "--check" {
        "check"
    } else if args[0] == "--idem" {
        "idem"
    } else if args[0].starts_with("--") {
        usage();
        return ExitCode::from(2);
    } else {
        "format"
    };
    let idx = if mode == "format" { 0 } else { 1 };
    let path = match args.get(idx) {
        Some(p) => p,
        None => {
            usage();
            return ExitCode::from(2);
        }
    };

    let src = match fs::read_to_string(path) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("lsfmt: cannot read {}: {}", path, e);
            return ExitCode::from(2);
        }
    };

    match mode {
        "idem" => {
            let once = format_source(&src);
            let twice = format_source(&once);
            let idem = once == twice;
            let preserved = lex(&src) == lex(&once);
            if idem && preserved {
                println!("IDEM PASS {} (idempotent, tokens preserved)", path);
                ExitCode::SUCCESS
            } else {
                println!(
                    "IDEM FAIL {} (idempotent={}, tokens-preserved={})",
                    path, idem, preserved
                );
                ExitCode::from(1)
            }
        }
        "check" => {
            let formatted = format_source(&src);
            if formatted == src {
                println!("OK: {} is already formatted", path);
                ExitCode::SUCCESS
            } else {
                println!("NEEDS FORMAT: {}", path);
                ExitCode::from(1)
            }
        }
        _ => {
            let formatted = format_source(&src);
            if formatted != src {
                match fs::write(path, &formatted) {
                    Ok(()) => {
                        println!("FORMATTED: {}", path);
                        ExitCode::SUCCESS
                    }
                    Err(e) => {
                        eprintln!("lsfmt: cannot write {}: {}", path, e);
                        return ExitCode::from(2);
                    }
                }
            } else {
                println!("OK: {} is already formatted", path);
                ExitCode::SUCCESS
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Self-test
// ---------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_simple_fn() {
        let src = "fn main() { let x = 1 + 2; }";
        let out = format_source(src);
        assert!(out.contains("fn main() {"), "got: {}", out);
        assert!(out.contains("let x = 1 + 2;"), "got: {}", out);
        assert!(is_idempotent(src));
        assert!(tokens_preserved(src));
    }

    #[test]
    fn test_struct() {
        let src = "struct Point { x: Int, y: Int }";
        let out = format_source(src);
        assert!(out.contains("struct Point {"), "got: {}", out);
        assert!(out.contains("x: Int,"), "got: {}", out);
        assert!(is_idempotent(src));
        assert!(tokens_preserved(src));
    }

    #[test]
    fn test_comments_preserved() {
        let src = "fn main() { // hello\n let x = 1; }";
        let out = format_source(src);
        assert!(out.contains("// hello"), "got: {}", out);
        assert!(is_idempotent(src));
        assert!(tokens_preserved(src));
    }

    #[test]
    fn test_idempotency_corpus() {
        // Test idempotency on a representative sample
        let samples = [
            "fn main() { let x = 1; }",
            "struct S { f: Int }",
            "fn add(a: Int, b: Int) -> Int { a + b }",
            "if true { let x = 1; } else { let y = 2; }",
        ];
        for src in &samples {
            assert!(is_idempotent(src), "not idempotent: {}", src);
        }
    }

    // --- comma preservation (the SP5 silent-drop bug class) ---

    #[test]
    fn test_commas_preserved() {
        for src in [
            "fn f(a: Int, b: Int, c: Int) { g(1, 2, 3); }",
            "enum Either[A, B] { L(A), R(B) }",
            "struct T { a: Int, b: Str }",
            "let p = (1, 2);",
            "let a = [1, 2, 3];",
            "fn h() -> Int eff(Alloc, Write) { return 1; }",
            "fn w[A: Ord, B: Eq](a: A, b: B) where A: Ord, B: Eq { return 1; }",
            "match r { Option.Some(v) => v, Option.None => 0, }",
        ] {
            assert!(tokens_preserved(src), "tokens lost: {}", src);
            assert!(is_idempotent(src), "not idempotent: {}", src);
        }
        let out = format_source("fn f(a: Int, b: Int) { g(1, 2); }");
        assert!(out.contains("(a: Int, b: Int)"), "got: {}", out);
        assert!(out.contains("g(1, 2);"), "got: {}", out);
    }

    // --- match arms (dedicated layout) ---

    #[test]
    fn test_match_arms() {
        let src = "\
fn code_of(o: Option[Int]) -> Int {
    match o {
        Option.Some(v) => { return v; },
        Option.None => { return 9; }
    }
    return 0;
}";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("Option.Some(v) => {"), "got: {}", out);
        assert!(out.contains("Option.None => {"), "got: {}", out);
    }

    // --- contracts & eff (multi-clause; own-line layout) ---

    #[test]
    fn test_contracts_eff() {
        let src = "fn div_ok(a: Int, b: Int) -> Int eff(Alloc, Write) requires b != 0 ensures result >= 0 { return a / b; }";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("eff(Alloc, Write)"), "got: {}", out);
        assert!(out.contains("requires b != 0"), "got: {}", out);
        assert!(out.contains("ensures result >= 0"), "got: {}", out);
    }

    // --- impl / trait bodies (fn items inside blocks) ---

    #[test]
    fn test_impl_trait_items() {
        let src = "\
trait Shape {
    fn area(self: ref[Self]) -> Int;
    fn name(self: ref[Self]) -> Str { return \"x\"; }
}
impl Shape for Point {
    fn area(self: ref[Self]) -> Int { return self.x * 10; }
}";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("impl Shape for Point {"), "got: {}", out);
        assert!(out.contains("fn area(self: ref[Self]) -> Int;"), "got: {}", out);
    }

    // --- attributes ---

    #[test]
    fn test_attributes() {
        let src = "#[repr(C, align(16))] #[cap(Unsafe, Mmio[0x4000..0x4fff])]\nstruct Regs { lo: U32, hi: U32 }";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("#[repr(C, align(16))]"), "got: {}", out);
        assert!(out.contains("#[cap(Unsafe, Mmio[0x4000..0x4fff])]"), "got: {}", out);
    }

    // --- literal raw preservation (no 0x → decimal, no escape re-encoding) ---

    #[test]
    fn test_literals_preserved() {
        let src = "fn f() -> Int { let a = 0xFF; let b = 0b1010_1010; let c = 1_000; let d = 3.14; let e = \"a\\nb\\t\\\"q\\\"\"; return a + b + c; }";
        assert!(tokens_preserved(src), "\n{}", format_source(src));
        assert!(is_idempotent(src));
        let out = format_source(src);
        assert!(out.contains("0xFF"), "got: {}", out);
        assert!(out.contains("0b1010_1010"), "got: {}", out);
        assert!(out.contains("1_000"), "got: {}", out);
        assert!(out.contains("3.14"), "got: {}", out);
        assert!(out.contains("\"a\\nb\\t\\\"q\\\"\""), "got: {}", out);
    }

    // --- cast + range + else-if ---

    #[test]
    fn test_cast_range_elseif() {
        let src = "fn f(h: Handle, n: Int) -> Int { let u = h.len as USize; for i in 0..10 { if i < 3 { return 1; } else if i > 7 { return 2; } else { return 3; } } }";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("h.len as USize"), "got: {}", out);
        assert!(out.contains("else if i > 7"), "got: {}", out);
        assert!(out.contains("0 .. 10"), "got: {}", out);
    }

    // --- struct literals (bare mode prefix; no fall-through into next token)
    // ---

    #[test]
    fn test_struct_literals() {
        let src = "fn mk() -> Ring { let r: Ring = iso Ring { buf: b, head: 0, count: 0 }; give(r) }";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("iso Ring {"), "got: {}", out);
        assert!(out.contains("give(r)"), "got: {}", out);
    }

    // --- multi-byte UTF-8 must not panic (SP5 panic root cause) ---

    #[test]
    fn test_unicode_no_panic() {
        let src = "// 注释 Chinese\nfn 求和(甲: Int, 乙: Int) -> Int { let 合: Int = 甲 + 乙; return 合; }";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("fn 求和(甲: Int, 乙: Int) -> Int"), "got: {}", out);
        assert!(out.contains("let 合: Int = 甲 + 乙;"), "got: {}", out);
    }

    // --- `=>` lexing + block_allowed disambiguation ---

    #[test]
    fn test_fat_arrow_and_block_allowed() {
        let src = "fn f(x: Int) -> Int requires x >= 0 => x % 2 == 0 { let r = x % 2; if r == 0 { return 1; } return 0; }";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
        let out = format_source(src);
        assert!(out.contains("requires x >= 0 => x % 2 == 0"), "got: {}", out);
        // `r == 0` condition followed by a block is NOT a struct literal
        assert!(out.contains("if r == 0 {"), "got: {}", out);
    }

    // --- semicolons must survive statement/blocks tails ---

    #[test]
    fn test_semis_preserved() {
        let src = "fn f() -> Int { borrow mut p[0] as r { r = 1; }; loop { break; } return 0; }";
        assert!(is_idempotent(src), "\n{}", format_source(src));
        assert!(tokens_preserved(src));
    }
}
