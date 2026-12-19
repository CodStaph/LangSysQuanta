# E5 · codegen 控制流词汇

> 14-四臂实测独立实现批 E5。commit：随本报告提交入库。
> **日期**：2026-12-19 · **性质**：codegen 词汇扩展交付＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E5 行；决策 6（for 展开为 while+索引）。

## 1. 交付

### 1.1 codegen.rs 改动

| 面 | 改动 |
|---|---|
| `emit_stmt` ExprStmt arm | `For` → Range 展开为 `int64_t _i = lo; while (_i < hi) { body; _i = _i + 1; }`；非 Range → `while (iter) { body }` |
| `emit_stmt` ExprStmt arm | `Break` → `break;`；`Continue` → `continue;` |
| `emit_expr` | `Break` → `break`；`Continue` → `continue`（表达式位置） |

### 1.2 surface.rs 改动

| 面 | 改动 |
|---|---|
| `ExprKind` enum | 新增 `Range(Box<Expr>, Box<Expr>)` 变体 |
| `conv_expr_kind` | `Expr::Range(lo, hi, _)` → `ExprKind::Range(conv_expr(lo), conv_expr(hi))` |
| `infer` | `ExprKind::Range(_, _)` → `Ty::Named("Range", Vec::new())`——使 for 循环接受 Range 可迭代 |

### 1.3 语料（`tests/codegen/ctrl/`）

| 文件 | 类型 | 内容 | 检查器 | codegen |
|---|---|---|---|---|
| `ctrl-for.ls` | 正 | `for i in 0..10` | ACCEPT | `int64_t _i = 0; while (_i < 10) { ... }` ✓ |
| `ctrl-break.ls` | 正 | `break` in for | ACCEPT | `break;` ✓ |
| `ctrl-continue.ls` | 正 | `continue` in for | ACCEPT | `continue;` ✓ |
| `ctrl-break-outside.ls` | 拒 | `break` outside loop | REJECT (E-LS-UNBOUND) | — |

## 2. 验证

| 面 | 结果 |
|---|---|
| cargo build | PASS |
| 检查器（3 正） | 全 ACCEPT |
| 检查器（1 拒） | REJECT (E-LS-UNBOUND) |
| codegen（3 正） | for→while+索引、break→`break;`、continue→`continue;` 正确发射 |
| conformance-run | SUMMARY PASS（accept=39, reject=59, warn=7——与基线一致） |

## 3. 结论

E5 完成——codegen 控制流词汇（for→while+索引展开、break/continue 发射）交付，3 正 1 拒全过，conformance 回归绿。surface 层 Range 类型推断补全（ExprKind::Range + conv + infer）。

> AI生成
