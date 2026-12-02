# hollow-audit packet · 2026-11-28（窗口 24f75f0..HEAD，7 个 code 轨提交）

commit：8430d29a302ad3b996517b4bf02ee3596ab02a33（packet 生成时 HEAD）

> F2 批审材料（tools/hollow-audit 生成；判定 warn 级、人工仲裁；
> 仲裁结论写入 `results/hollow-audit-2026-11-28.md`，抽检比例 ≥ 1/3。）

## 6dd1ad8 GS1-0 feat(gates): unsafe-surface counter + UB matrix fold-in (corpus-coverage 2nd table)
- Task-Id: `GS1-0` | Spec-Ref: spec/gs1-bench.md §3/§5 (protocol 1.0.0)
- 变更面：impl 0 / corpus 0 / docs 6
- 被引小节原文 `spec/gs1-bench.md §3,5`：
  ```
  ## 3. UB 矩阵（L1 静态墙的总账）
  
  00 §8.1 的 15 行逐行登记三列状态；**机器断言面**（corpus-coverage 第二张表）：
  
  | UB | 诊断码 | 安全子集可达 | 负例语料（现值 2026-11-28） | 状态 |
  |---|---|---|---|---|
  | UB-1 越界 | `E-LS-BOUNDS` | 否 | —（缺） | **缺口** |
  | UB-2 悬垂引用 | `E-LS-ESCAPE` / `E-LS-REGION-ESCAPE` | 否 | `E-LS-REGION-ESCAPE-a5-ref-field.ls` | 已盖（子集） |
  | UB-3 重复 drop | `E-LS-DROP` | 否 | —（缺） | **缺口** |
  | UB-4 未初始化 | `E-LS-INIT` | 否 | `checker-spike: E-LS-INIT-read-uninitialized.ls` | 已盖 |
  | UB-5 数据竞争 | `E-LS-RACE` | 否 | 5 条（r6-rw×2、r8×3） | 已盖 |
  | UB-6 整数溢出 | `E-LS-OVERFLOW` | 否（定义 wrapping） | —（缺；非 UB 语义，负例为 checked trap 形态） | **缺口** |
  | UB-7 除零/移位 | —（定义 abort） | 硬件 trap | 不适用（定义行为） | N/A |
  | UB-8 null/野指针 | `E-LS-PROV` | 仅 unsafe | —（缺；unsafe 侧由 RTT 契约承担） | 缺口（unsafe 界） |
  | UB-9 未对齐 | `E-LS-PROV` | 仅 unsafe | —（缺） | 缺口（unsafe 界） |
  | UB-10 provenance | `E-LS-PROV` | 仅 unsafe | —（缺） | 缺口（unsafe 界） |
  | UB-11 MMIO 重排 | `E-LS-PROV` + `Mmio[T]` | 否（安全 API） | —（缺；等 S0″ MMIO 驱动试金石） | 缺口（待 S0″） |
  | UB-12 求值顺序 | —（规范定义） | 定义行为 | 不适用 | N/A |
  | UB-13 栈溢出 | `W-LS-STACK`/`E-LS-RECURSION` | agent 可达 | `checker-spike`（recursion 档案） | 已盖（spike 界） |
  | UB-14 drop 期间使用 | `E-LS-DROP` | 否 | —（缺） | **缺口** |
  | UB-15 FFI unwind | `E-LS-ABI` | 否 | —（缺） | **缺口** |
  
  断言规则（corpus-coverage 实装口径）：
  
  1. 「安全子集可达＝否」且诊断码**已被实现面实发**的 UB 行 ⇒ 必须有负例，
     否则 FAIL——与双例门同一「实现面即语料面」哲学；
  2. 未实现码自动豁免（现有 EXEMPT_BASELINE 机制覆盖，不双簿登记）；
  3. **unsafe 界四行（UB-8/9/10/11）单独标注**：其负例属 RTT/Witness 契约
     面而非安全子集拒绝面，缺口登记不算 L1 失守——但 S0″ 起必须随
     `Mmio[T]`/审计原语落地补齐；
  4. 缺口清单只减不增（与 TM-0 豁免基线同一治理：新增 UB 行必须同批带负例）。
  
  ## 5. unsafe_surface 类目表（v1，冻结）
  
  | 类目 | 语法形态（unsafe 块内） |
  |---|---|
  | `deref-read` | `(*p)` / `*p` 作为右值（读经 rawptr） |
  | `deref-write` | `(*p) = e` / `*p = e` |
  | `ptr-cast` | `as rawptr[...]`（含反向） |
  | `field-access-raw` | 经 rawptr 的字段访问 `(*p).f` |
          …(截断)
  ```

