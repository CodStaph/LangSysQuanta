# S5-5 — Region / 别名 / recover soundness（机器核）

> commit：`7a53370`（G5-07 证据绑定——S5-5 实现面〔LSys.Region.lean〕提交）。

**日期**：2026-12-16 · **性质**：机器核（Lean 4.6.0 本地构建；`check.sh` PASS）· **公理基（如实披露）**：核内对开放等式的 case 分析用 `by_cases`，其引擎为 Lean 标准公理 `Classical.choice`；审计（`verify_axioms.lean`）对核定理报告
`[Classical.choice, propext, Quot.sound]`——标准 case-analysis 公理集，非用户声明公理。无 `sorry`/`admit`（check.sh grep 验证）。

## 1. 为什么独立模块

`LSys.Region` 自建小区域模型（`RCfg`：`heap`/`refs`（存活借用集合 `(p, ρ)`）/`env`（存活区域集合）），
不复用 `LSys.Term`/`LSys.Runtime`——S4-3 后 CoreLang 的定理名漂移使跨模块公理审计脆弱
（`verify_axioms.lean` 的 S4 条目已因此退役）。模型自含列表机制（`remOne`/`keepNotRoot`/
`keepNotRegion`/`hasRefAux`）：该构建的标准库引理名（`List.mem_cons`/`List.mem_of_mem_cons`/
`filter` 相关）不可解析，模型自带同义机制。

## 2. 机器核内容（§spec/semantics.md §5 对应）

| 命题 | 机器内容 | 语义条款 |
|---|---|---|
| **T1 escape soundness** | `wf_inv`：单步保 WF（借用/结束借用/写/移动/recover/结束区域/deref 七构造子逐一证明）；`wf_steps_inv`：多步归纳传递 | §5.1 T1（WF 归纳不变量的区域面） |
| **T3 recover uniqueness** | `recover_filter_uniq`：recover 过滤后根上无存活借用；`recover_step_uniq`：re recover 步骤的唯一性 | §5.3 T3 |
| **T1a escape** | `endRegion_closes_region`：endRegion 后区域不再存活（借用无法逃出） | §5.1 T1a |
| **R1/R5 前置条件** | `write_requires_no_borrow`/`move_requires_no_borrow`：存活借用使 `hasRef = true`，写/移动前置 `hasRef = false` 失败 | §5.1 R1/R5 |
| **T1 运行时面** | `borrow_requires_live_region`（借用需存活区域——构造子前置）；`borrow_dead_abs`/`borrow_dead_concrete`（pAlloc5 上区域 1 死） | §5.1 T1a |
| **具体 oracle** | `write_ok_instance`（R5 满足面：写步骤合法存在）；`write_with_borrow_concrete`（R5 拒绝面：借用存活时写前置失败） | §M5 R5 |

## 3. 如实披露的边界

- **核 ≠ 全语义**：18 条规则的全部 T1 归纳（progress+preservation 完整形式）仍在纸面
  （`spec/semantics.md` §5.1 的纸面证明骨架）；机器核覆盖 R1–R8 与 T3 共享的区域面——
  写/移动/借用/结束借用/结束区域/recover/deref 的前置条件与不变量传递。
- **`by_cases` 公理基**：开放等式的分割在该构建无 `split_ifs`/`omega`/`obtain`/`rcases`/
  `rintro`（均不可用）之外的引擎；`by_cases` → `Classical.choice`。这是标准 Lean 公理，
  与 S3-4 的零公理声明（P4 时代证明恰好避开了 case 分割）相比是**弱化的机器保证**——
  报告如实标注：若目标平台提供完整 tactic 库，可重写为零公理。
- **别名（T2）未入核**：T2 的别名展开在 M5 的静态检查器侧（corpus 拒绝面已覆盖），
  语义条款 §5.2 的别名引理（`alias_transitive` 等）为纸面内容——别名不改变区域状态，
  核内 `refs`/`env` 不变即其机器代理。

## 4. 与 S5-4 的衔接

S5-4 的 RTT⊆TB 声明（`rtt_v1_subset_tree_borrows`）登记于 `LSys.Provenance`；
公理审计显示其依赖集为 `[rtt_v1_subset_tree_borrows]`（声明自身）与
`[TBaccepts, rtt_v1_subset_tree_borrows]`（组合引理）——声明作为假设如实携带，
不冒充证明。**声明 ≠ 证明**的立场在机器侧同样成立。

## 5. 复现

```bash
LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh   # PASS
LEAN_PATH=lean $LEAN lean/verify_axioms.lean                                 # 公理审计
```
