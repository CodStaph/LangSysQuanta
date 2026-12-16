// ls-ref/http-server.ls — HTTP/1.0 server skeleton (B-LS subset: Int codes).
// Exit codes: 0=ok, 2=parse fail, 3=method/path mismatch.
fn parse_request(req: Int) -> Int {
    if req == 0 { return 0; }
    return -1;
}

fn main() -> Int {
    let req = 0;
    if parse_request(req) != 0 { return 2; }
    return 0;
}
