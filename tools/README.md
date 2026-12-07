# tools/ · 工具

| 工具 | 用途 | 状态 |
|---|---|---|
| `doc-lint` | 文档一致性（§ 引用 / H-LS / 诊断码 / ADR / 链接 / 围栏） | 可用 |
| `checker-spike/` | 最小检查器（档案 A/B/C + conformance 启发式） | 可用；W2 7/7 |
| `ls-sem/` | L-Sys 语义检查器（Σ/H/Aliases* + 受限 surface parser/checker） | 可用；支持 Buffer/region、泛型约束、val/ref/effect/契约、arena 预算 |
| `ebnf-parse` | EBNF v2.3 Earley 识别器 + `--gbnf` | 可用（tests/syntax） |
| `diag-extract` | 从 `00 §6.4` 生成/校验 `spec/diagnostics.md`（golden diff） | 可用 |
| `freeze-hash` | L1 冻结清单指纹（`spec/freeze-manifest.md` 的 golden diff） | 可用 |
| `check-docs.sh` | 本地文档门：`doc-lint` + `diag-extract` + `freeze-hash` | 可用 |
| `conformance-run` | `tests/conformance/{accept,reject}` 的 ls-sem 检查器门 | 可用 |
| `fmt-idem` | 06 DoD 第 3 条语料幂等门：163 语料（bls 顶层 118 + 00-s5 14 + accept 18 + spike 4 + dossiers 9）全过 `lsfmt --idem`（幂等 + token 保留双断言）；语料计数漂移即 FAIL | 可用（SP5 收口 2026-12-06；C-1 批后 162→163） |
| `fixit-rate` | 06 DoD 第 4 条测量门：`fixit_applicable_rate ≥ 0.5`（面 A＝环形缓冲试点＋dossiers；machine-applicable 由 ls-sem 单一事实源判定，读 `fixit:` 汇总行）；面 B（conformance reject）报告口径 | 可用（2026-12-06 DoD4 轮，实跑 A=1.000/B=0.827） |
| `region-rate` | 06 DoD 第 5 条测量门：区域约束失败率 ≤30%（>30% 触发 LS-14）；面 A（2 试点＋dossiers）与面 B（约束实际发生语料面）双面输出，读 `region:` 汇总行 | 可用（2026-12-06 收官轮，实跑 B=84 约束/4 失败=4.8%；A 面分母空如实报告） |
| `diff-check` | 06 DoD 第 7 条测量门：M4 解释器 vs 检查器差分（293 文件面）；一致/静态缺口/空洞三分聚合，分歧（检查器接受却 trap）即 FAIL；读 `ls-sem diff` 机读行，裁定单一事实源在 `interpreter::differential_report` | 可用（2026-12-06 收官轮，实跑 0 分歧：一致 67/静态缺口 38/空洞 188） |
| `req-registry` | REQ 登记表（需求 ↔ AC ↔ 语料 ↔ 任务）四源同步＋文件引用存在性校验（G1-03） | 可用 |
| `dag-check` | 计划表（04/05/06）依赖 DAG（无环＋无悬空，G3-04）＋锚点差集三查（完成行证据锚／未开始行无报告／报告在册，SDD-Plus §8.2/§8.4，AGENTS 原则 10） | 可用（本地全量；CI 无稿降级） |
| `metrics` | 里程碑指标快照采集（SDD-Plus §10） | 可用 |
| `sec-audit` | G5-06 依赖零漂移断言（ADR-29）＋密钥特征扫描 | 可用 |
| `g0-scan` | G0-02 澄清残留＋G0-04 模糊用语扫描 | 可用 |
| `red-timing` | G4-07 RED 时序：feat 实现提交必须携带负例语料或 Corpus-Ref 前置引用 | 可用（pre-push＋CI 双拦截；baseline `b342dc3`） |
| `grammar-coverage` | L-Redex 分类表 vs core 语法（B3） | 可用 |
| `bench-gs5` | G-S5 测量 harness（语料阶梯/编辑脚本 E1–E5/计时指标，[`spec/gs5-bench.md`](../spec/gs5-bench.md)） | 可用（阶段 0：harness 自证；首测待 SP1） |
| `gs3-bench` | G-S3 修复成本微基准 harness（34 任务/修复循环/双求解器，[`spec/gs3-bench.md`](../spec/gs3-bench.md)） | 可用（阶段 0：stub 自证；真实模型 run 待授权） |
| `corpus-coverage` | 双例规则机断＋UB 矩阵第二表（[`spec/test-matrix.md`](../spec/test-matrix.md) D-TM-1 / [`spec/gs1-bench.md`](../spec/gs1-bench.md) D-GS1-1） | 可用（check-docs.sh 第十门） |
| `surface-coverage` | 全量 tracked `.ls` ⊆ 冻结 EBNF 可接受面（C；2026-12-06 实跑 320 文件，含 modules/reject/dossiers/conformance/新增语料） | 可用（check-docs.sh 第十一门；分诊基线 2 项只减不增；SP1 已完成未吸收，挂 EBNF 演进/收官审计） |
| `trailer-check` | 提交 trailer 引用有效性（A/B：Task-Id∈任务全集；Spec-Ref/Spec-Id 路径+§锚点存在） | 可用（commit-msg hook 强制；`--audit` 存量审计） |
| `session-gate` | 会话收尾门（D：十一门+conformance+登记自洽+工作树干净性）＋周巡检（E：`--patrol` 快照/漂移/收官事件） | 可用（patrol 快照落 local-only `patrol/`） |
| `hollow-audit` | F2 空洞引用批审材料生成（warn 级，人工仲裁；G5-08 辅助） | 可用（`--since`/`--auto`） |
| `unsafe-surface` | unsafe 原语**种类**计数器（类目表 v1，[`spec/gs1-bench.md`](../spec/gs1-bench.md) §5，D-GS1-2） | 可用（G-S2 度量；unknown 即 FAIL 强制登记） |

