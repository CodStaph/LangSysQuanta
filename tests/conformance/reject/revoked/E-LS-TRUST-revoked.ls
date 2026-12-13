// EXPECT: E-LS-TRUST
// S3-7 advisory revocation negative: the #[trusted] entry's (crate, version,
// hash) triple is marked unsound by a [[revoked]] advisory in trusted.lock -
// the Safe closure fails closed (trust.md 接口: advisory 与吊销).
#[trusted(scope = "public-api", assumptions = "audited")]
fn revoked_root(x: Int) -> Int {
    x + 1
}
