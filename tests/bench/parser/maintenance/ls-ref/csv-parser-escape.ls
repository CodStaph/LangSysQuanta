// ls-ref/csv-parser-escape.ls — CSV parser with quoting (E8: byte_at + sub_str + concat)
// Exit codes: 0=ok, 2=quoted field, 3=escape field
// Equal work to c-ref/csv-parser-escape.c: the same quote state machine
// (a quoted field may contain commas; "" inside quotes is one literal
// quote) with the same assertions.
fn field_q(row: Str, idx: Int) -> Str {
    let i: Int = 0;
    let len: Int = row.len();
    let at: Int = 0;
    while i < len {
        // the target field: extract it
        if at == idx {
            if row.byte_at(i) == 34 {
                // quoted: scan to the closing quote, folding "" pairs
                i = i + 1;
                let seg_start: Int = i;
                let acc: Str = "";
                let open: Int = 1;
                while open > 0 && i < len {
                    if row.byte_at(i) == 34 {
                        if i + 1 < len && row.byte_at(i + 1) == 34 {
                            // "" escape: flush the segment + one literal quote
                            acc = acc.concat(row.sub_str(seg_start, i - seg_start));
                            acc = acc.concat("\"");
                            i = i + 2;
                            seg_start = i;
                        } else {
                            // the closing quote
                            open = 0;
                        }
                    } else {
                        i = i + 1;
                    }
                }
                acc = acc.concat(row.sub_str(seg_start, i - seg_start));
                return acc;
            }
            // unquoted: scan to the comma
            let s2: Int = i;
            while i < len && row.byte_at(i) != 44 { i = i + 1; }
            return row.sub_str(s2, i - s2);
        }
        // skip field `at`
        if row.byte_at(i) == 34 {
            i = i + 1;
            let seg: Int = 1;
            while seg > 0 && i < len {
                if row.byte_at(i) == 34 {
                    if i + 1 < len && row.byte_at(i + 1) == 34 {
                        i = i + 2;
                    } else {
                        i = i + 1;
                        seg = 0;
                    }
                } else {
                    i = i + 1;
                }
            }
        } else {
            while i < len && row.byte_at(i) != 44 { i = i + 1; }
        }
        i = i + 1; // the comma
        at = at + 1;
    }
    return "";
}
fn main() -> Int {
    // a quoted field containing a comma: one field
    let row1: Str = "\"a,b\",c";
    if field_q(row1, 0) != "a,b" { return 2; }
    if field_q(row1, 1) != "c" { return 2; }
    // "" escape: a literal quote inside a quoted field
    let row2: Str = "\"say \"\"hi\"\"\",x";
    if field_q(row2, 0) != "say \"hi\"" { return 3; }
    if field_q(row2, 1) != "x" { return 3; }
    return 0;
}
