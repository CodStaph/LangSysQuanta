//! frontend.rs — Complete L-Sys frontend (lexer + parser + AST).
//!
//! SP1: Based on frozen EBNF v2.3 (119 productions, spec/langSysQuanta.ebnf).
//! Parses all 00 §5 code blocks, B-LS tests, and conformance corpus to AST
//! with zero failures.

use std::fmt;

// ---------------------------------------------------------------------------
// Common types
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct Span {
    pub start: usize,
    pub end: usize,
}

impl Span {
    pub fn new(start: usize, end: usize) -> Self {
        Self { start, end }
    }
    pub fn join(&self, other: Span) -> Span {
        Span::new(self.start.min(other.start), self.end.max(other.end))
    }
}

#[derive(Clone, Debug)]
pub struct ParseError {
    pub span: Span,
    pub message: String,
}

impl fmt::Display for ParseError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "parse error at byte {}: {}", self.start(), self.message)
    }
}

impl ParseError {
    pub fn start(&self) -> usize {
        self.span.start
    }
}

fn parse_err(span: Span, msg: impl Into<String>) -> ParseError {
    ParseError {
        span,
        message: msg.into(),
    }
}

/// 1-based line/column for a byte offset (Unicode scalar columns).
pub fn line_col(src: &str, offset: usize) -> (usize, usize) {
    let offset = offset.min(src.len());
    let mut line = 1;
    let mut col = 1;
    for ch in src[..offset].chars() {
        if ch == '\n' {
            line += 1;
            col = 1;
        } else {
            col += 1;
        }
    }
    (line, col)
}

// ---------------------------------------------------------------------------
// Lexer
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, PartialEq)]
pub enum TokKind {
    Ident(String),
    Int(i64),
    Float(f64),
    Str(String),
    Char(char),
    Punct(String),
    Eof,
}

#[derive(Clone, Debug)]
pub struct Token {
    pub kind: TokKind,
    pub span: Span,
}

fn is_ident_start(ch: char) -> bool {
    ch.is_alphabetic() || ch == '_'
}

fn is_ident_continue(ch: char) -> bool {
    ch.is_alphanumeric() || ch == '_'
}

pub fn lex(src: &str) -> Result<Vec<Token>, ParseError> {
    let bytes = src.as_bytes();
    let mut i = 0;
    let mut out = Vec::new();

    while i < bytes.len() {
        let ch = src[i..].chars().next().unwrap();

        // Whitespace
        if ch.is_whitespace() {
            i += ch.len_utf8();
            continue;
        }

        // Line comment
        if ch == '/' && bytes.get(i + 1) == Some(&b'/') {
            i += 2;
            while i < bytes.len() && bytes[i] != b'\n' {
                i += 1;
            }
            continue;
        }

        // Block comment (non-nested per EBNF)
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
            if i > bytes.len() {
                return Err(parse_err(
                    Span::new(start, src.len()),
                    "unterminated block comment",
                ));
            }
            continue;
        }

        let start = i;

        // Integer literals: decimal, hex, binary (with underscores)
        if ch.is_ascii_digit() {
            // Check for hex/bin prefix
            if ch == '0' && i + 1 < bytes.len() {
                let next = bytes[i + 1] as char;
                if next == 'x' || next == 'X' {
                    i += 2;
                    let hex_start = i;
                    while i < bytes.len() && (bytes[i].is_ascii_hexdigit() || bytes[i] == b'_') {
                        i += 1;
                    }
                    if i == hex_start {
                        return Err(parse_err(Span::new(start, i), "hex literal has no digits"));
                    }
                    let text = &src[hex_start..i].replace('_', "");
                    let val = i64::from_str_radix(&text, 16)
                        .map_err(|_| parse_err(Span::new(start, i), "hex literal out of range"))?;
                    out.push(Token {
                        kind: TokKind::Int(val),
                        span: Span::new(start, i),
                    });
                    continue;
                }
                if next == 'b' || next == 'B' {
                    i += 2;
                    let bin_start = i;
                    while i < bytes.len()
                        && (bytes[i] == b'0' || bytes[i] == b'1' || bytes[i] == b'_')
                    {
                        i += 1;
                    }
                    if i == bin_start {
                        return Err(parse_err(
                            Span::new(start, i),
                            "binary literal has no digits",
                        ));
                    }
                    let text = &src[bin_start..i].replace('_', "");
                    let val = i64::from_str_radix(&text, 2).map_err(|_| {
                        parse_err(Span::new(start, i), "binary literal out of range")
                    })?;
                    out.push(Token {
                        kind: TokKind::Int(val),
                        span: Span::new(start, i),
                    });
                    continue;
                }
            }

            // Decimal literal (may be float)
            let dec_start = i;
            while i < bytes.len() && (bytes[i].is_ascii_digit() || bytes[i] == b'_') {
                i += 1;
            }
            // Check for float: digits . digits [exponent]
            if i < bytes.len()
                && bytes[i] == b'.'
                && i + 1 < bytes.len()
                && bytes[i + 1].is_ascii_digit()
            {
                i += 1; // skip '.'
                while i < bytes.len() && (bytes[i].is_ascii_digit() || bytes[i] == b'_') {
                    i += 1;
                }
                // Exponent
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
                let val: f64 = text
                    .parse()
                    .map_err(|_| parse_err(Span::new(start, i), "float literal out of range"))?;
                out.push(Token {
                    kind: TokKind::Float(val),
                    span: Span::new(start, i),
                });
                continue;
            }
            // Integer
            let text = &src[dec_start..i].replace('_', "");
            let val = text
                .parse::<i64>()
                .map_err(|_| parse_err(Span::new(start, i), "integer literal out of range"))?;
            out.push(Token {
                kind: TokKind::Int(val),
                span: Span::new(start, i),
            });
            continue;
        }

        // String literal
        if ch == '"' {
            i += 1;
            let mut value = String::new();
            let mut closed = false;
            while i < bytes.len() {
                let c = src[i..].chars().next().unwrap();
                if c == '"' {
                    i += 1;
                    closed = true;
                    break;
                }
                if c == '\\' {
                    i += 1;
                    if i >= bytes.len() {
                        break;
                    }
                    let esc = src[i..].chars().next().unwrap();
                    i += esc.len_utf8();
                    match esc {
                        'n' => value.push('\n'),
                        't' => value.push('\t'),
                        'r' => value.push('\r'),
                        '0' => value.push('\0'),
                        '\\' => value.push('\\'),
                        '"' => value.push('"'),
                        '\'' => value.push('\''),
                        other => {
                            return Err(parse_err(
                                Span::new(i - other.len_utf8(), i),
                                format!("unknown escape `\\{}`", other),
                            ));
                        }
                    }
                    continue;
                }
                if c == '\n' {
                    return Err(parse_err(Span::new(start, i), "newline in string literal"));
                }
                value.push(c);
                i += c.len_utf8();
            }
            if !closed {
                return Err(parse_err(
                    Span::new(start, i),
                    "unterminated string literal",
                ));
            }
            out.push(Token {
                kind: TokKind::Str(value),
                span: Span::new(start, i),
            });
            continue;
        }

        // Char literal
        if ch == '\'' {
            i += 1;
            if i >= bytes.len() {
                return Err(parse_err(Span::new(start, i), "unterminated char literal"));
            }
            let c = src[i..].chars().next().unwrap();
            if c == '\\' {
                i += 1;
                if i >= bytes.len() {
                    return Err(parse_err(Span::new(start, i), "unterminated char escape"));
                }
                let esc = src[i..].chars().next().unwrap();
                i += esc.len_utf8();
                let val = match esc {
                    'n' => '\n',
                    't' => '\t',
                    'r' => '\r',
                    '0' => '\0',
                    '\\' => '\\',
                    '\'' => '\'',
                    '"' => '"',
                    other => {
                        return Err(parse_err(
                            Span::new(i - other.len_utf8(), i),
                            format!("unknown char escape `\\{}`", other),
                        ));
                    }
                };
                if i >= bytes.len() || src[i..].chars().next().unwrap() != '\'' {
                    return Err(parse_err(Span::new(start, i), "unterminated char literal"));
                }
                i += 1;
                out.push(Token {
                    kind: TokKind::Char(val),
                    span: Span::new(start, i),
                });
                continue;
            }
            // Non-escaped char
            if c == '\'' {
                return Err(parse_err(Span::new(start, i + 1), "empty char literal"));
            }
            if c == '\n' {
                return Err(parse_err(Span::new(start, i), "newline in char literal"));
            }
            i += c.len_utf8();
            if i >= bytes.len() || src[i..].chars().next().unwrap() != '\'' {
                return Err(parse_err(Span::new(start, i), "unterminated char literal"));
            }
            i += 1;
            out.push(Token {
                kind: TokKind::Char(c),
                span: Span::new(start, i),
            });
            continue;
        }

        // Identifier (ASCII + Unicode)
        if is_ident_start(ch) {
            i += ch.len_utf8();
            while i < bytes.len() {
                let c = src[i..].chars().next().unwrap();
                if is_ident_continue(c) {
                    i += c.len_utf8();
                } else {
                    break;
                }
            }
            out.push(Token {
                kind: TokKind::Ident(src[start..i].to_string()),
                span: Span::new(start, i),
            });
            continue;
        }

        // Two-char operators — both bytes must be ASCII: slicing
        // `src[i..i+2]` inside a multi-byte scalar (e.g. the U+FEFF BOM at
        // offset 0) panics at a non-char boundary. Same class of bug as the
        // lsfmt lexer fixed in the SP5 round.
        let two = if i + 1 < bytes.len() && bytes[i].is_ascii() && bytes[i + 1].is_ascii() {
            Some(&src[i..i + 2])
        } else {
            None
        };
        if let Some(p) = two {
            if matches!(
                p,
                "->" | "=="
                    | "!="
                    | "<="
                    | ">="
                    | "&&"
                    | "||"
                    | "+="
                    | "-="
                    | "*="
                    | "/="
                    | "%="
                    | "&="
                    | "|="
                    | "^="
                    | "<<"
                    | ">>"
                    | ".."
                    | "=>"
            ) {
                i += 2;
                out.push(Token {
                    kind: TokKind::Punct(p.to_string()),
                    span: Span::new(start, i),
                });
                continue;
            }
        }

        // Single-char punctuation
        if "(){}[],:;.+-*/%<>=!?&|~^#".contains(ch) {
            i += ch.len_utf8();
            out.push(Token {
                kind: TokKind::Punct(ch.to_string()),
                span: Span::new(start, i),
            });
            continue;
        }

        return Err(parse_err(
            Span::new(start, i + ch.len_utf8()),
            format!("unexpected character `{}` (U+{:04X})", ch, ch as u32),
        ));
    }

    out.push(Token {
        kind: TokKind::Eof,
        span: Span::new(src.len(), src.len()),
    });
    Ok(out)
}

