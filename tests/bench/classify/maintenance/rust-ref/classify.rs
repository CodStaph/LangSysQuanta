fn classify(n: i64) -> i64 { if n == 0 { 100 } else if n == 1 { 300 } else if n == 2 { 400 } else { 200 } }
fn main() {
    if classify(0) != 100 { std::process::exit(1); }
    if classify(1) != 300 { std::process::exit(2); }
    if classify(2) != 400 { std::process::exit(4); }
    if classify(9) != 200 { std::process::exit(3); }
}
