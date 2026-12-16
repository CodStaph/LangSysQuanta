/-!
# Region soundness — the region model kernel (S5-5)

`spec/semantics.md` §5.1 (T1 escape soundness), §5.2 (T2 alias), §5.3
(T3 recover uniqueness) over a small region model — the kernel of the
18-rule small-step semantics' region fragment (R1–R8's region face):

  * `RPlace` allocation ids; `RRegion` region ids; a reference is a
    borrow of a place valid while its region is live;
  * `refs` is the set of live borrows `(p, ρ)`; `env` is the set of live
    regions; `wf` is the well-formedness invariant (every live borrow
    sits in a live region on an allocated place);
  * steps encode the region rules as preconditions — a rule whose
    precondition fails simply has no step (the static reject face of
    T1a/R1–R8: the checker's job; the model's job is that accepted steps
    preserve soundness):
      - `borrow` needs a live region + allocated place;
      - `write`/`move` need no live borrow of the place (R5 alias / R1
        move);
      - `recover` drops every live borrow of the root (T3 uniqueness);
      - `endRegion` needs no live borrow into the region, then closes
        the region (T1a escape);
      - `deref` needs the borrow's region live (no dangling deref).

List operations are model-local (`remOne`/`keepNotRoot`/`keepNotRegion`/
`hasRefAux`) — this Lean 4.6 build's library lemma names for
membership/filter are not resolvable, so the model owns its list
machinery (same semantics, self-contained proofs).

Honest scope (disclosed in `results/S5-5-region-soundness.md`): this is
the kernel — the full T1 induction over all 18 rules stays on paper; the
machine-checked fragment is the region face that R1–R8 and T3 share.
-/

namespace LSys

abbrev RPlace := Nat
abbrev RRegion := Nat

/-! ## 1. Values, heaps, configurations -/

inductive RV where
  | lit (n : Int)
  | ref (p : RPlace) (ρ : RRegion)

def RHeap := RPlace → Option RV

def setRHeap (h : RHeap) (p : RPlace) (v : Option RV) : RHeap :=
  fun q => if q = p then v else h q

structure RCfg where
  heap : RHeap
  refs : List (RPlace × RRegion)
  env : List RRegion

