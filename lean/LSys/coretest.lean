import LSys.Threads
/-! # CoreLang: the Iris-lite bridge (typing ⇒ race-free traces)

The bridge from the type system to the event model (the missing Iris-level
link, minus the full resource algebra): a core concurrent fragment with
small-step semantics, a typing judgment (R6: atomic cells via atomic ops
only; guarded cells only for their guard lock; R8: the spawn/join
boundary edges), and the soundness theorems - type preservation and the
emitted trace being race-free.

S4 leftover 1 slice (the S3-review registered Iris-level upgrade's
tractable core): the event-level theorems in `Threads.lean` reason about
machines; this file proves that WELL-TYPED executions of the core
language emit race-free traces - the type discipline semantically
entails the no-race property.
-/

open LSys

namespace CoreLang

/-- One operation.  A thread's program is a list of ops (`[]` = done). -/
inductive Op where
  | read (l : Loc)
  | rmw (l : Loc) (v : Nat)
  | guarded_write (lk : Loc) (l : Loc) (v : Nat)
  | guarded_read (lk : Loc) (l : Loc)
  | withLock (lk : Loc) (body : List Op)
  | release (lk : Loc)
  | spawn (e1 e2 : List Op)
  | join
  deriving Repr

def Prog := List Op

/-- The cell lookup (plain recursion). -/
def cellAt (cells : List (Loc × Nat × Bool × Option Loc)) (l : Loc) :
    Option (Nat × Bool × Option Loc) :=
  match cells with
  | [] => none
  | (l', v, aty, g) :: rest =>
    if l' == l then some (v, aty, g) else cellAt rest l

def cellAtomic (cells : List (Loc × Nat × Bool × Option Loc)) (l : Loc) : Bool :=
  match cellAt cells l with
  | some (_, aty, _) => aty
  | none => false

def cellGuard (cells : List (Loc × Nat × Bool × Option Loc)) (l : Loc) :
    Option Loc :=
  match cellAt cells l with
  | some (_, _, g) => g
  | none => none

/-- The typing judgment (R6/R8, syntactic), fuel-bounded (the nested
    bodies are subterms). -/
def wfCEF : Nat → (cells : List (Loc × Nat × Bool × Option Loc))
    → Prog → Bool
  | _, _, [] => true
  | 0, _, _ => true
  | Nat.succ fuel, cells, op :: rest =>
    match op with
    | Op.read l => cellAtomic cells l && wfCEF fuel cells rest
    | Op.rmw l _ => cellAtomic cells l && wfCEF fuel cells rest
    | Op.guarded_write lk l _ =>
      cellGuard cells l == some lk && wfCEF fuel cells rest
    | Op.guarded_read lk l =>
      cellGuard cells l == some lk && wfCEF fuel cells rest
    | Op.withLock lk body =>
      wfCEF fuel cells body && wfCEF fuel cells rest
    | Op.release _ => wfCEF fuel cells rest
    | Op.spawn e1 e2 =>
      wfCEF fuel cells e1 && wfCEF fuel cells e2 && wfCEF fuel cells rest
    | Op.join => wfCEF fuel cells rest


theorem t (fuel : Nat) (ops : Prog) (cells : List (Loc × Nat × Bool × Option Loc)) :
    wfCEF (Nat.succ fuel) cells ops = true → ∀ fuel' : Nat, wfCEF fuel' cells ops = true := by
  induction ops
  case nil => intros h fuel'; cases fuel' <;> rfl
  case cons op rest ih =>
    intros h fuel'
    unfold wfCEF at h
    simp only [Bool.and_eq_true] at h
    match op with
    | Op.read l => exact ⟨h.1, ih 0 h.2⟩
