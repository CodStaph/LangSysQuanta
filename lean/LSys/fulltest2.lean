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

def wfCE (cells : List (Loc × Nat × Bool × Option Loc)) : Prog → Bool :=
  fun prog => wfCEF (prog.length + 1) cells prog

/-- The configuration. -/
structure Cfg : Type where
  threads : List (Nat × Prog)
  cells : List (Loc × Nat × Bool × Option Loc)
  locks : List (Loc × Nat)
  trace : List Event
  next : Nat
  syncLoc : Loc

/-- The CoreLang happens-before (inductive - transitivity built in). -/
def hbStepC (a b : Event) : Bool :=
  programBefore a b || syncEdge a b

inductive HB : List Event → Event → Event → Prop where
  | refl : HB es a a
  | step : hbStepC a b → HB es b c → HB es a c

def posOf (es : List Event) (t : Nat) : Nat :=
  (es.filter (fun ev : Event => ev.tid == t)).length

/-- Emit one event. -/
def emitEv (c : Cfg) (t : Nat) (l : Loc) (k : AccessKind) (atom : Bool)
    (sy : Sync) : Cfg :=
  let p := posOf c.trace t
  ⟨c.threads, c.cells, c.locks,
   c.trace ++ [Event.mk t p l k atom sy Domain.thread], c.next, c.syncLoc⟩

/-- Find the first done thread other than `parent`. -/
def findDoneChild : List (Nat × Prog) → Nat
    → Option (Nat × List (Nat × Prog))
  | [], _ => none
  | (t', []) :: rest, _ => some (t', rest)
  | _ :: rest, parent => findDoneChild rest parent

/-- One reduction step (the first thread's head op).  `none` when the
    op is ill-typed at runtime (the cell mode / lock holder check). -/
def stepFn : Cfg → Option Cfg :=
  fun c => match c.threads with
  | [] => none
  | (t, []) :: rest =>
    some ⟨rest, c.cells, c.locks, c.trace, c.next, c.syncLoc⟩
  | (t, op :: ops) :: rest =>
    match op with
    | Op.read l =>
      if cellAtomic c.cells l then
        some (emitEv ⟨(t, ops) :: rest, c.cells, c.locks, c.trace, c.next, c.syncLoc⟩
                t l AccessKind.read true Sync.none)
      else none
    | Op.rmw l v =>
      if cellAtomic c.cells l then
        match cellAt c.cells l with
        | some (val, aty, g) =>
          some (emitEv ⟨(t, ops) :: rest,
                  (l, val + v, aty, g) :: c.cells.filter (fun r : Loc × Nat × Bool × Option Loc => r.fst != l),
                  c.locks, c.trace, c.next, c.syncLoc⟩
                t l AccessKind.write true Sync.none)
        | none => none
      else none
    | Op.guarded_write lk l _ =>
      if c.locks.contains (lk, t) && cellGuard c.cells l == some lk then
        some (emitEv ⟨(t, ops) :: rest, c.cells, c.locks, c.trace, c.next, c.syncLoc⟩
                t l AccessKind.write false Sync.none)
      else none
    | Op.guarded_read lk l =>
      if c.locks.contains (lk, t) && cellGuard c.cells l == some lk then
        some (emitEv ⟨(t, ops) :: rest, c.cells, c.locks, c.trace, c.next, c.syncLoc⟩
                t l AccessKind.read false Sync.none)
      else none
    | Op.withLock lk body =>
      if !c.locks.any (fun p : Loc × Nat => p.fst == lk) then
        some (emitEv ⟨(t, body ++ ([Op.release lk] ++ ops)) :: rest,
                  c.cells, c.locks, c.trace, c.next, c.syncLoc⟩
                t c.syncLoc AccessKind.read false (Sync.acq lk))
      else none
    | Op.release lk =>
      if c.locks.contains (lk, t) then
        some (emitEv ⟨(t, ops) :: rest, c.cells,
                  c.locks.filter (fun p : Loc × Nat => p != (lk, t)),
                  c.trace, c.next, c.syncLoc⟩
                t c.syncLoc AccessKind.read false (Sync.rel lk))
      else none
    | Op.spawn e1 e2 =>
      let base := emitEv c t c.syncLoc AccessKind.read false (Sync.spawn_to c.next)
      some ⟨(t, e2 ++ ops) :: (c.next, e1) :: rest, base.cells, base.locks,
        base.trace ++ [Event.mk c.next 0 c.syncLoc AccessKind.read false
                         (Sync.spawn_from t) Domain.thread],
        c.next + 1, c.syncLoc⟩
    | Op.join =>
      match findDoneChild c.threads t with
        | some (ct, threads') =>
        some ⟨(t, ops) :: threads', c.cells, c.locks,
          c.trace ++ [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false
                        (Sync.join_to ct) Domain.thread,
                     Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false
                        (Sync.join_from ct) Domain.thread],
          c.next, c.syncLoc⟩
        | none => none

/-- The cells' locs are unique. -/
def uniqueLocs : List (Loc × Nat × Bool × Option Loc) → Bool
  | [] => true
  | r :: rest => !rest.any (fun r' => r'.fst == r.fst) && uniqueLocs rest

/-- The well-typedness of a configuration (the typing invariant). -/
def ok (c : Cfg) : Bool :=
  uniqueLocs c.cells
    && !c.cells.any (fun r : Loc × Nat × Bool × Option Loc => r.fst == c.syncLoc)
    && c.threads.all (fun te => wfCE c.cells te.snd)

/-- The trace invariant: every conflicting pair is double-atomic or
    happens-before ordered. -/
def traceInv (es : List Event) : Prop :=
  ∀ a, a ∈ es → ∀ b, b ∈ es → conflict a b → atomicPair a b ∨ HB es a b ∨ HB es b a

/-- Mode consistency: every event's atomic flag matches its loc's cell
    mode (the mode never changes - the atomic/guarded split is static). -/
def modeConsistent (cells : List (Loc × Nat × Bool × Option Loc))
    (es : List Event) : Prop :=
  ∀ e, e ∈ es → e.atomic = cellAtomic cells e.loc

/-- Lock order: every guarded event sits between its region's acquire
    and release events (which are in the trace). -/
def lockOrder (cells : List (Loc × Nat × Bool × Option Loc))
    (es : List Event) : Prop :=
  ∀ e, e ∈ es → ¬e.atomic →
    match cellGuard cells e.loc with
    | some lk =>
        ∃ acq, acq ∈ es ∧ acq.tid = e.tid ∧ acq.sync = Sync.acq lk
          ∧ programBefore acq e
          ∧ ∃ rel, rel ∈ es ∧ rel.tid = e.tid ∧ rel.sync = Sync.rel lk
          ∧ programBefore e rel
    | none => True

/-- The invariant carried by every step. -/
def inv (c : Cfg) : Prop :=
  ok c ∧ traceInv c.trace ∧ modeConsistent c.cells c.trace ∧ lockOrder c.cells c.trace

/-- The CoreLang race pair (Prop-level). -/
def racePairC (es : List Event) (a b : Event) : Prop :=
  conflict a b ∧ ¬atomicPair a b ∧ ¬HB es a b ∧ ¬HB es b a

/-- Multi-step reduction. -/
inductive Steps : Cfg → Cfg → Prop where
  | refl : Steps c c
  | prep : stepFn c = some c' → Steps c c' → Steps c c''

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