## doc-lint

```bash
python tools/doc-lint            # 只报错误，不因 warning 失败
python tools/doc-lint --strict   # warning 也失败（发版前用）
```

检查范围：根目录 `*.md`、`spec/**/*.md`、`dossiers/**/*.md`、`results/**/*.md`、
`tests/**/*.md`、`bootstrap/**/*.md`、`tools/**/*.md`。

`MEMORY.md` 与 `00–06` 是 local-only：它们可以作为**定义来源**（`00`/`02`），
但不作为 **usage 来源**——它们里面的未定义码不会让 `doc-lint` 失败。

规则：

- `00` 的 `§N`/`§N.M` 必须命中 `00` 的标题；其余文档优先同文件，其次全局标题表；
- `H-LS-*` 必须由 `00 §12` 定义，且至少被引用一次；
- `E-LS-*`/`W-LS-*` 必须由 `spec/diagnostics.md`（或 `spec/bls.md` 的 B-LS 扩展）定义；
- `ADR-N` 必须由 `02` 定义；`ADR-21…27` 为规划中（warning）；
- 本地链接必须存在（`../` 父项目链接跳过）；
- 代码围栏必须成对。

> 新增文档后先跑 `doc-lint`；它失败就不提交。

## diag-extract

`spec/diagnostics.md` 是发布版诊断码登记处，由本地设计稿 `00 §6.4` 抽取。

```bash
python tools/diag-extract --check   # golden diff（本地；00 缺席时 INFO 退出 0）
python tools/diag-extract --write   # 改 00 后重新生成（LF）
python tools/diag-extract           # 输出到 stdout
```

## grammar-coverage

检查 `spec/t4-proof.md t4-proof.md 的 L-Redex 分类表小节` 的 L-Redex 分类表是否**逐产生式**覆盖
`spec/semantics.md §1.2` 的 `e ::= …`：

```bash
python tools/grammar-coverage
# grammar-coverage: 21 production(s), 21 L-Redex row(s)
# PASS every core production has exactly one L-Redex row
```

它不证明 Progress，只防止分类表漏项。

## conformance-run

`04 §14.6` 的检查器门：`accept/` 必须 rc=0，`reject/` 必须返回首行 `// EXPECT:` 的码。

```bash
python tools/conformance-run
```

它先 `cargo build` ls-sem，再逐个文件跑 `ls-sem check`。Q4/Q9 的旧语料在
`tests/conformance/checker-spike/`，由 checker-spike 单独守。

## fmt-idem

06 DoD 第 3 条（lsfmt 幂等）的语料门。幂等在该实现里是结构性推论：
**token 保留**（`lex(src) == lex(fmt(src))`）+ 决定性输出 ⇒ `fmt(fmt(x)) == fmt(x)`，
两公理由 `lsfmt --idem` 同时断言。

```bash
python tools/fmt-idem
# SUMMARY PASS (idem=156/156, tokens-preserved=156/156, corpus=156)
```

语料面 = `bootstrap/bls/tests/*.ls`（顶层 118）+ `tests/syntax/00-s5/*.ls`（14）+
`tests/conformance/accept/*.ls`（18）+ `tests/conformance/checker-spike/accept/*.ls`（4）+
`dossiers/**/*.ls`（9），共 163；计数漂移即 FAIL（更新须与语料变更同批提交）。
（SP5 收口时为 156；G4-6/TM-0 批 +6、C-1 批 +1，162→163。）

