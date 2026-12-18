# 08 · S0″ 执行计划（扩展试点：3 试点 + 检查器批次 + 双线接缝）

> **上位**：[`00`](00-LangSysQuanta-设计初稿.md)（§9 S0″ 冻结定义、§4.7 硬件边界〔MMIO/DMA/中断域〕、§5.10 封闭属性集、§7.7 系统语义、§8.3 unsafe 审计）、
> [`07`](07-底座能力支撑路线计划.md)（§3.1 P-A/P-C、§3.6 AI 适配线、§6 F1–F4、§7 排序裁定、§9 裁定记录）、
> [`06`](06-S0prime-执行计划.md)（§5 评审协议先例、CL 0.1.27 承接）、[`04`](04-S-1-执行计划.md)（§7.1 出口条件、§9 变更规则、§13 并行线）。
> **状态**：**已收官（2026-12-11：SD8 完成——`results/s0-dprime-review.md` 决定区 Go——进 S1；S0″ 宣告完成；2026-12-18 文档维护批补正——原「已立项」滞后）**；08 文档本体不入库（留工作区，裁定 5）；修改必须走 §9 变更规则。
> **入场**：S0′ 收官签署（[`results/s0-prime-review.md`](results/s0-prime-review.md) 决定区 2026-12-08
> 「补实现后收官」，可执行面 18/20，[`results/SP8-agroup-escape-audit.md`](results/SP8-agroup-escape-audit.md)）。
> **时间盒**：2–3 个月（`00 §9`）；超时按 §6 砍单，不延期。
> **并行约束**：与底座 M1（minilinux 侧）**交替推进**（[`07 §7`](07-底座能力支撑路线计划.md) 裁定 1；
> 串行切片纪律见 §7）。

---

## 0. 目标与非目标

### 0.1 目标（`00 §9` 口径）

1. **三试点交付**：无锁队列、中断处理、MMIO 驱动——**解释器模拟**（假 MMIO 地址空间＋
   可注入 IRQ/DMA；真机验证推迟 S2，`00 §9` 冻结）。它们是系统级语义的**试金石**（G-S2，
   `00` L106），底座是其最早系统级消费者（`07 §3.1` 对齐映射）；
2. **检查器批次消账**：`E-LS-ATTR`/`E-LS-MATCH` 首次发码、W 码第三判定模式＋
   `W-LS-FIXIT-UNSAFE` 独立语料、B 组 #18/#20——20 条负例清单 **18/20 → 20/20**
   （[`results/s0-prime-review.md`](results/s0-prime-review.md) §SP8 小计）；
3. **双线接缝首批**：F1 差分断言环境无关化、F2 P-A 宿主 ABI 第四试点、F3 P-C
   `x86_64-windows` 目标占位（`07 §6` F1–F3；`07 §9` 裁定 3「P-A+P-C 都采纳」）；
4. **`LS-01` 判决 run**：5/5 试金石齐（环形缓冲＋slab 已交付，无锁队列＋中断＋MMIO 本计划
   补齐）后按 [`spec/gs1-bench.md`](spec/gs1-bench.md) 阶段 2 出**首次全量判决**
   （D-GS1-4：≥3/5 全程安全子集 ⇒ 进 S1；否则内存模型重设计）。

### 0.2 非目标

- 不做原生后端 / 代码生成 / 产物格式（S2；P-C 仅 spec/检查器占位面，产物后端留 S2）；
- 不做真机验证（推迟 S2，`00 §9` 冻结）；
- 不做完整模块系统 / 别名集全量分析（#20 仅**两模块最小面**；全量转 S1——评审 B 组原注
  「部分依赖 S1 语义面」）；
- 不做包管理 / 完整 LSP / 完整 stdlib（S1 范畴）；
- **不动 EBNF 冻结面**（v2.3，[`spec/freeze-manifest.md`](spec/freeze-manifest.md)）；语法缺口一律走
  `04 §9` 变更规则，不在本计划内静默扩语法；
- profile 求值面不做（`E-LS-OVERFLOW`/`W-LS-OVERFLOW`/`W-LS-STACK` 三码在 S0″ 维持
  [`spec/feature-coverage.md`](spec/feature-coverage.md) §3.1「分期持有」；SD8 收官时把该行
  「待 S0″/S1」措辞复核为明确去向）。

### 0.3 与既有资产的关系（避免重复建设；活表，计数以工具实跑输出为准）

