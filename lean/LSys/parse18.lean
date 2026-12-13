import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  | join
  deriving Repr

def Prog := List Op

example (op : Op) (fuel' : Nat) : True := by
  match (op, fuel') with
  | (Op.read l, Nat.zero) => trivial
  | (Op.read l, Nat.succ k) => trivial
  | (Op.join, Nat.zero) => trivial
  | (Op.join, Nat.succ k) => trivial

end CoreLang
