# spec/ · S-1 规范清单

> 上位：[`04-S-1-执行计划.md`](../04-S-1-执行计划.md) §0/§4。
> **规则**：不要创建空文件冒充「已完成」。状态只有 `未开始 / 草稿 / 评审中 / 冻结`。

| 文件 | 类别 | 状态 | 负责人 | DoD（摘要） |
|---|---|---|---|---|
| `ub.md` | 必须 | **冻结（L1）** | — | 15 条 UB + oracle + RTT v1 provenance（Q5 已关闭） |
| `modes.md` | 必须 | **冻结（L1）** | 语言负责人 | 区域格 + R1–R8 + 约束推断 + 视图规则 + `val` 别名（ADR-31）+ 未初始化 `let`；Q1/Q8/Q9 已裁定 |
| `semantics.md` | 必须 | **冻结（L1）** | 语言负责人 | 18 条小步规则；R1–R8 带 `⊣ Σ'`/`H` 写回；L1/L2；T1a/T1–T3 证明草稿；T4 明确未证明（残余定理义务在 SCOPE 外 t4-proof/trust 显式登记，04 §9 升级轨）；「F0 模型：结果类型化」小节记录 `ok`/`aborts` 判断（已机械化） |
| `t4-proof.md` | 支撑（证明） | **草稿（M0/M1 完成，M2/M3 核心写出）** | 语言负责人 | M0/M1 纸面证明；M2 L-Adequacy/Preservation/L4 + M3 核心（S10/S11/S14 条件，S12 收口）；`bad()` 重放 REJECT；L1/L2 **通过（纸面）**；T4a 条件成立（`CAP_ALLOC_OK`/`CAPS`）；T4b–e 未完成；L3 部分（L-Term 机械化） |
| `effects.md` | 必须 | **冻结（L1）** | — | 效果集 + gate matrix + `Unsafe` 终止三条件；checker-spike 已实现 `trusted.lock` 子集、传递 `rawptr`、boundary 并集；最终 schema 待 `ls-sem` |
| `image.md` | 必须 | **草稿（不变量 + loader 伪代码）** | — | header/段/cap 表/验签/防回滚/loader 伪代码 |
| `baremetal.md` | 支撑 | **草稿（Q6 C ABI v1 已定）** | — | 属性/asm/link/naked/入口/C ABI 映射；ABI 冻结套件待 S1 |
| `resource.md` | 支撑 | **草稿（defer/must_release 规则）** | — | `defer` LIFO/错误路径、`#[must_release]`、泄漏检查；checker 仅 `let _` |
| `cap-context.md` | 支撑 | **冻结（L1）** | — | 模块 `#[cap]` 词法/不可放宽/无继承 + 每模块旋钮；子模块检查待 `ls-sem` |
| `toolchain.md` | 支撑 | **草稿（Q7 三目标矩阵已定）** | — | `[target]` + SVD/bindgen + 可复现；Q7-1…Q7-4 待 S1/S2 |
| `cost.md` | skeleton | **skeleton** | — | 只写接口与待办 |
| `trust.md` | skeleton | **skeleton** | — | 只写接口与待办 |
| `coherence.md` | skeleton | **skeleton** | — | 只写接口与待办 |
| `foundations.md` | 支撑 | **skeleton（选型 + 映射 M1–M10）** | — | 数学工具选型、替换清单、纪律 F1–F6、落地顺序 |
| `langSysQuanta.ebnf` | 必须 | **冻结（L1；v2.3，119 产生式）** | — | 覆盖 00 §5 全部代码块（§5.1–§5.11）；语法门 `python tests/syntax/run.py` 139 文件全 PASS（2026-11-28 实跑） |
| `langSysQuanta.gbnf` | 派生 | **生成物 · 冻结（L1，随 EBNF 重生成）** | — | `tools/ebnf-parse --gbnf`；`tests/syntax/gbnf_diff.py` golden diff |
| `elaboration.md` | 支撑（G4） | **冻结（L1）** | 语言负责人 | 119 产生式归属、脱糖 E1–E21、F0/F_thr/F_unsafe/F_ffi 矩阵；elaborator 未实现 |
| `bls.md` | 支撑（bootstrap） | **冻结（L1；bls 实现声明随里程碑更新）** | 工具链 | B-LS 子集 / seed 契约 / 阶段判据 |
| `feature-coverage.md` | 支撑（冻结） | **冻结（L1）** | 语言负责人 | 特性 × `F0`/T4a 覆盖表；R1–R8 语料矩阵；L1 冻结清单 |
| `f0.md` | 必须（冻结范围） | **冻结（L1）** | 语言负责人 | `F0` 唯一权威定义；排除项 → `H-LS-*`/T4b–T4e；B-LS ⊄ `F0` |
| `freeze-manifest.md` | 必须（冻结） | **冻结登记处（L1，2026-12-22 G1 评审）** | 语言负责人 | L1 冻结的 SHA-256（SCOPE 41 文件；候选 2026-11-28、G1 评审核对后冻结 2026-12-22）；`freeze-hash --check` 绿 |
| `REQ-registry.md` | 支撑（追溯） | **草稿（P1 建，2026-11-27）** | 语言负责人 | 「需求 ↔ AC ↔ 语料 ↔ 任务」唯一登记索引（109 项 REQ）；S0′ SP1–SP7 承接已回填；`tools/req-registry --check` 机器校验 |
| `diagnostics.md` | 必须（登记处） | **冻结（L1；41 码，含 TM-0 补登记 `E-LS-MODE`）** | 语言负责人 | `E-LS-*`/`W-LS-*` 发布版登记处（由 00 §6.4 经 `tools/diag-extract` 机械抽取）；`diag-extract --check` 与 `doc-lint --strict` 全绿 |
| `gs5-bench.md` | 支撑（评测，G-S5） | **冻结（裁定点，2026-11-28）** | 工具链 | 四项裁定（p90 / CLI 含启动 / 10k-50k-200k 三档 / VM 主测＋Actions 佐证）；编辑脚本 E1–E5 对表 00 §6.11；结果契约 `results/gs5-*.json`；阶段 0–2（任务号 GS5-0） |
| `gs3-bench.md` | 支撑（评测，G-S3） | **冻结（裁定点，2026-11-28）** | 工具链 | 四项裁定（温度 0＋模型版本钉入＋轮预算 3 / Rust 臂阶段 0 / 17 任务原样 / 全文件重写＋harness difflib）；34 任务三臂判定器契约；循环协议与 prompt 哈希；gold 孪生 3 项；缺口登记；阶段 0–2（任务号 GS3-0，真实现测待 SP1；真实模型 run 待所有者授权） |
| `test-matrix.md` | 支撑（测试设计，G-S1） | **冻结（裁定点，2026-11-28）** | 语言负责人 | 三项裁定（D-TM-1 双例规则升门禁·实现面即双例面 / D-TM-2 变异器先 spike 不入库 / D-TM-3 组合正例进 accept）；等价类矩阵方法＋首批落地表（实测定形）；分级收紧节奏（收 0–3）；oracle 四层（任务号 TM-0）；`tools/corpus-coverage` 第十门承载 |
| `gs1-bench.md` | 支撑（验证，G-S1/S2） | **冻结（裁定点，2026-11-28）** | 语言负责人 | 三层证据链（L1 静态墙/L2 形式层/L3 运行时）＋UB 矩阵 15 行（折叠 corpus-coverage 第二表，D-GS1-1）；unsafe_surface 类目表 v1（D-GS1-2）；Rust 对照首件 slab（D-GS1-3）；LS-01 判决绑 S0″（D-GS1-4）；阶段 0–3 承接（任务号 GS1-0）；基线 [`results/gs1-baseline-20261128.md`](../results/gs1-baseline-20261128.md) |

