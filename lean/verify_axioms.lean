import LSys.Provenance
import LSys.Region
import LSys.Init
import LSys.PCC

/-! Axiom audit — user-declared axioms must be exactly the intended ones.

S5-5 adds the region model kernel (`LSys.Region`): T1 escape soundness
(`wf_inv`/`wf_steps_inv` over the region-step model), the T3 recover
uniqueness (`recover_filter_uniq`), the T1a endRegion-closure
(`endRegion_closes_region`), and the R1/R5 precondition theorems
(`write_requires_no_borrow`/`move_requires_no_borrow`) plus concrete
oracles.

Axiom basis (disclosed): the kernel's case analysis on open equalities
uses `by_cases`, whose engine is Lean's `Classical.choice`; the audit
below therefore reports `[Classical.choice, propext, Quot.sound]` for the
kernel theorems — the standard Lean case-analysis axiom set, not
user-declared axioms. No `sorry`/`admit` anywhere (check.sh grep).

S5-4 registers the RTT⊆TB alignment declaration (`rtt_v1_subset_tree_borrows`
+ `rtt_v1_subset_tree_borrows_registered` in `LSys.Provenance`).

CoreLang/Threads axiom-freedom is evidenced by their clean `sorry`-free
builds (check.sh).
-/


-- S5-7 PCC fragment (decision core: FM cross-multiplication + oracles;
--   Python oracle tools/pcc-fragment + the expansion-gate measurement)
#print axioms LSys.fm_pair_iff
#print axioms LSys.fmSat_pair_sound
#print axioms LSys.fmSat_pair_complete
#print axioms LSys.fmSat_empty
#print axioms LSys.oracle1_accept
#print axioms LSys.oracle2_accept
#print axioms LSys.oracle3_accept
#print axioms LSys.oracle4_reject
#print axioms LSys.oracle5_reject
#print axioms LSys.oracle6_accept
-- S5-6 initialization face (UB-4 / E-LS-INIT, Q9 definite assignment)
#print axioms LSys.assign_first_is_init
#print axioms LSys.assign_idempotent_pt
#print axioms LSys.assign_other_untouched
#print axioms LSys.move_uninit_rejected
#print axioms LSys.reinit_after_move
#print axioms LSys.move_marks_moved
#print axioms LSys.read_uninit_rejected
#print axioms LSys.borrow_uninit_rejected
#print axioms LSys.drop_uninit_rejected
#print axioms LSys.field_write_uninit_rejected
#print axioms LSys.read_init_ok
#print axioms LSys.read_ok_concrete
#print axioms LSys.read_reject_concrete
#print axioms LSys.read_state_uninit

-- S5-5 region kernel (T1/T3/T1a + R1/R5)
#print axioms LSys.wf_inv
#print axioms LSys.wf_steps_inv
#print axioms LSys.recover_filter_uniq
#print axioms LSys.endRegion_closes_region
#print axioms LSys.borrow_requires_live_region
#print axioms LSys.borrow_dead_concrete
#print axioms LSys.write_requires_no_borrow
#print axioms LSys.move_requires_no_borrow
#print axioms LSys.write_ok_instance
#print axioms LSys.write_with_borrow_concrete

-- S5-4 RTT⊆TB alignment declaration
#print axioms LSys.rtt_v1_subset_tree_borrows
#print axioms LSys.rtt_v1_subset_tree_borrows_registered
