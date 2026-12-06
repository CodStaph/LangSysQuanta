# SP3 · 诊断面（AST patch fix-it + 诊断预算 + SARIF）

> **状态**：通过
> **日期**：2026-12-05
> commit：`824d7462633765d78c19a8cd783f87f5b69e74df`（P2-3 机检补录：本文件首次入库提交；2026-12-06 G4-07 历史手术哈希更新，原 `555f0d9…`，同批携入诊断预算截断负例）
> **证据**：`tools/ls-sem/src/diagnostics.rs` + `surface.rs` + `main.rs`

## 交付物

### 1. 结构化 Fix-It AST patch（LS-P17）

`tools/ls-sem/src/diagnostics.rs` 新增 `FixIt` 枚举，8 种结构化补丁：

| 变体 | 说明 | LS-P17 合规 |
|---|---|---|
| `AddAnnotation { ty, span }` | 添加类型注解 `let x: T = ...` | ✅ |
| `AddMut { span }` | 添加 `mut` 修饰符 | ✅ |
| `CopyValue { span }` | 复制值代替 move | ✅ |
| `PromoteToHeap { span }` | 提升到 heap 分配 | ✅ |
| `NarrowRegion { span }` | 缩小区域作用域 | ✅ |
| `AddRequires { clause, span }` | 添加 requires 契约 | ✅ |
| `AddDefer { span }` | 添加 defer 清理 | ✅ |
| `UseRecover { span }` | 使用 recover 恢复所有权 | ✅ |

- `FixIt::validate()` 方法确保不包含 unsafe/cap/ffi 建议
- `parse_fixit_text()` 将自由文本 fix-it 解析为结构化 `FixIt`（模式匹配）
- `StructuredDiagnostic` 包装 `Diagnostic`，自动解析 fix-it 文本

### 2. 诊断预算控制

- `CheckOptions` 新增 `max_diagnostics: usize`（默认 100）
- `DiagnosticBudget` 结构跟踪 `reported` vs `max_diagnostics`
- `check_source` 末尾截断：`report.diagnostics.truncate(options.max_diagnostics)`
- CLI `--max-diagnostics N` 选项

### 3. SARIF 输出（`ls check --format=sarif`）

- `render_sarif()` 手动生成 SARIF 2.1.0 JSON（无外部依赖）
- 包含 `version`、`$schema`、`runs[].tool.driver.name/version`、`results[].ruleId/level/message/locations`
- CLI `--format sarif` 选项输出 SARIF JSON 到 stdout
- `escape_json()` 处理特殊字符转义

### 4. selftest 集成

- `diagnostics::selftest()` 验证 FixIt 合规性、预算截断、SARIF 格式
- 接入 `ls-sem selftest` 命令（输出 `PASS (core, runtime, q2, q6, q7, diag)`）

## 验收

| 检查项 | 结果 |
|---|---|
| 156 语料解析零失败 | ✅ |
| conformance-run（11 accept + 13 reject + 4+7 checker-spike + 0 pending） | ✅ 全绿 |
| cargo test（64 单元测试） | ✅ 零回归 |
| selftest（含 diag） | ✅ PASS |
| SARIF 输出可解析 | ✅ 有效 JSON，含 version/ruleId/locations |
| 编译 | ✅ 仅 warning |

## 设计决策

- **Fix-It 结构化**：8 种补丁类型覆盖 modes.md §5 fix-it 顺序（缩小作用域 → 复制 → 改 mode → 提升 region → recover），每种都通过 `validate()` 确保 LS-P17 合规
- **SARIF 手动实现**：项目零外部依赖，手动 JSON 序列化避免引入 serde_json
- **诊断预算**：简单截断策略，默认 100 条上限，可通过 `--max-diagnostics` 调整

## 扩展（2026-12-06 DoD4 轮，[`SP3-fixit-rate.md`](SP3-fixit-rate.md)）

- FixIt **8 → 11 变体**：＋`FixName`（更正名称/字段/类型拼写）、
  `AddDecl`（补声明）、`RemoveOp`（移除 `?`/冲突声明）；
  parse 模式对应扩展（`declare \`` 优先于 `fix the … name`），
  selftest 扩 3 变体＋4 probe。
- 9 个发码点挂 `error_fix`：UNBOUND×2、UNKNOWN-FIELD×3、UNKNOWN-TYPE×2、
  QUESTION×3、let 注解 TYPE、base 字段 TYPE、C-1 三码。
- `ls-sem check` 输出 `fixit: diagnostics=N with-fixit=M machine-applicable=K`
  汇总行（机器可读，测量单一事实源）。
- DoD4 判据面（2 试点＋dossiers）machine-applicable **11/11 = 1.000**
  （门槛 0.5）；reject 扩展面 115/139 = 0.827。

> AI生成
