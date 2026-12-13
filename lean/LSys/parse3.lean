import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  | join
  deriving Repr

def Prog := List Op

def wfCEF : Nat → (cells : List Nat) → Prog → Bool
  | _, _, [] => true
  | 0, _, _ => true
  | Nat.succ fuel, cells, op :: rest =>
    match op with
    | Op.read l => true && wfCEF fuel cells rest
    | Op.join => wfCEF fuel cells rest

theorem t (fuel : Nat) (ops : Prog) (cells : List Nat) :
    wfCEF (Nat.succ fuel) cells ops = true → ∀ fuel' : Nat, wfCEF fuel' cells ops = true := by
  induction ops generalizing fuel
  case nil => intros fuel' h; cases fuel' <;> simp [wfCEF]
  case cons op rest ih =>
    intros h fuel'
    cases op
    | Op.read l =>
      unfold wfCEF at h; simp only [Bool.and_eq_true] at h
      match fuel' with
      | zero => rfl
      | succ k =>
        unfold wfCEF; simp only [Bool.and_eq_true]
        exact ⟨h.1, ih k h.2⟩
    | Op.join =>
      unfold wfCEF at h
      match fuel' with
      | zero => rfl
      | succ k => unfold wfCEF; exact ih k h

end CoreLang
