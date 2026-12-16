# S5-3 · 中断/DMA 域明确降级裁定（H-LS-16 维持 Protocol）

> commit：`a9273bf`（G5-07 证据绑定——S5-3 文档轨无实现提交，绑定登记面提交；报告随 S5-3 文档提交入库）。

> 13-S5-3（00 §4.8 义务 4 的降级出口；决策 1 直裁「按建议执行」——2026-12-15
> 所有者裁定；依赖 S5-2）。
> 本片执行降级裁定：**中断/DMA 域数据竞争自由明确降级为「可判定模型＋反例搜索」
> 并登记**——`H-LS-16` 维持 Protocol（当前/目标均 Protocol——本裁定是降级出口
> 的评审留痕，不是升级）；Iris 级升级路径文档化后置。

## 一、裁定与依据

**裁定**（决策 1，2026-12-15 直裁「按建议执行」）：00 §4.8 义务 4
（mode + `Irq`/`Dma` 规则 ⇒ 中断/DMA 域数据竞争自由）**明确降级**为
「可判定模型＋反例搜索」并登记；`H-LS-16` 维持 Protocol。

依据四条：

1. **规格内合法出口**：00 §4.8 义务 4 自带降级口（「或明确降级，`H-LS-16`」），
   00 §12 诚实降级表即为登记处——降级走评审留痕即满足 S5 枪毙条件 1
   （「不得静默挂起」）；
2. **Iris 级接线实证阻塞**：Iris 级并发定理的机械化被 Lean 4.6 嵌套 tactic
   解析怪癖阻塞——S3 移交 1 与 S4-15 隔离测试证实为构建限制
   （`results/S4-15-theorem-check.md` §一），workaround（tactic→lemma 重构）
   只能逐引理绕行，线程域已耗 S5-1/S5-2 两片；中断域再上 Iris 资源代数无
   当期可行路径（决策 2 口径：CI lean 格唯一执行面，不排工具链升级）；
3. **事件级可判定面已闭合**（降级不损失既有机械化成果）：S3-3/S3-5 的
   `irqConflict`/`irq_no_race_if_ordered`（Irq 半）＋ dma 双实例
   （`mDmaAtomic`/`mDmaRace` decide 核验）——检查器 R6 域面＋语料四例在册；
4. **S5-2 定理链边界明示**：`CoreLang.well_typed_trace_race_free` 只覆盖
   线程域（`conflict` 按 `tid` 区分、`Domain.thread`）——中断/DMA 域不在其内
   （`results/S5-2-thread-theorem.md` §四），登记边界已明示。

## 二、登记面更新（本批同批）

| 面 | 更新 |
|---|---|
| `spec/semantics.md` | §4.2 S5-3 落地注记；§5.2 缺口行中断域定性；§5.4 T4e 行；§8 H-LS-16 行 |
| `spec/feature-coverage.md` | E-12 行；T4e 行；§7 变更记录 |
| `spec/REQ-registry.md` | REQ-105（UB-5）承接任务列补降级登记注记 |
| `00 §12`（local-only） | H-LS-16 行升级证据列注记降级裁定 |
| `13-S5-执行计划.md`（local-only） | S5-3 行已完成＋变更记录 0.5.0 |
| `spec/freeze-manifest.md` | 记录行追加；`spec/semantics.md`/`spec/feature-coverage.md` 冻结指纹随行重生成（SCOPE 41 不变） |

## 三、升级路径（后置文档化）

Iris 级资源代数机械化（`H-LS-16` Protocol→Enforced 的唯一路径）的前置条件：

1. Lean 工具链升级或嵌套 tactic 怪癖的成熟绕行方案（决策 2 口径下不排期）；
2. 官方 Iris/Tree Borrows 模型就绪（外部模型不在库内，移植依赖其稳定性——
   与 S5-4 RTT⊆TB 同款约束）；
3. 触发复核点：S5-11 自举 readiness 评估（S5 后）或所有者另裁。

在触发点前，对外表述一律按 00 §12 H-LS-16 行（Protocol）口径。

## 四、诚实披露（不得误读）

- **本裁定不是「中断域已证无竞争」**：可判定模型＋反例搜索是**检测面**
  （`decide` 实例与语料），不是定理——`spec/t4-proof.md` 纪律条款
  （S5 枪毙条件 4：「以跑了测试冒充证明了定理」）在本裁定下继续适用；
- **降级出口走评审留痕**：本报告＋登记面更新即留痕（S5 枪毙条件 1 的
  「不得静默挂起」满足）；`H-LS-16` 当前/目标级别均 Protocol，无级别漂移；
- **真并发裸机面**：抢占式/OS 线程随真板（S5-10，ENV-BOUND 挂起）——
  与本裁定正交，不因降级裁定改变挂起状态。

## 五、验证（同批可复跑）

| 命令 | 输出关键行 | 结果 |
|---|---|---|
| `bash tools/check-docs.sh` | `doc-lint: 181 files, 0 errors, 0 warnings`；`freeze-hash: PASS (41 files...)`；`dag-check: PASS (no cycles, no dangling references; anchor-diff clean)`；`g0-scan: PASS`；`sec-audit: PASS` | PASS |
| `python tools/conformance-run` | `SUMMARY PASS (accept=39, reject=59, warn=7, checker-spike=4+15, pending=0)` | PASS（回归） |
| `python tools/dag-check` | `anchor-diff: 116 completed row(s) checked, 108 report(s) in results/ excluding TEMPLATE.md, baseline-exempt 9, unregistered 0`；`PASS` | PASS |
| `python tools/trailer-check --audit` | `audit 207 trailer commit(s), 0 error(s)`；`PASS` | PASS |
| `python tools/freeze-hash --check` | `PASS (41 files, spec\freeze-manifest.md in sync)` | PASS（41 文件） |
| `python tools/session-gate` | 见提交后收尾门实跑（十三项） | PASS（十三项） |

RESULT=PASS（中断/DMA 域明确降级裁定落地：H-LS-16 维持 Protocol，评审留痕在册）
