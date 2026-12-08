# S0′ 收官评审（Go/No-Go）

> commit：`<本文件首次入库提交（P2-3 机检补录）>`
> 日期：2026-12-06（滚动更新）
> 参与人：—（solo）
> 基线：本地 main（领先 origin/main 23 提交，全部含 G4-07 历史手术重建；推送即 fast-forward）
> 上位协议：[`06 §5`](../06-S0prime-执行计划.md)（Go/No-Go 同款五条出口结构；结论绑定命令与输出、反例优先、不接受口头豁免）

## 出口条件（[`06 §2`](../06-S0prime-执行计划.md) 七条 DoD 逐条核对）

| # | DoD | 判定 | 证据（命令＋输出＋出处） |
|---|---|---|---|
| 1a | 两个试点 0 诊断 | **✅** | `ls-sem check`：环形缓冲（`00 §5.9`）/views/slab 全部 RESULT ACCEPT（SP6，2026-12-05；conformance-run 18+37 持续全绿） |
| 1b | 20 条负例（`00 §4.9`＋`00 §6.4` 清单）全部被拒 | **◐ 14/20 可执行＋1 实现级，6 项未实现**（下表逐项） | 本文件 §2 复核表；`00 §6.4` 面＝`tools/corpus-coverage`（negative-covered 32/35，豁免 3 结构性，PASS） |
| 2 | 负例随码位增长（G4-07）；reject 覆盖全部已接码 | **✅** | `tools/red-timing`：violations 0（corpus 9＋Corpus-Ref 2，2026-12-06 历史手术后）；`tools/corpus-coverage`: PASS |
| 3 | `lsfmt` 幂等 | **✅** | `tools/fmt-idem`：idem/tokens-preserved **163/163** |
| 4 | `fixit_applicable_rate ≥ 0.5`（2 试点＋dossiers） | **✅ 达标（超额）** | `tools/fixit-rate`：面 A **11/11=1.000**、面 B 115/139=0.827（[`SP3-fixit-rate.md`](SP3-fixit-rate.md)） |
| 5 | 区域约束失败率可测且 ≤30% | **✅ 4.8%** | `tools/region-rate`：面 A（计划命名面）分母为空如实报告；面 B（约束实际发生面）**84 约束/4 失败=0.048 ≤ 0.30**——LS-14 未触发 |
| 6 | quickstart ≤ 2h（LS-P19） | **✅ 30.8 s（0.4% 预算）** | 冷启动全管线实测（含 ls-sem/lsfmt 零缓存重建＋76.3 MiB base initramfs 重建＋QEMU 启动 `RESULT=PASS`）；暖路径 14.8 s（[`SP7-quickstart.md`](SP7-quickstart.md)） |
| 7 | M4 解释器与检查器判定一致 | **✅ 零分歧** | `tools/diff-check`：293 文件，一致 67（双接 43＋双拒 24）/分歧 0；静态缺口 38（解释器无静态规则面）与空洞 188（entry-arity 61/unsupported 125/no-entry 2）按面外边界如实列数（[`SP4-interpreter.md`](SP4-interpreter.md) §DoD7） |

枪毙条件核查（`06 §3`）：
- 检查器不 sound（负例漏过）：reject 语料零漏过（conformance-run 37/37 命中期望码）＋差分零"接受却 trap"分歧（DoD7）——**未触发**；注意 §2 复核表 6 项未实现属「规则缺失」而非「漏过已有规则」（负例语料不存在，见下表承接）；
- 区域约束失败率 >30%：4.8%——**未触发 LS-14**。

## §4.9 二十条负例逐项复核（2026-12-06 实测）

方法：每条按 `00 §4.9` 给定的写法运行 `ls-sem check` 与 `checker-spike`
（逐文件实测，非口头核对）。判定 ✅＝有可执行拒绝（注明判定面），
◐＝规则实现＋机制守卫但无独立语料，❌＝两检查器均 ACCEPT（未实现）。

