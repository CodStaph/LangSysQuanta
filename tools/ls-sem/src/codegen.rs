//! codegen.rs - S2-1: the minimal backend skeleton (C emission).
//!
//! The first backend face (10 plan S2-1): checker-validated FProgram →
//! C (the runnable target clang compiles; QEMU runs the result). The
//! decision record (§3-1, 2026-12-11 直裁「按建议执行」): Cranelift for
//! speed of iteration - the C skeleton is the zero-dependency first
//! step of that path (cranelift's IR construction from an AST is the
//! S2-2 refinement; C emission proves the codegen pipeline end to end
//! now: checker → C → clang → QEMU).
//!
//! Emission scope (the skeleton): the expression vocabulary the trial
//! stones exercise - Int/U8/Bool/Unit, var/let, binops, if/else, return,
//! user fn calls, struct lit/field access, and the unsafe primitives
//! (Atomic new/load/store/fetch_add/fetch_sub, Mmio new/load/store).
//! Library-level builtins (Queue/Slab/Views/Ring/IRQ/Scheduler) emit as
//! extern declarations - their C libraries are the S2-3 QEMU face.

use crate::frontend::{self, Expr, Item, Pattern, Program, Stmt, Ty};
use crate::surface;

/// The C type for an L-Sys type (the skeleton's vocabulary). Scalars are
/// Path segments; modes wrap their pointee (shared[Atomic[Int]] -> the
/// cell's type); the rest fall back to intptr_t (S2-2 refines).
fn c_type(ty: &Ty, hosted: bool) -> String {
    match ty {
        Ty::Path { segments, args } => {
            // cell wrappers: Atomic[Int] -> the pointee in args[0]
            if segments.len() == 1 {
                let first = segments[0].as_str();
                let is_wrapper = matches!(first, "Atomic" | "Mmio" | "Cell");
                let pointee = args.first().and_then(|a| match a {
                    frontend::TyArg::Ty(inner) => Some(inner),
                    _ => None,
                });
                if is_wrapper {
                    if let Some(inner) = pointee {
                        return c_type(inner, hosted);
                    }
                }
            }
            // mode-prefixed paths: shared[...] -> strip the mode
            let mut segs = segments.clone();
            while segs.len() > 1 {
                let first = segs[0].as_str();
                if matches!(
                    first,
                    "shared"
                        | "val"
                        | "iso"
                        | "box"
                        | "uniq"
                        | "frozen"
                        | "rawptr"
                        | "atom"
                        | "ref"
                ) {
                    segs.remove(0);
                } else {
                    break;
                }
            }
            let first = segs.first().map(|s| s.as_str()).unwrap_or("");
            match first {
                "Array" => {
                    // Array[T, N] -> T[N] (the skeleton's array face)
                    if let Some(frontend::TyArg::Ty(inner)) = args.first() {
                        let base = c_type(inner, hosted);
                        if let Some(frontend::TyArg::Int(n)) = args.get(1) {
                            return format!("{}[{}]", base, n);
                        }
                        return format!("{}[]", base);
                    }
                    "char*".into()
                }
                "Int" => "int64_t".into(),
                "U8" => "uint8_t".into(),
                "Bool" => "int32_t".into(),
                "Unit" => "void".into(),
                "F32" => "float".into(),
                "F64" => "double".into(),
                "Char" => "char".into(),
                "Str" => "char*".into(),
                // rawptr: the freestanding face carries addresses as
                // integers; the hosted face emits a real C pointer so
                // libc calls type-check (S4-2)
                "rawptr" => {
                    if hosted {
                        "void*".into()
                    } else {
                        "intptr_t".into()
                    }
                }
                _ => "intptr_t".into(),
            }
        }
        Ty::Mode(kind, inner) => {
            if matches!(kind, frontend::ModeKind::Shared | frontend::ModeKind::Atom) {
                // shared cells are cell pointers in C
                if let Ty::Path { segments, .. } = inner.as_ref() {
                    if segments.first().map(|s| s.as_str()) == Some("Atomic") {
                        return "atomic_cell*".into();
                    }
                }
                return format!("{}*", c_type(inner, hosted));
            }
            if matches!(kind, frontend::ModeKind::RawPtr) {
                // rawptr: freestanding carries addresses as integers;
                // hosted emits a real C pointer (S4-2)
                return if hosted { "void*".into() } else { "intptr_t".into() };
            }
            c_type(inner, hosted)
        }
        _ => "intptr_t".into(),
    }
}

/// E-StrFn: fn param/return type — emit `struct Name` for struct types
/// (c_type falls back to intptr_t; this overrides for fn signatures).
/// E7-Payload: a payload-bearing enum also passes by its struct.
/// E9/R5: an array-typed param/return decays to the carried pointer
/// (`int64_t*`) — C signatures take no `int64_t[4] p` spelling, and
/// the E9 value face carries every block by pointer (locals, args
/// and returns agree on that one type; struct FIELDS keep the
/// embedded `T name[N]` shape — that spelling is legal).
fn fn_type(ty: &frontend::Ty, structs: &StructMap, enum_map: &EnumMap, hosted: bool) -> String {
    if let frontend::Ty::Path { segments, .. } = ty {
        if let Some(name) = segments.first() {
            if structs.contains_key(name) {
                return format!("struct {}", name);
            }
            if let Some(info) = enum_map.get(name) {
                if info.has_payload() {
                    return format!("struct {}", name);
                }
            }
        }
    }
    let ct = c_type(ty, hosted);
    if let Some(open) = ct.find('[') {
        format!("{}*", ct[..open].trim())
    } else {
        ct
    }
}

/// The callee name of a Call expr (Var paths end in the fn name).
fn callee_name(e: &Expr) -> String {
    if let Expr::Var(path) = e {
        path.last().cloned().unwrap_or_default()
    } else {
        String::new()
    }
}

/// Builtin class call → C intrinsic call (the unsafe primitive
/// vocabulary). `cls.method` names a builtin class method.
fn builtin_c(cls_method: &str, args: &[String]) -> String {
    let (cls, method) = cls_method.split_once('.').unwrap_or((cls_method, ""));
    match (cls, method) {
        ("Atomic", "new") => format!("atomic_cell_new({})", args[0]),
        ("Atomic", "load") => format!("atomic_load_{}(&{})", args[0], args[0]),
        ("Atomic", "store") => {
            format!("atomic_store_{}(&{}, {})", args[0], args[0], args[1])
        }
        ("Atomic", "fetch_add") => {
            format!("atomic_fetch_add_{}(&{}, {})", args[0], args[0], args[1])
        }
        ("Atomic", "fetch_sub") => {
            format!("atomic_fetch_sub_{}(&{}, {})", args[0], args[0], args[1])
        }
        ("Mmio", "new") => format!("mmio_new({}, {})", args[0], args[1]),
        ("Mmio", "load_u8") => format!("mmio_load_u8({} + {})", args[0], args[1]),
        ("Mmio", "store_u8") => {
            format!("mmio_store_u8({} + {}, {})", args[0], args[1], args[2])
        }
        _ => format!("/* builtin {} - extern in the runtime */", cls_method),
    }
}

/// The trailing `Order.X` argument of an atomic method call (S3-1:
/// the full memory-order vocabulary; absent/unknown ⇒ SEQ_CST).
fn order_arg(args: &[Expr]) -> Option<&str> {
    args.last().and_then(|a| match a {
        Expr::Field(base, name, _) => match base.as_ref() {
            Expr::Var(p) if p.len() == 1 && p[0] == "Order" => Some(name.as_str()),
            _ => None,
        },
        _ => None,
    })
}

/// The C atomic-order macro for an `Order.X` name.
fn order_c(name: Option<&str>) -> &'static str {
    match name {
        Some("Acquire") => "__ATOMIC_ACQUIRE",
        Some("Release") => "__ATOMIC_RELEASE",
        Some("Relaxed") => "__ATOMIC_RELAXED",
        _ => "__ATOMIC_SEQ_CST",
    }
}

/// The struct registry (name -> its fields, in declaration order) for
/// the class-constructor emission (Name.new(args) -> a compound literal).
type StructMap = std::collections::HashMap<String, Vec<(String, Ty)>>;

/// Build the struct registry from the program's items.
fn build_struct_map(fprog: &Program) -> StructMap {
    let mut m = StructMap::new();
    for item in &fprog.items {
        if let Item::Struct(s) = item {
            let fields: Vec<(String, Ty)> = s
                .fields
                .iter()
                .filter_map(|f| match f {
                    frontend::Field::Named { name, ty, .. } => Some((name.clone(), ty.clone())),
                    _ => None,
                })
                .collect();
            m.insert(s.name.clone(), fields);
        }
    }
    m
}

/// The enum registry (name -> its variants, in declaration order) for
/// the enum-variant codegen (Irq.Timer -> discriminant index).
/// E7: each variant carries its payload types (the payload-variant
/// extraction face - Rect(Int, Int) -> slots p0/p1).
type EnumMap = std::collections::HashMap<String, EnumInfo>;

#[derive(Clone)]
struct VariantInfo {
    name: String,
    payload: Vec<Ty>,
}

#[derive(Clone)]
struct EnumInfo {
    variants: Vec<VariantInfo>,
}

impl EnumInfo {
    fn index_of(&self, variant: &str) -> Option<usize> {
        self.variants.iter().position(|v| v.name == variant)
    }

    fn max_arity(&self) -> usize {
        self.variants.iter().map(|v| v.payload.len()).max().unwrap_or(0)
    }

    /// A payload-bearing enum: at least one variant declares a payload
    /// (its runtime representation is the tag+slots struct, not a bare
    /// discriminant).
    fn has_payload(&self) -> bool {
        self.max_arity() > 0
    }
}

/// Build the enum registry from the program's items.
fn build_enum_map(fprog: &Program) -> EnumMap {
    let mut m = EnumMap::new();
    for item in &fprog.items {
        if let Item::Enum(e) = item {
            let variants = e
                .variants
                .iter()
                .map(|v| VariantInfo {
                    name: v.name.clone(),
                    payload: v.payload.clone(),
                })
                .collect();
            m.insert(e.name.clone(), EnumInfo { variants });
        }
    }
    m
}

