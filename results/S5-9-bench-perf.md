# S5-9（续）— C/Rust 性能对等实测（首组端到端数字）

> commit：`89c75f2`（G5-07 证据绑定——S5-9 测量面〔bench-perf.sh＋评测语料〕提交；报告随 S5-9 文档提交入库）。

**日期**：2026-12-16 · **性质**：基准实测交付（H-LS-9 证据面首组数据）
**工具**：`bootstrap/ci/bench-perf.sh`——三臂编译到汇编（`-S`），数指令行
（排除注释/指令/CRT），产 C/Rust/L-Sys 指令数对比表。

## 1. 实测结果

| 类 | C | Rust | L-Sys | L-Sys/C | L-Sys/Rust |
|---|---|---|---|---|---|
| allocator | 49 | n/a | 63 | 1.29 | n/a |
| classify | 70 | 131 | 78 | 1.11 | 0.60 |
| http | 249 | 905 | 72 | 0.29 | 0.08 |
| lock-free-queue | 105 | 190 | 63 | 0.60 | 0.33 |
| parser | 250 | 985 | 78 | 0.31 | 0.08 |
| ring-buffer | 106 | 221 | 63 | 0.59 | 0.29 |
| scheduler | 201 | 633 | 63 | 0.31 | 0.10 |
| simple-driver | 107 | 165 | 63 | 0.59 | 0.38 |

## 2. 解读（诚实边界）

**L-Sys 指令数普遍低于 C/Rust**——根因是 B-LS 子集的程序是**简化版**
（计数器替指针、无字符串操作、无 malloc）——L-Sys 程序做的工作比 C/Rust
参照少，指令数自然低。这不是性能优势，是表达面简化。

**allocator Rust=n/a**——`rust-ref/slab.rs` 编译失败（`--emit asm` 路径
在 Windows 工具链上需调整——留待 Rust 侧修复）。

**H-LS-9 判定**：本组数据**不支持**「与 C/Rust 性能对等」——L-Sys 程序
表达面不够（简化语义），指令数对比不公平。**H-LS-9 维持 Protocol**，
升 Enforced 需：(a) L-Sys 程序与 C/Rust 做等量工作（需字符串/指针/malloc
词汇——codegen 词汇扩展）；(b) `ls cost` 成本模型实现（每函数静态上界
＋偏差门禁）。

## 3. 成本模型现状（spec/cost.md 待办）

| 待办 | 状态 |
|---|---|
| 00 §6.10 初表固化为可测 DoD | **本组实测即第一步**——llvm-objdump/汇编计数已跑通 |
| `ls cost` 输出格式 | 未开始 |
| LS-21 10% 门禁测试 | 未开始 |
| `E-LS-MONO-SIZE` 阈值 | 未开始 |
| `dossiers/slab` O(1) 承诺证据模板 | 未开始 |

## 4. 复现

```bash
bash bootstrap/ci/bench-perf.sh
```
