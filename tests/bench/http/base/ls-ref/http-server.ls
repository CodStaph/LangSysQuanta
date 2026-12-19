// ls-ref/http-server.ls — HTTP request-line parser (E8: byte_at scan + sub_str extraction)
// Exit codes: 0=ok, 2=bad method, 3=bad path
// Equal work to c-ref/http-server.c: the same request-line scan (the
// method runs to the first space, the path to the next space or line
// end) with the same assertions on the canned request.
fn split_component(req: Str, comp: Int) -> Str {
    let i: Int = 0;
    let len: Int = req.len();
    let seg: Int = 0;
    let start: Int = 0;
    while i < len {
        let b: Int = req.byte_at(i);
        // a segment ends at a space, CR or LF (the request line's faces)
        if b == 32 || b == 13 || b == 10 {
            if seg == comp { return req.sub_str(start, i - start); }
            seg = seg + 1;
            start = i + 1;
        }
        i = i + 1;
    }
    if seg == comp { return req.sub_str(start, i - start); }
    return "";
}
fn main() -> Int {
    // a canned request (the socket face is the model's task - the c-ref)
    let req: Str = "GET /health HTTP/1.0\r\nHost: local\r\n\r\n";
    if split_component(req, 0) != "GET" { return 2; }
    if split_component(req, 1) != "/health" { return 3; }
    if split_component(req, 2) != "HTTP/1.0" { return 2; }
    return 0;
}