## fixit-rate

06 DoD 第 4 条（`fixit_applicable_rate ≥ 0.5`，在 2 试点 + dossiers 语料上
测量）的测量门：

```bash
python tools/fixit-rate
# face A: 11/11 = 1.000
# face B: 115/139 = 0.827
# SUMMARY PASS (fixit_applicable_rate >= 0.5)
```

machine-applicable 的判定是 Rust 单一事实源（diagnostics.rs 的
parse_fixit_text → 结构化 FixIt）；工具读 `ls-sem check` 输出的
`fixit: diagnostics=N with-fixit=M machine-applicable=K` 汇总行，
不在 Python 复刻解析规则。

## bench-gs5

G-S5（迭代速度）的可执行测量协议：四项裁定（p90 / CLI 含启动 / 10k-50k-200k 三档 /
VM 主测＋Actions 佐证）见 [`spec/gs5-bench.md`](../spec/gs5-bench.md) §2。

```bash
python tools/bench-gs5 --selftest      # 端到端自证：生成→EBNF 门→编辑→stub 管线→JSON 契约
python tools/bench-gs5 --gen --target-loc 10000 --dep-fanout 1   # 生成档位语料（确定性）
python tools/bench-gs5 --run --tier all --check-cmd "ls check {file}" --write
                                      # 阶段 1 首测：接入 ls-sem/ls check 后
```

阶段 0 的即期价值：三档语料同时是 SP1 parser 的规模负载；selftest 内置 EBNF 语法门
（生成语料与全部编辑产物必须被 `tools/ebnf-parse` 接受）。计时对象可配置
（`--check-cmd`，含 `{file}`/`{dir}` 占位），不依赖未实现的检查器。

## gs3-bench

G-S3（AI 可修复）修复成本微基准，协议见 [`spec/gs3-bench.md`](../spec/gs3-bench.md)
（四项裁定：轮预算 3 / Rust 臂阶段 0 / 17 reject 任务原样 / 全文件重写＋harness 自算 diff）。

```bash
python tools/gs3-bench --selftest                 # 自证：任务健康 + stub 双路径 + 指标 + JSON 契约
python tools/gs3-bench --run --solver stub        # 离线管线走通（relay=永不修好 / gold=孪生即修）
python tools/gs3-bench --run --solver api --write # 真实模型 run（需 GS3_SOLVER_URL/MODEL/KEY，所有者授权）
```

判定器三臂：`ls-sem check`（reject 10）/ `checker-spike`（spike reject 7）/
`rustc --crate-type lib`（`tests/gs3/rust-reject/` 手写 17）。任务集配对表与
维护规则见 [`tests/gs3/README.md`](../tests/gs3/README.md)。

## unsafe-surface

