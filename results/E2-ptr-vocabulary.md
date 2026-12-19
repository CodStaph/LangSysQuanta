# E2 · codegen 指针词汇

> 14-四臂实测独立实现批 E2。commit：随本报告提交入库。
> **日期**：2026-12-19 · **性质**：codegen 词汇扩展交付＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E2 行；决策 2（Str=C 风格 `char*`）。

## 1. 交付

### 1.1 codegen.rs 改动

| 面 | 改动 |
|---|---|
| `emit_expr` Unary arm | `Unary Deref` → `*(int64_t*)(value)`；`Unary Addr` → `&value`；其他 UnaryOp → `"0"` |

### 1.2 语料（`tests/codegen/ptr/`）

| 文件 | 类型 | 内容 | 检查器 | codegen |
|---|---|---|---|---|
| `ptr-deref.ls` | 正 | `unsafe { v = *p }`（rawptr deref） | ACCEPT | `*(int64_t*)(p)` ✓ |
| `ptr-addr.ls` | 正 | `unsafe { &v }` + `unsafe { *p }` | ACCEPT | `&v` + `*(int64_t*)(p)` ✓ |
| `ptr-deref-addr.ls` | 拒 | `*v`（v 是 Int 非 rawptr） | REJECT (E-LS-TYPE) | — |

## 2. 验证

| 面 | 结果 |
|---|---|
| cargo build | PASS |
| 检查器（2 正） | 全 ACCEPT |
| 检查器（1 拒） | REJECT (E-LS-TYPE) |
| codegen（2 正） | Deref→`*(int64_t*)`、Addr→`&` 正确发射 |
| conformance-run | SUMMARY PASS（accept=39, reject=59, warn=7——与基线一致） |

## 3. 结论

E2 完成——codegen 指针词汇（Deref → `*(int64_t*)`、Addr → `&`）交付，2 正 1 拒全过，conformance 回归绿。

> AI生成