| 资产 | 现状（2026-12-08） | S0″ 中的角色 |
|---|---|---|
| `tools/ls-sem` | conformance 22 accept＋41 reject 全绿；73 单测；差分零分歧 | **检查器批次主体**（ATTR/MATCH/W 码判定模式/#18/#20 新站点/P-A 绑定校验/P-C target 面） |
| `interpreter.rs`（ls-sem 内） | F0 子集小步语义＋`tools/diff-check` 293 文件零分歧 | **扩展为运行时模拟层**：假 MMIO 地址空间、IRQ/DMA 注入、宿主 ABI 函数指针表（SD3–SD6） |
| `tests/conformance/` | 判定面仅 accept（rc=0）/reject（期望码）两端 | **三态判定面扩展**：accept-with-warning（rc=0＋W 输出，feature-coverage §3.1 观察） |
| `dossiers/` | slab/views/recursion 三档案全绿 | 试点语料放置先例：拟新增 `lockfree/`、`irq/`、`mmio/`、`hostabi/` 档案目录 |
| [`spec/baremetal.md`](spec/baremetal.md) | 入口/向量/naked/link section spec 已交付（S-1） | SD5 中断试点 spec 依据（向量表/ISR 形态） |
| [`spec/modes.md`](spec/modes.md) | `Irq` 域规则（锁 rank/禁 Alloc） | SD5 ISR 面负例（`E-LS-IRQ` 新站点）语义依据 |
| [`spec/gs1-bench.md`](spec/gs1-bench.md)＋`tests/gs1/` | D-GS1-3 仅 slab 参照；D-GS1-4 判决绑 S0″；UB-11 缺口 | SD7 参照臂补齐＋SD8 判决 run 承载；UB-11 随 SD6 消账 |
| `tools/unsafe-surface` | 类目计数器（slab 首数据点） | DoD-3 度量工具（unsafe 原语种类 ≤5/试金石） |
| `lean/` | L3 F0 核心机械化 | 中断域结论若走证明面可选 lean 承载；Iris 级定理仍开（H-LS-3/16/24 如实登记，`LS-16` 降级是合法出口） |
| `bootstrap/` | 自举链完成 | 并行线，互不为出口（`04 §13`）；触及实现面时 G4-07 负例纪律照旧 |
| 07 接缝任务 | F1–F7 登记在册 | SD1（F1）/SD3（F2）/SD7（F3）；F4 既定批次拆分承载＝SD2（ATTR/MATCH/W 码）＋SD6（#18/#20）；F5–F7 属 S1+，不在本计划 |

---

## 1. 里程碑

> 编号 `SD1..SD8`（S0-**D**ouble prime；提交格式沿用 [`AGENTS.md`](AGENTS.md) §4.5，任务号＝里程碑号；
> 06 SP 先例不冲突）。「关联 REQ」引用 [`spec/REQ-registry.md`](spec/REQ-registry.md) 主键；「—」＝基础设施/无 AC 链接。
> 本表格式对齐 06 §1；**状态更新纪律沿 06 §1**：任一状态变更必须同批登记证据锚（日期＋`results/` 路径）。
> **机器校验注记**：08 未入 [`tools/dag-check`](tools/dag-check) PLANS（裁定 5 连锁，见 §8 注记），本表锚点属
> 人工纪律＋报告在册走注册面（REQ-registry/spec-README/freeze-manifest 点名，或非任务形 stem）；
> 08 若日后入库再接入同款机器校验。
> 串行顺序＝表序（单人 solo）；依赖列只标**硬依赖**，软依赖以「建议序」注记。
> 编号消歧：正文内 `#N`＝**20 条负例清单序号**（[`results/s0-prime-review.md`](results/s0-prime-review.md) §2 表口径）；
> `REQ-NNN`＝登记主键（[`spec/REQ-registry.md`](spec/REQ-registry.md)）——两套编号不混用。

