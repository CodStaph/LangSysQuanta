profile kernel;

fn leak() -> Int {
    let x: iso[Int] = 5;
    0
}

fn main() -> Int {
    leak()
}
