# results/G1-semantic-freeze.md · G1 语义冻结评审（候选 → 冻结）

> 15-自举五闸-执行计划 G1 闸（`spec/freeze-manifest.md` 状态位 候选 → 冻结——所有者裁定 GO，2026-12-22）。commit：随本报告提交入库。
> 上位：[`../15-自举五闸-执行计划.md`](../15-自举五闸-执行计划.md) §0/§2（G1 行）、[`S5-11-selfhost-readiness.md`](S5-11-selfhost-readiness.md) §1.1（未达成〔判定时点 2026-12-16〕——本闸闭合即消）、ADR-28（readiness 六条）。

## 1. 评审对象与裁定

- **对象**：L1 规范冻结候选（`spec/freeze-manifest.md`，SCOPE 41 文件；候选 tag `spec-freeze-candidate`〔W0〕，最近一次候选重冻结 2026-11-28 GS1-0/TM-0/G-S3/G-S5 批）。
- **裁定**：**GO——候选 → 冻结**（所有者，2026-12-22）。冻结 tag `spec-freeze` 钉于本批落地提交。
- **冻结的含义**：冻结对象是 SCOPE 41 文件的**内容与文义**（EBNF/GBNF 文法、18 条小步语义、modes/effects/cap 体系、诊断码登记、UB 矩阵、conformance 登记与门禁工具面），**不是**定理证明的完成度（T4 残余义务的持有方式见 §4）。冻结后任何 SCOPE 改动必须走 `04 §9` 变更规则：变更记录＋评审依据＋`python tools/freeze-hash --write` 重生成指纹；`--check` 失败即指纹漂移，不得越过评审提交。

## 2. 机器证据（2026-12-21 实跑，HEAD `dc88ba4`）

| 面 | 结果 |
|---|---|
| 指纹门 | `python tools/freeze-hash --check` **PASS**（41 files in sync） |
| 文档总门 | `bash tools/check-docs.sh` **SUMMARY PASS**（29 门；Lean 面与真板面 documented-pending 为既有口径） |
| conformance | `python tools/conformance-run` **SUMMARY PASS**（accept 41／reject 72／warn 7／checker-spike 4+15／pending 0） |

**零漂移证明**：最后一批 SCOPE 变更随 `32a48cc`（E9＋F1，2026-12-20；conformance-README 指纹行）入库；其后 8 笔提交（R6 `81b4c05`/`dfba06f`、C2 `fa2c1b9`、R7 `830a0e1`/`7dfda41`/`062c940`、V6 `dc88ba4`——仅触 SCOPE 外的 `spec/cost.md` 等）逐笔零 SCOPE 触碰；当前 `--check` PASS 即工作树与登记指纹零漂移的机器证明。

## 3. 前置与演进收口核对

1. **G0 挂账裁定**：三项挂账（注解型数组字面量 checker 判型／变量条件 while 下 `break` E-LS-UNBOUND 误报／slab-growth.c DCE 测量面）已随 E9/E9-fix（2026-12-20）与 F1（2026-12-20）批全部销账——15 号计划 CL 0.1.1 在册；
2. **演进收口审计**：候选重冻结（2026-11-28）至今的全部 SCOPE 演进（S4-1..S4-18 五批＋S5-1..S5-12＋SP5 系＋SD1–SD9＋E7/E8/E9/E9-fix＋F1）均在 freeze-manifest §3 变更记录留痕、指纹随行重生成，无静默变更；
3. **冲突面**：spec 与 00 无未决歧义在队（`spec/README.md` 评审要求渠道）。

## 4. 冻结面边界注记（如实登记，不阻塞）