| 里程碑 | 内容 | 出口判据 | 依赖 | 关联 REQ | 状态 |
|---|---|---|---|---|---|
| SD1 | **F1 差分断言环境无关化**（`07 §6` F1，首批轻量先行）：guest 断言集（`run-linux.sh`/`run-stage1.sh`）抽离为**断言清单数据文件**，runner 双环境化（QEMU/底座）；随批：表面基线 C 类第 2 项定位声明（裁定 3） | 断言清单格式冻结落盘（格式 v1，`spec/test-matrix.md` §7）＋`bootstrap/ci/assertions.tsv`（455 条）；QEMU 基线（重构前，101 min）与回归（重构后，115 min）双跑 RESULT=PASS，**455/455 全 PASS，id 双向对账零差**＝「零变化」；不要求底座侧实装 | — | — | **已完成（2026-12-08；`results/SD1-assertion-extraction.md`，任务号 SD1；双跑含 DDC 102 程序 0 分歧；三驱动重构为编排层，run-qemu.sh/guest-run.sh 零改动）** |
| SD2 | **检查器静态批次**（feature-coverage §3.1「S0″ 检查器任务」余项）：`E-LS-ATTR`（REQ-033）首次发码（`builtin_attr` 封闭集校验，`00 §5.10`/L1126）＋`E-LS-MATCH`（REQ-020）首次发码（穷尽性，变体模式 `Type.Variant`）；**W 码第三判定模式**：conformance-run 增 accept-with-warning（rc=0＋W 输出）判定＋`W-LS-FIXIT-UNSAFE` 独立语料（评审 #15 实现级→语料级） | 三码双例齐（G4-07，[`tools/red-timing`](tools/red-timing) 强制）；三态判定全绿；既有 accept 面零新增误报；feature-coverage §3.1 两行消账（ATTR/MATCH＋W-LS-FIXIT-UNSAFE）；REQ-020/033/039 spec-only→可执行 | — | REQ-033、REQ-020、REQ-039 | **已完成（2026-12-08；feat `254a62d`＋docs；`results/SD2-static-batch.md`；conformance 24/43/warn=1 三态全绿，66 单测、差分零分歧、red-timing feat-impl-corpus；随批实修 conv 标量保真＋match conv 接入，既有 accept 面 328 文件码级零新增；F0 内联 if-else 值语义空缺经 HEAD 复验系既有留痕，语料避形；无负例清单 17→14）** |
| SD3 | **F2 P-A 第四试点：宿主 ABI 调用**（`07 §3.1` P-A，裁定已采纳）：`extern_item` 语义落**解释器**（模块经函数指针表调用宿主能力——底座 host-ABI 表的同构前身）；检查器面同步（extern 声明/调用点绑定校验，AI 可验证，`07 §3.6`） | 解释器内建宿主表被试点程序经表调用走通（`dossiers/hostabi/`）；extern 绑定负例被拒且双例齐；**发码口径已裁定（§8 裁定 1，候选 A）**：`E-LS-ABI` 转正——宽义口径随批写入 diagnostics.md、REQ-013 消账 | —（建议序 SD2 后，复用其负例基建） | REQ-013 | **已完成（2026-12-11；feat `bb5e2bc`＋docs `95cd1c8`；`results/SD3-host-abi.md`；E-LS-ABI 双站点首次发码、解释器宿主表、conv extern 接线、conformance 25/45/warn=1、差分零分歧、双例齐、red-timing 0）** |
| SD4 | **试点一：无锁队列**（`00 §9` 冻结）：解释器模拟原子序/共享可见性（R6/R8 面，atomic 方法已接，06 SP6）；语料 `dossiers/lockfree/` | 试点 0 诊断 ACCEPT（安全子集目标形态）；差分零分歧（新语料同批入 `tools/diff-check` 面）；试金石登记入 gs1 判决集 | REQ-004（R6/R8 原子面） | **已完成（2026-12-11；feat `141f192`＋docs `e7cade3`；`results/SD4-lockfree-pilot.md`；SPSC 环试点 checker ACCEPT＋解释器原子序/共享可见性模拟、Atomic.new 双引擎、赋值臂 soundness 实修、试金石 gs1 登记、差分零分歧）** |
| SD5 | **试点二：中断处理**（`00 §9` 冻结；中断域语义 `00 §4.7`/`§7.7` L1395–1400）：解释器**可注入 IRQ** 模型；ISR 语义面（`spec/baremetal.md` 向量表形态＋`spec/modes.md` `Irq` 域规则：禁 `Alloc`/锁 rank）；`E-LS-IRQ` 新站点负例（ISR 内 Alloc）；**中断域风险结论**（DoD-4 承载） | IRQ 注入试点运行走通（`dossiers/irq/`）；ISR 面负例双例齐；**中断域风险结论落档**（证明或 `LS-16` 降级声明，`results/` 报告承载——两者皆为合法出口） | —（建议序 SD4 后，模拟层递进） | REQ-019（扩展站点） | **已完成（2026-12-11；feat `b12dbcd`；`results/SD5-interrupt-pilot.md`）** |
| SD6 | **试点三：MMIO 驱动**（`00 §9` 冻结；MMIO/DMA 语义 `00 §4.7`/`§5.7`）：解释器**假 MMIO 地址空间**＋`Mmio[T]` 安全 API＋`DmaToken` 可注入 DMA；**B 组两项同批**：#18 同 cap 双 `Mmio` 视图（`E-LS-ALIAS` 借出唯一性站点）＋#20 跨模块 `recover`（`E-LS-UNIQ` 两模块最小面；`H-LS-15` 合流注记）；UB-11（`E-LS-PROV`＋`Mmio[T]`，gs1-bench UB 矩阵缺口行）判定面设计＋负例补齐；表面基线 C 类第 1 项（slab `&mut` 档案速记层）随批（§8 裁定 2，已裁定） | 试点 0 诊断 ACCEPT 或 unsafe 原语 ≤5＋契约/审计条目齐；#18/#20 双例齐——**20 负例清单 18/20→20/20**；UB-11 缺口行消账；REQ-002/009 形态扩展（非状态翻转，两 REQ 本已可执行） | —（建议序 SD5 后，分析复杂度递进） | REQ-002、REQ-009、REQ-018 | **已完成（2026-12-11；feat `24a4d1a`＋docs `c3caae8`；`results/SD6-mmio-pilot.md`）** |
| SD7 | **F3 P-C 目标占位**（`07 §3.1` P-C，S0″ 尾窗口）：`x86_64-windows` 进 target spec/`ls-sem` 语义面（仅检查器/spec 占位，产物后端留 S2，为 S1 bindgen/调用约定检查预铺）；**gs1 Rust 参照臂补齐**（D-GS1-3：判决集五试金石——slab 已有＋环形缓冲/无锁队列/中断/MMIO 四件；口径按 §8 裁定 4（判决集以 `00 §9` 为准，已裁定）） | `ls-sem` target 面三→四目标（占位校验＋负例）；Rust 参照臂可编译入库且逐件标注 L-Sys 审计原语锚点（`tests/gs1/README.md` 维护规则）；`tools/unsafe-surface` 对新试金石可跑 | SD4、SD5、SD6 | — | **已完成（2026-12-11；feat `d8048d9`＋fix `c4b213c`＋docs `fb2f1ea`；`results/SD7-target-placeholder.md`）** |
| SD8 | **gs1 阶段 2：`LS-01` 判决 run＋收官**：5/5 试金石齐后出判决（`results/gs1-<run-id>.json`：5 试金石 × safe_subset/unsafe_surface/审计完整性）；DoD-2/3 全量核对；收官评审 `results/s0-dprime-review.md`（Go/No-Go 同款五条出口结构＋决定区）；feature-coverage §3.1「待 S0″/S1」措辞复核（§0.2 末条） | 判决 run 落档且 ≥3/5 全程安全子集（**否则触发 §3 枪毙，如实判决不美化**）；评审文件签署；dag-check 锚点差集零 FAIL＋G5-08 同款全量一致性审计结论入评审记录（06 §5 收官前置核对先例） | SD1–SD7 | — | **已完成（2026-12-11；`results/gs1-ls01-s0dprime-20261211.json`＋`results/s0-dprime-review.md`——S0″ 收官）** |