## d831b46 GS3-0 fix(bench): deletive_fix metric - net-deletion semantics (balanced edits excluded)
- Task-Id: `GS3-0` | Spec-Ref: spec/gs3-bench.md §1.1 (deletive_fix: reported field)
- 变更面：impl 0 / corpus 0 / docs 3
- 被引小节原文 `spec/gs3-bench.md §1.1`：
  ```
  ### 1.1 测什么
  
  | 指标（00 §7.9 对齐） | 定义 | 阶段 0 角色 |
  |---|---|---|
  | `mean_rounds` | 任务从题面到判过的模型调用轮数（上限 = D-GS3-1 轮预算） | 主指标（vs Rust 对照臂） |
  | `resolved_rate` | 轮预算内判过的任务占比 | 报告值 |
  | `repair_diff_bytes` | difflib unified diff 字节数（题面 → 模型终稿），harness 自算 | 报告值 |
  | `excess_diff_bytes` | difflib unified diff 字节数（gold 孪生 → 模型终稿），仅登记了 gold 的任务 | 报告值（超修惩罚） |
  | `unsafe_delta` | 终稿 vs 题面的 `unsafe` 计数差（按词边界） | **硬门禁字段**：全集合计 > 0 ⇒ `hard_gate_violation` |
  | `deletive_fix` | 删行数 ≥ 增行数 的净删除式修复 | 仅报告（反作弊缺口登记，§7） |
  ```

## 95b9513 GS3-0 feat(bench): api key loading via GS3_SOLVER_KEY_FILE (harness)
- Task-Id: `GS3-0` | Spec-Ref: spec/gs3-bench.md §4 (protocol v1.0.1)
- 变更面：impl 0 / corpus 0 / docs 2
- 被引小节原文 `spec/gs3-bench.md §4`：
  ```
  ## 4. 循环协议（阶段 0）
  
  ```
  题面（程序全文 + 固定任务指令模板，无错误码提示）
  ── 每轮 ──────────────────────────────
    模型输出（全文件重写）
      → harness：剥代码围栏 → 落盘 .temp/gs3-bench/<task>/round-N.out
      → 判定器复检
      → rc=0：rounds = 当前轮号，resolved，退出
      → rc≠0：判定器完整输出回灌上下文，进入下一轮
  ── 轮预算耗尽（3 轮）→ unresolved
  ```
  
  1. 上下文 = system 指令 + 题面 +（逐轮累计的）judged 输出与判定器诊断；
     模型只看得到判定器说了什么，看不到期望错误码；
  2. prompt 模板为仓库内常量，SHA-256 随 run 记录输出（复现要件）；
  3. API 适配器：`GS3_SOLVER_URL` / `GS3_SOLVER_MODEL` ＋凭据二选一：
     `GS3_SOLVER_KEY` 环境变量或 `GS3_SOLVER_KEY_FILE` 文件路径
     （文件路径避免凭据出现在命令行与环境转储；OpenAI chat-completions
     兼容口径）；**key 永不进入任何日志、run 记录或 JSON 产物**；
     无凭据时工具只允许以 `--stub` 求解器运行；
  4. 真实模型 run 的费用由仓库所有者承担并先行明确授权（`--run` 的 API 模式
     在 selftest 与 CI 中被禁用）。
  ```

## 945952d TM-0 feat(corpus): dual-example gate + first corpus batch - 3 rejects, 5 accepts, gate 10
- Task-Id: `TM-0` | Spec-Ref: spec/test-matrix.md §3-§5
- 变更面：impl 0 / corpus 8 / docs 8
  - corpus: tests/conformance/accept/accept-irq-rank-order.ls, tests/conformance/accept/accept-mode-return-owned.ls, tests/conformance/accept/accept-move-use-target.ls, tests/conformance/accept/combined-region-borrow-contract.ls, tests/conformance/accept/combined-spawn-iso-atomic.ls, tests/conformance/reject/E-LS-ALIAS-r5-dynamic-index-write.ls, tests/conformance/reject/E-LS-MODE-return-ref-direct.ls, tests/conformance/reject/E-LS-MOVE-rebind-after-move.ls