/// Collect Str-typed variable names from a function body (for codegen
/// string comparison: `a == b` where a/b are Str -> strcmp).
fn collect_str_vars(stmts: &[Stmt]) -> std::collections::HashSet<String> {
    use Stmt::*;
    let mut set = std::collections::HashSet::new();
    for s in stmts {
        match s {
            Let { name, ty: Some(t), .. } => {
                if let frontend::Ty::Path { segments, .. } = t {
                    if segments.first().map(|s| s.as_str()) == Some("Str") {
                        set.insert(name.clone());
                    }
                }
            }
            BlockStmt(b, _) => {
                set.extend(collect_str_vars(&b.stmts));
            }
            Region { body, .. } | Unsafe { body, .. } | ComptimeBlock(body, _) => {
                set.extend(collect_str_vars(&body.stmts));
            }
            _ => {}
        }
    }
    set
}

/// Emit one expression as a C expression (the skeleton's vocabulary).
/// S4-8: a match arm's body as a C expression (an Expr body emits its
/// expression; a Block body emits its tail - a value-less block is 0).
/// E7-Payload: with a binding prelude the body rides a GNU statement
/// expression `({ int64_t w = (s).p0; ...; (body); })` so payload
/// bindings scope to their arm.
fn arm_body_c(arm: &frontend::MatchArm, structs: &StructMap, str_vars: &std::collections::HashSet<String>, enum_map: &EnumMap, binding_prelude: &str) -> String {
    let body = match &arm.body {
        frontend::MatchArmBody::Expr(e) => emit_expr(e, structs, str_vars, enum_map),
        frontend::MatchArmBody::Block(b) => emit_block_tail(b, structs, str_vars, enum_map),
    };
    if binding_prelude.is_empty() {
        body
    } else {
        // `({ int64_t w = (s).p0; ...; (body); })` — a GNU statement
        // expression (clang): the payload bindings scope to their arm
        format!("({{ {} {}; }})", binding_prelude, body)
    }
}

/// E9/R5 (fix of the E4 face): Array.zeroed(n) — a zeroed heap
/// block. The E4 emission was bare ls_alloc, which leaves the block
/// uninitialized (malloc, not calloc), so a "zeroed" read was
/// garbage; the explicit loop keeps the emission self-contained (no
/// libc memset on the freestanding faces, no new extern on the
/// hosted face).
fn array_zeroed_c(n: &str) -> String {
    format!(
        "({{ int64_t* _z = (int64_t*)ls_alloc((({0})) * sizeof(int64_t)); for (int64_t _i = 0; _i < ({0}); _i = _i + 1) {{ _z[_i] = 0; }} _z; }})",
        n
    )
}