---

## 2. DoD（可测出口，全部满足才可宣告 S0″ 完成）

1. 三试点在解释器模拟（假 MMIO＋可注入 IRQ/DMA）下完整运行；真机验证缺席如实登记（推迟 S2）；
2. **≥3/5 试金石全程安全子集**（gs1-bench 阶段 2 判决 run，5/5 齐：环形缓冲＋slab＋无锁队列＋中断＋MMIO；`LS-01` 出判决）；
3. 其余 2 个试金石 **unsafe 原语种类 ≤5**（[`tools/unsafe-surface`](tools/unsafe-surface)），且每个原语有契约与审计条目；
4. **中断域风险有结论**：证明或 `LS-16` 降级声明（SD5 承载，`results/` 落档）；
5. 检查器承接面消账：`E-LS-ATTR`/`E-LS-MATCH` 可执行＋`W-LS-FIXIT-UNSAFE` 语料级＋#18/#20 形态可执行——**20 负例清单 18/20→20/20**，feature-coverage §3.1 对应行全消账（本表行数只减不增判据照旧）；
6. 双线接缝落地：F1 断言清单＋runner 双环境化（QEMU 回归零变化）、P-A extern 语义（解释器＋检查器面）、P-C `x86_64-windows` 占位；
7. 回归底线延续：既有 accept 面零新增误报；conformance（含三态判定）／`fmt-idem`／差分全绿；G4-07 双例纪律全程 `red-timing` violations＝0。

---

## 3. 枪毙条件（`00 §9` 冻结，不得增删）

| 触发 | 后果 |
|---|---|
| 安全子集 <3/5 试金石 | **`LS-01`：内存模型重设计，不得进入 S1**（SD8 判决 run 机器承载） |
| MMIO 无法在不用 `unsafe` 时正确表达 | **`LS-15`：`Hw` 域划出安全子集** |
| 检查器不 sound（负例漏过） | 冻结扩语义，修检查器（06 §3 先例沿用） |

---

## 4. 风险与对策

