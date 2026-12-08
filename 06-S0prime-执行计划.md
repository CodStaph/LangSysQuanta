# 06 · S0′ 执行计划（可执行检查器 + 2 个试点）

> **上位**：[`00`](00-LangSysQuanta-设计初稿.md)（§9 实施路线 · S0′ 定义）、[`01`](01-初稿评审与修订建议.md)（§6.2）、
> [`04`](04-S-1-执行计划.md)（§7.1 出口条件、§9 变更规则、§13 并行线）、[`05`](05-Bootstrap-实施计划.md)（§30 状态汇总）。
> **状态**：**已收官**（0.1.27；S0′ Go/No-Go 签署「补实现后收官」，[`results/s0-prime-review.md`](results/s0-prime-review.md) 决定区 2026-12-08；SP1–SP7 全部完成＋SP8 补实现批次收口，可执行面 18/20）；修改必须走 §8 变更规则。
> **入场**：S-1 五条出口全过（[`results/s1-review.md`](results/s1-review.md)，2026-11-27）。
> **时间盒**：3–4 个月（`00 §9`）；超时按 §6 砍单，不延期。

---

## 0. 目标与非目标

### 0.1 目标（`00 §9` 口径）

先证伪语义，再谈表达力：

1. 把 `tools/ls-sem` 从 S-1 的 surface 原型升级为**可执行检查器**
   （parse → check → diagnose，**不生成代码**）；
2. 用 2 个试点（环形缓冲 `00 §5.9`、slab 分配器）证明「语义可执行、检查器可证伪」；
3. 交付 AI 工作流入口面：结构化诊断 AST patch fix-it、`ls check --format=sarif`、
   LSP 骨架、QEMU quickstart。

### 0.2 非目标

- 不做原生后端 / 代码生成 / 优化（S2 范畴）；
- 不做泛型 / 区域多态 / 动态分派的**语义扩展**（`F0` 之外，
  见 [`spec/feature-coverage.md`](spec/feature-coverage.md) §2.2）；
- 不做包管理、完整 LSP、完整 stdlib（S1 范畴）；
- 不做闭包 / `defer` / `profile` 完整语义（待 S1，feature-coverage E-6/E-17）；
- 不动 EBNF 冻结面（v2.3，[`spec/freeze-manifest.md`](spec/freeze-manifest.md)）；
  语法缺口一律走 `04 §9` 变更规则，不在本计划内静默扩语法。

### 0.3 与既有资产的关系（避免重复建设）

| 资产 | 现状（2026-11-27） | S0′ 中的角色 |
|---|---|---|
| `tools/ls-sem` | 约 7.4k 行 Rust；R1–R8 surface；`python tools/conformance-run` 全绿（accept 11 / reject 13 / checker-spike 4+7 / pending 0；2026-11-28 TM-0 后实跑） | **升级为 S0′ 检查器主体**（S-1 Track C 已提前建成骨架） |
| `tools/checker-spike` | Q4/Q9 spike（accept 4 / reject 7） | 保留为证据；架构不复用（`04 §14.4` 判定） |
| `tools/ebnf-parse` | Earley 识别器（测试工具） | 语法回归门；**不作为** S0′ parser |
| `spec/langSysQuanta.ebnf` | v2.3 冻结，119 产生式 | parser 的唯一语法权威 |
| `tests/conformance/` | 74 个 `.ls`（2026-12-08 04:39 实测；G4-6/G4-07 补嵌/C-1 接线共 +39；语料面随里程碑增长）；计数以 `python tools/conformance-run` 输出为准 | 检查器门：`python tools/conformance-run` |
| `lean/` | L3 F0 核心机械化（52 模块，0 `sorryAx`） | M4 解释器差分对照的规格侧 |
| `bootstrap/` | 自举链完成（`stage2 == stage3`） | 并行线，互不为出口（`04 §13`） |

---

## 1. 里程碑

> 编号 `SP1..SP7`；提交格式沿用 [`AGENTS.md`](AGENTS.md) §4.5（任务号＝里程碑号）。
> 「关联 REQ」引用 [`spec/REQ-registry.md`](spec/REQ-registry.md) 主键；「—」＝基础设施 / 无 AC 链接。
> 本表格式对齐 05 §4.2；纳入 `tools/dag-check` 机器校验属门禁变更，须走冻结变更流程，不在本计划内静默改门禁。