fn emit_expr(expr: &Expr, structs: &StructMap, str_vars: &std::collections::HashSet<String>, enum_map: &EnumMap) -> String {
    use Expr::*;
    match expr {
        // E9/R5: the array value face — a heap-backed block, built
        // inline like sub_str (ls_alloc + one store per element + the
        // pointer as the value). The E4 face emitted a stack compound
        // literal `(int64_t[]){...}` that no legal local spelling
        // could initialize (never clang-verified); this arm replaces
        // that dead face.
        Array(elems, _) => {
            let mut out = String::from("({ int64_t* _r = (int64_t*)ls_alloc((");
            out.push_str(&elems.len().to_string());
            out.push_str(") * sizeof(int64_t)); ");
            for (i, e) in elems.iter().enumerate() {
                out.push_str(&format!(
                    "_r[{}] = {}; ",
                    i,
                    emit_expr(e, structs, str_vars, enum_map)
                ));
            }
            out.push_str("_r; })");
            out
        }
        Lit(lit) => match lit {
            frontend::Literal::Int(v) => v.to_string(),
            frontend::Literal::Bool(b) => if *b { "1" } else { "0" }.to_string(),
            frontend::Literal::Str(s) => {
                // E8: the full escape set — a literal's control
                // characters (\n/\r/\t/\0) ride the value, and emitting
                // them raw breaks the C string literal across lines;
                // escape them (the E1 face only handled \ and ")
                let escaped = s
                    .replace('\\', "\\\\")
                    .replace('"', "\\\"")
                    .replace('\n', "\\n")
                    .replace('\r', "\\r")
                    .replace('\t', "\\t")
                    .replace('\0', "\\0");
                format!("\"{}\"", escaped)
            }
            _ => "0".to_string(),
        },
        Var(path) => path.last().cloned().unwrap_or_default(),
        Binary {
            op, left, right, ..
        } => {
            let is_str = |e: &Expr| matches!(e, Expr::Lit(frontend::Literal::Str(_)))
                || matches!(e, Expr::Var(p) if str_vars.contains(&p.last().cloned().unwrap_or_default()));
            if matches!(op, frontend::BinOp::Eq | frontend::BinOp::Ne)
                && (is_str(left) || is_str(right))
            {
                let cmp = match op {
                    frontend::BinOp::Eq => "== 0",
                    frontend::BinOp::Ne => "!= 0",
                    _ => unreachable!(),
                };
                return format!(
                    "(strcmp({}, {}) {})",
                    emit_expr(left, structs, str_vars, enum_map),
                    emit_expr(right, structs, str_vars, enum_map),
                    cmp
                );
            }
            let cop = match op {
                frontend::BinOp::Add => "+",
                frontend::BinOp::Sub => "-",
                frontend::BinOp::Mul => "*",
                frontend::BinOp::Div => "/",
                frontend::BinOp::Eq => "==",
                frontend::BinOp::Lt => "<",
                frontend::BinOp::Gt => ">",
                frontend::BinOp::And => "&&",
                frontend::BinOp::Or => "||",
                frontend::BinOp::Ne => "!=",
                frontend::BinOp::Le => "<=",
                frontend::BinOp::Ge => ">=",
                frontend::BinOp::Rem => "%",
                frontend::BinOp::Shl => "<<",
                frontend::BinOp::Shr => ">>",
                frontend::BinOp::BitAnd => "&",
                frontend::BinOp::BitOr => "|",
                frontend::BinOp::BitXor => "^",
                _ => "?",
            };
            format!(
                "({} {} {})",
                emit_expr(left, structs, str_vars, enum_map),
                cop,
                emit_expr(right, structs, str_vars, enum_map)
            )
        }
        Call { callee, args, .. } => {
            let ac: Vec<String> = args.iter().map(|a| emit_expr(a, structs, str_vars, enum_map)).collect();
            // method call: callee is Field(receiver, method) -
            // c.fetch_add(v, Order) style
            if let Expr::Field(base, method, _) = callee.as_ref() {
                let recv = emit_expr(base, structs, str_vars, enum_map);
                // Atomic.new(0) / Mmio.new(base, len): the receiver is
                // the class name itself (a Var, not a cell)
                if recv == "Atomic" && method == "new" {
                    // shared cells pass as pointers: a C compound
                    // literal (the skeleton's cell-creation form)
                    return format!(
                        "(&(atomic_cell){{.v = {}}})",
                        args.first()
                            .map(|a| emit_expr(a, structs, str_vars, enum_map))
                            .unwrap_or_else(|| "0".into())
                    );
                }
                if recv == "Mmio" && method == "new" {
                    return format!(
                        "mmio_new({}, {})",
                        args.first()
                            .map(|a| emit_expr(a, structs, str_vars, enum_map))
                            .unwrap_or_else(|| "0".into()),
                        args.get(1)
                            .map(|a| emit_expr(a, structs, str_vars, enum_map))
                            .unwrap_or_else(|| "0".into())
                    );
                }
                // E-Variant: enum variant "call" (Color.Red() ->
                // discriminant index). E7-Payload: a payload-bearing
                // enum constructs as the tag+slots compound literal
                // (Shape.Rect(3, 4) -> ((struct Shape){.tag = 1, .p0 = 3, .p1 = 4}))
                if let Some(info) = enum_map.get(&recv) {
                    if let Some(idx) = info.index_of(method) {
                        if info.has_payload() {
                            let mut lit = format!("((struct {}){{.tag = {}", recv, idx);
                            for i in 0..info.max_arity() {
                                let v = args
                                    .get(i)
                                    .map(|a| emit_expr(a, structs, str_vars, enum_map))
                                    .unwrap_or_else(|| "0".into());
                                lit.push_str(&format!(", .p{} = {}", i, v));
                            }
                            lit.push_str("})");
                            return lit;
                        }
                        return format!("{}", idx);
                    }
                }
                // Array.zeroed(n): a zeroed block (E9/R5 — see
                // array_zeroed_c; the E4 face emitted bare ls_alloc,
                // leaving the block uninitialized)
                if recv == "Array" && method == "zeroed" {
                    let n = ac.first().cloned().unwrap_or_default();
                    return array_zeroed_c(&n);
                }
                if recv == "Array" {
                    return "0".to_string();
                }
                if method == "len" && recv != "0" {
                    return format!("strlen({})", recv);
                }
                // E8 (fix of the E1 face): concat emits a fresh
                // heap-allocated string — the strcat target was the
                // receiver itself, which is read-only when the receiver
                // is a literal (access violation) or an undersized
                // buffer (overflow). The value semantics: a new Str.
                if method == "concat" && recv != "0" {
                    let other = ac.first().cloned().unwrap_or_else(|| "\"\"".into());
                    return format!(
                        "({{ size_t _la = strlen((char*)({recv})); size_t _lb = strlen((char*)({other})); \\\n                         char* _r = (char*)ls_alloc(_la + _lb + 1); \\\n                         memcpy(_r, (char*)({recv}), _la); memcpy(_r + _la, (char*)({other}), _lb); \\\n                         _r[_la + _lb] = 0; _r; }})"
                    );
                }
                // E8: Str split vocabulary — byte_at (raw byte access,
                // the c-refs' `*p` / `req[m]` semantics), sub_str (call-
                // site inlined alloc+copy — the instruction weight
                // rides the call site, like the c-refs' memcpy),
                // index_from (substring search returning a byte offset,
                // -1 when absent — strstr's face)
                if method == "byte_at" && recv != "0" {
                    let i = ac.first().cloned().unwrap_or_else(|| "0".into());
                    return format!(
                        "((const unsigned char*)({}))[(int64_t)({})]",
                        recv, i
                    );
                }
                if method == "sub_str" && recv != "0" {
                    let lo = ac.first().cloned().unwrap_or_else(|| "0".into());
                    let len = ac.get(1).cloned().unwrap_or_else(|| "0".into());
                    return format!(
                        "({{ char* _ls_r = (char*)ls_alloc((size_t)({len}) + 1); \
                         memcpy(_ls_r, (char*)({recv}) + (int64_t)({lo}), (size_t)({len})); \
                         _ls_r[(int64_t)({len})] = 0; _ls_r; }})"
                    );
                }
                if method == "index_from" && recv != "0" {
                    let needle = ac.first().cloned().unwrap_or_else(|| "\"\"".into());
                    let from = ac.get(1).cloned().unwrap_or_else(|| "0".into());
                    return format!(
                        "({{ const char* _ls_h = strstr((char*)({recv}) + (int64_t)({from}), (char*)({needle})); \
                         _ls_h ? (int64_t)(_ls_h - (char*)({recv})) : (int64_t)(-1); }})"
                    );
                }
                if method == "alloc" && recv != "0" {
                    return "ls_alloc(sizeof(int64_t))".to_string();
                }
                if method == "alloc_slice" && recv != "0" {
                    let n = ac.first().cloned().unwrap_or_default();
                    return format!("ls_alloc(({}) * sizeof(int64_t))", n);
                }
                // a user struct class: Scheduler.new(args...) ->
                // a compound literal in field order
                if method == "new" {
                    if let Some(fields) = structs.get(&recv) {
                        let mut init = String::from("((struct ");
                        init.push_str(&recv);
                        init.push_str("){");
                        for (i, (fname, _fty)) in fields.iter().enumerate() {
                            if i > 0 {
                                init.push_str(", ");
                            }
                            init.push_str(&format!(
                                ".{} = {}",
                                fname,
                                ac.get(i).cloned().unwrap_or_else(|| "0".to_string())
                            ));
                        }
                        init.push_str("})");
                        return init;
                    }
                }
                return match method.as_str() {
                    // the unsafe primitive vocabulary (the trial
                    // stones' cells are Int). S3-1: the full
                    // memory-order vocabulary - the trailing
                    // `Order.X` argument is the order (v2.2's
                    // SEQ_CST-only skeleton absorbed it; S3-1 emits
                    // the real order into the intrinsic). The
                    // receiver is an atomic_cell* (a shared
                    // cell - a struct member or a var): ->v
                    "load" => format!(
                        "atomic_load_int64_t(&{}->v, {})",
                        recv,
                        order_c(order_arg(args))
                    ),
                    "store" => {
                        let mut v: Vec<String> =
                            args.iter().map(|a| emit_expr(a, structs, str_vars, enum_map)).collect();
                        if order_arg(args).is_some() {
                            v.pop();
                        }
                        format!(
                            "atomic_store_int64_t(&{}->v, {}, {})",
                            recv,
                            v.first().cloned().unwrap_or_default(),
                            order_c(order_arg(args))
                        )
                    }
                    "fetch_add" => {
                        let mut v: Vec<String> =
                            args.iter().map(|a| emit_expr(a, structs, str_vars, enum_map)).collect();
                        if order_arg(args).is_some() {
                            v.pop();
                        }
                        format!(
                            "atomic_fetch_add_int64_t(&{}->v, {}, {})",
                            recv,
                            v.first().cloned().unwrap_or_default(),
                            order_c(order_arg(args))
                        )
                    }
                    "fetch_sub" => {
                        let mut v: Vec<String> =
                            args.iter().map(|a| emit_expr(a, structs, str_vars, enum_map)).collect();
                        if order_arg(args).is_some() {
                            v.pop();
                        }
                        format!(
                            "atomic_fetch_sub_int64_t(&{}->v, {}, {})",
                            recv,
                            v.first().cloned().unwrap_or_default(),
                            order_c(order_arg(args))
                        )
                    }
                    "fetch_or" => {
                        let mut v: Vec<String> =
                            args.iter().map(|a| emit_expr(a, structs, str_vars, enum_map)).collect();
                        if order_arg(args).is_some() {
                            v.pop();
                        }
                        format!(
                            "atomic_fetch_or_int64_t(&{}->v, {}, {})",
                            recv,
                            v.first().cloned().unwrap_or_default(),
                            order_c(order_arg(args))
                        )
                    }
                    "load_u8" => format!("mmio_load_u8({})", recv),
                    "store_u8" => format!(
                        "mmio_store_u8({}, {})",
                        recv,
                        ac.get(1).cloned().unwrap_or_default()
                    ),
                    "load_u16" => format!("mmio_load_u16({})", recv),
                    "store_u16" => format!("mmio_store_u16({}, {})", recv, ac.get(1).cloned().unwrap_or_default()),
                    "load_u32" => format!("mmio_load_u32({})", recv),
                    "store_u32" => format!("mmio_store_u32({}, {})", recv, ac.get(1).cloned().unwrap_or_default()),
                    // user methods: receiver_method(args)
                    _ => format!("{}_{}({})", recv, method, ac.join(", ")),
                };
            }
            // class constructor: Var(["Atomic", "new"]) style
            if let Expr::Var(path) = callee.as_ref() {
                let cls = path.first().cloned().unwrap_or_default();
                if cls == "Atomic" {
                    return format!(
                        "atomic_cell_new({})",
                        ac.first().cloned().unwrap_or_default()
                    );
                }
                if cls == "Mmio" {
                    return format!(
                        "mmio_new({}, {})",
                        ac.first().cloned().unwrap_or_default(),
                        ac.get(1).cloned().unwrap_or_default()
                    );
                }
                // Array.zeroed(n): a zeroed block (E9/R5 — see
                // array_zeroed_c; the E4 face emitted bare ls_alloc)
                if cls == "Array" && path.len() == 2 && path[1] == "zeroed" {
                    let n = ac.first().cloned().unwrap_or_default();
                    return array_zeroed_c(&n);
                }
                if cls == "Array" {
                    return "0".to_string();
                }
                // a user struct class: Name.new(args...) -> a
                // compound literal in field order
                if path.len() == 2 && path[1] == "new" {
                    if let Some(fields) = structs.get(&cls) {
                        let mut init = String::from("((struct ");
                        init.push_str(&cls);
                        init.push_str("){");
                        for (i, (fname, _fty)) in fields.iter().enumerate() {
                            if i > 0 {
                                init.push_str(", ");
                            }
                            init.push_str(&format!(
                                ".{} = {}",
                                fname,
                                ac.get(i).cloned().unwrap_or_else(|| "0".to_string())
                            ));
                        }
                        init.push_str("})");
                        return init;
                    }
                }
            }
            // S3-1: join(h) builtin - retrieve a spawn handle's
            // result (move-out: a second join panics - the
            // interpreter traps on the consumed handle).
            if let Expr::Var(path) = callee.as_ref() {
                if path.len() == 1 && path[0] == "join" {
                    return format!("ls_join({})", ac.join(", "));
                }
            }
            format!("{}({})", callee_name(callee), ac.join(", "))
        }
        // S3-1: spawn(expr) - the run-to-completion reference
        // model's codegen twin: the task body evaluates at the
        // spawn site; its result parks under a fresh handle id
        // (the handle table); join(h) retrieves it.
        Spawn(inner, _) => format!("ls_spawn_store({})", emit_expr(inner, structs, str_vars, enum_map)),
        Field(base, field, _) => {
            // Order.SeqCst args are absorbed by the SEQ_CST intrinsics
            if emit_expr(base, structs, str_vars, enum_map) == "Order" {
                return "0".to_string();
            }
            // E-Variant: enum variant value (Irq.Timer -> discriminant index).
            // E7-Payload: the bare path form stays the discriminant (a
            // payload value must be constructed via the call form -
            // Shape.Rect(3, 4), not the bare Shape.Rect).
            let base_c = emit_expr(base, structs, str_vars, enum_map);
            if let Some(info) = enum_map.get(&base_c) {
                if let Some(idx) = info.index_of(field) {
                    return format!("{}", idx);
                }
            }
            // the struct member access: recv.field (the struct
            // emission names fields as declared)
            format!("{}.{}", base_c, field)
        }
        Index(base, idx, _) => {
            // the array element: recv[idx] — E9/R5: the value face
            // carries arrays by pointer, so a subscript (the
            // checker's static bounds face rides the annotated
            // Array[T,N] shape)
            format!("{}[{}]", emit_expr(base, structs, str_vars, enum_map), emit_expr(idx, structs, str_vars, enum_map))
        }
        StructLit { path, fields, .. } => {
            // E-StrFn: struct literal -> C compound literal
            // Name { x: 3, y: 4 } -> ((struct Name){.x = 3, .y = 4})
            let name = path.last().cloned().unwrap_or_default();
            let mut init = String::from("((struct ");
            init.push_str(&name);
            init.push_str("){");
            for (i, f) in fields.iter().enumerate() {
                if i > 0 { init.push_str(", "); }
                init.push_str(&format!(".{} = {}", f.name,
                    f.value.as_ref().map(|v| emit_expr(v, structs, str_vars, enum_map)).unwrap_or_else(|| "0".into())));
            }
            init.push_str("})");
            init
        }
        Return(Some(e), _) => emit_expr(e, structs, str_vars, enum_map),
        Return(None, _) => "0".to_string(),
        If {
            cond,
            then_blk,
            else_blk,
            ..
        } => {
            // the skeleton: if/else as a C ternary on the block tails
            let t = emit_block_tail(then_blk, structs, str_vars, enum_map);
            let e = else_blk.as_ref().map(|b| emit_block_tail(b, structs, str_vars, enum_map));
            format!(
                "({} ? {} : {})",
                emit_expr(cond, structs, str_vars, enum_map),
                t,
                e.unwrap_or_else(|| "0".into())
            )
        }
        Match {
            scrutinee,
            arms,
            ..
        } => {
            // S4-8: match arm selection - a nested ternary chain over
            // the scrutinee (literal patterns compare; the wildcard
            // arm is the final else). E7-Payload: a payload-bearing
            // enum scrutinee is the tag+slots struct - arms compare
            // (.tag) and payload bindings scope to their arm via a
            // GNU statement expression.
            let scr = emit_expr(scrutinee, structs, str_vars, enum_map);
            let payload_enum = arms.iter().find_map(|arm| {
                if let frontend::Pattern::Variant { path, .. } = &arm.pattern {
                    let enum_name = path.first()?;
                    let info = enum_map.get(enum_name)?;
                    if info.has_payload() {
                        Some(enum_name.clone())
                    } else {
                        None
                    }
                } else {
                    None
                }
            });
            let scr_tag = if payload_enum.is_some() {
                format!("({}).tag", scr)
            } else {
                scr.clone()
            };
            let mut chain = String::new();
            let mut lit_arms = 0;
            let mut closed = false;
            for arm in arms {
                match &arm.pattern {
                    frontend::Pattern::Wildcard => {
                        // the final else: the wildcard body
                        chain.push_str(&arm_body_c(arm, structs, str_vars, enum_map, ""));
                        closed = true;
                    }
                    frontend::Pattern::Lit(lit) => {
                        let cmp = match lit {
                            frontend::Literal::Int(v) => v.to_string(),
                            frontend::Literal::Bool(b) => {
                                if *b { "1" } else { "0" }.to_string()
                            }
                            _ => continue, // non-comparable lit
                        };
                        chain.push_str(&format!(
                            "({} == {}) ? {} : ",
                            scr_tag, cmp, arm_body_c(arm, structs, str_vars, enum_map, "")
                        ));
                        lit_arms += 1;
                    }
                    frontend::Pattern::Variant { path, args, .. } => {
                        // E-Variant: variant pattern -> compare scrutinee against discriminant index
                        let enum_name = path.first().cloned().unwrap_or_default();
                        let variant_name = path.last().cloned().unwrap_or_default();
                        if let Some(info) = enum_map.get(&enum_name) {
                            if let Some(idx) = info.index_of(&variant_name) {
                                let mut cond = format!("({} == {})", scr_tag, idx);
                                let mut prelude = String::new();
                                if payload_enum.is_some() {
                                    // E7-Payload: sub-patterns bind the
                                    // slots - a one-segment path is a
                                    // binding name (00 §5.11), a literal
                                    // joins the guard condition,
                                    // wildcard ignores the slot
                                    for (i, a) in args.iter().enumerate() {
                                        let slot = format!("({}).p{}", scr, i);
                                        match a {
                                            frontend::Pattern::Wildcard => {}
                                            frontend::Pattern::Lit(lit) => {
                                                let cmp = match lit {
                                                    frontend::Literal::Int(v) => v.to_string(),
                                                    frontend::Literal::Bool(b) => {
                                                        if *b { "1" } else { "0" }.to_string()
                                                    }
                                                    _ => String::new(),
                                                };
                                                if !cmp.is_empty() {
                                                    cond.push_str(&format!(" && {} == {}", slot, cmp));
                                                }
                                            }
                                            frontend::Pattern::Variant {
                                                path: p,
                                                args: aa,
                                                ..
                                            } if p.len() == 1 && aa.is_empty() => {
                                                // the binding name
                                                // (__auto_type deduces the
                                                // slot type - clang GNU)
                                                prelude.push_str(&format!(
                                                    "__auto_type {} = {}; ",
                                                    p[0], slot
                                                ));
                                            }
                                            _ => {} // nested/paren: documented limit
                                        }
                                    }
                                }
                                let body_c = arm_body_c(arm, structs, str_vars, enum_map, &prelude);
                                chain.push_str(&format!(
                                    "{} ? {} : ",
                                    cond, body_c
                                ));
                                lit_arms += 1;
                                continue;
                            }
                        }
                        // unknown enum/variant: skip (shouldn't happen - checker validates)
                        continue;
                    }
                    _ => continue, // paren: documented limit
                }
            }
            // a chain with no lit arm and no wildcard is a malformed
            // match (the checker rejects it) - emit 0
            if lit_arms == 0 && !closed {
                return "0".to_string();
            }
            // no wildcard: replace trailing ": " with ": 0" (exhaustive match - unreachable default)
            if !closed && chain.ends_with(": ") {
                chain.truncate(chain.len() - 2);
                chain.push_str(": 0");
            }
            chain
        }
        Break(_) => "break".to_string(),
        Continue(_) => "continue".to_string(),
        Unary { op, value, .. } => {
            let v = emit_expr(value, structs, str_vars, enum_map);
            match op {
                frontend::UnaryOp::Deref => format!("*(int64_t*)({})", v),
                frontend::UnaryOp::Addr => format!("&{}", v),
                // E8: the negative literal face — `-1` lexes as
                // Unary(Neg, Int(1)); emitting a plain `0` here (the
                // previous skeleton placeholder) silently inverted
                // every negative constant
                frontend::UnaryOp::Neg => format!("-({})", v),
                frontend::UnaryOp::Not => format!("(!({}))", v),
            }
        }
        _ => "0".to_string(), // the skeleton: unsupported forms emit a
                              // placeholder (registered for S2-2)
    }
}