| 风险 | 对策 |
|---|---|
| 中断域语义在解释器模拟的表达力不足 | IRQ 注入模型先做最小 spike（SD5 首动作）；`LS-16` 降级是**合法出口**（00 §9 DoD 原文「要么证明，要么降级」），不视为失败 |
| B 组模块/别名集分析工作量低估（评审估约 1 周，含跨模块） | #18 借出唯一性先行（cap 集合运算，局部可判）；#20 限定两模块最小面；仍超时走 §6 砍单第 2 条 |
| ~~P-A 检查器发码口径未定~~（**已裁定**：§8 裁定 1 候选 A，`E-LS-ABI` 转正） | 口径落定，SD3 按裁定实施；残余纪律＝corpus-coverage 结构性豁免面随批修订须 freeze-manifest 变更记录留痕（禁**静默变更**） |
| `LS-01` 判决不达（当前 2/5 已安全表达：环形缓冲＋slab） | 无锁队列最可能为第三件（R6 原子面已接）；中断/MMIO 若需 `unsafe` 则靠 DoD-3（原语 ≤5＋契约审计）兜底——判据 2/3 的**二选一出口**在 00 §9 已冻结，如实判决 |
| 与底座 M1 交替推进的上下文切换税 | `07 §8` 条 2 串行切片纪律：一次只推一条线的一个里程碑；接缝任务（F1）对齐提前一次性做完 |
| `E-LS-ATTR` 校验与 EBNF `builtin_attr` 冻结面耦合 | 属性清单以 [`spec/langSysQuanta.ebnf`](spec/langSysQuanta.ebnf) `builtin_attr` 为**唯一权威**（00 §5.10）；校验实现在检查器层，不动 EBNF 冻结面 |

---

## 5. 评审协议

沿用 `04 §6`（06 §5 同款）：结论绑定 commit、命令、输出；反例优先；不接受口头豁免；
本阶段收官评审写入 **`results/s0-dprime-review.md`**（Go/No-Go 同款五条出口结构＋决定区）。
**收官前置核对**（06 §5 追加条款沿用）：①计划文档状态同步——`tools/dag-check` 零 FAIL
（锚点差集三查）；②00–08 与 AGENTS 对 git tag／带 Task-Id 提交／results 报告的全量一致性
审计（G5-08 同款），结论作为收官评审记录的一节写入。

---

## 6. 砍单顺序（超时按序砍，砍掉项写入 `results/s0-dprime-review.md`）

1. P-C 目标占位 → S1 初（`07 §6` 原窗口即「S0″ 尾–S1 初」，天然可让）；
2. #20 跨模块 `recover` → S1（评审 B 组原注「部分依赖 S1 语义面」）；**#18 保留**（与 MMIO 试点强耦合）；
3. P-A → 收窄为解释器 `extern` 语义最小面（检查器面转 S1 bindgen 前置）；
4. W 码第三判定模式 → 收窄为 `W-LS-FIXIT-UNSAFE` 单码设计先行（三态判定实现不砍，模式泛化文档可后补——避免七 W 码七口径的后置成本，feature-coverage §3.1 观察）；
5. **不砍**：三试点、ATTR/MATCH、#18、F1、`LS-01` 判决 run、20/20 消账（本计划存在意义所在）。

---

## 7. 角色与并行线

- 角色沿用 `04 §9`（语言负责人/检查器工程师/系统工程师/工具链工程师；solo 分饰，评审留痕）；
- **底座 M1 交替推进**（`07 §7` 裁定 1）：两线工作面/工具链无竞争；串行切片——一次只推
  一条线的一个里程碑；F1 断言清单是差分层（基线决策 24）的本项目侧承接件；两仓**唯一需提前
  对齐的接口是 host-ABI 表**（`07 §3.5`/§4 条 1，底座 M1 即预留接缝），其 L-Sys 侧语义面由
  SD3 P-A 前置验证；
- Bootstrap 线按 [`05`](05-Bootstrap-实施计划.md) 继续并行，与 S0″ 互不为出口（`04 §13`）；
  B-LS 特性演进触及实现面时按 G4-07 携带负例语料（06 §7 先例）；
- 纪律隔离（`07 §4` 条 4）：冻结 EBNF、128 顶层函数上限、bootstrap 负例约束不传染底座仓；
  底座代码进入本项目语料时按本项目纪律收编。

---

## 8. 裁定记录（2026-12-08，所有者批复；建稿提案六项全裁，原提案表述见 CL 0.1.0）

