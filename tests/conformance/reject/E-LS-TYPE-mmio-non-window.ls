// EXPECT: E-LS-TYPE
// Negative: MMIO builtin method on a non-Mmio[T] receiver - UB-11 face:
// typed MMIO access is the volatile-safe surface (SD6, 08 s1 pilot
// three; the twin of dossiers/mmio/reject.ls at the machine-checked face).
fn main() -> Int eff(Hw) {
    let plain = 5;
    plain.store_u8(0, 65)
}
