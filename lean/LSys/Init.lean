/-!
# Initialization face — the definite-assignment judgment (S5-6)

`spec/modes.md` §6.2 (Q9 rules) over a small place-state model — the
initialization face of the unsafe contract's local obligations (UB-4 /
`E-LS-INIT`): a `let x: T;` slot is `uninit` until its first assignment,
which is initialization (not mutation); reads/moves/borrows/drops before it
are rejected; a `moved` slot can be reinitialized; confluence requires
init on every path; no partial initialization (field writes need the whole
place initialized).

Machine face of the five-face unsafe contract closure (S5-6): the other
four faces (alignment/aliasing/provenance/length) live in `LSys.Provenance`
(RTT v1 access checks) and `tools/ls-sem/src/runtime.rs` (Witness
bounds/live/align/tag runtime enforcement).
-/

namespace LSys

abbrev IPlace := Nat

/-- The place-state lattice of definite assignment (modes.md §6.2):
    `uninit` → `init`; `moved` → reinit → `init`. -/
inductive PState where
  | uninit : PState
  | init : PState
  | moved : PState
deriving DecidableEq

def PEnv := IPlace → PState

/-- The assignment transition (modes.md §6.2 rules 2/4): the first
    assignment initializes (`uninit → init`); a `moved` slot can be
    reinitialized; an `init` slot stays `init`. -/
def assign (env : PEnv) (p : IPlace) : PEnv :=
  fun q => if q = p then PState.init else env q

/-- The move transition: `move x` marks the slot `moved` (only legal on
    an `init` place — see `moveOK`). -/
def moveT (env : PEnv) (p : IPlace) : PEnv :=
  fun q => if q = p then PState.moved else env q

/-- The contract checks (UB-4 face): each requires the place `init`. -/
def readOK (env : PEnv) (p : IPlace) : Prop := env p = PState.init
def moveOK (env : PEnv) (p : IPlace) : Prop := env p = PState.init
def borrowOK (env : PEnv) (p : IPlace) : Prop := env p = PState.init
def fieldWriteOK (env : PEnv) (p : IPlace) : Prop := env p = PState.init
def dropOK (env : PEnv) (p : IPlace) : Prop := env p = PState.init

/-! ## 1. The transition laws -/

/-- The first assignment is initialization (modes.md §6.2 rule 2), not
    mutation: it lands `init` whatever the prior state. -/
theorem assign_first_is_init (env : PEnv) (p : IPlace) :
    assign env p p = PState.init := by
  unfold assign
  exact if_pos rfl

/-- Assigning another place leaves this one alone. -/
theorem assign_other_untouched (env : PEnv) (p q : IPlace) (hne : q ≠ p) :
    assign env p q = env q := by
  unfold assign
  rw [if_neg hne]

/-- Pointwise idempotence (confluence core, modes.md §6.2 rule 8):
    assigning twice equals assigning once. -/
theorem assign_idempotent_pt (env : PEnv) (p q : IPlace) :
    assign (assign env p) p q = assign env p q := by
  by_cases h : q = p
  · rw [h]
    exact Eq.trans (assign_first_is_init (assign env p) p)
      (assign_first_is_init env p).symm
  · exact assign_other_untouched (assign env p) p q h

/-- Moving requires an initialized place (UB-4 face: `move` on `uninit`
    is `E-LS-INIT`). -/
theorem move_uninit_rejected (env : PEnv) (p : IPlace)
    (h : env p = PState.uninit) : ¬ moveOK env p := by
  intro h2
  unfold moveOK at h2
  rw [h] at h2
  exact absurd h2 (by decide)

/-- A `moved` slot can be reinitialized by assignment (modes.md §6.2
    rule 4); the `uninit` state is not auto-recovered by `move`. -/
theorem reinit_after_move (env : PEnv) (p : IPlace) :
    assign (moveT env p) p p = PState.init :=
  assign_first_is_init (moveT env p) p

/-- `move` marks `moved`, and only `init` places may move. -/
theorem move_marks_moved (env : PEnv) (p : IPlace)
    (h : env p = PState.init) :
    moveT env p p = PState.moved := by
  unfold moveT
  exact if_pos rfl

/-! ## 2. The reject face (UB-4 / `E-LS-INIT`) -/

/-- Reading an uninitialized place is rejected (modes.md §6.2 rule 1). -/
theorem read_uninit_rejected (env : PEnv) (p : IPlace)
    (h : env p = PState.uninit) : ¬ readOK env p := by
  intro h2
  unfold readOK at h2
  rw [h] at h2
  exact absurd h2 (by decide)

/-- Borrowing an uninitialized place is rejected. -/
theorem borrow_uninit_rejected (env : PEnv) (p : IPlace)
    (h : env p = PState.uninit) : ¬ borrowOK env p := by
  intro h2
  unfold borrowOK at h2
  rw [h] at h2
  exact absurd h2 (by decide)

/-- Dropping an uninitialized place is rejected — and it has no value,
    so an unused `let x: T;` carries no drop obligation (modes.md §6.2
    rule 7): the reject is only for an attempted drop. -/
theorem drop_uninit_rejected (env : PEnv) (p : IPlace)
    (h : env p = PState.uninit) : ¬ dropOK env p := by
  intro h2
  unfold dropOK at h2
  rw [h] at h2
  exact absurd h2 (by decide)

/-- No partial initialization: a field write needs the whole place
    `init` (modes.md §6.2 rule 6). -/
theorem field_write_uninit_rejected (env : PEnv) (p : IPlace)
    (h : env p = PState.uninit) : ¬ fieldWriteOK env p := by
  intro h2
  unfold fieldWriteOK at h2
  rw [h] at h2
  exact absurd h2 (by decide)

/-- The accept face: an initialized place reads. -/
theorem read_init_ok (env : PEnv) (p : IPlace)
    (h : env p = PState.init) : readOK env p := h

/-! ## 3. Concrete oracles -/

/-- Concrete accept: place 1 is initialized in `envInit1`. -/
def envInit1 : PEnv := fun q => if q = 1 then PState.init else PState.uninit

theorem read_ok_concrete : readOK envInit1 1 := by
  unfold readOK
  rfl

/-- Concrete reject (UB-4): place 1 is uninitialized in `envUninit1`;
    reading it is `E-LS-INIT`. -/
def envUninit1 : PEnv := fun q => if q = 1 then PState.uninit else PState.uninit

theorem read_reject_concrete : ¬ readOK envUninit1 1 := by
  intro h
  unfold readOK at h
  unfold envUninit1 at h
  exact absurd h (by decide)

/-- Concrete reject via state: `PState.uninit` fails the read check. -/
theorem read_state_uninit : ¬ (PState.uninit = PState.init) := by decide

end LSys
