# S0″ 收官评审（Go/No-Go）

> commit：`<本文件首次入库提交（SD8 docs 批）>`
> 日期：2026-12-11
> 参与人：—（solo）
> 基线：本地 main（S0″ 全部提交在册：SD1–SD7＋SD9，feat/docs 双提交制）
> 上位协议：[`08 §5`](../08-S0dprime-执行计划.md)（Go/No-Go 同款五条出口结构；结论绑定命令与输出、反例优先、不接受口头豁免）

## 出口条件（[`08 §2`](../08-S0dprime-执行计划.md) 七条 DoD 逐条核对）

| # | DoD | 判定 | 证据（命令＋输出＋出处） |
|---|---|---|---|
| 1 | 三试点在解释器模拟（假 MMIO＋可注入 IRQ/DMA）下完整运行；真机验证缺席如实登记（推迟 S2） | **✅** | 宿主 ABI（`dossiers/hostabi/`，SD3）、无锁队列（`dossiers/lockfree/`，SD4）、中断（`dossiers/irq/`，SD5）、MMIO（`dossiers/mmio/`，SD6）四试点 `ls-sem interp` 全 ok；真机验证缺席如实登记——推迟 S2（如实，不虚报） |
| 2 | **≥3/5 试金石全程安全子集**；`LS-01` 出判决 | **✅ 4/5** | `results/gs1-ls01-s0dprime-20261211.json`（判决 run 落档）：环形缓冲/无锁队列/中断/MMIO 四枚 safe_subset=true（unsafe-surface 种类 0），slab unsafe_surface=3（≤5，有契约＋审计条目）——**4/5 ≥ 3/5 ⇒ LS-01 PASS，进 S1** |
| 3 | 其余试金石 unsafe 原语种类 ≤5 且契约＋审计条目 | **✅** | slab 3 种类（deref-write/ptr-cast/field-access-raw）≤5——`dossiers/slab/accept.ls` 内 `audited primitive 1/2/3` 注释与机器类目一一对应（GS1-0 基线交叉验证）；其余四枚 0 种类 |
| 4 | 中断域风险有结论（证明或 `LS-16` 降级声明） | **✅** | SD5 结论落档（`results/SD5-irq-pilot.md` §6）：ISR 经共享原子单元格与主循环交换状态——单线程模型下共享可见性成立；UB-7 除零＝定义行为 abort（oracle 可断言退出码）——`LS-16` 未触发 |
| 5 | 检查器承接面消账：`E-LS-ATTR`/`E-LS-MATCH` 可执行＋`W-LS-FIXIT-UNSAFE` 语料级＋#18/#20 形态可执行——20 负例清单 20/20；feature-coverage §3.1 对应行全消账 | **✅** | SD2 三码双例齐（`254a62d`，REQ-020/033/039 转可执行）；SD3 `E-LS-ABI` 消账（conv extern 接线——此前 `Item::Extern` 整批丢弃＝spec-only 根因）；#18（MMIO typed 面，SD6）/#20（ISR 声明面，SD5）形态可执行；20 负例清单 20/20（S0′ SP8 A 组 #4/#7/#11＋S0″ ATTR/MATCH/ABI 补齐后全量可执行）；§3.1 在册仅余结构豁免 2＋分期持有 11（去向已在表内明确） |
| 6 | 双线接缝落地：F1 断言清单＋runner 双环境化、P-A extern 语义（解释器＋检查器面）、P-C `x86_64-windows` 占位 | **✅** | F1（`conformance-run` 双环境断言＋QEMU 回归零变化，SD1）；P-A（extern 声明/调用双站点检查器＋解释器内建宿主表，SD3）；P-C（`x86_64-windows` 进 target 矩阵——LLP64 断言，CLI 四目标，SD7） |
| 7 | 回归底线延续：既有 accept 面零新增误报；conformance／`fmt-idem`／差分全绿；G4-07 双例纪律 `red-timing` violations＝0 | **✅** | `tools/conformance-run` PASS（accept=25, reject=49, warn=1）；`tools/diff-check` PASS（88/129 agree，**disagree=0**）；`tools/fmt-idem` PASS（180/180）；`tools/red-timing` PASS（violations=0——SD3–SD9 各 feat 同批落地负例）；`cargo test` 73 passed / 0 failed |

枪毙条件核查（`08 §3`）：
- 试金石安全子集不足 3/5：实测 4/5——**未触发 LS-01**；
- MMIO 试金石必须 unsafe：实测 unsafe-surface 种类 0——**未触发 LS-15**；
- 检查器不 sound（负例漏过）：reject 语料 49/49 命中期望码＋差分零「接受却 trap」分歧——**未触发**；
- 区域/约束失败率类：S0″ 未新增该门禁项（沿用 S0′ 4.8% 结论）——未触发。

## G5-08 同款全量一致性审计（收官前置核对，结论入本节）

| # | 审计项 | 命令 | 结果 |
|---|---|---|---|
| 1 | dag-check 锚点差集 | `python tools/dag-check` | **PASS**（84 completed rows checked，79 reports 登记，baseline-exempt 9，unregistered 0——SD4 报告随批补登 freeze-manifest 后零 FAIL） |
| 2 | freeze 指纹 | `python tools/freeze-hash --check` | **PASS**（37 files in sync——SD8 随批重生成 feature-coverage 指纹） |
| 3 | REQ 登记 | `python tools/req-registry --check` | **PASS**（121 rows，codes=56 ub=15 r=8 q=11 adr=31，file-refs=140） |
| 4 | git tag／带 Task-Id 提交／results 报告一致性 | S0″ 提交 trailer 抽查（SD1–SD9 全部 feat/docs 双提交，Task-Id 与首行任务号一致，Spec-Ref/Spec-Id 路径存在） | **PASS**（trailer-check 逐批 PASS；SD9 经 REQ-307 承接列＋「任务号」标记注册） |
| 5 | 判决纪律 | `results/gs1-*.json` 产出前无判决引用（gs1-bench §7） | **PASS**（判决 run `gs1-ls01-s0dprime-20261211.json` 本次产出，此前各批次报告均标「基线/试点，非判决」） |

## 决定区

**Go**（S0″ 完成，进 S1）。依据：
1. LS-01 判决 4/5 ≥ 3/5——安全子集可表达结论成立（G-S2 达标）；
2. 七条 DoD 全绿（含解释器模拟完整运行、双线接缝、回归底线）；
3. 枪毙条件零触发；
4. 六面试金石全齐（判决集五枚＋调度器后续面）——S1 的输入面完备。

**如实登记的边界**（进 S1 承接）：
- 真机验证缺席（推迟 S2）；多线程真交错（真 T2 spawn）随 S1；
- profile 检查器面（§3.1 profile 3 码）明确 S1 承接（SD8 措辞复核落表）；
- 分期持有其余 10 码（layout／审计警告／运行期／结构豁免）按表内去向随 S1+；
- 差分 static-gap 41（解释器无静态规则面——检查器独有规则家族，按面外边界如实列数）。
