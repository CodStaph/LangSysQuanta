# H-LS-9 性能对等判定（bench-perf 重跑）

> 14-遗留 #1 处理。commit：随本报告提交入库。
> **日期**：2026-12-19 · **性质**：性能实测交付＋H-LS-9 判定
> **上位**：`results/e-review.md` §五.1（遗留项）；`results/S5-9-bench-perf.md`（旧数据——简化桩）；`spec/cost.md`（成本模型 spec）。

## 1. 实测结果（E1-E6 词汇扩展后）

| 类 | C | Rust | L-Sys | L-Sys/C | L-Sys/Rust |
|---|---|---|---|---|---|
| allocator | 163 | n/a | 63 | 0.39 | n/a |
| classify | 64 | 131 | 78 | 1.22 | 0.60 |
| http | 193 | 292 | 63 | 0.33 | 0.22 |
| lock-free-queue | 130 | n/a | 63 | 0.48 | n/a |
| parser | 251 | 1132 | 63 | 0.25 | 0.06 |
| ring-buffer | 135 | n/a | 63 | 0.47 | n/a |
| scheduler | 193 | n/a | 63 | 0.33 | n/a |
| simple-driver | 87 | n/a | 63 | 0.72 | n/a |

## 2. 与 S5-9 旧数据对比（简化桩 → 实化程序）

| 类 | S5-9 L-Sys/C | E 批 L-Sys/C | 变化 | 解读 |
|---|---|---|---|---|
| allocator | 1.29 | 0.39 | ↓ | C 参照指令数增大（163 vs 49——编译环境差异），L-Sys 仍 63 |
| classify | 1.11 | 1.22 | ↑ | L-Sys 程序未变（classify 本就真实），C 参照减小（64 vs 70） |
| http | 0.29 | 0.33 | ↑ | L-Sys 从 Int 桩→Str 比较（真实 HTTP 解析），但仍远低 |
| parser | 0.31 | 0.25 | ↓ | L-Sys 从 Int 桩→Str 比较（真实 CSV 解析），但仍远低 |
| ring-buffer | 0.59 | 0.47 | ↓ | L-Sys 程序未变，C 参照增大 |
| scheduler | 0.31 | 0.33 | ↑ | L-Sys 程序未变，C 参照减小 |
| simple-driver | 0.59 | 0.72 | ↑ | L-Sys 程序未变，C 参照减小 |

## 3. 诚实解读

**L-Sys 指令数仍普遍低于 C/Rust（0.25–1.22×）——根因有二**：

1. **prelude 固定开销**：codegen 发射的 runtime skeleton（atomic intrinsics × 7、spawn/join、mmio × 6、ls_alloc/ls_free/ls_panic、clock_now_ms、pthread bridge 声明等）约 50 条指令——C/Rust 无此开销。L-Sys 实际程序逻辑仅 ~13 条指令（63−50），被 prelude 淹没。

2. **程序逻辑仍简化**：L-Sys parser 做 `strcmp(row, "alpha,beta,gamma,delta")`（整串比较），C 参照做逐字段分割（memcpy + strlen + 逐字节扫描）——L-Sys 做的工作仍比 C 少。http 同理（Str 比较 vs 逐行解析）。allocator 用 struct 计数器替 malloc + 空闲链——逻辑等价但指令数少。

## 4. H-LS-9 判定

**维持 Protocol**——升 Enforced 需同时满足：

| 条件 | 状态 |
|---|---|
| (a) L-Sys 程序与 C/Rust 做等量工作（词汇扩展） | **部分达**——parser/http 从 Int 桩升级为 Str 比较 + for 循环（真实逻辑），但程序仍简化（strcmp 整串 vs 逐字段分割） |
| (b) `ls cost` 成本模型实现 | **未达**——`spec/cost.md` 待办全空（00 §6.10 初表固化 / `ls cost` 输出格式 / LS-21 10% 门禁 / `E-LS-MONO-SIZE` 阈值 / dossiers O(1) 承诺模板） |

**路径**（升 Enforced 的前置）：
1. **prelude 剥离测量**——bench-perf 只计 main 函数指令（剥离 prelude 函数），使指令数对比公平
2. **或 `ls cost` 成本模型**——每函数静态上界 + 偏差门禁（spec/cost.md 待办）
3. **或 L-Sys 程序做真正等量工作**——逐字段分割（替整串 strcmp），需 codegen 字符串分割词汇（`Str.split`/`Str.indexOf` 等）

## 5. 结论

H-LS-9 **维持 Protocol**——E1-E6 词汇扩展是必要条件（程序从 Int 桩升级为真实 Str 比较 + for 循环），但非充分条件（prelude 固定开销 + 程序逻辑仍简化 + `ls cost` 未实现）。升 Enforced 需 prelude 剥离测量或 `ls cost` 成本模型——后续批。

> AI生成
