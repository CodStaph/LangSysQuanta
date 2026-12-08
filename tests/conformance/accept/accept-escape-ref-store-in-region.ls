// A-4 positive (lifetime store face): a ref borrowed from an ambient
// value may be stored into a place living in the same region, and may
// flow into a nested region — only storage beyond the borrowed
// lifetime is rejected (see the reject twin).
struct Inner { v: Int }
struct Mid { h: ref[Inner] }
struct Outer { m: Mid }

fn ok() {
    let a: Inner = Inner { v: 0 };
    borrow mut a as r1 {
        let mut h: Outer = Outer { m: Mid { h: r1 } };
        h.m = Mid { h: r1 };
        region R {
            let mut g: Outer = Outer { m: Mid { h: r1 } };
            g.m = Mid { h: r1 };
        }
    }
}