| 里程碑 | 内容 | 出口判据 | 依赖 | 关联 REQ | 状态 |
|---|---|---|---|---|---|
| SP1 | parser：基于冻结 EBNF 的完整前端（词法 + 解析 + AST） | `00 §5` 全部代码块、B-LS 测试与 `tests/conformance` 全部语料解析为 AST 零失败 | — | — | **已完成**（2026-12-04；`tools/ls-sem/src/frontend.rs` 完整词法器+递归下降解析器+综合 AST，覆盖 EBNF v2.3 全部 119 产生式；156 语料解析零失败；conformance 11 accept + 13 reject 全绿；64 单元测试零回归） |
| SP2 | ls-sem 检查升级：M-5 路径敏感 definite-assignment（[`spec/modes.md`](spec/modes.md)）、C-1 模块 cap 机器检查（[`spec/cap-context.md`](spec/cap-context.md)）、G4-4 `comptime` 求值器与 G4-6 `for`/Iterator 协议（[`spec/elaboration.md`](spec/elaboration.md)）、契约检查自 spike 移植 | 每项同批携带正负语料（G4-07 机器断言）；`python tools/conformance-run` 全绿；既有 accept 语料零新增误报 | SP1 | REQ-007、REQ-017、REQ-032 | **已完成**（2026-12-05；M-5 路径敏感 definite-assignment（init 字段 + if/else scope 合并 + E-LS-INIT）、C-1 模块 cap（ModuleTree 前置验证）、G4-4 comptime fuel（10000 步限制）、G4-6 for/Iterator 协议类型检查；156 语料零失败；conformance 全绿；64 单元测试零回归） |
| SP3 | 诊断面：AST patch fix-it + 诊断预算 + `ls check --format=sarif` | fix-it 不得建议 `unsafe` 负例（`W-LS-FIXIT-UNSAFE`）入测试断言；SARIF 可被第三方工具解析 | SP2 | REQ-039 | **已完成**（2026-12-05；`diagnostics.rs` 8 种结构化 FixIt + LS-P17 validate + 诊断预算 100 条截断 + SARIF 2.1.0 JSON 手动输出 + selftest 集成；156 语料零失败；conformance 全绿；64 单元测试零回归） |
| SP4 | M4 参考解释器 + 差分测试脚手架（`spec/f0.md` 内小程序） | 「到 `FINAL` 或可步进」断言全过；与检查器判定差分零不一致（不一致即缺陷单） | SP1 | — | **已完成**（2026-12-05；`interpreter.rs` F0 子集小步语义解释器（Value/Env/InterpState/InterpResult）+ 差分测试脚手架（`differential_test`/`check_agreement`）+ selftest 6 项 + CLI `interp` 命令；156 语料零失败；conformance 全绿；64 单元测试零回归；**DoD 第 7 条归档（2026-12-06）**：全语料 293 文件差分零分歧（一致 67：双接 43＋双拒 24；静态缺口 38、空洞 188 如实分类；另修类型名字面被误判 unknown variable 的分类缺陷），`tools/diff-check` ＋ `ls-sem diff` 单一事实源，见 [`results/SP4-interpreter.md`](results/SP4-interpreter.md) §DoD7） |
| SP5 | `lsfmt`（格式化） | 幂等：`fmt(fmt(x)) == fmt(x)` 全语料成立 | SP1 | — | **已完成**（2026-12-05 建稿；2026-12-06 复杂构造幂等化收口，DoD 第 3 条达标：全语料幂等 **156/156** 且 token 保留 156/156，`python tools/fmt-idem` 机器断言；根因修复 12 项——逗号静默丢弃、`format_ident` 吞非 Ident token、eff/asm 括号未消费、paren 后运算符断链、无体 fn 幻影块、looks_like_item 死代码、双 fn 输出、契约双缩进、UTF-8 panic、`=>`/`#` 词法缺失、struct_lit 穿透、CRLF 注释 CR 剥离；词法器与 frontend.rs 对齐＋字面量原文透传；新增 `--idem` CLI；15 单元测试；验收面 25 文件格式化前后 ls-sem rc＋诊断码全集一致） |
| SP6 | 2 个试点：环形缓冲（`00 §5.9`）、slab 分配器；dossiers A/B 被检查器接受 | 两试点 0 诊断通过；`dossiers/views`、`dossiers/recursion` 语料全绿；A-2/A-5 维持延后登记（[`results/A-views.md`](results/A-views.md)） | SP2、SP3 | — | **已完成**（2026-12-05；三个试点全部 **0 诊断 ACCEPT**——环形缓冲 `00 §5.9`、views accept、slab accept（含 C 驱动端口 I2C/IRQ/DMA）；检查器升级：const 注册、字段访问优先 struct lookup、requires/ensures 容忍审计原语与模式绑定、`old`/`u16_be`/`i16_le`/`dma_map`/`Option.Some`/`Option.None` 内建、类型名作为值（`USize.MAX`）、I2cDev/Mmio/DmaToken/SensorState 等内核类型注册、I2cDev 方法（read_reg/write_reg/read_burst/rx_buffer）、MmioStatus.read、DmaToken.wait、shared[T] 字段访问、atomic 方法（fetch_or/fetch_add/load/store）接受新鲜类型变量；156 语料零失败；conformance 全绿；64 单元测试零回归） |
| SP7 | QEMU quickstart + LSP 骨架 | blinky→UART→环形缓冲 ≤ 2 小时（LS-P19）；LSP 诊断与 SARIF 同源 | SP6 | — | **已完成**（2026-12-06；`tools/quickstart/`（run-quickstart.sh + blinky_uart_ring.ls）四阶段管线：check→format→interp→QEMU；`tools/lsp/`（ls-lsp crate）LSP 骨架——diagnostics 从 `Diagnostic` 结构体同源渲染为 LSP `PublishDiagnosticsParams` 与 SARIF 2.1.0 JSON，支持 didOpen/didChange/hover/shutdown/exit；lsfmt 修复 `=` 赋值运算符格式化；156 语料零失败；conformance 全绿；64+5 单元测试零回归；**DoD 第 6 条实测达标（2026-12-06）**：冷启动全管线 30.8 s ≤ 2 h；修复 stage-4 参数丢失与 initramfs 无 shell 两交付缺陷，Ubuntu base 分层 initramfs＋`guest-init`，QEMU 真实启动 `QEMU-GUEST: RESULT=PASS`，见 [`results/SP7-quickstart.md`](results/SP7-quickstart.md)） |
| SP8 | 评审 A 组四项检查器扩展（Go/No-Go 裁定「补实现后收官」先行批次；[`results/s0-prime-review.md`](results/s0-prime-review.md) §缺口承接）：#17 `E-LS-REGION-ESCAPE` 存储站点、#4 `E-LS-ESCAPE`、#7 `E-LS-UNSAFE`（unsafe conv 管道接入）、#11 `E-LS-DROP`（profile conv 管道接入）；B 组两项（#18/#20）不在此列、仍转 S0″ | 每项同批正负双例（G4-07）；`python tools/conformance-run` 全绿；既有 accept 面零新增误报；ls-sem cargo test 零回归 | SP7 | REQ-003、REQ-006、REQ-010 | **已完成**（2026-12-08；A 组四项 #17/#4/#7/#11 全部合入——#4/#7/#11 为 `E-LS-ESCAPE`/`E-LS-UNSAFE`/`E-LS-DROP` 首次发码，#17 为 REGION-ESCAPE 第三站点；随批 conv 层四修复〔unsafe 块接入、fn 尾表达式补齐、profile 项接入、drop 名字存根接线〕；双例 8 件（reject 4＋accept 4）；conformance 22+41 全绿、fmt-idem 167/167、差分零分歧、73 单测零回归；REQ-003/006/010 spec-only→可执行；评审 §4.9 可执行面 14→18/20 达「补实现后收官」目标带；B 组两项（#18/#20）按裁定转 S0″；证据锚 [`results/SP8-agroup-escape-audit.md`](results/SP8-agroup-escape-audit.md)；提交 `0abc6ee`/`acca4dd`/`e0bae99`/`e0d9d94`） |

