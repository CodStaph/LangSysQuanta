// struct-diff corpus 2: field read after write in main (read path).
struct Pair { a: Int, b: Int }

fn main() -> Int {
    let q: Pair;
    q.a = 10;
    q.b = 20;
    write("field-read ok\n");
    return q.a + q.b;
}
