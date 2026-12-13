import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  deriving Repr

def Prog := List Op

def wfCEF : Nat → (cells : List Nat) → Prog → Bool
  | _, _, [] => true
  | 0, _, _ => true
  | Nat.succ fuel, cells, op :: rest =>
    match op with
    | Op.read l => true && wfCEF fuel cells rest

example : wfCEF 0 #[Op.read 0] [1, 2] = true := by rfl
example : wfCEF 3 [1] (Op.read 0 :: Op.read 1 :: []) = true := by decide

end CoreLang
