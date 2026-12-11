// EXPECT: E-LS-ERROR-SIZE
// Negative: a module error-domain enum with more than 64 variants
// exceeds the budget (REQ-026, S1-1) — merge or fall back to Other(u16).
enum Big {
    V000, V001, V002, V003, V004, V005, V006, V007, V008, V009,
    V010, V011, V012, V013, V014, V015, V016, V017, V018, V019,
    V020, V021, V022, V023, V024, V025, V026, V027, V028, V029,
    V030, V031, V032, V033, V034, V035, V036, V037, V038, V039,
    V040, V041, V042, V043, V044, V045, V046, V047, V048, V049,
    V050, V051, V052, V053, V054, V055, V056, V057, V058, V059,
    V060, V061, V062, V063, V064, V065, V066, V067, V068, V069,
    V070, V071, V072, V073, V074, V075,
}

fn main() -> Int {
    0
}
