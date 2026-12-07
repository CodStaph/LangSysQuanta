# AGENTS.md · LangSysQuanta AI 协作行为约束

> Layer 1 承载物（SDD-Plus §3.3 / §7）：本文件是 AI 编码会话的**唯一行为约束源**。

| 版本 | v1.6 |
|---|---|
| 生效日期 | 2026-11-28 |
| 修订权限 | 仓库所有者；修订走评审留痕（SDD-Plus §11.3） |
| 上位 | [`SDD-Plus开发规范.md`](SDD-Plus开发规范.md) §3.3（五章结构强制） |

---

## 1. 版本信息

| 项 | 值 |
|---|---|
| 版本 | v1.6（v1.0 随 P0；v1.1 随 P1；v1.2 随 P2 补全门禁面；v1.3 随 G4-07 断言落地；v1.4 随 TM-0 双例门接入；v1.5 随锚点门落地；v1.6 随 A–F 补洞轮落地） |
| 生效 | 2026-11-28 |
| 修订权限 | 仓库所有者；每次修订追加文末 Change Log（只增不减） |
| 冲突基准 | SDD-Plus 开发规范（方法论层）；本文件为其在本仓库的执行实例 |

## 2. 核心原则

1. **权威分层（单一事实源）**：`00`（愿景，local-only）→ `spec/`（规格，**编码唯一权威**）→ `02`（ADR）→ `04`/`05`（计划）→ 代码。派生单向：`spec/diagnostics.md` 由 `00 §6.4` 经 `tools/diag-extract` 机械抽取，禁止手改。
2. **冻结清单禁改**：[`spec/freeze-manifest.md`](spec/freeze-manifest.md) SCOPE 内文件（名单以指纹块为准）的任何改动，必须 `python tools/freeze-hash --write` 重新生成指纹，并在提交说明中显式留痕（变更理由 + 评审依据）。
3. **语料约定（反例优先）**：一个文件只测一个错误；`reject/*.ls` 首行必须为 `// EXPECT: <码>`；目录即注册、注册即执行——`tools/conformance-run` 全量 glob，写完未执行的语料不存在灰色地带。
4. **文档纪律**：修改任何存量文档先在同目录建 `<name>.swp` 备份，更新确认无误后经所有者许可再删除；文档读写一律使用专用文件工具（禁 PowerShell 改写文本）；规范类文档修订在尾部追加 Change Log（只增不减，历史条目不得改动）。
5. **AI 边界铁律**：发现 Spec 未覆盖场景必须停止并报告，由人决定是否扩展 Spec；禁止 AI 自行补全实现或静默偏离规格。
6. **d303500 规则（黄金测试注册即执行）**：任何新增测试/语料必须在同一提交内被门禁命令实际执行；`tests/conformance/` 的执行面由 `conformance-run` 全量 glob 保证，`bootstrap/bls/tests/` 的执行面由 `bootstrap/ci/run-stage1.sh` 的测试循环保证（d303500：stage1_trait_calls 曾写完未入 CI 循环）。G4-07 提交构成机器断言已落地为 [`tools/red-timing`](tools/red-timing)：feat 提交触及实现面（`bootstrap/`、`tools/checker-spike/`、`tools/ls-sem/`、`spec/langSysQuanta.ebnf`、`spec/langSysQuanta.gbnf`）时必须同批携带负例语料（`tests/conformance/reject/`、`tests/conformance/checker-spike/reject/`、`bootstrap/bls/tests/reject/`），或以 `Corpus-Ref: <前置提交>` 引用语料先行提交（RED 先行时序）；自 baseline `b342dc3` 后增量强制，存量豁免见附表。**引用有效性**（A/B，v1.6）：`Task-Id` 必须属任务全集（04/05/06 计划表∪REQ 登记表∪「任务号」登记面；`tools/trailer-check` 机器校验，commit-msg hook 强制、fail-closed）；`Spec-Ref`/`Spec-Id` 中每个路径必须存在、每个 § 锚点必须可解析（同款工具校验）。
7. **追溯主键（REQ 登记表）**：[`spec/REQ-registry.md`](spec/REQ-registry.md) 是「需求 ↔ AC ↔ 语料 ↔ 任务」的唯一登记索引，新诊断码/里程碑必须同步增改对应行；一致性由 [`tools/req-registry --check`](tools/req-registry) 机器校验，提交在 05 计划表登记依赖与关联 REQ，由 [`tools/dag-check`](tools/dag-check) 校验无环与悬空（SDD-Plus §4.3/§5.4）；计划表状态与证据锚的一致性由核心原则 10 的锚点差集门承载。
8. **归因纪律**：缺陷修复留档必按 [`results/TEMPLATE.md`](results/TEMPLATE.md) 缺陷单模板三必填（归因 A/B/C、关联 AC、发现阶段）；A 类修复必须同批附回归语料（`// EXPECT:` 注解），否则提交拒绝（SDD-Plus §9.2 强制补回归）；里程碑指标快照由 [`tools/metrics`](tools/metrics) 自动采集（§10）。
9. **澄清打标格式**：草稿期不确定项必须打标 `[NEEDS CLARIFICATION]`（半角方括号，行内紧邻不确定条款）；解决时删除标记并以决策队列条目替换；残留标记由 [`tools/g0-scan`](tools/g0-scan) 机器拦截（G0-02）；规则文本引用标记时必须加反引号以免误报。
10. **计划层状态同步（锚点纪律，SDD-Plus §8.2/§8.4 延伸，2026-11-28）**：
    1. 任务证据物（`results/<任务号>-*.md` 报告、tag、metrics 快照）入库的提交必须**同批**更新计划登记面（04/05/06 里程碑表、[`spec/REQ-registry.md`](spec/REQ-registry.md) 或 [`spec/freeze-manifest.md`](spec/freeze-manifest.md) 记录行）——完成行死锚、未开始行已有报告、报告未在册三类漂移由 [`tools/dag-check`](tools/dag-check) 锚点差集机器拦截（存量豁免基线内嵌于脚本，只减不增）；
    2. 计划表「已完成」行必须携带可解析的证据锚（`results/` 路径；删除线条目豁免）；
    3. 计划/评审叙述中的计数与状态断言必须携带**测量日期与来源命令**（或声明「以 <命令> 输出为准」），禁止无锚点数字；**报告计数统一口径**（F-3，2026-12-08）：`results/` 报告数一律按**排除 `TEMPLATE.md`** 计（模板非证据报告；与 [`tools/dag-check`](tools/dag-check) / [`tools/metrics`](tools/metrics) 输出口径一致，工具输出行自标口径）；
    4. 每个 S 阶段 Go/No-Go 前执行一次 00–06 ↔ git tag/提交/results 的全量一致性审计（R-42 类交付清单核对），结论写入收官评审记录（见 06 §5 收官前置核对）。
