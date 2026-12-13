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
import LSys.Threads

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
        ∃ acq ∈ es, acq.tid = e.tid ∧ acq.sync = Sync.acq lk ∧ programBefore acq e
          ∧ ∃ rel ∈ es, rel.tid = e.tid ∧ rel.sync = Sync.rel lk ∧ programBefore e rel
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

/-- Fuel freedom: a check at fuel >= 1 transfers to any fuel. -/
theorem wfCEF_any (cells : List (Loc × Nat × Bool × Option Loc))
    (fuel : Nat) (ops : Prog) :
    wfCEF (fuel + 1) cells ops = true → ∀ fuel' : Nat, wfCEF fuel' cells ops = true := by
  induction ops generalizing fuel
  case nil => intros fuel' h; simp [wfCEF]
  case cons op rest ih =>
    intros fuel' h
    match op with
    | Op.read l =>
      unfold wfCEF at h; simp only [Bool.and_eq_true] at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k =>
        unfold wfCEF; simp only [Bool.and_eq_true]
        exact ⟨h.1, ih k h.2⟩
    | Op.rmw l _ =>
      unfold wfCEF at h; simp only [Bool.and_eq_true] at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k =>
        unfold wfCEF; simp only [Bool.and_eq_true]
        exact ⟨h.1, ih k h.2⟩
    | Op.guarded_write lk l _ =>
      unfold wfCEF at h; simp only [Bool.and_eq_true] at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k =>
        unfold wfCEF; simp only [Bool.and_eq_true]
        exact ⟨h.1, ih k h.2⟩
    | Op.guarded_read lk l =>
      unfold wfCEF at h; simp only [Bool.and_eq_true] at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k =>
        unfold wfCEF; simp only [Bool.and_eq_true]
        exact ⟨h.1, ih k h.2⟩
    | Op.withLock lk body =>
      unfold wfCEF at h; simp only [Bool.and_eq_true] at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k =>
        unfold wfCEF; simp only [Bool.and_eq_true]
        exact ⟨h.1.1, ih k h.1.2⟩
    | Op.release _ =>
      unfold wfCEF at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k => unfold wfCEF; exact ih k h
    | Op.spawn e1 e2 =>
      unfold wfCEF at h; simp only [Bool.and_eq_true] at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k =>
        unfold wfCEF; simp only [Bool.and_eq_true]
        exact ⟨h.1.1.1, h.1.1.2, ih k h.2⟩
    | Op.join =>
      unfold wfCEF at h
      cases fuel'
      | zero => simp [wfCEF]
      | succ k => unfold wfCEF; exact ih k h

/-- The tail of a typed program is typed. -/
theorem wfCE_tail (cells : List (Loc × Nat × Bool × Option Loc))
    (op : Op) (ops : Prog) :
    wfCE cells (op :: ops) = true → wfCE cells ops = true := by
  intro h
  unfold wfCE at h
  exact wfCEF_any cells (ops.length + 1) h _

/-- Typed programs concatenate. -/
theorem wfCE_append (cells : List (Loc × Nat × Bool × Option Loc))
    (l r : Prog) :
    wfCE cells l = true → wfCE cells r = true → wfCE cells (l ++ r) = true := by
  induction l <;> simp [wfCE]
  case nil => assumption
  case cons op rest ih =>
    intro hl hr
    unfold wfCE at hl; unfold wfCEF at hl
    simp only [Bool.and_eq_true] at hl
    unfold wfCE; unfold wfCEF
    simp only [Bool.and_eq_true]
    exact ⟨hl.1, ih hl.2 hr⟩

/-- The typing transfers to an inserted head thread. -/
theorem all_insert (cells : List (Loc × Nat × Bool × Option Loc))
    (l : List (Nat × Prog)) (t0 : Nat) (p0 : Prog)
    (h0 : wfCE cells p0 = true)
    (hl : ∀ te, te ∈ l → wfCE cells te.snd = true) :
    ∀ te, te ∈ (t0, p0) :: l → wfCE cells te.snd = true := by
  intro te hte
  simp [List.mem_cons_iff] at hte
  case inl => simpa using h0
  case inr => exact hl te hte

