# E4 · codegen 数组值词汇

> 14-四臂实测独立实现批 E4。commit：随本报告提交入库。
> **日期**：2026-12-19 · **性质**：codegen 词汇扩展交付＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E4 行。

## 1. 交付

### 1.1 codegen.rs 改动

| 面 | 改动 |
|---|---|
| `emit_expr` Call arm (method) | `Array.zeroed(n)` → `ls_alloc((n) * sizeof(int64_t))`（method 路径） |
| `emit_expr` Call arm (class) | `Array.zeroed(n)` → `ls_alloc((n) * sizeof(int64_t))`（class 构造器路径） |
| `emit_expr` Array arm | 数组字面量 `[a, b, c]` → `(int64_t[]){a, b, c}` |

### 1.2 语料（`tests/codegen/arr/`）

| 文件 | 类型 | 内容 | 检查器 | codegen |
|---|---|---|---|---|
| `arr-zeroed.ls` | 正 | `Array.zeroed(4)` | ACCEPT | `ls_alloc((4) * sizeof(int64_t))` ✓ |
| `arr-literal.ls` | 正 | `[1, 2, 3]` 字面量 | ACCEPT | `(int64_t[]){1, 2, 3}` ✓ |
| `arr-index-oob.ls` | 拒 | `a[5]`（越界） | REJECT (E-LS-BOUNDS) | — |

## 2. 验证

| 面 | 结果 |
|---|---|
| cargo build | PASS |
| 检查器（2 正） | 全 ACCEPT |
| 检查器（1 拒） | REJECT (E-LS-BOUNDS) |
| codegen（2 正） | `ls_alloc` + `(int64_t[]){}` 正确发射 |
| conformance-run | SUMMARY PASS（accept=39, reject=59, warn=7——与基线一致） |

## 3. 结论

E4 完成——codegen 数组值词汇（Array.zeroed → `ls_alloc`、数组字面量 → `(int64_t[]){}`）交付，2 正 1 拒全过，conformance 回归绿。

> AI生成
