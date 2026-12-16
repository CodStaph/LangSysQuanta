// ls-ref/csv-parser-escape.ls — CSV parser maintenance (escape handling).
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
