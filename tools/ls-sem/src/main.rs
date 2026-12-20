use std::env;
use std::fs;
use std::path::PathBuf;
use std::process::ExitCode;

use ls_sem::abi::{layout, map_scalar, CType};
use ls_sem::cap_context::{Capability, Knobs, Module, ModuleTree};
use ls_sem::codegen;
use ls_sem::frontend;
use ls_sem::surface::{check_source, line_col, CheckOptions};
use ls_sem::target::{all, by_triple};
use ls_sem::{demo_bad, selftest};

fn usage() {
    eprintln!(
        "ls-sem 0.1 (skeleton)\n\
         usage:\n\
           ls-sem selftest              run Sigma/H/Aliases*, Q2, Q6, Q7 self-checks\n\
           ls-sem demo                  replay t4-proof.md bad()\n\
           ls-sem targets               print the v0 target matrix\n\
           ls-sem abi <triple> <ctype>  map a C type (e.g. char, long, size_t)\n\
           ls-sem caps                  run a Q2 module-cap demo\n\
           ls-sem check <file.ls> [--arena-budget N] [--max-diagnostics N] [--format text|sarif]\n\
                                     parse and semantically check the L-Sys subset\n\
           ls-sem interp <file.ls>              run the F0 reference interpreter\n\
           ls-sem diff <file.ls>               differential adjudication (06 DoD 7)\n\
           ls-sem --help"
    );
}

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() || args[0] == "--help" || args[0] == "-h" {
        usage();
        return ExitCode::SUCCESS;
    }
    if args[0] == "audit" {
        // S1-2 (09 plan): `ls audit` minimal face - trusted.lock
        // failure-closed verification + the audit report (trust.md
        // interface table: lock hash verification results, entries
        // checked, mismatches).
        let Some(path) = args.get(1) else {
            eprintln!("ls-sem audit: missing file");
            return ExitCode::from(2);
        };
        let path = PathBuf::from(path);
        let src = match fs::read_to_string(&path) {
            Ok(src) => src,
            Err(e) => {
                eprintln!("ls-sem audit: cannot read {}: {}", path.display(), e);
                return ExitCode::from(2);
            }
        };
        let lock = ls_sem::trust::read_lock(&path).unwrap_or_default();
        let report = ls_sem::trust::audit(&src, &lock);
        println!(
            "ls audit: {} entries, source hash {}",
            report.entries, report.source
        );
        if report.mismatches.is_empty() && report.revoked.is_empty() {
            println!("ls audit: PASS (all content hashes match, no advisory revocations)");
        } else {
            for m in &report.mismatches {
                println!("ls audit: MISMATCH - {}", m);
            }
            for r in &report.revoked {
                println!("ls audit: REVOKED - {}", r);
            }
            return ExitCode::from(1);
        }
        // The Honors trust items: their backend evidence is pending (honest
        // reporting - not a failure: the language-side models are verified).
        for h in &report.honors_pending {
            println!("ls audit: EVIDENCE PENDING - {}", h);
        }
        // S3-4 (11 plan): the unsafe proof obligations - S17's tau audit
        // entries surfaced (every raw deref inside an unsafe block is a
        // W(l,o,T) witness site: align/bounds/live/tag).
        let fprog = match ls_sem::frontend::parse(&src) {
            Ok(f) => f,
            Err(e) => {
                eprintln!("ls-sem audit: parse failed: {}", e);
                return ExitCode::from(2);
            }
        };
        let sites = ls_sem::obligations::extract(&fprog);
        println!("ls audit: {} unsafe obligation site(s)", sites.len());
        for s in &sites {
            println!(
                "ls audit: obligation: fn {} ({}) - {}",
                s.fn_name,
                s.span,
                s.obligations.join(" ")
            );
        }
        // S3-5 (11 plan): the link-level Safe closure - from the #[trusted]
        // roots, the transitive callee closure with per-function verdicts
        // (trust.md 接口: Safe(P) ⇔ P 无 unsafe/rawptr/Ffi/Asm ∧ ∀q ∈ Reach(P):
        // Safe(q) ∨ Trusted(q)).
        let closure = ls_sem::trust::safe_closure(&fprog);
        let (mut trusted, mut safe, mut unsafe_fns) = (0, 0, 0);
        for (name, verdict) in &closure {
            match verdict {
                ls_sem::trust::ClosureVerdict::Trusted => trusted += 1,
                ls_sem::trust::ClosureVerdict::Safe => safe += 1,
                ls_sem::trust::ClosureVerdict::Unsafe => unsafe_fns += 1,
            }
            println!("ls audit: closure: {} - {:?}", name, verdict);
        }
        println!(
            "ls audit: Safe closure: {} function(s) (trusted {}, safe {}, unsafe {})",
            closure.len(), trusted, safe, unsafe_fns
        );
        if closure.is_empty() {
            println!("ls audit: closure: no #[trusted] roots (the closure is empty)");
        }
        return ExitCode::SUCCESS;
    }
    match args[0].as_str() {
        "selftest" => {
            let checks: [(&str, fn() -> Result<(), String>); 3] = [
                ("core", selftest),
                ("runtime", ls_sem::runtime::selftest),
                ("q2", ls_sem::cap_context::selftest),
            ];
            for (name, check) in checks {
                if let Err(e) = check() {
                    println!("ls-sem selftest: FAIL {}: {}", name, e);
                    return ExitCode::from(1);
                }
            }
            for (name, check) in [
                ("q6", ls_sem::abi::selftest as fn() -> Result<(), String>),
                ("q7", ls_sem::target::selftest as fn() -> Result<(), String>),
                ("diag", ls_sem::diagnostics::selftest),
                ("interp", ls_sem::interpreter::selftest),
            ] {
                if let Err(e) = check() {
                    println!("ls-sem selftest: FAIL {}: {}", name, e);
                    return ExitCode::from(1);
                }
            }
            println!("ls-sem selftest: PASS (core, runtime, q2, q6, q7, diag, interp)");
            ExitCode::SUCCESS
        }
        "demo" => {
            let demo = demo_bad();
            for line in &demo.log {
                println!("{}", line);
            }
            if demo.accepted {
                println!("RESULT ACCEPT");
                ExitCode::from(1)
            } else {
                let aliases = demo
                    .aliases
                    .iter()
                    .map(|a| a.to_string())
                    .collect::<Vec<_>>()
                    .join(", ");
                println!("RESULT REJECT E-LS-UNIQ: Aliases* = {{{}}}", aliases);
                ExitCode::SUCCESS
            }
        }
        "targets" => {
            println!(
                "{:<34} {:<12} {:>4} {:>4} {:<6} {:<5} {:>5}",
                "triple", "arch", "ptr", "long", "float", "atom", "char"
            );
            for t in all() {
                println!(
                    "{:<34} {:<12} {:>4} {:>4} {:<6} {:<5} {:>5}",
                    t.triple,
                    t.arch,
                    t.model.pointer_bits,
                    t.model.long_bits,
                    format!("{:?}", t.float).to_lowercase(),
                    format!("{:?}", t.atomics).to_lowercase(),
                    if t.model.char_signed {
                        "signed"
                    } else {
                        "unsigned"
                    }
                );
            }
            ExitCode::SUCCESS
        }
        "abi" => {
            let Some(triple) = args.get(1) else {
                eprintln!("ls-sem abi: missing triple (see `ls-sem targets`)");
                return ExitCode::from(2);
            };
            let Some(t) = by_triple(triple) else {
                eprintln!("ls-sem abi: unknown target {:?}", triple);
                return ExitCode::from(2);
            };
            let Some(cname) = args.get(2) else {
                eprintln!("ls-sem abi: missing C type");
                return ExitCode::from(2);
            };
            let Some(cty) = CType::from_name(cname) else {
                eprintln!("ls-sem abi: unknown C type {:?}", cname);
                return ExitCode::from(2);
            };
            match (map_scalar(t, cty), layout(t, cty)) {
                (Ok(ty), Ok((size, align))) => {
                    println!(
                        "{}: {} -> {} (size {}, align {})",
                        t.triple, cty, ty, size, align
                    );
                    ExitCode::SUCCESS
                }
                (Err(e), _) | (_, Err(e)) => {
                    println!("{}: {}", t.triple, e);
                    ExitCode::from(1)
                }
            }
        }
        "caps" => {
            let mut tree = ModuleTree::new();
            tree.add(Module::new("drivers").cap(Capability::Unsafe));
            tree.add(Module::new("drivers.uart"));
            tree.add(Module::new("kern").forbid_unsafe());
            tree.add(Module::new("kern.sub").cap(Capability::Unsafe));
            tree.add(Module::new("safe"));
            tree.add(Module::new("safe.sub").knobs(Knobs {
                bounds_off: true,
                ..Knobs::default()
            }));
            let diags = tree.validate();
            println!(
                "Q2 demo: drivers.uart unsafe={} kern.sub unsafe={} diagnostics={}",
                tree.allows_unsafe("drivers.uart"),
                tree.allows_unsafe("kern.sub"),
                diags.len()
            );
            for d in diags {
                println!("  {}: {}", d.code, d.message);
            }
            ExitCode::SUCCESS
        }
        "codegen" => {
            // S2-1/S2-2: the backend skeleton (checker -> C); S2-2
            // adds the target face (windows hosted / linux freestanding)
            let Some(path) = args.get(1) else {
                eprintln!("ls-sem codegen: missing file");
                return ExitCode::from(2);
            };
            let mut target = ls_sem::codegen::CodegenTarget::Windows;
            let mut i = 2;
            while i < args.len() {
                if args[i] == "--target" {
                    let Some(v) = args.get(i + 1) else {
                        eprintln!("ls-sem codegen: --target needs windows|linux|arm|hosted");
                        return ExitCode::from(2);
                    };
                    target = match v.as_str() {
                        "windows" => ls_sem::codegen::CodegenTarget::Windows,
                        "linux" => ls_sem::codegen::CodegenTarget::Linux,
                        "arm" => ls_sem::codegen::CodegenTarget::Arm,
                        "hosted" => ls_sem::codegen::CodegenTarget::HostedLinux,
                        _ => {
                            eprintln!("ls-sem codegen: unknown target {:?}", v);
                            return ExitCode::from(2);
                        }
                    };
                    i += 2;
                } else {
                    eprintln!("ls-sem codegen: unknown option {:?}", args[i]);
                    return ExitCode::from(2);
                }
            }
            let src = match fs::read_to_string(path) {
                Ok(s) => s,
                Err(e) => {
                    eprintln!("ls-sem codegen: cannot read {:?}: {}", path, e);
                    return ExitCode::from(2);
                }
            };
            let fprog = match frontend::parse(&src) {
                Ok(f) => f,
                Err(e) => {
                    eprintln!("ls-sem codegen: parse failed: {}", e);
                    return ExitCode::from(2);
                }
            };
            // the checker first: codegen consumes checker-validated ASTs
            let opts = CheckOptions::default();
            let report = check_source(&src, opts);
            if !report.diagnostics.is_empty() {
                for d in &report.diagnostics {
                    eprintln!("{}", d);
                }
                eprintln!("ls-sem codegen: refusing - the source has checker diagnostics");
                return ExitCode::from(1);
            }
            let c = codegen::emit_c_target(&fprog, target);
            if c.is_empty() {
                // the codegen refused (a recursion guard fired -
                // E-LS-RECURSION's backend face)
                return ExitCode::from(1);
            }
            println!("{}", c);
            ExitCode::SUCCESS
        }
        "cost" => {
            // C1 (14-plan): the `ls cost` minimal face (00 §6.10 /
            // spec/cost.md) — a per-function STATIC construct-cost
            // upper bound. Loops do NOT bound iterations (iteration
            // multipliers are v2); len-dependent scans are reported
            // separately; the LS-21 assembly-deviation gate is the
            // next spec/cost.md todo (this face is its left side).
            let Some(path) = args.get(1) else {
                eprintln!("ls-sem cost: missing file");
                return ExitCode::from(2);
            };
            let src = match fs::read_to_string(path) {
                Ok(s) => s,
                Err(e) => {
                    eprintln!("ls-sem cost: cannot read {:?}: {}", path, e);
                    return ExitCode::from(2);
                }
            };
            let fprog = match frontend::parse(&src) {
                Ok(f) => f,
                Err(e) => {
                    eprintln!("ls-sem cost: parse failed: {}", e);
                    return ExitCode::from(2);
                }
            };
            // the checker first (same refusal face as codegen)
            let opts = CheckOptions::default();
            let report = check_source(&src, opts);
            if !report.diagnostics.is_empty() {
                for d in &report.diagnostics {
                    eprintln!("{}", d);
                }
                eprintln!("ls-sem cost: refusing - the source has checker diagnostics");
                return ExitCode::from(1);
            }
            let rows = ls_sem::cost::summary(&fprog);
            println!(
                "ls cost: {} fn(s) (00 §6.10 construct table; per-function static upper bound; loops do not bound iterations; scans are len-dependent)",
                rows.len()
            );
            for c in &rows {
                let calls = if c.calls.is_empty() {
                    "-".to_string()
                } else {
                    format!(
                        "{} x{}",
                        c.calls.join(","),
                        c.calls.len()
                    )
                };
                println!(
                    "fn {}: <={} {{arith {}, cmp {}, load {}, store {}, call {}, cargs {}, atomic {}, mmio {}, alloc {}, idx {}, scan {}, str_cmp {}, str_op {}}} loops {} iter-open params {} lets {} cargs {} calls {}",
                    c.name,
                    c.total(),
                    c.arith,
                    c.cmp,
                    c.load,
                    c.store,
                    c.call,
                    c.cargs,
                    c.atomic,
                    c.mmio,
                    c.alloc,
                    c.idx,
                    c.scan,
                    c.str_cmp,
                    c.str_op,
                    c.loops,
                    c.params,
                    c.lets,
                    c.cargs,
                    calls
                );
            }
            ExitCode::SUCCESS
        }
        "check" => {
            let Some(path) = args.get(1) else {
                eprintln!("ls-sem check: missing file");
                return ExitCode::from(2);
            };
            let mut options = CheckOptions::default();
            let mut format = "text".to_string();
            let mut fixits = false;
            let mut i = 2;
            while i < args.len() {
                if args[i] == "--arena-budget" {
                    let Some(value) = args.get(i + 1) else {
                        eprintln!("ls-sem check: --arena-budget needs a byte count");
                        return ExitCode::from(2);
                    };
                    match value.parse::<usize>() {
                        Ok(n) => options.arena_budget = n,
                        Err(_) => {
                            eprintln!("ls-sem check: invalid --arena-budget {:?}", value);
                            return ExitCode::from(2);
                        }
                    }
                    i += 2;
                } else if args[i] == "--format" {
                    let Some(value) = args.get(i + 1) else {
                        eprintln!("ls-sem check: --format needs a value (text|sarif)");
                        return ExitCode::from(2);
                    };
                    format = value.clone();
                    i += 2;
                } else if args[i] == "--max-diagnostics" {
                    let Some(value) = args.get(i + 1) else {
                        eprintln!("ls-sem check: --max-diagnostics needs a count");
                        return ExitCode::from(2);
                    };
                    match value.parse::<usize>() {
                        Ok(n) => options.max_diagnostics = n,
                        Err(_) => {
                            eprintln!("ls-sem check: invalid --max-diagnostics {:?}", value);
                            return ExitCode::from(2);
                        }
                    }
                    i += 2;
                } else if args[i] == "--fixits" {
                    // S4-6: export the machine-applicable structured patches
                    // (the repair pipeline's input face - byte offsets +
                    // the patch op; the prose fix-it text stays in the
                    // diagnostic line for humans)
                    fixits = true;
                    i += 1;
                } else {
                    eprintln!("ls-sem check: unknown option {:?}", args[i]);
                    return ExitCode::from(2);
                }
            }
            let path = PathBuf::from(path);
            let src = match fs::read_to_string(&path) {
                Ok(src) => src,
                Err(e) => {
                    eprintln!("ls-sem check: cannot read {}: {}", path.display(), e);
                    return ExitCode::from(2);
                }
            };
            // S1-2 (09 plan): resolve trusted.lock (trust.md ﾧ1 lookup
            // order) before the check - a #[trusted(...)]-annotated
            // function needs the lock for the failure-closed verify.
            options.trusted_lock_path = ls_sem::trust::resolve_lock_path(&path);
            let report = check_source(&src, options);
            if format == "sarif" {
                // SP3: SARIF output; SD2: warnings ride along at level
                // "warning" (W-LS-* never flip rc).
                let sarif = ls_sem::diagnostics::render_sarif_with_warnings(
                    &report.diagnostics,
                    &report.warnings,
                    &src,
                    &path.to_string_lossy(),
                );
                println!("{}", sarif);
            } else {
                for d in &report.diagnostics {
                    let (line, col) = line_col(&src, d.span.start);
                    let fixit = d
                        .fixit
                        .as_deref()
                        .map(|f| format!(" [fix-it: {}]", f))
                        .unwrap_or_default();
                    eprintln!(
                        "{}:{}:{}: {}: {}{}",
                        path.display(),
                        line,
                        col,
                        d.code,
                        d.message,
                        fixit
                    );
                }
                // SD2: the warning face (W-LS-*). Printed after errors,
                // same shape, never flip rc.
                for w in &report.warnings {
                    let (line, col) = line_col(&src, w.span.start);
                    eprintln!(
                        "{}:{}:{}: warning: {}: {}",
                        path.display(),
                        line,
                        col,
                        w.code,
                        w.message
                    );
                }
            }
            // DoD4 measurement line: machine-applicable = the fix-it text
            // parses into a structured FixIt AND validate() accepts it
            // (SD2: WrapUnsafe parses but is REJECTED — an LS-P17 refusal
            // is not machine-applicable; single source of truth in Rust;
            // tools/fixit-rate reads this line instead of re-implementing
            // the parse rules).
            {
                let total = report.diagnostics.len();
                let with_fixit = report
                    .diagnostics
                    .iter()
                    .filter(|d| d.fixit.is_some())
                    .count();
                let machine = report
                    .diagnostics
                    .iter()
                    .filter(|d| {
                        ls_sem::diagnostics::StructuredDiagnostic::from_diagnostic(d)
                            .fixit
                            .map(|fi| fi.validate().is_ok())
                            .unwrap_or(false)
                    })
                    .count();
                println!(
                    "fixit: diagnostics={total} with-fixit={with_fixit} machine-applicable={machine}"
                );
                // S4-6: the machine-applicable patches export (the repair
                // pipeline's input). One line per patch: byte offsets + the
                // op + params. Only validate()-accepted patches (the
                // machine-applicable face; WrapUnsafe is refused).
                if fixits {
                    for d in &report.diagnostics {
                        let structured = ls_sem::diagnostics::StructuredDiagnostic::from_diagnostic(d);
                        if let Some(patch) = structured.fixit {
                            if let Ok(()) = patch.validate() {
                                let span = patch.span();
                                let (op, params) = match patch {
                                    ls_sem::diagnostics::FixIt::AddAnnotation { ty, .. } =>
                                        ("add_annotation", format!(":{ty}")),
                                    ls_sem::diagnostics::FixIt::AddMut { .. } =>
                                        ("add_mut", String::new()),
                                    ls_sem::diagnostics::FixIt::AddRequires { clause, .. } =>
                                        ("add_requires", clause.clone()),
                                    ls_sem::diagnostics::FixIt::RemoveOp { what, .. } =>
                                        ("remove", what.clone()),
                                    ls_sem::diagnostics::FixIt::AddDrop { name, .. } =>
                                        ("add_drop", name.clone()),
                                    ls_sem::diagnostics::FixIt::AddMatchArm { names, .. } =>
                                        ("add_match_arm", names.clone()),
                                    ls_sem::diagnostics::FixIt::AddDecl { name, .. } =>
                                        ("add_decl", name.clone()),
                                    _ => continue,  // not deterministically
                                                     // applicable from the patch
                                                     // alone
                                };
                                println!(
                                    "patch: code={} start={} end={} op={} params={}",
                                    d.code,
                                    span.start,
                                    span.end,
                                    op,
                                    params
                                );
                            }
                        }
                    }
                }
            }
            println!(
                "ls-sem check: {} function(s), {} region(s), arena {}/{} bytes (high water {}, rejections {}, reclamations {})",
                report.functions,
                report.regions,
                report.arena.used,
                report.arena.budget,
                report.arena.high_water,
                report.arena.rejections,
                report.arena.reclamations
            );
            // 06 DoD 5: region constraint stats (site granularity; the
            // tools/region-rate gate reads this line).
            println!(
                "region: constraints={} failed={}",
                report.region.constraints, report.region.failed
            );
            if report.ok() {
                println!("RESULT ACCEPT");
                ExitCode::SUCCESS
            } else {
                println!("RESULT REJECT ({} diagnostic(s))", report.diagnostics.len());
                ExitCode::from(1)
            }
        }
        "interp" => {
            let Some(path) = args.get(1) else {
                eprintln!("ls-sem interp: missing file");
                return ExitCode::from(2);
            };
            let path = PathBuf::from(path);
            let src = match fs::read_to_string(&path) {
                Ok(src) => src,
                Err(e) => {
                    eprintln!("ls-sem interp: cannot read {}: {}", path.display(), e);
                    return ExitCode::from(2);
                }
            };
            let program = match ls_sem::frontend::parse(&src) {
                Ok(p) => p,
                Err(e) => {
                    eprintln!("ls-sem interp: parse error: {}", e.message);
                    return ExitCode::from(1);
                }
            };
            let mut interp = ls_sem::interpreter::Interpreter::new();
            let result = interp.run(&program);
            match result {
                ls_sem::interpreter::InterpResult::Value(v) => {
                    println!("RESULT ACCEPT: {}", v);
                    ExitCode::SUCCESS
                }
                ls_sem::interpreter::InterpResult::Trap(e) => {
                    println!("RESULT TRAP: {}", e);
                    ExitCode::from(1)
                }
                ls_sem::interpreter::InterpResult::Diverge => {
                    println!("RESULT DIVERGE (step limit exceeded)");
                    ExitCode::from(1)
                }
            }
        }
        "diff" => {
            // 06 DoD 7: differential adjudication (single source of truth:
            // interpreter::differential_report). Machine-readable line;
            // tools/diff-check reads it and aggregates over the face.
            let Some(path) = args.get(1) else {
                eprintln!("ls-sem diff: missing file");
                return ExitCode::from(2);
            };
            let path = PathBuf::from(path);
            let src = match fs::read_to_string(&path) {
                Ok(src) => src,
                Err(e) => {
                    eprintln!("ls-sem diff: cannot read {}: {}", path.display(), e);
                    return ExitCode::from(2);
                }
            };
            // S1-3 (09 plan): resolve trusted.lock (trust.md ﾧ1
            // lookup order) so the trust family adjudicates in the
            // diff face exactly as it does under `check`.
            let lock_path = ls_sem::trust::resolve_lock_path(&path);
            let o = ls_sem::interpreter::differential_report_with_lock(&src, lock_path.as_deref());
            let vac = match o.vacuous {
                Some(v) => v.label().to_string(),
                None => "-".to_string(),
            };
            let agree = match o.agree {
                Some(true) => "yes",
                Some(false) => "no",
                None => "vacuous",
            };
            println!(
                "diff: checker={} interp={} vacuous={} agree={} codes={} detail=\"{}\"",
                if o.checker_accepts {
                    "accept"
                } else {
                    "reject"
                },
                if o.interp_accepts { "ok" } else { "trap" },
                vac,
                agree,
                if o.checker_codes.is_empty() {
                    "-".to_string()
                } else {
                    o.checker_codes.join("+")
                },
                o.interp_detail,
            );
            if o.agree == Some(false) {
                ExitCode::from(1)
            } else {
                ExitCode::SUCCESS
            }
        }
        other => {
            eprintln!("ls-sem: unknown command {:?}", other);
            usage();
            ExitCode::from(2)
        }
    }
}
