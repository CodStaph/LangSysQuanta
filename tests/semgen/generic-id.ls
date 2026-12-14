fn id[T](x: T) -> T { x }

fn main() -> Int {
    if id(42) == 42 { 0 } else { 7 }
}