fn emit_block_tail(b: &frontend::Block, structs: &StructMap, str_vars: &std::collections::HashSet<String>, enum_map: &EnumMap) -> String {
    b.tail
        .as_ref()
        .map(|e| emit_expr(e, structs, str_vars, enum_map))
        .unwrap_or_else(|| "0".to_string())
}

/// Emit a block's stmts + its tail (as statements - a control-flow
/// or assignment tail; a value tail in a loop/if body is discarded).
fn emit_block_full(b: &frontend::Block, buf: &mut String, structs: &StructMap, hosted: bool, str_vars: &std::collections::HashSet<String>, enum_map: &EnumMap) {
    for s in &b.stmts {
        emit_stmt(s, buf, structs, hosted, str_vars, enum_map);
    }
    if let Some(t) = &b.tail {
        use Expr::*;
        if matches!(&**t, Assign { .. } | If { .. } | While { .. } | For { .. }) {
                emit_stmt(
                    &Stmt::ExprStmt((**t).clone(), frontend::Span::new(0, 0), true),
                    buf,
                    structs,
                    hosted,
                    str_vars,
                    enum_map,
                );
        } else {
            buf.push_str(&format!("    (void){};\n", emit_expr(t, structs, str_vars, enum_map)));
        }
    }
}

/// Emit one statement as C.
fn emit_stmt(stmt: &Stmt, buf: &mut String, structs: &StructMap, hosted: bool, str_vars: &std::collections::HashSet<String>, enum_map: &EnumMap) {
    use Stmt::*;
    match stmt {
        Let { name, ty, init, .. } => {
            let ct = match ty {
                // an explicit struct type: emit `struct Name` not intptr_t
                Some(t) => {
                    if let frontend::Ty::Path { segments, .. } = t {
                        if let Some(name) = segments.first() {
                            if structs.contains_key(name) {
                                format!("struct {}", name)
                            } else {
                                c_type(t, hosted)
                            }
                        } else {
                            c_type(t, hosted)
                        }
                    } else {
                        c_type(t, hosted)
                    }
                }
                // an inferred Atomic.new init is a shared cell
                None => {
                    // infer: Atomic.new -> a shared cell; a struct
                    // class ctor -> the struct; else intptr_t
                    let init_expr = init.as_ref();
                    let is_cell = matches!(init_expr,
                        Some(Expr::Call { callee, .. }) if matches!(callee.as_ref(),
                            Expr::Field(base, method, _) if method == "new"
                            && emit_expr(base, structs, str_vars, enum_map) == "Atomic"));
                    let mut struct_name: Option<String> = None;
                    if let Some(Expr::Call { callee, .. }) = init_expr {
                        if let Expr::Field(base, method, _) = callee.as_ref() {
                            if method == "new" {
                                let nm = emit_expr(base, structs, str_vars, enum_map);
                                if structs.contains_key(&nm) {
                                    struct_name = Some(format!("struct {}", nm));
                                }
                            }
                        }
                    }
                    // E-StrFn: StructLit init -> struct Name
                    if struct_name.is_none() {
                        if let Some(Expr::StructLit { path, .. }) = init_expr {
                            let nm = path.last().cloned().unwrap_or_default();
                            if structs.contains_key(&nm) {
                                struct_name = Some(format!("struct {}", nm));
                            }
                        }
                    }
                    if is_cell {
                        "atomic_cell*".into()
                    } else if let Some(nm) = struct_name {
                        nm
                    } else if hosted
                        && matches!(init_expr,
                            Some(Expr::Call { .. }))
                    {
                        // an inferred extern call result is a raw
                        // pointer on the hosted face (S4-2)
                        "void*".into()
                    } else if matches!(init_expr, Some(Expr::Array(..))) {
                        // E9/R5: an inferred array-literal init
                        // (`let a = [1, 2, 3];`) carries the heap
                        // block by pointer — the value face's type
                        "int64_t*".into()
                    } else {
                        "intptr_t".into()
                    }
                }
            };
            let init_c = init
                .as_ref()
                .map(|e| emit_expr(e, structs, str_vars, enum_map))
                .unwrap_or_else(|| {
                    // struct types zero-init; scalars default to 0
                    if ct.starts_with("struct ") {
                        "{0}".to_string()
                    } else {
                        "0".to_string()
                    }
                });
            // E9/R5: an array-typed local is a heap-backed block
            // carried by a POINTER local (`int64_t* p = ls_alloc(...)`)
            // — C arrays take no call/literal initializers, and the
            // annotated Array[T,N] shape still drives the checker's
            // static bounds face. The E4 spelling (`int64_t[8] p =
            // <call>`) was invalid C either way (never compile-
            // verified); struct fields keep their embedded array
            // shape (brackets after the name — that face is legal).
            if ct.contains('[') {
                let base = ct.split('[').next().unwrap_or("int64_t").trim();
                buf.push_str(&format!(
                    "    {}* {} = {};\n",
                    base, name, init_c
                ));
            } else {
                buf.push_str(&format!("    {} {} = {};\n", ct, name, init_c));
            }
        }
        ExprStmt(expr, _, _) => {
            use Expr::*;
            match expr {
                // the statement-shaped expressions
                If {
                    cond,
                    then_blk,
                    else_blk,
                    ..
                } => {
                    buf.push_str(&format!("    if ({}) {{\n", emit_expr(cond, structs, str_vars, enum_map)));
                    emit_block_full(then_blk, buf, structs, hosted, str_vars, enum_map);
                    if let Some(b) = else_blk {
                        buf.push_str("    } else {\n");
                        emit_block_full(b, buf, structs, hosted, str_vars, enum_map);
                    }
                    buf.push_str("    }\n");
                }
                While { cond, body, .. } => {
                    buf.push_str(&format!("    while ({}) {{\n", emit_expr(cond, structs, str_vars, enum_map)));
                    emit_block_full(body, buf, structs, hosted, str_vars, enum_map);
                    buf.push_str("    }\n");
                }
                For { pattern, iter, body, .. } => {
                    if let Expr::Range(lo, hi, _) = &**iter {
                        let lo_c = emit_expr(lo, structs, str_vars, enum_map);
                        let hi_c = emit_expr(hi, structs, str_vars, enum_map);
                        // F1 (the E5-for latent defect, exposed by the
                        // first full ctrl-corpus clang run; second face
                        // fixed in the same batch): emit a REAL C for
                        // loop. E5's while-lowering had two faults: the
                        // skeleton bound a hardcoded `_i` and never
                        // declared the body's pattern name (the
                        // undeclared-identifier error sat latent because
                        // the ctrl corpus only ever passed check+codegen,
                        // never clang), and `continue` skipped the
                        // tail-placed increment (an infinite loop as soon
                        // as a continue fired — ctrl-continue). The C
                        // for's continue jumps to the INCREMENT slot, so
                        // one emission carries both semantics; the
                        // for-scoped induction variable also makes two
                        // `for i in` loops in one fn legal C.
                        let var_name = match pattern {
                            Pattern::Variant { path, .. } if path.len() == 1 => path[0].clone(),
                            _ => "_i".to_string(),
                        };
                        buf.push_str(&format!(
                            "    for (int64_t {} = {}; {} < {}; {} = {} + 1) {{\n",
                            var_name, lo_c, var_name, hi_c, var_name, var_name
                        ));
                        emit_block_full(body, buf, structs, hosted, str_vars, enum_map);
                        buf.push_str("    }\n");
                    } else {
                        // NOTE (F1 ledger): a non-Range iterable (Slice/
                        // Iterator — the checker's E-LS-FOR face accepts
                        // them) has no lowering here yet; this face emits
                        // a plain `while (iter)` skeleton. No codegen
                        // corpus exercises it (G4-6's slice corpus is
                        // check-level only) — the iterator-protocol
                        // lowering is a registered gap, not silently
                        // correct.
                        buf.push_str(&format!("    while ({}) {{\n", emit_expr(iter, structs, str_vars, enum_map)));
                        emit_block_full(body, buf, structs, hosted, str_vars, enum_map);
                        buf.push_str("    }\n");
                    }
                }
                Assign { place, value, .. } => {
                    buf.push_str(&format!(
                        "    {} = {};\n",
                        emit_expr(place, structs, str_vars, enum_map),
                        emit_expr(value, structs, str_vars, enum_map)
                    ));
                }
                Return(Some(e), _) => {
                    buf.push_str(&format!("    return {};\n", emit_expr(e, structs, str_vars, enum_map)));
                }
                Return(None, _) => {
                    buf.push_str("    return;\n");
                }
                Break(_) => {
                    buf.push_str("    break;\n");
                }
                Continue(_) => {
                    buf.push_str("    continue;\n");
                }
                _ => {
                    buf.push_str(&format!("    (void){};\n", emit_expr(expr, structs, str_vars, enum_map)));
                }
            }
        }
        Drop(_, _) => {} // the skeleton: drops are no-ops in C
        BlockStmt(b, _) => {
            for s in &b.stmts {
                emit_stmt(s, buf, structs, hosted, str_vars, enum_map);
            }
            if let Some(t) = &b.tail {
                use Expr::*;
                // a control-flow tail (the conv layer wraps
                // if/while tails in a block): emit as statements
                if matches!(&**t, If { .. } | While { .. } | For { .. }) {
                    emit_stmt(
                        &Stmt::ExprStmt((**t).clone(), frontend::Span::new(0, 0), true),
                        buf,
                        structs,
                        hosted,
                        str_vars,
                        enum_map,
                    );
                } else {
                    buf.push_str(&format!("    return {};\n", emit_expr(t, structs, str_vars, enum_map)));
                }
            }
        }
        Region { body, .. } | Unsafe { body, .. } | ComptimeBlock(body, _) => {
            for s in &body.stmts {
                emit_stmt(s, buf, structs, hosted, str_vars, enum_map);
            }
        }
        _ => {} // Defer/Static: the skeleton skips
    }
}

