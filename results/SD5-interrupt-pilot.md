# SD5 · 中断处理试点（可注入 IRQ 模型＋ISR 语义面）——批次报告

> **任务**：SD5（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 第五里程碑；试点二：中断处理，`spec/ub.md §3` UB-7 面／`00 §9` 冻结面）；
> commit：`b12dbcd`（G5-07 证据绑定）。
> REQ 锚 **REQ-019**（`E-LS-IRQ`，任务号 **SD5** 经 REQ-registry 承接任务列在册）。
> **实现提交**：`b12dbcd`（feat，9 文件）。
> **交付日**：2026-12-11（solo）。
> **上位契约**：`00 §4.7` 规则 4（ISR 签名：`Irq` 效果必须上签名）／`00 §5.7`（`#[irq(level = 1)]` 声明形）／`spec/ub.md §3` UB-7（运行期 oracle：trap＝定义行为 abort）／07 §3.2（试点二：中断处理，R3）。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **检查器 ISR 声明面**（新站点） | `#[irq(level = N)]` 声明：level 合法性（封闭 0..=7／level 参数畸形）＋ISR 签名必含 `eff(Irq)`（`00 §4.7` 规则 4）——`E-LS-IRQ` 新站点（既有锁 rank 站点之外）；frontend fn 级 attrs 携带落地（此前 fn 项 attrs 被解析后丢弃——ISR 声明对检查器不可见的同型根因，SD2 top_attrs／SD3 Item::Extern 同族） |
| **解释器 IRQ 注入模型** | ISR 声明注册 level→handler；`raise_irq(level, arg)` 内建注入点派发该 level 的 ISR 当帧调用（硬件 raise 点的同步孪生；单线程模型下「异步」＝在注入点同步发生）；未注册 level trap（诚实出口） |
| **UB-7 面结论** | 除零/非法移位运行期 trap＝**定义行为 abort**（解释器既有行为确认＋selftest 探针实证；oracle＝退出码与 abort 一致，非未定义结果）——`spec/ub.md §3` UB-7 条款在解释器面成立 |
| **试点语料**（`dossiers/irq/`） | 正例：两次 IRQ 注入——ISR 各增量一次共享计数器，主循环分别观察到 1、2（注入点之间状态可观察＝中断域共享可见性）——checker ACCEPT＋解释器注入差分 agree（返回 3） |
| **双例齐** | 试点对（accept 注入差分＋reject ISR 缺 `eff(Irq)` 拒）＋conformance 负例 `E-LS-IRQ-isr-no-eff.ls`（新站点的机器面） |
| **砍单项**（08 §6） | 抢占时序（ISR 抢占主循环的交错语义）不在解释器单线程面——真交错随 T2 spawn 面（S1）；本试点验证注入点的**状态交换语义**，非抢占调度（试点边界内） |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `tools/ls-sem/src/frontend.rs` | 实现 | `FnDef.attrs` 字段＋`parse_fn(attrs)` 接线（fn 项 attrs 此前解析后丢弃） |
| `tools/ls-sem/src/surface.rs` | 实现 | `FnDef.isr_level`；`conv_isr_level`（`#[irq(level = N)]` 提取）；`check_isr_decl`（level 封闭／`eff(Irq)` 必在签名→`E-LS-IRQ`）；`raise_irq` 内建调用 |
| `tools/ls-sem/src/interpreter.rs` | 实现 | `InterpState.isrs` 注册表；`load` ISR 接线；`raise_irq(level, arg)` 注入派发（未注册 trap）；selftest +2 探针（UB-7 除零 abort／IRQ 注入派发） |
| `dossiers/irq/accept.ls` | 试点正例 | 两次注入——共享计数器增量 1、2 分别被主循环观察（返回 3） |
| `dossiers/irq/reject.ls` | 试点负例 | ISR 缺 `eff(Irq)`——`E-LS-IRQ` 声明面站点拒 |
| `dossiers/irq/README.md` | 档案 | 站点表／注入模型／中断域风险结论 |
| `tests/conformance/reject/E-LS-IRQ-isr-no-eff.ls` | 负例 | 新站点的机器判定面 |
| `tests/conformance/README.md` | 登记 | reject 45→47（＋SD5 新站点＋SD4 补登）＋双例行＋迁移记录 |
| `tools/fmt-idem` | 门禁 | EXPECTED_TOTAL 随批（176） |

