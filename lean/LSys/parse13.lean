import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  | join
  deriving Repr

def Prog := List Op

example (fuel : Nat) (ops : Prog) : True := by
  intros h fuel'
  induction ops generalizing fuel
  case nil => trivial
  case cons op rest ih =>
    cases op
      | Op.read l =>
        trivial
      | Op.join => trivial

end CoreLang
