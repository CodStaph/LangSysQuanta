//! rust-ref/http-keepalive.rs — the http maintenance variant (S4-5):
//! the base server + keep-alive support (HTTP/1.1 defaults keep-alive;
//! 1.0 needs the explicit header).

fn wants_keepalive(req: &str) -> bool {
    if let Some(idx) = req.find("Connection:") {
        let rest = &req[idx + 11..];
        let rest = rest.trim_start();
        if rest.starts_with("keep-alive") {
            return true;
        }
        if rest.starts_with("close") {
            return false;
        }
    }
    req.starts_with("GET ") && req.contains("HTTP/1.1")
}

fn main() {
    let v11 = "GET /health HTTP/1.1\r\nHost: local\r\n\r\n";
    let v10_close =
        "GET /health HTTP/1.0\r\nConnection: close\r\n\r\n";
    if !wants_keepalive(v11) {
        std::process::exit(2);
    }
    if wants_keepalive(v10_close) {
        std::process::exit(3);
    }
    let body = "OK";
    println!(
        "HTTP/1.1 200 OK\r\nConnection: keep-alive\r\n\
         Content-Length: {}\r\n\r\n{}",
        body.len(),
        body
    );
}