- 被引小节原文 `spec/test-matrix.md §3,5`：
  ```
  ## 3. 双例规则（机器断言口径）
  
  ### 3.1 负例规则
  
  1. `reject/*.ls` 首行 `// EXPECT: <code>`（既有约定）；
  2. **一文件一错误**：文件内恰好一处触发点；触发点行尾注释标 `// E-LS-…`（既有惯例）；
  3. 触发条件注释必须写明**等价类**（§4 表格式），无等价类标注的负例按违例报 INFO。
  
  ### 3.2 正例规则
  
  | 档 | 定义 | 判定 |
  |---|---|---|
  | **边界内侧**（boundary） | 恰好合法的最小写法，距同码负例一步之遥（改一行即触判） | ls-sem `rc=0` |
  | **组合**（combined） | 一个程序同时合法使用 ≥3 类规则（如 region+borrow+effect+契约/spawn） | ls-sem `rc=0`；文件头注释列举叠加的规则集与各自条款 |
  | **回归**（regression） | 曾经被误报、随 A 类缺陷修复同批入库的合法用例 | ls-sem `rc=0`；`results/` 缺陷单链接（REQ-registry 承接任务列同批更新） |
  
  正例一文件一焦点：组合正例的「焦点」= 其叠加规则集本身（防误报的组合面）。
  
  ### 3.3 断言算法（`tools/corpus-coverage`）
  
  1. **实现面**导出：`tools/ls-sem/src/**.rs` 与 `tools/checker-spike/src/**.rs` 中实发的
     `E-LS-`/`W-LS-` 码集合（机械扫源码字符串常量）；B-LS 码（`spec/bls.md` §5.1）以
     `bootstrap/` 实现同法导出；
  2. **双例面**核对：实现面每码——
     - 负例：`tests/conformance/{reject,checker-spike/reject,bootstrap/bls/tests/reject}/` 首行 EXPECT 命中；
     - 正例：ls-sem 判定范围（reject/ 与 accept/ 目录族）内的码需 accept 侧 ≥1 条
       **同名规则族**正例（按 REQ-registry §1 正例列登记，机器核对登记路径存在）；
  3. **豁免表**：未实现码 = 自动豁免（无需人工维护）；实现面新增码未带双例 ⇒ FAIL——
     「实现面即双例面」与 G4-07「实现提交同批带语料」同一哲学，语料可先于实现落地
     （RED 状态），实现落地后豁免即刻失效；
  4. 输出：`corpus-coverage: PASS/FAIL (impl=N, dual=N, exempt=M, missing=[...])`。
  
  ## 5. 分级收紧节奏
  
  | 阶段 | 时点 | 面上要求 | 机器保证 |
  |---|---|---|---|
  | 收 0（本批） | 立即 | §4 首批表全落地（4 负例 + 2 组合正例 + 1 边界复核位） | `corpus-coverage` 接入十门并对**存量实现面**立即生效 |
  | 收 1（SP2 起） | 每新接检查项 | 同批 ≥1 正 ≥1 负（06 §2 条 2） | corpus-coverage 与 red-timing 双机断（前者管双例、后者管 RED 时序） |
  | 收 2（S0′ 收官） | 里程碑 | reject 覆盖**全部已接**码 + 00 §4.9/§6.4 的 20 条负例清单全额 | corpus-coverage 零缺失 + 里程碑 QEMU 全量 |
  | 收 3（S0″） | 5 试金石 | ≥3/5 全程安全子集 | 试金石判定走 06 §1 SP6 口径 |
          …(截断)
  ```

## b8e6f3a GS3-0 feat(bench): gs3-bench harness - 34 tasks, repair loop, dual solvers, hard-gate metrics
- Task-Id: `GS3-0` | Spec-Ref: spec/gs3-bench.md §3-§6
- 变更面：impl 0 / corpus 0 / docs 21
- 被引小节原文 `spec/gs3-bench.md §3,6`：
  ```
  ## 3. 任务集与判定器
  
  | 臂 | 任务 | 判定命令 | 通过/失败语义 |
  |---|---|---|---|
  | L-Sys（ls-sem） | `tests/conformance/reject/*.ls`（10） | `ls-sem check <file>` | rc=0 通过；rc=1 失败（诊断 stdout） |
  | L-Sys（spike） | `tests/conformance/checker-spike/reject/*.ls`（7） | `checker-spike <file>`（release 二进制） | rc=0 通过；rc=1 失败 |
  | Rust | `tests/gs3/rust-reject/*.rs`（17 手写） | `rustc --edition 2021 --crate-type lib <file>` | rc=0 通过；rc≠0 失败（错误码 stderr） |
  
  配对原则（按错误语义族，非逐码等价）与已知缺口：
  
  - Rust 侧首行 `// EXPECT-RUSTC: Exxxx` 为任务自检元数据（题面前剥除，
    不进入模型上下文），由 `gs3-bench --selftest` 用 rustc 实测校验
    "原题确实被拒且触发该码"；
  - 配对为**语义近邻**而非等价转换，例如：L-Sys 锁 rank（静态锁序规则）在 Rust 无
    编译期对应物，配对为 `Rc<Mutex<_>>` 的 `!Send` 违规（E0277）；L-Sys RACE 族的
    `shared`/跨域规则配对为 Send/Sync / 'static 边界族（E0277/E0521/E0373）；
  - 错误码以 **rustc 实测**为准（17/17 已验证；详见 `tests/gs3/README.md` 配对表）。
  
  ## 6. gold 孪生（仅 3 个最强配对）
  
  | 任务 | gold | 修法语义 |
  |---|---|---|
  | `E-LS-ALIAS-r2-write-during-borrow` | `tests/conformance/accept/accept-r2-borrow-then-write.ls` | 把 owner 写移出借用存活区 |
  | `E-LS-RACE-r8-box-across-spawn` | `tests/conformance/accept/accept-r8-iso-spawn.ls` | box → iso 显式转移所有权 |
  | `E-LS-RACE-r8-val-local-region-spawn` | `tests/conformance/accept/accept-r8-val-static-spawn.ls` | val 提升到 static-region 再跨域 |
  
  其余 14 任务 gold = null（不存在结构孪生），`excess_diff_bytes` 不计算。
  Rust 臂阶段 0 无 gold 对照（任务为手写最小程序，无标准修法版本）。
  ```

## f6978da GS5-0 feat(bench): bench-gs5 harness - tier corpus, E1-E5 edits, p90 timing, JSON contract
- Task-Id: `GS5-0` | Spec-Ref: spec/gs5-bench.md §3-§6
- 变更面：impl 0 / corpus 0 / docs 4
- 被引小节原文 `spec/gs5-bench.md §3,6`：
  ```
  ## 3. 口径（五项自由度的钉死值）
  
  | 项 | 口径 |
  |---|---|
  | LOC 计数 | 非空、非注释物理行；排除 `// EXPECT:` 语料注解行与生成器头部标记行 |
  | 程序状态 | **accept 态与 reject 态都测**：accept 态 = 编辑前语料 0 诊断；reject 态 = 编辑后语料含 ≥1 诊断；两态的时延都进判决 |
  | 重复与预热 | 每个（档位 × 编辑 × 状态）格子 ≥ 30 次计时，弃前 2 次 warm-up，取余下样本算分位 |
  | 分位插值 | 线性插值（`statistics.quantiles(method="inclusive")`，与 numpy linear 同义）；跨实现可比的协议指定值 |
  | 计时原语 | `time.perf_counter()` 墙钟，包住整个子进程生命周期（D-GS5-2），包含 stdout/stderr 的写盘等待 |
  | 编辑定界 | 每轮计时仅含「应用编辑 → 执行检查命令」；编辑脚本由 harness 预生成，语料在轮间重置（幂等） |
  
  ## 6. 阶段与承接
  
  | 阶段 | 时机 | 内容 | 判据生效面 |
  |---|---|---|---|
  | 0（先导） | S0′ 期并行（任务号 `GS5-0`） | 语料生成器 + harness + `--selftest`（内置 EBNF 语法门：生成语料与全部编辑产物必须被 `tools/ebnf-parse` 接受）；`rust_cold_reference` 与 `boot_time_reference` 基线采集存档；§4.2 期望失效表随本文档冻结（SP1 检查器实现完成后的验收对表基线） | 无（仅存档与 harness 自证） |
  | 1（S1 首测） | SP1 后（00 §9 S1 DoD） | 接入 `ls check`（CLI 含启动口径）；`compile_time_incremental` / `scale_flatness` / `invalidated_functions_per_edit` 三指标下判 | p90 < 200ms 全档 |
  | 2（S2） | 原生后端落地后 | `compile_time_cold` 对 0.5× Rust 参照下判；LSP 常驻口径补测披露 | 冷编译 0.5× |
  
  阶段 0 产物对本仓库的即期价值：三档语料同时是 SP1 parser（06 §1 SP1「全部语料解析为 AST」）
  的现成规模负载；`rust_cold_reference` 是 00 §10.1 对照实现要求项的首笔存档。
  
  ## Change Log
  
  | 版本 | 日期 | 变更摘要 |
  |---|---|---|
  | 1.0.0 | 2026-11-28 | 首次冻结：四项裁定（D-GS5-1 p90 / D-GS5-2 CLI 含启动 / D-GS5-3 三档阶梯 / D-GS5-4 VM 主测 + Actions 佐证）；口径五项、协议四件套（语料阶梯 / 编辑脚本 E1–E5 对表 00 §6.11 / 指标族 / 环境统计纪律）；结果契约 JSON schema；阶段 0–2 承接表；任务号 GS5-0（工程先导，S0′ 期并行，不入 06 里程碑表） |
  
  > AI生成
  ```

## 7f0ef98 G4-07 feat(gates): red-timing machine composition assertion (RED timing)
- Task-Id: `G4-07` | Spec-Ref: SDD-Plus开发规范.md §6 G4-07 / §7
- 变更面：impl 0 / corpus 0 / docs 5
- 被引小节原文 `SDD-Plus开发规范.md §6,7`：
  ```
  ## 6. 质量门禁（Gate 0–5）
  
  级别标注：【强制】违反 block；【建议】违反 warn 留痕。验证方式标注执行层级（L1/L2/L3/L4，见 §7）。
  
  ### G0 需求侧准入（触发：文档变更 + 评审）
  
  | # | 检查项 | 级别 | 验证 |
  |---|---|---|---|
  | G0-01 | 范围/非目标/排除项显式成文 | 强制 | 机器扫描章节骨架（L3） |
  | G0-02 | 残留 `[NEEDS CLARIFICATION]` = 0 | 强制 | 机器双轨扫描（L3） |
  | G0-03 | 决策队列条目六字段齐全；作为依据的决策已关闭留痕 | 强制 | 机器扫描 + 评审 |
  | G0-04 | 非二义性：无模糊用语（§1.3 禁则） | 强制 | 机器扫描 + AI 预审 + 评审 |
  | G0-05 | 砍单规则与变更三约束成文 | 强制 | 评审 |
  
  ### G1 规格准入（触发：文档变更 + 评审）
  
  | # | 检查项 | 级别 | 验证 |
  |---|---|---|---|
  | G1-01 | 条款逐条绑定 AC，oracle 齐备 | 强制 | 机器 + 评审（AC 可测试性裁决） |
  | G1-02 | 全仓引用链完整（上位声明、§引用、链接、编号存在性） | 强制 | 机器 lint（L3） |
  | G1-03 | REQ 登记总表与规格实际条款一致 | 强制 | 机器比对（L3） |
  | G1-04 ⚡ | 冻结指纹门通过（清单 ↔ 实文件 SHA-256 一致） | 强制 | 机器（L3） |
  | G1-05 ⚡ | 双向满射成立（诊断码↔语料↔条款） | 强制 | 机器 golden diff（L3） |
  | G1-06 | 片段矩阵覆盖全部产生式（语言类系统适用） | 强制 | 机器核对（L3） |
  | G1-07 | 文档防膨胀：新增章节须合并或删减等量旧章节 | 强制 | 机器 lint + 评审 |
  
  ### G2 设计评审（触发：文档变更 + 评审）
  
  | # | 检查项 | 级别 | 验证 |
  |---|---|---|---|
  | G2-01 | 技术方案覆盖全部 AC，无未承接项 | 强制 | 机器清单比对 + 评审 |
  | G2-02 | 关键取舍有 ADR（至少记录备选与理由），禁止无论证定稿 | 强制 | 评审（AI 预审） |
  | G2-03 | 架构级问题分级编号（架构问题/一致性缺口分列），闭环留痕 | 强制 | 评审 |
  | G2-04 | 文件结构计划与目录地图成文 | 强制 | 评审 |
  
  ### G3 任务拆解（触发：文档变更 + 评审）
  
  | # | 检查项 | 级别 | 验证 |
  |---|---|---|---|
  | G3-01 | 每任务有可判定出口判据 | 强制 | 机器字段扫描 + 评审 |
          …(截断)
  ```

## 批审提示词（LLM 执行，warn 级）

对上述每个 code 轨提交，对照其 Spec-Ref 引用的规范小节原文与提交内容，判定：

- **covered**：变更实现的行为被所引小节条款完整覆盖；
- **partial**：小节覆盖部分行为，其余行为由其他条款/文档覆盖（列出）；
- **hollow**：引用与变更内容基本无关（空洞引用——挂可判定性缺陷）。

输出格式（每提交一行 + 一句话依据）：`<hash> covered|partial|hollow :: <依据>`

纪律（SDD-Plus §2.2/§2.4）：判定结果仅入 `results/hollow-audit-<date>.md`
存档与 G5-08 抽检，不作为任何 block 门依据；LLM 误判由人工抽样复核，
抽检比例 ≥ 1/3。

> AI生成