| # | 写法（`00 §4.9`） | 期望码 | 判定 | 证据/承接 |
|---|---|---|---|---|
| 1 | 返回局部 `ref` | `E-LS-REGION-ESCAPE` | ✅ | ls-sem `E-LS-REGION-ESCAPE-a5-ref-field.ls`＋B-LS `ref_escape_return.ls` |
| 2 | `box @ R` move 出 `R` | `E-LS-REGION-ESCAPE` | ✅ | B-LS `bls_region_return.ls`（区域约束失败实测，§DoD5 五失败之一） |
| 3 | 同 place `ref`＋`val` 且写 | `E-LS-ALIAS` | ✅ | ls-sem `E-LS-ALIAS-*.ls` ×4 |
| 4 | `ref` 存入全局/更长寿结构 | `E-LS-ESCAPE` | **❌ 未实现** | REQ-003 自 L1 即 spec-only；本轮实测形态 ACCEPT→S0″ 检查器扩展项 A |
| 5 | 跨线程 `ref`/跨域 `box` | `E-LS-RACE` | ✅ | ls-sem `E-LS-RACE-*.ls` ×5 |
| 6 | `unsafe` 内无 `Cap[Unsafe]` | `E-LS-CAP` | ✅（族面） | checker-spike `E-LS-CAPCTX-unsafe-no-cap`；ls-sem 模块面 `forbid-and-cap`（码位族 CAP/CAPCTX）；B-LS `cap_missing/unknown` |
| 7 | `rawptr` 安全块解引用 | `E-LS-UNSAFE` | **❌ 未实现** | REQ-006 spec-only（R7 名义由 spike 效果门承证）；本轮实测 `*p` 形态 ACCEPT→扩展项 A |
| 8 | 未初始化使用 | `E-LS-INIT` | ✅ | spike `E-LS-INIT-read-uninitialized`＋ls-sem M-5 |
| 9 | 已 move 使用 | `E-LS-MOVE` | ✅ | ls-sem `E-LS-MOVE-rebind-after-move`＋spike use-after-move |
| 10 | `val→iso` 无 recover | `E-LS-UNIQ` | ✅ | spike `E-LS-UNIQ-val-alias-field` |
| 11 | kernel 隐式 Drop | `E-LS-DROP` | **❌ 未实现** | REQ-010 spec-only；实测 ACCEPT→扩展项 A |
| 12 | kernel 递归 | `E-LS-RECURSION` | ✅ | spike `E-LS-RECURSION-unbounded` |
| 13 | MMIO 越出 `Cap[Mmio[a..b]]` | `E-LS-CAP` | ✅（族面） | ls-sem 模块面 `E-LS-CAP-empty-mmio-range`＋B-LS cap 族；调用点范围检查（非常量 addr 运行期一次检查）属 S1 语义面 |
| 14 | 低 rank 锁＋高优先级中断 | `E-LS-IRQ` | ✅ | ls-sem `E-LS-IRQ-r6-lock-rank.ls` |
| 15 | 自动修复插 `unsafe` | `W-LS-FIXIT-UNSAFE` | ◐ 实现级 | `FixIt::validate()` 拒绝 unsafe/cap/ffi 建议＋selftest 断言（SP3）；独立语料未建（REQ-039 spec-only） |
| 16 | 存储/复制 `Mmio[T]` | `E-LS-MOVE` | ✅（族面） | spike affine 复制检查（`(m, m)` 元组形态） |
| 17 | `Alloc[Region]` 存字段 | `E-LS-REGION-ESCAPE` | **❌ 未实现** | 实测两检查器 ACCEPT→扩展项 A |
| 18 | 同 cap 两个 `Mmio` 视图 | `E-LS-ALIAS` | **❌ 未实现** | 实测 ACCEPT（spike 仅查同名元组复制）→扩展项 B |
| 19 | `static mut` | `E-LS-STATIC` | ✅ | spike `E-LS-STATIC-top-mut` |
| 20 | 跨模块 `recover` | `E-LS-UNIQ` | **❌ 未实现** | 实测 ACCEPT（单文件无模块边界分析）→扩展项 B |

**小计**：可执行拒绝 13（含 3 条族面）＋实现级 1；未实现 6（#4/#7/#11/#17/#18/#20）。
6 项此前在 REQ-registry 均如实登记为 spec-only 或语料未建——即该缺口自 L1 冻结
起即公开在册，`06 DoD1` 后半在 SP6/SP7 收官当时未逐项核对（本评审首次逐条实测补齐
该核对义务）。

## 缺口承接（6 项未实现 → S0″ 前置清单）

