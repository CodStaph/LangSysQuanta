import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  | join
  deriving Repr

def Prog := List Op

example (fuel : Nat) (ops : Prog) : True := by
  induction ops
  case nil => trivial
  case cons op rest ih =>
    match op, fuel with
    | Op.read l, Nat.zero => trivial
    | Op.read l, Nat.succ k => trivial
    | Op.join, _ => trivial

end CoreLang
