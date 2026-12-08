# SD2 · 检查器静态批次——批次报告

> **任务**：SD2（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 第二里程碑；
> feature-coverage §3.1「S0″ 检查器任务」余项全部消账；任务号 **SD2** 经 REQ-registry
> REQ-020/033/039 承接任务列在册——同 SD1 先例不入 06 里程碑表）。
> commit：`254a62d`（feat 实现，13 文件）＋`634d671`（docs 登记面＋本报告）；
> 本 `commit：` 字段为 G5-07 机检补录（同 P2-SDD `b342dc3` 先例，补录提交即后继批次）。
> **实现提交**：`254a62d`（feat，13 文件）；**文档提交**：本报告所在批次（docs）。
> **交付日**：2026-12-08（solo）。
> **上位契约**：00 §5.10（builtin_attr 封闭集 28 名）／00 §5.11 规则 1（穷尽性与
> `Type.Variant` 唯一写法）；评审 §4.9 #15（W-LS-FIXIT-UNSAFE 实现级）。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **E-LS-ATTR**（REQ-033） | 非 module 项顶级属性封闭集校验（28 名 builtin_attr，EBNF L172-177 冻结面）；frontend `Program.top_attrs` 携带——**此前解析后整批丢弃**（`#[repr(C)] struct` 对检查器不可见是 spec-only 根因）；module 项属性留在 C-1 knob 域不双报 |
| **E-LS-MATCH**（REQ-020） | 声明枚举穷尽性：match 臂 `Type.Variant` 两段模式，缺臂报警告知缺失集合（fix-it 提示补臂）；**Option/Result 等内建参数枚举不查**＝零误报子集（裁定：值类型穷尽性留 S1；slab dossier 的 `match Option` 面不受影响） |
| **W-LS-FIXIT-UNSAFE**（REQ-039） | `FixIt::WrapUnsafe` 结构化补丁＋`validate()` 首次拒绝路径＋`CheckReport.warnings` 警告道；CLI `fixit:` 汇总行的 machine-applicable 判定折叠进 validate（DoD4 单一事实源）；SARIF 输出携带警告 |
| **W 码第三判定态** | conformance-run 新增 `warn/` 域（`// EXPECT-WARN:` 首行约定）；**纯形态**（rc=0＋仅 W 码，属性警告类）与**双形态**（警告骑在错误诊断被拒修复上，rc=1＋E/W 两码齐）一态约定七 W 码通用——feature-coverage §3.1 观察段随批转为已落地记录 |
| **砍单项**（08 §3） | 值类型穷尽性（S1）、属性参数语义校验（属性名在集即过，`bound = 8` 等参数形态不深校）；两项均在计划砍单清单，未扩边 |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `tools/ls-sem/src/frontend.rs` | 实现 | `Program.top_attrs` 字段＋`top_item` 返回 (Item, attrs) 二元组 |
| `tools/ls-sem/src/surface.rs` | 实现 | CLOSED_ATTRS 封闭集预扫描（与 cap 机检同 pattern）；`CheckReport.warnings`；match conv（SurfaceArm/SurfacePattern）；穷尽性检查（missing 集→error_fix）；W-LS-FIXIT-UNSAFE 拒绝事件；conv_ty 标量五分支 |
| `tools/ls-sem/src/diagnostics.rs` | 实现 | FixIt::AddMatchArm／WrapUnsafe 两变体＋parse_fixit_text 两模式＋render_sarif_with_warnings＋selftest 扩展 |
| `tools/ls-sem/src/main.rs` | 实现 | CLI 警告输出＋fixit 行 machine-applicable 判定纳入 validate |
| `tools/conformance-run` | 工具 | 三态判定（warn 域 glob＋EXPECT_WARN_RE 纯/双判定＋README 计数模式含 warn）；不在 SCOPE |
| `tools/corpus-coverage` | 工具 | warn 域纳入 negative_face＋POSITIVE_MAP 增 ATTR/MATCH 两码位 |
| `tools/diag-extract` | 工具 | CORPUS_DIRS 纳入 warn＋corpus_codes 兼容 EXPECT-WARN（selfcheck 42 corpus codes） |
| `tools/fmt-idem` | 工具 | 语料面 167→169；不在 SCOPE |
| `tests/conformance/reject/E-LS-ATTR-unknown-attribute.ls` | 负例 | `#[derive(Clone)]` 非集内属性被拒 |
| `tests/conformance/reject/E-LS-MATCH-non-exhaustive-enum.ls` | 负例 | 三变体枚举 match 缺 `Color.Blue` 臂被拒 |
| `tests/conformance/accept/accept-attr-closed-set.ls` | 正例 | `#[repr(C)]`＋`#[no_mangle]` 封闭集属性全部合法 |
| `tests/conformance/accept/accept-match-exhaustive-enum.ls` | 正例 | 声明枚举全变体臂穷尽合格 |
| `tests/conformance/warn/W-LS-FIXIT-UNSAFE-unsafe-fixit-refused.ls` | 首个 W 语料 | 双形态：E-LS-UNSAFE 拒绝＋其 fix-it（wrap unsafe）被机器判定不可安全自动应用，W 码同发 |
| `spec/REQ-registry.md` | 登记 | REQ-020/033/039 三行 spec-only→可执行（正/负例/承接任务三列填路径） |
| `spec/feature-coverage.md` | 登记 | §3.1 两行消账（17→14）＋三态观察段转已落地＋消账判据/Change Log 追加 |
| `spec/freeze-manifest.md` | 登记 | 变更记录 SD2 行＋四 SCOPE 条目指纹重生成（37 不变） |