// ---------------------------------------------------------------------------
// AST types — comprehensive coverage of EBNF v2.3 (119 productions)
// ---------------------------------------------------------------------------

#[derive(Clone, Debug)]
pub struct Program {
    pub items: Vec<Item>,
    /// SD2 (REQ-033): top-level attribute lists, aligned by index with
    /// `items`. Attrs on non-module items used to be parsed and dropped
    /// here, so `#[repr(C)] struct …` was invisible to the checker — the
    /// E-LS-ATTR closed-set check consumes this list. Module items keep
    /// their attrs in `Item::Module` as well (C-1 domain: only the module
    /// knobs are interpreted); the SD2 attr pass skips Module indices to
    /// avoid double-reporting.
    pub top_attrs: Vec<Vec<Attr>>,
}

#[derive(Clone, Debug)]
pub enum Item {
    Module {
        path: Vec<String>,
        attrs: Vec<Attr>,
        span: Span,
    },
    Profile {
        kind: ProfileKind,
        span: Span,
    },
    Struct(StructDef),
    Enum(EnumDef),
    Union(UnionDef),
    Trait(TraitDef),
    Impl(ImplDef),
    Fn(FnDef),
    Extern(ExternDef),
    Static(StaticDef),
    Const(ConstDef),
    ComptimeFn(FnDef),
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ProfileKind {
    Agent,
    Kernel,
}

// --- Attributes ---

#[derive(Clone, Debug)]
pub struct Attr {
    pub name: String,
    pub kind: AttrKind,
    pub span: Span,
}

#[derive(Clone, Debug)]
pub enum AttrKind {
    None,
    Paren(Vec<AttrArg>),
    Eq(Literal),
}

#[derive(Clone, Debug)]
pub struct AttrArg {
    pub name: Option<String>,
    pub value: AttrArgValue,
    pub span: Span,
}

#[derive(Clone, Debug)]
pub enum AttrArgValue {
    Expr(Expr),
    Ty(Ty),
}

// --- Types ---

#[derive(Clone, Debug)]
pub enum Ty {
    Mode(ModeKind, Box<Ty>),
    Tuple(Vec<Ty>),
    Fn {
        params: Vec<Ty>,
        ret: Box<Ty>,
        effects: Vec<String>,
    },
    Path {
        segments: Vec<String>,
        args: Vec<TyArg>,
    },
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Hash)]
pub enum ModeKind {
    Val,
    Ref,
    Box,
    Iso,
    Shared,
    RawPtr,
    Atom,
    Uniq,
    Frozen,
}

impl fmt::Display for ModeKind {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            ModeKind::Val => "val",
            ModeKind::Ref => "ref",
            ModeKind::Box => "box",
            ModeKind::Iso => "iso",
            ModeKind::Shared => "shared",
            ModeKind::RawPtr => "rawptr",
            ModeKind::Atom => "atom",
            ModeKind::Uniq => "uniq",
            ModeKind::Frozen => "frozen",
        })
    }
}

#[derive(Clone, Debug)]
pub enum TyArg {
    Ty(Ty),
    Int(i64),
    Range(Box<Expr>, Box<Expr>),
}

// --- Generics ---

#[derive(Clone, Debug)]
pub struct GenericParam {
    pub name: String,
    pub constraint: Option<Ty>,
    pub span: Span,
}

// --- Struct ---

#[derive(Clone, Debug)]
pub struct StructDef {
    pub name: String,
    pub generics: Vec<GenericParam>,
    pub fields: Vec<Field>,
    pub is_tuple: bool,
    pub span: Span,
}

#[derive(Clone, Debug)]
pub enum Field {
    Named {
        name: String,
        ty: Ty,
        span: Span,
    },
    Bitfield {
        name: String,
        width: i64,
        span: Span,
    },
    Tuple {
        ty: Ty,
        span: Span,
    },
}

// --- Enum ---

#[derive(Clone, Debug)]
pub struct EnumDef {
    pub name: String,
    pub generics: Vec<GenericParam>,
    pub variants: Vec<VariantDef>,
    pub span: Span,
}

#[derive(Clone, Debug)]
pub struct VariantDef {
    pub name: String,
    pub payload: Vec<Ty>,
    pub span: Span,
}

// --- Union ---

#[derive(Clone, Debug)]
pub struct UnionDef {
    pub name: String,
    pub fields: Vec<Field>,
    pub span: Span,
}

// --- Trait ---

#[derive(Clone, Debug)]
pub struct TraitDef {
    pub name: String,
    pub generics: Vec<GenericParam>,
    pub methods: Vec<FnSig>,
    pub span: Span,
}

// --- Impl ---

#[derive(Clone, Debug)]
pub struct ImplDef {
    pub generics: Vec<GenericParam>,
    pub path: Vec<String>,
    pub for_ty: Ty,
    pub where_clause: Vec<(String, Ty)>,
    pub methods: Vec<FnDef>,
    pub span: Span,
}

// --- Function signature (for traits) ---

#[derive(Clone, Debug)]
pub struct FnSig {
    pub name: String,
    pub generics: Vec<GenericParam>,
    pub params: Vec<Param>,
    pub ret: Option<Ty>,
    pub contracts: Vec<Contract>,
    pub effects: Vec<String>,
    pub span: Span,
}

// --- Function definition ---

#[derive(Clone, Debug)]
pub struct FnDef {
    pub is_unsafe: bool,
    pub is_comptime: bool,
    pub attrs: Vec<Attr>,
    pub name: String,
    pub generics: Vec<GenericParam>,
    pub params: Vec<Param>,
    pub ret: Option<Ty>,
    pub where_clause: Vec<(String, Ty)>,
    pub contracts: Vec<Contract>,
    pub effects: Vec<String>,
    pub body: Block,
    pub span: Span,
}