/// The target faces (spec/toolchain.md ﾧ1): windows (the hosted
/// skeleton - main + exit code) and linux (the freestanding QEMU
/// face - _start + the exit syscall, no libc).
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum CodegenTarget {
    Windows,
    Linux,
    /// T3: aarch64 (LP64 like linux; the cross-compile face -
    /// the calling-convention/data-model check's third arm)
    Arm,
    /// S4-2: linux hosted (userspace; the POSIX subset face -
    /// file/mmap/threads/time four primitives, libc at link time,
    /// main entry)
    HostedLinux,
}

/// The runtime prelude per target (the no_std skeleton's face).
fn runtime_prelude(target: CodegenTarget) -> String {
    match target {
        CodegenTarget::Windows => {
            "// --- no_std runtime skeleton (S2-1/S2-3, windows) ---\n\
         typedef struct { volatile int64_t v; } atomic_cell;\n\
         typedef void (*irq_fn)(atomic_cell*);\n\
         static irq_fn irq_vector[8] = {0};\n\
         static void irq_register(uint32_t level, irq_fn fn) { irq_vector[level] = fn; }\n\
         static void irq_regs_init(void) {\n\
             // the ISR registrations ride the linux emission\n\
         }\n\
         void raise_irq(uint32_t level, atomic_cell* cell) {\n\
             if (level < 8 && irq_vector[level]) { irq_vector[level](cell); }\n\
         }\n\
         static void* ls_alloc(size_t n) { return malloc(n); }\n\
         static void ls_free(void* p) { free(p); }\n\
         void ls_panic(const char* msg) { (void)msg; abort(); }\n\
         // atomic intrinsics (the unsafe primitive vocabulary; S3-1:\n\
         // order-parameterized - the trailing Order.X arg is the\n\
         // real memory order, not a fixed SEQ_CST)\n\
         static atomic_cell atomic_cell_new(int64_t v) { atomic_cell c; c.v = v; return c; }\n\
         static int64_t atomic_load_int64_t(volatile int64_t* p, int m) { return __atomic_load_n(p, m); }\n\
         static void atomic_store_int64_t(volatile int64_t* p, int64_t v, int m) { __atomic_store_n(p, v, m); }\n\
         static int64_t atomic_fetch_add_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_add(p, d, m); }\n\
          static int64_t atomic_fetch_sub_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_sub(p, d, m); }\n\
          static int64_t atomic_fetch_or_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_or(p, d, m); }\n\
          // spawn/join (S3-1): the cooperative run-to-completion runtime -\n\
         // a task runs to completion at the spawn site; its result parks\n\
         // under a handle id; join retrieves (move-out: a second join\n\
         // panics - the interpreter traps on the consumed handle)\n\
         #define LS_SPAWN_SLOTS 64\n\
         static int64_t ls_spawn_slots[LS_SPAWN_SLOTS];\n\
         static uint8_t ls_spawn_live[LS_SPAWN_SLOTS];\n\
         static int64_t ls_spawn_next = 0;\n\
         static int64_t ls_spawn_store(int64_t v) {\n\
             if (ls_spawn_next >= LS_SPAWN_SLOTS) { ls_panic(\"spawn slot exhausted\"); }\n\
             int64_t h = ls_spawn_next++;\n\
             ls_spawn_slots[h] = v; ls_spawn_live[h] = 1;\n\
             return h;\n\
         }\n\
         static int64_t ls_join(int64_t h) {\n\
             if (h < 0 || h >= ls_spawn_next || !ls_spawn_live[h]) { ls_panic(\"join: invalid or already joined\"); }\n\
             int64_t v = ls_spawn_slots[h];\n\
             ls_spawn_live[h] = 0;\n\
             return v;\n\
         }\n\
         // mmio (volatile device access)\n\
         static uint8_t* mmio_new(uintptr_t base, uintptr_t len) { (void)len; return (uint8_t*)(base); }\n\
          static uint8_t mmio_load_u8(uint8_t* p) { return *(volatile uint8_t*)p; }\n\
          static void mmio_store_u8(uint8_t* p, uint8_t v) { *(volatile uint8_t*)p = v; }\n\
          static uint16_t mmio_load_u16(uint8_t* p) { return *(volatile uint16_t*)p; }\n\
          static void mmio_store_u16(uint8_t* p, uint16_t v) { *(volatile uint16_t*)p = v; }\n\
          static uint32_t mmio_load_u32(uint8_t* p) { return *(volatile uint32_t*)p; }\n\
          static void mmio_store_u32(uint8_t* p, uint32_t v) { *(volatile uint32_t*)p = v; }\n\
          // library builtins (extern - their C libraries are S2-3)\n\
         extern void* Queue_new(void); extern uint8_t Views_get(void*, uint32_t);\n\
         extern void* Slab_new(void); extern void* Ring_new(void);\n\
         extern void IRQ_register(void); extern void Scheduler_run(void);\n\
         \n"
                .to_string()
        }
        CodegenTarget::HostedLinux => {
            // S4-2 (decision 1): the hosted face - linux userspace,
            // libc at link time (declarations only - the skeleton is
            // self-contained, no glibc headers needed to parse),
            // main entry, the POSIX subset's four primitives
            "// --- hosted runtime skeleton (S4-2, linux hosted) ---\n\
             // POSIX subset (decision 1): file/mmap/threads/time;\n\
             // static linking first; libc provides the definitions at\n\
             // link time (declarations only - self-contained)\n\
             typedef struct { volatile int64_t v; } atomic_cell;\n\
               // libc face (S4-2 contract: declarations only - the\n\
               // skeleton is self-contained, no glibc headers to parse;\n\
               // definitions at link time): malloc/free/abort (runtime)\n\
               // + strcmp/strlen/strcat (E1) + strstr/memcpy (E8 Str split)\n\
               // include flip broke the local hosted-check face 4 (no\n\
               // linux sysroot on this box) - restored 2026-12-19\n\
               extern void* malloc(size_t);\n\
               extern void free(void*);\n\
               extern void abort(void);\n\
               extern int strcmp(const char*, const char*);\n\
               extern size_t strlen(const char*);\n\
               extern char* strcat(char*, const char*);\n\
               extern char* strstr(const char*, const char*);\n\
               extern void* memcpy(void*, const void*, size_t);\n\
               static void* ls_alloc(size_t n) { return malloc(n); }\n\
             static void ls_free(void* p) { free(p); }\n\
              void ls_panic(const char* msg) { (void)msg; abort(); }\n\
              // atomic intrinsics (the unsafe primitive vocabulary; S3-1:\n\
              // order-parameterized)\n\
              static atomic_cell atomic_cell_new(int64_t v) { atomic_cell c; c.v = v; return c; }\n\
              static int64_t atomic_load_int64_t(volatile int64_t* p, int m) { return __atomic_load_n(p, m); }\n\
              static void atomic_store_int64_t(volatile int64_t* p, int64_t v, int m) { __atomic_store_n(p, v, m); }\n\
              static int64_t atomic_fetch_add_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_add(p, d, m); }\n\
              static int64_t atomic_fetch_sub_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_sub(p, d, m); }\n\
              static int64_t atomic_fetch_or_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_or(p, d, m); }\n\
              // mmio (volatile device access)\n\
              static uint8_t* mmio_new(uintptr_t base, uintptr_t len) { (void)len; return (uint8_t*)(base); }\n\
              static uint8_t mmio_load_u8(uint8_t* p) { return *(volatile uint8_t*)p; }\n\
              static void mmio_store_u8(uint8_t* p, uint8_t v) { *(volatile uint8_t*)p = v; }\n\
              static uint16_t mmio_load_u16(uint8_t* p) { return *(volatile uint16_t*)p; }\n\
              static void mmio_store_u16(uint8_t* p, uint16_t v) { *(volatile uint16_t*)p = v; }\n\
              static uint32_t mmio_load_u32(uint8_t* p) { return *(volatile uint32_t*)p; }\n\
              static void mmio_store_u32(uint8_t* p, uint32_t v) { *(volatile uint32_t*)p = v; }\n\
              // file\n\
             extern int file_open(const unsigned char*, int);\n\
             extern int file_read(int, unsigned char*, unsigned long);\n\
             extern int file_write(int, const unsigned char*, unsigned long);\n\
             extern int file_close(int);\n\
             // mmap\n\
             extern unsigned char* map_alloc(unsigned long, unsigned long, int);\n\
             extern int map_free(unsigned char*, unsigned long);\n\
             // time (struct declared here - self-contained)\n\
             struct ls_timespec { long tv_sec; long tv_nsec; };\n\
             extern int clock_gettime(int, struct ls_timespec*);\n\
             // the ms wrapper (the hosted runtime provides it - the\n\
             // shim's clock_now_ms)\n\
             static long long clock_now_ms(void) {\n\
                 struct ls_timespec ts;\n\
                 clock_gettime(0, &ts);\n\
                 return (long long)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;\n\
             }\n\
             // threads (the pthread bridge - L-Sys's cooperative\n\
             // spawn stays the language face; the hosted pthread\n\
             // bridge is the S4-9 true-concurrency face)\n\
             extern int thread_create(unsigned long*, const void*,\n\
                                     unsigned long (*)(unsigned long), unsigned long);\n\
             extern int thread_join(unsigned long, unsigned long*);\n\
             \n"
                .to_string()
        }
        CodegenTarget::Linux => {
            // the freestanding face: no libc - our own bump
            // allocator, the _start entry, the exit syscall
            "// --- no_std runtime skeleton (S2-2/S2-3, linux freestanding) ---\n\
         #include <stdint.h>\n\
         typedef struct { volatile int64_t v; } atomic_cell;\n\
         typedef void (*irq_fn)(atomic_cell*);\n\
         static irq_fn irq_vector[8] = {0};\n\
         void ls_exit(int code);\n\
         void _start(void);\n\
         int64_t main(void);\n\
         void raise_irq(uint32_t level, atomic_cell* cell);\n\
         static void irq_regs_init(void);\n\
         static char ls_heap[65536];\n\
         static size_t ls_heap_off = 0;\n\
         static void* ls_alloc(size_t n) {\n\
             size_t aligned = (ls_heap_off + 15) & ~(size_t)15;\n\
             if (aligned + n > sizeof(ls_heap)) { return 0; }\n\
             void* p = &ls_heap[aligned];\n\
             ls_heap_off = aligned + n;\n\
             return p;\n\
         }\n\
         static void ls_free(void* p) { (void)p; }\n\
         void ls_panic(const char* msg) { (void)msg; ls_exit(1); }\n\
         void ls_exit(int code) {\n\
             __asm__ volatile(\"mov %0, %%edi; mov $60, %%rax; syscall\"\n\
                 : : \"r\"(code) : \"rax\", \"rdi\");\n\
             __builtin_unreachable();\n\
         }\n\
         // atomic intrinsics (the unsafe primitive vocabulary; S3-1:\n\
         // order-parameterized)\n\
         static atomic_cell atomic_cell_new(int64_t v) { atomic_cell c; c.v = v; return c; }\n\
         static int64_t atomic_load_int64_t(volatile int64_t* p, int m) { return __atomic_load_n(p, m); }\n\
         static void atomic_store_int64_t(volatile int64_t* p, int64_t v, int m) { __atomic_store_n(p, v, m); }\n\
         static int64_t atomic_fetch_add_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_add(p, d, m); }\n\
          static int64_t atomic_fetch_sub_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_sub(p, d, m); }\n\
          static int64_t atomic_fetch_or_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_or(p, d, m); }\n\
          // spawn/join (S3-1): the cooperative run-to-completion runtime\n\
         #define LS_SPAWN_SLOTS 64\n\
         static int64_t ls_spawn_slots[LS_SPAWN_SLOTS];\n\
         static uint8_t ls_spawn_live[LS_SPAWN_SLOTS];\n\
         static int64_t ls_spawn_next = 0;\n\
         static int64_t ls_spawn_store(int64_t v) {\n\
             if (ls_spawn_next >= LS_SPAWN_SLOTS) { ls_panic(\"spawn slot exhausted\"); }\n\
             int64_t h = ls_spawn_next++;\n\
             ls_spawn_slots[h] = v; ls_spawn_live[h] = 1;\n\
             return h;\n\
         }\n\
         static int64_t ls_join(int64_t h) {\n\
             if (h < 0 || h >= ls_spawn_next || !ls_spawn_live[h]) { ls_panic(\"join: invalid or already joined\"); }\n\
             int64_t v = ls_spawn_slots[h];\n\
             ls_spawn_live[h] = 0;\n\
             return v;\n\
         }\n\
         // mmio (volatile device access)\n\
         static uint8_t* mmio_new(uintptr_t base, uintptr_t len) { (void)len; return (uint8_t*)(base); }\n\
          static uint8_t mmio_load_u8(uint8_t* p) { return *(volatile uint8_t*)p; }\n\
          static void mmio_store_u8(uint8_t* p, uint8_t v) { *(volatile uint8_t*)p = v; }\n\
          static uint16_t mmio_load_u16(uint8_t* p) { return *(volatile uint16_t*)p; }\n\
          static void mmio_store_u16(uint8_t* p, uint16_t v) { *(volatile uint16_t*)p = v; }\n\
          static uint32_t mmio_load_u32(uint8_t* p) { return *(volatile uint32_t*)p; }\n\
          static void mmio_store_u32(uint8_t* p, uint32_t v) { *(volatile uint32_t*)p = v; }\n\
          void raise_irq(uint32_t level, atomic_cell* cell) {\n\
             if (level < 8 && irq_vector[level]) { irq_vector[level](cell); }\n\
         }\n\
         void _start(void) { irq_regs_init(); ls_exit((int)main()); }\n\
         \n"
                .to_string()
        }
        CodegenTarget::Arm => {
            // T3: aarch64 (LP64; the freestanding face like
            // linux - the S2-2 link script cross-compiles)
            "// --- no_std runtime skeleton (S2-6, aarch64 freestanding) ---\n\
         #include <stdint.h>\n\
         typedef struct { volatile int64_t v; } atomic_cell;\n\
         typedef void (*irq_fn)(atomic_cell*);\n\
         static irq_fn irq_vector[8] = {0};\n\
         void ls_exit(int code);\n\
         void _start(void);\n\
         int64_t main(void);\n\
         void raise_irq(uint32_t level, atomic_cell* cell);\n\
         void irq_regs_init(void);\n\
         static char ls_heap[65536];\n\
         void ls_exit(int code) { while (1) {} }\n\
         void _start(void) { irq_regs_init(); ls_exit((int)main()); }\n\
         void raise_irq(uint32_t level, atomic_cell* cell) {\n\
             if (level < 8 && irq_vector[level]) { irq_vector[level](cell); }\n\
         }\n\
         static void* ls_alloc(size_t n) { static char b[65536]; static size_t o = 0;\n\
             if (o + n > 65536) return 0; void* p = b + o; o += n; return p; }\n\
         static void ls_free(void* p) { (void)p; }\n\
         void ls_panic(const char* msg) { (void)msg; while (1) {} }\n\
         static atomic_cell atomic_cell_new(int64_t v) { atomic_cell c; c.v = v; return c; }\n\
         static int64_t atomic_load_int64_t(volatile int64_t* p, int m) { return __atomic_load_n(p, m); }\n\
         static void atomic_store_int64_t(volatile int64_t* p, int64_t v, int m) { __atomic_store_n(p, v, m); }\n\
         static int64_t atomic_fetch_add_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_add(p, d, m); }\n\
          static int64_t atomic_fetch_sub_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_sub(p, d, m); }\n\
          static int64_t atomic_fetch_or_int64_t(volatile int64_t* p, int64_t d, int m) { return __atomic_fetch_or(p, d, m); }\n\
          // spawn/join (S3-1): the cooperative run-to-completion runtime\n\
         #define LS_SPAWN_SLOTS 64\n\
         static int64_t ls_spawn_slots[LS_SPAWN_SLOTS];\n\
         static uint8_t ls_spawn_live[LS_SPAWN_SLOTS];\n\
         static int64_t ls_spawn_next = 0;\n\
         static int64_t ls_spawn_store(int64_t v) {\n\
             if (ls_spawn_next >= LS_SPAWN_SLOTS) { ls_panic(\"spawn slot exhausted\"); }\n\
             int64_t h = ls_spawn_next++;\n\
             ls_spawn_slots[h] = v; ls_spawn_live[h] = 1;\n\
             return h;\n\
         }\n\
         static int64_t ls_join(int64_t h) {\n\
             if (h < 0 || h >= ls_spawn_next || !ls_spawn_live[h]) { ls_panic(\"join: invalid or already joined\"); }\n\
             int64_t v = ls_spawn_slots[h];\n\
             ls_spawn_live[h] = 0;\n\
             return v;\n\
         }\n\
          static uint8_t mmio_load_u8(volatile uint8_t* a) { return *a; }\n\
          static void mmio_store_u8(volatile uint8_t* a, uint8_t v) { *a = v; }\n\
          static uint16_t mmio_load_u16(volatile uint8_t* a) { return *(volatile uint16_t*)a; }\n\
          static void mmio_store_u16(volatile uint8_t* a, uint16_t v) { *(volatile uint16_t*)a = v; }\n\
          static uint32_t mmio_load_u32(volatile uint8_t* a) { return *(volatile uint32_t*)a; }\n\
          static void mmio_store_u32(volatile uint8_t* a, uint32_t v) { *(volatile uint32_t*)a = v; }\n\
         \n"
                .to_string()
        }
    }
}