11. **表面集完备性与会话收尾纪律（C/D，2026-11-28）**：
    1. **全部 tracked `.ls` 语料必须在冻结 EBNF 可接受面内**（[`tools/surface-coverage`](tools/surface-coverage) 第十一门；2026-12-06 实跑 320 文件）；ls-sem 判定面超前于冻结语法的新形态须经分诊入只减不增基线并登记消化路径——SP1 已完成（2026-12-06）未吸收此类缺口，现消化路径为 EBNF 演进（02 ADR/04 §9）或收官审计裁决（SDD-Plus G5-08）；
    2. **AI 会话收尾不得自报完成**：须实跑 `python tools/session-gate`（十三项检查：十一门＋conformance＋诊断登记自洽＋`git status --porcelain` 干净性）；任一门红或工作树非空即会话未收尾；
    3. **周巡检**（E）：`python tools/session-gate --patrol`（所有者手动或后续经调度工具周期触发——2026-11-28 定时任务创建经所有者取消，未部署），快照落 local-only `patrol/`；检出门禁红＝告警处置项，检出阶段收官事件（新 `results/*-review.md` 或新 tag）＝G5-08 全量审计触发；

## 3. AI 安全约束（红线，禁止降级）

1. **禁止绕过冻结指纹门**：`python tools/freeze-hash --check` 失败时，不得以注释检查、改动清单、跳过步骤等任何方式继续提交；
2. **禁止将未在册测试声明为通过**：任何"通过"声明必须绑定实际执行的命令与输出（`results/` 证据格式：命令 + 输出关键行 + commit）；
3. **禁止未过门禁提交/推送**：`bash tools/check-docs.sh` 与 `python tools/conformance-run` 未全绿不得 commit/push（pre-push hook 强制）；
4. **禁止静默修改门禁工具**：`tools/` 内检查脚本（全部名单见 [`spec/freeze-manifest.md`](spec/freeze-manifest.md) 指纹块 SCOPE 列）变更必须重冻结指纹并留痕评审——门禁自身在冻结清单内，此条由指纹门机器强制；
5. **禁止替用户执行未确认操作**：git push、删除 `.swp` 备份、删除任何用户文件，须先取得明确确认。

