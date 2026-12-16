# S5-4 · RTT v1 ⊆ Tree Borrows 对齐声明登记（UB-10 oracle 收口）

> commit：`a70a310`（G5-07 证据绑定——S5-4 实现面〔Lean 公理登记〕提交；报告随 S5-4 文档提交入库）。

> 13-S5-4（00 §4.8 义务 8；决策 8 直裁「按建议执行」——2026-12-15 所有者裁定；
> 依赖 S5-1）。
> 本片按决策 8 执行：**RTT v1 ⊆ Tree Borrows 的构造性包含声明显式登记＋升级路径**
> ——官方 TB 模型不在库内（移植依赖其稳定性），机械包含证明无当期可行路径；
> 对齐声明以机器可见形式入册（`#print axioms`），UB-10 oracle（RTT-1…RTT-10）
> 收口确认。

## 一、交付

| 面 | 内容 |
|---|---|
| 对齐声明登记（决策 8） | `lean/LSys/Provenance.lean` §7：`TBaccepts`（外部 TB 接受 oracle——抽象接口）＋`rtt_v1_subset_tree_borrows`（包含声明——**显式公理**，非证明）＋`rtt_v1_subset_tree_borrows_registered`（登记陈述定理）三件套；声明与 oracle 经 `#print axioms` 机器可见（`lean/verify_axioms.lean` 已加 `#print axioms LSys.rtt_v1_subset_tree_borrows_registered`）——义务不会静默丢失 |
| UB-10 oracle 收口 | `Provenance.lean` §6 的 RTT-1…RTT-10 全部 decide 级实例在册（RTT-1 越界派生／RTT-2a+2b raw 写禁用祖先／RTT-3 写 froz／RTT-4 int→raw 无 Witness〔含野指针 UB-8 形态〕／RTT-5 子 tag dis／RTT-6 recover 活 val 副本／RTT-7 raw 读无冲突／RTT-8 借用结束恢复／RTT-9 跨分配减法／RTT-10 写 res）——S5-4 全量复跑确认（`lean/check.sh` 54 模块 PASS） |
| 登记面 | `spec/ub.md` §2.5（S5-4 落地注记——显式假设登记＋升级路径）＋§1 T4b 注记行；`spec/semantics.md` §4.3 S5-4 注记＋§8 S5 行；`spec/REQ-registry.md` REQ-110（UB-10）承接任务列；`spec/freeze-manifest.md` 冻结指纹重生成（`spec/ub.md`/`spec/semantics.md` 在册——SCOPE 41 不变）＋记录行 |
| 工具面 | `lean/verify_axioms.lean` 增 `#print axioms` 条目；`lean/check.sh` 模块序不变（Provenance 已在册） |

## 二、验证（同批可复跑）

| 命令 | 输出关键行 | 结果 |
|---|---|---|
| `LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh` | `PASS lean: L3 + T4a foundation + CoreLang (no sorry, no sorryAx)` | PASS（54 模块） |
| `#print axioms LSys.rtt_v1_subset_tree_borrows_registered` | `depends on axioms: [LSys.TBaccepts, LSys.rtt_v1_subset_tree_borrows]` | 公理披露（见 §三） |
| `PATH=$PWD/.tools/lean/lean-4.6.0-windows/bin:$PATH LEAN_PATH=$PWD/lean python tools/theorem-check` | `theorem-check: PASS (the recipe's faces)` | PASS |
| `bash tools/check-docs.sh` | `doc-lint: 182 files, 0 errors, 0 warnings`；`freeze-hash: PASS (41 files...)`；`dag-check: PASS`；`req-registry: PASS` | PASS |
| `python tools/conformance-run` | `SUMMARY PASS (accept=39, reject=59, warn=7, checker-spike=4+15, pending=0)` | PASS（回归） |

## 三、诚实披露（公理与边界）

- **公理**：`rtt_v1_subset_tree_borrows_registered` 依赖两个**用户显式公理**
  `[LSys.TBaccepts, LSys.rtt_v1_subset_tree_borrows]`——无 `sorry`/`sorryAx`；
  两公理即决策 8 登记的「对齐声明」本身（不是偷懒的 sorry）：TB 语义外部化，
  库内无从证明；登记为公理＝义务入册且机器可见，升级时整体替换为真证明；
- **边界**：本片不声称「RTT v1 ⊆ TB 已证」——D41 的构造性包含是设计意图
  （`spec/ub.md` §2.5 原文口径不变），S5-4 把它从「口头意向」升为「机器可见的
  显式假设」；`Witness` 仍是输入（契约义务属 `H-LS-4`，Out-of-scope 不变）；
- **Lean 4.6 怪癖留痕**：`axiom TBaccepts : (p : Prov) (ac : Access) → Prop` 的
  binder 注解形 elaboration 失败（unknown identifier 'p'）——改 curried 形
  `Prov → Access → Prop` 通过（与 S4-15 记录的嵌套 tactic 怪癖同族的构建限制）。

## 四、升级路径（决策 8）

1. 官方 Tree Borrows 模型就绪（外部模型不在库内，移植依赖其稳定性——与
   S5-3 Iris 升级路径同款约束）；
2. 移植 TB 判定入 `Provenance.lean`（替换 `TBaccepts` stub）；
3. 以真包含证明替换 `rtt_v1_subset_tree_borrows` 公理（`#print axioms` 随之
   收敛为常规内核公理）；
4. 触发复核点：S5-11 自举 readiness 评估（S5 后）或所有者另裁。

RESULT=PASS（RTT⊆TB 对齐声明显式登记落地：机器可见公理＋升级路径在册；UB-10 oracle 收口确认）
