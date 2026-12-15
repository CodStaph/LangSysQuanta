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

S5-1 (the full wiring): the per-step invariant `inv` is now preserved by
every reduction step (`inv_preserved`) - the typing judgment, trace
invariant, mode consistency, the lock-order/emission-history invariant
and the syncLoc-reads invariant are all step-stable, so a well-typed
configuration runs to a race-free terminal trace.  The S3 slice carried
three defects that only surfaced at machine-check time (Lean 4.6
refused to elaborate it):
  1. `∃ x ∈ list` sugar is not Lean 4.6 syntax;
  2. the typing judgment checked `withLock`/`spawn` bodies with the
     parent's remaining fuel (nested bodies were checked vacuously -
     the judgment was unsound for nested regions);
  3. `withLock` never added the holder to `c.locks` (the lock tracking
     dynamics never engaged - guarded ops were unreachable).
All three are fixed below; the fixes are marked [S5-1].

S5-2 (thread-domain data-race freedom, H-LS-3 Protocol→Enforced): the
emitted trace is now tied directly to the T4e oracle `hb` (instead of the
ungrounded inductive `HB`), and the terminal theorem
`well_typed_trace_race_free` composes `inv_preserved` with `Steps` and
`Threads.no_race_if_ordered`: every well-typed execution (R6 atomic cells /
R8 spawn-join boundaries) reaches only traces with `¬ Race` (UB-5 absent);
`raceB_false_of_inv` / `steps_raceB_false` give the executable detector
corollary.
-/

open LSys

namespace CoreLang

instance : Inhabited Event where
  default := ⟨0, 0, 0, AccessKind.read, false, Sync.none, Domain.thread⟩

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

abbrev Prog := List Op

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
    bodies are subterms).  [S5-1] `withLock`/`spawn` check their
    sub-programs at full fuel (`wfCE`), not the parent's remainder -
    the nested region must be typed in its own right. -/

def wfCEF : Nat → (cells : List (Loc × Nat × Bool × Option Loc))
    → Prog → Bool
  | 0, _, _ => true
  | _, _, [] => true
  | fuel + 1, cells, op :: rest =>
    match op with
    | Op.read l => cellAtomic cells l && wfCEF fuel cells rest
    | Op.rmw l _ => cellAtomic cells l && wfCEF fuel cells rest
    | Op.guarded_write lk l _ =>
      cellGuard cells l == some lk && wfCEF fuel cells rest
    | Op.guarded_read lk l =>
      cellGuard cells l == some lk && wfCEF fuel cells rest
    | Op.withLock lk body =>
      wfCEF (body.length + 1) cells body && wfCEF fuel cells rest
    | Op.release _ => wfCEF fuel cells rest
    | Op.spawn e1 e2 =>
      wfCEF (e1.length + 1) cells e1 && wfCEF (e2.length + 1) cells e2 && wfCEF fuel cells rest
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
    op is ill-typed at runtime (the cell mode / lock holder check).
    [S5-1] `withLock` adds the holder to `c.locks` (the lock tracking
    dynamics - the S3 slice never engaged it, which made every guarded
    op unreachable). -/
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
                  c.cells, (lk, t) :: c.locks, c.trace, c.next, c.syncLoc⟩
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

/-- [S5-1] Mode invariant: an atomic cell is never guarded (a guarded
    cell is never atomic) - the mode split is static and the trace
    invariant needs it for the guarded events' atomic flags. -/
def okModeCell (r : Loc × Nat × Bool × Option Loc) : Bool :=
  match r with
  | (_, _, aty, g) => if g == none then aty else !aty

def okMode (cells : List (Loc × Nat × Bool × Option Loc)) : Bool :=
  cells.all okModeCell

/-- The well-typedness of a configuration (the typing invariant). -/
def ok (c : Cfg) : Bool :=
  uniqueLocs c.cells
    && !c.cells.any (fun r : Loc × Nat × Bool × Option Loc => r.fst == c.syncLoc)
    && okMode c.cells
    && c.threads.all (fun te => wfCE c.cells te.snd)

/-- The trace invariant: every conflicting pair is double-atomic or
    happens-before ordered. -/
def traceInv (es : List Event) : Prop :=
  ∀ a, a ∈ es → ∀ b, b ∈ es → conflict a b = true →
    atomicPair a b = true ∨ hb es a b = true ∨ hb es b a = true

/-- Mode consistency: every event's atomic flag matches its loc's cell
    mode (the mode never changes - the atomic/guarded split is static). -/
def modeConsistent (cells : List (Loc × Nat × Bool × Option Loc))
    (es : List Event) : Prop :=
  ∀ e, e ∈ es → e.atomic = cellAtomic cells e.loc

/-- The Bool predicate for a lock's sync events (acq or rel of `lk`). -/
def syncB (e : Event) (lk : Loc) : Bool :=
  decide (e.sync = Sync.acq lk) || decide (e.sync = Sync.rel lk)

/-- The sync events of one lock, in trace order. -/
def lockSyncs (es : List Event) (lk : Loc) : List Event :=
  es.filter (fun e : Event => syncB e lk)

/-- The last sync event of a lock (none if the lock never synced). -/
def lastSync : List Event → Loc → Option Event
  | [], _ => none
  | e :: rest, lk =>
      match lastSync rest lk with
      | some x => some x
      | none => if syncB e lk then some e else none

/-- [S5-1] The lock-order / emission-history invariant (the step-stable
    form of the S3 `lockOrder`): for a guarded cell `(l, _, _, some lk)`,
    1. lk's sync events alternate acq, rel, acq, rel, ... starting with
       acq (the regions are nested-disjoint: no two open regions overlap);
    2. every guarded event on `l` sits inside its holder's region: its
       acq precedes it, and either its rel already follows it or the
       region is still open (the last sync event is that holder's acq);
    3. the lock list and the trace agree on the holder (a lock is held
       iff its last sync event is the holder's acq) and at most one
       thread holds a lock.

    The S3 formulation demanded the release event to already be in the
    trace - false mid-region; this formulation is what a per-step
    invariant can actually carry, and it is exactly what the
    race-freedom proof needs (a guarded event of a non-holder sits in a
    closed region, so its rel is in the trace and the HB chain
    b → rel_b → acq_a → a goes through). -/
def lockOK (cells : List (Loc × Nat × Bool × Option Loc)) (es : List Event)
    (locks : List (Loc × Nat)) : Prop :=
  (∀ l _v _aty g, (l, _v, _aty, g) ∈ cells →
    match g with
    | some lk =>
      -- 1. guarded events sit inside their holder's region
      (∀ e, e ∈ es → ¬e.atomic → e.loc == l →
        ∃ acq, acq ∈ lockSyncs es lk ∧ acq.tid = e.tid ∧
          acq.sync = Sync.acq lk ∧ programBefore acq e
        ∧ ((∃ rel, rel ∈ lockSyncs es lk ∧ rel.tid = e.tid ∧
              rel.sync = Sync.rel lk ∧ programBefore e rel)
          ∨ (∃ acq', lastSync es lk = some acq' ∧ acq'.tid = e.tid ∧
              acq'.sync = Sync.acq lk ∧ programBefore acq' e)))
      -- 2. the lock list and the trace agree on the holder
      ∧ (∀ p, p ∈ locks → ∃ acq, lastSync es p.fst = some acq ∧
            acq.sync = Sync.acq p.fst ∧ acq.tid = p.snd)
      ∧ (∀ lk' t acq, lastSync es lk' = some acq →
            acq.sync = Sync.acq lk' → acq.tid = t → (lk', t) ∈ locks)
      ∧ ∀ a, a ∈ locks → ∀ b, b ∈ locks → a.fst = b.fst → a = b
    | none => True)

/-- [S5-1] Every event at the sync location is a read (the syncLoc
    events - acquire/release/spawn/join - never conflict: a conflict
    needs a write, and writes only happen at cell locations). -/
def syncLocReads (c : Cfg) : Prop :=
  ∀ e, e ∈ c.trace → e.loc == c.syncLoc → ¬isWrite e

/-- [S5-1] An event's position is below its thread's event count (the
    positions are the emission order: an appended event's pos is the
    old count). -/
def posOK (c : Cfg) : Prop :=
  ∀ e, e ∈ c.trace → e.pos < posOf c.trace e.tid

/-- The invariant carried by every step. -/
def inv (c : Cfg) : Prop :=
  ok c ∧ traceInv c.trace ∧ modeConsistent c.cells c.trace ∧
  lockOK c.cells c.trace c.locks ∧ syncLocReads c ∧ posOK c

/-- The CoreLang race pair (Prop-level, tied to the Threads.hb oracle). -/
def racePairC (es : List Event) (a b : Event) : Prop :=
  conflict a b = true ∧ atomicPair a b = false ∧
  hb es a b = false ∧ hb es b a = false

/-- Multi-step reduction. -/
inductive Steps : Cfg → Cfg → Prop where
  | refl : Steps c c
  | prep : stepFn c = some c' → Steps c' c'' → Steps c c''
/-- A Bool equation from a negation (the BEq bridge, by Nat induction). -/
theorem beq_false_of_ne {a b : Nat} (h : ¬(a = b)) : (a == b) = false := by
  induction a generalizing b with
  | zero =>
    match b with
    | 0 => exact absurd rfl h
    | b + 1 => rfl
  | succ a' ih =>
    match b with
    | 0 => rfl
    | b + 1 =>
      have h' : ¬(a' = b) := fun hb' => h (congrArg Nat.succ hb')
      exact ih h'

/-- The any over a list whose members all fail the predicate is false. -/
theorem ne_of_beq_false {a b : Nat} (h : (a == b) = false) : ¬(a = b) := by
  intro heq
  have hb : (a == b) = true := by
    rw [heq]
    exact LawfulBEq.rfl
  rw [hb] at h
  cases h

theorem any_false_of_mem (l : List a) (q : a → Bool)
    (h : ∀ x, x ∈ l → q x = false) : l.any q = false := by
  induction l with
  | nil => rfl
  | cons x rest ih =>
    have hx : q x = false := h x (.head rest)
    unfold List.any
    rw [hx]
    exact ih (fun y hy => h y (.tail x hy))

/-- True and false equations of a Bool contradict. -/
theorem any_true_any_false (b : Bool) (t : b = true) (f : b = false) : False := by
  rw [t] at f
  exact absurd f (by decide)

/-- No element is a member of the empty list. -/
theorem mem_nil (x : a) : x ∈ (List.nil : List a) → False := by
  intro h
  cases h

/-- A Bool is true or false (the excluded middle for Bools). -/
theorem bool_cases (b : Bool) : b = true ∨ b = false := by
  match b with
    | false => exact Or.inr rfl
    | true => exact Or.inl rfl


/-- A member of a filtered list satisfies the predicate and is a member. -/
theorem filter_mem {a : Type} (p : a → Bool) (l : List a) {x : a} (h : x ∈ List.filter p l) :
    p x = true ∧ x ∈ l := by
  induction l with
  | nil => exact absurd h (mem_nil x)
  | cons y rest ih =>
    simp only [List.filter] at h
    cases hpy : p y with
    | true =>
      rw [hpy] at h
      cases h with
      | head => exact ⟨hpy, .head rest⟩
      | tail _ hmem => exact ⟨(ih hmem).1, .tail y (ih hmem).2⟩
    | false =>
      rw [hpy] at h
      exact ⟨(ih h).1, .tail y (ih h).2⟩

/-- The any is true when a member satisfies the predicate. -/
theorem any_eq_true_of_mem (l : List a) (q : a → Bool) {x : a} (hx : x ∈ l) (hq : q x = true) :
    l.any q = true := by
  induction l with
  | nil => exact absurd hx (mem_nil x)
  | cons x0 rest ih =>
    cases hx with
    | head => unfold List.any; rw [hq]; rfl
    | tail _ hmem =>
      have hany := ih hmem
      unfold List.any
      rw [hany, Bool.or_true]

/-- The Bool `!=` from the BEq equation (the filter bridge). -/
theorem neq_true_of_beq_false {a b : Nat} (h : (a == b) = false) : (a != b) = true := by
  show not (a == b) = true
  rw [h]
  rfl

/-- The BEq equation from the Bool `!=` being false. -/
theorem neq_false_of_beq_true {a b : Nat} (h : (a == b) = true) : (a != b) = false := by
  show not (a == b) = false
  rw [h]
  rfl

