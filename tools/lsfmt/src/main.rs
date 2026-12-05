//! lsfmt — L-Sys source formatter (idempotent token-level reformatting).
//!
//! SP5: Re-formats L-Sys source by tokenizing and re-emitting with
//! canonical whitespace rules. Idempotency is guaranteed because the
//! output is always canonically formatted: fmt(fmt(x)) == fmt(x).

use std::env;
use std::fs;
use std::process::ExitCode;

// ---------------------------------------------------------------------------
// Token types (including trivia for comments)
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, PartialEq)]
enum Tok {
    /// Keywords and identifiers
    Ident(String),
    /// Integer literals
    Int(i64),
    /// Float literals
    Float(f64),
    /// String literals
    Str(String),
    /// Char literals
    Char(char),
    /// Punctuation/operators (1 or 2 chars)
    Punct(String),
    /// Line comment (// ... \n)
    LineComment(String),
    /// Block comment (/* ... */)
    BlockComment(String),
    /// EOF
    Eof,
}

// ---------------------------------------------------------------------------
// Lexer (captures comments as tokens)
// ---------------------------------------------------------------------------

fn is_ident_start(ch: char) -> bool {
    ch.is_alphabetic() || ch == '_'
}

fn is_keyword(name: &str) -> bool {
    matches!(
        name,
        "let" | "mut" | "val" | "ref" | "fn" | "struct" | "enum" | "union" | "trait" | "impl"
            | "module" | "profile" | "extern" | "static" | "const" | "comptime" | "unsafe"
            | "if" | "else" | "while" | "for" | "loop" | "match" | "return" | "break"
            | "continue" | "move" | "spawn" | "borrow" | "freeze" | "recover" | "defer"
            | "drop" | "region" | "asm" | "true" | "false" | "where" | "requires" | "ensures"
            | "eff" | "in" | "as" | "for" | "box" | "iso" | "shared" | "rawptr" | "atom"
            | "uniq" | "frozen" | "self"
    )
}

fn is_ident_continue(ch: char) -> bool {
    ch.is_alphanumeric() || ch == '_'
}

fn lex(src: &str) -> Vec<Tok> {
    let bytes = src.as_bytes();
    let mut i = 0;
    let mut out = Vec::new();

    while i < bytes.len() {
        let ch = src[i..].chars().next().unwrap();

        // Whitespace — skip (we re-emit with canonical spacing)
        if ch.is_whitespace() {
            i += ch.len_utf8();
            continue;
        }

        // Line comment
        if ch == '/' && bytes.get(i + 1) == Some(&b'/') {
            let start = i;
            i += 2;
            while i < bytes.len() && bytes[i] != b'\n' {
                i += 1;
            }
            let text = src[start..i].to_string();
            out.push(Tok::LineComment(text));
            continue;
        }

        // Block comment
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
            let text = src[start..i].to_string();
            out.push(Tok::BlockComment(text));
            continue;
        }

        // Integer / float
        if ch.is_ascii_digit() {
            let start = i;
            // hex / bin prefix
            if ch == '0' && i + 1 < bytes.len() {
                let next = bytes[i + 1] as char;
                if next == 'x' || next == 'X' {
                    i += 2;
                    while i < bytes.len() && (bytes[i].is_ascii_hexdigit() || bytes[i] == b'_') {
                        i += 1;
                    }
                    let text = src[start..i].replace('_', "");
                    if let Ok(n) = i64::from_str_radix(&text, 16) {
                        out.push(Tok::Int(n));
                    } else {
                        out.push(Tok::Ident(src[start..i].to_string()));
                    }
                    continue;
                }
                if next == 'b' || next == 'B' {
                    i += 2;
                    while i < bytes.len() && (bytes[i] == b'0' || bytes[i] == b'1' || bytes[i] == b'_') {
                        i += 1;
                    }
                    let text = src[start..i].replace('_', "");
                    if let Ok(n) = i64::from_str_radix(&text, 2) {
                        out.push(Tok::Int(n));
                    } else {
                        out.push(Tok::Ident(src[start..i].to_string()));
                    }
                    continue;
                }
            }
            // Decimal (may be float)
            let dec_start = i;
            while i < bytes.len() && (bytes[i].is_ascii_digit() || bytes[i] == b'_') {
                i += 1;
            }
            if i < bytes.len() && bytes[i] == b'.' && i + 1 < bytes.len() && bytes[i + 1].is_ascii_digit() {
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
                let text = src[dec_start..i].replace('_', "");
                if let Ok(n) = text.parse::<f64>() {
                    out.push(Tok::Float(n));
                } else {
                    out.push(Tok::Ident(src[dec_start..i].to_string()));
                }
                continue;
            }
            let text = src[dec_start..i].replace('_', "");
            if let Ok(n) = text.parse::<i64>() {
                out.push(Tok::Int(n));
            } else {
                out.push(Tok::Ident(src[dec_start..i].to_string()));
            }
            continue;
        }

        // String literal
        if ch == '"' {
            i += 1;
            let mut value = String::new();
            while i < bytes.len() && bytes[i] != b'"' {
                if bytes[i] == b'\\' && i + 1 < bytes.len() {
                    i += 1;
                    value.push(bytes[i] as char);
                    i += 1;
                    continue;
                }
                value.push(bytes[i] as char);
                i += 1;
            }
            if i < bytes.len() { i += 1; } // closing "
            out.push(Tok::Str(value));
            continue;
        }

        // Char literal
        if ch == '\'' {
            i += 1;
            if i < bytes.len() && bytes[i] == b'\\' {
                i += 2; // escape + char
            } else if i < bytes.len() {
                i += 1; // char
            }
            if i < bytes.len() { i += 1; } // closing '
            out.push(Tok::Char('c'));
            continue;
        }

        // Identifier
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

        // Two-char operators
        let two = if i + 1 < bytes.len() { Some(&src[i..i + 2]) } else { None };
        if let Some(p) = two {
            if matches!(
                p,
                "->" | "==" | "!=" | "<=" | ">=" | "&&" | "||" | "+=" | "-=" | "*=" | "/="
                    | "%=" | "&=" | "|=" | "^=" | "<<" | ">>" | ".."
            ) {
                i += 2;
                out.push(Tok::Punct(p.to_string()));
                continue;
            }
        }

        // Single-char punctuation
        if "(){}[],:;.+-*/%<>=!?&|~^".contains(ch) {
            i += ch.len_utf8();
            out.push(Tok::Punct(ch.to_string()));
            continue;
        }

        // Unknown char — skip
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
    in_struct: bool,
}