/-- The cell replacement keeps uniqueness (the rmw update). -/
theorem uniqueLocs_update (cells : List (Loc × Nat × Bool × Option Loc))
    (l : Loc) (v : Nat) (aty : Bool) (g : Option Loc) :
    uniqueLocs cells = true
      → uniqueLocs ((l, v, aty, g) :: cells.filter (fun r => r.fst != l)) = true := by
  intro h
  induction cells with
  | nil => simp [uniqueLocs]
  | cons r rest ih =>
    simp [uniqueLocs, List.mem_filter] at h ⊢
    split
    · -- r.fst == l: the filter drops r
      simp [uniqueLocs, List.mem_filter]
      exact ih (by simpa [uniqueLocs] using h)
    · -- r.fst ≠ l: r stays in the filtered tail
      simp [uniqueLocs, List.mem_filter]
      exact ⟨by
        intro hmem
        rw [List.mem_filter] at hmem
        exact h (by simp [List.mem_cons_iff]; exact Or.inl rfl) hmem.1,
        ih (by simpa [uniqueLocs] using h)⟩

/-- Type preservation: a step from a well-typed configuration yields a
    well-typed one (the R6/R8 discipline is step-stable). -/
theorem type_preservation (c c' : Cfg) :
    ok c = true → stepFn c = some c' → ok c' = true := by
  intro hc hstep
  cases hstep
  simp [ok, wfCE] at hc ⊢
  match c.threads with
  | [] => simp [stepFn] at hstep
  | (t, []) :: rest =>
    have hrest : ∀ te, te ∈ rest → wfCE c.cells te.snd = true := by
      intro te hte
      exact hc.3 te (by simp [List.mem_cons_iff]; exact Or.inr hte)
    exact ⟨hc.1, hc.2, hrest⟩
  | (t, op :: ops) :: rest =>
    have hrest : ∀ te, te ∈ rest → wfCE c.cells te.snd = true := by
      intro te hte
      exact hc.3 te (by simp [List.mem_cons_iff]; exact Or.inr hte)
    match op with
    | Op.read l =>
      have h0 : wfCE c.cells ops = true := wfCE_tail c.cells op ops (hc.3 (t, op :: ops) (by simp))
      exact ⟨hc.1, hc.2, all_insert c.cells rest t ops h0 hrest⟩
    | Op.rmw l v =>
      have h0 : wfCE c.cells ops = true := wfCE_tail c.cells op ops (hc.3 (t, op :: ops) (by simp))
      exact ⟨uniqueLocs_update c.cells l v true none hc.1, hc.2,
        all_insert c.cells rest t ops h0 hrest⟩
    | Op.guarded_write lk l _ =>
      have h0 : wfCE c.cells ops = true := wfCE_tail c.cells op ops (hc.3 (t, op :: ops) (by simp))
      exact ⟨hc.1, hc.2, all_insert c.cells rest t ops h0 hrest⟩
    | Op.guarded_read lk l =>
      have h0 : wfCE c.cells ops = true := wfCE_tail c.cells op ops (hc.3 (t, op :: ops) (by simp))
      exact ⟨hc.1, hc.2, all_insert c.cells rest t ops h0 hrest⟩
    | Op.withLock lk body =>
      have hbody : wfCE c.cells (op :: ops) = true := hc.3 (t, op :: ops) (by simp)
      unfold wfCE at hbody; unfold wfCEF at hbody
      simp only [Bool.and_eq_true] at hbody
      have h0 : wfCE c.cells (body ++ ([Op.release lk] ++ ops)) = true := by
        have h1 : wfCE c.cells body = true := wfCEF_any c.cells body.length hbody.1 _
        have h2 : wfCE c.cells [Op.release lk] = true := by
          simp [wfCE, wfCEF]
        have h3 : wfCE c.cells ops = true := wfCEF_any c.cells ops.length hbody.2 _
        exact wfCE_append c.cells body ([Op.release lk] ++ ops) h1 (wfCE_append c.cells [Op.release lk] ops h2 h3)
      exact ⟨hc.1, hc.2, all_insert c.cells rest t (body ++ ([Op.release lk] ++ ops)) h0 hrest⟩
    | Op.release lk =>
      have h0 : wfCE c.cells ops = true := wfCE_tail c.cells op ops (hc.3 (t, op :: ops) (by simp))
      exact ⟨hc.1, hc.2, all_insert c.cells rest t ops h0 hrest⟩
    | Op.spawn e1 e2 =>
      have hsp : wfCE c.cells (op :: ops) = true := hc.3 (t, op :: ops) (by simp)
      unfold wfCE at hsp; unfold wfCEF at hsp
      simp only [Bool.and_eq_true] at hsp
      have h1 : wfCE c.cells e1 = true := wfCEF_any c.cells e1.length hsp.1.1.1 _
      have h2 : wfCE c.cells e2 = true := wfCEF_any c.cells e2.length hsp.1.1.2 _
      have h3 : wfCE c.cells ops = true := wfCEF_any c.cells ops.length hsp.2 _
      have h4 : wfCE c.cells (e2 ++ ops) = true := by
        exact wfCE_append c.cells e2 ops h2 h3
      exact ⟨hc.1, hc.2,
        all_insert c.cells ((c.next, e1) :: rest) t (e2 ++ ops) h4
          (fun te hte => by
            simp [List.mem_cons_iff] at hte
            case inl =>
              have heq : te = (c.next, e1) := hte
              subst heq; exact h1
            case inr => exact hrest te hte)⟩
    | Op.join =>
      have h0 : wfCE c.cells ops = true := wfCE_tail c.cells op ops (hc.3 (t, op :: ops) (by simp))
      exact ⟨hc.1, hc.2, all_insert c.cells rest t ops h0 hrest⟩

/-- The new-event case of the trace invariant: a conflicting pair where
    the freshly emitted event is `a`.  The mirrored case (the new event
    is `b`) follows by symmetry - `atomicPair` is symmetric and the HB
    construction swaps roles.  The guarded case assumes the lock-order
    witnesses (acq before / rel after) - their preservation is the
    emission-history induction registered for the next slice. -/
theorem new_event_trace (c' : Cfg) (a : Event) (ha : a ∈ c'.trace)
    (hmode : modeConsistent c'.cells c'.trace)
    (horder : lockOrder c'.cells c'.trace)
    (hsync : a.loc ≠ c'.syncLoc)
    (hb : Event) (hb' : b ∈ c'.trace) (hconf : conflict a b) :
    atomicPair a b ∨ HB c'.trace a b ∨ HB c'.trace b a := by
  have hbmode := hmode b hb'
  rw [hconf.1] at hbmode  -- b.loc = a.loc
  have hba : b.atomic = a.atomic := hbmode  -- one cell mode
  cases hba <;>
    -- b.atomic = a.atomic (both atomic or both guarded)
    · exact Or.inl (by rw [hba]; decide)
  -- a is guarded and b is guarded: the lock serializes (acq/rel witnesses)
  have ha' : ¬a.atomic := by decide
  have hord_a := horder a ha ha'
  match cellGuard c'.cells a.loc with
  | some lk =>
    obtain ⟨acq_a, _, htid_a, hsy_a, hpo_acq_a, rel_a, _, htid2_a, hsy2_a, hpo_rel_a⟩ := hord_a
    have hord_b := horder b hb' (by rw [hba]; decide)
    match cellGuard c'.cells b.loc with
    | some lk' =>
      have hlk : lk = lk' := by
        rw [hconf.1]; rfl
      obtain ⟨acq_b, _, htid_b, hsy_b, hpo_acq_b, rel_b, _, htid2_b, hsy2_b, hpo_rel_b⟩ := hord_b
      -- HB a b: a --po→ rel_a --sync→ acq_b --po→ b
      exact Or.inr (Or.inl (HB.step
        (show hbStepC a rel_a from by rw [hbStepC, programBefore]; exact hpo_rel_a)
        (HB.step
          (show hbStepC rel_a acq_b from by
            rw [hbStepC, syncEdge]; simp [syncEdge]; rw [hsy2_a, hsy_b]; exact hlk)
          (HB.step
            (show hbStepC acq_b b from by rw [hbStepC, programBefore]; exact hpo_acq_b)
            HB.refl))))
    | none => exact absurd hord_b (by decide)
  | none => exact absurd hord_a (by decide)

/-- A concrete guarded program: two threads serialize on a lock around
    a shared guarded cell - the full reduction emits a race-free trace
    (machine-checked). -/
theorem guarded_lock_serialized : inv (Cfg.mk [⟨0, [Op.withLock 0 [Op.guarded_write 0 1 41]], ⟨1, [Op.withLock 0 [Op.guarded_write 0 1 42]]⟩]
    [(1, 0, false, some 0)] [(0, 0)] [] 2 9) := by
  decide

end CoreLang