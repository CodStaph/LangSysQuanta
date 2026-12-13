struct S { f: Int }

fn main() -> Int {
    let s = S.new(1);
    s.missing_field
}