| 组 | 项 | 建议承接 |
|---|---|---|
| A：已有码位、缺检查点（约 2–3 天） | #4 `E-LS-ESCAPE`（字段/全局存活期）、#11 `E-LS-DROP`（profile 隐式丢弃）、#17 `Alloc[Region]` 入字段（REGION-ESCAPE 站点）、#7 `E-LS-UNSAFE`（rawptr 解引用位置） | ls-sem 检查器扩展：各加一条检查规则＋正负双例（G4-07 双例纪律）；与 S0″ 无锁队列/中断/MMIO 试点天然对齐 |
| B：需模块/别名集分析（约 1 周，部分依赖 S1 语义面） | #18 同 cap 双 `Mmio` 视图（借出唯一性）、#20 跨模块 `recover`（模块边界别名集） | 与 S0″ MMIO 驱动试点合并推进；#20 的跨模块别名追踪与 `H-LS-15`（跨域 recover 诚实降级）合流 |

## 一致性审计（收官前置核对清单）

| 项 | 结果 |
|---|---|
| `bash tools/check-docs.sh`（十一门：doc-lint/diag-extract/freeze-hash/grammar/req-registry/dag-check/sec-audit/g0-scan/red-timing/corpus-coverage/surface-coverage） | ✅ EXIT 0（2026-12-06 实测） |
| `python tools/conformance-run` | ✅ accept 18 / reject 37 / spike 4+15 / pending 0 |
| checker-spike accept＋reject 双面 | ✅ SUMMARY PASS ×2 |
| ls-sem cargo test（64 单元测试）＋selftest（core/runtime/q2/q6/q7/diag/interp） | ✅ 零回归 |
| lsfmt cargo test（15）＋`tools/fmt-idem`（163/163） | ✅ |
| 计划文档状态与证据锚（`tools/dag-check` 锚点差集） | ✅ 83 完成行、66 报告在册、unregistered 0 |
| 00–06 与 AGENTS 计划边界（S0″ 不开新计划文档、bootstrap 线并行不互为出口） | ✅ 未越界（本轮未新增计划文档） |
| 冻结清单 SCOPE（37 文件） | ✅ 本轮零 SCOPE 变更（新增 region-rate/diff-check/fixit-rate 属一次性 DoD 测量门，沿 0.1.18 先例刻意不入 SCOPE，见 freeze-manifest 变更记录） |

## 决定（供所有者勾选）

- [ ] **条件收官**：DoD1b 以「14 可执行＋1 实现级＋6 项缺口转 S0″ 前置清单」的口径达成，S0″ 启动时把 A 组四项作为 S0″ 首批检查器任务（与 MMIO/中断试点对齐）、B 组两项并入试点里程碑（本文件 §缺口承接）
- [x] **补实现后收官**（依据：SP8 A 组四项已全部合入〔`0abc6ee`/`acca4dd`/`e0bae99`/`e0d9d94`〕，可执行面 14→**18/20** 达本选项 17–18/20 目标带；B 组两项〔#18/#20〕仍转 S0″；见 §SP8 补实现批次记录与 [`SP8-agroup-escape-audit.md`](SP8-agroup-escape-audit.md)；所有者裁定 2026-12-08）
- [ ] 回 S0 重设计（依据：无——枪毙条件未触发，不建议）
- [ ] 砍单后继续（不建议）

**建议**：条件收官。理由：①七条 DoD 中六条全绿且多为超额（4.8%/30.8s/1.000）；
②唯 DoD1b 存量缺口，且 6 项自 L1 起即在 REQ-registry 如实登记为 spec-only，
属「已知待实现」而非「宣称已实现后发现缺失」；③6 项全部与 S0″ 试点
（无锁队列/中断/MMIO 驱动）天然对齐，届时以 G4-07 双例纪律同批落地比
在 S0′ 尾部孤立补齐更有验证语境。

## 后续（若条件收官采纳）

1. S0″ 计划建稿（`00 §9`：无锁队列、中断处理、MMIO 驱动；解释器假 MMIO
   地址空间＋可注入 IRQ/DMA；真机验证推迟 S2）——把本评审 A/B 组缺口写入
   S0″ 检查器任务；
2. S0″ DoD 沿用「≥3/5 试点在安全子集内完整表达」出口；枪毙条件（安全子集
   <3 ⇒ LS-01 内存模型重设计、不得进 S1）继续机器断言；
3. 21 个 local-only 提交推送前先跑 `tools/session-gate`（十一门＋conformance＋
   工作树干净性）——本轮已全绿，可推送（fast-forward，pre-push 门可过）。

签署：仓库所有者（solo）· 2026-12-08（补实现后收官）

---

## G5-08 收官一致性审计（2026-12-08 追加）

