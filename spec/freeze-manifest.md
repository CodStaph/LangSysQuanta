# spec/freeze-manifest.md · L1 冻结清单

> **状态**：`候选`（W0）。
> **作用**：记录 L1 规范冻结候选的**内容指纹**；规则改动必须重新生成并评审。
> **生成**：`python tools/freeze-hash --write`
> **校验**：`python tools/freeze-hash --check`（已接入 `tools/check-docs.sh` 与 CI）

## 1. 范围

L1 规范冻结候选 = 下列文件的内容。**不包含**实现（`bootstrap/`、`tools/ls-sem`），
也不包含 `00–06` 设计稿（local-only，不可复现）。

## 2. 指纹

<!-- freeze-hash:begin -->
```text
a781e19bb2e81571e6eee4275656dddeaa261887d1a1c56deac39a2330575788  spec/f0.md
1b05959b75df78424165a7e2d096753a8b8db3bef795f6ecb798245754e24b6d  spec/semantics.md
283f8f50164a004ec533042026a0240d93bd160a0d19e5874af41ee723673560  spec/modes.md
6a9024a1f392c1d0a3075501bb0b8f1a64310c6e37cd17ce1275a6047049925b  spec/effects.md
c6fa2c6d50438c13777564337d7f44c244a6ea0b032735e9f42138d52c03b358  spec/cap-context.md
d8b823e3b189d49ec52431b264ea7c918db5eaa0201efa603e2947bfedc1a738  spec/diagnostics.md
3e3add86896d16f1eacaf9f06c2fe7cc48fe109187844578c1cd6bb7afc0f79b  spec/feature-coverage.md
2ed09bbdfd1f649e4a9014e96eedb68d49046d6fe59e0e0dc937e469917a4d41  spec/elaboration.md
56a87ab43b0e10e3690c209b255b7877302b6619ee48b8ef9779856ca9dde9dc  spec/langSysQuanta.ebnf
11f2ce777b8b539fba45afbaf6b559b1eb5cd63dc2bf197c8fa022918ab0fd48  spec/langSysQuanta.gbnf
65213e4f3af38157a05239f41cc15450a5133e91b09552d1b9ae0287dd52025d  spec/bls.md
1ebd879014fbc403765565c6f28d1b5686b615b6207098ae5fbbc395f08efcd9  spec/ub.md
f18673224a71dfb58ec6c5db02b4496606d20cd099a7c3339ce62e2ef298a2fe  tests/conformance/README.md
c03f8d815da3f0a4fc22df5e1739d1627a235d22dc5a1a85ec3541a7c0211cc7  tests/conformance/pending/README.md
f36f3ee4fa74462405b8ead7a752c0267b6d4042c3685797ff9c446b1abea271  tests/syntax/00-s5/s5-03b-borrow-cast.ls
82609cfc39e6c122b0dff831598713db5d7a5f9ce3e2381215d032e189bb3910  tools/doc-lint
fc526083e162602f2a67af138fa4ae3b036350727480ec45a9d16a472a725bc7  tools/diag-extract
c5141c451ed023fe19d8b41f38a9af504b448dbe9cd8695a8f4f0f6d111d2923  tools/freeze-hash
d13560c0e2da2842855d280698a88c8774ae238add567067d4d336b609d25a4c  tools/req-registry
25dac656cb71e3a5d3f04c10e85c77f277385f445bf017de7a2566927b0802b3  tools/dag-check
a9f2a472c15ca3e7468778f11c9829d5cbdfa960fe1a8904fb37d5d971612811  tools/metrics
18b542f628d96f679ab4172d0afcaae7eeca2075333d4575d0ac25bcc690fead  tools/sec-audit
e68d16a07b21babb707c2196c734f3b2d8072fe439ac4dfb6d328234768eea59  tools/g0-scan
7abd9b70925d14916ff910c514fa8195d6675ee23807d90db6ca8c9ec0df96a8  tools/red-timing
0148b065343656e9d92c322a81633eff99865120be5004cf55786c3808c53012  tools/bench-gs5
edb23906ef13bf28d9e39cd214f80982fe8d17d062bc4e6e591cc96c9a8b71c2  spec/gs5-bench.md
fec2dbcda14af0289cb91d6acea15a8a5fd513c878b05a685c755f7cfd1e235a  tools/gs3-bench
85a30b44f6736a3ad20709aeed4025d4d9d2e62d88222a4510ec5a22212ca920  spec/gs3-bench.md
4a42bffd47b81bbc439480a85ac8820e60e2aef1897524ceb5c577f8548a80a6  tests/gs3/README.md
ab098df6ef1b4480dbf7578b905e6b90f3feadb5712fc50dfcb47b152ff496d2  tools/corpus-coverage
1733e9b78125271dd71471221cf76f16f7ab17cf13ec3aaf531e64eb70649ab2  spec/test-matrix.md
e98423db8db7fe7b701a458b13fbd6e1326228fb4b185c38600a534708fb1308  spec/gs1-bench.md
b40a59aed7365d4bf5c6eec4777d40dc9fb37bdbf77ebfa731ee4e38e43de7a0  tools/unsafe-surface
d5811b8dd46170b7d01f6dffb8dc569fa71f1a511300a7d0271672156ab2a68c  tests/gs1/README.md
a8e0d9d55a4e5438faac140a8ab5c2b042f9195890a866b47b88bfeac19c017e  tools/trailer-check
198a70e3627d063bb43d65579bd714fe1b4d83058bd7d5ea9a861a0a98dacd67  tools/surface-coverage
ad301d6d55a079ca2926e0fabd0c06d0210bb75cce030289c346e67d59edbd81  tools/hollow-audit
```
<!-- freeze-hash:end -->

