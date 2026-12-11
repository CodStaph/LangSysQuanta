// Positive: agent profile const arithmetic within range — the checked
// face rejects only actual overflow (REQ-015/REQ-106, S1-1).
profile agent;

fn main() -> Int {
    let x = 9223372036854775807 - 1;
    x
}