/// Emit the whole program as C (the codegen entry).
pub fn emit_c(fprog: &Program) -> String {
    emit_c_target(fprog, CodegenTarget::Windows)
}

/// The static stack analysis (S2-4): per-function frame size
/// estimate (locals + args, 8 bytes per slot - the skeleton's
/// model) and the call graph's direct-recursion detection.
pub struct StackReport {
    /// fn name -> estimated frame bytes
    pub frames: Vec<(String, usize)>,
    /// the directly-recursive fns (call themselves) - each needs
    /// #[recursion(bound)] or the codegen refuses (E-LS-RECURSION's
    /// backend face)
    pub recursive: Vec<String>,
}

/// Walk the call graph: fn A calls fn B (a Call whose callee
/// resolves to B's name). Direct recursion = A -> A (the skeleton
/// detects direct only; the indirect face is S2-6's matrix).
pub fn stack_analysis(fprog: &Program) -> StackReport {
    let mut calls: Vec<(String, String)> = Vec::new();
    for item in &fprog.items {
        if let Item::Fn(f) = item {
            for stmt in &f.body.stmts {
                collect_calls_stmt(stmt, &f.name, &mut calls);
            }
            if let Some(tail) = &f.body.tail {
                collect_calls(tail, &f.name, &mut calls);
            }
        }
    }
    let mut recursive: Vec<String> = Vec::new();
    for (caller, callee) in &calls {
        if caller == callee && !recursive.contains(callee) {
            recursive.push(callee.clone());
        }
    }
    let mut frames: Vec<(String, usize)> = Vec::new();
    for item in &fprog.items {
        if let Item::Fn(f) = item {
            let mut size = f.params.len() * 8;
            for stmt in &f.body.stmts {
                size += stack_stmt(stmt);
            }
            if let Some(tail) = &f.body.tail {
                size += stack_expr(tail);
            }
            frames.push((f.name.clone(), size));
        }
    }
    StackReport { frames, recursive }
}