## 3. 记录（人工维护）

| 项 | 值 |
|---|---|
| 生成日期 | 2026-11-28（GS1-0 三层证据链落地重冻结，SCOPE 31→34）；同日：TM-0 29→31、G-S3 26→29、G-S5 24→26；2026-11-27 G4-07 23→24；P2 21→23、P1 18→21、P0 同日；首次 2026-10-19。同日文档同步：EBNF 文件头状态行更正＋记录行数据同步，SCOPE 不变（34），指纹重生成；同日锚点门：dag-check 扩展（SCOPE 不变） |
| HEAD | 见 `git log -1`（W0 提交） |
| 固定点 | `70301239…a027`（QEMU TCG 实测，`stage2 == stage3`，2026-11-28 S3-3 Target 抽象后——源变化致编译器二进制预期漂移，固定点仍逐位成立）；历史：`6158f95f…0f7d`（R2.6-F/S3-1/S3-2 期）、`e28e19e0…1a7`（R2.5）、R2.2 `fb8b8e32…390`、B7 `0b217692…fe584`、R3.6 `76c7cfe0…da72`、B5-7 `441ca62c…6e80` |
| 规则计数 | EBNF 119 产生式；GBNF 116 规则 |
| 诊断码 | 53（`spec/diagnostics.md`，含 TM-0 补登记 `E-LS-MODE`、G4-6 `E-LS-FOR`、2026-12-06 批量登记 ls-sem 内部码 11 项：TYPE/UNBOUND/UNKNOWN-TYPE/UNKNOWN-FIELD/TRAIT/REGION/QUESTION/INFER/ALLOC/PARSE/SLICE——注册面与实现面完全对齐）+ 10 B-LS（`spec/bls.md`：ARITY/CAP/COHERENCE/COMPTIME/DUP/EFFECT/MAIN/NO-IMPL/REGION-ESCAPE/UNSUPPORTED） |
| 语料 | 以 `python tools/conformance-run` 输出为准（机器校验，2026-11-27 起；2026-12-08 04:39 实跑〔G5-08 审计刷新快照〕：`accept/` 18、`reject/` 37、`checker-spike/` 4+15、`pending/` 0，SUMMARY PASS；期间语料事件：G4-6 +2、G4-07 补嵌 +25、C-1 接线 +4）。“记录”行不再人工维护计数 |
| 冻结变更记录 | 2026-11-27 P0：`tools/diag-extract` 新增 `--selfcheck`（CI 接入）；2026-11-27 P1： SCOPE 新增 `tools/req-registry`、`tools/dag-check`、`tools/metrics`（三件为门禁/评估脚本，纳入本清单变更即强制评审）；固定点行修正为 R2.6-F 实测值；2026-11-27 P2：SCOPE 新增 `tools/sec-audit`、`tools/g0-scan`（门禁脚本，21→23）；2026-11-27 G4-07：SCOPE 新增 `tools/red-timing`（RED 时序构成断言门禁脚本，23→24；SDD-Plus §6 G4-07 原声明裁剪项经追认转为实施）；2026-11-28 G-S5：SCOPE 新增 `spec/gs5-bench.md`（G-S5 测量协议，四项裁定 p90/CLI 含启动/三档阶梯/VM 主测＋Actions 佐证）与 `tools/bench-gs5`（协议可执行 harness，24→26；任务号 GS5-0）；2026-11-28 G-S3：SCOPE 新增 `spec/gs3-bench.md`（G-S3 修复成本微基准协议，四项裁定轮预算 3/Rust 臂阶段 0/17 任务原样/全文件重写）与 `tools/gs3-bench`（可执行 harness）与 `tests/gs3/README.md`（任务集登记与配对表，26→29；`tests/gs3/rust-reject/` 17 个任务由 selftest rustc 断言守护；任务号 GS3-0）；2026-11-28 TM-0：SCOPE 新增 `spec/test-matrix.md`（测试设计规范，D-TM-1 双例规则升门禁/D-TM-2 变异器先 spike/D-TM-3 组合正例入 accept）与 `tools/corpus-coverage`（双例机断第十门，check-docs.sh 九门→十门，CI 同步接入；基线豁免快照 2026-11-28 只减不增；conformance 语料 +3 负例 +5 正例经既有 SCOPE 条目重冻结；任务号 TM-0）。随裁定扩登记：00 §6.4 补 `E-LS-MODE` 码（诊断码 40→41，SDD-Plus §4.6；ls-sem 骨架实发码首例追认，其余 20 余个内部码仍待 SP2 批量登记），REQ-registry 接 REQ-044（不入本清单，req-registry --check 机器校验）。门禁工具变更属受控评审项 |
| 变更记录追加 | 2026-11-28 GS1-0：SCOPE 新增 `spec/gs1-bench.md`（G-S1/S2 三层证据链协议：L1 静态墙/L2 形式层/L3 运行时＋UB 矩阵 15 行四裁定 D-GS1-1..4）、`tools/unsafe-surface`（unsafe 原语种类计数器，类目表 v1）、`tests/gs1/README.md`（Rust 参照登记；slab.rs 参照编译验证过，31→34；任务号 GS1-0）；UB 矩阵断言折叠进 corpus-coverage 第二表，门禁数不变；2026-11-28 文档同步：`spec/langSysQuanta.ebnf` 文件头状态行由「草稿（v2.3，2026-10-31）」更正为「冻结候选」（v2.3 于 2026-11-24 `f6c7a60` 重冻结入清单；注释行变更，119 产生式零变化），`freeze-hash --write` 重生成指纹；`spec/README.md` 状态表同步刷新（不在 SCOPE，无指纹影响） |
| 变更记录追加 | 2026-11-28 锚点门：`tools/dag-check` 由 05 单文件 DAG 校验扩展为 04/05/06 计划层 DAG＋锚点差集三查（完成行证据锚存在／未开始行不得已有报告／任务形报告必须在册；存量 9 项豁免基线内嵌于脚本、只减不增；Change Log 行与删除线条目天然豁免）；§1 范围行 00–05 → 00–06；承载 AGENTS v1.5 核心原则 10 与 06 0.1.2 收官前置核对；SCOPE 计数不变（34），指纹重生成（dag-check 行） |
| 变更记录追加 | 2026-11-28 A–F 补洞轮（AGENTS v1.6）：SCOPE 34→37——新增 `tools/trailer-check`（A/B：L2 提交 trailer 引用有效性门——Task-Id∈任务全集〔计划表∪REQ 登记表∪「任务号」登记面〕、Spec-Ref/Spec-Id 路径存在＋§锚点可解析；P0/P1/P2-SDD 三条历史豁免内嵌只减不增；接入 commit-msg hook，fail-closed）；`tools/surface-coverage`（C：check-docs 第十一门——全量 tracked `.ls`（273）⊆ 冻结 EBNF 可接受面；dossiers 组沿用 run.py 测试性规范化；4 项真实形缺口入只减不增分诊基线：fn 头 `requires` 契约子句×2、泛型逗号列表、尾表达式/mode 返回——ls-sem 判定面超前于 EBNF v2.3，待 SP1/EBNF 演进消化）；`tools/hollow-audit`（F2：Spec-Ref 空洞引用批审 harness，warn 级，产物入 results/）；`tools/metrics` 增 F1 双指标（Spec-Ref 引用多样性／语料↔diff 耦合度，近 50 code 轨提交）；`tools/freeze-hash` 头模板 §1 同步 00–05→00–06（防下次 --write 静默回滚，本轮已核）；`tools/dag-check`/`tools/metrics` 指纹随行重生成；`tools/session-gate`（D/E：会话收尾门＋周巡检，`--patrol` 快照入 local-only `patrol/`，gitignore 已加）刻意不入 SCOPE（纯 wrapper，无独立判定逻辑—所调用的十一门均已各自在册） |
| 变更记录追加 | 2026-12-06 SP5 收口轮（G4-6 码位补登记＋门禁复通）：`E-LS-FOR`（iterable 非 Range/Slice/Iterator）由 SP2 ls-sem 实发但未登记，本轮按「先改本文件→再改 00 §6.4→再实现」逆向补登记（00 §6.4 补行，`diag-extract --write` 重生成 `spec/diagnostics.md`，诊断码 41→42）；conformance 双例齐：accept +1（`accept-g4-6-for-slice-iterable.ls`，for 迭代 Slice）、reject +1（`E-LS-FOR-for-int-iterable.ls`，首行 EXPECT 规约）；`tests/conformance/README.md` 计数同步（12+14）；REQ-registry 接 REQ-045（不在本清单，req-registry 机器校验）。同轮门禁修复（2026-12-04 起 doc-lint 阻断使后十门停摆，本次全量复通）：①doc-lint 归零（SP1-SP4 报告 commit 字段 P2-3 补录）；②`tools/diag-extract` `normalize()` 增 AIGC 水印容差（智能体运行时写盘后注入 `> AI生成` 尾注，golden-diff 比较侧归一化剥离，`--write` 输出保持规范形）；③`tools/sec-audit` 仓内 path 依赖重分类为内部依赖＋`REVIEWED_EXTERNAL` 显式豁免表（追认 SP7 引入的 `tools/lsp` serde/serde_json＝记录在案的评审事件）；④`tools/corpus-coverage` POSITIVE_MAP 增 `E-LS-FOR` 正例映射；⑤ls-sem `diagnostics.rs` SARIF 自测的虚构码改用注册码 `E-LS-INIT`（原自造码串会污染 corpus-coverage 源码扫描的实现面）。诊断码 41→42；`diagnostics.md`、`tests/conformance/README.md`、`tools/diag-extract`、`tools/sec-audit`、`tools/corpus-coverage` 五指纹随行重生成；SCOPE 计数不变（37）。附带发现（收官审计项）：ls-sem frontend 词法器对 UTF-8 BOM panic、`let x: Int = 0` 类型误报、内部码批量登记不足——前者均未修待登记，后者由次日 G4-07 补嵌轮清偿 |
| 变更记录追加 | 2026-12-06 G4-07 历史补嵌轮（TM-0 第二批，同日 0.1.17）：①历史手术：SP1-SP7 九笔实现提交负例随 feat 嵌回（cherry-pick 重建，全 local-only、无 force；备份分支 backup/main-pre-g407；4 历史 worktree 保真验证 8/8；red-timing violations 0——基线 b342dc3 未推进、AGENTS 附录不动）；②ls-sem 内部码批量登记（00 §6.4 ＋11，诊断码 42→53，REQ-046..056，SDD-Plus §4.6——注册面与实现面完全对齐，清偿 TM-0 轮「20 余个内部码待登记」账）；③双例面:conformance reject +20/accept +5、checker-spike reject +8（逐文件实证触发）；④`tools/corpus-coverage`：POSITIVE_MAP +13、EXEMPT_BASELINE 25→4（结构性豁免 PARSE/CAP/SLICE/ABI，理由内嵌注释），negative-covered 31/35；⑤`tools/fmt-idem` 语料 157→162（不入本清单）、`tests/conformance/README.md` 计数 17+34+4+15；`diagnostics.md`、`tests/conformance/README.md`、`tools/corpus-coverage` 指纹随行重生成，SCOPE 计数不变（37）。遗留：ls-sem `check_source` 的 `ModuleTree::validate()` 诊断丢弃（C-1 存根，CAPCTX/DIAL/CAP 的 ls-sem 面不可达）与 frontend BOM panic、`let x: Int = 0` 类型误报继续挂账待修 |
| 变更记录追加 | 2026-12-06 DoD4 轮（同日 0.1.18）：①06 DoD 第 4 条达标——`fixit_applicable_rate` 面 A（环形缓冲试点＋dossiers）**11/11=1.000**≥0.5、面 B（reject 面）115/139=0.827；新测量门 `tools/fixit-rate` 刻意不入 SCOPE（一次性 DoD 测量；机器可应用判定单一事实源在 ls-sem diagnostics.rs，工具读 CLI `fixit:` 汇总行，无双实现）；②**C-1 存根接线**（上轮遗留清偿①）：frontend `Item::Module` 补 `attrs` 字段、surface `load_module_attrs` 装载 cap/forbid/knobs（Mmio range 提取）、validate() 诊断带 fixit 并入报告——conformance reject +3（`E-LS-CAP-empty-mmio-range`/`E-LS-CAPCTX-forbid-and-cap`/`E-LS-DIAL-bounds-loosen`）＋accept +1（`accept-c1-module-caps`），README 计数 18+37；`tools/corpus-coverage` EXEMPT 移除 `E-LS-CAP`（4→3）；③**`let x: Int = 0` 族误报根因修复**（遗留②）：标量骨架等价族泛化（注解 Named("X") vs 字面量基型变体的双表示分裂——Int/无符号族/Str/Bool/Unit/U8）；SP7 双子触发点修正（sum-string→counter-annotation，原形态依赖该误报）；④**UTF-8 BOM panic 修复**（遗留③）：frontend＋surface 双词法器两字符切片加双 ASCII 检查（与 lsfmt SP5 轮同款）；BOM 现报 `E-LS-PARSE`＋U+ 码点；⑤FixIt 8→11 变体（FixName/AddDecl/RemoveOp）＋9 发码点挂 `error_fix`；ls-sem CLI 输出 `fixit:` 汇总行。`tests/conformance/README.md` 指纹随行重生成；`tools/ls-sem`（实现）不在冻结清单；ls-sem 64 单测/selftest/conformance 18+37/fmt-idem 163 全绿 |
| 变更记录追加 | 2026-12-06 DoD4 轮（续）：EBNF v2.3 补丁——attr_arg 产生式补第三分支 "unsafe"（spec/langSysQuanta.ebnf L179 与 spec/langSysQuanta.gbnf L52 同步）。缺陷：#[forbid(unsafe)] 是 EBNF 自己注释示例（原 L188）与 spec/cap-context.md C5（E-LS-CAPCTX 验收形式）指定的写法，但 unsafe 为保留字、attr_arg = … (expr | ty) 不吃裸关键字——产生式与自身示例矛盾（C-1 接线后新负例 E-LS-CAPCTX-forbid-and-cap.ls 被 surface 门拦下才暴露）。119 产生式计数不变（attr_arg 内部扩展）；EBNF/GBNF 两指纹随行重生成。触发语料见 results/SP3-fixit-rate.md |
| 变更记录追加 | 2026-12-06 表面基线 A+C 处置（基线 4→2，AGENTS v1.6.1）：**A 项修形归零**——fn 头契约子句序（EBNF fn_item：contracts 先于 eff）涉 `dossiers/slab/accept.ls`（ref_clone/ref_put 两处）、`tests/conformance/accept/combined-region-borrow-contract.ls`、`tools/ls-sem/tests/fixtures/regions_generics_alloc.ls`（make）；borrow 块语句位缺分号涉 `tests/conformance/accept/accept-mode-return-owned.ls`；最小复现 r1↔r2/r4↔r5 对照实证后修形，ls-sem 双向验证 ACCEPT×4、checker-spike slab 档案 PASS 不受影响。**分诊误诊更正**：原「泛型逗号列表/尾表达式/mode 返回」经 token 级复现更正为「调用点类型实参（00 §5.2 D2『无 turbofish』冲突）」与「borrow 缺分号」。**基线余 2 项（C 类，判定面超前冻结文法）**：`dossiers/slab/accept.ls`（余档案 `&mut` 地址借用迷记层 L149，其子句序部分已修）；`regions_generics_alloc.ls`（调用点实参，D2 正面冲突）；「挂 SP1」语境更正——SP1 已于 2026-12-06 完成但未吸收，消化路径改为 EBNF 演进（02 ADR/04 §9）或收官审计裁决（SDD-Plus G5-08）。语料数 273→320（SP2-SP7/G4-07 新增 47，new=0 全过）。surface-coverage 注释/AGENTS v1.6.1/tools README 三处同步；surface-coverage 指纹随行重生成；语料 4 项修形均非 SCOPE 条目（conformance 语料 README 计数不变，无重冻结传导） |
| 变更记录追加 | 2026-12-08 G5-08 收官一致性审计（SDD-Plus §6 G5-08；报告 [`../results/g5-08-s0prime-audit.md`](../results/g5-08-s0prime-audit.md)）：登记面零缺口（83 完成行/70 报告/unregistered 0）、断言复跑全绿（conformance 18+37/4+15、fmt-idem 163/163）；本清单「语料」行快照刷新至 2026-12-08 实跑口径（活源声明不变；记录行人工区，无 SCOPE 指纹影响，count 37 不变）；审计发现与处置详见报告（F-1 06 活表 35→74 已修；F-2 收官评审时点快照以审计注记豁免；F-3 报告计数口径建议统一）；收官生效待所有者签署 Go/No-Go；待裁定 4 项（审计报告 §6） |
| 变更记录追加 | 2026-12-08 F-3 报告计数口径统一（审计待裁定④处置，AGENTS v1.6.2）：`tools/dag-check` report_stems 排除 `TEMPLATE.md`＋计数行改注「excluding TEMPLATE.md」——对齐 `tools/metrics` regression_rounds() 既有口径（模板非证据报告），非新造口径；判定逻辑不变（TEMPLATE 词干无数字，task-shaped 过滤本就跳过）；AGENTS 原则 10.3 补统一口径条款；dag-check 指纹随行重生成（ SCOPE 计数 37 不变） |
| 变更记录追加 | 2026-12-08 G5-08 待裁定③处置（24 码无负例欠账合并消账）：`spec/feature-coverage.md` 新增 §3.1「无负例码位分期表」——24 在册无负例码逐码分期（3 结构性豁免〔PARSE/SLICE/ABI，corpus-coverage EXEMPT 已持有〕＋4 B-LS 面跨面认可〔MAIN/NO-IMPL/COHERENCE/UNSUPPORTED，负例在 bls reject 行为级、消账＝补 `// EXPECT:` 注解，bootstrap 线〕＋4 S0″ 检查器承接〔评审 A 组 ESCAPE/UNSAFE/DROP＋#15 FIXIT-UNSAFE，不双计〕＋2 本轮新列入〔ATTR/MATCH，静态可判随 A 组同批〕＋11 分期持有〔profile 3/S1 布局 3/审计警告 4/运行期 1〕）＋W 码第三判定模式观察（conformance 的 accept/reject 两端不含警告第三态，随首个 W 码任务设计）＋只减不增消账判据；§7 变更记录追加。取证：ls-sem 实发面 grep 逐码 0 命中除 PARSE/SLICE/ABI（结构性豁免成立），21 码写负例必失败——欠账本质为检查器实现欠账。`tools/diag-extract` selfcheck INFO 文本同步指向 §3.1（两处 docstring＋输出行）。feature-coverage/diag-extract 指纹随行重生成（SCOPE 37 不变） |
| 变更记录追加 | 2026-12-08 任务 C 落地（§3.1 B-LS 面行消账，四个 B-LS 专属码脱离无负例清单）：①`bootstrap/bls/tests/reject/` 32 文件补 `// EXPECT:` 码位注解（UNSUPPORTED×26/MAIN×2/NO-IMPL×3/COHERENCE×1；码值＝seed --run names_stage.ls 实测首诊断，注解后全量回归 **32/32 零失配**；行号漂移 +1 经核不触碰任何 run-stage1.sh 断言——其 grep 为纯文本或 [0-9]+ 通配，唯一写死行号 17:19 的断言在不注解的 diag_location.ls 上）；②`tools/diag-extract` CORPUS_DIRS 纳入 bootstrap/bls/tests/reject（selfcheck 跨面计数：corpus codes 32→36，无负例清单 **24→20**）；③`tools/corpus-coverage` 域校准：BLS_SOURCES 改指真发码者 bootstrap/src/names_stage.ls（grep 实证 seed.c/interp.inc 零 E-LS 字符串，原定义为从未被消费的死代码并带错误注释），negative_face 判定面限 REJECT_DIRS[:2]（conformance/spike 判定域；B-LS 面 EXPECT 仅 INFO 跨面报告——其行为有效性由 run-stage1.sh exit-code＋文本断言守护，判定器域与断言域对齐，非豁免）。B-LS reject 语料 32 文件非 SCOPE 条目（计数不变）；diag-extract/corpus-coverage/feature-coverage 三指纹随行重生成（SCOPE 37 不变） |
| 变更记录追加 | 2026-12-08 SP8 A 组 #17 落地（评审裁定「补实现后收官」；里程碑 SP8 登记随 A 组四项收口批次入 [`06 §1`](../06-S0prime-执行计划.md)）：`E-LS-REGION-ESCAPE` 第三站点——ls-sem `Stmt::Assign` 存储站点（place 为字段/下标或全局 static 且值 footprint 含目标 region 不可存储者 ⇒ 拒绝；与 return/`Buffer.push` 并列；纯局部 Var 重绑不查，由 let/return/push 站点管辖）；conformance accept +1（`accept-region-escape-store-in-region.ls`：外层→嵌套流入＋同 region 存储）、reject +1（`E-LS-REGION-ESCAPE-alloc-store-field.ls`：`Alloc[R]` 存入 ambient 结构字段），**conformance 19+38 全绿、既有 59 语料判定零回归**；README 计数/迁移记录随行刷新，指纹重生成（SCOPE 37 不变；`E-LS-REGION-ESCAPE` POSITIVE_MAP 既有条目复用，corpus-coverage 无改动） |
| 变更记录追加 | 2026-12-08 SP8 A 组 #4 落地（`E-LS-ESCAPE` 首次发码）：store 站点按值形态分派——`ty_has_ref` 递归判据（类型树/struct 字段展开含 `ref` ⇒ 存活期超界报 `E-LS-ESCAPE`，其余 footprint 逃逸报 `E-LS-REGION-ESCAPE`）；裸 ref 直接 Assign/重绑被既有 E-LS-MODE 先拦（借用不可 move，非检查缺口），可执行负例经 StructLit 装配＋Assign-Field 转移构造；conformance accept +1（`accept-escape-ref-store-in-region.ls`）、reject +1（`E-LS-ESCAPE-ref-into-longer-lived-field.ls`），**20+39 全绿、既有 60 语料判定零回归**；`tools/corpus-coverage` POSITIVE_MAP 新增 `E-LS-ESCAPE` 条目＋fmt-idem 语料面 164→165＋README 计数/迁移记录随行刷新，三指纹重生成（SCOPE 37 不变） |
| 变更记录追加 | 2026-12-08 SP8 A 组 #7 落地（`E-LS-UNSAFE` 首次发码）：随批 conv 层双修复——①surface `Stmt::Unsafe` 变体接入（此前 `conv_stmt` 将 frontend `Stmt::Unsafe` 整块丢弃，块内语句对 Checker 不可见）；②`conv_block` 尾表达式丢失补齐（frontend `Block.tail` 此前被静默丢弃，表达式体函数零诊断可达——负例 `fn bad() -> U8 { *p }` 因此必须先修 conv 才可判）；Unary `*` arm 新增：操作数 `Mode(Raw,_)` 且 `unsafe_depth==0` ⇒ `E-LS-UNSAFE`（fix-it 包 unsafe 块）；`FnCtx` 增 `unsafe_depth` 计数。conformance accept +1（`accept-unsafe-deref-in-unsafe-block.ls`）、reject +1（`E-LS-UNSAFE-deref-outside-unsafe-block.ls`），**21+40 全绿、既有 61 语料判定零回归**；差分零分歧（vacuous 面扩大系尾表达式启用所致，无新增分歧）；`tools/corpus-coverage` POSITIVE_MAP 新增 `E-LS-UNSAFE`＋fmt-idem 165→166＋README 随行刷新，三指纹重生成（SCOPE 37 不变） |
| 变更记录追加 | 2026-12-08 SP8 A 组 #11 落地（`E-LS-DROP` 首次发码）：随批双修复——①`profile kernel;` 项 conv 接入（此前 `conv_program` 于 `_ => {}` 丢弃，profile 对 Checker 完全不可见）；②`drop` 语句名宇存根接线（`conv_stmt` 将 `Stmt::Drop` 的名宇换为占位 `Int(0)`，检查器对字面量做无意义检查、被 drop 绑定永不被标 moved）；检查器新增：`check_block` 函数体层尾（scope pop 之前）扫描 body 层＋参数层中存活、已初始化、非 Copy、owned、未 moved 的绑定（`_` 通配豁免；嵌套 region/if/borrow 块不扫——块级绑定随块死为显式作用域模型，非隐式 drop）⇒ `E-LS-DROP`（fix-it 补 `drop x;`）。conformance accept +1（`accept-kernel-explicit-drop.ls`）、reject +1（`E-LS-DROP-kernel-implicit-drop.ls`），**22+41 全绿、既有 63 语料判定零回归**；差分零分歧；`tools/corpus-coverage` POSITIVE_MAP 新增 `E-LS-DROP`（同时满足 UB 矩阵 UB-3/UB-14 两行的负例要求）＋fmt-idem 166→167＋README 随行刷新，三指纹重生成（SCOPE 37 不变） |
| 变更记录追加 | 2026-12-08 SP8 消账批次（A 组四项收口，评审「补实现后收官」）：`spec/feature-coverage.md` §3.1「S0″ 检查器任务」三码行**合入即移除**——`E-LS-ESCAPE`/`E-LS-UNSAFE`/`E-LS-DROP` 随 `acca4dd`/`e0bae99`/`e0d9d94` 携双例合入（组内余 `W-LS-FIXIT-UNSAFE`；无负例清单 20→17），标题与消账判据行同步、§7 变更记录追加；`spec/REQ-registry.md` REQ-003/006/010 原地填路径、状态 spec-only→可执行（本表自声明不在冻结面）；批次报告 [`../results/SP8-agroup-escape-audit.md`](../results/SP8-agroup-escape-audit.md)＋[`../results/s0-prime-review.md`](../results/s0-prime-review.md) 追加节（§4.9 判定 ❌→✅×4，可执行面 14→**18/20**）；`06 §1` SP8 行收口「已完成」＋CL 0.1.26。feature-coverage 指纹随行重生成（SCOPE 37 不变） |
| 变更记录追加 | 2026-12-08 SD1 F1 差分断言环境无关化（**任务号 SD1**，08 §1 S0″ 计划首里程碑——工程先导，不入 06 里程碑表；批次报告 [`../results/SD1-assertion-extraction.md`](../results/SD1-assertion-extraction.md)）：guest 断言全集（`bootstrap/ci/run-linux.sh`/`run-interp.sh`/`run-stage1.sh`，455 条）抽离为环境无关数据清单 `bootstrap/ci/assertions.tsv`（**格式 v1**：七 kind〔run/write/copy/delete/file_eq/nonempty/elf_exec〕/POSIX ERE 口径/`id PASS` 逐条差分接口）＋参考消费者 `bootstrap/ci/assert-run.sh`（纯 bash+coreutils+grep，无 python/jq/readelf）；三驱动重构为编排层（断言零丢失：for 令牌对账＋case rc 映射＋产物链自检全过；实修三项——BRE→ERE 括号转义×3、bash 保留字 GROUPS 重命名、s1i-c-arith 源笔误）；QEMU 基线（重构前）与回归（重构后）全量双跑 RESULT=PASS（基线 101 min，DDC self-diff 102 程序 0 分歧）——「零变化」证据；`spec/test-matrix.md` 新增 §7 将契约登记为 **O5 oracle**（guest 执行行为真值集，QEMU 基准臂；底座同清单双跑 diff=0＝WSL1 基线决策 24）＋CL 1.1.0；`tools/surface-coverage` SURFACE_BASELINE `regions_generics_alloc.ls` 条目补 08 §8 裁定 3 方案②定位声明（ls-sem 受限子集面**非权威面**，fixture 豁免合法、长驻不候消化）；test-matrix/surface-coverage 两指纹随行重生成（SCOPE 37 不变）；bootstrap/ 实现层不在冻结清单，断言清单/runner 属实现面同例无指纹 |

> **打 tag 前**必须：① `bash tools/check-docs.sh` 绿；② `checker-spike` 的
> `accept/`/`reject/` 都 rc=0；③ 本文件 `--check` 通过。
> tag 命令：`git tag -a spec-freeze-candidate -m "L1 spec freeze candidate"`。
> 打 tag 后修改冻结内容必须走 `04 §9` 的变更规则。

## 4. 变更规则

1. 任何纳入范围的文件改动 → `--write` 重新生成 → 在提交里显式说明；
2. `--check` 失败 = 指纹漂移，必须评审后才能更新；
3. 打 tag 后修改冻结内容必须走 `04 §9`。

> AI生成