## 3. 实现设计要点

- **ATTR 预扫描位次**：与 C-1 module cap 机检同为 conv 前的 frontend AST 直查
  （attrs 在 conv 面不存在——conv 只见 items）；封闭集常量即 EBNF v2.3 L172-177 的
  28 名，非「已知属性」启发式；
- **MATCH 穷尽域**：仅程序内声明的 `enum`（构造点 `Type.Variant` 两段）；若检查到
  内建参数枚举（Option/Result）会立刻产生误报（其变体集不在程序内），故显式跳过——
  该跳过是**零误报子集**裁定的落点，写死在检查分支前部；
- **枚举值构造调用形**：语料与检查器对齐用 `Color.Red()` 调用形（infer_user_enum
  路径）；裸 `Color.Red` 被字段访问检查拒——既有约定非新裁决；
- **W 码双形态判定契约**：`// EXPECT-WARN: W-LS-*` 首行必需；可选第二行
  `// EXPECT: E-LS-*` 区分纯/双形态。conformance-run 对 warn 文件期望：纯形态
  rc=0 且仅 W 码；双形态 rc=1 且 E/W 两码齐——第三态与既有 reject 判定互斥不混淆；
- **machine-applicable 单一事实源**：fixit-rate 门读的 `fixit:` 汇总行由
  validate() 判定，本轮把 WrapUnsafe 拒绝路径并入后无需改工具侧。

## 4. 随批实修与事故留痕（如实记录）

1. **conv 层标量类型保真**（真 bug，SD2 首个走 frontend/conv 面的正例语料揭出）：
   `conv_ty` 缺 Int/Bool/Str/U8/Unit 映射，全部兜底 `Named("Int")`——凡 conv 路径
   文件（含 match/attr 等 legacy parser 面不识的构造）的标量算术注解全报假
   E-LS-TRAIT。修复＝五标量分支。**全语料面量化**：bls 面 18 文件净失 61 条假
   E-LS-TRAIT（HEAD vs SD2 码级对比）；
2. **match 表达式 conv 接入**：此前 conv 整块丢为 `Int(0)`，臂体对 Checker 不可
   见——E-LS-MATCH spec-only 的根因；接入后臂体名解析可见（bls 面净增 73 条
   E-LS-UNBOUND/42 条 E-LS-TYPE：臂内引用的 Option/Result/gen_enum 族名字在
   ls-sem 名字空间的支持缺口暴露——非门面（conformance/dossiers/syntax 判定
   零翻转），ls-sem 内建类型族扩展留后续站如实挂账）；
3. **存量重复 arm 清理**：`conv_expr_kind` 的 `Literal::Unit` 双写（HEAD 既有
   unreachable pattern 编译警告）删除一处，行为零变化；
4. **接口事故残留说明**：diagnostics.rs/README.md 曾因 multiedit 部分生效被弄乱，
   均 `git checkout --` 恢复后重放成功；`tools/conformance-run` 路径写入遇到
   路径替损（`tools/condaformation..run`），绕道＝写 `.temp` 再 PowerShell
   Copy-Item 覆盖（`.temp/sd2-conformance-run.py` 为当时正确源，已随功成可弃）。

## 5. 差分裁决（DoD7 面）：F0 内联 if-else 值语义空缺

SD2 新正例 `accept-attr-closed-set.ls` 首跑 diff-check 报 disagree（checker
accept／F0 trap `'+': Int vs Unit`）。二分探针（`.temp/probeA..H`）定位：

