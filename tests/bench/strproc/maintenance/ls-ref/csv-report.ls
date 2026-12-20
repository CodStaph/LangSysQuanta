// ls-ref/csv-report.ls — CSV metric rows into a report line
// (strproc maintenance variant: the cost-gate's Str-dense FIT corpus;
// NOT in bench-perf's 8-category performance enumeration — see
// strproc/README.md)
// Exit codes: 0=ok, 2=field face, 3=report face
fn field(row: Str, idx: Int) -> Str {
    let i: Int = 0;
    let at: Int = 0;
    let start: Int = 0;
    let n: Int = row.len();
    while i <= n {
        if i == n || row.byte_at(i) == 44 {
            if at == idx { return row.sub_str(start, i - start); }
            at = at + 1;
            start = i + 1;
        }
        i = i + 1;
    }
    return "";
}

fn kind_of(row: Str) -> Int {
    let head: Str = field(row, 0);
    if head == "cpu" { return 1; }
    if head == "mem" { return 2; }
    if head == "io" { return 3; }
    return 0;
}

fn join_pair(a: Str, b: Str) -> Str {
    let sep: Str = ":";
    let o: Str = a.concat(sep);
    return o.concat(b);
}

fn report_line(cpu: Str, mem: Str) -> Str {
    let c1: Str = "cpu ";
    let p1: Str = c1.concat(cpu);
    let m1: Str = p1.concat(", mem ");
    let p2: Str = m1.concat(mem);
    return p2.concat(".");
}

fn entry_ok(row: Str) -> Int {
    let unit: Str = field(row, 2);
    if unit != "ms" { return 0; }
    if field(row, 0) == "" { return 0; }
    return 1;
}

fn main() -> Int {
    let r1: Str = "cpu,120,ms";
    let r2: Str = "mem,48,ms";
    let r3: Str = "io,7,pct";
    if field(r1, 0) != "cpu" { return 2; }
    if field(r1, 2) != "ms" { return 2; }
    if kind_of(r2) != 2 { return 2; }
    if kind_of(r3) != 3 { return 2; }
    if entry_ok(r1) != 1 { return 2; }
    if entry_ok(r3) != 0 { return 2; }
    let line: Str = report_line("120", "48");
    if line != "cpu 120, mem 48." { return 3; }
    if join_pair("load", "high") != "load:high" { return 3; }
    return 0;
}
