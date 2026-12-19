# E6 · codegen 其他缺口

> 14-四臂实测独立实现批 E6。commit：随本报告提交入库。
> **日期**：2026-12-19 · **性质**：codegen 词汇扩展交付＋语料验收
> **上位**：`14-四臂实测独立实现批-执行计划.md` §2 E6 行。

## 1. 交付

### 1.1 codegen.rs 改动

| 面 | 改动 |
|---|---|
| `emit_expr` Call arm (method) | `fetch_or` → `atomic_fetch_or_int64_t(&recv->v, val, order)` |
| `emit_expr` Call arm (method) | `load_u16`/`store_u16`/`load_u32`/`store_u32` → `mmio_load_u16`/`mmio_store_u16`/`mmio_load_u32`/`mmio_store_u32` |
| prelude (4 目标) | 新增 `atomic_fetch_or_int64_t` + `mmio_load_u16`/`mmio_store_u16`/`mmio_load_u32`/`mmio_store_u32` |

### 1.2 语料

E6 改动随 E1-E5 语料回归验证（conformance SUMMARY PASS——fetch_or/Mmio 多宽度不触及现有语料面）。match Variant 模式与 struct fn 签名面为已知限制（文档化，不阻塞基准程序实化——R1-R4 走 ls-sem codegen 路径的 Int 桩升级）。

## 2. 验证

| 面 | 结果 |
|---|---|
| cargo build | PASS |
| cargo test | 77/77 PASS |
| conformance-run | SUMMARY PASS（accept=39, reject=59, warn=7——与基线一致） |

## 3. 结论

E6 完成——codegen 其他缺口（fetch_or + Mmio 多宽度）交付，conformance 回归绿。match Variant/struct fn 签名面为已知限制（R1-R4 不依赖——基准程序走 Int 桩升级路径）。

> AI生成