/-- The cell replacement keeps uniqueness (the rmw update). -/
theorem uniqueLocs_update (cells : List (Loc × Nat × Bool × Option Loc))
    (l : Loc) (v : Nat) (aty : Bool) (g : Option Loc) :
    uniqueLocs cells = true
      → uniqueLocs ((l, v, aty, g) :: cells.filter (fun r => r.fst != l)) = true := by
  intro h
  induction cells with
  | nil => rfl
  | cons r rest ih =>
    simp [uniqueLocs] at h
    cases hb : (r.fst == l) with
    | true =>
      -- r is dropped by the filter
      have hfalse : (r.fst != l) = false := neq_false_of_beq_true hb
      have hfilter : (r :: rest).filter (fun r => r.fst != l)
          = rest.filter (fun r => r.fst != l) := by
        simp [List.filter, hfalse]
      rw [hfilter]
      exact ih h.2
    | false =>
      -- r stays in the filtered tail
      have hlt : r.fst ≠ l := ne_of_beq_false hb
      have htrue : (r.fst != l) = true := neq_true_of_beq_false hb
      have hfilter : (r :: rest).filter (fun r => r.fst != l)
          = r :: rest.filter (fun r => r.fst != l) := by
        simp [List.filter, htrue]
      rw [hfilter]
      have hih := ih h.2
      simp [uniqueLocs] at hih
      have hall2 : ∀ x, x ∈ r :: rest.filter (fun r => r.fst != l) →
          (x.fst == l) = false := by
        intro x hx
        cases hx with
        | head => exact beq_false_of_ne (fun h => hlt h)
        | tail _ hmem =>
          have hpm := filter_mem (fun r => r.fst != l) rest hmem
          exact Or.elim (bool_cases (x.fst == l))
            (fun h => absurd h (fun _ => any_true_any_false _ hpm.1 (neq_false_of_beq_true h)))
            (fun h => h)
      have hall : ∀ x, x ∈ rest.filter (fun r => r.fst != l) →
          (x.fst == r.fst) = false := by
        intro x hx
        have hpm := filter_mem (fun r => r.fst != l) rest hx
        have hany : rest.any (fun r' => r'.fst == r.fst) = false := h.1
        exact Or.elim (bool_cases (x.fst == r.fst))
          (fun h => absurd h (fun _ => any_true_any_false _
            (any_eq_true_of_mem rest (fun r' => r'.fst == r.fst) hpm.2 h) hany))
          (fun h => h)
      unfold uniqueLocs
      rw [Bool.and_eq_true, Bool.not_eq_true']
      have hB : uniqueLocs (r :: rest.filter (fun r => r.fst != l)) = true := by
        unfold uniqueLocs
        rw [Bool.and_eq_true, Bool.not_eq_true']
        exact ⟨any_false_of_mem _ _ hall, hih.2⟩
      exact ⟨any_false_of_mem _ _ hall2, hB⟩

/-- A cell lookup that succeeds finds the cell (the membership). -/
theorem cellAt_mem (cells : List (Loc × Nat × Bool × Option Loc)) (l : Loc)
    (h : cellAt cells l ≠ none) :
    ∃ v aty g, (l, v, aty, g) ∈ cells := by
  induction cells with
  | nil => simp [cellAt] at h
  | cons r rest ih =>
    match r with
    | (l', v', aty', g') =>
      have hif : (if l' == l then some (v', aty', g') else cellAt rest l) ≠ none := h
      cases hbeq : (l' == l) with
      | true =>
        have hlt : l' = l := Nat.eq_of_beq_eq_true hbeq
        rw [hlt]
        exact ⟨v', aty', g', .head rest⟩
      | false =>
        rw [hbeq] at hif
        have hif' : cellAt rest l ≠ none := hif
        exact Exists.elim (ih hif') (fun v hv =>
          Exists.elim hv (fun aty haty =>
            Exists.elim haty (fun g hg =>
              ⟨v, aty, g, .tail (l', v', aty', g') hg⟩)))

/-- A cell lookup that succeeds: the cell and its equation. -/
theorem cellAt_eq (cells : List (Loc × Nat × Bool × Option Loc)) (l : Loc)
    (h : cellAt cells l ≠ none) :
    ∃ v aty g, cellAt cells l = some (v, aty, g) ∧ (l, v, aty, g) ∈ cells := by
  induction cells with
  | nil => simp [cellAt] at h
  | cons r rest ih =>
    match r with
    | (l', v', aty', g') =>
      have hif : (if l' == l then some (v', aty', g') else cellAt rest l) ≠ none := h
      cases hbeq : (l' == l) with
      | true =>
        have hlt : l' = l := Nat.eq_of_beq_eq_true hbeq
        rw [← hlt]
        simp only [cellAt, beq_self_eq_true]
        exact ⟨v', aty', g', rfl, .head rest⟩
      | false =>
        rw [hbeq] at hif
        unfold cellAt
        rw [hbeq]
        have hif' : cellAt rest l ≠ none := hif
        exact Exists.elim (ih hif') (fun v hv =>
          Exists.elim hv (fun aty haty =>
            Exists.elim haty (fun g hg =>
              ⟨v, aty, g, hg.1, .tail (l', v', aty', g') hg.2⟩)))

theorem cellGuard_mem (cells : List (Loc × Nat × Bool × Option Loc)) (l : Loc)
    (hlk : cellGuard cells l = some lk) :
    ∃ v aty, (l, v, aty, some lk) ∈ cells := by
  have hne : cellAt cells l ≠ none := by
    intro hnone
    simp [cellGuard, hnone] at hlk
  have hEqv : ∃ v aty g, cellAt cells l = some (v, aty, g) ∧ (l, v, aty, g) ∈ cells :=
    cellAt_eq cells l hne
  exact Exists.elim hEqv (fun v hv =>
    Exists.elim hv (fun aty haty =>
      Exists.elim haty (fun g hg => by
        have hEq : cellAt cells l = some (v, aty, g) := hg.1
        have hGlk : cellGuard cells l = g := by
          unfold cellGuard
          rw [hEq]
        have heq : g = some lk := by rw [hGlk] at hlk; exact hlk
        rw [heq] at hg
        exact ⟨v, aty, hg.2⟩
      )))




theorem wfCE_append (cells : List (Loc × Nat × Bool × Option Loc))
    (l r : Prog) :
    wfCE cells l = true → wfCE cells r = true → wfCE cells (l ++ r) = true := by
  induction l with
  | nil => intro hl hr; exact hr
  | cons op rest ih =>
    intro hl hr
    match op with
    | Op.read l =>
      simp [wfCE, wfCEF, Bool.and_eq_true] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF, Bool.and_eq_true]
      rw [← List.length_append]
      exact ⟨hl.1, ih hl.2 hr⟩
    | Op.rmw l _ =>
      simp [wfCE, wfCEF, Bool.and_eq_true] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF, Bool.and_eq_true]
      rw [← List.length_append]
      exact ⟨hl.1, ih hl.2 hr⟩
    | Op.guarded_write lk l _ =>
      simp [wfCE, wfCEF, Bool.and_eq_true] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF, Bool.and_eq_true]
      rw [← List.length_append]
      exact ⟨hl.1, ih hl.2 hr⟩
    | Op.guarded_read lk l =>
      simp [wfCE, wfCEF, Bool.and_eq_true] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF, Bool.and_eq_true]
      rw [← List.length_append]
      exact ⟨hl.1, ih hl.2 hr⟩
    | Op.withLock lk body =>
      simp [wfCE, wfCEF, Bool.and_eq_true] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF, Bool.and_eq_true]
      rw [← List.length_append]
      exact ⟨hl.1, ih hl.2 hr⟩
    | Op.release lk =>
      simp [wfCE, wfCEF] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF]
      rw [← List.length_append]
      exact ih hl hr
    | Op.join =>
      simp [wfCE, wfCEF] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF]
      rw [← List.length_append]
      exact ih hl hr
    | Op.spawn e1 e2 =>
      simp [wfCE, wfCEF, Bool.and_eq_true] at hl
      simp only [List.cons_append]
      simp [wfCE, wfCEF, Bool.and_eq_true]
      rw [← List.length_append]
      exact And.intro (And.intro hl.1.1 hl.1.2) (ih hl.2 hr)
theorem all_insert (cells : List (Loc × Nat × Bool × Option Loc))
    (l : List (Nat × Prog)) (t0 : Nat) (p0 : Prog)
    (h0 : wfCE cells p0 = true)
    (hl : ∀ te, te ∈ l → wfCE cells te.snd = true) :
    ∀ te, te ∈ (t0, p0) :: l → wfCE cells te.snd = true := by
  intro te hte
  cases hte with
  | head => exact h0
  | tail _ h => exact hl te h

theorem all_true_of_mem {α : Type} {p : α → Bool} {l : List α}
    (h : l.all p = true) : ∀ x, x ∈ l → p x = true := by
  induction l with
  | nil => intro x hx; cases hx
  | cons y rest ih =>
    simp [List.all, Bool.and_eq_true] at h
    intro x hx
    cases hx with
    | head => exact h.1
    | tail _ hmem => exact ih h.2 x hmem

theorem all_eq_true_of_mem {α : Type} {p : α → Bool} {l : List α}
    (hmem : ∀ x, x ∈ l → p x = true) : l.all p = true := by
  induction l with
  | nil => rfl
  | cons y rest ih =>
    simp [List.all, Bool.and_eq_true]
    exact ⟨hmem y (.head rest), ih (fun x hx => hmem x (.tail y hx))⟩

theorem or_eq_false_elim {a b : Bool} (h : (a || b) = false) : a = false ∧ b = false := by
  cases a <;> cases b <;> simp_all

theorem any_eq_false_iff {α : Type} {p : α → Bool} {l : List α}
    (h : l.any p = false) : ∀ x, x ∈ l → p x = false := by
  induction l with
  | nil => intro x hx; cases hx
  | cons y rest ih =>
    simp [List.any] at h
    have hh := or_eq_false_elim h
    intro x hx
    cases hx with
    | head => exact hh.1
    | tail _ hmem => exact ih hh.2 x hmem

theorem mem_of_filter {α : Type} (p : α → Bool) (l : List α) {x : α}
    (h : x ∈ l.filter p) : x ∈ l := (filter_mem p l h).2

theorem filter_mem_of {α : Type} (p : α → Bool) (l : List α) {x : α}
    (hx : x ∈ l) (hp : p x = true) : x ∈ l.filter p := by
  revert hx hp
  induction l with
  | nil => intro hx hp; cases hx
  | cons y rest ih =>
    intro hx hp
    cases hx with
    | head =>
      simp only [List.filter]
      rw [hp]
      exact .head (rest.filter p)
    | tail _ hmem =>
      simp only [List.filter]
      cases hpy : p y with
      | true =>
        simp
        exact .tail y (ih hmem hp)
      | false =>
        simp
        exact ih hmem hp

theorem mem_append_elim {α : Type} {l r : List α} {x : α}
    (h : x ∈ l ++ r) : x ∈ l ∨ x ∈ r := by
  revert h
  induction l with
  | nil => intro h; exact Or.inr h
  | cons y rest ih =>
    intro h
    simp only [List.cons_append] at h
    cases h with
    | head => exact Or.inl (.head rest)
    | tail _ hmem =>
      cases ih hmem with
      | inl hl => exact Or.inl (.tail y hl)
      | inr hr => exact Or.inr hr

theorem mem_append_left {α : Type} {l r : List α} {x : α}
    (h : x ∈ l) : x ∈ l ++ r := by
  revert h
  induction l with
  | nil => intro h; cases h
  | cons y rest ih =>
    intro h
    simp only [List.cons_append]
    cases h with
    | head => exact .head (rest ++ r)
    | tail _ hmem => exact .tail y (ih hmem)

theorem mem_append_right {α : Type} {l r : List α} {x : α}
    (h : x ∈ r) : x ∈ l ++ r := by
  induction l with
  | nil => exact h
  | cons y rest ih => exact .tail y ih

theorem mem_cons_elim {α : Type} {l : List α} {x y : α}
    (h : x ∈ y :: l) (heq : x ≠ y) : x ∈ l := by
  cases h with
  | head => exact absurd rfl heq
  | tail _ hmem => exact hmem

theorem filter_append {α : Type} (p : α → Bool) (l r : List α) :
    (l ++ r).filter p = l.filter p ++ r.filter p := by
  induction l with
  | nil => rfl
  | cons y rest ih =>
    simp only [List.cons_append, List.filter]
    cases hpy : p y with
    | true => simp [List.cons_append, ih]
    | false => simp [ih]

theorem filter_append_length {α : Type} (p : α → Bool) (l r : List α) :
    ((l ++ r).filter p).length = (l.filter p).length + (r.filter p).length := by
  rw [filter_append, List.length_append]

theorem filter_length_le_append_left {α : Type} (p : α → Bool) (l r : List α) :
    (l.filter p).length ≤ ((l ++ r).filter p).length := by
  rw [filter_append_length]
  exact Nat.le_add_right _ _

theorem filter_cons_true {α : Type} (p : α → Bool) (x : α) (l : List α)
    (h : p x = true) : (x :: l).filter p = x :: l.filter p := by
  simp [List.filter, h]

theorem filter_cons_false {α : Type} (p : α → Bool) (x : α) (l : List α)
    (h : p x = false) : (x :: l).filter p = l.filter p := by
  simp [List.filter, h]

theorem filter_append_singleton_true {α : Type} (p : α → Bool) (l : List α) (x : α)
    (h : p x = true) : (l ++ [x]).filter p = l.filter p ++ [x] := by
  rw [filter_append]
  simp [List.filter, h]

theorem filter_append_singleton_false {α : Type} (p : α → Bool) (l : List α) (x : α)
    (h : p x = false) : (l ++ [x]).filter p = l.filter p := by
  rw [filter_append]
  simp [List.filter, h]

theorem filter_singleton_length {α : Type} (p : α → Bool) (x : α) :
    ([x].filter p).length = if p x then 1 else 0 := by
  cases hp : p x <;> simp [List.filter, hp]

theorem posOf_append (es extra : List Event) (t : Nat) :
    posOf (es ++ extra) t = posOf es t + posOf extra t := by
  unfold posOf
  exact filter_append_length (fun ev : Event => ev.tid == t) es extra

theorem posOf_append_singleton (es : List Event) (x : Event) (t : Nat) :
    posOf (es ++ [x]) t = posOf es t + (if x.tid == t then 1 else 0) := by
  unfold posOf
  rw [filter_append_length]
  simp [filter_singleton_length]

theorem syncB_true_iff (e : Event) (lk : Loc) :
    syncB e lk = true ↔ (e.sync = Sync.acq lk ∨ e.sync = Sync.rel lk) := by
  unfold syncB
  cases e.sync <;> simp

theorem syncB_eq_true_of_acq (e : Event) (lk : Loc) (h : e.sync = Sync.acq lk) :
    syncB e lk = true := by
  rw [syncB, h]; simp

theorem syncB_eq_true_of_rel (e : Event) (lk : Loc) (h : e.sync = Sync.rel lk) :
    syncB e lk = true := by
  rw [syncB, h]; simp

theorem lockSyncs_mem_iff (es : List Event) (lk : Loc) (e : Event) :
    e ∈ lockSyncs es lk ↔ e ∈ es ∧ syncB e lk = true := by
  unfold lockSyncs
  constructor
  · intro h
    exact ⟨mem_of_filter (fun e => syncB e lk) es h,
      (filter_mem (fun e => syncB e lk) es h).1⟩
  · intro h
    exact filter_mem_of (fun e => syncB e lk) es h.1 h.2

theorem lockSyncs_append (es extra : List Event) (lk : Loc) :
    lockSyncs (es ++ extra) lk = lockSyncs es lk ++ extra.filter (fun e => syncB e lk) := by
  unfold lockSyncs
  exact filter_append (fun e => syncB e lk) es extra

theorem lockSyncs_append_singleton (es : List Event) (e : Event) (lk : Loc) :
    lockSyncs (es ++ [e]) lk =
      if syncB e lk then lockSyncs es lk ++ [e] else lockSyncs es lk := by
  rw [lockSyncs_append]
  cases hb : syncB e lk <;> simp [List.filter, hb]

theorem lastSync_cons (a : Event) (rest : List Event) (lk : Loc) :
    lastSync (a :: rest) lk =
      (match lastSync rest lk with
       | some x => some x
       | none => if syncB a lk then some a else none) := rfl

theorem lastSync_append_singleton_true (es : List Event) (e : Event) (lk : Loc)
    (h : syncB e lk = true) : lastSync (es ++ [e]) lk = some e := by
  induction es with
  | nil =>
    simp [lastSync, h]
  | cons a rest ih =>
    simp only [List.cons_append]
    rw [lastSync_cons, ih]

theorem lastSync_append_singleton_false (es : List Event) (e : Event) (lk : Loc)
    (h : syncB e lk = false) : lastSync (es ++ [e]) lk = lastSync es lk := by
  induction es with
  | nil =>
    simp [lastSync, h]
  | cons a rest ih =>
    simp only [List.cons_append]
    rw [lastSync_cons, lastSync_cons, ih]

theorem lastSync_mem (es : List Event) (lk : Loc) (x : Event)
    (h : lastSync es lk = some x) : x ∈ lockSyncs es lk := by
  induction es with
  | nil => simp [lastSync] at h
  | cons a rest ih =>
    rw [lastSync_cons] at h
    cases hl : lastSync rest lk with
    | some y =>
      rw [hl] at h
      cases h
      have hmem : x ∈ lockSyncs rest lk := ih hl
      rw [lockSyncs_mem_iff] at hmem ⊢
      exact ⟨.tail a hmem.1, hmem.2⟩
    | none =>
      rw [hl] at h
      cases hb : syncB a lk with
      | true =>
        simp [hb] at h
        cases h
        rw [lockSyncs_mem_iff]
        exact ⟨.head rest, hb⟩
      | false =>
        simp [hb] at h

theorem programBefore_true_iff (a b : Event) :
    programBefore a b = true ↔ a.tid = b.tid ∧ a.pos < b.pos := by
  unfold programBefore
  constructor
  · intro h
    simp [Bool.and_eq_true] at h
    exact ⟨h.1, h.2⟩
  · intro h
    simp [h.1, h.2]

theorem programBefore_of {a b : Event} (htid : a.tid = b.tid) (hpos : a.pos < b.pos) :
    programBefore a b = true := by
  exact (programBefore_true_iff a b).2 ⟨htid, hpos⟩

theorem hbStepC_of_programBefore {a b : Event} (h : programBefore a b = true) :
    hbStepC a b = true := by
  unfold hbStepC
  rw [h]
  rfl

theorem hbStepC_of_syncEdge {a b : Event} (h : syncEdge a b = true) :
    hbStepC a b = true := by
  unfold hbStepC
  rw [h]
  simp

theorem syncEdge_of_rel_acq (rel acq : Event) (lk : Loc)
    (hr : rel.sync = Sync.rel lk) (ha : acq.sync = Sync.acq lk) :
    syncEdge rel acq = true := by
  unfold syncEdge
  rw [hr, ha]
  simp