## 4. 命令表（全量验收命令清单，逐条可直接复制执行）

### 4.1 本地门禁（每次文档 / 工具 / 语料改动后执行）

```bash
bash tools/check-docs.sh          # 十一门：doc-lint --strict + diag-extract --check + freeze-hash --check + grammar-coverage + req-registry --check + dag-check + sec-audit + g0-scan + red-timing + corpus-coverage + surface-coverage
python tools/conformance-run      # ls-sem 检查器门：accept 0 诊断 | reject 期望码 | pending 必须为空 | 计数与 README 比对
python tools/session-gate         # 会话收尾门（原则 11）：十一门 + conformance + 登记 self-check + 工作树干净性
python tools/session-gate --patrol # 周巡检（原则 11.3）：同上 + 快照落 patrol/ + 漂移/收官事件检测（不阻断）
python tools/trailer-check --audit # 提交 trailer 引用存量审计（A/B）：历史 trailer 全量验证
python tools/hollow-audit --auto   # F2 空洞引用批审材料（warn 级，人工仲裁；G5-08 辅助）
python tools/diag-extract --selfcheck   # 不依赖 00 的三方一致性：语料 EXPECT 码 ⊆ 登记码（diagnostics.md + bls.md §5.1）
python tools/req-registry --check # REQ 登记表 vs 四源同步 + 文件引用存在性（G1-03）
python tools/dag-check            # 计划表（04/05/06）依赖 DAG＋锚点差集：无环/悬空、完成行证据锚、未开始行无报告、报告在册（G3-04＋SDD-Plus §8.2/§8.4；本地全量，CI 无稿降级）
python tools/sec-audit            # G5-06：依赖零漂移断言（ADR-29）+ 密钥特征扫描
python tools/g0-scan               # G0-02 澄清残留 + G0-04 模糊用语（表格行/编号条款行）
python tools/red-timing             # G4-07 RED 时序：feat 实现提交必须含负例语料或 Corpus-Ref 前置引用
python tools/corpus-coverage        # TM-0 D-TM-1 双例规则：实现面即双例面（基线豁免见 spec/test-matrix.md）
python tools/metrics --write TAG  # 指标快照落 results/metrics-<TAG>.md（§10，里程碑归档）
bash tools/install-hooks.sh       # 一次性挂载 commit-msg / pre-push 到 .git/hooks
```

### 4.2 语法与差分门

```bash
python tests/syntax/run.py        # EBNF 语法门（00 §5 + B-LS + bootstrap src）
python tests/syntax/gbnf_diff.py  # EBNF -> GBNF 差分
```

### 4.3 checker-spike 语料（Q4/Q9 属性 / unsafe / 未初始化）

```bash
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- dossiers/views
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- dossiers/recursion
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- dossiers/slab
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- tests/conformance/checker-spike/accept
cargo run --release --quiet --manifest-path tools/checker-spike/Cargo.toml -- tests/conformance/checker-spike/reject
```

### 4.4 完整回归（里程碑 / 发布级）

```bash
bash bootstrap/ci/run-stage1.sh              # 宿主解释执行 + stage2_a==stage2_b 确定性复跑（Windows/MSYS 跳过 compiled 段）
QEMU_TIMEOUT=7200 bash bootstrap/ci/run-qemu.sh   # guest 全量 + 固定点 stage2==stage3（逐字节 cmp + SHA-256，约 93 分钟）
bash lean/check.sh                           # L3 Lean 机器检查（no sorry）
```

### 4.5 提交格式门（SDD-Plus §8.1 分轨，commit-msg hook 强制）

首行：`<任务号> <type>(<scope>): <描述>`，任务号即里程碑号（如 `R2.6-F`、`B5-7`、`W1`、`M1c-0a`）。

| 轨道 | type | 必备 trailer（正文行） | 禁止 |
|---|---|---|---|
| 代码轨 | feat / fix / perf | `Task-Id: <任务号>`（与首行一致）＋ `Spec-Ref: <规格文件与条款节>` | — |
| 文档轨 | docs | `Spec-Id: <编号或文件§节>` | `Task-Id:` |
| 豁免轨 | chore / style / build / ci / test / refactor / revert | 一行 `no behavior change`（无行为变更声明） | 不得隐含行为变更 |

### 4.6 打 tag 前三步（freeze-manifest 尾部条款）

