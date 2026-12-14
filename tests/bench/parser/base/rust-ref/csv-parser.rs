//! rust-ref/csv-parser.rs — the parser category's base task (S4-5).
//!
//! A CSV row parser: fixed-width fields, no quoting (the base face);
//! the maintenance variant adds escape handling. The L-Sys task is
//! the same parser in the safe subset.

const MAX_FIELDS: usize = 8;
const MAX_LEN: usize = 64;

/// parse one row (no quotes): fields split on commas, empty fields kept
fn parse_row(line: &str) -> Vec<String> {
    let mut out = Vec::new();
    for part in line.split(',') {
        if out.len() >= MAX_FIELDS {
            break;
        }
        let mut s = String::new();
        for c in part.chars() {
            if s.len() >= MAX_LEN {
                break;
            }
            s.push(c);
        }
        out.push(s);
    }
    out
}

fn main() {
    let fields = parse_row("alpha,beta,gamma,delta");
    if fields.len() != 4
        || fields[0] != "alpha"
        || fields[1] != "beta"
        || fields[2] != "gamma"
        || fields[3] != "delta"
    {
        std::process::exit(2);
    }
    let fields = parse_row("a,,c");
    if fields.len() != 3 || !fields[1].is_empty() {
        std::process::exit(3);
    }
}
