// strfn-unknown.ls — struct fn param with unknown type (E-StrFn negative)
// EXPECT: E-LS-UNKNOWN-TYPE (unknown type in fn signature)
fn main() -> Int {
    let x: Unknown = 0;
    return x;
}