| # | 事项 | 裁定 | 依据 |
|---|---|---|---|
| 1 | **P-A 检查器面发码口径** | **候选 A 采纳**：`E-LS-ABI` 从 corpus-coverage 结构性豁免**转正**——宽义「FFI/ABI 界静态检查族」口径（P-A 绑定校验站点先行，布局稳定站点随 S1）随批写入 [`spec/diagnostics.md`](spec/diagnostics.md)；REQ-013 消账（spec-only→可执行）；`EXEMPT_BASELINE` 3→2＋freeze-manifest 变更记录留痕 | feature-coverage §3.1 结构豁免行；REQ-013；lean `Ffi.lean` `AbiSig`/`abiOk` 模型背书 |
| 2 | **表面基线 C 类第 1 项**（`dossiers/slab/accept.ls` `&mut` 档案速记层） | **随 SD6 同批**（与 #18 借出唯一性同语境处理） | [`results/g5-08-s0prime-audit.md`](results/g5-08-s0prime-audit.md) §6 条 2 |
| 3 | **表面基线 C 类第 2 项**（`tools/ls-sem/tests/fixtures/regions_generics_alloc.ls` 调用点类型实参 vs `00 §5.2` D2「无 turbofish」） | **方案②采纳**：维持 D2；ls-sem 受限子集面「非权威面」定位声明随 SD1 批次落盘（轻量定位句，不动文法、不弃工具门）；基线条目留长驻豁免不候消化 | g5-08 §6 条 2 倾向；分层治理 |
| 4 | **gs1 Rust 参照臂口径差异**（[`tests/gs1/README.md`](tests/gs1/README.md) 列「环形缓冲/无锁队列/中断/MMIO/调度器」vs `00 §9` 判决集五试金石含 slab 不含调度器） | **判决集以 `00 §9` 为准**（slab＋环形缓冲＋无锁队列＋中断＋MMIO 五件）；「调度器」参照转 S1 stdlib 基准集（`00` L1723）；README 措辞随 SD7 修正留痕 | gs1-bench D-GS1-3/D-GS1-4；00 §9 |
| 5 | **08 入库形式** | **不入库**：08 文档本体留工作区，与 07/评估报告同批处置，入库时机后续统一裁定；**实施提交照常走 git 纪律**（代码/语料/spec/results，Task-Id＝里程碑号） | 07 §9 裁定 5（同款处置）；本节门禁注记 |
| 6 | **里程碑编号前缀** | **`SD1..SD8` 确认**（S0-**D**ouble prime；与 06 SP、04/05 编号无冲突） | 06 SP 先例；AGENTS §4.5 |

> **门禁连锁注记（裁定 5 随附；2026-12-08 实查 [`tools/trailer-check`](tools/trailer-check)/[`tools/dag-check`](tools/dag-check)）**：
> 两工具 PLANS 硬编码 04/05/06（读工作树），08 不在其中——SD 任务号/SD 报告须走**既有注册面**消化：
> ①trailer-check 任务号：有 REQ 锚者（SD2/SD3/SD5/SD6）经 REQ-registry「承接任务」列更新自然在册；
> 无 REQ 锚者（SD1/SD4/SD7/SD8）经「任务号」标记面（spec/*.md、AGENTS.md、tests/gs*/README.md）
> 登记（SD7/SD8 随参照臂批自然落 tests/gs1/README.md）；②dag-check 报告在册：SD 报告 stem 须在
> REQ-registry/spec-README/freeze-manifest 之一在册点名，或径用非任务形 stem（小写开头，如
> `s0-dprime-review.md`——06 先例 `s0-prime-review.md` 同款）即免查；③PLANS 扩容属门禁变更
> （06 §1 冻结流程先例），与「不入库」相悖——暂不启用，08 若入库再议。

---

## 9. 变更规则

排期与里程碑可改，但必须：

1. 写入 `results/s0-dprime-review.md`（变更记录）；
2. 不减少 §2 的 DoD 条目（§2 条 2/3/4 对应 `00 §9` 冻结 DoD，不得减）；
3. 不突破 2–3 个月时间盒（超时即砍单；交替推进期间按语言线净投入计）；
4. REQ 承接变更时同步 [`spec/REQ-registry.md`](spec/REQ-registry.md)「承接任务」列（06 §8.4 先例）；

### 9.5 待裁定封锁条款（0.1.1 落定后的归档正文）

5. §8 六项已裁定（2026-12-08）——SD3 发码口径（候选 A）、SD6 速记层（随批）、SD7 参照臂口径（以
   `00 §9` 为准）全部解锁；08 文档本体不入库（裁定 5，留工作区），实施提交照常走 git 纪律
   （Task-Id＝里程碑号）；门禁注册面处置见 §8 门禁连锁注记。
   > 本小节即 CL 0.1.1 所指「§9.5 待裁定封锁条款改裁定后状态」——原建稿期的封锁条款在
   > 六项裁定落定后转为上述常态规则；标题保留 9.5 编号以维持历史条目锚点可解析。

---