## 3. 实现设计要点

- **attrs 携带链**：frontend `parse_fn(attrs)`（top_item 解析的 attrs 此前在 program() 组装时丢弃）→ `FnDef.attrs` → conv `conv_isr_level` → `FnDef.isr_level` → `check_isr_decl`——与 SD2（top_attrs）／SD3（Item::Extern）同族的「解析了但没接线」根因第三次现形，随批接线；
- **level 封闭集**：0..=7（`00 §5.7` 形参面）——越界或畸形 level 在声明面拒（`E-LS-IRQ`），不静默接受；
- **`eff(Irq)` 必在签名**：ISR 签名的效果面校验（`00 §4.7` 规则 4）——缺 `Irq` 效果的 ISR 是「会跑但没声明中断身份」的隐患，声明面即拒；
- **注入派发**：`raise_irq(level, arg)`＝内建调用——查 `isrs` 注册表 → `call_function(handler, [arg])`（普通帧调用；参数＝注入上下文——硬件上由设备状态提供，单线程模型由调用点传参）；ISR 与主循环经共享原子单元格交换状态（借用突变对注入点可见）；
- **UB-7 实证**：除零 trap（`InterpResult::Trap`）＝定义行为 abort——selftest 探针断言 trap 而非 panic/未定义值；oracle 面（退出码）可断言。

## 4. 差分裁决（DoD7 面）

试点正例 `dossiers/irq/accept.ls`：checker accept（ISR 声明面合法：level 1＋`eff(Irq)` 在签名）＋解释器 ok（两次注入派发，计数器 1→2，返回 3）→ agree-both-accept（83，SD4 时 81）。试点负例 `reject.ls`／`E-LS-IRQ-isr-no-eff.ls`：checker reject（`E-LS-IRQ`）——解释器对此静态站点无面（ISR 声明校验是检查器独有规则）→ static-gap 家族。**零分歧**。

## 5. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 三态判定 | `python tools/conformance-run` | **PASS**（accept=25, reject=47, warn=1, spike=4+15） |
| 2 | ls-sem 单测＋selftest | `cargo test` / `ls-sem selftest` | **73 passed / 0 failed**；selftest PASS（interp +2 探针） |
| 3 | 差分零分歧 | `python tools/diff-check` | **PASS**（agree 83/127；disagree=0） |
| 4 | 双例机断 | `python tools/corpus-coverage` | **PASS**（impl=41，negative-covered=39，豁免 2） |
| 5 | RED 时序 | `python tools/red-timing` | **PASS**（violations=0——SD4 feat 补登机器面负例后全绿） |
| 6 | 词法幂等 | `python tools/fmt-idem` | **PASS**（176/176） |
| 7 | trailer 门 | commit 时 hook | **PASS**（Task-Id SD5 经 REQ-019 承接列在册） |

## 6. 中断域风险结论（S0″ 验证面，如实登记）

1. **可表达性**：中断域在安全子集内可表达（试点零 unsafe）——ISR 声明、注入派发、共享交换三面齐备；
2. **异步性的诚实边界**：单线程模型下注入是同步的——「ISR 抢占主循环」的交错语义不在解释器面（真交错随 T2 spawn，S1）；本试点验证**注入点的状态交换语义**（ISR 前后共享可见性），非抢占时序——结论登记为「中断域语义可表达可模拟，抢占时序待 S1」；
3. **UB-7 oracle 成立**：除零 trap＝定义行为 abort——运行期 oracle 可断言（退出码），S8 冻结面的 UB-7 条款在解释器面成立（非「未定义结果」）；
4. **声明面先于运行面**：ISR 声明违规（缺 `eff(Irq)`／level 越界）在检查器声明面即拒——AI 生成面高频笔误（忘了 Irq 效果）的静态拦截点，与 SD3 的 abi 串校验同款价值。
