# SD9 · 调度器试金石（单线程协作式 round-robin）＋解释器控制流缺口修复——批次报告

> **任务**：SD9（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 后续面——调度器试金石，00 §10.1 对照实现清单的后续面试金石；GS1 判决集五枚之外的第六枚）；
> REQ 锚 **REQ-307**（Q7 target 矩阵行，任务号 **SD9** 经 REQ-registry 承接任务列＋「任务号」标记在册）。
> **实现提交**：`ccf3026`（feat，8 文件）。
> commit：`ccf3026`（G5-07 证据绑定）。
> **交付日**：2026-12-11（solo）。
> **上位契约**：`00 §10.1`（对照实现清单：调度器）／`00 §9`（试金石交付线）／`spec/gs1-bench.md`（D-GS1-3 参照臂）。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **调度器试点**（`dossiers/scheduler/`） | 单线程协作式 round-robin：任务表（每任务剩余量子）＋就绪环（`Array[Int, 9]`＋head/tail 普通 Int 索引——单线程无需原子）＋主循环（`while done < 9`：出队 id → 按 id 派发量子 → 未完则回队）；三任务各 3 量子全部跑完（done==9）——checker ACCEPT＋解释器差分 agree |
| **解释器控制流缺口修复**（两处） | ① `while` 循环不执行（块尾被丢弃＋`Expr::While` 臂缺失——循环体静默不跑）；② `if/else` 忽略 else 分支（else-if 链全落空——派发静默丢任务）。两处均为「检查器有规则、解释器无执行」的 static-gap 家族运行期对应物 |
| **双例齐** | 试点对（accept round-robin 9＋reject 移动语义 `E-LS-MOVE`）＋conformance 负例 `E-LS-MOVE-scheduler-dispatch-after-move.ls`（机器面） |
| **Rust 参照臂**（D-GS1-3） | `tests/gs1/rust-ref/21-scheduler.rs`（`Scheduler`：任务剩余量子＋就绪环 `Vec`＋`run` 主循环——round-robin 至 done==9）——审计锚点标注（零 unsafe），`rustc --edition 2021 --crate-type lib` 干净 |
| **六面试金石全齐** | slab／无锁队列／环形缓冲／中断／MMIO／调度器——unsafe-surface 种类均 0（安全子集可表达结论六连实证） |
| **砍单项**（08 §6） | 多任务真并发（真 T2 spawn 交错）不在单线程面——本试点验证协作式派发的状态交换语义，真交错随 S1 |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `tools/ls-sem/src/interpreter.rs` | 实现 | `Expr::While` 臂（Bool/非零 Int 真值）＋`BlockStmt` 块尾求值＋`Expr::If` else 分支（含块尾嵌套 if 链）；selftest +1 探针（while 倒计时） |
| `dossiers/scheduler/accept.ls` | 试点正例 | round-robin 9 量子（差分 agree） |
| `dossiers/scheduler/reject.ls` | 试点负例 | 任务块按值派发后字段方法访问——`E-LS-MOVE` |
| `dossiers/scheduler/README.md` | 档案 | 试点面／修复面登记／unsafe-surface 结论 |
| `tests/gs1/rust-ref/21-scheduler.rs` | 参照 | Rust 对照（零 unsafe） |
| `tests/gs1/README.md` | 登记 | #21 试金石交付＋六枚全齐 |
| `tests/conformance/reject/E-LS-MOVE-scheduler-dispatch-after-move.ls` | 负例 | 机器判定面 |
| `tests/conformance/README.md` | 登记 | reject 48→49＋SD9 块 |
| `spec/REQ-registry.md` | 登记 | REQ-307 承接列注册 SD9（「任务号」标记） |
| `tools/fmt-idem` | 门禁 | EXPECTED_TOTAL 随批（180） |

## 3. 缺口修复设计要点（如实登记：试点暴露的解释器欠账）