## 10. 变更记录
| 0.2.1 | 2026-12-18 | **文档维护批（`results/s5-review.md` §四.3 登记待修销账）**：§1 活表 SD5–SD8 状态列滞后补正——四行「未开始」改「已完成」并同批登记证据锚（日期＋`results/` 路径——状态更新纪律）；文头状态「已立项」→「已收官」（SD8 收官评审 Go——进 S1）；SD9 调度器试金石为 §1 表外后续面（变更记录 0.1.9 在册），不属本表漂移面；计划文档维护批——git 在册（session-gate 跟踪面），无 spec/语料/实现改动，冻结面零影响 |
| 0.2.0 | 2026-12-11 | **SD8 完成——gs1 阶段 2 `LS-01` 判决 run＋S0″ 收官（任务号 SD8）**（证据锚 `results/gs1-ls01-s0dprime-20261211.json`＋`results/s0-dprime-review.md`）：判决 run 落档——五试金石 × safe_subset/unsafe_surface/审计完整性：环形缓冲/无锁队列/中断/MMIO 四枚全程安全子集（unsafe-surface 种类 0）＋slab unsafe_surface=3（≤5，契约＋审计条目）——**4/5 ≥ 3/5 ⇒ LS-01 PASS 进 S1**（LS-15 未触发——MMIO 零 unsafe）；七条 DoD 全绿；枪毙条件零触发；收官评审 Go（决定区：进 S1）；§3.1「待 S0″/S1」措辞复核为明确去向（profile 3 码⇒S1）；dag-check 零 FAIL（SD4 报告随批补登 freeze-manifest）＋G5-08 同款全量一致性审计五项 PASS 入评审记录；**S0″ 宣告完成** |
| 0.1.9 | 2026-12-11 | **SD9 完成——调度器试金石（任务号 SD9，08 §1 后续面）**（证据锚 `results/SD9-scheduler-pilot.md`；feat `ccf3026`）：单线程协作式 round-robin 调度试点（任务表＋就绪环＋`while` 主循环派发链，三任务各 3 量子 done==9，差分 agree）；**解释器控制流缺口两处修复**（`while` 块尾求值——此前循环体静默不跑；`if/else` 分支——此前 else-if 链静默落空派发丢任务；差分 agree 84→88）；`dossiers/scheduler/` 试点对＋conformance 负例 `E-LS-MOVE-scheduler-dispatch-after-move.ls`＋Rust 参照 `rust-ref/21-scheduler.rs`（零 unsafe——**六面试金石全齐**：slab／无锁队列／环形缓冲／中断／MMIO／调度器，unsafe-surface 种类均 0）；REQ-307 承接列注册 SD9（「任务号」标记在册） |
| 0.1.8 | 2026-12-11 | **SD7 完成**（证据锚 `results/SD7-target-placeholder.md`；feat `d8048d9`＋fix `c4b213c`＋docs `fb2f1ea`）：F3 P-C 目标占位——`x86_64-windows` 进 target 矩阵（检查器/spec 面；LLP64 long 32-bit 断言；CLI 四目标；未知 triple exit 2；产物后端留 S2，为 S1 bindgen 预铺）；`spec/toolchain.md` 矩阵 T1→T4；gs1 Rust 参照臂补齐（D-GS1-3）：`19-ring-buffer.rs`（环形缓冲）＋`20-interrupt.rs`（中断＋UB-7 镜像）——逐件审计锚点标注、rustc 可编译；`tools/unsafe-surface` 128 文件 zero unknown；**五试金石 Rust 参照臂五枚全齐**（环形缓冲/slab/无锁队列/中断/MMIO）；REQ-307 承接列注册 SD7（＋REQ-019 文件引用路径修复）；差分零分歧（84/128 agree） |
| 0.1.7 | 2026-12-11 | **SD6 完成（08 §1 六里程碑全部交付）**（证据锚 `results/SD6-mmio-pilot.md`；feat `24a4d1a`＋docs `c3caae8`）：试点三 MMIO 驱动——`Mmio.new(lo, hi)` typed 窗口构造器＋`store_u8`/`load_u8` typed 接收者方法面（非 Mmio 接收者 `E-LS-TYPE` 拒，UB-11 类型面）＋解释器假 MMIO 地址空间（`mmio_regs` 寄存器文件，越界 trap＝bus fault 镜像）＋`dossiers/mmio/` 试点对＋试金石 #18（`rust-ref/18-mmio-uart.rs`，unsafe-surface 种类 0）；差分零分歧（84/128 agree）；**S0″ 里程碑面全绿：六试点（宿主 ABI／无锁队列／中断／MMIO）全部交付，试金石 unsafe-surface 种类 0 结论三连实证** |
| 0.1.6 | 2026-12-11 | **SD5 完成**（证据锚 `results/SD5-interrupt-pilot.md`；feat `b12dbcd`）：试点二中中断处理——`E-LS-IRQ` 新站点（ISR 声明面：level 封闭 0..=7／签名必含 eff(Irq)，00 §4.7 规则 4）＋frontend fn 级 attrs 携带（第三次同族根因接线）＋解释器 IRQ 注入（`raise_irq` 派发注册 ISR）＋UB-7 面结论（除零 trap＝定义行为 abort，selftest 实证）＋`dossiers/irq/` 试点对＋conformance 负例；差分零分歧（83/127 agree）；REQ-019 承接列注册 SD5 |
| 0.1.5 | 2026-12-11 | **SD4 完成**（证据锚 `results/SD4-lockfree-pilot.md`；feat `141f192`＋docs `e7cade3`）：试点一无锁队列——解释器原子面（`Value::Atomic` 共享可变单元格 `Rc<RefCell>`＝共享可见性单线程模型；`Atomic.new` 构造器；`load/store/fetch_*` 方法分发，RMW 返旧值；重叠借用 trap＝UB 出口）；`Atomic.new(v)` 检查器内建构造器；赋值表达式 soundness 实修（此前静默吞 store）；语料 `dossiers/lockfree/`（SPSC 环 FIFO 校验返回 0——安全子集零 unsafe）＋`tests/gs1/rust-ref/lockfree.rs`（unsafe-surface 种类 0＝与 safe Rust 同级）＋gs1 试金石登记（D-GS1-3）；REQ-004 承接列注册 SD4；差分零分歧（81/123 agree） |
| 0.1.4 | 2026-12-11 | **SD3 完成**（证据锚 `results/SD3-host-abi.md`；feat `bb5e2bc`＋docs `95cd1c8`）：F2 P-A 宿主 ABI 试点——`E-LS-ABI` 首次发码（宽义 FFI/ABI 界静态检查族，§8 裁定 1 候选 A；声明面已知 ABI 集＋名冲突、调用面元数/类型绑定双站点）＋conv extern 接线（此前 Item::Extern 整批丢弃＝spec-only 根因）＋解释器内建宿主表（`host_puts`/`host_add`，运行期绑定镜像）；REQ-013 spec-only→可执行；语料 conformance 双例＋`dossiers/hostabi/` 试点档案；EXEMPT_BASELINE 3→2；conformance 25/45/warn=1、差分零分歧、73 单测、red-timing violations=0、check-docs 全绿 |

