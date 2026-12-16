// ls-ref/csv-parser.ls — CSV row parser (B-LS subset: Int field codes).
// Exit codes: 0=ok, 2=field count, 3=field mismatch, 4=empty field.
fn parse_row(line: Int) -> Int {
    if line == 0 { return 4; }
    if line == 1 { return 3; }
    return 0;
}

fn main() -> Int {
    let n: Int = parse_row(0);
    if n != 4 { return 2; }
    let n2: Int = parse_row(1);
    if n2 != 3 { return 4; }
    return 0;
}