G-S2 的度量原语（[`spec/gs1-bench.md`](../spec/gs1-bench.md) §5）：
对 `dossiers/`、`tests/conformance/`、`bootstrap/src/` 全量 L-Sys 程序统计
unsafe 原语**种类**（类目表 v1：deref-read/deref-write/ptr-cast/
field-access-raw/extern-call/asm/mmio-volatile/null-check-manual＋unknown）。
未匹配语句归 `unknown` 并强制登记（退出码 1），驱动类目表 v2 扩充。
`Mmio[DmaToken 在 unsafe 块外按安全 API 不计（00 §8.2）。

```bash
python tools/unsafe-surface            # 全库基线表
python tools/unsafe-surface --file X   # 单文件诊断
python tools/unsafe-surface --json     # results 报告原料
```

## corpus-coverage

双例规则门（[`spec/test-matrix.md`](../spec/test-matrix.md) D-TM-1，任务号 TM-0）：
「实现面即双例面」——凡检查器实发的诊断码必须有 ≥1 负例；ls-sem 判定面的码另需
≥1 正例。存量缺口以**一次性基线豁免**（2026-11-28 快照，只减不增），新增实现码
即刻强制，与 red-timing 的 baseline 哲学一致。

```bash
python tools/corpus-coverage   # 第十门，已接 check-docs.sh
```

变异器（D-TM-2）当前为 `.temp/corpus-mutate/spike.py`（不入库）；转正须走
test-matrix.md Change Log。

## dag-check

两部分：04/05/06 计划表的**依赖 DAG**（无环＋无悬空，G3-04）与**锚点差集**
（计划层状态 ↔ 证据一致性，SDD-Plus §8.2/§8.4，AGENTS 核心原则 10）：

- **完成行死锚**：标记已完成/已落地/已满足的行引用的 `results/*.md` 必须存在
 （含 `~~` 删除线的条目豁免）；
- **状态滞后**：标记未开始/未做/⬜ 的行不得出现已有 `results/<任务>-*.md`
  报告的任务号（「报告先行、表滞后」即拦截）；
- **报告在册**：`results/` 中任务形报告必须可由登记面（04/05/06 计划表、
  `spec/REQ-registry.md`、`spec/README.md`、`spec/freeze-manifest.md）追溯到；
  存量豁免基线内嵌于脚本（2026-11-28 快照，只减不增）。

Change Log 行（版本号开头）与删除线条目天然豁免——前者只增不减、
按设计携带历史状态文本。

**报告计数口径**（F-3，2026-12-08 统一）：`N report(s) excluding TEMPLATE.md`——
模板非证据报告，与 `tools/metrics` regression_rounds() 同口径（AGENTS 原则 10.3）。

```bash
python tools/dag-check
```

04/05/06 为 local-only：CI 检出降级跳过（INFO 退出 0），
完整校验由 pre-push hook 在本地执行。

## surface-coverage

C 措施（全量表面门，check-docs 第十一门）：**全部 tracked `.ls` 必须在冻结
EBNF 可接受面内**。`tests/syntax/run.py` 只盖三组（00 §5 块、`bootstrap/bls/tests`
顶层、`bootstrap/src` 顶层）；本门把不变量扩到全部 tracked 文件（2026-12-06
实跑 320：bls reject 76、src/modules 11〔S3-2 自编译真身〕、conformance/gs 新语料、
dossiers、ls-sem 夹具等）。

dossiers 组沿用 run.py 的测试性规范化（速记形态非缺口）。分诊基线只减不增，
2026-12-06 A+C 收缩后余 2 项，均属「判定面超前冻结文法」：`dossiers/slab/accept.ls`
（档案迷记 `&mut` 地址借用，其子句顺序部分已于本轮修复——另一类 A 项：fn 头
契约子句序〔slab ref_clone/ref_put、combined、fixture make〕与 borrow 块缺分号
〔accept-mode〕已随修形归零）；`tools/ls-sem/.../regions_generics_alloc.ls`（调用点
类型实参，与 00 §5.2 D2「无 turbofish」裁定正面冲突）。SP1 已完成（2026-12-06）
未吸收此项——消化路径：EBNF 演进（02 ADR）或收官审计裁决（SDD-Plus G5-08）。

```bash
python tools/surface-coverage
```

## trailer-check / session-gate / hollow-audit

- **trailer-check**（A/B，L2）：`commit-msg` hook 对每个提交强校——Task-Id 必须
  属任务全集（04/05/06 计划表∪REQ 登记表∪「任务号」登记面）；P0/P1/P2-SDD 三条
  历史豁免内嵌只减不增）；Spec-Ref/Spec-Id 每个路径存在、每个 § 锚点可解析
  （同文件→全局标题表，语义同 doc-lint）。fail-closed（python 缺失即拒提交）。
  `--audit` 对历史 trailer 全量审计；`--universe` 打印任务全集。
- **session-gate**（D/E）：`python tools/session-gate` 是会话收尾门——十三项检查
  （十一门＋conformance-run＋diag-extract --selfcheck＋git 工作树干净性），任一红
  即会话未收尾（不信任模型自报完成）；`--patrol` 周巡检模式——快照落
  local-only `patrol/`，检测相邻快照间漂移与阶段收官事件（新 `results/*-review.md`
  或新 tag→G5-08 全量审计提示），只告警不阻断；定时部署经所有者取消
  （2026-11-28），手动或调度可触发。为纯 wrapper，不入冻结清单
  （所调十一门各自在册）。
- **hollow-audit**（F2）：`--since <rev>` / `--auto`（自上次收官评审后）收集窗口内
  code 轨提交，生成含被引小节原文的批审 packet（`results/hollow-audit-<date>-packet.md`）
  与 LLM 批审提示词；判定 covered/partial/hollow 仅供 warn 级抽检，禁止作 block 门。

## freeze-hash

`spec/freeze-manifest.md` 记录 L1 冻结候选的 SHA-256（`spec/*` + conformance 说明 + 工具）。

```bash
python tools/freeze-hash --check   # 指纹漂移则 rc=1
python tools/freeze-hash --write   # 评审后重新生成
python tools/freeze-hash           # 输出指纹块
```

它不依赖 local-only 的 `00–06`，所以本地和 CI 都会跑。

## 本地文档门

提交文档/规范改动前：

```bash
bash tools/check-docs.sh
```

它等价于 `doc-lint --strict` + `diag-extract --check` + `freeze-hash --check` + …（十一门，见脚本头注释）。
CI 跑 `doc-lint` 和 `freeze-hash`；`diag-extract` 需要本地 `00`，在发布检出里会自动跳过。

> AI生成