theorem cellAt_filter_ne (cells : List (Loc × Nat × Bool × Option Loc))
    (l x : Loc) (hne : x ≠ l) :
    cellAt (cells.filter (fun r => r.fst != l)) x = cellAt cells x := by
  induction cells with
  | nil => rfl
  | cons r rest ih =>
    cases r with
    | mk l' tail =>
      cases tail with
      | mk v tail2 =>
        cases tail2 with
        | mk aty g =>
          simp only [List.filter, cellAt]
          cases hbeq : (l' == l) with
          | true =>
            have hlt : l' = l := Nat.eq_of_beq_eq_true hbeq
            have hbuf : (l' != l) = false := neq_false_of_beq_true hbeq
            rw [hbuf]
            simp
            have hne2 : ¬(l' = x) := fun heq => hne (heq.symm.trans hlt)
            simp [hne2]
            exact ih
          | false =>
            have hlt : l' ≠ l := ne_of_beq_false hbeq
            have hbuf : (l' != l) = true := neq_true_of_beq_false hbeq
            rw [hbuf]
            simp
            cases hb2 : (l' == x) with
            | true =>
              have h2 : l' = x := Nat.eq_of_beq_eq_true hb2
              rw [← h2]
              unfold cellAt
              simp only [beq_self_eq_true, ite_true]
            | false =>
              have h2 : l' ≠ x := ne_of_beq_false hb2
              simp only [cellAt, hb2, h2]
              exact ih

theorem cellAt_update (cells : List (Loc × Nat × Bool × Option Loc))
    (ul : Loc) (v oldv : Nat) (aty : Bool) (g : Option Loc)
    (hcell : cellAt cells ul = some (oldv, aty, g)) (x : Loc) :
    cellAt ((ul, v, aty, g) :: cells.filter (fun r => r.fst != ul)) x =
      match cellAt cells x with
      | some (val, aty0, g0) => some (if x = ul then v else val, aty0, g0)
      | none => none := by
  cases hxbeq : (x == ul) with
  | true =>
    have hxl : x = ul := Nat.eq_of_beq_eq_true hxbeq
    rw [hxl]
    simp only [cellAt, hcell]
    simp only [beq_self_eq_true, ite_true]
  | false =>
    have hxl : x ≠ ul := ne_of_beq_false hxbeq
    have hbef : (ul == x) = false := beq_false_of_ne (fun h => hxl h.symm)
    have hxf : (x == ul) = false := hxbeq
    simp only [cellAt, hbef, cellAt_filter_ne cells ul x hxl]
    cases hc : cellAt cells x with
    | none => rfl
    | some p =>
      cases p with
      | mk val p2 =>
        cases p2 with
        | mk aty0 g0 =>
          simp [hxf, hxl]

theorem cellAtomic_update (cells : List (Loc × Nat × Bool × Option Loc))
    (ul : Loc) (v oldv : Nat) (aty : Bool) (g : Option Loc)
    (hcell : cellAt cells ul = some (oldv, aty, g)) (x : Loc) :
    cellAtomic ((ul, v, aty, g) :: cells.filter (fun r => r.fst != ul)) x =
      cellAtomic cells x := by
  unfold cellAtomic
  rw [cellAt_update cells ul v oldv aty g hcell x]
  cases hc : cellAt cells x with
  | none => rfl
  | some p =>
    cases p with
    | mk val p2 =>
      cases p2 with
      | mk aty0 g0 =>
        simp

theorem cellGuard_update (cells : List (Loc × Nat × Bool × Option Loc))
    (ul : Loc) (v oldv : Nat) (aty : Bool) (g : Option Loc)
    (hcell : cellAt cells ul = some (oldv, aty, g)) (x : Loc) :
    cellGuard ((ul, v, aty, g) :: cells.filter (fun r => r.fst != ul)) x =
      cellGuard cells x := by
  unfold cellGuard
  rw [cellAt_update cells ul v oldv aty g hcell x]
  cases hc : cellAt cells x with
  | none => rfl
  | some p =>
    cases p with
    | mk val p2 =>
      cases p2 with
      | mk aty0 g0 =>
        simp

def wfCEF_update (cells : List (Loc × Nat × Bool × Option Loc))
    (ul : Loc) (v oldv : Nat) (aty : Bool) (g : Option Loc)
    (hcell : cellAt cells ul = some (oldv, aty, g)) :
    (prog : Prog) → (fuel : Nat) →
      wfCEF fuel ((ul, v, aty, g) :: cells.filter (fun r => r.fst != ul)) prog
        = wfCEF fuel cells prog
  | [], fuel => by cases fuel <;> rfl
  | op :: rest, fuel =>
    match fuel with
    | 0 => by simp [wfCEF]
    | f + 1 =>
      match op with
      | Op.read x => by
          simp only [wfCEF]
          rw [cellAtomic_update cells ul v oldv aty g hcell x,
              wfCEF_update cells ul v oldv aty g hcell rest f]
      | Op.rmw x n => by
          simp only [wfCEF]
          rw [cellAtomic_update cells ul v oldv aty g hcell x,
              wfCEF_update cells ul v oldv aty g hcell rest f]
      | Op.guarded_write lk x n => by
          simp only [wfCEF]
          rw [cellGuard_update cells ul v oldv aty g hcell x,
              wfCEF_update cells ul v oldv aty g hcell rest f]
      | Op.guarded_read lk x => by
          simp only [wfCEF]
          rw [cellGuard_update cells ul v oldv aty g hcell x,
              wfCEF_update cells ul v oldv aty g hcell rest f]
      | Op.withLock lk body => by
          simp only [wfCEF]
          rw [wfCEF_update cells ul v oldv aty g hcell body (body.length + 1),
              wfCEF_update cells ul v oldv aty g hcell rest f]
      | Op.release lk => by
          simp only [wfCEF]
          rw [wfCEF_update cells ul v oldv aty g hcell rest f]
      | Op.join => by
          simp only [wfCEF]
          rw [wfCEF_update cells ul v oldv aty g hcell rest f]
      | Op.spawn e1 e2 => by
          simp only [wfCEF]
          rw [wfCEF_update cells ul v oldv aty g hcell e1 (e1.length + 1),
              wfCEF_update cells ul v oldv aty g hcell e2 (e2.length + 1),
              wfCEF_update cells ul v oldv aty g hcell rest f]

theorem wfCE_update (cells : List (Loc × Nat × Bool × Option Loc))
    (ul : Loc) (v oldv : Nat) (aty : Bool) (g : Option Loc)
    (hcell : cellAt cells ul = some (oldv, aty, g)) (prog : Prog) :
    wfCE ((ul, v, aty, g) :: cells.filter (fun r => r.fst != ul)) prog
      = wfCE cells prog := by
  unfold wfCE
  exact wfCEF_update cells ul v oldv aty g hcell prog (prog.length + 1)

theorem cellAt_witness (cells : List (Loc × Nat × Bool × Option Loc)) (l : Loc)
    (val : Nat) (aty : Bool) (g : Option Loc)
    (h : cellAt cells l = some (val, aty, g)) : (l, val, aty, g) ∈ cells := by
  have hne : cellAt cells l ≠ none := by
    rw [h]
    intro hh
    cases hh
  have hspec := cellAt_eq cells l hne
  cases hspec with
  | intro v hv =>
    cases hv with
    | intro aty0 hrest =>
      cases hrest with
      | intro g0 hrest2 =>
        have heq : (v, aty0, g0) = (val, aty, g) := by
          have h1 : some (v, aty0, g0) = some (val, aty, g) := by
            rw [← hrest2.1, h]
          injection h1 with h2
        cases heq
        exact hrest2.2

theorem ok_of_parts (c : Cfg)
    (h1 : uniqueLocs c.cells = true)
    (h2 : c.cells.any (fun r : Loc × Nat × Bool × Option Loc => r.fst == c.syncLoc) = false)
    (h3 : okMode c.cells = true)
    (h4 : ∀ te, te ∈ c.threads → wfCE c.cells te.snd = true) :
    ok c = true := by
  unfold ok
  simp [h1, h2, h3, all_eq_true_of_mem h4]

theorem okMode_of_filter (cells : List (Loc × Nat × Bool × Option Loc))
    (p : Loc × Nat × Bool × Option Loc → Bool) (h : okMode cells = true) :
    okMode (cells.filter p) = true := by
  unfold okMode at h ⊢
  exact all_eq_true_of_mem (fun x hx => all_true_of_mem h x (mem_of_filter p cells hx))

theorem okMode_update (cells : List (Loc × Nat × Bool × Option Loc))
    (l : Loc) (v oldv : Nat) (aty : Bool) (g : Option Loc)
    (h : okMode cells = true)
    (hold : (l, oldv, aty, g) ∈ cells) :
    okMode ((l, v, aty, g) :: cells.filter (fun r => r.fst != l)) = true := by
  unfold okMode at h ⊢
  apply all_eq_true_of_mem
  intro x hx
  have hq := all_true_of_mem h
  cases hx with
  | head =>
    have hmem := hq (l, oldv, aty, g) hold
    exact hmem
  | tail _ hm =>
    exact hq x (mem_of_filter (fun r => r.fst != l) cells hm)

theorem any_eq_false_of_mem {α : Type} {p : α → Bool} {l : List α}
    (hmem : ∀ x, x ∈ l → p x = false) : l.any p = false := any_false_of_mem l p hmem

theorem noSync_any_update (cells : List (Loc × Nat × Bool × Option Loc))
    (l : Loc) (v oldv : Nat) (aty : Bool) (g : Option Loc) (sl : Loc)
    (h : cells.any (fun r => r.fst == sl) = false)
    (hold : (l, oldv, aty, g) ∈ cells) :
    ((l, v, aty, g) :: cells.filter (fun r => r.fst != l)).any
      (fun r => r.fst == sl) = false := by
  have hq := any_eq_false_iff h
  apply any_eq_false_of_mem
  intro x hx
  cases hx with
  | head =>
    have hmem := hq (l, oldv, aty, g) hold
    exact hmem
  | tail _ hm =>
    exact hq x (mem_of_filter (fun r => r.fst != l) cells hm)

theorem wfCE_tail (cells : List (Loc × Nat × Bool × Option Loc))
    (op : Op) (ops : Prog) :
    wfCE cells (op :: ops) = true → wfCE cells ops = true := by
  intro h
  cases op with
  | read l =>
    simp [wfCE, wfCEF, Bool.and_eq_true] at h
    exact h.2
  | rmw l v =>
    simp [wfCE, wfCEF, Bool.and_eq_true] at h
    exact h.2
  | guarded_write lk l v =>
    simp [wfCE, wfCEF, Bool.and_eq_true] at h
    exact h.2
  | guarded_read lk l =>
    simp [wfCE, wfCEF, Bool.and_eq_true] at h
    exact h.2
  | withLock lk body =>
    simp [wfCE, wfCEF, Bool.and_eq_true] at h
    exact h.2
  | release lk =>
    simp [wfCE, wfCEF] at h
    exact h
  | join =>
    simp [wfCE, wfCEF] at h
    exact h
  | spawn e1 e2 =>
    simp [wfCE, wfCEF, Bool.and_eq_true] at h
    exact h.2

theorem findDoneChild_rest_mem :
    ∀ (ts : List (Nat × Prog)) (parent ct : Nat) (rest : List (Nat × Prog)),
      findDoneChild ts parent = some (ct, rest) →
      ∀ te, te ∈ rest → te ∈ ts := by
  intro ts
  induction ts with
  | nil =>
    intro parent ct rest h te hte
    simp [findDoneChild] at h
  | cons x xs ih =>
    intro parent ct rest h te hte
    cases x with
    | mk t' p =>
      cases p with
      | nil =>
        simp [findDoneChild] at h
        have hxs : xs = rest := h.2
        rw [← hxs] at hte
        exact List.Mem.tail (t', []) hte
      | cons op ops =>
        simp only [findDoneChild] at h
        exact .tail (t', op :: ops) (ih parent ct rest h te hte)

/-- Type preservation: a step from a well-typed configuration yields a
    well-typed one (the R6/R8 discipline is step-stable). -/
theorem type_preservation (c c' : Cfg) :
    ok c = true → stepFn c = some c' → ok c' = true := by
  intro hc hstep
  simp [ok] at hc
  have huniq : uniqueLocs c.cells = true := hc.1.1.1
  have hnosync : c.cells.any (fun r : Loc × Nat × Bool × Option Loc => r.fst == c.syncLoc) = false := hc.1.1.2
  have hmode : okMode c.cells = true := hc.1.2
  have hwf : List.all c.threads (fun te : Nat × Prog => wfCE c.cells te.snd) = true := hc.2
  cases hth : c.threads with
  | nil =>
    simp [stepFn, hth] at hstep
  | cons thead rest =>
    cases thead with
    | mk t prog =>
      cases prog with
      | nil =>
        simp [stepFn, hth] at hstep
        cases hstep
        rw [hth] at hwf
        apply ok_of_parts
        · exact huniq
        · exact hnosync
        · exact hmode
        · intro te hte
          exact all_true_of_mem hwf te (.tail (t, []) hte)
      | cons op ops =>
        rw [hth] at hwf
        have hcur : wfCE c.cells (op :: ops) = true :=
          all_true_of_mem hwf (t, op :: ops) (.head rest)
        have htail : wfCE c.cells ops = true := wfCE_tail c.cells op ops hcur
        have hrest : ∀ te, te ∈ rest → wfCE c.cells te.snd = true := by
          intro te hte
          exact all_true_of_mem hwf te (.tail (t, op :: ops) hte)
        cases op with
        | read l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            apply ok_of_parts
            · exact huniq
            · exact hnosync
            · exact hmode
            · intro te hte
              cases hte with
              | head => exact htail
              | tail _ hm => exact hrest te hm
          · cases hstep
        | rmw l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hca : cellAt c.cells l with
            | none => simp [hca] at hstep
            | some p =>
              cases p with
              | mk val p2 =>
                cases p2 with
                | mk aty g =>
                  simp [hca] at hstep
                  cases hstep
                  simp only [emitEv]
                  have hmem := cellAt_witness c.cells l val aty g hca
                  apply ok_of_parts
                  · exact uniqueLocs_update c.cells l (val + v) aty g huniq
                  · exact noSync_any_update c.cells l (val + v) val aty g c.syncLoc hnosync hmem
                  · exact okMode_update c.cells l (val + v) val aty g hmode hmem
                  · intro te hte
                    cases hte with
                    | head =>
                      rw [wfCE_update c.cells l (val + v) val aty g hca ops]
                      exact htail
                    | tail _ hm =>
                      rw [wfCE_update c.cells l (val + v) val aty g hca te.snd]
                      exact hrest te hm
          · cases hstep
        | guarded_write lk l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            apply ok_of_parts
            · exact huniq
            · exact hnosync
            · exact hmode
            · intro te hte
              cases hte with
              | head => exact htail
              | tail _ hm => exact hrest te hm
          · cases hstep
        | guarded_read lk l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            apply ok_of_parts
            · exact huniq
            · exact hnosync
            · exact hmode
            · intro te hte
              cases hte with
              | head => exact htail
              | tail _ hm => exact hrest te hm
          · cases hstep
        | withLock lk body =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            have hcf : wfCE c.cells (Op.withLock lk body :: ops) = true := hcur
            simp only [wfCE, wfCEF, Bool.and_eq_true] at hcf
            have hbody : wfCE c.cells body = true := hcf.1
            have hrel : wfCE c.cells (Op.release lk :: ops) = true := by
              unfold wfCE
              simp [wfCEF]
              unfold wfCE at htail
              exact htail
            have hnewprog : wfCE c.cells (body ++ (Op.release lk :: ops)) = true :=
              wfCE_append c.cells body (Op.release lk :: ops) hbody hrel
            apply ok_of_parts
            · exact huniq
            · exact hnosync
            · exact hmode
            · intro te hte
              cases hte with
              | head => exact hnewprog
              | tail _ hm => exact hrest te hm
          · cases hstep
        | release lk =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            apply ok_of_parts
            · exact huniq
            · exact hnosync
            · exact hmode
            · intro te hte
              cases hte with
              | head => exact htail
              | tail _ hm => exact hrest te hm
          · cases hstep
        | spawn e1 e2 =>
          simp [stepFn, hth] at hstep
          cases hstep
          have hcf : wfCE c.cells (Op.spawn e1 e2 :: ops) = true := hcur
          simp only [wfCE, wfCEF, Bool.and_eq_true] at hcf
          have h1 : wfCE c.cells e1 = true := hcf.1.1
          have h2 : wfCE c.cells e2 = true := hcf.1.2
          have h3 : wfCE c.cells ops = true := hcf.2
          have hnewE2 : wfCE c.cells (e2 ++ ops) = true := wfCE_append c.cells e2 ops h2 h3
          apply ok_of_parts
          · exact huniq
          · exact hnosync
          · exact hmode
          · intro te hte
            cases hte with
            | head => exact hnewE2
            | tail _ hm =>
              cases hm with
              | head => exact h1
              | tail _ hm2 => exact hrest te hm2
        | join =>
          simp [stepFn, hth] at hstep
          cases hfd : findDoneChild ((t, Op.join :: ops) :: rest) t with
          | none => simp [hfd] at hstep
          | some p =>
            cases p with
            | mk ct threads' =>
              simp [hfd] at hstep
              cases hstep
              apply ok_of_parts
              · exact huniq
              · exact hnosync
              · exact hmode
              · intro te hte
                cases hte with
                | head => exact htail
                | tail _ hm =>
                  exact all_true_of_mem hwf te
                    (findDoneChild_rest_mem ((t, Op.join :: ops) :: rest) t ct threads' hfd te hm)


/-- Happens-before is stable under trace growth (the trace only grows;
    the HB derivation never inspects the ambient list). -/
theorem HB_app (es : List Event) (x a b : Event) : HB es a b → HB (es ++ [x]) a b := by
  intro h
  induction h with
  | refl => exact HB.refl
  | step hbc hbc' ih =>
    exact HB.step hbc ih

theorem ne_of_neq_true {a b : Nat} (h : (a != b) = true) : ¬(a = b) := by
  intro heq
  rw [heq] at h
  simp at h

theorem mem_singleton_iff {α : Type} {x y : α} (h : x ∈ [y]) : x = y := by
  cases h with
  | head => rfl
  | tail _ h2 => cases h2

theorem posOf_pos_of_mem (es : List Event) (x : Event) (hx : x ∈ es) :
    0 < posOf es x.tid := by
  unfold posOf
  have hmem : x ∈ es.filter (fun ev : Event => ev.tid == x.tid) :=
    filter_mem_of (fun ev : Event => ev.tid == x.tid) es hx LawfulBEq.rfl
  cases hf : es.filter (fun ev : Event => ev.tid == x.tid) with
  | nil => rw [hf] at hmem; cases hmem
  | cons y rest => exact Nat.succ_pos _

theorem posOK_append_list (es extra : List Event)
    (hpos : ∀ x, x ∈ es → x.pos < posOf es x.tid)
    (hnew : ∀ x, x ∈ extra → x.pos ≤ posOf es x.tid) :
    ∀ x, x ∈ es ++ extra → x.pos < posOf (es ++ extra) x.tid := by
  intro x hx
  cases mem_append_elim hx with
  | inl hold =>
    have hlt := hpos x hold
    rw [posOf_append]
    exact Nat.lt_of_lt_of_le hlt (Nat.le_add_right _ _)
  | inr hmem =>
    have hle := hnew x hmem
    have hpe : 0 < posOf extra x.tid := posOf_pos_of_mem extra x hmem
    have hfinal : posOf es x.tid + 1 ≤ posOf (es ++ extra) x.tid := by
      rw [posOf_append]
      exact Nat.add_le_add_left (Nat.succ_le_of_lt hpe) (posOf es x.tid)
    have hstep : x.pos < posOf es x.tid + 1 := Nat.lt_succ_of_le hle
    exact Nat.lt_of_lt_of_le hstep hfinal

theorem HB_mono (es es' : List Event) (a b : Event) : HB es a b → HB es' a b := by
  intro h
  induction h with
  | refl => exact HB.refl
  | step hbc hbc' ih => exact HB.step hbc ih

theorem trace_of_old (es es' : List Event) (a b : Event)
    (h : atomicPair a b = true ∨ HB es a b ∨ HB es b a) :
    atomicPair a b = true ∨ HB es' a b ∨ HB es' b a := by
  cases h with
  | inl h1 => exact Or.inl h1
  | inr h2 =>
    cases h2 with
    | inl h3 => exact Or.inr (Or.inl (HB_mono es es' a b h3))
    | inr h4 => exact Or.inr (Or.inr (HB_mono es es' b a h4))

theorem conflict_symm {a b : Event} (h : conflict a b = true) : conflict b a = true := by
  have hc := h
  unfold conflict at hc
  simp [Bool.and_eq_true] at hc
  have hloc : a.loc = b.loc := hc.1.1
  have htidne : ¬(a.tid = b.tid) := hc.2
  unfold conflict
  simp [Bool.and_eq_true]
  constructor
  · constructor
    · exact hloc.symm
    · have hw := hc.1.2
      cases ha : isWrite a <;> cases hb : isWrite b <;> simp_all
  · intro heq
    exact htidne heq.symm

theorem cellAtomic_false_of_cellGuard (cells : List (Loc × Nat × Bool × Option Loc))
    (l lk : Loc) (h : cellGuard cells l = some lk) (hmode : okMode cells = true) :
    cellAtomic cells l = false := by
  have hne : cellAt cells l ≠ none := by
    intro hn
    simp [cellGuard, hn] at h
  have hspec := cellAt_eq cells l hne
  cases hspec with
  | intro v hv =>
    cases hv with
    | intro aty hrest =>
      cases hrest with
      | intro g hrest2 =>
        have hcellEq : cellAt cells l = some (v, aty, g) := hrest2.1
        have hmem : (l, v, aty, g) ∈ cells := hrest2.2
        have hguardEq : cellGuard cells l = g := by
          unfold cellGuard
          rw [hcellEq]
        have hg : g = some lk := by
          rw [hguardEq] at h
          exact h
        have hall : okModeCell (l, v, aty, g) = true := by
          unfold okMode at hmode
          exact all_true_of_mem hmode (l, v, aty, g) hmem
        unfold okModeCell at hall
        rw [hg] at hall
        simp at hall
        have hbeq : (some lk == (none : Option Loc)) = false := rfl
        rw [hbeq] at hall
        simp at hall
        have haty : aty = false := by
          cases aty <;> simp_all
        unfold cellAtomic
        rw [hcellEq]
        exact haty

theorem cellAtomic_false_of_noCell (cells : List (Loc × Nat × Bool × Option Loc))
    (sl : Loc) (h : cells.any (fun r => r.fst == sl) = false) :
    cellAtomic cells sl = false := by
  unfold cellAtomic
  cases hc : cellAt cells sl with
  | none => rfl
  | some p =>
    cases p with
    | mk val p2 =>
      cases p2 with
      | mk aty g =>
        have hne : cellAt cells sl ≠ none := by rw [hc]; intro hh; cases hh
        have hmem := cellAt_mem cells sl hne
        cases hmem with
        | intro v hv =>
          cases hv with
          | intro aty0 hrest =>
            cases hrest with
            | intro g0 hg =>
              have hq : ((sl, v, aty0, g0).fst == sl) = true := LawfulBEq.rfl
              have htrue := any_eq_true_of_mem cells (fun r : Loc × Nat × Bool × Option Loc => r.fst == sl) hg hq
              rw [h] at htrue
              cases htrue

theorem cellLoc_ne_syncLoc (cells : List (Loc × Nat × Bool × Option Loc))
    (sl l : Loc) (h : cells.any (fun r => r.fst == sl) = false)
    (hmem : ∃ v aty g, (l, v, aty, g) ∈ cells) : l ≠ sl := by
  intro heq
  cases hmem with
  | intro v hv =>
    cases hv with
    | intro aty hrest =>
      cases hrest with
      | intro g hg =>
        have hq : ((l, v, aty, g).fst == sl) = true := by
          rw [heq]
          exact LawfulBEq.rfl
        have htrue := any_eq_true_of_mem cells (fun r : Loc × Nat × Bool × Option Loc => r.fst == sl) hg hq
        rw [h] at htrue
        cases htrue

theorem syncLocReads_append (es extra : List Event) (sl : Loc)
    (hread : ∀ e, e ∈ es → e.loc == sl → ¬isWrite e)
    (hnew : ∀ e, e ∈ extra → e.loc == sl → ¬isWrite e) :
    ∀ e, e ∈ es ++ extra → e.loc == sl → ¬isWrite e := by
  intro e he hloc
  cases mem_append_elim he with
  | inl hold => exact hread e hold hloc
  | inr hmem => exact hnew e hmem hloc

theorem optionLoc_beq_eq (a b : Option Loc) (h : (a == b) = true) : a = b := by
  cases a with
  | none =>
    cases b with
    | none => rfl
    | some y =>
      have h' : (false = true) := h
      cases h'
  | some x =>
    cases b with
    | none =>
      have h' : (false = true) := h
      cases h'
    | some y =>
      have h' : (x == y) = true := h
      rw [Nat.eq_of_beq_eq_true h']

theorem mem_pair_elim {α : Type} {x a b : α} (h : x ∈ [a, b]) : x = a ∨ x = b := by
  cases h with
  | head => exact Or.inl rfl
  | tail _ h2 => exact Or.inr (mem_singleton_iff h2)

theorem modeConsistent_append (cells : List (Loc × Nat × Bool × Option Loc))
    (es extra : List Event) (hm : modeConsistent cells es)
    (hnew : ∀ e, e ∈ extra → e.atomic = cellAtomic cells e.loc) :
    modeConsistent cells (es ++ extra) := by
  intro x hx
  cases mem_append_elim hx with
  | inl hold => exact hm x hold
  | inr hmem => exact hnew x hmem

/-- [S5-1] Mode consistency is step-stable: the cells' modes never
    change (the rmw updates the value only), and the new event's atomic
    flag matches its loc's cell mode (the typing discipline). -/
theorem modeConsistent_step (c c' : Cfg) :
    modeConsistent c.cells c.trace → ok c = true → stepFn c = some c'→
    modeConsistent c'.cells c'.trace := by
  intro hmode hok hstep
  simp [ok] at hok
  have hnosync : c.cells.any (fun r : Loc × Nat × Bool × Option Loc => r.fst == c.syncLoc) = false := hok.1.1.2
  have hmodeInv : okMode c.cells = true := hok.1.2
  cases hth : c.threads with
  | nil => simp [stepFn, hth] at hstep
  | cons thead rest =>
    cases thead with
    | mk t prog =>
      cases prog with
      | nil =>
        simp [stepFn, hth] at hstep
        cases hstep
        exact hmode
      | cons op ops =>
        cases op with
        | read l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            unfold modeConsistent at hmode ⊢
            intro e he
            cases mem_append_elim he with
            | inl hold => exact hmode e hold
            | inr hmem =>
              have hx := mem_singleton_iff hmem
              rw [hx]
              simp [hcond]
          · cases hstep
        | rmw l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hca : cellAt c.cells l with
            | none => simp [hca] at hstep
            | some p =>
              cases p with
              | mk val p2 =>
                cases p2 with
                | mk aty g =>
                  simp [hca] at hstep
                  cases hstep
                  simp only [emitEv]
                  unfold modeConsistent at hmode ⊢
                  intro e he
                  cases mem_append_elim he with
                  | inl hold =>
                    rw [cellAtomic_update c.cells l (val + v) val aty g hca e.loc]
                    exact hmode e hold
                  | inr hmem =>
                    have hx := mem_singleton_iff hmem
                    rw [hx]
                    simp only [cellAtomic_update c.cells l (val + v) val aty g hca l, hcond]
          · cases hstep
        | guarded_write lk l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hcond' := hcond
            simp [Bool.and_eq_true] at hcond'
            have hguard : cellGuard c.cells l = some lk :=
              optionLoc_beq_eq _ _ hcond'.2
            have hatomicFalse : cellAtomic c.cells l = false :=
              cellAtomic_false_of_cellGuard c.cells l lk hguard hmodeInv
            unfold modeConsistent at hmode ⊢
            intro e he
            cases mem_append_elim he with
            | inl hold => exact hmode e hold
            | inr hmem =>
              have hx := mem_singleton_iff hmem
              rw [hx]
              simp [hatomicFalse]
          · cases hstep
        | guarded_read lk l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hcond' := hcond
            simp [Bool.and_eq_true] at hcond'
            have hguard : cellGuard c.cells l = some lk :=
              optionLoc_beq_eq _ _ hcond'.2
            have hatomicFalse : cellAtomic c.cells l = false :=
              cellAtomic_false_of_cellGuard c.cells l lk hguard hmodeInv
            unfold modeConsistent at hmode ⊢
            intro e he
            cases mem_append_elim he with
            | inl hold => exact hmode e hold
            | inr hmem =>
              have hx := mem_singleton_iff hmem
              rw [hx]
              simp [hatomicFalse]
          · cases hstep
        | withLock lk body =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            have hfalse : cellAtomic c.cells c.syncLoc = false :=
              cellAtomic_false_of_noCell c.cells c.syncLoc hnosync
            unfold modeConsistent
            apply modeConsistent_append c.cells c.trace _ hmode
            intro e he
            have hx := mem_singleton_iff he
            rw [hx]
            simp [hfalse]
          · cases hstep
        | release lk =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            have hfalse : cellAtomic c.cells c.syncLoc = false :=
              cellAtomic_false_of_noCell c.cells c.syncLoc hnosync
            unfold modeConsistent
            apply modeConsistent_append c.cells c.trace _ hmode
            intro e he
            have hx := mem_singleton_iff he
            rw [hx]
            simp [hfalse]
          · cases hstep
        | spawn e1 e2 =>
          simp [stepFn, hth] at hstep
          cases hstep
          simp only [emitEv]
          have hfalse : cellAtomic c.cells c.syncLoc = false :=
            cellAtomic_false_of_noCell c.cells c.syncLoc hnosync
          unfold modeConsistent
          apply modeConsistent_append c.cells (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.spawn_to c.next) Domain.thread]) [Event.mk c.next 0 c.syncLoc AccessKind.read false (Sync.spawn_from t) Domain.thread]
          · apply modeConsistent_append c.cells c.trace _ hmode
            intro e he
            have hx := mem_singleton_iff he
            rw [hx]
            simp [hfalse]
          · intro e he
            have hx := mem_singleton_iff he
            rw [hx]
            simp [hfalse]
        | join =>
          simp [stepFn, hth] at hstep
          cases hfd : findDoneChild ((t, Op.join :: ops) :: rest) t with
          | none => simp [hfd] at hstep
          | some p =>
            cases p with
            | mk ct threads' =>
              simp [hfd] at hstep
              cases hstep
              have hfalse : cellAtomic c.cells c.syncLoc = false :=
                cellAtomic_false_of_noCell c.cells c.syncLoc hnosync
              unfold modeConsistent
              apply modeConsistent_append c.cells c.trace _ hmode
              intro e he
              cases mem_pair_elim he with
              | inl hx =>
                rw [hx]; simp [hfalse]
              | inr hx =>
                rw [hx]; simp [hfalse]

/-- [S5-1] posOK is step-stable (the appended event's pos is the old
    count; the old events' counts only grow). -/
theorem posOK_step (c c' : Cfg) :
    posOK c → stepFn c = some c' → posOK c' := by
  intro hpos hstep
  cases hth : c.threads with
  | nil => simp [stepFn, hth] at hstep
  | cons thead rest =>
    cases thead with
    | mk t prog =>
      cases prog with
      | nil =>
        simp [stepFn, hth] at hstep
        cases hstep
        exact hpos
      | cons op ops =>
        cases op with
        | read l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            unfold posOK at hpos ⊢
            apply posOK_append_list c.trace [Event.mk t (posOf c.trace t) l AccessKind.read true Sync.none Domain.thread]
            · exact hpos
            · intro x hx
              have hxeq := mem_singleton_iff hx
              rw [hxeq]
              exact Nat.le_refl _
          · cases hstep
        | rmw l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hca : cellAt c.cells l with
            | none => simp [hca] at hstep
            | some p =>
              cases p with
              | mk val p2 =>
                cases p2 with
                | mk aty g =>
                  simp [hca] at hstep
                  cases hstep
                  simp only [emitEv]
                  unfold posOK at hpos ⊢
                  apply posOK_append_list c.trace [Event.mk t (posOf c.trace t) l AccessKind.write true Sync.none Domain.thread]
                  · exact hpos
                  · intro x hx
                    have hxeq := mem_singleton_iff hx
                    rw [hxeq]
                    exact Nat.le_refl _
          · cases hstep
        | guarded_write lk l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            unfold posOK at hpos ⊢
            apply posOK_append_list c.trace [Event.mk t (posOf c.trace t) l AccessKind.write false Sync.none Domain.thread]
            · exact hpos
            · intro x hx
              have hxeq := mem_singleton_iff hx
              rw [hxeq]
              exact Nat.le_refl _
          · cases hstep
        | guarded_read lk l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            unfold posOK at hpos ⊢
            apply posOK_append_list c.trace [Event.mk t (posOf c.trace t) l AccessKind.read false Sync.none Domain.thread]
            · exact hpos
            · intro x hx
              have hxeq := mem_singleton_iff hx
              rw [hxeq]
              exact Nat.le_refl _
          · cases hstep
        | withLock lk body =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            unfold posOK at hpos ⊢
            apply posOK_append_list c.trace [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]
            · exact hpos
            · intro x hx
              have hxeq := mem_singleton_iff hx
              rw [hxeq]
              exact Nat.le_refl _
          · cases hstep
        | release lk =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            unfold posOK at hpos ⊢
            apply posOK_append_list c.trace [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]
            · exact hpos
            · intro x hx
              have hxeq := mem_singleton_iff hx
              rw [hxeq]
              exact Nat.le_refl _
          · cases hstep
        | spawn e1 e2 =>
          simp [stepFn, hth] at hstep
          cases hstep
          simp only [emitEv]
          unfold posOK at hpos ⊢
          rw [List.append_assoc]
          apply posOK_append_list c.trace
            [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.spawn_to c.next) Domain.thread,
             Event.mk c.next 0 c.syncLoc AccessKind.read false (Sync.spawn_from t) Domain.thread]
          · exact hpos
          · intro x hx
            cases mem_pair_elim hx with
            | inl hxeq =>
              rw [hxeq]
              exact Nat.le_refl _
            | inr hxeq =>
              rw [hxeq]
              exact Nat.zero_le _
        | join =>
          simp [stepFn, hth] at hstep
          cases hfd : findDoneChild ((t, Op.join :: ops) :: rest) t with
          | none => simp [hfd] at hstep
          | some p =>
            cases p with
            | mk ct threads' =>
              simp [hfd] at hstep
              cases hstep
              unfold posOK at hpos ⊢
              apply posOK_append_list c.trace
                [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread,
                 Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.join_from ct) Domain.thread]
              · exact hpos
              · intro x hx
                cases mem_pair_elim hx with
                | inl hxeq =>
                  rw [hxeq]; exact Nat.le_refl _
                | inr hxeq =>
                  rw [hxeq]; exact Nat.le_refl _

/-- [S5-1] syncLocReads is step-stable (only reads are ever emitted at
    the sync location). -/
theorem syncLocReads_step (c c' : Cfg) :
    syncLocReads c → ok c = true → stepFn c = some c' → syncLocReads c' := by
  intro hreads hok hstep
  simp [ok] at hok
  have hnosync : c.cells.any (fun r : Loc × Nat × Bool × Option Loc => r.fst == c.syncLoc) = false := hok.1.1.2
  cases hth : c.threads with
  | nil => simp [stepFn, hth] at hstep
  | cons thead rest =>
    cases thead with
    | mk t prog =>
      cases prog with
      | nil =>
        simp [stepFn, hth] at hstep
        cases hstep
        exact hreads
      | cons op ops =>
        cases op with
        | read l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hne : cellAt c.cells l ≠ none := by
              intro hnone
              have hca : cellAtomic c.cells l = false := by
                unfold cellAtomic
                rw [hnone]
              rw [hca] at hcond
              cases hcond
            have hmem := cellAt_mem c.cells l hne
            have hneLoc : l ≠ c.syncLoc := cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync hmem
            unfold syncLocReads at hreads ⊢
            apply syncLocReads_append c.trace
              [Event.mk t (posOf c.trace t) l AccessKind.read true Sync.none Domain.thread]
              c.syncLoc hreads
            intro e he hloc
            have hx := mem_singleton_iff he
            rw [hx] at hloc
            exact absurd (Nat.eq_of_beq_eq_true hloc) hneLoc
          · cases hstep
        | rmw l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hca : cellAt c.cells l with
            | none => simp [hca] at hstep
            | some p =>
              cases p with
              | mk val p2 =>
                cases p2 with
                | mk aty g =>
                  simp [hca] at hstep
                  cases hstep
                  simp only [emitEv]
                  have hmem := cellAt_witness c.cells l val aty g hca
                  have hneLoc : l ≠ c.syncLoc := cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨val, aty, g, hmem⟩
                  unfold syncLocReads at hreads ⊢
                  apply syncLocReads_append c.trace
                    [Event.mk t (posOf c.trace t) l AccessKind.write true Sync.none Domain.thread]
                    c.syncLoc hreads
                  intro e he hloc
                  have hx := mem_singleton_iff he
                  rw [hx] at hloc
                  exact absurd (Nat.eq_of_beq_eq_true hloc) hneLoc
          · cases hstep
        | guarded_write lk l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hcond' := hcond
            simp [Bool.and_eq_true] at hcond'
            have hguard : cellGuard c.cells l = some lk := optionLoc_beq_eq _ _ hcond'.2
            have hm : ∃ v aty, (l, v, aty, some lk) ∈ c.cells := cellGuard_mem c.cells l hguard
            cases hm with
            | intro v hv =>
              cases hv with
              | intro aty hmem =>
                have hneLoc : l ≠ c.syncLoc :=
                  cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk, hmem⟩
                unfold syncLocReads at hreads ⊢
                apply syncLocReads_append c.trace
                  [Event.mk t (posOf c.trace t) l AccessKind.write false Sync.none Domain.thread]
                  c.syncLoc hreads
                intro e he hloc
                have hx := mem_singleton_iff he
                rw [hx] at hloc
                exact absurd (Nat.eq_of_beq_eq_true hloc) hneLoc
          · cases hstep
        | guarded_read lk l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hcond' := hcond
            simp [Bool.and_eq_true] at hcond'
            have hguard : cellGuard c.cells l = some lk := optionLoc_beq_eq _ _ hcond'.2
            have hm : ∃ v aty, (l, v, aty, some lk) ∈ c.cells := cellGuard_mem c.cells l hguard
            cases hm with
            | intro v hv =>
              cases hv with
              | intro aty hmem =>
                have hneLoc : l ≠ c.syncLoc :=
                  cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk, hmem⟩
                unfold syncLocReads at hreads ⊢
                apply syncLocReads_append c.trace
                  [Event.mk t (posOf c.trace t) l AccessKind.read false Sync.none Domain.thread]
                  c.syncLoc hreads
                intro e he hloc
                have hx := mem_singleton_iff he
                rw [hx] at hloc
                exact absurd (Nat.eq_of_beq_eq_true hloc) hneLoc
          · cases hstep
        | withLock lk body =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            unfold syncLocReads at hreads ⊢
            apply syncLocReads_append c.trace
              [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]
              c.syncLoc hreads
            intro e he hloc
            have hx := mem_singleton_iff he
            rw [hx]
            simp [isWrite]
          · cases hstep
        | release lk =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            unfold syncLocReads at hreads ⊢
            apply syncLocReads_append c.trace
              [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]
              c.syncLoc hreads
            intro e he hloc
            have hx := mem_singleton_iff he
            rw [hx]
            simp [isWrite]
          · cases hstep
        | spawn e1 e2 =>
          simp [stepFn, hth] at hstep
          cases hstep
          simp only [emitEv]
          unfold syncLocReads at hreads ⊢
          rw [List.append_assoc]
          apply syncLocReads_append c.trace
            [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.spawn_to c.next) Domain.thread,
             Event.mk c.next 0 c.syncLoc AccessKind.read false (Sync.spawn_from t) Domain.thread]
            c.syncLoc hreads
          intro e he hloc
          cases mem_pair_elim he with
          | inl hx => rw [hx]; simp [isWrite]
          | inr hx => rw [hx]; simp [isWrite]
        | join =>
          simp [stepFn, hth] at hstep
          cases hfd : findDoneChild ((t, Op.join :: ops) :: rest) t with
          | none => simp [hfd] at hstep
          | some p =>
            cases p with
            | mk ct threads' =>
              simp [hfd] at hstep
              cases hstep
              unfold syncLocReads at hreads ⊢
              apply syncLocReads_append c.trace
                [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread,
                 Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.join_from ct) Domain.thread]
                c.syncLoc hreads
              intro e he hloc
              cases mem_pair_elim he with
              | inl hx => rw [hx]; simp [isWrite]
              | inr hx => rw [hx]; simp [isWrite]

theorem mem_of_contains {α : Type} [BEq α] [LawfulBEq α] {l : List α} {x : α}
    (h : l.contains x = true) : x ∈ l := by
  induction l with
  | nil => simp [List.contains, List.elem] at h
  | cons y rest ih =>
    simp only [List.contains, List.elem] at h
    cases hb : (x == y) with
    | true =>
      have heq : x = y := LawfulBEq.eq_of_beq hb
      cases heq
      exact List.Mem.head rest
    | false =>
      simp [hb] at h
      exact List.Mem.tail y (ih h)

theorem uniqueLocs_no_dup (cells : List (Loc × Nat × Bool × Option Loc))
    (h : uniqueLocs cells = true) :
    ∀ a, a ∈ cells → ∀ b, b ∈ cells → a.fst = b.fst → a = b := by
  induction cells with
  | nil => intro a ha; cases ha
  | cons x xs ih =>
    simp [uniqueLocs] at h
    have hany : xs.any (fun r' => r'.fst == x.fst) = false := h.1
    have huniqTail : uniqueLocs xs = true := h.2
    intro a ha b hb hloc
    cases ha with
    | head =>
      cases hb with
      | head => rfl
      | tail _ hbmem =>
        have hq : ((b.fst == x.fst) = true) := by
          rw [hloc]
          exact LawfulBEq.rfl
        have htrue := any_eq_true_of_mem xs (fun r' => r'.fst == x.fst) hbmem hq
        rw [hany] at htrue
        cases htrue
    | tail _ hamem =>
      cases hb with
      | head =>
        have hq : ((a.fst == x.fst) = true) := by
          rw [hloc]
          exact LawfulBEq.rfl
        have htrue := any_eq_true_of_mem xs (fun r' => r'.fst == x.fst) hamem hq
        rw [hany] at htrue
        cases htrue
      | tail _ hbmem =>
        exact ih huniqTail a hamem b hbmem hloc

theorem cellGuard_of_mem_unique (cells : List (Loc × Nat × Bool × Option Loc))
    (huniq : uniqueLocs cells = true)
    {l : Loc} {v : Nat} {aty : Bool} {lk : Loc}
    (hmem : (l, v, aty, some lk) ∈ cells) :
    cellGuard cells l = some lk := by
  induction cells with
  | nil => cases hmem
  | cons r rest ih =>
    cases r with
    | mk l' tail =>
      cases tail with
      | mk v' tail2 =>
        cases tail2 with
        | mk aty' g' =>
          simp [uniqueLocs] at huniq
          cases hmem with
          | head =>
            unfold cellGuard
            unfold cellAt
            simp
          | tail _ hmemRest =>
            have hne : l' ≠ l := by
              intro heq
              have hq : ((l == l') = true) := by
                rw [heq]
                exact LawfulBEq.rfl
              have htrue := any_eq_true_of_mem rest (fun r' => r'.fst == l') hmemRest hq
              rw [huniq.1] at htrue
              cases htrue
            have hbeq : (l' == l) = false := beq_false_of_ne hne
            unfold cellGuard
            unfold cellAt
            rw [hbeq]
            simp
            exact ih huniq.2 hmemRest

theorem lockOK_cells_subset (newcells oldcells : List (Loc × Nat × Bool × Option Loc))
    (es : List Event) (locks : List (Loc × Nat))
    (h : lockOK oldcells es locks)
    (hmap : ∀ l v aty g, (l, v, aty, g) ∈ newcells →
      ∃ v0, (l, v0, aty, g) ∈ oldcells) :
    lockOK newcells es locks := by
  unfold lockOK at h ⊢
  intro l v aty g hmem
  have hm := hmap l v aty g hmem
  cases hm with
  | intro v0 hv0 =>
    exact h l v0 aty g hv0

theorem lockOK_append_nonsync (cells : List (Loc × Nat × Bool × Option Loc))
    (es : List Event) (locks : List (Loc × Nat)) (e : Event)
    (h : lockOK cells es locks)
    (hsync : ∀ lk, syncB e lk = false)
    (hC : ∀ l v aty lk, (l, v, aty, some lk) ∈ cells → ¬e.atomic →
      (e.loc == l) = true →
      ∃ acq, acq ∈ lockSyncs es lk ∧ acq.tid = e.tid ∧ acq.sync = Sync.acq lk ∧
        programBefore acq e
        ∧ ((∃ rel, rel ∈ lockSyncs es lk ∧ rel.tid = e.tid ∧ rel.sync = Sync.rel lk ∧
              programBefore e rel)
           ∨ (∃ acq', lastSync es lk = some acq' ∧ acq'.tid = e.tid ∧
              acq'.sync = Sync.acq lk ∧ programBefore acq' e))) :
    lockOK cells (es ++ [e]) locks := by
  unfold lockOK at h ⊢
  intro l v aty g hmem
  cases g with
  | none => trivial
  | some lk =>
    have hold := h l v aty (some lk) hmem
    constructor
    · intro e2 he2 hna hloc
      have hls : lastSync (es ++ [e]) lk = lastSync es lk :=
        lastSync_append_singleton_false es e lk (hsync lk)
      have hly : lockSyncs (es ++ [e]) lk = lockSyncs es lk := by
        rw [lockSyncs_append_singleton]
        simp [hsync lk]
      rw [hly, hls]
      cases mem_append_elim he2 with
      | inl hmemOld => exact hold.1 e2 hmemOld hna hloc
      | inr hmemNew =>
        have hx := mem_singleton_iff hmemNew
        rw [hx] at hna hloc ⊢
        exact hC l v aty lk hmem hna hloc
    · constructor
      · intro p hp
        have hdp := hold.2.1 p hp
        cases hdp with
        | intro acq hacq =>
          have hls : lastSync (es ++ [e]) p.fst = lastSync es p.fst :=
            lastSync_append_singleton_false es e p.fst (hsync p.fst)
          exact ⟨acq, by rw [hls]; exact hacq⟩
      · constructor
        · intro lk' t acq hlast hsyn htid
          have hls : lastSync (es ++ [e]) lk' = lastSync es lk' :=
            lastSync_append_singleton_false es e lk' (hsync lk')
          rw [hls] at hlast
          exact hold.2.2.1 lk' t acq hlast hsyn htid
        · exact hold.2.2.2

theorem syncB_none_false (e_sync : Sync) (tid pos loc : Nat) (kind : AccessKind)
    (atomic : Bool) (dom : Domain) (lk : Loc) :
    syncB (Event.mk tid pos loc kind atomic Sync.none dom) lk = false := by
  unfold syncB
  rfl

theorem syncB_acq_ne (lk0 lk' : Loc) (e : Event) (h : e.sync = Sync.acq lk0)
    (hne : lk' ≠ lk0) : syncB e lk' = false := by
  unfold syncB
  rw [h]
  have h1 : ¬(lk0 = lk') := fun hh => hne hh.symm
  simp [h1]

theorem syncB_rel_ne (lk0 lk' : Loc) (e : Event) (h : e.sync = Sync.rel lk0)
    (hne : lk' ≠ lk0) : syncB e lk' = false := by
  unfold syncB
  rw [h]
  have h1 : ¬(lk0 = lk') := fun hh => hne hh.symm
  simp [h1]

theorem lockOK_step (c c' : Cfg) :
    lockOK c.cells c.trace c.locks → ok c = true → posOK c → stepFn c = some c'→
    lockOK c'.cells c'.trace c'.locks := by
  intro hlock hok hpos hstep
  simp [ok] at hok
  have huniq : uniqueLocs c.cells = true := hok.1.1.1
  have hnosync : c.cells.any (fun r : Loc × Nat × Bool × Option Loc => r.fst == c.syncLoc) = false := hok.1.1.2
  cases hth : c.threads with
  | nil => simp [stepFn, hth] at hstep
  | cons thead rest =>
    cases thead with
    | mk t prog =>
      cases prog with
      | nil =>
        simp [stepFn, hth] at hstep
        cases hstep
        exact hlock
      | cons op ops =>
        cases op with
        | read l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            apply lockOK_append_nonsync c.cells c.trace c.locks
              (Event.mk t (posOf c.trace t) l AccessKind.read true Sync.none Domain.thread)
              hlock
            · intro lk; unfold syncB; rfl
            · intro l0 v aty lk hmem hna hloc
              exact absurd (by rfl : (Event.mk t (posOf c.trace t) l AccessKind.read true Sync.none Domain.thread).atomic = true) hna
          · cases hstep
        | rmw l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hca : cellAt c.cells l with
            | none => simp [hca] at hstep
            | some p =>
              cases p with
              | mk val p2 =>
                cases p2 with
                | mk aty g =>
                  simp [hca] at hstep
                  cases hstep
                  simp only [emitEv]
                  have hlock1 : lockOK c.cells (c.trace ++ [Event.mk t (posOf c.trace t) l AccessKind.write true Sync.none Domain.thread]) c.locks := by
                    apply lockOK_append_nonsync c.cells c.trace c.locks
                      (Event.mk t (posOf c.trace t) l AccessKind.write true Sync.none Domain.thread)
                      hlock
                    · intro lk; unfold syncB; rfl
                    · intro l0 v0 aty0 lk hmem hna hloc
                      exact absurd (by rfl : (Event.mk t (posOf c.trace t) l AccessKind.write true Sync.none Domain.thread).atomic = true) hna
                  apply lockOK_cells_subset
                    ((l, val + v, aty, g) :: c.cells.filter (fun r => r.fst != l))
                    c.cells
                    (c.trace ++ [Event.mk t (posOf c.trace t) l AccessKind.write true Sync.none Domain.thread])
                    c.locks hlock1
                  intro l0 v0 aty0 g0 hmemNew
                  cases hmemNew with
                  | head =>
                    exact ⟨val, cellAt_witness c.cells l val aty g hca⟩
                  | tail _ hmf =>
                    exact ⟨v0, mem_of_filter (fun r => r.fst != l) c.cells hmf⟩
          · cases hstep
        | guarded_write lk l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hc := hcond
            simp [Bool.and_eq_true] at hc
            have hcontains : c.locks.contains (lk, t) = true := hc.1
            have hguard : cellGuard c.cells l = some lk := optionLoc_beq_eq _ _ hc.2
            have hlockmem : (lk, t) ∈ c.locks := mem_of_contains hcontains
            apply lockOK_append_nonsync c.cells c.trace c.locks
              (Event.mk t (posOf c.trace t) l AccessKind.write false Sync.none Domain.thread)
              hlock
            · intro lk2; unfold syncB; rfl
            · intro l0 v0 aty0 lk' hmem hna hloc
              have hlocEq : l = l0 := Nat.eq_of_beq_eq_true hloc
              have hmemL : (l, v0, aty0, some lk') ∈ c.cells := by
                rw [← hlocEq] at hmem
                exact hmem
              have hg1 : cellGuard c.cells l = some lk' := cellGuard_of_mem_unique c.cells huniq hmemL
              have hEq : some lk' = some lk := by
                rw [← hg1, hguard]
              have hlk : lk' = lk := by injection hEq
              rw [hlk] at hmemL
              rw [hlk]
              have hold := hlock l v0 aty0 (some lk) hmemL
              have hD := hold.2.1 (lk, t) hlockmem
              cases hD with
              | intro acq hacq =>
                have hacqMem : acq ∈ lockSyncs c.trace lk := lastSync_mem c.trace lk acq hacq.1
                have hacqTrace : acq ∈ c.trace := (lockSyncs_mem_iff c.trace lk acq).1 hacqMem |>.1
                have hacqPos := hpos acq hacqTrace
                have hpo : programBefore acq (Event.mk t (posOf c.trace t) l AccessKind.write false Sync.none Domain.thread) = true := by
                  apply programBefore_of
                  · exact hacq.2.2
                  · rw [hacq.2.2] at hacqPos
                    exact hacqPos
                exact ⟨acq, hacqMem, hacq.2.2, hacq.2.1, hpo,
                  Or.inr ⟨acq, hacq.1, hacq.2.2, hacq.2.1, hpo⟩⟩
          · cases hstep
        | guarded_read lk l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hc := hcond
            simp [Bool.and_eq_true] at hc
            have hcontains : c.locks.contains (lk, t) = true := hc.1
            have hguard : cellGuard c.cells l = some lk := optionLoc_beq_eq _ _ hc.2
            have hlockmem : (lk, t) ∈ c.locks := mem_of_contains hcontains
            apply lockOK_append_nonsync c.cells c.trace c.locks
              (Event.mk t (posOf c.trace t) l AccessKind.read false Sync.none Domain.thread)
              hlock
            · intro lk2; unfold syncB; rfl
            · intro l0 v0 aty0 lk' hmem hna hloc
              have hlocEq : l = l0 := Nat.eq_of_beq_eq_true hloc
              have hmemL : (l, v0, aty0, some lk') ∈ c.cells := by
                rw [← hlocEq] at hmem
                exact hmem
              have hg1 : cellGuard c.cells l = some lk' := cellGuard_of_mem_unique c.cells huniq hmemL
              have hEq : some lk' = some lk := by
                rw [← hg1, hguard]
              have hlk : lk' = lk := by injection hEq
              rw [hlk] at hmemL
              rw [hlk]
              have hold := hlock l v0 aty0 (some lk) hmemL
              have hD := hold.2.1 (lk, t) hlockmem
              cases hD with
              | intro acq hacq =>
                have hacqMem : acq ∈ lockSyncs c.trace lk := lastSync_mem c.trace lk acq hacq.1
                have hacqTrace : acq ∈ c.trace := (lockSyncs_mem_iff c.trace lk acq).1 hacqMem |>.1
                have hacqPos := hpos acq hacqTrace
                have hpo : programBefore acq (Event.mk t (posOf c.trace t) l AccessKind.read false Sync.none Domain.thread) = true := by
                  apply programBefore_of
                  · exact hacq.2.2
                  · rw [hacq.2.2] at hacqPos
                    exact hacqPos
                exact ⟨acq, hacqMem, hacq.2.2, hacq.2.1, hpo,
                  Or.inr ⟨acq, hacq.1, hacq.2.2, hacq.2.1, hpo⟩⟩
          · cases hstep
        | withLock lk body =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hany : c.locks.any (fun p : Loc × Nat => p.fst == lk) = false := by
              have hc := hcond
              simp at hc
              exact hc
            have hsbAcq : syncB (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread) lk = true :=
              syncB_eq_true_of_acq _ lk rfl
            have hlastNew : lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]) lk = some (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread) :=
              lastSync_append_singleton_true c.trace _ lk hsbAcq
            unfold lockOK at hlock ⊢
            intro l v aty g hmem
            cases g with
            | none => trivial
            | some lk' =>
              have hold := hlock l v aty (some lk') hmem
              constructor
              · intro x hx hna hxloc
                cases mem_append_elim hx with
                | inl hxOld =>
                  have holdC := hold.1 x hxOld hna hxloc
                  cases hbeq : (lk' == lk) with
                  | true =>
                    have hlk : lk' = lk := Nat.eq_of_beq_eq_true hbeq
                    subst lk'
                    have hly : lockSyncs (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]) lk =
                        lockSyncs c.trace lk ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread] := by
                      rw [lockSyncs_append_singleton]
                      simp [hsbAcq]
                    cases holdC with
                    | intro acq hA =>
                      have hdisjNew :
                          (∃ rel, rel ∈ lockSyncs (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]) lk ∧
                              rel.tid = x.tid ∧ rel.sync = Sync.rel lk ∧ programBefore x rel = true)
                          ∨ (∃ acq', lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]) lk = some acq' ∧
                              acq'.tid = x.tid ∧ acq'.sync = Sync.acq lk ∧ programBefore acq' x = true) := by
                        cases hA.2.2.2.2 with
                        | inl hrel =>
                          cases hrel with
                          | intro rel hr =>
                            apply Or.inl
                            exact ⟨rel, by rw [hly]; exact mem_append_left hr.1, hr.2.1, hr.2.2.1, hr.2.2.2⟩
                        | inr hacq' =>
                          cases hacq' with
                          | intro acq' ha =>
                            have hmemPair : (lk, acq'.tid) ∈ c.locks :=
                              hold.2.2.1 lk acq'.tid acq' ha.1 ha.2.2.1 rfl
                            have hq : (((lk, acq'.tid) : Loc × Nat).fst == lk) = true := LawfulBEq.rfl
                            have htrue := any_eq_true_of_mem c.locks (fun p : Loc × Nat => p.fst == lk) hmemPair hq
                            rw [hany] at htrue
                            cases htrue
                      exact ⟨acq, by rw [hly]; exact mem_append_left hA.1, hA.2.1, hA.2.2.1, hA.2.2.2.1, hdisjNew⟩
                  | false =>
                    have hlk : lk' ≠ lk := ne_of_beq_false hbeq
                    have hsbFalse : syncB (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread) lk' = false :=
                      syncB_acq_ne lk lk' _ rfl hlk
                    have hls : lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]) lk' = lastSync c.trace lk' :=
                      lastSync_append_singleton_false c.trace _ lk' hsbFalse
                    have hly : lockSyncs (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]) lk' = lockSyncs c.trace lk' := by
                      rw [lockSyncs_append_singleton]
                      simp [hsbFalse]
                    rw [hly, hls]
                    exact holdC
                | inr hxNew =>
                  have hx := mem_singleton_iff hxNew
                  rw [hx] at hxloc
                  have hneLoc : l ≠ c.syncLoc :=
                    cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk', hmem⟩
                  exact absurd (Nat.eq_of_beq_eq_true hxloc).symm hneLoc
              · constructor
                · intro p hp
                  cases hp with
                  | head =>
                    exact ⟨Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread, hlastNew, rfl, rfl⟩
                  | tail _ hpOld =>
                    have hne : p.fst ≠ lk := by
                      intro heq
                      have hq : (p.fst == lk) = true := by rw [heq]; exact LawfulBEq.rfl
                      have htrue := any_eq_true_of_mem c.locks (fun q : Loc × Nat => q.fst == lk) hpOld hq
                      rw [hany] at htrue
                      cases htrue
                    have hls : lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]) p.fst = lastSync c.trace p.fst :=
                      lastSync_append_singleton_false c.trace _ p.fst (syncB_acq_ne lk p.fst _ rfl hne)
                    have hdp := hold.2.1 p hpOld
                    cases hdp with
                    | intro acq hacq =>
                      exact ⟨acq, by rw [hls]; exact hacq⟩
                · constructor
                  · intro lk'' t' acq hlast hsyn htid
                    cases hbeq : (lk'' == lk) with
                    | true =>
                      have hlk : lk'' = lk := Nat.eq_of_beq_eq_true hbeq
                      subst lk''
                      rw [hlastNew] at hlast
                      injection hlast with heq
                      have htid' : t = t' := by
                        rw [← heq] at htid
                        exact htid
                      rw [← htid']
                      exact List.Mem.head c.locks
                    | false =>
                      have hlk : lk'' ≠ lk := ne_of_beq_false hbeq
                      have hsbFalse : syncB (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread) lk'' = false :=
                        syncB_acq_ne lk lk'' _ rfl hlk
                      have hls := lastSync_append_singleton_false c.trace _ lk'' hsbFalse
                      rw [hls] at hlast
                      exact List.Mem.tail (lk, t) (hold.2.2.1 lk'' t' acq hlast hsyn htid)
                  · intro a ha b hb hfst
                    cases ha with
                    | head =>
                      cases hb with
                      | head => rfl
                      | tail _ hbOld =>
                        have hq : (b.fst == lk) = true := by
                          rw [← hfst]
                          exact LawfulBEq.rfl
                        have htrue := any_eq_true_of_mem c.locks (fun q : Loc × Nat => q.fst == lk) hbOld hq
                        rw [hany] at htrue
                        cases htrue
                    | tail _ haOld =>
                      cases hb with
                      | head =>
                        have hq : (a.fst == lk) = true := by
                          rw [hfst]
                          exact LawfulBEq.rfl
                        have htrue := any_eq_true_of_mem c.locks (fun q : Loc × Nat => q.fst == lk) haOld hq
                        rw [hany] at htrue
                        cases htrue
                      | tail _ hbOld =>
                        exact hold.2.2.2 a haOld b hbOld hfst
          · cases hstep
        | release lk =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hcontains : c.locks.contains (lk, t) = true := hcond
            have hlockmem : (lk, t) ∈ c.locks := mem_of_contains hcontains
            have hsbRel : syncB (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread) lk = true :=
              syncB_eq_true_of_rel _ lk rfl
            have hlastNew : lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) lk =
                some (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread) :=
              lastSync_append_singleton_true c.trace _ lk hsbRel
            have hlyRel : lockSyncs (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) lk =
                lockSyncs c.trace lk ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread] := by
              rw [lockSyncs_append_singleton]
              simp [hsbRel]
            have hmemRelNew : Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread ∈
                lockSyncs (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) lk := by
              rw [hlyRel]
              exact mem_append_right (l := lockSyncs c.trace lk) (List.Mem.head ([] : List Event))
            unfold lockOK at hlock ⊢
            intro l v aty g hmem
            cases g with
            | none => trivial
            | some lk' =>
              have hold := hlock l v aty (some lk') hmem
              have hDold := hold.2.1 (lk, t) hlockmem
              cases hDold with
              | intro acqOld hacqOld =>
                constructor
                · intro x hx hna hxloc
                  cases mem_append_elim hx with
                  | inl hxOld =>
                    have holdC := hold.1 x hxOld hna hxloc
                    cases hbeq : (lk' == lk) with
                    | true =>
                      have hlk : lk' = lk := Nat.eq_of_beq_eq_true hbeq
                      subst lk'
                      cases holdC with
                      | intro acq hA =>
                        have hdisjNew :
                            (∃ rel, rel ∈ lockSyncs (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) lk ∧
                                rel.tid = x.tid ∧ rel.sync = Sync.rel lk ∧ programBefore x rel = true)
                            ∨ (∃ acq', lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) lk = some acq' ∧
                                acq'.tid = x.tid ∧ acq'.sync = Sync.acq lk ∧ programBefore acq' x = true) := by
                          cases hA.2.2.2.2 with
                          | inl hrel =>
                            cases hrel with
                            | intro rel hr =>
                              apply Or.inl
                              exact ⟨rel, by rw [hlyRel]; exact mem_append_left hr.1, hr.2.1, hr.2.2.1, hr.2.2.2⟩
                          | inr hacq' =>
                            cases hacq' with
                            | intro acq' ha =>
                              have heqSome : some acq' = some acqOld := by
                                rw [← ha.1, hacqOld.1]
                              injection heqSome with heqacq
                              have hxtid0 : acqOld.tid = x.tid := by
                                rw [← heqacq]
                                exact ha.2.1
                              have hxtid : x.tid = t := by
                                rw [hacqOld.2.2] at hxtid0
                                exact hxtid0.symm
                              have hxpos0 := hpos x hxOld
                              have hxpos : x.pos < posOf c.trace t := by
                                rw [hxtid] at hxpos0
                                exact hxpos0
                              have hpoX : programBefore x (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread) = true := by
                                apply programBefore_of
                                · exact hxtid
                                · exact hxpos
                              apply Or.inl
                              exact ⟨Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread,
                                hmemRelNew, hxtid.symm, rfl, hpoX⟩
                        exact ⟨acq, by rw [hlyRel]; exact mem_append_left hA.1, hA.2.1, hA.2.2.1, hA.2.2.2.1, hdisjNew⟩
                    | false =>
                      have hlk : lk' ≠ lk := ne_of_beq_false hbeq
                      have hsbFalse : syncB (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread) lk' = false :=
                        syncB_rel_ne lk lk' _ rfl hlk
                      have hls : lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) lk' = lastSync c.trace lk' :=
                        lastSync_append_singleton_false c.trace _ lk' hsbFalse
                      have hly : lockSyncs (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) lk' = lockSyncs c.trace lk' := by
                        rw [lockSyncs_append_singleton]
                        simp [hsbFalse]
                      rw [hly, hls]
                      exact holdC
                  | inr hxNew =>
                    have hx := mem_singleton_iff hxNew
                    rw [hx] at hxloc
                    have hneLoc : l ≠ c.syncLoc :=
                      cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk', hmem⟩
                    exact absurd (Nat.eq_of_beq_eq_true hxloc).symm hneLoc
                · constructor
                  · intro p hp
                    have hspec := filter_mem (fun p : Loc × Nat => p != (lk, t)) c.locks hp
                    have hpOld : p ∈ c.locks := hspec.2
                    have hpne : p ≠ (lk, t) := by
                      intro heq
                      have hbad := hspec.1
                      rw [heq] at hbad
                      have hbne : (((lk, t) : Loc × Nat) != (lk, t)) = false := by
                        have hb : (((lk, t) : Loc × Nat) == (lk, t)) = true := LawfulBEq.rfl
                        show (!(((lk, t) : Loc × Nat) == (lk, t))) = false
                        rw [hb]
                        rfl
                      have hbad2 : (((lk, t) : Loc × Nat) != (lk, t)) = true := hbad
                      rw [hbne] at hbad2
                      cases hbad2
                    have hne : p.fst ≠ lk := by
                      intro heq
                      have hpeq : p = (lk, t) := hold.2.2.2 p hpOld (lk, t) hlockmem heq
                      exact hpne hpeq
                    have hls : lastSync (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]) p.fst = lastSync c.trace p.fst :=
                      lastSync_append_singleton_false c.trace _ p.fst (syncB_rel_ne lk p.fst _ rfl hne)
                    have hdp := hold.2.1 p hpOld
                    cases hdp with
                    | intro acq hacq =>
                      exact ⟨acq, by rw [hls]; exact hacq⟩
                  · constructor
                    · intro lk'' t' acq hlast hsyn htid
                      cases hbeq : (lk'' == lk) with
                      | true =>
                        have hlk : lk'' = lk := Nat.eq_of_beq_eq_true hbeq
                        subst lk''
                        rw [hlastNew] at hlast
                        injection hlast with heq
                        rw [← heq] at hsyn
                        cases hsyn
                      | false =>
                        have hlk : lk'' ≠ lk := ne_of_beq_false hbeq
                        have hsbFalse : syncB (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread) lk'' = false :=
                          syncB_rel_ne lk lk'' _ rfl hlk
                        have hls := lastSync_append_singleton_false c.trace _ lk'' hsbFalse
                        rw [hls] at hlast
                        have hmemOld := hold.2.2.1 lk'' t' acq hlast hsyn htid
                        have hpne : (lk'', t') ≠ (lk, t) := by
                          intro heq
                          have hfst : lk'' = lk := congrArg Prod.fst heq
                          exact hlk hfst
                        have hbne : (((lk'', t') : Loc × Nat) != (lk, t)) = true := by
                          have hb : (((lk'', t') : Loc × Nat) == (lk, t)) = false := by
                            cases hbb : (((lk'', t') : Loc × Nat) == (lk, t)) with
                            | true =>
                              have he := LawfulBEq.eq_of_beq hbb
                              exact absurd he hpne
                            | false => rfl
                          show (!(((lk'', t') : Loc × Nat) == (lk, t))) = true
                          rw [hb]
                          rfl
                        exact filter_mem_of (fun p : Loc × Nat => p != (lk, t)) c.locks hmemOld hbne
                    · intro a ha b hb hfst
                      have haOld := mem_of_filter (fun p : Loc × Nat => p != (lk, t)) c.locks ha
                      have hbOld := mem_of_filter (fun p : Loc × Nat => p != (lk, t)) c.locks hb
                      exact hold.2.2.2 a haOld b hbOld hfst
          · cases hstep
        | spawn e1 e2 =>
          simp [stepFn, hth] at hstep
          cases hstep
          simp only [emitEv]
          have hlock1 : lockOK c.cells (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.spawn_to c.next) Domain.thread]) c.locks := by
            apply lockOK_append_nonsync c.cells c.trace c.locks
              (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.spawn_to c.next) Domain.thread)
              hlock
            · intro lk; unfold syncB; rfl
            · intro l v aty lk hmem hna hloc
              have hneLoc : l ≠ c.syncLoc :=
                cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk, hmem⟩
              exact absurd (Nat.eq_of_beq_eq_true hloc).symm hneLoc
          apply lockOK_append_nonsync c.cells
            (c.trace ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.spawn_to c.next) Domain.thread])
            c.locks
            (Event.mk c.next 0 c.syncLoc AccessKind.read false (Sync.spawn_from t) Domain.thread)
            hlock1
          · intro lk; unfold syncB; rfl
          · intro l v aty lk hmem hna hloc
            have hneLoc : l ≠ c.syncLoc :=
              cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk, hmem⟩
            exact absurd (Nat.eq_of_beq_eq_true hloc).symm hneLoc
        | join =>
          simp [stepFn, hth] at hstep
          cases hfd : findDoneChild ((t, Op.join :: ops) :: rest) t with
          | none => simp [hfd] at hstep
          | some p =>
            cases p with
            | mk ct threads' =>
              simp [hfd] at hstep
              cases hstep
              simp only [emitEv]
              have hlock1 : lockOK c.cells (c.trace ++ [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread]) c.locks := by
                apply lockOK_append_nonsync c.cells c.trace c.locks
                  (Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread)
                  hlock
                · intro lk; unfold syncB; rfl
                · intro l v aty lk hmem hna hloc
                  have hneLoc : l ≠ c.syncLoc :=
                    cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk, hmem⟩
                  exact absurd (Nat.eq_of_beq_eq_true hloc).symm hneLoc
              have hassoc : (c.trace ++ [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread])
                  ++ [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.join_from ct) Domain.thread]
                  = c.trace ++ [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread,
                                Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.join_from ct) Domain.thread] := by
                rw [List.append_assoc]
                rfl
              rw [← hassoc]
              apply lockOK_append_nonsync c.cells
                (c.trace ++ [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread])
                c.locks
                (Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.join_from ct) Domain.thread)
                hlock1
              · intro lk; unfold syncB; rfl
              · intro l v aty lk hmem hna hloc
                have hneLoc : l ≠ c.syncLoc :=
                  cellLoc_ne_syncLoc c.cells c.syncLoc l hnosync ⟨v, aty, some lk, hmem⟩
                exact absurd (Nat.eq_of_beq_eq_true hloc).symm hneLoc

theorem atomicPair_symm {a b : Event} (h : atomicPair a b = true) : atomicPair b a = true := by
  unfold atomicPair at h ⊢
  simp [Bool.and_eq_true] at h
  simp [h.2, h.1]

theorem atomicPair_of_eq_or_true {a b : Event} (hatom : a.atomic = b.atomic)
    (htrue : a.atomic = true ∨ b.atomic = true) : atomicPair a b = true := by
  unfold atomicPair
  cases htrue with
  | inl ha =>
    have hb : b.atomic = true := by rw [← hatom, ha]
    rw [ha, hb]
    rfl
  | inr hb =>
    have ha : a.atomic = true := by rw [hatom, hb]
    rw [ha, hb]
    rfl

theorem hbStepC_eq_hbStep (a b : Event) : hbStepC a b = hbStep a b := rfl

theorem hbStep_of_programBefore {a b : Event} (h : programBefore a b = true) :
    hbStep a b = true := by
  unfold hbStep
  rw [h]
  rfl

theorem hbStep_of_syncEdge {a b : Event} (h : syncEdge a b = true) :
    hbStep a b = true := by
  unfold hbStep
  rw [h]
  simp

theorem hbFuel_of_step_mem (fuel : Nat) (es : List Event) (a c b : Event)
    (hstep : hbStep a c = true) (hc : c ∈ es)
    (hrec : hbFuel fuel es c b = true) :
    hbFuel (fuel + 1) es a b = true := by
  unfold hbFuel
  cases hsb : hbStep a b with
  | true => rfl
  | false =>
    simp only [hsb, Bool.false_or]
    apply any_eq_true.mpr
    exact ⟨c, hc, by simp [hstep, hrec]⟩

theorem hbFuel_le (f g : Nat) (es : List Event) (a b : Event)
    (hfg : f ≤ g) (h : hbFuel f es a b = true) : hbFuel g es a b = true := by
  induction f generalizing g a b with
  | zero => simp [hbFuel] at h
  | succ f ih =>
    cases g with
    | zero => cases hfg
    | succ g =>
      have hfg' : f ≤ g := Nat.le_of_succ_le_succ hfg
      unfold hbFuel at h ⊢
      cases hsb : hbStep a b with
      | true => simp [hsb]
      | false =>
        simp only [hsb, Bool.false_or] at h ⊢
        cases any_eq_true.mp h with
        | intro c rest =>
          cases rest with
          | intro hmem hc =>
            simp only [Bool.and_eq_true] at hc
            have hrec := ih g c b hfg' hc.2
            apply any_eq_true.mpr
            exact ⟨c, hmem, by simp [hc.1, hrec]⟩

theorem hbFuel_mono (f g : Nat) (es es' : List Event) (a b : Event)
    (hsub : ∀ x, x ∈ es → x ∈ es')
    (hfg : f ≤ g) (h : hbFuel f es a b = true) : hbFuel g es' a b = true := by
  induction f generalizing g es es' a b with
  | zero => simp [hbFuel] at h
  | succ f ih =>
    cases g with
    | zero => cases hfg
    | succ g =>
      have hfg' : f ≤ g := Nat.le_of_succ_le_succ hfg
      unfold hbFuel at h ⊢
      cases hsb : hbStep a b with
      | true => simp [hsb]
      | false =>
        simp only [hsb, Bool.false_or] at h ⊢
        cases any_eq_true.mp h with
        | intro c rest =>
          cases rest with
          | intro hmem hc =>
            simp only [Bool.and_eq_true] at hc
            have hrec := ih g es es' c b hsub hfg' hc.2
            apply any_eq_true.mpr
            exact ⟨c, hsub c hmem, by simp [hc.1, hrec]⟩

theorem hb_mono_append (es extra : List Event) (a b : Event)
    (h : hb es a b = true) : hb (es ++ extra) a b = true := by
  unfold hb at h ⊢
  rw [List.length_append]
  apply hbFuel_mono (List.length es + 1)
    (List.length es + List.length extra + 1) es (es ++ extra) a b
  · intro x hx
    exact mem_append_left hx
  · exact Nat.add_le_add_right
      (Nat.le_add_right (List.length es) (List.length extra)) 1
  · exact h

theorem length_ge_two_of_two_ne_mem {α : Type} {l : List α} {x y : α}
    (hx : x ∈ l) (hy : y ∈ l) (hne : x ≠ y) : 2 ≤ l.length := by
  cases l with
  | nil => cases hx
  | cons a rest =>
    cases rest with
    | nil =>
      cases hx with
      | head =>
        cases hy with
        | head => exact absurd rfl hne
        | tail _ h => cases h
      | tail _ h => cases h
    | cons b rest2 =>
      exact Nat.le_add_left 2 rest2.length

theorem hb_of_three (es : List Event) (a x y b : Event)
    (hax : hbStep a x = true) (hxy : hbStep x y = true) (hyb : hbStep y b = true)
    (hx : x ∈ es) (hy : y ∈ es) (hlen : 3 ≤ es.length + 1) :
    hb es a b = true := by
  have h1 : hbFuel 1 es y b = true := by
    unfold hbFuel
    simp [hyb]
  have h2 : hbFuel 2 es x b = true := hbFuel_of_step_mem 1 es x y b hxy hy h1
  have h3 : hbFuel 3 es a b = true := hbFuel_of_step_mem 2 es a x b hax hx h2
  unfold hb
  exact hbFuel_le 3 (es.length + 1) es a b hlen h3

theorem new_guarded_trace (cells : List (Loc × Nat × Bool × Option Loc))
    (locks : List (Loc × Nat)) (es : List Event) (e b : Event) (lk : Loc)
    (hpos : ∀ x, x ∈ es → x.pos < posOf es x.tid)
    (hepos : e.pos = posOf es e.tid)
    (hb_old : b ∈ es)
    (hmode : modeConsistent cells (es ++ [e]))
    (hlock : lockOK cells (es ++ [e]) locks)
    (hguard : cellGuard cells e.loc = some lk)
    (he_atomic : e.atomic = false)
    (hconf : conflict e b = true) :
    atomicPair e b = true ∨ hb (es ++ [e]) e b = true ∨ hb (es ++ [e]) b e = true := by
  have hc := hconf
  unfold conflict at hc
  simp [Bool.and_eq_true] at hc
  have hloc : e.loc = b.loc := hc.1.1
  have htidne : ¬(e.tid = b.tid) := hc.2
  have he_mem : e ∈ es ++ [e] := mem_append_right (l := es) (List.Mem.head ([] : List Event))
  have hb_mem : b ∈ es ++ [e] := mem_append_left hb_old
  have hmode_e := hmode e he_mem
  have hmode_b := hmode b hb_mem
  have hb_atomic : b.atomic = false := by
    rw [hmode_b, ← hloc]
    rw [← hmode_e, he_atomic]
  have hnotatom_b : ¬b.atomic := by
    intro hbt
    rw [hb_atomic] at hbt
    cases hbt
  have hnotatom_e : ¬e.atomic := by
    intro het
    rw [he_atomic] at het
    cases het
  have hcell := cellGuard_mem cells e.loc hguard
  cases hcell with
  | intro v hv =>
    cases hv with
    | intro aty hmemCell =>
      have hord_e := hlock e.loc v aty (some lk) hmemCell
      have hC := hord_e.1
      have hE := hord_e.2.2.1
      have hCe := hC e he_mem hnotatom_e (LawfulBEq.rfl)
      cases hCe with
      | intro acq_e hA =>
        have hmemAcq_e : acq_e ∈ lockSyncs (es ++ [e]) lk := hA.1
        have htidAcq_e : acq_e.tid = e.tid := hA.2.1
        have hsyncAcq_e : acq_e.sync = Sync.acq lk := hA.2.2.1
        have hpoAcq_e : programBefore acq_e e = true := hA.2.2.2.1
        have hlastExists :
            ∃ acq', lastSync (es ++ [e]) lk = some acq' ∧ acq'.tid = e.tid ∧
              acq'.sync = Sync.acq lk ∧ programBefore acq' e = true := by
          cases hA.2.2.2.2 with
          | inr hacq' => exact hacq'
          | inl hrel =>
            cases hrel with
            | intro rel hr =>
              have hrelMemEs := (lockSyncs_mem_iff (es ++ [e]) lk rel).1 hr.1 |>.1
              cases mem_append_elim hrelMemEs with
              | inl hrelOld =>
                have hpb := hr.2.2.2
                have hpb' := (programBefore_true_iff e rel).1 hpb
                have htid_rel : e.tid = rel.tid := hpb'.1
                have hpos_lt : e.pos < rel.pos := hpb'.2
                have hpos_rel := hpos rel hrelOld
                rw [← htid_rel] at hpos_rel
                have hrelpos : rel.pos < e.pos := by
                  rw [← hepos] at hpos_rel
                  exact hpos_rel
                have hcontra : False := Nat.lt_irrefl e.pos (Nat.lt_trans hpos_lt hrelpos)
                cases hcontra
              | inr hrelE =>
                have hreq := mem_singleton_iff hrelE
                have hpb := hr.2.2.2
                have hpb' := (programBefore_true_iff e rel).1 hpb
                rw [hreq] at hpb'
                have hcontra : False := Nat.lt_irrefl e.pos hpb'.2
                cases hcontra
        have hlocB : (b.loc == e.loc) = true := by
          rw [← hloc]
          exact LawfulBEq.rfl
        have hCb := hC b hb_mem hnotatom_b hlocB
        cases hCb with
        | intro acq_b hB =>
          have hdisj_b := hB.2.2.2.2
          cases hdisj_b with
          | inl hrel_b =>
            cases hrel_b with
            | intro rel_b hr =>
              have hmemRel := hr.1
              have htidRel := hr.2.1
              have hsyncRel := hr.2.2.1
              have hpo_b_rel := hr.2.2.2
              have hmemRelEs : rel_b ∈ es ++ [e] :=
                (lockSyncs_mem_iff (es ++ [e]) lk rel_b).1 hmemRel |>.1
              have hmemAcqEs : acq_e ∈ es ++ [e] :=
                (lockSyncs_mem_iff (es ++ [e]) lk acq_e).1 hmemAcq_e |>.1
              have hneSync : rel_b ≠ acq_e := by
                intro heq
                rw [heq] at hsyncRel
                have hbad : Sync.rel lk = Sync.acq lk := by
                  rw [← hsyncRel, hsyncAcq_e]
                cases hbad
              have hlen : 3 ≤ (es ++ [e]).length + 1 := by
                have h2 : 2 ≤ (es ++ [e]).length :=
                  length_ge_two_of_two_ne_mem hmemRelEs hmemAcqEs hneSync
                exact Nat.succ_le_succ h2
              have hstep1 : hbStep b rel_b = true := hbStep_of_programBefore hpo_b_rel
              have hstep2 : hbStep rel_b acq_e = true :=
                hbStep_of_syncEdge (syncEdge_of_rel_acq rel_b acq_e lk hsyncRel hsyncAcq_e)
              have hstep3 : hbStep acq_e e = true := hbStep_of_programBefore hpoAcq_e
              exact Or.inr (Or.inr (hb_of_three (es ++ [e]) b rel_b acq_e e
                hstep1 hstep2 hstep3 hmemRelEs hmemAcqEs hlen))
          | inr hacq_b =>
            cases hacq_b with
            | intro acq_b' hbA =>
              cases hlastExists with
              | intro acq_e' heA =>
                have hsame : some acq_b' = some acq_e' := by
                  rw [← hbA.1, heA.1]
                injection hsame with heqAB
                have htid_eq : b.tid = e.tid := by
                  rw [← hbA.2.1]
                  rw [heqAB]
                  exact heA.2.1
                exact absurd htid_eq.symm htidne

theorem traceInv_append_atomic (cells : List (Loc × Nat × Bool × Option Loc))
    (es : List Event) (e : Event)
    (htr : traceInv es)
    (hmode : modeConsistent cells (es ++ [e]))
    (heatom : e.atomic = true) :
    traceInv (es ++ [e]) := by
  intro a ha b hb hconf
  cases mem_append_elim ha with
  | inl haOld =>
    cases mem_append_elim hb with
    | inl hbOld =>
      have hold := htr a haOld b hbOld hconf
      cases hold with
      | inl hp => exact Or.inl hp
      | inr hrest =>
        cases hrest with
        | inl h => exact Or.inr (Or.inl (hb_mono_append es [e] a b h))
        | inr h => exact Or.inr (Or.inr (hb_mono_append es [e] b a h))
    | inr hbNew =>
      have hbEq := mem_singleton_iff hbNew
      have hc := hconf
      unfold conflict at hc
      simp [Bool.and_eq_true] at hc
      have hloc : a.loc = b.loc := hc.1.1
      have haMode := hmode a (mem_append_left haOld)
      have hbMode := hmode b (mem_append_right (l := es) hbNew)
      have hatom : a.atomic = b.atomic := by
        rw [haMode, hbMode, hloc]
      have hbTrue : b.atomic = true := by
        rw [hbEq]
        exact heatom
      exact Or.inl (atomicPair_of_eq_or_true hatom (Or.inr hbTrue))
  | inr haNew =>
    have haEq := mem_singleton_iff haNew
    cases mem_append_elim hb with
    | inl hbOld =>
      have hc := hconf
      unfold conflict at hc
      simp [Bool.and_eq_true] at hc
      have hloc : a.loc = b.loc := hc.1.1
      have haMode := hmode a (mem_append_right (l := es) haNew)
      have hbMode := hmode b (mem_append_left hbOld)
      have hatom : a.atomic = b.atomic := by
        rw [haMode, hbMode, hloc]
      have haTrue : a.atomic = true := by
        rw [haEq]
        exact heatom
      exact Or.inl (atomicPair_of_eq_or_true hatom (Or.inl haTrue))
    | inr hbNew =>
      have hbEq := mem_singleton_iff hbNew
      have hc := hconf
      unfold conflict at hc
      simp [Bool.and_eq_true] at hc
      have haMode := hmode a (mem_append_right (l := es) haNew)
      have hbMode := hmode b (mem_append_right (l := es) hbNew)
      have hatom : a.atomic = b.atomic := by
        have hloc : a.loc = b.loc := hc.1.1
        rw [haMode, hbMode, hloc]
      have haTrue : a.atomic = true := by
        rw [haEq]
        exact heatom
      exact Or.inl (atomicPair_of_eq_or_true hatom (Or.inl haTrue))

theorem traceInv_append_guarded (cells : List (Loc × Nat × Bool × Option Loc))
    (locks : List (Loc × Nat)) (es : List Event) (e : Event) (lk : Loc)
    (htr : traceInv es)
    (hpos : ∀ x, x ∈ es → x.pos < posOf es x.tid)
    (hepos : e.pos = posOf es e.tid)
    (hmode : modeConsistent cells (es ++ [e]))
    (hlock : lockOK cells (es ++ [e]) locks)
    (hguard : cellGuard cells e.loc = some lk)
    (heatom : e.atomic = false) :
    traceInv (es ++ [e]) := by
  intro a ha b hb hconf
  cases mem_append_elim ha with
  | inl haOld =>
    cases mem_append_elim hb with
    | inl hbOld =>
      have hold := htr a haOld b hbOld hconf
      cases hold with
      | inl hp => exact Or.inl hp
      | inr hrest =>
        cases hrest with
        | inl h => exact Or.inr (Or.inl (hb_mono_append es [e] a b h))
        | inr h => exact Or.inr (Or.inr (hb_mono_append es [e] b a h))
    | inr hbNew =>
      have hbEq := mem_singleton_iff hbNew
      rw [hbEq]
      have hconfEA : conflict e a = true := by
        rw [hbEq] at hconf
        exact conflict_symm hconf
      have hnew := new_guarded_trace cells locks es e a lk hpos hepos haOld hmode hlock hguard heatom hconfEA
      cases hnew with
      | inl hp => exact Or.inl (atomicPair_symm hp)
      | inr hrest =>
        cases hrest with
        | inl hEA => exact Or.inr (Or.inr hEA)
        | inr hAE => exact Or.inr (Or.inl hAE)
  | inr haNew =>
    have haEq := mem_singleton_iff haNew
    rw [haEq]
    cases mem_append_elim hb with
    | inl hbOld =>
      have hconfEB : conflict e b = true := by
        rw [haEq] at hconf
        exact hconf
      have hnew := new_guarded_trace cells locks es e b lk hpos hepos hbOld hmode hlock hguard heatom hconfEB
      cases hnew with
      | inl hp => exact Or.inl hp
      | inr hrest => exact Or.inr hrest
    | inr hbNew =>
      have hbEq := mem_singleton_iff hbNew
      have hc := hconf
      unfold conflict at hc
      simp [Bool.and_eq_true] at hc
      rw [haEq, hbEq] at hc
      exact absurd rfl hc.2

theorem traceInv_append_sync (es extra : List Event) (sl : Loc)
    (htr : traceInv es)
    (hreadsOld : ∀ e, e ∈ es → (e.loc == sl) = true → ¬isWrite e)
    (hnewLocRead : ∀ e, e ∈ extra → ((e.loc == sl) = true) ∧ ¬isWrite e) :
    traceInv (es ++ extra) := by
  intro a ha b hb hconf
  cases mem_append_elim ha with
  | inl haOld =>
    cases mem_append_elim hb with
    | inl hbOld =>
      have hold := htr a haOld b hbOld hconf
      cases hold with
      | inl hp => exact Or.inl hp
      | inr hrest =>
        cases hrest with
        | inl h => exact Or.inr (Or.inl (hb_mono_append es extra a b h))
        | inr h => exact Or.inr (Or.inr (hb_mono_append es extra b a h))
    | inr hbNew =>
      have hc := hconf
      unfold conflict at hc
      simp [Bool.and_eq_true] at hc
      have hloc : a.loc = b.loc := hc.1.1
      have hw := hc.1.2
      have hbnew := hnewLocRead b hbNew
      have hbloc : (b.loc == sl) = true := hbnew.1
      have hbread : ¬isWrite b := hbnew.2
      have haloc : (a.loc == sl) = true := by
        rw [hloc]
        exact hbloc
      have haread : ¬isWrite a := hreadsOld a haOld haloc
      cases haW : isWrite a <;> cases hbW : isWrite b <;> simp_all
  | inr haNew =>
    cases mem_append_elim hb with
    | inl hbOld =>
      have hc := hconf
      unfold conflict at hc
      simp [Bool.and_eq_true] at hc
      have hloc : a.loc = b.loc := hc.1.1
      have hw := hc.1.2
      have hanew := hnewLocRead a haNew
      have haloc : (a.loc == sl) = true := hanew.1
      have haread : ¬isWrite a := hanew.2
      have hbloc : (b.loc == sl) = true := by
        rw [← hloc]
        exact haloc
      have hbread : ¬isWrite b := hreadsOld b hbOld hbloc
      cases haW : isWrite a <;> cases hbW : isWrite b <;> simp_all
    | inr hbNew =>
      have hc := hconf
      unfold conflict at hc
      simp [Bool.and_eq_true] at hc
      have hw := hc.1.2
      have hanew := hnewLocRead a haNew
      have hbnew := hnewLocRead b hbNew
      have haread : ¬isWrite a := hanew.2
      have hbread : ¬isWrite b := hbnew.2
      cases haW : isWrite a <;> cases hbW : isWrite b <;> simp_all

theorem traceInv_step (c c' : Cfg) :
    inv c → stepFn c = some c' → traceInv c'.trace := by
  intro hinv hstep
  have hok := hinv.1
  have htr := hinv.2.1
  have hmodeOld := hinv.2.2.1
  have hlockOld := hinv.2.2.2.1
  have hreads := hinv.2.2.2.2.1
  have hpos := hinv.2.2.2.2.2
  have hmodeNew := modeConsistent_step c c' hmodeOld hok hstep
  have hlockNew := lockOK_step c c' hlockOld hok hpos hstep
  cases hth : c.threads with
  | nil => simp [stepFn, hth] at hstep
  | cons thead rest =>
    cases thead with
    | mk t prog =>
      cases prog with
      | nil =>
        simp [stepFn, hth] at hstep
        cases hstep
        exact htr
      | cons op ops =>
        cases op with
        | read l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            have hm := hmodeNew
            simp only [emitEv] at hm
            apply traceInv_append_atomic c.cells c.trace
              (Event.mk t (posOf c.trace t) l AccessKind.read true Sync.none Domain.thread) htr hm rfl
          · cases hstep
        | rmw l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hca : cellAt c.cells l with
            | none => simp [hca] at hstep
            | some p =>
              cases p with
              | mk val p2 =>
                cases p2 with
                | mk aty g =>
                  simp [hca] at hstep
                  cases hstep
                  simp only [emitEv]
                  have hm := hmodeNew
                  simp only [emitEv] at hm
                  apply traceInv_append_atomic ((l, val + v, aty, g) :: c.cells.filter (fun r => r.fst != l)) c.trace
                    (Event.mk t (posOf c.trace t) l AccessKind.write true Sync.none Domain.thread) htr hm rfl
          · cases hstep
        | guarded_write lk l v =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hc := hcond
            simp [Bool.and_eq_true] at hc
            have hguard : cellGuard c.cells l = some lk := optionLoc_beq_eq _ _ hc.2
            have hm := hmodeNew
            simp only [emitEv] at hm
            have hl := hlockNew
            simp only [emitEv] at hl
            apply traceInv_append_guarded c.cells c.locks c.trace
              (Event.mk t (posOf c.trace t) l AccessKind.write false Sync.none Domain.thread) lk htr hpos rfl hm hl hguard rfl
          · cases hstep
        | guarded_read lk l =>
          simp [stepFn, hth] at hstep
          split at hstep
          · rename_i hcond
            cases hstep
            simp only [emitEv]
            have hc := hcond
            simp [Bool.and_eq_true] at hc
            have hguard : cellGuard c.cells l = some lk := optionLoc_beq_eq _ _ hc.2
            have hm := hmodeNew
            simp only [emitEv] at hm
            have hl := hlockNew
            simp only [emitEv] at hl
            apply traceInv_append_guarded c.cells c.locks c.trace
              (Event.mk t (posOf c.trace t) l AccessKind.read false Sync.none Domain.thread) lk htr hpos rfl hm hl hguard rfl
          · cases hstep
        | withLock lk body =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            apply traceInv_append_sync c.trace
              [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.acq lk) Domain.thread]
              c.syncLoc htr hreads
            intro e he
            have hx := mem_singleton_iff he
            rw [hx]
            exact ⟨LawfulBEq.rfl, by simp [isWrite]⟩
          · cases hstep
        | release lk =>
          simp [stepFn, hth] at hstep
          split at hstep
          · cases hstep
            simp only [emitEv]
            apply traceInv_append_sync c.trace
              [Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.rel lk) Domain.thread]
              c.syncLoc htr hreads
            intro e he
            have hx := mem_singleton_iff he
            rw [hx]
            exact ⟨LawfulBEq.rfl, by simp [isWrite]⟩
          · cases hstep
        | spawn e1 e2 =>
          simp [stepFn, hth] at hstep
          cases hstep
          simp only [emitEv]
          rw [List.append_assoc]
          apply traceInv_append_sync c.trace
            ([Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.spawn_to c.next) Domain.thread] ++
             [Event.mk c.next 0 c.syncLoc AccessKind.read false (Sync.spawn_from t) Domain.thread])
            c.syncLoc htr hreads
          intro e he
          cases mem_append_elim he with
          | inl h1 =>
            have hx := mem_singleton_iff h1
            rw [hx]
            exact ⟨LawfulBEq.rfl, by simp [isWrite]⟩
          | inr h2 =>
            have hx := mem_singleton_iff h2
            rw [hx]
            exact ⟨LawfulBEq.rfl, by simp [isWrite]⟩
        | join =>
          simp [stepFn, hth] at hstep
          cases hfd : findDoneChild ((t, Op.join :: ops) :: rest) t with
          | none => simp [hfd] at hstep
          | some p =>
            cases p with
            | mk ct threads' =>
              simp [hfd] at hstep
              cases hstep
              simp only [emitEv]
              apply traceInv_append_sync c.trace
                [Event.mk ct (posOf c.trace ct) c.syncLoc AccessKind.read false (Sync.join_to ct) Domain.thread,
                 Event.mk t (posOf c.trace t) c.syncLoc AccessKind.read false (Sync.join_from ct) Domain.thread]
                c.syncLoc htr hreads
              intro e he
              cases mem_pair_elim he with
              | inl hx =>
                rw [hx]
                exact ⟨LawfulBEq.rfl, by simp [isWrite]⟩
              | inr hx =>
                rw [hx]
                exact ⟨LawfulBEq.rfl, by simp [isWrite]⟩

theorem inv_preserved (c c' : Cfg) :
    inv c → stepFn c = some c' → inv c' := by
  intro hinv hstep
  have hok := hinv.1
  have hmode := hinv.2.2.1
  have hlock := hinv.2.2.2.1
  have hreads := hinv.2.2.2.2.1
  have hpos := hinv.2.2.2.2.2
  exact ⟨type_preservation c c' hok hstep,
    traceInv_step c c' hinv hstep,
    modeConsistent_step c c' hmode hok hstep,
    lockOK_step c c' hlock hok hpos hstep,
    syncLocReads_step c c' hreads hok hstep,
    posOK_step c c' hpos hstep⟩


/-- [S5-2 / H-LS-3] The CoreLang invariant entails the T4e race-free trace
    property (UB-5): every conflicting pair is double-atomic or
    happens-before ordered, so the emitted trace machine has no `Race`. -/
theorem inv_no_race (c : Cfg) (h : inv c) :
    ¬ Race { events := c.trace } := by
  apply no_race_if_ordered
  intro a b ha hb hconf
  exact h.2.1 a ha b hb hconf

/-- [S5-2] Invariant preservation over multi-step reduction (`Steps`). -/
theorem steps_inv (c c' : Cfg) (hs : Steps c c') :
    inv c → inv c' := by
  induction hs with
  | refl => intro hi; exact hi
  | prep hstep htail ih =>
    intro hi
    exact ih (inv_preserved _ _ hi hstep)

/-- [S5-2 / H-LS-3 Protocol→Enforced] The thread-domain data-race-freedom
    theorem: every well-typed CoreLang execution (R6/R8 typing discipline,
    `inv c`) reaches only race-free traces under the T4e event/interleaving
    model (`Race` = UB-5 on the emitted trace). -/
theorem well_typed_trace_race_free (c c' : Cfg) (hs : Steps c c') (hi : inv c) :
    ¬ Race { events := c'.trace } :=
  inv_no_race c' (steps_inv c c' hs hi)

/-- [S5-2] Executable detector corollary: a well-typed current trace has
    `raceB = false`. -/
theorem raceB_false_of_inv (c : Cfg) (h : inv c) :
    raceB { events := c.trace } = false := by
  cases hbval : raceB { events := c.trace } with
  | false => rfl
  | true =>
    have hrace : Race { events := c.trace } := (raceB_iff_race _).1 hbval
    exact absurd hrace (inv_no_race c h)

/-- [S5-2] Executable detector corollary over multi-step execution. -/
theorem steps_raceB_false (c c' : Cfg) (hs : Steps c c') (hi : inv c) :
    raceB { events := c'.trace } = false :=
  raceB_false_of_inv c' (steps_inv c c' hs hi)

end CoreLang
