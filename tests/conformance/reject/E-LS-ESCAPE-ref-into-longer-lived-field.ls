// EXPECT: E-LS-ESCAPE
// A-4: a `ref` borrowed inside region R (carried by struct `m1`) is
// stored into a field of a struct living in the function ambient —
// the destination outlives the borrowed lifetime (00 s4.9: E-LS-ESCAPE).
struct Inner { v: Int }
struct Mid { h: ref[Inner] }
struct Outer { m: Mid }

fn leak() {
    let a: Inner = Inner { v: 0 };
    borrow mut a as r1 {
        let m0: Mid = Mid { h: r1 };
        let mut o: Outer = Outer { m: m0 };
        region R {
            let b: Inner = Inner { v: 1 };
            borrow mut b as r2 {
                let m1: Mid = Mid { h: r2 };
                o.m = m1;
            }
        }
    }
}
