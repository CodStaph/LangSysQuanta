# spec/cost.md · 成本模型（skeleton）

> **状态**：`skeleton` —— 只写接口与待办；按 [`04 §0.1`](../04-S-1-执行计划.md)，本文件不进 S-1 阶段 DoD。
> **上位**：[`00 §6.10`](../00-LangSysQuanta-设计初稿.md)（成本模型，决策 **D21**）、
> [`00 §5`](../00-LangSysQuanta-设计初稿.md)（`ls cost` 入口）。
> **相关**：`H-LS-9`（与 C/Rust 性能对等——**`Enforced`**，2026-12-21 G4 等量支升格：V6 等量带 8/8 类目＋fannkuch 外部锚，bench-perf 可复跑绑定）、风险 `LS-21`（成本模型与 codegen 脱节——留出面中位 16.4% ＞ 10%，成本表维持 `Protocol`）。

## 接口（最终要定义什么）

| 项 | 说明 | 现状 |
|---|---|---|
| 构造成本表 | 每个语言构造的承诺成本（0 / 1 cmp / 1 volatile load） | `00 §6.10` 已有初表 |
| 内存序映射 | `Order × 目标架构 → 指令` | `00 §6.10` 已有 x86-64 / ARMv8 / RISC-V 表 |
| 最坏情况模型 | ISR 延迟（禁 `Alloc`/`Block` + 锁 rank 上界）、kernel 栈上界、`agent` depth | `00 §6.10` 列出条目，未成文 |
| `ls cost` 规格 | 每函数静态上界的输出格式与判定口径 | **最小面 v1.3**（`tools/ls-sem/src/cost.rs`：按函数一档——构造列 {arith/cmp（含控制点）/load/store/call/atomic/mmio/alloc/idx/scan/str_cmp/str_op}＋循环 iter-open＋协变量位（params/lets/cargs）；v1.3 改动：idx 合列替代 bounds、控制点折叠入 cmp、物化协变量三件；按模块/按 profile 两档未启） |
| 偏差门禁 | `ls cost` 与生成汇编偏差 > 10% ⇒ 成本表降为 `Protocol`（`LS-21`） | **门禁已实装（C2，2026-12-20：`tools/ls-cost-gate`——llvm-objdump -O0 逐函数槽位 × 构造表；校准权重＋留出面复验；首测 32.0%、v1.2 类型感知分列 16.7%、v1.3 改进路径三步（Str 样本面/idx 合列/物化协变量）16.4%，均 ＞ 10% ⇒ 现行表维持 Protocol**——权重表已物理可解释（str_op 25.80/str_cmp 6.21 落汇总量纲）；收尾路径：fit 形态补全/非线性建模） |
| **可判定片段（PCC，S5-7）** | 线性算术义务（容量/索引/界）的 FM 决策核＋region 约束（S5-5 分立）＋扩面闸（不可判定比例 < 50%，LS-18） | **机器核**（`lean/LSys/PCC.lean` 零公理＋`tools/pcc-fragment` oracle 9 实例 PASS；闸实测 30% ⇒ OPEN） |

## 待办

