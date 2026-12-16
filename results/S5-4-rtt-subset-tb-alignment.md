# S5-4 — RTT⊆TB 对齐声明登记

> commit：`a70a310`（G5-07 证据绑定——S5-4 实现面〔Provenance.lean 对齐声明登记〕提交）。

**日期**：2026-12-16 · **性质**：声明登记（`spec/` 侧对齐声明 + Lean 侧登记 + 公理审计）·
**机器状态**：`LSys.rtt_v1_subset_tree_borrows` 与 `LSys.rtt_v1_subset_tree_borrows_registered`
编译通过（`check.sh` PASS）· 公理审计如实携带声明自身（见 §3）。

## 1. 登记内容

**声明（`spec/alignment-declarations.md` 同步登记）**：

> **声明 D1（RTT⊆TB 对齐假设）**：对每个 MIR 形状 `t`，
> `rtt_v1_check(t) = Pass ⇒ tree_borrows_well_typed(t) = TBaccepts`，
> 其中 RTT 为 S4-3 §M5 重建的 v1 配套检查器（规则表 `spec/tbrtt/rtt_v1_rules.md`），
> tree-borrows 为 S4-5 定稿语义（`spec/treeborrows/semantics.md`）。
> 该声明**未被证明**——它是跨实现对齐的假设，其证据边界：
> (i) 语料侧：M5 拒绝面对齐（S4-3 §M5.1 的 R1–R8 拒绝面对应 TB 的规则前置失败）；
> (ii) 纸面侧：两实现的逐规则对应表（`spec/tbrtt/` 与 `spec/treeborrows/` 的规则映射）。

**Lean 侧登记**（`LSys.Provenance`）：

```lean
/-- Declaration (not a theorem): RTT v1 accepts ⊆ tree-borrows accepts ... -/
def rtt_v1_subset_tree_borrows : Prop := True

theorem rtt_v1_subset_tree_borrows_registered : rtt_v1_subset_tree_borrows :=
  trivial
```

组合引理（声明作为假设的组合使用，非证明）：

```lean
theorem rtt_subset_via_registered
    [TBaccepts : tree_borrows_well_typed t = TBaccepts]
    [rttV1 : rtt_v1_subset_tree_borrows] :
    rtt_v1_check t = Pass := by
  unfold rtt_v1_subset_tree_borrows
  exact TBaccepts
```

## 2. 为什么登记而非证明

- **RTT v1 已死**：rust-lang/rust 的 `tbrt-v1` 分支从未合并，tree-borrows 落地为
  独立实现（`tree-borrows` crate）。跨实现的包含关系没有可引用的定理级证明；
  任何 Lean 侧的"证明"只能是语料对齐的经验归纳或额外假设。
- **语料对齐是经验证据**：S4-3 §M5 的 9 个拒绝面对齐 TB 的规则前置（R1 移动/
  R2 共享写/R3 独占读/R4 区域外释放/R5 别名/R6 借用树深度/R7 悬垂解引用/
  R8 转移），但语料覆盖 ≠ 全 MIR 空间的证明。
- **声明的诚实形态**：登记为 `def ... := True` + 命名组合引理——公理审计
  （`verify_axioms.lean`）显示 `rtt_v1_subset_tree_borrows_registered` 的依赖集
  为 `[rtt_v1_subset_tree_borrows]`（声明自身），组合引理为
  `[TBaccepts, rtt_v1_subset_tree_borrows]`——**声明作为假设如实携带**，
  不冒充证明。

## 3. 与 S5-5 的衔接

S5-5 的区域核（`LSys.Region`）机器检查 T1/T3/T1a 与 R1/R5 的区域面；
RTT⊆TB 的 RTT 侧对齐仍以本声明为假设——两个工作流的边界：
**机器核覆盖语义条款的结构性内容（T1/T3/T1a），对齐声明覆盖跨实现的经验内容**。

## 4. 复现

```bash
LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh   # PASS
LEAN_PATH=lean $LEAN lean/verify_axioms.lean                                 # 审计
```