- 纯算术 helper（probe E/C/H）：agree；
- if-else **值形态**（probe D/A/B）：F0 把内联 if-else 判为 Unit 值（函数声明
  `-> Int` 却 `ok:Unit`）——递归函数体 if-else 值形返回 Unit，`+` 右操作数
  Unit → trap；
- **HEAD worktree 复验**：probe A 在 HEAD 同样 disagree——**非 SD2 回归**，
  系 F0 引用解释器的长期空缺（既有语料从未覆盖该形态）。

处置：语料改写为算术形（`#[no_mangle]` 封闭集属性＋高斯求和，F0 agree 面
保持完整），空缺事实在本报告留痕（F0 扩展 if-else 值语义属 S0″ SD3+ 解释器
任务范围，不属 SD2 检查器批次）；语料内注释说明避形原因。

## 6. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | 三态判定 | `python tools/conformance-run` | **PASS**（accept=24, reject=43, warn=1, spike=4+15） |
| 2 | ls-sem 单测 | `cargo test --manifest-path tools/ls-sem/Cargo.toml` | **66 passed / 0 failed**（含新 selftest 两探针） |
| 3 | 差分（DoD7） | `python tools/diff-check` | **PASS 零分歧**（comparable 107：agree 68［accept 44＋reject 24］＋static-gap 39；E-LS-ATTR 以 static-gap 家族归位——检查器独有规则，与 E-LS-CAP 同坐） |
| 4 | 双例纪律 | `python tools/red-timing` | **PASS**（`254a62d` feat-impl-corpus；基线后 63 提交零 violation） |
| 5 | 既有 accept 面零新增误报 | `.temp/sd2-face-diff.py`（328 tracked .ls，HEAD worktree vs SD2 双 build 码级 multiset 对比） | **PASS**（conformance accept 22＋spike accept 4＋dossiers 9＋quickstart 1：零新增零翻转；s5-11 与 bls 面变化见 §4） |
| 6 | fixit-rate（DoD4 报告面） | `python tools/fixit-rate` | face B 0.818→**0.821**（新 reject 两例 fix-it 均机器可适用）；face A 0.263 存量（HEAD 复验同值，非 SD2 回归；达标不属 SD2 边界，挂账既有） |
| 7 | 无负例清单 | `python tools/diag-extract --selfcheck` | **PASS**（42 corpus codes 注册全对齐；无负例清单 17→**14**） |
| 8 | 语料范围 | `python tools/corpus-coverage` | **PASS**（negative-covered 38/41，baseline-exempt 3 长驻） |
| 9 | EBNF 面 | `python tools/surface-coverage` | **PASS**（328 tracked .ls，failures 2＝既有 baseline C 类，shrink-only） |
| 10 | 格式幂等 | `python tools/fmt-idem` | **PASS**（169/169，tokens 169/169） |
| 11 | 会话门 | `python tools/session-gate` | 提交前执行（docs 笔后全绿复验，见 §8） |

## 7. 消账与登记面变化

- REQ-registry：REQ-020/033/039 → 可执行（W 码正例列显式注明「纯形态待后续属性
  警告语料」——双形态语料位负例列）；
- feature-coverage §3.1：两行移除（表渐空：S0″/S1 在册仅余分期持有 11 码）；无负例
  欠账全景＝3 结构豁免（长驻）＋11 分期持有（SD3+／S1 承接）；
- conformance README：accept 22→24、reject 41→43、warn 0→1＋迁移记录 SD2 行（warn
  域判定契约随行写入）。

## 8. 后续接缝

1. **SD3（P-A 宿主 ABI 试点）开工前**：E-LS-ABI 转正口径已裁定（08 §8 裁定 1
   候选 A）——届时 ATTR 封闭集预扫描的「module 不双报」模式可复用于 extern 声明面；
2. **W 码语料族扩展**：首批只落 W-LS-FIXIT-UNSAFE 双形态；纯形态正例随首个属性
   警告码（W-LS-NONDET/UNSAFE-DENSITY 族，S1 audit 面）同批；
3. **ls-sem 内建类型族**（§4-2 挂账）：bls 面暴露的 Option/Result/gen_enum 臂内
   名解析缺口，属 ls-sem surface 渐进扩展线（既有 conv 接入模式同款），不设期限，
   遇下一个触碰该面的里程碑随批修；
4. F0 if-else 值语义（§5）：建议 SD4 试点（解释器模拟层扩展）顺带评估是否补齐，
  或按零误报子集原则继续避形。

> AI生成
