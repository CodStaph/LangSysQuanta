//! rust-ref/csv-parser-escape.rs — the parser maintenance variant (S4-5):
//! the base parser + escape handling (quoted fields, "" escapes).

const MAX_FIELDS: usize = 8;
const MAX_LEN: usize = 64;

/// parse one row with quoting: "a,b" is one field; "" inside quotes is
/// a literal quote
fn parse_row(line: &str) -> Vec<String> {
    let mut out = Vec::new();
    let bytes = line.as_bytes();
    let mut i = 0usize;
    while i < bytes.len() && out.len() < MAX_FIELDS {
        let mut s = String::new();
        if bytes[i] == b'"' {
            i += 1;
            loop {
                if i >= bytes.len() {
                    break;
                }
                if bytes[i] == b'"' {
                    if i + 1 < bytes.len() && bytes[i + 1] == b'"' {
                        // "" escape: a literal quote; keep reading
                        if s.len() < MAX_LEN {
                            s.push('"');
                        }
                        i += 2;
                        continue;
                    }
                    break;  // the closing quote
                }
                if s.len() < MAX_LEN {
                    s.push(bytes[i] as char);
                }
                i += 1;
            }
            if i < bytes.len() && bytes[i] == b'"' {
                i += 1;  // consume the closing quote
            }
        } else {
            while i < bytes.len()
                && bytes[i] != b','
                && bytes[i] != b'\n'
            {
                if s.len() < MAX_LEN {
                    s.push(bytes[i] as char);
                }
                i += 1;
            }
        }
        out.push(s);
        if i < bytes.len() && bytes[i] == b',' {
            i += 1;
        }
    }
    out
}

fn main() {
    let fields = parse_row("\"a,b\",c");
    if fields.len() != 2 || fields[0] != "a,b" || fields[1] != "c" {
        std::process::exit(2);
    }
    let fields = parse_row("\"say \"\"hi\"\"\",x");
    if fields.len() != 2 || fields[0] != "say \"hi\"" || fields[1] != "x" {
        std::process::exit(3);
    }
}
