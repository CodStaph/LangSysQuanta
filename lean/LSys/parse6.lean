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
  case nil => trivial
  case cons op rest ih =>
    cases op
      | Op.read l =>
        match fuel with
          | zero => trivial
          | succ k => trivial
      | Op.join => trivial

end CoreLang
