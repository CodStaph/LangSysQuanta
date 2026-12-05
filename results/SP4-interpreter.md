# SP4 · M4 参考解释器 + 差分测试脚手架

> **状态**：通过
> **日期**：2026-12-05
> commit：`c6117f3fb784c8206dfb56a00f858b95f673dc0c`（P2-3 机检补录：本文件首次入库提交；2026-12-06 G4-07 历史手术哈希更新，原 `0956976…`，同批携入 `?` 误用负例）
> **证据**：`tools/ls-sem/src/interpreter.rs` + `frontend.rs` 修复

## 交付物

### 1. F0 子集小步语义解释器（`spec/f0.md`）

`tools/ls-sem/src/interpreter.rs`：

- **Value 类型**：Unit / Int / Bool / Str / Char / Struct / Array / Slice / Tuple / Variant / Func
- **Env**：`BTreeMap<String, Value>` 变量绑定
- **InterpState**：env + functions + structs + enums + step_count
- **InterpResult**：Value / Trap / Diverge（步数限制 100k）
- **Interpreter**：
  - `load()`：从 Program 提取 struct/enum/fn 定义
  - `run()`：查找入口函数（优先 "main"）并调用
  - `call_function()`：参数绑定 + 执行函数体 + 尾表达式求值
  - `exec_block()`：逐语句执行 + 尾表达式提取
  - `exec_stmt()`：Let/ExprStmt/If/Region/ComptimeBlock/Drop/Defer
  - `eval_expr()`：完整表达式求值（Lit/Var/Binary/Unary/Call/Field/Index/StructLit/Tuple/Array/If/Return/Freeze/Try）
  - `eval_binary()`：算术/比较/逻辑/位运算（Int+Int, Bool+Bool, Str+Str）
  - `eval_unary()`：Neg/Not

### 2. 差分测试脚手架

- `differential_test(src)`：同时运行检查器和解释器，返回 (checker_accepts, interp_result)
- `check_agreement(src)`：比较两者判定，一致返回 Ok，不一致返回 Err 描述
- selftest 中 6 项测试覆盖：算术、if、结构体+字段访问、数组+索引、差分一致、差分拒绝

### 3. CLI `interp` 命令

`ls-sem interp <file.ls>`：运行 F0 解释器，输出 RESULT ACCEPT/TRAP/DIVERGE

### 4. frontend.rs 修复

- **parse_primary**：标识符只消费单段（不再贪婪消费 `.` 路径），让 `parse_postfix` 处理 `.field` 访问
- **parse_block**：尾表达式从 `ExprStmt`（无分号）中提取
- **parse_stmt**：表达式语句的分号可选（有分号是语句，无分号是尾表达式候选）

## 验收

| 检查项 | 结果 |
|---|---|
| 156 语料解析零失败 | ✅ |
| conformance-run（11 accept + 13 reject + 4+7 checker-spike + 0 pending） | ✅ 全绿 |
| cargo test（64 单元测试） | ✅ 零回归 |
| selftest（含 interp） | ✅ PASS (core, runtime, q2, q6, q7, diag, interp) |
| 解释器端到端运行 | ✅ struct + field + call + tail expr |
| 编译 | ✅ 仅 warning |

## 设计决策

- **F0 子集**：单线程、无 unsafe/spawn/shared/递归/comptime/泛型，保留 let/if/struct/enum/Array/函数调用
- **入口函数**：优先 "main"，否则第一个函数
- **尾表达式**：函数体块的最后一个无分号 ExprStmt 作为返回值
- **差分测试**：检查器 accept + 解释器不 trap = 一致；两者都 reject = 一致

> AI生成