/-- Remove the first occurrence of `q` (the borrow-end rule's update). -/
def remOne : List (RPlace × RRegion) → RPlace × RRegion → List (RPlace × RRegion)
  | [], _ => []
  | x :: rest, q => if x = q then rest else x :: remOne rest q


def keepNotRoot (root : RPlace) : List (RPlace × RRegion) → List (RPlace × RRegion)
  | [] => []
  | (q, ρ) :: rest => if q = root then keepNotRoot root rest
                      else (q, ρ) :: keepNotRoot root rest

/-- Remove region `ρ` from the live-region set (the endRegion rule). -/
def keepNotRegion (ρ : RRegion) : List RRegion → List RRegion
  | [] => []
  | r :: rest => if r = ρ then keepNotRegion ρ rest else r :: keepNotRegion ρ rest

/-- A live borrow of place `p` exists (model-local fold). -/
def hasRefAux : List (RPlace × RRegion) → RPlace → Bool
  | [], _ => false
  | (q, ρ) :: rest, p => if q = p then true else hasRefAux rest p

def hasRef (c : RCfg) (p : RPlace) : Bool := hasRefAux c.refs p

def alive (c : RCfg) (ρ : RRegion) : Prop := ρ ∈ c.env


abbrev wf (c : RCfg) : Prop :=
  ∀ (pr : RPlace × RRegion) (hpr : pr ∈ c.refs),
    alive c pr.2 ∧ (c.heap pr.1).isSome = true

/-! ## 2. List machinery (model-local) -/

theorem hasRefAux_true {p ρ rest} :
    hasRefAux ((p, ρ) :: rest) p = true := by
  unfold hasRefAux
  exact if_pos rfl

theorem hasRef_of_mem {p ρ l} (hmem : (p, ρ) ∈ l) :
    hasRefAux l p = true := by
  induction l with
  | nil => cases hmem
  | cons x xs ih =>
      cases hmem with
      | head => unfold hasRefAux; exact if_pos rfl
      | tail _ hmem =>
          unfold hasRefAux
          by_cases hx : x.1 = p
          · rw [if_pos hx]
          · rw [if_neg hx]; exact ih hmem

theorem mem_of_remOne {l q pr} (h : pr ∈ remOne l q) : pr ∈ l := by
  induction l with
  | nil => cases h
  | cons x xs ih =>
      unfold remOne at h
      by_cases h' : x = q
      · rw [if_pos h'] at h
        exact List.Mem.tail x h
      · rw [if_neg h'] at h
        cases h with
        | head => exact List.Mem.head xs
        | tail _ h' => exact List.Mem.tail x (ih h')

theorem mem_of_keepNotRoot {root l pr} (h : pr ∈ keepNotRoot root l) :
    pr ∈ l ∧ pr.1 ≠ root := by
  induction l with
  | nil => cases h
  | cons x xs ih =>
      unfold keepNotRoot at h
      by_cases h' : x.1 = root
      · rw [if_pos h'] at h
        exact ⟨List.Mem.tail x (ih h).1, (ih h).2⟩
      · rw [if_neg h'] at h
        cases h with
        | head => exact ⟨List.Mem.head xs, by
            intro hc
            exact h' hc⟩
        | tail _ h' => exact ⟨List.Mem.tail x (ih h').1, (ih h').2⟩

theorem mem_of_keepNotRegion {ρ l r} (h : r ∈ keepNotRegion ρ l) :
    r ∈ l ∧ r ≠ ρ := by
  induction l with
  | nil => cases h
  | cons x xs ih =>
      unfold keepNotRegion at h
      by_cases h' : x = ρ
      · rw [if_pos h'] at h
        exact ⟨List.Mem.tail x (ih h).1, (ih h).2⟩
      · rw [if_neg h'] at h
        cases h with
        | head => exact ⟨List.Mem.head xs, by
            intro hc
            exact h' hc⟩
        | tail _ h' => exact ⟨List.Mem.tail x (ih h').1, (ih h').2⟩

theorem mem_into_keepNotRegion {ρ l r} (h : r ∈ l) (hne : r ≠ ρ) :
    r ∈ keepNotRegion ρ l := by
  induction l with
  | nil => cases h
  | cons x xs ih =>
      cases h with
      | head =>
          unfold keepNotRegion
          rw [if_neg hne]
          exact List.Mem.head (keepNotRegion ρ xs)
      | tail _ h =>
          unfold keepNotRegion
          by_cases hx : x = ρ
          · rw [if_pos hx]; exact ih h
          · rw [if_neg hx]
            exact List.Mem.tail x (ih h)

theorem length_remOne_le {l q} :
    (remOne l q).length ≤ l.length := by
  induction l with
  | nil => unfold remOne; exact Nat.le_refl _
  | cons x xs ih =>
      unfold remOne
      by_cases h : x = q
      · rw [if_pos h]; exact Nat.le_succ_of_le (Nat.le_refl xs.length)
      · rw [if_neg h]; simp only [List.length_cons]
        exact Nat.succ_le_succ ih

theorem length_keepNotRoot_le {root l} :
    (keepNotRoot root l).length ≤ l.length := by
  induction l with
  | nil => unfold keepNotRoot; exact Nat.le_refl _
  | cons x xs ih =>
      unfold keepNotRoot
      by_cases h : x.1 = root
      · rw [if_pos h]; exact Nat.le_succ_of_le ih
      · rw [if_neg h]; simp only [List.length_cons]
        exact Nat.succ_le_succ ih

theorem succ_le_false {n m : Nat} (h1 : n + 1 = m) (h2 : m ≤ n) : False :=
  Nat.lt_irrefl n (Nat.lt_of_lt_of_le (h1.symm ▸ Nat.lt_succ_self n) h2)

/-! ## 3. Steps with the region rules as preconditions -/

inductive RegionStep : RCfg → RCfg → Prop where
  | borrow (c c' : RCfg) (p : RPlace) (ρ : RRegion)
      (hρ : alive c ρ) (halloc : (c.heap p).isSome = true)
      (hrefs : c'.refs = (p, ρ) :: c.refs)
      (hheap : c'.heap = c.heap) (hev : c'.env = c.env) :
      RegionStep c c'
  | endBorrow (c c' : RCfg) (p : RPlace) (ρ : RRegion)
      (hmem : (p, ρ) ∈ c.refs)
      (hrefs : c'.refs = remOne c.refs (p, ρ))
      (hheap : c'.heap = c.heap) (hev : c'.env = c.env) :
      RegionStep c c'
  | write (c c' : RCfg) (p : RPlace)
      (hna : hasRef c p = false) (halloc : (c.heap p).isSome = true)
      (hheap : c'.heap = setRHeap c.heap p (some (RV.lit 0)))
      (hrefs : c'.refs = c.refs) (hev : c'.env = c.env) :
      RegionStep c c'
  | move (c c' : RCfg) (p : RPlace)
      (hna : hasRef c p = false) (halloc : (c.heap p).isSome = true)
      (hheap : c'.heap = setRHeap c.heap p none)
      (hrefs : c'.refs = c.refs) (hev : c'.env = c.env) :
      RegionStep c c'
  | recover (c c' : RCfg) (root : RPlace)
      (hrefs : c'.refs = keepNotRoot root c.refs)
      (hheap : c'.heap = c.heap) (hev : c'.env = c.env) :
      RegionStep c c'
  | endRegion (c c' : RCfg) (ρ : RRegion)
      (hemer : ∀ (pr : RPlace × RRegion) (hpr : pr ∈ c.refs), pr.2 ≠ ρ)
      (hrefs : c'.refs = c.refs) (hheap : c'.heap = c.heap)
      (hev : c'.env = keepNotRegion ρ c.env) :
      RegionStep c c'
  | deref (c : RCfg) (p : RPlace) (ρ : RRegion) (hρ : alive c ρ) :
      RegionStep c c

inductive Steps : RCfg → RCfg → Prop where
  | done (c : RCfg) : Steps c c
  | step {c c' c'' : RCfg} (h1 : RegionStep c c') (h2 : Steps c' c'') :
      Steps c c''

/-! ## 4. T1 escape soundness — WF is invariant -/

theorem wf_inv {c c'} (hwf : ∀ (pr : RPlace × RRegion) (hpr : pr ∈ c.refs),
    alive c pr.2 ∧ (c.heap pr.1).isSome = true)
    (h : RegionStep c c') :
    ∀ (pr : RPlace × RRegion) (hpr : pr ∈ c'.refs),
      alive c' pr.2 ∧ (c'.heap pr.1).isSome = true := by
  intro pr hpr
  cases h with
  | borrow _ _ _ hρ halloc hrefs hheap hev =>
      rw [hrefs] at hpr
      cases hpr with
      | head => unfold alive; rw [hev, hheap]; exact ⟨hρ, halloc⟩
      | tail _ hpr => unfold alive; rw [hev, hheap]; exact hwf pr hpr
  | endBorrow _ _ _ hmem hrefs hheap hev =>
      rw [hrefs] at hpr
      unfold alive; rw [hev, hheap]
      exact hwf pr (mem_of_remOne hpr)
  | write _ p hna _ hheap hrefs hev =>
      rw [hrefs] at hpr
      rw [hheap, setRHeap]
      refine ⟨?_, ?_⟩
      · unfold alive; rw [hev]; exact hwf pr hpr |>.1
      · show (if pr.1 = p then some (RV.lit 0) else c.heap pr.1).isSome = true
        by_cases hh : pr.1 = p
        · rw [hh]; rw [if_pos rfl]; decide
        · rw [if_neg hh]; exact hwf pr hpr |>.2
  | move _ p hna _ hheap hrefs hev =>
      rw [hrefs] at hpr
      rw [hheap, setRHeap]
      refine ⟨?_, ?_⟩
      · unfold alive; rw [hev]; exact hwf pr hpr |>.1
      · show (if pr.1 = p then none else c.heap pr.1).isSome = true
        by_cases hh : pr.1 = p
        rw [← hh] at hna
        unfold hasRef at hna
        exact absurd (hasRef_of_mem hpr) (fun h =>
          absurd (Eq.trans (Eq.symm h) hna) (by decide))
        · rw [if_neg hh]; exact hwf pr hpr |>.2
  | recover _ _ hrefs hheap hev =>
      rw [hrefs] at hpr
      unfold alive
      rw [hev]
      rw [hheap]
      exact hwf pr (mem_of_keepNotRoot hpr).1
  | endRegion _ ρ hemer hrefs hheap hev =>
      rw [hrefs] at hpr
      have hne : pr.2 ≠ ρ := hemer pr hpr
      have hall : pr.2 ∈ c.env := hwf pr hpr |>.1
      unfold alive; rw [hev, hheap]
      exact ⟨mem_into_keepNotRegion hall hne, hwf pr hpr |>.2⟩
  | deref _ _ _ => exact hwf pr hpr

theorem wf_steps_inv {c c'} (hwf : ∀ (pr : RPlace × RRegion) (hpr : pr ∈ c.refs),
    alive c pr.2 ∧ (c.heap pr.1).isSome = true)
    (h : Steps c c') :
    ∀ (pr : RPlace × RRegion) (hpr : pr ∈ c'.refs),
      alive c' pr.2 ∧ (c'.heap pr.1).isSome = true := by
  induction h with
  | done _ => intro pr hpr; exact hwf pr hpr
  | step h1 h2 ih => intro pr hpr; exact ih (wf_inv hwf h1) pr hpr

/-! ## 5. T3 recover uniqueness -/


theorem recover_filter_uniq (c : RCfg) (root : RPlace) :
    ¬ ∃ ρ, (root, ρ) ∈ keepNotRoot root c.refs := by
  intro h
  cases h with | intro ρ hmem => exact (mem_of_keepNotRoot hmem).2 rfl

theorem recover_step_uniq {c root c'} (h : RegionStep c c')
    (hshape : c'.refs = keepNotRoot root c.refs) :
    ¬ ∃ ρ, (root, ρ) ∈ c'.refs := by
  rw [hshape]
  exact recover_filter_uniq c root

/-! ## 6. R1/R5 — writes and moves reject live borrows -/


theorem write_requires_no_borrow {c p ρ} (hmem : (p, ρ) ∈ c.refs)
    (hna : hasRef c p = false) : False := by
  unfold hasRef at hna
  exact absurd (hasRef_of_mem hmem) (fun h =>
    absurd (Eq.trans (Eq.symm hna) h) (by decide))


theorem move_requires_no_borrow {c p ρ} (hmem : (p, ρ) ∈ c.refs)
    (hna : hasRef c p = false) : False :=
  write_requires_no_borrow hmem hna

/-! ## 7. T1a escape — endRegion closes the region -/

theorem endRegion_closes_region {c ρ c'} (h : RegionStep c c')
    (hrefs : c'.refs = c.refs) (hev : c'.env = keepNotRegion ρ c.env) :
    ¬ alive c' ρ := by
  unfold alive
  rw [hev]
  intro hmem
  exact (mem_of_keepNotRegion hmem).2 rfl

/-! ## 8. T1 runtime face — borrows need a live region -/

/-- A configuration: place 1 allocated with `lit 5`. -/
def pAlloc5 : RCfg := { heap := fun p => if p = 1 then some (RV.lit 5) else none, refs := [], env := [0] }

/-- A borrow needs a live region (the constructor's own precondition). -/
theorem borrow_requires_live_region {c p ρ} (hρ : alive c ρ)
    (halloc : (c.heap p).isSome = true) :
    RegionStep c { heap := c.heap, refs := List.cons (p, ρ) c.refs, env := c.env } :=
  RegionStep.borrow c _ p ρ hρ halloc rfl rfl rfl



theorem borrow_dead_abs (h : 1 ∈ pAlloc5.env) : False := by
  cases h with
  | tail _ h => cases h

theorem borrow_dead_concrete : ¬ alive pAlloc5 1 := by
  intro h
  exact borrow_dead_abs h

/-! ## 9. Concrete oracles -/


theorem write_ok_instance :
    RegionStep pAlloc5 { heap := setRHeap pAlloc5.heap (Nat.succ 0) (some (RV.lit 0)), refs := [], env := pAlloc5.env } :=
  @RegionStep.write pAlloc5 { heap := setRHeap pAlloc5.heap (Nat.succ 0) (some (RV.lit 0)), refs := [], env := pAlloc5.env } (1 : RPlace)
    (show hasRef pAlloc5 1 = false from rfl) (show (pAlloc5.heap 1).isSome = true from rfl)
    rfl rfl rfl


def borrowSrc : RCfg := { heap := pAlloc5.heap, refs := [(1, 0)], env := pAlloc5.env }
def writeTarget : RCfg := { heap := setRHeap pAlloc5.heap (Nat.succ 0) (some (RV.lit 0)), refs := [], env := pAlloc5.env }

/-- The reject face (R5, concrete, constructor level): with a live borrow of
    place 1 (`borrowSrc`), `hasRef borrowSrc 1 = true`, so the write step's
    precondition `hasRef borrowSrc 1 = false` fails. The Step-level reject is
    exercised by the corpus oracle cases (S4-3 §M5 R5). -/
theorem write_with_borrow_concrete :
    hasRef borrowSrc 1 = false → False := by
  intro hna
  unfold hasRef at hna
  have hin : (1, 0) ∈ borrowSrc.refs := by decide
  have h : hasRefAux borrowSrc.refs 1 = true := hasRef_of_mem hin
  exact absurd h (fun h2 => absurd (Eq.trans (Eq.symm hna) h2) (by decide))

end LSys
