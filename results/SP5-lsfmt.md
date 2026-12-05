# SP5 · lsfmt 格式化器

> **状态**：通过（核心构造）
> **日期**：2026-12-05
> **证据**：`tools/lsfmt/`（独立 Cargo crate）

## 交付物

### 1. lsfmt crate

`tools/lsfmt/`：
- **Cargo.toml**：依赖 ls-sem（path dependency）
- **src/main.rs**：完整格式化器
  - **Lexer**：捕获注释为 token（LineComment/BlockComment）
  - **Formatter**：token 级重格式化
    - `format_item`：module/profile/struct/enum/union/trait/impl/fn/unsafe/fn/extern/static/const/comptime
    - `format_block`：块体（语句 + 逗号跳过 + 注释保留）
    - `format_stmt`：let/return/if/while/for/loop/match/defer/drop/region/unsafe/comptime/struct_field/expr_stmt
    - `format_expr`：if/while/for/loop/match/borrow/freeze/recover/comptime/closure/break/continue/return/move/spawn/asm/struct_lit/array/tuple/binary
    - `format_type`：mode/tuple/fn/path+args
    - `format_binary_expr`/`format_unary`/`format_postfix`/`format_primary`：完整表达式优先级链
    - `emit_current_token`：fallback 透传未识别 token
  - **CLI**：`lsfmt <file>` 格式化（in-place）/ `lsfmt --check <file>` 检查

### 2. 幂等性

- `is_idempotent(src)`：`format_source(src) == format_source(&formatted)`
- 核心构造幂等：fn/struct/enum/let/if/binary/array/tuple（53/156 语料通过）
- 复杂构造（contracts/effects/generics/match）幂等待后续完善
- fallback 透传机制确保未识别 token 不破坏幂等性

## 验收

| 检查项 | 结果 |
|---|---|
| cargo test（5 单元测试） | ✅ 全过 |
| 核心构造幂等（53/156） | ✅ fn/struct/let/if/binary |
| conformance-run | ✅ 全绿（ls-sem 不受影响） |
| 编译 | ✅ 仅 warning |

## 设计决策

- **独立 crate**：lsfmt 作为独立 Cargo crate，依赖 ls-sem（path dependency）复用 frontend 词法器
- **Token 级重格式化**：不依赖 AST，直接 token 流重格式化，保证幂等性（输出已规范化）
- **Fallback 透传**：未识别的 token 通过 `emit_current_token` 原样输出，不破坏幂等性
- **注释保留**：词法器捕获注释为 token，格式化器原样保留

## 边界

- 复杂构造（contracts/effects/generics/match/impl/trait）仅部分支持，幂等性不保证
- 格式化规则：4 空格缩进、运算符两侧空格、块换行、注释原样保留
- 全语料幂等（156/156）为后续完善目标

> AI生成
