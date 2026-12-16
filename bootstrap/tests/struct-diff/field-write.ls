// struct-diff corpus 1 (minimal repro): struct field write + read.
// The S3-1 defect signature: stage2_self compiling this fails with
// `struct: unknown field` while the seed-built reference compiles it.
struct Point { x: Int, y: Int }

fn main() -> Int {
    let p: Point;
    p.x = 3;
    p.y = 4;
    write("field-write ok\n");
    return p.x + p.y;
}
