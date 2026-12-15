# S5-2 · 线程域数据竞争自由定理机械化（H-LS-3 Protocol→Enforced）

> commit：`3d7e26c`（G5-07 证据绑定——实现提交；报告随 S5-2 文档提交入库）。

> 13-S5-2（`H-LS-3` Protocol→Enforced 的证据面；00 §4.8 义务 3；依赖 S3-6 并发面＋S5-1）。
> 本片把 S5-1 的 CoreLang 不变量链真正接到 T4e 事件/交错模型（`Threads.hb`／
> `Race`／UB-5 oracle），闭合线程域数据竞争自由定理：
> **所有良类型（R6/R8 类型判定）CoreLang 执行的可达 trace 均无 `Race`（UB-5 absent）**。

## 一、交付

| 面 | 内容 |
|---|---|
| oracle 对接（S5-1 关键缺口） | S5-1 的 `traceInv` 仍用无根据归纳 `HB`（`HB es a b` 允许不经 trace 成员的中间事件，不能直接推出 `Threads.hb`）；S5-2 将 `traceInv` 直接改为 T4e `hb` Bool oracle（`atomicPair a b = true ∨ hb es a b = true ∨ hb es b a = true`），`racePairC` 对齐 `racePair` 组件；新增 `hbStepC_eq_hbStep`、`hbStep_of_programBefore/SyncEdge`、`hbFuel_of_step_mem`、`hbFuel_le`、`hbFuel_mono`、`hb_mono_append`、`hb_of_three`，`new_guarded_trace` 直接产生布尔 hb 链 `b → rel_b → acq_e → e` |
| 多步闭包 | `Steps` 归纳修正为真正传递闭包（`prep : stepFn c = some c' → Steps c' c'' → Steps c c''`——原 S3 切片构造子的 `c''` 游离，是机器核验前未暴露的缺陷）；`steps_inv` 由 `inv_preserved` 归纳得 `inv` 在多步归约下保持 |
| 线程域主定理 | `inv_no_race : inv c → ¬ Race { events := c.trace }`（直接调用 `Threads.no_race_if_ordered`，`traceInv` 提供双原子/`hb` 有序二分）；`well_typed_trace_race_free : Steps c c' → inv c → ¬ Race { events := c'.trace }`——R6（atomic cell）／R8（spawn/join 边界）类型片段保证的机械化收口；`raceB_false_of_inv`／`steps_raceB_false` 给可执行检测器推论 |
| 登记面（H-LS-3 升级） | `spec/semantics.md` §4.2 S5-2 落地注记／§5.2 缺口闭合／§5.4 T4e 行／§8 H-LS-3 行；`spec/feature-coverage.md` T4e 证据行＋§7 变更记录；`spec/REQ-registry.md` REQ-105（UB-5）证据列补 CoreLang 定理；`00 §12`（local-only）H-LS-3 当前/目标级别升 **Enforced**；`spec/freeze-manifest.md` 两冻结指纹重生成（41 文件，SCOPE 41 不变）＋变更记录行 |
| 工具面 | `lean/verify_axioms.lean` 增加 5 条 S5-2 定理的 `#print axioms`；`lean/check.sh` 继续构建 54 模块（含 CoreLang）并 0 sorry/0 sorryAx |

## 二、验证（同批可复跑）

环境：本机 `.tools/lean/lean-4.6.0-windows/bin/lean.exe`（Lean 4.6.0，gitignored）。

| 命令 | 输出关键行 | 结果 |
|---|---|---|
| `LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh` | `PASS lean: L3 + T4a foundation + CoreLang (no sorry, no sorryAx)` | PASS（54 模块） |
| `PATH=$PWD/.tools/lean/lean-4.6.0-windows/bin:$PATH LEAN_PATH=$PWD/lean python tools/theorem-check` | `CoreLang.lean elaborated (the theorems type-check - machine-verified)` / `theorem-check: PASS (the recipe's faces)` | PASS（rc=0） |
| `#print axioms`（5 条 S5-2 定理，见 `lean/verify_axioms.lean`） | `inv_no_race`／`steps_inv`／`well_typed_trace_race_free`／`raceB_false_of_inv`／`steps_raceB_false` → `[Classical.choice, propext, Quot.sound]` | 无 `sorryAx`；公理披露见 §四 |
| `bash tools/check-docs.sh` | 全绿（含 freeze-hash：41 文件同步；dag-check anchor clean） | PASS |
| `python tools/conformance-run` | `SUMMARY PASS (accept=39, reject=59, warn=7, checker-spike=4+15, pending=0)` | PASS（回归） |

## 三、H-LS-3 判定（Protocol → Enforced）

- **升级证据**：`CoreLang.well_typed_trace_race_free` 是机器核验的定理级陈述（非 decide 实例／非测试替代）：任意满足 `inv c` 的良类型配置（含 R6 atomic cell 与 R8 spawn/join 边界判定 `ok`）经任意多步 `Steps` 到 `c'`，其 `c'.trace` 作为 T4e `Machine` 满足 `¬ Race`；`inv_no_race` 是单配置版本；`raceB_false_of_inv`/`steps_raceB_false` 是与 UB-5 可执行 oracle 的一致性推论。
- **S3 事件级**：`Threads.lean` 的 `no_race_if_ordered` 仍在册并与本定理组合（本定理提供其前提中的 R6/R8 类型片段保证）；反例搜索语料（`mSpawnRace` 等）不变。
- **登记面**：`spec/semantics.md`、`spec/feature-coverage.md`、`spec/REQ-registry.md`（REQ-105）与 local-only `00 §12` 已同步为 **Enforced**；S5-2 报告为本判定证据。

## 四、诚实披露（公理与边界）

- **公理**：S5-2 五条主定理依赖 `[Classical.choice, propext, Quot.sound]`；无 `sorry`/`sorryAx`。
  `by_cases` 仍为 0；`Classical.choice` 来自 `wfCEF` 对嵌套程序体的良基递归定义（Lean 4.6 well-founded recursion 展开，非证明 tactic 引入；S5-1 报告 §四同款披露）。`propext`/`Quot.sound` 为内核对偶/商公理（Threads 线其它定理同口径）。
- **边界**：本定理覆盖 `Threads.lean` 的**线程域**事件模型（`conflict` 按 `tid` 区分、`Domain.thread`）；中断/DMA 域（`H-LS-16`）按决策 1 维持 Protocol 并随 S5-3 走降级登记；完整 Iris 资源代数仍为长期升级路径。
- **模型缺陷留痕**：S5-1 的 `HB` 归纳不携带成员性（无根据 hb）；S5-2 以 `traceInv` 直接转接 `hb` oracle 修复，`HB` 定义保留但主定理链不再使用；`Steps.prep` 构造子修正如上。

RESULT=PASS（线程域数据竞争自由定理机器核验通过；H-LS-3 升 Enforced；0 sorry/0 sorryAx）
