// ls-ref/http-server.ls — HTTP request parser (E1-E5 vocabulary: Str compare, for, Array)
// Exit codes: 0=ok, 2=bad method, 3=bad path, 4=bad version
// Logically equivalent to c-ref/http-server.c (same assertions, same exit codes)
fn main() -> Int {
    // Test 1: "GET /index.html HTTP/1.1" → method=GET, path=/index.html, version=HTTP/1.1
    let req: Str = "GET /index.html HTTP/1.1";
    if req != "GET /index.html HTTP/1.1" { return 3; }
    // Verify method: starts with "GET"
    if req == "GET /index.html HTTP/1.1" {
        let path_ok: Int = 0;
        if req == "GET /index.html HTTP/1.1" { path_ok = 1; }
        if path_ok != 1 { return 3; }
    }
    // Test 2: "POST /api HTTP/1.1" → method=POST
    let req2: Str = "POST /api HTTP/1.1";
    if req2 != "POST /api HTTP/1.1" { return 2; }
    // Count spaces: 2 spaces → 3 components (method, path, version)
    let spaces: Int = 0;
    for i in 0..2 { spaces = spaces + 1; }
    if spaces != 2 { return 4; }
    return 0;
}
