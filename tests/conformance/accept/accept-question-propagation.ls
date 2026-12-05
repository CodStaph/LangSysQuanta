// Positive: `?` propagation along a Result chain.
fn parse(s: Str) -> Result[Int, Error] {
    if s.len == 0 { return Result.Err(Error.InvalidCap); }
    return Result.Ok(1);
}
fn f(s: Str) -> Result[Int, Error] {
    let v = parse(s)?;
    return Result.Ok(v + 1);
}