fn stack_stmt(stmt: &Stmt) -> usize {
    use Stmt::*;
    match stmt {
        Let { .. } => 8,
        BlockStmt(b, _) => {
            let mut n = 0;
            for s in &b.stmts {
                n += stack_stmt(s);
            }
            n
        }
        Region { body, .. } | Unsafe { body, .. } | ComptimeBlock(body, _) => {
            let mut n = 0;
            for s in &body.stmts {
                n += stack_stmt(s);
            }
            n
        }
        _ => 0,
    }
}

fn stack_expr(expr: &Expr) -> usize {
    use Expr::*;
    match expr {
        Call { args, .. } => args.iter().map(stack_expr).sum(),
        Binary { left, right, .. } => stack_expr(left) + stack_expr(right),
        Field(base, _, _) => stack_expr(base),
        _ => 0,
    }
}

fn collect_calls(expr: &Expr, caller: &str, calls: &mut Vec<(String, String)>) {
    use Expr::*;
    match expr {
        Call { callee, .. } => {
            if let Var(path) = callee.as_ref() {
                if let Some(name) = path.last() {
                    calls.push((caller.to_string(), name.clone()));
                }
            }
        }
        Binary { left, right, .. } => {
            collect_calls(left, caller, calls);
            collect_calls(right, caller, calls);
        }
        Field(base, _, _) => collect_calls(base, caller, calls),
        If {
            cond,
            then_blk,
            else_blk,
            ..
        } => {
            collect_calls(cond, caller, calls);
            collect_calls_block(then_blk, caller, calls);
            if let Some(b) = else_blk {
                collect_calls_block(b, caller, calls);
            }
        }
        While { cond, body, .. } => {
            collect_calls(cond, caller, calls);
            collect_calls_block(body, caller, calls);
        }
        For { iter, body, .. } => {
            collect_calls(iter, caller, calls);
            collect_calls_block(body, caller, calls);
        }
        Tuple(es, _) | Array(es, _) => {
            for e in es {
                collect_calls(e, caller, calls);
            }
        }
        // Match arms' calls: a refinement (the skeleton's _ arm
        // covers the common shapes)
        _ => {}
    }
}

fn collect_calls_block(b: &frontend::Block, caller: &str, calls: &mut Vec<(String, String)>) {
    for s in &b.stmts {
        collect_calls_stmt(s, caller, calls);
    }
    if let Some(t) = &b.tail {
        collect_calls(t, caller, calls);
    }
}

fn collect_calls_stmt(stmt: &Stmt, caller: &str, calls: &mut Vec<(String, String)>) {
    use Stmt::*;
    match stmt {
        Let { init, .. } => {
            if let Some(e) = init {
                collect_calls(e, caller, calls);
            }
        }
        ExprStmt(expr, _, _) => collect_calls(expr, caller, calls),
        BlockStmt(b, _) => {
            for s in &b.stmts {
                collect_calls_stmt(s, caller, calls);
            }
            if let Some(t) = &b.tail {
                collect_calls(t, caller, calls);
            }
        }
        Region { body, .. } | Unsafe { body, .. } | ComptimeBlock(body, _) => {
            for s in &body.stmts {
                collect_calls_stmt(s, caller, calls);
            }
        }
        _ => {}
    }
}

/// The #[recursion(bound = N)] bound of an fn (None when absent).
fn recursion_bound(f: &frontend::FnDef) -> Option<u32> {
    for a in &f.attrs {
        if a.name == "recursion" {
            if let frontend::AttrKind::Paren(args) = &a.kind {
                for arg in args {
                    if arg.name.as_deref() == Some("bound") {
                        if let frontend::AttrArgValue::Expr(frontend::Expr::Lit(
                            frontend::Literal::Int(v),
                        )) = &arg.value
                        {
                            return Some(*v as u32);
                        }
                    }
                }
            }
        }
    }
    None
}

/// The LLP64/LP64 data-model check (S2-6's T2/T3 checker face):
/// the emission must use fixed-width types (int64_t etc.) - a bare
/// `long`/`int` in the emitted C would mean LLP64 (windows) vs LP64
/// (linux/aarch64) drift. The check scans the emission.
pub fn data_model_check(c: &str) -> Vec<String> {
    let mut leaks = Vec::new();
    for (i, line) in c.lines().enumerate() {
        let code = line.trim_start();
        if code.starts_with("//") {
            continue;
        }
        for bad in ["long ", "long\t", " int ", " int\t"] {
            if code.contains(bad)
                && !code.contains("int64_t")
                && !code.contains("uint8_t")
                && !code.contains("size_t")
                && !code.contains("(int)")
                && !code.contains("(intptr_t)")
                && !code.contains("int main")
            {
                leaks.push(format!("line {}: bare type leak: {}", i + 1, code.trim()));
                break;
            }
        }
    }
    leaks
}