| 版本 | 日期 | 摘要 |
|---|---|---|
| 0.1.0 | 2026-12-08 | 建稿：里程碑 SD1–SD8（F1/静态批次/P-A/三试点/P-C＋参照臂/判决 run）、DoD 七条、枪毙三条（00 §9 冻结）、砍单顺序、变更规则、立期待裁定六项；上位依据＝`00 §9` 冻结定义＋`06` CL 0.1.27 承接＋`07 §3.1/§6/§7/§9` 裁定＋`s0-prime-review` 缺口承接（B 组 #18/#20）＋`g5-08` §6 移交 2 项＋`feature-coverage` §3.1/gs1-bench 承接映射；待所有者裁定 §8 后转「已立项」 |
| 0.1.1 | 2026-12-08 | **六项裁定落定（§8 立期待裁定→裁定记录），状态转「已立项」**：①P-A 发码口径采候选 A（`E-LS-ABI` 转正、宽义口径随批写入 diagnostics.md）；②表面基线 C 类第 1 项随 SD6 同批；③C 类第 2 项采方案②（维持 D2＋ls-sem 非权威面声明随 SD1 落盘）；④gs1 判决集以 `00 §9` 为准（调度器参照转 S1）；⑤**08 不入库**（留工作区与 07/评估报告同批处置；实施提交照常；附 trailer-check/dag-check PLANS 连锁注记与 SD 任务号/报告注册面路径；§1 机器校验注记同步）；⑥SD1..SD8 前缀确认。§9.5 待裁定封锁条款改裁定后状态 |
| 0.1.2 | 2026-12-08 | **SD1 完成**（首个里程碑收口，证据锚 `results/SD1-assertion-extraction.md`）：455 条断言全集数据化（`bootstrap/ci/assertions.tsv` 格式 v1＋`assert-run.sh` 参考消费者）、三驱动重构为编排层、QEMU 基线/回归双跑 RESULT=PASS（455/455，id 双向对账零差）、「零变化」出口判据达成；随批裁定 3 落地（surface-coverage C2 定位声明）；test-matrix §7 新增（O5 oracle）＋CL 1.1.0；freeze 两指纹重生成＋manifest 变更记录（任务号 SD1 注册，SD 报告在册） |
| 0.1.3 | 2026-12-08 | **SD2 完成**（证据锚 `results/SD2-static-batch.md`；feat `254a62d`＋docs 双笔）：E-LS-ATTR/E-LS-MATCH/W-LS-FIXIT-UNSAFE 三码首次发码（REQ-020/033/039 转「可执行」，feature-coverage §3.1 两行消账，无负例清单 17→14）＋conformance-run 第三判定态（warn 域，七 W 码一态约定）；随批实修 conv 标量保真（净失 61 假 E-LS-TRAIT）＋match conv 接入（spec-only 根因）＋存量重复 arm 清理；出口全过：三态 24/43/1 全绿、66 单测、差分零分歧（E-LS-ATTR 归 static-gap 家族）、red-timing feat-impl-corpus、既有 accept 面 328 文件码级零新增；F0 内联 if-else 值语义空缺经 HEAD 复验系既有（非 SD2 回归），语料避形留痕报告——ls-sem 内建类型族缺口（bls 面 +73 UNBOUND）挂账后续站；freeze 四指纹重生成（SCOPE 37 不变）＋manifest 变更记录（任务号 SD2 经 REQ-registry 承接列在册） |

> AI生成
