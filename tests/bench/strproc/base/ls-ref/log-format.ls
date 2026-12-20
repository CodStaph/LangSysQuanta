// ls-ref/log-format.ls — log-line assembly and severity gate
// (strproc: the cost-gate's Str-dense FIT corpus; NOT in bench-perf's
// 8-category performance enumeration — see strproc/README.md)
// Exit codes: 0=ok, 2=severity face, 3=assembly face
fn level_rank(level: Str) -> Int {
    if level == "debug" { return 0; }
    if level == "info" { return 1; }
    if level == "warn" { return 2; }
    if level == "error" { return 3; }
    return 4;
}

fn is_fatal(level: Str) -> Int {
    if level == "error" { return 1; }
    return 0;
}

fn short_tag(level: Str) -> Str {
    if level == "warn" { return "W"; }
    if level == "error" { return "E"; }
    return "I";
}

fn format_line(ts: Str, level: Str, msg: Str) -> Str {
    let tag: Str = short_tag(level);
    let t: Str = ts.concat("] ");
    let lb: Str = "[";
    let head: Str = lb.concat(t);
    let tagged: Str = head.concat(tag);
    let body: Str = tagged.concat(": ");
    return body.concat(msg);
}

fn trimmed(line: Str) -> Str {
    let i: Int = 0;
    let n: Int = line.len();
    while i < n && line.byte_at(i) == 32 { i = i + 1; }
    return line.sub_str(i, n - i);
}

fn main() -> Int {
    if level_rank("debug") != 0 { return 2; }
    if level_rank("error") != 3 { return 2; }
    if is_fatal("warn") != 0 { return 2; }
    if is_fatal("error") != 1 { return 2; }
    if short_tag("info") != "I" { return 2; }
    if short_tag("error") != "E" { return 2; }
    if trimmed("  ready  ") != "ready  " { return 3; }
    let line: Str = format_line("12:00:01", "warn", "disk almost full");
    if line != "[12:00:01] W: disk almost full" { return 3; }
    if line.len() != 30 { return 3; }
    return 0;
}
