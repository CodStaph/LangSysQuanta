// struct-diff corpus 3: two structs, field access interleaved with scalars.
struct Box { v: Int }
struct Cell { w: Int }

fn main() -> Int {
    let b: Box;
    b.v = 7;
    let c: Cell;
    c.w = b.v + 1;
    write("interleave ok\n");
    return c.w;
}