- [x] 可判定片段的机器核（S5-7，2026-12-16）：`lean/LSys/PCC.lean`（FM 交叉项双向定理＋6 oracle）＋`tools/pcc-fragment`（单变量 FM 决策：9 oracle 实例）＋扩面闸实测（`tests/pcc-fragment/` 7 linear / 3 undecidable = 30% < 50% ⇒ 扩面开）；
- [ ] 把 `00 §6.10` 的初表固化为可测 DoD（每条成本的**验证方式**，例如用 `llvm-objdump` 数指令）；
- [ ] 定义 `ls cost` 输出格式（按函数 / 按模块 / 按 profile 三档）——**按函数 v1 已交付**（C1，2026-12-20：`ls-sem cost <file>` 拒绝诊断源；每行 `fn：`<>总数 {arith/cmp/branch/load/store/call/atomic/mmio/alloc/bounds/scan} loops N iter-open calls 边表`；构造→计数口径见 `results/C1-ls-cost.md` §1；按模块/按 profile 未启）；
- [x] 设计 `LS-21` 的 10% 门禁测试（同一份 `tests/conformance` 输入下的成本 vs 汇编）——**已交付（C2，2026-12-20）**：`tools/ls-cost-gate`（fit/tests/负面对照三面；基准面用 tests/bench＋strproc fit 语料；llvm-objdump -O0 逐函数槽位）；随批 cost.rs v1.1（`Array.zeroed` 静态化）＋v1.1.2（`params` 报告位）＋v1.2（类型感知分列：str_cmp/str_op 独立列）＋v1.3（Str 样本面/idx 合列/物化协变量 lets/cargs/match 臂 store/return 字面量——控制点折叠回 cmp）；**首测 32.0%、v1.2 16.7%、v1.3 16.4%，均 ＞ 10% ⇒ 成本表维持 Protocol（H-LS-21 不升格；simple-driver/base 3.6% 首次真 PASS；权重表物理归位）**，实测权重表/升格路径见 `results/C2-ls-21-gate.md`；
- [ ] 定义 `E-LS-MONO-SIZE` 的阈值与诊断负载；
- [ ] 为 `dossiers/slab` 的 O(1) 承诺（C-2）提供成本侧证据模板。

## 不做（本阶段明确排除）

- 不写后端优化策略（属 S2）；
- 不给绝对周期数承诺，只给**相对成本**与**指令数上界**；
- 不对 `agent` profile 的 checked 溢出 trap 做成本建模（属调试路径）。

## Change Log

| 版本 | 日期 | 内容 |
|---|---|---|
| 1.5 | 2026-12-21 | H-LS-9 升格连带登记：头部引用行 Protocol→Enforced（G4 等量支所有者裁定——V6 等量带 8/8 类目＋fannkuch 第 9 外部锚 1.33×/1.41× 落带、bench-perf 可复跑绑定）；LS-21 门禁行维持现状（留出面 16.4% ＞ 10% ⇒ 成本表 Protocol、H-LS-21 不升格，如实注记不阻塞）；登记批＝V6 docs(spec)＋14 号 CL 0.12.7 |
| 1.4 | 2026-12-20 | C2 同批 v1.3 改进路径三步实施：①`tests/bench/strproc/` Str 密集 fit 语料（str_cmp 9→25 位、str_op 7→19 位，纯 str 无 call 形态断共线）；②idx 合列（index 访问块一构造，bounds 列消亡）；③汇编真值驱动物化协变量（lets/cargs/match 臂 store/return 字面量；控制点折叠回 cmp）；两个回退实验如实登记（field→load、ctrl 独立列）；轨迹 16.7→20.7→19.5→16.4，权重表物理归位（str_op 39.51→25.80）但线性天花板实证，16.4% > 10% ⇒ 裁决不变；报告 `results/C2-ls-21-gate.md` §3；不进冻结 SCOPE |
| 1.3 | 2026-12-20 | C2 同批 v1.2 类型感知分列复测：cost.rs 增 `str_sites` pass（str_cmp/str_op 独立列，AST 局部判型＋封闭判据不牵动 checker）＋同批死码清理；权重重解（cmp 0.88/str_cmp 6.51/str_op 39.51，store/const/loops 解出非零）；留出中位 32.0%→16.7% 仍＞10% ⇒ 裁决不变（维持 Protocol，H-LS-21 不升格）；接口门禁行/待办 #4 同步；报告 `results/C2-ls-21-gate.md` §2；不进冻结 SCOPE |
| 1.2 | 2026-12-20 | C2 门禁右侧面：`tools/ls-cost-gate`（-O0 槽位 × 构造表三面门禁）；cost.rs v1.1（zeroed 静态化：store+n → store+1＋loop+1，n 入迭代开放面）＋v1.1.2（params 报告位）；接口表偏差门禁行更新＋待办 #4 销账；首测中位 32.0% ＞ 10% ⇒ 成本表维持 Protocol（H-LS-21 不升格）；不进冻结 SCOPE |
| 1.1 | 2026-12-20 | C1 落地 `ls cost` 最小面 v1（按函数一档：cost.rs 构造计数器＋CLI 子命令，拒绝诊断源与 codegen 同面）；接口表「`ls cost` 规格」状态更新，待办第 3 项标注 v1 已交付；不进冻结 SCOPE |
| 1.0 | 2026-12-10 | 首版 skeleton（S5 批；接口表与待办登记；PCC 可判定片段列后补 2026-12-16 S5-7） |

> AI生成
