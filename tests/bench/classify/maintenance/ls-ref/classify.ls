fn classify(n: Int) -> Int {
    match n {
        0 => 100,
        1 => 300,
        2 => 400,
        _ => 200,
    }
}

fn main() -> Int {
    if classify(0) == 100 && classify(1) == 300 && classify(2) == 400 && classify(9) == 200 { 0 } else { 7 }
}