> **A 线证据索引**：非 F0 UB 的运行时模型（UB-13 / UB-11 / UB-15 / UB-8-9-10 / UB-5）已全部机械化，
> 模型/公理/边界/遗留假设集中登记在 [`results/A-line-summary.md`](../results/A-line-summary.md)。

> **状态口径（2026-12-22 G1 冻结评审刷新）**：凡进入 [`freeze-manifest.md`](freeze-manifest.md) SCOPE
> （41 文件）的规范文件状态为「**冻结（L1）**」——2026-11-28 候选、2026-12-22 G1 评审核对后冻结
> （评审纪要 [`../results/G1-semantic-freeze.md`](../results/G1-semantic-freeze.md)）；内容改动
> 必须走 `04 §9` 变更规则并 `python tools/freeze-hash --write` 重新生成指纹、评审留痕；
> SCOPE 外文件（`t4-proof`/`image`/`baremetal`/`resource`/`toolchain`/`cost`/`trust`/
> `coherence`/`foundations`/`REQ-registry`）维持草稿/skeleton，演进不受指纹门约束——T4b–e
> 残余定理义务即在此面显式登记持有（t4-proof「冻结门判定」表 2026-10-19 已审计；升级走 04 §9）；
> 四份评测与测试协议（`gs1`/`gs3`/`gs5`/`test-matrix`）为「冻结（裁定点）」。

## 评审要求

- 每份规范必须引用对应的 00 章节、`H-LS-*` 与 ADR；
- 每条规则必须有正例与负例（`tests/conformance/`）；
- 规范与 00 冲突时按派生方向处置：00 过时 → 更新 00 后 `python tools/diag-extract --write` 重抽取并走重冻结；spec 越权 → 回退规格变更流程（`02` ADR / `04 §9`）；语义歧义进决策队列。边界/部署以 02 为准，交付以 04 为准；
- 冻结后修改必须走 02 的 ADR 或 04 §9 的变更规则。

## 变更记录（只增不减）

| 日期 | 变更摘要 |
|---|---|
| 2026-10-18 | 建稿（`eeffad9`）：S-1 规范清单与 DoD 摘要 |
| 2026-11-28 | 状态表整体刷新（S-1 收官与 TM-0/GS 线同步）：12 份 SCOPE 内规范由「草稿」改「冻结（L1 候选）」，`gbnf` 标生成物、`freeze-manifest` 行改冻结登记处；EBNF v2.3/119（原 v2.2/117）；语法门 139 文件（原 86/86）；诊断码 40→41；elaboration 117→119；补 `REQ-registry.md` 登记行；新增状态口径说明；无规范内容变更 |
| 2026-12-22 | G1 语义冻结评审（15 号五闸计划 G1 闸）：freeze-manifest 状态位 候选→冻结（GO——所有者裁定；评审纪要 `results/G1-semantic-freeze.md`）；状态表 11 行「L1 候选」升「L1」，semantics.md 行「草稿」升「冻结（L1）」（T4 残余注记入 DoD），freeze-manifest 行改「冻结登记处（L1）」并修 SCOPE 计数（34→41）；T4b–e 残余定理义务注记为 SCOPE 外显式持有（04 §9 升级轨） |

> AI生成
