import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  | join
  deriving Repr

def Prog := List Op

theorem wfCEF_any (cells : List (Loc × Nat × Bool × Option Loc))
    (fuel : Nat) (ops : Prog) :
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

      | Op.rmw l _ =>
        unfold wfCEF at h; simp only [Bool.and_eq_true] at h
        match fuel' with
          | zero => rfl
          | succ k =>
            unfold wfCEF; simp only [Bool.and_eq_true]
            exact ⟨h.1, ih k h.2⟩

      | Op.guarded_write lk l _ =>
        unfold wfCEF at h; simp only [Bool.and_eq_true] at h
        match fuel' with
          | zero => rfl
          | succ k =>
            unfold wfCEF; simp only [Bool.and_eq_true]
            exact ⟨h.1, ih k h.2⟩

      | Op.guarded_read lk l =>
        unfold wfCEF at h; simp only [Bool.and_eq_true] at h
        match fuel' with
          | zero => rfl
          | succ k =>
            unfold wfCEF; simp only [Bool.and_eq_true]
            exact ⟨h.1, ih k h.2⟩

      | Op.withLock lk body =>
        unfold wfCEF at h; simp only [Bool.and_eq_true] at h
        match fuel' with
          | zero => rfl
          | succ k =>
            unfold wfCEF; simp only [Bool.and_eq_true]
            exact ⟨h.1.1, ih k h.1.2⟩

      | Op.release _ =>
        unfold wfCEF at h
        match fuel' with
          | zero => rfl
          | succ k => unfold wfCEF; exact ih k h

      | Op.spawn e1 e2 =>
        unfold wfCEF at h; simp only [Bool.and_eq_true] at h
        match fuel' with
          | zero => rfl
          | succ k =>
            unfold wfCEF; simp only [Bool.and_eq_true]
            exact ⟨h.1.1.1, h.1.1.2, ih k h.2⟩

      | Op.join =>
        unfold wfCEF at h
        match fuel' with
          | zero => rfl
          | succ k => unfold wfCEF; exact ih k h



end CoreLang