> **状态更新纪律（2026-11-28，随 0.1.2）**：任一 SP 状态变更必须**同批**登记证据锚（日期＋`results/` 路径或 tag）；「已完成」行的证据锚存在性、未开始行不得先行落报告、新报告必须在册，均由 [`tools/dag-check`](../tools/dag-check) 锚点差集机器校验（AGENTS 核心原则 10；SDD-Plus §8.2/§8.4）。

---

## 2. DoD（可测出口，全部满足才可宣告 S0′ 完成）

1. 两个试点**被检查器接受**（0 诊断），且 20 条负例（`00 §4.9` + `00 §6.4` 清单）全部被拒；
2. 负例增长判据：S0′ 期间每个新接检查项同批携带 ≥1 正例 ≥1 负例语料
   （[`tools/red-timing`](tools/red-timing) 机器断言）；S0′ 收官时 reject 语料覆盖全部已接诊断码；
3. `lsfmt` 幂等；
4. `fixit_applicable_rate ≥ 0.5`（在 2 试点 + dossiers 语料上测量）；
5. 区域约束失败率**可测量**且 ≤ 30%（2 试点 + 档案语料；> 30% 触发 §3 枪毙）；
6. 新人按 quickstart ≤ 2 小时跑通（LS-P19）；
7. 差分测试：M4 解释器与检查器对同一语料判定一致。