impl Formatter {
    fn new(tokens: Vec<Tok>) -> Self {
        Self {
            tokens,
            pos: 0,
            indent: 0,
            output: String::new(),
            in_struct: false,
        }
    }

    fn peek(&self) -> &Tok {
        &self.tokens[self.pos]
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

    /// Format the token stream.
    fn format(&mut self) -> String {
        while !matches!(self.peek(), Tok::Eof) {
            self.format_item();
        }
        self.output.trim_end().to_string()
    }

    /// Format a top-level item or continuation.
    fn format_item(&mut self) {
        match self.peek() {
            // Comments before items — emit on their own line
            Tok::LineComment(_) | Tok::BlockComment(_) => {
                self.emit_comment();
                self.newline();
            }
            // Module declaration
            Tok::Ident(s) if s == "module" => {
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.newline();
                }
                self.bump(); // module
                self.output.push_str("module ");
                self.format_path();
                self.expect_punct(";");
                self.newline();
            }
            // Profile declaration
            Tok::Ident(s) if s == "profile" => {
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.newline();
                }
                self.bump(); // profile
                self.output.push_str("profile ");
                if let Tok::Ident(name) = self.bump() {
                    self.output.push_str(&name);
                }
                self.expect_punct(";");
                self.newline();
            }
            // Struct
            Tok::Ident(s) if s == "struct" => {
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.newline();
                }
                self.format_struct();
                self.newline();
            }
            // Enum
            Tok::Ident(s) if s == "enum" => {
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.newline();
                }
                self.format_enum();
                self.newline();
            }
            // Union
            Tok::Ident(s) if s == "union" => {
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.newline();
                }
                self.bump(); // union
                self.output.push_str("union ");
                self.format_ident();
                self.format_block();
                self.newline();
            }
            // Trait
            Tok::Ident(s) if s == "trait" => {
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.newline();
                }
                self.bump(); // trait
                self.output.push_str("trait ");
                self.format_ident();
                self.format_generics();
                self.format_block();
                self.newline();
            }
            // Impl
            Tok::Ident(s) if s == "impl" => {
                if !self.output.is_empty() && !self.output.ends_with('\n') {
                    self.newline();
                }
                self.bump(); // impl
                self.output.push_str("impl ");
                self.format_generics();
                self.format_path();
                self.expect_ident("for");
                self.format_type();
                self.format_where_opt();
                self.format_block();
                self.newline();
            }
            // Function
            Tok::Ident(s) if s == "unsafe" => {
                self.bump(); // unsafe
                self.output.push_str("unsafe ");
                self.format_fn();
                self.newline();
            }
            Tok::Ident(s) if s == "fn" => {
                self.bump(); // fn
                self.format_fn();
                self.newline();
            }
            Tok::Ident(s) if s == "comptime" => {
                self.bump(); // comptime
                self.output.push_str("comptime ");
                self.format_fn();
                self.newline();
            }
            // Extern
            Tok::Ident(s) if s == "extern" => {
                self.bump(); // extern
                self.output.push_str("extern ");
                if let Tok::Str(s) = self.bump() {
                    self.output.push_str(&format!("{:?}", s));
                }
                self.expect_ident("fn");
                self.output.push_str(" fn ");
                self.format_ident();
                self.format_generics();
                self.format_params();
                self.format_ret_opt();
                self.format_eff();
                self.expect_punct(";");
                self.newline();
            }
            // Static
            Tok::Ident(s) if s == "static" => {
                self.bump(); // static
                if self.at_ident("mut") {
                    self.bump();
                    self.output.push_str("static mut ");
                } else {
                    self.output.push_str("static ");
                }
                self.format_ident();
                self.space();
                self.expect_punct(":");
                self.space();
                self.format_type();
                self.space();
                self.expect_punct("=");
                self.space();
                self.format_expr();
                self.expect_punct(";");
                self.newline();
            }
            // Const
            Tok::Ident(s) if s == "const" => {
                self.bump(); // const
                self.output.push_str("const ");
                self.format_ident();
                self.space();
                self.expect_punct(":");
                self.space();
                self.format_type();
                self.space();
                self.expect_punct("=");
                self.space();
                self.format_expr();
                self.expect_punct(";");
                self.newline();
            }
            _ => {
                // Fallback: output token as-is for unrecognized items
                self.emit_current_token();
            }
        }
    }

    fn format_struct(&mut self) {
        self.bump(); // struct
        self.output.push_str("struct ");
        self.format_ident();
        self.format_generics();
        if self.at_punct("{") {
            self.in_struct = true;
            self.format_block();
            self.in_struct = false;
        } else if self.at_punct("(") {
            // Tuple struct
            self.bump(); // (
            self.output.push('(');
            if !self.at_punct(")") {
                self.format_type();
                while self.eat_punct(",") {
                    if self.at_punct(")") { break; }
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
        self.in_struct = true;
        self.format_block();
        self.in_struct = false;
    }

    fn format_fn(&mut self) {
        // "fn" already consumed by caller
        self.output.push_str("fn ");
        self.format_ident();
        self.format_generics();
        self.format_params();
        self.format_ret_opt();
        self.format_where_opt();
        self.format_contracts_eff();
        self.format_block();
    }

    fn format_generics(&mut self) {
        if self.at_punct("[") {
            self.bump();
            self.output.push('[');
            if !self.at_punct("]") {
            self.format_generic_arg();
            while self.eat_punct(",") {
                if self.at_punct("]") { break; }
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
            self.space();
            self.format_type();
        }
    }

    fn format_params(&mut self) {
        self.expect_punct("(");
        if !self.at_punct(")") {
            self.format_param();
            while self.eat_punct(",") {
                if self.at_punct(")") { break; }
                self.output.push_str(", ");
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
        self.space();
        self.expect_punct(":");
        self.space();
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
        self.space();
        self.expect_punct(":");
        self.space();
        self.format_type();
        while self.eat_punct(",") {
            self.format_ident();
            self.space();
            self.expect_punct(":");
            self.space();
            self.format_type();
        }
    }

    fn format_contracts_eff(&mut self) {
        loop {
            if self.at_ident("requires") || self.at_ident("ensures") {
                let kw = match self.bump() {
                    Tok::Ident(s) => s,
                    _ => break,
                };
                self.output.push_str(&kw);
                self.space();
                self.format_expr();
                if self.at_punct("=>") {
                    self.bump();
                    self.output.push_str(" => ");
                    self.format_expr();
                }
                self.newline();
                self.output.push_str(&"    ".repeat(self.indent));
                continue;
            }
            if self.at_ident("eff") {
                self.bump();
                self.format_eff();
                self.newline();
                self.output.push_str(&"    ".repeat(self.indent));
                continue;
            }
            break;
        }
    }

    fn format_eff(&mut self) {
        self.expect_ident("eff");
        self.output.push_str("eff(");
        if !self.at_punct(")") {
            self.format_ident();
            while self.eat_punct(",") {
                if self.at_punct(")") { break; }
                self.format_ident();
            }
        }
        self.expect_punct(")");
    }

    fn format_block(&mut self) {
        self.space();
        self.expect_punct("{");
        self.indent += 1;
        // Format statements
        while !self.at_punct("}") && !matches!(self.peek(), Tok::Eof) {
            // Skip commas without newline
            if self.at_punct(",") {
                self.bump();
                continue;
            }
            self.newline();
            // Check for comments
            if matches!(self.peek(), Tok::LineComment(_) | Tok::BlockComment(_)) {
                self.emit_comment();
                continue;
            }
            self.format_stmt();
        }
        self.indent -= 1;
        self.newline();
        self.expect_punct("}");
    }

    fn format_stmt(&mut self) {
        // Skip commas (between struct fields, enum variants, etc.)
        if self.at_punct(",") {
            self.bump();
            return;
        }
        // Struct field: ident : type  (only inside struct bodies)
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
                self.space();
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
            self.output.push_str("return ");
            if !self.at_punct(";") && !self.at_punct("}") {
                self.format_expr();
            }
            self.expect_punct(";");
            return;
        }
        // if/while/for/loop/match as statement
        if self.at_ident("if") || self.at_ident("while") || self.at_ident("for")
            || self.at_ident("loop") || self.at_ident("match")
        {
            self.format_expr();
            // Optional semicolon for block_expr as statement
            if self.at_punct(";") {
                self.bump();
            }
            return;
        }
        // defer/drop/region/unsafe/comptime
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
        if self.at_ident("region") {
            self.bump();
            self.output.push_str("region ");
            self.format_ident();
            if self.at_punct("(") {
                self.bump();
                self.output.push_str("(");
                self.format_expr();
                self.expect_punct(")");
            }
            self.format_block();
            return;
        }
        if self.at_ident("unsafe") {
            self.bump();
            self.output.push_str("unsafe");
            if self.at_punct("(") {
                self.bump();
                self.output.push_str("(");
                self.format_type();
                self.expect_punct(")");
            }
            self.space();
            self.format_block();
            return;
        }
        if self.at_ident("comptime") {
            self.bump();
            self.output.push_str("comptime ");
            self.format_block();
            return;
        }
        // Expression statement
        self.format_expr();
        if self.at_punct(";") {
            self.bump();
        }
    }

    fn format_type(&mut self) {
        // mode type: val[T], ref[T], box[T], iso[T], shared[T], rawptr[T], atom[T], uniq[T], frozen[T]
        if self.at_ident("val") || self.at_ident("ref") || self.at_ident("box")
            || self.at_ident("iso") || self.at_ident("shared") || self.at_ident("rawptr")
            || self.at_ident("atom") || self.at_ident("uniq") || self.at_ident("frozen")
        {
            let mode = match self.bump() {
                Tok::Ident(s) => s,
                _ => return,
            };
            self.output.push_str(&mode);
            self.expect_punct("[");
            self.format_type();
            self.expect_punct("]");
            return;
        }
        // Tuple type: (T, T, ...)
        if self.at_punct("(") {
            self.bump();
            self.output.push('(');
            if !self.at_punct(")") {
                self.format_type();
                while self.eat_punct(",") {
                    if self.at_punct(")") { break; }
                    self.format_type();
                }
            }
            self.expect_punct(")");
            return;
        }
        // Fn type: Fn[A, B] -> T
        if self.at_ident("Fn") {
            self.bump();
            self.output.push_str("Fn[");
            if !self.at_punct("]") {
                self.format_type();
                while self.eat_punct(",") {
                    if self.at_punct("]") { break; }
                    self.format_type();
                }
            }
            self.expect_punct("]");
            if self.at_punct("->") {
                self.bump();
                self.output.push_str("] -> ");
                self.format_type();
            } else {
                self.output.push(']');
            }
            return;
        }
        // Path type: ident . ident . ... [args]
        self.format_path();
        if self.at_punct("[") {
            self.bump();
            self.output.push('[');
            if !self.at_punct("]") {
                self.format_ty_arg();
                while self.eat_punct(",") {
                    if self.at_punct("]") { break; }
                    self.format_ty_arg();
                }
            }
            self.expect_punct("]");
        }
    }

    fn format_ty_arg(&mut self) {
        if let Tok::Int(_) = self.peek() {
            self.bump();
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
        if let Tok::Ident(s) = self.bump() {
            self.output.push_str(&s);
        }
    }

    fn format_expr(&mut self) {
        // if expression
        if self.at_ident("if") {
            self.bump();
            self.output.push_str("if ");
            self.format_expr();
            self.format_block();
            if self.at_ident("else") {
            self.bump();
            self.output.push_str(" else ");
            if self.at_ident("if") {
                self.output.push(' ');
                self.format_expr();
            } else {
                self.format_block();
            }
            }
            return;
        }
        // while expression
        if self.at_ident("while") {
            self.bump();
            self.output.push_str("while ");
            self.format_expr();
            self.format_block();
            return;
        }
        // for expression
        if self.at_ident("for") {
            self.bump();
            self.output.push_str("for ");
            self.format_pattern();
            self.expect_ident("in");
            self.output.push_str(" in ");
            self.format_expr();
            self.format_block();
            return;
        }
        // loop expression
        if self.at_ident("loop") {
            self.bump();
            self.output.push_str("loop ");
            self.format_block();
            return;
        }
        // match expression
        if self.at_ident("match") {
            self.bump();
            self.output.push_str("match ");
            self.format_expr();
            self.format_block();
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
            self.expect_ident("as");
            self.output.push_str(" as ");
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
        // comptime expression
        if self.at_ident("comptime") {
            self.bump();
            self.output.push_str("comptime ");
            self.format_postfix();
            return;
        }
        // Closure
        if self.at_punct("|") {
            self.bump();
            self.output.push('|');
            if !self.at_punct("|") {
                self.format_param();
                while self.eat_punct(",") {
                    if self.at_punct("|") { break; }
                    self.format_param();
                }
            }
            self.expect_punct("|");
            self.space();
            self.format_expr();
            return;
        }
        // break / continue / return / move / spawn
        if self.at_ident("break") || self.at_ident("continue") {
            let kw = match self.bump() {
                Tok::Ident(s) => s,
                _ => return,
            };
            self.output.push_str(&kw);
            return;
        }
        if self.at_ident("return") {
            self.bump();
            self.output.push_str("return ");
            if !self.at_punct(";") && !self.at_punct("}") {
                self.format_expr();
            }
            return;
        }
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
        // asm
        if self.at_ident("asm") {
            self.bump();
            self.output.push_str("asm(");
            if let Tok::Str(s) = self.bump() {
                self.output.push_str(&format!("{:?}", s));
            }
            self.expect_punct(")");
            return;
        }
        // Struct literal: [mode] path { fields }
        // Peek ahead without consuming to check for { after path
        {
            let save = self.pos;
            let mut matched = false;
            let mut has_mode = false;
            // Check for mode prefix
            if self.at_ident("val") || self.at_ident("ref") || self.at_ident("box")
                || self.at_ident("iso") || self.at_ident("shared") || self.at_ident("rawptr")
                || self.at_ident("atom") || self.at_ident("uniq") || self.at_ident("frozen")
            {
                let m = match self.bump() {
                    Tok::Ident(s) => s,
                    _ => { self.pos = save; String::new() }
                };
                if self.at_punct("[") {
                    has_mode = true;
                    self.bump();
                    self.output.push_str(&m);
                    self.expect_punct("[");
                    self.format_type();
                    self.expect_punct("]");
                    self.space();
                }
            }
            // Peek ahead: ident . ident ... {
            if matches!(self.peek(), Tok::Ident(_)) || has_mode {
                // Walk the path without outputting
                let mut check_pos = self.pos;
                loop {
                    if let Tok::Ident(_) = &self.tokens[check_pos] {
                        check_pos += 1;
                    } else {
                        break;
                    }
                    if check_pos < self.tokens.len() && matches!(&self.tokens[check_pos], Tok::Punct(s) if s == ".") {
                        check_pos += 1;
                    } else {
                        break;
                    }
                }
                // Check if { follows
                if check_pos < self.tokens.len() && matches!(&self.tokens[check_pos], Tok::Punct(s) if s == "{") {
                    matched = true;
                    // Now actually format it
                    if has_mode {
                        // mode already output above
                    } else {
                        self.format_path();
                    }
                    self.bump(); // {
                    self.output.push_str(" {\n");
                    self.indent += 1;
                    if !self.at_punct("}") {
                        self.format_field_init();
                        while self.eat_punct(",") {
                            self.output.push(',');
                            if self.at_punct("}") { break; }
                            self.newline();
                            self.format_field_init();
                        }
                    }
                    self.indent -= 1;
                    self.newline();
                    self.expect_punct("}");
                }
            }
            if !matched {
                self.pos = save;
            }
        }
        // Array literal: [expr, expr, ...]
        if self.at_punct("[") {
            // Could be array literal or type — try to disambiguate
            // If next token after [ is not a type keyword, treat as array
            self.bump();
            self.output.push('[');
            if !self.at_punct("]") {
                self.format_expr();
                while self.eat_punct(",") {
                    if self.at_punct("]") { break; }
                    self.format_expr();
                }
            }
            self.expect_punct("]");
            return;
        }
        // Tuple literal: (expr, expr, ...)
        if self.at_punct("(") {
            self.bump();
            self.output.push('(');
            if !self.at_punct(")") {
                self.format_expr();
                while self.eat_punct(",") {
                    if self.at_punct(")") { break; }
                    self.format_expr();
                }
            }
            self.expect_punct(")");
            return;
        }
        // Parenthesized expression
        if self.at_punct("(") {
            // Already handled above — this is a fallback
            self.bump();
            self.output.push('(');
            self.format_expr();
            self.expect_punct(")");
            return;
        }
        // Binary expression
        self.format_binary_expr();
    }

    fn format_binary_expr(&mut self) {
        self.format_unary();
        loop {
            let op = if let Tok::Punct(s) = self.peek() {
                match s.as_str() {
                    "||" | "&&" | "|" | "^" | "&" | "==" | "!=" | "<" | "<=" | ">" | ">="
                    | "<<" | ">>" | "+" | "-" | "*" | "/" | "%" => Some(s.clone()),
                    "=" | "+=" | "-=" | "*=" | "/=" | "%=" | "&=" | "|=" | "^=" | "<<=" | ">>=" => Some(s.clone()),
                    _ => None,
                }
            } else {
                None
            };
            if let Some(op) = op {
                self.bump();
                if op == "=" {
                    // Assignment: no space before =
                    self.output.push_str(" = ");
                } else {
                    self.output.push(' ');
                    self.output.push_str(&op);
                    self.output.push(' ');
                }
                self.format_unary();
            } else {
                break;
            }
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
                // Call
                self.bump();
                self.output.push('(');
                if !self.at_punct(")") {
                    self.format_expr();
                    while self.eat_punct(",") {
                        if self.at_punct(")") { break; }
                        self.format_expr();
                    }
                }
                self.expect_punct(")");
                continue;
            }
            if self.at_punct(".") {
                self.bump();
                self.output.push('.');
                if let Tok::Int(_) = self.peek() {
                    if let Tok::Int(n) = self.bump() {
                        self.output.push_str(&n.to_string());
                    }
                } else {
                    self.format_ident();
                }
                continue;
            }
            if self.at_punct("[") {
                // Index
                self.bump();
                self.output.push('[');
                self.format_expr();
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

    fn format_primary(&mut self) {
        let tok = self.peek().clone();
        match tok {
            Tok::Int(n) => {
                self.bump();
                self.output.push_str(&n.to_string());
            }
            Tok::Float(n) => {
                self.bump();
                self.output.push_str(&n.to_string());
            }
            Tok::Str(s) => {
                self.bump();
                self.output.push_str(&format!("{:?}", s));
            }
            Tok::Char(_) => {
                self.bump();
                self.output.push('\'');
                self.output.push('c');
                self.output.push('\'');
            }
            Tok::Ident(s) if s == "true" || s == "false" => {
                self.bump();
                self.output.push_str(&s);
            }
            Tok::Ident(_) => {
                self.format_ident();
            }
            Tok::Punct(p) if p == "(" => {
                    self.bump();
                    self.output.push('(');
                    self.format_expr();
                    self.expect_punct(")");
            }
            _ => {
                self.emit_current_token();
            }
        }
    }

    fn format_pattern(&mut self) {
        if self.at_punct("_") {
            self.bump();
            self.output.push('_');
            return;
        }
        if self.at_punct("(") {
            self.bump();
            self.output.push('(');
            self.format_pattern();
            self.expect_punct(")");
            return;
        }
        // Literal or variant pattern
        let tok = self.peek().clone();
        match tok {
            Tok::Int(n) => {
                self.bump();
                self.output.push_str(&n.to_string());
            }
            Tok::Str(s) => {
                self.bump();
                self.output.push_str(&format!("{:?}", s));
            }
            Tok::Char(_) => {
                self.bump();
                self.output.push('\'');
                self.output.push('c');
                self.output.push('\'');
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
                        while self.eat_punct(",") {
                            if self.at_punct(")") { break; }
                            self.format_pattern();
                        }
                    }
                    self.expect_punct(")");
                }
            }
        }
    }

    fn format_field_init(&mut self) {
        self.format_ident();
        if self.at_punct(":") {
            self.bump();
            self.space();
            self.format_expr();
        }
        // shorthand: field name is also a variable (already in output)
    }

    fn emit_comment(&mut self) {
        match self.bump() {
            Tok::LineComment(text) => {
                self.output.push_str(&text);
            }
            Tok::BlockComment(text) => {
                self.output.push_str(&text);
            }
            _ => {}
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

    /// Emit the current token as-is (fallback for unrecognized constructs).
    fn emit_current_token(&mut self) {
        match self.bump() {
            Tok::Ident(s) => self.output.push_str(&s),
            Tok::Int(n) => self.output.push_str(&n.to_string()),
            Tok::Float(n) => self.output.push_str(&n.to_string()),
            Tok::Str(s) => self.output.push_str(&format!("{:?}", s)),
            Tok::Char(c) => {
                self.output.push('\'');
                self.output.push(c);
                self.output.push('\'');
            }
            Tok::Punct(s) => self.output.push_str(&s),
            Tok::LineComment(text) => self.output.push_str(&text),
            Tok::BlockComment(text) => self.output.push_str(&text),
            Tok::Eof => {}
        }
    }

    fn expect_ident(&mut self, name: &str) {
        if self.at_ident(name) {
            self.bump();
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

// ---------------------------------------------------------------------------
// CLI
// ---------------------------------------------------------------------------

fn usage() {
    eprintln!(
        "lsfmt 0.1 (L-Sys formatter)\n\
         usage:\n\
           lsfmt <file.ls>              format a file (in-place)\n\
           lsfmt --check <file.ls>     check if file is already formatted\n\
           lsfmt --help"
    );
}

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() || args[0] == "--help" || args[0] == "-h" {
        usage();
        return ExitCode::SUCCESS;
    }

    let check_mode = args[0] == "--check";
    let path = if check_mode {
        args.get(1)
    } else {
        args.get(0)
    };

    let Some(path) = path else {
        usage();
        return ExitCode::from(2);
    };

    let src = match fs::read_to_string(path) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("lsfmt: cannot read {}: {}", path, e);
            return ExitCode::from(2);
        }
    };

    let formatted = format_source(&src);

    if check_mode {
        if formatted == src {
            println!("OK: {} is already formatted", path);
            ExitCode::SUCCESS
        } else {
            println!("NEEDS FORMAT: {}", path);
            ExitCode::from(1)
        }
    } else {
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
        assert!(out.contains("fn main() {"));
        assert!(out.contains("let x = 1 + 2;"));
        assert!(is_idempotent(src));
    }

    #[test]
    fn test_struct() {
        let src = "struct Point { x: Int, y: Int }";
        let out = format_source(src);
        assert!(out.contains("struct Point {"));
        assert!(is_idempotent(src));
    }

    #[test]
    fn test_comments_preserved() {
        let src = "fn main() { // hello\n let x = 1; }";
        let out = format_source(src);
        assert!(out.contains("// hello"));
        assert!(is_idempotent(src));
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
}
#[test]
fn test_debug() {
    let src = "fn main() { let x = 1 + 2; }";
    let tokens = lex(src);
    for (i, t) in tokens.iter().enumerate() {
        eprintln!("{}: {:?}", i, t);
    }
}
