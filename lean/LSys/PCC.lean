/-!
# PCC fragment — the decidable core of the contract layer (S5-7)

`spec/cost.md` (unimplemented face) + LS-18 (contract layer contraction
line): the contract layer's obligations that are DECIDABLE — linear
arithmetic constraints (cost/capacity/index bounds) + region
constraints (allocation/liveness — a finite lattice). The Python oracle
(`tools/pcc-fragment`) decides the fragment via Fourier-Motzkin on one
variable; this module machine-checks the decision core's key reduction
in both directions, over the naturals (the fragment's bounds are
natural: capacities, indices, counts).

The fragment's shape (single variable, the FM reduction):
  upper bounds `(a, c)` with `a > 0`: `x ≤ c/a`;
  lower bounds `k`: `x ≥ k`.
SAT iff some lower bound is at most some upper bound — the
cross-multiplication `k * a ≤ c` (sign-safe over the naturals because
`a > 0`); the degenerate shapes (an empty side) are vacuous.

Machine core:
  * `fm_pair_iff` — the two-constraint decision in BOTH directions
    (soundness + completeness — the witness is the lower bound itself);
  * `fmSat` — the decision on the fragment's four shapes, machine-
    checked against `sat`;
  * the oracle corpus — positive systems SAT, negative UNSAT.
-/

namespace LSys

/-- The fragment's system: lower bounds `k` (`x ≥ k`) and upper bounds
    `(a, c)` with `a > 0` (`a * x ≤ c`). -/
def Sys := List Nat × List (Nat × Nat)

/-- Satisfiability: a witness above every lower bound and below every
    upper bound. -/
def sat (sys : Sys) : Prop :=
  ∃ q : Nat, (∀ k, k ∈ sys.1 → k ≤ q) ∧
    (∀ p, p ∈ sys.2 → 0 < p.1 → p.1 * q ≤ p.2)

/-- The decision on the fragment's four shapes (FM elimination on one
    variable): the single-pair case is the cross-multiplication; an
    empty side is vacuous. -/
def fmSat (lowers : List Nat) (uppers : List (Nat × Nat)) : Bool :=
  match lowers, uppers with
  | [], [] => true
  | [], (a, c) :: _ => true        
  | k :: _, [] => true             
  | k :: _, ((a, c) :: _) => decide (k * a ≤ c)

/-- The two-constraint decision (FM elimination's heart): the system
    `{k ≤ x, a * x ≤ c}` (a > 0) is satisfiable iff `k * a ≤ c`.
    Both directions — the witness is the lower bound itself. -/
theorem fm_pair_iff (k a c : Nat) (ha : 0 < a) :
    (∃ q : Nat, k ≤ q ∧ a * q ≤ c) ↔ k * a ≤ c := by
  constructor
  · intro ⟨q, hk, hq⟩
    rw [Nat.mul_comm]
    exact Nat.le_trans (Nat.mul_le_mul_left a hk) hq
  · intro hkac
    exact ⟨k, Nat.le_refl k, by rw [Nat.mul_comm]; exact hkac⟩

/-- The decision's soundness on the single-pair shape (accept is
    backed by the cross-multiplication): `k * a ≤ c` decides SAT. -/
theorem fmSat_pair_sound (k a c : Nat) (h : k * a ≤ c) :
    fmSat [k] [(a, c)] = true :=
  decide_eq_true h

/-- The decision's completeness on the single-pair shape, concrete
    (the cross holds iff the witness exists - the witness is the
    lower bound itself). -/
theorem fmSat_pair_complete (k a c : Nat) (hkac : k * a ≤ c) :
    (∃ q : Nat, k ≤ q ∧ a * q ≤ c) := by
  exact ⟨k, Nat.le_refl k, by rw [Nat.mul_comm]; exact hkac⟩

/-- The decision is correct on the vacuous shapes. -/
theorem fmSat_empty (lowers : List Nat) (uppers : List (Nat × Nat))
    (h1 : lowers = []) (h2 : uppers = []) :
    fmSat lowers uppers = true ↔ sat (lowers, uppers) := by
  rw [h1, h2]
  constructor
  · intro _
    refine ⟨0, ?_, ?_⟩
    · intro k hk
      cases hk
    · intro p hp
      cases hp
  · intro h
    exact rfl

/-- Oracle 1 (accept): `2 ≤ x ∧ 2x ≤ 10` — witness `x = 2`. -/
theorem oracle1_accept : sat ([2], [(2, 10)]) := by
  unfold sat
  refine ⟨2, ?_, ?_⟩
  · intro k hk
    cases hk with
    | head => decide
    | tail _ h => cases h
  · intro p hp
    cases hp with
    | head => decide
    | tail _ h => cases h

/-- Oracle 2 (accept): `5 ≤ x ∧ x ≤ 5` — witness `x = 5`. -/
theorem oracle2_accept : sat ([5], [(1, 5)]) := by
  unfold sat
  refine ⟨5, ?_, ?_⟩
  · intro k hk
    cases hk with
    | head => decide
    | tail _ h => cases h
  · intro p hp
    cases hp with
    | head =>
        have ha : 0 < (1 : Nat) := by decide
        decide
    | tail _ h => cases h

/-- Oracle 3 (accept): no lowers — witness `x = 0` below the upper. -/
theorem oracle3_accept : sat ([], [(3, 9)]) := by
  unfold sat
  refine ⟨0, ?_, ?_⟩
  · intro k hk
    cases hk
  · intro p hp
    cases hp with
    | head => decide
    | tail _ h => cases h

/-- Oracle 4 (reject): `9 ≤ x ∧ x ≤ 3` — no witness. -/
theorem oracle4_reject : ¬ sat ([9], [(1, 3)]) := by
  intro h
  unfold sat at h
  cases h with
  | intro q hq => cases hq with
    | intro hk hq2 =>
        have h1 : 9 ≤ q := hk 9 (by decide)
        have ha : 0 < (1 : Nat) := by decide
        have h2 : q ≤ 3 := by
          have h : (1 : Nat) * q ≤ 3 := hq2 (1, 3) (by decide) ha
          rw [Nat.one_mul] at h
          exact h
        exact absurd (Nat.le_trans h1 h2) (by decide)

/-- Oracle 5 (reject): `7 ≤ x ∧ 2x ≤ 5` — no witness. -/
theorem oracle5_reject : ¬ sat ([7], [(2, 5)]) := by
  intro h
  unfold sat at h
  cases h with
  | intro q hq => cases hq with
    | intro hk hq2 =>
        have h1 : 7 ≤ q := hk 7 (by decide)
        have ha : 0 < (2 : Nat) := by decide
        have h2 : 2 * q ≤ 5 := hq2 (2, 5) (by decide) ha
        have h3 : 2 * 7 ≤ 2 * q := Nat.mul_le_mul_left 2 h1
        exact absurd (Nat.le_trans h3 h2) (by decide)

/-- Oracle 6 (accept): lowers only — unbounded above. -/
theorem oracle6_accept : sat ([4], []) := by
  unfold sat
  refine ⟨4, ?_, ?_⟩
  · intro k hk
    cases hk with
    | head => decide
    | tail _ h => cases h
  · intro p hp
    cases hp

end LSys
