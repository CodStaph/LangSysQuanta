// ls-ref/http-keepalive.ls — keep-alive policy (E8: index_from + byte_at + sub_str)
// Exit codes: 0=ok, 2=v11 should keep alive, 3=close should not
// Equal work to c-ref/http-keepalive.c: the same policy scan (find the
// Connection: header, space-skip, compare against keep-alive/close;
// fall back to the HTTP/1.1 default) with the same assertions.
fn wants_keepalive(req: Str) -> Int {
    let pos: Int = req.index_from("Connection:", 0);
    if pos >= 0 {
        let p: Int = pos + 11;
        while req.byte_at(p) == 32 { p = p + 1; }
        // strncmp faces: the comparison length rides the remaining bytes
        let rest: Int = req.len() - p;
        let ka_len: Int = 10;
        if rest < 10 { ka_len = rest; }
        if req.sub_str(p, ka_len) == "keep-alive" { return 1; }
        let cl_len: Int = 5;
        if rest < 5 { cl_len = rest; }
        if req.sub_str(p, cl_len) == "close" { return 0; }
    }
    // the default: HTTP/1.1 keeps alive
    if req.sub_str(0, 4) == "GET " {
        if req.index_from("HTTP/1.1", 0) >= 0 { return 1; }
    }
    return 0;
}
fn main() -> Int {
    let v11: Str = "GET /health HTTP/1.1\r\nHost: local\r\n\r\n";
    if wants_keepalive(v11) != 1 { return 2; }
    let v10_close: Str = "GET /health HTTP/1.0\r\nConnection: close\r\n\r\n";
    if wants_keepalive(v10_close) != 0 { return 3; }
    return 0;
}
