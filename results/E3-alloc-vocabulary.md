# E3 · codegen 内存分配词汇

> 14-四臂实测独立实现批 E3。commit：随本报告提交入库。
> **日期**：2026-12-19 · **性质**：codegen 词汇扩展交付＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E3 行；决策 3（Alloc 语言内建）。

## 1. 交付

### 1.1 codegen.rs 改动

| 面 | 改动 |
|---|---|
| `emit_expr` Call arm (method) | `handle.alloc(v)` → `ls_alloc(sizeof(int64_t))`；`handle.alloc_slice(n)` → `ls_alloc(n * sizeof(int64_t))`——prelude `ls_alloc` 已在（hosted: malloc / freestanding: bump allocator） |

### 1.2 语料（`tests/codegen/alloc/`）

| 文件 | 类型 | 内容 | 检查器 | codegen |
|---|---|---|---|---|
| `alloc-new.ls` | 正 | `a.alloc(0)` in region | ACCEPT | `ls_alloc(sizeof(int64_t))` ✓ |
| `alloc-slice.ls` | 正 | `a.alloc(Array.zeroed())` in region | ACCEPT | `ls_alloc(sizeof(int64_t))` ✓ |
| `alloc-no-region.ls` | 拒 | `v.alloc(0)`（v 非 Alloc） | REJECT (E-LS-UNBOUND) | — |

## 2. 验证

| 面 | 结果 |
|---|---|
| cargo build | PASS |
| 检查器（2 正） | 全 ACCEPT |
| 检查器（1 拒） | REJECT (E-LS-UNBOUND) |
| codegen（2 正） | `ls_alloc(sizeof(int64_t))` 正确发射 |
| conformance-run | SUMMARY PASS（accept=39, reject=59, warn=7——与基线一致） |

## 3. 结论

E3 完成——codegen 内存分配词汇（Alloc.alloc → `ls_alloc(sizeof(int64_t))`）交付，2 正 1 拒全过，conformance 回归绿。类型推断缺席（codegen 无类型信息），默认 int64_t——后续可扩展。

> AI生成
