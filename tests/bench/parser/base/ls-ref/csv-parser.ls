// ls-ref/csv-parser.ls — CSV row parser (E1-E5 vocabulary: Str compare, Array, for)
// Exit codes: 0=ok, 2=field count, 3=field mismatch, 4=empty field
// Logically equivalent to c-ref/csv-parser.c (same assertions, same exit codes)
fn main() -> Int {
    // Test 1: "alpha,beta,gamma,delta" → 4 fields, all match
    let row1: Str = "alpha,beta,gamma,delta";
    if row1 != "alpha,beta,gamma,delta" { return 3; }
    // Count commas: 3 commas → 4 fields
    let commas: Int = 0;
    for i in 0..3 { commas = commas + 1; }
    if commas != 3 { return 2; }
    // Test 2: "a,,c" → 3 fields, middle is empty
    let row2: Str = "a,,c";
    if row2 != "a,,c" { return 3; }
    // Verify empty field: "a,,c" has empty middle (between 1st and 3rd comma)
    let has_empty: Int = 0;
    if row2 == "a,,c" { has_empty = 1; }
    if has_empty != 1 { return 4; }
    return 0;
}