- **`while` 块尾丢弃**：`while (c) { body }` 在语句位解析为 `BlockStmt{Block{stmts: [], tail: Some(While-expr)}}`——`exec_block` 只跑 stmts（空）丢弃尾，循环体从未执行（静默返回 Unit——**静默吞语义**，与 SD4 赋值吞 store 同型的运行期诚实性问题）。修复：`BlockStmt` 尾求值（与函数体 `ExprStmt` 尾同路径）＋`Expr::While` 臂；
- **`if` 丢 else**：`Expr::If` 臂只跑 then——else/else-if 链的 else 分支静默落空。调度器派发链（if id==0 / else if id==1 / else）里 else 分支的任务体**永不执行**——round-robin 静默丢任务（比不跑更隐蔽的语义丢失）。修复：else 块求值（含块尾嵌套 if 链递归）；
- **真值语义对齐**：`While` 条件接受 Bool 或非零 Int（与 `Expr::If` 同语义——检查器要求 Bool，解释器双接受，差分面一致）；
- **差分实证**：修复后 agree 84→88（4 个此前 interp=vacuous/trap 的控制流文件落入 agree 面）——零分歧门禁的修复面度量。

## 4. 差分裁决（DoD7 面）

试点正例 `dossiers/scheduler/accept.ls`：checker accept（任务表＋就绪环＋派发链合法）＋解释器 ok（round-robin 9 量子，done==9）→ agree-both-accept（88，SD7 时 84）。试点负例 `reject.ls`／`E-LS-MOVE-scheduler-dispatch-after-move.ls`：checker reject（`E-LS-MOVE`）——解释器对此静态站点无面（static-gap 家族）。**零分歧**。

## 5. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 三态判定 | `python tools/conformance-run` | **PASS**（accept=25, reject=49, warn=1, spike=4+15） |
| 2 | ls-sem 单测＋selftest | `cargo test` / `ls-sem selftest` | **73 passed / 0 failed**；selftest PASS（interp +1 探针：while 倒计时） |
| 3 | 差分零分歧 | `python tools/diff-check` | **PASS**（agree 88/128；disagree=0——修复面 4 文件转 agree） |
| 4 | 双例机断 | `python tools/corpus-coverage` | **PASS**（impl=41，negative-covered=39，豁免 2） |
| 5 | RED 时序 | `python tools/red-timing` | **PASS**（violations=0——feat 同批落地 conformance 负例） |
| 6 | 词法幂等 | `python tools/fmt-idem` | **PASS**（180/180） |
| 7 | Rust 参照编译 | `rustc --edition 2021 --crate-type lib` | **PASS**（sch.rlib 干净） |
| 8 | unsafe-surface | `python tools/unsafe-surface` | **PASS**（zero unknown；调度器试点零 unsafe） |
| 9 | trailer 门 | commit 时 hook | **PASS**（SD9 经 REQ-307 承接列＋任务号标记在册） |

## 6. 试金石结论（S0″ 验证面，如实登记）

1. **调度器可表达**：任务表＋就绪环＋派发链全程安全子集（零 unsafe）——单线程协作式 round-robin 的完整语义在 L-Sys 侧可表达、可检查、可模拟；
2. **控制流欠账清偿**：本试点暴露的解释器两处控制流缺口（while 块尾、if-else 分支）随批修复——「检查器有规则、解释器无执行」的 static-gap 家族在运行期的对应物首次被试点语料逼出并清偿（差分 agree 84→88 实证）；
3. **六面试金石全齐**：slab／无锁队列／环形缓冲／中断／MMIO／调度器 unsafe-surface 种类均 0——GS1 判决集五枚（环形缓冲＋slab＋无锁队列＋中断＋MMIO）之外的后续面试金石亦交付，安全子集可表达结论六连实证；
4. **真并发边界**：多任务真交错（真 T2 spawn）随 S1——本试点验证协作式派发的状态交换语义，非抢占调度（试点边界内）。
