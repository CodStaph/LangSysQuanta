//! interpreter.rs — M4 reference interpreter (F0 subset, small-step semantics).
//!
//! SP4: A reference interpreter for the F0 subset of L-Sys.
//! F0 = single-threaded, no unsafe/spawn/shared/atom/static/recursive,
//! retains let/move/read/write, region/alloc/borrow/freeze/recover,
//! drop, call/return, Array/Slice, struct/enum/match.
//!
//! The interpreter runs F0 programs step-by-step and produces a result
//! (value or trap). The differential test harness compares the interpreter's
//! accept/reject with the checker's verdict.

use std::cell::RefCell;
use std::collections::BTreeMap;
use std::fmt;
use std::rc::Rc;

use crate::frontend::{self, Expr, Item, Program, Stmt as FStmt, Ty as FTy};

// ---------------------------------------------------------------------------
// Core values
// ---------------------------------------------------------------------------

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum Value {
    Unit,
    Int(i64),
    Bool(bool),
    Str(String),
    Char(char),
    /// Struct value: field name -> value
    Struct(BTreeMap<String, Value>),
    /// Array value: fixed-length vec
    /// SD4 (08 milestone): array of values - shared mutable storage
    /// (Rc<RefCell>): element stores through one alias are visible to all
    /// aliases - the single-threaded model of shared visibility.
    Array(std::rc::Rc<std::cell::RefCell<Vec<Value>>>),
    /// Slice value: reference to array portion (start, end)
    Slice {
        data: Vec<Value>,
        start: usize,
        end: usize,
    },
    /// Tuple value
    Tuple(Vec<Value>),
    /// Enum variant: name + payload values
    Variant {
        name: String,
        payload: Vec<Value>,
    },
    /// SD4 (08 milestone): atomic cell - the runtime twin of
    /// `shared[Atomic[T]]`. A shared mutable cell (Rc<RefCell>): all
    /// aliases of one declaration see one location - the single-
    /// threaded model of shared visibility. The ordering surface is
    /// statically gated (eff(Atomic)); RMW semantics are mirrored
    /// (borrow conflict traps = the atomically-undefined overlap).
    Atomic(std::rc::Rc<std::cell::RefCell<i64>>),
    /// SD4: order token (`Order.SeqCst` path value).
    Order(String),
    /// S1-5 (09 plan): a spawn handle - the id of a completed (run-to-
    /// completion reference model) task's result. `join(h)` retrieves it.
    Handle(u64),
    /// SD6 (08 milestone): typed MMIO window value - base + size
    /// (the fake MMIO address space's window; UB-11 face: typed
    /// MMIO access cannot alias-UB - the window is type-fixed).
    Mmio {
        base: i64,
        size: usize,
    },
    /// Function closure (name + captured env)
    Func {
        name: String,
        env: Env,
    },
}

impl Value {
    pub fn ty(&self) -> &'static str {
        match self {
            Value::Unit => "Unit",
            Value::Int(_) => "Int",
            Value::Bool(_) => "Bool",
            Value::Str(_) => "Str",
            Value::Char(_) => "Char",
            Value::Struct(_) => "Struct",
            Value::Array(_) => "Array",
            Value::Slice { .. } => "Slice",
            Value::Tuple(_) => "Tuple",
            Value::Variant { .. } => "Variant",
            Value::Atomic(_) => "Atomic",
            Value::Handle(_) => "Handle",
            Value::Order(_) => "Order",
            Value::Mmio { .. } => "Mmio",
            Value::Func { .. } => "Fn",
        }
    }
}

impl fmt::Display for Value {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Value::Unit => write!(f, "()"),
            Value::Int(n) => write!(f, "{}", n),
            Value::Bool(b) => write!(f, "{}", b),
            Value::Str(s) => write!(f, "{:?}", s),
            Value::Char(c) => write!(f, "'{}'", c),
            Value::Struct(fields) => {
                let parts: Vec<String> = fields
                    .iter()
                    .map(|(k, v)| format!("{}: {}", k, v))
                    .collect();
                write!(f, "{{ {} }}", parts.join(", "))
            }
            Value::Array(items) => {
                let parts: Vec<String> = items.borrow().iter().map(|v| v.to_string()).collect();
                write!(f, "[{}]", parts.join(", "))
            }
            Value::Slice { data, start, end } => {
                let parts: Vec<String> = data[*start..*end].iter().map(|v| v.to_string()).collect();
                write!(f, "[{}]", parts.join(", "))
            }
            Value::Tuple(items) => {
                let parts: Vec<String> = items.iter().map(|v| v.to_string()).collect();
                write!(f, "({})", parts.join(", "))
            }
            Value::Variant { name, payload } => {
                let parts: Vec<String> = payload.iter().map(|v| v.to_string()).collect();
                write!(f, "{}.({})", name, parts.join(", "))
            }
            Value::Atomic(c) => write!(f, "Atomic({})", c.borrow()),
            Value::Handle(h) => write!(f, "Handle({})", h),
            Value::Order(o) => write!(f, "Order.{}", o),
            Value::Mmio { base, size } => write!(f, "Mmio[{}..{}]", base, base + *size as i64),
            Value::Func { name, .. } => write!(f, "<fn {}>", name),
        }
    }
}

// ---------------------------------------------------------------------------
// Environment: variable bindings -> values
// ---------------------------------------------------------------------------

pub type Env = BTreeMap<String, Value>;

// ---------------------------------------------------------------------------
// Interpreter state
// ---------------------------------------------------------------------------

#[derive(Clone, Debug)]
pub struct InterpState {
    pub env: Env,
    pub functions: BTreeMap<String, FunctionDef>,
    /// SD3 (08 §1 P-A): extern declarations — the module's view of the
    /// host-ABI table. Calls to these names dispatch to the interpreter's
    /// built-in host table (the base host-ABI table's isomorphic
    /// predecessor, 07 §3.1 R2).
    pub externs: BTreeMap<String, frontend::ExternDef>,
    /// SD5 (08 s1): ISR registry - irq level -> handler fn name
    /// (from #[irq(level = N)] fn decls; raise_irq dispatches here).
    pub isrs: BTreeMap<u64, String>,
    /// SD6 (08 s1): fake MMIO register file - address(u64) -> value,
    /// the interpreter's fake MMIO address space (07 s3.3 R4 pilot;
    /// typed Mmio[T] values index into it after window checks).
    pub mmio_regs: BTreeMap<i64, i64>,
    pub structs: BTreeMap<String, Vec<(String, String)>>, // name -> [(field_name, field_ty)]
    /// S1-1 (09 plan): runtime call depth (UB-13 agent depth budget -
    /// the runtime face of the stack-bound check; unconditional
    /// recursion traps here instead of overflowing the thread stack).
    pub call_depth: u32,
    /// S1-3 (09 plan): duplicate function names detected at load (the
    /// runtime face of E-LS-DUP - the linker would reject these; the
    /// interpreter traps instead of silently overwriting).
    pub duplicate_fns: Vec<String>,
    /// S1-5 (09 plan): spawn handle table (T2 concurrency face -
    /// handle id -> completed task result; run-to-completion model).
    pub task_results: BTreeMap<u64, Value>,
    /// S1-5: next spawn handle id.
    pub next_handle: u64,
    pub enums: BTreeMap<String, Vec<String>>, // name -> [variant_name]
    pub step_count: u64,
}

#[derive(Clone, Debug)]
pub struct FunctionDef {
    pub name: String,
    pub params: Vec<(String, String)>, // (name, type_name)
    pub body: Vec<FStmt>,
    pub tail: Option<Expr>, // tail expression of function body
}

#[derive(Clone, Debug)]
pub enum InterpResult {
    /// Program completed successfully with a value
    Value(Value),
    /// Program trapped (runtime error)
    Trap(String),
    /// Program diverged (step limit exceeded)
    Diverge,
}

// ---------------------------------------------------------------------------
// Interpreter
// ---------------------------------------------------------------------------

pub struct Interpreter {
    state: InterpState,
    step_limit: u64,
}

impl Interpreter {
    pub fn new() -> Self {
        Self {
            state: InterpState {
                env: Env::new(),
                functions: BTreeMap::new(),
                externs: BTreeMap::new(),
                isrs: BTreeMap::new(),
                mmio_regs: BTreeMap::new(),
                structs: BTreeMap::new(),
                call_depth: 0,
                duplicate_fns: Vec::new(),
                task_results: BTreeMap::new(),
                next_handle: 0,
                enums: BTreeMap::new(),
                step_count: 0,
            },
            step_limit: 100_000,
        }
    }

    pub fn with_step_limit(mut self, limit: u64) -> Self {
        self.step_limit = limit;
        self
    }

