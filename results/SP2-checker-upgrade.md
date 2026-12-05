# SP2 · ls-sem 检查升级

> **状态**：通过
> **日期**：2026-12-05
> commit：`8136140470653ea0d35fe11a498b89f9bd350c1e`（P2-3 机检补录：本文件首次入库提交；2026-12-06 G4-07 历史手术哈希更新，原 `64d358c1…`，同批携入 E-LS-FOR 负例语料）
> **证据**：`tools/ls-sem/src/surface.rs`（M-5/C-1/G4-4/G4-6 检查升级）

## 交付物

### 1. M-5 路径敏感 definite-assignment（`spec/modes.md` §6.2）

- `VarInfo` 新增 `init: bool` 字段跟踪初始化状态
- `Stmt::Let` 的 `init` 字段改为 `Option<Expr>`，支持 `let x: T;` 未初始化声明
- `infer` 中 `ExprKind::Var` 读取时检查 `init` 状态，未初始化报 `E-LS-INIT`
- `Stmt::If` 路径敏感合并：保存 then 分支 scope → 检查 then → 恢复 → 检查 else → 合并 init 状态（两分支都 init 才 init）
- 旧解析器同步更新：`init` 包装为 `Some()`

### 2. C-1 模块 cap 机器检查（`spec/cap-context.md`）

- `check_source` 中新增模块 cap 检查前置 pass
- 用 frontend 解析器提取 `Item::Module`，构建 `ModuleTree`
- 调用 `tree.validate()` 检查 C1-C8 规则（forbid 向下封闭、cap 不继承、knob 只收紧等）
- 复用已有 `cap_context.rs` 数据模型（280 行，自带 selftest）

### 3. G4-4 comptime 求值器（`spec/elaboration.md` E17）

- `Checker` 新增 `comptime_fuel: u32`（默认 10000）
- `Stmt::Comptime` 处理中递减 fuel，耗尽报 `E-LS-COMPTIME`
- 检查后恢复 fuel（comptime 块不消耗永久预算）
- 复用已有 `ctx.comptime_depth` 追踪嵌套 comptime

### 4. G4-6 for/Iterator 协议（`spec/elaboration.md` E7）

- `Stmt` 枚举新增 `For` 变体
- `conv_stmt` 的 `BlockStmt` 分支检测 frontend `Expr::For`，转换为 `Stmt::For`
- `check_stmt` 中 `Stmt::For` 检查 iterable 类型为 `Range`/`Slice`/`Iterator`，否则报 `E-LS-FOR`
- pattern 绑定（`_` 除外）在循环体内注册为 `init: true` 的变量

## 验收

| 检查项 | 结果 |
|---|---|
| 156 语料解析零失败 | ✅ |
| conformance-run（11 accept + 13 reject + 4+7 checker-spike + 0 pending） | ✅ 全绿 |
| cargo test（64 单元测试） | ✅ 零回归 |
| 编译 | ✅ 仅 warning |

## 设计决策

- **M-5 路径敏感**：采用 scope 克隆 + 合并策略。`Stmt::If` 保存 then 前 scope → 检查 then → 保存 then scope → 恢复 → 检查 else → 合并。合并规则：变量在 if 后 init 当且仅当两分支都 init
- **C-1 模块 cap**：复用已有 `cap_context.rs`（含完整 `ModuleTree`/`Capability`/`Knobs` 数据模型 + selftest），在 `check_source` 入口做前置验证
- **G4-4 comptime fuel**：简单递减计数器，每次 comptime 块消耗 1 fuel，耗尽报 `E-LS-COMPTIME`。SP3 将实现完整常量折叠求值器
- **G4-6 for/Iterator**：类型级检查（iterable 必须是 Range/Slice/Iterator），不生成展开代码。SP3 将实现完整 Iterator 协议脱糖

## 边界

- M-5 的路径敏感合并仅处理 `if`/`else` 汇合，`while` 循环体不做路径敏感（保守：循环内 init 不外泄）
- C-1 模块 cap 仅验证 ModuleTree 结构规则，`#[cap]` 参数提取待 SP3（属性解析完善后）
- G4-4 comptime 仅做 fuel 跟踪，完整常量折叠求值器待 SP3
- G4-6 for 仅做类型检查，Iterator 协议脱糖（`for x in e { b }` → `while` 展开）待 SP3

> AI生成
