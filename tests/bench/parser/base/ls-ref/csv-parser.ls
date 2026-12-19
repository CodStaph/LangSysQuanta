// ls-ref/csv-parser.ls — CSV row parser (E8 vocabulary: byte_at scan + sub_str extraction)
// Exit codes: 0=ok, 2=field count, 3=field mismatch, 4=empty field
// Equal work to c-ref/csv-parser.c: the same comma-scan state machine
// (fields split on commas, empty fields count) with the same assertions.
fn count_fields(row: Str) -> Int {
    let n: Int = 0;
    let i: Int = 0;
    let len: Int = row.len();
    while i < len {
        while i < len && row.byte_at(i) != 44 { i = i + 1; }
        n = n + 1;
        i = i + 1; // the comma
    }
    return n;
}
fn field_at(row: Str, idx: Int) -> Str {
    let i: Int = 0;
    let len: Int = row.len();
    let at: Int = 0;
    while i < len && at < idx {
        while i < len && row.byte_at(i) != 44 { i = i + 1; }
        i = i + 1;
        at = at + 1;
    }
    let start: Int = i;
    while i < len && row.byte_at(i) != 44 { i = i + 1; }
    return row.sub_str(start, i - start);
}
fn main() -> Int {
    // Test 1: "alpha,beta,gamma,delta" → 4 fields, all match
    let row1: Str = "alpha,beta,gamma,delta";
    if count_fields(row1) != 4 { return 2; }
    if field_at(row1, 0) != "alpha" { return 3; }
    if field_at(row1, 1) != "beta" { return 3; }
    if field_at(row1, 2) != "gamma" { return 3; }
    if field_at(row1, 3) != "delta" { return 3; }
    // Test 2: "a,,c" → 3 fields, middle is empty
    let row2: Str = "a,,c";
    if count_fields(row2) != 3 { return 2; }
    if field_at(row2, 1) != "" { return 4; }
    return 0;
}