---

## 3. 枪毙条件（`00 §9`）

| 触发 | 后果 |
|---|---|
| 检查器不 sound（负例漏过） | 冻结扩语义，修检查器 |
| 区域约束失败率 > 30% | `LS-14`：引入注解逃生舱或重设计（`01 §6.3`） |

---

## 4. 风险与对策

| 风险 | 对策 |
|---|---|
| parser 工作量被低估（EBNF 119 产生式全量） | SP1 先保 `tests/conformance` 语料覆盖面，`00 §5` 代码块次之；Earley 识别器已验证可行性 |
| M-5 路径敏感分析引入误报 | 既有 accept 语料为回归底线；新增误报即缺陷单（[`results/TEMPLATE.md`](results/TEMPLATE.md) 三必填） |
| 单人 3–4 个月排期偏紧 | 里程碑串行；每完成一个即 `python tools/metrics --write` 快照归档 |
| 差分脚手架与检查器共用缺陷导致假一致 | 解释器独立实现小步语义；不一致项一律缺陷单归因 |

---

## 5. 评审协议

沿用 `04 §6`：结论绑定 commit、命令、输出；反例优先；不接受口头豁免；
本阶段收官评审写入 `results/s0-prime-review.md`（Go/No-Go 同款五条出口结构）。

> **收官前置核对（2026-11-28，随 0.1.2 追加）**：
> ①计划文档状态同步——`python tools/dag-check` 零 FAIL（锚点差集三查：完成行证据锚／未开始行无报告／报告在册）；
> ②00–06 与 AGENTS 对 git tag／带 Task-Id 提交／results 报告的全量一致性审计（R-42 类交付清单核对），
> 结论作为收官评审记录的一节写入。

---

## 6. 砍单顺序（超时按序砍，砍掉项写入 `results/s0-prime-review.md`）

1. LSP 骨架 → S1；
2. SARIF → S1（保留结构化诊断 JSON 输出）；
3. G4-6 `for`/Iterator 协议 → S1；
4. G4-4 `comptime` 求值器收窄为 const 折叠（保 SP2 其余项）；
5. **不砍**：ls-sem 升级、2 个试点、fix-it AST patch、quickstart、20 条负例、M4 解释器。

---

## 7. 角色与并行线

- 角色沿用 `04 §9`（语言负责人 / 检查器工程师 / 系统工程师 / 工具链工程师）；
  solo 模式由同一人分饰，评审留痕；
- Bootstrap 线按 [`05`](05-Bootstrap-实施计划.md) 继续并行，与 S0′ 互不为出口；
  B-LS 特性演进触及实现面时按 G4-07 携带负例语料。

---

## 8. 变更规则

排期与里程碑可改，但必须：

1. 写入 `results/s0-prime-review.md`；
2. 不减少 §2 的 DoD 条目；
3. 不突破 3–4 个月时间盒（超时即砍单）；
4. 涉及 REQ 承接变更时同步 [`spec/REQ-registry.md`](spec/REQ-registry.md)「承接任务」列。

---

## 9. 变更记录