    /// Load a F0 program into the interpreter.
    pub fn load(&mut self, program: &Program) {
        for item in &program.items {
            match item {
                Item::Struct(s) => {
                    let fields: Vec<(String, String)> = s
                        .fields
                        .iter()
                        .filter_map(|f| match f {
                            frontend::Field::Named { name, ty, .. } => {
                                Some((name.clone(), ty_name(ty)))
                            }
                            _ => None,
                        })
                        .collect();
                    self.state.structs.insert(s.name.clone(), fields);
                }
                Item::Enum(e) => {
                    let variants: Vec<String> = e.variants.iter().map(|v| v.name.clone()).collect();
                    self.state.enums.insert(e.name.clone(), variants);
                }
                Item::Fn(f) => {
                    // SD5: ISR declarations register level -> handler.
                    for attr in &f.attrs {
                        if attr.name == "irq" {
                            if let frontend::AttrKind::Paren(args) = &attr.kind {
                                for arg in args {
                                    if arg.name.as_deref() == Some("level") {
                                        if let frontend::AttrArgValue::Expr(frontend::Expr::Lit(
                                            frontend::Literal::Int(n),
                                        )) = &arg.value
                                        {
                                            if *n >= 0 {
                                                self.state.isrs.insert(*n as u64, f.name.clone());
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    let params: Vec<(String, String)> = f
                        .params
                        .iter()
                        .map(|p| (p.name.clone(), ty_name(&p.ty)))
                        .collect();
                    if self.state.functions.contains_key(&f.name) {
                        self.state.duplicate_fns.push(f.name.clone());
                    }
                    self.state.functions.insert(
                        f.name.clone(),
                        FunctionDef {
                            name: f.name.clone(),
                            params,
                            body: f.body.stmts.clone(),
                            tail: f.body.tail.as_ref().map(|e| (**e).clone()),
                        },
                    );
                }
                Item::ComptimeFn(f) => {
                    let params: Vec<(String, String)> = f
                        .params
                        .iter()
                        .map(|p| (p.name.clone(), ty_name(&p.ty)))
                        .collect();
                    if self.state.functions.contains_key(&f.name) {
                        self.state.duplicate_fns.push(f.name.clone());
                    }
                    self.state.functions.insert(
                        f.name.clone(),
                        FunctionDef {
                            name: f.name.clone(),
                            params,
                            body: f.body.stmts.clone(),
                            tail: f.body.tail.as_ref().map(|e| (**e).clone()),
                        },
                    );
                }
                // SD3: extern declarations bind names into the host table.
                Item::Extern(e) => {
                    self.state.externs.insert(e.name.clone(), e.clone());
                }
                _ => {}
            }
        }
    }

    /// Run the program to completion.
    pub fn run(&mut self, program: &Program) -> InterpResult {
        self.load(program);
        // S1-3 (09 plan): E-LS-DUP runtime face - duplicate function
        // definitions trap (the checker rejects them statically; the
        // interpreter must not silently keep the last definition).
        if !self.state.duplicate_fns.is_empty() {
            return InterpResult::Trap(format!(
                "duplicate function definition `{}` (E-LS-DUP)",
                self.state.duplicate_fns[0]
            ));
        }
        // Find the entry function (convention: "main" preferred, else first fn)
        match entry_name(program) {
            Some(name) => self.call_function(&name, Vec::new()),
            None => InterpResult::Trap("no entry function found".to_string()),
        }
    }

    /// Call a function with arguments.
    fn call_function(&mut self, name: &str, args: Vec<Value>) -> InterpResult {
        // S1-1 (09 plan): UB-13 runtime depth budget - unconditional
        // recursion traps here (a clean trap, not a thread stack
        // overflow); legit deep-but-finite recursion stays well under.
        self.state.call_depth += 1;
        if self.state.call_depth > 32 {
            self.state.call_depth -= 1;
            return InterpResult::Trap(
                "runtime call depth budget exceeded (UB-13 stack bound)".to_string(),
            );
        }
        // SD3 (08 ﾧ1 P-A): extern names dispatch to the built-in host
        // table before local functions (declaration validation rejects
        // name clashes, so the two namespaces cannot collide).
        if let Some(def) = self.state.externs.get(name).cloned() {
            self.state.call_depth -= 1;
            return self.call_host(name, &def, args);
        }
        let def = match self.state.functions.get(name) {
            Some(d) => d.clone(),
            None => {
                self.state.call_depth -= 1;
                return InterpResult::Trap(format!("unknown function `{}`", name));
            }
        };
        if def.params.len() != args.len() {
            self.state.call_depth -= 1;
            return InterpResult::Trap(format!(
                "function `{}` expects {} args, got {}",
                name,
                def.params.len(),
                args.len()
            ));
        }
        let mut env = Env::new();
        for ((pname, _), arg) in def.params.iter().zip(args.iter()) {
            env.insert(pname.clone(), arg.clone());
        }
        let saved_env = std::mem::replace(&mut self.state.env, env);
        let result = self.exec_block(&def.body);
        let result = match result {
            InterpResult::Value(Value::Unit) => {
                // Check for tail expression
                match &def.tail {
                    Some(expr) => self.eval_expr(expr),
                    None => InterpResult::Value(Value::Unit),
                }
            }
            other => other,
        };
        self.state.env = saved_env;
        self.state.call_depth -= 1;
        result
    }

    fn call_atomic(
        &mut self,
        method: &str,
        cell: &Rc<RefCell<i64>>,
        args: Vec<Value>,
    ) -> InterpResult {
        // Honest single-threaded atomicity: an overlapping borrow
        // (a re-entrant RMW on the same cell) is the undefined case -
        // trap rather than panic.
        let mut b = match cell.try_borrow_mut() {
            Ok(b) => b,
            Err(_) => {
                return InterpResult::Trap(format!(
                    "`{}` on an already-borrowed atomic cell (overlap = UB)",
                    method
                ));
            }
        };
        match method {
            "load" => {
                if args.len() != 1 {
                    drop(b);
                    return InterpResult::Trap(format!(
                        "`load` expects (order), got {}",
                        args.len()
                    ));
                }
                drop(b);
                InterpResult::Value(Value::Int(*cell.borrow()))
            }
            "store" => {
                if args.len() != 2 {
                    drop(b);
                    return InterpResult::Trap(format!(
                        "`store` expects (value, order), got {}",
                        args.len()
                    ));
                }
                let v = match &args[0] {
                    Value::Int(n) => *n,
                    other => {
                        drop(b);
                        return InterpResult::Trap(format!(
                            "`store` expects an Int value, found `{}`",
                            other.ty()
                        ));
                    }
                };
                *b = v;
                InterpResult::Value(Value::Unit)
            }
            "fetch_add" | "fetch_or" | "fetch_sub" => {
                if args.len() != 2 {
                    drop(b);
                    return InterpResult::Trap(format!(
                        "`{}` expects (value, order), got {}",
                        method,
                        args.len()
                    ));
                }
                let v = match &args[0] {
                    Value::Int(n) => *n,
                    other => {
                        drop(b);
                        return InterpResult::Trap(format!(
                            "`{}` expects an Int value, found `{}`",
                            method,
                            other.ty()
                        ));
                    }
                };
                let old = *b;
                let new = match method {
                    "fetch_add" => old.checked_add(v),
                    "fetch_or" => Some(old | v),
                    _ => old.checked_sub(v),
                };
                match new {
                    Some(n) => {
                        *b = n;
                        // RMW: the caller observes the pre-op value.
                        InterpResult::Value(Value::Int(old))
                    }
                    None => {
                        drop(b);
                        InterpResult::Trap(format!("`{}` overflows", method))
                    }
                }
            }
            _ => InterpResult::Trap(format!("unknown atomic method `{}`", method)),
        }
    }

    fn call_host(
        &mut self,
        name: &str,
        def: &frontend::ExternDef,
        args: Vec<Value>,
    ) -> InterpResult {
        // Runtime binding mirror (arity + param types); a mismatch here
        // is a host-integration bug, caught statically by the checker.
        if args.len() != def.params.len() {
            return InterpResult::Trap(format!(
                "host binding: `{}` expects {} argument(s), got {}",
                name,
                def.params.len(),
                args.len()
            ));
        }
        for (param, arg) in def.params.iter().zip(args.iter()) {
            let want = ty_name(&param.ty);
            let got = arg.ty();
            if want != got {
                return InterpResult::Trap(format!(
                    "host binding: `{}` argument `{}` expects `{}`, found `{}",
                    name, param.name, want, got
                ));
            }
        }
        match name {
            // Built-in host table (pilot surface; the base M1 seam will
            // export a versioned table — same call shape).
            "host_puts" => {
                if let Value::Str(s) = &args[0] {
                    println!("[host] {}", s);
                }
                InterpResult::Value(Value::Unit)
            }
            "host_add" => {
                let a = match &args[0] {
                    Value::Int(n) => *n,
                    other => {
                        return InterpResult::Trap(format!(
                            "host binding: `host_add` argument 0 expects `Int`, found `{}",
                            other.ty()
                        ));
                    }
                };
                let b = match &args[1] {
                    Value::Int(n) => *n,
                    other => {
                        return InterpResult::Trap(format!(
                            "host binding: `host_add` argument 1 expects `Int`, found `{}",
                            other.ty()
                        ));
                    }
                };
                InterpResult::Value(Value::Int(a + b))
            }
            other => InterpResult::Trap(format!(
                "host table has no entry `{}` (declared extern without a host body)",
                other
            )),
        }
    }

    /// Execute a block (list of statements).
    fn exec_block(&mut self, stmts: &[FStmt]) -> InterpResult {
        for stmt in stmts {
            match self.exec_stmt(stmt) {
                InterpResult::Value(_) => {} // expression statement, discard result
                InterpResult::Trap(e) => return InterpResult::Trap(e),
                InterpResult::Diverge => return InterpResult::Diverge,
            }
        }
        // S1-5 defect fix: the tail-expression re-evaluation here was a
        // DOUBLE EVALUATION under the split-convention bodies (stmts hold
        // statements; the tail lives in `tail`, evaluated by callers -
        // call_function / the BlockStmt arm). A body ending in a plain
        // `expr;` statement got its last statement evaluated twice (the
        // spawn trial stone measured a spawned +10 twice: cell 20 instead
        // of 10). The split convention makes this re-evaluation both
        // wrong and redundant - removed.
        InterpResult::Value(Value::Unit)
    }

    /// Execute a single statement.
    fn exec_stmt(&mut self, stmt: &FStmt) -> InterpResult {
        self.state.step_count += 1;
        if self.state.step_count > self.step_limit {
            return InterpResult::Diverge;
        }
        match stmt {
            FStmt::Let { name, ty, init, .. } => {
                let value = match init {
                    Some(e) => match self.eval_expr(e) {
                        InterpResult::Value(v) => v,
                        other => return other,
                    },
                    None => Value::Unit,
                };
                self.state.env.insert(name.clone(), value);
                InterpResult::Value(Value::Unit)
            }
            FStmt::ExprStmt(expr, _, _) => self.eval_expr(expr),
            FStmt::BlockStmt(block, _) => {
                // Block statements from the block-expr path (if/while/
                // for/loop/match as statements) carry their expression
                // in `tail` with empty stmts; function bodies carry
                // their result as an ExprStmt tail (handled by
                // exec_block). Evaluate the block tail when the stmts
                // produced no value (the block_expr shape).
                let r = self.exec_block(&block.stmts);
                if let (Some(tail), InterpResult::Value(Value::Unit)) = (&block.tail, &r) {
                    self.eval_expr(tail)
                } else {
                    r
                }
            }
            FStmt::Region { body, .. } => self.exec_block(&body.stmts),
            FStmt::ComptimeBlock(body, _) => self.exec_block(&body.stmts),
            FStmt::Drop(_, _) => InterpResult::Value(Value::Unit),
            FStmt::Defer(_, _) => InterpResult::Value(Value::Unit),
            _ => InterpResult::Value(Value::Unit),
        }
    }

    /// Evaluate an expression.
    fn eval_expr(&mut self, expr: &Expr) -> InterpResult {
        self.state.step_count += 1;
        if self.state.step_count > self.step_limit {
            return InterpResult::Diverge;
        }
        match expr {
            Expr::Lit(lit) => InterpResult::Value(convert_lit(lit)),
            Expr::Var(path) => {
                let name = path.last().unwrap();
                match self.state.env.get(name) {
                    Some(v) => InterpResult::Value(v.clone()),
                    None => {
                        // F0 dynamic-surface boundary (spec/f0.md §3): generic
                        // enums / boxing (Option/Result/Box), type-as-value
                        // (USize.MAX), region-allocator values (`heap`) and
                        // generic-region names are B-LS / F0-OUTSIDE constructs
                        // with no runtime binding in the small-step model. The
                        // differential harness must classify these as surface
                        // gaps ("unsupported"), not as name errors — an
                        // "unknown variable" here would masquerade as a
                        // checker-unsoundness disagreement.
                        if is_type_namespace_value(name, &self.state) {
                            InterpResult::Trap(format!(
                                "unsupported type-namespace value `{}` (outside the F0 dynamic surface)",
                                path.join(".")
                            ))
                        } else {
                            InterpResult::Trap(format!("unknown variable `{}`", name))
                        }
                    }
                }
            }
            Expr::Binary {
                op: bin_op,
                left,
                right,
                ..
            } => {
                // S4-8: constant folding - both-literal arithmetic
                // folds at eval time (the language's wrapping Int
                // semantics; no runtime evaluation for literals).
                if let (Expr::Lit(frontend::Literal::Int(lv)),
                        Expr::Lit(frontend::Literal::Int(rv))) =
                    (left.as_ref(), right.as_ref())
                {
                    return Self::fold_int(*bin_op, *lv, *rv);
                }
                let lv = match self.eval_expr(left) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                let rv = match self.eval_expr(right) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                let op_str = match bin_op {
                    crate::frontend::BinOp::Or => "||",
                    crate::frontend::BinOp::And => "&&",
                    crate::frontend::BinOp::BitOr => "|",
                    crate::frontend::BinOp::BitXor => "^",
                    crate::frontend::BinOp::BitAnd => "&",
                    crate::frontend::BinOp::Eq => "==",
                    crate::frontend::BinOp::Ne => "!=",
                    crate::frontend::BinOp::Lt => "<",
                    crate::frontend::BinOp::Le => "<=",
                    crate::frontend::BinOp::Gt => ">",
                    crate::frontend::BinOp::Ge => ">=",
                    crate::frontend::BinOp::Shl => "<<",
                    crate::frontend::BinOp::Shr => ">>",
                    crate::frontend::BinOp::Add => "+",
                    crate::frontend::BinOp::Sub => "-",
                    crate::frontend::BinOp::Mul => "*",
                    crate::frontend::BinOp::Div => "/",
                    crate::frontend::BinOp::Rem => "%",
                };
                self.eval_binary(op_str, lv, rv)
            }
            Expr::Unary {
                op: unary_op,
                value,
                ..
            } => {
                let v = match self.eval_expr(value) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                let op_str = match unary_op {
                    crate::frontend::UnaryOp::Not => "!",
                    crate::frontend::UnaryOp::Neg => "-",
                    crate::frontend::UnaryOp::Deref => "*",
                    crate::frontend::UnaryOp::Addr => "&",
                };
                self.eval_unary(op_str, v)
            }
            // S1-5 (09 plan): the T2 spawn face - spawn(expr) runs the
            // spawned task to completion at the spawn site (the
            // deterministic reference model: no true interleaving, but
            // shared cells are visible across the task boundary - the
            // shared-visibility runtime mirror). The result is parked
            // under a fresh handle; join(h) retrieves it.
            Expr::Spawn(inner, _) => {
                let v = match self.eval_expr(inner) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                let h = self.state.next_handle;
                self.state.next_handle += 1;
                self.state.task_results.insert(h, v);
                InterpResult::Value(Value::Handle(h))
            }
            Expr::Call { callee, args, .. } => {
                // SD5 (08 milestone): raise_irq(level, arg) builtin - the
                // injectable IRQ model: dispatch to the ISR registered for
                // that level (single-threaded injection = the hardware
                // raise point's synchronous twin).
                if let Expr::Var(path) = callee.as_ref() {
                    // S1-5: join(h) builtin - retrieve a spawn handle's
                    // result (move-out: a second join on the same handle
                    // traps - the value was consumed).
                    if path.len() == 1 && path[0] == "join" {
                        if args.len() != 1 {
                            return InterpResult::Trap(
                                "join expects exactly one handle argument".to_string(),
                            );
                        }
                        let h = match self.eval_expr(&args[0]) {
                            InterpResult::Value(Value::Handle(h)) => h,
                            InterpResult::Value(other) => {
                                return InterpResult::Trap(format!(
                                    "join argument is not a spawn handle, found `{}`",
                                    other.ty()
                                ));
                            }
                            other => return other,
                        };
                        return match self.state.task_results.remove(&h) {
                            Some(v) => InterpResult::Value(v),
                            None => InterpResult::Trap(format!(
                                "join: no result for handle {} (unknown or already joined)",
                                h
                            )),
                        };
                    }
                    if path.len() == 1 && path[0] == "raise_irq" {
                        if args.len() != 2 {
                            return InterpResult::Trap(
                                "raise_irq expects (level, arg)".to_string(),
                            );
                        }
                        let level = match self.eval_expr(&args[0]) {
                            InterpResult::Value(Value::Int(n)) if n >= 0 => n as u64,
                            InterpResult::Value(other) => {
                                return InterpResult::Trap(format!(
                                    "raise_irq level is not a non-negative Int, found `{}`",
                                    other.ty()
                                ));
                            }
                            other => return other,
                        };
                        let arg = match self.eval_expr(&args[1]) {
                            InterpResult::Value(v) => v,
                            other => return other,
                        };
                        let isr = match self.state.isrs.get(&level) {
                            Some(n) => n.clone(),
                            None => {
                                return InterpResult::Trap(format!(
                                    "no ISR registered for irq level {}",
                                    level
                                ));
                            }
                        };
                        return self.call_function(&isr, vec![arg]);
                    }
                }
                // SD4 (08 milestone): Atomic.new(v) builtin constructor -
                // the surface spelling of a fresh atomic cell.
                if let Expr::Field(inner, name, _) = callee.as_ref() {
                    if name == "new"
                        && matches!(inner.as_ref(), Expr::Var(path) if path.len() == 1 && path[0] == "Atomic")
                    {
                        if args.len() != 1 {
                            return InterpResult::Trap(
                                "Atomic.new expects exactly one argument".to_string(),
                            );
                        }
                        let v = match self.eval_expr(&args[0]) {
                            InterpResult::Value(Value::Int(n)) => n,
                            InterpResult::Value(other) => {
                                return InterpResult::Trap(format!(
                                    "Atomic.new expects an Int value, found `{}`",
                                    other.ty()
                                ));
                            }
                            other => return other,
                        };
                        return InterpResult::Value(Value::Atomic(Rc::new(RefCell::new(v))));
                    }
                }
                // SD6 (08 milestone): Mmio.new(lo, hi) builtin - a typed
                // MMIO window value (the fake MMIO address space's window;
                // UB-11: typed MMIO access cannot alias-UB).
                if let Expr::Field(inner, name, _) = callee.as_ref() {
                    if name == "new" {
                        if let Expr::Var(path) = inner.as_ref() {
                            if path.len() == 1 && path[0] == "Mmio" {
                                if args.len() != 2 {
                                    return InterpResult::Trap(
                                        "Mmio.new expects (lo, hi)".to_string(),
                                    );
                                }
                                let lo = match self.eval_expr(&args[0]) {
                                    InterpResult::Value(Value::Int(n)) => n,
                                    InterpResult::Value(other) => {
                                        return InterpResult::Trap(format!(
                                            "Mmio.new lo is not an Int, found `{}`",
                                            other.ty()
                                        ));
                                    }
                                    other => return other,
                                };
                                let hi = match self.eval_expr(&args[1]) {
                                    InterpResult::Value(Value::Int(n)) => n,
                                    InterpResult::Value(other) => {
                                        return InterpResult::Trap(format!(
                                            "Mmio.new hi is not an Int, found `{}`",
                                            other.ty()
                                        ));
                                    }
                                    other => return other,
                                };
                                if hi <= lo {
                                    return InterpResult::Trap(format!(
                                        "Mmio.new window inverted or empty ({}..{})",
                                        lo, hi
                                    ));
                                }
                                return InterpResult::Value(Value::Mmio {
                                    base: lo,
                                    size: (hi - lo) as usize,
                                });
                            }
                        }
                    }
                }
                // SD4 (08 milestone): declared-struct constructor - `Type.new(args...)`
                // builds a struct literal positionally (the checker's
                // infer_struct_new twin).
                if let Expr::Field(inner, name, _) = callee.as_ref() {
                    if name == "new" {
                        if let Expr::Var(path) = inner.as_ref() {
                            if path.len() == 1 {
                                let sname = &path[0];
                                let fields: Vec<(String, String)> =
                                    match self.state.structs.get(sname) {
                                        Some(f) => f.clone(),
                                        None => {
                                            return InterpResult::Trap(format!(
                                                "unknown struct `{}` for constructor",
                                                sname
                                            ));
                                        }
                                    };
                                if args.len() != fields.len() {
                                    return InterpResult::Trap(format!(
                                        "`{}::new` expects {} argument(s), got {}",
                                        sname,
                                        fields.len(),
                                        args.len()
                                    ));
                                }
                                let mut values = BTreeMap::new();
                                for ((fname, _), arg) in fields.iter().zip(args.iter()) {
                                    let v = match self.eval_expr(arg) {
                                        InterpResult::Value(v) => v,
                                        other => return other,
                                    };
                                    values.insert(fname.clone(), v);
                                }
                                return InterpResult::Value(Value::Struct(values));
                            }
                        }
                    }
                }
                // SD4 (08 milestone): Array.zeroed(n) builtin - zero-filled
                // array of length n (the checker returns a fresh type
                // variable that unifies with the field type).
                if let Expr::Field(inner, name, _) = callee.as_ref() {
                    if name == "zeroed" {
                        if let Expr::Var(path) = inner.as_ref() {
                            if path.len() == 1 && path[0] == "Array" {
                                if args.len() > 1 {
                                    return InterpResult::Trap(
                                        "unsupported: Array.zeroed expects at most one argument"
                                            .to_string(),
                                    );
                                }
                                let n = match args.first() {
                                    Some(arg) => match self.eval_expr(arg) {
                                        InterpResult::Value(Value::Int(n)) if n >= 0 => n as usize,
                                        InterpResult::Value(other) => {
                                            return InterpResult::Trap(format!(
                                                "unsupported: Array.zeroed expects a non-negative Int, found `{}`",
                                                other.ty()
                                            ));
                                        }
                                        other => return other,
                                    },
                                    // Zero-arg form: the length lives in the type
                                    // annotation (outside the interpreter's value
                                    // surface) - unsupported surface family.
                                    None => {
                                        return InterpResult::Trap(
                                    "unsupported: Array.zeroed() without a length argument (type-annotated form)".to_string(),
                                );
                                    }
                                };
                                return InterpResult::Value(Value::Array(Rc::new(RefCell::new(
                                    vec![Value::Int(0); n],
                                ))));
                            }
                        }
                    }
                }
                // SD6: MMIO builtin methods on typed Mmio receivers - the
                // fake MMIO address space (UB-11 face: typed MMIO access
                // is the volatile-safe surface; window-checked at runtime).
                if let Expr::Field(recv_expr, method, _) = callee.as_ref() {
                    if method == "store_u8" || method == "load_u8" {
                        let recv = match self.eval_expr(recv_expr) {
                            InterpResult::Value(v) => v,
                            other => return other,
                        };
                        if let Value::Mmio { base, size } = recv {
                            let mut arg_vals = Vec::new();
                            for arg in args {
                                match self.eval_expr(arg) {
                                    InterpResult::Value(v) => arg_vals.push(v),
                                    other => return other,
                                }
                            }
                            let off = match &arg_vals[0] {
                                Value::Int(n) if *n >= 0 => *n as usize,
                                other => {
                                    return InterpResult::Trap(format!(
                                        "MMIO offset is not a non-negative Int, found `{}`",
                                        other.ty()
                                    ));
                                }
                            };
                            if off >= size {
                                return InterpResult::Trap(format!(
                                    "MMIO offset {} out of window [{}..{})",
                                    off,
                                    base,
                                    base + size as i64
                                ));
                            }
                            let addr = base + off as i64;
                            return match method.as_str() {
                                "store_u8" => {
                                    if arg_vals.len() != 2 {
                                        return InterpResult::Trap(
                                            "store_u8 expects (offset, value)".to_string(),
                                        );
                                    }
                                    let v = match &arg_vals[1] {
                                        Value::Int(n) => *n,
                                        other => {
                                            return InterpResult::Trap(format!(
                                                "store_u8 value is not an Int, found `{}`",
                                                other.ty()
                                            ));
                                        }
                                    };
                                    self.state.mmio_regs.insert(addr, v);
                                    InterpResult::Value(Value::Unit)
                                }
                                _ => {
                                    if arg_vals.len() != 1 {
                                        return InterpResult::Trap(
                                            "load_u8 expects (offset)".to_string(),
                                        );
                                    }
                                    let v = *self.state.mmio_regs.get(&addr).unwrap_or(&0);
                                    InterpResult::Value(Value::Int(v))
                                }
                            };
                        }
                        // Not an MMIO window - fall through to the normal
                        // call path (the field access then traps honestly).
                    }
                }
                // SD4: atomic method dispatch - `cell.op(args)` where the
                // callee is a field access on an atomic cell
                // (elaboration E21: p.op(a) lowers to atomic(ord, op, p, a)).
                if let Expr::Field(recv_expr, method, _) = callee.as_ref() {
                    if matches!(
                        method.as_str(),
                        "load" | "store" | "fetch_add" | "fetch_or" | "fetch_sub"
                    ) {
                        let recv = match self.eval_expr(recv_expr) {
                            InterpResult::Value(v) => v,
                            other => return other,
                        };
                        if let Value::Atomic(cell) = recv {
                            let mut arg_vals = Vec::new();
                            for arg in args {
                                match self.eval_expr(arg) {
                                    InterpResult::Value(v) => arg_vals.push(v),
                                    other => return other,
                                }
                            }
                            return self.call_atomic(method, &cell, arg_vals);
                        }
                        // Not an atomic cell - fall through to the normal
                        // call path (the field access then traps honestly).
                    }
                }
                // If callee is a simple variable name, look up in functions table
                let func_name = if let Expr::Var(path) = callee.as_ref() {
                    if path.len() == 1 {
                        Some(path[0].clone())
                    } else {
                        None
                    }
                } else {
                    None
                };
                let mut arg_vals = Vec::new();
                for arg in args {
                    match self.eval_expr(arg) {
                        InterpResult::Value(v) => arg_vals.push(v),
                        other => return other,
                    }
                }
                if let Some(name) = func_name {
                    return self.call_function(&name, arg_vals);
                }
                // Otherwise evaluate callee as expression
                let callee_val = match self.eval_expr(callee) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                match callee_val {
                    Value::Func { name, .. } => self.call_function(&name, arg_vals),
                    _ => InterpResult::Trap(format!("`{}` is not callable", callee_val.ty())),
                }
            }
            Expr::Field(base, name, _) => {
                // SD4: `Order.SeqCst` path value - the order token the
                // atomic methods consume (single-threaded simulation: the
                // token is required for arity, its value is observationally
                // neutral - the ordering surface is statically gated).
                if let Expr::Var(path) = base.as_ref() {
                    if path.len() == 1 && path[0] == "Order" {
                        return InterpResult::Value(Value::Order(name.clone()));
                    }
                }
                let base_val = match self.eval_expr(base) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                match base_val {
                    Value::Struct(fields) => match fields.get(name) {
                        Some(v) => InterpResult::Value(v.clone()),
                        None => InterpResult::Trap(format!("no field `{}`", name)),
                    },
                    Value::Variant { payload, .. } => {
                        // Enum variant field access (tuple variant)
                        if let Ok(idx) = name.parse::<usize>() {
                            if idx < payload.len() {
                                return InterpResult::Value(payload[idx].clone());
                            }
                        }
                        InterpResult::Trap(format!("no field `{}`", name))
                    }
                    Value::Tuple(items) => {
                        if let Ok(idx) = name.parse::<usize>() {
                            if idx < items.len() {
                                return InterpResult::Value(items[idx].clone());
                            }
                        }
                        InterpResult::Trap(format!("no field `{}`", name))
                    }
                    _ => InterpResult::Trap(format!(
                        "unsupported field access `{}` on `{}` (builtin-type or unmodelled receiver — outside the F0 dynamic surface)",
                        name,
                        base_val.ty()
                    )),
                }
            }
            Expr::Index(base, idx, _) => {
                let base_val = match self.eval_expr(base) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                let idx_val = match self.eval_expr(idx) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                let idx_int = match idx_val {
                    Value::Int(n) if n >= 0 => n as usize,
                    Value::Int(_) => return InterpResult::Trap("negative index".to_string()),
                    _ => return InterpResult::Trap("index is not int".to_string()),
                };
                match base_val {
                    Value::Array(items) => {
                        let borrowed = items.borrow();
                        if idx_int < borrowed.len() {
                            InterpResult::Value(borrowed[idx_int].clone())
                        } else {
                            InterpResult::Trap(format!(
                                "array index {} out of bounds (len {})",
                                idx_int,
                                borrowed.len()
                            ))
                        }
                    }
                    Value::Slice { data, start, end } => {
                        let real_idx = start + idx_int;
                        if real_idx < end {
                            InterpResult::Value(data[real_idx].clone())
                        } else {
                            InterpResult::Trap(format!("slice index {} out of bounds", idx_int))
                        }
                    }
                    _ => InterpResult::Trap(format!("cannot index `{}`", base_val.ty())),
                }
            }
            // SD4 (08 milestone): assignment expression - Var rebind /
            // struct field store / array element store. Field/Index
            // targets rooted at a Var go through the env binding (the
            // owned payload must be mutated in place - a cloned Struct
            // map would lose the store).
            Expr::Assign { place, value, .. } => {
                let v = match self.eval_expr(value) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                match place.as_ref() {
                    Expr::Var(path) => {
                        let name = path.last().unwrap();
                        self.state.env.insert(name.clone(), v);
                    }
                    Expr::Field(inner, name, _) => {
                        let path = match inner.as_ref() {
                            Expr::Var(path) => path,
                            _ => {
                                return InterpResult::Trap(format!(
                                    "unsupported: assignment to field `{}` - receiver is not a variable",
                                    name
                                ));
                            }
                        };
                        let recv = path.last().unwrap();
                        let entry = match self.state.env.get_mut(recv) {
                            Some(Value::Struct(fields)) => fields,
                            _ => {
                                return InterpResult::Trap(format!(
                                    "unsupported: assignment to field `{}` of non-struct binding `{}` (uninitialized or non-struct surface)",
                                    name, recv
                                ));
                            }
                        };
                        entry.insert(name.clone(), v);
                    }
                    Expr::Index(base, idx, _) => {
                        let (path, fname) = match base.as_ref() {
                            Expr::Field(inner, fname, _) => match inner.as_ref() {
                                Expr::Var(path) => (path, fname),
                                _ => {
                                    return InterpResult::Trap(format!(
                                        "cannot index-store - array receiver is not a variable"
                                    ));
                                }
                            },
                            _ => {
                                return InterpResult::Trap(format!(
                                    "cannot index-store - target is not array[index]"
                                ));
                            }
                        };
                        let recv = path.last().unwrap();
                        let items = match self.state.env.get(recv) {
                            Some(Value::Struct(fields)) => match fields.get(fname) {
                                Some(Value::Array(items)) => items.clone(),
                                _ => {
                                    return InterpResult::Trap(format!(
                                        "unsupported: index-store into `{}` - not an array field",
                                        fname
                                    ));
                                }
                            },
                            _ => {
                                return InterpResult::Trap(format!(
                                    "unsupported: index-store into `{}` - receiver is not a struct binding",
                                    fname
                                ));
                            }
                        };
                        let idx_int = match self.eval_expr(idx) {
                            InterpResult::Value(Value::Int(n)) if n >= 0 => n as usize,
                            InterpResult::Value(other) => {
                                return InterpResult::Trap(format!(
                                    "index-store index is not a non-negative Int, found `{}`",
                                    other.ty()
                                ));
                            }
                            other => return other,
                        };
                        let mut borrowed = match items.try_borrow_mut() {
                            Ok(b) => b,
                            Err(_) => {
                                return InterpResult::Trap(format!(
                                    "array `{}` is already borrowed (overlap = UB)",
                                    fname
                                ));
                            }
                        };
                        if idx_int < borrowed.len() {
                            borrowed[idx_int] = v;
                        } else {
                            return InterpResult::Trap(format!(
                                "array index-store {} out of bounds (len {})",
                                idx_int,
                                borrowed.len()
                            ));
                        }
                    }
                    Expr::Index(inner, idx, _) => {
                        let path = match inner.as_ref() {
                            Expr::Var(path) => path,
                            _ => {
                                return InterpResult::Trap(format!(
                                    "cannot index-store - target is not array[index] on a variable"
                                ));
                            }
                        };
                        let name = path.last().unwrap();
                        let items = match self.state.env.get(name) {
                            Some(Value::Array(items)) => items.clone(),
                            _ => {
                                return InterpResult::Trap(format!(
                                    "unsupported: index-store into `{}` - not an array binding",
                                    name
                                ));
                            }
                        };
                        let idx_int = match self.eval_expr(idx) {
                            InterpResult::Value(Value::Int(n)) if n >= 0 => n as usize,
                            InterpResult::Value(other) => {
                                return InterpResult::Trap(format!(
                                    "index-store index is not a non-negative Int, found `{}`",
                                    other.ty()
                                ));
                            }
                            other => return other,
                        };
                        let mut borrowed = match items.try_borrow_mut() {
                            Ok(b) => b,
                            Err(_) => {
                                return InterpResult::Trap(format!(
                                    "array `{}` is already borrowed (overlap = UB)",
                                    name
                                ));
                            }
                        };
                        if idx_int < borrowed.len() {
                            borrowed[idx_int] = v;
                        } else {
                            return InterpResult::Trap(format!(
                                "array index-store {} out of bounds (len {})",
                                idx_int,
                                borrowed.len()
                            ));
                        }
                    }
                    other => {
                        return InterpResult::Trap(format!(
                            "unsupported assignment target (outside the SD4 pilot surface)"
                        ));
                    }
                }
                InterpResult::Value(Value::Unit)
            }
            Expr::StructLit { path, fields, .. } => {
                let name = path.last().unwrap();
                let mut values = BTreeMap::new();
                for fi in fields {
                    let val = match &fi.value {
                        Some(e) => match self.eval_expr(e) {
                            InterpResult::Value(v) => v,
                            other => return other,
                        },
                        None => {
                            // Shorthand: field name is also a variable
                            match self.state.env.get(&fi.name) {
                                Some(v) => v.clone(),
                                None => {
                                    return InterpResult::Trap(format!(
                                        "unknown field/variable `{}`",
                                        fi.name
                                    ))
                                }
                            }
                        }
                    };
                    values.insert(fi.name.clone(), val);
                }
                InterpResult::Value(Value::Struct(values))
            }
            Expr::Tuple(items, _) => {
                let mut vals = Vec::new();
                for item in items {
                    match self.eval_expr(item) {
                        InterpResult::Value(v) => vals.push(v),
                        other => return other,
                    }
                }
                InterpResult::Value(Value::Tuple(vals))
            }
            Expr::Array(items, _) => {
                let mut vals = Vec::new();
                for item in items {
                    match self.eval_expr(item) {
                        InterpResult::Value(v) => vals.push(v),
                        other => return other,
                    }
                }
                InterpResult::Value(Value::Array(Rc::new(RefCell::new(vals))))
            }
            Expr::If {
                cond,
                then_blk,
                else_blk,
                ..
            } => {
                let cond_val = match self.eval_expr(cond) {
                    InterpResult::Value(v) => v,
                    other => return other,
                };
                let cond_bool = match cond_val {
                    Value::Bool(b) => b,
                    Value::Int(n) => n != 0,
                    _ => return InterpResult::Trap("if condition is not bool".to_string()),
                };
                if cond_bool {
                    // Return tail of then block
                    self.exec_block(&then_blk.stmts)
                } else if let Some(else_blk) = else_blk {
                    // else / else-if chains: the else block's tail is
                    // itself an if-expression (parse shape) - run the
                    // stmts then evaluate the block tail (the nested
                    // if), mirroring the BlockStmt handling.
                    let r = self.exec_block(&else_blk.stmts);
                    if let (Some(tail), InterpResult::Value(Value::Unit)) = (&else_blk.tail, &r) {
                        self.eval_expr(tail)
                    } else {
                        r
                    }
                } else {
                    InterpResult::Value(Value::Unit)
                }
            }
            // While loop (scheduler pilot, SD9): eval the condition
            // (Bool or non-zero Int truthiness, mirroring Expr::If) and
            // run the body until it goes false. The checker has handled
            // While since W1 (surface Stmt::While); the interpreter
            // surface lagged - `while` parsed as an expression but never
            // looped (silently returned Unit).
            Expr::While { cond, body, .. } => {
                loop {
                    let cond_val = match self.eval_expr(cond) {
                        InterpResult::Value(v) => v,
                        other => return other,
                    };
                    let cond_bool = match cond_val {
                        Value::Bool(b) => b,
                        Value::Int(n) => n != 0,
                        _ => return InterpResult::Trap("while condition is not bool".to_string()),
                    };
                    if !cond_bool {
                        break;
                    }
                    // The body block may carry its last expression as a
                    // tail (parse_block shape) - exec_block handles
                    // ExprStmt tails but not block.tail; mirror the
                    // BlockStmt handling here.
                    let r = self.exec_block(&body.stmts);
                    match (&body.tail, r) {
                        (Some(tail), InterpResult::Value(Value::Unit)) => {
                            match self.eval_expr(tail) {
                                InterpResult::Value(_) => {}
                                other => return other,
                            }
                        }
                        _ => {}
                    }
                }
                InterpResult::Value(Value::Unit)
            }
            Expr::Return(value, _) => {
                let v = match value {
                    Some(e) => match self.eval_expr(e) {
                        InterpResult::Value(v) => v,
                        other => return other,
                    },
                    None => Value::Unit,
                };
                InterpResult::Value(v)
            }
            Expr::Freeze(e, _) => self.eval_expr(e),
            Expr::Try(e, _) => self.eval_expr(e), // F0: no Result, just unwrap
            _ => InterpResult::Trap(format!("unsupported expression in F0 interpreter")),
        }
    }

    /// S4-8: constant folding - both-literal Int arithmetic with the
    /// language's wrapping semantics (checked_* traps on overflow are
    /// the checked face; the plain Int ops wrap).
    fn fold_int(op: crate::frontend::BinOp, lv: i64, rv: i64) -> InterpResult {
        use crate::frontend::BinOp::*;
        let v = match op {
            Add => lv.wrapping_add(rv),
            Sub => lv.wrapping_sub(rv),
            Mul => lv.wrapping_mul(rv),
            Div => {
                if rv == 0 {
                    return InterpResult::Trap("division by zero".into());
                }
                lv / rv
            }
            Rem => {
                if rv == 0 {
                    return InterpResult::Trap("division by zero".into());
                }
                lv % rv
            }
            Eq => return InterpResult::Value(Value::Bool(lv == rv)),
            Ne => return InterpResult::Value(Value::Bool(lv != rv)),
            Lt => return InterpResult::Value(Value::Bool(lv < rv)),
            Le => return InterpResult::Value(Value::Bool(lv <= rv)),
            Gt => return InterpResult::Value(Value::Bool(lv > rv)),
            Ge => return InterpResult::Value(Value::Bool(lv >= rv)),
            Shl => lv.wrapping_shl(rv as u32),
            Shr => lv.wrapping_shr(rv as u32),
            BitAnd => lv & rv,
            BitOr => lv | rv,
            BitXor => lv ^ rv,
            And | Or => {
                return InterpResult::Trap(
                    "logical ops on Int literals not foldable".into(),
                )
            }
        };
        InterpResult::Value(Value::Int(v))
    }

    /// Evaluate a binary operation.
    fn eval_binary(&self, op: &str, lv: Value, rv: Value) -> InterpResult {
        use Value::*;
        match (&lv, &rv) {
            (Int(a), Int(b)) => {
                // Comparison ops return bool
                let bool_ops = ["==", "!=", "<", "<=", ">", ">=", "&&", "||"];
                if bool_ops.contains(&op) {
                    let val = match op {
                        "==" => Bool(*a == *b),
                        "!=" => Bool(*a != *b),
                        "<" => Bool(a < b),
                        "<=" => Bool(a <= b),
                        ">" => Bool(a > b),
                        ">=" => Bool(a >= b),
                        "&&" => Bool(*a != 0 && *b != 0),
                        "||" => Bool(*a != 0 || *b != 0),
                        _ => unreachable!(),
                    };
                    return InterpResult::Value(val);
                }
                // Arithmetic/bitwise ops return int
                let result = match op {
                    "+" => a.checked_add(*b),
                    "-" => a.checked_sub(*b),
                    "*" => a.checked_mul(*b),
                    "/" => {
                        if *b == 0 {
                            None
                        } else {
                            a.checked_div(*b)
                        }
                    }
                    "%" => {
                        if *b == 0 {
                            None
                        } else {
                            a.checked_rem(*b)
                        }
                    }
                    "<<" => a.checked_shl(*b as u32),
                    ">>" => a.checked_shr(*b as u32),
                    "&" => Some(a & b),
                    "|" => Some(a | b),
                    "^" => Some(a ^ b),
                    _ => None,
                };
                match result {
                    Some(r) => InterpResult::Value(Int(r)),
                    None => InterpResult::Trap(format!("arithmetic error: {} {} {}", a, op, b)),
                }
            }
            (Bool(a), Bool(b)) => {
                let val = match op {
                    "&&" => Bool(*a && *b),
                    "||" => Bool(*a || *b),
                    "==" => Bool(a == b),
                    "!=" => Bool(a != b),
                    _ => return InterpResult::Trap(format!("unsupported bool op: {}", op)),
                };
                InterpResult::Value(val)
            }
            (Str(a), Str(b)) => {
                if op == "==" {
                    InterpResult::Value(Bool(a == b))
                } else if op == "!=" {
                    InterpResult::Value(Bool(a != b))
                } else {
                    InterpResult::Trap(format!("unsupported str op: {}", op))
                }
            }
            _ => InterpResult::Trap(format!(
                "type mismatch in binary op `{}`: {} vs {}",
                op,
                lv.ty(),
                rv.ty()
            )),
        }
    }

    /// Evaluate a unary operation.
    fn eval_unary(&self, op: &str, v: Value) -> InterpResult {
        match v {
            Value::Int(n) => {
                let result = match op {
                    "-" => n.checked_neg(),
                    "!" => Some(if n == 0 { 1 } else { 0 }),
                    _ => None,
                };
                match result {
                    Some(r) => InterpResult::Value(Value::Int(r)),
                    None => InterpResult::Trap(format!("unary op error: {} {}", op, n)),
                }
            }
            Value::Bool(b) => {
                if op == "!" {
                    InterpResult::Value(Value::Bool(!b))
                } else {
                    InterpResult::Trap(format!("unsupported unary op on bool: {}", op))
                }
            }
            _ => InterpResult::Trap(format!("unsupported unary op on {}", v.ty())),
        }
    }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

fn convert_lit(lit: &frontend::Literal) -> Value {
    match lit {
        frontend::Literal::Unit => Value::Unit,
        frontend::Literal::Int(n) => Value::Int(*n),
        frontend::Literal::Float(n) => Value::Int(*n as i64),
        frontend::Literal::Str(s) => Value::Str(s.clone()),
        frontend::Literal::Char(c) => Value::Char(*c),
        frontend::Literal::Bool(b) => Value::Bool(*b),
    }
}

fn ty_name(t: &FTy) -> String {
    match t {
        FTy::Mode(_, inner) => ty_name(inner),
        FTy::Tuple(tys) => format!(
            "({})",
            tys.iter().map(ty_name).collect::<Vec<_>>().join(", ")
        ),
        FTy::Fn { .. } => "Fn".to_string(),
        FTy::Path { segments, .. } => segments.join("."),
    }
}

// ---------------------------------------------------------------------------
// Differential test harness
// ---------------------------------------------------------------------------

/// Run a source string through both the checker and the interpreter.
/// Returns (checker_accepts, interp_result) for comparison.
pub fn differential_test(src: &str) -> (bool, InterpResult) {
    // Check with checker
    let report = crate::surface::check_source(src, crate::surface::CheckOptions::default());
    let checker_accepts = report.ok();

    // Run with interpreter
    let program = match crate::frontend::parse(src) {
        Ok(p) => p,
        Err(_) => return (false, InterpResult::Trap("parse error".to_string())),
    };
    let mut interp = Interpreter::new();
    let interp_result = interp.run(&program);

    (checker_accepts, interp_result)
}

/// Check that the checker and interpreter agree on a source string.
/// Returns Ok(()) if they agree, Err(description) if they disagree.
pub fn check_agreement(src: &str) -> Result<(), String> {
    let (checker_accepts, interp_result) = differential_test(src);
    let interp_accepts = !matches!(interp_result, InterpResult::Trap(_));

    if checker_accepts && interp_accepts {
        Ok(())
    } else if !checker_accepts && !interp_accepts {
        Ok(())
    } else if checker_accepts && !interp_accepts {
        Err(format!(
            "checker accepts but interpreter traps: {:?}",
            interp_result
        ))
    } else {
        Err(format!(
            "checker rejects but interpreter accepts: {:?}",
            interp_result
        ))
    }
}

// ---------------------------------------------------------------------------
// Differential adjudication (06 DoD 7) — single source of truth
// ---------------------------------------------------------------------------

/// Does `name` belong to the type/region namespace rather than the runtime
/// value namespace? Covers: declared structs/enums, builtin type names
/// (incl. generic enums and error/utility types from the B-LS surface),
/// region-allocator values (`heap`/`static`/`thread`), and single-segment
/// capitalized idents (generic params like `A`, `N`; region names like
/// `R`; type-as-value paths like `USize`). Used only to classify name-
/// resolution failures on the F0 dynamic surface.
fn is_type_namespace_value(name: &str, state: &InterpState) -> bool {
    const BUILTIN_TYPES: &[&str] = &[
        "Unit",
        "Int",
        "I8",
        "I16",
        "I32",
        "I64",
        "U8",
        "U16",
        "U32",
        "U64",
        "USize",
        "Isize",
        "F32",
        "F64",
        "Bool",
        "Char",
        "Str",
        "Slice",
        "Buffer",
        "Option",
        "Result",
        "Box",
        "Array",
        "Error",
        "AllocError",
        "Alloc",
        "Region",
        "Heap",
        "Cap",
        "Sys",
        "I2cDev",
        "Mmio",
        "DmaToken",
        "SensorState",
        "Sample",
        "IntRegs",
        "Atomic",
        "Order",
    ];
    if state.structs.contains_key(name) || state.enums.contains_key(name) {
        return true;
    }
    if BUILTIN_TYPES.contains(&name) {
        return true;
    }
    if matches!(name, "heap" | "static" | "thread") {
        return true; // region-allocator values, not runtime bindings
    }
    // Single-segment capitalized path head: generic params (A, N), regions
    // (R, A), type-as-value (USize). Only when the path head itself fails —
    // ordinary lowercase names keep the genuine "unknown variable" trap.
    name.chars().next().is_some_and(|c| c.is_ascii_uppercase())
}

/// Entry-function choice (main preferred, else the first fn/comptime fn).
fn entry_name(program: &Program) -> Option<String> {
    program
        .items
        .iter()
        .find_map(|item| match item {
            Item::Fn(f) if f.name == "main" => Some(f.name.clone()),
            Item::ComptimeFn(f) if f.name == "main" => Some(f.name.clone()),
            _ => None,
        })
        .or_else(|| {
            program.items.iter().find_map(|item| match item {
                Item::Fn(f) => Some(f.name.clone()),
                Item::ComptimeFn(f) => Some(f.name.clone()),
                _ => None,
            })
        })
}

/// Why the interpreter yields no *comparable* verdict for a source file.
///
/// A vacuous file carries no differential signal: the harness cannot ask
/// the reference interpreter anything meaningful about it. This is NOT an
/// agreement - it is an exclusion, reported separately with its reason.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum Vacuous {
    /// The interpreter's F0 expression surface does not cover the file
    /// (`Trap("unsupported …")`). Per spec/f0.md the interpreter targets
    /// the F0 subset only; the file exercises constructs beyond it.
    InterpSurface,
    /// No function to run (module/type-only files).
    NoEntry,
    /// The entry function takes parameters; the harness convention calls
    /// the entry with no arguments, so the arity trap is a harness artifact.
    EntryArity,
}

impl Vacuous {
    pub fn label(&self) -> &'static str {
        match self {
            Vacuous::InterpSurface => "unsupported",
            Vacuous::NoEntry => "no-entry",
            Vacuous::EntryArity => "entry-arity",
        }
    }
}

/// One file's differential adjudication (06 DoD 7).
#[derive(Clone, Debug)]
pub struct DiffOutcome {
    /// Checker verdict: no diagnostics emitted.
    pub checker_accepts: bool,
    /// Diagnostic codes the checker emitted (empty when accepted).
    pub checker_codes: Vec<String>,
    /// Interpreter verdict: `true` = produced a value or diverged
    /// (no trap; mirrors check_agreement's reading of Diverge).
    pub interp_accepts: bool,
    /// `ok` | `diverge` | `trap:<message>`
    pub interp_detail: String,
    /// Set when the interpreter yields no comparable verdict.
    pub vacuous: Option<Vacuous>,
    /// Agreement verdict on the non-vacuous face:
    /// `Some(true)`  — both accept, or both reject;
    /// `Some(false)` — checker accepts what the reference semantics traps
    ///                 (unsoundness signal: defect ticket), or checker
    ///                 rejects what runs (static-face gap, reported
    ///                 separately by family in the driver);
    /// `None`        — vacuous.
    pub agree: Option<bool>,
}

/// Adjudicate one source file through both engines (single source of truth
/// for 06 DoD 7; tools/diff-check reads the CLI rendering of this).
pub fn differential_report(src: &str) -> DiffOutcome {
    differential_report_with_lock(src, None)
}

/// S1-3 (09 plan): differential adjudication with the trusted.lock
/// resolved (the `check` CLI resolves trust.md ﾧ1's lookup order
/// before checking; the diff face must do the same or the trust
/// family misclassifies - e.g. the accept twin with a matching lock
/// would show checker=reject without it).
pub fn differential_report_with_lock(
    src: &str,
    lock_path: Option<&std::path::Path>,
) -> DiffOutcome {
    let mut options = crate::surface::CheckOptions::default();
    options.trusted_lock_path = lock_path.map(|p| p.to_path_buf());
    let report = crate::surface::check_source(src, options);
    let checker_accepts = report.ok();
    let mut checker_codes: Vec<String> = report
        .diagnostics
        .iter()
        .map(|d| d.code.to_string())
        .collect();
    checker_codes.sort();
    checker_codes.dedup();

    let parse_failed = crate::frontend::parse(src).is_err();
    let parse = crate::frontend::parse(src);
    let (interp_accepts, interp_detail, vacuous) = match parse {
        Err(_) => {
            // The checker also reports E-LS-PARSE for this source (it uses
            // the same frontend first), so both engines reject: agree.
            (false, "trap:parse error".to_string(), None)
        }
        Ok(program) => {
            let mut interp = Interpreter::new();
            match entry_name(&program) {
                None => (false, String::new(), Some(Vacuous::NoEntry)),
                Some(entry) => match interp.run(&program) {
                    InterpResult::Value(v) => (true, format!("ok:{}", v.ty()), None),
                    InterpResult::Diverge => (true, "diverge".to_string(), None),
                    InterpResult::Trap(msg) => {
                        if msg.starts_with("unsupported") {
                            (false, format!("trap:{}", msg), Some(Vacuous::InterpSurface))
                        } else if let Some(n) = entry_arity_of(&msg, &entry) {
                            let _ = n;
                            (false, format!("trap:{}", msg), Some(Vacuous::EntryArity))
                        } else {
                            (false, format!("trap:{}", msg), None)
                        }
                    }
                },
            }
        }
    };

    let agree = if parse_failed {
        Some(true) // both engines reject the parse error
    } else if vacuous.is_some() {
        None
    } else {
        Some(checker_accepts == interp_accepts)
    };

    DiffOutcome {
        checker_accepts,
        checker_codes,
        interp_accepts,
        interp_detail,
        vacuous,
        agree,
    }
}

/// `function `main` expects 2 args, got 0` → Some(2) when the trap names
/// the entry function and the harness called it with zero args.
fn entry_arity_of(trap: &str, entry: &str) -> Option<usize> {
    let prefix = format!("function `{}` expects ", entry);
    let rest = trap.strip_prefix(&prefix)?;
    let got = " args, got 0";
    let num = rest.strip_suffix(got)?;
    num.parse::<usize>().ok()
}

// ---------------------------------------------------------------------------
// Self-test
// ---------------------------------------------------------------------------

pub fn selftest() -> Result<(), String> {
    // Test 1: simple arithmetic
    let src = "fn main() { let x = 1 + 2; }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    let result = interp.run(&program);
    match result {
        InterpResult::Value(Value::Unit) => {}
        other => return Err(format!("test 1 failed: {:?}", other)),
    }

    // Test 2: if expression
    let src = "fn main() { if 1 > 0 { let y = 42; } }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    let result = interp.run(&program);
    match result {
        InterpResult::Value(Value::Unit) => {}
        other => return Err(format!("test 2 failed: {:?}", other)),
    }

    // Test 3: struct literal + field access
    let src =
        "struct Point { x: Int, y: Int } fn main() { let p = Point { x: 1, y: 2 }; let a = p.x; }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    let result = interp.run(&program);
    match result {
        InterpResult::Value(Value::Unit) => {}
        other => return Err(format!("test 3 failed: {:?}", other)),
    }

    // Test 4: array literal + index
    let src = "fn main() { let a = [10, 20, 30]; let x = a[1]; }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    let result = interp.run(&program);
    match result {
        InterpResult::Value(Value::Unit) => {}
        other => return Err(format!("test 4 failed: {:?}", other)),
    }

    // Test 5: differential test — checker and interpreter agree
    let src = "fn main() { let x = 1 + 2; }";
    check_agreement(src).map_err(|e| format!("test 5 failed: {}", e))?;

    // Test 6: differential test — both reject
    let src = "fn main() { let x = 1 +; }";
    let program = crate::frontend::parse(src);
    if program.is_ok() {
        // If it parses, check agreement; if not, both reject (agree)
        check_agreement(src).map_err(|e| format!("test 6 failed: {}", e))?;
    }

    // Test 7 (SD3): host-ABI table call — extern declaration dispatches
    // through the built-in host table and returns the host value.
    let src = "extern \"host\" fn host_add(a: Int, b: Int) -> Int;\nfn main() -> Int { host_add(20, 22) }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Value(Value::Int(42)) => {}
        other => return Err(format!("test 7 failed: {:?}", other)),
    }

    // Test 8 (SD3): host binding mirror — a runtime type mismatch traps
    // (the static checker catches it first; the interp mirror keeps the
    // reference semantics honest).
    let src = "extern \"host\" fn host_add(a: Int, b: Int) -> Int;\nfn main() -> Int { host_add(1, \"two\") }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Trap(_) => {}
        other => return Err(format!("test 8 failed: expected trap, got {:?}", other)),
    }

    // Test 9 (SD4): atomic RMW - fetch_add returns the pre-op value and
    // the shared cell updates (the lock-free pilot's synchronization core).
    let src = "fn main() -> Int { let c = Atomic.new(10); let old = c.fetch_add(5, Order.SeqCst); old + c.load(Order.SeqCst) }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        // old=10, cell=15 -> 25
        InterpResult::Value(Value::Int(25)) => {}
        other => return Err(format!("test 9 failed: {:?}", other)),
    }

    // Test 13 (SD6): MMIO builtin echo - store_u8/load_u8 through the
    // fake MMIO address space (TX register echo; window-checked).
    let src = "fn uart_tx(r: Mmio[Int]) -> Int eff(Hw) { r.store_u8(0, 65); r.load_u8(0) }\nfn main() -> Int eff(Hw) { let dev = Mmio.new(4096, 4104); uart_tx(dev) }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Value(Value::Int(65)) => {}
        other => return Err(format!("test 13 failed: {:?}", other)),
    }

    // Test 15 (SD9): while loop - the interpreter surface lagged the
    // checker (While parsed as a block-expr but the body never ran:
    // the BlockStmt tail was dropped and Expr::If ignored else). A
    // countdown loop now terminates with the right value.
    let src = "fn main() -> Int { let a = 0; while (a < 3) { a = a + 1; } a }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Value(Value::Int(3)) => {}
        other => return Err(format!("test 15 failed: {:?}", other)),
    }

    // Test 14 (SD6): MMIO window out-of-bounds - an offset past the
    // window traps (bus fault mirror; defined runtime behavior).
    let src = "fn main() -> Int eff(Hw) { let dev = Mmio.new(4096, 4100); dev.store_u8(8, 1) }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Trap(_) => {}
        other => return Err(format!("test 14 failed: expected trap, got {:?}", other)),
    }