1. **T4 完整定理面**（评审议定「方式 A」分层口径）：
   - **模型层——已机械化**：T4a F0 核心与 T4b/c/d/e 运行时模型全部机械化（`lean/LSys/{T4a,Mmio,Ffi,Stack,Threads}.lean`，A 线收口 2026-10-22，无 `sorryAx`）；
   - **判定层——已 Enforced／已裁定**：线程域 H-LS-3 `well_typed_trace_race_free`（S5-2）；中断/DMA 域 H-LS-16 走 S5-3 降级裁定——可判定模型＋反例搜索、维持 Protocol（Iris 级升级路径后置）；
   - **完整定理层——显式登记持有**：T4a 块闭包强归纳（t4-proof 的 Progress／`L-NoStuck` 条件骨架）、后端 volatile 验证（T4b `HonorsVolatile` 具名信任）、callee nounwind 验证（T4c `HonorsNounwind`）、静态栈分析接入（T4d）、Iris 级并发定理（T4e 线程域之外）——在 `spec/t4-proof.md`、`spec/trust.md` 与 `H-LS-*` 显式登记，**升级走 04 §9 变更轨（S5-2 先例），不动冻结面**；
   - **冻结门依据**：语义冻结 = M2/M3 纸面证明＋R1–R8 正负例＋`Σ'`/`H` 规则（t4-proof「冻结门判定」节所引 04 §14.6）——t4-proof「冻结门判定」审计 2026-10-19 通过（L1/L2 均过），T4b–e 完成从来不是冻结门的判定条件。
2. **LS-21 成本表维持 Protocol**：ls-cost-gate held-out 中位 16.4% ＞ 10%（`results/C2-ls-21-gate.md`），H-LS-21 不升格（G4「或」门等量支独立成立——14 号 CL 0.12.7）；
3. **H-LS-16 中断/DMA 域维持 Protocol**（S5-3 降级裁定在册），与 §4.1 判定层注记一致。

## 5. 冻结后闸序影响

- **G2（全量 102 程序 self-diff 重跑）解锁排期**——三个机器核与 conformance 语料均以冻结后的纸面条款为输入；
- G2 双径若暴露 spec 缺口：走冻结变更评审（`04 §9`）——不静默续改、不带病过闸（15 号 §4 枪毙条件 2 保持效力）；
- G3（hosted stdlib 定义）同样以冻结文本为基线，「宁窄勿宽」原则随冻结锁入。

## 6. 落地清单（fix(gate) 轨，S5-1 `c765958` 先例同构）

| 项 | 内容 |
|---|---|
| PLANS 接入 | `tools/trailer-check`＋`tools/dag-check` 增 `15-自举五闸-执行计划.md`（G0–G5 任务宇宙；计划本体留工作区盘读） |
| 头模板同步 | `tools/freeze-hash` HEADER／FOOTER 状态行候选 → 冻结（防 fresh 重建静默回滚） |
| 状态位变更 | `spec/freeze-manifest.md` 状态／作用／§1 用语＋tag 链尾注＋G1 变更记录行 |
| 指纹定格 | `freeze-hash --write` 重生成三行（trailer-check／dag-check／freeze-hash 本批变更条目；SCOPE 计数不变，41） |
| 状态表刷新 | `spec/README.md`：11 行「L1 候选」升「L1」、semantics.md 行「草稿」升「冻结（L1）」、登记处行 SCOPE 计数修正（34 → 41）、状态口径段刷新＋T4b–e 持有注记、变更记录行 |
| 计划收口 | 15 号计划：状态行草案 → 在执行、§0/§2 G1 行已完成、G2/G3/G5 依赖注记、CL 0.1.3 |
| tag | `spec-freeze`（annotated，钉于本批提交，随批推送） |

## 7. 验证

- 落地后 `python tools/freeze-hash --check` **PASS**（41 files，三行指纹随本批工具变更重生成）；
- `bash tools/check-docs.sh` **SUMMARY PASS**（29 门——含 doc-lint 对本报告 `commit：` 字段、dag-check 对 15 号计划接入后的锚点/孤儿扫描）；
- 提交经 commit-msg 钩子（trailer-check `--msg-file`）验证 `Task-Id: G1`（15 号计划在册）与 `Spec-Ref` 路径存在。

> AI生成
