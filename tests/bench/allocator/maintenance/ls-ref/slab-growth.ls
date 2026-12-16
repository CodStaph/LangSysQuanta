// ls-ref/slab-growth.ls — slab allocator maintenance (growth edge).
struct Slab { cap: Int, free_count: Int, used: Int }

fn main() -> Int {
    let s: Slab;
    if 4096 % 64 != 0 || 4096 > 4096 { return 2; }
    s.cap = 4096 / 64;
    s.free_count = s.cap;
    s.used = 0;
    let i = 0;
    while i < 1000 {
        if s.free_count == 0 { return 3; }
        s.free_count = s.free_count - 1;
        s.used = s.used + 1;
        s.free_count = s.free_count + 1;
        s.used = s.used - 1;
        i = i + 1;
    }
    let n = 0;
    let i2 = 0;
    while i2 < s.cap {
        if s.free_count == 0 { break; }
        s.free_count = s.free_count - 1;
        s.used = s.used + 1;
        n = n + 1;
        i2 = i2 + 1;
    }
    if n != s.cap { return 4; }
    let i3 = 0;
    while i3 < n {
        s.free_count = s.free_count + 1;
        s.used = s.used - 1;
        i3 = i3 + 1;
    }
    if s.used != 0 { return 5; }
    let i4 = 0;
    while i4 < 100 {
        if s.free_count == 0 { return 6; }
        s.free_count = s.free_count - 1;
        s.used = s.used + 1;
        s.free_count = s.free_count + 1;
        s.used = s.used - 1;
        i4 = i4 + 1;
    }
    return 0;
}
