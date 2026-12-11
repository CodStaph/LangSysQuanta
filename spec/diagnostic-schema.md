# spec/diagnostic-schema.md · 诊断输出契约（S1-4 冻结）

> **状态**：`active`（S1-4 建立——诊断 schema 契约冻结；实现面＝`ls-sem check --sarif`）。
> **上位**：[`00 §7.1`](../00-LangSysQuanta-设计初稿.md)（诊断 schema ＋ fix-it 机制复用面）、
> [`diagnostics.md`](diagnostics.md) §6.4（fix-it 表——本文档的 fix-it 文案单一来源）。
> **相关**：`tools/fixit-coverage`（§6.4 全码位覆盖审计门禁）、`spec/static-gap-boundary.md`。

## 0. 契约范围

本文档冻结 `ls-sem check` 的两种输出形态（text〔默认〕＋ SARIF〔`--sarif`〕）的
**字段契约**。冻结后：实现面（`diagnostics.rs`）的输出字段与本契约一致；
任何字段变更须走 ADR 并同步本文档（同 EBNF 的冻结纪律）。

## 1. text 诊断格式（默认输出）

```
<file>:<line>:<col>: <CODE>: <message> [fix-it: <hint>]
```

| 字段 | 冻结口径 |
|---|---|
| `file` | 检查的文件路径（CLI 传入形态） |
| `line`/`col` | 1-based；span 起点换算（`surface::line_col`） |
| `CODE` | 诊断码（`E-LS-*` 错误／`W-LS-*` 警告——diagnostics.md / bls.md 注册表） |
| `message` | 诊断消息（含反引号代码引用的原文） |
| `fix-it` | **可选**——存在时以 `[fix-it: <hint>]` 尾缀；hint 文案取
  [diagnostics.md](diagnostics.md) §6.4 表（`FIXIT_HINTS` 实现侧镜像；
  `fixit-coverage` 审计两表一致） |

**severity 分离**：错误走 stdout 诊断行；`W-LS-*` 警告同格式另列（`--warnings-as-errors`
时并入错误面）。退出码：0＝clean accept；1＝有错误诊断（reject）；2＝用法/读取错误。

## 2. SARIF 输出格式（`--sarif`）

SARIF v2.1.0 子集（`$schema` 指向 json.schemastore.org 的官方 schema）。每个诊断
一个 `results[]` 条目，冻结字段：

| 字段 | 冻结口径 |
|---|---|
| `ruleId` | 诊断码 |
| `level` | `"error"`（`E-LS-*`）／`"warning"`（`W-LS-*`） |
| `message.text` | `<CODE>: <message> [fix-it: <hint>]`（与 text 面的诊断行同文——fix-it 内联） |
| `locations[0].physicalLocation.artifactLocation.uri` | 文件路径 |
| `locations[0].physicalLocation.region.startLine`/`startColumn` | 1-based |

run 级：`tool.driver.name`＝`ls-sem`；`version`/`informationUri` 随实现。
**冻结纪律**：不引入 SARIF 之外的字段（不写 `fixes`/结构化 codeFlow——
fix-it 以 message.text 内联承载；结构化 FixIt〔diagnostics.rs 的 `FixIt`〕
是检查器内部契约，不进 SARIF 输出面）。

## 3. 实现符合性（S1-4 审计）

`diagnostics.rs` 的 `render_sarif_with_warnings` 输出面与 §2 字段一致
（S1-4 审计：字段名/层级/level 映射逐项核对——实现与契约零偏差）。
text 面由 `main.rs` 的诊断行渲染承担（§1 格式）。

## 4. 与其他契约的关系

- **fix-it 文案单一来源**：diagnostics.md §6.4 表；`FIXIT_HINTS`（surface.rs）
  是其实现镜像；`tools/fixit-coverage` 审计「注册码 ⊆ 表」（S1-4 起门禁）；
- **诊断码注册表**：diagnostics.md ＋ bls.md（B-LS 面）——新码注册须同批
  进 §6.4 表（fixit-coverage 的 registered 面自动跟随）；
- **面外边界**：编译期专属族的解释器无对应规则——见
  [`static-gap-boundary.md`](static-gap-boundary.md)（差分门禁）。

## 5. 变更记录

| 日期 | 变更 |
|---|---|
| 2026-12-11 | S1-4 建立：text＋SARIF 双形态字段契约冻结；fix-it 文案单一来源（§6.4）＋`FIXIT_HINTS` 镜像＋`fixit-coverage` 审计门禁；`err()` 自动附 fix-it（56 注册码全码位覆盖） |
