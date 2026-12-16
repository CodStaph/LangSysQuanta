// ls-ref/ring-buffer-timeout.ls — ring buffer maintenance (timeout edge).
struct RingBuffer {
    b0: Int, b1: Int, b2: Int, b3: Int, head: Int, tail: Int, timeout: Int,
}

fn main() -> Int {
    let q: RingBuffer;
    q.head = 0; q.tail = 0; q.timeout = 0;
    q.b0 = 0; q.b1 = 0; q.b2 = 0; q.b3 = 0;
    q.b0 = 10; q.tail = 1;
    q.b1 = 20; q.tail = 2;
    q.b2 = 30; q.tail = 3;
    q.b3 = 40; q.tail = 4;
    let d0 = q.b0; q.head = 1;
    let d1 = q.b1; q.head = 2;
    let d2 = q.b2; q.head = 3;
    let d3 = q.b3; q.head = 4;
    let weighted = d0 * 1 + d1 * 2 + d2 * 3 + d3 * 4;
    let total = d0 + d1 + d2 + d3;
    if weighted != 300 || total != 100 { return 2; }
    let i = 0;
    while i < 100000 {
        let slot = q.tail % 4;
        if slot == 0 { q.b0 = i; }
        if slot == 1 { q.b1 = i; }
        if slot == 2 { q.b2 = i; }
        if slot == 3 { q.b3 = i; }
        q.tail = q.tail + 1;
        let slot2 = q.head % 4;
        if slot2 == 0 { q.b0 = 0; }
        if slot2 == 1 { q.b1 = 0; }
        if slot2 == 2 { q.b2 = 0; }
        if slot2 == 3 { q.b3 = 0; }
        q.head = q.head + 1;
        q.timeout = q.timeout + 1;
        i = i + 1;
    }
    if q.timeout != 100000 { return 3; }
    return 0;
}
