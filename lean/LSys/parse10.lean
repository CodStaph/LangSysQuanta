import LSys.Threads

open LSys

namespace CoreLang

inductive Op where
  | read (l : Loc)
  | join
  deriving Repr

def Prog := List Op

example (ops : Prog) : True := by
  induction ops
  case nil => cases fuel; trivial
  case cons op rest ih =>
    intros h fuel'
    cases op
      | Op.read l =>
        trivial
      | Op.join => trivial

end CoreLang