> 本节为收官前置核对②的执行记录追加；上文原文零改动（证据层一次性追加纪律）。
> 完整审计报告：[`g5-08-s0prime-audit.md`](g5-08-s0prime-audit.md)。

**结论**：登记面零缺口（83 完成行／70 报告／unregistered 0，dag-check 2026-12-08 实跑）；
断言复跑全绿（conformance 18+37/4+15、fmt-idem 163/163、十一门 EXIT 0）；未发现动摇
「条件收官」建议的新事实。**支持条件收官。**

时效注记（原文快照随审计时点过期，引用以审计报告为准）：
- L6 基线行「领先 origin/main 23 提交」：推送已于 2026-12-08 04:27 完成（`7b88e12..b96cb8e`，
  0/0 同步，pre-push 十三项全绿）；
- 后续 #3 推送前置动作：已执行完毕。

审计随附修复：06 §0.3 活表语料计数 35→74（F-1 漂移）；manifest 语料行快照刷新。

待裁定 4 项（审计报告 §6；③①已同轮处置）：①本评审 Go/No-Go 勾选；②表面基线 C 类 2 项消化路径
（审计倾向：维持 D2＋ls-sem 受面子集非权威面定位声明）；③24 个已登记码无负例欠账——**已处置**
（逐码分期登记入 `spec/feature-coverage.md` §3.1：3 结构豁免＋4 B-LS 面**已消账落地**〔任务 C：
bls-reject 32 文件 EXPECT 实测码注解，selfcheck 24→20〕＋4 S0″ 承接〔A 组三码＋#15，不双计〕
＋2 新列入〔ATTR/MATCH〕＋11 分期持有）；④报告计数口径
统一——**已处置**（dag-check 排除 TEMPLATE＋自标口径，AGENTS v1.6.2）。

---

## SP8 补实现批次记录（2026-12-08 追加）

> 所有者 Go/No-Go 裁定「**补实现后收官**」（2026-12-08）：A 组四项先行补实现、
> B 组两项转 S0″，之后再签署本文件决定区。批次报告：
> [`SP8-agroup-escape-audit.md`](SP8-agroup-escape-audit.md)；里程碑登记
> [`06 §1`](../06-S0prime-执行计划.md) SP8。

**§4.9 逐条判定更新**（原文保留、以本节为准）：

| # | 原判定 | 现判定 | 双例 |
|---|---|---|---|
| #4 `E-LS-ESCAPE` | ❌ 未实现 | **✅**（`acca4dd`） | reject `E-LS-ESCAPE-ref-into-longer-lived-field.ls`＋accept `accept-escape-ref-store-in-region.ls` |
| #7 `E-LS-UNSAFE` | ❌ 未实现 | **✅**（`e0bae99`） | reject `E-LS-UNSAFE-deref-outside-unsafe-block.ls`＋accept `accept-unsafe-deref-in-unsafe-block.ls` |
| #11 `E-LS-DROP` | ❌ 未实现 | **✅**（`e0d9d94`） | reject `E-LS-DROP-kernel-implicit-drop.ls`＋accept `accept-kernel-explicit-drop.ls` |
| #17 `E-LS-REGION-ESCAPE` | ❌ 未实现 | **✅**（`0abc6ee`） | reject `E-LS-REGION-ESCAPE-alloc-store-field.ls`＋accept `accept-region-escape-store-in-region.ls` |

**小计更新**：可执行拒绝 13→**17**（含 3 条族面）；实现级 1（#15）；
未实现 6→**2**（#18/#20，B 组转 S0″）。**DoD1b 口径达成 18/20**（17＋1 实现级），
处评审「补实现后收官」选项给定的 17–18/20 目标带内。

**随批 conv 层四修复**（`unsafe` 块接入／fn 尾表达式补齐／profile 项接入／drop 名字存根
接线，详见批次报告 §3）——四项均为「负例不可达」所证实的实装缺口，非语料问题。

**验证**：conformance 22+41 全绿（既有 59 语料判定零回归）；fmt-idem 167/167；
差分零分歧；ls-sem 73 单测零回归；session-gate 十二门全绿；
REQ-003/006/010 状态 spec-only→可执行；§3.1 三码合入即移除（无负例清单 20→17）。

**未尽事项**（不阻塞本评审收官，转 S0″）：#18/#20（B 组）；表面基线 C 类 2 项消化
路径（审计待裁定②，倾向维持 D2＋定位声明）；`E-LS-ATTR`/`E-LS-MATCH`（§3.1 新列入）。

> AI生成