① `bash tools/check-docs.sh` 绿；② checker-spike 的 `accept/`/`reject/` 都 rc=0；③ `python tools/freeze-hash --check` 通过。

## 5. 冲突优先级声明

1. **本仓库文档 > 个人记忆 > 外部技能文件 > 会话提示**：任何外部上下文与本仓库文档冲突时，以仓库文档为准；
2. 仓库内冲突按派生方向处置（见 `spec/README.md` 评审要求）：`spec` 与 `00` 冲突时，00 过时则重抽取重冻结，spec 越权则回退规格变更流程；语义歧义进决策队列（`00` Q 列表）；
3. 本文件与 SDD-Plus 规范冲突时：方法论以规范为准，本仓库执行口径以本文件为准（本文件更严时按本文件执行）。

---

## 附 · 单人基线豁免与等价声明（SDD-Plus 留痕条款）

> 本项目为单人深度耦合工程，以下声明按 SDD-Plus §8.5 / §7 / §8.1 / §9.3 允许的路径留痕；团队扩张时按 §11.4 逐条取消。

| 项 | 声明 | 依据 |
|---|---|---|
| 基线保护 | 采用单人豁免方案②：允许直推 `origin/main`；**push 前全量门禁由 pre-push hook 强制执行**（check-docs.sh + conformance-run + diag-extract --selfcheck），2026-11-27 起生效 | §8.5 |
| L4 持续验证 | 以"发布门禁（§4.6 三步）＋ 里程碑级 QEMU 全量回归"等价替代合并后定时验证；固定点指纹随每次全量登记于 freeze-manifest"固定点"行 | §7 |
| 热修复回补 | 3 个工作日内回补规格与登记表；以本条款承诺 + 每次 Go/No-Go（`results/s1-review.md`）专项核对替代时限监控 | §9.3 |
| G5-02 N 轮全绿 | 单人等价声明：每里程碑 1 轮 QEMU 全量（`RESULT=PASS`）+ `stage2_a == stage2_b` 确定性复跑，两证据齐备即视为该里程碑收敛；轮次口径由 `tools/metrics` 快照归档；偏离此口径须在下一次 Go/No-Go 裁定 | §2.5/§5.6 |
| 存量提交豁免 | trailer 制度自本文件落地后的首个提交起强制；此前 243 条存量提交整体豁免，豁免于 2026-11-27 失效 | §8.1 第 4 条 |
| G4-07 存量豁免 | RED 时序构成断言只管增量：baseline `b342dc3` 及此前提交整体豁免；其后 feat 实现提交由 [`tools/red-timing`](tools/red-timing) 机器强制（pre-push + CI 双拦截，CI 检出须 fetch-depth: 0） | §8.1 第 4 条 / §6 G4-07 |
| L2 hooks | hooks 不随克隆传播：克隆后必须执行 `bash tools/install-hooks.sh`；CI 校验 hooks 三件套在库与语法（install-hooks.sh --check） | §7 第 2 条 |
| 计划层状态同步 | 锚点差集三查（完成行证据锚存在／未开始行无报告／报告在册）由 [`tools/dag-check`](tools/dag-check) 机器校验；00–06 为 local-only，CI 检出降级跳过，门禁经 pre-push hook（Layer 2）本地强制——计划层门禁属本地纪律面 | §8.2/§8.4/§2.2 |
| 会话收尾与周巡检 | `tools/session-gate`（收尾阻断）与 `--patrol`（巡检告警、快照落 `patrol/`）为 wrapper：仅调用已冻结在册的门禁＋git 状态快照，无独立判定逻辑，故不入 SCOPE；任一被调用门禁的变更仍经该门禁自身 SCOPE 条目冻结 | §2.2/§7/§8.4 |
| F2 空洞引用批审 | `tools/hollow-audit` 产出的是**评审材料**（warn 级）：LLM/人工判定结论仅入 results/ 存档与 G5-08 抽检，禁止作为 block 门依据 | §2.4/§6 G5-08 |

---

## Change Log

> 纪律：只增不减；已发布条目禁止修改、删除或重排。

