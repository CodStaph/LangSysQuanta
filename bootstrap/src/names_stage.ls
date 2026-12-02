// stage1 arith (B-LS): let / arithmetic / return -> x86_64 ELF.
// M1c-3b-1 scope: single-letter vars, + - * / %, comparisons, parentheses.
// Usage: stage1-arith <input.ls> <output>

fn skip(src: Slice[U8], st: Slice[Int], n: Int) -> Int {
    while st[0] < n {
        let c = src[st[0]];
        if c == 32 || c == 9 || c == 10 || c == 13 {
            st[0] = st[0] + 1;
        } else if c == 47 && st[0] + 1 < n && src[st[0] + 1] == 47 {
            st[0] = st[0] + 2;
            while st[0] < n && src[st[0]] != 10 {
                st[0] = st[0] + 1;
            }
        } else {
            return 0;
        }
    }
    return 0;
}

fn is_ident_byte(c: Int) -> Int {
    if (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || (c >= 48 && c <= 57) || c == 95 || c >= 128 { return 1; }
    return 0;
}

fn kw_end(src: Slice[U8], pos: Int, n: Int) -> Int {
    if pos >= n { return 1; }
    if is_ident_byte(src[pos]) == 1 { return 0; }
    return 1;
}

// B5-10: effect / capability names -> bit.  The same vocabulary serves
// `eff(...)` clauses and `Cap[...]` tokens (a cap is the token for an effect).
//   1 read  2 write  4 alloc  8 io  16 panic  32 spawn  64 unsafe  128 pure
// Unknown names return -1.
fn eff_bit(src: Slice[U8], start: Int, len: Int) -> Int {
    let c0 = src[start] | 32;
    if len == 4 && c0 == 114 && src[start + 1] == 101 && src[start + 2] == 97 && src[start + 3] == 100 { return 1; }
    if len == 5 && c0 == 119 && src[start + 1] == 114 && src[start + 2] == 105 && src[start + 3] == 116 && src[start + 4] == 101 { return 2; }
    if len == 5 && c0 == 97 && src[start + 1] == 108 && src[start + 2] == 108 && src[start + 3] == 111 && src[start + 4] == 99 { return 4; }
    if len == 2 && c0 == 105 && src[start + 1] == 111 { return 8; }
    if len == 5 && c0 == 112 && src[start + 1] == 97 && src[start + 2] == 110 && src[start + 3] == 105 && src[start + 4] == 99 { return 16; }
    if len == 5 && c0 == 115 && src[start + 1] == 112 && src[start + 2] == 97 && src[start + 3] == 119 && src[start + 4] == 110 { return 32; }
    if len == 6 && c0 == 117 && src[start + 1] == 110 && src[start + 2] == 115 && src[start + 3] == 97 && src[start + 4] == 102 && src[start + 5] == 101 { return 64; }
    if len == 3 && c0 == 102 && src[start + 1] == 102 && src[start + 2] == 105 { return 64; }
    if len == 2 && c0 == 104 && src[start + 1] == 119 { return 64; }
    if len == 3 && c0 == 100 && src[start + 1] == 109 && src[start + 2] == 97 { return 64; }
    if len == 3 && c0 == 105 && src[start + 1] == 114 && src[start + 2] == 113 { return 64; }
    if len == 6 && c0 == 97 && src[start + 1] == 116 && src[start + 2] == 111 && src[start + 3] == 109 && src[start + 4] == 105 && src[start + 5] == 99 { return 2; }
    if len == 4 && c0 == 112 && src[start + 1] == 117 && src[start + 2] == 114 && src[start + 3] == 101 { return 128; }
    return 0 - 1;
}

// B0-lite: a single syntax preflight gate before parsing/emitting.  It is
// deliberately lexical: strings/comments are skipped, unsupported Stage-2
// keywords are rejected with a stable diagnostic before codegen starts.
fn preflight(src: Slice[U8], n: Int, post: Slice[Int]) -> Int {
    let i = 0;
    while i < n {
        let c = src[i];
        if c == 32 || c == 9 || c == 10 || c == 13 {
            i = i + 1;
        } else if c == 47 && i + 1 < n && src[i + 1] == 47 {
            i = i + 2;
            while i < n && src[i] != 10 { i = i + 1; }
        } else if c == 47 && i + 1 < n && src[i + 1] == 42 {
            i = i + 2;
            while i + 1 < n && (src[i] != 42 || src[i + 1] != 47) { i = i + 1; }
            if i + 1 < n { i = i + 2; }
        } else if c == 34 {
            i = i + 1;
            while i < n {
                if src[i] == 92 { i = i + 2; }
                else if src[i] == 34 { i = i + 1; break; }
                else { i = i + 1; }
            }
        } else if is_ident_byte(c) == 1 {
            let start = i;
            while i < n && is_ident_byte(src[i]) == 1 { i = i + 1; }
            let len = i - start;
            // B3-4c: region frames / Buffer owner ids need the runtime region state.
            if len == 6 && ((src[start] == 114 && src[start + 1] == 101 && src[start + 2] == 103 && src[start + 3] == 105 && src[start + 4] == 111 && src[start + 5] == 110) || (src[start] == 66 && src[start + 1] == 117 && src[start + 2] == 102 && src[start + 3] == 102 && src[start + 4] == 101 && src[start + 5] == 114)) {
                post[17017] = 1;
            }
            if len >= 7 && src[start] == 98 && src[start + 1] == 117 && src[start + 2] == 102 && src[start + 3] == 102 && src[start + 4] == 101 && src[start + 5] == 114 && src[start + 6] == 95 {
                post[17017] = 1;
            }
            // R4.7: arena_* builtins may allocate handles / compact the arena,
            // so they need the region state and the handle table too.
            if len >= 6 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 {
                post[17017] = 1;
            }
        } else {
            i = i + 1;
        }
    }
    return 0;
}

// B0.2: function-level declaration table (front-end AST side table).
//
// Layout: 8 ints per function, `fd[0]` = count.
//   +0 name_start   +1 name_len    +2 nparams   +3 ret_code
//   +4 body_start   +5 body_end    +6 params_start  +7 params_end
//
// `ret_code`: 1 = Int, 2 = U8, 3 = Str, 9 = other/unknown (same codes the
// call site already uses via `post[30000+nid]`).
//
// The pipeline is now three passes, so parsing/checking no longer happens in
// the emit walk:
//   scan_funcs  — record declarations + body spans (this function);
//   check_decls — duplicates / main / limit + publish arity (`post`);
//   check_calls — verify call arity against the table before codegen.
// Emit still walks the source (that is B0's remaining debt), but it no longer
// owns the only copy of the signature table.
fn scan_funcs(src: Slice[U8], n: Int, post: Slice[Int]) -> Int {
    // B7: fd travels as a slice of the post register (same derivation as
    // scan_stmts) so the call stays inside the 6-argument-slot ABI budget.
    let fd: Slice[Int] = slice_at(post, 140000, 1024);
    let i = 0;
    let count = 0;
    // B7 impl-walk state: in_end covers the impl block; its first fn is the
    // method linked to the current impl row (in_row) of trait in_tc.
    let in_end = -1;
    let in_row = -1;
    let in_tc = -1;
    let st2: Array[Int, 16] = Array.zeroed();
    let ss2: Slice[Int] = slice(st2, 0, 16);
    while i < n {
        if in_end >= 0 && i >= in_end { in_end = -1; in_row = -1; in_tc = -1; }
        let c = src[i];
        if c == 32 || c == 9 || c == 10 || c == 13 {
            i = i + 1;
        } else if c == 47 && i + 1 < n && src[i + 1] == 47 {
            i = i + 2;
            while i < n && src[i] != 10 { i = i + 1; }
        } else if c == 47 && i + 1 < n && src[i + 1] == 42 {
            i = i + 2;
            while i + 1 < n && (src[i] != 42 || src[i + 1] != 47) { i = i + 1; }
            if i + 1 < n { i = i + 2; }
        } else if c == 34 {
            i = i + 1;
            while i < n {
                if src[i] == 92 { i = i + 2; }
                else if src[i] == 34 { i = i + 1; break; }
                else { i = i + 1; }
            }
        } else if is_ident_byte(c) == 1 {
            let start = i;
            while i < n && is_ident_byte(src[i]) == 1 { i = i + 1; }
            let len = i - start;
            // B7: pre-register struct names so impl headers and the emit walk
            // can resolve them before the struct item is reached.
            if len == 6 && src[start] == 115 && src[start + 1] == 116 && src[start + 2] == 114 && src[start + 3] == 117 && src[start + 4] == 99 && src[start + 5] == 116 {
                let q = i;
                while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                if q < n && is_ident_byte(src[q]) == 1 {
                    ss2[0] = q; ss2[1] = n;
                    let snid = name_id(src, ss2, post);
                    // name ids are indices: 0 is a legal id - trust ss2[5].
                    if ss2[5] != 0 && st_find(post, snid) < 0 { st_add(post, snid); }
                }
            }
            // B7: `trait Name[A] { fn sign; }` - declaration only; the block is
            // registered (name/len) and skipped; fn_signs are not functions.
            if len == 5 && src[start] == 116 && src[start + 1] == 114 && src[start + 2] == 97 && src[start + 3] == 105 && src[start + 4] == 116 {
                let q = i;
                while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                if q < n && is_ident_byte(src[q]) == 1 {
                    let tn0 = q;
                    while q < n && is_ident_byte(src[q]) == 1 { q = q + 1; }
                    let tnl = q - tn0;
                    // predeclared op-trait names and a full table are both rejections.
                    let bad = 0;
                    if (tnl == 2 && src[tn0] == 69 && src[tn0 + 1] == 113) || (tnl == 3 && src[tn0] == 79 && src[tn0 + 1] == 114 && src[tn0 + 2] == 100) || (tnl == 3 && src[tn0] == 78 && src[tn0 + 1] == 117 && src[tn0 + 2] == 109) || (tnl == 3 && src[tn0] == 65 && src[tn0 + 1] == 100 && src[tn0 + 2] == 100) || (tnl == 4 && src[tn0] == 67 && src[tn0 + 1] == 111 && src[tn0 + 2] == 112 && src[tn0 + 3] == 121) { bad = 1; }
                    if post[135690] >= 16 { bad = 1; }
                    if bad == 1 { write("stage1: E-LS-DUP: trait name is predefined or the trait table is full\n"); return 4; }
                    // rows are {source offset, length} so impl heads and bounds
                    // can byte-compare without another table copy.
                    post[135694 + post[135690] * 2] = tn0;
                    post[135695 + post[135690] * 2] = tnl;
                    post[135690] = post[135690] + 1;
                    while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    if q < n && src[q] == 91 { while q < n && src[q] != 93 { q = q + 1; } if q < n { q = q + 1; } }
                    while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    if q >= n || src[q] != 123 { write("stage1: E-LS-UNSUPPORTED: trait block is malformed\n"); return 4; }
                    let tbend = scan_block_end(src, q, n);
                    if tbend < 0 { write("stage1: E-LS-UNSUPPORTED: trait block is malformed\n"); return 4; }
                    i = tbend;
                    continue;
                }
            }
            // B7: `impl Trait for Ty { fn method(..) {..} }` - register an impl
            // row; the method inside is an ordinary fn in the flat namespace.
            if len == 4 && src[start] == 105 && src[start + 1] == 109 && src[start + 2] == 112 && src[start + 3] == 108 {
                let q = i;
                while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                if q < n && is_ident_byte(src[q]) == 1 {
                    let trn0 = q;
                    while q < n && is_ident_byte(src[q]) == 1 { q = q + 1; }
                    let trl = q - trn0;
                    let tc = 0;
                    if trl == 2 && src[trn0] == 69 && src[trn0 + 1] == 113 { tc = 2; }
                    if trl == 3 && src[trn0] == 79 && src[trn0 + 1] == 114 && src[trn0 + 2] == 100 { tc = 1; }
                    if trl == 4 && src[trn0] == 67 && src[trn0 + 1] == 111 && src[trn0 + 2] == 112 && src[trn0 + 3] == 121 { tc = 5; }
                    // R2.6-C: `impl Add for <struct>` — the `+` operator may be
                    // provided by a user impl (method must return Int).
                    if trl == 3 && src[trn0] == 65 && src[trn0 + 1] == 100 && src[trn0 + 2] == 100 { tc = 4; }
                    if tc == 0 {
                        let ts = 0;
                        while ts < post[135690] {
                            if post[135695 + ts * 2] == trl {
                                let tw = 0;
                                let tsame = 1;
                                while tw < trl { if src[post[135694 + ts * 2] + tw] != src[trn0 + tw] { tsame = 0; break; } tw = tw + 1; }
                                if tsame == 1 { tc = 16 + ts; }
                            }
                            ts = ts + 1;
                        }
                    }
                    while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    if q + 3 > n || src[q] != 102 || src[q + 1] != 111 || src[q + 2] != 114 || (q + 3 < n && is_ident_byte(src[q + 3]) == 1) { tc = 0; }
                    q = q + 3;
                    while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    let tyn0 = q;
                    if q >= n || is_ident_byte(src[q]) != 1 { tc = 0; } else {
                        while q < n && is_ident_byte(src[q]) == 1 { q = q + 1; }
                    }
                    let tyl = q - tyn0;
                    let ty = 0;
                    if tyl == 3 && src[tyn0] == 73 && src[tyn0 + 1] == 110 && src[tyn0 + 2] == 116 { ty = 1; }
                    if tyl == 2 && src[tyn0] == 85 && src[tyn0 + 1] == 56 { ty = 2; }
                    if ty == 0 {
                        ss2[0] = tyn0; ss2[1] = n;
                        let ysi = st_find(post, name_id(src, ss2, post));
                        if ysi >= 0 { ty = 30 + ysi; }
                    }
                    // op traits keep to user structs; custom traits also take Int/U8.
                    let ok = 0;
                    if (tc == 1 || tc == 2 || tc == 5 || tc == 4) && ty >= 30 { ok = 1; }
                    if tc >= 16 && (ty == 1 || ty == 2 || ty >= 30) { ok = 1; }
                    if ok == 0 { write("stage1: E-LS-UNSUPPORTED: impl target - Eq/Ord/Copy/Add go to user structs, custom traits to Int/U8/structs\n"); return 4; }
                    if post[135748] >= 12 { write("stage1: E-LS-COHERENCE: impl table full (limit 12)\n"); return 4; }
                    let rs = 0;
                    while rs < post[135748] {
                        if post[135752 + rs * 4] == tc && post[135753 + rs * 4] == ty { write("stage1: E-LS-COHERENCE: duplicate impl - each (trait, type) pair may have at most one impl\n"); return 4; }
                        rs = rs + 1;
                    }
                    let rrow = 135752 + post[135748] * 4;
                    post[rrow] = tc;
                    post[rrow + 1] = ty;
                    post[rrow + 2] = 0;
                    post[rrow + 3] = 0 - 1;
                    post[135748] = post[135748] + 1;
                    in_row = post[135748] - 1;
                    in_tc = tc;
                    while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    if q >= n || src[q] != 123 { write("stage1: E-LS-UNSUPPORTED: impl block is malformed\n"); return 4; }
                    let ibend = scan_block_end(src, q, n);
                    if ibend < 0 { write("stage1: E-LS-UNSUPPORTED: impl block is malformed\n"); return 4; }
                    in_end = ibend;
                    i = q + 1;
                    continue;
                }
            }
            if len == 2 && src[start] == 102 && src[start + 1] == 110 {
                if count >= 128 {
                    write("stage1: E-LS-FN-LIMIT: more than 128 functions\n");
                    return 4;
                }
                let p = i;
                while p < n && (src[p] == 32 || src[p] == 9 || src[p] == 10 || src[p] == 13) { p = p + 1; }
                if p < n && is_ident_byte(src[p]) == 1 {
                    let ns = p;
                    while p < n && is_ident_byte(src[p]) == 1 { p = p + 1; }
                    let nl = p - ns;
                    let q = p;
                    while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    // Generic parameter list `[T]` (skipped: B-LS erases it).
                    if q < n && src[q] == 91 {
                        let gd = 1;
                        q = q + 1;
                        while q < n && gd > 0 {
                            if src[q] == 91 { gd = gd + 1; }
                            else if src[q] == 93 { gd = gd - 1; }
                            q = q + 1;
                        }
                    }
                    while q < n && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    let pc = 0;
                    let pstart = 0;
                    let pend = 0;
                    if q < n && src[q] == 40 {
                        pstart = q + 1;
                        q = q + 1;
                        let ad = 0;
                        let commas = 0;
                        let any = 0;
                        while q < n {
                            let ch = src[q];
                            if ch == 91 {
                                ad = ad + 1;
                                q = q + 1;
                            } else if ch == 93 {
                                ad = ad - 1;
                                q = q + 1;
                            } else if ch == 41 && ad == 0 {
                                pend = q;
                                q = q + 1;
                                break;
                            } else if ch == 44 && ad == 0 {
                                commas = commas + 1;
                                q = q + 1;
                            } else {
                                if ch != 32 && ch != 9 && ch != 10 && ch != 13 { any = 1; }
                                q = q + 1;
                            }
                        }
                        if any == 1 { pc = commas + 1; }
                    }
                    let ret = 0;
                    let rp = q;
                    while rp < n && (src[rp] == 32 || src[rp] == 9 || src[rp] == 10 || src[rp] == 13) { rp = rp + 1; }
                    if rp + 1 < n && src[rp] == 45 && src[rp + 1] == 62 {
                        rp = rp + 2;
                        while rp < n && (src[rp] == 32 || src[rp] == 9 || src[rp] == 10 || src[rp] == 13) { rp = rp + 1; }
                        let rs = rp;
                        while rp < n && is_ident_byte(src[rp]) == 1 { rp = rp + 1; }
                        let rl = rp - rs;
                        if rl == 3 && src[rs] == 73 && src[rs + 1] == 110 && src[rs + 2] == 116 { ret = 1; }
                        else if rl == 2 && src[rs] == 85 && src[rs + 1] == 56 { ret = 2; }
                        else if rl == 3 && src[rs] == 83 && src[rs + 1] == 116 && src[rs + 2] == 114 { ret = 3; }
                        else { ret = 9; }
                    }
                    // Body span: find the first `{` after the parameters. Return
                    // types may be complex (`Option[U8]`, `Result[T,E]`, …), so
                    // do not start from the parsed return-type identifier.
                    let bstart = 0;
                    let bend = 0;
                    let lb = scan_until_lbrace(src, q, n);
                    if lb >= 0 {
                        bstart = lb;
                        let after = scan_block_end(src, lb, n);
                        if after >= 0 { bend = after; }
                    }
                    let base = 1 + count * 8;
                    fd[base] = ns;
                    fd[base + 1] = nl;
                    fd[base + 2] = pc;
                    fd[base + 3] = ret;
                    fd[base + 4] = bstart;
                    fd[base + 5] = bend;
                    fd[base + 6] = pstart;
                    fd[base + 7] = pend;
                    // B7: the first fn of an impl block is its method; link it to
                    // the impl row (name id at +2, fd index at +3) and enforce the
                    // canonical method name for the op traits.
                    if in_row >= 0 {
                        let rbase = 135752 + in_row * 4;
                        ss2[0] = ns; ss2[1] = ns + nl;
                        post[rbase + 2] = name_id(src, ss2, post);
                        post[rbase + 3] = count;
                        if in_tc == 2 && (nl != 2 || src[ns] != 101 || src[ns + 1] != 113) { write("stage1: E-LS-UNSUPPORTED: impl of Eq must define fn eq\n"); return 4; }
                        if in_tc == 1 && (nl != 2 || src[ns] != 108 || src[ns + 1] != 116) { write("stage1: E-LS-UNSUPPORTED: impl of Ord must define fn lt\n"); return 4; }
                        in_row = -1;
                    }
                    count = count + 1;
                }
            }
        } else {
            i = i + 1;
        }
    }
    fd[0] = count;
    return 0;
}

// B4: bound names -> capability codes.
//   1 Ord, 2 Eq, 3 Num, 4 Add; B7 adds 5 Copy and 16+ti for user traits.
fn bound_code(src: Slice[U8], start: Int, len: Int, post: Slice[Int]) -> Int {
    if len == 3 && src[start] == 79 && src[start + 1] == 114 && src[start + 2] == 100 { return 1; }
    if len == 2 && src[start] == 69 && src[start + 1] == 113 { return 2; }
    if len == 3 && src[start] == 78 && src[start + 1] == 117 && src[start + 2] == 109 { return 3; }
    if len == 3 && src[start] == 65 && src[start + 1] == 100 && src[start + 2] == 100 { return 4; }
    if len == 4 && src[start] == 67 && src[start + 1] == 111 && src[start + 2] == 112 && src[start + 3] == 121 { return 5; }
    let ti = 0;
    while ti < post[135690] {
        if post[135695 + ti * 2] == len {
            let w = 0;
            let same = 1;
            while w < len { if src[post[135694 + ti * 2] + w] != src[start + w] { same = 0; break; } w = w + 1; }
            if same == 1 { return 16 + ti; }
        }
        ti = ti + 1;
    }
    return 0 - 1;
}

// Parse `[A: Ord, B: Eq]` (or just `[A, B]`) into the current generic table.
// fi >= 0 stores inline bounds in the function table; fi < 0 (enum) rejects
// bounds because enum instances do not carry constraint checks yet.
fn scan_generic_list(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let n = st[1];
    let fi = post[135899];
    let count = 0;
    post[135900] = 0;
    if st[0] >= n || src[st[0]] != 91 { return 0; }
    skip(src, st, n);
    st[0] = st[0] + 1;
    while 1 {
        skip(src, st, n);
        if st[0] < n && src[st[0]] == 93 { st[0] = st[0] + 1; break; }
        let ns = st[0];
        let gn = name_id(src, st, post);
        let nl = st[0] - ns;
        if st[5] == 0 || nl == 0 { write("generic: bad parameter name\n"); st[3] = 1; return 0 - 1; }
        if count >= 2 {
            write("stage1: E-LS-UNSUPPORTED: more than 2 generic parameters are not implemented in B-LS yet\n");
            st[3] = 1;
            return 0 - 1;
        }
        let j = 0;
        while j < count {
            if post[135901 + j] == gn { write("generic: duplicate parameter\n"); st[3] = 1; return 0 - 1; }
            j = j + 1;
        }
        post[135901 + count] = gn;
        count = count + 1;
        skip(src, st, n);
        if st[0] < n && src[st[0]] == 58 {
            st[0] = st[0] + 1;
            skip(src, st, n);
            let bs = st[0];
            let bn = name_id(src, st, post);
            let bl = st[0] - bs;
            if st[5] == 0 || bl == 0 { write("generic: bad bound\n"); st[3] = 1; return 0 - 1; }
            let bc = bound_code(src, bs, bl, post);
            if bc < 0 {
                write("stage1: E-LS-UNSUPPORTED: unsupported generic bound (use Ord/Eq/Num/Add)\n");
                st[3] = 1;
                return 0 - 1;
            }
            if fi < 0 {
                write("stage1: E-LS-UNSUPPORTED: bounds on generic enum parameters are not implemented in B-LS yet\n");
                st[3] = 1;
                return 0 - 1;
            }
            post[133024 + fi * 8 + count - 1] = bc;
            skip(src, st, n);
        }
        if st[0] < n && src[st[0]] == 44 { st[0] = st[0] + 1; }
        else if st[0] < n && src[st[0]] == 93 { st[0] = st[0] + 1; break; }
        else { write("generic: expected , or ]\n"); st[3] = 1; return 0 - 1; }
    }
    post[135900] = count;
    return count;
}

// B4 signature pass: for generic functions, record parameter type descriptors,
// inline/where bounds, generic arity and the symbolic return parameter. This
// runs before emit_body so calls may precede the callee definition.
fn scan_sigs(src: Slice[U8], fd: Slice[Int], post: Slice[Int]) -> Int {
    let st: Array[Int, 16] = Array.zeroed();
    let ss: Slice[Int] = slice(st, 0, 16);
    let count = fd[0];
    let fi = 0;
    while fi < count {
        let base = 1 + fi * 8;
        let bs = fd[base + 4];
        ss[0] = fd[base] + fd[base + 1];
        ss[1] = bs;
        ss[2] = 0; ss[3] = 0; ss[4] = fi; ss[5] = 0; ss[12] = 65536;
        post[135584 + fi] = 0;
        post[135072 + fi * 4] = 0;
        post[135072 + fi * 4 + 1] = 0;
        post[135072 + fi * 4 + 2] = 0;
        post[135900] = 0;
        post[135899] = fi;
        let gc = scan_generic_list(src, ss, post);
        if ss[3] != 0 { return 4; }
        post[135072 + fi * 4] = gc;
        if gc > 0 {
            ss[0] = fd[base];
            ss[1] = bs;
            ss[3] = 0; ss[5] = 0;
            let nid = name_id(src, ss, post);
            post[135584 + fi] = nid;
            // Parameter type descriptors.
            ss[0] = fd[base + 6];
            ss[1] = fd[base + 7];
            ss[3] = 0;
            let pc = 0;
            while pc < 6 {
                skip(src, ss, ss[1]);
                if ss[0] >= ss[1] || src[ss[0]] == 41 { break; }
                if ss[0] + 3 <= ss[1] && src[ss[0]] == 118 && src[ss[0] + 1] == 97 && src[ss[0] + 2] == 108 && kw_end(src, ss[0] + 3, ss[1]) == 1 { ss[0] = ss[0] + 3; skip(src, ss, ss[1]); }
                if ss[0] + 3 <= ss[1] && src[ss[0]] == 109 && src[ss[0] + 1] == 117 && src[ss[0] + 2] == 116 && kw_end(src, ss[0] + 3, ss[1]) == 1 { ss[0] = ss[0] + 3; skip(src, ss, ss[1]); }
                if ss[0] + 3 <= ss[1] && src[ss[0]] == 114 && src[ss[0] + 1] == 101 && src[ss[0] + 2] == 102 && kw_end(src, ss[0] + 3, ss[1]) == 1 { ss[0] = ss[0] + 3; skip(src, ss, ss[1]); }
                let pid = name_id(src, ss, post);
                if ss[5] == 0 { write("generic: bad parameter\n"); return 4; }
                if expect_char(src, ss, 58, ss[1]) == 0 { write("generic: expected :\n"); return 4; }
                let pt = parse_ty(src, ss, post);
                if pt == 0 || ss[3] != 0 { write("generic: unsupported parameter type\n"); return 4; }
                post[132000 + fi * 8 + pc] = pt;
                pc = pc + 1;
                skip(src, ss, ss[1]);
                if ss[0] < ss[1] && src[ss[0]] == 44 { ss[0] = ss[0] + 1; }
                else { break; }
            }
            // Return type (symbolic, or a simple concrete type).
            ss[0] = fd[base + 7] + 1;
            ss[1] = bs;
            ss[3] = 0;
            skip(src, ss, ss[1]);
            if ss[0] + 1 < ss[1] && src[ss[0]] == 45 && src[ss[0] + 1] == 62 {
                ss[0] = ss[0] + 2;
                skip(src, ss, ss[1]);
                let rt = parse_ty(src, ss, post);
                if rt == 0 || ss[3] != 0 {
                    write("stage1: E-LS-UNSUPPORTED: generic function return type must be a parameter or a scalar/Slice type\n");
                    return 4;
                }
                if rt >= 100 { post[135072 + fi * 4 + 1] = rt; }
                else { post[135072 + fi * 4 + 2] = rt; }
                skip(src, ss, ss[1]);
            }
            // Optional `where A: Ord, B: Eq` clause.
            if ss[0] + 5 <= ss[1] && src[ss[0]] == 119 && src[ss[0] + 1] == 104 && src[ss[0] + 2] == 101 && src[ss[0] + 3] == 114 && src[ss[0] + 4] == 101 && kw_end(src, ss[0] + 5, ss[1]) == 1 {
                ss[0] = ss[0] + 5;
                while 1 {
                    skip(src, ss, ss[1]);
                    if ss[0] >= ss[1] || src[ss[0]] == 123 { break; }
                    let gn = name_id(src, ss, post);
                    if ss[5] == 0 { write("generic: bad where parameter\n"); return 4; }
                    let gi = gen_find(post, gn);
                    if gi < 0 { write("generic: where parameter is not generic\n"); return 4; }
                    if expect_char(src, ss, 58, ss[1]) == 0 { write("generic: expected :\n"); return 4; }
                    skip(src, ss, ss[1]);
                    let bs2 = ss[0];
                    let bn = name_id(src, ss, post);
                    let bl = ss[0] - bs2;
                    let bc = bound_code(src, bs2, bl, post);
                    if bc < 0 {
                        write("stage1: E-LS-UNSUPPORTED: unsupported generic bound (use Ord/Eq/Num/Add)\n");
                        return 4;
                    }
                    post[133024 + fi * 8 + gi] = bc;
                    skip(src, ss, ss[1]);
                    if ss[0] < ss[1] && src[ss[0]] == 44 { ss[0] = ss[0] + 1; }
                    else { break; }
                }
            }
            // Publish the generic call flag early (forward calls).
            let rv = post[135072 + fi * 4 + 1];
            if rv == 0 { rv = post[135072 + fi * 4 + 2]; }
            if rv == 0 { rv = 1; }
            let flag = 1073741824;
            if post[135072 + fi * 4 + 1] >= 100 { flag = flag | 536870912; }
            post[120000 + nid] = flag | rv;
        }
        post[135900] = 0;
        fi = fi + 1;
    }
    return 0;
}

// B5-6: parse a ref[T] type (T = Int/Str/Slice[U8]/Slice[Int]/Buffer[Int]).
// Returns 11/12/13/14/15 and consumes the type; 0 on error.
fn parse_ref_ty(src: Slice[U8], st: Slice[Int], n: Int) -> Int {
    if expect_char(src, st, 114, n) == 0 { return 0; }
    if expect_char(src, st, 101, n) == 0 { return 0; }
    if expect_char(src, st, 102, n) == 0 { return 0; }
    if expect_char(src, st, 91, n) == 0 { return 0; }
    skip(src, st, n);
    let r = 0;
    if st[0] < n && src[st[0]] == 73 {
        if expect_char(src, st, 73, n) == 0 { return 0; }
        if expect_char(src, st, 110, n) == 0 { return 0; }
        if expect_char(src, st, 116, n) == 0 { return 0; }
        r = 11;
    } else if st[0] < n && src[st[0]] == 83 && st[0] + 2 < n && src[st[0] + 1] == 116 && src[st[0] + 2] == 114 {
        if expect_char(src, st, 83, n) == 0 { return 0; }
        if expect_char(src, st, 116, n) == 0 { return 0; }
        if expect_char(src, st, 114, n) == 0 { return 0; }
        r = 12;
    } else if st[0] < n && src[st[0]] == 83 {
        if expect_char(src, st, 83, n) == 0 { return 0; }
        if expect_char(src, st, 108, n) == 0 { return 0; }
        if expect_char(src, st, 105, n) == 0 { return 0; }
        if expect_char(src, st, 99, n) == 0 { return 0; }
        if expect_char(src, st, 101, n) == 0 { return 0; }
        if expect_char(src, st, 91, n) == 0 { return 0; }
        skip(src, st, n);
        if st[0] < n && src[st[0]] == 85 {
            if expect_char(src, st, 85, n) == 0 { return 0; }
            if expect_char(src, st, 56, n) == 0 { return 0; }
            r = 13;
        } else {
            if expect_char(src, st, 73, n) == 0 { return 0; }
            if expect_char(src, st, 110, n) == 0 { return 0; }
            if expect_char(src, st, 116, n) == 0 { return 0; }
            r = 14;
        }
        if expect_char(src, st, 93, n) == 0 { return 0; }
    } else if st[0] + 6 <= n && src[st[0]] == 66 && src[st[0] + 1] == 117 && src[st[0] + 2] == 102 && src[st[0] + 3] == 102 && src[st[0] + 4] == 101 && src[st[0] + 5] == 114 {
        if expect_char(src, st, 66, n) == 0 { return 0; }
        if expect_char(src, st, 117, n) == 0 { return 0; }
        if expect_char(src, st, 102, n) == 0 { return 0; }
        if expect_char(src, st, 102, n) == 0 { return 0; }
        if expect_char(src, st, 101, n) == 0 { return 0; }
        if expect_char(src, st, 114, n) == 0 { return 0; }
        if expect_char(src, st, 91, n) == 0 { return 0; }
        if expect_char(src, st, 73, n) == 0 { return 0; }
        if expect_char(src, st, 110, n) == 0 { return 0; }
        if expect_char(src, st, 116, n) == 0 { return 0; }
        if expect_char(src, st, 93, n) == 0 { return 0; }
        r = 15;
    } else { return 0; }
    if expect_char(src, st, 93, n) == 0 { return 0; }
    return r;
}

// B5: classify a ref parameter type: 11 Int, 12 Str, 13 Slice[U8], 14 Slice[Int].
fn ref_type_code(src: Slice[U8], pos: Int, e: Int) -> Int {
    if pos + 3 <= e && src[pos] == 73 && src[pos + 1] == 110 && src[pos + 2] == 116 { return 11; }
    if pos + 3 <= e && src[pos] == 83 && src[pos + 1] == 116 && src[pos + 2] == 114 { return 12; }
    if pos + 11 <= e && src[pos] == 66 && src[pos + 1] == 117 && src[pos + 2] == 102 && src[pos + 3] == 102 && src[pos + 4] == 101 && src[pos + 5] == 114 && src[pos + 6] == 91 && src[pos + 7] == 73 && src[pos + 8] == 110 && src[pos + 9] == 116 && src[pos + 10] == 93 { return 15; }
    if pos + 9 <= e && src[pos] == 83 && src[pos + 1] == 108 && src[pos + 2] == 105 && src[pos + 3] == 99 && src[pos + 4] == 101 && src[pos + 5] == 91 {
        if src[pos + 6] == 85 && src[pos + 7] == 56 && src[pos + 8] == 93 { return 13; }
        if pos + 10 <= e && src[pos + 6] == 73 && src[pos + 7] == 110 && src[pos + 8] == 116 && src[pos + 9] == 93 { return 14; }
    }
    return 0;
}

// B5-1: record which parameters are `ref` (bit i = parameter i), keyed by
// function index. check_decls packs this into post[30000+name_id] high bits.
fn scan_refmask(src: Slice[U8], fd: Slice[Int], post: Slice[Int]) -> Int {
    let count = fd[0];
    let fi = 0;
    while fi < count {
        let base = 1 + fi * 8;
        let i = fd[base + 6];
        let e = fd[base + 7];
        let mask = 0;
        let pc = 0;
        let depth = 0;
        let start = 1;
        while i < e {
            let c = src[i];
            if depth == 0 && start == 1 {
                if c == 32 || c == 9 || c == 10 || c == 13 { i = i + 1; }
                else if c == 114 && i + 3 <= e && src[i + 1] == 101 && src[i + 2] == 102 && kw_end(src, i + 3, e) == 1 {
                    mask = mask | (1 << pc);
                    let q = i + 3;
                    while q < e && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    while q < e && is_ident_byte(src[q]) == 1 { q = q + 1; }
                    while q < e && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    if q < e && src[q] == 58 { q = q + 1; }
                    while q < e && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    post[130600 + fi * 8 + pc] = ref_type_code(src, q, e);
                    i = i + 3;
                    start = 0;
                } else { start = 0; }
            } else {
                if c == 91 || c == 40 { depth = depth + 1; }
                else if c == 93 || c == 41 { depth = depth - 1; }
                else if c == 44 && depth == 0 { pc = pc + 1; start = 1; }
                i = i + 1;
            }
        }
        post[130000 + fi] = mask;
        fi = fi + 1;
    }
    return 0;
}

// Declaration-level checks on the table (no source re-scan for signatures).
fn check_decls(src: Slice[U8], fd: Slice[Int], post: Slice[Int]) -> Int {
    let count = fd[0];
    let nst: Array[Int, 16] = Array.zeroed();
    let nsts: Slice[Int] = slice(nst, 0, 16);
    let k = 0;
    while k < count {
        let base = 1 + k * 8;
        let ns = fd[base];
        let nl = fd[base + 1];
        let j = 0;
        while j < k {
            let obase = 1 + j * 8;
            if fd[obase + 1] == nl {
                let os = fd[obase];
                let same = 1;
                let t = 0;
                while t < nl {
                    if src[os + t] != src[ns + t] { same = 0; break; }
                    t = t + 1;
                }
                if same == 1 {
                    write("stage1: E-LS-DUP: duplicate function name\n");
                    return 4;
                }
            }
            j = j + 1;
        }
        nsts[0] = ns;
        nsts[1] = nl;
        let nid = name_id(src, nsts, post);
        post[130500 + nid] = (fd[base + 2] + 1) | (post[130000 + k] << 8);
        if nl == 4 && src[ns] == 109 && src[ns + 1] == 97 && src[ns + 2] == 105 && src[ns + 3] == 110 {

            if fd[base + 2] != 0 {
                write("stage1: E-LS-MAIN: main must not take parameters\n");
                return 4;
            }
            if fd[base + 3] != 1 {
                write("stage1: E-LS-MAIN: main must return Int\n");
                return 4;
            }
        }
        k = k + 1;
    }
    return 0;
}

// Table lookup by name span; `-1` when the identifier is not a declared fn
// (builtins, enum variants, struct names, locals).
fn fd_find(src: Slice[U8], fd: Slice[Int], s: Int, l: Int) -> Int {
    let count = fd[0];
    let k = 0;
    while k < count {
        let base = 1 + k * 8;
        if fd[base + 1] == l {
            let os = fd[base];
            let same = 1;
            let j = 0;
            while j < l {
                if src[os + j] != src[s + j] { same = 0; break; }
                j = j + 1;
            }
            if same == 1 { return k; }
        }
        k = k + 1;
    }
    return 0 - 1;
}

// Call-site check, separated from emit: for every call to a declared function,
// the argument count must match the declaration (same message as the parser's
// late check, but reported before any code is generated).
// R3.6: structured-diagnostics emission helper (single function: the seed's
// MAX_FUNCS table is exactly full - 127 existing + this one = 128 limit).
//   mode 0: print "line:col: " for source offset `off` (1-based line; 1-based
//           column counting Unicode scalar values - UTF-8 continuation bytes
//           10xxxxxx do not advance the column); `src` must cover [0, off).
//   mode 1: print the decimal form of the non-negative integer `off`.
// Diagnostic paths only - runs once before exit, cost is irrelevant.
fn diag_pos(src: Slice[U8], off: Int, mode: Int) -> Int {
    if mode != 0 {
        let w = off;
        if w == 0 { write("0"); return 0; }
        let p = 1;
        while p <= w / 10 { p = p * 10; }
        while p > 0 {
            let d = (w / p) % 10;
            if d == 0 { write("0"); }
            else if d == 1 { write("1"); }
            else if d == 2 { write("2"); }
            else if d == 3 { write("3"); }
            else if d == 4 { write("4"); }
            else if d == 5 { write("5"); }
            else if d == 6 { write("6"); }
            else if d == 7 { write("7"); }
            else if d == 8 { write("8"); }
            else { write("9"); }
            p = p / 10;
        }
        return 0;
    }
    let ln = 1;
    let i = 0;
    while i < off { if src[i] == 10 { ln = ln + 1; } i = i + 1; }
    let cs = off;
    while cs > 0 { if src[cs - 1] == 10 { break; } cs = cs - 1; }
    let col = 1;
    let j = cs;
    while j < off { let b = src[j]; if b < 128 || b > 191 { col = col + 1; } j = j + 1; }
    let p = 1;
    while p <= ln / 10 { p = p * 10; }
    while p > 0 {
        let d = (ln / p) % 10;
        if d == 0 { write("0"); }
        else if d == 1 { write("1"); }
        else if d == 2 { write("2"); }
        else if d == 3 { write("3"); }
        else if d == 4 { write("4"); }
        else if d == 5 { write("5"); }
        else if d == 6 { write("6"); }
        else if d == 7 { write("7"); }
        else if d == 8 { write("8"); }
        else { write("9"); }
        p = p / 10;
    }
    write(":");
    let q = 1;
    while q <= col / 10 { q = q * 10; }
    while q > 0 {
        let d = (col / q) % 10;
        if d == 0 { write("0"); }
        else if d == 1 { write("1"); }
        else if d == 2 { write("2"); }
        else if d == 3 { write("3"); }
        else if d == 4 { write("4"); }
        else if d == 5 { write("5"); }
        else if d == 6 { write("6"); }
        else if d == 7 { write("7"); }
        else if d == 8 { write("8"); }
        else { write("9"); }
        q = q / 10;
    }
    write(": ");
    return 0;
}

fn check_calls(src: Slice[U8], fd: Slice[Int]) -> Int {
    let count = fd[0];
    let r = 0;
    while r < count {
        let base = 1 + r * 8;
        let bs = fd[base + 4];
        let be = fd[base + 5];
        let i = bs;
        while i < be {
            let c = src[i];
            if c == 32 || c == 9 || c == 10 || c == 13 {
                i = i + 1;
            } else if c == 47 && i + 1 < be && src[i + 1] == 47 {
                i = i + 2;
                while i < be && src[i] != 10 { i = i + 1; }
            } else if c == 47 && i + 1 < be && src[i + 1] == 42 {
                i = i + 2;
                while i + 1 < be && (src[i] != 42 || src[i + 1] != 47) { i = i + 1; }
                if i + 1 < be { i = i + 2; }
            } else if c == 34 {
                i = i + 1;
                while i < be {
                    if src[i] == 92 { i = i + 2; }
                    else if src[i] == 34 { i = i + 1; break; }
                    else { i = i + 1; }
                }
            } else if is_ident_byte(c) == 1 {
                let s = i;
                while i < be && is_ident_byte(src[i]) == 1 { i = i + 1; }
                let l = i - s;
                // R2.6-C: `x.method(...)` — an identifier directly after `.`
                // is a member call (receiver is not a caller-supplied argument);
                // the textual arity pre-scan must not count its args.
                if s > 0 && src[s - 1] == 46 { continue; }
                let k = fd_find(src, fd, s, l);
                if k >= 0 {
                    let q = i;
                    while q < be && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    if q < be && src[q] == 91 {
                        let gd = 1;
                        q = q + 1;
                        while q < be && gd > 0 {
                            if src[q] == 91 { gd = gd + 1; }
                            else if src[q] == 93 { gd = gd - 1; }
                            q = q + 1;
                        }
                    }
                    while q < be && (src[q] == 32 || src[q] == 9 || src[q] == 10 || src[q] == 13) { q = q + 1; }
                    if q < be && src[q] == 40 {
                        q = q + 1;
                        let d = 0;
                        let commas = 0;
                        let any = 0;
                        while q < be {
                            let ch = src[q];
                            if ch == 34 {
                                q = q + 1;
                                while q < be {
                                    if src[q] == 92 { q = q + 2; }
                                    else if src[q] == 34 { q = q + 1; break; }
                                    else { q = q + 1; }
                                }
                            } else if ch == 47 && q + 1 < be && src[q + 1] == 47 {
                                q = q + 2;
                                while q < be && src[q] != 10 { q = q + 1; }
                            } else if ch == 47 && q + 1 < be && src[q + 1] == 42 {
                                q = q + 2;
                                while q + 1 < be && (src[q] != 42 || src[q + 1] != 47) { q = q + 1; }
                                if q + 1 < be { q = q + 2; }
                            } else if ch == 40 || ch == 91 {
                                d = d + 1;
                                q = q + 1;
                            } else if ch == 41 && d == 0 {
                                q = q + 1;
                                break;
                            } else if ch == 93 && d == 0 {
                                q = q + 1;
                                break;
                            } else if ch == 41 || ch == 93 {
                                d = d - 1;
                                q = q + 1;
                            } else if ch == 44 && d == 0 {
                                commas = commas + 1;
                                q = q + 1;
                            } else {
                                if ch != 32 && ch != 9 && ch != 10 && ch != 13 { any = 1; }
                                q = q + 1;
                            }
                        }
                        let actual = 0;
                        if any == 1 { actual = commas + 1; }
                        let kbase = 1 + k * 8;
                        if actual != fd[kbase + 2] {
                            write("stage1: E-LS-ARITY: ");
                            diag_pos(src, s, 0);
                            write("function call argument count mismatch\n");
                            write("  fix-it: expected ");
                            diag_pos(src, fd[kbase + 2], 1);
                            write(" argument(s), call has ");
                            diag_pos(src, actual, 1);
                            write(" - add the missing argument or align the signature\n");
                            return 4;
                        }
                    }
                }
            } else {
                i = i + 1;
            }
        }
        r = r + 1;
    }
    return 0;
}

fn expect_char(src: Slice[U8], st: Slice[Int], ch: Int, n: Int) -> Int {
    skip(src, st, n);
    if st[0] < n && src[st[0]] == ch {
        st[0] = st[0] + 1;
        return 1;
    }
    return 0;
}

fn emit1(code: Slice[U8], st: Slice[Int], b: Int) -> Int {
    code[st[0]] = b;
    st[0] = st[0] + 1;
    return 0;
}

fn emit4(code: Slice[U8], st: Slice[Int], v: Int) -> Int {
    emit1(code, st, v & 255);
    emit1(code, st, (v >> 8) & 255);
    emit1(code, st, (v >> 16) & 255);
    emit1(code, st, (v >> 24) & 255);
    return 0;
}

fn put32(code: Slice[U8], off: Int, v: Int) -> Int {
    code[off] = v & 255;
    code[off + 1] = (v >> 8) & 255;
    code[off + 2] = (v >> 16) & 255;
    code[off + 3] = (v >> 24) & 255;
    return 0;
}

fn put16(out: Slice[U8], off: Int, v: Int) -> Int {
    out[off] = v & 255;
    out[off + 1] = (v >> 8) & 255;
    return 0;
}

fn put64(out: Slice[U8], off: Int, v: Int) -> Int {
    let i = 0;
    while i < 8 {
        out[off + i] = v & 255;
        v = v >> 8;
        i = i + 1;
    }
    return 0;
}

fn copy(dst: Slice[U8], src: Slice[U8], n: Int) -> Int {
    let i = 0;
    while i < n {
        dst[i] = src[i];
        i = i + 1;
    }
    return 0;
}

// Name table (variable-length byte pool):
//   post[16000] = name count
//   post[16001] = bytes used in pool
//   entry i at 10002 + i*2 = { byte_off, byte_len }
//   byte pool starts at word 12000; offsets are byte offsets.
fn name_id(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let start = st[0];
    let len = 0;
    while st[0] < st[1] {
        let cc = src[st[0]];
        if (cc >= 97 && cc <= 122) || (cc >= 65 && cc <= 90) || (cc >= 48 && cc <= 57) || cc == 95 || cc >= 128 {
            st[0] = st[0] + 1;
            len = len + 1;
        } else {
            break;
        }
    }
    let slen = len;
    if slen > 256 { slen = 256; }
    st[5] = slen;
    if slen == 0 { return 0; }

    let cnt = post[16000];
    let i = 0;
    while i < cnt {
        let eb = 16002 + i * 2;
        if post[eb + 1] == slen {
            let off = post[eb];
            let same = 1;
            let j = 0;
            while j < slen {
                let idx = off + j;
                let w = post[18000 + idx / 8];
                let ch = (w >> ((idx % 8) * 8)) & 255;
                if ch != src[start + j] { same = 0; break; }
                j = j + 1;
            }
            if same == 1 { return i; }
        }
        i = i + 1;
    }

    let used = post[16001];
    let eb = 16002 + cnt * 2;
    post[eb] = used;
    post[eb + 1] = slen;
    let j = 0;
    while j < slen {
        let idx = used + j;
        post[18000 + idx / 8] = post[18000 + idx / 8] | (src[start + j] << ((idx % 8) * 8));
        j = j + 1;
    }
    post[16000] = cnt + 1;
    post[16001] = used + slen;
    return cnt;
}

// Builtin name -> code: 1 argc, 2 arg_len, 3 arg_byte, 4 read_file, 5 write_file.
fn builtin_code(src: Slice[U8], start: Int, len: Int) -> Int {
    if len == 4 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 103 && src[start + 3] == 99 { return 1; }
    if len == 7 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 103 && src[start + 3] == 95 && src[start + 4] == 108 && src[start + 5] == 101 && src[start + 6] == 110 { return 2; }
    if len == 8 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 103 && src[start + 3] == 95 && src[start + 4] == 98 && src[start + 5] == 121 && src[start + 6] == 116 && src[start + 7] == 101 { return 3; }
    if len == 9 && src[start] == 114 && src[start + 1] == 101 && src[start + 2] == 97 && src[start + 3] == 100 && src[start + 4] == 95 && src[start + 5] == 102 && src[start + 6] == 105 && src[start + 7] == 108 && src[start + 8] == 101 { return 4; }
    if len == 10 && src[start] == 119 && src[start + 1] == 114 && src[start + 2] == 105 && src[start + 3] == 116 && src[start + 4] == 101 && src[start + 5] == 95 && src[start + 6] == 102 && src[start + 7] == 105 && src[start + 8] == 108 && src[start + 9] == 101 { return 5; }
    if len == 11 && src[start] == 99 && src[start + 1] == 111 && src[start + 2] == 110 && src[start + 3] == 99 && src[start + 4] == 97 && src[start + 5] == 116 && src[start + 6] == 95 && src[start + 7] == 105 && src[start + 8] == 110 && src[start + 9] == 116 && src[start + 10] == 111 { return 6; }
    if len == 11 && src[start] == 97 && src[start + 1] == 112 && src[start + 2] == 112 && src[start + 3] == 101 && src[start + 4] == 110 && src[start + 5] == 100 && src[start + 6] == 95 && src[start + 7] == 105 && src[start + 8] == 110 && src[start + 9] == 116 && src[start + 10] == 111 { return 7; }
    if len == 11 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 114 && src[start + 7] == 101 && src[start + 8] == 115 && src[start + 9] == 101 && src[start + 10] == 116 { return 8; }
    if len == 11 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 97 && src[start + 7] == 108 && src[start + 8] == 108 && src[start + 9] == 111 && src[start + 10] == 99 { return 9; }
    if len == 10 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 117 && src[start + 7] == 115 && src[start + 8] == 101 && src[start + 9] == 100 { return 10; }
    if len == 12 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 98 && src[start + 7] == 117 && src[start + 8] == 100 && src[start + 9] == 103 && src[start + 10] == 101 && src[start + 11] == 116 { return 11; }
    if len == 10 && src[start] == 98 && src[start + 1] == 117 && src[start + 2] == 102 && src[start + 3] == 102 && src[start + 4] == 101 && src[start + 5] == 114 && src[start + 6] == 95 && src[start + 7] == 110 && src[start + 8] == 101 && src[start + 9] == 119 { return 12; }
    if len == 10 && src[start] == 98 && src[start + 1] == 117 && src[start + 2] == 102 && src[start + 3] == 102 && src[start + 4] == 101 && src[start + 5] == 114 && src[start + 6] == 95 && src[start + 7] == 108 && src[start + 8] == 101 && src[start + 9] == 110 { return 13; }
    if len == 10 && src[start] == 98 && src[start + 1] == 117 && src[start + 2] == 102 && src[start + 3] == 102 && src[start + 4] == 101 && src[start + 5] == 114 && src[start + 6] == 95 && src[start + 7] == 99 && src[start + 8] == 97 && src[start + 9] == 112 { return 14; }
    if len == 11 && src[start] == 98 && src[start + 1] == 117 && src[start + 2] == 102 && src[start + 3] == 102 && src[start + 4] == 101 && src[start + 5] == 114 && src[start + 6] == 95 && src[start + 7] == 112 && src[start + 8] == 117 && src[start + 9] == 115 && src[start + 10] == 104 { return 15; }
    if len == 10 && src[start] == 98 && src[start + 1] == 117 && src[start + 2] == 102 && src[start + 3] == 102 && src[start + 4] == 101 && src[start + 5] == 114 && src[start + 6] == 95 && src[start + 7] == 103 && src[start + 8] == 101 && src[start + 9] == 116 { return 16; }
    if len == 14 && src[start] == 115 && src[start + 1] == 116 && src[start + 2] == 114 && src[start + 3] == 95 && src[start + 4] == 116 && src[start + 5] == 114 && src[start + 6] == 121 && src[start + 7] == 95 && src[start + 8] == 99 && src[start + 9] == 111 && src[start + 10] == 110 && src[start + 11] == 99 && src[start + 12] == 97 && src[start + 13] == 116 { return 17; }
    if len == 10 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 115 && src[start + 7] == 116 && src[start + 8] == 97 && src[start + 9] == 116 { return 18; }
    if len == 11 && src[start] == 114 && src[start + 1] == 101 && src[start + 2] == 103 && src[start + 3] == 105 && src[start + 4] == 111 && src[start + 5] == 110 && src[start + 6] == 95 && src[start + 7] == 117 && src[start + 8] == 115 && src[start + 9] == 101 && src[start + 10] == 100 { return 19; }
    if len == 10 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 109 && src[start + 7] == 97 && src[start + 8] == 114 && src[start + 9] == 107 { return 20; }
    if len == 12 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 114 && src[start + 7] == 101 && src[start + 8] == 119 && src[start + 9] == 105 && src[start + 10] == 110 && src[start + 11] == 100 { return 21; }
    if len == 10 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 102 && src[start + 7] == 114 && src[start + 8] == 101 && src[start + 9] == 101 { return 22; }
    if len == 14 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 99 && src[start + 7] == 111 && src[start + 8] == 97 && src[start + 9] == 108 && src[start + 10] == 101 && src[start + 11] == 115 && src[start + 12] == 99 && src[start + 13] == 101 { return 23; }
    // R4.7: region_limit() and arena_compact().
    if len == 12 && src[start] == 114 && src[start + 1] == 101 && src[start + 2] == 103 && src[start + 3] == 105 && src[start + 4] == 111 && src[start + 5] == 110 && src[start + 6] == 95 && src[start + 7] == 108 && src[start + 8] == 105 && src[start + 9] == 109 && src[start + 10] == 105 && src[start + 11] == 116 { return 24; }
    if len == 13 && src[start] == 97 && src[start + 1] == 114 && src[start + 2] == 101 && src[start + 3] == 110 && src[start + 4] == 97 && src[start + 5] == 95 && src[start + 6] == 99 && src[start + 7] == 111 && src[start + 8] == 109 && src[start + 9] == 112 && src[start + 10] == 97 && src[start + 11] == 99 && src[start + 12] == 116 { return 25; }
    return 0;
}

// Int variable table: [50000] count, entry i at 50001 + i*4 { name, fn, off, meta }
// meta layout:
//   bits 0..7    type (1 Int, 2 U8, 3 Str, 4 Slice[U8], 5 Slice[Int], 100 generic T)
//   bit 8        val (immutable binding)
//   bits 10..29  declaration position (dpos)
//   bits 30..49  scope end (send)
// `var_find` chooses the visible declaration with the largest dpos, so later
// `let` declarations shadow earlier ones without changing slot layout.
fn var_find(post: Slice[Int], nm: Int, fnidx: Int, pos: Int) -> Int {
    let cnt = post[50000];
    let best = 0 - 1;
    let best_dpos = 0 - 1;
    let i = 0;
    while i < cnt {
        if post[50001 + i * 4] == nm && post[50002 + i * 4] == fnidx {
            let meta = post[50004 + i * 4];
            let dpos = (meta >> 10) & 1048575;
            let send = (meta >> 30) & 1048575;
            if dpos <= pos && pos < send && dpos >= best_dpos {
                best = i;
                best_dpos = dpos;
            }
        }
        i = i + 1;
    }
    return best;
}

fn var_find_any(post: Slice[Int], nm: Int, fnidx: Int) -> Int {
    let cnt = post[50000];
    let i = 0;
    while i < cnt {
        if post[50001 + i * 4] == nm && post[50002 + i * 4] == fnidx { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn var_add(post: Slice[Int], nm: Int, fnidx: Int, off: Int, span: Int) -> Int {
    let c = post[50000];
    post[50001 + c * 4] = nm;
    post[50002 + c * 4] = fnidx;
    post[50003 + c * 4] = off;
    post[50004 + c * 4] = span;
    post[50000] = c + 1;
    return c;
}

fn var_is_buffer(post: Slice[Int], nm: Int, fnidx: Int, pos: Int) -> Int {
    let vi = var_find(post, nm, fnidx, pos);
    if vi >= 0 && ((post[50004 + vi * 4] & 255) == 9 || (post[50004 + vi * 4] & 255) == 15) { return 1; }
    return 0;
}

fn var_span(dpos: Int, send: Int, pval: Int) -> Int {
    return (dpos << 10) | (send << 30) | (pval << 8);
}

fn var_set_ty(post: Slice[Int], vi: Int, ty: Int) -> Int {
    let meta = post[50004 + vi * 4];
    post[50004 + vi * 4] = (meta - (meta & 255)) | ty;
    return 0;
}

// B5-8: lightweight lifetime/escape tracking for `ref` values.
//   post[136000 + vi] = (send << 1) | origin, where 0 means "unknown".
//   origin 0: reborrow of a `ref` parameter (outlives the callee);
//   origin 1: address of a local slot (dies at scope end `send`).
//   Unknown entries are treated as origin 1 / send 0, i.e. maximally local,
//   so a missing record can only cause a rejection, never a false accept.
//   post[135802] carries the lifetime of the ref returned by the call that is
//   currently being parsed (see parse_expr / make_ref_arg).
// Join one ref-argument lifetime into the pending call-result lifetime.
// A ref parameter (origin 0) contributes no upper bound.
fn rl_join(post: Slice[Int], life: Int) -> Int {
    // cur == 0 means "no ref argument seen yet", i.e. no upper bound.
    let cur = post[135802];
    let oc = cur & 1;
    let ol = life & 1;
    let sc = cur >> 1;
    let sl = life >> 1;
    if oc == 0 { sc = 1048575; }
    if ol == 0 { sl = 1048575; }
    if sl < sc { sc = sl; }
    post[135802] = (sc << 1) | (oc | ol);
    return 0;
}

// B5: load a Buffer handle; Ref Buffer (type 15) stores a pointer to the handle.
fn push_handle(post: Slice[Int], st: Slice[Int], vi: Int) -> Int {
    push_post(post, st, 1, vi);
    if (post[50004 + vi * 4] & 255) == 15 { push_post(post, st, 76, 0); }
    set_ty(post, st, 9);
    return 0;
}

// B5-9: when an enclosing payload expects a `ref` type (st[10]) and the
// variable itself has that ref type, read the pointer instead of dereferencing.
fn push_var_expect(post: Slice[Int], st: Slice[Int], vi: Int) -> Int {
    let want = st[10];
    if want >= 11 && want <= 15 {
        if (post[50004 + vi * 4] & 255) == want {
            push_post(post, st, 75, vi);
            set_ty(post, st, want);
            return 0;
        }
    }
    push_var(post, st, vi);
    return 0;
}

// B5-1: load a variable. Ref Int (type 11) stores a pointer; dereference it.
fn push_var(post: Slice[Int], st: Slice[Int], vi: Int) -> Int {
    let vty = post[50004 + vi * 4] & 255;
    if vty == 0 { vty = 1; }
    if vty == 11 {
        push_post(post, st, 1, vi);
        push_post(post, st, 76, 0);
        set_ty(post, st, 1);
    } else if vty == 12 {
        push_post(post, st, 77, vi);
        set_ty(post, st, 3);
    } else if vty == 13 {
        push_post(post, st, 78, vi);
        set_ty(post, st, 4);
    } else if vty == 14 {
        push_post(post, st, 78, vi);
        set_ty(post, st, 5);
    } else if vty == 15 {
        push_post(post, st, 1, vi);
        push_post(post, st, 76, 0);
        set_ty(post, st, 9);
    } else {
        push_post(post, st, 1, vi);
        set_ty(post, st, vty);
    }
    return 0;
}

// Metadata tables live in the high half of `post`:
//   [4096] array count, entries at 4097 + i*3 { name, meta, send }
//   [66400] slice count, entries at 66401 + i*2 { name, meta }
// meta: off (bits 0..30) | elem << 31 | fn << 35 (7 bits) | len << 42
// B5-9: `send` is the array's declaration scope end (used by escape checks).
fn arr_find(post: Slice[Int], nm: Int, fnidx: Int) -> Int {
    let cnt = post[4096];
    let i = 0;
    while i < cnt {
        let meta = post[4098 + i * 3];
        if post[4097 + i * 3] == nm && ((meta >> 35) & 127) == fnidx {
            return i;
        }
        i = i + 1;
    }
    return 0 - 1;
}

fn sl_find(post: Slice[Int], nm: Int, fnidx: Int) -> Int {
    let cnt = post[66400];
    let i = 0;
    while i < cnt {
        let meta = post[66402 + i * 2];
        if post[66401 + i * 2] == nm && ((meta >> 35) & 127) == fnidx {
            return i;
        }
        i = i + 1;
    }
    return 0 - 1;
}

fn add_arr(post: Slice[Int], nm: Int, meta: Int, send: Int) -> Int {
    let c = post[4096];
    post[4097 + c * 3] = nm;
    post[4098 + c * 3] = meta;
    post[4099 + c * 3] = send;
    post[4096] = c + 1;
    return c;
}

fn add_sl(post: Slice[Int], nm: Int, meta: Int) -> Int {
    let c = post[66400];
    post[66401 + c * 2] = nm;
    post[66402 + c * 2] = meta;
    post[66400] = c + 1;
    return c;
}

// Str variable table: [15000] count, entry i at 15001 + i*4 { name, fn, off }
// Each Str slot is 24 bytes: base, byte_len, char_len.
fn str_find(post: Slice[Int], nm: Int, fnidx: Int) -> Int {
    let cnt = post[15000];
    let i = 0;
    while i < cnt {
        if post[15001 + i * 4] == nm && post[15002 + i * 4] == fnidx { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn str_add(post: Slice[Int], nm: Int, fnidx: Int, off: Int) -> Int {
    let c = post[15000];
    post[15001 + c * 4] = nm;
    post[15002 + c * 4] = fnidx;
    post[15003 + c * 4] = off;
    post[15004 + c * 4] = 0;
    post[15000] = c + 1;
    return c;
}

fn utf8_count(s: Slice[U8], start: Int, len: Int) -> Int {
    let n = 0;
    let i = 0;
    while i < len {
        let b = s[start + i];
        if (b & 192) != 128 { n = n + 1; }
        i = i + 1;
    }
    return n;
}

// Parse a "..." literal at st[0] into data. st[6] is the data cursor;
// st[7] receives the literal start. Returns byte length.
fn parse_str_lit(src: Slice[U8], st: Slice[Int], data: Slice[U8]) -> Int {
    if expect_char(src, st, 34, st[1]) == 0 { st[3] = 1; return 0; }
    let start = st[6];
    let len = 0;
    while st[0] < st[1] && src[st[0]] != 34 {
        let cc = src[st[0]];
        if cc == 92 && st[0] + 1 < st[1] {
            st[0] = st[0] + 1;
            cc = src[st[0]];
            if cc == 110 { cc = 10; }
            else if cc == 116 { cc = 9; }
            else if cc == 114 { cc = 13; }
        }
        data[st[6]] = cc;
        st[6] = st[6] + 1;
        len = len + 1;
        st[0] = st[0] + 1;
    }
    if expect_char(src, st, 34, st[1]) == 0 { st[3] = 1; return 0; }
    data[st[6]] = 0;
    st[6] = st[6] + 1;
    st[7] = start;
    return len;
}

// Struct table: [5120] count, entry i at 5121 + i*18 { name, nfields,
//   then 8 * { field_name, meta } }; meta = off (bits 0..30) | elem << 31.
fn st_find(post: Slice[Int], nm: Int) -> Int {
    let cnt = post[5120];
    let i = 0;
    while i < cnt {
        if post[5121 + i * 18] == nm { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn st_add(post: Slice[Int], nm: Int) -> Int {
    let c = post[5120];
    let base = 5121 + c * 18;
    post[base] = nm;
    post[base + 1] = 0;
    post[5120] = c + 1;
    return c;
}

fn st_field_add(post: Slice[Int], si: Int, fname: Int, meta: Int) -> Int {
    let base = 5121 + si * 18;
    let n = post[base + 1];
    post[base + 2 + n * 2] = fname;
    post[base + 3 + n * 2] = meta;
    post[base + 1] = n + 1;
    return n;
}

fn st_field_find(post: Slice[Int], si: Int, fname: Int) -> Int {
    let base = 5121 + si * 18;
    let cnt = post[base + 1];
    let i = 0;
    while i < cnt {
        if post[base + 2 + i * 2] == fname { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn st_size(post: Slice[Int], si: Int) -> Int {
    let base = 5121 + si * 18;
    let cnt = post[base + 1];
    let i = 0;
    let mx = 0;
    while i < cnt {
        let meta = post[base + 3 + i * 2];
        let off = meta & 2147483647;
        let elem = (meta >> 31) & 15;
        let esz = elem;
        if elem >= 11 { esz = 8; }
        if off + esz > mx { mx = off + esz; }
        i = i + 1;
    }
    return mx;
}

// Struct variables: [6400] count, entry i at 6401 + i*4 { name, fn, off, sidx }
fn sv_find(post: Slice[Int], nm: Int, fnidx: Int) -> Int {
    let cnt = post[6400];
    let i = 0;
    while i < cnt {
        if post[6401 + i * 4] == nm && post[6402 + i * 4] == fnidx { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

// B5-8: the declaration scope end (send) is packed above the 31-bit offset so
// escape checks can compare the lifetime of a struct variable with a ref.
// `packed` = off | (send << 31); the 6-slot ABI forbids a 7th argument.
fn sv_add(post: Slice[Int], nm: Int, fnidx: Int, packed: Int, sidx: Int) -> Int {
    let c = post[6400];
    post[6401 + c * 4] = nm;
    post[6402 + c * 4] = fnidx;
    post[6403 + c * 4] = packed;
    post[6404 + c * 4] = sidx;
    post[6400] = c + 1;
    return c;
}

// Enum table: [7000] count, entry i at 7001 + i*18 { name, nvariants,
//   then 8 * { variant_name, tag } }
fn en_find(post: Slice[Int], nm: Int) -> Int {
    let cnt = post[7000];
    let i = 0;
    while i < cnt {
        if post[7001 + i * 18] == nm { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn en_add(post: Slice[Int], nm: Int) -> Int {
    let c = post[7000];
    let base = 7001 + c * 18;
    post[base] = nm;
    post[base + 1] = 0;
    post[7000] = c + 1;
    return c;
}

fn en_var_add(post: Slice[Int], ei: Int, vname: Int, tag: Int) -> Int {
    let base = 7001 + ei * 18;
    let n = post[base + 1];
    post[base + 2 + n * 2] = vname;
    post[base + 3 + n * 2] = tag;
    post[base + 1] = n + 1;
    return n;
}

fn en_var_find(post: Slice[Int], ei: Int, vname: Int) -> Int {
    let base = 7001 + ei * 18;
    let cnt = post[base + 1];
    let i = 0;
    while i < cnt {
        if post[base + 2 + i * 2] == vname { return post[base + 3 + i * 2]; }
        i = i + 1;
    }
    return 0 - 1;
}

// Option/Result variable table: [90000] count, entry i at 90001 + i*6
//   { name, fn, kind, t1, t2, off }   kind: 1 Option, 2 Result
// type codes: 1 Int, 2 U8, 3 Str, 4 Slice[U8], 5 Slice[Int]
fn opt_find(post: Slice[Int], nm: Int, fnidx: Int) -> Int {
    let cnt = post[90000];
    let i = 0;
    while i < cnt {
        if post[90001 + i * 6] == nm && post[90002 + i * 6] == fnidx { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn opt_add(post: Slice[Int], nm: Int, fnidx: Int, meta: Int, off: Int) -> Int {
    let c = post[90000];
    let base = 90001 + c * 6;
    post[base] = nm;
    post[base + 1] = fnidx;
    post[base + 2] = meta;
    post[base + 3] = 0;
    post[base + 4] = 0;
    post[base + 5] = off;
    post[90000] = c + 1;
    return c;
}

fn ty_width(ty: Int) -> Int {
    if ty == 3 { return 3; }
    if ty == 4 || ty == 5 { return 2; }
    return 1;
}

fn ty_size(ty: Int) -> Int {
    return 8 + ty_width(ty) * 8;
}

// Expression type encoding (post[110000 + i] holds the type of post entry i):
//   scalar: 1 Int, 2 U8, 3 Str, 4 Slice[U8], 5 Slice[Int]
//   generic: 6 Option | t1 << 8, 7 Result | t1 << 8 | t2 << 16
fn elem_ty(elem: Int) -> Int {
    if elem == 1 { return 2; }
    if elem >= 11 { return elem; }
    return 1;
}

fn slice_ty(elem: Int) -> Int {
    if elem == 1 { return 4; }
    return 5;
}

fn ty_kind(ty: Int) -> Int { return ty & 255; }
fn ty_t1(ty: Int) -> Int { return (ty >> 8) & 255; }
fn ty_t2(ty: Int) -> Int { return (ty >> 16) & 255; }
fn mk_opt_ty(t1: Int) -> Int { return 6 | (t1 << 8); }
fn mk_res_ty(t1: Int, t2: Int) -> Int { return 7 | (t1 << 8) | (t2 << 16); }

// B4: generic parameter table for the signature/body currently being parsed.
//   post[135900] = count (0..2), post[135901 + i] = name id
fn gen_find(post: Slice[Int], nm: Int) -> Int {
    let c = post[135900];
    let i = 0;
    while i < c {
        if post[135901 + i] == nm { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

// Peek an identifier; if it names a current generic parameter, return 100+idx
// and consume it, otherwise rewind and return -1.
fn gen_peek(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let save = st[0];
    skip(src, st, st[1]);
    if st[0] >= st[1] || is_ident_byte(src[st[0]]) == 0 { st[0] = save; return 0 - 1; }
    let nid = name_id(src, st, post);
    if st[5] == 0 { st[0] = save; return 0 - 1; }
    let gi = gen_find(post, nid);
    if gi >= 0 { return 100 + gi; }
    st[0] = save;
    return 0 - 1;
}

// Parse a concrete payload type: Int, U8, Str, Slice[U8], Slice[Int],
// Buffer[Int] (type 9; handle-sized, used by Buffer.try_new's Result).
// B4: a current generic parameter name yields 100 + index.
fn parse_ty(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let n = st[1];
    skip(src, st, n);
    if st[0] >= n { st[3] = 1; return 0; }
    let gt = gen_peek(src, st, post);
    if gt >= 0 { return gt; }
    let c = src[st[0]];
    if c == 114 && kw_end(src, st[0] + 3, n) == 1 {
        // B5-9: `ref[T]` is a pointer-sized payload (borrow stored in a value).
        let rvt = parse_ref_ty(src, st, n);
        if rvt == 0 { st[3] = 1; return 0; }
        return rvt;
    }
    if c == 66 && st[0] + 6 <= n && src[st[0] + 1] == 117 && src[st[0] + 2] == 102 && src[st[0] + 3] == 102 && src[st[0] + 4] == 101 && src[st[0] + 5] == 114 && kw_end(src, st[0] + 6, n) == 1 {
        // B3-3: Buffer[Int] is the only Buffer payload type; the value is the
        // arena handle (same representation as a Buffer[Int] let).
        if expect_char(src, st, 66, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 117, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 102, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 102, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 101, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 91, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 73, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 110, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 116, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
        return 9;
    }
    if c == 73 {
        if expect_char(src, st, 73, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 110, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 116, n) == 0 { st[3] = 1; return 0; }
        return 1;
    }
    if c == 85 {
        if expect_char(src, st, 85, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 56, n) == 0 { st[3] = 1; return 0; }
        return 2;
    }
    if c == 83 && st[0] + 2 < n && src[st[0] + 1] == 116 && src[st[0] + 2] == 114 {
        if expect_char(src, st, 83, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 116, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        return 3;
    }
    if c == 83 {
        if expect_char(src, st, 83, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 108, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 105, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 99, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 101, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 91, n) == 0 { st[3] = 1; return 0; }
        skip(src, st, n);
        let elem = 0;
        if st[0] + 6 <= n && src[st[0]] == 66 && src[st[0] + 1] == 117 && src[st[0] + 2] == 102 && src[st[0] + 3] == 102 && src[st[0] + 4] == 101 && src[st[0] + 5] == 114 && kw_end(src, st[0] + 6, n) == 1 {
            write("stage1: E-LS-UNSUPPORTED: Buffer[T] type is not implemented in B-LS yet\n");
            st[3] = 1;
            return 0;
        }
        if st[0] < n && src[st[0]] == 85 {
            if expect_char(src, st, 85, n) == 0 { st[3] = 1; return 0; }
            if expect_char(src, st, 56, n) == 0 { st[3] = 1; return 0; }
            elem = 4;
        } else {
            if expect_char(src, st, 73, n) == 0 { st[3] = 1; return 0; }
            if expect_char(src, st, 110, n) == 0 { st[3] = 1; return 0; }
            if expect_char(src, st, 116, n) == 0 { st[3] = 1; return 0; }
            elem = 5;
        }
        if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
        return elem;
    }
    if c == 69 && st[0] + 5 <= n && src[st[0] + 1] == 114 && src[st[0] + 2] == 114 && src[st[0] + 3] == 111 && src[st[0] + 4] == 114 && kw_end(src, st[0] + 5, n) == 1 {
        // B5-12: `Error` is the compact Copy error enum (8-byte tag).
        if expect_char(src, st, 69, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 111, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        return 20;
    }
    if c == 65 && st[0] + 10 <= n && src[st[0] + 1] == 108 && src[st[0] + 2] == 108 && src[st[0] + 3] == 111 && src[st[0] + 4] == 99 && src[st[0] + 5] == 69 && src[st[0] + 6] == 114 && src[st[0] + 7] == 114 && src[st[0] + 8] == 111 && src[st[0] + 9] == 114 && kw_end(src, st[0] + 10, n) == 1 {
        // B3-5b: AllocError is the named allocation-failure type (Int-sized;
        // the runtime code is -1). It only appears as a Result error payload.
        if expect_char(src, st, 65, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 108, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 108, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 111, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 99, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 69, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 111, n) == 0 { st[3] = 1; return 0; }
        if expect_char(src, st, 114, n) == 0 { st[3] = 1; return 0; }
        return 10;
    }
    // B5-12: a user struct with 8-byte-aligned fields is a value payload (30+si).
    if is_ident_byte(src[st[0]]) == 1 {
        let ssave = st[0];
        let snid = name_id(src, st, post);
        if st[5] != 0 {
            let ssi = st_find(post, snid);
            let sgi = tmpl_find(post, snid);
            let sgen = 0;
            if sgi >= 0 {
                if (post[123001 + sgi * 12 + 1] & 128) != 0 { sgen = 1; }
            }
            if ssi >= 0 && ssi < 70 {
                let ssz = st_size(post, ssi);
                if ssz > 0 && (ssz & 7) == 0 { return 30 + ssi; }
                if sgen == 1 {
                    // R2.2: `S[Int, Str]` resolves a generic struct instance
                    // (120+ii).  The name also has a scan_funcs-registered
                    // `st` row, so this shared branch parses the instance.
                    let tsave = st[0];
                    skip(src, st, st[1]);
                    if st[0] < st[1] && src[st[0]] == 91 {
                        st[0] = st[0] + 1;
                        let it1 = parse_ty(src, st, post);
                        if st[3] != 0 || it1 == 0 { st[0] = tsave; st[3] = 1; return 0; }
                        let it2 = 0;
                        skip(src, st, st[1]);
                        if st[0] < st[1] && src[st[0]] == 44 {
                            st[0] = st[0] + 1;
                            it2 = parse_ty(src, st, post);
                            if st[3] != 0 || it2 == 0 { st[0] = tsave; st[3] = 1; return 0; }
                        }
                        if expect_char(src, st, 93, st[1]) == 0 { st[3] = 1; return 0; }
                        let ii = mk_inst(post, sgi, it1, it2);
                        if ii < 0 { st[3] = 1; return 0; }
                        return 120 + ii;
                    }
                    st[0] = tsave;
                }
            }
        }
        st[0] = ssave;
    }
    st[3] = 1;
    return 0;
}

// Generic enum templates / instances (scalar payloads only).
// templates: [123000] count, entry 123001 + i*12
//   { name, nparams, nvariants, vname0, pty0, ..., vname3, pty3 }
// instances: [124000] count, entry 124001 + i*12
//   { tmpl, t1, t2, enidx, ... }
fn tmpl_find(post: Slice[Int], nm: Int) -> Int {
    let cnt = post[123000];
    let i = 0;
    while i < cnt {
        if post[123001 + i * 12] == nm { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn tmpl_add(post: Slice[Int], nm: Int, nparams: Int) -> Int {
    let c = post[123000];
    let base = 123001 + c * 12;
    post[base] = nm;
    post[base + 1] = nparams;
    post[base + 2] = 0;
    post[123000] = c + 1;
    return c;
}

fn tmpl_var_add(post: Slice[Int], ti: Int, vname: Int, pty: Int) -> Int {
    let base = 123001 + ti * 12;
    let n = post[base + 2];
    post[base + 3 + n * 2] = vname;
    post[base + 4 + n * 2] = pty;
    post[base + 2] = n + 1;
    return n;
}

fn tmpl_name(post: Slice[Int], ti: Int) -> Int {
    return post[123001 + ti * 12];
}

fn tmpl_nvariants(post: Slice[Int], ti: Int) -> Int {
    return post[123001 + ti * 12 + 2];
}

fn tmpl_var_name(post: Slice[Int], ti: Int, k: Int) -> Int {
    return post[123001 + ti * 12 + 3 + k * 2];
}

fn tmpl_var_pty(post: Slice[Int], ti: Int, k: Int) -> Int {
    return post[123001 + ti * 12 + 4 + k * 2];
}

fn inst_find(post: Slice[Int], ti: Int, t1: Int, t2: Int) -> Int {
    let cnt = post[124000];
    let i = 0;
    while i < cnt {
        let base = 124001 + i * 12;
        if post[base] == ti && post[base + 1] == t1 && post[base + 2] == t2 { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

fn inst_tmpl(post: Slice[Int], ii: Int) -> Int {
    return post[124001 + ii * 12];
}

fn inst_nvariants(post: Slice[Int], ii: Int) -> Int {
    return post[124001 + ii * 12 + 3];
}

fn inst_var_name(post: Slice[Int], ii: Int, k: Int) -> Int {
    return post[124001 + ii * 12 + 4 + k * 2];
}

fn inst_var_pty(post: Slice[Int], ii: Int, k: Int) -> Int {
    return post[124001 + ii * 12 + 5 + k * 2];
}

fn inst_var_find(post: Slice[Int], ii: Int, vname: Int) -> Int {
    let n = inst_nvariants(post, ii);
    let k = 0;
    while k < n {
        if inst_var_name(post, ii, k) == vname { return k; }
        k = k + 1;
    }
    return 0 - 1;
}

fn mk_inst(post: Slice[Int], ti: Int, t1: Int, t2: Int) -> Int {
    let old = inst_find(post, ti, t1, t2);
    if old >= 0 { return old; }
    let n = tmpl_nvariants(post, ti);
    let c = post[124000];
    let base = 124001 + c * 12;
    post[base] = ti;
    post[base + 1] = t1;
    post[base + 2] = t2;
    post[base + 3] = n;
    let k = 0;
    while k < n {
        let pty = tmpl_var_pty(post, ti, k);
        if pty == 100 { pty = t1; }
        else if pty == 101 { pty = t2; }
        post[base + 4 + k * 2] = tmpl_var_name(post, ti, k);
        post[base + 5 + k * 2] = pty;
        k = k + 1;
    }
    post[124000] = c + 1;
    return c;
}

fn parse_user_desc(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let save = st[0];
    skip(src, st, st[1]);
    let nm = name_id(src, st, post);
    if st[5] == 0 { st[0] = save; return 0; }
    skip(src, st, st[1]);
    if st[0] >= st[1] || src[st[0]] != 91 { st[0] = save; return 0; }
    st[0] = st[0] + 1;
    let t1 = parse_ty(src, st, post);
    if st[3] != 0 || t1 == 0 { return 0 - 1; }
    let t2 = 0;
    skip(src, st, st[1]);
    if st[0] < st[1] && src[st[0]] == 44 {
        st[0] = st[0] + 1;
        t2 = parse_ty(src, st, post);
        if st[3] != 0 || t2 == 0 { return 0 - 1; }
    }
    if expect_char(src, st, 93, st[1]) == 0 { return 0 - 1; }
    let ti = tmpl_find(post, nm);
    if ti < 0 { return 0 - 1; }
    // R2.2: struct generic templates share the table; nparams bit 7 marks
    // them so `S[Int, Str]` is NOT consumed as a generic-enum description.
    if post[123001 + ti * 12 + 1] & 128 { st[0] = save; return 0; }
    let ii = mk_inst(post, ti, t1, t2);
    if ii < 0 { return 0 - 1; }
    return 8 | (ii << 8);
}

fn prec(op: Int) -> Int {
    if op == 12 { return 1; }
    if op == 13 { return 2; }
    if op == 14 { return 3; }
    if op == 15 { return 4; }
    if op == 16 { return 5; }
    if op == 6 || op == 7 { return 6; }
    if op >= 8 && op <= 11 { return 7; }
    if op == 17 || op == 18 { return 8; }
    if op == 1 || op == 2 { return 9; }
    if op >= 3 && op <= 5 { return 10; }
    if op == 20 { return 11; }
    return 0;
}

fn push_post(post: Slice[Int], st: Slice[Int], kind: Int, pval: Int) -> Int {
    post[st[2] * 2] = kind;
    post[st[2] * 2 + 1] = pval;
    if st[2] < 20000 {
        if kind == 2 { post[110000 + st[2]] = 1; }
        else { post[110000 + st[2]] = 0; }
    }
    st[2] = st[2] + 1;
    return 0;
}

fn set_ty(post: Slice[Int], st: Slice[Int], ty: Int) -> Int {
    if st[2] > 0 && st[2] <= 20000 { post[110000 + st[2] - 1] = ty; }
    return 0;
}

// Box the last argument expression for a generic function call.
fn box_last_arg(post: Slice[Int], st: Slice[Int]) -> Int {
    if st[2] <= 0 { return 0; }
    let aty = post[110000 + st[2] - 1];
    if aty == 0 { return 0; }
    // B4: a symbolic generic value is already a box (forwarding call).
    if aty >= 100 && aty < 108 { return 0; }
    let w = ty_width(aty);
    let blk = st[12];
    st[12] = st[12] + 8 + w * 8;
    push_post(post, st, 28, blk);
    set_ty(post, st, aty);
    return 0;
}

fn push_binop(src: Slice[U8], post: Slice[Int], st: Slice[Int]) -> Int {
    // The operator travels through st[8]: seeding caps a call at six argument
    // slots and the three slices above already take all of them.
    let op = st[8];
    let t1 = 0;
    let t2 = 0;
    if st[2] >= 2 {
        t1 = post[110000 + st[2] - 1];
        t2 = post[110000 + st[2] - 2];
    }
    if ((t1 >= 11 && t1 <= 15) || (t2 >= 11 && t2 <= 15)) {
        write("stage1: E-LS-UNSUPPORTED: ref value must be bound to a ref local before use\n");
        st[3] = 1;
        return 0;
    }
    // B5-12/B7: struct values compare through impl methods, not field loads.
    if (((t1 & 255) >= 30 && t1 < 100) || ((t2 & 255) >= 30 && t2 < 100)) {
        if op >= 6 && op <= 11 && t1 == t2 && t1 >= 30 && t1 < 100 {
            // B7: derive a method call from the impl registry; ==/!= need Eq,
            // the ordering ops need Ord.
            let wtc = 2;
            if op > 7 { wtc = 1; }
            let rs3 = 0;
            let rrow = 0 - 1;
            while rs3 < post[135748] {
                if post[135752 + rs3 * 4] == wtc && post[135753 + rs3 * 4] == t1 { rrow = rs3; }
                rs3 = rs3 + 1;
            }
            if rrow < 0 {
                write("stage1: E-LS-NO-IMPL: ");
                diag_pos(src, st[0] - 1, 0);
                write("struct comparison has no impl of Eq/Ord for this type\n");
                write("  fix-it: add an impl of Eq/Ord for this struct (fn eq/lt(ref a, ref b) -> Int)\n");
                st[3] = 1;
                return 0;
            }
            let mi = st[2];
            push_post(post, st, 93, post[135754 + rrow * 4]);
            post[100000 + mi] = op;
            set_ty(post, st, 1);
            // B7: return here - falling through to the generic/plain binop
            // path would append a second IR entry (kind 2 cmp) and make the
            // method call consume the stack twice.
            return 0;
        } else if op == 1 && t1 == t2 && t1 >= 30 && t1 < 100 {
            // R2.6-C: `p + q` dispatches to impl Add for the struct type.
            // The method is called with both addresses and must return Int
            // (the operator result type is Int in B-LS).
            let rs5 = 0;
            let rrow5 = 0 - 1;
            while rs5 < post[135748] {
                if post[135752 + rs5 * 4] == 4 && post[135753 + rs5 * 4] == t1 { rrow5 = rs5; }
                rs5 = rs5 + 1;
            }
            if rrow5 < 0 {
                write("stage1: E-LS-NO-IMPL: ");
                diag_pos(src, st[0] - 1, 0);
                write("struct addition has no impl of Add for this type\n");
                write("  fix-it: add an impl of Add for this struct (fn add(ref a, ref b) -> Int)\n");
                st[3] = 1;
                return 0;
            }
            let mi5 = st[2];
            push_post(post, st, 93, post[135754 + rrow5 * 4]);
            post[100000 + mi5] = 1;
            set_ty(post, st, 1);
            return 0;
        } else {
            write("stage1: E-LS-UNSUPPORTED: struct value must be used through its fields\n");
            st[3] = 1;
            return 0;
        }
    }
    // R4.3: direct Str/Slice `+` used to be an integer add; require the
    // fallible builtins (str_try_concat / concat_into) instead.
    if op == 1 && (t1 == 3 || t1 == 4 || t1 == 5 || t2 == 3 || t2 == 4 || t2 == 5) {
        write("stage1: E-LS-UNSUPPORTED: Str/Slice + needs str_try_concat or concat_into\n");
        st[3] = 1;
        return 0;
    }
    if (t1 >= 100 && t1 < 108) || (t2 >= 100 && t2 < 108) {
        if t1 != t2 { write("generic: type mismatch in operation\n"); st[3] = 1; return 0; }
        let bnd = post[133024 + st[4] * 8 + (t1 - 100)];
        if bnd == 1 {
            if op < 6 || op > 11 { write("stage1: E-LS-UNSUPPORTED: generic bound does not permit this operation\n"); st[3] = 1; return 0; }
        } else if bnd == 2 {
            if op != 6 && op != 7 { write("stage1: E-LS-UNSUPPORTED: generic bound does not permit this operation\n"); st[3] = 1; return 0; }
        } else if bnd == 4 {
            if op != 1 && (op < 6 || op > 11) { write("stage1: E-LS-UNSUPPORTED: generic bound does not permit this operation\n"); st[3] = 1; return 0; }
        } else if bnd == 3 {
            if op < 1 || op > 18 { write("stage1: E-LS-UNSUPPORTED: generic bound does not permit this operation\n"); st[3] = 1; return 0; }
        }
        let is_cmp = 0;
        if op >= 6 && op <= 11 { is_cmp = 1; }
        let blk = 0;
        if is_cmp == 0 { blk = st[12]; st[12] = st[12] + 32; }
        let mi = st[2];
        post[125500 + st[4]] = 1;
        if op == 1 { post[125501 + st[4]] = 1; }
        if op >= 2 && op <= 5 { post[125501 + st[4]] = 1; post[125502 + st[4]] = 1; }
        if op >= 12 && op <= 18 { post[125501 + st[4]] = 1; post[125502 + st[4]] = 1; }
        push_post(post, st, 30, blk);
        post[100000 + mi] = op;
        if is_cmp == 1 { set_ty(post, st, 1); }
        else { set_ty(post, st, t1); }
    } else {
        push_post(post, st, 2, op);
    }
    return 0;
}

// Index sub-expression parser.  Kept separate (not recursive) because the
// stage1 interpreter gives every function call its own global local slots.
fn parse_index0(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let ops: Array[Int, 128] = Array.zeroed();
    let top = 0;
    let paren = 0;
    let expect = 1;
    let n = st[1];
    while st[0] < n {
        skip(src, st, n);
        if st[0] >= n { break; }
        let c = src[st[0]];
        if c == 59 || c == 125 || c == 123 || c == 44 || c == 93 { break; }
        if c == 41 && paren == 0 { break; }
        if c >= 48 && c <= 57 {
            let v = 0;
            while st[0] < n && src[st[0]] >= 48 && src[st[0]] <= 57 {
                v = v * 10 + (src[st[0]] - 48);
                st[0] = st[0] + 1;
            }
            push_post(post, st, 0, v); set_ty(post, st, 1);
            expect = 0;
        } else if (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95 || c >= 128 {
            let nid = name_id(src, st, post);
            let vi = var_find(post, nid, st[4], st[0]);
            if vi < 0 { st[3] = 1; return 0; }
            push_var_expect(post, st, vi);
            expect = 0;
        } else if c == 40 {
            ops[top] = 99;
            top = top + 1;
            paren = paren + 1;
            st[0] = st[0] + 1;
            expect = 1;
        } else if c == 41 {
            while top > 0 && ops[top - 1] != 99 {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
            if top > 0 { top = top - 1; }
            paren = paren - 1;
            st[0] = st[0] + 1;
            expect = 0;
        } else {
            let op = 0;
            let len = 1;
            if c == 61 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 6; len = 2; }
            else if c == 33 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 7; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 9; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 11; len = 2; }
            else if c == 38 && st[0] + 1 < n && src[st[0] + 1] == 38 { op = 13; len = 2; }
            else if c == 124 && st[0] + 1 < n && src[st[0] + 1] == 124 { op = 12; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 60 { op = 17; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 62 { op = 18; len = 2; }
            else if c == 43 { op = 1; }
            else if c == 45 { if expect == 1 { op = 20; } else { op = 2; } }
            else if c == 42 { op = 3; }
            else if c == 47 { op = 4; }
            else if c == 37 { op = 5; }
            else if c == 60 { op = 8; }
            else if c == 62 { op = 10; }
            else if c == 38 { op = 16; }
            else if c == 124 { op = 14; }
            else if c == 94 { op = 15; }
            else { st[3] = 1; return 0; }
            while top > 0 && ops[top - 1] != 99 && prec(ops[top - 1]) >= prec(op) {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
            ops[top] = op;
            top = top + 1;
            st[0] = st[0] + len;
            expect = 1;
        }
    }
    while top > 0 {
        if ops[top - 1] != 99 { st[8] = ops[top - 1]; push_binop(src, post, st); }
        top = top - 1;
    }
    return 0;
}


fn parse_index1(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let ops: Array[Int, 128] = Array.zeroed();
    let top = 0;
    let paren = 0;
    let expect = 1;
    let n = st[1];
    while st[0] < n {
        skip(src, st, n);
        if st[0] >= n { break; }
        let c = src[st[0]];
        if c == 59 || c == 125 || c == 123 || c == 44 || c == 93 { break; }
        if c == 41 && paren == 0 { break; }
        if c >= 48 && c <= 57 {
            let v = 0;
            while st[0] < n && src[st[0]] >= 48 && src[st[0]] <= 57 {
                v = v * 10 + (src[st[0]] - 48);
                st[0] = st[0] + 1;
            }
            push_post(post, st, 0, v); set_ty(post, st, 1);
            expect = 0;
        } else if (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95 || c >= 128 {
            let nid = name_id(src, st, post);
            skip(src, st, n);
            if st[0] < n && src[st[0]] == 91 {
                st[0] = st[0] + 1;
                parse_index0(src, st, post);
                if st[3] != 0 { return 0; }
                if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
                let ai = arr_find(post, nid, st[4]);
                if ai >= 0 {
                    push_post(post, st, 10, ai);
                    set_ty(post, st, elem_ty((post[4098 + ai * 3] >> 31) & 15));
                } else {
                    let si = sl_find(post, nid, st[4]);
                    if si >= 0 {
                        push_post(post, st, 11, si);
                        set_ty(post, st, elem_ty((post[66402 + si * 2] >> 31) & 15));
                    }
                    else { st[3] = 1; return 0; }
                }
            } else {
                let vi = var_find(post, nid, st[4], st[0]);
                if vi < 0 { st[3] = 1; return 0; }
                push_var_expect(post, st, vi);
            }
            expect = 0;
        } else if c == 40 {
            ops[top] = 99;
            top = top + 1;
            paren = paren + 1;
            st[0] = st[0] + 1;
            expect = 1;
        } else if c == 41 {
            while top > 0 && ops[top - 1] != 99 {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
            if top > 0 { top = top - 1; }
            paren = paren - 1;
            st[0] = st[0] + 1;
            expect = 0;
        } else {
            let op = 0;
            let len = 1;
            if c == 61 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 6; len = 2; }
            else if c == 33 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 7; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 9; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 11; len = 2; }
            else if c == 38 && st[0] + 1 < n && src[st[0] + 1] == 38 { op = 13; len = 2; }
            else if c == 124 && st[0] + 1 < n && src[st[0] + 1] == 124 { op = 12; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 60 { op = 17; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 62 { op = 18; len = 2; }
            else if c == 43 { op = 1; }
            else if c == 45 { if expect == 1 { op = 20; } else { op = 2; } }
            else if c == 42 { op = 3; }
            else if c == 47 { op = 4; }
            else if c == 37 { op = 5; }
            else if c == 60 { op = 8; }
            else if c == 62 { op = 10; }
            else if c == 38 { op = 16; }
            else if c == 124 { op = 14; }
            else if c == 94 { op = 15; }
            else { st[3] = 1; return 0; }
            while top > 0 && ops[top - 1] != 99 && prec(ops[top - 1]) >= prec(op) {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
            ops[top] = op;
            top = top + 1;
            st[0] = st[0] + len;
            expect = 1;
        }
    }
    while top > 0 {
        if ops[top - 1] != 99 { st[8] = ops[top - 1]; push_binop(src, post, st); }
        top = top - 1;
    }
    return 0;
}


fn parse_index(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let ops: Array[Int, 128] = Array.zeroed();
    let top = 0;
    let paren = 0;
    let expect = 1;
    let n = st[1];
    while st[0] < n {
        skip(src, st, n);
        if st[0] >= n { break; }
        let c = src[st[0]];
        if c == 59 || c == 125 || c == 123 || c == 44 || c == 93 { break; }
        if c == 41 && paren == 0 { break; }
        if c >= 48 && c <= 57 {
            let v = 0;
            while st[0] < n && src[st[0]] >= 48 && src[st[0]] <= 57 {
                v = v * 10 + (src[st[0]] - 48);
                st[0] = st[0] + 1;
            }
            push_post(post, st, 0, v); set_ty(post, st, 1);
            expect = 0;
        } else if (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95 || c >= 128 {
            let nid = name_id(src, st, post);
            skip(src, st, n);
            if st[5] == 5 && st[0] - 5 >= 0 && src[st[0] - 5] == 69 && src[st[0] - 4] == 114 && src[st[0] - 3] == 114 && src[st[0] - 2] == 111 && src[st[0] - 1] == 114 && st[0] < n && src[st[0]] == 46 {
                // B5-12: `Error.Variant` payload constants (parse_index path).
                st[0] = st[0] + 1;
                skip(src, st, n);
                let vstart2 = st[0];
                let vn2 = name_id(src, st, post);
                if st[5] == 0 { write("error: bad Error variant
"); st[3] = 1; return 0; }
                let etag2 = 0;
                if st[5] == 4 && src[vstart2] == 70 && src[vstart2 + 1] == 117 && src[vstart2 + 2] == 108 && src[vstart2 + 3] == 108 { etag2 = 1; }
                else if st[5] == 8 && src[vstart2] == 78 && src[vstart2 + 1] == 111 && src[vstart2 + 2] == 116 && src[vstart2 + 3] == 70 && src[vstart2 + 4] == 111 && src[vstart2 + 5] == 117 && src[vstart2 + 6] == 110 && src[vstart2 + 7] == 100 { etag2 = 2; }
                else if st[5] == 10 && src[vstart2] == 73 && src[vstart2 + 1] == 110 && src[vstart2 + 2] == 118 && src[vstart2 + 3] == 97 && src[vstart2 + 4] == 108 && src[vstart2 + 5] == 105 && src[vstart2 + 6] == 100 && src[vstart2 + 7] == 67 && src[vstart2 + 8] == 97 && src[vstart2 + 9] == 112 { etag2 = 3; }
                else if st[5] == 11 && src[vstart2] == 79 && src[vstart2 + 1] == 117 && src[vstart2 + 2] == 116 && src[vstart2 + 3] == 79 && src[vstart2 + 4] == 102 && src[vstart2 + 5] == 77 && src[vstart2 + 6] == 101 && src[vstart2 + 7] == 109 && src[vstart2 + 8] == 111 && src[vstart2 + 9] == 114 && src[vstart2 + 10] == 121 { etag2 = 4; }
                else { write("error: unknown Error variant
"); st[3] = 1; return 0; }
                push_post(post, st, 0, etag2);
                set_ty(post, st, 20);
                expect = 0;
            } else if st[0] < n && src[st[0]] == 91 {
                st[0] = st[0] + 1;
                parse_index1(src, st, post);
                if st[3] != 0 { return 0; }
                if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
                let ai = arr_find(post, nid, st[4]);
                if ai >= 0 {
                    push_post(post, st, 10, ai);
                    set_ty(post, st, elem_ty((post[4098 + ai * 3] >> 31) & 15));
                } else {
                    let si = sl_find(post, nid, st[4]);
                    if si >= 0 {
                        push_post(post, st, 11, si);
                        set_ty(post, st, elem_ty((post[66402 + si * 2] >> 31) & 15));
                    }
                    else { st[3] = 1; return 0; }
                }
            } else {
                let vi = var_find(post, nid, st[4], st[0]);
                if vi >= 0 {
                    // R4.5: use the variable's real type so Buffer[Int] handles
                    // (type 9) survive parse_index (e.g. `Result.Ok(b)`).
                    push_var_expect(post, st, vi);
                } else if (st[10] & 255) >= 30 && sv_find(post, nid, st[4]) >= 0 {
                    // B5-12: struct payload -> one slot per field, retagged as
                    // the struct type so the ctor copies the right width.
                    let sv2 = sv_find(post, nid, st[4]);
                    let sid2 = post[6404 + sv2 * 4];
                    let sb2 = 5121 + sid2 * 18;
                    let sfc = post[sb2 + 1];
                    let sfi = 0;
                    while sfi < sfc {
                        let sfm = post[sb2 + 3 + sfi * 2];
                        push_post(post, st, 12, (post[6403 + sv2 * 4] & 2147483647) + (sfm & 2147483647));
                        set_ty(post, st, 1);
                        sfi = sfi + 1;
                    }
                    set_ty(post, st, st[10]);
                } else {
                    let si = sl_find(post, nid, st[4]);
                    if si >= 0 {
                        push_post(post, st, 13, si);
                        set_ty(post, st, slice_ty((post[66402 + si * 2] >> 31) & 15));
                    }
                    else {
                        let stri = str_find(post, nid, st[4]);
                        if stri < 0 { st[3] = 1; return 0; }
                        push_post(post, st, 19, stri);
                        set_ty(post, st, 3);
                    }
                }
            }
            expect = 0;
        } else if c == 40 {
            ops[top] = 99;
            top = top + 1;
            paren = paren + 1;
            st[0] = st[0] + 1;
            expect = 1;
        } else if c == 41 {
            while top > 0 && ops[top - 1] != 99 {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
            if top > 0 { top = top - 1; }
            paren = paren - 1;
            st[0] = st[0] + 1;
            expect = 0;
        } else {
            let op = 0;
            let len = 1;
            if c == 61 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 6; len = 2; }
            else if c == 33 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 7; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 9; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 11; len = 2; }
            else if c == 38 && st[0] + 1 < n && src[st[0] + 1] == 38 { op = 13; len = 2; }
            else if c == 124 && st[0] + 1 < n && src[st[0] + 1] == 124 { op = 12; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 60 { op = 17; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 62 { op = 18; len = 2; }
            else if c == 43 { op = 1; }
            else if c == 45 { if expect == 1 { op = 20; } else { op = 2; } }
            else if c == 42 { op = 3; }
            else if c == 47 { op = 4; }
            else if c == 37 { op = 5; }
            else if c == 60 { op = 8; }
            else if c == 62 { op = 10; }
            else if c == 38 { op = 16; }
            else if c == 124 { op = 14; }
            else if c == 94 { op = 15; }
            else { st[3] = 1; return 0; }
            while top > 0 && ops[top - 1] != 99 && prec(ops[top - 1]) >= prec(op) {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
            ops[top] = op;
            top = top + 1;
            st[0] = st[0] + len;
            expect = 1;
        }
    }
    while top > 0 {
        if ops[top - 1] != 99 { st[8] = ops[top - 1]; push_binop(src, post, st); }
        top = top - 1;
    }
    return 0;
}

fn arg_width(post: Slice[Int], start: Int, end: Int) -> Int {
    if end == start { return 0; }
    if end - start == 1 {
        let k = post[start * 2];
        if k == 13 || k == 23 || k == 78 { return 2; }
        if k == 19 || k == 77 { return 3; }
    }
    return 1;
}

// B4: find a declared function by name id (0..127).
fn fn_find_nid(post: Slice[Int], nm: Int) -> Int {
    let i = 0;
    while i < 128 {
        if post[135584 + i] == nm { return i; }
        i = i + 1;
    }
    return 0 - 1;
}

// Bound capability check for a concrete or symbolic actual type.
//   1 Ord, 2 Eq, 3 Num, 4 Add
fn bound_covers(cb: Int, req: Int) -> Int {
    if cb == req { return 1; }
    if cb == 1 && (req == 2) { return 1; }
    if cb == 3 && (req == 1 || req == 2 || req == 4) { return 1; }
    if cb == 4 && (req == 2) { return 1; }
    return 0;
}

fn bound_ok(post: Slice[Int], at: Int, req: Int, fi: Int) -> Int {
    if at >= 100 && at < 108 {
        let cb = post[133024 + fi * 8 + (at - 100)];
        return bound_covers(cb, req);
    }
    if req >= 16 {
        // B7: a user-trait bound must be backed by an impl row on this type.
        let rs4 = 0;
        while rs4 < post[135748] {
            if post[135752 + rs4 * 4] == req && post[135753 + rs4 * 4] == at { return 1; }
            rs4 = rs4 + 1;
        }
        return 0;
    }
    if req == 3 { if at == 1 || at == 2 { return 1; } return 0; }
    if req == 4 { if at == 1 || at == 2 || at == 3 { return 1; } return 0; }
    if at >= 1 && at <= 5 { return 1; }
    if req == 5 { return 1; }
    return 0;
}

// B5-1: convert the last argument (a single Int variable) to an address.
// Returns 0 ok, -1 not a mutable Int variable, -2 val binding, -3 alias.
fn make_ref_arg(post: Slice[Int], st: Slice[Int], start: Int, ai: Int) -> Int {
    let rt = post[130700];
    let n = st[2] - start;
    let base = start * 2;
    let ci = 0;
    let cidx = 0;
    let cgrp = 0;
    if n == 1 {
        let kind = post[base];
        let idx = post[base + 1];
        if kind == 1 {
            let meta = post[50004 + idx * 4];
            if rt == 11 {
                if (meta & 255) != 1 { return 0 - 1; }
                if ((meta >> 8) & 1) == 1 { return 0 - 2; }
                ci = 74; cidx = idx; cgrp = 1;
            } else if rt == 15 {
                if (meta & 255) != 9 { return 0 - 1; }
                if ((meta >> 8) & 1) == 1 { return 0 - 2; }
                ci = 74; cidx = idx; cgrp = 1;
            } else { return 0 - 1; }
        } else if kind == 19 {
            if rt != 12 { return 0 - 1; }
            ci = 81; cidx = idx; cgrp = 2;
        } else if kind == 13 {
            let elem = (post[66402 + idx * 2] >> 31) & 15;
            if rt == 13 && elem == 1 { ci = 82; cidx = idx; cgrp = 3; }
            else if rt == 14 && elem == 8 { ci = 82; cidx = idx; cgrp = 3; }
            else { return 0 - 1; }
        } else if kind == 77 {
            if rt != 12 { return 0 - 1; }
            ci = 75; cidx = idx; cgrp = 1;
        } else if kind == 78 {
            if rt != 13 && rt != 14 { return 0 - 1; }
            ci = 75; cidx = idx; cgrp = 1;
        } else {
            return 0 - 1;
        }
        let k = 0;
        while k < base {
            let pk = post[k];
            if (pk == 74 || pk == 75) && cgrp == 1 && post[k + 1] == cidx { return 0 - 3; }
            if pk == 81 && cgrp == 2 && post[k + 1] == cidx { return 0 - 3; }
            if pk == 82 && cgrp == 3 && post[k + 1] == cidx { return 0 - 3; }
            k = k + 2;
        }
        // B5-8: propagate the lifetime of the borrowed place so a ref returned
        // by the callee cannot be laundered into a longer-lived location.
        let rl = 1;
        if kind == 1 { rl = (((post[50004 + idx * 4] >> 30) & 1048575) << 1) | 1; }
        else if kind == 19 { rl = (post[266336 + 1368] << 1) | 1; }
        else if kind == 13 { rl = (post[266336 + 1368] << 1) | 1; }
        else { rl = post[136000 + idx]; }
        rl_join(post, rl);
        post[base] = ci;
        set_ty(post, st, rt);
        return 0;
    }
    if n == 2 {
        if rt != 11 && rt != 15 { return 0 - 1; }
        if post[base] != 1 || post[base + 2] != 76 { return 0 - 1; }
        let idx = post[base + 1];
        let meta = post[50004 + idx * 4];
        if (meta & 255) != rt { return 0 - 1; }
        let k = 0;
        while k < base {
            let pk = post[k];
            if (pk == 74 || pk == 75) && post[k + 1] == idx { return 0 - 3; }
            k = k + 2;
        }
        rl_join(post, post[136000 + idx]);
        post[base] = 75;
        st[2] = start + 1;
        set_ty(post, st, rt);
        return 0;
    }
    return 0 - 1;
}

fn parse_expr(src: Slice[U8], st: Slice[Int], post: Slice[Int]) -> Int {
    let ops: Array[Int, 128] = Array.zeroed();
    let cname: Array[Int, 32] = Array.zeroed();
    let cnargs: Array[Int, 32] = Array.zeroed();
    let cargs: Array[Int, 32] = Array.zeroed();
    let cargstart: Array[Int, 32] = Array.zeroed();
    let ctypes: Array[Int, 256] = Array.zeroed();
    let cref: Array[Int, 32] = Array.zeroed();
    let cdepth = 0;
    let top = 0;
    let paren = 0;
    let expect = 1;
    let n = st[1];
    while st[0] < n {
        skip(src, st, n);
        if st[0] >= n { break; }
        let c = src[st[0]];
        if c == 59 || c == 125 || c == 123 || c == 93 { break; }
        if c == 44 && cdepth == 0 { break; }
        if c == 41 && paren == 0 { break; }
        if c == 44 {
            while top > 0 && ops[top - 1] != 98 {
                if ops[top - 1] != 99 { st[8] = ops[top - 1]; push_binop(src, post, st); }
                top = top - 1;
            }
            let rfi = cref[cdepth - 1];
            let rm = 0;
            let rt = 0;
            let rai = cnargs[cdepth - 1];
            if rfi >= 0 {
                rm = post[130000 + rfi];
                if rai < 8 { rt = post[130600 + rfi * 8 + rai]; }
            }
            if (rm & (1 << rai)) != 0 {
                post[130700] = rt;
                let rr = make_ref_arg(post, st, cargstart[cdepth - 1], rai);
                if rr == 0 - 1 { write("ref argument must be a mutable Int variable\n"); st[3] = 1; return 0; }
                if rr == 0 - 2 { write("ref argument cannot be a val binding\n"); st[3] = 1; return 0; }
                if rr == 0 - 3 { write("ref arguments alias the same variable\n"); st[3] = 1; return 0; }
            }
            if (post[120000 + cname[cdepth - 1]] & 1073741824) != 0 {
                if st[2] > cargstart[cdepth - 1] { box_last_arg(post, st); }
                if cnargs[cdepth - 1] < 7 {
                    ctypes[(cdepth - 1) * 8 + cnargs[cdepth - 1]] = post[110000 + st[2] - 1];
                }
            }
            cnargs[cdepth - 1] = cnargs[cdepth - 1] + 1;
            let w = arg_width(post, cargstart[cdepth - 1], st[2]);
            cargs[cdepth - 1] = cargs[cdepth - 1] + w;
            cargstart[cdepth - 1] = st[2];
            st[0] = st[0] + 1;
            expect = 1;
        } else if c >= 48 && c <= 57 {
            let v = 0;
            while st[0] < n && src[st[0]] >= 48 && src[st[0]] <= 57 {
                v = v * 10 + (src[st[0]] - 48);
                st[0] = st[0] + 1;
            }
            push_post(post, st, 0, v); set_ty(post, st, 1);
            expect = 0;
        } else if c == 114 && st[0] + 6 <= n && post[135745] != 0 && src[st[0] + 1] == 101 && src[st[0] + 2] == 115 && src[st[0] + 3] == 117 && src[st[0] + 4] == 108 && src[st[0] + 5] == 116 && is_ident_byte(src[st[0] + 6]) == 0 {
            // B5-11: `result` inside an ensures clause.
            st[0] = st[0] + 6;
            push_post(post, st, 87, post[135746]);
            set_ty(post, st, 1);
            expect = 0;
        } else if (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95 || c >= 128 {
            let nstart = st[0];
            let name = name_id(src, st, post);
            let bcode = builtin_code(src, nstart, st[5]);
            // B5-10: builtin effects feed the current function's produced set.
            if bcode == 1 || bcode == 2 || bcode == 3 || bcode == 4 || bcode == 5 { post[131960] = post[131960] | 8; }
            if bcode == 6 || bcode == 7 || bcode == 9 || bcode == 12 || bcode == 17 || bcode == 23 || bcode == 25 { post[131960] = post[131960] | 4; }
            if bcode == 15 { post[131960] = post[131960] | 2; }
            if bcode == 10 || bcode == 11 || bcode == 13 || bcode == 14 || bcode == 16 || bcode == 18 || bcode == 19 || bcode == 24 { post[131960] = post[131960] | 1; }
            if st[5] == 5 && src[nstart] == 69 && src[nstart + 1] == 114 && src[nstart + 2] == 114 && src[nstart + 3] == 111 && src[nstart + 4] == 114 && st[0] < n && src[st[0]] == 46 {
                // B5-12: `Error.Full` / `Error.NotFound` / `Error.InvalidCap` /
                // `Error.OutOfMemory` are compact tags of the built-in Error enum.
                st[0] = st[0] + 1;
                skip(src, st, n);
                let vstart = st[0];
                let vn = name_id(src, st, post);
                if st[5] == 0 { write("error: bad Error variant
"); st[3] = 1; return 0; }
                let etag = 0;
                if st[5] == 4 && src[vstart] == 70 && src[vstart + 1] == 117 && src[vstart + 2] == 108 && src[vstart + 3] == 108 { etag = 1; }
                else if st[5] == 8 && src[vstart] == 78 && src[vstart + 1] == 111 && src[vstart + 2] == 116 && src[vstart + 3] == 70 && src[vstart + 4] == 111 && src[vstart + 5] == 117 && src[vstart + 6] == 110 && src[vstart + 7] == 100 { etag = 2; }
                else if st[5] == 10 && src[vstart] == 73 && src[vstart + 1] == 110 && src[vstart + 2] == 118 && src[vstart + 3] == 97 && src[vstart + 4] == 108 && src[vstart + 5] == 105 && src[vstart + 6] == 100 && src[vstart + 7] == 67 && src[vstart + 8] == 97 && src[vstart + 9] == 112 { etag = 3; }
                else if st[5] == 11 && src[vstart] == 79 && src[vstart + 1] == 117 && src[vstart + 2] == 116 && src[vstart + 3] == 79 && src[vstart + 4] == 102 && src[vstart + 5] == 77 && src[vstart + 6] == 101 && src[vstart + 7] == 109 && src[vstart + 8] == 111 && src[vstart + 9] == 114 && src[vstart + 10] == 121 { etag = 4; }
                else { write("error: unknown Error variant
"); st[3] = 1; return 0; }
                push_post(post, st, 0, etag);
                set_ty(post, st, 20);
                expect = 0;
            } else if st[5] == 6 && src[nstart] == 66 && src[nstart + 1] == 117 && src[nstart + 2] == 102 && src[nstart + 3] == 102 && src[nstart + 4] == 101 && src[nstart + 5] == 114 {
                // B3-2b/B3-3: Buffer.new[Int](cap, region) -> Buffer[Int] handle;
                // Buffer.try_new[Int](cap, region) -> Result[Buffer[Int], Int].
                if st[0] < n && src[st[0]] == 46 {
                    st[0] = st[0] + 1;
                    skip(src, st, n);
                    let cstart = st[0];
                    let ctor = name_id(src, st, post);
                    if st[5] == 3 && src[cstart] == 110 && src[cstart + 1] == 101 && src[cstart + 2] == 119 {
                        if st[13] == 0 { write("stage1: E-LS-UNSUPPORTED: Buffer.new is only allowed in a Buffer let initializer\n"); st[3] = 1; return 0; }
                        post[131960] = post[131960] | 4;
                        if expect_char(src, st, 91, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 73, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 110, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 116, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 40, n) == 0 { st[3] = 1; return 0; }
                        skip(src, st, n);
                        parse_index(src, st, post);
                        if st[3] != 0 { return 0; }
                        let aty = post[110000 + st[2] - 1];
                        if aty != 1 && aty != 2 { st[3] = 1; return 0; }
                        if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                        skip(src, st, n);
                        let rgn = name_id(src, st, post);
                        if st[5] == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                        push_post(post, st, 56, 0);
                        set_ty(post, st, 9);
                        expect = 0;
                    } else if st[5] == 7 && src[cstart] == 116 && src[cstart + 1] == 114 && src[cstart + 2] == 121 && src[cstart + 3] == 95 && src[cstart + 4] == 110 && src[cstart + 5] == 101 && src[cstart + 6] == 119 {
                        // B3-3/B3-5b: Buffer.try_new[Int](cap, rgn) -> Result[Buffer[Int], Int|AllocError].
                        // The error payload is the runtime failure code -1.
                        if st[9] == 0 || ty_kind(st[9]) != 7 || ty_t1(st[9]) != 9 || (ty_t2(st[9]) != 1 && ty_t2(st[9]) != 10) {
                            write("stage1: E-LS-UNSUPPORTED: Buffer.try_new needs a Result[Buffer[Int], Int] or Result[Buffer[Int], AllocError] annotation\n");
                            st[3] = 1;
                            return 0;
                        }
                        if expect_char(src, st, 91, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 73, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 110, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 116, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 40, n) == 0 { st[3] = 1; return 0; }
                        skip(src, st, n);
                        parse_index(src, st, post);
                        if st[3] != 0 { return 0; }
                        let aty = post[110000 + st[2] - 1];
                        if aty != 1 && aty != 2 { st[3] = 1; return 0; }
                        if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                        skip(src, st, n);
                        let rgn = name_id(src, st, post);
                        if st[5] == 0 { st[3] = 1; return 0; }
                        if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                        let blk = st[12];
                        st[12] = st[12] + 16;
                        push_post(post, st, 61, blk);
                        set_ty(post, st, st[9]);
                        expect = 0;
                    } else { st[3] = 1; return 0; }
                } else { st[3] = 1; return 0; }
            } else if st[0] < n && src[st[0]] == 40 && bcode != 0 {
                st[0] = st[0] + 1;
                if bcode == 1 {
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 41, 0); set_ty(post, st, 1);
                } else if bcode == 2 || bcode == 3 {
                    let aslots = 0;
                    while 1 {
                        skip(src, st, n);
                        if st[0] < n && src[st[0]] == 41 { st[0] = st[0] + 1; break; }
                        if st[0] >= n { st[3] = 1; return 0; }
                        parse_index(src, st, post);
                        if st[3] != 0 { return 0; }
                        aslots = aslots + 1;
                        skip(src, st, n);
                        if st[0] < n && src[st[0]] == 44 { st[0] = st[0] + 1; }
                        else if st[0] < n && src[st[0]] == 41 { st[0] = st[0] + 1; break; }
                        else { st[3] = 1; return 0; }
                    }
                    push_post(post, st, 40 + bcode, aslots); set_ty(post, st, 1);
                } else if bcode == 6 || bcode == 7 {
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let ty1 = post[110000 + st[2] - 1];
                    if ty1 != 4 && ty1 != 5 { write("slice: concat_into/append_into needs Slice\n"); st[3] = 1; return 0; }
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let ty2 = post[110000 + st[2] - 1];
                    if bcode == 6 {
                        if ty2 != ty1 { write("slice: concat_into type mismatch\n"); st[3] = 1; return 0; }
                    } else {
                        if ty1 == 4 { if ty2 != 1 && ty2 != 2 { write("slice: append_into element type\n"); st[3] = 1; return 0; } }
                        else if ty2 != 1 { write("slice: append_into element type\n"); st[3] = 1; return 0; }
                    }
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let ty3 = post[110000 + st[2] - 1];
                    if ty3 != ty1 { write("slice: output Slice type mismatch\n"); st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    let boxA = st[12];
                    st[12] = st[12] + 24;
                    let boxB = st[12];
                    if bcode == 6 { st[12] = st[12] + 24; }
                    else { st[12] = st[12] + 16; }
                    let boxOut = st[12];
                    st[12] = st[12] + 24;
                    // R4.3: result block {tag, base, len}
                    let rblk = st[12];
                    st[12] = st[12] + 24;
                    let mi = st[2];
                    push_post(post, st, 31, 0);
                    post[100200 + mi] = boxA;
                    post[100201 + mi] = boxB;
                    post[100203 + mi] = boxOut;
                    post[100204 + mi] = rblk;
                    post[100202 + mi] = ty1 | (bcode << 8);
                    set_ty(post, st, mk_res_ty(ty1, 10));
                } else if bcode == 8 {
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 32, 0);
                    set_ty(post, st, 1);
                } else if bcode == 9 {
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let aty = post[110000 + st[2] - 1];
                    if aty != 1 && aty != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 48, 0);
                    set_ty(post, st, 1);
                } else if bcode == 10 || bcode == 11 {
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 44 + bcode, 0);
                    set_ty(post, st, 1);
                } else if bcode == 12 || bcode == 13 || bcode == 14 {
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let aty = post[110000 + st[2] - 1];
                    if aty != 1 && aty != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 44 + bcode, 0);
                    set_ty(post, st, 1);
                } else if bcode == 15 {
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let aty1 = post[110000 + st[2] - 1];
                    if aty1 != 1 && aty1 != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let aty2 = post[110000 + st[2] - 1];
                    if aty2 != 1 && aty2 != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 59, 0);
                    set_ty(post, st, 1);
                } else if bcode == 16 {
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let aty1 = post[110000 + st[2] - 1];
                    if aty1 != 1 && aty1 != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let aty2 = post[110000 + st[2] - 1];
                    if aty2 != 1 && aty2 != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 60, 0);
                    set_ty(post, st, 1);
                } else if bcode == 17 {
                    // R4.3: str_try_concat(a, b) -> Result[Str, AllocError].
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let saty1 = post[110000 + st[2] - 1];
                    if saty1 != 3 { st[3] = 1; return 0; }
                    box_last_arg(post, st);
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let saty2 = post[110000 + st[2] - 1];
                    if saty2 != 3 { st[3] = 1; return 0; }
                    box_last_arg(post, st);
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    let sblk = st[12];
                    st[12] = st[12] + 64;
                    push_post(post, st, 64, sblk);
                    set_ty(post, st, mk_res_ty(3, 10));
                } else if bcode == 18 {
                    // R4.2: arena_stat(0..3) -> high_water/allocs/rejects/reclaims.
                    skip(src, st, n);
                    let asel = 0 - 1;
                    if st[0] < n && src[st[0]] >= 48 && src[st[0]] <= 51 { asel = src[st[0]] - 48; st[0] = st[0] + 1; }
                    if asel < 0 { write("arena_stat: selector must be 0..3\n"); st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 65, asel);
                    set_ty(post, st, 1);
                } else if bcode == 19 {
                    // R4.4: region_used() = current - innermost region mark (or base).
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 66, 0);
                    set_ty(post, st, 1);
                } else if bcode == 20 {
                    // R4.4: arena_mark() -> current offset (rewind token).
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 67, 0);
                    set_ty(post, st, 1);
                } else if bcode == 21 {
                    // R4.4: arena_rewind(m) -> 0, or -1 when m is out of range
                    // or below the innermost region mark.
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let rwy = post[110000 + st[2] - 1];
                    if rwy != 1 && rwy != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 68, 0);
                    set_ty(post, st, 1);
                } else if bcode == 22 {
                    // R4.6: arena_free(off, size) -> 0 or -1.
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let fty1 = post[110000 + st[2] - 1];
                    if fty1 != 1 && fty1 != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let fty2 = post[110000 + st[2] - 1];
                    if fty2 != 1 && fty2 != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 70, 0);
                    set_ty(post, st, 1);
                } else if bcode == 23 {
                    // R4.6: arena_coalesce() -> 0 (merge adjacent free holes).
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 71, 0);
                    set_ty(post, st, 1);
                } else if bcode == 24 {
                    // R4.7: region_limit() = effective end - innermost mark.
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 72, 0);
                    set_ty(post, st, 1);
                } else if bcode == 25 {
                    // R4.7: arena_compact() -> number of moved blocks.
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 73, 0);
                    set_ty(post, st, 1);
                } else {
                    skip(src, st, n);
                    let pn = name_id(src, st, post);
                    if st[5] == 0 { st[3] = 1; return 0; }
                    let psi = sl_find(post, pn, st[4]);
                    let spath = str_find(post, pn, st[4]);
                    if spath >= 0 { push_post(post, st, 23, spath); }
                    else if psi >= 0 { push_post(post, st, 13, psi); }
                    else { st[3] = 1; return 0; }
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    skip(src, st, n);
                    let bn = name_id(src, st, post);
                    if st[5] == 0 { st[3] = 1; return 0; }
                    let bai = arr_find(post, bn, st[4]);
                    if bai < 0 { st[3] = 1; return 0; }
                    push_post(post, st, 18, bai);
                    if expect_char(src, st, 44, n) == 0 { st[3] = 1; return 0; }
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 40 + bcode, 4); set_ty(post, st, 1);
                }
            } else if st[0] < n && src[st[0]] == 40 {
                st[0] = st[0] + 1;
                if cdepth >= 32 { st[3] = 1; return 0; }
                cname[cdepth] = name;
                cnargs[cdepth] = 0;
                cargs[cdepth] = 0;
                cargstart[cdepth] = st[2];
                // B5-8: the ref returned by this call inherits the most
                // conservative lifetime of its ref arguments (see make_ref_arg).
                post[135802] = 0;
                // B5-1: resolve the callee's ref mask by its source span (the
                // name-id table and source spans are both stable at this point).
                let csel = 0 - 1;
                let cfi = 0;
                let cfd = post[140000];
                while cfi < cfd {
                    let cb = 140001 + cfi * 8;
                    if post[cb + 1] == st[5] {
                        let same = 1;
                        let cj = 0;
                        while cj < st[5] {
                            if src[nstart + cj] != src[post[cb] + cj] { same = 0; break; }
                            cj = cj + 1;
                        }
                        if same == 1 { csel = cfi; break; }
                    }
                    cfi = cfi + 1;
                }
                cref[cdepth] = csel;
                cdepth = cdepth + 1;
                ops[top] = 98;
                top = top + 1;
                paren = paren + 1;
                expect = 1;
            } else if st[0] < n && src[st[0]] == 91 && var_is_buffer(post, name, st[4], st[0]) == 1 {
                // B3-4a: b[i] reads element i through buffer_get; out of range is -1.
                st[0] = st[0] + 1;
                skip(src, st, n);
                let bvi = var_find(post, name, st[4], st[0]);
                push_handle(post, st, bvi);
                parse_index(src, st, post);
                if st[3] != 0 { return 0; }
                let ity = post[110000 + st[2] - 1];
                if ity != 1 && ity != 2 { st[3] = 1; return 0; }
                if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
                push_post(post, st, 60, 0);
                set_ty(post, st, 1);
                expect = 0;
            } else if st[0] < n && src[st[0]] == 91 && tmpl_find(post, name) >= 0 {
                // R2.6-B: explicit single type argument on a generic enum
                // variant in expression position: `Box[Int].Box(1)`.  Only
                // the one-tyarg form fits the frozen EBNF v2.3 expression
                // grammar (its postfix `[expr]`); struct explicit tyargs are
                // not supported (`S.new(...)` inference is the constructor)
                // and comma lists are rejected.
                let eti = tmpl_find(post, name);
                if (post[123001 + eti * 12 + 1] & 128) != 0 { write("ctor: explicit type arguments on a generic struct are not supported; use S.new(...)\n"); st[3] = 1; return 0; }
                st[0] = st[0] + 1;
                skip(src, st, n);
                let et1 = parse_ty(src, st, post);
                if st[3] != 0 || et1 == 0 { write("ctor: bad explicit type argument\n"); st[3] = 1; return 0; }
                skip(src, st, n);
                if st[0] < n && src[st[0]] == 44 { write("ctor: explicit type-argument lists do not fit the frozen grammar\n"); st[3] = 1; return 0; }
                if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
                skip(src, st, n);
                if st[0] >= n || src[st[0]] != 46 { write("ctor: expected .variant\n"); st[3] = 1; return 0; }
                st[0] = st[0] + 1;
                skip(src, st, n);
                let vf2 = name_id(src, st, post);
                if st[5] == 0 { write("ctor: expected .variant\n"); st[3] = 1; return 0; }
                let nv2 = tmpl_nvariants(post, eti);
                let vk2 = 0 - 1;
                let k2 = 0;
                while k2 < nv2 {
                    if tmpl_var_name(post, eti, k2) == vf2 { vk2 = k2; }
                    k2 = k2 + 1;
                }
                if vk2 < 0 { write("ctor: unknown generic variant\n"); st[3] = 1; return 0; }
                let pc2 = tmpl_var_pty(post, eti, vk2);
                let pr2 = pc2;
                if pr2 == 100 { pr2 = et1; }
                else if pr2 == 101 { pr2 = 1; }
                let ii3 = mk_inst(post, eti, et1, 1);
                if ii3 < 0 { write("ctor: cannot instantiate generic enum\n"); st[3] = 1; return 0; }
                if pc2 != 0 {
                    if st[0] >= n || src[st[0]] != 40 { write("ctor: expected (\n"); st[3] = 1; return 0; }
                    st[0] = st[0] + 1;
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let at3 = post[110000 + st[2] - 1];
                    if at3 == 0 { write("ctor: unknown payload type\n"); st[3] = 1; return 0; }
                    if pr2 != at3 && ((pr2 != 1 && pr2 != 2) || (at3 != 1 && at3 != 2)) { write("ctor: generic payload mismatch\n"); st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                }
                let blk3 = st[12];
                if pr2 == 0 { st[12] = st[12] + 8; }
                else { st[12] = st[12] + ty_size(pr2); }
                let mi3 = st[2];
                push_post(post, st, 27, blk3);
                set_ty(post, st, 8 | (ii3 << 8));
                post[100000 + mi3] = vk2 | (pr2 << 8);
            } else if st[0] < n && src[st[0]] == 91 {
                st[0] = st[0] + 1;
                parse_index(src, st, post);
                if st[3] != 0 { return 0; }
                if expect_char(src, st, 93, n) == 0 { st[3] = 1; return 0; }
                let rvi = var_find(post, name, st[4], st[0]);
                let rvt = 0;
                if rvi >= 0 { rvt = post[50004 + rvi * 4] & 255; }
                if rvt == 12 {
                    push_post(post, st, 85, rvi); set_ty(post, st, 2);
                } else if rvt == 13 || rvt == 14 {
                    if rvt == 13 { push_post(post, st, 83, rvi); set_ty(post, st, 2); }
                    else { push_post(post, st, 84, rvi); set_ty(post, st, 1); }
                } else {
                let ai = arr_find(post, name, st[4]);
                if ai >= 0 {
                    push_post(post, st, 10, ai);
                    set_ty(post, st, elem_ty((post[4098 + ai * 3] >> 31) & 15));
                } else {
                    let si = sl_find(post, name, st[4]);
                    if si >= 0 {
                        push_post(post, st, 11, si);
                        set_ty(post, st, elem_ty((post[66402 + si * 2] >> 31) & 15));
                    }
                    else { st[3] = 1; return 0; }
                }
                            }
} else if st[0] < n && src[st[0]] == 46 && var_is_buffer(post, name, st[4], st[0]) == 1 {
                st[0] = st[0] + 1;
                skip(src, st, n);
                let fstart = st[0];
                let vf = name_id(src, st, post);
                if st[5] == 0 { st[3] = 1; return 0; }
                let bvi = var_find(post, name, st[4], st[0]);
                if st[5] == 3 || st[5] == 4 { post[131960] = post[131960] | 1; }
                if st[5] == 4 || st[5] == 7 { post[131960] = post[131960] | 2; }
                if st[5] == 3 && src[fstart] == 108 && src[fstart + 1] == 101 && src[fstart + 2] == 110 {
                    push_handle(post, st, bvi);
                    push_post(post, st, 57, 0);
                    set_ty(post, st, 1);
                    expect = 0;
                } else if st[5] == 3 && src[fstart] == 99 && src[fstart + 1] == 97 && src[fstart + 2] == 112 {
                    push_handle(post, st, bvi);
                    push_post(post, st, 58, 0);
                    set_ty(post, st, 1);
                    expect = 0;
                } else if st[5] == 4 && src[fstart] == 112 && src[fstart + 1] == 117 && src[fstart + 2] == 115 && src[fstart + 3] == 104 {
                    push_handle(post, st, bvi);
                    if expect_char(src, st, 40, n) == 0 { st[3] = 1; return 0; }
                    skip(src, st, n);
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let pty = post[110000 + st[2] - 1];
                    if pty != 1 && pty != 2 { st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    push_post(post, st, 59, 0);
                    set_ty(post, st, 1);
                    expect = 0;
                } else if st[5] == 7 && src[fstart] == 114 && src[fstart + 1] == 101 && src[fstart + 2] == 108 && src[fstart + 3] == 101 && src[fstart + 4] == 97 && src[fstart + 5] == 115 && src[fstart + 6] == 101 {
                    // B3-4b: b.release() -> buffer_release(b); 0 on success, -1 if not top.
                    push_handle(post, st, bvi);
                    push_post(post, st, 62, 0);
                    set_ty(post, st, 1);
                    expect = 0;
                } else { st[3] = 1; return 0; }
            } else if st[0] < n && src[st[0]] == 46 {
                st[0] = st[0] + 1;
                skip(src, st, n);
                let vf = name_id(src, st, post);
                if st[5] == 0 { st[3] = 1; return 0; }
                let rvi = var_find(post, name, st[4], st[0]);
                let rvt = 0;
                if rvi >= 0 { rvt = post[50004 + rvi * 4] & 255; }
                // R2.6-B: hoist the template lookup so the constructor branch
                // conditions stay free of calls inside index expressions
                // (B-LS cannot parse `arr[f(...)]`).
                let tmi = tmpl_find(post, name);
                let tmb = 0;
                if tmi >= 0 { tmb = post[123001 + tmi * 12 + 1] & 128; }
                if rvt == 12 || rvt == 13 || rvt == 14 {
                    let f0 = post[16002 + vf * 2];
                    let fl = post[16002 + vf * 2 + 1];
                    let islen = 0;
                    if fl == 3 {
                        let w0 = post[18000 + f0 / 8];
                        let c0 = (w0 >> ((f0 % 8) * 8)) & 255;
                        let w1 = post[18000 + (f0 + 1) / 8];
                        let c1 = (w1 >> (((f0 + 1) % 8) * 8)) & 255;
                        let w2 = post[18000 + (f0 + 2) / 8];
                        let c2 = (w2 >> (((f0 + 2) % 8) * 8)) & 255;
                        if c0 == 108 && c1 == 101 && c2 == 110 { islen = 1; }
                    }
                    if islen == 0 { st[3] = 1; return 0; }
                    if rvt == 12 { push_post(post, st, 79, rvi); }
                    else { push_post(post, st, 80, rvi); }
                    set_ty(post, st, 1);
                    expect = 0;
                } else {
                let stri = str_find(post, name, st[4]);
                if stri >= 0 {
                    // Compare the field spelling to "len" (108,101,110).
                    let f0 = post[16002 + vf * 2];
                    let fl = post[16002 + vf * 2 + 1];
                    if fl == 3 {
                        let w0 = post[18000 + f0 / 8];
                        let c0 = (w0 >> ((f0 % 8) * 8)) & 255;
                        let w1 = post[18000 + (f0 + 1) / 8];
                        let c1 = (w1 >> (((f0 + 1) % 8) * 8)) & 255;
                        let w2 = post[18000 + (f0 + 2) / 8];
                        let c2 = (w2 >> (((f0 + 2) % 8) * 8)) & 255;
                        if c0 == 108 && c1 == 101 && c2 == 110 {
                            push_post(post, st, 20, stri);
                            set_ty(post, st, 1);
                            expect = 0;
                        } else { st[3] = 1; return 0; }
                    } else { st[3] = 1; return 0; }
                } else if (sl_find(post, name, st[4]) >= 0) {
                    // R2.6-A2: a plain Slice variable's `.len`.  A Slice value
                    // is a 16-byte frame slot: [off]=base ptr, [off+8]=len.
                    // Reuse kind 12 (`mov rax,[rip+val]`) to read the length
                    // word at off+8; only the spelling "len" is accepted.
                    let slf0 = post[16002 + vf * 2];
                    let slfl = post[16002 + vf * 2 + 1];
                    let sli = sl_find(post, name, st[4]);
                    if slfl == 3 {
                        let sw0 = post[18000 + slf0 / 8];
                        let sc0 = (sw0 >> ((slf0 % 8) * 8)) & 255;
                        let sw1 = post[18000 + (slf0 + 1) / 8];
                        let sc1 = (sw1 >> (((slf0 + 1) % 8) * 8)) & 255;
                        let sw2 = post[18000 + (slf0 + 2) / 8];
                        let sc2 = (sw2 >> (((slf0 + 2) % 8) * 8)) & 255;
                        if sc0 == 108 && sc1 == 101 && sc2 == 110 {
                            let sloff = (post[66402 + sli * 2] & 2147483647) + 8;
                            push_post(post, st, 12, sloff);
                            set_ty(post, st, 1);
                            expect = 0;
                        } else { st[3] = 1; return 0; }
                    } else { st[3] = 1; return 0; }
                } else {
                let svi = sv_find(post, name, st[4]);
                if svi >= 0 {
                    let sidx = post[6404 + svi * 4];
                    // R2.6-C: explicit trait-method call `p.eq(q)` / `p.lt(q)`
                    // on a plain struct value (sidx < 70).  The method name maps
                    // to a builtin trait code (eq -> Eq=2, lt -> Ord=1) and the
                    // impl row's method becomes the callee; the receiver and the
                    // argument are pushed as addresses (kind 89), and kind 93
                    // with meta 0 emits the plain two-address method call
                    // (its op-derivation/negation paths stay off for meta 0).
                    let wtc = 0;
                    if sidx < 70 && st[0] < n && src[st[0]] == 40 {
                        let mw0 = post[16002 + vf * 2];
                        let mwl = post[16002 + vf * 2 + 1];
                        if mwl == 2 {
                            let mw1 = post[18000 + mw0 / 8];
                            let mb0 = (mw1 >> ((mw0 % 8) * 8)) & 255;
                            let mw2 = post[18000 + (mw0 + 1) / 8];
                            let mb1 = (mw2 >> (((mw0 + 1) % 8) * 8)) & 255;
                            if mb0 == 101 && mb1 == 113 { wtc = 2; }
                            else if mb0 == 108 && mb1 == 116 { wtc = 1; }
                        }
                    }
                    if wtc != 0 {
                        let mrow = 0 - 1;
                        let ms = 0;
                        while ms < post[135748] {
                            if post[135752 + ms * 4] == wtc && post[135753 + ms * 4] == 30 + sidx { mrow = ms; }
                            ms = ms + 1;
                        }
                        if mrow < 0 {
                            write("stage1: E-LS-NO-IMPL: ");
                            diag_pos(src, st[0] - 1, 0);
                            write("trait method call has no impl for this type\n");
                            write("  fix-it: add an impl of Eq/Ord for this struct (fn eq/lt(ref a, ref b) -> Int)\n");
                            st[3] = 1;
                            return 0;
                        }
                        st[0] = st[0] + 1;
                        skip(src, st, n);
                        push_post(post, st, 89, svi);
                        set_ty(post, st, 30 + sidx);
                        // The argument is a same-type struct variable (bare name).
                        let anm = name_id(src, st, post);
                        if st[5] == 0 { st[3] = 1; return 0; }
                        let asvi = sv_find(post, anm, st[4]);
                        if asvi < 0 {
                            write("stage1: E-LS-UNSUPPORTED: trait method argument must be a struct variable of the same type\n");
                            st[3] = 1;
                            return 0;
                        }
                        let asidx = post[6404 + asvi * 4];
                        if asidx != sidx {
                            write("stage1: E-LS-UNSUPPORTED: trait method argument must be the same struct type\n");
                            st[3] = 1;
                            return 0;
                        }
                        push_post(post, st, 89, asvi);
                        set_ty(post, st, 30 + asidx);
                        skip(src, st, n);
                        if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                        let mi = st[2];
                        push_post(post, st, 93, post[135754 + mrow * 4]);
                        post[100000 + mi] = 0;
                        set_ty(post, st, 1);
                    } else if sidx >= 70 {
                        // R2.2: generic struct instance field read `p.f`
                        // (sidx = 70+ii; the field row lives in the shared
                        // instance table).  Every field slot is 8 bytes.
                        let gii = sidx - 70;
                        let gfi = inst_var_find(post, gii, vf);
                        if gfi < 0 { st[3] = 1; return 0; }
                        let goff = (post[6403 + svi * 4] & 2147483647) + gfi * 8;
                        push_post(post, st, 12, goff);
                        set_ty(post, st, 1);
                    }
                    else {
                    let fi = st_field_find(post, sidx, vf);
                    if fi < 0 { st[3] = 1; return 0; }
                    let fb = 5121 + sidx * 18;
                    let fmeta = post[fb + 3 + fi * 2];
                    let off = (post[6403 + svi * 4] & 2147483647) + (fmeta & 2147483647);
                    let elem = (fmeta >> 31) & 15;
                    if elem >= 11 {
                        // B5-8: a ref read out of a field can point at a local, so
                        // its lifetime is bounded by the struct variable's scope.
                        post[135802] = ((post[6403 + svi * 4] >> 31) << 1) | 1;
                        push_post(post, st, 12, off);
                        set_ty(post, st, elem);
                    }
                    else if elem == 8 { push_post(post, st, 12, off); set_ty(post, st, 1); }
                    else { push_post(post, st, 15, off); set_ty(post, st, 2); }
                    }
                } else if (tmi >= 0 && tmb != 0) {
                    // R2.6-B: a generic-struct template (nparams bit 7) in
                    // expression position is its constructor `S.new(v0..vn)`
                    // with type arguments inferred from the field values.
                    // The value is an instance block (120+ii) produced by
                    // kind 90 field stores + a kind 91 lea, so args, returns
                    // and let receivers reuse the R2.6-A bare-struct ABI.
                    let ti = tmi;
                    let nf = tmpl_nvariants(post, ti);
                    // vf must spell `new` (110,101,119) in the name byte table.
                    let nf0 = post[16002 + vf * 2];
                    let nfl = post[16002 + vf * 2 + 1];
                    let isnew = 0;
                    if nfl == 3 {
                        let nw0 = post[18000 + nf0 / 8];
                        let nc0 = (nw0 >> ((nf0 % 8) * 8)) & 255;
                        let nw1 = post[18000 + (nf0 + 1) / 8];
                        let nc1 = (nw1 >> (((nf0 + 1) % 8) * 8)) & 255;
                        let nw2 = post[18000 + (nf0 + 2) / 8];
                        let nc2 = (nw2 >> (((nf0 + 2) % 8) * 8)) & 255;
                        if nc0 == 110 && nc1 == 101 && nc2 == 119 { isnew = 1; }
                    }
                    if isnew == 0 { write("ctor: expected .new on a generic struct\n"); st[3] = 1; return 0; }
                    let blk = st[12];
                    st[12] = st[12] + nf * 8;
                    skip(src, st, n);
                    if st[0] >= n || src[st[0]] != 40 { write("ctor: expected (\n"); st[3] = 1; return 0; }
                    st[0] = st[0] + 1;
                    let gt1 = 0;
                    let gt2 = 0;
                    let fi = 0;
                    while fi < nf {
                        if fi > 0 {
                            skip(src, st, n);
                            if st[0] >= n || src[st[0]] != 44 { write("ctor: field count mismatch\n"); st[3] = 1; return 0; }
                            st[0] = st[0] + 1;
                        }
                        skip(src, st, n);
                        if st[0] >= n || src[st[0]] == 41 { write("ctor: field count mismatch\n"); st[3] = 1; return 0; }
                        parse_index(src, st, post);
                        if st[3] != 0 { return 0; }
                        let aty = post[110000 + st[2] - 1];
                        if aty == 0 { write("ctor: unknown field value type\n"); st[3] = 1; return 0; }
                        let pty = tmpl_var_pty(post, ti, fi);
                        let real = pty;
                        if pty == 100 {
                            if gt1 == 0 { gt1 = aty; real = aty; }
                            else if gt1 == aty || ((gt1 == 1 || gt1 == 2) && (aty == 1 || aty == 2)) { real = gt1; }
                            else { write("ctor: inconsistent type argument\n"); st[3] = 1; return 0; }
                        } else if pty == 101 {
                            if gt2 == 0 { gt2 = aty; real = aty; }
                            else if gt2 == aty || ((gt2 == 1 || gt2 == 2) && (aty == 1 || aty == 2)) { real = gt2; }
                            else { write("ctor: inconsistent type argument\n"); st[3] = 1; return 0; }
                        } else if pty != aty && ((pty != 1 && pty != 2) || (aty != 1 && aty != 2)) {
                            write("ctor: field type mismatch\n"); st[3] = 1; return 0;
                        }
                        if real != 1 && real != 2 && (real < 11 || real > 15) {
                            write("ctor: field type not storable in a struct slot\n"); st[3] = 1; return 0;
                        }
                        push_post(post, st, 90, blk + fi * 8);
                        fi = fi + 1;
                    }
                    skip(src, st, n);
                    if expect_char(src, st, 41, n) == 0 { write("ctor: field count mismatch\n"); st[3] = 1; return 0; }
                    let ii = mk_inst(post, ti, gt1, gt2);
                    if ii < 0 { write("ctor: cannot instantiate generic struct\n"); st[3] = 1; return 0; }
                    push_post(post, st, 91, blk);
                    set_ty(post, st, 120 + ii);
                } else if (tmpl_find(post, name) >= 0) {
                    let ti = tmpl_find(post, name);
                    let exp = st[9];
                    let gk = ty_kind(exp);
                    let ii = 0 - 1;
                    let gt1 = 1;
                    let gt2 = 1;
                    if gk == 8 {
                        ii = ty_t1(exp);
                        gt1 = post[124001 + ii * 12 + 1];
                        gt2 = post[124001 + ii * 12 + 2];
                    } else if exp != 0 { write("ctor: expected generic enum\n"); st[3] = 1; return 0; }
                    let nv = tmpl_nvariants(post, ti);
                    let vk = 0 - 1;
                    let k = 0;
                    while k < nv {
                        if tmpl_var_name(post, ti, k) == vf { vk = k; }
                        k = k + 1;
                    }
                    if vk < 0 { write("ctor: unknown generic variant\n"); st[3] = 1; return 0; }
                    let pcode = tmpl_var_pty(post, ti, vk);
                    let preal = pcode;
                    if preal == 100 { preal = gt1; }
                    else if preal == 101 { preal = gt2; }
                    if pcode != 0 {
                        if st[0] >= n || src[st[0]] != 40 { write("ctor: expected (\n"); st[3] = 1; return 0; }
                        st[0] = st[0] + 1;
                        parse_index(src, st, post);
                        if st[3] != 0 { return 0; }
                        let apty = post[110000 + st[2] - 1];
                        if apty == 0 { write("ctor: unknown payload type\n"); st[3] = 1; return 0; }
                        if pcode == 100 { gt1 = apty; preal = apty; }
                        else if pcode == 101 { gt2 = apty; preal = apty; }
                        else {
                            let scalar_ok = 0;
                            if (preal == 1 || preal == 2) && (apty == 1 || apty == 2) { scalar_ok = 1; }
                            if preal != apty && scalar_ok == 0 { write("ctor: generic payload mismatch\n"); st[3] = 1; return 0; }
                        }
                        if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    }
                    if ii < 0 {
                        ii = mk_inst(post, ti, gt1, gt2);
                        if ii < 0 { write("ctor: cannot instantiate generic enum\n"); st[3] = 1; return 0; }
                        exp = 8 | (ii << 8);
                        preal = inst_var_pty(post, ii, vk);
                    } else {
                        let ip = inst_var_pty(post, ii, vk);
                        if ip != preal { write("ctor: generic payload mismatch\n"); st[3] = 1; return 0; }
                    }
                    let blk = st[12];
                    if preal == 0 { st[12] = st[12] + 8; }
                    else { st[12] = st[12] + ty_size(preal); }
                    let mi = st[2];
                    push_post(post, st, 27, blk);
                    set_ty(post, st, exp);
                    post[100000 + mi] = vk | (preal << 8);
                } else if (name == post[17002] || name == post[17003]) && st[9] != 0 {
                    let exp = st[9];
                    let ekind = ty_kind(exp);
                    let is_opt = 0;
                    if name == post[17002] { is_opt = 1; }
                    let tag = 0 - 1;
                    let need = 0;
                    if is_opt == 1 {
                        if vf == post[17004] { tag = 0; need = 1; }
                        else if vf == post[17005] { tag = 1; }
                        else { write("ctor: bad Option variant\n"); st[3] = 1; return 0; }
                    } else {
                        if vf == post[17006] { tag = 0; need = 1; }
                        else if vf == post[17007] { tag = 1; need = 1; }
                        else { write("ctor: bad Result variant\n"); st[3] = 1; return 0; }
                    }
                    let pty = 0;
                    if need == 1 {
                        if st[0] >= n || src[st[0]] != 40 { write("ctor: expected (\n"); st[3] = 1; return 0; }
                        st[0] = st[0] + 1;
                        parse_index(src, st, post);
                        if st[3] != 0 { return 0; }
                        pty = post[110000 + st[2] - 1];
                        if pty == 0 { write("ctor: unknown payload type\n"); st[3] = 1; return 0; }
                        if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    }
                    let gdesc = exp;
                    if is_opt == 1 && (ekind != 6 || name != post[17002]) { write("ctor: type mismatch\n"); st[3] = 1; return 0; }
                    if is_opt == 0 && (ekind != 7 || name != post[17003]) { write("ctor: type mismatch\n"); st[3] = 1; return 0; }
                    let gty = 0;
                    if need == 1 {
                        if is_opt == 1 { gty = ty_t1(gdesc); }
                        else if tag == 0 { gty = ty_t1(gdesc); }
                        else { gty = ty_t2(gdesc); }
                        if gty != pty {
                            let scalar_ok = 0;
                            if (gty == 1 || gty == 2) && (pty == 1 || pty == 2) { scalar_ok = 1; }
                            if scalar_ok == 0 { write("ctor: payload type mismatch\n"); st[3] = 1; return 0; }

                        }
                    }
                    let blk = st[12];
                    if gty == 0 { st[12] = st[12] + 8; }
                    else if (gty & 255) >= 30 { st[12] = st[12] + 8 + st_size(post, (gty & 255) - 30); }
                    else { st[12] = st[12] + ty_size(gty); }
                    let mi = st[2];
                    push_post(post, st, 27, blk);
                    set_ty(post, st, gdesc);
                    post[100000 + mi] = tag | (gty << 8);
                } else if ((name == post[17002] || name == post[17003]) && st[9] == 0) {
                    let is_opt = 0;
                    if name == post[17002] { is_opt = 1; }
                    let tag = 0 - 1;
                    let need = 0;
                    if is_opt == 1 {
                        if vf == post[17004] { tag = 0; need = 1; }
                        else if vf == post[17005] { tag = 1; }
                        else { write("ctor: bad Option variant\n"); st[3] = 1; return 0; }
                    } else {
                        write("ctor: Result needs a type annotation\n"); st[3] = 1; return 0;
                    }
                    if need == 0 { write("ctor: cannot infer None type\n"); st[3] = 1; return 0; }
                    if st[0] >= n || src[st[0]] != 40 { write("ctor: expected (\n"); st[3] = 1; return 0; }
                    st[0] = st[0] + 1;
                    parse_index(src, st, post);
                    if st[3] != 0 { return 0; }
                    let pty = post[110000 + st[2] - 1];
                    if pty == 0 { write("ctor: unknown payload type\n"); st[3] = 1; return 0; }
                    if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                    let gdesc = mk_opt_ty(pty);
                    let blk = st[12];
                    if (pty & 255) >= 30 { st[12] = st[12] + 8 + st_size(post, (pty & 255) - 30); }
                    else { st[12] = st[12] + ty_size(pty); }
                    let mi = st[2];
                    push_post(post, st, 27, blk);
                    set_ty(post, st, gdesc);
                    post[100000 + mi] = tag | (pty << 8);
                } else {
                    let ei = en_find(post, name);
                    if ei < 0 { st[3] = 1; return 0; }
                    let etag = en_var_find(post, ei, vf);
                    if etag < 0 { st[3] = 1; return 0; }
                    skip(src, st, n);
                    if (etag & 256) != 0 {
                        if st[0] >= n || src[st[0]] != 40 { st[3] = 1; return 0; }
                        st[0] = st[0] + 1;
                        parse_index(src, st, post);
                        if st[3] != 0 { return 0; }
                        if expect_char(src, st, 41, n) == 0 { st[3] = 1; return 0; }
                        push_post(post, st, 24, etag & 255);
                    } else {
                        push_post(post, st, 0, etag & 255);
                        set_ty(post, st, 0);
                    }
                }
                }
                            }
} else {
                let stri = str_find(post, name, st[4]);
                if stri >= 0 { push_post(post, st, 19, stri); set_ty(post, st, 3); }
                else {
                    let si = sl_find(post, name, st[4]);
                    if si >= 0 {
                        push_post(post, st, 13, si);
                        set_ty(post, st, slice_ty((post[66402 + si * 2] >> 31) & 15));
                    }
                    else {
                        let vi = var_find(post, name, st[4], st[0]);
                        // R2.6-F: a by-value struct parameter is registered in
                        // both the var and the sv tables (type stays 0 in the
                        // var table); prefer the sv entry so a bare name still
                        // means the struct address, not a scalar load.
                        if (vi >= 0 && (post[50004 + vi * 4] & 255) == 0 && sv_find(post, name, st[4]) >= 0) { vi = 0 - 1; }
                        if vi >= 0 {
                            push_var_expect(post, st, vi);
                            // B5-9: a bare ref read carries its lifetime, so array
                            // element / field stores can check it.
                            let vty2 = post[110000 + st[2] - 1];
                            if vty2 >= 11 && vty2 <= 15 { post[135802] = post[136000 + vi]; }
                        } else {
                            // B7: a bare struct value pushes its runtime address
                            // (method-call ABI operand).
                            let svi4 = sv_find(post, name, st[4]);
                            if svi4 >= 0 {
                                push_post(post, st, 89, svi4);
                                let sty = post[6404 + svi4 * 4];
                                if sty >= 70 { sty = 120 + sty - 70; }
                                else { sty = 30 + sty; }
                                set_ty(post, st, sty);
                            } else {
                                // R4.5: Result/Option variables are opt-table entries;
                                // load their block pointer so `r?` can consume them.
                                let ovi = opt_find(post, name, st[4]);
                                if ovi < 0 { st[3] = 1; return 0; }
                                let obase = 90001 + ovi * 6;
                                let ometa = post[obase + 2];
                                let oty = 0;
                                if (ometa & 255) == 1 { oty = mk_opt_ty((ometa >> 8) & 255); }
                                else { oty = mk_res_ty((ometa >> 8) & 255, (ometa >> 16) & 255); }
                                push_post(post, st, 69, post[obase + 5]);
                                set_ty(post, st, oty);
                            }
                        }
                    }
                }
            }
            expect = 0;
        } else if c == 40 {
            ops[top] = 99;
            top = top + 1;
            paren = paren + 1;
            st[0] = st[0] + 1;
            expect = 1;
        } else if c == 41 {
            while top > 0 && ops[top - 1] != 99 && ops[top - 1] != 98 {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
                if top > 0 && ops[top - 1] == 98 {
                    top = top - 1;
                    let fty = post[120000 + cname[cdepth - 1]];
                    let rfi2 = cref[cdepth - 1];
                    let rm2 = 0;
                    let rt2 = 0;
                    let rai2 = cnargs[cdepth - 1];
                    if rfi2 >= 0 {
                        rm2 = post[130000 + rfi2];
                        if rai2 < 8 { rt2 = post[130600 + rfi2 * 8 + rai2]; }
                    }
                    if (rm2 & (1 << rai2)) != 0 && st[2] > cargstart[cdepth - 1] {
                        post[130700] = rt2;
                        let rr2 = make_ref_arg(post, st, cargstart[cdepth - 1], rai2);
                        if rr2 == 0 - 1 { write("ref argument must be a mutable Int variable\n"); st[3] = 1; return 0; }
                        if rr2 == 0 - 2 { write("ref argument cannot be a val binding\n"); st[3] = 1; return 0; }
                        if rr2 == 0 - 3 { write("ref arguments alias the same variable\n"); st[3] = 1; return 0; }
                    }
                    if (fty & 1073741824) != 0 {
                        if st[2] > cargstart[cdepth - 1] { box_last_arg(post, st); }
                    }
                    let actual = cnargs[cdepth - 1];
                    if st[2] > cargstart[cdepth - 1] { actual = actual + 1; }
                    let declared = post[130500 + cname[cdepth - 1]];
                    if declared != 0 && (declared & 255) - 1 != actual {
                        write("stage1: E-LS-ARITY: ");
                        diag_pos(src, st[0] - 1, 0);
                        write("function call argument count mismatch\n");
                        write("  fix-it: expected ");
                        diag_pos(src, (declared & 255) - 1, 1);
                        write(" argument(s), call has ");
                        diag_pos(src, actual, 1);
                        write(" - add the missing argument or align the signature\n");
                        st[3] = 1;
                        return 0;
                    }
                    let ci = cdepth - 1;
                    // B5-10: the callee's boundary effects must be declared here too,
                    // and they propagate into this function's produced set.
                    let cfi2 = cref[cdepth - 1];
                    if post[135700] != 0 { cfi2 = 0 - 1; }
                    if cfi2 >= 0 {
                        let cm2 = post[131700 + cfi2];
                        if cm2 != 0 {
                            let own2 = post[131700 + st[4]];
                            let need2 = cm2 & 116;
                            if (need2 & (116 - (own2 & 116))) != 0 {
                                write("stage1: E-LS-EFFECT: ");
                                diag_pos(src, st[0] - 1, 0);
                                write("call requires an effect the caller does not declare\n");
                                write("  fix-it: declare ");
                                if (need2 & 4) != 0 { write("alloc "); }
                                if (need2 & 16) != 0 { write("panic "); }
                                if (need2 & 32) != 0 { write("spawn "); }
                                if (need2 & 64) != 0 { write("unsafe "); }
                                write("in this function's eff(...) clause, or hoist the call out\n");
                                st[3] = 1;
                                return 0;
                            }
                            post[131960] = post[131960] | need2;
                        }
                    }
                    if (fty & 1073741824) != 0 && actual > cnargs[ci] && cnargs[ci] < 7 {
                        ctypes[ci * 8 + cnargs[ci]] = post[110000 + st[2] - 1];
                    }
                    cdepth = cdepth - 1;
                    let w = arg_width(post, cargstart[cdepth], st[2]);
                    cargs[cdepth] = cargs[cdepth] + w;
                    if (fty & 1073741824) != 0 {
                        let fi = fn_find_nid(post, cname[ci]);
                        let gc = post[135072 + fi * 4];
                        if (gc >= 2) {
                            let q = 0;
                            while q < 2 { post[135800 + q] = 0; q = q + 1; }
                            let bad = 0;
                            let k = 0;
                            while k < actual {
                                let pt = post[132000 + fi * 8 + k];
                                let at = ctypes[ci * 8 + k];
                                if at == 0 { bad = 1; break; }
                                if pt >= 100 {
                                    let gi = pt - 100;
                                    if post[135800 + gi] == 0 { post[135800 + gi] = at; }
                                    else if post[135800 + gi] != at { bad = 1; break; }
                                } else {
                                    let ok = 0;
                                    if pt == at { ok = 1; }
                                    if (pt == 1 || pt == 2) && (at == 1 || at == 2) { ok = 1; }
                                    if ok == 0 { bad = 1; break; }
                                }
                                k = k + 1;
                            }
                            if bad != 0 {
                                write("fn: generic argument type mismatch\n");
                                st[3] = 1;
                                return 0;
                            }
                            k = 0;
                            while k < gc {
                                let req = post[133024 + fi * 8 + k];
                                if req > 0 {
                                    let at = post[135800 + k];
                                    if at == 0 || bound_ok(post, at, req, st[4]) == 0 {
                                        write("fn: generic argument does not satisfy bound\n");
                                        st[3] = 1;
                                        return 0;
                                    }
                                }
                                k = k + 1;
                            }
                            let rg = post[135072 + fi * 4 + 1];
                            let rty = 0;
                            if rg >= 100 { rty = post[135800 + rg - 100]; }
                            else { rty = post[135072 + fi * 4 + 2]; }
                            if rty == 0 {
                                write("fn: cannot infer generic result\n");
                                st[3] = 1;
                                return 0;
                            }
                            if rg >= 100 && rty < 100 { push_post(post, st, 140 + cargs[ci], cname[ci]); }
                            else { push_post(post, st, 160 + cargs[ci], cname[ci]); }
                            set_ty(post, st, rty);
                        } else {
                            let aty = 0;
                            if st[2] > 0 { aty = post[110000 + st[2] - 1]; }
                            if aty == 0 { write("fn: cannot infer generic argument\n"); st[3] = 1; return 0; }
                            if fi >= 0 {
                                let req = post[133024 + fi * 8];
                                if req > 0 && bound_ok(post, aty, req, st[4]) == 0 {
                                    write("fn: generic argument does not satisfy bound\n");
                                    st[3] = 1;
                                    return 0;
                                }
                            }
                            if (fty & 268435456) != 0 && aty < 100 {
                                let opok = 0;
                                if aty == 1 || aty == 2 { opok = 1; }
                                else if aty == 3 { if (fty & 67108864) == 0 { opok = 1; } }
                                else if aty == 4 || aty == 5 { if (fty & 134217728) == 0 { opok = 1; } }
                                if opok == 0 { write("fn: unsupported generic T operation\n"); st[3] = 1; return 0; }
                            }
                            if (fty & 536870912) != 0 && aty < 100 {
                                push_post(post, st, 140 + cargs[ci], cname[ci]);
                                set_ty(post, st, aty);
                            } else {
                                push_post(post, st, 160 + cargs[ci], cname[ci]);
                                set_ty(post, st, fty & 16777215);
                            }
                        }
                    } else {
                        push_post(post, st, 3 + cargs[cdepth], cname[cdepth]);
                        set_ty(post, st, fty);
                    }
                } else if top > 0 && ops[top - 1] == 99 {
                top = top - 1;
            }
            paren = paren - 1;
            st[0] = st[0] + 1;
            expect = 0;
        } else if c == 63 {
            if expect != 0 { write("qmark: bad context\n"); st[3] = 1; return 0; }
            let rkind = ty_kind(st[8]);
            if rkind != 6 && rkind != 7 { write("qmark: bad function type\n"); st[3] = 1; return 0; }
            let ity = post[110000 + st[2] - 1];
            let ikind = ty_kind(ity);
            if ikind != rkind || ty_t1(ity) != ty_t1(st[8]) || ty_t2(ity) != ty_t2(st[8]) {
                write("qmark: type mismatch\n"); st[3] = 1; return 0;
            }
            push_post(post, st, 25, 0);
            set_ty(post, st, ty_t1(ity));
            // B5-9: an unboxed ref payload has no tracked lifetime -> keep it
            // maximally local so escapes are rejected instead of accepted.
            if (ty_t1(ity) >= 11 && ty_t1(ity) <= 15) { post[135802] = 1; }
            st[0] = st[0] + 1;
            expect = 0;
        } else {
            let op = 0;
            let len = 1;
            if c == 61 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 6; len = 2; }
            else if c == 33 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 7; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 9; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 61 { op = 11; len = 2; }
            else if c == 38 && st[0] + 1 < n && src[st[0] + 1] == 38 { op = 13; len = 2; }
            else if c == 124 && st[0] + 1 < n && src[st[0] + 1] == 124 { op = 12; len = 2; }
            else if c == 60 && st[0] + 1 < n && src[st[0] + 1] == 60 { op = 17; len = 2; }
            else if c == 62 && st[0] + 1 < n && src[st[0] + 1] == 62 { op = 18; len = 2; }
            else if c == 43 { op = 1; }
            else if c == 45 { if expect == 1 { op = 20; } else { op = 2; } }
            else if c == 42 { op = 3; }
            else if c == 47 { op = 4; }
            else if c == 37 { op = 5; }
            else if c == 60 { op = 8; }
            else if c == 62 { op = 10; }
            else if c == 38 { op = 16; }
            else if c == 124 { op = 14; }
            else if c == 94 { op = 15; }
            else { st[3] = 1; return 0; }
            while top > 0 && ops[top - 1] != 99 && prec(ops[top - 1]) >= prec(op) {
                st[8] = ops[top - 1]; push_binop(src, post, st);
                top = top - 1;
            }
            ops[top] = op;
            top = top + 1;
            st[0] = st[0] + len;
            expect = 1;
        }
    }
    while top > 0 {
        if ops[top - 1] != 99 { st[8] = ops[top - 1]; push_binop(src, post, st); }
        top = top - 1;
    }
    return 0;
}

fn emit_expr_a(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let kind = post[cst[9] * 2];
    let pval = post[cst[9] * 2 + 1];
    let done = 0;
    if kind == 0 {
        emit1(code, cst, 72); emit1(code, cst, 184);
        let k = 0;
        while k < 8 {
            emit1(code, cst, (pval >> (k * 8)) & 255);
            k = k + 1;
        }
        emit1(code, cst, 80);
        done = 1;
    }
    if kind == 1 && done == 0 {
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4];
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        done = 1;
    }
    if kind == 89 && done == 0 {
        // B7: address of a struct value (sv) - lea rax,[rip+disp]; push rax.
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = post[6403 + pval * 4] & 2147483647;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        done = 1;
    }
    if (kind == 10 || kind == 11) && done == 0 {
        let meta = 0;
        if kind == 10 { meta = post[4098 + pval * 3]; }
        else { meta = post[66402 + pval * 2]; }
        let off = meta & 2147483647;
        let elem = (meta >> 31) & 15;
        emit1(code, cst, 89);
        if kind == 10 { emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 21); }
        else { emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 21); }
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = off;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        if elem == 8 || elem >= 11 {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 4); emit1(code, cst, 202);
        } else {
            emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 209);
            emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 1);
        }
        emit1(code, cst, 80);
        done = 1;
    }
    if kind == 13 && done == 0 {
        let meta = post[66402 + pval * 2];
        let off = meta & 2147483647;
        let k = 0;
        while k < 2 {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0];
            post[cst[3] + cst[2] * 2 + 1] = off + k * 8;
            cst[2] = cst[2] + 1;
            emit4(code, cst, 0);
            emit1(code, cst, 80);
            k = k + 1;
        }
        done = 1;
    }
    if (kind == 12 || kind == 15) && done == 0 {
        if kind == 12 { emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5); }
        else { emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 5); }
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = pval;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        done = 1;
    }
    if kind == 18 && done == 0 {
        let meta = post[4098 + pval * 3];
        let off = meta & 2147483647;
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = off;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        done = 1;
    }
    if kind == 19 && done == 0 {
        let off = post[15003 + pval * 4];
        let k = 0;
        while k < 3 {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0];
            post[cst[3] + cst[2] * 2 + 1] = off + k * 8;
            cst[2] = cst[2] + 1;
            emit4(code, cst, 0);
            emit1(code, cst, 80);
            k = k + 1;
        }
        done = 1;
    }
    if kind == 20 && done == 0 {
        let off = post[15003 + pval * 4];
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = off + 16;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        done = 1;
    }
    if kind == 23 && done == 0 {
        let off = post[15003 + pval * 4];
        let k = 0;
        while k < 2 {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0];
            post[cst[3] + cst[2] * 2 + 1] = off + k * 8;
            cst[2] = cst[2] + 1;
            emit4(code, cst, 0);
            emit1(code, cst, 80);
            k = k + 1;
        }
        done = 1;
    }
    return done;
}

fn emit_expr_io(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let kind = post[cst[9] * 2];
    let pval = post[cst[9] * 2 + 1];
    let done = 0;
    if kind == 44 || kind == 45 {
        emit1(code, cst, 90);
        emit1(code, cst, 94);
        emit1(code, cst, 89);
        emit1(code, cst, 95);
        emit1(code, cst, 73); emit1(code, cst, 137); emit1(code, cst, 240);
        emit1(code, cst, 73); emit1(code, cst, 137); emit1(code, cst, 209);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 254);
        emit1(code, cst, post[262014]); emit4(code, cst, post[262007]);
        emit1(code, cst, 72); emit1(code, cst, 199); emit1(code, cst, 199); emit4(code, cst, post[262013]);
        if kind == 44 {
            emit1(code, cst, 49); emit1(code, cst, 210);
            emit1(code, cst, 69); emit1(code, cst, 49); emit1(code, cst, 210);
        } else {
            emit1(code, cst, 186); emit4(code, cst, 577);
            emit1(code, cst, 65); emit1(code, cst, 186); emit4(code, cst, 493);
        }
        emit1(code, cst, post[262015]); emit1(code, cst, post[262016]);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 199);
        let rkind = kind - 44;
        emit1(code, cst, post[262014]); emit4(code, cst, post[262005] + rkind);
        emit1(code, cst, 76); emit1(code, cst, 137); emit1(code, cst, 198);
        emit1(code, cst, 76); emit1(code, cst, 137); emit1(code, cst, 202);
        emit1(code, cst, post[262015]); emit1(code, cst, post[262016]);
        emit1(code, cst, 73); emit1(code, cst, 137); emit1(code, cst, 192);
        emit1(code, cst, post[262014]); emit4(code, cst, post[262008]);
        emit1(code, cst, post[262015]); emit1(code, cst, post[262016]);
        emit1(code, cst, 76); emit1(code, cst, 137); emit1(code, cst, 192);
        emit1(code, cst, 80);
        done = 1;
    }
    return done;
}

fn emit_expr_b1(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let kind = post[cst[9] * 2];
    let pval = post[cst[9] * 2 + 1];
    let done = 0;
    if kind == 41 {
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = cst[7];
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        done = 1;
    }
    return done;
}

fn emit_expr_b2(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let kind = post[cst[9] * 2];
    let pval = post[cst[9] * 2 + 1];
    let done = 0;
    if kind == 42 {
        emit1(code, cst, 89);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = cst[7] + 8;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 4); emit1(code, cst, 200);
        emit1(code, cst, 72); emit1(code, cst, 49); emit1(code, cst, 210);
        emit1(code, cst, 72); emit1(code, cst, 133); emit1(code, cst, 192);
        emit1(code, cst, 15); emit1(code, cst, 132);
        let p0 = cst[0];
        emit4(code, cst, 0);
        let loop0 = cst[0];
        emit1(code, cst, 128); emit1(code, cst, 60); emit1(code, cst, 16); emit1(code, cst, 0);
        emit1(code, cst, 15); emit1(code, cst, 132);
        let p1 = cst[0];
        emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 255); emit1(code, cst, 194);
        emit1(code, cst, 233);
        let p2 = cst[0];
        emit4(code, cst, 0);
        let end0 = cst[0];
        put32(code, p0, end0 - (p0 + 4));
        put32(code, p1, end0 - (p1 + 4));
        put32(code, p2, loop0 - (p2 + 4));
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 208);
        emit1(code, cst, 80);
        done = 1;
    }
    return done;
}

fn emit_expr_b3(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let kind = post[cst[9] * 2];
    let pval = post[cst[9] * 2 + 1];
    let done = 0;
    if kind == 43 {
        emit1(code, cst, 94);
        emit1(code, cst, 95);
        emit1(code, cst, 232);
        emit4(code, cst, cst[8] - (cst[0] + 4));
        emit1(code, cst, 80);
        done = 1;
    }
    return done;
}

fn emit_expr_b(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let h = emit_expr_b1(code, cst, post);
    if h == 0 { h = emit_expr_b2(code, cst, post); }
    if h == 0 { h = emit_expr_b3(code, cst, post); }
    return h;
}

// R4.7: resolve a Buffer handle (in rax) to its current block offset
// (out rax, -1 when the handle is stale/invalid). Clobbers rsi/rdi.
fn emit_hget(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 198); // mov rsi,rax
    emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
    post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17040]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[ht]
    emit1(code, cst, 255); emit1(code, cst, 21);
    post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17028]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [hget]
    emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
    return 0;
}

fn emit_expr_c(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let kind = post[cst[9] * 2];
    let pval = post[cst[9] * 2 + 1];
    if kind == 24 {
        // Option.Some(v) / Result.Ok(v) / Result.Err(v): pack tag | (v << 8).
        emit1(code, cst, 72); emit1(code, cst, 193); emit1(code, cst, 224); emit1(code, cst, 8);
        emit1(code, cst, 72); emit1(code, cst, 13);
        emit4(code, cst, pval & 255);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 27 {
        let meta = post[100000 + cst[9]];
        let tag = meta & 255;
        let ty = (meta >> 8) & 255;
        if ty != 0 {
            let w = ty_width(ty);
            if ty >= 30 { w = st_size(post, ty - 30) / 8; }
            let k = w - 1;
            while k >= 0 {
                emit1(code, cst, 88);
                emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
                post[cst[3] + cst[2] * 2] = cst[0];
                post[cst[3] + cst[2] * 2 + 1] = pval + 8 + k * 8;
                cst[2] = cst[2] + 1;
                emit4(code, cst, 0);
                k = k - 1;
            }
        }
        emit1(code, cst, 72); emit1(code, cst, 184);
        let k = 0;
        while k < 8 { emit1(code, cst, (tag >> (k * 8)) & 255); k = k + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = pval;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = pval;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 90 {
        // R2.6-B: generic-struct constructor field store (ctor glue node):
        // pop the field value, store it 8 bytes at [rip+pval].
        emit1(code, cst, 88);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = pval;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        return 0;
    }
    if kind == 91 {
        // R2.6-B: generic-struct constructor result: lea rax,[rip+pval];
        // push rax.  The value is the instance block address (120+ii type),
        // matching the bare-struct (kind 89) ABI for args, returns and
        // the R2.6-A let receiver copy.
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = pval;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 54 {
        // arena_used(): current - base.
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 200);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 55 {
        // arena_budget(): end - base.
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17012]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 200);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 48 {
        // arena_alloc(n): 8-byte aligned allocation; reuses free-list holes first.
        emit1(code, cst, 88); // pop rax (n)
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 7); // add rax,7
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 224); emit1(code, cst, 248); // and rax,-8
        // R4.6: reuse a hole first.
        emit1(code, cst, 80); // push rax (size)
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[table]
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 198); // mov rsi,rax
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17023]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [take]
        emit1(code, cst, 94); // pop rsi (size)
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let areuse = cst[0]; emit4(code, cst, 0); // jl bump
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 194); // mov rdx,rax (off)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17019]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[allocs]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17019]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [allocs]=rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 208); // mov rax,rdx
        emit1(code, cst, 80); // push offset
        emit1(code, cst, 233);
        let areusetop = cst[0]; emit4(code, cst, 0);
        patch_jump(code, areuse, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 240); // mov rax,rsi (size)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13); // mov rcx,[current]
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 202); // mov rdx,rcx
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 194); // add rdx,rax
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 29); // mov rbx,[end]
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17012]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 218); // cmp rdx,rbx
        emit1(code, cst, 15); emit1(code, cst, 135);
        let jfail = cst[0]; emit4(code, cst, 0); // ja fail
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 21); // mov [current],rdx
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        // R4.2: high_water = max(high_water, current-base); allocs += 1.
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 208); // mov rax,rdx
        emit1(code, cst, 72); emit1(code, cst, 43); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // sub rax,[base]
        emit1(code, cst, 72); emit1(code, cst, 59); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17018]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // cmp rax,[high]
        emit1(code, cst, 15); emit1(code, cst, 134);
        let hw1 = cst[0]; emit4(code, cst, 0); // jbe
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17018]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [high]=rax
        patch_jump(code, hw1, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17019]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[allocs]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17019]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [allocs]=rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 200); // mov rax,rcx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13); // mov rcx,[base]
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 200); // sub rax,rcx
        emit1(code, cst, 80); // push offset
        emit1(code, cst, 233);
        let jdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, jfail, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17020]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[rejects]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17020]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [rejects]=rax
        emit1(code, cst, 72); emit1(code, cst, 184);
        let z = 0;
        while z < 8 { emit1(code, cst, 255); z = z + 1; }
        emit1(code, cst, 80);
        patch_jump(code, jdone, cst[0]);
        patch_jump(code, areusetop, cst[0]);
        return 0;
    }
    if kind == 56 {
        // R4.7: Buffer.new allocates the block, then registers it in the handle
        // table; the returned handle is the table slot (stable under compaction).
        emit1(code, cst, 88); // pop rax (cap)
        emit1(code, cst, 80); // push cap for header init
        emit1(code, cst, 72); emit1(code, cst, 193); emit1(code, cst, 224); emit1(code, cst, 3); // shl rax,3
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 32); // add rax,32
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 199); // mov rdi,rax
        emit1(code, cst, 232);
        let bcall = cst[0]; emit4(code, cst, 0);
        let bcn = post[266336 + 1399]; post[266336 + 1400 + bcn] = bcall; post[266336 + 1399] = bcn + 1;
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let bnfail = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 194); // mov rdx,rax
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 193); // add rcx,rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 198); // mov rsi,rax
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 198); emit1(code, cst, 32); // add rsi,32
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 49); // mov [rcx],rsi
        emit1(code, cst, 72); emit1(code, cst, 190);
        let z = 0; while z < 8 { emit1(code, cst, 0); z = z + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 113); emit1(code, cst, 8); // mov [rcx+8],rsi
        emit1(code, cst, 94); // pop rsi (cap)
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 113); emit1(code, cst, 16); // mov [rcx+16],rsi
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17013]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[depth]
        emit1(code, cst, 72); emit1(code, cst, 49); emit1(code, cst, 255); // xor rdi,rdi
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 132);
        let bnown = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 232); emit1(code, cst, 1); // sub rax,1
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17016]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rsi,[seq]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 60); emit1(code, cst, 198); // mov rdi,[rsi+rax*8]
        patch_jump(code, bnown, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 121); emit1(code, cst, 24); // mov [rcx+24],rdi
        // Register in the handle table: rsi=off, rdx=size.
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 214); // mov rsi,rdx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 81); emit1(code, cst, 16); // mov rdx,[rcx+16]
        emit1(code, cst, 72); emit1(code, cst, 193); emit1(code, cst, 226); emit1(code, cst, 3); // shl rdx,3
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 194); emit1(code, cst, 32); // add rdx,32
        emit1(code, cst, 86); // push rsi (off)
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17040]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[ht]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17027]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [hreg]
        emit1(code, cst, 94); // pop rsi (off)
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let breg = cst[0]; emit4(code, cst, 0); // jl reg-fail
        emit1(code, cst, 233);
        let bdone = cst[0]; emit4(code, cst, 0); // jmp common result
        patch_jump(code, bnfail, cst[0]);
        emit1(code, cst, 94); // pop cap
        emit1(code, cst, 72); emit1(code, cst, 184);
        z = 0; while z < 8 { emit1(code, cst, 255); z = z + 1; }
        emit1(code, cst, 233);
        let bdone2 = cst[0]; emit4(code, cst, 0);
        // Handle table full: return the fresh block to the free list (it may
        // have come from a hole, so it is not necessarily the arena top).
        patch_jump(code, breg, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[free]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17024]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [buf_free]
        emit1(code, cst, 72); emit1(code, cst, 184);
        z = 0; while z < 8 { emit1(code, cst, 255); z = z + 1; }
        patch_jump(code, bdone, cst[0]);
        patch_jump(code, bdone2, cst[0]);
        emit1(code, cst, 80); // push result handle / -1
        return 0;
    }
    if kind == 57 || kind == 58 {
        // buffer_len(handle) / buffer_cap(handle) through the handle table.
        emit1(code, cst, 88); // pop rax (handle)
        emit_hget(code, cst, post);
        emit1(code, cst, 15); emit1(code, cst, 140);
        let hlfail = cst[0]; emit4(code, cst, 0); // jl fail
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 200); // add rax,rcx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 64);
        if kind == 57 { emit1(code, cst, 8); } else { emit1(code, cst, 16); }
        emit1(code, cst, 80);
        emit1(code, cst, 233);
        let hldone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, hlfail, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 184);
        let hz = 0; while hz < 8 { emit1(code, cst, 255); hz = hz + 1; }
        emit1(code, cst, 80);
        patch_jump(code, hldone, cst[0]);
        return 0;
    }
    if kind == 59 {
        // buffer_push(handle, value): returns new len or -1 when full.
        emit1(code, cst, 90); // pop rdx (value)
        emit1(code, cst, 88); // pop rax (handle)
        emit_hget(code, cst, post);
        emit1(code, cst, 15); emit1(code, cst, 140);
        let bpfail = cst[0]; emit4(code, cst, 0); // jl fail
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13); // mov rcx,[base]
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 200); // add rax,rcx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 112); emit1(code, cst, 8); // mov rsi,[rax+8]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 120); emit1(code, cst, 16); // mov rdi,[rax+16]
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 254); // cmp rsi,rdi
        emit1(code, cst, 15); emit1(code, cst, 131);
        let bpfail2 = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 56); // mov rdi,[rax]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13); // mov rcx,[base]
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 207); // add rdi,rcx
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 20); emit1(code, cst, 247); // mov [rdi+rsi*8],rdx
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 198); emit1(code, cst, 1); // add rsi,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 112); emit1(code, cst, 8); // mov [rax+8],rsi
        emit1(code, cst, 86); // push rsi
        emit1(code, cst, 233);
        let bpdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, bpfail, cst[0]);
        patch_jump(code, bpfail2, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 184);
        let q = 0; while q < 8 { emit1(code, cst, 255); q = q + 1; }
        emit1(code, cst, 80);
        patch_jump(code, bpdone, cst[0]);
        return 0;
    }
    if kind == 60 {
        // buffer_get(handle, index): value or -1 when out of range.
        emit1(code, cst, 90); // pop rdx (index)
        emit1(code, cst, 88); // pop rax (handle)
        emit_hget(code, cst, post);
        emit1(code, cst, 15); emit1(code, cst, 140);
        let bgfail = cst[0]; emit4(code, cst, 0); // jl fail
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13); // mov rcx,[base]
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 200); // add rax,rcx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 120); emit1(code, cst, 8); // mov rdi,[rax+8]
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 250); // cmp rdx,rdi
        emit1(code, cst, 15); emit1(code, cst, 131);
        let bgfail2 = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 56); // mov rdi,[rax]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13); // mov rcx,[base]
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 207); // add rdi,rcx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 4); emit1(code, cst, 215); // mov rax,[rdi+rdx*8]
        emit1(code, cst, 80);
        emit1(code, cst, 233);
        let bgdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, bgfail, cst[0]);
        patch_jump(code, bgfail2, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 184);
        let g = 0; while g < 8 { emit1(code, cst, 255); g = g + 1; }
        emit1(code, cst, 80);
        patch_jump(code, bgdone, cst[0]);
        return 0;
    }
    if kind == 61 {
        // B3-3/R4.7: Buffer.try_new -> Result block at `val`; the Ok payload is
        // the handle-table slot (not the block offset).
        emit1(code, cst, 88); // pop rax (cap)
        emit1(code, cst, 80); // push cap (needed for the header init)
        emit1(code, cst, 72); emit1(code, cst, 193); emit1(code, cst, 224); emit1(code, cst, 3); // shl rax,3
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 32); // add rax,32
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 199); // mov rdi,rax
        emit1(code, cst, 232);
        let tcall = cst[0]; emit4(code, cst, 0);
        let tcn = post[266336 + 1399]; post[266336 + 1400 + tcn] = tcall; post[266336 + 1399] = tcn + 1;
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let tfail = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 194); // mov rdx,rax
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 193); // add rcx,rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 198); // mov rsi,rax
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 198); emit1(code, cst, 32); // add rsi,32
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 49); // mov [rcx],rsi
        emit1(code, cst, 72); emit1(code, cst, 190);
        let zz = 0; while zz < 8 { emit1(code, cst, 0); zz = zz + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 113); emit1(code, cst, 8); // mov [rcx+8],rsi
        emit1(code, cst, 94); // pop rsi (cap)
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 113); emit1(code, cst, 16); // mov [rcx+16],rsi
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17013]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[depth]
        emit1(code, cst, 72); emit1(code, cst, 49); emit1(code, cst, 255); // xor rdi,rdi
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 132);
        let tnown = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 232); emit1(code, cst, 1); // sub rax,1
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17016]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rsi,[seq]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 60); emit1(code, cst, 198); // mov rdi,[rsi+rax*8]
        patch_jump(code, tnown, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 121); emit1(code, cst, 24); // mov [rcx+24],rdi
        // Register the fresh block (rdx=off, rcx=header).
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 214); // mov rsi,rdx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 81); emit1(code, cst, 16); // mov rdx,[rcx+16]
        emit1(code, cst, 72); emit1(code, cst, 193); emit1(code, cst, 226); emit1(code, cst, 3); // shl rdx,3
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 194); emit1(code, cst, 32); // add rdx,32
        emit1(code, cst, 86); // push rsi (off)
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17040]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[ht]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17027]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [hreg]
        emit1(code, cst, 94); // pop rsi (off)
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let treg = cst[0]; emit4(code, cst, 0); // jl reg-fail
        // Ok: tag 0, payload = handle (rdx).
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 194); // mov rdx,rax
        emit1(code, cst, 72); emit1(code, cst, 184);
        zz = 0; while zz < 8 { emit1(code, cst, 0); zz = zz + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk]=tag 0
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk+8]=handle
        emit1(code, cst, 233);
        let tdone = cst[0]; emit4(code, cst, 0);
        // Allocation failed: drop cap, then write Err(-1).
        patch_jump(code, tfail, cst[0]);
        emit1(code, cst, 94); // pop cap
        emit1(code, cst, 233);
        let terr = cst[0]; emit4(code, cst, 0);
        // Handle table full: return the fresh block to the free list (it may
        // have come from a hole), then write Err(-1).
        patch_jump(code, treg, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[free]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17024]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [buf_free]
        patch_jump(code, terr, cst[0]);
        // Err block: tag 1, payload -1.
        emit1(code, cst, 72); emit1(code, cst, 184);
        emit1(code, cst, 1);
        zz = 0; while zz < 7 { emit1(code, cst, 0); zz = zz + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk]=tag 1
        emit1(code, cst, 72); emit1(code, cst, 184);
        zz = 0; while zz < 8 { emit1(code, cst, 255); zz = zz + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk+8]=-1
        patch_jump(code, tdone, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rax,[blk]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 62 {
        // buffer_release(handle): owner check, then top rewind or free list;
        // the handle slot is invalidated only when the release succeeds.
        emit1(code, cst, 88); // pop rax (handle)
        emit1(code, cst, 80); // push handle (kept until success)
        emit_hget(code, cst, post);
        emit1(code, cst, 15); emit1(code, cst, 140);
        let rfail0 = cst[0]; emit4(code, cst, 0); // jl fail
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 193); // add rcx,rax (header)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 121); emit1(code, cst, 24); // mov rdi,[rcx+24] (owner)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17013]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rdx,[depth]
        emit1(code, cst, 72); emit1(code, cst, 49); emit1(code, cst, 246); // xor rsi,rsi
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 250); emit1(code, cst, 0); // cmp rdx,0
        emit1(code, cst, 15); emit1(code, cst, 132);
        let rown = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 234); emit1(code, cst, 1); // sub rdx,1
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17016]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rsi,[seq]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 52); emit1(code, cst, 214); // mov rsi,[rsi+rdx*8]
        patch_jump(code, rown, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 254); // cmp rdi,rsi
        emit1(code, cst, 15); emit1(code, cst, 133);
        let rowner = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 193); // add rcx,rax (header)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 81); emit1(code, cst, 16); // mov rdx,[rcx+16] (cap)
        emit1(code, cst, 72); emit1(code, cst, 193); emit1(code, cst, 226); emit1(code, cst, 3); // shl rdx,3
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 194); emit1(code, cst, 32); // add rdx,32
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 194); // add rdx,rax (end offset)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 202); // add rdx,rcx (end absolute)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rsi,[current]
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 214); // cmp rdx,rsi
        emit1(code, cst, 15); emit1(code, cst, 133);
        let rfreepath = cst[0]; emit4(code, cst, 0);
        // Top: rewind current to the block.
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 193); // add rcx,rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov [current],rcx
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[reclaims]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [reclaims]=rax
        emit1(code, cst, 233);
        let rsuccess = cst[0]; emit4(code, cst, 0);
        // Non-top: free list (arbitrary order).
        patch_jump(code, rfreepath, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 193); // add rcx,rax (header)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 81); emit1(code, cst, 16); // mov rdx,[rcx+16] (cap)
        emit1(code, cst, 72); emit1(code, cst, 193); emit1(code, cst, 226); emit1(code, cst, 3); // shl rdx,3
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 194); emit1(code, cst, 32); // add rdx,32
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 198); // mov rsi,rax (off)
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[table]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17024]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [free]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let rfails = cst[0]; emit4(code, cst, 0); // jl fail
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[reclaims]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [reclaims]=rax
        patch_jump(code, rsuccess, cst[0]);
        // Success: invalidate the handle slot.
        emit1(code, cst, 94); // pop rsi (handle)
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17040]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[ht]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17029]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [hfree]
        emit1(code, cst, 72); emit1(code, cst, 184);
        let rz = 0; while rz < 8 { emit1(code, cst, 0); rz = rz + 1; }
        emit1(code, cst, 233);
        let rdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, rfail0, cst[0]);
        patch_jump(code, rowner, cst[0]);
        patch_jump(code, rfails, cst[0]);
        emit1(code, cst, 94); // pop handle (failure keeps the slot alive)
        emit1(code, cst, 72); emit1(code, cst, 184);
        let rf = 0; while rf < 8 { emit1(code, cst, 255); rf = rf + 1; }
        patch_jump(code, rdone, cst[0]);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 63 {
        // buffer_set(handle, index, value): 0 on success, -1 when index >= len.
        emit1(code, cst, 90); // pop rdx (value)
        emit1(code, cst, 89); // pop rcx (index)
        emit1(code, cst, 88); // pop rax (handle)
        emit1(code, cst, 81); // push rcx (index; hget clobbers rcx)
        emit_hget(code, cst, post);
        emit1(code, cst, 15); emit1(code, cst, 140);
        let bsfail = cst[0]; emit4(code, cst, 0); // jl fail
        emit1(code, cst, 89); // pop rcx (index)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rsi,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 240); // add rax,rsi (header)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 120); emit1(code, cst, 8); // mov rdi,[rax+8] (len)
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 249); // cmp rcx,rdi
        emit1(code, cst, 15); emit1(code, cst, 131);
        let bsfail2 = cst[0]; emit4(code, cst, 0); // jae fail
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 56); // mov rdi,[rax] (data_off)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rsi,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 247); // add rdi,rsi
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 20); emit1(code, cst, 207); // mov [rdi+rcx*8],rdx
        emit1(code, cst, 72); emit1(code, cst, 184);
        let sz = 0; while sz < 8 { emit1(code, cst, 0); sz = sz + 1; }
        emit1(code, cst, 233);
        let bsdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, bsfail2, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 184);
        let sf = 0; while sf < 8 { emit1(code, cst, 255); sf = sf + 1; }
        emit1(code, cst, 233);
        let sfdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, bsfail, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 196); emit1(code, cst, 8); // add rsp,8
        emit1(code, cst, 72); emit1(code, cst, 184);
        sf = 0; while sf < 8 { emit1(code, cst, 255); sf = sf + 1; }
        patch_jump(code, bsdone, cst[0]);
        patch_jump(code, sfdone, cst[0]);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 64 {
        // R4.3: str_try_concat(a, b) -> Result<Str, AllocError>.
        // Str box at `val`; Result block at `val+32`; helper sets tag 9 on OOM.
        emit1(code, cst, 94); // pop rsi (box B)
        emit1(code, cst, 95); // pop rdi (box A)
        emit1(code, cst, 186); emit4(code, cst, 1); // mov edx,1 (op concat)
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rcx,[val]
        emit1(code, cst, 76); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea r8,[current]
        emit1(code, cst, 76); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17012]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea r9,[end]
        emit1(code, cst, 232);
        let scall = cst[0]; emit4(code, cst, cst[15] - (scall + 4));
        emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov eax,[val] (tag)
        emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 3); // cmp eax,3
        emit1(code, cst, 15); emit1(code, cst, 133);
        let serr = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 191);
        let so = 0; while so < 8 { emit1(code, cst, 0); so = so + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 32; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk]=tag 0
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[strbox+8]
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 40; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk+8]=ptr
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 16; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[strbox+16]
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 48; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk+16]=bytes
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 24; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[strbox+24]
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 56; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk+24]=chars
        emit1(code, cst, 233);
        let sdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, serr, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 191);
        emit1(code, cst, 1);
        let se = 0; while se < 7 { emit1(code, cst, 0); se = se + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 32; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk]=tag 1
        emit1(code, cst, 72); emit1(code, cst, 191);
        let sf = 0; while sf < 8 { emit1(code, cst, 255); sf = sf + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 40; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [blk+8]=-1
        patch_jump(code, sdone, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval + 32; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rax,[blk]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 65 {
        // R4.2: arena_stat(sel) reads high_water/allocs/rejects/reclaims.
        let aslot = post[17018 + pval];
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = aslot; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 66 {
        // R4.4: region_used() = current - (innermost region mark, else base).
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17013]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[depth]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 132);
        let rug = cst[0]; emit4(code, cst, 0); // je root
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 232); emit1(code, cst, 1); // sub rax,1
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17015]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rcx,[mark]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 4); emit1(code, cst, 193); // mov rax,[rcx+rax*8]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[current]
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 193); // sub rcx,rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 200); // mov rax,rcx
        emit1(code, cst, 233);
        let rud = cst[0]; emit4(code, cst, 0);
        patch_jump(code, rug, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[current]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 200); // sub rax,rcx
        patch_jump(code, rud, cst[0]);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 67 {
        // R4.4: arena_mark() = current - base (rewind token).
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[current]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 200); // sub rax,rcx
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 68 {
        // R4.4: arena_rewind(m): 0 on success, -1 when m > used or below the
        // innermost region mark (region accounting stays consistent).
        emit1(code, cst, 88); // pop rax (m)
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let rwneg = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[current]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rdx,[base]
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 209); // sub rcx,rdx
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 200); // cmp rax,rcx
        emit1(code, cst, 15); emit1(code, cst, 135);
        let rwabove = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17013]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[depth]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 249); emit1(code, cst, 0); // cmp rcx,0
        emit1(code, cst, 15); emit1(code, cst, 132);
        let rwdone = cst[0]; emit4(code, cst, 0); // je ok
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 233); emit1(code, cst, 1); // sub rcx,1
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17015]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rsi,[mark]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 52); emit1(code, cst, 206); // mov rsi,[rsi+rcx*8]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 194); // add rdx,rax (target abs)
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 242); // cmp rdx,rsi
        emit1(code, cst, 15); emit1(code, cst, 130);
        let rwbelow = cst[0]; emit4(code, cst, 0); // jb fail
        patch_jump(code, rwdone, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rdx,[base]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 194); // add rdx,rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov [current],rdx
        // R4.6: purge free-list holes above the new top.
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[table]
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 198); // mov rsi,rax
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17025]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [purge]
        // R4.7: invalidate Buffer handles above the new top.
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17040]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[ht]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rsi,[current]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[base]
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 198); // sub rsi,rax
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17031]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [hpurge]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[reclaims]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [reclaims]=rax
        emit1(code, cst, 72); emit1(code, cst, 184);
        let rwz = 0; while rwz < 8 { emit1(code, cst, 0); rwz = rwz + 1; }
        emit1(code, cst, 233);
        let rwok = cst[0]; emit4(code, cst, 0);
        patch_jump(code, rwneg, cst[0]);
        patch_jump(code, rwabove, cst[0]);
        patch_jump(code, rwbelow, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 184);
        let rwf = 0; while rwf < 8 { emit1(code, cst, 255); rwf = rwf + 1; }
        patch_jump(code, rwok, cst[0]);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 87 {
        // B5-11: `result` inside an ensures clause (load the saved return value).
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 69 {
        // R4.5: Result/Option variable load (block pointer; feeds `?`).
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = pval; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 70 {
        // R4.6: arena_free(off, size): insert into the free list; 0 or -1.
        emit1(code, cst, 90); // pop rdx (size)
        emit1(code, cst, 88); // pop rax (off)
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 198); // mov rsi,rax
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[table]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17024]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [free]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 140);
        let afail = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[reclaims]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [reclaims]=rax
        emit1(code, cst, 72); emit1(code, cst, 184);
        let az = 0; while az < 8 { emit1(code, cst, 0); az = az + 1; }
        emit1(code, cst, 233);
        let adone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, afail, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 184);
        let af = 0; while af < 8 { emit1(code, cst, 255); af = af + 1; }
        patch_jump(code, adone, cst[0]);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 71 {
        // R4.6: arena_coalesce(): merge adjacent free holes (no live moves).
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[table]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17026]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [compact]
        emit1(code, cst, 72); emit1(code, cst, 184);
        let cz = 0; while cz < 8 { emit1(code, cst, 0); cz = cz + 1; }
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 72 {
        // R4.7: region_limit() = effective end - innermost region mark (root: end-base).
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17013]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[depth]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 0); // cmp rax,0
        emit1(code, cst, 15); emit1(code, cst, 132);
        let rlg = cst[0]; emit4(code, cst, 0); // je root
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 232); emit1(code, cst, 1); // sub rax,1
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17015]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rcx,[mark]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 4); emit1(code, cst, 193); // mov rax,[rcx+rax*8]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17012]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[end]
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 193); // sub rcx,rax
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 200); // mov rax,rcx
        emit1(code, cst, 233);
        let rld = cst[0]; emit4(code, cst, 0);
        patch_jump(code, rlg, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17012]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[end]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rcx,[base]
        emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 200); // sub rax,rcx
        patch_jump(code, rld, cst[0]);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 73 {
        // R4.7: arena_compact() -> moved block count; reclaims += moved.
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdi,[free]
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17040]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rsi,[ht]
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rdx,[base]
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rcx,[current]
        emit1(code, cst, 255); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17030]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // call [hcompact]
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 194); // mov rdx,rax
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 250); emit1(code, cst, 0); // cmp rdx,0
        emit1(code, cst, 15); emit1(code, cst, 142);
        let acz = cst[0]; emit4(code, cst, 0); // jle done
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[reclaims]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 208); // add rax,rdx
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [reclaims]=rax
        patch_jump(code, acz, cst[0]);
        emit1(code, cst, 82); // push moved count
        return 0;
    }
    if kind == 75 {
        // B5: load a ref variable's pointer (forward to another ref parameter).
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[slot]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 77 {
        // B5: ref Str value: load the pointer, then push base/byte_len/char_len.
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[slot]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 16); // mov rdx,[rax]
        emit1(code, cst, 82);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 80); emit1(code, cst, 8); // mov rdx,[rax+8]
        emit1(code, cst, 82);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 80); emit1(code, cst, 16); // mov rdx,[rax+16]
        emit1(code, cst, 82);
        return 0;
    }
    if kind == 78 {
        // B5: ref Slice value: load the pointer, then push base/len.
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[slot]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 16); // mov rdx,[rax]
        emit1(code, cst, 82);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 80); emit1(code, cst, 8); // mov rdx,[rax+8]
        emit1(code, cst, 82);
        return 0;
    }
    if kind == 79 || kind == 80 {
        // B5: ref Str/Slice .len.
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[slot]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 64);
        if kind == 79 { emit1(code, cst, 16); } else { emit1(code, cst, 8); }
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 81 {
        // B5: address of a Str slot (ref argument).
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[15003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 82 {
        // B5: address of a Slice slot (ref argument).
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[66402 + pval * 2] & 2147483647; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 86 {
        // B5-7: address of an Int Array element.
        emit1(code, cst, 89); // pop rcx (index)
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[4098 + pval * 3] & 2147483647; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rax,[array]
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 4); emit1(code, cst, 200); // lea rax,[rax+rcx*8]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 85 {
        // B5-4: index a Ref Str (byte view).
        emit1(code, cst, 89); // pop rcx (index)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rdx,[slot]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 18); // mov rdx,[rdx]
        emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 209); // add rcx,rdx
        emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 1); // movzx eax,byte [rcx]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 83 || kind == 84 {
        // B5-3: index a Ref Slice (base/len are read through the pointer).
        emit1(code, cst, 89); // pop rcx (index)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rdx,[slot]
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 18); // mov rdx,[rdx]
        if kind == 84 {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 4); emit1(code, cst, 202); // mov rax,[rdx+rcx*8]
        } else {
            emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 209); // add rcx,rdx
            emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 1); // movzx eax,byte [rcx]
        }
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 74 {
        // B5-1: address of an Int variable slot (ref argument).
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[50003 + pval * 4]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rax,[slot]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 76 {
        // B5-1: dereference a ref Int variable slot.
        emit1(code, cst, 88); // pop rax (pointer)
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 0); // mov rax,[rax]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 32 {
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17010]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17011]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        // R4.6: reset clears the free list (count = 0).
        emit1(code, cst, 72); emit1(code, cst, 199); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17022]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit4(code, cst, 0);
        // R4.7: reset also drops every Buffer handle slot.
        emit1(code, cst, 72); emit1(code, cst, 199); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17040]; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit4(code, cst, 0);
        // R4.2: reset is a reclamation event.
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // mov rax,[reclaims]
        emit1(code, cst, 72); emit1(code, cst, 131); emit1(code, cst, 192); emit1(code, cst, 1); // add rax,1
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = post[17021]; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [reclaims]=rax
        emit1(code, cst, 72); emit1(code, cst, 184); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 31 {
        let boxA = post[100200 + cst[9]];
        let boxB = post[100201 + cst[9]];
        let boxOut = post[100203 + cst[9]];
        let meta = post[100202 + cst[9]];
        let ty = meta & 255;
        let bcode = (meta >> 8) & 255;
        // Pop output slice (base, len).
        emit1(code, cst, 88); emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxOut + 16; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 88); emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxOut + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 184); emit1(code, cst, ty); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxOut; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        if bcode == 6 {
            emit1(code, cst, 88); emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxB + 16; cst[2] = cst[2] + 1; emit4(code, cst, 0);
            emit1(code, cst, 88); emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxB + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0);
            emit1(code, cst, 72); emit1(code, cst, 184); emit1(code, cst, ty); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0);
            emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxB; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        } else {
            emit1(code, cst, 88); emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxB + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0);
            emit1(code, cst, 72); emit1(code, cst, 184); emit1(code, cst, ty); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0);
            emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxB; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        }
        emit1(code, cst, 88); emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxA + 16; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 88); emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxA + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 184); emit1(code, cst, ty); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0); emit1(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxA; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxA; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 53);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxB; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxOut; cst[2] = cst[2] + 1; emit4(code, cst, 0);
        emit1(code, cst, 186);
        if bcode == 6 { emit4(code, cst, 31); } else { emit4(code, cst, 32); }
        emit1(code, cst, 232);
        let callp = cst[0];
        emit4(code, cst, cst[15] - (callp + 4));
        // R4.3: helper sets the output box tag to 9 when the destination is too
        // small (all-or-nothing); otherwise it returns (data, new_len) in rax/rdx.
        let rblk = post[100204 + cst[9]];
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = boxOut; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rcx,[boxOut]
        emit1(code, cst, 139); emit1(code, cst, 9); // mov ecx,[rcx] (tag)
        emit1(code, cst, 131); emit1(code, cst, 249); emit1(code, cst, 9); // cmp ecx,9
        emit1(code, cst, 15); emit1(code, cst, 132);
        let berr = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 191);
        let bo = 0; while bo < 8 { emit1(code, cst, 0); bo = bo + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = rblk; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [rblk]=tag 0
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = rblk + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [rblk+8]=base
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 21);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = rblk + 16; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [rblk+16]=len
        emit1(code, cst, 233);
        let bdone = cst[0]; emit4(code, cst, 0);
        patch_jump(code, berr, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 191);
        emit1(code, cst, 1);
        let be = 0; while be < 7 { emit1(code, cst, 0); be = be + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = rblk; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [rblk]=tag 1
        emit1(code, cst, 72); emit1(code, cst, 191);
        let bf = 0; while bf < 8 { emit1(code, cst, 255); bf = bf + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 61);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = rblk + 8; cst[2] = cst[2] + 1; emit4(code, cst, 0); // [rblk+8]=-1
        patch_jump(code, bdone, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0]; post[cst[3] + cst[2] * 2 + 1] = rblk; cst[2] = cst[2] + 1; emit4(code, cst, 0); // lea rax,[rblk]
        emit1(code, cst, 80);
        return 0;
    }
    if kind == 30 {
        let op = post[100000 + cst[9]];
        let cmp = 0;
        if op >= 6 && op <= 11 { cmp = 1; }
        emit1(code, cst, 94);
        emit1(code, cst, 95);
        emit1(code, cst, 139); emit1(code, cst, 7);
        emit1(code, cst, 59); emit1(code, cst, 6);
        emit1(code, cst, 15); emit1(code, cst, 133);
        let tp1 = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 2);
        emit1(code, cst, 15); emit1(code, cst, 132);
        let ju8 = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 3);
        emit1(code, cst, 15); emit1(code, cst, 132);
        let jstr = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 4);
        emit1(code, cst, 15); emit1(code, cst, 132);
        let jsl4 = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 5);
        emit1(code, cst, 15); emit1(code, cst, 132);
        let jsl5 = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 1);
        emit1(code, cst, 15); emit1(code, cst, 133);
        let tp2 = cst[0]; emit4(code, cst, 0);
        emit1(code, cst, 76); emit1(code, cst, 139); emit1(code, cst, 71); emit1(code, cst, 8);
        emit1(code, cst, 76); emit1(code, cst, 139); emit1(code, cst, 78); emit1(code, cst, 8);
        emit1(code, cst, 233);
        let jop = cst[0]; emit4(code, cst, 0);
        let u8lbl = cst[0];
        patch_jump(code, ju8, u8lbl);
        emit1(code, cst, 68); emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 71); emit1(code, cst, 8);
        emit1(code, cst, 68); emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 78); emit1(code, cst, 8);
        let oplbl = cst[0];
        patch_jump(code, jop, oplbl);
        let tp3 = 0;
        let tp4 = 0;
        if op == 1 { emit1(code, cst, 77); emit1(code, cst, 1); emit1(code, cst, 200); }
        else if op == 2 { emit1(code, cst, 77); emit1(code, cst, 41); emit1(code, cst, 200); }
        else if op == 3 { emit1(code, cst, 77); emit1(code, cst, 15); emit1(code, cst, 175); emit1(code, cst, 193); }
        else if op == 4 || op == 5 {
            emit1(code, cst, 77); emit1(code, cst, 133); emit1(code, cst, 201);
            emit1(code, cst, 15); emit1(code, cst, 132);
            tp3 = cst[0]; emit4(code, cst, 0);
            emit1(code, cst, 76); emit1(code, cst, 137); emit1(code, cst, 192);
            emit1(code, cst, 72); emit1(code, cst, 153);
            emit1(code, cst, 73); emit1(code, cst, 247); emit1(code, cst, 249);
            if op == 4 { emit1(code, cst, 73); emit1(code, cst, 137); emit1(code, cst, 192); }
            else { emit1(code, cst, 73); emit1(code, cst, 137); emit1(code, cst, 208); }
        } else {
            emit1(code, cst, 49); emit1(code, cst, 192);
            emit1(code, cst, 77); emit1(code, cst, 57); emit1(code, cst, 200);
            if op == 6 { emit1(code, cst, 15); emit1(code, cst, 148); }
            else if op == 7 { emit1(code, cst, 15); emit1(code, cst, 149); }
            else if op == 8 { emit1(code, cst, 15); emit1(code, cst, 156); }
            else if op == 9 { emit1(code, cst, 15); emit1(code, cst, 158); }
            else if op == 10 { emit1(code, cst, 15); emit1(code, cst, 159); }
            else { emit1(code, cst, 15); emit1(code, cst, 157); }
            emit1(code, cst, 192);
            emit1(code, cst, 80);
        }
        if cmp == 0 {
            emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
            post[cst[3] + cst[2] * 2] = cst[0];
            post[cst[3] + cst[2] * 2 + 1] = pval;
            cst[2] = cst[2] + 1;
            emit4(code, cst, 0);
            emit1(code, cst, 139); emit1(code, cst, 7);
            emit1(code, cst, 131); emit1(code, cst, 248); emit1(code, cst, 2);
            emit1(code, cst, 15); emit1(code, cst, 133);
            tp4 = cst[0]; emit4(code, cst, 0);
            emit1(code, cst, 73); emit1(code, cst, 129); emit1(code, cst, 224); emit4(code, cst, 255);
            let nomask = cst[0];
            patch_jump(code, tp4, nomask);
            emit1(code, cst, 137); emit1(code, cst, 1);
            emit1(code, cst, 76); emit1(code, cst, 137); emit1(code, cst, 65); emit1(code, cst, 8);
            emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 200);
            emit1(code, cst, 80);
        }
        emit1(code, cst, 233);
        let jdone = cst[0]; emit4(code, cst, 0);
        let strlbl = cst[0];
        patch_jump(code, jstr, strlbl);
        patch_jump(code, jsl4, strlbl);
        patch_jump(code, jsl5, strlbl);
        if cmp == 0 {
            emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 13);
            post[cst[3] + cst[2] * 2] = cst[0];
            post[cst[3] + cst[2] * 2 + 1] = pval;
            cst[2] = cst[2] + 1;
            emit4(code, cst, 0);
        } else {
            emit1(code, cst, 49); emit1(code, cst, 201);
        }
        emit1(code, cst, 76); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = post[17011];
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 76); emit1(code, cst, 141); emit1(code, cst, 13);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = post[17012];
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 186); emit4(code, cst, op);
        emit1(code, cst, 232);
        let strcall = cst[0];
        emit4(code, cst, cst[15] - (strcall + 4));
        emit1(code, cst, 80);
        emit1(code, cst, 233);
        let jstrdone = cst[0]; emit4(code, cst, 0);
        let traplbl = cst[0];
        patch_jump(code, tp1, traplbl);
        patch_jump(code, tp2, traplbl);
        if tp3 != 0 { patch_jump(code, tp3, traplbl); }
        emit1(code, cst, 184); emit4(code, cst, 60);
        emit1(code, cst, 191); emit4(code, cst, 70);
        emit1(code, cst, 15); emit1(code, cst, 5);
        let donelbl = cst[0];
        patch_jump(code, jstrdone, donelbl);
        patch_jump(code, jdone, donelbl);
        return 0;
    }
    if kind == 28 {
        let aty = post[110000 + cst[9]];
        let w = ty_width(aty);
        let k = w - 1;
        while k >= 0 {
            emit1(code, cst, 88);
            emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
            post[cst[3] + cst[2] * 2] = cst[0];
            post[cst[3] + cst[2] * 2 + 1] = pval + 8 + k * 8;
            cst[2] = cst[2] + 1;
            emit4(code, cst, 0);
            k = k - 1;
        }
        emit1(code, cst, 72); emit1(code, cst, 184);
        let b = 0;
        while b < 8 { emit1(code, cst, (aty >> (b * 8)) & 255); b = b + 1; }
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = pval;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 72); emit1(code, cst, 141); emit1(code, cst, 5);
        post[cst[3] + cst[2] * 2] = cst[0];
        post[cst[3] + cst[2] * 2 + 1] = pval;
        cst[2] = cst[2] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind >= 160 {
        let nargs = kind - 160;
        let ai = nargs - 1;
        while ai >= 0 {
            if ai == 0 { emit1(code, cst, 95); }
            else if ai == 1 { emit1(code, cst, 94); }
            else if ai == 2 { emit1(code, cst, 90); }
            else if ai == 3 { emit1(code, cst, 89); }
            else if ai == 4 { emit1(code, cst, 65); emit1(code, cst, 88); }
            else { emit1(code, cst, 65); emit1(code, cst, 89); }
            ai = ai - 1;
        }
        emit1(code, cst, 232);
        post[cst[6] + cst[5] * 2] = cst[0];
        post[cst[6] + cst[5] * 2 + 1] = pval;
        cst[5] = cst[5] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if kind >= 140 {
        let nargs = kind - 140;
        let ai = nargs - 1;
        while ai >= 0 {
            if ai == 0 { emit1(code, cst, 95); }
            else if ai == 1 { emit1(code, cst, 94); }
            else if ai == 2 { emit1(code, cst, 90); }
            else if ai == 3 { emit1(code, cst, 89); }
            else if ai == 4 { emit1(code, cst, 65); emit1(code, cst, 88); }
            else { emit1(code, cst, 65); emit1(code, cst, 89); }
            ai = ai - 1;
        }
        emit1(code, cst, 232);
        post[cst[6] + cst[5] * 2] = cst[0];
        post[cst[6] + cst[5] * 2 + 1] = pval;
        cst[5] = cst[5] + 1;
        emit4(code, cst, 0);
        let ty = post[110000 + cst[9]];
        let w = ty_width(ty);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 194);
        let k = 0;
        while k < w {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 66); emit1(code, cst, 8 + k * 8);
            emit1(code, cst, 80);
            k = k + 1;
        }
        return 0;
    }
    if kind == 25 {
        // expr?: the value is a pointer to a block [tag, payload...].
        let ity = post[110000 + cst[9] - 1];
        let ty = ty_t1(ity);
        emit1(code, cst, 88);
        emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 8);
        emit1(code, cst, 131); emit1(code, cst, 249); emit1(code, cst, 0);
        let jp = emit_je(code, cst);
        emit_ret(code, cst);
        patch_jump(code, jp, cst[0]);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 194);
        if ty == 3 {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 66); emit1(code, cst, 8);
            emit1(code, cst, 80);
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 66); emit1(code, cst, 16);
            emit1(code, cst, 80);
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 66); emit1(code, cst, 24);
            emit1(code, cst, 80);
        } else if ty == 4 || ty == 5 {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 66); emit1(code, cst, 8);
            emit1(code, cst, 80);
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 66); emit1(code, cst, 16);
            emit1(code, cst, 80);
        } else {
            emit1(code, cst, 72); emit1(code, cst, 139); emit1(code, cst, 66); emit1(code, cst, 8);
            emit1(code, cst, 80);
        }
        return 0;
    }
    if kind == 93 {
        // B7: method call through an impl row: pop the two struct addresses
        // into the arg registers, call the method, then apply the operator
        // derivation (== eq, != ~eq, < lt(a,b), <= ~lt(b,a), > lt(b,a), >= ~lt(a,b)).
        let mop = post[100000 + cst[9]];
        emit1(code, cst, 94); // pop rsi (right operand, second arg)
        emit1(code, cst, 95); // pop rdi (left operand, first arg)
        if mop == 9 || mop == 10 {
            emit1(code, cst, 72); emit1(code, cst, 135); emit1(code, cst, 254);
        }
        emit1(code, cst, 232);
        post[cst[6] + cst[5] * 2] = cst[0];
        post[cst[6] + cst[5] * 2 + 1] = pval;
        cst[5] = cst[5] + 1;
        emit4(code, cst, 0);
        if mop == 7 || mop == 9 || mop == 11 {
            // != / <= / >= negate the 0/1 result.
            emit1(code, cst, 131); emit1(code, cst, 240); emit1(code, cst, 1);
        }
        emit1(code, cst, 80);
        return 0;
    }
    if kind >= 3 {
        let nargs = kind - 3;
        let ai = nargs - 1;
        while ai >= 0 {
            if ai == 0 { emit1(code, cst, 95); }
            else if ai == 1 { emit1(code, cst, 94); }
            else if ai == 2 { emit1(code, cst, 90); }
            else if ai == 3 { emit1(code, cst, 89); }
            else if ai == 4 { emit1(code, cst, 65); emit1(code, cst, 88); }
            else { emit1(code, cst, 65); emit1(code, cst, 89); }
            ai = ai - 1;
        }
        emit1(code, cst, 232);
        post[cst[6] + cst[5] * 2] = cst[0];
        post[cst[6] + cst[5] * 2 + 1] = pval;
        cst[5] = cst[5] + 1;
        emit4(code, cst, 0);
        emit1(code, cst, 80);
        return 0;
    }
    if pval == 20 {
        emit1(code, cst, 88);
        emit1(code, cst, 72); emit1(code, cst, 247); emit1(code, cst, 216);
        emit1(code, cst, 80);
        return 0;
    }
    emit1(code, cst, 89);
    emit1(code, cst, 88);
    if pval == 1 { emit1(code, cst, 72); emit1(code, cst, 1); emit1(code, cst, 200); }
    else if pval == 2 { emit1(code, cst, 72); emit1(code, cst, 41); emit1(code, cst, 200); }
    else if pval == 3 { emit1(code, cst, 72); emit1(code, cst, 15); emit1(code, cst, 175); emit1(code, cst, 193); }
    else if pval == 4 {
        emit1(code, cst, 72); emit1(code, cst, 153);
        emit1(code, cst, 72); emit1(code, cst, 247); emit1(code, cst, 249);
    } else if pval == 5 {
        emit1(code, cst, 72); emit1(code, cst, 153);
        emit1(code, cst, 72); emit1(code, cst, 247); emit1(code, cst, 249);
        emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 208);
    } else if pval >= 6 && pval <= 11 {
        emit1(code, cst, 72); emit1(code, cst, 57); emit1(code, cst, 200);
        if pval == 6 { emit1(code, cst, 15); emit1(code, cst, 148); }
        else if pval == 7 { emit1(code, cst, 15); emit1(code, cst, 149); }
        else if pval == 8 { emit1(code, cst, 15); emit1(code, cst, 156); }
        else if pval == 9 { emit1(code, cst, 15); emit1(code, cst, 158); }
        else if pval == 10 { emit1(code, cst, 15); emit1(code, cst, 159); }
        else { emit1(code, cst, 15); emit1(code, cst, 157); }
        emit1(code, cst, 192);
        emit1(code, cst, 72); emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 192);
    } else if pval == 12 || pval == 13 {
        // rax = lhs, rcx = rhs: normalize both, then combine truth values.
        emit1(code, cst, 72); emit1(code, cst, 133); emit1(code, cst, 192);
        emit1(code, cst, 15); emit1(code, cst, 149); emit1(code, cst, 192);
        emit1(code, cst, 72); emit1(code, cst, 133); emit1(code, cst, 201);
        emit1(code, cst, 15); emit1(code, cst, 149); emit1(code, cst, 193);
        if pval == 13 { emit1(code, cst, 32); emit1(code, cst, 200); }
        else { emit1(code, cst, 8); emit1(code, cst, 200); }
        emit1(code, cst, 72); emit1(code, cst, 15); emit1(code, cst, 182); emit1(code, cst, 192);
    } else if pval == 14 { emit1(code, cst, 72); emit1(code, cst, 9); emit1(code, cst, 200); }
    else if pval == 15 { emit1(code, cst, 72); emit1(code, cst, 49); emit1(code, cst, 200); }
    else if pval == 16 { emit1(code, cst, 72); emit1(code, cst, 33); emit1(code, cst, 200); }
    else if pval == 17 { emit1(code, cst, 72); emit1(code, cst, 211); emit1(code, cst, 224); }
    else if pval == 18 { emit1(code, cst, 72); emit1(code, cst, 211); emit1(code, cst, 248); }
    emit1(code, cst, 80);
    return 0;
}

fn emit_expr(code: Slice[U8], cst: Slice[Int], post: Slice[Int]) -> Int {
    let i = 0;
    while i < cst[1] {
        cst[9] = i;
        let h = emit_expr_a(code, cst, post);
        if h == 0 { h = emit_expr_b(code, cst, post); }
        if h == 0 { h = emit_expr_io(code, cst, post); }
        if h == 0 { emit_expr_c(code, cst, post); }
        i = i + 1;
    }
    emit1(code, cst, 88);
    return 0;
}

fn emit_je(code: Slice[U8], cst: Slice[Int]) -> Int {
    emit1(code, cst, 15); emit1(code, cst, 132);
    let p = cst[0];
    emit4(code, cst, 0);
    return p;
}

fn emit_jmp(code: Slice[U8], cst: Slice[Int]) -> Int {
    emit1(code, cst, 233);
    let p = cst[0];
    emit4(code, cst, 0);
    return p;
}

fn patch_jump(code: Slice[U8], pos: Int, target: Int) -> Int {
    put32(code, pos, target - (pos + 4));
    return 0;
}

// Every compiled function keeps a frame pointer so `?` can unwind any
// partially-evaluated expression stack before returning.
fn emit_ret(code: Slice[U8], cst: Slice[Int]) -> Int {
    emit1(code, cst, 72); emit1(code, cst, 137); emit1(code, cst, 236);
    emit1(code, cst, 93);
    emit1(code, cst, 195);
    return 0;
}

// B0.3c: lexical block matcher. `pos` points at `{`; returns the position just
// after the matching `}`, or -1. Strings and comments are skipped.
fn scan_block_end(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos < 0 || pos >= end || src[pos] != 123 { return 0 - 1; }
    let d = 1;
    pos = pos + 1;
    while pos < end {
        let ch = src[pos];
        if ch == 34 {
            pos = pos + 1;
            while pos < end {
                if src[pos] == 92 { pos = pos + 2; }
                else if src[pos] == 34 { pos = pos + 1; break; }
                else { pos = pos + 1; }
            }
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 47 {
            pos = pos + 2;
            while pos < end && src[pos] != 10 { pos = pos + 1; }
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 42 {
            pos = pos + 2;
            while pos + 1 < end && (src[pos] != 42 || src[pos + 1] != 47) { pos = pos + 1; }
            if pos + 1 < end { pos = pos + 2; }
        } else if ch == 123 {
            d = d + 1;
            pos = pos + 1;
        } else if ch == 125 {
            d = d - 1;
            pos = pos + 1;
            if d == 0 { return pos; }
        } else {
            pos = pos + 1;
        }
    }
    return 0 - 1;
}

// B0.3c: statement-AST scanner helpers. These are lexical: they find statement
// boundaries, blocks, and keywords without parsing expressions.
fn scan_skip(src: Slice[U8], pos: Int, end: Int) -> Int {
    while pos < end {
        let ch = src[pos];
        if ch == 32 || ch == 9 || ch == 10 || ch == 13 {
            pos = pos + 1;
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 47 {
            pos = pos + 2;
            while pos < end && src[pos] != 10 { pos = pos + 1; }
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 42 {
            pos = pos + 2;
            while pos + 1 < end && (src[pos] != 42 || src[pos + 1] != 47) { pos = pos + 1; }
            if pos + 1 < end { pos = pos + 2; }
        } else {
            return pos;
        }
    }
    return pos;
}

fn scan_until_lbrace(src: Slice[U8], pos: Int, end: Int) -> Int {
    while pos < end {
        let ch = src[pos];
        if ch == 34 {
            pos = pos + 1;
            while pos < end {
                if src[pos] == 92 { pos = pos + 2; }
                else if src[pos] == 34 { pos = pos + 1; break; }
                else { pos = pos + 1; }
            }
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 47 {
            pos = pos + 2;
            while pos < end && src[pos] != 10 { pos = pos + 1; }
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 42 {
            pos = pos + 2;
            while pos + 1 < end && (src[pos] != 42 || src[pos + 1] != 47) { pos = pos + 1; }
            if pos + 1 < end { pos = pos + 2; }
        } else if ch == 123 {
            return pos;
        } else {
            pos = pos + 1;
        }
    }
    return 0 - 1;
}

fn scan_to_semi(src: Slice[U8], pos: Int, end: Int) -> Int {
    while pos < end {
        let ch = src[pos];
        if ch == 34 {
            pos = pos + 1;
            while pos < end {
                if src[pos] == 92 { pos = pos + 2; }
                else if src[pos] == 34 { pos = pos + 1; break; }
                else { pos = pos + 1; }
            }
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 47 {
            pos = pos + 2;
            while pos < end && src[pos] != 10 { pos = pos + 1; }
        } else if ch == 47 && pos + 1 < end && src[pos + 1] == 42 {
            pos = pos + 2;
            while pos + 1 < end && (src[pos] != 42 || src[pos + 1] != 47) { pos = pos + 1; }
            if pos + 1 < end { pos = pos + 2; }
        } else if ch == 59 {
            return pos + 1;
        } else if ch == 125 {
            return 0 - 1;
        } else {
            pos = pos + 1;
        }
    }
    return 0 - 1;
}

fn scan_is_if(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 1 < end && src[pos] == 105 && src[pos + 1] == 102 && kw_end(src, pos + 2, end) == 1 { return 1; }
    return 0;
}

fn scan_is_else(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 3 < end && src[pos] == 101 && src[pos + 1] == 108 && src[pos + 2] == 115 && src[pos + 3] == 101 && kw_end(src, pos + 4, end) == 1 { return 1; }
    return 0;
}

fn scan_is_while(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 4 < end && src[pos] == 119 && src[pos + 1] == 104 && src[pos + 2] == 105 && src[pos + 3] == 108 && src[pos + 4] == 101 && kw_end(src, pos + 5, end) == 1 { return 1; }
    return 0;
}

fn scan_is_match(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 4 < end && src[pos] == 109 && src[pos + 1] == 97 && src[pos + 2] == 116 && src[pos + 3] == 99 && src[pos + 4] == 104 && kw_end(src, pos + 5, end) == 1 { return 1; }
    return 0;
}

fn scan_is_region(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 5 < end && src[pos] == 114 && src[pos + 1] == 101 && src[pos + 2] == 103 && src[pos + 3] == 105 && src[pos + 4] == 111 && src[pos + 5] == 110 && kw_end(src, pos + 6, end) == 1 { return 1; }
    return 0;
}

fn scan_is_comptime(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 7 < end && src[pos] == 99 && src[pos + 1] == 111 && src[pos + 2] == 109 && src[pos + 3] == 112 && src[pos + 4] == 116 && src[pos + 5] == 105 && src[pos + 6] == 109 && src[pos + 7] == 101 && kw_end(src, pos + 8, end) == 1 { return 1; }
    return 0;
}

fn scan_is_break(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 4 < end && src[pos] == 98 && src[pos + 1] == 114 && src[pos + 2] == 101 && src[pos + 3] == 97 && src[pos + 4] == 107 && kw_end(src, pos + 5, end) == 1 { return 1; }
    return 0;
}

fn scan_is_continue(src: Slice[U8], pos: Int, end: Int) -> Int {
    if pos + 7 < end && src[pos] == 99 && src[pos + 1] == 111 && src[pos + 2] == 110 && src[pos + 3] == 116 && src[pos + 4] == 105 && src[pos + 5] == 110 && src[pos + 6] == 117 && src[pos + 7] == 101 && kw_end(src, pos + 8, end) == 1 { return 1; }
    return 0;
}

// Append one 6-int AST record. Fields:
//   +0 kind  +1 start  +2 end
//   +3 first_child  +4 next_sibling  +5 last_child
// `sast[0]` is the record count; records start at sast[257].
fn scan_add_node(sast: Slice[Int], kind: Int, start: Int, end: Int, parent: Int) -> Int {
    let child = sast[0];
    sast[0] = child + 1;
    let off = 257 + child * 6;
    sast[off] = kind;
    sast[off + 1] = start;
    sast[off + 2] = end;
    sast[off + 3] = 0 - 1;
    sast[off + 4] = 0 - 1;
    sast[off + 5] = 0 - 1;
    if parent >= 0 {
        let poff = 257 + parent * 6;
        let last = sast[poff + 5];
        if last < 0 { sast[poff + 3] = child; }
        else { sast[257 + last * 6 + 4] = child; }
        sast[poff + 5] = child;
    }
    return child;
}

// Build a statement tree for every function body. Kinds:
//   0 block, 1 if, 2 while, 3 region, 4 comptime,
//   5 break, 6 continue, 7 leaf/match.
fn scan_stmts(mem: Slice[U8], ps: Slice[Int], n: Int) -> Int {
    let srcs: Slice[U8] = slice_at(mem, 0, n);
    let fd: Slice[Int] = slice_at(ps, 140000, 1024);
    let sast: Slice[Int] = slice_at(ps, 141024, 125000);
    let K_BLOCK = 0;
    let K_IF = 1;
    let K_WHILE = 2;
    let K_REGION = 3;
    let K_COMPTIME = 4;
    let K_BREAK = 5;
    let K_CONTINUE = 6;
    let K_LEAF = 7;
    let bs: Array[Int, 256] = Array.zeroed();
    let be: Array[Int, 256] = Array.zeroed();
    let bp: Array[Int, 256] = Array.zeroed();
    let ifs: Array[Int, 64] = Array.zeroed();
    sast[0] = 0;
    let fi = 0;
    while fi < fd[0] {
        let base = 1 + fi * 8;
        let bstart = fd[base + 4];
        let bend = fd[base + 5];
        if bstart > 0 && bend > bstart {
            let root = scan_add_node(sast, K_BLOCK, bstart, bend, 0 - 1);
            sast[1 + fi * 2] = root;
            sast[2 + fi * 2] = 0;
            let bsp = 1;
            bs[0] = bstart + 1;
            be[0] = bend - 1;
            bp[0] = root;
            while bsp > 0 {
                bsp = bsp - 1;
                let parent = bp[bsp];
                let end = be[bsp];
                let p = scan_skip(srcs, bs[bsp], end);
                while p < end {
                    if sast[0] >= 20000 { write("stmts: too many statements\n"); return 4; }
                    if srcs[p] == 125 { break; }
                    if scan_is_if(srcs, p, end) == 1 {
                        let start = p;
                        let cp = scan_skip(srcs, p + 2, end);
                        let lb = scan_until_lbrace(srcs, cp, end);
                        if lb < 0 { write("stmts: expected {\n"); return 4; }
                        let after = scan_block_end(srcs, lb, end);
                        if after < 0 { write("stmts: bad block\n"); return 4; }
                        let cur_if = scan_add_node(sast, K_IF, start, 0, parent);
                        let nifs = 1;
                        ifs[0] = cur_if;
                        let blk = scan_add_node(sast, K_BLOCK, lb, after, cur_if);
                        if bsp >= 256 { write("stmts: too deep\n"); return 4; }
                        bs[bsp] = lb + 1; be[bsp] = after - 1; bp[bsp] = blk; bsp = bsp + 1;
                        p = scan_skip(srcs, after, end);
                        let done = 0;
                        while done == 0 {
                            if scan_is_else(srcs, p, end) == 1 {
                                p = scan_skip(srcs, p + 4, end);
                                if scan_is_if(srcs, p, end) == 1 {
                                    let nested = scan_add_node(sast, K_IF, p, 0, cur_if);
                                    if nifs >= 64 { write("stmts: too many else-if\n"); return 4; }
                                    ifs[nifs] = nested; nifs = nifs + 1;
                                    cur_if = nested;
                                    let cp2 = scan_skip(srcs, p + 2, end);
                                    let lb2 = scan_until_lbrace(srcs, cp2, end);
                                    if lb2 < 0 { write("stmts: expected {\n"); return 4; }
                                    let after2 = scan_block_end(srcs, lb2, end);
                                    if after2 < 0 { write("stmts: bad block\n"); return 4; }
                                    let blk2 = scan_add_node(sast, K_BLOCK, lb2, after2, cur_if);
                                    if bsp >= 256 { write("stmts: too deep\n"); return 4; }
                                    bs[bsp] = lb2 + 1; be[bsp] = after2 - 1; bp[bsp] = blk2; bsp = bsp + 1;
                                    p = scan_skip(srcs, after2, end);
                                } else {
                                    let lb2 = scan_until_lbrace(srcs, p, end);
                                    if lb2 < 0 { write("stmts: expected {\n"); return 4; }
                                    let after2 = scan_block_end(srcs, lb2, end);
                                    if after2 < 0 { write("stmts: bad block\n"); return 4; }
                                    let blk2 = scan_add_node(sast, K_BLOCK, lb2, after2, cur_if);
                                    if bsp >= 256 { write("stmts: too deep\n"); return 4; }
                                    bs[bsp] = lb2 + 1; be[bsp] = after2 - 1; bp[bsp] = blk2; bsp = bsp + 1;
                                    p = after2;
                                    done = 1;
                                }
                            } else {
                                done = 1;
                            }
                        }
                        let k = 0;
                        while k < nifs {
                            sast[257 + ifs[k] * 6 + 2] = p;
                            k = k + 1;
                        }
                    } else if scan_is_while(srcs, p, end) == 1 {
                        let start = p;
                        let cp = scan_skip(srcs, p + 5, end);
                        let lb = scan_until_lbrace(srcs, cp, end);
                        if lb < 0 { write("stmts: expected {\n"); return 4; }
                        let after = scan_block_end(srcs, lb, end);
                        if after < 0 { write("stmts: bad block\n"); return 4; }
                        let wn = scan_add_node(sast, K_WHILE, start, after, parent);
                        let blk = scan_add_node(sast, K_BLOCK, lb, after, wn);
                        if bsp >= 256 { write("stmts: too deep\n"); return 4; }
                        bs[bsp] = lb + 1; be[bsp] = after - 1; bp[bsp] = blk; bsp = bsp + 1;
                        p = after;
                    } else if scan_is_match(srcs, p, end) == 1 {
                        let start = p;
                        let cp = scan_skip(srcs, p + 5, end);
                        let lb = scan_until_lbrace(srcs, cp, end);
                        if lb < 0 { write("stmts: expected {\n"); return 4; }
                        let after = scan_block_end(srcs, lb, end);
                        if after < 0 { write("stmts: bad block\n"); return 4; }
                        scan_add_node(sast, K_LEAF, start, after, parent);
                        p = after;
                    } else if scan_is_region(srcs, p, end) == 1 {
                        let start = p;
                        let cp = scan_skip(srcs, p + 6, end);
                        let lb = scan_until_lbrace(srcs, cp, end);
                        if lb < 0 { write("stmts: expected {\n"); return 4; }
                        let after = scan_block_end(srcs, lb, end);
                        if after < 0 { write("stmts: bad block\n"); return 4; }
                        let rn = scan_add_node(sast, K_REGION, start, after, parent);
                        let blk = scan_add_node(sast, K_BLOCK, lb, after, rn);
                        if bsp >= 256 { write("stmts: too deep\n"); return 4; }
                        bs[bsp] = lb + 1; be[bsp] = after - 1; bp[bsp] = blk; bsp = bsp + 1;
                        p = after;
                    } else if scan_is_comptime(srcs, p, end) == 1 {
                        let start = p;
                        let cp = scan_skip(srcs, p + 8, end);
                        let lb = scan_until_lbrace(srcs, cp, end);
                        if lb < 0 { write("stmts: expected {\n"); return 4; }
                        let after = scan_block_end(srcs, lb, end);
                        if after < 0 { write("stmts: bad block\n"); return 4; }
                        let cn = scan_add_node(sast, K_COMPTIME, start, after, parent);
                        let blk = scan_add_node(sast, K_BLOCK, lb, after, cn);
                        if bsp >= 256 { write("stmts: too deep\n"); return 4; }
                        bs[bsp] = lb + 1; be[bsp] = after - 1; bp[bsp] = blk; bsp = bsp + 1;
                        p = after;
                    } else {
                        let start = p;
                        let epos = scan_to_semi(srcs, p, end);
                        if epos < 0 { write("stmts: expected ;\n"); return 4; }
                        let kind = K_LEAF;
                        if scan_is_break(srcs, p, end) == 1 { kind = K_BREAK; }
                        else if scan_is_continue(srcs, p, end) == 1 { kind = K_CONTINUE; }
                        scan_add_node(sast, kind, start, epos, parent);
                        p = epos;
                    }
                    p = scan_skip(srcs, p, end);
                }
            }
        }
        fi = fi + 1;
    }
    return 0;
}

// Emit one function body from the statement AST. The AST is walked with an
// explicit frame stack (no recursion: compiled functions use global slots).
fn emit_stmt_list(mem: Slice[U8], ps: Slice[Int], n: Int) -> Int {
    let ctxi: Slice[Int] = slice_at(ps, 266336, 2112);
    let st: Slice[Int] = slice_at(ctxi, 0, 16);
    let cs: Slice[Int] = slice_at(ctxi, 16, 16);
    let fname: Slice[Int] = slice_at(ctxi, 416, 128);
    let flabel: Slice[Int] = slice_at(ctxi, 544, 128);
    let fparams: Slice[Int] = slice_at(ctxi, 672, 16);
    let fpelem: Slice[Int] = slice_at(ctxi, 688, 16);
    let fval: Slice[Int] = slice_at(ctxi, 1352, 16);
    let fret: Slice[Int] = slice_at(ctxi, 704, 128);
    let fret_t1: Slice[Int] = slice_at(ctxi, 832, 128);
    let fret_t2: Slice[Int] = slice_at(ctxi, 960, 128);
    let fret_ty: Slice[Int] = slice_at(ctxi, 1088, 128);
    let rname: Slice[Int] = slice_at(ctxi, 352, 64);
    let rlen: Slice[Int] = slice_at(ctxi, 1288, 64);
    let ck: Slice[Int] = slice_at(ctxi, 32, 64);
    let cje: Slice[Int] = slice_at(ctxi, 96, 64);
    let cstart: Slice[Int] = slice_at(ctxi, 160, 64);
    let cjmp: Slice[Int] = slice_at(ctxi, 1221, 64);
    let bpos: Slice[Int] = slice_at(ctxi, 288, 64);
    let bloop: Slice[Int] = slice_at(ctxi, 224, 64);
    let lrd: Slice[Int] = slice_at(ctxi, 2048, 64);
    let NF = 1216;
    let DLEN = 1217;
    let CD = 1218;
    let NBRK = 1219;
    let SPAN_START = 1285;
    let SPAN_END = 1286;
    let RDEPTH = 1287;
    let CUR_SEND = 1368;
    let srcs: Slice[U8] = slice_at(mem, 0, n);
    let c: Slice[U8] = slice_at(mem, 655360, 1572864);
    let ds: Slice[U8] = slice_at(mem, 2228224, 65536);
    let sast: Slice[Int] = slice_at(ps, 141024, 125000);
    let K_BLOCK = 0;
    let K_IF = 1;
    let K_WHILE = 2;
    let K_REGION = 3;
    let K_COMPTIME = 4;
    let K_BREAK = 5;
    let K_CONTINUE = 6;
    let K_LEAF = 7;
    let root = sast[1 + ctxi[NF] * 2];
    if root < 0 { write("ast: missing function body\n"); return 4; }
    let fnodes: Array[Int, 256] = Array.zeroed();
    let fphase: Array[Int, 256] = Array.zeroed();
    let fd1: Array[Int, 256] = Array.zeroed();
    let fd2: Array[Int, 256] = Array.zeroed();
    let fchild: Array[Int, 256] = Array.zeroed();
    let cstk: Array[Int, 32] = Array.zeroed();
    let sp = 0;
    fnodes[0] = root;
    fphase[0] = 0;
    fchild[0] = 0 - 1;
    fd1[0] = 0;
    fd2[0] = 0;
    sp = 1;
    while sp > 0 {
        let top = sp - 1;
        let node = fnodes[top];
        let noff = 257 + node * 6;
        let kind = sast[noff];
        if kind == K_COMPTIME {
            let cblk = sast[noff + 3];
            if cblk < 0 { sp = sp - 1; }
            else {
                // B5-11: `comptime { <const-expr>; }` is folded at compile time.
                // A zero result is a compile-time assertion failure.
                let cbs = sast[257 + cblk * 6 + 1] + 1;
                let cbe = sast[257 + cblk * 6 + 2] - 1;
                st[0] = cbs; st[1] = cbe; st[2] = 0; st[3] = 0; st[12] = ctxi[DLEN];
                skip(srcs, st, cbe);
                st[1] = n;
                if st[0] >= cbe {
                    sp = sp - 1;
                } else {
                    parse_index1(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("stage1: E-LS-UNSUPPORTED: comptime blocks with non-empty bodies are not implemented in B-LS yet\n"); return 4; }
                    let cn = st[2];
                    let cs0 = 0;
                    let ctop = 0;
                    let cbad = 0;
                    while cs0 < cn {
                        let ck = ps[cs0 * 2];
                        let cv = ps[cs0 * 2 + 1];
                        if ck == 0 {
                            if ctop >= 32 { cbad = 1; break; }
                            cstk[ctop] = cv;
                            ctop = ctop + 1;
                        } else if ck == 2 {
                            if cv == 20 {
                                if ctop < 1 { cbad = 1; break; }
                                cstk[ctop - 1] = 0 - cstk[ctop - 1];
                            } else {
                                if ctop < 2 { cbad = 1; break; }
                                let b2 = cstk[ctop - 1];
                                let a2 = cstk[ctop - 2];
                                ctop = ctop - 2;
                                if cv == 1 { cstk[ctop] = a2 + b2; }
                                else if cv == 2 { cstk[ctop] = a2 - b2; }
                                else if cv == 3 { cstk[ctop] = a2 * b2; }
                                else if cv == 4 { if b2 == 0 { cbad = 1; break; } cstk[ctop] = a2 / b2; }
                                else if cv == 5 { if b2 == 0 { cbad = 1; break; } cstk[ctop] = a2 % b2; }
                                else if cv == 6 { if a2 == b2 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } }
                                else if cv == 7 { if a2 != b2 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } }
                                else if cv == 8 { if a2 < b2 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } }
                                else if cv == 9 { if a2 <= b2 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } }
                                else if cv == 10 { if a2 > b2 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } }
                                else if cv == 11 { if a2 >= b2 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } }
                                else if cv == 12 { if a2 != 0 { cstk[ctop] = 1; } else if b2 != 0 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } }
                                else if cv == 13 { if a2 != 0 { if b2 != 0 { cstk[ctop] = 1; } else { cstk[ctop] = 0; } } else { cstk[ctop] = 0; } }
                                else if cv == 14 { cstk[ctop] = a2 | b2; }
                                else if cv == 15 { cstk[ctop] = a2 ^ b2; }
                                else if cv == 16 { cstk[ctop] = a2 & b2; }
                                else if cv == 17 { cstk[ctop] = a2 << b2; }
                                else if cv == 18 { cstk[ctop] = a2 >> b2; }
                                else { cbad = 1; break; }
                                ctop = ctop + 1;
                            }
                        } else { cbad = 1; break; }
                        cs0 = cs0 + 1;
                    }
                    if cbad != 0 || ctop != 1 {
                        write("stage1: E-LS-COMPTIME: ");
                        diag_pos(srcs, sast[noff + 1], 0);
                        write("comptime block needs a constant expression\n");
                        write("  fix-it: comptime folds literals and constant arithmetic only - move reads and variables out of the block\n");
                        return 4;
                    }
                    if cstk[0] == 0 {
                        write("stage1: E-LS-COMPTIME: ");
                        diag_pos(srcs, sast[noff + 1], 0);
                        write("comptime assertion failed\n");
                        write("  fix-it: the constant folded to 0 - adjust the expression or delete the assertion\n");
                        return 4;
                    }
                    sp = sp - 1;
                }
            }

        } else if kind == K_REGION {
            if fphase[top] == 0 {
                let rp = scan_skip(srcs, sast[noff + 1] + 6, n);
                let rns = rp;
                while rp < n && is_ident_byte(srcs[rp]) == 1 { rp = rp + 1; }
                let rnl = rp - rns;
                if rnl == 0 { write("region: bad name\n"); return 4; }
                let rd = ctxi[RDEPTH];
                let rk = 0;
                let dup = 0;
                while rk < rd {
                    if rlen[rk] == rnl {
                        let same = 1;
                        let rj = 0;
                        while rj < rnl {
                            if srcs[rname[rk] + rj] != srcs[rns + rj] { same = 0; break; }
                            rj = rj + 1;
                        }
                        if same == 1 { dup = 1; break; }
                    }
                    rk = rk + 1;
                }
                if dup == 1 { write("region: duplicate active region name\n"); return 4; }
                if rd >= 64 { write("region: too deep\n"); return 4; }
                // R4.7: optional hard quota `region r(cap) { ... }`. The quota is
                // a runtime Int expression, evaluated before the frame is pushed.
                let rcap = 0;
                let rq = scan_skip(srcs, rp, n);
                if rq < n && srcs[rq] == 40 {
                    st[0] = rq + 1; st[1] = n; st[2] = 0; st[3] = 0; st[12] = ctxi[DLEN];
                    parse_index1(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    st[1] = n;
                    if st[3] != 0 { write("region: bad quota expression\n"); return 4; }
                    let rqty = ps[110000 + st[2] - 1];
                    if rqty != 1 && rqty != 2 { write("region: quota must be Int\n"); return 4; }
                    if expect_char(srcs, st, 41, n) == 0 { write("region: expected )\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 80); // push cap (emit_expr leaves it in rax)
                    rcap = 1;
                }
                // B3-4c: push a runtime region frame {mark, unique owner seq}.
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17013]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[depth]
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 13);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17015]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rcx,[mark]
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rdx,[current]
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 20); emit1(c, cs, 193); // mov [rcx+rax*8],rdx
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17014]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rdx,[next]
                emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 194); emit1(c, cs, 1); // add rdx,1
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17014]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [next],rdx
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 13);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17016]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rcx,[seq]
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 20); emit1(c, cs, 193); // mov [rcx+rax*8],rdx
                // R4.7: save the previous arena end, then apply the hard quota.
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 13);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17041]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rcx,[lim]
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17012]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rdx,[end]
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 20); emit1(c, cs, 193); // mov [rcx+rax*8],rdx
                if rcap == 1 {
                    emit1(c, cs, 88); // pop rax (cap)
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rdx,[current]
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 209); // mov rcx,rdx
                    emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 193); // add rcx,rax
                    emit1(c, cs, 72); emit1(c, cs, 57); emit1(c, cs, 209); // cmp rcx,rdx
                    emit1(c, cs, 15); emit1(c, cs, 141);
                    let rqlo = cs[0]; emit4(c, cs, 0); // jge ok (cap >= 0)
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 209); // mov rcx,rdx
                    patch_jump(c, rqlo, cs[0]);
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17012]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[end]
                    emit1(c, cs, 72); emit1(c, cs, 57); emit1(c, cs, 193); // cmp rcx,rax
                    emit1(c, cs, 15); emit1(c, cs, 142);
                    let rqhi = cs[0]; emit4(c, cs, 0); // jle ok
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 193); // mov rcx,rax
                    patch_jump(c, rqhi, cs[0]);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 13);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17012]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [end],rcx
                }
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17013]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[depth]
                emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 192); emit1(c, cs, 1); // add rax,1
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17013]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [depth],rax
                rname[rd] = rns;
                rlen[rd] = rnl;
                ctxi[RDEPTH] = rd + 1;
                fphase[top] = 1;
                let rblk = sast[noff + 3];
                if sp >= 256 { write("ast: too deep\n"); return 4; }
                fnodes[sp] = rblk; fphase[sp] = 0; fchild[sp] = 0 - 1; fd1[sp] = 0; fd2[sp] = 0; sp = sp + 1;
            } else {
                // B3-4c/R4.7: pop the frame, restore the previous end, rewind the
                // arena to the entry mark and drop stale holes/handles.
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17013]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[depth]
                emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 232); emit1(c, cs, 1); // sub rax,1
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17013]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [depth],rax
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 13);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17041]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rcx,[lim]
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 20); emit1(c, cs, 193); // mov rdx,[rcx+rax*8]
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17012]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [end],rdx
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 13);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17015]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rcx,[mark]
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 20); emit1(c, cs, 193); // mov rdx,[rcx+rax*8]
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [current],rdx
                // R4.6: drop free-list holes above the region mark.
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 214); // mov rsi,rdx (mark)
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17010]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[base]
                emit1(c, cs, 72); emit1(c, cs, 41); emit1(c, cs, 198); // sub rsi,rax
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 61);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17022]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rdi,[table]
                emit1(c, cs, 255); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17025]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // call [purge]
                // R4.7: invalidate handles of allocations above the mark.
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 61);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17040]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rdi,[ht]
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 53);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rsi,[current]
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17010]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[base]
                emit1(c, cs, 72); emit1(c, cs, 41); emit1(c, cs, 198); // sub rsi,rax
                emit1(c, cs, 255); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17031]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // call [hpurge]
                // R4.2: closing a region frame is a reclamation event.
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17021]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[reclaims]
                emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 192); emit1(c, cs, 1); // add rax,1
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17021]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // [reclaims]=rax
                ctxi[RDEPTH] = ctxi[RDEPTH] - 1;
                sp = sp - 1;
            }
        } else if kind == K_BLOCK {
            if fphase[top] == 0 {
                fd2[top] = ctxi[CUR_SEND];
                ctxi[CUR_SEND] = sast[noff + 2];
                fphase[top] = 1;
                fchild[top] = sast[noff + 3];
            }
            if fchild[top] >= 0 {
                let child = fchild[top];
                fchild[top] = sast[257 + child * 6 + 4];
                if sp >= 256 { write("ast: too deep\n"); return 4; }
                fnodes[sp] = child; fphase[sp] = 0; fchild[sp] = 0 - 1; fd1[sp] = 0; fd2[sp] = 0; sp = sp + 1;
            } else {
                ctxi[CUR_SEND] = fd2[top];
                sp = sp - 1;
            }
        } else if kind == K_IF {
            let then = sast[noff + 3];
            if then < 0 { write("ast: if without body\n"); return 4; }
            let cpos = scan_skip(srcs, sast[noff + 1] + 2, n);
            let cend = sast[257 + then * 6 + 1];
            if fphase[top] == 0 {
                st[0] = cpos; st[1] = cend; st[2] = 0; st[3] = 0; st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                st[1] = n;
                if st[3] != 0 { write("ctl: bad if expr\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 133); emit1(c, cs, 192);
                fd1[top] = emit_je(c, cs);
                fd2[top] = 0 - 1;
                fphase[top] = 1;
                if sp >= 256 { write("ast: too deep\n"); return 4; }
                fnodes[sp] = then; fphase[sp] = 0; fchild[sp] = 0 - 1; fd1[sp] = 0; fd2[sp] = 0; sp = sp + 1;
            } else if fphase[top] == 1 {
                let els = sast[257 + then * 6 + 4];
                if els >= 0 {
                    fd2[top] = emit_jmp(c, cs);
                    patch_jump(c, fd1[top], cs[0]);
                    fphase[top] = 2;
                    if sp >= 256 { write("ast: too deep\n"); return 4; }
                    fnodes[sp] = els; fphase[sp] = 0; fchild[sp] = 0 - 1; fd1[sp] = 0; fd2[sp] = 0; sp = sp + 1;
                } else {
                    patch_jump(c, fd1[top], cs[0]);
                    sp = sp - 1;
                }
            } else {
                patch_jump(c, fd2[top], cs[0]);
                sp = sp - 1;
            }
        } else if kind == K_WHILE {
            let body = sast[noff + 3];
            if body < 0 { write("ast: while without body\n"); return 4; }
            let cpos = scan_skip(srcs, sast[noff + 1] + 5, n);
            let cend = sast[257 + body * 6 + 1];
            if fphase[top] == 0 {
                let level = ctxi[CD];
                if level >= 64 { write("ctl: too deep\n"); return 4; }
                let lstart = cs[0];
                cstart[level] = lstart;
                lrd[level] = ctxi[RDEPTH];
                ctxi[CD] = level + 1;
                st[0] = cpos; st[1] = cend; st[2] = 0; st[3] = 0; st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                st[1] = n;
                if st[3] != 0 { write("ctl: bad while expr\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 133); emit1(c, cs, 192);
                fd1[top] = emit_je(c, cs);
                fd2[top] = lstart;
                fphase[top] = 1;
                if sp >= 256 { write("ast: too deep\n"); return 4; }
                fnodes[sp] = body; fphase[sp] = 0; fchild[sp] = 0 - 1; fd1[sp] = 0; fd2[sp] = 0; sp = sp + 1;
            } else {
                let jp = emit_jmp(c, cs);
                patch_jump(c, jp, fd2[top]);
                let end_label = cs[0];
                patch_jump(c, fd1[top], end_label);
                let level = ctxi[CD] - 1;
                let w = 0;
                let k = 0;
                while k < ctxi[NBRK] {
                    if bloop[k] == level {
                        patch_jump(c, bpos[k], end_label);
                    } else {
                        bpos[w] = bpos[k];
                        bloop[w] = bloop[k];
                        w = w + 1;
                    }
                    k = k + 1;
                }
                ctxi[NBRK] = w;
                ctxi[CD] = level;
                sp = sp - 1;
            }
        } else if kind == K_BREAK {
            if ctxi[CD] == 0 { write("ctl: break outside loop\n"); return 4; }
            if ctxi[RDEPTH] > lrd[ctxi[CD] - 1] { write("stage1: E-LS-UNSUPPORTED: break out of a region block is not implemented in B-LS yet\n"); return 4; }
            let jp = emit_jmp(c, cs);
            if ctxi[NBRK] >= 64 { write("ctl: too many breaks\n"); return 4; }
            bpos[ctxi[NBRK]] = jp;
            bloop[ctxi[NBRK]] = ctxi[CD] - 1;
            ctxi[NBRK] = ctxi[NBRK] + 1;
            sp = sp - 1;
        } else if kind == K_CONTINUE {
            if ctxi[CD] == 0 { write("ctl: continue outside loop\n"); return 4; }
            if ctxi[RDEPTH] > lrd[ctxi[CD] - 1] { write("stage1: E-LS-UNSUPPORTED: continue out of a region block is not implemented in B-LS yet\n"); return 4; }
            let jp = emit_jmp(c, cs);
            patch_jump(c, jp, cstart[ctxi[CD] - 1]);
            sp = sp - 1;
        } else {
            ctxi[SPAN_START] = sast[noff + 1];
            ctxi[SPAN_END] = sast[noff + 2];
            let er = emit_stmt_span(mem, ps, n);
            if er != 0 { return er; }
            sp = sp - 1;
        }
    }
    return 0;
}

fn emit_stmt_span(mem: Slice[U8], ps: Slice[Int], n: Int) -> Int {
    let ctxi: Slice[Int] = slice_at(ps, 266336, 2112);
    let st: Slice[Int] = slice_at(ctxi, 0, 16);
    let cs: Slice[Int] = slice_at(ctxi, 16, 16);
    let fname: Slice[Int] = slice_at(ctxi, 416, 128);
    let flabel: Slice[Int] = slice_at(ctxi, 544, 128);
    let fparams: Slice[Int] = slice_at(ctxi, 672, 16);
    let fpelem: Slice[Int] = slice_at(ctxi, 688, 16);
    let fval: Slice[Int] = slice_at(ctxi, 1352, 16);
    let fret: Slice[Int] = slice_at(ctxi, 704, 128);
    let fret_t1: Slice[Int] = slice_at(ctxi, 832, 128);
    let fret_t2: Slice[Int] = slice_at(ctxi, 960, 128);
    let fret_ty: Slice[Int] = slice_at(ctxi, 1088, 128);
    let rname: Slice[Int] = slice_at(ctxi, 352, 64);
    let ck: Slice[Int] = slice_at(ctxi, 32, 64);
    let cje: Slice[Int] = slice_at(ctxi, 96, 64);
    let cstart: Slice[Int] = slice_at(ctxi, 160, 64);
    let cjmp: Slice[Int] = slice_at(ctxi, 1221, 64);
    let bpos: Slice[Int] = slice_at(ctxi, 288, 64);
    let bloop: Slice[Int] = slice_at(ctxi, 224, 64);
    let lrd: Slice[Int] = slice_at(ctxi, 2048, 64);
    let NF = 1216;
    let DLEN = 1217;
    let CD = 1218;
    let NBRK = 1219;
    let HAVE_RET = 1220;
    let SPAN_START = 1285;
    let SPAN_END = 1286;
    let RDEPTH = 1287;
    let CUR_SEND = 1368;
    let srcs: Slice[U8] = slice_at(mem, 0, n);
    let c: Slice[U8] = slice_at(mem, 655360, 1572864);
    let ds: Slice[U8] = slice_at(mem, 2228224, 65536);
    st[0] = ctxi[SPAN_START];
    st[1] = n;
    st[3] = 0;
    while 1 {
        skip(srcs, st, n);
        if st[0] >= ctxi[SPAN_END] { break; }
        if st[0] >= n { write("slice: eof in body\n"); return 4; }
        if srcs[st[0]] == 125 {
            st[0] = st[0] + 1;
            if ctxi[CD] == 0 { break; }
            let kind = ck[ctxi[CD] - 1];
            let finished = 0;
            if kind == 1 {
                skip(srcs, st, n);
                let is_else = st[0] + 4 <= n && srcs[st[0]] == 101 && srcs[st[0] + 1] == 108 && srcs[st[0] + 2] == 115 && srcs[st[0] + 3] == 101;
                if is_else {
                    st[0] = st[0] + 4;
                    skip(srcs, st, n);
                    let is_eif = st[0] + 1 < n && srcs[st[0]] == 105 && srcs[st[0] + 1] == 102;
                    let jp = emit_jmp(c, cs);
                    patch_jump(c, cje[ctxi[CD] - 1], cs[0]);
                    ctxi[CD] = ctxi[CD] - 1;
                    if is_eif {
                        if ctxi[CD] >= 64 { write("slice: too deep\n"); return 4; }
                        ck[ctxi[CD]] = 4; cjmp[ctxi[CD]] = jp; ctxi[CD] = ctxi[CD] + 1;
                    } else {
                        if ctxi[CD] >= 64 { write("slice: too deep\n"); return 4; }
                        ck[ctxi[CD]] = 2; cjmp[ctxi[CD]] = jp; ctxi[CD] = ctxi[CD] + 1;
                        if expect_char(srcs, st, 123, n) == 0 { write("slice: expected {\n"); return 4; }
                    }
                } else {
                    patch_jump(c, cje[ctxi[CD] - 1], cs[0]);
                    ctxi[CD] = ctxi[CD] - 1;
                    finished = 1;
                }
            } else if kind == 2 {
                patch_jump(c, cjmp[ctxi[CD] - 1], cs[0]);
                ctxi[CD] = ctxi[CD] - 1;
                finished = 1;
            } else if kind == 3 {
                let jp = emit_jmp(c, cs);
                patch_jump(c, jp, cstart[ctxi[CD] - 1]);
                patch_jump(c, cje[ctxi[CD] - 1], cs[0]);
                // Patch this loop's breaks, then drop them so later loops
                // at the same depth cannot re-patch stale break sites.
                let k = 0;
                let w = 0;
                while k < ctxi[NBRK] {
                    if bloop[k] == ctxi[CD] - 1 {
                        patch_jump(c, bpos[k], cs[0]);
                    } else {
                        bpos[w] = bpos[k];
                        bloop[w] = bloop[k];
                        w = w + 1;
                    }
                    k = k + 1;
                }
                ctxi[NBRK] = w;
                ctxi[CD] = ctxi[CD] - 1;
            } else if kind == 5 {
                ctxi[CD] = ctxi[CD] - 1;
                continue;
            } else {
                patch_jump(c, cjmp[ctxi[CD] - 1], cs[0]);
                ctxi[CD] = ctxi[CD] - 1;
                finished = 1;
            }
            if finished == 1 {
                while ctxi[CD] > 0 && ck[ctxi[CD] - 1] == 4 {
                    patch_jump(c, cjmp[ctxi[CD] - 1], cs[0]);
                    ctxi[CD] = ctxi[CD] - 1;
                }
            }
            continue;
        }
        if st[0] + 6 <= n && srcs[st[0]] == 66 && srcs[st[0] + 1] == 117 && srcs[st[0] + 2] == 102 && srcs[st[0] + 3] == 102 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 114 && kw_end(srcs, st[0] + 6, n) == 1 {
            write("stage1: E-LS-UNSUPPORTED: Buffer[T] expressions are not implemented in B-LS yet\n");
            return 4;
        }
        if srcs[st[0]] == 114 && st[0] + 6 <= n && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 103 && srcs[st[0] + 3] == 105 && srcs[st[0] + 4] == 111 && srcs[st[0] + 5] == 110 && kw_end(srcs, st[0] + 6, n) == 1 {
            if expect_char(srcs, st, 114, n) == 0 { write("region: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("region: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 103, n) == 0 { write("region: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 105, n) == 0 { write("region: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 111, n) == 0 { write("region: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 110, n) == 0 { write("region: bad keyword\n"); return 4; }
            skip(srcs, st, n);
            let rnm = name_id(srcs, st, ps);
            if st[5] == 0 { write("region: bad name\n"); return 4; }
            if expect_char(srcs, st, 123, n) == 0 { write("region: expected {\n"); return 4; }
            let rk = 0;
            let dup = 0;
            while rk < ctxi[CD] {
                if ck[rk] == 5 && rname[rk] == rnm { dup = 1; break; }
                rk = rk + 1;
            }
            if dup == 1 { write("region: duplicate active region name\n"); return 4; }
            if ctxi[CD] >= 64 { write("region: too deep\n"); return 4; }
            rname[ctxi[CD]] = rnm;
            ck[ctxi[CD]] = 5;
            ctxi[CD] = ctxi[CD] + 1;
            continue;
        }
        if srcs[st[0]] == 99 && st[0] + 8 <= n && srcs[st[0] + 1] == 111 && srcs[st[0] + 2] == 109 && srcs[st[0] + 3] == 112 && srcs[st[0] + 4] == 116 && srcs[st[0] + 5] == 105 && srcs[st[0] + 6] == 109 && srcs[st[0] + 7] == 101 && kw_end(srcs, st[0] + 8, n) == 1 {
            if expect_char(srcs, st, 99, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 111, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 109, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 112, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 116, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 105, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 109, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("comptime: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 123, n) == 0 { write("comptime: expected {\n"); return 4; }
            skip(srcs, st, n);
            if st[0] < n && srcs[st[0]] == 125 {
                st[0] = st[0] + 1;
            } else {
                write("stage1: E-LS-UNSUPPORTED: comptime blocks with non-empty bodies are not implemented in B-LS yet\n");
                return 4;
            }
            continue;
        }
        if srcs[st[0]] == 114 && st[0] + 5 < n && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 116 && srcs[st[0] + 3] == 117 && srcs[st[0] + 4] == 114 && srcs[st[0] + 5] == 110 {
            if expect_char(srcs, st, 114, n) == 0 { write("slice: bad return\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("slice: bad return\n"); return 4; }
            if expect_char(srcs, st, 116, n) == 0 { write("slice: bad return\n"); return 4; }
            if expect_char(srcs, st, 117, n) == 0 { write("slice: bad return\n"); return 4; }
            if expect_char(srcs, st, 114, n) == 0 { write("slice: bad return\n"); return 4; }
            if expect_char(srcs, st, 110, n) == 0 { write("slice: bad return\n"); return 4; }
            if fret_ty[ctxi[NF]] >= 11 && fret_ty[ctxi[NF]] <= 15 {
                            if ctxi[RDEPTH] > 0 { write("stage1: E-LS-UNSUPPORTED: return of a ref inside a region is not implemented in B-LS yet\n"); return 4; }
                skip(srcs, st, n);
                let rr = name_id(srcs, st, ps);
                if st[5] == 0 { write("return: bad ref expression\n"); return 4; }
                let rvi = var_find(ps, rr, ctxi[NF], st[0]);
                if rvi < 0 || (ps[50004 + rvi * 4] & 255) != fret_ty[ctxi[NF]] { write("return: ref type mismatch\n"); return 4; }
                // B5-8: only a reborrow of a `ref` parameter may escape the callee;
                // returning the address of a local slot is a dangling reference.
                let rlv0 = ps[136000 + rvi];
                if rlv0 == 0 || (rlv0 & 1) == 1 {
                    write("stage1: E-LS-REGION-ESCAPE: ");
                    diag_pos(srcs, st[0] - 1, 0);
                    write("cannot return a reference to a local variable\n");
                    write("  fix-it: return a copy of the value, or receive/forward it as a ref parameter (reborrow)\n");
                    return 4;
                }
                if expect_char(srcs, st, 59, n) == 0 { write("return: expected ;\n"); return 4; }
                st[2] = 0;
                push_post(ps, st, 75, rvi);
                set_ty(ps, st, fret_ty[ctxi[NF]]);
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit_ret(c, cs);
                ctxi[HAVE_RET] = 1;
                continue;
            }
            if ctxi[RDEPTH] > 0 {
                // B3-5c: `-> Int` functions unwind their region frames on return.
                if fret_ty[ctxi[NF]] != 1 { write("stage1: E-LS-UNSUPPORTED: return inside a region block is only implemented for -> Int functions\n"); return 4; }
            }
            st[2] = 0;
            st[9] = fret_ty[ctxi[NF]]; st[10] = fret_t1[ctxi[NF]]; st[11] = fret_t2[ctxi[NF]];
            st[12] = ctxi[DLEN];
            parse_expr(srcs, st, ps);
            ctxi[DLEN] = st[12];
            st[9] = 0; st[10] = 0; st[11] = 0;
            if st[3] != 0 { write("slice: bad expr\n"); return 4; }
            if expect_char(srcs, st, 59, n) == 0 { write("slice: expected ;\n"); return 4; }
            cs[1] = st[2];
            emit_expr(c, cs, ps);
            if ps[135743] != ps[135744] {
                // B5-11: save the return value for `result`, assert `ensures`,
                // then restore it (exit 74 on violation).
                emit1(c, cs, 80); // push rax (return value)
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[135746]; cs[2] = cs[2] + 1; emit4(c, cs, 0);
                let esave0 = st[0];
                ps[135745] = 1;
                st[0] = ps[135743]; st[1] = ps[135744]; st[2] = 0; st[3] = 0; st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                ps[135745] = 0;
                st[0] = esave0;
                st[1] = n;
                if st[3] != 0 { write("ensures: bad expression\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 133); emit1(c, cs, 192); // test eax,eax
                emit1(c, cs, 15); emit1(c, cs, 133);
                let eqj = cs[0]; emit4(c, cs, 0);
                emit1(c, cs, ps[262014]); emit4(c, cs, ps[262009]);
                emit1(c, cs, 191); emit4(c, cs, 74);
                emit1(c, cs, ps[262015]); emit1(c, cs, ps[262016]);
                patch_jump(c, eqj, cs[0]);
                emit1(c, cs, 88); // pop rax (restore the return value)
            }
            if ctxi[RDEPTH] > 0 {
                // R4.7: evaluate the return value first, then unwind the frames.
                emit1(c, cs, 80); // push rax (return value)
                let ru = 0;
                while ru < ctxi[RDEPTH] {
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17013]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[depth]
                    emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 232); emit1(c, cs, 1); // sub rax,1
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17013]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [depth],rax
                    emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 13);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17015]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rcx,[mark]
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 20); emit1(c, cs, 193); // mov rdx,[rcx+rax*8]
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [current],rdx
                    // R4.7: restore this frame's previous arena end (hard quota).
                    emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 13);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17041]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rcx,[lim]
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 20); emit1(c, cs, 193); // mov rdx,[rcx+rax*8]
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17012]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [end],rdx
                    // R4.7: invalidate handles above the mark.
                    emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 61);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17040]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rdi,[ht]
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 53);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rsi,[current]
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17010]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[base]
                    emit1(c, cs, 72); emit1(c, cs, 41); emit1(c, cs, 198); // sub rsi,rax
                    emit1(c, cs, 255); emit1(c, cs, 21);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = ps[17031]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // call [hpurge]
                    ru = ru + 1;
                }
                emit1(c, cs, 88); // pop rax
            }
            emit_ret(c, cs);
            ctxi[HAVE_RET] = 1;
        } else if srcs[st[0]] == 105 && st[0] + 1 < n && srcs[st[0] + 1] == 102 && kw_end(srcs, st[0] + 2, n) == 1 {
            if expect_char(srcs, st, 105, n) == 0 { write("ctl: bad if\n"); return 4; }
            if expect_char(srcs, st, 102, n) == 0 { write("ctl: bad if\n"); return 4; }
            st[2] = 0;
            st[12] = ctxi[DLEN];
            parse_expr(srcs, st, ps);
            ctxi[DLEN] = st[12];
            if st[3] != 0 { write("ctl: bad if expr\n"); return 4; }
            if expect_char(srcs, st, 123, n) == 0 { write("ctl: expected {\n"); return 4; }
            cs[1] = st[2];
            emit_expr(c, cs, ps);
            emit1(c, cs, 72); emit1(c, cs, 133); emit1(c, cs, 192);
            let jp = emit_je(c, cs);
            if ctxi[CD] >= 64 { write("ctl: too deep\n"); return 4; }
            ck[ctxi[CD]] = 1; cje[ctxi[CD]] = jp; ctxi[CD] = ctxi[CD] + 1;
        } else if srcs[st[0]] == 119 && st[0] + 1 < n && srcs[st[0] + 1] == 104 && kw_end(srcs, st[0] + 5, n) == 1 {
            if expect_char(srcs, st, 119, n) == 0 { write("ctl: bad while\n"); return 4; }
            if expect_char(srcs, st, 104, n) == 0 { write("ctl: bad while\n"); return 4; }
            if expect_char(srcs, st, 105, n) == 0 { write("ctl: bad while\n"); return 4; }
            if expect_char(srcs, st, 108, n) == 0 { write("ctl: bad while\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("ctl: bad while\n"); return 4; }
            let wstart = cs[0];
            st[2] = 0;
            st[12] = ctxi[DLEN];
            parse_expr(srcs, st, ps);
            ctxi[DLEN] = st[12];
            if st[3] != 0 { write("ctl: bad while expr\n"); return 4; }
            if expect_char(srcs, st, 123, n) == 0 { write("ctl: expected {\n"); return 4; }
            cs[1] = st[2];
            emit_expr(c, cs, ps);
            emit1(c, cs, 72); emit1(c, cs, 133); emit1(c, cs, 192);
            let jp = emit_je(c, cs);
            if ctxi[CD] >= 64 { write("ctl: too deep\n"); return 4; }
            lrd[ctxi[CD]] = ctxi[RDEPTH];
            ck[ctxi[CD]] = 3; cstart[ctxi[CD]] = wstart; cje[ctxi[CD]] = jp; ctxi[CD] = ctxi[CD] + 1;
        } else if srcs[st[0]] == 98 && st[0] + 1 < n && srcs[st[0] + 1] == 114 && kw_end(srcs, st[0] + 5, n) == 1 {
            if expect_char(srcs, st, 98, n) == 0 { write("ctl: bad break\n"); return 4; }
            if expect_char(srcs, st, 114, n) == 0 { write("ctl: bad break\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("ctl: bad break\n"); return 4; }
            if expect_char(srcs, st, 97, n) == 0 { write("ctl: bad break\n"); return 4; }
            if expect_char(srcs, st, 107, n) == 0 { write("ctl: bad break\n"); return 4; }
            if expect_char(srcs, st, 59, n) == 0 { write("ctl: expected ;\n"); return 4; }
            let li = ctxi[CD] - 1;
            while li >= 0 && ck[li] != 3 { li = li - 1; }
            if li < 0 { write("ctl: break outside loop\n"); return 4; }
            if ctxi[RDEPTH] > lrd[li] { write("stage1: E-LS-UNSUPPORTED: break out of a region block is not implemented in B-LS yet\n"); return 4; }
            let jp = emit_jmp(c, cs);
            if ctxi[NBRK] >= 64 { write("ctl: too many breaks\n"); return 4; }
            bpos[ctxi[NBRK]] = jp; bloop[ctxi[NBRK]] = li; ctxi[NBRK] = ctxi[NBRK] + 1;
        } else if srcs[st[0]] == 99 && st[0] + 7 < n && srcs[st[0] + 1] == 111 && srcs[st[0] + 2] == 110 && srcs[st[0] + 3] == 116 && srcs[st[0] + 4] == 105 && srcs[st[0] + 5] == 110 && srcs[st[0] + 6] == 117 && srcs[st[0] + 7] == 101 && kw_end(srcs, st[0] + 8, n) == 1 {
            if expect_char(srcs, st, 99, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 111, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 110, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 116, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 105, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 110, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 117, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("ctl: bad continue\n"); return 4; }
            if expect_char(srcs, st, 59, n) == 0 { write("ctl: expected ;\n"); return 4; }
            let li = ctxi[CD] - 1;
            while li >= 0 && ck[li] != 3 { li = li - 1; }
            if li < 0 { write("ctl: continue outside loop\n"); return 4; }
            if ctxi[RDEPTH] > lrd[li] { write("stage1: E-LS-UNSUPPORTED: continue out of a region block is not implemented in B-LS yet\n"); return 4; }
            let jp = emit_jmp(c, cs);
            patch_jump(c, jp, cstart[li]);
        } else if srcs[st[0]] == 119 && st[0] + 1 < n && srcs[st[0] + 1] == 114 && kw_end(srcs, st[0] + 5, n) == 1 {
            if expect_char(srcs, st, 119, n) == 0 { write("io: bad write\n"); return 4; }
            if expect_char(srcs, st, 114, n) == 0 { write("io: bad write\n"); return 4; }
            if expect_char(srcs, st, 105, n) == 0 { write("io: bad write\n"); return 4; }
            if expect_char(srcs, st, 116, n) == 0 { write("io: bad write\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("io: bad write\n"); return 4; }
            if expect_char(srcs, st, 40, n) == 0 { write("io: expected (\n"); return 4; }
            skip(srcs, st, n);
            if st[0] < n && srcs[st[0]] != 34 {
                let wn = name_id(srcs, st, ps);
                if st[5] == 0 { write("io: bad Str name\n"); return 4; }
                let wsi = str_find(ps, wn, ctxi[NF]);
                if wsi < 0 { write("io: unknown Str\n"); return 4; }
                let woff = ps[15003 + wsi * 4];
                if expect_char(srcs, st, 41, n) == 0 { write("io: expected )\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("io: expected ;\n"); return 4; }
                emit1(c, cs, ps[262014]); emit4(c, cs, ps[262006]);
                emit1(c, cs, 191); emit4(c, cs, 1);
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 53);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = woff;
                cs[2] = cs[2] + 1; emit4(c, cs, 0);
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = woff + 8;
                cs[2] = cs[2] + 1; emit4(c, cs, 0);
                emit1(c, cs, ps[262015]); emit1(c, cs, ps[262016]);
            } else {
            if expect_char(srcs, st, 34, n) == 0 { write("io: expected string\n"); return 4; }
            let soff = st[6];
            let ssz = 0;
            while st[0] < n && srcs[st[0]] != 34 {
                let cc = srcs[st[0]];
                if cc == 92 && st[0] + 1 < n {
                    st[0] = st[0] + 1;
                    cc = srcs[st[0]];
                    if cc == 110 { cc = 10; }
                    else if cc == 116 { cc = 9; }
                }
                ds[st[6]] = cc;
                st[6] = st[6] + 1;
                ssz = ssz + 1;
                st[0] = st[0] + 1;
            }
            if expect_char(srcs, st, 34, n) == 0 { write("io: bad string\n"); return 4; }
            if expect_char(srcs, st, 41, n) == 0 { write("io: expected )\n"); return 4; }
            if expect_char(srcs, st, 59, n) == 0 { write("io: expected ;\n"); return 4; }
            emit1(c, cs, ps[262014]); emit4(c, cs, ps[262006]);
            emit1(c, cs, 191); emit4(c, cs, 1);
            emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 53);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = soff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
            emit1(c, cs, 186); emit4(c, cs, ssz);
            emit1(c, cs, ps[262015]); emit1(c, cs, ps[262016]);
            }
        } else if srcs[st[0]] == 108 && st[0] + 2 < n && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 116 {
            if expect_char(srcs, st, 108, n) == 0 { write("slice: bad let\n"); return 4; }
            if expect_char(srcs, st, 101, n) == 0 { write("slice: bad let\n"); return 4; }
            if expect_char(srcs, st, 116, n) == 0 { write("slice: bad let\n"); return 4; }
            skip(srcs, st, n);
            // B5-10: `let val x: T = ...` binds a frozen (read-only) local.
            let vimm = 0;
            if st[0] + 3 <= n && srcs[st[0]] == 118 && srcs[st[0] + 1] == 97 && srcs[st[0] + 2] == 108 && kw_end(srcs, st[0] + 3, n) == 1 {
                let vp = st[0] + 3;
                while vp < n && (srcs[vp] == 32 || srcs[vp] == 9 || srcs[vp] == 10 || srcs[vp] == 13) { vp = vp + 1; }
                if vp < n && is_ident_byte(srcs[vp]) == 1 {
                    vimm = 1;
                    st[0] = st[0] + 3;
                    skip(srcs, st, n);
                }
            }
            let vnm = name_id(srcs, st, ps);
            if st[5] == 0 { write("slice: bad let name\n"); return 4; }
            skip(srcs, st, n);
            if st[0] >= n || srcs[st[0]] != 58 {
                // untyped let: string literal -> Str; otherwise Int slot.
                if expect_char(srcs, st, 61, n) == 0 { write("struct: expected =\n"); return 4; }
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 34 {
                    let soff = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 24;
                    str_add(ps, vnm, ctxi[NF], soff);
                    let slen = parse_str_lit(srcs, st, ds);
                    if st[3] != 0 { write("str: bad literal\n"); return 4; }
                    let chars = utf8_count(ds, st[7], slen);
                    emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = st[7];
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 184); emit4(c, cs, slen);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff + 8;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 184); emit4(c, cs, chars);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff + 16;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    if expect_char(srcs, st, 59, n) == 0 { write("str: expected ;\n"); return 4; }
                } else {
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("struct: bad let expr\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("struct: expected ;\n"); return 4; }
                let rty = ps[110000 + st[2] - 1];
                let rkind = ty_kind(rty);
                cs[1] = st[2];
                if rkind >= 120 || (rkind >= 30 && rkind < 100) {
                    // R2.6-A: a generic struct value return (120+ii).
                    // R2.6-F: a plain B7 struct value return (30+si) uses the
                    // same ABI.  The callee leaves the struct's address in rax
                    // (sv base); copy its fields into a fresh receiver sv so
                    // `g.x` resolves and the value is not clobbered later.
                    let gsz = 0;
                    let gsidx = 0;
                    if rkind >= 120 {
                        gsz = inst_nvariants(ps, rty - 120) * 8;
                        gsidx = 70 + (rty - 120);
                    } else {
                        gsz = st_size(ps, rty - 30);
                        gsidx = rty - 30;
                    }
                    let groff = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + gsz;
                    // Inline sv_add to avoid self-compile codegen bug (5-slot call).
                    let sv_packed = groff | (ctxi[CUR_SEND] << 31);
                    let sv_c = ps[6400];
                    ps[6401 + sv_c * 4] = vnm;
                    ps[6402 + sv_c * 4] = ctxi[NF];
                    ps[6403 + sv_c * 4] = sv_packed;
                    ps[6404 + sv_c * 4] = gsidx;
                    ps[6400] = sv_c + 1;
                    emit_expr(c, cs, ps);   // call; rax = return address
                    // copy gsz/8 fields from [rax + w8] to [groff + w8]
                    let w8 = 0;
                    while w8 < gsz / 8 {
                        emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 72); emit1(c, cs, w8 * 8);   // mov rcx,[rax+disp8]
                        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 13);
                        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = groff + w8 * 8; cs[2] = cs[2] + 1; emit4(c, cs, 0);
                        w8 = w8 + 1;
                    }
                } else if rkind == 8 {
                    let off = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 8;
                    let vii = ty_t1(rty);
                    opt_add(ps, vnm, ctxi[NF], 8 | (vii << 8), off);
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = off;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                } else if rkind == 6 || rkind == 7 {
                    let off = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 8;
                    if rkind == 6 { opt_add(ps, vnm, ctxi[NF], 1 | (ty_t1(rty) << 8), off); }
                    else { opt_add(ps, vnm, ctxi[NF], 2 | (ty_t1(rty) << 8) | (ty_t2(rty) << 16), off); }
                    emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                } else if rkind == 3 {
                    let off = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 24;
                    str_add(ps, vnm, ctxi[NF], off);
                    emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off + 16;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                    emit1(c, cs, 88);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off + 8;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                    emit1(c, cs, 88);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                } else if rkind == 4 || rkind == 5 {
                    let off = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 16;
                    let elem = 8;
                    if rkind == 4 { elem = 1; }
                    add_sl(ps, vnm, off | (elem << 31) | (ctxi[NF] << 35));
                    emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off + 8;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                    emit1(c, cs, 88);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                } else {
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    let vact = var_find(ps, vnm, ctxi[NF], st[0]);
                    let voff = 0;
                    if vact >= 0 {
                        voff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 8;
                    } else {
                        let vi0 = var_find_any(ps, vnm, ctxi[NF]);
                        if vi0 >= 0 { voff = ps[50003 + vi0 * 4]; }
                        else { voff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 8; }
                    }
                    let vi = var_add(ps, vnm, ctxi[NF], voff, var_span(st[0], ctxi[CUR_SEND], vimm));
                    if rty >= 100 && rty < 108 { var_set_ty(ps, vi, rty); }
                    else { var_set_ty(ps, vi, 1); }
                    ps[cs[3] + cs[2] * 2 + 1] = voff;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                }
                }
            } else {
            if expect_char(srcs, st, 58, n) == 0 { write("slice: expected :\n"); return 4; }
            skip(srcs, st, n);
            if st[0] + 3 <= n && srcs[st[0]] == 67 && srcs[st[0] + 1] == 97 && srcs[st[0] + 2] == 112 && kw_end(srcs, st[0] + 3, n) == 1 {
                // B5-10: `let c: Cap[Alloc] = 0;` - a static capability token
                // (8-byte placeholder; only `0` is accepted as initializer).
                if expect_char(srcs, st, 67, n) == 0 { write("cap: expected Cap\n"); return 4; }
                if expect_char(srcs, st, 97, n) == 0 { write("cap: expected Cap\n"); return 4; }
                if expect_char(srcs, st, 112, n) == 0 { write("cap: expected Cap\n"); return 4; }
                skip(srcs, st, n);
                if expect_char(srcs, st, 91, n) == 0 { write("cap: expected [\n"); return 4; }
                skip(srcs, st, n);
                let cstart = st[0];
                let cnm = name_id(srcs, st, ps);
                if st[5] == 0 { write("cap: bad capability name\n"); return 4; }
                let cbit = eff_bit(srcs, cstart, st[0] - cstart);
                if cbit <= 0 { write("cap: unknown capability\n"); return 4; }
                if expect_char(srcs, st, 93, n) == 0 { write("cap: expected ]\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("cap: expected =\n"); return 4; }
                skip(srcs, st, n);
                if st[0] >= n || srcs[st[0]] != 48 { write("cap: token initializer must be 0\n"); return 4; }
                st[0] = st[0] + 1;
                if expect_char(srcs, st, 59, n) == 0 { write("cap: expected ;\n"); return 4; }
                let coff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 8;
                emit1(c, cs, 72); emit1(c, cs, 49); emit1(c, cs, 192); // xor rax,rax
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = coff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                let cvi = var_add(ps, vnm, ctxi[NF], coff, var_span(st[0], ctxi[CUR_SEND], 0));
                var_set_ty(ps, cvi, 1);
            } else if st[0] + 3 <= n && srcs[st[0]] == 114 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 102 && kw_end(srcs, st[0] + 3, n) == 1 {
                // B5-6: `let r: ref[T] = x;` / `= f(...)` (T = Int/Str/Slice/Buffer).
                let rt = parse_ref_ty(srcs, st, n);
                if rt == 0 { write("let: bad ref type\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("let: expected =\n"); return 4; }
                skip(srcs, st, n);
                let save = st[0];
                let rn = name_id(srcs, st, ps);
                let iscall = 0;
                if st[0] < n && srcs[st[0]] == 40 { iscall = 1; }
                let voff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 8;
                let rai = arr_find(ps, rn, ctxi[NF]);
                let relem = 0;
                if rai >= 0 {
                    relem = (ps[4098 + rai * 3] >> 31) & 15;
                }
                if st[0] < n && srcs[st[0]] == 91 && rai >= 0 {
                    if relem >= 11 {
                        // B5-9: `let q: ref[T] = a[i]` on Array[ref[T]] loads the
                        // stored pointer; its lifetime is bounded by the array.
                        if relem != rt { write("let: ref element type mismatch\n"); return 4; }
                        st[0] = st[0] + 1;
                        st[2] = 0;
                        parse_index(srcs, st, ps);
                        if st[3] != 0 { write("let: bad ref index\n"); return 4; }
                        if expect_char(srcs, st, 93, n) == 0 { write("let: expected ]\n"); return 4; }
                        if expect_char(srcs, st, 59, n) == 0 { write("let: expected ;\n"); return 4; }
                        push_post(ps, st, 10, rai);
                        set_ty(ps, st, rt);
                        cs[1] = st[2];
                        emit_expr(c, cs, ps);
                        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = voff; cs[2] = cs[2] + 1; emit4(c, cs, 0);
                        st[2] = 0;
                        let rvie = var_add(ps, vnm, ctxi[NF], voff, var_span(st[0], ctxi[CUR_SEND], 0));
                        var_set_ty(ps, rvie, rt);
                        if rvie < 4000 { ps[136000 + rvie] = (ps[4099 + rai * 3] << 1) | 1; }
                        continue;
                    }
                }
                if st[0] < n && srcs[st[0]] == 91 && rt == 11 && rai >= 0 {
                    if relem != 8 { write("let: ref array element must be Int\n"); return 4; }
                    st[0] = st[0] + 1;
                    st[2] = 0;
                    parse_index(srcs, st, ps);
                    if st[3] != 0 { write("let: bad ref index\n"); return 4; }
                    if expect_char(srcs, st, 93, n) == 0 { write("let: expected ]\n"); return 4; }
                    if expect_char(srcs, st, 59, n) == 0 { write("let: expected ;\n"); return 4; }
                    push_post(ps, st, 86, rai);
                    set_ty(ps, st, rt);
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = voff; cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    st[2] = 0;
                    let rvi3 = var_add(ps, vnm, ctxi[NF], voff, var_span(st[0], ctxi[CUR_SEND], 0));
                    var_set_ty(ps, rvi3, rt);
                    // B5-8: element address of a local array; the current block end
                    // is a sound lower bound for the array's lifetime.
                    if rvi3 < 4000 { ps[136000 + rvi3] = (ctxi[CUR_SEND] << 1) | 1; }
                    continue;
                }
                let rlv = 1;
                if iscall == 1 || (st[0] < n && srcs[st[0]] != 59) || st[0] >= n {
                    st[0] = save;
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("let: bad ref expr\n"); return 4; }
                    let rty = ps[110000 + st[2] - 1];
                    if rty != rt { write("let: ref type mismatch\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    rlv = ps[135802];
                } else {
                    st[0] = save;
                    let rn2 = name_id(srcs, st, ps);
                    let rvi = var_find(ps, rn2, ctxi[NF], st[0]);
                    if rvi < 0 {
                        if rt == 12 {
                            let si = str_find(ps, rn2, ctxi[NF]);
                            if si < 0 { write("let: unknown ref source\n"); return 4; }
                            push_post(ps, st, 81, si);
                            set_ty(ps, st, rt);
                        } else if rt == 13 || rt == 14 {
                            let si = sl_find(ps, rn2, ctxi[NF]);
                            if si < 0 { write("let: unknown ref source\n"); return 4; }
                            let se = (ps[66402 + si * 2] >> 31) & 15;
                            if rt == 13 && se != 1 { write("let: ref type mismatch\n"); return 4; }
                            if rt == 14 && se != 8 { write("let: ref type mismatch\n"); return 4; }
                            push_post(ps, st, 82, si);
                            set_ty(ps, st, rt);
                        } else { write("let: unknown ref source\n"); return 4; }
                        // B5-8: Str/Slice local slot; the current block end is a
                        // sound lower bound for its declaration scope end.
                        rlv = (ctxi[CUR_SEND] << 1) | 1;
                    } else {
                        let rvt = ps[50004 + rvi * 4] & 255;
                        if rvt == rt {
                            push_post(ps, st, 75, rvi);
                            set_ty(ps, st, rt);
                            // Reborrow: inherit the tracked lifetime of the source.
                            rlv = ps[136000 + rvi];
                        } else {
                            let base = 1;
                            if rt == 12 { base = 3; }
                            else if rt == 13 { base = 4; }
                            else if rt == 14 { base = 5; }
                            else if rt == 15 { base = 9; }
                            if rvt != base { write("let: ref type mismatch\n"); return 4; }
                            if rt == 12 { push_post(ps, st, 81, rvi); }
                            else if rt == 13 || rt == 14 { push_post(ps, st, 82, rvi); }
                            else { push_post(ps, st, 74, rvi); }
                            set_ty(ps, st, rt);
                            rlv = (((ps[50004 + rvi * 4] >> 30) & 1048575) << 1) | 1;
                        }
                    }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                }
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = voff; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov [voff],rax
                st[2] = 0;
                let rvi2 = var_add(ps, vnm, ctxi[NF], voff, var_span(st[0], ctxi[CUR_SEND], 0));
                var_set_ty(ps, rvi2, rt);
                if rvi2 < 4000 { ps[136000 + rvi2] = rlv; }
                if expect_char(srcs, st, 59, n) == 0 { write("let: expected ;\n"); return 4; }
            } else if st[0] + 6 <= n && srcs[st[0]] == 66 && srcs[st[0] + 1] == 117 && srcs[st[0] + 2] == 102 && srcs[st[0] + 3] == 102 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 114 && kw_end(srcs, st[0] + 6, n) == 1 {
                // B3-2b: Buffer[Int] let, initializer is Buffer.new[Int](cap, rgn).
                if expect_char(srcs, st, 66, n) == 0 { write("let: expected Buffer\n"); return 4; }
                if expect_char(srcs, st, 117, n) == 0 { write("let: expected Buffer\n"); return 4; }
                if expect_char(srcs, st, 102, n) == 0 { write("let: expected Buffer\n"); return 4; }
                if expect_char(srcs, st, 102, n) == 0 { write("let: expected Buffer\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("let: expected Buffer\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("let: expected Buffer\n"); return 4; }
                if expect_char(srcs, st, 91, n) == 0 { write("let: expected [\n"); return 4; }
                if expect_char(srcs, st, 73, n) == 0 { write("let: expected Int\n"); return 4; }
                if expect_char(srcs, st, 110, n) == 0 { write("let: expected Int\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("let: expected Int\n"); return 4; }
                if expect_char(srcs, st, 93, n) == 0 { write("let: expected ]\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("let: expected =\n"); return 4; }
                let voff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 8;
                let vi = var_add(ps, vnm, ctxi[NF], voff, var_span(st[0], ctxi[CUR_SEND], 0));
                var_set_ty(ps, vi, 9);
                st[2] = 0;
                st[12] = ctxi[DLEN];
                st[13] = 1;
                parse_expr(srcs, st, ps);
                st[13] = 0;
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("let: bad Buffer expr\n"); return 4; }
                let rty = ps[110000 + st[2] - 1];
                if rty != 9 { write("stage1: E-LS-UNSUPPORTED: Buffer[Int] initializer must be Buffer.new\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = voff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                if expect_char(srcs, st, 59, n) == 0 { write("let: expected ;\n"); return 4; }
            } else if st[0] + 6 <= n && srcs[st[0]] == 79 && srcs[st[0] + 1] == 112 && srcs[st[0] + 2] == 116 && srcs[st[0] + 3] == 105 && srcs[st[0] + 4] == 111 && srcs[st[0] + 5] == 110 && kw_end(srcs, st[0] + 6, n) == 1 {

                if expect_char(srcs, st, 79, n) == 0 { write("let: expected Option\n"); return 4; }
                if expect_char(srcs, st, 112, n) == 0 { write("let: expected Option\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("let: expected Option\n"); return 4; }
                if expect_char(srcs, st, 105, n) == 0 { write("let: expected Option\n"); return 4; }
                if expect_char(srcs, st, 111, n) == 0 { write("let: expected Option\n"); return 4; }
                if expect_char(srcs, st, 110, n) == 0 { write("let: expected Option\n"); return 4; }
                if expect_char(srcs, st, 91, n) == 0 { write("let: expected [\n"); return 4; }
                let t1 = parse_ty(srcs, st, ps);
                if st[3] != 0 || t1 == 0 { write("let: bad Option type\n"); return 4; }
                if expect_char(srcs, st, 93, n) == 0 { write("let: expected ]\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("let: expected =\n"); return 4; }
                let voff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 8;
                opt_add(ps, vnm, ctxi[NF], 1 | (t1 << 8), voff);
                st[9] = mk_opt_ty(t1); st[10] = t1; st[11] = 0;
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("let: bad Option expr\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = voff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                st[9] = 0; st[10] = 0; st[11] = 0;
                if expect_char(srcs, st, 59, n) == 0 { write("let: expected ;\n"); return 4; }
            } else if st[0] + 6 <= n && srcs[st[0]] == 82 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 115 && srcs[st[0] + 3] == 117 && srcs[st[0] + 4] == 108 && srcs[st[0] + 5] == 116 && kw_end(srcs, st[0] + 6, n) == 1 {
                if expect_char(srcs, st, 82, n) == 0 { write("let: expected Result\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("let: expected Result\n"); return 4; }
                if expect_char(srcs, st, 115, n) == 0 { write("let: expected Result\n"); return 4; }
                if expect_char(srcs, st, 117, n) == 0 { write("let: expected Result\n"); return 4; }
                if expect_char(srcs, st, 108, n) == 0 { write("let: expected Result\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("let: expected Result\n"); return 4; }
                if expect_char(srcs, st, 91, n) == 0 { write("let: expected [\n"); return 4; }
                let t1 = parse_ty(srcs, st, ps);
                if st[3] != 0 || t1 == 0 { write("let: bad Result type\n"); return 4; }
                if expect_char(srcs, st, 44, n) == 0 { write("let: expected ,\n"); return 4; }
                let t2 = parse_ty(srcs, st, ps);
                if st[3] != 0 || t2 == 0 { write("let: bad Result type\n"); return 4; }
                if expect_char(srcs, st, 93, n) == 0 { write("let: expected ]\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("let: expected =\n"); return 4; }
                let voff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 8;
                opt_add(ps, vnm, ctxi[NF], 2 | (t1 << 8) | (t2 << 16), voff);
                st[9] = mk_res_ty(t1, t2); st[10] = t1; st[11] = t2;
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("let: bad Result expr\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = voff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                st[9] = 0; st[10] = 0; st[11] = 0;
                if expect_char(srcs, st, 59, n) == 0 { write("let: expected ;\n"); return 4; }
            } else if st[0] + 3 <= n && srcs[st[0]] == 83 && srcs[st[0] + 1] == 116 && srcs[st[0] + 2] == 114 && kw_end(srcs, st[0] + 3, n) == 1 {
                if expect_char(srcs, st, 83, n) == 0 { write("str: expected Str\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("str: expected Str\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("str: expected Str\n"); return 4; }
                let soff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 24;
                str_add(ps, vnm, ctxi[NF], soff);
                if expect_char(srcs, st, 61, n) == 0 { write("str: expected =\n"); return 4; }
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 34 {
                    let slen = parse_str_lit(srcs, st, ds);
                    if st[3] != 0 { write("str: bad literal\n"); return 4; }
                    let chars = utf8_count(ds, st[7], slen);
                    emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = st[7];
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 184); emit4(c, cs, slen);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff + 8;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 184); emit4(c, cs, chars);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff + 16;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                } else {
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("str: bad let expr\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff + 16;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 88);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff + 8;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 88);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                }
                if expect_char(srcs, st, 59, n) == 0 { write("str: expected ;\n"); return 4; }
            } else if st[0] < n && srcs[st[0]] == 65 {
                if expect_char(srcs, st, 65, n) == 0 { write("slice: expected Array\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("slice: expected Array\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("slice: expected Array\n"); return 4; }
                if expect_char(srcs, st, 97, n) == 0 { write("slice: expected Array\n"); return 4; }
                if expect_char(srcs, st, 121, n) == 0 { write("slice: expected Array\n"); return 4; }
                if expect_char(srcs, st, 91, n) == 0 { write("slice: expected [\n"); return 4; }
                skip(srcs, st, n);
                if st[0] + 6 <= n && srcs[st[0]] == 66 && srcs[st[0] + 1] == 117 && srcs[st[0] + 2] == 102 && srcs[st[0] + 3] == 102 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 114 && kw_end(srcs, st[0] + 6, n) == 1 {
                    write("stage1: E-LS-UNSUPPORTED: Buffer[T] type is not implemented in B-LS yet\n");
                    return 4;
                }
                let elem = 0;
                if st[0] < n && srcs[st[0]] == 85 {
                    if expect_char(srcs, st, 85, n) == 0 { write("slice: expected U8\n"); return 4; }
                    if expect_char(srcs, st, 56, n) == 0 { write("slice: expected U8\n"); return 4; }
                    elem = 1;
                } else if st[0] + 3 <= n && srcs[st[0]] == 114 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 102 && kw_end(srcs, st[0] + 3, n) == 1 {
                    // B5-9: Array[ref[T], N] stores 8-byte pointers.
                    elem = parse_ref_ty(srcs, st, n);
                    if elem == 0 { write("slice: bad ref element type\n"); return 4; }
                } else {
                    if expect_char(srcs, st, 73, n) == 0 { write("slice: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 110, n) == 0 { write("slice: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 116, n) == 0 { write("slice: expected Int\n"); return 4; }
                    elem = 8;
                }
                if expect_char(srcs, st, 44, n) == 0 { write("slice: expected ,\n"); return 4; }
                skip(srcs, st, n);
                let cnt = 0;
                while st[0] < n && srcs[st[0]] >= 48 && srcs[st[0]] <= 57 {
                    cnt = cnt * 10 + (srcs[st[0]] - 48);
                    st[0] = st[0] + 1;
                }
                if expect_char(srcs, st, 93, n) == 0 { write("slice: expected ]\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("slice: expected =\n"); return 4; }
                if expect_char(srcs, st, 65, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 97, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 121, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 46, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 122, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 111, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 100, n) == 0 { write("slice: expected Array.zeroed\n"); return 4; }
                if expect_char(srcs, st, 40, n) == 0 { write("slice: expected (\n"); return 4; }
                if expect_char(srcs, st, 41, n) == 0 { write("slice: expected )\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("slice: expected ;\n"); return 4; }
                let aoff = ctxi[DLEN];
                if elem >= 11 { ctxi[DLEN] = ctxi[DLEN] + 8 * cnt; }
                else { ctxi[DLEN] = ctxi[DLEN] + elem * cnt; }
                add_arr(ps, vnm, aoff | (elem << 31) | (ctxi[NF] << 35) | (cnt << 42), ctxi[CUR_SEND]);
            } else if st[0] + 5 <= n && srcs[st[0]] == 83 && srcs[st[0] + 1] == 108 && srcs[st[0] + 2] == 105 && srcs[st[0] + 3] == 99 && srcs[st[0] + 4] == 101 && kw_end(srcs, st[0] + 5, n) == 1 {
                if expect_char(srcs, st, 83, n) == 0 { write("slice: expected Slice\n"); return 4; }
                if expect_char(srcs, st, 108, n) == 0 { write("slice: expected Slice\n"); return 4; }
                if expect_char(srcs, st, 105, n) == 0 { write("slice: expected Slice\n"); return 4; }
                if expect_char(srcs, st, 99, n) == 0 { write("slice: expected Slice\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("slice: expected Slice\n"); return 4; }
                if expect_char(srcs, st, 91, n) == 0 { write("slice: expected [\n"); return 4; }
                skip(srcs, st, n);
                if st[0] + 6 <= n && srcs[st[0]] == 66 && srcs[st[0] + 1] == 117 && srcs[st[0] + 2] == 102 && srcs[st[0] + 3] == 102 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 114 && kw_end(srcs, st[0] + 6, n) == 1 {
                    write("stage1: E-LS-UNSUPPORTED: Buffer[T] type is not implemented in B-LS yet\n");
                    return 4;
                }
                let elem = 0;
                if st[0] < n && srcs[st[0]] == 85 {
                    if expect_char(srcs, st, 85, n) == 0 { write("slice: expected U8\n"); return 4; }
                    if expect_char(srcs, st, 56, n) == 0 { write("slice: expected U8\n"); return 4; }
                    elem = 1;
                } else {
                    if expect_char(srcs, st, 73, n) == 0 { write("slice: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 110, n) == 0 { write("slice: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 116, n) == 0 { write("slice: expected Int\n"); return 4; }
                    elem = 8;
                }
                if expect_char(srcs, st, 93, n) == 0 { write("slice: expected ]\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("slice: expected =\n"); return 4; }
                skip(srcs, st, n);
                if st[0] + 7 < n && srcs[st[0]] == 115 && srcs[st[0] + 1] == 108 && srcs[st[0] + 2] == 105 && srcs[st[0] + 3] == 99 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 95 && srcs[st[0] + 6] == 97 && srcs[st[0] + 7] == 116 {
                // slice_at(src, off, len): sub-view; off is in elements.
                if expect_char(srcs, st, 115, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 108, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 105, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 99, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 95, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 97, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("slice_at: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 40, n) == 0 { write("slice_at: expected (\n"); return 4; }
                skip(srcs, st, n);
                let snm = name_id(srcs, st, ps);
                if st[5] == 0 { write("slice_at: bad source name\n"); return 4; }
                let sbase = 0;
                let ssi = sl_find(ps, snm, ctxi[NF]);
                if ssi >= 0 {
                    let smeta = ps[66402 + ssi * 2];
                    let selem = (smeta >> 31) & 15;
                    if selem != elem { write("slice_at: element size mismatch\n"); return 4; }
                    sbase = smeta & 2147483647;
                } else {
                    let svi = str_find(ps, snm, ctxi[NF]);
                    if svi < 0 { write("slice_at: source is not a Slice or Str\n"); return 4; }
                    if elem != 1 { write("slice_at: Str source needs Slice[U8]\n"); return 4; }
                    sbase = ps[15003 + svi * 4];
                }
                if expect_char(srcs, st, 44, n) == 0 { write("slice_at: expected ,\n"); return 4; }
                let soff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 16;
                add_sl(ps, vnm, soff | (elem << 31) | (ctxi[NF] << 35));
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("slice_at: bad offset\n"); return 4; }
                if expect_char(srcs, st, 44, n) == 0 { write("slice_at: expected ,\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                if elem == 8 {
                    emit1(c, cs, 72); emit1(c, cs, 193); emit1(c, cs, 224); emit1(c, cs, 3);
                }
                emit1(c, cs, 80); // push rax (off bytes)
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21); // mov rdx,[rip+src base]
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = sbase;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                emit1(c, cs, 88); // pop rax
                emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 208); // add rax,rdx
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = soff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("slice_at: bad length\n"); return 4; }
                if expect_char(srcs, st, 41, n) == 0 { write("slice_at: expected )\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("slice_at: expected ;\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = soff + 8;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                } else if st[0] + 4 < n && srcs[st[0]] == 115 && srcs[st[0] + 1] == 108 && srcs[st[0] + 2] == 105 && srcs[st[0] + 3] == 99 && srcs[st[0] + 4] == 101 {
                if expect_char(srcs, st, 115, n) == 0 { write("slice: expected slice\n"); return 4; }
                if expect_char(srcs, st, 108, n) == 0 { write("slice: expected slice\n"); return 4; }
                if expect_char(srcs, st, 105, n) == 0 { write("slice: expected slice\n"); return 4; }
                if expect_char(srcs, st, 99, n) == 0 { write("slice: expected slice\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("slice: expected slice\n"); return 4; }
                if expect_char(srcs, st, 40, n) == 0 { write("slice: expected (\n"); return 4; }
                skip(srcs, st, n);
                let anm = name_id(srcs, st, ps);
                if st[5] == 0 { write("slice: bad array name\n"); return 4; }
                if expect_char(srcs, st, 44, n) == 0 { write("slice: expected ,\n"); return 4; }
                let ai = arr_find(ps, anm, ctxi[NF]);
                if ai < 0 { write("slice: unknown array\n"); return 4; }
                let ameta = ps[4098 + ai * 3];
                if ((ameta >> 31) & 15) >= 11 {
                    write("stage1: E-LS-UNSUPPORTED: Slice of ref elements is not implemented in B-LS yet\n");
                    return 4;
                }
                let aoff = ameta & 2147483647;
                let soff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 16;
                add_sl(ps, vnm, soff | (elem << 31) | (ctxi[NF] << 35));
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("slice: bad slice start\n"); return 4; }
                if expect_char(srcs, st, 44, n) == 0 { write("slice: expected ,\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 80); // start
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = aoff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                emit1(c, cs, 88); // start -> rax
                emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 208); // add rax,rdx
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = soff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("slice: bad slice len\n"); return 4; }
                if expect_char(srcs, st, 41, n) == 0 { write("slice: expected )\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("slice: expected ;\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = soff + 8;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                } else {
                    let soff = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 16;
                    add_sl(ps, vnm, soff | (elem << 31) | (ctxi[NF] << 35));
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("slice: bad slice expr\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff + 8;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                    emit1(c, cs, 88);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                    if expect_char(srcs, st, 59, n) == 0 { write("slice: expected ;\n"); return 4; }
                }
                } else {
                st[1] = n;
                let save_pos = st[0];
                let ud = parse_user_desc(srcs, st, ps);
                if ud > 0 {
                    if expect_char(srcs, st, 61, n) == 0 { write("let: expected =\n"); return 4; }
                    let voff = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 8;
                    let vii = ty_t1(ud);
                    opt_add(ps, vnm, ctxi[NF], 8 | (vii << 8), voff);
                    st[9] = ud; st[10] = 0; st[11] = 0;
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("let: bad generic expr\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = voff;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                    st[9] = 0; st[10] = 0; st[11] = 0;
                    if expect_char(srcs, st, 59, n) == 0 { write("let: expected ;\n"); return 4; }
                } else {
                    st[0] = save_pos;
                let tnm = name_id(srcs, st, ps);
                if st[5] == 0 { write("struct: bad type\n"); return 4; }
                let si = st_find(ps, tnm);
                // R2.2: generic structs reuse the tmpl table with nparams bit 7
                // set; test that bit BEFORE the plain `st` row (scan_funcs
                // pre-registers every struct name there, generic or not).
                let sti = tmpl_find(ps, tnm);
                let is_sgen = 0;
                if sti >= 0 {
                    if (ps[123001 + sti * 12 + 1] & 128) != 0 { is_sgen = 1; }
                }
                if is_sgen == 1 {
                // R2.2: generic struct instance `let p: S[Int, Str];`.
                skip(srcs, st, n);
                if st[0] >= n || srcs[st[0]] != 91 { write("struct: expected [\n"); return 4; }
                st[0] = st[0] + 1;
                let it1 = parse_ty(srcs, st, ps);
                if st[3] != 0 || it1 == 0 { write("struct: bad generic type\n"); return 4; }
                let it2 = 0;
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 44 {
                    st[0] = st[0] + 1;
                    it2 = parse_ty(srcs, st, ps);
                    if st[3] != 0 || it2 == 0 { write("struct: bad generic type\n"); return 4; }
                }
                if expect_char(srcs, st, 93, n) == 0 { write("struct: expected ]\n"); return 4; }
                let gi = tmpl_find(ps, tnm);
                let ii = mk_inst(ps, gi, it1, it2);
                if ii < 0 { write("struct: bad instance\n"); return 4; }
                let gsz = inst_nvariants(ps, ii) * 8;
                let soff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + gsz;
                // Inline sv_add to avoid self-compile codegen bug (5-slot call).
                let sv_packed = soff | (ctxi[CUR_SEND] << 31);
                let sv_c = ps[6400];
                ps[6401 + sv_c * 4] = vnm;
                ps[6402 + sv_c * 4] = ctxi[NF];
                ps[6403 + sv_c * 4] = sv_packed;
                ps[6404 + sv_c * 4] = 70 + ii;
                ps[6400] = sv_c + 1;
                if expect_char(srcs, st, 59, n) == 0 { write("struct: expected ;\n"); return 4; }
            } else if si >= 0 {
                let sz = st_size(ps, si);
                let soff = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + sz;
                // Inline sv_add to avoid self-compile codegen bug (5-slot call).
                let sv_packed = soff | (ctxi[CUR_SEND] << 31);
                let sv_c = ps[6400];
                ps[6401 + sv_c * 4] = vnm;
                ps[6402 + sv_c * 4] = ctxi[NF];
                ps[6403 + sv_c * 4] = sv_packed;
                ps[6404 + sv_c * 4] = si;
                ps[6400] = sv_c + 1;
                if expect_char(srcs, st, 59, n) == 0 { write("struct: expected ;\n"); return 4; }
            } else {
                write("struct: unknown type\n");
                return 4;
            }
            }
                }
            }
        } else if srcs[st[0]] == 109 && st[0] + 4 < n && srcs[st[0] + 1] == 97 && srcs[st[0] + 2] == 116 && srcs[st[0] + 3] == 99 && srcs[st[0] + 4] == 104 {
            // match (tag + optional Int payload binding); each arm is
            // `Variant [ (name) ] => { return expr; }`.
            if expect_char(srcs, st, 109, n) == 0 { write("match: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 97, n) == 0 { write("match: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 116, n) == 0 { write("match: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 99, n) == 0 { write("match: bad keyword\n"); return 4; }
            if expect_char(srcs, st, 104, n) == 0 { write("match: bad keyword\n"); return 4; }
            skip(srcs, st, n);
            let mnm = name_id(srcs, st, ps);
            if st[5] == 0 { write("match: bad subject\n"); return 4; }
            let ovi = opt_find(ps, mnm, ctxi[NF]);
            if ovi >= 0 {
                let obase = 90001 + ovi * 6;
                let ometa = ps[obase + 2];
                let okind = ometa & 255;
                let ot1 = (ometa >> 8) & 255;
                let ot2 = (ometa >> 16) & 255;
                let moff = ps[obase + 5];
                if expect_char(srcs, st, 123, n) == 0 { write("match: expected {\n"); return 4; }
                while 1 {
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 125 { break; }
                    let enm = name_id(srcs, st, ps);
                    if st[5] == 0 { write("match: bad type\n"); return 4; }
                    if expect_char(srcs, st, 46, n) == 0 { write("match: expected .\n"); return 4; }
                    let vn = name_id(srcs, st, ps);
                    if st[5] == 0 { write("match: bad variant\n"); return 4; }
                    let tag = 0 - 1;
                    let ty = 0;
                    if okind == 8 {
                        let ii = (ometa >> 8) & 255;
                        let ti = inst_tmpl(ps, ii);
                        if enm != tmpl_name(ps, ti) { write("match: generic type mismatch\n"); return 4; }
                        let vk = inst_var_find(ps, ii, vn);
                        if vk < 0 { write("match: unknown generic variant\n"); return 4; }
                        tag = vk;
                        ty = inst_var_pty(ps, ii, vk);
                    } else if okind == 1 && enm == ps[17002] {
                        if vn == ps[17004] { tag = 0; ty = ot1; }
                        else if vn == ps[17005] { tag = 1; ty = 0; }
                        else { write("match: bad Option variant\n"); return 4; }
                    } else if okind == 2 && enm == ps[17003] {
                        if vn == ps[17006] { tag = 0; ty = ot1; }
                        else if vn == ps[17007] { tag = 1; ty = ot2; }
                        else { write("match: bad Result variant\n"); return 4; }
                    } else { write("match: type mismatch\n"); return 4; }
                    skip(srcs, st, n);
                    let hasbind = 0;
                    let bty = 0;
                    let boff = 0;
                    if st[0] < n && srcs[st[0]] == 40 {
                        if ty == 0 { write("match: unexpected binding\n"); return 4; }
                        st[0] = st[0] + 1;
                        skip(srcs, st, n);
                        let bname = name_id(srcs, st, ps);
                        if st[5] == 0 { write("match: bad binding\n"); return 4; }
                        if expect_char(srcs, st, 41, n) == 0 { write("match: expected )\n"); return 4; }
                        bty = ty;
                        if ty == 3 {
                            boff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 24;
                            str_add(ps, bname, ctxi[NF], boff);
                        } else if ty == 4 || ty == 5 {
                            boff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 16;
                            let elem = 8;
                            if ty == 4 { elem = 1; }
                            add_sl(ps, bname, boff | (elem << 31) | (ctxi[NF] << 35));
                        } else if ty >= 30 {
                            // B5-12: struct payload binding (one slot per field).
                            let ssz2 = st_size(ps, ty - 30);
                            boff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + ssz2;
                            // Inline sv_add to avoid self-compile codegen bug (5-slot call).
                            let sv_packed = boff | (ctxi[CUR_SEND] << 31);
                            let sv_c = ps[6400];
                            ps[6401 + sv_c * 4] = bname;
                            ps[6402 + sv_c * 4] = ctxi[NF];
                            ps[6403 + sv_c * 4] = sv_packed;
                            ps[6404 + sv_c * 4] = ty - 30;
                            ps[6400] = sv_c + 1;
                        } else {
                            let bvi = var_find(ps, bname, ctxi[NF], st[0]);
                            if bvi >= 0 {
                                boff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 8;
                            } else {
                                let bany = var_find_any(ps, bname, ctxi[NF]);
                                if bany >= 0 { boff = ps[50003 + bany * 4]; }
                                else { boff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 8; }
                            }
                            let bvi2 = var_add(ps, bname, ctxi[NF], boff, var_span(st[0], ctxi[CUR_SEND], 0));
                            // B3-3: Result.Ok(b) over Buffer[Int] must remember the
                            // handle type so b.len/.cap/.push keep working in the arm.
                            if bty == 9 { var_set_ty(ps, bvi2, 9); }
                            // B5-9: a ref payload keeps its pointer type; the
                            // lifetime is unknown, which stays on the safe side.
                            if bty >= 11 && bty <= 15 { var_set_ty(ps, bvi2, bty); }
                        }
                        hasbind = 1;
                    }
                    if expect_char(srcs, st, 61, n) == 0 { write("match: expected =>\n"); return 4; }
                    if expect_char(srcs, st, 62, n) == 0 { write("match: expected =>\n"); return 4; }
                    if expect_char(srcs, st, 123, n) == 0 { write("match: expected {\n"); return 4; }
                    if expect_char(srcs, st, 114, n) == 0 { write("match: expected return\n"); return 4; }
                    if expect_char(srcs, st, 101, n) == 0 { write("match: expected return\n"); return 4; }
                    if expect_char(srcs, st, 116, n) == 0 { write("match: expected return\n"); return 4; }
                    if expect_char(srcs, st, 117, n) == 0 { write("match: expected return\n"); return 4; }
                    if expect_char(srcs, st, 114, n) == 0 { write("match: expected return\n"); return 4; }
                    if expect_char(srcs, st, 110, n) == 0 { write("match: expected return\n"); return 4; }
                    st[2] = 0;
                    st[9] = 0; st[10] = 0; st[11] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("match: bad expr\n"); return 4; }
                    if expect_char(srcs, st, 59, n) == 0 { write("match: expected ;\n"); return 4; }
                    if expect_char(srcs, st, 125, n) == 0 { write("match: expected }\n"); return 4; }
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = moff;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 8);
                    emit1(c, cs, 131); emit1(c, cs, 249); emit1(c, cs, tag);
                    emit1(c, cs, 15); emit1(c, cs, 133);
                    let jp = cs[0];
                    emit4(c, cs, 0);
                    if hasbind == 1 {
                        if bty == 3 {
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 194);
                            emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 66); emit1(c, cs, 8);
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                            ps[cs[3] + cs[2] * 2] = cs[0];
                            ps[cs[3] + cs[2] * 2 + 1] = boff;
                            cs[2] = cs[2] + 1;
                            emit4(c, cs, 0);
                            emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 66); emit1(c, cs, 16);
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                            ps[cs[3] + cs[2] * 2] = cs[0];
                            ps[cs[3] + cs[2] * 2 + 1] = boff + 8;
                            cs[2] = cs[2] + 1;
                            emit4(c, cs, 0);
                            emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 66); emit1(c, cs, 24);
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                            ps[cs[3] + cs[2] * 2] = cs[0];
                            ps[cs[3] + cs[2] * 2 + 1] = boff + 16;
                            cs[2] = cs[2] + 1;
                            emit4(c, cs, 0);
                        } else if bty >= 30 {
                            // B5-12: copy the struct payload slots into the binding.
                            let ssz3 = st_size(ps, bty - 30);
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 194); // mov rdx,rax (payload block)
                            let sk2 = 0;
                            while sk2 * 8 < ssz3 {
                                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 66); emit1(c, cs, 8 + sk2 * 8); // mov rax,[rdx+8+k*8]
                                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = boff + sk2 * 8; cs[2] = cs[2] + 1; emit4(c, cs, 0);
                                sk2 = sk2 + 1;
                            }
                        } else if bty == 4 || bty == 5 {
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 194);
                            emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 66); emit1(c, cs, 8);
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                            ps[cs[3] + cs[2] * 2] = cs[0];
                            ps[cs[3] + cs[2] * 2 + 1] = boff;
                            cs[2] = cs[2] + 1;
                            emit4(c, cs, 0);
                            emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 66); emit1(c, cs, 16);
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                            ps[cs[3] + cs[2] * 2] = cs[0];
                            ps[cs[3] + cs[2] * 2 + 1] = boff + 8;
                            cs[2] = cs[2] + 1;
                            emit4(c, cs, 0);
                        } else {
                            emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 64); emit1(c, cs, 8);
                            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                            ps[cs[3] + cs[2] * 2] = cs[0];
                            ps[cs[3] + cs[2] * 2 + 1] = boff;
                            cs[2] = cs[2] + 1;
                            emit4(c, cs, 0);
                        }
                    }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit_ret(c, cs);
                    put32(c, jp, cs[0] - (jp + 4));
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
                }
                if expect_char(srcs, st, 125, n) == 0 { write("match: expected }\n"); return 4; }
            } else {
            let mvi = var_find(ps, mnm, ctxi[NF], st[0]);
            if mvi < 0 { write("match: unknown subject\n"); return 4; }
            let moff = ps[50003 + mvi * 4];
            if expect_char(srcs, st, 123, n) == 0 { write("match: expected {\n"); return 4; }
            while 1 {
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 125 { break; }
                let enm = name_id(srcs, st, ps);
                if st[5] == 0 { write("match: bad enum\n"); return 4; }
                if expect_char(srcs, st, 46, n) == 0 { write("match: expected .\n"); return 4; }
                let vn = name_id(srcs, st, ps);
                if st[5] == 0 { write("match: bad variant\n"); return 4; }
                let ei = en_find(ps, enm);
                if ei < 0 { write("match: unknown enum\n"); return 4; }
                let tag = en_var_find(ps, ei, vn);
                if tag < 0 { write("match: unknown variant\n"); return 4; }
                let tval = tag & 255;
                let pay = (tag >> 8) & 1;
                skip(srcs, st, n);
                let hasbind = 0;
                let boff = 0;
                if st[0] < n && srcs[st[0]] == 40 {
                    if pay == 0 { write("match: unexpected binding\n"); return 4; }
                    st[0] = st[0] + 1;
                    skip(srcs, st, n);
                    let bname = name_id(srcs, st, ps);
                    if st[5] == 0 { write("match: bad binding\n"); return 4; }
                    if expect_char(srcs, st, 41, n) == 0 { write("match: expected )\n"); return 4; }
                    let bvi = var_find(ps, bname, ctxi[NF], st[0]);
                    if bvi >= 0 {
                        boff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 8;
                    } else {
                        let bany = var_find_any(ps, bname, ctxi[NF]);
                        if bany >= 0 { boff = ps[50003 + bany * 4]; }
                        else { boff = ctxi[DLEN]; ctxi[DLEN] = ctxi[DLEN] + 8; }
                    }
                    var_add(ps, bname, ctxi[NF], boff, var_span(st[0], ctxi[CUR_SEND], 0));
                    hasbind = 1;
                }
                if expect_char(srcs, st, 61, n) == 0 { write("match: expected =>\n"); return 4; }
                if expect_char(srcs, st, 62, n) == 0 { write("match: expected =>\n"); return 4; }
                if expect_char(srcs, st, 123, n) == 0 { write("match: expected {\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("match: expected return\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("match: expected return\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("match: expected return\n"); return 4; }
                if expect_char(srcs, st, 117, n) == 0 { write("match: expected return\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("match: expected return\n"); return 4; }
                if expect_char(srcs, st, 110, n) == 0 { write("match: expected return\n"); return 4; }
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("match: bad expr\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("match: expected ;\n"); return 4; }
                if expect_char(srcs, st, 125, n) == 0 { write("match: expected }\n"); return 4; }
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = moff;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 193);
                emit1(c, cs, 129); emit1(c, cs, 225); emit4(c, cs, 255);
                emit1(c, cs, 131); emit1(c, cs, 249); emit1(c, cs, tval);
                emit1(c, cs, 15); emit1(c, cs, 133);
                let jp = cs[0];
                emit4(c, cs, 0);
                if hasbind == 1 {
                    emit1(c, cs, 72); emit1(c, cs, 193); emit1(c, cs, 248); emit1(c, cs, 8);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = boff;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit_ret(c, cs);
                put32(c, jp, cs[0] - (jp + 4));
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
            }
            if expect_char(srcs, st, 125, n) == 0 { write("match: expected }\n"); return 4; }
            }
        } else {
            let nstart = st[0];
            let vnm = name_id(srcs, st, ps);
            if st[5] == 0 { write("slice: bad statement\n"); return 4; }
            skip(srcs, st, n);
            if st[5] == 4 && srcs[nstart] == 100 && srcs[nstart + 1] == 114 && srcs[nstart + 2] == 111 && srcs[nstart + 3] == 112 && kw_end(srcs, nstart + 4, n) == 1 {
                // B3-4b: drop b; -> buffer_release(b) (LIFO only; status discarded).
                skip(srcs, st, n);
                let dnm = name_id(srcs, st, ps);
                if st[5] == 0 { write("drop: bad variable\n"); return 4; }
                let dvi = var_find(ps, dnm, ctxi[NF], st[0]);
                if dvi < 0 || (ps[50004 + dvi * 4] & 255) != 9 {
                    write("stage1: E-LS-UNSUPPORTED: drop is only implemented for Buffer[Int]\n");
                    return 4;
                }
                if expect_char(srcs, st, 59, n) == 0 { write("drop: expected ;\n"); return 4; }
                st[2] = 0;
                push_post(ps, st, 1, dvi);
                push_post(ps, st, 62, 0);
                set_ty(ps, st, 1);
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                // No longer a Buffer: later Buffer operations fail at compile time.
                var_set_ty(ps, dvi, 1);
                continue;
            }
            if st[0] < n && srcs[st[0]] == 40 {
                st[0] = nstart;
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("slice: bad expr statement\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("slice: expected ;\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
            } else if st[0] < n && srcs[st[0]] == 91 {
            if var_is_buffer(ps, vnm, ctxi[NF], st[0]) == 1 {
                // B3-5a: b[i] = v -> buffer_set; status 0, or -1 when i >= len.
                ps[131960] = ps[131960] | 2;
                let bvi = var_find(ps, vnm, ctxi[NF], st[0]);
                st[0] = st[0] + 1;
                st[2] = 0;
                push_handle(ps, st, bvi);
                parse_index(srcs, st, ps);
                if st[3] != 0 { write("buffer: bad index\n"); return 4; }
                let bity = ps[110000 + st[2] - 1];
                if bity != 1 && bity != 2 { write("buffer: index must be Int\n"); return 4; }
                if expect_char(srcs, st, 93, n) == 0 { write("buffer: expected ]\n"); return 4; }
                if expect_char(srcs, st, 61, n) == 0 { write("buffer: expected =\n"); return 4; }
                skip(srcs, st, n);
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("buffer: bad value\n"); return 4; }
                let bvty = ps[110000 + st[2] - 1];
                if bvty != 1 && bvty != 2 { write("buffer: value must be Int\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("buffer: expected ;\n"); return 4; }
                push_post(ps, st, 63, 0);
                set_ty(ps, st, 1);
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                continue;
            }
            st[0] = st[0] + 1;
            st[2] = 0;
            parse_index(srcs, st, ps);
            if st[3] != 0 { write("slice: bad index\n"); return 4; }
            if expect_char(srcs, st, 93, n) == 0 { write("slice: expected ]\n"); return 4; }
            if expect_char(srcs, st, 61, n) == 0 { write("slice: expected =\n"); return 4; }
            cs[1] = st[2];
            emit_expr(c, cs, ps);
            emit1(c, cs, 80); // index
            // B5-9: for Array[ref[T]] element writes the value is a ref pointer.
            let aiw = arr_find(ps, vnm, ctxi[NF]);
            let wsel = 0;
            if aiw >= 0 {
                let welem = (ps[4098 + aiw * 3] >> 31) & 15;
                if welem >= 11 { wsel = welem; }
            }
            st[10] = wsel;
            st[2] = 0;
            st[12] = ctxi[DLEN];
            parse_expr(srcs, st, ps);
            ctxi[DLEN] = st[12];
            st[10] = 0;
            if st[3] != 0 { write("slice: bad value\n"); return 4; }
            if expect_char(srcs, st, 59, n) == 0 { write("slice: expected ;\n"); return 4; }
            cs[1] = st[2];
            emit_expr(c, cs, ps);
            emit1(c, cs, 89); // pop rcx = index
            let rvi = var_find(ps, vnm, ctxi[NF], st[0]);
            let rvt = 0;
            if rvi >= 0 { rvt = ps[50004 + rvi * 4] & 255; }
            if rvt == 13 || rvt == 14 {
                let bvty = ps[110000 + st[2] - 1];
                if bvty != 1 && bvty != 2 { write("ref slice: value must be Int/U8\n"); return 4; }
                let roff = ps[50003 + rvi * 4];
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = roff; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rdx,[slot]
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 18); // mov rdx,[rdx]
                if rvt == 14 {
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 4); emit1(c, cs, 202); // mov [rdx+rcx*8],rax
                } else {
                    emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 209); // add rcx,rdx
                    emit1(c, cs, 136); emit1(c, cs, 1); // mov [rcx],al
                }
                continue;
            }
            let ai = arr_find(ps, vnm, ctxi[NF]);
            if ai >= 0 {
                let meta = ps[4098 + ai * 3];
                let off = meta & 2147483647;
                let elem = (meta >> 31) & 15;
                if elem >= 11 {
                    // B5-9: Array[ref[T]] element write; the stored pointer must
                    // outlive the array (same rule as ref struct fields).
                    let evty = ps[110000 + st[2] - 1];
                    if evty != elem { write("array: ref element type mismatch\n"); return 4; }
                    let eal = ps[135802];
                    if eal == 0 { eal = 1; }
                    let elo = eal & 1;
                    if elo == 1 && (eal >> 1) < ps[4099 + ai * 3] {
                        write("stage1: E-LS-REGION-ESCAPE: ");
                        diag_pos(srcs, st[0] - 1, 0);
                        write("reference to a local escapes into a longer-lived array\n");
                        write("  fix-it: declare the array in a shorter-lived (inner) scope, or store a copy of the value\n");
                        return 4;
                    }
                }
                emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                if elem == 8 || elem >= 11 {
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 4); emit1(c, cs, 202);
                } else {
                    emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 209);
                    emit1(c, cs, 136); emit1(c, cs, 1);
                }
            } else {
                let si = sl_find(ps, vnm, ctxi[NF]);
                if si < 0 { write("slice: unknown index target\n"); return 4; }
                let meta = ps[66402 + si * 2];
                let off = meta & 2147483647;
                let elem = (meta >> 31) & 15;
                emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 21);
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
                if elem == 8 {
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 4); emit1(c, cs, 202);
                } else {
                    emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 209);
                    emit1(c, cs, 136); emit1(c, cs, 1);
                }
            }
            } else if st[0] < n && srcs[st[0]] == 46 {
                st[0] = st[0] + 1;
                skip(srcs, st, n);
                let fld = name_id(srcs, st, ps);
                if st[5] == 0 { write("struct: bad field\n"); return 4; }
                let bvi = var_find(ps, vnm, ctxi[NF], st[0]);
                if bvi >= 0 && ((ps[50004 + bvi * 4] & 255) == 9 || (ps[50004 + bvi * 4] & 255) == 15) {
                    st[0] = nstart;
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("buffer: bad expression\n"); return 4; }
                    if expect_char(srcs, st, 59, n) == 0 { write("buffer: expected ;\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    continue;
                }
                let svi = sv_find(ps, vnm, ctxi[NF]);
                if svi < 0 { write("struct: unknown variable\n"); return 4; }
                let sidx = ps[6404 + svi * 4];
                if sidx >= 70 {
                    // R2.2: generic instance field write `p.f = e;` - every
                    // field is a boxed 8-byte slot taken from the shared
                    // instance table (ti by name, concrete fty).
                    let gii = sidx - 70;
                    let gfi = inst_var_find(ps, gii, fld);
                    if gfi < 0 { write("struct: unknown field\n"); return 4; }
                    let gty = inst_var_pty(ps, gii, gfi);
                    let goff = (ps[6403 + svi * 4] & 2147483647) + gfi * 8;
                    if expect_char(srcs, st, 61, n) == 0 { write("struct: expected =\n"); return 4; }
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("struct: bad field value\n"); return 4; }
                    let wty = ps[110000 + st[2] - 1];
                    if wty != gty { write("struct: field type mismatch\n"); return 4; }
                    if expect_char(srcs, st, 59, n) == 0 { write("struct: expected ;\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = goff;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                    continue;
                }
                let fi = st_field_find(ps, sidx, fld);
                if fi < 0 { write("struct: unknown field\n"); return 4; }
                let fb = 5121 + sidx * 18;
                let fmeta = ps[fb + 3 + fi * 2];
                let off = (ps[6403 + svi * 4] & 2147483647) + (fmeta & 2147483647);
                let elem = (fmeta >> 31) & 15;
                if expect_char(srcs, st, 61, n) == 0 { write("struct: expected =\n"); return 4; }
                if elem >= 11 {
                    skip(srcs, st, n);
                    let save = st[0];
                    let rn = name_id(srcs, st, ps);
                    let iscall = 0;
                    if st[0] < n && srcs[st[0]] == 40 { iscall = 1; }
                    let flife = 1;
                    if iscall == 1 || (st[0] < n && srcs[st[0]] != 59) || st[0] >= n {
                        st[0] = save;
                        st[2] = 0;
                        st[12] = ctxi[DLEN];
                        parse_expr(srcs, st, ps);
                        ctxi[DLEN] = st[12];
                        if st[3] != 0 { write("struct: bad ref field value\n"); return 4; }
                        let rty = ps[110000 + st[2] - 1];
                        if rty != elem { write("struct: ref field type mismatch\n"); return 4; }
                        cs[1] = st[2];
                        emit_expr(c, cs, ps);
                        flife = ps[135802];
                    } else {
                        st[0] = save;
                        let rn2 = name_id(srcs, st, ps);
                        let rvi = var_find(ps, rn2, ctxi[NF], st[0]);
                        if rvi < 0 { write("struct: unknown ref field source\n"); return 4; }
                        let rvt = ps[50004 + rvi * 4] & 255;
                        if rvt == elem {
                            push_post(ps, st, 75, rvi);
                            flife = ps[136000 + rvi];
                        } else {
                            let base = 1;
                            if elem == 12 { base = 3; }
                            else if elem == 13 { base = 4; }
                            else if elem == 14 { base = 5; }
                            else if elem == 15 { base = 9; }
                            if rvt != base { write("struct: ref field type mismatch\n"); return 4; }
                            if elem == 12 { push_post(ps, st, 81, rvi); }
                            else if elem == 13 || elem == 14 { push_post(ps, st, 82, rvi); }
                            else { push_post(ps, st, 74, rvi); }
                            flife = (((ps[50004 + rvi * 4] >> 30) & 1048575) << 1) | 1;
                        }
                        set_ty(ps, st, elem);
                        cs[1] = st[2];
                        emit_expr(c, cs, ps);
                    }
                    // B5-8: a pointer to a local slot must not be stored into a
                    // struct that outlives the referenced variable.
                    let flo = flife & 1;
                    if flife == 0 { flo = 1; }
                    if flo == 1 && (flife >> 1) < (ps[6403 + svi * 4] >> 31) {
                        write("stage1: E-LS-REGION-ESCAPE: ");
                        diag_pos(srcs, st[0] - 1, 0);
                        write("reference to a local escapes into a longer-lived field\n");
                        write("  fix-it: declare the struct in a shorter-lived (inner) scope, or store a copy of the value\n");
                        return 4;
                    }
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = off; cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    if expect_char(srcs, st, 59, n) == 0 { write("struct: expected ;\n"); return 4; }
                    continue;
                }
                st[2] = 0;
                st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("struct: bad field value\n"); return 4; }
                if expect_char(srcs, st, 59, n) == 0 { write("struct: expected ;\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                if elem == 8 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5); }
                else { emit1(c, cs, 136); emit1(c, cs, 5); }
                ps[cs[3] + cs[2] * 2] = cs[0];
                ps[cs[3] + cs[2] * 2 + 1] = off;
                cs[2] = cs[2] + 1;
                emit4(c, cs, 0);
            } else {
                if expect_char(srcs, st, 61, n) == 0 { write("assign: expected =\n"); return 4; }
                skip(srcs, st, n);
                let svi2 = str_find(ps, vnm, ctxi[NF]);
                if svi2 >= 0 {
                    let soff2 = ps[15003 + svi2 * 4];
                    if st[0] < n && srcs[st[0]] == 34 {
                        let slen2 = parse_str_lit(srcs, st, ds);
                        if st[3] != 0 { write("str: bad literal\n"); return 4; }
                        let chars2 = utf8_count(ds, st[7], slen2);
                        emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = st[7];
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff2;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 184); emit4(c, cs, slen2);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff2 + 8;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    emit1(c, cs, 184); emit4(c, cs, chars2);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = soff2 + 16;
                    cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    } else {
                        st[2] = 0;
                        st[12] = ctxi[DLEN];
                        parse_expr(srcs, st, ps);
                        ctxi[DLEN] = st[12];
                        if st[3] != 0 { write("str: bad assign expr\n"); return 4; }
                        emit_expr(c, cs, ps);
                        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                        ps[cs[3] + cs[2] * 2] = cs[0];
                        ps[cs[3] + cs[2] * 2 + 1] = soff2 + 16;
                        cs[2] = cs[2] + 1; emit4(c, cs, 0);
                        emit1(c, cs, 88);
                        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                        ps[cs[3] + cs[2] * 2] = cs[0];
                        ps[cs[3] + cs[2] * 2 + 1] = soff2 + 8;
                        cs[2] = cs[2] + 1; emit4(c, cs, 0);
                        emit1(c, cs, 88);
                        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                        ps[cs[3] + cs[2] * 2] = cs[0];
                        ps[cs[3] + cs[2] * 2 + 1] = soff2;
                        cs[2] = cs[2] + 1; emit4(c, cs, 0);
                    }
                } else {
                let vi = var_find(ps, vnm, ctxi[NF], st[0]);
                if vi < 0 { write("assign: unknown variable\n"); return 4; }
                let vty = ps[50004 + vi * 4] & 255;
                if vty == 9 { write("stage1: E-LS-UNSUPPORTED: Buffer[Int] assignment is not implemented in B-LS yet\n"); return 4; }
                                if vty == 15 { write("stage1: E-LS-UNSUPPORTED: assignment through ref Buffer is not implemented in B-LS yet\n"); return 4; }
                if ((ps[50004 + vi * 4] >> 8) & 1) == 1 { write("assign: val binding is immutable\n"); return 4; }
                let voff = ps[50003 + vi * 4];
                if vty == 12 {
                    st[12] = ctxi[DLEN];
                    if st[0] < n && srcs[st[0]] == 34 {
                        let slen = parse_str_lit(srcs, st, ds);
                        if st[3] != 0 { write("str: bad literal\n"); return 4; }
                        let chars = utf8_count(ds, st[7], slen);
                        emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 5);
                        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = st[7]; cs[2] = cs[2] + 1; emit4(c, cs, 0);
                        emit1(c, cs, 80);
                        emit1(c, cs, 72); emit1(c, cs, 184); emit4(c, cs, slen); emit4(c, cs, 0);
                        emit1(c, cs, 80);
                        emit1(c, cs, 72); emit1(c, cs, 184); emit4(c, cs, chars); emit4(c, cs, 0);
                    } else {
                        st[2] = 0;
                        parse_expr(srcs, st, ps);
                        ctxi[DLEN] = st[12];
                        if st[3] != 0 { write("assign: bad expr\n"); return 4; }
                        let rty = ps[110000 + st[2] - 1];
                        if rty != 3 { write("ref assign: value must be Str\n"); return 4; }
                        cs[1] = st[2];
                        emit_expr(c, cs, ps);
                    }
                    // emit_expr leaves chars in rax and base/len on the stack;
                    // the literal path mirrors that shape.
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 61);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = voff; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rdi,[slot]
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 71); emit1(c, cs, 16); // mov [rdi+16],rax
                    emit1(c, cs, 88); // pop rax (len)
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 71); emit1(c, cs, 8); // mov [rdi+8],rax
                    emit1(c, cs, 88); // pop rax (base)
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 7); // mov [rdi],rax
                } else if vty == 13 || vty == 14 {
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("assign: bad expr\n"); return 4; }
                    let rty = ps[110000 + st[2] - 1];
                    if vty == 13 && rty != 4 { write("ref assign: value must be Slice[U8]\n"); return 4; }
                    if vty == 14 && rty != 5 { write("ref assign: value must be Slice[Int]\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 61);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = voff; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rdi,[slot]
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 71); emit1(c, cs, 8); // mov [rdi+8],rax (len)
                    emit1(c, cs, 88); // pop rax (base)
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 7); // mov [rdi],rax
                } else if vty == 11 {
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("assign: bad expr\n"); return 4; }
                    let rty = ps[110000 + st[2] - 1];
                    if rty != 1 && rty != 2 { write("ref assign: value must be Int\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 13);
                    ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = voff; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rcx,[slot]
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 1); // mov [rcx],rax
                } else {
                    st[2] = 0;
                    st[12] = ctxi[DLEN];
                    parse_expr(srcs, st, ps);
                    ctxi[DLEN] = st[12];
                    if st[3] != 0 { write("assign: bad expr\n"); return 4; }
                    cs[1] = st[2];
                    emit_expr(c, cs, ps);
                    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                    ps[cs[3] + cs[2] * 2] = cs[0];
                    ps[cs[3] + cs[2] * 2 + 1] = voff;
                    cs[2] = cs[2] + 1;
                    emit4(c, cs, 0);
                }
                }
                if expect_char(srcs, st, 59, n) == 0 { write("assign: expected ;\n"); return 4; }
            }
        }
    }
    return 0;
}

fn emit_body(mem: Slice[U8], ps: Slice[Int], n: Int) -> Int {
    // post's tail is reserved for the packed Int state (see main).
    let ctxi: Slice[Int] = slice_at(ps, 266336, 2112);
    let st: Slice[Int] = slice_at(ctxi, 0, 16);
    let cs: Slice[Int] = slice_at(ctxi, 16, 16);
    let fname: Slice[Int] = slice_at(ctxi, 416, 128);
    let flabel: Slice[Int] = slice_at(ctxi, 544, 128);
    let fparams: Slice[Int] = slice_at(ctxi, 672, 16);
    let fpelem: Slice[Int] = slice_at(ctxi, 688, 16);
    let fval: Slice[Int] = slice_at(ctxi, 1352, 16);
    let fret: Slice[Int] = slice_at(ctxi, 704, 128);
    let fret_t1: Slice[Int] = slice_at(ctxi, 832, 128);
    let fret_t2: Slice[Int] = slice_at(ctxi, 960, 128);
    let fret_ty: Slice[Int] = slice_at(ctxi, 1088, 128);
    let rname: Slice[Int] = slice_at(ctxi, 352, 64);
    let ck: Slice[Int] = slice_at(ctxi, 32, 64);
    let cje: Slice[Int] = slice_at(ctxi, 96, 64);
    let cstart: Slice[Int] = slice_at(ctxi, 160, 64);
    let cjmp: Slice[Int] = slice_at(ctxi, 1221, 64);
    let bpos: Slice[Int] = slice_at(ctxi, 288, 64);
    let bloop: Slice[Int] = slice_at(ctxi, 224, 64);
    let NF = 1216;
    let DLEN = 1217;
    let CD = 1218;
    let NBRK = 1219;
    let HAVE_RET = 1220;
    let RDEPTH = 1287;
    let CUR_SEND = 1368;
    // membuf layout: src [0,655360), code [655360,2228224), data [2228224,2293760).
    let srcs: Slice[U8] = slice_at(mem, 0, n);
    let c: Slice[U8] = slice_at(mem, 655360, 1572864);
    let ds: Slice[U8] = slice_at(mem, 2228224, 65536);
    let i = 0;
    let done = 0;
    let in_end = 0 - 1;
    while done == 0 {
        skip(srcs, st, n);
        if st[0] >= n { done = 1; }
        else {
            if in_end >= 0 && st[0] + 1 >= in_end {
                // B7: leaving an impl block - swallow its closing brace.
                in_end = 0 - 1;
                st[0] = st[0] + 1;
                continue;
            }
            if st[0] + 1 < n && srcs[st[0]] == 115 && srcs[st[0] + 1] == 116 {
                // struct Name { field: Int/U8, ... }
                if expect_char(srcs, st, 115, n) == 0 { write("struct: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("struct: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 114, n) == 0 { write("struct: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 117, n) == 0 { write("struct: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 99, n) == 0 { write("struct: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("struct: bad keyword\n"); return 4; }
                skip(srcs, st, n);
                let snm = name_id(srcs, st, ps);
                if st[5] == 0 { write("struct: bad name\n"); return 4; }
                // B7: reuse the name row pre-registered by scan_funcs so impl
                // headers and field rows all resolve against one entry.
                let si = st_add(ps, snm);
                let ssi = st_find(ps, snm);
                if ssi >= 0 { si = ssi; }
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 91 {
                    // R2.2: generic struct S[A, B] { f0: A, f1: Int, ... }.
                    // Fields live in the shared generic-template table (index
                    // 123000); generic-parameter fields carry 100+gi, concrete
                    // fields 1/2/3.  Layout matches tmpl_* exactly, so the same
                    // adders are reused (field slot = the enum-variant slot).
                    ps[135899] = 0 - 1;
                    let gc = scan_generic_list(srcs, st, ps);
                    if st[3] != 0 { return 4; }
                    if gc <= 0 { write("struct: bad generic params\n"); return 4; }
                    // nparams bit 7 also marks this as a struct template (see
                    // parse_user_desc); the count itself is `gc & 127`.
                    let ti = tmpl_add(ps, snm, gc | 128);
                    if expect_char(srcs, st, 123, n) == 0 { write("struct: expected {\n"); return 4; }
                    while 1 {
                        skip(srcs, st, n);
                        if st[0] < n && srcs[st[0]] == 125 { break; }
                        let fname = name_id(srcs, st, ps);
                        if st[5] == 0 { write("struct: bad field\n"); return 4; }
                        if expect_char(srcs, st, 58, n) == 0 { write("struct: expected :\n"); return 4; }
                        skip(srcs, st, n);
                        let gty = gen_peek(srcs, st, ps);
                        if gty >= 100 && gty < 108 {
                            tmpl_var_add(ps, ti, fname, gty);
                        } else {
                            let fty = 0;
                            if st[0] < n && srcs[st[0]] == 73 {
                                if expect_char(srcs, st, 73, n) == 0 { write("struct: expected Int\n"); return 4; }
                                if expect_char(srcs, st, 110, n) == 0 { write("struct: expected Int\n"); return 4; }
                                if expect_char(srcs, st, 116, n) == 0 { write("struct: expected Int\n"); return 4; }
                                fty = 1;
                            } else if st[0] < n && srcs[st[0]] == 85 {
                                if expect_char(srcs, st, 85, n) == 0 { write("struct: expected U8\n"); return 4; }
                                if expect_char(srcs, st, 56, n) == 0 { write("struct: expected U8\n"); return 4; }
                                fty = 2;
} else if st[0] + 4 < n && srcs[st[0]] == 83 && srcs[st[0] + 1] == 108 && srcs[st[0] + 2] == 105 && srcs[st[0] + 3] == 99 && srcs[st[0] + 4] == 101 {
                                if expect_char(srcs, st, 83, n) == 0 { write("struct: expected Str\n"); return 4; }
                                if expect_char(srcs, st, 116, n) == 0 { write("struct: expected Str\n"); return 4; }
                                if expect_char(srcs, st, 114, n) == 0 { write("struct: expected Str\n"); return 4; }
                                fty = 3;
                            } else {
                                write("struct: bad generic field type\n");
                                return 4;
                            }
                            tmpl_var_add(ps, ti, fname, fty);
                        }
                        skip(srcs, st, n);
                        if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
                    }
                    if expect_char(srcs, st, 125, n) == 0 { write("struct: expected }\n"); return 4; }
                    ps[135900] = 0;
                    continue;
                }
                if expect_char(srcs, st, 123, n) == 0 { write("struct: expected {\n"); return 4; }
                let foff = 0;
                while 1 {
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 125 { break; }
                    let fname = name_id(srcs, st, ps);
                    if st[5] == 0 { write("struct: bad field\n"); return 4; }
                    if expect_char(srcs, st, 58, n) == 0 { write("struct: expected :\n"); return 4; }
                    skip(srcs, st, n);
                    if st[0] + 6 <= n && srcs[st[0]] == 66 && srcs[st[0] + 1] == 117 && srcs[st[0] + 2] == 102 && srcs[st[0] + 3] == 102 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 114 && kw_end(srcs, st[0] + 6, n) == 1 {
                        write("stage1: E-LS-UNSUPPORTED: Buffer[T] type is not implemented in B-LS yet\n");
                        return 4;
                    }
                    let elem = 0;
                    if st[0] + 3 <= n && srcs[st[0]] == 114 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 102 && kw_end(srcs, st[0] + 3, n) == 1 {
                        elem = parse_ref_ty(srcs, st, n);
                        if elem == 0 { write("struct: bad ref field type\n"); return 4; }
                    } else if st[0] < n && srcs[st[0]] == 85 {
                        if expect_char(srcs, st, 85, n) == 0 { write("struct: expected U8\n"); return 4; }
                        if expect_char(srcs, st, 56, n) == 0 { write("struct: expected U8\n"); return 4; }
                        elem = 1;
                    } else {
                        if expect_char(srcs, st, 73, n) == 0 { write("struct: expected Int\n"); return 4; }
                        if expect_char(srcs, st, 110, n) == 0 { write("struct: expected Int\n"); return 4; }
                        if expect_char(srcs, st, 116, n) == 0 { write("struct: expected Int\n"); return 4; }
                        elem = 8;
                    }
                    if foff > 2147483647 { write("struct: field offset exceeds 31 bits\n"); return 4; }
                    // Inline st_field_add to avoid self-compile codegen bug
                    // (5-slot call: extra push shifts meta from r8 to r9).
                    let fmeta = foff | (elem << 31);
                    let sbase = 5121 + si * 18;
                    let fncnt = ps[sbase + 1];
                    ps[sbase + 2 + fncnt * 2] = fname;
                    ps[sbase + 3 + fncnt * 2] = fmeta;
                    ps[sbase + 1] = fncnt + 1;
                    if elem >= 11 { foff = foff + 8; }
                    else { foff = foff + elem; }
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
                }
                if expect_char(srcs, st, 125, n) == 0 { write("struct: expected }\n"); return 4; }
            } else if st[0] + 1 < n && srcs[st[0]] == 101 && srcs[st[0] + 1] == 110 {
                // enum Name { A, B, C }
                if expect_char(srcs, st, 101, n) == 0 { write("enum: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 110, n) == 0 { write("enum: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 117, n) == 0 { write("enum: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 109, n) == 0 { write("enum: bad keyword\n"); return 4; }
                skip(srcs, st, n);
                let enm = name_id(srcs, st, ps);
                if st[5] == 0 { write("enum: bad name\n"); return 4; }
                let is_gen = 0;
                let nparams = 0;
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 91 {
                    is_gen = 1;
                    ps[135899] = 0 - 1;
                    nparams = scan_generic_list(srcs, st, ps);
                    if st[3] != 0 { return 4; }
                }
                let ei = 0;
                let ti = 0;
                if is_gen == 1 { ti = tmpl_add(ps, enm, nparams); }
                else { ei = en_add(ps, enm); }
                if expect_char(srcs, st, 123, n) == 0 { write("enum: expected {\n"); return 4; }
                let tag = 0;
                while 1 {
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 125 { break; }
                    let vname = name_id(srcs, st, ps);
                    if st[5] == 0 { write("enum: bad variant\n"); return 4; }
                    skip(srcs, st, n);
                    let pay = 0;
                    let pty = 0;
                    if st[0] < n && srcs[st[0]] == 40 {
                        if expect_char(srcs, st, 40, n) == 0 { write("enum: payload\n"); return 4; }
                        skip(srcs, st, n);
                        pty = parse_ty(srcs, st, ps);
                        if pty == 0 { write("enum: bad payload type\n"); return 4; }
                        if expect_char(srcs, st, 41, n) == 0 { write("enum: payload\n"); return 4; }
                        pay = 1;
                    }
                    if is_gen == 1 {
                        tmpl_var_add(ps, ti, vname, pty);
                    } else {
                        en_var_add(ps, ei, vname, tag | (pay << 8));
                    }
                    tag = tag + 1;
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
                }
                if expect_char(srcs, st, 125, n) == 0 { write("enum: expected }\n"); return 4; }
                ps[135900] = 0;
            } else if srcs[st[0]] == 116 && st[0] + 1 < n && srcs[st[0] + 1] == 114 {
                // B7 trait item: declaration only; emits no code. Scan_funcs
                // already registered the trait and checked its block.
                st[0] = st[0] + 5;
                skip(srcs, st, n);
                name_id(srcs, st, ps);
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 91 { while st[0] < n && srcs[st[0]] != 93 { st[0] = st[0] + 1; } if st[0] < n { st[0] = st[0] + 1; } }
                skip(srcs, st, n);
                if st[0] >= n || srcs[st[0]] != 123 { write("stage1: E-LS-UNSUPPORTED: trait block is malformed\n"); return 4; }
                let tbend2 = scan_block_end(srcs, st[0], n);
                if tbend2 < 0 { write("stage1: E-LS-UNSUPPORTED: trait block is malformed\n"); return 4; }
                st[0] = tbend2;
            } else if srcs[st[0]] == 105 && st[0] + 1 < n && srcs[st[0] + 1] == 109 {
                // B7 impl item: consume the `impl Trait for Ty {` header; the
                // fns inside parse as ordinary top-level fns (flat namespace).
                st[0] = st[0] + 4;
                skip(srcs, st, n);
                name_id(srcs, st, ps);
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 91 { while st[0] < n && srcs[st[0]] != 93 { st[0] = st[0] + 1; } if st[0] < n { st[0] = st[0] + 1; } }
                skip(srcs, st, n);
                if st[0] + 3 > n || srcs[st[0]] != 102 || srcs[st[0] + 1] != 111 || srcs[st[0] + 2] != 114 || (st[0] + 3 < n && is_ident_byte(srcs[st[0] + 3]) == 1) { write("impl: expected for\n"); return 4; }
                st[0] = st[0] + 3;
                skip(srcs, st, n);
                name_id(srcs, st, ps);
                skip(srcs, st, n);
                if st[0] >= n || srcs[st[0]] != 123 { write("stage1: E-LS-UNSUPPORTED: impl block is malformed\n"); return 4; }
                let ibend3 = scan_block_end(srcs, st[0], n);
                if ibend3 < 0 { write("stage1: E-LS-UNSUPPORTED: impl block is malformed\n"); return 4; }
                in_end = ibend3;
                st[0] = st[0] + 1;
            } else {
            if expect_char(srcs, st, 102, n) == 0 { write("slice: expected fn\n"); return 4; }
            if expect_char(srcs, st, 110, n) == 0 { write("slice: expected fn\n"); return 4; }
            skip(srcs, st, n);
            let fnm = name_id(srcs, st, ps);
            // B5-10: per-function effect tables start clean (signature parsing
            // writes the declared eff / cap masks from here on).
            ps[135700] = 0;
            if st[5] == 4 && srcs[st[0] - 4] == 109 && srcs[st[0] - 3] == 97 && srcs[st[0] - 2] == 105 && srcs[st[0] - 1] == 110 { ps[135700] = 1; }
            ps[131700 + ctxi[NF]] = 0;
            ps[131830 + ctxi[NF]] = 0;
            ps[131960] = 0;
            ps[135741] = 0;
            ps[135742] = 0;
            ps[135743] = 0;
            ps[135744] = 0;
            ps[135745] = 0;
            ps[135746] = 0;
            if st[5] == 0 { write("slice: bad name\n"); return 4; }
            let is_gen = 0;
            skip(srcs, st, n);
            if st[0] < n && srcs[st[0]] == 91 {
                is_gen = 1;
                ps[135899] = ctxi[NF];
                let gp = scan_generic_list(srcs, st, ps);
                if st[3] != 0 { return 4; }
            }
            if expect_char(srcs, st, 40, n) == 0 { write("slice: expected (\n"); return 4; }
            let pc = 0;
            while 1 {
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 41 { st[0] = st[0] + 1; break; }
                if pc >= 6 { write("names: too many params\n"); return 4; }
                let vmode = 0;
                if st[0] + 3 <= n && srcs[st[0]] == 118 && srcs[st[0] + 1] == 97 && srcs[st[0] + 2] == 108 && kw_end(srcs, st[0] + 3, n) == 1 {
                    let vp = st[0] + 3;
                    while vp < n && (srcs[vp] == 32 || srcs[vp] == 9 || srcs[vp] == 10 || srcs[vp] == 13) { vp = vp + 1; }
                    if vp < n && is_ident_byte(srcs[vp]) == 1 {
                        // B2: `val x: T` is an immutable by-value binding.
                        vmode = 1;
                        st[0] = st[0] + 3;
                        skip(srcs, st, n);
                    }
                }
                if st[0] + 3 <= n && srcs[st[0]] == 114 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 102 && kw_end(srcs, st[0] + 3, n) == 1 {
                    // B5-1: `ref x: Int` is a mutable temporary borrow.
                    let rp = st[0] + 3;
                    while rp < n && (srcs[rp] == 32 || srcs[rp] == 9 || srcs[rp] == 10 || srcs[rp] == 13) { rp = rp + 1; }
                    if rp < n && is_ident_byte(srcs[rp]) == 1 {
                        vmode = 2;
                        st[0] = st[0] + 3;
                        skip(srcs, st, n);
                    } else {
                        write("stage1: E-LS-UNSUPPORTED: ref parameters are not implemented in B-LS yet\n");
                        return 4;
                    }
                }
                let pid = name_id(srcs, st, ps);
                if st[5] == 0 { write("names: bad param\n"); return 4; }
                fparams[pc] = pid;
                if expect_char(srcs, st, 58, n) == 0 { write("names: expected :\n"); return 4; }
                skip(srcs, st, n);
                let pe = 0;
                let gpc = gen_peek(srcs, st, ps);
                if gpc >= 0 {
                    pe = gpc;
                } else if st[0] + 3 <= n && srcs[st[0]] == 67 && srcs[st[0] + 1] == 97 && srcs[st[0] + 2] == 112 && kw_end(srcs, st[0] + 3, n) == 1 {
                    // B5-10: `c: Cap[Alloc]` is a static capability token; the
                    // runtime representation is a placeholder Int (8 bytes).
                    if expect_char(srcs, st, 67, n) == 0 { write("cap: expected Cap\n"); return 4; }
                    if expect_char(srcs, st, 97, n) == 0 { write("cap: expected Cap\n"); return 4; }
                    if expect_char(srcs, st, 112, n) == 0 { write("cap: expected Cap\n"); return 4; }
                    skip(srcs, st, n);
                    if expect_char(srcs, st, 91, n) == 0 { write("cap: expected [\n"); return 4; }
                    skip(srcs, st, n);
                    let cstart = st[0];
                    let cnm = name_id(srcs, st, ps);
                    if st[5] == 0 { write("cap: bad capability name\n"); return 4; }
                    let cbit = eff_bit(srcs, cstart, st[0] - cstart);
                    if cbit <= 0 { write("cap: unknown capability\n"); return 4; }
                    if expect_char(srcs, st, 93, n) == 0 { write("cap: expected ]\n"); return 4; }
                    ps[131830 + ctxi[NF]] = ps[131830 + ctxi[NF]] | cbit;
                    pe = 0;
                } else if st[0] < n && srcs[st[0]] == 73 {
                    if expect_char(srcs, st, 73, n) == 0 { write("names: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 110, n) == 0 { write("names: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 116, n) == 0 { write("names: expected Int\n"); return 4; }
                    pe = 0;
                } else if st[0] < n && srcs[st[0]] == 83 && st[0] + 2 < n && srcs[st[0] + 1] == 116 && srcs[st[0] + 2] == 114 {
                    if expect_char(srcs, st, 83, n) == 0 { write("names: expected Str\n"); return 4; }
                    if expect_char(srcs, st, 116, n) == 0 { write("names: expected Str\n"); return 4; }
                    if expect_char(srcs, st, 114, n) == 0 { write("names: expected Str\n"); return 4; }
                    pe = 2;
                } else if st[0] + 4 < n && srcs[st[0]] == 83 && srcs[st[0] + 1] == 108 && srcs[st[0] + 2] == 105 && srcs[st[0] + 3] == 99 && srcs[st[0] + 4] == 101 {
                    if expect_char(srcs, st, 83, n) == 0 { write("names: expected Slice\n"); return 4; }
                    if expect_char(srcs, st, 108, n) == 0 { write("names: expected Slice\n"); return 4; }
                    if expect_char(srcs, st, 105, n) == 0 { write("names: expected Slice\n"); return 4; }
                    if expect_char(srcs, st, 99, n) == 0 { write("names: expected Slice\n"); return 4; }
                    if expect_char(srcs, st, 101, n) == 0 { write("names: expected Slice\n"); return 4; }
                    if expect_char(srcs, st, 91, n) == 0 { write("names: expected [\n"); return 4; }
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 85 {
                        if expect_char(srcs, st, 85, n) == 0 { write("names: expected U8\n"); return 4; }
                        if expect_char(srcs, st, 56, n) == 0 { write("names: expected U8\n"); return 4; }
                        pe = 1;
                    } else {
                        if expect_char(srcs, st, 73, n) == 0 { write("names: expected Int\n"); return 4; }
                        if expect_char(srcs, st, 110, n) == 0 { write("names: expected Int\n"); return 4; }
                        if expect_char(srcs, st, 116, n) == 0 { write("names: expected Int\n"); return 4; }
                        pe = 8;
                    }
                    if expect_char(srcs, st, 93, n) == 0 { write("names: expected ]\n"); return 4; }
                } else if st[0] + 6 <= n && srcs[st[0]] == 66 && srcs[st[0] + 1] == 117 && srcs[st[0] + 2] == 102 && srcs[st[0] + 3] == 102 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 114 && kw_end(srcs, st[0] + 6, n) == 1 {
                    if vmode != 2 {
                        write("stage1: E-LS-UNSUPPORTED: Buffer[T] type is not implemented in B-LS yet\n");
                        return 4;
                    }
                    if expect_char(srcs, st, 66, n) == 0 { write("names: expected Buffer\n"); return 4; }
                    if expect_char(srcs, st, 117, n) == 0 { write("names: expected Buffer\n"); return 4; }
                    if expect_char(srcs, st, 102, n) == 0 { write("names: expected Buffer\n"); return 4; }
                    if expect_char(srcs, st, 102, n) == 0 { write("names: expected Buffer\n"); return 4; }
                    if expect_char(srcs, st, 101, n) == 0 { write("names: expected Buffer\n"); return 4; }
                    if expect_char(srcs, st, 114, n) == 0 { write("names: expected Buffer\n"); return 4; }
                    if expect_char(srcs, st, 91, n) == 0 { write("names: expected [\n"); return 4; }
                    if expect_char(srcs, st, 73, n) == 0 { write("names: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 110, n) == 0 { write("names: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 116, n) == 0 { write("names: expected Int\n"); return 4; }
                    if expect_char(srcs, st, 93, n) == 0 { write("names: expected ]\n"); return 4; }
                    pe = 9;
                } else {
                    // R2.6-A: a user struct name.  A generic struct template
                    // (`struct S[A, B]`, tmpl nparams bit 7) resolves to its
                    // instance type `120+ii`; otherwise this is a B7 plain
                    // struct and the method-receiver type is `30+si`.
                    let psave = st[0];
                    let pn2 = name_id(srcs, st, ps);
                    let ptm = tmpl_find(ps, pn2);
                    let is_sgen = 0;
                    if ptm >= 0 {
                        if (ps[123001 + ptm * 12 + 1] & 128) != 0 { is_sgen = 1; }
                    }
                    if is_sgen == 1 {
                        // `S[Int, Str]` instance: parse the two type args and
                        // instantiate (reuse the typed-let R2.2 parsing shape).
                        skip(srcs, st, n);
                        if st[0] >= n || srcs[st[0]] != 91 { st[0] = psave; write("names: expected [ for generic struct\n"); return 4; }
                        st[0] = st[0] + 1;
                        let git1 = parse_ty(srcs, st, ps);
                        if st[3] != 0 || git1 == 0 { st[0] = psave; st[3] = 1; write("names: bad generic struct type\n"); return 4; }
                        let git2 = 0;
                        skip(srcs, st, n);
                        if st[0] < n && srcs[st[0]] == 44 {
                            st[0] = st[0] + 1;
                            git2 = parse_ty(srcs, st, ps);
                            if st[3] != 0 || git2 == 0 { st[0] = psave; st[3] = 1; write("names: bad generic struct type\n"); return 4; }
                        }
                        if expect_char(srcs, st, 93, n) == 0 { st[0] = psave; st[3] = 1; write("names: expected ] for generic struct\n"); return 4; }
                        let iix = mk_inst(ps, ptm, git1, git2);
                        if iix < 0 { st[0] = psave; st[3] = 1; write("names: bad generic struct instance\n"); return 4; }
                        pe = 120 + iix;
                    } else {
                        let psi2 = 0 - 1;
                        if st[5] != 0 { psi2 = st_find(ps, pn2); }
                        if psi2 < 0 {
                            st[0] = psave;
                            write("names: unsupported param type\n"); return 4;
                        }
                        pe = 30 + psi2;
                    }
                }
                if vmode == 2 {
                    if is_gen == 1 {
                        write("stage1: E-LS-UNSUPPORTED: ref parameters in generic functions are not implemented in B-LS yet\n");
                        return 4;
                    }
                    if (pe >= 30 && pe < 100) || pe >= 120 {
                        // B7: struct ref parameters copy the caller's bytes in.
                        // R2.6-A: a generic struct instance (120+ii) is treated
                        // the same way - every field is an 8-byte boxed slot, so
                        // the instance size is inst_nvariants*8 (always aligned).
                        let ssz2 = 0;
                        if pe >= 120 { ssz2 = inst_nvariants(ps, pe - 120) * 8; }
                        else { ssz2 = st_size(ps, pe - 30); }
                        if ssz2 == 0 || (ssz2 & 7) != 0 {
                            write("stage1: E-LS-UNSUPPORTED: struct ref parameters need an 8-byte-aligned layout\n");
                            return 4;
                        }
                    } else if pe != 0 && pe != 2 && pe != 1 && pe != 8 && pe != 9 {
                        write("stage1: E-LS-UNSUPPORTED: ref parameters are only implemented for Int/Str/Slice/Buffer/structs in B-LS yet\n");
                        return 4;
                    }
                }
                if ((pe >= 30 && pe < 100) || pe >= 120) && vmode != 2 {
                    // R2.6-A: a generic struct instance (120+ii) may also be
                    // passed by-value (non-ref); it uses the same byte-copy
                    // ABI in the callee prologue.
                    // R2.6-F: a plain B7 struct (30..99) may now be passed by
                    // value too; the prologue copies the caller's bytes into
                    // this frame, so the layout must be 8-byte aligned.
                    let ssz2b = 0;
                    if pe >= 120 { ssz2b = inst_nvariants(ps, pe - 120) * 8; }
                    else { ssz2b = st_size(ps, pe - 30); }
                    if ssz2b == 0 || (ssz2b & 7) != 0 {
                        write("stage1: E-LS-UNSUPPORTED: struct value parameters need an 8-byte-aligned layout\n");
                        return 4;
                    }
                }
                fpelem[pc] = pe;
                fval[pc] = vmode;
                pc = pc + 1;
                skip(srcs, st, n);
                if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
                else if st[0] < n && srcs[st[0]] == 41 { st[0] = st[0] + 1; break; }
                else { write("names: bad params\n"); return 4; }
            }
            if expect_char(srcs, st, 45, n) == 0 { write("slice: expected ->\n"); return 4; }
            if expect_char(srcs, st, 62, n) == 0 { write("slice: expected ->\n"); return 4; }
            skip(srcs, st, n);
            let fretv = 0;
            let ft1 = 0;
            let ft2 = 0;
            let fdesc = 0;
            let fgen = 0;
            let fret_t = 0;
            let frefret = 0;
            if st[0] + 3 <= n && srcs[st[0]] == 114 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 102 && kw_end(srcs, st[0] + 3, n) == 1 {
                frefret = parse_ref_ty(srcs, st, n);
                if frefret == 0 { write("slice: bad ref return type\n"); return 4; }
            } else if st[0] + 6 <= n && srcs[st[0]] == 66 && srcs[st[0] + 1] == 117 && srcs[st[0] + 2] == 102 && srcs[st[0] + 3] == 102 && srcs[st[0] + 4] == 101 && srcs[st[0] + 5] == 114 && kw_end(srcs, st[0] + 6, n) == 1 {
                write("stage1: E-LS-UNSUPPORTED: Buffer[T] type is not implemented in B-LS yet\n");
                return 4;
            }
            let rgpc = gen_peek(srcs, st, ps);
            if frefret != 0 {
            } else if rgpc >= 0 {
                fret_t = 1;
                fdesc = rgpc;
                fgen = 1;
            } else if st[0] < n && srcs[st[0]] == 79 {
                if expect_char(srcs, st, 79, n) == 0 { write("slice: expected Option\n"); return 4; }
                if expect_char(srcs, st, 112, n) == 0 { write("slice: expected Option\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("slice: expected Option\n"); return 4; }
                if expect_char(srcs, st, 105, n) == 0 { write("slice: expected Option\n"); return 4; }
                if expect_char(srcs, st, 111, n) == 0 { write("slice: expected Option\n"); return 4; }
                if expect_char(srcs, st, 110, n) == 0 { write("slice: expected Option\n"); return 4; }
                if expect_char(srcs, st, 91, n) == 0 { write("slice: expected [\n"); return 4; }
                ft1 = parse_ty(srcs, st, ps);
                if st[3] != 0 || ft1 == 0 { write("slice: bad Option type\n"); return 4; }
                if expect_char(srcs, st, 93, n) == 0 { write("slice: expected ]\n"); return 4; }
                fretv = 1;
            } else if st[0] < n && srcs[st[0]] == 82 {
                if expect_char(srcs, st, 82, n) == 0 { write("slice: expected Result\n"); return 4; }
                if expect_char(srcs, st, 101, n) == 0 { write("slice: expected Result\n"); return 4; }
                if expect_char(srcs, st, 115, n) == 0 { write("slice: expected Result\n"); return 4; }
                if expect_char(srcs, st, 117, n) == 0 { write("slice: expected Result\n"); return 4; }
                if expect_char(srcs, st, 108, n) == 0 { write("slice: expected Result\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("slice: expected Result\n"); return 4; }
                if expect_char(srcs, st, 91, n) == 0 { write("slice: expected [\n"); return 4; }
                ft1 = parse_ty(srcs, st, ps);
                if st[3] != 0 || ft1 == 0 { write("slice: bad Result type\n"); return 4; }
                if expect_char(srcs, st, 44, n) == 0 { write("slice: expected ,\n"); return 4; }
                ft2 = parse_ty(srcs, st, ps);
                if st[3] != 0 || ft2 == 0 { write("slice: bad Result type\n"); return 4; }
                if expect_char(srcs, st, 93, n) == 0 { write("slice: expected ]\n"); return 4; }
                fretv = 2;
            } else if st[0] < n && srcs[st[0]] != 73 {
                // R2.6-A: a generic struct template return `S[Int, Str]`
                // resolves to its instance type 120+ii.  Probe the name before
                // falling back to the generic-enum description (parse_user_desc
                // deliberately rejects struct templates at its bit-7 test).
                let rsave = st[0];
                let rnm = name_id(srcs, st, ps);
                let rtm = tmpl_find(ps, rnm);
                let rsg = 0;
                if rtm >= 0 {
                    if (ps[123001 + rtm * 12 + 1] & 128) != 0 { rsg = 1; }
                }
                if rsg == 1 {
                    skip(srcs, st, n);
                    if st[0] >= n || srcs[st[0]] != 91 { st[0] = rsave; write("slice: expected [ for generic struct return\n"); return 4; }
                    st[0] = st[0] + 1;
                    let r1 = parse_ty(srcs, st, ps);
                    if st[3] != 0 || r1 == 0 { st[0] = rsave; st[3] = 1; write("slice: bad generic struct return type\n"); return 4; }
                    let r2 = 0;
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 44 {
                        st[0] = st[0] + 1;
                        r2 = parse_ty(srcs, st, ps);
                        if st[3] != 0 || r2 == 0 { st[0] = rsave; st[3] = 1; write("slice: bad generic struct return type\n"); return 4; }
                    }
                    if expect_char(srcs, st, 93, n) == 0 { st[0] = rsave; st[3] = 1; write("slice: expected ] for generic struct return\n"); return 4; }
                    let rii = mk_inst(ps, rtm, r1, r2);
                    if rii < 0 { st[0] = rsave; st[3] = 1; write("slice: bad generic struct return instance\n"); return 4; }
                    fdesc = 120 + rii;
                    fgen = 1;
                } else {
                    let rpsi = 0 - 1;
                    if st[5] != 0 { rpsi = st_find(ps, rnm); }
                    if rpsi >= 0 {
                        // R2.6-F: plain B7 struct by-value return (`-> Point`).
                        // The callee leaves the address of its copy in rax; the
                        // caller's `let r = f()` copies the fields out.
                        if is_gen == 1 {
                            write("stage1: E-LS-UNSUPPORTED: generic function return type must be a parameter or a scalar/Slice type\n");
                            return 4;
                        }
                        let rssz = st_size(ps, rpsi);
                        if rssz == 0 || (rssz & 7) != 0 {
                            write("stage1: E-LS-UNSUPPORTED: struct value returns need an 8-byte-aligned layout\n");
                            return 4;
                        }
                        fdesc = 30 + rpsi;
                        fgen = 1;
                    } else {
                        st[0] = rsave;
                        fdesc = parse_user_desc(srcs, st, ps);
                        if fdesc <= 0 { write("slice: bad generic return type\n"); return 4; }
                        fgen = 1;
                    }
                }
            } else {
                if expect_char(srcs, st, 73, n) == 0 { write("slice: expected Int\n"); return 4; }
                if expect_char(srcs, st, 110, n) == 0 { write("slice: expected Int\n"); return 4; }
                if expect_char(srcs, st, 116, n) == 0 { write("slice: expected Int\n"); return 4; }
            }
            fret[ctxi[NF]] = fretv;
            fret_t1[ctxi[NF]] = ft1;
            fret_t2[ctxi[NF]] = ft2;
            if frefret != 0 { fret_ty[ctxi[NF]] = frefret; }
            else if fgen == 1 { fret_ty[ctxi[NF]] = fdesc; }
            else if fretv == 1 { fret_ty[ctxi[NF]] = mk_opt_ty(ft1); }
            else if fretv == 2 { fret_ty[ctxi[NF]] = mk_res_ty(ft1, ft2); }
            else { fret_ty[ctxi[NF]] = 1; }
            if is_gen == 1 { ps[120000 + fnm] = 1073741824 | (fret_t << 29) | fret_ty[ctxi[NF]]; }
            else { ps[120000 + fnm] = fret_ty[ctxi[NF]]; }
            skip(srcs, st, n);
            // B4: optional `where A: Bound, ...` clause (bounds are recorded by scan_sigs).
            if st[0] + 5 <= n && srcs[st[0]] == 119 && srcs[st[0] + 1] == 104 && srcs[st[0] + 2] == 101 && srcs[st[0] + 3] == 114 && srcs[st[0] + 4] == 101 && kw_end(srcs, st[0] + 5, n) == 1 {
                st[0] = st[0] + 5;
                while 1 {
                    skip(srcs, st, n);
                    if st[0] >= n || srcs[st[0]] == 123 { break; }
                    if st[0] + 3 <= n && srcs[st[0]] == 101 && srcs[st[0] + 1] == 102 && srcs[st[0] + 2] == 102 && kw_end(srcs, st[0] + 3, n) == 1 { break; }
                    if st[0] + 8 <= n && srcs[st[0]] == 114 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 113 && srcs[st[0] + 3] == 117 && srcs[st[0] + 4] == 105 && srcs[st[0] + 5] == 114 && srcs[st[0] + 6] == 101 && srcs[st[0] + 7] == 115 && kw_end(srcs, st[0] + 8, n) == 1 { break; }
                    if st[0] + 7 <= n && srcs[st[0]] == 101 && srcs[st[0] + 1] == 110 && srcs[st[0] + 2] == 115 && srcs[st[0] + 3] == 117 && srcs[st[0] + 4] == 114 && srcs[st[0] + 5] == 101 && srcs[st[0] + 6] == 115 && kw_end(srcs, st[0] + 7, n) == 1 { break; }
                    let gn = name_id(srcs, st, ps);
                    if st[5] == 0 { write("generic: bad where clause\n"); return 4; }
                    if expect_char(srcs, st, 58, n) == 0 { write("generic: expected :\n"); return 4; }
                    skip(srcs, st, n);
                    let bn = name_id(srcs, st, ps);
                    if st[5] == 0 { write("generic: bad where bound\n"); return 4; }
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
                    else { break; }
                }
                skip(srcs, st, n);
            }
            if st[0] + 3 <= n && srcs[st[0]] == 101 && srcs[st[0] + 1] == 102 && srcs[st[0] + 2] == 102 && kw_end(srcs, st[0] + 3, n) == 1 {
                // B5-10: `eff(read, write, alloc, ...)`; `eff(pure)` is the empty set.
                // Bit 30 marks "has an effect clause".
                if expect_char(srcs, st, 101, n) == 0 { write("eff: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 102, n) == 0 { write("eff: bad keyword\n"); return 4; }
                if expect_char(srcs, st, 102, n) == 0 { write("eff: bad keyword\n"); return 4; }
                skip(srcs, st, n);
                if expect_char(srcs, st, 40, n) == 0 { write("eff: expected (\n"); return 4; }
                let em = 1073741824;
                while 1 {
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 41 { st[0] = st[0] + 1; break; }
                    let estart = st[0];
                    let enm = name_id(srcs, st, ps);
                    if st[5] == 0 { write("eff: bad effect name\n"); return 4; }
                    let ebit = eff_bit(srcs, estart, st[0] - estart);
                    if ebit < 0 { write("eff: unknown effect\n"); return 4; }
                    if ebit == 128 { em = 1073741824; }
                    else { em = em | ebit; }
                    skip(srcs, st, n);
                    if st[0] < n && srcs[st[0]] == 44 { st[0] = st[0] + 1; }
                    else if st[0] < n && srcs[st[0]] == 41 { st[0] = st[0] + 1; break; }
                    else { write("eff: expected )\n"); return 4; }
                }
                ps[131700 + ctxi[NF]] = em;
            }
            if st[0] + 8 <= n && srcs[st[0]] == 114 && srcs[st[0] + 1] == 101 && srcs[st[0] + 2] == 113 && srcs[st[0] + 3] == 117 && srcs[st[0] + 4] == 105 && srcs[st[0] + 5] == 114 && srcs[st[0] + 6] == 101 && srcs[st[0] + 7] == 115 && kw_end(srcs, st[0] + 8, n) == 1 {
                // B5-11: `requires <expr>` - asserted at function entry (exit 73).
                st[0] = st[0] + 8;
                skip(srcs, st, n);
                let rcstart = st[0];
                let rcend = rcstart;
                let rquote = 0;
                while rcend < n {
                    if rquote == 1 {
                        if srcs[rcend] == 92 { rcend = rcend + 1; }
                        else if srcs[rcend] == 34 { rquote = 0; }
                        rcend = rcend + 1;
                    } else if srcs[rcend] == 34 { rquote = 1; rcend = rcend + 1; }
                    else if srcs[rcend] == 123 { break; }
                    else if is_ident_byte(srcs[rcend]) == 0 { rcend = rcend + 1; }
                    else if rcend + 7 <= n && srcs[rcend] == 101 && srcs[rcend + 1] == 110 && srcs[rcend + 2] == 115 && srcs[rcend + 3] == 117 && srcs[rcend + 4] == 114 && srcs[rcend + 5] == 101 && srcs[rcend + 6] == 115 { break; }
                    else if rcend + 3 <= n && srcs[rcend] == 101 && srcs[rcend + 1] == 102 && srcs[rcend + 2] == 102 { break; }
                    else if rcend + 5 <= n && srcs[rcend] == 119 && srcs[rcend + 1] == 104 && srcs[rcend + 2] == 101 && srcs[rcend + 3] == 114 && srcs[rcend + 4] == 101 { break; }
                    else { rcend = rcend + 1; }
                }
                ps[135741] = rcstart;
                ps[135742] = rcend;
                st[0] = rcend;
            }
            if st[0] + 7 <= n && srcs[st[0]] == 101 && srcs[st[0] + 1] == 110 && srcs[st[0] + 2] == 115 && srcs[st[0] + 3] == 117 && srcs[st[0] + 4] == 114 && srcs[st[0] + 5] == 101 && srcs[st[0] + 6] == 115 && kw_end(srcs, st[0] + 7, n) == 1 {
                // B5-11: `ensures <expr>` - asserted before every return (exit 74);
                // `result` is the return value.
                st[0] = st[0] + 7;
                skip(srcs, st, n);
                let ecstart = st[0];
                let ecend = ecstart;
                let equote = 0;
                while ecend < n {
                    if equote == 1 {
                        if srcs[ecend] == 92 { ecend = ecend + 1; }
                        else if srcs[ecend] == 34 { equote = 0; }
                        ecend = ecend + 1;
                    } else if srcs[ecend] == 34 { equote = 1; ecend = ecend + 1; }
                    else if srcs[ecend] == 123 { break; }
                    else if is_ident_byte(srcs[ecend]) == 0 { ecend = ecend + 1; }
                    else if ecend + 3 <= n && srcs[ecend] == 101 && srcs[ecend + 1] == 102 && srcs[ecend + 2] == 102 { break; }
                    else if ecend + 8 <= n && srcs[ecend] == 114 && srcs[ecend + 1] == 101 && srcs[ecend + 2] == 113 && srcs[ecend + 3] == 117 && srcs[ecend + 4] == 105 && srcs[ecend + 5] == 114 && srcs[ecend + 6] == 101 && srcs[ecend + 7] == 115 { break; }
                    else if ecend + 5 <= n && srcs[ecend] == 119 && srcs[ecend + 1] == 104 && srcs[ecend + 2] == 101 && srcs[ecend + 3] == 114 && srcs[ecend + 4] == 101 { break; }
                    else { ecend = ecend + 1; }
                }
                ps[135743] = ecstart;
                ps[135744] = ecend;
                st[0] = ecend;
            }
            if expect_char(srcs, st, 123, n) == 0 { write("slice: expected {\n"); return 4; }

            if ctxi[NF] >= 128 { write("slice: too many functions\n"); return 4; }
            fname[ctxi[NF]] = fnm;
            flabel[ctxi[NF]] = cs[0];
            emit1(c, cs, 85);
            emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 229);
            cs[4] = ctxi[NF];
            st[4] = ctxi[NF];
            ps[125500 + ctxi[NF]] = 0;
            ps[125501 + ctxi[NF]] = 0;
            ps[125502 + ctxi[NF]] = 0;
            st[8] = fret_ty[ctxi[NF]];
            cs[10] = fret_ty[ctxi[NF]];
            cs[11] = fret_t1[ctxi[NF]];
            cs[12] = fret_t2[ctxi[NF]];

            // param stores, Slice uses two consecutive registers
            let reg = 0;
            i = 0;
            while i < pc {
                let pid = fparams[i];
                let pe = fpelem[i];
                if fval[i] == 2 || pe == 0 || pe >= 100 || (pe >= 30 && pe < 100) {
                    let vi0 = var_find_any(ps, pid, ctxi[NF]);
                    let off = 0;
                    if vi0 >= 0 { off = ps[50003 + vi0 * 4]; }
                    else {
                        off = ctxi[DLEN];
                        ctxi[DLEN] = ctxi[DLEN] + 8;
                    }
                    let vi = var_add(ps, pid, ctxi[NF], off, var_span(0, n, fval[i]));
                    if fval[i] == 2 || (pe >= 30 && pe < 100) || pe >= 120 {
                        if pe >= 30 {
                            // B7: struct ref parameter - copy the caller's bytes
                            // into this frame, then register the receiver as an
                            // sv struct variable so `a.x` fields resolve normally.
                            // R2.6-A: a generic struct instance (120+ii) uses the
                            // instance field count for its size and sv sidx
                            // (70+ii, matching the typed-let instantiation); it
                            // may also be passed by-value (fval==0), same ABI.
                            let ssz3 = 0;
                            let svix = 0;
                            if pe >= 120 {
                                ssz3 = inst_nvariants(ps, pe - 120) * 8;
                                svix = 70 + (pe - 120);
                            } else {
                                ssz3 = st_size(ps, pe - 30);
                                svix = pe - 30;
                            }
                            ctxi[DLEN] = off + ssz3;
                            // Inline sv_add to avoid self-compile codegen bug (5-slot call).
                            let sv_packed = off | (n << 31);
                            let sv_c = ps[6400];
                            ps[6401 + sv_c * 4] = pid;
                            ps[6402 + sv_c * 4] = ctxi[NF];
                            ps[6403 + sv_c * 4] = sv_packed;
                            ps[6404 + sv_c * 4] = svix;
                            ps[6400] = sv_c + 1;
                            let w3 = 0;
                            while w3 < ssz3 / 8 {
                                if reg < 4 {
                                    if reg == 0 { emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 71); }
                                    else if reg == 1 { emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 70); }
                                    else if reg == 2 { emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 66); }
                                    else { emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 65); }
                                    emit1(c, cs, w3 * 8);
                                } else {
                                    write("stage1: E-LS-UNSUPPORTED: struct parameters must sit in the first four argument slots
");
                                    return 4;
                                }
                                emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
                                ps[cs[3] + cs[2] * 2] = cs[0];
                                ps[cs[3] + cs[2] * 2 + 1] = off + w3 * 8;
                                cs[2] = cs[2] + 1;
                                emit4(c, cs, 0);
                                w3 = w3 + 1;
                            }
                        } else {
                            let rt = 11;
                            if pe == 2 { rt = 12; }
                            else if pe == 1 { rt = 13; }
                            else if pe == 8 { rt = 14; }
                            else if pe == 9 { rt = 15; }
                            var_set_ty(ps, vi, rt);
                            // B5-8: a `ref` parameter is a reborrow from the caller,
                            // so it may outlive this function (origin 0).
                            if vi < 4000 { ps[136000 + vi] = n << 1; }
                        }
                    }
                    else if pe >= 100 { var_set_ty(ps, vi, pe); }
                    else { var_set_ty(ps, vi, 1); }
                    // R2.6-A fix: only by-value generic structs (pe>=120) skip
                    // the single-register store (their copy prologue already
                    // ran).  Ref scalars (fval==2, pe<30) MUST still store the
                    // incoming register: the A1 condition dropped that store
                    // and segfaulted every `ref Int` callee.
                    if pe < 30 || (pe >= 100 && pe < 120) {
                        if reg == 0 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 61); }
                        else if reg == 1 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 53); }
                        else if reg == 2 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21); }
                        else if reg == 3 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 13); }
                        else if reg == 4 { emit1(c, cs, 76); emit1(c, cs, 137); emit1(c, cs, 5); }
                        else { emit1(c, cs, 76); emit1(c, cs, 137); emit1(c, cs, 13); }
                        ps[cs[3] + cs[2] * 2] = cs[0];
                        ps[cs[3] + cs[2] * 2 + 1] = off;
                        cs[2] = cs[2] + 1;
                        emit4(c, cs, 0);
                    }
                    reg = reg + 1;
                } else if pe == 2 {
                    let soff = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 24;
                    str_add(ps, pid, ctxi[NF], soff);
                    let k = 0;
                    while k < 3 {
                        if reg == 0 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 61); }
                        else if reg == 1 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 53); }
                        else if reg == 2 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21); }
                        else if reg == 3 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 13); }
                        else if reg == 4 { emit1(c, cs, 76); emit1(c, cs, 137); emit1(c, cs, 5); }
                        else { emit1(c, cs, 76); emit1(c, cs, 137); emit1(c, cs, 13); }
                        ps[cs[3] + cs[2] * 2] = cs[0];
                        ps[cs[3] + cs[2] * 2 + 1] = soff + k * 8;
                        cs[2] = cs[2] + 1;
                        emit4(c, cs, 0);
                        reg = reg + 1;
                        k = k + 1;
                    }
                } else {
                    let soff = ctxi[DLEN];
                    ctxi[DLEN] = ctxi[DLEN] + 16;
                    add_sl(ps, pid, soff | (pe << 31) | (ctxi[NF] << 35));
                    let k = 0;
                    while k < 2 {
                        if reg == 0 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 61); }
                        else if reg == 1 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 53); }
                        else if reg == 2 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21); }
                        else if reg == 3 { emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 13); }
                        else if reg == 4 { emit1(c, cs, 76); emit1(c, cs, 137); emit1(c, cs, 5); }
                        else { emit1(c, cs, 76); emit1(c, cs, 137); emit1(c, cs, 13); }
                        ps[cs[3] + cs[2] * 2] = cs[0];
                        ps[cs[3] + cs[2] * 2 + 1] = soff + k * 8;
                        cs[2] = cs[2] + 1;
                        emit4(c, cs, 0);
                        reg = reg + 1;
                        k = k + 1;
                    }
                }
                i = i + 1;
            }

            // B5-11: reserve the `result` slot and assert `requires` at entry.
            if ps[135743] != ps[135744] {
                ps[135746] = ctxi[DLEN];
                ctxi[DLEN] = ctxi[DLEN] + 8;
            }
            if ps[135741] != ps[135742] {
                let rsave0 = st[0];
                st[0] = ps[135741]; st[1] = ps[135742]; st[2] = 0; st[3] = 0; st[12] = ctxi[DLEN];
                parse_expr(srcs, st, ps);
                ctxi[DLEN] = st[12];
                if st[3] != 0 { write("requires: bad expression\n"); return 4; }
                cs[1] = st[2];
                emit_expr(c, cs, ps);
                emit1(c, cs, 72); emit1(c, cs, 133); emit1(c, cs, 192); // test eax,eax
                emit1(c, cs, 15); emit1(c, cs, 133);
                let rqj = cs[0]; emit4(c, cs, 0);
                emit1(c, cs, ps[262014]); emit4(c, cs, ps[262009]);
                emit1(c, cs, 191); emit4(c, cs, 73);
                emit1(c, cs, ps[262015]); emit1(c, cs, ps[262016]);
                patch_jump(c, rqj, cs[0]);
                st[0] = rsave0;
                st[1] = n;
            }

            ctxi[HAVE_RET] = 0;
            ps[131960] = 0;
            ctxi[CD] = 0;
            ctxi[NBRK] = 0;
            ctxi[RDEPTH] = 0;
            let body_after = scan_block_end(srcs, st[0] - 1, n);
            if body_after < 0 { write("slice: bad body\n"); return 4; }
            let eb = emit_stmt_list(mem, ps, n);
            if eb != 0 { return eb; }
            st[0] = body_after;
            if ctxi[HAVE_RET] == 0 {
                emit1(c, cs, 72); emit1(c, cs, 49); emit1(c, cs, 192);
                emit_ret(c, cs);
            }
            // B5-10: declared effects must cover the body; alloc/unsafe need a Cap token.
            let dcl = ps[131700 + ctxi[NF]];
            if dcl != 0 && ps[135700] == 0 {
                // Boundary effects (alloc/panic/spawn/unsafe = 4|16|32|64 = 116)
                // must be declared; read/write/io are internal and inferred.
                let miss = ps[131960] & 116 & (116 - (dcl & 116));
                if miss != 0 {
                    write("stage1: E-LS-EFFECT: ");
                    diag_pos(srcs, body_after - 1, 0);
                    write("function body has an effect not declared in its eff(...) clause\n");
                    write("  fix-it: declare ");
                    if (miss & 4) != 0 { write("alloc "); }
                    if (miss & 16) != 0 { write("panic "); }
                    if (miss & 32) != 0 { write("spawn "); }
                    if (miss & 64) != 0 { write("unsafe "); }
                    write("in the eff(...) clause\n");
                    return 4;
                }
                let needcap = dcl & 68;
                let misshave = needcap & (68 - (ps[131830 + ctxi[NF]] & 68));
                if misshave != 0 {
                    write("stage1: E-LS-CAP: ");
                    diag_pos(srcs, body_after - 1, 0);
                    write("eff(...) alloc/io/unsafe needs a matching Cap[...] parameter\n");
                    write("  fix-it: add parameter(s) ");
                    if (misshave & 4) != 0 { write("c: Cap[Alloc] "); }
                    if (misshave & 64) != 0 { write("u: Cap[Unsafe] "); }
                    write("and pass them from callers\n");
                    return 4;
                }
            }
            if ps[125500 + ctxi[NF]] != 0 { ps[120000 + fnm] = ps[120000 + fnm] | 268435456; }
            if ps[125501 + ctxi[NF]] != 0 { ps[120000 + fnm] = ps[120000 + fnm] | 134217728; }
            if ps[125502 + ctxi[NF]] != 0 { ps[120000 + fnm] = ps[120000 + fnm] | 67108864; }
            ctxi[NF] = ctxi[NF] + 1;
            }
        }
    }
    return 0;
}

fn main() -> Int {
    // B0.3b-2: source + code + data share one buffer so emit_body only needs
    // one Slice[U8] argument (the ABI has 6 argument slots, and each Slice
    // consumes two).
    let membuf: Array[U8, 2293760] = Array.zeroed();
    let out: Array[U8, 1900000] = Array.zeroed();
    let genop_str: Array[U8, 2640] = Array.zeroed();
    let genop_bytes = 2640;
    genop_str[0] = 139;
    genop_str[1] = 7;
    genop_str[2] = 59;
    genop_str[3] = 6;
    genop_str[4] = 15;
    genop_str[5] = 133;
    genop_str[6] = 114;
    genop_str[7] = 4;
    genop_str[8] = 0;
    genop_str[9] = 0;
    genop_str[10] = 131;
    genop_str[11] = 248;
    genop_str[12] = 3;
    genop_str[13] = 116;
    genop_str[14] = 23;
    genop_str[15] = 131;
    genop_str[16] = 248;
    genop_str[17] = 4;
    genop_str[18] = 15;
    genop_str[19] = 132;
    genop_str[20] = 100;
    genop_str[21] = 2;
    genop_str[22] = 0;
    genop_str[23] = 0;
    genop_str[24] = 131;
    genop_str[25] = 248;
    genop_str[26] = 5;
    genop_str[27] = 15;
    genop_str[28] = 132;
    genop_str[29] = 91;
    genop_str[30] = 2;
    genop_str[31] = 0;
    genop_str[32] = 0;
    genop_str[33] = 233;
    genop_str[34] = 86;
    genop_str[35] = 4;
    genop_str[36] = 0;
    genop_str[37] = 0;
    genop_str[38] = 131;
    genop_str[39] = 250;
    genop_str[40] = 1;
    genop_str[41] = 116;
    genop_str[42] = 23;
    genop_str[43] = 131;
    genop_str[44] = 250;
    genop_str[45] = 6;
    genop_str[46] = 15;
    genop_str[47] = 130;
    genop_str[48] = 72;
    genop_str[49] = 4;
    genop_str[50] = 0;
    genop_str[51] = 0;
    genop_str[52] = 131;
    genop_str[53] = 250;
    genop_str[54] = 11;
    genop_str[55] = 15;
    genop_str[56] = 135;
    genop_str[57] = 63;
    genop_str[58] = 4;
    genop_str[59] = 0;
    genop_str[60] = 0;
    genop_str[61] = 233;
    genop_str[62] = 203;
    genop_str[63] = 0;
    genop_str[64] = 0;
    genop_str[65] = 0;
    genop_str[66] = 76;
    genop_str[67] = 139;
    genop_str[68] = 87;
    genop_str[69] = 8;
    genop_str[70] = 76;
    genop_str[71] = 139;
    genop_str[72] = 95;
    genop_str[73] = 16;
    genop_str[74] = 76;
    genop_str[75] = 139;
    genop_str[76] = 119;
    genop_str[77] = 24;
    genop_str[78] = 76;
    genop_str[79] = 139;
    genop_str[80] = 102;
    genop_str[81] = 8;
    genop_str[82] = 76;
    genop_str[83] = 139;
    genop_str[84] = 110;
    genop_str[85] = 16;
    genop_str[86] = 72;
    genop_str[87] = 139;
    genop_str[88] = 70;
    genop_str[89] = 24;
    genop_str[90] = 73;
    genop_str[91] = 1;
    genop_str[92] = 198;
    genop_str[93] = 76;
    genop_str[94] = 137;
    genop_str[95] = 219;
    genop_str[96] = 76;
    genop_str[97] = 1;
    genop_str[98] = 235;
    genop_str[99] = 72;
    genop_str[100] = 137;
    genop_str[101] = 216;
    genop_str[102] = 72;
    genop_str[103] = 131;
    genop_str[104] = 192;
    genop_str[105] = 7;
    genop_str[106] = 72;
    genop_str[107] = 131;
    genop_str[108] = 224;
    genop_str[109] = 248;
    genop_str[110] = 77;
    genop_str[111] = 139;
    genop_str[112] = 56;
    genop_str[113] = 76;
    genop_str[114] = 137;
    genop_str[115] = 250;
    genop_str[116] = 72;
    genop_str[117] = 1;
    genop_str[118] = 194;
    genop_str[119] = 73;
    genop_str[120] = 59;
    genop_str[121] = 17;
    genop_str[122] = 119;
    genop_str[123] = 109;
    genop_str[124] = 73;
    genop_str[125] = 137;
    genop_str[126] = 16;
    genop_str[127] = 72;
    genop_str[128] = 137;
    genop_str[129] = 208;
    genop_str[130] = 73;
    genop_str[131] = 43;
    genop_str[132] = 64;
    genop_str[133] = 248;
    genop_str[134] = 73;
    genop_str[135] = 59;
    genop_str[136] = 65;
    genop_str[137] = 8;
    genop_str[138] = 118;
    genop_str[139] = 4;
    genop_str[140] = 73;
    genop_str[141] = 137;
    genop_str[142] = 65;
    genop_str[143] = 8;
    genop_str[144] = 73;
    genop_str[145] = 139;
    genop_str[146] = 65;
    genop_str[147] = 16;
    genop_str[148] = 72;
    genop_str[149] = 131;
    genop_str[150] = 192;
    genop_str[151] = 1;
    genop_str[152] = 73;
    genop_str[153] = 137;
    genop_str[154] = 65;
    genop_str[155] = 16;
    genop_str[156] = 76;
    genop_str[157] = 137;
    genop_str[158] = 255;
    genop_str[159] = 76;
    genop_str[160] = 137;
    genop_str[161] = 214;
    genop_str[162] = 76;
    genop_str[163] = 137;
    genop_str[164] = 218;
    genop_str[165] = 72;
    genop_str[166] = 133;
    genop_str[167] = 210;
    genop_str[168] = 116;
    genop_str[169] = 15;
    genop_str[170] = 138;
    genop_str[171] = 6;
    genop_str[172] = 136;
    genop_str[173] = 7;
    genop_str[174] = 72;
    genop_str[175] = 255;
    genop_str[176] = 198;
    genop_str[177] = 72;
    genop_str[178] = 255;
    genop_str[179] = 199;
    genop_str[180] = 72;
    genop_str[181] = 255;
    genop_str[182] = 202;
    genop_str[183] = 235;
    genop_str[184] = 236;
    genop_str[185] = 76;
    genop_str[186] = 137;
    genop_str[187] = 230;
    genop_str[188] = 76;
    genop_str[189] = 137;
    genop_str[190] = 234;
    genop_str[191] = 72;
    genop_str[192] = 133;
    genop_str[193] = 210;
    genop_str[194] = 116;
    genop_str[195] = 15;
    genop_str[196] = 138;
    genop_str[197] = 6;
    genop_str[198] = 136;
    genop_str[199] = 7;
    genop_str[200] = 72;
    genop_str[201] = 255;
    genop_str[202] = 198;
    genop_str[203] = 72;
    genop_str[204] = 255;
    genop_str[205] = 199;
    genop_str[206] = 72;
    genop_str[207] = 255;
    genop_str[208] = 202;
    genop_str[209] = 235;
    genop_str[210] = 236;
    genop_str[211] = 199;
    genop_str[212] = 1;
    genop_str[213] = 3;
    genop_str[214] = 0;
    genop_str[215] = 0;
    genop_str[216] = 0;
    genop_str[217] = 76;
    genop_str[218] = 137;
    genop_str[219] = 121;
    genop_str[220] = 8;
    genop_str[221] = 72;
    genop_str[222] = 137;
    genop_str[223] = 89;
    genop_str[224] = 16;
    genop_str[225] = 76;
    genop_str[226] = 137;
    genop_str[227] = 113;
    genop_str[228] = 24;
    genop_str[229] = 72;
    genop_str[230] = 137;
    genop_str[231] = 200;
    genop_str[232] = 195;
    genop_str[233] = 73;
    genop_str[234] = 139;
    genop_str[235] = 65;
    genop_str[236] = 24;
    genop_str[237] = 72;
    genop_str[238] = 131;
    genop_str[239] = 192;
    genop_str[240] = 1;
    genop_str[241] = 73;
    genop_str[242] = 137;
    genop_str[243] = 65;
    genop_str[244] = 24;
    genop_str[245] = 199;
    genop_str[246] = 1;
    genop_str[247] = 9;
    genop_str[248] = 0;
    genop_str[249] = 0;
    genop_str[250] = 0;
    genop_str[251] = 49;
    genop_str[252] = 192;
    genop_str[253] = 72;
    genop_str[254] = 137;
    genop_str[255] = 65;
    genop_str[256] = 8;
    genop_str[257] = 72;
    genop_str[258] = 137;
    genop_str[259] = 65;
    genop_str[260] = 16;
    genop_str[261] = 72;
    genop_str[262] = 137;
    genop_str[263] = 65;
    genop_str[264] = 24;
    genop_str[265] = 72;
    genop_str[266] = 137;
    genop_str[267] = 200;
    genop_str[268] = 195;
    genop_str[269] = 76;
    genop_str[270] = 139;
    genop_str[271] = 71;
    genop_str[272] = 8;
    genop_str[273] = 72;
    genop_str[274] = 139;
    genop_str[275] = 71;
    genop_str[276] = 16;
    genop_str[277] = 76;
    genop_str[278] = 1;
    genop_str[279] = 192;
    genop_str[280] = 73;
    genop_str[281] = 137;
    genop_str[282] = 193;
    genop_str[283] = 76;
    genop_str[284] = 139;
    genop_str[285] = 86;
    genop_str[286] = 8;
    genop_str[287] = 72;
    genop_str[288] = 139;
    genop_str[289] = 70;
    genop_str[290] = 16;
    genop_str[291] = 76;
    genop_str[292] = 1;
    genop_str[293] = 208;
    genop_str[294] = 73;
    genop_str[295] = 137;
    genop_str[296] = 195;
    genop_str[297] = 77;
    genop_str[298] = 57;
    genop_str[299] = 200;
    genop_str[300] = 15;
    genop_str[301] = 131;
    genop_str[302] = 31;
    genop_str[303] = 1;
    genop_str[304] = 0;
    genop_str[305] = 0;
    genop_str[306] = 77;
    genop_str[307] = 57;
    genop_str[308] = 218;
    genop_str[309] = 15;
    genop_str[310] = 131;
    genop_str[311] = 29;
    genop_str[312] = 1;
    genop_str[313] = 0;
    genop_str[314] = 0;
    genop_str[315] = 65;
    genop_str[316] = 15;
    genop_str[317] = 182;
    genop_str[318] = 0;
    genop_str[319] = 73;
    genop_str[320] = 255;
    genop_str[321] = 192;
    genop_str[322] = 61;
    genop_str[323] = 128;
    genop_str[324] = 0;
    genop_str[325] = 0;
    genop_str[326] = 0;
    genop_str[327] = 114;
    genop_str[328] = 117;
    genop_str[329] = 61;
    genop_str[330] = 224;
    genop_str[331] = 0;
    genop_str[332] = 0;
    genop_str[333] = 0;
    genop_str[334] = 114;
    genop_str[335] = 57;
    genop_str[336] = 61;
    genop_str[337] = 240;
    genop_str[338] = 0;
    genop_str[339] = 0;
    genop_str[340] = 0;
    genop_str[341] = 114;
    genop_str[342] = 70;
    genop_str[343] = 131;
    genop_str[344] = 224;
    genop_str[345] = 7;
    genop_str[346] = 193;
    genop_str[347] = 224;
    genop_str[348] = 6;
    genop_str[349] = 65;
    genop_str[350] = 15;
    genop_str[351] = 182;
    genop_str[352] = 8;
    genop_str[353] = 73;
    genop_str[354] = 255;
    genop_str[355] = 192;
    genop_str[356] = 131;
    genop_str[357] = 225;
    genop_str[358] = 63;
    genop_str[359] = 9;
    genop_str[360] = 200;
    genop_str[361] = 193;
    genop_str[362] = 224;
    genop_str[363] = 6;
    genop_str[364] = 65;
    genop_str[365] = 15;
    genop_str[366] = 182;
    genop_str[367] = 8;
    genop_str[368] = 73;
    genop_str[369] = 255;
    genop_str[370] = 192;
    genop_str[371] = 131;
    genop_str[372] = 225;
    genop_str[373] = 63;
    genop_str[374] = 9;
    genop_str[375] = 200;
    genop_str[376] = 193;
    genop_str[377] = 224;
    genop_str[378] = 6;
    genop_str[379] = 65;
    genop_str[380] = 15;
    genop_str[381] = 182;
    genop_str[382] = 8;
    genop_str[383] = 73;
    genop_str[384] = 255;
    genop_str[385] = 192;
    genop_str[386] = 131;
    genop_str[387] = 225;
    genop_str[388] = 63;
    genop_str[389] = 9;
    genop_str[390] = 200;
    genop_str[391] = 235;
    genop_str[392] = 53;
    genop_str[393] = 131;
    genop_str[394] = 224;
    genop_str[395] = 31;
    genop_str[396] = 193;
    genop_str[397] = 224;
    genop_str[398] = 6;
    genop_str[399] = 65;
    genop_str[400] = 15;
    genop_str[401] = 182;
    genop_str[402] = 8;
    genop_str[403] = 73;
    genop_str[404] = 255;
    genop_str[405] = 192;
    genop_str[406] = 131;
    genop_str[407] = 225;
    genop_str[408] = 63;
    genop_str[409] = 9;
    genop_str[410] = 200;
    genop_str[411] = 235;
    genop_str[412] = 33;
    genop_str[413] = 131;
    genop_str[414] = 224;
    genop_str[415] = 15;
    genop_str[416] = 193;
    genop_str[417] = 224;
    genop_str[418] = 6;
    genop_str[419] = 65;
    genop_str[420] = 15;
    genop_str[421] = 182;
    genop_str[422] = 8;
    genop_str[423] = 73;
    genop_str[424] = 255;
    genop_str[425] = 192;
    genop_str[426] = 131;
    genop_str[427] = 225;
    genop_str[428] = 63;
    genop_str[429] = 9;
    genop_str[430] = 200;
    genop_str[431] = 193;
    genop_str[432] = 224;
    genop_str[433] = 6;
    genop_str[434] = 65;
    genop_str[435] = 15;
    genop_str[436] = 182;
    genop_str[437] = 8;
    genop_str[438] = 73;
    genop_str[439] = 255;
    genop_str[440] = 192;
    genop_str[441] = 131;
    genop_str[442] = 225;
    genop_str[443] = 63;
    genop_str[444] = 9;
    genop_str[445] = 200;
    genop_str[446] = 65;
    genop_str[447] = 137;
    genop_str[448] = 196;
    genop_str[449] = 65;
    genop_str[450] = 15;
    genop_str[451] = 182;
    genop_str[452] = 2;
    genop_str[453] = 73;
    genop_str[454] = 255;
    genop_str[455] = 194;
    genop_str[456] = 61;
    genop_str[457] = 128;
    genop_str[458] = 0;
    genop_str[459] = 0;
    genop_str[460] = 0;
    genop_str[461] = 114;
    genop_str[462] = 117;
    genop_str[463] = 61;
    genop_str[464] = 224;
    genop_str[465] = 0;
    genop_str[466] = 0;
    genop_str[467] = 0;
    genop_str[468] = 114;
    genop_str[469] = 57;
    genop_str[470] = 61;
    genop_str[471] = 240;
    genop_str[472] = 0;
    genop_str[473] = 0;
    genop_str[474] = 0;
    genop_str[475] = 114;
    genop_str[476] = 70;
    genop_str[477] = 131;
    genop_str[478] = 224;
    genop_str[479] = 7;
    genop_str[480] = 193;
    genop_str[481] = 224;
    genop_str[482] = 6;
    genop_str[483] = 65;
    genop_str[484] = 15;
    genop_str[485] = 182;
    genop_str[486] = 10;
    genop_str[487] = 73;
    genop_str[488] = 255;
    genop_str[489] = 194;
    genop_str[490] = 131;
    genop_str[491] = 225;
    genop_str[492] = 63;
    genop_str[493] = 9;
    genop_str[494] = 200;
    genop_str[495] = 193;
    genop_str[496] = 224;
    genop_str[497] = 6;
    genop_str[498] = 65;
    genop_str[499] = 15;
    genop_str[500] = 182;
    genop_str[501] = 10;
    genop_str[502] = 73;
    genop_str[503] = 255;
    genop_str[504] = 194;
    genop_str[505] = 131;
    genop_str[506] = 225;
    genop_str[507] = 63;
    genop_str[508] = 9;
    genop_str[509] = 200;
    genop_str[510] = 193;
    genop_str[511] = 224;
    genop_str[512] = 6;
    genop_str[513] = 65;
    genop_str[514] = 15;
    genop_str[515] = 182;
    genop_str[516] = 10;
    genop_str[517] = 73;
    genop_str[518] = 255;
    genop_str[519] = 194;
    genop_str[520] = 131;
    genop_str[521] = 225;
    genop_str[522] = 63;
    genop_str[523] = 9;
    genop_str[524] = 200;
    genop_str[525] = 235;
    genop_str[526] = 53;
    genop_str[527] = 131;
    genop_str[528] = 224;
    genop_str[529] = 31;
    genop_str[530] = 193;
    genop_str[531] = 224;
    genop_str[532] = 6;
    genop_str[533] = 65;
    genop_str[534] = 15;
    genop_str[535] = 182;
    genop_str[536] = 10;
    genop_str[537] = 73;
    genop_str[538] = 255;
    genop_str[539] = 194;
    genop_str[540] = 131;
    genop_str[541] = 225;
    genop_str[542] = 63;
    genop_str[543] = 9;
    genop_str[544] = 200;
    genop_str[545] = 235;
    genop_str[546] = 33;
    genop_str[547] = 131;
    genop_str[548] = 224;
    genop_str[549] = 15;
    genop_str[550] = 193;
    genop_str[551] = 224;
    genop_str[552] = 6;
    genop_str[553] = 65;
    genop_str[554] = 15;
    genop_str[555] = 182;
    genop_str[556] = 10;
    genop_str[557] = 73;
    genop_str[558] = 255;
    genop_str[559] = 194;
    genop_str[560] = 131;
    genop_str[561] = 225;
    genop_str[562] = 63;
    genop_str[563] = 9;
    genop_str[564] = 200;
    genop_str[565] = 193;
    genop_str[566] = 224;
    genop_str[567] = 6;
    genop_str[568] = 65;
    genop_str[569] = 15;
    genop_str[570] = 182;
    genop_str[571] = 10;
    genop_str[572] = 73;
    genop_str[573] = 255;
    genop_str[574] = 194;
    genop_str[575] = 131;
    genop_str[576] = 225;
    genop_str[577] = 63;
    genop_str[578] = 9;
    genop_str[579] = 200;
    genop_str[580] = 65;
    genop_str[581] = 137;
    genop_str[582] = 197;
    genop_str[583] = 69;
    genop_str[584] = 57;
    genop_str[585] = 236;
    genop_str[586] = 117;
    genop_str[587] = 14;
    genop_str[588] = 233;
    genop_str[589] = 216;
    genop_str[590] = 254;
    genop_str[591] = 255;
    genop_str[592] = 255;
    genop_str[593] = 77;
    genop_str[594] = 57;
    genop_str[595] = 218;
    genop_str[596] = 114;
    genop_str[597] = 8;
    genop_str[598] = 235;
    genop_str[599] = 28;
    genop_str[600] = 235;
    genop_str[601] = 15;
    genop_str[602] = 124;
    genop_str[603] = 2;
    genop_str[604] = 235;
    genop_str[605] = 11;
    genop_str[606] = 65;
    genop_str[607] = 190;
    genop_str[608] = 255;
    genop_str[609] = 255;
    genop_str[610] = 255;
    genop_str[611] = 255;
    genop_str[612] = 233;
    genop_str[613] = 194;
    genop_str[614] = 1;
    genop_str[615] = 0;
    genop_str[616] = 0;
    genop_str[617] = 65;
    genop_str[618] = 190;
    genop_str[619] = 1;
    genop_str[620] = 0;
    genop_str[621] = 0;
    genop_str[622] = 0;
    genop_str[623] = 233;
    genop_str[624] = 183;
    genop_str[625] = 1;
    genop_str[626] = 0;
    genop_str[627] = 0;
    genop_str[628] = 69;
    genop_str[629] = 49;
    genop_str[630] = 246;
    genop_str[631] = 233;
    genop_str[632] = 175;
    genop_str[633] = 1;
    genop_str[634] = 0;
    genop_str[635] = 0;
    genop_str[636] = 131;
    genop_str[637] = 250;
    genop_str[638] = 31;
    genop_str[639] = 116;
    genop_str[640] = 32;
    genop_str[641] = 131;
    genop_str[642] = 250;
    genop_str[643] = 32;
    genop_str[644] = 15;
    genop_str[645] = 132;
    genop_str[646] = 177;
    genop_str[647] = 0;
    genop_str[648] = 0;
    genop_str[649] = 0;
    genop_str[650] = 131;
    genop_str[651] = 250;
    genop_str[652] = 6;
    genop_str[653] = 15;
    genop_str[654] = 130;
    genop_str[655] = 233;
    genop_str[656] = 1;
    genop_str[657] = 0;
    genop_str[658] = 0;
    genop_str[659] = 131;
    genop_str[660] = 250;
    genop_str[661] = 11;
    genop_str[662] = 15;
    genop_str[663] = 135;
    genop_str[664] = 224;
    genop_str[665] = 1;
    genop_str[666] = 0;
    genop_str[667] = 0;
    genop_str[668] = 233;
    genop_str[669] = 22;
    genop_str[670] = 1;
    genop_str[671] = 0;
    genop_str[672] = 0;
    genop_str[673] = 68;
    genop_str[674] = 139;
    genop_str[675] = 47;
    genop_str[676] = 68;
    genop_str[677] = 59;
    genop_str[678] = 46;
    genop_str[679] = 15;
    genop_str[680] = 133;
    genop_str[681] = 207;
    genop_str[682] = 1;
    genop_str[683] = 0;
    genop_str[684] = 0;
    genop_str[685] = 68;
    genop_str[686] = 59;
    genop_str[687] = 41;
    genop_str[688] = 15;
    genop_str[689] = 133;
    genop_str[690] = 198;
    genop_str[691] = 1;
    genop_str[692] = 0;
    genop_str[693] = 0;
    genop_str[694] = 76;
    genop_str[695] = 139;
    genop_str[696] = 87;
    genop_str[697] = 8;
    genop_str[698] = 76;
    genop_str[699] = 139;
    genop_str[700] = 95;
    genop_str[701] = 16;
    genop_str[702] = 76;
    genop_str[703] = 139;
    genop_str[704] = 102;
    genop_str[705] = 8;
    genop_str[706] = 76;
    genop_str[707] = 139;
    genop_str[708] = 118;
    genop_str[709] = 16;
    genop_str[710] = 76;
    genop_str[711] = 139;
    genop_str[712] = 121;
    genop_str[713] = 8;
    genop_str[714] = 72;
    genop_str[715] = 139;
    genop_str[716] = 89;
    genop_str[717] = 16;
    genop_str[718] = 76;
    genop_str[719] = 137;
    genop_str[720] = 216;
    genop_str[721] = 76;
    genop_str[722] = 1;
    genop_str[723] = 240;
    genop_str[724] = 72;
    genop_str[725] = 57;
    genop_str[726] = 216;
    genop_str[727] = 119;
    genop_str[728] = 85;
    genop_str[729] = 76;
    genop_str[730] = 137;
    genop_str[731] = 255;
    genop_str[732] = 76;
    genop_str[733] = 137;
    genop_str[734] = 214;
    genop_str[735] = 76;
    genop_str[736] = 137;
    genop_str[737] = 218;
    genop_str[738] = 65;
    genop_str[739] = 131;
    genop_str[740] = 253;
    genop_str[741] = 4;
    genop_str[742] = 116;
    genop_str[743] = 4;
    genop_str[744] = 72;
    genop_str[745] = 107;
    genop_str[746] = 210;
    genop_str[747] = 8;
    genop_str[748] = 72;
    genop_str[749] = 133;
    genop_str[750] = 210;
    genop_str[751] = 116;
    genop_str[752] = 15;
    genop_str[753] = 138;
    genop_str[754] = 6;
    genop_str[755] = 136;
    genop_str[756] = 7;
    genop_str[757] = 72;
    genop_str[758] = 255;
    genop_str[759] = 198;
    genop_str[760] = 72;
    genop_str[761] = 255;
    genop_str[762] = 199;
    genop_str[763] = 72;
    genop_str[764] = 255;
    genop_str[765] = 202;
    genop_str[766] = 235;
    genop_str[767] = 236;
    genop_str[768] = 76;
    genop_str[769] = 137;
    genop_str[770] = 230;
    genop_str[771] = 76;
    genop_str[772] = 137;
    genop_str[773] = 242;
    genop_str[774] = 65;
    genop_str[775] = 131;
    genop_str[776] = 253;
    genop_str[777] = 4;
    genop_str[778] = 116;
    genop_str[779] = 4;
    genop_str[780] = 72;
    genop_str[781] = 107;
    genop_str[782] = 210;
    genop_str[783] = 8;
    genop_str[784] = 72;
    genop_str[785] = 133;
    genop_str[786] = 210;
    genop_str[787] = 116;
    genop_str[788] = 15;
    genop_str[789] = 138;
    genop_str[790] = 6;
    genop_str[791] = 136;
    genop_str[792] = 7;
    genop_str[793] = 72;
    genop_str[794] = 255;
    genop_str[795] = 198;
    genop_str[796] = 72;
    genop_str[797] = 255;
    genop_str[798] = 199;
    genop_str[799] = 72;
    genop_str[800] = 255;
    genop_str[801] = 202;
    genop_str[802] = 235;
    genop_str[803] = 236;
    genop_str[804] = 76;
    genop_str[805] = 137;
    genop_str[806] = 248;
    genop_str[807] = 76;
    genop_str[808] = 137;
    genop_str[809] = 218;
    genop_str[810] = 76;
    genop_str[811] = 1;
    genop_str[812] = 242;
    genop_str[813] = 195;
    genop_str[814] = 199;
    genop_str[815] = 1;
    genop_str[816] = 9;
    genop_str[817] = 0;
    genop_str[818] = 0;
    genop_str[819] = 0;
    genop_str[820] = 76;
    genop_str[821] = 137;
    genop_str[822] = 248;
    genop_str[823] = 72;
    genop_str[824] = 137;
    genop_str[825] = 218;
    genop_str[826] = 195;
    genop_str[827] = 68;
    genop_str[828] = 139;
    genop_str[829] = 47;
    genop_str[830] = 68;
    genop_str[831] = 59;
    genop_str[832] = 41;
    genop_str[833] = 15;
    genop_str[834] = 133;
    genop_str[835] = 53;
    genop_str[836] = 1;
    genop_str[837] = 0;
    genop_str[838] = 0;
    genop_str[839] = 76;
    genop_str[840] = 139;
    genop_str[841] = 87;
    genop_str[842] = 8;
    genop_str[843] = 76;
    genop_str[844] = 139;
    genop_str[845] = 95;
    genop_str[846] = 16;
    genop_str[847] = 76;
    genop_str[848] = 139;
    genop_str[849] = 102;
    genop_str[850] = 8;
    genop_str[851] = 76;
    genop_str[852] = 139;
    genop_str[853] = 121;
    genop_str[854] = 8;
    genop_str[855] = 72;
    genop_str[856] = 139;
    genop_str[857] = 89;
    genop_str[858] = 16;
    genop_str[859] = 76;
    genop_str[860] = 137;
    genop_str[861] = 216;
    genop_str[862] = 72;
    genop_str[863] = 255;
    genop_str[864] = 192;
    genop_str[865] = 72;
    genop_str[866] = 57;
    genop_str[867] = 216;
    genop_str[868] = 119;
    genop_str[869] = 68;
    genop_str[870] = 76;
    genop_str[871] = 137;
    genop_str[872] = 255;
    genop_str[873] = 76;
    genop_str[874] = 137;
    genop_str[875] = 214;
    genop_str[876] = 76;
    genop_str[877] = 137;
    genop_str[878] = 218;
    genop_str[879] = 65;
    genop_str[880] = 131;
    genop_str[881] = 253;
    genop_str[882] = 4;
    genop_str[883] = 116;
    genop_str[884] = 4;
    genop_str[885] = 72;
    genop_str[886] = 107;
    genop_str[887] = 210;
    genop_str[888] = 8;
    genop_str[889] = 72;
    genop_str[890] = 133;
    genop_str[891] = 210;
    genop_str[892] = 116;
    genop_str[893] = 15;
    genop_str[894] = 138;
    genop_str[895] = 6;
    genop_str[896] = 136;
    genop_str[897] = 7;
    genop_str[898] = 72;
    genop_str[899] = 255;
    genop_str[900] = 198;
    genop_str[901] = 72;
    genop_str[902] = 255;
    genop_str[903] = 199;
    genop_str[904] = 72;
    genop_str[905] = 255;
    genop_str[906] = 202;
    genop_str[907] = 235;
    genop_str[908] = 236;
    genop_str[909] = 65;
    genop_str[910] = 131;
    genop_str[911] = 253;
    genop_str[912] = 4;
    genop_str[913] = 117;
    genop_str[914] = 7;
    genop_str[915] = 68;
    genop_str[916] = 136;
    genop_str[917] = 224;
    genop_str[918] = 136;
    genop_str[919] = 7;
    genop_str[920] = 235;
    genop_str[921] = 6;
    genop_str[922] = 76;
    genop_str[923] = 137;
    genop_str[924] = 224;
    genop_str[925] = 72;
    genop_str[926] = 137;
    genop_str[927] = 7;
    genop_str[928] = 76;
    genop_str[929] = 137;
    genop_str[930] = 248;
    genop_str[931] = 76;
    genop_str[932] = 137;
    genop_str[933] = 218;
    genop_str[934] = 72;
    genop_str[935] = 255;
    genop_str[936] = 194;
    genop_str[937] = 195;
    genop_str[938] = 199;
    genop_str[939] = 1;
    genop_str[940] = 9;
    genop_str[941] = 0;
    genop_str[942] = 0;
    genop_str[943] = 0;
    genop_str[944] = 76;
    genop_str[945] = 137;
    genop_str[946] = 248;
    genop_str[947] = 72;
    genop_str[948] = 137;
    genop_str[949] = 218;
    genop_str[950] = 195;
    genop_str[951] = 76;
    genop_str[952] = 139;
    genop_str[953] = 71;
    genop_str[954] = 8;
    genop_str[955] = 76;
    genop_str[956] = 139;
    genop_str[957] = 86;
    genop_str[958] = 8;
    genop_str[959] = 76;
    genop_str[960] = 139;
    genop_str[961] = 95;
    genop_str[962] = 16;
    genop_str[963] = 76;
    genop_str[964] = 139;
    genop_str[965] = 102;
    genop_str[966] = 16;
    genop_str[967] = 77;
    genop_str[968] = 137;
    genop_str[969] = 221;
    genop_str[970] = 77;
    genop_str[971] = 57;
    genop_str[972] = 229;
    genop_str[973] = 77;
    genop_str[974] = 15;
    genop_str[975] = 71;
    genop_str[976] = 236;
    genop_str[977] = 49;
    genop_str[978] = 219;
    genop_str[979] = 139;
    genop_str[980] = 7;
    genop_str[981] = 76;
    genop_str[982] = 57;
    genop_str[983] = 235;
    genop_str[984] = 115;
    genop_str[985] = 43;
    genop_str[986] = 131;
    genop_str[987] = 248;
    genop_str[988] = 4;
    genop_str[989] = 116;
    genop_str[990] = 18;
    genop_str[991] = 77;
    genop_str[992] = 139;
    genop_str[993] = 52;
    genop_str[994] = 216;
    genop_str[995] = 77;
    genop_str[996] = 139;
    genop_str[997] = 60;
    genop_str[998] = 218;
    genop_str[999] = 77;
    genop_str[1000] = 57;
    genop_str[1001] = 254;
    genop_str[1002] = 117;
    genop_str[1003] = 34;
    genop_str[1004] = 72;
    genop_str[1005] = 255;
    genop_str[1006] = 195;
    genop_str[1007] = 235;
    genop_str[1008] = 228;
    genop_str[1009] = 69;
    genop_str[1010] = 15;
    genop_str[1011] = 182;
    genop_str[1012] = 52;
    genop_str[1013] = 24;
    genop_str[1014] = 69;
    genop_str[1015] = 15;
    genop_str[1016] = 182;
    genop_str[1017] = 60;
    genop_str[1018] = 26;
    genop_str[1019] = 69;
    genop_str[1020] = 57;
    genop_str[1021] = 254;
    genop_str[1022] = 117;
    genop_str[1023] = 18;
    genop_str[1024] = 72;
    genop_str[1025] = 255;
    genop_str[1026] = 195;
    genop_str[1027] = 235;
    genop_str[1028] = 208;
    genop_str[1029] = 77;
    genop_str[1030] = 57;
    genop_str[1031] = 227;
    genop_str[1032] = 114;
    genop_str[1033] = 12;
    genop_str[1034] = 119;
    genop_str[1035] = 18;
    genop_str[1036] = 235;
    genop_str[1037] = 24;
    genop_str[1038] = 124;
    genop_str[1039] = 6;
    genop_str[1040] = 235;
    genop_str[1041] = 12;
    genop_str[1042] = 114;
    genop_str[1043] = 2;
    genop_str[1044] = 235;
    genop_str[1045] = 8;
    genop_str[1046] = 65;
    genop_str[1047] = 190;
    genop_str[1048] = 255;
    genop_str[1049] = 255;
    genop_str[1050] = 255;
    genop_str[1051] = 255;
    genop_str[1052] = 235;
    genop_str[1053] = 13;
    genop_str[1054] = 65;
    genop_str[1055] = 190;
    genop_str[1056] = 1;
    genop_str[1057] = 0;
    genop_str[1058] = 0;
    genop_str[1059] = 0;
    genop_str[1060] = 235;
    genop_str[1061] = 5;
    genop_str[1062] = 69;
    genop_str[1063] = 49;
    genop_str[1064] = 246;
    genop_str[1065] = 235;
    genop_str[1066] = 0;
    genop_str[1067] = 131;
    genop_str[1068] = 250;
    genop_str[1069] = 6;
    genop_str[1070] = 116;
    genop_str[1071] = 29;
    genop_str[1072] = 131;
    genop_str[1073] = 250;
    genop_str[1074] = 7;
    genop_str[1075] = 116;
    genop_str[1076] = 33;
    genop_str[1077] = 131;
    genop_str[1078] = 250;
    genop_str[1079] = 8;
    genop_str[1080] = 116;
    genop_str[1081] = 37;
    genop_str[1082] = 131;
    genop_str[1083] = 250;
    genop_str[1084] = 9;
    genop_str[1085] = 116;
    genop_str[1086] = 41;
    genop_str[1087] = 131;
    genop_str[1088] = 250;
    genop_str[1089] = 10;
    genop_str[1090] = 116;
    genop_str[1091] = 45;
    genop_str[1092] = 65;
    genop_str[1093] = 131;
    genop_str[1094] = 254;
    genop_str[1095] = 0;
    genop_str[1096] = 15;
    genop_str[1097] = 157;
    genop_str[1098] = 192;
    genop_str[1099] = 235;
    genop_str[1100] = 43;
    genop_str[1101] = 65;
    genop_str[1102] = 131;
    genop_str[1103] = 254;
    genop_str[1104] = 0;
    genop_str[1105] = 15;
    genop_str[1106] = 148;
    genop_str[1107] = 192;
    genop_str[1108] = 235;
    genop_str[1109] = 34;
    genop_str[1110] = 65;
    genop_str[1111] = 131;
    genop_str[1112] = 254;
    genop_str[1113] = 0;
    genop_str[1114] = 15;
    genop_str[1115] = 149;
    genop_str[1116] = 192;
    genop_str[1117] = 235;
    genop_str[1118] = 25;
    genop_str[1119] = 65;
    genop_str[1120] = 131;
    genop_str[1121] = 254;
    genop_str[1122] = 0;
    genop_str[1123] = 15;
    genop_str[1124] = 156;
    genop_str[1125] = 192;
    genop_str[1126] = 235;
    genop_str[1127] = 16;
    genop_str[1128] = 65;
    genop_str[1129] = 131;
    genop_str[1130] = 254;
    genop_str[1131] = 0;
    genop_str[1132] = 15;
    genop_str[1133] = 158;
    genop_str[1134] = 192;
    genop_str[1135] = 235;
    genop_str[1136] = 7;
    genop_str[1137] = 65;
    genop_str[1138] = 131;
    genop_str[1139] = 254;
    genop_str[1140] = 0;
    genop_str[1141] = 15;
    genop_str[1142] = 159;
    genop_str[1143] = 192;
    genop_str[1144] = 15;
    genop_str[1145] = 182;
    genop_str[1146] = 192;
    genop_str[1147] = 195;
    genop_str[1148] = 184;
    genop_str[1149] = 60;
    genop_str[1150] = 0;
    genop_str[1151] = 0;
    genop_str[1152] = 0;
    genop_str[1153] = 191;
    genop_str[1154] = 70;
    genop_str[1155] = 0;
    genop_str[1156] = 0;
    genop_str[1157] = 0;
    genop_str[1158] = 15;
    genop_str[1159] = 5;
    genop_str[1160] = 76;
    genop_str[1161] = 139;
    genop_str[1162] = 7;
    genop_str[1163] = 69;
    genop_str[1164] = 49;
    genop_str[1165] = 201;
    genop_str[1166] = 77;
    genop_str[1167] = 57;
    genop_str[1168] = 193;
    genop_str[1169] = 115;
    genop_str[1170] = 126;
    genop_str[1171] = 77;
    genop_str[1172] = 137;
    genop_str[1173] = 202;
    genop_str[1174] = 73;
    genop_str[1175] = 193;
    genop_str[1176] = 226;
    genop_str[1177] = 4;
    genop_str[1178] = 76;
    genop_str[1179] = 141;
    genop_str[1180] = 95;
    genop_str[1181] = 8;
    genop_str[1182] = 77;
    genop_str[1183] = 1;
    genop_str[1184] = 211;
    genop_str[1185] = 73;
    genop_str[1186] = 139;
    genop_str[1187] = 67;
    genop_str[1188] = 8;
    genop_str[1189] = 72;
    genop_str[1190] = 57;
    genop_str[1191] = 240;
    genop_str[1192] = 114;
    genop_str[1193] = 27;
    genop_str[1194] = 73;
    genop_str[1195] = 139;
    genop_str[1196] = 19;
    genop_str[1197] = 73;
    genop_str[1198] = 139;
    genop_str[1199] = 75;
    genop_str[1200] = 8;
    genop_str[1201] = 72;
    genop_str[1202] = 41;
    genop_str[1203] = 241;
    genop_str[1204] = 72;
    genop_str[1205] = 131;
    genop_str[1206] = 249;
    genop_str[1207] = 8;
    genop_str[1208] = 114;
    genop_str[1209] = 16;
    genop_str[1210] = 73;
    genop_str[1211] = 1;
    genop_str[1212] = 51;
    genop_str[1213] = 73;
    genop_str[1214] = 137;
    genop_str[1215] = 75;
    genop_str[1216] = 8;
    genop_str[1217] = 72;
    genop_str[1218] = 137;
    genop_str[1219] = 208;
    genop_str[1220] = 195;
    genop_str[1221] = 73;
    genop_str[1222] = 255;
    genop_str[1223] = 193;
    genop_str[1224] = 235;
    genop_str[1225] = 196;
    genop_str[1226] = 77;
    genop_str[1227] = 137;
    genop_str[1228] = 202;
    genop_str[1229] = 76;
    genop_str[1230] = 137;
    genop_str[1231] = 208;
    genop_str[1232] = 72;
    genop_str[1233] = 255;
    genop_str[1234] = 192;
    genop_str[1235] = 76;
    genop_str[1236] = 57;
    genop_str[1237] = 192;
    genop_str[1238] = 115;
    genop_str[1239] = 47;
    genop_str[1240] = 76;
    genop_str[1241] = 137;
    genop_str[1242] = 211;
    genop_str[1243] = 72;
    genop_str[1244] = 193;
    genop_str[1245] = 227;
    genop_str[1246] = 4;
    genop_str[1247] = 76;
    genop_str[1248] = 141;
    genop_str[1249] = 95;
    genop_str[1250] = 8;
    genop_str[1251] = 73;
    genop_str[1252] = 1;
    genop_str[1253] = 219;
    genop_str[1254] = 72;
    genop_str[1255] = 137;
    genop_str[1256] = 195;
    genop_str[1257] = 72;
    genop_str[1258] = 193;
    genop_str[1259] = 227;
    genop_str[1260] = 4;
    genop_str[1261] = 72;
    genop_str[1262] = 141;
    genop_str[1263] = 79;
    genop_str[1264] = 8;
    genop_str[1265] = 72;
    genop_str[1266] = 1;
    genop_str[1267] = 217;
    genop_str[1268] = 72;
    genop_str[1269] = 139;
    genop_str[1270] = 25;
    genop_str[1271] = 73;
    genop_str[1272] = 137;
    genop_str[1273] = 27;
    genop_str[1274] = 72;
    genop_str[1275] = 139;
    genop_str[1276] = 89;
    genop_str[1277] = 8;
    genop_str[1278] = 73;
    genop_str[1279] = 137;
    genop_str[1280] = 91;
    genop_str[1281] = 8;
    genop_str[1282] = 73;
    genop_str[1283] = 255;
    genop_str[1284] = 194;
    genop_str[1285] = 235;
    genop_str[1286] = 198;
    genop_str[1287] = 73;
    genop_str[1288] = 255;
    genop_str[1289] = 200;
    genop_str[1290] = 76;
    genop_str[1291] = 137;
    genop_str[1292] = 7;
    genop_str[1293] = 72;
    genop_str[1294] = 137;
    genop_str[1295] = 208;
    genop_str[1296] = 195;
    genop_str[1297] = 72;
    genop_str[1298] = 199;
    genop_str[1299] = 192;
    genop_str[1300] = 255;
    genop_str[1301] = 255;
    genop_str[1302] = 255;
    genop_str[1303] = 255;
    genop_str[1304] = 195;
    genop_str[1305] = 72;
    genop_str[1306] = 131;
    genop_str[1307] = 194;
    genop_str[1308] = 7;
    genop_str[1309] = 72;
    genop_str[1310] = 131;
    genop_str[1311] = 226;
    genop_str[1312] = 248;
    genop_str[1313] = 72;
    genop_str[1314] = 131;
    genop_str[1315] = 250;
    genop_str[1316] = 8;
    genop_str[1317] = 15;
    genop_str[1318] = 130;
    genop_str[1319] = 120;
    genop_str[1320] = 1;
    genop_str[1321] = 0;
    genop_str[1322] = 0;
    genop_str[1323] = 76;
    genop_str[1324] = 139;
    genop_str[1325] = 7;
    genop_str[1326] = 73;
    genop_str[1327] = 131;
    genop_str[1328] = 248;
    genop_str[1329] = 64;
    genop_str[1330] = 15;
    genop_str[1331] = 131;
    genop_str[1332] = 107;
    genop_str[1333] = 1;
    genop_str[1334] = 0;
    genop_str[1335] = 0;
    genop_str[1336] = 69;
    genop_str[1337] = 49;
    genop_str[1338] = 201;
    genop_str[1339] = 77;
    genop_str[1340] = 57;
    genop_str[1341] = 193;
    genop_str[1342] = 115;
    genop_str[1343] = 27;
    genop_str[1344] = 77;
    genop_str[1345] = 137;
    genop_str[1346] = 202;
    genop_str[1347] = 73;
    genop_str[1348] = 193;
    genop_str[1349] = 226;
    genop_str[1350] = 4;
    genop_str[1351] = 76;
    genop_str[1352] = 141;
    genop_str[1353] = 95;
    genop_str[1354] = 8;
    genop_str[1355] = 77;
    genop_str[1356] = 1;
    genop_str[1357] = 211;
    genop_str[1358] = 73;
    genop_str[1359] = 139;
    genop_str[1360] = 3;
    genop_str[1361] = 72;
    genop_str[1362] = 57;
    genop_str[1363] = 240;
    genop_str[1364] = 119;
    genop_str[1365] = 5;
    genop_str[1366] = 73;
    genop_str[1367] = 255;
    genop_str[1368] = 193;
    genop_str[1369] = 235;
    genop_str[1370] = 224;
    genop_str[1371] = 77;
    genop_str[1372] = 137;
    genop_str[1373] = 194;
    genop_str[1374] = 77;
    genop_str[1375] = 57;
    genop_str[1376] = 202;
    genop_str[1377] = 118;
    genop_str[1378] = 50;
    genop_str[1379] = 76;
    genop_str[1380] = 137;
    genop_str[1381] = 208;
    genop_str[1382] = 72;
    genop_str[1383] = 193;
    genop_str[1384] = 224;
    genop_str[1385] = 4;
    genop_str[1386] = 76;
    genop_str[1387] = 141;
    genop_str[1388] = 95;
    genop_str[1389] = 8;
    genop_str[1390] = 73;
    genop_str[1391] = 1;
    genop_str[1392] = 195;
    genop_str[1393] = 76;
    genop_str[1394] = 137;
    genop_str[1395] = 208;
    genop_str[1396] = 72;
    genop_str[1397] = 255;
    genop_str[1398] = 200;
    genop_str[1399] = 72;
    genop_str[1400] = 193;
    genop_str[1401] = 224;
    genop_str[1402] = 4;
    genop_str[1403] = 72;
    genop_str[1404] = 141;
    genop_str[1405] = 79;
    genop_str[1406] = 8;
    genop_str[1407] = 72;
    genop_str[1408] = 1;
    genop_str[1409] = 193;
    genop_str[1410] = 72;
    genop_str[1411] = 139;
    genop_str[1412] = 25;
    genop_str[1413] = 73;
    genop_str[1414] = 137;
    genop_str[1415] = 27;
    genop_str[1416] = 72;
    genop_str[1417] = 139;
    genop_str[1418] = 89;
    genop_str[1419] = 8;
    genop_str[1420] = 73;
    genop_str[1421] = 137;
    genop_str[1422] = 91;
    genop_str[1423] = 8;
    genop_str[1424] = 73;
    genop_str[1425] = 255;
    genop_str[1426] = 202;
    genop_str[1427] = 235;
    genop_str[1428] = 201;
    genop_str[1429] = 76;
    genop_str[1430] = 137;
    genop_str[1431] = 200;
    genop_str[1432] = 72;
    genop_str[1433] = 193;
    genop_str[1434] = 224;
    genop_str[1435] = 4;
    genop_str[1436] = 76;
    genop_str[1437] = 141;
    genop_str[1438] = 95;
    genop_str[1439] = 8;
    genop_str[1440] = 73;
    genop_str[1441] = 1;
    genop_str[1442] = 195;
    genop_str[1443] = 73;
    genop_str[1444] = 137;
    genop_str[1445] = 51;
    genop_str[1446] = 73;
    genop_str[1447] = 137;
    genop_str[1448] = 83;
    genop_str[1449] = 8;
    genop_str[1450] = 73;
    genop_str[1451] = 255;
    genop_str[1452] = 192;
    genop_str[1453] = 76;
    genop_str[1454] = 137;
    genop_str[1455] = 7;
    genop_str[1456] = 77;
    genop_str[1457] = 137;
    genop_str[1458] = 202;
    genop_str[1459] = 73;
    genop_str[1460] = 255;
    genop_str[1461] = 194;
    genop_str[1462] = 77;
    genop_str[1463] = 57;
    genop_str[1464] = 194;
    genop_str[1465] = 115;
    genop_str[1466] = 103;
    genop_str[1467] = 76;
    genop_str[1468] = 137;
    genop_str[1469] = 208;
    genop_str[1470] = 72;
    genop_str[1471] = 193;
    genop_str[1472] = 224;
    genop_str[1473] = 4;
    genop_str[1474] = 72;
    genop_str[1475] = 141;
    genop_str[1476] = 79;
    genop_str[1477] = 8;
    genop_str[1478] = 72;
    genop_str[1479] = 1;
    genop_str[1480] = 193;
    genop_str[1481] = 72;
    genop_str[1482] = 137;
    genop_str[1483] = 240;
    genop_str[1484] = 72;
    genop_str[1485] = 1;
    genop_str[1486] = 208;
    genop_str[1487] = 72;
    genop_str[1488] = 59;
    genop_str[1489] = 1;
    genop_str[1490] = 117;
    genop_str[1491] = 78;
    genop_str[1492] = 72;
    genop_str[1493] = 139;
    genop_str[1494] = 65;
    genop_str[1495] = 8;
    genop_str[1496] = 73;
    genop_str[1497] = 1;
    genop_str[1498] = 67;
    genop_str[1499] = 8;
    genop_str[1500] = 77;
    genop_str[1501] = 137;
    genop_str[1502] = 202;
    genop_str[1503] = 73;
    genop_str[1504] = 255;
    genop_str[1505] = 194;
    genop_str[1506] = 76;
    genop_str[1507] = 137;
    genop_str[1508] = 208;
    genop_str[1509] = 72;
    genop_str[1510] = 255;
    genop_str[1511] = 192;
    genop_str[1512] = 76;
    genop_str[1513] = 57;
    genop_str[1514] = 192;
    genop_str[1515] = 115;
    genop_str[1516] = 47;
    genop_str[1517] = 76;
    genop_str[1518] = 137;
    genop_str[1519] = 211;
    genop_str[1520] = 72;
    genop_str[1521] = 193;
    genop_str[1522] = 227;
    genop_str[1523] = 4;
    genop_str[1524] = 72;
    genop_str[1525] = 141;
    genop_str[1526] = 79;
    genop_str[1527] = 8;
    genop_str[1528] = 72;
    genop_str[1529] = 1;
    genop_str[1530] = 217;
    genop_str[1531] = 72;
    genop_str[1532] = 137;
    genop_str[1533] = 195;
    genop_str[1534] = 72;
    genop_str[1535] = 193;
    genop_str[1536] = 227;
    genop_str[1537] = 4;
    genop_str[1538] = 76;
    genop_str[1539] = 141;
    genop_str[1540] = 95;
    genop_str[1541] = 8;
    genop_str[1542] = 73;
    genop_str[1543] = 1;
    genop_str[1544] = 219;
    genop_str[1545] = 73;
    genop_str[1546] = 139;
    genop_str[1547] = 27;
    genop_str[1548] = 72;
    genop_str[1549] = 137;
    genop_str[1550] = 25;
    genop_str[1551] = 73;
    genop_str[1552] = 139;
    genop_str[1553] = 91;
    genop_str[1554] = 8;
    genop_str[1555] = 72;
    genop_str[1556] = 137;
    genop_str[1557] = 89;
    genop_str[1558] = 8;
    genop_str[1559] = 73;
    genop_str[1560] = 255;
    genop_str[1561] = 194;
    genop_str[1562] = 235;
    genop_str[1563] = 198;
    genop_str[1564] = 73;
    genop_str[1565] = 255;
    genop_str[1566] = 200;
    genop_str[1567] = 76;
    genop_str[1568] = 137;
    genop_str[1569] = 7;
    genop_str[1570] = 77;
    genop_str[1571] = 133;
    genop_str[1572] = 201;
    genop_str[1573] = 116;
    genop_str[1574] = 121;
    genop_str[1575] = 77;
    genop_str[1576] = 137;
    genop_str[1577] = 202;
    genop_str[1578] = 73;
    genop_str[1579] = 255;
    genop_str[1580] = 202;
    genop_str[1581] = 76;
    genop_str[1582] = 137;
    genop_str[1583] = 208;
    genop_str[1584] = 72;
    genop_str[1585] = 193;
    genop_str[1586] = 224;
    genop_str[1587] = 4;
    genop_str[1588] = 72;
    genop_str[1589] = 141;
    genop_str[1590] = 79;
    genop_str[1591] = 8;
    genop_str[1592] = 72;
    genop_str[1593] = 1;
    genop_str[1594] = 193;
    genop_str[1595] = 72;
    genop_str[1596] = 139;
    genop_str[1597] = 1;
    genop_str[1598] = 72;
    genop_str[1599] = 3;
    genop_str[1600] = 65;
    genop_str[1601] = 8;
    genop_str[1602] = 72;
    genop_str[1603] = 57;
    genop_str[1604] = 240;
    genop_str[1605] = 117;
    genop_str[1606] = 89;
    genop_str[1607] = 76;
    genop_str[1608] = 137;
    genop_str[1609] = 200;
    genop_str[1610] = 72;
    genop_str[1611] = 193;
    genop_str[1612] = 224;
    genop_str[1613] = 4;
    genop_str[1614] = 76;
    genop_str[1615] = 141;
    genop_str[1616] = 95;
    genop_str[1617] = 8;
    genop_str[1618] = 73;
    genop_str[1619] = 1;
    genop_str[1620] = 195;
    genop_str[1621] = 73;
    genop_str[1622] = 139;
    genop_str[1623] = 67;
    genop_str[1624] = 8;
    genop_str[1625] = 72;
    genop_str[1626] = 1;
    genop_str[1627] = 65;
    genop_str[1628] = 8;
    genop_str[1629] = 77;
    genop_str[1630] = 137;
    genop_str[1631] = 202;
    genop_str[1632] = 76;
    genop_str[1633] = 137;
    genop_str[1634] = 208;
    genop_str[1635] = 72;
    genop_str[1636] = 255;
    genop_str[1637] = 192;
    genop_str[1638] = 76;
    genop_str[1639] = 57;
    genop_str[1640] = 192;
    genop_str[1641] = 115;
    genop_str[1642] = 47;
    genop_str[1643] = 76;
    genop_str[1644] = 137;
    genop_str[1645] = 211;
    genop_str[1646] = 72;
    genop_str[1647] = 193;
    genop_str[1648] = 227;
    genop_str[1649] = 4;
    genop_str[1650] = 72;
    genop_str[1651] = 141;
    genop_str[1652] = 79;
    genop_str[1653] = 8;
    genop_str[1654] = 72;
    genop_str[1655] = 1;
    genop_str[1656] = 217;
    genop_str[1657] = 72;
    genop_str[1658] = 137;
    genop_str[1659] = 195;
    genop_str[1660] = 72;
    genop_str[1661] = 193;
    genop_str[1662] = 227;
    genop_str[1663] = 4;
    genop_str[1664] = 76;
    genop_str[1665] = 141;
    genop_str[1666] = 95;
    genop_str[1667] = 8;
    genop_str[1668] = 73;
    genop_str[1669] = 1;
    genop_str[1670] = 219;
    genop_str[1671] = 73;
    genop_str[1672] = 139;
    genop_str[1673] = 27;
    genop_str[1674] = 72;
    genop_str[1675] = 137;
    genop_str[1676] = 25;
    genop_str[1677] = 73;
    genop_str[1678] = 139;
    genop_str[1679] = 91;
    genop_str[1680] = 8;
    genop_str[1681] = 72;
    genop_str[1682] = 137;
    genop_str[1683] = 89;
    genop_str[1684] = 8;
    genop_str[1685] = 73;
    genop_str[1686] = 255;
    genop_str[1687] = 194;
    genop_str[1688] = 235;
    genop_str[1689] = 198;
    genop_str[1690] = 73;
    genop_str[1691] = 255;
    genop_str[1692] = 200;
    genop_str[1693] = 76;
    genop_str[1694] = 137;
    genop_str[1695] = 7;
    genop_str[1696] = 49;
    genop_str[1697] = 192;
    genop_str[1698] = 195;
    genop_str[1699] = 72;
    genop_str[1700] = 199;
    genop_str[1701] = 192;
    genop_str[1702] = 255;
    genop_str[1703] = 255;
    genop_str[1704] = 255;
    genop_str[1705] = 255;
    genop_str[1706] = 195;
    genop_str[1707] = 76;
    genop_str[1708] = 139;
    genop_str[1709] = 7;
    genop_str[1710] = 69;
    genop_str[1711] = 49;
    genop_str[1712] = 201;
    genop_str[1713] = 77;
    genop_str[1714] = 57;
    genop_str[1715] = 193;
    genop_str[1716] = 115;
    genop_str[1717] = 57;
    genop_str[1718] = 77;
    genop_str[1719] = 137;
    genop_str[1720] = 202;
    genop_str[1721] = 73;
    genop_str[1722] = 193;
    genop_str[1723] = 226;
    genop_str[1724] = 4;
    genop_str[1725] = 76;
    genop_str[1726] = 141;
    genop_str[1727] = 95;
    genop_str[1728] = 8;
    genop_str[1729] = 77;
    genop_str[1730] = 1;
    genop_str[1731] = 211;
    genop_str[1732] = 73;
    genop_str[1733] = 139;
    genop_str[1734] = 3;
    genop_str[1735] = 72;
    genop_str[1736] = 57;
    genop_str[1737] = 240;
    genop_str[1738] = 115;
    genop_str[1739] = 32;
    genop_str[1740] = 72;
    genop_str[1741] = 137;
    genop_str[1742] = 193;
    genop_str[1743] = 73;
    genop_str[1744] = 3;
    genop_str[1745] = 75;
    genop_str[1746] = 8;
    genop_str[1747] = 72;
    genop_str[1748] = 57;
    genop_str[1749] = 241;
    genop_str[1750] = 118;
    genop_str[1751] = 15;
    genop_str[1752] = 72;
    genop_str[1753] = 41;
    genop_str[1754] = 198;
    genop_str[1755] = 72;
    genop_str[1756] = 131;
    genop_str[1757] = 254;
    genop_str[1758] = 8;
    genop_str[1759] = 114;
    genop_str[1760] = 11;
    genop_str[1761] = 73;
    genop_str[1762] = 137;
    genop_str[1763] = 115;
    genop_str[1764] = 8;
    genop_str[1765] = 235;
    genop_str[1766] = 8;
    genop_str[1767] = 73;
    genop_str[1768] = 255;
    genop_str[1769] = 193;
    genop_str[1770] = 235;
    genop_str[1771] = 197;
    genop_str[1772] = 76;
    genop_str[1773] = 137;
    genop_str[1774] = 15;
    genop_str[1775] = 49;
    genop_str[1776] = 192;
    genop_str[1777] = 195;
    genop_str[1778] = 76;
    genop_str[1779] = 139;
    genop_str[1780] = 7;
    genop_str[1781] = 65;
    genop_str[1782] = 185;
    genop_str[1783] = 1;
    genop_str[1784] = 0;
    genop_str[1785] = 0;
    genop_str[1786] = 0;
    genop_str[1787] = 77;
    genop_str[1788] = 57;
    genop_str[1789] = 193;
    genop_str[1790] = 15;
    genop_str[1791] = 131;
    genop_str[1792] = 131;
    genop_str[1793] = 0;
    genop_str[1794] = 0;
    genop_str[1795] = 0;
    genop_str[1796] = 77;
    genop_str[1797] = 137;
    genop_str[1798] = 202;
    genop_str[1799] = 73;
    genop_str[1800] = 255;
    genop_str[1801] = 202;
    genop_str[1802] = 73;
    genop_str[1803] = 193;
    genop_str[1804] = 226;
    genop_str[1805] = 4;
    genop_str[1806] = 76;
    genop_str[1807] = 141;
    genop_str[1808] = 95;
    genop_str[1809] = 8;
    genop_str[1810] = 77;
    genop_str[1811] = 1;
    genop_str[1812] = 211;
    genop_str[1813] = 73;
    genop_str[1814] = 139;
    genop_str[1815] = 3;
    genop_str[1816] = 73;
    genop_str[1817] = 3;
    genop_str[1818] = 67;
    genop_str[1819] = 8;
    genop_str[1820] = 77;
    genop_str[1821] = 137;
    genop_str[1822] = 202;
    genop_str[1823] = 73;
    genop_str[1824] = 193;
    genop_str[1825] = 226;
    genop_str[1826] = 4;
    genop_str[1827] = 72;
    genop_str[1828] = 141;
    genop_str[1829] = 79;
    genop_str[1830] = 8;
    genop_str[1831] = 76;
    genop_str[1832] = 1;
    genop_str[1833] = 209;
    genop_str[1834] = 72;
    genop_str[1835] = 59;
    genop_str[1836] = 1;
    genop_str[1837] = 117;
    genop_str[1838] = 80;
    genop_str[1839] = 72;
    genop_str[1840] = 139;
    genop_str[1841] = 65;
    genop_str[1842] = 8;
    genop_str[1843] = 73;
    genop_str[1844] = 1;
    genop_str[1845] = 67;
    genop_str[1846] = 8;
    genop_str[1847] = 77;
    genop_str[1848] = 137;
    genop_str[1849] = 202;
    genop_str[1850] = 76;
    genop_str[1851] = 137;
    genop_str[1852] = 208;
    genop_str[1853] = 72;
    genop_str[1854] = 255;
    genop_str[1855] = 192;
    genop_str[1856] = 76;
    genop_str[1857] = 57;
    genop_str[1858] = 192;
    genop_str[1859] = 115;
    genop_str[1860] = 47;
    genop_str[1861] = 76;
    genop_str[1862] = 137;
    genop_str[1863] = 211;
    genop_str[1864] = 72;
    genop_str[1865] = 193;
    genop_str[1866] = 227;
    genop_str[1867] = 4;
    genop_str[1868] = 72;
    genop_str[1869] = 141;
    genop_str[1870] = 79;
    genop_str[1871] = 8;
    genop_str[1872] = 72;
    genop_str[1873] = 1;
    genop_str[1874] = 217;
    genop_str[1875] = 72;
    genop_str[1876] = 137;
    genop_str[1877] = 195;
    genop_str[1878] = 72;
    genop_str[1879] = 193;
    genop_str[1880] = 227;
    genop_str[1881] = 4;
    genop_str[1882] = 76;
    genop_str[1883] = 141;
    genop_str[1884] = 95;
    genop_str[1885] = 8;
    genop_str[1886] = 73;
    genop_str[1887] = 1;
    genop_str[1888] = 219;
    genop_str[1889] = 73;
    genop_str[1890] = 139;
    genop_str[1891] = 27;
    genop_str[1892] = 72;
    genop_str[1893] = 137;
    genop_str[1894] = 25;
    genop_str[1895] = 73;
    genop_str[1896] = 139;
    genop_str[1897] = 91;
    genop_str[1898] = 8;
    genop_str[1899] = 72;
    genop_str[1900] = 137;
    genop_str[1901] = 89;
    genop_str[1902] = 8;
    genop_str[1903] = 73;
    genop_str[1904] = 255;
    genop_str[1905] = 194;
    genop_str[1906] = 235;
    genop_str[1907] = 198;
    genop_str[1908] = 73;
    genop_str[1909] = 255;
    genop_str[1910] = 200;
    genop_str[1911] = 76;
    genop_str[1912] = 137;
    genop_str[1913] = 7;
    genop_str[1914] = 233;
    genop_str[1915] = 124;
    genop_str[1916] = 255;
    genop_str[1917] = 255;
    genop_str[1918] = 255;
    genop_str[1919] = 73;
    genop_str[1920] = 255;
    genop_str[1921] = 193;
    genop_str[1922] = 233;
    genop_str[1923] = 116;
    genop_str[1924] = 255;
    genop_str[1925] = 255;
    genop_str[1926] = 255;
    genop_str[1927] = 49;
    genop_str[1928] = 192;
    genop_str[1929] = 195;
    genop_str[1930] = 76;
    genop_str[1931] = 139;
    genop_str[1932] = 7;
    genop_str[1933] = 69;
    genop_str[1934] = 49;
    genop_str[1935] = 201;
    genop_str[1936] = 77;
    genop_str[1937] = 57;
    genop_str[1938] = 193;
    genop_str[1939] = 115;
    genop_str[1940] = 26;
    genop_str[1941] = 76;
    genop_str[1942] = 137;
    genop_str[1943] = 200;
    genop_str[1944] = 72;
    genop_str[1945] = 193;
    genop_str[1946] = 224;
    genop_str[1947] = 4;
    genop_str[1948] = 72;
    genop_str[1949] = 141;
    genop_str[1950] = 79;
    genop_str[1951] = 16;
    genop_str[1952] = 72;
    genop_str[1953] = 1;
    genop_str[1954] = 193;
    genop_str[1955] = 72;
    genop_str[1956] = 131;
    genop_str[1957] = 121;
    genop_str[1958] = 8;
    genop_str[1959] = 0;
    genop_str[1960] = 116;
    genop_str[1961] = 37;
    genop_str[1962] = 73;
    genop_str[1963] = 255;
    genop_str[1964] = 193;
    genop_str[1965] = 235;
    genop_str[1966] = 225;
    genop_str[1967] = 73;
    genop_str[1968] = 129;
    genop_str[1969] = 248;
    genop_str[1970] = 128;
    genop_str[1971] = 0;
    genop_str[1972] = 0;
    genop_str[1973] = 0;
    genop_str[1974] = 115;
    genop_str[1975] = 34;
    genop_str[1976] = 77;
    genop_str[1977] = 137;
    genop_str[1978] = 193;
    genop_str[1979] = 73;
    genop_str[1980] = 255;
    genop_str[1981] = 192;
    genop_str[1982] = 76;
    genop_str[1983] = 137;
    genop_str[1984] = 7;
    genop_str[1985] = 76;
    genop_str[1986] = 137;
    genop_str[1987] = 200;
    genop_str[1988] = 72;
    genop_str[1989] = 193;
    genop_str[1990] = 224;
    genop_str[1991] = 4;
    genop_str[1992] = 72;
    genop_str[1993] = 141;
    genop_str[1994] = 79;
    genop_str[1995] = 16;
    genop_str[1996] = 72;
    genop_str[1997] = 1;
    genop_str[1998] = 193;
    genop_str[1999] = 72;
    genop_str[2000] = 137;
    genop_str[2001] = 49;
    genop_str[2002] = 72;
    genop_str[2003] = 137;
    genop_str[2004] = 81;
    genop_str[2005] = 8;
    genop_str[2006] = 76;
    genop_str[2007] = 137;
    genop_str[2008] = 200;
    genop_str[2009] = 195;
    genop_str[2010] = 72;
    genop_str[2011] = 199;
    genop_str[2012] = 192;
    genop_str[2013] = 255;
    genop_str[2014] = 255;
    genop_str[2015] = 255;
    genop_str[2016] = 255;
    genop_str[2017] = 195;
    genop_str[2018] = 72;
    genop_str[2019] = 139;
    genop_str[2020] = 7;
    genop_str[2021] = 72;
    genop_str[2022] = 57;
    genop_str[2023] = 198;
    genop_str[2024] = 115;
    genop_str[2025] = 25;
    genop_str[2026] = 72;
    genop_str[2027] = 137;
    genop_str[2028] = 240;
    genop_str[2029] = 72;
    genop_str[2030] = 193;
    genop_str[2031] = 224;
    genop_str[2032] = 4;
    genop_str[2033] = 72;
    genop_str[2034] = 141;
    genop_str[2035] = 79;
    genop_str[2036] = 16;
    genop_str[2037] = 72;
    genop_str[2038] = 1;
    genop_str[2039] = 193;
    genop_str[2040] = 72;
    genop_str[2041] = 131;
    genop_str[2042] = 121;
    genop_str[2043] = 8;
    genop_str[2044] = 0;
    genop_str[2045] = 116;
    genop_str[2046] = 4;
    genop_str[2047] = 72;
    genop_str[2048] = 139;
    genop_str[2049] = 1;
    genop_str[2050] = 195;
    genop_str[2051] = 72;
    genop_str[2052] = 199;
    genop_str[2053] = 192;
    genop_str[2054] = 255;
    genop_str[2055] = 255;
    genop_str[2056] = 255;
    genop_str[2057] = 255;
    genop_str[2058] = 195;
    genop_str[2059] = 72;
    genop_str[2060] = 139;
    genop_str[2061] = 7;
    genop_str[2062] = 72;
    genop_str[2063] = 57;
    genop_str[2064] = 198;
    genop_str[2065] = 115;
    genop_str[2066] = 32;
    genop_str[2067] = 72;
    genop_str[2068] = 137;
    genop_str[2069] = 240;
    genop_str[2070] = 72;
    genop_str[2071] = 193;
    genop_str[2072] = 224;
    genop_str[2073] = 4;
    genop_str[2074] = 72;
    genop_str[2075] = 141;
    genop_str[2076] = 79;
    genop_str[2077] = 16;
    genop_str[2078] = 72;
    genop_str[2079] = 1;
    genop_str[2080] = 193;
    genop_str[2081] = 72;
    genop_str[2082] = 131;
    genop_str[2083] = 121;
    genop_str[2084] = 8;
    genop_str[2085] = 0;
    genop_str[2086] = 116;
    genop_str[2087] = 11;
    genop_str[2088] = 72;
    genop_str[2089] = 199;
    genop_str[2090] = 65;
    genop_str[2091] = 8;
    genop_str[2092] = 0;
    genop_str[2093] = 0;
    genop_str[2094] = 0;
    genop_str[2095] = 0;
    genop_str[2096] = 49;
    genop_str[2097] = 192;
    genop_str[2098] = 195;
    genop_str[2099] = 72;
    genop_str[2100] = 199;
    genop_str[2101] = 192;
    genop_str[2102] = 255;
    genop_str[2103] = 255;
    genop_str[2104] = 255;
    genop_str[2105] = 255;
    genop_str[2106] = 195;
    genop_str[2107] = 76;
    genop_str[2108] = 139;
    genop_str[2109] = 7;
    genop_str[2110] = 69;
    genop_str[2111] = 49;
    genop_str[2112] = 201;
    genop_str[2113] = 77;
    genop_str[2114] = 57;
    genop_str[2115] = 193;
    genop_str[2116] = 115;
    genop_str[2117] = 42;
    genop_str[2118] = 76;
    genop_str[2119] = 137;
    genop_str[2120] = 200;
    genop_str[2121] = 72;
    genop_str[2122] = 193;
    genop_str[2123] = 224;
    genop_str[2124] = 4;
    genop_str[2125] = 72;
    genop_str[2126] = 141;
    genop_str[2127] = 79;
    genop_str[2128] = 16;
    genop_str[2129] = 72;
    genop_str[2130] = 1;
    genop_str[2131] = 193;
    genop_str[2132] = 72;
    genop_str[2133] = 131;
    genop_str[2134] = 121;
    genop_str[2135] = 8;
    genop_str[2136] = 0;
    genop_str[2137] = 116;
    genop_str[2138] = 16;
    genop_str[2139] = 72;
    genop_str[2140] = 139;
    genop_str[2141] = 1;
    genop_str[2142] = 72;
    genop_str[2143] = 57;
    genop_str[2144] = 240;
    genop_str[2145] = 114;
    genop_str[2146] = 8;
    genop_str[2147] = 72;
    genop_str[2148] = 199;
    genop_str[2149] = 65;
    genop_str[2150] = 8;
    genop_str[2151] = 0;
    genop_str[2152] = 0;
    genop_str[2153] = 0;
    genop_str[2154] = 0;
    genop_str[2155] = 73;
    genop_str[2156] = 255;
    genop_str[2157] = 193;
    genop_str[2158] = 235;
    genop_str[2159] = 209;
    genop_str[2160] = 49;
    genop_str[2161] = 192;
    genop_str[2162] = 195;
    genop_str[2163] = 85;
    genop_str[2164] = 83;
    genop_str[2165] = 65;
    genop_str[2166] = 84;
    genop_str[2167] = 65;
    genop_str[2168] = 85;
    genop_str[2169] = 65;
    genop_str[2170] = 86;
    genop_str[2171] = 65;
    genop_str[2172] = 87;
    genop_str[2173] = 72;
    genop_str[2174] = 131;
    genop_str[2175] = 236;
    genop_str[2176] = 8;
    genop_str[2177] = 73;
    genop_str[2178] = 137;
    genop_str[2179] = 252;
    genop_str[2180] = 73;
    genop_str[2181] = 137;
    genop_str[2182] = 245;
    genop_str[2183] = 73;
    genop_str[2184] = 137;
    genop_str[2185] = 214;
    genop_str[2186] = 73;
    genop_str[2187] = 137;
    genop_str[2188] = 207;
    genop_str[2189] = 49;
    genop_str[2190] = 219;
    genop_str[2191] = 69;
    genop_str[2192] = 49;
    genop_str[2193] = 210;
    genop_str[2194] = 69;
    genop_str[2195] = 49;
    genop_str[2196] = 219;
    genop_str[2197] = 73;
    genop_str[2198] = 139;
    genop_str[2199] = 69;
    genop_str[2200] = 0;
    genop_str[2201] = 73;
    genop_str[2202] = 57;
    genop_str[2203] = 194;
    genop_str[2204] = 15;
    genop_str[2205] = 131;
    genop_str[2206] = 24;
    genop_str[2207] = 1;
    genop_str[2208] = 0;
    genop_str[2209] = 0;
    genop_str[2210] = 76;
    genop_str[2211] = 137;
    genop_str[2212] = 208;
    genop_str[2213] = 72;
    genop_str[2214] = 193;
    genop_str[2215] = 224;
    genop_str[2216] = 4;
    genop_str[2217] = 73;
    genop_str[2218] = 141;
    genop_str[2219] = 77;
    genop_str[2220] = 16;
    genop_str[2221] = 72;
    genop_str[2222] = 1;
    genop_str[2223] = 193;
    genop_str[2224] = 76;
    genop_str[2225] = 139;
    genop_str[2226] = 65;
    genop_str[2227] = 8;
    genop_str[2228] = 77;
    genop_str[2229] = 133;
    genop_str[2230] = 192;
    genop_str[2231] = 15;
    genop_str[2232] = 132;
    genop_str[2233] = 245;
    genop_str[2234] = 0;
    genop_str[2235] = 0;
    genop_str[2236] = 0;
    genop_str[2237] = 76;
    genop_str[2238] = 139;
    genop_str[2239] = 9;
    genop_str[2240] = 73;
    genop_str[2241] = 139;
    genop_str[2242] = 4;
    genop_str[2243] = 36;
    genop_str[2244] = 49;
    genop_str[2245] = 237;
    genop_str[2246] = 72;
    genop_str[2247] = 57;
    genop_str[2248] = 197;
    genop_str[2249] = 15;
    genop_str[2250] = 131;
    genop_str[2251] = 227;
    genop_str[2252] = 0;
    genop_str[2253] = 0;
    genop_str[2254] = 0;
    genop_str[2255] = 72;
    genop_str[2256] = 137;
    genop_str[2257] = 239;
    genop_str[2258] = 72;
    genop_str[2259] = 193;
    genop_str[2260] = 231;
    genop_str[2261] = 4;
    genop_str[2262] = 73;
    genop_str[2263] = 141;
    genop_str[2264] = 116;
    genop_str[2265] = 36;
    genop_str[2266] = 8;
    genop_str[2267] = 72;
    genop_str[2268] = 1;
    genop_str[2269] = 254;
    genop_str[2270] = 72;
    genop_str[2271] = 139;
    genop_str[2272] = 126;
    genop_str[2273] = 8;
    genop_str[2274] = 76;
    genop_str[2275] = 57;
    genop_str[2276] = 199;
    genop_str[2277] = 15;
    genop_str[2278] = 130;
    genop_str[2279] = 45;
    genop_str[2280] = 1;
    genop_str[2281] = 0;
    genop_str[2282] = 0;
    genop_str[2283] = 72;
    genop_str[2284] = 139;
    genop_str[2285] = 14;
    genop_str[2286] = 72;
    genop_str[2287] = 137;
    genop_str[2288] = 202;
    genop_str[2289] = 76;
    genop_str[2290] = 1;
    genop_str[2291] = 194;
    genop_str[2292] = 76;
    genop_str[2293] = 57;
    genop_str[2294] = 202;
    genop_str[2295] = 15;
    genop_str[2296] = 135;
    genop_str[2297] = 27;
    genop_str[2298] = 1;
    genop_str[2299] = 0;
    genop_str[2300] = 0;
    genop_str[2301] = 86;
    genop_str[2302] = 81;
    genop_str[2303] = 65;
    genop_str[2304] = 80;
    genop_str[2305] = 65;
    genop_str[2306] = 81;
    genop_str[2307] = 73;
    genop_str[2308] = 139;
    genop_str[2309] = 6;
    genop_str[2310] = 72;
    genop_str[2311] = 141;
    genop_str[2312] = 60;
    genop_str[2313] = 8;
    genop_str[2314] = 74;
    genop_str[2315] = 141;
    genop_str[2316] = 52;
    genop_str[2317] = 8;
    genop_str[2318] = 76;
    genop_str[2319] = 137;
    genop_str[2320] = 193;
    genop_str[2321] = 243;
    genop_str[2322] = 164;
    genop_str[2323] = 65;
    genop_str[2324] = 89;
    genop_str[2325] = 65;
    genop_str[2326] = 88;
    genop_str[2327] = 90;
    genop_str[2328] = 94;
    genop_str[2329] = 72;
    genop_str[2330] = 139;
    genop_str[2331] = 70;
    genop_str[2332] = 8;
    genop_str[2333] = 76;
    genop_str[2334] = 41;
    genop_str[2335] = 192;
    genop_str[2336] = 72;
    genop_str[2337] = 131;
    genop_str[2338] = 248;
    genop_str[2339] = 8;
    genop_str[2340] = 114;
    genop_str[2341] = 9;
    genop_str[2342] = 76;
    genop_str[2343] = 1;
    genop_str[2344] = 6;
    genop_str[2345] = 72;
    genop_str[2346] = 137;
    genop_str[2347] = 70;
    genop_str[2348] = 8;
    genop_str[2349] = 235;
    genop_str[2350] = 71;
    genop_str[2351] = 73;
    genop_str[2352] = 139;
    genop_str[2353] = 4;
    genop_str[2354] = 36;
    genop_str[2355] = 72;
    genop_str[2356] = 137;
    genop_str[2357] = 239;
    genop_str[2358] = 72;
    genop_str[2359] = 255;
    genop_str[2360] = 199;
    genop_str[2361] = 72;
    genop_str[2362] = 57;
    genop_str[2363] = 199;
    genop_str[2364] = 115;
    genop_str[2365] = 49;
    genop_str[2366] = 72;
    genop_str[2367] = 137;
    genop_str[2368] = 249;
    genop_str[2369] = 72;
    genop_str[2370] = 193;
    genop_str[2371] = 225;
    genop_str[2372] = 4;
    genop_str[2373] = 73;
    genop_str[2374] = 141;
    genop_str[2375] = 84;
    genop_str[2376] = 36;
    genop_str[2377] = 8;
    genop_str[2378] = 72;
    genop_str[2379] = 1;
    genop_str[2380] = 202;
    genop_str[2381] = 72;
    genop_str[2382] = 137;
    genop_str[2383] = 249;
    genop_str[2384] = 72;
    genop_str[2385] = 255;
    genop_str[2386] = 201;
    genop_str[2387] = 72;
    genop_str[2388] = 193;
    genop_str[2389] = 225;
    genop_str[2390] = 4;
    genop_str[2391] = 73;
    genop_str[2392] = 141;
    genop_str[2393] = 116;
    genop_str[2394] = 36;
    genop_str[2395] = 8;
    genop_str[2396] = 72;
    genop_str[2397] = 1;
    genop_str[2398] = 206;
    genop_str[2399] = 72;
    genop_str[2400] = 139;
    genop_str[2401] = 10;
    genop_str[2402] = 72;
    genop_str[2403] = 137;
    genop_str[2404] = 14;
    genop_str[2405] = 72;
    genop_str[2406] = 139;
    genop_str[2407] = 74;
    genop_str[2408] = 8;
    genop_str[2409] = 72;
    genop_str[2410] = 137;
    genop_str[2411] = 78;
    genop_str[2412] = 8;
    genop_str[2413] = 235;
    genop_str[2414] = 199;
    genop_str[2415] = 72;
    genop_str[2416] = 255;
    genop_str[2417] = 200;
    genop_str[2418] = 73;
    genop_str[2419] = 137;
    genop_str[2420] = 4;
    genop_str[2421] = 36;
    genop_str[2422] = 76;
    genop_str[2423] = 137;
    genop_str[2424] = 208;
    genop_str[2425] = 72;
    genop_str[2426] = 193;
    genop_str[2427] = 224;
    genop_str[2428] = 4;
    genop_str[2429] = 73;
    genop_str[2430] = 141;
    genop_str[2431] = 77;
    genop_str[2432] = 16;
    genop_str[2433] = 72;
    genop_str[2434] = 1;
    genop_str[2435] = 193;
    genop_str[2436] = 72;
    genop_str[2437] = 137;
    genop_str[2438] = 17;
    genop_str[2439] = 73;
    genop_str[2440] = 139;
    genop_str[2441] = 6;
    genop_str[2442] = 72;
    genop_str[2443] = 1;
    genop_str[2444] = 208;
    genop_str[2445] = 72;
    genop_str[2446] = 141;
    genop_str[2447] = 74;
    genop_str[2448] = 32;
    genop_str[2449] = 72;
    genop_str[2450] = 137;
    genop_str[2451] = 8;
    genop_str[2452] = 65;
    genop_str[2453] = 82;
    genop_str[2454] = 65;
    genop_str[2455] = 83;
    genop_str[2456] = 83;
    genop_str[2457] = 76;
    genop_str[2458] = 137;
    genop_str[2459] = 231;
    genop_str[2460] = 76;
    genop_str[2461] = 137;
    genop_str[2462] = 206;
    genop_str[2463] = 76;
    genop_str[2464] = 137;
    genop_str[2465] = 194;
    genop_str[2466] = 232;
    genop_str[2467] = 114;
    genop_str[2468] = 251;
    genop_str[2469] = 255;
    genop_str[2470] = 255;
    genop_str[2471] = 91;
    genop_str[2472] = 65;
    genop_str[2473] = 91;
    genop_str[2474] = 65;
    genop_str[2475] = 90;
    genop_str[2476] = 72;
    genop_str[2477] = 255;
    genop_str[2478] = 195;
    genop_str[2479] = 73;
    genop_str[2480] = 255;
    genop_str[2481] = 195;
    genop_str[2482] = 73;
    genop_str[2483] = 255;
    genop_str[2484] = 194;
    genop_str[2485] = 233;
    genop_str[2486] = 219;
    genop_str[2487] = 254;
    genop_str[2488] = 255;
    genop_str[2489] = 255;
    genop_str[2490] = 77;
    genop_str[2491] = 133;
    genop_str[2492] = 219;
    genop_str[2493] = 15;
    genop_str[2494] = 133;
    genop_str[2495] = 204;
    genop_str[2496] = 254;
    genop_str[2497] = 255;
    genop_str[2498] = 255;
    genop_str[2499] = 73;
    genop_str[2500] = 139;
    genop_str[2501] = 4;
    genop_str[2502] = 36;
    genop_str[2503] = 72;
    genop_str[2504] = 133;
    genop_str[2505] = 192;
    genop_str[2506] = 116;
    genop_str[2507] = 58;
    genop_str[2508] = 72;
    genop_str[2509] = 137;
    genop_str[2510] = 193;
    genop_str[2511] = 72;
    genop_str[2512] = 255;
    genop_str[2513] = 201;
    genop_str[2514] = 72;
    genop_str[2515] = 193;
    genop_str[2516] = 225;
    genop_str[2517] = 4;
    genop_str[2518] = 73;
    genop_str[2519] = 141;
    genop_str[2520] = 116;
    genop_str[2521] = 36;
    genop_str[2522] = 8;
    genop_str[2523] = 72;
    genop_str[2524] = 1;
    genop_str[2525] = 206;
    genop_str[2526] = 72;
    genop_str[2527] = 139;
    genop_str[2528] = 22;
    genop_str[2529] = 72;
    genop_str[2530] = 3;
    genop_str[2531] = 86;
    genop_str[2532] = 8;
    genop_str[2533] = 73;
    genop_str[2534] = 139;
    genop_str[2535] = 15;
    genop_str[2536] = 73;
    genop_str[2537] = 43;
    genop_str[2538] = 14;
    genop_str[2539] = 72;
    genop_str[2540] = 57;
    genop_str[2541] = 202;
    genop_str[2542] = 117;
    genop_str[2543] = 22;
    genop_str[2544] = 73;
    genop_str[2545] = 139;
    genop_str[2546] = 62;
    genop_str[2547] = 72;
    genop_str[2548] = 3;
    genop_str[2549] = 62;
    genop_str[2550] = 73;
    genop_str[2551] = 137;
    genop_str[2552] = 63;
    genop_str[2553] = 73;
    genop_str[2554] = 139;
    genop_str[2555] = 4;
    genop_str[2556] = 36;
    genop_str[2557] = 72;
    genop_str[2558] = 255;
    genop_str[2559] = 200;
    genop_str[2560] = 73;
    genop_str[2561] = 137;
    genop_str[2562] = 4;
    genop_str[2563] = 36;
    genop_str[2564] = 235;
    genop_str[2565] = 189;
    genop_str[2566] = 72;
    genop_str[2567] = 137;
    genop_str[2568] = 216;
    genop_str[2569] = 72;
    genop_str[2570] = 131;
    genop_str[2571] = 196;
    genop_str[2572] = 8;
    genop_str[2573] = 65;
    genop_str[2574] = 95;
    genop_str[2575] = 65;
    genop_str[2576] = 94;
    genop_str[2577] = 65;
    genop_str[2578] = 93;
    genop_str[2579] = 65;
    genop_str[2580] = 92;
    genop_str[2581] = 91;
    genop_str[2582] = 93;
    genop_str[2583] = 195;
    genop_str[2584] = 72;
    genop_str[2585] = 255;
    genop_str[2586] = 197;
    genop_str[2587] = 233;
    genop_str[2588] = 166;
    genop_str[2589] = 254;
    genop_str[2590] = 255;
    genop_str[2591] = 255;
    genop_str[2592] = 136;
    genop_str[2593] = 4;
    genop_str[2594] = 0;
    genop_str[2595] = 0;
    genop_str[2596] = 25;
    genop_str[2597] = 5;
    genop_str[2598] = 0;
    genop_str[2599] = 0;
    genop_str[2600] = 171;
    genop_str[2601] = 6;
    genop_str[2602] = 0;
    genop_str[2603] = 0;
    genop_str[2604] = 242;
    genop_str[2605] = 6;
    genop_str[2606] = 0;
    genop_str[2607] = 0;
    genop_str[2608] = 138;
    genop_str[2609] = 7;
    genop_str[2610] = 0;
    genop_str[2611] = 0;
    genop_str[2612] = 226;
    genop_str[2613] = 7;
    genop_str[2614] = 0;
    genop_str[2615] = 0;
    genop_str[2616] = 11;
    genop_str[2617] = 8;
    genop_str[2618] = 0;
    genop_str[2619] = 0;
    genop_str[2620] = 115;
    genop_str[2621] = 8;
    genop_str[2622] = 0;
    genop_str[2623] = 0;
    genop_str[2624] = 59;
    genop_str[2625] = 8;
    genop_str[2626] = 0;
    genop_str[2627] = 0;
    genop_str[2628] = 0;
    genop_str[2629] = 0;
    genop_str[2630] = 0;
    genop_str[2631] = 0;
    genop_str[2632] = 0;
    genop_str[2633] = 0;
    genop_str[2634] = 0;
    genop_str[2635] = 0;
    genop_str[2636] = 0;
    genop_str[2637] = 0;
    genop_str[2638] = 0;
    genop_str[2639] = 0;
    let path: Array[U8, 256] = Array.zeroed();
    let opath: Array[U8, 256] = Array.zeroed();
    let post: Array[Int, 360000] = Array.zeroed();
    let ps: Slice[Int] = slice(post, 0, 360000);
    // S3-3 target descriptor v1 (post[262000..262016]) - single row:
    // T1 x86_64-unknown-linux-gnu (spec/toolchain.md Q7 matrix).
    // ELF ident/type/machine, Linux syscall ABI numbers, image layout and the
    // syscall-call sequence template are table-driven from here (05 §6.2
    // Target abstraction: data layer + syscall-sequence layer; register
    // encoding / MODRM stays x86_64-only until a second target exists).
    // Siting note: 262000 sits in the provably dead zone between the sast
    // upper bound (141024 + 20000*6 - 1 = 261023, hard-guarded) and ctxi
    // (266336). The first cut at post[17050] was silently clobbered by the
    // name byte pool (post[12000...] ~5KB of identifiers in names_stage
    // itself) - caught by the self-compile diff, not by the 24 small-corpus
    // products.
    post[262000] = 0;         // T_ARCH: row id (0 = T1 x86_64-unknown-linux-gnu)
    post[262001] = 2;         // T_ELFCLASS: ELFCLASS64
    post[262002] = 1;         // T_ELFDATA: ELFDATA2LSB
    post[262003] = 2;         // T_ET: ET_EXEC
    post[262004] = 62;        // T_MACHINE: EM_X86_64
    post[262005] = 0;         // T_SYSC_READ
    post[262006] = 1;         // T_SYSC_WRITE
    post[262007] = 257;       // T_SYSC_OPENAT
    post[262008] = 3;         // T_SYSC_CLOSE
    post[262009] = 60;        // T_SYSC_EXIT
    post[262010] = 4194424;   // T_BASE: image base vaddr (code start)
    post[262011] = 4096;      // T_PAGE: PT_LOAD p_align
    post[262012] = 1048576;   // T_HEAPBSS: runtime BSS heap budget
    post[262013] = 4294967196; // T_ATFDCWD: AT_FDCWD (-100) as u32 payload
    post[262014] = 184;       // T_OP_SYSNR: `mov eax, imm32` (syscall-number load)
    post[262015] = 15;        // T_OP_SYSCALL_0: syscall opcode byte 1 (x86_64)
    post[262016] = 5;         // T_OP_SYSCALL_1: syscall opcode byte 2 (x86_64)
    // B0.3b-2/B0.3c: post[140000..141023] = fd (function table),
    // post[141024..266023] = sast (statement AST, guard 20000), post[266336..268447] = ctxi.
    // The views keep the old names; offsets below are relative to ctxi.
    //   0 st(16)  16 cs(16)  32 ck(64)  96 cje(64)  160 cstart(64)
    //   224 bloop(64)  288 bpos(64)  352 rname(64)  416 fname(128)
    //   544 flabel(128)  672 fparams(16)  688 fpelem(16)  704 fret(128)
    //   832 fret_t1(128)  960 fret_t2(128)  1088 fret_ty(128)
    //   1216 NF, 1217 DLEN, 1218 CD, 1219 NBRK, 1220 HAVE_RET (unused)
    //   1221 cjmp(64)
    let ctxi: Slice[Int] = slice_at(ps, 266336, 2112);
    let st: Slice[Int] = slice_at(ctxi, 0, 16);
    let cs: Slice[Int] = slice_at(ctxi, 16, 16);
    let fd: Slice[Int] = slice_at(ps, 140000, 1024);
    let fname: Slice[Int] = slice_at(ctxi, 416, 128);
    let flabel: Slice[Int] = slice_at(ctxi, 544, 128);
    let fparams: Slice[Int] = slice_at(ctxi, 672, 16);
    let fpelem: Slice[Int] = slice_at(ctxi, 688, 16);
    let fval: Slice[Int] = slice_at(ctxi, 1352, 16);
    let fret: Slice[Int] = slice_at(ctxi, 704, 128);
    let fret_t1: Slice[Int] = slice_at(ctxi, 832, 128);
    let fret_t2: Slice[Int] = slice_at(ctxi, 960, 128);
    let fret_ty: Slice[Int] = slice_at(ctxi, 1088, 128);
    let rname: Slice[Int] = slice_at(ctxi, 352, 64);
    let ck: Slice[Int] = slice_at(ctxi, 32, 64);
    let cje: Slice[Int] = slice_at(ctxi, 96, 64);
    let cstart: Slice[Int] = slice_at(ctxi, 160, 64);
    let cjmp: Slice[Int] = slice_at(ctxi, 1221, 64);
    let bpos: Slice[Int] = slice_at(ctxi, 288, 64);
    let bloop: Slice[Int] = slice_at(ctxi, 224, 64);
    let NF = 1216;
    let DLEN = 1217;
    let mkbuf: Array[U8, 8] = Array.zeroed();
    let mkst: Array[Int, 8] = Array.zeroed();
    let nf = 0;
    let dlen = 65536;
    st[6] = 0;

    if argc() < 3 { write("slice: usage: stage1-slice <in> <out>\n"); return 2; }
    let plen = arg_len(1);
    let i = 0;
    while i < plen { path[i] = arg_byte(1, i); i = i + 1; }
    let inp: Slice[U8] = slice(path, 0, plen);
    let n = read_file(inp, membuf, 655360);
    if n <= 0 { write("slice: read failed\n"); return 3; }
    if n >= 655360 { write("stage1: source too large\n"); return 3; }
    let olen = arg_len(2);
    i = 0;
    while i < olen { opath[i] = arg_byte(2, i); i = i + 1; }
    let oup: Slice[U8] = slice(opath, 0, olen);

    // membuf layout: source [0,655360), code [655360,2228224), data [2228224,2293760).
    let mem: Slice[U8] = slice(membuf, 0, 2293760);
    let srcs: Slice[U8] = slice_at(mem, 0, n);
    let pf = preflight(srcs, n, ps);
    if pf != 0 { return pf; }
    let sf = scan_funcs(srcs, n, ps);
    if sf != 0 { return sf; }
    let sg = scan_sigs(srcs, fd, ps);
    if sg != 0 { return sg; }
    let srm = scan_refmask(srcs, fd, ps);
    if srm != 0 { return srm; }
    let cd = check_decls(srcs, fd, ps);
    if cd != 0 { return cd; }
    let cc = check_calls(srcs, fd);
    if cc != 0 { return cc; }
    let ss = scan_stmts(mem, ps, n);
    if ss != 0 { return ss; }
    let ds: Slice[U8] = slice_at(mem, 2228224, 65536);
    st[0] = 0; st[1] = n; st[3] = 0; st[4] = 0;

    let c: Slice[U8] = slice_at(mem, 655360, 1572864);
    // cs[3] = data-relocation patch base (post[268456..360000));
    // cs[6] = function-call patch base (post[40000..50000)).
    cs[0] = 0; cs[2] = 0; cs[3] = 268456; cs[5] = 0; cs[6] = 40000;

    // Runtime block: argc, argv, path buffer.
    let runtime_off = dlen;
    dlen = dlen + 16 + 256;
    cs[7] = runtime_off;
    let heap_ptr_off = dlen;
    dlen = dlen + 56;
    post[17010] = heap_ptr_off;
    post[17011] = heap_ptr_off + 8;
    post[17012] = heap_ptr_off + 16;
    // R4.2: arena accounting ({base,current,end,high_water,allocs,rejects,reclaims}).
    post[17018] = heap_ptr_off + 24;
    post[17019] = heap_ptr_off + 32;
    post[17020] = heap_ptr_off + 40;
    post[17021] = heap_ptr_off + 48;
    // R4.6: general free list: {count} + 64 * {off,size} (sorted by off).
    post[17022] = dlen;
    dlen = dlen + 8 + 64 * 16;
    // B3-4c/R4.7: region frame state in data memory (zero-initialised BSS).
    //   depth: active region count; next: last owner seq;
    //   mark[64]: arena top at region entry; seq[64]: owner id of the frame;
    //   lim[64]: arena end to restore when the frame exits (hard quota).
    //   Handle table: {count, live} + 128 * {off, size}.
    // Only programs that mention `region`/`Buffer`/`arena_*` pay for it, so the
    // byte output of everything else stays identical.
    post[17013] = heap_ptr_off;
    post[17014] = heap_ptr_off;
    post[17015] = heap_ptr_off;
    post[17016] = heap_ptr_off;
    post[17040] = heap_ptr_off;
    post[17041] = heap_ptr_off;
    if post[17017] == 1 {
        post[17013] = dlen;
        dlen = dlen + 8;
        post[17014] = dlen;
        dlen = dlen + 8;
        post[17015] = dlen;
        dlen = dlen + 512;
        post[17016] = dlen;
        dlen = dlen + 512;
        post[17041] = dlen;
        dlen = dlen + 512;
        post[17040] = dlen;
        dlen = dlen + 16 + 128 * 16;
    }

    // arg_byte(i, pos) helper: rdi=i, rsi=pos -> rax=byte. One fixed call target.
    let argb_helper = cs[0];
    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
    ps[cs[3] + cs[2] * 2] = cs[0];
    ps[cs[3] + cs[2] * 2 + 1] = runtime_off + 8;
    cs[2] = cs[2] + 1;
    emit4(c, cs, 0);
    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 4); emit1(c, cs, 248);
    emit1(c, cs, 15); emit1(c, cs, 182); emit1(c, cs, 4); emit1(c, cs, 48);
    emit1(c, cs, 195);
    cs[8] = argb_helper;

    // Runtime helper for generic Str + / comparisons (flat binary copied into code).
    let genop_label = cs[0];
    let genop_i = 0;
    while genop_i < 2640 {
        emit1(c, cs, genop_str[genop_i]);
        genop_i = genop_i + 1;
    }
    cs[15] = genop_label;
    // R4.6/R4.7: resolve the free-list + handle-table helper vector at the end
    // of the genop blob and publish the addresses as static data slots *before*
    // emit_body, because emit sites record the slot offsets as relocations.
    let gv = genop_bytes - 48;
    let gslot = st[6];
    st[6] = st[6] + 96;
    let gi = 0;
    while gi < 12 {
        let go = gv + gi * 4;
        let gd = genop_str[go] | (genop_str[go + 1] << 8) | (genop_str[go + 2] << 16) | (genop_str[go + 3] << 24);
        put64(ds, gslot + gi * 8, 4194424 + cs[15] + gd);
        post[17023 + gi] = gslot + gi * 8;
        gi = gi + 1;
    }

    // Intern "main" so the final trampoline can find it by name id.
    mkbuf[0] = 109; mkbuf[1] = 97; mkbuf[2] = 105; mkbuf[3] = 110;
    mkst[0] = 0; mkst[1] = 4;
    let mks: Slice[U8] = slice(mkbuf, 0, 4);
    let mksts: Slice[Int] = slice(mkst, 0, 8);
    let main_nid = name_id(mks, mksts, ps);

    // Intern built-in Option/Result vocabulary.
    mkbuf[0] = 79; mkbuf[1] = 112; mkbuf[2] = 116; mkbuf[3] = 105; mkbuf[4] = 111; mkbuf[5] = 110;
    mkst[0] = 0; mkst[1] = 6;
    post[17002] = name_id(mks, mksts, ps);
    mkbuf[0] = 82; mkbuf[1] = 101; mkbuf[2] = 115; mkbuf[3] = 117; mkbuf[4] = 108; mkbuf[5] = 116;
    mkst[0] = 0; mkst[1] = 6;
    post[17003] = name_id(mks, mksts, ps);
    mkbuf[0] = 83; mkbuf[1] = 111; mkbuf[2] = 109; mkbuf[3] = 101;
    mkst[0] = 0; mkst[1] = 4;
    post[17004] = name_id(mks, mksts, ps);
    mkbuf[0] = 78; mkbuf[1] = 111; mkbuf[2] = 110; mkbuf[3] = 101;
    mkst[0] = 0; mkst[1] = 4;
    post[17005] = name_id(mks, mksts, ps);
    mkbuf[0] = 79; mkbuf[1] = 107;
    mkst[0] = 0; mkst[1] = 2;
    post[17006] = name_id(mks, mksts, ps);
    mkbuf[0] = 69; mkbuf[1] = 114; mkbuf[2] = 114;
    mkst[0] = 0; mkst[1] = 3;
    post[17007] = name_id(mks, mksts, ps);

    ctxi[NF] = nf;
    ctxi[DLEN] = dlen;
    let eb = emit_body(mem, ps, n);
    if eb != 0 { return eb; }
    nf = ctxi[NF];
    dlen = ctxi[DLEN];
    // B3-2: emit the arena allocation helper only when buffer_new was used.
    if post[266336 + 1399] > 0 {
        let ba_label = cs[0];
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 248); // mov rax,rdi
        emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 192); emit1(c, cs, 7); // add rax,7
        emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 224); emit1(c, cs, 248); // and rax,-8
        // R4.6: reuse a free-list hole when one is large enough.
        emit1(c, cs, 80); // push rax (size)
        emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 61);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17022]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // lea rdi,[table]
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 198); // mov rsi,rax
        emit1(c, cs, 255); emit1(c, cs, 21);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17023]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // call [take]
        emit1(c, cs, 94); // pop rsi (size)
        emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 248); emit1(c, cs, 0); // cmp rax,0
        emit1(c, cs, 15); emit1(c, cs, 140);
        let bareuse = cs[0]; emit4(c, cs, 0); // jl bump
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 194); // mov rdx,rax (off)
        emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17019]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[allocs]
        emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 192); emit1(c, cs, 1); // add rax,1
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17019]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // [allocs]=rax
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 208); // mov rax,rdx
        emit1(c, cs, 195); // ret
        patch_jump(c, bareuse, cs[0]);
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 240); // mov rax,rsi (size)
        emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 13);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0);
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 202); // mov rdx,rcx
        emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 194); // add rdx,rax
        emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 53);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17012]; cs[2] = cs[2] + 1; emit4(c, cs, 0);
        emit1(c, cs, 72); emit1(c, cs, 57); emit1(c, cs, 242); // cmp rdx,rsi
        emit1(c, cs, 15); emit1(c, cs, 135);
        let bafail = cs[0]; emit4(c, cs, 0);
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 21);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17011]; cs[2] = cs[2] + 1; emit4(c, cs, 0);
        // R4.2: high_water = max(high_water, current-base); allocs += 1.
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 208); // mov rax,rdx
        emit1(c, cs, 72); emit1(c, cs, 43); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17010]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // sub rax,[base]
        emit1(c, cs, 72); emit1(c, cs, 59); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17018]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // cmp rax,[high]
        emit1(c, cs, 15); emit1(c, cs, 134);
        let bhw = cs[0]; emit4(c, cs, 0); // jbe
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17018]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // [high]=rax
        patch_jump(c, bhw, cs[0]);
        emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17019]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[allocs]
        emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 192); emit1(c, cs, 1); // add rax,1
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17019]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // [allocs]=rax
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 200); // mov rax,rcx
        emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 13);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17010]; cs[2] = cs[2] + 1; emit4(c, cs, 0);
        emit1(c, cs, 72); emit1(c, cs, 41); emit1(c, cs, 200); // sub rax,rcx
        emit1(c, cs, 195); // ret
        patch_jump(c, bafail, cs[0]);
        emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17020]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // mov rax,[rejects]
        emit1(c, cs, 72); emit1(c, cs, 131); emit1(c, cs, 192); emit1(c, cs, 1); // add rax,1
        emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
        ps[cs[3] + cs[2] * 2] = cs[0]; ps[cs[3] + cs[2] * 2 + 1] = post[17020]; cs[2] = cs[2] + 1; emit4(c, cs, 0); // [rejects]=rax
        emit1(c, cs, 72); emit1(c, cs, 184);
        let bz = 0; while bz < 8 { emit1(c, cs, 255); bz = bz + 1; }
        emit1(c, cs, 195); // ret
        let bk = 0;
        while bk < post[266336 + 1399] {
            let bp = post[266336 + 1400 + bk];
            put32(c, bp, ba_label - (bp + 4));
            bk = bk + 1;
        }
    }

    // cs[5] = data-relocation patch count.
    if cs[2] > 55000 { write("stage1: data relocation overflow\n"); return 4; }
    // resolve call patches
    i = 0;
    while i < cs[5] {
        let pos = ps[cs[6] + i * 2];
        let nm = ps[cs[6] + i * 2 + 1];
        let fi = 0;
        let found = 0;
        while fi < nf {
            if fname[fi] == nm { found = 1; break; }
            fi = fi + 1;
        }
        if found == 0 { write("slice: unknown function\n"); return 4; }
        put32(c, pos, flabel[fi] - (pos + 4));
        i = i + 1;
    }

    // find main and emit trampoline at the end
    let main_i = 0;
    let main_found = 0;
    i = 0;
    while i < nf {
        if fname[i] == main_nid { main_found = 1; main_i = i; }
        i = i + 1;
    }
    if main_found == 0 { if nf == 0 { write("slice: missing main\n"); return 4; } main_i = nf - 1; }
    let entry_off = cs[0];
    // Initialise the runtime bump heap (BSS region after static data).
    let heap_start_off = dlen;
    emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 5);
    ps[cs[3] + cs[2] * 2] = cs[0];
    ps[cs[3] + cs[2] * 2 + 1] = heap_start_off;
    cs[2] = cs[2] + 1;
    emit4(c, cs, 0);
    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
    ps[cs[3] + cs[2] * 2] = cs[0];
    ps[cs[3] + cs[2] * 2 + 1] = post[17011];
    cs[2] = cs[2] + 1;
    emit4(c, cs, 0);
    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
    ps[cs[3] + cs[2] * 2] = cs[0];
    ps[cs[3] + cs[2] * 2 + 1] = post[17010];
    cs[2] = cs[2] + 1;
    emit4(c, cs, 0);
    emit1(c, cs, 72); emit1(c, cs, 185);
    emit1(c, cs, 0); emit1(c, cs, 0); emit1(c, cs, 16); emit1(c, cs, 0);
    emit1(c, cs, 0); emit1(c, cs, 0); emit1(c, cs, 0); emit1(c, cs, 0);
    emit1(c, cs, 72); emit1(c, cs, 1); emit1(c, cs, 200);
    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
    ps[cs[3] + cs[2] * 2] = cs[0];
    ps[cs[3] + cs[2] * 2 + 1] = post[17012];
    cs[2] = cs[2] + 1;
    emit4(c, cs, 0);

    // Save argc/argv before calling main.
    emit1(c, cs, 72); emit1(c, cs, 139); emit1(c, cs, 4); emit1(c, cs, 36); // rax=[rsp]
    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
    ps[cs[3] + cs[2] * 2] = cs[0];
    ps[cs[3] + cs[2] * 2 + 1] = cs[7];
    cs[2] = cs[2] + 1;
    emit4(c, cs, 0);
    emit1(c, cs, 72); emit1(c, cs, 141); emit1(c, cs, 68); emit1(c, cs, 36); emit1(c, cs, 8); // lea rax,[rsp+8]
    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 5);
    ps[cs[3] + cs[2] * 2] = cs[0];
    ps[cs[3] + cs[2] * 2 + 1] = cs[7] + 8;
    cs[2] = cs[2] + 1;
    emit4(c, cs, 0);
    emit1(c, cs, 232);
    let callpos = cs[0];
    emit4(c, cs, flabel[main_i] - (callpos + 4));
    emit1(c, cs, 72); emit1(c, cs, 137); emit1(c, cs, 199);
    emit1(c, cs, post[262014]); emit4(c, cs, post[262009]);
    emit1(c, cs, post[262015]); emit1(c, cs, post[262016]);

    let clen = cs[0];
    if dlen > 2147483647 {
        write("stage1: data layout exceeds 2GiB\n");
        return 4;
    }
    let code_vaddr = post[262010];
    let data_vaddr = code_vaddr + clen;
    i = 0;
    while i < cs[2] {
        let pos = ps[cs[3] + i * 2];
        let off = ps[cs[3] + i * 2 + 1];
        let disp = data_vaddr + off - (code_vaddr + pos + 4);
        if disp > 2147483647 || disp < 0 - 2147483648 {
            write("stage1: data offset exceeds RIP-relative disp32\n");
            return 4;
        }
        put32(c, pos, disp);
        i = i + 1;
    }
    let total = 120 + clen + dlen + post[262012];
    let filetotal = 120 + clen + st[6];
    if filetotal > 1900000 { write("stage1: output too large\n"); return 4; }
    let o: Slice[U8] = slice(out, 0, 1900000);
    o[0] = 127; o[1] = 69; o[2] = 76; o[3] = 70;
    o[4] = post[262001]; o[5] = post[262002]; o[6] = 1;
    put16(o, 16, post[262003]); put16(o, 18, post[262004]); put32(o, 20, 1);
    put64(o, 24, code_vaddr + entry_off); put64(o, 32, 64); put64(o, 40, 0);
    put32(o, 48, 0); put16(o, 52, 64); put16(o, 54, 56);
    put16(o, 56, 1); put16(o, 58, 0); put16(o, 60, 0); put16(o, 62, 0);
    put32(o, 64, 1); put32(o, 68, 7); put64(o, 72, 0);
    put64(o, 80, 4194304); put64(o, 88, 4194304);
    put64(o, 96, filetotal); put64(o, 104, total); put64(o, 112, post[262011]);
    let dst_code: Slice[U8] = slice(out, 120, clen);
    let src_code: Slice[U8] = slice_at(c, 0, clen);
    copy(dst_code, src_code, clen);
    let dst_data: Slice[U8] = slice(out, 120 + clen, st[6]);
    let src_data: Slice[U8] = slice_at(ds, 0, st[6]);
    copy(dst_data, src_data, st[6]);
    if write_file(oup, out, filetotal) < 0 { write("slice: write failed\n"); return 5; }
    write("slice ok\n");
    return 0;
}