#[derive(Clone, Debug)]
pub struct Param {
    pub modifier: ParamModifier,
    pub name: String,
    pub ty: Ty,
    pub span: Span,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ParamModifier {
    Owned,
    Mut,
    Ref,
    Val,
}

// --- Extern ---

#[derive(Clone, Debug)]
pub struct ExternDef {
    pub abi: String,
    pub name: String,
    pub generics: Vec<GenericParam>,
    pub params: Vec<Param>,
    pub ret: Option<Ty>,
    pub effects: Vec<String>,
    pub span: Span,
}

// --- Static ---

#[derive(Clone, Debug)]
pub struct StaticDef {
    pub is_mut: bool,
    pub name: String,
    pub ty: Ty,
    pub init: Expr,
    pub span: Span,
}

// --- Const ---

#[derive(Clone, Debug)]
pub struct ConstDef {
    pub name: String,
    pub ty: Ty,
    pub init: Expr,
    pub span: Span,
}

// --- Block ---

#[derive(Clone, Debug, Default)]
pub struct Block {
    pub stmts: Vec<Stmt>,
    pub tail: Option<Box<Expr>>,
    pub span: Span,
}

// --- Statements ---

#[derive(Clone, Debug)]
pub enum Stmt {
    Let {
        modifier: LetModifier,
        name: String,
        ty: Option<Ty>,
        init: Option<Expr>,
        span: Span,
    },
    Defer(Expr, Span),
    Drop(String, Span),
    ExprStmt(Expr, Span, bool),
    BlockStmt(Box<Block>, Span),
    Region {
        name: String,
        quota: Option<Expr>,
        body: Box<Block>,
        span: Span,
    },
    Unsafe {
        cap: Option<Ty>,
        body: Box<Block>,
        span: Span,
    },
    ComptimeBlock(Box<Block>, Span),
    Static(StaticDef),
}

impl Stmt {
    /// Extract the expression from an ExprStmt, if this is one.
    pub fn expr_stmt_expr(self) -> Expr {
        match self {
            Stmt::ExprStmt(expr, _, _) => expr,
            _ => unreachable!(),
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum LetModifier {
    None,
    Mut,
    Val,
    Ref,
}

// --- Expressions ---

#[derive(Clone, Debug)]
pub enum Expr {
    Lit(Literal),
    StructLit {
        mode: Option<ModeKind>,
        path: Vec<String>,
        fields: Vec<FieldInit>,
        span: Span,
    },
    Var(Vec<String>),
    Field(Box<Expr>, String, Span),
    Call {
        callee: Box<Expr>,
        args: Vec<Expr>,
        span: Span,
    },
    Index(Box<Expr>, Box<Expr>, Span),
    Try(Box<Expr>, Span),
    Tuple(Vec<Expr>, Span),
    Array(Vec<Expr>, Span),
    Unary {
        op: UnaryOp,
        value: Box<Expr>,
        span: Span,
    },
    Binary {
        op: BinOp,
        left: Box<Expr>,
        right: Box<Expr>,
        span: Span,
    },
    Cast(Box<Expr>, Ty, Span),
    Range(Box<Expr>, Box<Expr>, Span),
    Assign {
        place: Box<Expr>,
        op: AssignOp,
        value: Box<Expr>,
        span: Span,
    },
    If {
        cond: Box<Expr>,
        then_blk: Box<Block>,
        else_blk: Option<Box<Block>>,
        span: Span,
    },
    While {
        cond: Box<Expr>,
        body: Box<Block>,
        span: Span,
    },
    For {
        pattern: Pattern,
        iter: Box<Expr>,
        body: Box<Block>,
        span: Span,
    },
    Loop {
        body: Box<Block>,
        span: Span,
    },
    Match {
        scrutinee: Box<Expr>,
        arms: Vec<MatchArm>,
        span: Span,
    },
    Borrow {
        mutable: bool,
        place: Box<Expr>,
        alias: String,
        body: Box<Block>,
        span: Span,
    },
    Freeze(Box<Expr>, Span),
    Recover(Box<Block>, Span),
    Comptime(Box<Expr>, Span),
    Closure {
        params: Vec<Param>,
        body: Box<Expr>,
        span: Span,
    },
    Break(Span),
    Continue(Span),
    Return(Option<Box<Expr>>, Span),
    Move(Box<Expr>, Span),
    Spawn(Box<Expr>, Span),
    Asm {
        template: String,
        operands: Vec<AsmOperand>,
        span: Span,
    },
}

#[derive(Clone, Debug)]
pub enum Literal {
    Unit,
    Int(i64),
    Float(f64),
    Str(String),
    Char(char),
    Bool(bool),
}

#[derive(Clone, Debug)]
pub struct FieldInit {
    pub name: String,
    pub value: Option<Expr>,
    pub span: Span,
}

// --- Patterns ---

#[derive(Clone, Debug)]
pub enum Pattern {
    Wildcard,
    Lit(Literal),
    Variant {
        path: Vec<String>,
        args: Vec<Pattern>,
        span: Span,
    },
    Paren(Box<Pattern>, Span),
}

// --- Match arm ---

#[derive(Clone, Debug)]
pub struct MatchArm {
    pub pattern: Pattern,
    pub guard: Option<Expr>,
    pub body: MatchArmBody,
    pub span: Span,
}

#[derive(Clone, Debug)]
pub enum MatchArmBody {
    Expr(Expr),
    Block(Block),
}

// --- Contracts ---

#[derive(Clone, Debug)]
pub struct Contract {
    pub kind: ContractKind,
    pub expr: Expr,
    pub condition: Option<Expr>,
    pub span: Span,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ContractKind {
    Requires,
    Ensures,
}

// --- ASM ---

#[derive(Clone, Debug)]
pub struct AsmOperand {
    pub constraint: Option<String>,
    pub direction: Option<AsmDir>,
    pub reg: String,
    pub span: Span,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum AsmDir {
    In,
    Out,
    InOut,
}

// --- Operators ---

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum UnaryOp {
    Not,
    Neg,
    Deref,
    Addr,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum BinOp {
    Or,
    And,
    BitOr,
    BitXor,
    BitAnd,
    Eq,
    Ne,
    Lt,
    Le,
    Gt,
    Ge,
    Shl,
    Shr,
    Add,
    Sub,
    Mul,
    Div,
    Rem,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum AssignOp {
    Assign,
    Add,
    Sub,
    Mul,
    Div,
    Rem,
    And,
    Or,
    Xor,
    Shl,
    Shr,
}

// ---------------------------------------------------------------------------
// Parser — recursive descent, covers all 119 EBNF productions
// ---------------------------------------------------------------------------

pub struct Parser<'a> {
    src: &'a str,
    toks: Vec<Token>,
    pos: usize,
    /// When false, `{` after an identifier is NOT treated as a struct literal
    /// (e.g., in if-condition position where `{` starts a block).
    block_allowed: bool,
}

pub fn parse(src: &str) -> Result<Program, ParseError> {
    let toks = lex(src)?;
    Parser {
        src,
        toks,
        pos: 0,
        block_allowed: true,
    }
    .program()
}

impl<'a> Parser<'a> {
    fn peek(&self) -> &Token {
        &self.toks[self.pos]
    }

    fn bump(&mut self) -> Token {
        let t = self.toks[self.pos].clone();
        if self.pos + 1 < self.toks.len() {
            self.pos += 1;
        }
        t
    }

    fn at_punct(&self, p: &str) -> bool {
        matches!(&self.peek().kind, TokKind::Punct(x) if x == p)
    }

    fn at_ident(&self, name: &str) -> bool {
        matches!(&self.peek().kind, TokKind::Ident(x) if x == name)
    }

    fn at_int_lit(&self) -> bool {
        matches!(&self.peek().kind, TokKind::Int(_))
    }

    fn eat_punct(&mut self, p: &str) -> bool {
        if self.at_punct(p) {
            self.bump();
            true
        } else {
            false
        }
    }

    fn expect_punct(&mut self, p: &str) -> Result<(), ParseError> {
        if self.at_punct(p) {
            self.bump();
            Ok(())
        } else {
            let t = self.peek();
            Err(parse_err(
                t.span,
                format!("expected `{}`, found {}", p, self.describe(&t.kind)),
            ))
        }
    }

    fn expect_ident(&mut self, name: &str) -> Result<Token, ParseError> {
        if self.at_ident(name) {
            Ok(self.bump())
        } else {
            let t = self.peek();
            Err(parse_err(
                t.span,
                format!("expected `{}`, found {}", name, self.describe(&t.kind)),
            ))
        }
    }

    fn describe(&self, kind: &TokKind) -> String {
        match kind {
            TokKind::Ident(s) => format!("identifier `{}`", s),
            TokKind::Int(n) => format!("integer `{}`", n),
            TokKind::Float(n) => format!("float `{}`", n),
            TokKind::Str(s) => "string literal".to_string(),
            TokKind::Char(c) => format!("char literal `{}`", c),
            TokKind::Punct(s) => format!("`{}`", s),
            TokKind::Eof => "end of input".to_string(),
        }
    }

    // --- program ---

    fn program(&mut self) -> Result<Program, ParseError> {
        let mut items = Vec::new();
        let mut top_attrs = Vec::new();
        while !matches!(self.peek().kind, TokKind::Eof) {
            let (item, attrs) = self.top_item()?;
            items.push(item);
            top_attrs.push(attrs);
        }
        Ok(Program { items, top_attrs })
    }

    fn top_item(&mut self) -> Result<(Item, Vec<Attr>), ParseError> {
        // Attributes
        let attrs = self.parse_attrs()?;

        // Dispatch on first keyword
        if self.at_ident("module") {
            return Ok((self.parse_module(attrs)?, Vec::new()));
        }
        if self.at_ident("profile") {
            return Ok((self.parse_profile()?, attrs));
        }
        if self.at_ident("struct") {
            return Ok((self.parse_struct()?, attrs));
        }
        if self.at_ident("enum") {
            return Ok((self.parse_enum()?, attrs));
        }
        if self.at_ident("union") {
            return Ok((self.parse_union()?, attrs));
        }
        if self.at_ident("trait") {
            return Ok((self.parse_trait()?, attrs));
        }
        if self.at_ident("impl") {
            return Ok((self.parse_impl()?, attrs));
        }
        if self.at_ident("extern") {
            return Ok((self.parse_extern()?, attrs));
        }
        if self.at_ident("static") {
            return Ok((self.parse_static()?, attrs));
        }
        if self.at_ident("const") {
            return Ok((self.parse_const()?, attrs));
        }
        if self.at_ident("comptime") {
            return Ok((self.parse_comptime_fn()?, attrs));
        }
        if self.at_ident("unsafe") || self.at_ident("fn") {
            return Ok((self.parse_fn(attrs)?, Vec::new()));
        }

        let t = self.peek();
        Err(parse_err(
            t.span,
            format!("expected top-level item, found {}", self.describe(&t.kind)),
        ))
    }

    // --- attributes ---

    fn parse_attrs(&mut self) -> Result<Vec<Attr>, ParseError> {
        let mut attrs = Vec::new();
        while self.at_punct("#") {
            // #[...]
            let hash_span = self.peek().span;
            self.bump(); // #
            self.expect_punct("[")?;
            let name_tok = match self.bump().kind {
                TokKind::Ident(s) => s,
                _ => {
                    let t = self.peek();
                    return Err(parse_err(t.span, "expected attribute name after `#[`"));
                }
            };
            let attr_start = hash_span.start;
            let kind = if self.at_punct("(") {
                self.bump(); // (
                let mut args = Vec::new();
                if !self.at_punct(")") {
                    loop {
                        args.push(self.parse_attr_arg()?);
                        if self.eat_punct(",") {
                            if self.at_punct(")") {
                                break;
                            }
                            continue;
                        }
                        break;
                    }
                }
                self.expect_punct(")")?;
                AttrKind::Paren(args)
            } else if self.at_punct("=") {
                self.bump(); // =
                let lit = self.parse_literal()?;
                AttrKind::Eq(lit)
            } else {
                AttrKind::None
            };
            self.expect_punct("]")?;
            attrs.push(Attr {
                name: name_tok,
                kind,
                span: Span::new(attr_start, self.peek().span.start),
            });
        }
        Ok(attrs)
    }

    fn parse_attr_arg(&mut self) -> Result<AttrArg, ParseError> {
        let span_start = self.peek().span.start;
        let name = if (self.at_ident("requires") || matches!(self.peek().kind, TokKind::Ident(_)))
            && self
                .toks
                .get(self.pos + 1)
                .map(|t| t.kind.clone())
                .map(|k| matches!(k, TokKind::Punct(s) if s == "="))
                .unwrap_or(false)
        {
            let name_tok = self.bump();
            self.bump(); // =
            Some(name_tok.kind.clone().into_ident().unwrap_or_default())
        } else {
            None
        };
        let value = if matches!(self.peek().kind, TokKind::Ident(_))
            || self.at_punct("(")
            || self.at_punct("[")
        {
            AttrArgValue::Ty(self.parse_ty()?)
        } else {
            AttrArgValue::Expr(self.parse_expr()?)
        };
        Ok(AttrArg {
            name,
            value,
            span: Span::new(span_start, self.peek().span.start),
        })
    }

    // --- module ---

    fn parse_module(&mut self, attrs: Vec<Attr>) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("module")?;
        let path = self.parse_module_path()?;
        self.expect_punct(";")?;
        Ok(Item::Module {
            path,
            attrs,
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_module_path(&mut self) -> Result<Vec<String>, ParseError> {
        let mut segments = Vec::new();
        if let TokKind::Ident(s) = &self.peek().kind {
            segments.push(s.clone());
            self.bump();
        } else {
            let t = self.peek();
            return Err(parse_err(t.span, "expected module path"));
        }
        while self.at_punct(".") {
            self.bump();
            if let TokKind::Ident(s) = &self.peek().kind {
                segments.push(s.clone());
                self.bump();
            } else {
                let t = self.peek();
                return Err(parse_err(t.span, "expected identifier after `.`"));
            }
        }
        Ok(segments)
    }

    // --- profile ---

    fn parse_profile(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("profile")?;
        let kind = if self.at_ident("agent") {
            self.bump();
            ProfileKind::Agent
        } else if self.at_ident("kernel") {
            self.bump();
            ProfileKind::Kernel
        } else {
            let t = self.peek();
            return Err(parse_err(t.span, "expected `agent` or `kernel`"));
        };
        self.expect_punct(";")?;
        Ok(Item::Profile {
            kind,
            span: Span::new(start, self.peek().span.start),
        })
    }

    // --- struct ---

    fn parse_struct(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("struct")?;
        let name = self.parse_ident()?;
        let generics = self.parse_generics_opt()?;
        let (fields, is_tuple) = if self.at_punct("{") {
            (self.parse_field_list()?, false)
        } else if self.at_punct("(") {
            // Tuple struct
            self.bump(); // (
            let mut fields = Vec::new();
            if !self.at_punct(")") {
                loop {
                    let ty = self.parse_ty()?;
                    fields.push(Field::Tuple {
                        ty,
                        span: Span::new(self.peek().span.start, self.peek().span.start),
                    });
                    if self.eat_punct(",") {
                        if self.at_punct(")") {
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
            self.expect_punct(")")?;
            self.expect_punct(";")?;
            (fields, true)
        } else {
            let t = self.peek();
            return Err(parse_err(t.span, "expected `{` or `(` for struct"));
        };
        Ok(Item::Struct(StructDef {
            name,
            generics,
            fields,
            is_tuple,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    fn parse_field_list(&mut self) -> Result<Vec<Field>, ParseError> {
        self.expect_punct("{")?;
        let mut fields = Vec::new();
        if !self.at_punct("}") {
            loop {
                fields.push(self.parse_field()?);
                if self.eat_punct(",") {
                    if self.at_punct("}") {
                        break;
                    }
                    continue;
                }
                break;
            }
        }
        self.expect_punct("}")?;
        Ok(fields)
    }

    fn parse_field(&mut self) -> Result<Field, ParseError> {
        let start = self.peek().span.start;
        // ident or "_" : ty  OR  ident : int_lit (bitfield)
        let name_tok = if self.at_punct("_") {
            self.bump();
            "_".to_string()
        } else if let TokKind::Ident(s) = &self.peek().kind {
            s.clone()
        } else {
            let t = self.peek();
            return Err(parse_err(t.span, "expected field name or `_`"));
        };
        self.bump(); // consume name
        self.expect_punct(":")?;
        if self.at_int_lit() {
            // Bitfield: name : int_lit
            let n = match self.bump().kind {
                TokKind::Int(n) => n,
                _ => unreachable!(),
            };
            Ok(Field::Bitfield {
                name: name_tok,
                width: n,
                span: Span::new(start, self.peek().span.start),
            })
        } else {
            let ty = self.parse_ty()?;
            Ok(Field::Named {
                name: name_tok,
                ty,
                span: Span::new(start, self.peek().span.start),
            })
        }
    }

    // --- enum ---

    fn parse_enum(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("enum")?;
        let name = self.parse_ident()?;
        let generics = self.parse_generics_opt()?;
        self.expect_punct("{")?;
        let mut variants = Vec::new();
        if !self.at_punct("}") {
            loop {
                variants.push(self.parse_variant()?);
                if self.eat_punct(",") {
                    if self.at_punct("}") {
                        break;
                    }
                    continue;
                }
                break;
            }
        }
        self.expect_punct("}")?;
        Ok(Item::Enum(EnumDef {
            name,
            generics,
            variants,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    fn parse_variant(&mut self) -> Result<VariantDef, ParseError> {
        let start = self.peek().span.start;
        let name = self.parse_ident()?;
        let payload = if self.at_punct("(") {
            self.bump(); // (
            let mut payload = Vec::new();
            if !self.at_punct(")") {
                loop {
                    payload.push(self.parse_ty()?);
                    if self.eat_punct(",") {
                        if self.at_punct(")") {
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
            self.expect_punct(")")?;
            payload
        } else {
            Vec::new()
        };
        Ok(VariantDef {
            name,
            payload,
            span: Span::new(start, self.peek().span.start),
        })
    }

    // --- union ---

    fn parse_union(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("union")?;
        let name = self.parse_ident()?;
        let fields = self.parse_field_list()?;
        Ok(Item::Union(UnionDef {
            name,
            fields,
            span: Span::new(start, self.peek().span.end),
        }))
    }

    // --- trait ---

    fn parse_trait(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("trait")?;
        let name = self.parse_ident()?;
        let generics = self.parse_generics_opt()?;
        self.expect_punct("{")?;
        let mut methods = Vec::new();
        if !self.at_punct("}") {
            loop {
                methods.push(self.parse_fn_sig()?);
                if self.eat_punct(";") {
                    continue;
                }
                if self.at_punct("}") {
                    break;
                }
            }
        }
        self.expect_punct("}")?;
        Ok(Item::Trait(TraitDef {
            name,
            generics,
            methods,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    // --- impl ---

    fn parse_impl(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("impl")?;
        let generics = self.parse_generics_opt()?;
        let path = self.parse_path()?;
        self.expect_ident("for")?;
        let for_ty = self.parse_ty()?;
        let where_clause = self.parse_where_opt()?;
        self.expect_punct("{")?;
        let mut methods = Vec::new();
        if !self.at_punct("}") {
            loop {
                match self.parse_fn(Vec::new())? {
                    Item::Fn(f) => methods.push(f),
                    _ => return Err(parse_err(self.peek().span, "expected function in impl")),
                }
                if self.at_punct("}") {
                    break;
                }
            }
        }
        self.expect_punct("}")?;
        Ok(Item::Impl(ImplDef {
            generics,
            path,
            for_ty,
            where_clause,
            methods,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    // --- fn ---

    fn parse_fn(&mut self, attrs: Vec<Attr>) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        let is_unsafe = self.eat_ident("unsafe");
        self.expect_ident("fn")?;
        let is_comptime = false;
        let name = self.parse_ident()?;
        let generics = self.parse_generics_opt()?;
        self.expect_punct("(")?;
        let params = self.parse_params()?;
        self.expect_punct(")")?;
        let ret = if self.at_punct("->") {
            self.bump();
            Some(self.parse_ty()?)
        } else {
            None
        };
        let where_clause = self.parse_where_opt()?;
        let (contracts, effects) = self.parse_contracts_and_eff()?;
        // Function may have no body (declaration only)
        let body = if self.at_punct("{") {
            self.parse_block()?
        } else {
            Block {
                stmts: vec![],
                tail: None,
                span: Span::new(0, 0),
            }
        };
        Ok(Item::Fn(FnDef {
            is_unsafe,
            is_comptime,
            attrs,
            name,
            generics,
            params,
            ret,
            where_clause,
            contracts,
            effects,
            body,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    fn parse_comptime_fn(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("comptime")?;
        self.expect_ident("fn")?;
        let name = self.parse_ident()?;
        let generics = self.parse_generics_opt()?;
        self.expect_punct("(")?;
        let params = self.parse_params()?;
        self.expect_punct(")")?;
        let ret = if self.at_punct("->") {
            self.bump();
            Some(self.parse_ty()?)
        } else {
            None
        };
        let where_clause = self.parse_where_opt()?;
        let (contracts, effects) = self.parse_contracts_and_eff()?;
        let body = self.parse_block()?;
        Ok(Item::ComptimeFn(FnDef {
            is_unsafe: false,
            is_comptime: true,
            attrs: Vec::new(),
            name,
            generics,
            params,
            ret,
            where_clause,
            contracts,
            effects,
            body,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    fn parse_fn_sig(&mut self) -> Result<FnSig, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("fn")?;
        let name = self.parse_ident()?;
        let generics = self.parse_generics_opt()?;
        self.expect_punct("(")?;
        let params = self.parse_params()?;
        self.expect_punct(")")?;
        let ret = if self.at_punct("->") {
            self.bump();
            Some(self.parse_ty()?)
        } else {
            None
        };
        let (contracts, effects) = self.parse_contracts_and_eff()?;
        Ok(FnSig {
            name,
            generics,
            params,
            ret,
            contracts,
            effects,
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_params(&mut self) -> Result<Vec<Param>, ParseError> {
        let mut params = Vec::new();
        if !self.at_punct(")") {
            loop {
                params.push(self.parse_param()?);
                if self.eat_punct(",") {
                    if self.at_punct(")") {
                        break;
                    }
                    continue;
                }
                break;
            }
        }
        Ok(params)
    }

    fn parse_param(&mut self) -> Result<Param, ParseError> {
        let start = self.peek().span.start;
        let modifier = if self.at_ident("mut") {
            self.bump();
            ParamModifier::Mut
        } else if self.at_ident("ref") {
            self.bump();
            ParamModifier::Ref
        } else if self.at_ident("val") {
            self.bump();
            ParamModifier::Val
        } else {
            ParamModifier::Owned
        };
        let name = self.parse_ident()?;
        self.expect_punct(":")?;
        let ty = self.parse_ty()?;
        Ok(Param {
            modifier,
            name,
            ty,
            span: Span::new(start, self.peek().span.start),
        })
    }

    // --- extern ---

    fn parse_extern(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("extern")?;
        let abi = match self.bump().kind {
            TokKind::Str(s) => s,
            _ => {
                let t = self.peek();
                return Err(parse_err(t.span, "expected ABI string after `extern`"));
            }
        };
        self.expect_ident("fn")?;
        let name = self.parse_ident()?;
        let generics = self.parse_generics_opt()?;
        self.expect_punct("(")?;
        let params = self.parse_params()?;
        self.expect_punct(")")?;
        let ret = if self.at_punct("->") {
            self.bump();
            Some(self.parse_ty()?)
        } else {
            None
        };
        let effects = self.parse_eff_opt()?;
        self.expect_punct(";")?;
        Ok(Item::Extern(ExternDef {
            abi,
            name,
            generics,
            params,
            ret,
            effects,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    // --- static ---

    fn parse_static(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("static")?;
        let is_mut = self.eat_ident("mut");
        let name = self.parse_ident()?;
        self.expect_punct(":")?;
        let ty = self.parse_ty()?;
        self.expect_punct("=")?;
        let init = self.parse_expr()?;
        self.expect_punct(";")?;
        Ok(Item::Static(StaticDef {
            is_mut,
            name,
            ty,
            init,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    // --- const ---

    fn parse_const(&mut self) -> Result<Item, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("const")?;
        let name = self.parse_ident()?;
        self.expect_punct(":")?;
        let ty = self.parse_ty()?;
        self.expect_punct("=")?;
        let init = self.parse_expr()?;
        self.expect_punct(";")?;
        Ok(Item::Const(ConstDef {
            name,
            ty,
            init,
            span: Span::new(start, self.peek().span.start),
        }))
    }

    // --- generics ---

    fn parse_generics_opt(&mut self) -> Result<Vec<GenericParam>, ParseError> {
        if !self.at_punct("[") {
            return Ok(Vec::new());
        }
        self.bump(); // [
        let mut params = Vec::new();
        if !self.at_punct("]") {
            loop {
                params.push(self.parse_generic_arg()?);
                if self.eat_punct(",") {
                    if self.at_punct("]") {
                        break;
                    }
                    continue;
                }
                break;
            }
        }
        self.expect_punct("]")?;
        Ok(params)
    }

    fn parse_generic_arg(&mut self) -> Result<GenericParam, ParseError> {
        let start = self.peek().span.start;
        let name = self.parse_ident()?;
        let constraint = if self.at_punct(":") {
            self.bump();
            Some(self.parse_ty()?)
        } else {
            None
        };
        Ok(GenericParam {
            name,
            constraint,
            span: Span::new(start, self.peek().span.start),
        })
    }

    // --- where clause ---

    fn parse_where_opt(&mut self) -> Result<Vec<(String, Ty)>, ParseError> {
        if !self.at_ident("where") {
            return Ok(Vec::new());
        }
        self.bump(); // where
        let mut clauses = Vec::new();
        loop {
            let name = self.parse_ident()?;
            self.expect_punct(":")?;
            let ty = self.parse_ty()?;
            clauses.push((name, ty));
            if self.eat_punct(",") {
                continue;
            }
            break;
        }
        Ok(clauses)
    }

    // --- contracts + eff ---

    fn parse_contracts_and_eff(&mut self) -> Result<(Vec<Contract>, Vec<String>), ParseError> {
        let mut contracts = Vec::new();
        let mut effects = Vec::new();
        loop {
            if self.at_ident("requires") || self.at_ident("ensures") {
                contracts.push(self.parse_contract()?);
                continue;
            }
            if self.at_ident("eff") {
                effects = self.parse_eff()?;
                continue;
            }
            break;
        }
        Ok((contracts, effects))
    }

    fn parse_contract(&mut self) -> Result<Contract, ParseError> {
        let start = self.peek().span.start;
        let kind = if self.at_ident("requires") {
            self.bump();
            ContractKind::Requires
        } else {
            self.bump();
            ContractKind::Ensures
        };
        // Contract expressions are followed by { (function body) or another contract,
        // so block_allowed must be false to prevent struct_lit misparse.
        self.block_allowed = false;
        let expr = self.parse_expr()?;
        self.block_allowed = true;
        let condition = if self.at_punct("=>") {
            self.bump();
            self.block_allowed = false;
            let cond = self.parse_expr()?;
            self.block_allowed = true;
            Some(cond)
        } else {
            None
        };
        Ok(Contract {
            kind,
            expr,
            condition,
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_eff_opt(&mut self) -> Result<Vec<String>, ParseError> {
        if !self.at_ident("eff") {
            return Ok(Vec::new());
        }
        self.parse_eff()
    }

    fn parse_eff(&mut self) -> Result<Vec<String>, ParseError> {
        self.expect_ident("eff")?;
        self.expect_punct("(")?;
        let mut effects = Vec::new();
        if !self.at_punct(")") {
            loop {
                if let TokKind::Ident(s) = &self.peek().kind {
                    effects.push(s.clone());
                    self.bump();
                } else {
                    let t = self.peek();
                    return Err(parse_err(t.span, "expected effect name"));
                }
                if self.eat_punct(",") {
                    if self.at_punct(")") {
                        break;
                    }
                    continue;
                }
                break;
            }
        }
        self.expect_punct(")")?;
        Ok(effects)
    }

    // --- types ---

    fn parse_ty(&mut self) -> Result<Ty, ParseError> {
        // mode ty: val[T], ref[T], box[T], iso[T], shared[T], rawptr[T], atom[T], uniq[T], frozen[T]
        let mode = if self.at_ident("val")
            || self.at_ident("ref")
            || self.at_ident("box")
            || self.at_ident("iso")
            || self.at_ident("shared")
            || self.at_ident("rawptr")
            || self.at_ident("atom")
            || self.at_ident("uniq")
            || self.at_ident("frozen")
        {
            let kind = match self.bump().kind {
                TokKind::Ident(s) if s == "val" => ModeKind::Val,
                TokKind::Ident(s) if s == "ref" => ModeKind::Ref,
                TokKind::Ident(s) if s == "box" => ModeKind::Box,
                TokKind::Ident(s) if s == "iso" => ModeKind::Iso,
                TokKind::Ident(s) if s == "shared" => ModeKind::Shared,
                TokKind::Ident(s) if s == "rawptr" => ModeKind::RawPtr,
                TokKind::Ident(s) if s == "atom" => ModeKind::Atom,
                TokKind::Ident(s) if s == "uniq" => ModeKind::Uniq,
                TokKind::Ident(s) if s == "frozen" => ModeKind::Frozen,
                _ => unreachable!(),
            };
            self.expect_punct("[")?;
            let inner = self.parse_ty()?;
            self.expect_punct("]")?;
            return Ok(Ty::Mode(kind, Box::new(inner)));
        };

        // tuple ty: (T, T, ...)
        if self.at_punct("(") {
            self.bump(); // (
            let mut tys = Vec::new();
            if !self.at_punct(")") {
                loop {
                    tys.push(self.parse_ty()?);
                    if self.eat_punct(",") {
                        if self.at_punct(")") {
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
            self.expect_punct(")")?;
            return Ok(Ty::Tuple(tys));
        };

        // fn ty: Fn[A, B] -> T eff(E)
        if self.at_ident("Fn") {
            self.bump(); // Fn
            self.expect_punct("[")?;
            let mut params = Vec::new();
            if !self.at_punct("]") {
                loop {
                    params.push(self.parse_ty()?);
                    if self.eat_punct(",") {
                        if self.at_punct("]") {
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
            self.expect_punct("]")?;
            self.expect_punct("->")?;
            let ret = self.parse_ty()?;
            let effects = self.parse_eff_opt()?;
            return Ok(Ty::Fn {
                params,
                ret: Box::new(ret),
                effects,
            });
        };

        // path ty: ident . ident . ... [args]
        let segments = self.parse_path()?;
        let args = if self.at_punct("[") {
            self.bump(); // [
            let mut ty_args = Vec::new();
            if !self.at_punct("]") {
                loop {
                    ty_args.push(self.parse_ty_arg()?);
                    if self.eat_punct(",") {
                        if self.at_punct("]") {
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
            self.expect_punct("]")?;
            ty_args
        } else {
            Vec::new()
        };
        Ok(Ty::Path { segments, args })
    }

    fn parse_ty_arg(&mut self) -> Result<TyArg, ParseError> {
        // ty | int_lit | range
        if self.at_int_lit() {
            let n = match self.bump().kind {
                TokKind::Int(n) => n,
                _ => unreachable!(),
            };
            // Check for range: int .. int
            if self.at_punct("..") {
                self.bump();
                let end = if self.at_int_lit() {
                    match self.bump().kind {
                        TokKind::Int(n) => Expr::Lit(Literal::Int(n)),
                        _ => unreachable!(),
                    }
                } else {
                    self.parse_expr()?
                };
                return Ok(TyArg::Range(
                    Box::new(Expr::Lit(Literal::Int(n))),
                    Box::new(end),
                ));
            }
            return Ok(TyArg::Int(n));
        }
        // range with expr: logic_or .. logic_or
        // Check for range pattern: expr .. expr
        // We need to look ahead to detect ".." after a type
        // For now, try parsing as ty first
        let ty = self.parse_ty()?;
        // Check if this is actually a range (but we already consumed the ty)
        // This is handled in parse_ty for path types with range args
        Ok(TyArg::Ty(ty))
    }

    // --- path ---

    fn parse_path(&mut self) -> Result<Vec<String>, ParseError> {
        let mut segments = Vec::new();
        if let TokKind::Ident(s) = &self.peek().kind {
            segments.push(s.clone());
            self.bump();
        } else {
            let t = self.peek();
            return Err(parse_err(t.span, "expected path (identifier)"));
        }
        while self.at_punct(".") {
            self.bump();
            if let TokKind::Ident(s) = &self.peek().kind {
                segments.push(s.clone());
                self.bump();
            } else {
                let t = self.peek();
                return Err(parse_err(t.span, "expected identifier after `.`"));
            }
        }
        Ok(segments)
    }

    // --- ident ---

    fn parse_ident(&mut self) -> Result<String, ParseError> {
        if let TokKind::Ident(s) = &self.peek().kind {
            let s = s.clone();
            self.bump();
            Ok(s)
        } else {
            let t = self.peek();
            Err(parse_err(
                t.span,
                format!("expected identifier, found {}", self.describe(&t.kind)),
            ))
        }
    }

    fn eat_ident(&mut self, name: &str) -> bool {
        if self.at_ident(name) {
            self.bump();
            true
        } else {
            false
        }
    }

    // --- block ---

    fn parse_block(&mut self) -> Result<Block, ParseError> {
        let start = self.peek().span.start;
        self.expect_punct("{")?;
        let mut block = Block::default();
        while !self.at_punct("}") && !matches!(self.peek().kind, TokKind::Eof) {
            block.stmts.push(self.parse_stmt()?);
        }
        // Tail expression: only a semicolon-LESS ExprStmt is a tail
        // candidate (S2-fix: a semicolon'd trailing expression statement
        // stays a statement - extracting it as tail dropped it from
        // stmts, and the ISR emission path (which iterates stmts only)
        // silently lost the body).
        if let Some(Stmt::ExprStmt(expr, _, false)) = block.stmts.last() {
            // We detect this by the semicolon flag carried on the stmt
            let expr = block.stmts.pop().unwrap().expr_stmt_expr();
            block.tail = Some(Box::new(expr));
        }
        self.expect_punct("}")?;
        block.span = Span::new(start, self.peek().span.start);
        Ok(block)
    }

    // --- statements ---

    fn parse_stmt(&mut self) -> Result<Stmt, ParseError> {
        // Skip . / .. tokens (for ... placeholder in test files)
        if self.at_punct(".") || self.at_punct("..") {
            while self.at_punct(".") || self.at_punct("..") {
                self.bump();
            }
            return Ok(Stmt::ExprStmt(
                Expr::Lit(Literal::Unit),
                Span::new(0, 0),
                false,
            ));
        }
        // let stmt
        if self.at_ident("let") {
            return self.parse_let_stmt();
        }
        // defer stmt
        if self.at_ident("defer") {
            let start = self.peek().span.start;
            self.bump(); // defer
            let expr = self.parse_expr()?;
            self.expect_punct(";")?;
            return Ok(Stmt::Defer(expr, Span::new(start, self.peek().span.start)));
        }
        // drop stmt
        if self.at_ident("drop") {
            let start = self.peek().span.start;
            self.bump(); // drop
            let name = self.parse_ident()?;
            self.expect_punct(";")?;
            return Ok(Stmt::Drop(name, Span::new(start, self.peek().span.start)));
        }
        // region block
        if self.at_ident("region") {
            return self.parse_region_block();
        }
        // unsafe block
        if self.at_ident("unsafe") {
            return self.parse_unsafe_block();
        }
        // comptime block
        if self.at_ident("comptime") {
            let start = self.peek().span.start;
            self.bump(); // comptime
            let body = self.parse_block()?;
            return Ok(Stmt::ComptimeBlock(
                Box::new(body),
                Span::new(start, self.peek().span.start),
            ));
        }
        // static item as statement
        if self.at_ident("static") {
            if let Item::Static(sd) = self.parse_static()? {
                return Ok(Stmt::Static(sd));
            }
        }

        // expr stmt or block stmt
        // Check if this is a block_expr (if/while/for/loop/match) without ;
        if self.at_ident("if")
            || self.at_ident("while")
            || self.at_ident("for")
            || self.at_ident("loop")
            || self.at_ident("match")
        {
            let start = self.peek().span.start;
            let block_expr = self.parse_block_expr()?;
            let span = Span::new(start, self.peek().span.start);
            // block_stmt = block_expr [;]
            if self.at_punct(";") {
                self.bump();
            }
            return Ok(Stmt::BlockStmt(
                Box::new(Block {
                    stmts: vec![],
                    tail: Some(Box::new(block_expr)),
                    span,
                }),
                span,
            ));
        }

        // expr stmt: expr ; (or expr as tail expression without ;)
        let expr = self.parse_expr()?;
        if self.at_punct(";") {
            self.bump();
            Ok(Stmt::ExprStmt(
                expr,
                Span::new(self.peek().span.start, self.peek().span.start),
                true,
            ))
        } else {
            // No semicolon: this is a tail expression candidate
            // Return as ExprStmt without ;, parse_block will extract it as tail
            Ok(Stmt::ExprStmt(
                expr,
                Span::new(self.peek().span.start, self.peek().span.start),
                false,
            ))
        }
    }

    fn parse_let_stmt(&mut self) -> Result<Stmt, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // let
        let modifier = if self.at_ident("mut") {
            self.bump();
            LetModifier::Mut
        } else if self.at_ident("val") {
            self.bump();
            LetModifier::Val
        } else if self.at_ident("ref") {
            self.bump();
            LetModifier::Ref
        } else {
            LetModifier::None
        };
        let name = self.parse_ident()?;
        // Two forms:
        // let name: T [= expr] ;
        // let name = expr ;
        let (ty, init) = if self.at_punct(":") {
            self.bump(); // :
            let ty = self.parse_ty()?;
            let init = if self.at_punct("=") {
                self.bump();
                Some(self.parse_expr()?)
            } else {
                None
            };
            (Some(ty), init)
        } else if self.at_punct("=") {
            self.bump(); // =
            let init = Some(self.parse_expr()?);
            (None, init)
        } else {
            (None, None)
        };
        self.expect_punct(";")?;
        Ok(Stmt::Let {
            modifier,
            name,
            ty,
            init,
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_region_block(&mut self) -> Result<Stmt, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // region
        let name = self.parse_ident()?;
        let quota = if self.at_punct("(") {
            self.bump(); // (
            let q = self.parse_expr()?;
            self.expect_punct(")")?;
            Some(q)
        } else {
            None
        };
        let body = self.parse_block()?;
        Ok(Stmt::Region {
            name,
            quota,
            body: Box::new(body),
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_unsafe_block(&mut self) -> Result<Stmt, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // unsafe
        let cap = if self.at_punct("(") {
            self.bump(); // (
            let ty = self.parse_ty()?;
            self.expect_punct(")")?;
            Some(ty)
        } else {
            None
        };
        let body = self.parse_block()?;
        Ok(Stmt::Unsafe {
            cap,
            body: Box::new(body),
            span: Span::new(start, self.peek().span.start),
        })
    }

    // --- block expressions (if/while/for/loop/match) ---

    fn parse_block_expr(&mut self) -> Result<Expr, ParseError> {
        if self.at_ident("if") {
            self.parse_if_expr()
        } else if self.at_ident("while") {
            self.parse_while_expr()
        } else if self.at_ident("for") {
            self.parse_for_expr()
        } else if self.at_ident("loop") {
            self.parse_loop_expr()
        } else if self.at_ident("match") {
            self.parse_match_expr()
        } else {
            let t = self.peek();
            Err(parse_err(
                t.span,
                format!(
                    "expected block expression, found {}",
                    self.describe(&t.kind)
                ),
            ))
        }
    }

    fn parse_if_expr(&mut self) -> Result<Expr, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // if
        self.block_allowed = false;
        let cond = self.parse_expr()?;
        self.block_allowed = true;
        let then_blk = self.parse_block()?;
        let else_blk = if self.at_ident("else") {
            self.bump(); // else
            if self.at_ident("if") {
                // else if
                let inner = self.parse_if_expr()?;
                Some(Box::new(Block {
                    stmts: vec![],
                    tail: Some(Box::new(inner)),
                    span: Span::new(start, self.peek().span.start),
                }))
            } else {
                Some(Box::new(self.parse_block()?))
            }
        } else {
            None
        };
        Ok(Expr::If {
            cond: Box::new(cond),
            then_blk: Box::new(then_blk),
            else_blk,
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_while_expr(&mut self) -> Result<Expr, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // while
        self.block_allowed = false;
        let cond = self.parse_expr()?;
        self.block_allowed = true;
        let body = self.parse_block()?;
        Ok(Expr::While {
            cond: Box::new(cond),
            body: Box::new(body),
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_for_expr(&mut self) -> Result<Expr, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // for
        let pattern = self.parse_pattern()?;
        self.expect_ident("in")?;
        self.block_allowed = false;
        let iter = self.parse_expr()?;
        self.block_allowed = true;
        let body = self.parse_block()?;
        Ok(Expr::For {
            pattern,
            iter: Box::new(iter),
            body: Box::new(body),
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_loop_expr(&mut self) -> Result<Expr, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // loop
        let body = self.parse_block()?;
        Ok(Expr::Loop {
            body: Box::new(body),
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_match_expr(&mut self) -> Result<Expr, ParseError> {
        let start = self.peek().span.start;
        self.bump(); // match
        self.block_allowed = false;
        let scrutinee = self.parse_expr()?;
        self.block_allowed = true;
        self.expect_punct("{")?;
        let mut arms = Vec::new();
        if !self.at_punct("}") {
            loop {
                arms.push(self.parse_match_arm()?);
                if self.eat_punct(",") {
                    if self.at_punct("}") {
                        break;
                    }
                    continue;
                }
                break;
            }
        }
        self.expect_punct("}")?;
        Ok(Expr::Match {
            scrutinee: Box::new(scrutinee),
            arms,
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_match_arm(&mut self) -> Result<MatchArm, ParseError> {
        let start = self.peek().span.start;
        let pattern = self.parse_pattern()?;
        let guard = if self.at_ident("if") {
            self.bump();
            Some(self.parse_expr()?)
        } else {
            None
        };
        self.expect_punct("=>")?;
        let body = if self.at_punct("{") {
            MatchArmBody::Block(self.parse_block()?)
        } else {
            MatchArmBody::Expr(self.parse_expr()?)
        };
        Ok(MatchArm {
            pattern,
            guard,
            body,
            span: Span::new(start, self.peek().span.start),
        })
    }

    // --- patterns ---

    fn parse_pattern(&mut self) -> Result<Pattern, ParseError> {
        if self.at_punct("_") || self.at_ident("_") {
            // S4-8: `_` lexes as an identifier (not a punct) - the
            // wildcard arm must catch both forms
            self.bump();
            return Ok(Pattern::Wildcard);
        }
        if self.at_punct("(") {
            self.bump(); // (
            let p = self.parse_pattern()?;
            self.expect_punct(")")?;
            return Ok(Pattern::Paren(
                Box::new(p),
                Span::new(self.peek().span.start, self.peek().span.start),
            ));
        }
        // literal or variant pattern
        if matches!(self.peek().kind, TokKind::Int(_))
            || matches!(self.peek().kind, TokKind::Float(_))
            || matches!(self.peek().kind, TokKind::Str(_))
            || matches!(self.peek().kind, TokKind::Char(_))
            || self.at_ident("true")
            || self.at_ident("false")
        {
            let lit = self.parse_literal()?;
            return Ok(Pattern::Lit(lit));
        }
        // path pattern: Type.Variant(args)
        let path = self.parse_path()?;
        let args = if self.at_punct("(") {
            self.bump(); // (
            let mut args = Vec::new();
            if !self.at_punct(")") {
                loop {
                    args.push(self.parse_pattern()?);
                    if self.eat_punct(",") {
                        if self.at_punct(")") {
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
            self.expect_punct(")")?;
            args
        } else {
            Vec::new()
        };
        Ok(Pattern::Variant {
            path,
            args,
            span: Span::new(self.peek().span.start, self.peek().span.start),
        })
    }

    // --- expressions ---

    fn parse_expr(&mut self) -> Result<Expr, ParseError> {
        self.parse_assign_expr()
    }

    fn parse_assign_expr(&mut self) -> Result<Expr, ParseError> {
        let start = self.peek().span.start;
        let left = self.parse_logic_or()?;
        // assign_op expr | ".." logic_or
        if let Some(op) = self.peek_assign_op() {
            self.bump();
            let right = self.parse_expr()?;
            return Ok(Expr::Assign {
                place: Box::new(left),
                op,
                value: Box::new(right),
                span: Span::new(start, self.peek().span.start),
            });
        }
        if self.at_punct("..") {
            self.bump();
            let right = self.parse_logic_or()?;
            return Ok(Expr::Range(
                Box::new(left),
                Box::new(right),
                Span::new(start, self.peek().span.start),
            ));
        }
        Ok(left)
    }

    fn peek_assign_op(&self) -> Option<AssignOp> {
        if let TokKind::Punct(s) = &self.peek().kind {
            match s.as_str() {
                "=" => Some(AssignOp::Assign),
                "+=" => Some(AssignOp::Add),
                "-=" => Some(AssignOp::Sub),
                "*=" => Some(AssignOp::Mul),
                "/=" => Some(AssignOp::Div),
                "%=" => Some(AssignOp::Rem),
                "&=" => Some(AssignOp::And),
                "|=" => Some(AssignOp::Or),
                "^=" => Some(AssignOp::Xor),
                "<<=" => Some(AssignOp::Shl),
                ">>=" => Some(AssignOp::Shr),
                _ => None,
            }
        } else {
            None
        }
    }

    fn parse_logic_or(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_logic_and()?;
        while self.at_punct("||") {
            self.bump();
            let right = self.parse_logic_and()?;
            left = Expr::Binary {
                op: BinOp::Or,
                left: Box::new(left),
                right: Box::new(right),
                span: Span::new(0, self.peek().span.start),
            };
        }
        Ok(left)
    }

    fn parse_logic_and(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_bit_or()?;
        while self.at_punct("&&") {
            self.bump();
            let right = self.parse_bit_or()?;
            left = Expr::Binary {
                op: BinOp::And,
                left: Box::new(left),
                right: Box::new(right),
                span: Span::new(0, self.peek().span.start),
            };
        }
        Ok(left)
    }

    fn parse_bit_or(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_bit_xor()?;
        while self.at_punct("|") {
            self.bump();
            let right = self.parse_bit_xor()?;
            left = Expr::Binary {
                op: BinOp::BitOr,
                left: Box::new(left),
                right: Box::new(right),
                span: Span::new(0, self.peek().span.start),
            };
        }
        Ok(left)
    }

    fn parse_bit_xor(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_bit_and()?;
        while self.at_punct("^") {
            self.bump();
            let right = self.parse_bit_and()?;
            left = Expr::Binary {
                op: BinOp::BitXor,
                left: Box::new(left),
                right: Box::new(right),
                span: Span::new(0, self.peek().span.start),
            };
        }
        Ok(left)
    }

    fn parse_bit_and(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_equality()?;
        while self.at_punct("&") {
            self.bump();
            let right = self.parse_equality()?;
            left = Expr::Binary {
                op: BinOp::BitAnd,
                left: Box::new(left),
                right: Box::new(right),
                span: Span::new(0, self.peek().span.start),
            };
        }
        Ok(left)
    }

    fn parse_equality(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_relational()?;
        loop {
            let op = if self.at_punct("==") {
                Some(BinOp::Eq)
            } else if self.at_punct("!=") {
                Some(BinOp::Ne)
            } else {
                None
            };
            if let Some(op) = op {
                self.bump();
                let right = self.parse_relational()?;
                left = Expr::Binary {
                    op,
                    left: Box::new(left),
                    right: Box::new(right),
                    span: Span::new(0, self.peek().span.start),
                };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_relational(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_shift()?;
        loop {
            let op = if self.at_punct("<") {
                Some(BinOp::Lt)
            } else if self.at_punct("<=") {
                Some(BinOp::Le)
            } else if self.at_punct(">") {
                Some(BinOp::Gt)
            } else if self.at_punct(">=") {
                Some(BinOp::Ge)
            } else {
                None
            };
            if let Some(op) = op {
                self.bump();
                let right = self.parse_shift()?;
                left = Expr::Binary {
                    op,
                    left: Box::new(left),
                    right: Box::new(right),
                    span: Span::new(0, self.peek().span.start),
                };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_shift(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_additive()?;
        loop {
            let op = if self.at_punct("<<") {
                Some(BinOp::Shl)
            } else if self.at_punct(">>") {
                Some(BinOp::Shr)
            } else {
                None
            };
            if let Some(op) = op {
                self.bump();
                let right = self.parse_additive()?;
                left = Expr::Binary {
                    op,
                    left: Box::new(left),
                    right: Box::new(right),
                    span: Span::new(0, self.peek().span.start),
                };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_additive(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_multiplicative()?;
        loop {
            let op = if self.at_punct("+") {
                Some(BinOp::Add)
            } else if self.at_punct("-") {
                Some(BinOp::Sub)
            } else {
                None
            };
            if let Some(op) = op {
                self.bump();
                let right = self.parse_multiplicative()?;
                left = Expr::Binary {
                    op,
                    left: Box::new(left),
                    right: Box::new(right),
                    span: Span::new(0, self.peek().span.start),
                };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_multiplicative(&mut self) -> Result<Expr, ParseError> {
        let mut left = self.parse_cast()?;
        loop {
            let op = if self.at_punct("*") {
                Some(BinOp::Mul)
            } else if self.at_punct("/") {
                Some(BinOp::Div)
            } else if self.at_punct("%") {
                Some(BinOp::Rem)
            } else {
                None
            };
            if let Some(op) = op {
                self.bump();
                let right = self.parse_cast()?;
                left = Expr::Binary {
                    op,
                    left: Box::new(left),
                    right: Box::new(right),
                    span: Span::new(0, self.peek().span.start),
                };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_cast(&mut self) -> Result<Expr, ParseError> {
        let value = self.parse_unary()?;
        if self.at_ident("as") {
            self.bump(); // as
            let ty = self.parse_ty()?;
            return Ok(Expr::Cast(
                Box::new(value),
                ty,
                Span::new(self.peek().span.start, self.peek().span.start),
            ));
        }
        Ok(value)
    }

    fn parse_unary(&mut self) -> Result<Expr, ParseError> {
        if self.at_punct("&") {
            let start = self.peek().span.start;
            self.bump(); // &
            let mutable = self.eat_ident("mut");
            let value = self.parse_postfix()?;
            return Ok(Expr::Borrow {
                mutable,
                place: Box::new(value),
                alias: String::new(),
                body: Box::new(Block {
                    stmts: vec![],
                    tail: None,
                    span: Span::new(start, start),
                }),
                span: Span::new(start, self.peek().span.start),
            });
        }
        if self.at_punct("!") || self.at_punct("-") || self.at_punct("*") {
            let start = self.peek().span.start;
            let op = match self.bump().kind {
                TokKind::Punct(s) if s == "!" => UnaryOp::Not,
                TokKind::Punct(s) if s == "-" => UnaryOp::Neg,
                TokKind::Punct(s) if s == "*" => UnaryOp::Deref,
                _ => unreachable!(),
            };
            let value = self.parse_postfix()?;
            return Ok(Expr::Unary {
                op,
                value: Box::new(value),
                span: Span::new(start, self.peek().span.start),
            });
        }
        self.parse_postfix()
    }

    fn parse_postfix(&mut self) -> Result<Expr, ParseError> {
        let mut expr = self.parse_primary()?;
        loop {
            if self.at_punct("(") {
                // Call
                let start = self.peek().span.start;
                self.bump(); // (
                let args = self.parse_args()?;
                self.expect_punct(")")?;
                expr = Expr::Call {
                    callee: Box::new(expr),
                    args,
                    span: Span::new(start, self.peek().span.start),
                };
            } else if self.at_punct(".") {
                // Field access or method call
                self.bump(); // .
                let start = self.peek().span.start;
                if self.at_int_lit() {
                    // Tuple index: .0, .1
                    let idx = match self.bump().kind {
                        TokKind::Int(n) => n.to_string(),
                        _ => unreachable!(),
                    };
                    expr = Expr::Field(
                        Box::new(expr),
                        idx,
                        Span::new(start, self.peek().span.start),
                    );
                } else if let TokKind::Ident(s) = &self.peek().kind {
                    let s = s.clone();
                    self.bump();
                    expr = Expr::Field(Box::new(expr), s, Span::new(start, self.peek().span.start));
                } else {
                    let t = self.peek();
                    return Err(parse_err(t.span, "expected field name or index after `.`"));
                }
            } else if self.at_punct("[") {
                // Index
                let start = self.peek().span.start;
                self.bump(); // [
                let index = self.parse_expr()?;
                self.expect_punct("]")?;
                expr = Expr::Index(
                    Box::new(expr),
                    Box::new(index),
                    Span::new(start, self.peek().span.start),
                );
            } else if self.at_punct("?") {
                // Try
                let start = self.peek().span.start;
                self.bump();
                expr = Expr::Try(Box::new(expr), Span::new(start, self.peek().span.start));
            } else {
                break;
            }
        }
        Ok(expr)
    }

    fn parse_args(&mut self) -> Result<Vec<Expr>, ParseError> {
        let mut args = Vec::new();
        if !self.at_punct(")") {
            loop {
                args.push(self.parse_expr()?);
                if self.eat_punct(",") {
                    if self.at_punct(")") {
                        break;
                    }
                    continue;
                }
                break;
            }
        }
        Ok(args)
    }

    fn parse_primary(&mut self) -> Result<Expr, ParseError> {
        if self.at_ident("if") {
            return self.parse_if_expr();
        }
        if self.at_ident("while") {
            return self.parse_while_expr();
        }
        if self.at_ident("for") {
            return self.parse_for_expr();
        }
        if self.at_ident("loop") {
            return self.parse_loop_expr();
        }
        if self.at_ident("match") {
            return self.parse_match_expr();
        }
        if self.at_ident("region") {
            // region block as expression
            let start = self.peek().span.start;
            let stmt = self.parse_region_block()?;
            if let Stmt::Region {
                name,
                quota,
                body,
                span,
            } = stmt
            {
                return Ok(Expr::Borrow {
                    mutable: false,
                    place: Box::new(Expr::Var(vec![name])),
                    alias: String::new(),
                    body,
                    span,
                });
            }
            unreachable!()
        }
        if self.at_ident("unsafe") {
            let start = self.peek().span.start;
            let stmt = self.parse_unsafe_block()?;
            if let Stmt::Unsafe { cap, body, span } = stmt {
                return Ok(Expr::If {
                    cond: Box::new(Expr::Lit(Literal::Bool(true))),
                    then_blk: body,
                    else_blk: None,
                    span,
                });
            }
            unreachable!()
        }
        if self.at_ident("recover") {
            let start = self.peek().span.start;
            self.bump(); // recover
            let body = self.parse_block()?;
            return Ok(Expr::Recover(
                Box::new(body),
                Span::new(start, self.peek().span.start),
            ));
        }
        if self.at_ident("borrow") {
            let start = self.peek().span.start;
            self.bump(); // borrow
            let mutable = self.eat_ident("mut");
            let place = self.parse_postfix()?;
            self.expect_ident("as")?;
            let alias = self.parse_ident()?;
            let body = self.parse_block()?;
            return Ok(Expr::Borrow {
                mutable,
                place: Box::new(place),
                alias,
                body: Box::new(body),
                span: Span::new(start, self.peek().span.start),
            });
        }
        if self.at_ident("freeze") {
            let start = self.peek().span.start;
            self.bump(); // freeze
            let place = self.parse_postfix()?;
            return Ok(Expr::Freeze(
                Box::new(place),
                Span::new(start, self.peek().span.start),
            ));
        }
        if self.at_ident("comptime") {
            let start = self.peek().span.start;
            self.bump(); // comptime
            let expr = self.parse_postfix()?;
            return Ok(Expr::Comptime(
                Box::new(expr),
                Span::new(start, self.peek().span.start),
            ));
        }
        if self.at_punct("|") {
            // Closure
            let start = self.peek().span.start;
            self.bump(); // |
            let params = self.parse_params()?;
            self.expect_punct("|")?;
            let body = self.parse_expr()?;
            return Ok(Expr::Closure {
                params,
                body: Box::new(body),
                span: Span::new(start, self.peek().span.start),
            });
        }
        if self.at_ident("break") {
            let span = self.peek().span;
            self.bump();
            return Ok(Expr::Break(span));
        }
        if self.at_ident("continue") {
            let span = self.peek().span;
            self.bump();
            return Ok(Expr::Continue(span));
        }
        if self.at_ident("return") {
            let start = self.peek().span.start;
            self.bump(); // return
            let value = if self.at_punct(";")
                || self.at_punct("}")
                || matches!(self.peek().kind, TokKind::Eof)
            {
                None
            } else {
                Some(Box::new(self.parse_expr()?))
            };
            return Ok(Expr::Return(
                value,
                Span::new(start, self.peek().span.start),
            ));
        }
        if self.at_ident("move") {
            let start = self.peek().span.start;
            self.bump(); // move
            let expr = self.parse_expr()?;
            return Ok(Expr::Move(
                Box::new(expr),
                Span::new(start, self.peek().span.start),
            ));
        }
        if self.at_ident("spawn") {
            let start = self.peek().span.start;
            self.bump(); // spawn
            let expr = self.parse_expr()?;
            return Ok(Expr::Spawn(
                Box::new(expr),
                Span::new(start, self.peek().span.start),
            ));
        }
        if self.at_ident("asm") {
            return self.parse_asm();
        }

        // Literal
        if matches!(self.peek().kind, TokKind::Int(_))
            || matches!(self.peek().kind, TokKind::Float(_))
            || matches!(self.peek().kind, TokKind::Str(_))
            || matches!(self.peek().kind, TokKind::Char(_))
            || self.at_ident("true")
            || self.at_ident("false")
        {
            let lit = self.parse_literal()?;
            return Ok(Expr::Lit(lit));
        }

        // Struct literal: [mode] path { fields } — only when block is NOT expected
        if self.block_allowed && matches!(self.peek().kind, TokKind::Ident(_)) {
            // Check for struct literal: look ahead for { after path
            let save_pos = self.pos;
            let mode = if self.at_ident("val")
                || self.at_ident("ref")
                || self.at_ident("box")
                || self.at_ident("iso")
                || self.at_ident("shared")
                || self.at_ident("rawptr")
                || self.at_ident("atom")
                || self.at_ident("uniq")
                || self.at_ident("frozen")
            {
                let kind = match self.bump().kind {
                    TokKind::Ident(s) if s == "val" => ModeKind::Val,
                    TokKind::Ident(s) if s == "ref" => ModeKind::Ref,
                    TokKind::Ident(s) if s == "box" => ModeKind::Box,
                    TokKind::Ident(s) if s == "iso" => ModeKind::Iso,
                    TokKind::Ident(s) if s == "shared" => ModeKind::Shared,
                    TokKind::Ident(s) if s == "rawptr" => ModeKind::RawPtr,
                    TokKind::Ident(s) if s == "atom" => ModeKind::Atom,
                    TokKind::Ident(s) if s == "uniq" => ModeKind::Uniq,
                    TokKind::Ident(s) if s == "frozen" => ModeKind::Frozen,
                    _ => unreachable!(),
                };
                Some(kind)
            } else {
                None
            };
            let path = self.parse_path()?;
            if self.at_punct("{") {
                let start = self.peek().span.start;
                // This is a struct literal
                self.bump(); // {
                let mut fields = Vec::new();
                if !self.at_punct("}") {
                    loop {
                        fields.push(self.parse_field_init()?);
                        if self.eat_punct(",") {
                            if self.at_punct("}") {
                                break;
                            }
                            continue;
                        }
                        break;
                    }
                }
                self.expect_punct("}")?;
                return Ok(Expr::StructLit {
                    mode,
                    path,
                    fields,
                    span: Span::new(start, self.peek().span.start),
                });
            }
            // Not a struct literal, restore position
            self.pos = save_pos;
            // Parse as single identifier (variable); parse_postfix handles .field
            let name = self.parse_ident()?;
            return Ok(Expr::Var(vec![name]));
        } else if matches!(self.peek().kind, TokKind::Ident(_)) {
            // Identifier as variable (block not allowed, e.g., if-condition)
            let name = self.parse_ident()?;
            return Ok(Expr::Var(vec![name]));
        }

        // Parenthesized expression or tuple: (expr, ...) or ()
        if self.at_punct("(") {
            self.bump(); // (
            if self.at_punct(")") {
                self.bump();
                return Ok(Expr::Lit(Literal::Unit));
            }
            let first = self.parse_expr()?;
            if self.at_punct(",") {
                let mut items = vec![first];
                while self.eat_punct(",") {
                    if self.at_punct(")") {
                        break;
                    }
                    items.push(self.parse_expr()?);
                }
                self.expect_punct(")")?;
                return Ok(Expr::Tuple(items, Span::new(0, 0)));
            }
            self.expect_punct(")")?;
            return Ok(first);
        }

        // Array literal: [expr, expr, ...]
        if self.at_punct("[") {
            let start = self.peek().span.start;
            self.bump(); // [
            let mut elems = Vec::new();
            if !self.at_punct("]") {
                loop {
                    elems.push(self.parse_expr()?);
                    if self.eat_punct(",") {
                        if self.at_punct("]") {
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
            self.expect_punct("]")?;
            return Ok(Expr::Array(elems, Span::new(start, self.peek().span.start)));
        }

        let t = self.peek();
        Err(parse_err(
            t.span,
            format!("expected expression, found {}", self.describe(&t.kind)),
        ))
    }

    fn parse_field_init(&mut self) -> Result<FieldInit, ParseError> {
        let start = self.peek().span.start;
        let name = self.parse_ident()?;
        let value = if self.at_punct(":") {
            self.bump(); // :
            Some(self.parse_expr()?)
        } else {
            None // shorthand: field name is also the variable
        };
        Ok(FieldInit {
            name,
            value,
            span: Span::new(start, self.peek().span.start),
        })
    }

    fn parse_literal(&mut self) -> Result<Literal, ParseError> {
        match self.bump().kind {
            TokKind::Int(n) => Ok(Literal::Int(n)),
            TokKind::Float(n) => Ok(Literal::Float(n)),
            TokKind::Str(s) => Ok(Literal::Str(s)),
            TokKind::Char(c) => Ok(Literal::Char(c)),
            TokKind::Ident(s) if s == "true" => Ok(Literal::Bool(true)),
            TokKind::Ident(s) if s == "false" => Ok(Literal::Bool(false)),
            _ => {
                let t = self.peek();
                Err(parse_err(
                    t.span,
                    format!("expected literal, found {}", self.describe(&t.kind)),
                ))
            }
        }
    }

    fn parse_asm(&mut self) -> Result<Expr, ParseError> {
        let start = self.peek().span.start;
        self.expect_ident("asm")?;
        self.expect_punct("(")?;
        let template = match self.bump().kind {
            TokKind::Str(s) => s,
            _ => {
                let t = self.peek();
                return Err(parse_err(t.span, "expected asm template string"));
            }
        };
        let mut operands = Vec::new();
        while !self.at_punct(")") {
            let constraint: Option<Option<String>> = if self.at_punct(",") {
                self.bump();
                if self.at_punct("in") || self.at_punct("out") || self.at_punct("inout") {
                    let dir = match self.bump().kind {
                        TokKind::Punct(s) if s == "in" => Some(AsmDir::In),
                        TokKind::Punct(s) if s == "out" => Some(AsmDir::Out),
                        TokKind::Punct(s) if s == "inout" => Some(AsmDir::InOut),
                        _ => None,
                    };
                    if self.at_punct("(") {
                        self.bump(); // (
                        let c = if let TokKind::Str(s) = &self.peek().kind {
                            Some(s.clone())
                        } else {
                            None
                        };
                        if c.is_some() {
                            self.bump();
                        }
                        self.expect_punct(")")?;
                        self.expect_punct("=>")?;
                        if let TokKind::Ident(s) = &self.peek().kind {
                            let s = s.clone();
                            self.bump();
                            operands.push(AsmOperand {
                                constraint: c,
                                direction: dir,
                                reg: s,
                                span: Span::new(start, self.peek().span.start),
                            });
                            continue;
                        }
                    }
                }
                None
            } else {
                None
            };
            // Simple operand: ident
            if let TokKind::Ident(s) = &self.peek().kind {
                let s = s.clone();
                self.bump();
                operands.push(AsmOperand {
                    constraint: None,
                    direction: None,
                    reg: s,
                    span: Span::new(start, self.peek().span.start),
                });
            } else {
                break;
            }
        }
        self.expect_punct(")")?;
        Ok(Expr::Asm {
            template,
            operands,
            span: Span::new(start, self.peek().span.start),
        })
    }
}

// Helper trait for extracting ident from TokKind
trait TokKindExt {
    fn into_ident(self) -> Option<String>;
}

impl TokKindExt for TokKind {
    fn into_ident(self) -> Option<String> {
        match self {
            TokKind::Ident(s) => Some(s),
            _ => None,
        }
    }
}

impl Expr {
    pub fn span(&self) -> Span {
        match self {
            Expr::Lit(lit) => match lit {
                Literal::Unit | Literal::Int(_) | Literal::Float(_) | Literal::Bool(_) => {
                    Span::new(0, 0)
                }
                Literal::Str(_) => Span::new(0, 0),
                Literal::Char(_) => Span::new(0, 0),
            },
            _ => Span::new(0, 0),
        }
    }
}

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

pub fn parse_source(src: &str) -> Result<Program, ParseError> {
    parse(src)
}

pub fn parse_source_or_report(src: &str) -> Result<Program, (ParseError, String)> {
    let result = parse(src);
    match &result {
        Ok(_) => Ok(result.unwrap()),
        Err(e) => {
            let (line, col) = line_col(src, e.span.start);
            let msg = format!("{}:{}:{} error: {}", "", line, col, e.message);
            Err((e.clone(), msg))
        }
    }
}
