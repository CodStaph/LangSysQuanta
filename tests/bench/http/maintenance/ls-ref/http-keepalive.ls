// ls-ref/http-keepalive.ls — HTTP server maintenance (keep-alive edge).
fn parse_request(req: Int) -> Int {
    if req == 0 { return 0; }
    return -1;
}

fn main() -> Int {
    let req = 0;
    if parse_request(req) != 0 { return 2; }
    let i = 0;
    while i < 100 {
        if parse_request(req) != 0 { return 3; }
        i = i + 1;
    }
    return 0;
}
