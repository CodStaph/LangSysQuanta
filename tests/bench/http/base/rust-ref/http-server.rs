//! rust-ref/http-server.rs — the http category's base task (S4-5).
//!
//! A minimal HTTP/1.0 server skeleton: accept, read the request head,
//! reply 200. The maintenance variant adds keep-alive.

fn parse_request(req: &str) -> (&str, &str) {
    // the method + path (one line)
    let mut parts = req.splitn(3, ' ');
    let method = parts.next().unwrap_or("");
    let path = parts.next().unwrap_or("");
    (method, path)
}

fn main() {
    let canned = "GET /health HTTP/1.0\r\nHost: local\r\n\r\n";
    let (method, path) = parse_request(canned);
    if method != "GET" || path != "/health" {
        std::process::exit(2);
    }
    let body = "OK";
    println!(
        "HTTP/1.0 200 OK\r\nContent-Length: {}\r\n\r\n{}",
        body.len(),
        body
    );
}
