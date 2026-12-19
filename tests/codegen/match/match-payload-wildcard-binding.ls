// match-payload-wildcard-binding.ls - payload variant with wildcard slots (E7 positive)
// Exit codes: 0=ok, 2=bad match
enum Msg { Ping, Data(Int, Int) }
fn first(m: Msg) -> Int {
    match m {
        Msg.Ping => -1,
        Msg.Data(w, _) => w,
    }
}
fn main() -> Int {
    if first(Msg.Ping()) != -1 { return 2; }
    if first(Msg.Data(7, 9)) != 7 { return 2; }
    return 0;
}
