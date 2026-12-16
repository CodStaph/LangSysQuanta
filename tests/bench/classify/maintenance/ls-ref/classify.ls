// ls-ref/classify.ls — classify maintenance (same logic, extra edge).
fn classify(n: Int) -> Int {
    if n == 0 { return 100; }
    if n == 1 { return 300; }
    return 200;
}

fn main() -> Int {
    if classify(0) == 100 && classify(1) == 300 && classify(9) == 200 { return 0; }
    if classify(-1) != 200 { return 7; }
    return 0;
}
