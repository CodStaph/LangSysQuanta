import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  | join
  deriving Repr

def Prog := List Op

example (op : Op) (fuel' : Nat) (h : True) : True := by
  cases op
  | Op.read l =>
    match fuel' with
      | zero => trivial
      | succ k => trivial
  | Op.join => trivial

end CoreLang