| 版本 | 日期 | 变更摘要 |
|---|---|---|
| v1.0 | 2026-11-27 | 首次发布：五章结构（版本信息 / 核心原则 / AI 安全约束 / 命令表 / 冲突优先级）＋ 单人豁免与等价声明；d303500 规则化；trailer 制度与存量豁免留痕（P0 整改 P0-1） |
| v1.1 | 2026-11-27 | P1 整改：核心原则新增第 7 条（REQ 登记表追溯主键，req-registry --check / dag-check）与第 8 条（归因纪律与 A 类强制回归）；命令表 4.1 补 req-registry / dag-check / metrics 三命令（P1-1/P1-2/P1-3/P1-4） |
| v1.2 | 2026-11-27 | P2 整改：核心原则新增第 9 条（澄清打标格式）；命令表 4.1 补 sec-audit（G5-06 依赖零漂移＋密钥扫描）与 g0-scan（G0-02/G0-04）；附表补 G5-02 单人等价声明（单轮 QEMU＋确定性复跑）；门禁工具 SCOPE 名单改引 freeze-manifest 指纹块 |
| v1.3 | 2026-11-27 | G4-07 落地：新增 [`tools/red-timing`](tools/red-timing) 提交构成断言（原声明裁剪项经追认转为实施；实现面/语料面/Corpus-Ref 协议见原则 6）；原则 2 硬编码 SCOPE 计数改为引用指纹块名单；命令表 4.1 的 check-docs.sh 枚举补全至九门；附表补 G4-07 存量豁免（baseline `b342dc3` 只管增量） |
| v1.4 | 2026-11-28 | TM-0 落地：命令表 4.1 补 [`tools/corpus-coverage`](tools/corpus-coverage)（spec/test-matrix.md D-TM-1 双例规则，十门）；CI 同步接入；基线豁免快照（2026-11-28，只减不增） |
| v1.5 | 2026-11-28 | 锚点门落地：新增核心原则 10（计划层状态同步四条：证据物同批登记／完成行证据锚／计数带测量日期与来源／阶段收官一致性审计）；`tools/dag-check` 扩展为 DAG＋锚点差集三查（解析面 05 → 04/05/06）；附表补计划层状态同步声明（CI 降级、pre-push 本地强制）；首跑拦截 05 的 S3-4 完成行死锚（报告未随声明落库） |
| v1.6 | 2026-11-28 | A–F 补洞轮（任务号 AF-SDD）：原则 6 补引用有效性（Task-Id∈任务全集／Spec-Ref 路径+§锚点存在，[`tools/trailer-check`](tools/trailer-check) 接 commit-msg hook，fail-closed；P0/P1/P2-SDD 历史豁免只减不增）；新增核心原则 11（C 表面集完备性+D 会话收尾纪律+E 周巡检：`surface-coverage` 第十一门 273 tracked .ls⊆冻结 EBNF 面〔4 项真实形缺口入分诊基线：fn 头 requires×2/泛型逗号/尾表达式〕、`session-gate` 十三项收尾门、`--patrol` 快照入 patrol/——定时部署经所有者取消，巡检手动/调度可触发）；命令表补 session-gate/trailer-check --audit/hollow-audit --auto；附表补 wrapper 定位与 F2 warn 级声明；SCOPE 34→37（trailer-check/surface-coverage/hollow-audit）重冻结 |
| v1.6.1 | 2026-12-06 | 表面基线 A+C 处置补录：①分诊误诊更正（原「泛型逗号/尾表达式」经最小复现实证为「调用点类型实参〔00 §5.2 D2 冲突〕」与「borrow 块缺分号」）；②A 项修形归零（fn 头契约子句序〔slab ref_clone/ref_put、combined、fixture〕与 borrow 分号〔accept-mode〕，ls-sem 双向验证均 ACCEPT）；③基线 4→2（slab 仅剩档案 `&mut` 迷记层；fixture 调用点实参）；④「挂 SP1」语境更正：SP1 已完成（2026-12-06）未吸收，消化路径＝EBNF 演进（02 ADR）或收官审计（SDD-Plus G5-08）；原则 11.1 正文同步（273→320）；`tools/surface-coverage` 基线注释与 `tools/README` 同步；shrink-only 纪律不变 |
| v1.6.2 | 2026-12-08 | F-3 报告计数口径统一（G5-08 审计待裁定④处置）：原则 10.3 补报告计数统一口径条款（`results/` 报告数一律排除 `TEMPLATE.md`，与 `tools/dag-check`/`tools/metrics` 输出一致，工具输出行自标口径）；`tools/dag-check` report_stems 排除 TEMPLATE＋计数行改注「excluding TEMPLATE.md」（判定逻辑不变：TEMPLATE 词干无数字，task-shaped 过滤本就跳过）；对齐依据＝metrics regression_rounds() 既有口径，非新造口径；dag-check 指纹随行重生成 |

> AI生成