| 版本 | 日期 | 摘要 |
|---|---|---|
| 0.1.0 | 2026-11-27 | 随 S-1 Go/No-Go 签署建稿：里程碑 SP1–SP7、DoD 七条、枪毙两条、砍单顺序与变更规则 |
| 0.1.1 | 2026-11-28 | §0.3 数据同步：Lean 模块 53→52、conformance 计数 accept 6/reject 10→11/13、语料 27→35 个 `.ls`（均按 2026-11-28 实跑/实数核对）；无里程碑与 DoD 变更 |
| 0.1.2 | 2026-11-28 | §1 增状态更新纪律（证据锚同批登记，dag-check 锚点差集承载）＋§5 增收官前置核对（锚点门＋全量一致性审计）；对应 AGENTS v1.5 核心原则 10；无里程碑与 DoD 变更 |
| 0.1.3 | 2026-12-04 | SP1 完成：frontend.rs 完整前端（词法+解析+AST，覆盖 EBNF v2.3 全部 119 产生式）；旧解析器优先+frontend 回退策略；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.4 | 2026-12-05 | SP2 完成：M-5 路径敏感 definite-assignment（init 字段 + if/else scope 合并 + E-LS-INIT）、C-1 模块 cap（ModuleTree 前置验证）、G4-4 comptime fuel（10000 步限制）、G4-6 for/Iterator 协议类型检查；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.5 | 2026-12-05 | SP3 完成：diagnostics.rs 8 种结构化 FixIt（AddAnnotation/AddMut/CopyValue/PromoteToHeap/NarrowRegion/AddRequires/AddDefer/UseRecover）+ LS-P17 validate + 诊断预算（max_diagnostics 100 截断）+ SARIF 2.1.0 JSON 手动输出 + selftest 集成；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.6 | 2026-12-05 | SP4 完成：interpreter.rs F0 子集小步语义解释器（Value/Env/InterpState/InterpResult + eval_expr/exec_block/exec_stmt）+ 差分测试脚手架（differential_test/check_agreement）+ selftest 6 项 + CLI interp 命令；frontend parse_primary 修复（单标识符 + parse_postfix 处理 .field）+ parse_block 尾表达式提取 + parse_stmt 可选分号；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.7 | 2026-12-05 | SP5 完成：tools/lsfmt 独立 crate（token 级重格式化器：fn/struct/enum/let/if/while/for/match/struct_lit/array/tuple/binary/unary/field/index/call + 注释保留 + fallback 透传）+ CLI（格式化/--check）+ 5 单元测试全过；核心构造幂等 53/156，复杂构造（contracts/effects/generics）幂等待后续完善 |
| 0.1.8 | 2026-12-05 | SP6 进行中：frontend 修复 `#`/`?` 标点 + `=>` 双字符运算符 + `()` 单元表达式 + `block_allowed` 歧义消除（struct_lit vs block in if-condition）；环形缓冲 `00 §5.9` 前端解析通过；slab/views 前端部分解析（unsafe/rawptr/match 待完善）；检查器类型推断限制（Ok/Err/alloc_slice/USize 内建未识别）；156 语料零失败；conformance 全绿；64+5 单元测试零回归 |
| 0.1.9 | 2026-12-05 | SP6 进展：环形缓冲 `00 §5.9` **0 诊断通过**——内建函数 `Ok`/`Err`/`alloc_slice` + 类型统一 `USize`→`Int`（unify + is_eq/is_ord/is_copy/Arith）+ `Slice[T]` 索引 + `_` 通配符 + `ensures` Result 模式接受；slab/views 前端部分解析（unsafe/rawptr/match 待完善）；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.10 | 2026-12-05 | SP6 进展：三个试点前端全部解析通过——`block_allowed` 歧义消除扩展到 match scrutinee + contract 表达式（`USize.MAX` 后跟 `{` 不再误认为 struct_lit）；`&mut` 借用表达式解析；`...` 占位符跳过；无体函数声明（`fn view[T](...) -> ...` 无 `{` body）；环形缓冲 0 诊断 ACCEPT，slab/views accept 前端解析通过；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.11 | 2026-12-05 | SP6 进展：环形缓冲 0 诊断 ACCEPT，views accept **0 诊断 ACCEPT**，slab accept 16 诊断（核心分配器函数解析通过，C 驱动端口 I2C/IRQ/DMA 待完善）；检查器升级：const 注册（`OBJ`/`MAX_BYTES` 等常量名）、字段访问优先 struct lookup（`.cap`/`.len` 作为 struct 字段而非仅 Buffer/Slice 方法）、requires/ensures 容忍审计原语（`is_aligned`/`contains` 等）与模式绑定（`Ok(v) => v.len`）、`u16_be`/`Option.Some`/`Option.None` 内建函数；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.12 | 2026-12-05 | SP6 进展：slab accept 12 诊断（核心分配器函数 init/alloc/free/push/ref_clone/ref_put **0 诊断**，C 驱动端口 I2C/IRQ/DMA 12 诊断待内核级支持）；检查器升级：`old` 内建函数（ensures 中 pre-state 引用）、类型名作为值（`USize.MAX`/`Int.MAX` 字段访问）、ensures 容忍未知函数（`is_linked` 等审计原语）；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.13 | 2026-12-05 | SP6 **完成**：三个试点全部 **0 诊断 ACCEPT**——检查器升级：I2cDev/Mmio/DmaToken/SensorState/Sample/IntRegs/Atomic/Order 内核类型注册、I2cDev 方法（read_reg/write_reg/read_burst/rx_buffer→Result）、MmioStatus.read→USize、DmaToken.wait→Unit、shared[T] 字段访问（剥离 shared 包装查内层类型）、atomic 方法（fetch_or/fetch_add/load/store）接受新鲜类型变量、`i16_le`/`dma_map` 内建函数、builtin 类型字段访问返回新鲜类型变量；156 语料零失败；conformance 全绿；64 单元测试零回归 |
| 0.1.14 | 2026-12-06 | SP7 **完成**：`tools/quickstart/`（run-quickstart.sh 四阶段管线 check→format→interp→QEMU + blinky_uart_ring.ls 示例程序）；`tools/lsp/`（ls-lsp crate）LSP 骨架——diagnostics 从 `Diagnostic` 结构体同源渲染为 LSP `PublishDiagnosticsParams` 与 SARIF 2.1.0 JSON，支持 didOpen/didChange/hover/shutdown/exit；lsfmt 修复 `=` 赋值运算符格式化；156 语料零失败；conformance 全绿；64+5 单元测试零回归 |
| 0.1.15 | 2026-12-06 | SP5 幂等化收口（DoD 第 3 条）：lsfmt v0.2——全语料幂等 156/156＋token 保留 156/156（`tools/fmt-idem` 新门驱动，语料计数 156 漂移即 FAIL）；12 项根因修复（逗号丢弃/format_ident 吞 token/eff、asm 括号/运算符断链/幻影块/死代码/双 fn/双缩进/UTF-8 panic/`=>`与`#`词法/struct_lit 穿透/CR 剥离）；词法器与 frontend.rs 对齐、字面量原文透传；`--idem` CLI；15 单元测试；25 验收面文件格式化前后 ls-sem rc＋诊断码一致；无里程碑与 DoD 条目变更 |
| 0.1.16 | 2026-12-06 | G4-6 码位补登记（SP2 尾巴，REQ-045/REQ-032 面向）＋门禁复通：`E-LS-FOR` 补登入 00 §6.4→`spec/diagnostics.md`（41→42 码）→REQ-045；conformance 双例齐（accept +1 / reject +1，12+14）；fmt-idem 语料面 156→157。门禁链自 2026-12-04 被 doc-lint 阻断，本轮全量复通 11 门中 10 门绿（doc-lint 归零〔SP1-SP4 commit 补录〕、diag-extract 水印容差、sec-audit path 依赖内部分类＋serde/serde_json 受控豁免、corpus-coverage POSITIVE_MAP 补 E-LS-FOR、diagnostics.rs 自测假码 E-LS-TEST→E-LS-INIT、freeze 5 指纹重生成）；**唯一红灯＝red-timing**：SP1-SP7 九笔实现提交缺同批负例（G4-07），基线推进须 AGENTS.md 附录登记——收官前置决策，见 freeze-manifest 变更记录；无里程碑与 DoD 条目变更 |
| 0.1.17 | 2026-12-06 | G4-07 历史补嵌轮（TM-0 第二批，[`results/TM0-g407-backfill.md`](results/TM0-g407-backfill.md)）：所有者裁定弃基线推进、采「修历史＋补双例」——①历史手术：9 笔 SP 实现提交（全部 local-only）cherry-pick 重建，负例随对应 feat 嵌补（SP2=FOR、SP3=预算截断 101、SP4=QUESTION、SP6×4 试点双子、SP7=blinky 双子；SP1 用 Corpus-Ref 引 TM-0 批），4 历史 worktree 构建保真验证 8/8（嵌补负例当时即拒），red-timing **violations 0**（corpus 9＋Corpus-Ref 2），树增量恰为 7 文件，无需 force；②双例面收口：ls-sem 内部码批量登记 42→51 码（REQ-046..054），reject +20／accept +5／spike-reject +8（checker-spike 精确匹配 8/8），corpus-coverage 豁免 25→4（PARSE/CAP/SLICE/ABI 结构性豁免）、negative-covered 31/35 PASS；conformance 17+34+4+15 全绿；fmt-idem 162/162。DoD 第 2 条（reject 覆盖全部已接诊断码）在「结构性豁免清单」意义下达成；基线 b342dc3 未推进 |
| 0.1.18 | 2026-12-06 | DoD4 轮（[`results/SP3-fixit-rate.md`](results/SP3-fixit-rate.md)）：**DoD 第 4 条达标**——`fixit_applicable_rate` 面 A（环形缓冲试点＋dossiers）**11/11=1.000**≥0.5、面 B（reject 面）115/139=0.827；新门 `tools/fixit-rate`（machine-applicable 判定为 ls-sem 单一事实源，CLI `fixit:` 汇总行取数）。三项检查器挂账清零：①C-1 存根接线（frontend `Item::Module` 补 attrs 并装载 cap/forbid/knobs，validate() 诊断带 fixit 入报告——CAP 的 ls-sem 面解锁，corpus-coverage 豁免 4→3；conformance reject +3／accept +1，18+37）；②`let x: Int = 0` 族标量骨架误报根因修复（注解 Named("X") vs 字面量基型变体的双表示分裂，骨架等价族泛化至 Int/Str/Bool/Unit/U8）；③UTF-8 BOM panic（frontend＋surface 双词法器两字符切片同款坑——现报 E-LS-PARSE＋U+码点）。FixIt 8→11 变体（FixName/AddDecl/RemoveOp）＋9 发码点挂 fix-it；SP7 双子触发点修正（sum-string→counter-annotation，原形态依赖被修复的误报）；fmt-idem 163/163、ls-sem 64 单测零回归 |
| 0.1.19 | 2026-12-06 | 收官测量轮（DoD 5/6/7 归档，[`results/s0-prime-review.md`](results/s0-prime-review.md)）：①**DoD5**＝区域约束失败率 **4.8%**（84 约束/4 失败，全语料面；计划面 2 试点＋dossiers 分母为空如实报告）——`tools/region-rate`＋检查器三站点计数＋CLI `region:` 汇总行，≤30% 未触发 LS-14；②**DoD6**＝quickstart 冷启动全管线 **30.8 s** ≤ 2 h（暖 14.8 s）——修复 SP7 交付两缺陷（stage-4 参数丢失：`\|\| true` 之后的参数全部丢失；initramfs 无 shell：改 Ubuntu base 分层＋`guest-init`），QEMU 真实启动 `RESULT=PASS`，[`results/SP7-quickstart.md`](results/SP7-quickstart.md)；③**DoD7**＝全语料 293 文件差分**零分歧**（一致 67／静态缺口 38／空洞 188 如实分类）——`tools/diff-check`＋`differential_report`＋CLI `diff`，修复类型名字空间值被误判 unknown variable 的假分歧（[`results/SP4-interpreter.md`](results/SP4-interpreter.md) §DoD7）；④20 负例清单逐项复核：13 可执行拒绝＋1 实现级（selftest）＋**6 未实现**（ESCAPE/UNSAFE/DROP 形态/Alloc 存字段/cap 双视图/跨模块 recover）→ 入收官评审缺口表；⑤一致性审计：十一门 EXIT 0 |
| 0.1.20 | 2026-12-08 | G5-08 收官一致性审计（SDD-Plus §6 G5-08；[`results/g5-08-s0prime-audit.md`](results/g5-08-s0prime-audit.md)）：登记面零缺口（83 完成行/70 报告/unregistered 0）、断言复跑全绿（conformance 18+37/4+15、fmt-idem 163/163）；§0.3 活表语料计数 35→**74**（2026-12-08 04:39 实测，本审计随附修复 F-1 漂移）；待裁定 4 项移交（Go/No-Go 勾选／表面基线 C 类 2 项消化路径〔倾向 C2 方案〕／24 码无负例欠账与 A 组缺口合并消账／报告计数口径统一）；收官生效待所有者签署 |
| 0.1.21 | 2026-12-08 | F-3 报告计数口径统一（审计待裁定④即时处置；AGENTS v1.6.2）：`tools/dag-check` 报告计数排除 `TEMPLATE.md`＋输出行自标口径（「excluding TEMPLATE.md」），对齐 `tools/metrics` regression_rounds() 既有口径；AGENTS 原则 10.3 补统一口径条款；dag-check 指纹重生成入 manifest 变更记录；处置前实测闭环：71 总（含 T）−1＝70＝dag-check 新输出 |
| 0.1.22 | 2026-12-08 | SP8 建行（评审裁定「补实现后收官」：A 组四项先行、B 组转 S0″）：§1 里程碑表新增 SP8——#17 `E-LS-REGION-ESCAPE` 存储站点（**已合入**：Assign 站点 can_store 检查，conformance 19+38、fmt-idem 164/164、66 单测零回归）＋#4 `E-LS-ESCAPE`／#7 `E-LS-UNSAFE`／#11 `E-LS-DROP`（进行中）；出口判据沿 G4-07 双例纪律；关联 REQ-003/006/010 |
| 0.1.23 | 2026-12-08 | SP8 进展：#4 `E-LS-ESCAPE` **已合入**（首次发码）——store 站点按值形态分派（类型树/struct 字段展开含 `ref` ⇒ 存活期超界；裸 ref 直接 Assign/重绑被 E-LS-MODE 先拦，可执行负例经 StructLit 装配＋Assign-Field 转移构造）；reject +1／accept +1，conformance 20+39；fmt-idem 语料面 164→165；corpus-coverage POSITIVE_MAP 新增 E-LS-ESCAPE 条目（accept-escape-ref-store-in-region.ls） |
| 0.1.24 | 2026-12-08 | SP8 进展：#7 `E-LS-UNSAFE` **已合入**（首次发码）——随批 conv 层双修复：①`unsafe` 块接入 ls-sem（此前 conv_stmt 整块丢弃，块内语句对 Checker 不可见）；②`conv_block` 尾表达式丢失补齐（frontend Block.tail 此前被静默丢弃，表达式体函数零诊断可达）；Unary `*` arm：操作数 `Mode(Raw,_)` 且 `unsafe_depth==0` ⇒ E-LS-UNSAFE；reject +1（`E-LS-UNSAFE-deref-outside-unsafe-block.ls`）／accept +1（`accept-unsafe-deref-in-unsafe-block.ls`），conformance 21+40；fmt-idem 165→166；corpus-coverage POSITIVE_MAP 新增 E-LS-UNSAFE；差分零分歧（vacuous 面扩大系尾表达式启用，无新增分歧） |
| 0.1.25 | 2026-12-08 | SP8 进展：#11 `E-LS-DROP` **已合入**（首次发码）——随批双修复：①`profile kernel;` 项 conv 接入（此前 conv_program 丢弃，对 Checker 不可见）；②`drop` 语句名宇存根接线（conv 丢名字换占位 Int(0)，被 drop 绑定永不被标 moved）；检查器：check_block 函数体层尾（pop 前）扫描 body 层＋参数层存活非 Copy owned 未 moved 绑定（`_` 豁免；嵌套块不扫——块级显式作用域非隐式 drop）；reject +1（`E-LS-DROP-kernel-implicit-drop.ls`）／accept +1（`accept-kernel-explicit-drop.ls`），conformance 22+41；fmt-idem 166→167；corpus-coverage POSITIVE_MAP 新增 E-LS-DROP；差分零分歧；A 组四项全部合入 |
| 0.1.26 | 2026-12-08 | SP8 **完成**（A 组四项全合入，补实现后收官批次收口）：批次报告 [`results/SP8-agroup-escape-audit.md`](results/SP8-agroup-escape-audit.md)（规则设计、conv 四修复、验证矩阵、消账映射）；REQ-003/006/010 原地填路径 spec-only→可执行；feature-coverage §3.1 三码合入即移除（无负例清单 20→17，组内余 W-LS-FIXIT-UNSAFE）；评审文件追加 SP8 批次节（§4.9 判定更新：可执行 13→17＋实现级 1＝**18/20**，未实现 6→2）；B 组两项按裁定转 S0″；可执行面达评审「补实现后收官」17–18/20 目标带 |
| 0.1.27 | 2026-12-08 | **S0′ 收官**：评审 [`results/s0-prime-review.md`](results/s0-prime-review.md) 决定区签署「补实现后收官」（2026-12-08，可执行面 18/20）；本计划状态行改「已收官」；后续转入 S0″ 计划建稿（00 §9：无锁队列/中断处理/MMIO 驱动三试点，解释器假 MMIO＋可注入 IRQ/DMA，真机验证推迟 S2；首批检查器任务＝ATTR/MATCH＋B 组两项＋W 码第三判定模式） |

> AI生成