/// Emit the whole program as C for a target (the codegen entry
/// with the target face).
pub fn emit_c_target(fprog: &Program, target: CodegenTarget) -> String {
    let mut out = String::new();
    out.push_str("// @generated by ls-sem codegen (S2-1 skeleton) - DO NOT EDIT\n");
    // the freestanding face has no libc headers (S2-2; S2-6 adds
    // arm/aarch64 to the freestanding family); the hosted face is
    // self-contained too (S4-2 contract: libc declarations only, no
    // glibc headers to parse - so clang -target x86_64-linux-gnu -c
    // needs no linux sysroot and the local hosted-check face 4 stays
    // green; only the windows face parses libc headers, the local
    // MSVC headers)
    if matches!(target, CodegenTarget::Windows) {
        out.push_str("#include <stdint.h>\n#include <stdbool.h>\n#include <stddef.h>\n#include <stdlib.h>\n#include <string.h>\n\n");
    } else {
        out.push_str("#include <stdint.h>\n#include <stdbool.h>\n#include <stddef.h>\n\n");
    }
    // the no_std runtime skeleton: allocator stubs + panic + intrinsics
    out.push_str(&runtime_prelude(target));
    // S4-2: the hosted face emits rawptr as real C pointers (libc
    // calls type-check); the freestanding faces keep integer addresses
    let hosted = matches!(target, CodegenTarget::HostedLinux);
    // functions (Item::Fn) and structs (Item::Struct) in item order
    let mut irq_regs: Vec<(u32, String)> = Vec::new();
    'item: for item in &fprog.items {
        match item {
            Item::Struct(s) => {
                out.push_str(&format!("\nstruct {} {{\n", s.name));
                for f in &s.fields {
                    if let frontend::Field::Named { name, ty, .. } = f {
                        // C arrays: the brackets ride after the name
                        let ft = c_type(ty, hosted);
                        if let Some(open) = ft.find('[') {
                            let (base, dims) = ft.split_at(open);
                            out.push_str(&format!("    {} {}{};\n", base.trim(), name, dims));
                        } else {
                            out.push_str(&format!("    {} {};\n", ft, name));
                        }
                    }
                }
                out.push_str("};\n");
            }
            Item::Fn(f) => {
                // an #[irq(level = N)] fn is an ISR: emitted under
                // irq_isr_<level> and registered in the vector table
                // (the raise_irq dispatch's target)
                if let Some(level) = irq_level(f) {
                    let structs = build_struct_map(fprog);
                    let enum_map = build_enum_map(fprog);
                    out.push_str(&format!("\nvoid irq_isr_{}(", level));
                    let args: Vec<String> = f
                        .params
                        .iter()
                        .map(|p| format!("{} {}", fn_type(&p.ty, &structs, &enum_map, hosted), p.name))
                        .collect();
                    out.push_str(&args.join(", "));
                    out.push_str(") {\n");
                    let str_vars = collect_str_vars(&f.body.stmts);
                    for stmt in &f.body.stmts {
                        emit_stmt(stmt, &mut out, &structs, hosted, &str_vars, &enum_map);
                    }
                    // S2-fix: a genuine (semicolon-less) tail in an ISR
                    // body - the ISR returns void, so emit it
                    // statement-shaped (control-flow tails) or as a
                    // (void)expr; value tail.
                    if let Some(t) = &f.body.tail {
                        if matches!(
                            &**t,
                            frontend::Expr::If { .. }
                                | frontend::Expr::While { .. }
                                | frontend::Expr::For { .. }
                        ) {
                            emit_stmt(
                                &Stmt::ExprStmt((**t).clone(), frontend::Span::new(0, 0), true),
                                &mut out,
                                &structs,
                                hosted,
                                &str_vars,
                                &enum_map,
                            );
                        } else {
                            out.push_str(&format!("    (void){};\n", emit_expr(t, &structs, &str_vars, &enum_map)));
                        }
                    }
                    out.push_str("}\n");
                    irq_regs.push((level, format!("irq_isr_{}", level)));
                    continue 'item;
                }
                // S2-4: the recursion guard - a direct-recursive fn
                // needs #[recursion(bound = N)]; the bound rides as a
                // depth counter in C (the static analysis's runtime
                // face). Without the attr the codegen refuses
                // (E-LS-RECURSION's backend face).
                let report = stack_analysis(fprog);
                if report.recursive.contains(&f.name) {
                    if recursion_bound(f).is_none() {
                        eprintln!(
                            "ls-sem codegen: E-LS-RECURSION (backend face): \
                             fn {} is directly recursive without #[recursion(bound)]",
                            f.name
                        );
                        return String::new();
                    }
                    out.push_str(&format!("static int {}_depth = 0;\n", f.name));
                }
                // main carries its value in the exit code (the
                // windows face's observable-output channel); the linux
                // face routes main's value through _start -> ls_exit
                let structs = build_struct_map(fprog);
                let enum_map = build_enum_map(fprog);
                let is_main = f.name == "main";
                let ret = if is_main
                    && !matches!(target, CodegenTarget::Linux | CodegenTarget::Arm)
                {
                    // windows + hosted: main's value rides the exit code
                    "int".into()
                } else {
                    f.ret.as_ref().map(|t| fn_type(t, &structs, &enum_map, hosted)).unwrap_or_else(|| "void".into())
                };
                out.push_str(&format!("\n{} {}(\n", ret, f.name));
                let args: Vec<String> = f
                    .params
                    .iter()
                    .map(|p| format!("{} {}", fn_type(&p.ty, &structs, &enum_map, hosted), p.name))
                    .collect();
                out.push_str(&args.join(", "));
                out.push_str(") {\n");
                if report.recursive.contains(&f.name) {
                    let bound = recursion_bound(f).unwrap_or(1024);
                    out.push_str(&format!(
                        "    if (++{}_depth > {}) {{ ls_panic(\"recursion bound\"); }}\n",
                        f.name, bound
                    ));
                }
                let str_vars = collect_str_vars(&f.body.stmts);
                let mut return_emitted = false;
                // the conv layer wraps an if-tail fn body in a
                // BlockStmt: unwrap it (the value-returning if)
                if f.body.stmts.len() == 1 {
                    if let Stmt::BlockStmt(b, _) = &f.body.stmts[0] {
                        if let Some(Expr::If { .. }) = b.tail.as_deref() {
                            if let Expr::If {
                                cond,
                                then_blk,
                                else_blk,
                                ..
                            } = &**b.tail.as_ref().unwrap()
                            {
                                out.push_str(&format!(
                                    "    if ({}) {{\n",
                                    emit_expr(cond, &structs, &str_vars, &enum_map)
                                ));
                                for s in &then_blk.stmts {
                                    emit_stmt(s, &mut out, &structs, hosted, &str_vars, &enum_map);
                                }
                                out.push_str(&format!(
                                    "    return {};\n",
                                    emit_block_tail(then_blk, &structs, &str_vars, &enum_map)
                                ));
                                if let Some(eb) = else_blk {
                                    out.push_str("    } else {\n");
                                    for s in &eb.stmts {
                                        emit_stmt(s, &mut out, &structs, hosted, &str_vars, &enum_map);
                                    }
                                    out.push_str(&format!(
                                        "    return {};\n",
                                        emit_block_tail(eb, &structs, &str_vars, &enum_map)
                                    ));
                                } else {
                                    out.push_str("    } else {\n    return 0;\n");
                                }
                                out.push_str("    }\n");
                                return_emitted = true;
                            }
                        }
                    }
                }
                if !return_emitted {
                    for stmt in &f.body.stmts {
                        emit_stmt(stmt, &mut out, &structs, hosted, &str_vars, &enum_map);
                    }
                }
                if !return_emitted {
                    if let Some(tail) = &f.body.tail {
                        use Expr::*;
                        // a control-flow tail (the conv layer extracts
                        // if/while-expression tails): emit as statements
                        if matches!(&**tail, While { .. } | For { .. }) {
                            emit_stmt(
                                &Stmt::ExprStmt((**tail).clone(), frontend::Span::new(0, 0), true),
                                &mut out,
                                &structs,
                                hosted,
                                &str_vars,
                                &enum_map,
                            );
                        } else if matches!(&**tail, If { .. }) {
                            // an if-tail in a value-returning fn: each
                            // branch returns its value
                            if let If {
                                cond,
                                then_blk,
                                else_blk,
                                ..
                            } = &**tail
                            {
                                out.push_str(&format!(
                                    "    if ({}) {{\n",
                                    emit_expr(cond, &structs, &str_vars, &enum_map)
                                ));
                                for s in &then_blk.stmts {
                                    emit_stmt(s, &mut out, &structs, hosted, &str_vars, &enum_map);
                                }
                                out.push_str(&format!(
                                    "    return {};\n",
                                    emit_block_tail(then_blk, &structs, &str_vars, &enum_map)
                                ));
                                if let Some(b) = else_blk {
                                    out.push_str("    } else {\n");
                                    for s in &b.stmts {
                                        emit_stmt(s, &mut out, &structs, hosted, &str_vars, &enum_map);
                                    }
                                    out.push_str(&format!(
                                        "    return {};\n",
                                        emit_block_tail(b, &structs, &str_vars, &enum_map)
                                    ));
                                } else {
                                    out.push_str("    } else {\n    return 0;\n");
                                }
                                out.push_str("    }\n");
                            }
                        } else {
                            let tail_c = emit_expr(tail, &structs, &str_vars, &enum_map);
                            let tail_c = if is_main
                                && !matches!(target, CodegenTarget::Linux
                                    | CodegenTarget::Arm)
                            {
                                format!("(int)({})", tail_c)
                            } else {
                                tail_c
                            };
                            out.push_str(&format!("    return {};\n", tail_c));
                        }
                    } else if ret != "void" && f.body.stmts.is_empty() {
                        // a fallthrough return only when the body emitted
                        // no return of its own (a block-with-tail returns)
                        out.push_str("    return 0;\n");
                    }
                }
                out.push_str("}\n");
            }
            Item::Enum(e) => {
                // E7-Payload: a payload-bearing enum's runtime form is
                // tag + one slot per payload position (max arity across
                // variants; a slot's C type comes from the first
                // variant declaring it). C's struct/enum share one tag
                // namespace, so the struct replaces the tag enum (a
                // bare discriminant enum stays the payload-free form).
                let max_arity = e.variants.iter().map(|v| v.payload.len()).max().unwrap_or(0);
                if max_arity > 0 {
                    out.push_str(&format!("\nstruct {} {{\n    int64_t tag;\n", e.name));
                    for i in 0..max_arity {
                        let slot_ty = e
                            .variants
                            .iter()
                            .find_map(|v| {
                                v.payload.get(i).map(|t| c_type(t, hosted))
                            })
                            .unwrap_or_else(|| "int64_t".into());
                        out.push_str(&format!("    {} p{};\n", slot_ty, i));
                    }
                    out.push_str("};\n");
                } else {
                    out.push_str(&format!("\nenum {} {{\n", e.name));
                    for (i, v) in e.variants.iter().enumerate() {
                        out.push_str(&format!("    {} = {},\n", v.name, i));
                    }
                    out.push_str("};\n");
                }
            }
            _ => {} // modules/consts: the skeleton skips
        }
    }
    // the IRQ vector table (the raise_irq dispatch's target; the
    // linux face's kernel face)
    if target == CodegenTarget::Linux {
        out.push_str("\n// --- the static stack analysis (S2-4) ---\n");
        let report = stack_analysis(fprog);
        out.push_str("// fn frame estimate (bytes; locals + params, 8/slot)\n");
        for (name, size) in &report.frames {
            out.push_str(&format!("//   {} : {} bytes\n", name, size));
        }
        if !report.recursive.is_empty() {
            out.push_str("// direct recursion (depth-guarded by #[recursion(bound)]):\n");
            for name in &report.recursive {
                out.push_str(&format!("//   {} : depth-guarded\n", name));
            }
        }
        out.push_str("\n");
        out.push_str("\n// --- the IRQ registrations (S2-3) ---\n");
        out.push_str(
            "static void irq_register(uint32_t level, irq_fn fn) { irq_vector[level] = fn; }\n",
        );
        out.push_str("static void irq_regs_init(void) {\n");
        for (level, name) in &irq_regs {
            out.push_str(&format!("    irq_register({}, {});\n", level, name));
        }
        out.push_str("}\n");
        out.push_str("\n");
    }
    out
}

/// The #[irq(level = N)] level of an fn (None when it is not an ISR).
fn irq_level(f: &frontend::FnDef) -> Option<u32> {
    for a in &f.attrs {
        if a.name == "irq" {
            if let frontend::AttrKind::Paren(args) = &a.kind {
                for arg in args {
                    if arg.name.as_deref() == Some("level") {
                        if let frontend::AttrArgValue::Expr(frontend::Expr::Lit(
                            frontend::Literal::Int(v),
                        )) = &arg.value
                        {
                            return Some(*v as u32);
                        }
                    }
                }
            }
        }
    }
    None
}