    // Test 12 (SD5): IRQ injection - raise_irq dispatches to the ISR
    // registered for the level; the shared cell mutation is visible
    // to the raiser afterwards (interrupt semantics twin).
    let src = "#[irq(level = 1)] fn on_tick(c: shared[Atomic[Int]]) eff(Irq) { c.fetch_add(1, Order.SeqCst) }\nfn main() -> Int { let c = Atomic.new(0); raise_irq(1, c); c.load(Order.SeqCst) }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Value(Value::Int(1)) => {}
        other => return Err(format!("test 12 failed: {:?}", other)),
    }

    // Test 11 (SD5): UB-7 defined abort - division by zero traps
    // (defined behavior: abort, not an undefined result).
    let src = "fn main() -> Int { 1 / 0 }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Trap(_) => {}
        other => return Err(format!("test 11 failed: expected trap, got {:?}", other)),
    }

    // Test 10 (SD4): shared visibility - two aliases of one atomic cell
    // see one location (the single-threaded shared-visibility model).
    let src = "struct Holder { cell: shared[Atomic[Int]] }\nfn main() -> Int { let h = Holder.new(Atomic.new(7)); let a = h.cell; let b = h.cell; a.store(9, Order.SeqCst); b.load(Order.SeqCst) }";
    let program = crate::frontend::parse(src).map_err(|e| e.message)?;
    let mut interp = Interpreter::new();
    match interp.run(&program) {
        InterpResult::Value(Value::Int(9)) => {}
        other => return Err(format!("test 10 failed: {:?}", other)),
    }

    Ok(())
}
