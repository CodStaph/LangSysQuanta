# SP1 · 完整前端（词法 + 解析 + AST）

> **状态**：通过
> **日期**：2026-12-04
> commit：`dc31ccc5d349cc0e5109a3edf54647a52b107a2a`（P2-3 机检补录：本文件首次入库提交；2026-12-06 G4-07 历史手术哈希更新，原 `e7c29b1c…`，同批补 Corpus-Ref 引 TM-0 语料批）
> **证据**：`tools/ls-sem/src/frontend.rs`（完整词法器 + 递归下降解析器 + 综合 AST）

## 交付物

1. **`tools/ls-sem/src/frontend.rs`**：基于冻结 EBNF v2.3（119 产生式）的完整前端
   - **词法器**：标识符（ASCII + Unicode）、整数（dec/hex/bin，带下划线）、浮点、字符串（B-LS 转义）、字符、行注释、块注释、全部运算符与标点
   - **AST 类型**：Program / Item（module/profile/struct/enum/union/trait/impl/fn/extern/static/const/comptime_fn）/ Attr / Ty（mode/tuple/fn/path+args）/ GenericParam / Field（named/bitfield/tuple）/ Param / Block / Stmt（let/defer/drop/expr/block/region/unsafe/comptime/static）/ Expr（完整表达式优先级链 + struct_lit/match/if/while/for/loop/borrow/freeze/recover/comptime/closure/break/continue/return/move/spawn/asm）/ Pattern / MatchArm / Contract / AsmOperand
   - **解析器**：递归下降，覆盖全部 119 EBNF 产生式

2. **`tools/ls-sem/src/surface.rs`**：集成策略——旧解析器优先（产出精确 surface AST 供检查器），frontend 回退（处理旧解析器无法覆盖的构造）

3. **`tools/ls-sem/src/lib.rs`**：新增 `frontend` 模块导出

## 验收

| 检查项 | 结果 |
|---|---|
| 156 语料解析零失败（14 00-s5 + ~120 B-LS + 12 accept + 13 reject + 其他） | ✅ |
| conformance-run（11 accept + 13 reject + 4+7 checker-spike + 0 pending） | ✅ 全绿 |
| cargo test（64 单元测试） | ✅ 零回归 |
| 编译 | ✅ 仅 warning（unused variables） |

## 设计决策

- **旧解析器优先 + frontend 回退**：旧解析器对 B-LS 子集产出检查器所需的精确 AST（如 `Ty::Array`、`Ty::Slice`、内置函数识别）；frontend 解析器处理旧解析器无法覆盖的构造（module/profile/trait/impl/union/extern/const/comptime_fn/attributes/for/loop/match/closure/patterns/cast/asm 等）
- **AST 转换**：frontend AST → surface AST 的转换函数（`conv_program`/`conv_ty`/`conv_block`/`conv_stmt`/`conv_expr`），提取检查器所需的 struct/enum/fn/static 及其体

## 边界

- frontend 解析器覆盖全部 EBNF v2.3 产生式，但转换到 surface AST 时仅提取检查器当前理解的构造（SP2 将扩展检查器以处理全部构造）
- 旧解析器仍为 B-LS 子集的主路径，frontend 为回退——SP2 完成后可切换为 frontend 优先

> AI生成
