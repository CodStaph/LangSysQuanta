# spec/eval-protocol.md · 四臂评测协议（冻结）

> **上位**：[`00`](../00-LangSysQuanta-设计初稿.md) §10.1（系统基准集与 Rust 对照实现要求）、
> [`12-S4-执行计划.md`](../12-S4-执行计划.md) S4-7（四臂评测＋评测协议冻结）、
> [`results/S4-5-benchmark-composition.md`](../results/S4-5-benchmark-composition.md)
> （构成表——阈值冻结依赖）、[`spec/gs1-bench.md`](gs1-bench.md)（三层证据链＋
> unsafe 原语种类口径 D-GS1-2）。
> **工具**：[`tools/eval-run`](../tools/eval-run)（四臂 runner）；
> [`tools/unsafe-surface`](../tools/unsafe-surface)（L-Sys 臂 unsafe 度量）；
> [`tools/fixit-pipeline`](../tools/fixit-pipeline)（可修率度量，S4-6）。
> **状态**：`冻结（2026-12-14，S4-7；阈值随构成表冻结）`。修订走本文档
> Change Log（只增不减）。

---

## 1. 四臂（同任务四实现）

| 臂 | 供给 | 角色 |
|---|---|---|
| **C** | `tests/bench/<cat>/base/c-ref/` | y 轴基线（DoD 2 的 0.7× 对照面） |
| **Rust** | `tests/bench/<cat>/base/rust-ref/` | y 轴基线（安全语言对照——G-S2 的 `LS-07` 判词轴） |
| **L-Sys** | 模型生成的 L-Sys 程序（评测 harness 供给） | 安全子集表达（x 轴安全极） |
| **LLM-direct** | 模型直生成程序（C/Rust，无 L-Sys——评测 harness 供给） | 「无语言底座 LLM 直写」基线 |

## 2. 轴

- **y（质量）**：行为正确性（对镜像的断言）＋ unsafe 面（L-Sys 臂：
  unsafe-surface **种类数**；C/Rust 臂：参照基线，按类目登记）；
- **x（构成）**：安全（L-Sys 安全子集 vs C/Rust 的 unsafe 基线）×
  维护（base 任务 vs 维护变体——S4-5 的 ≥50% 构成）。

## 3. 度量

| 度量 | 口径 | 工具 |
|---|---|---|
| correctness | 臂行为＝镜像断言（exit 0＋断言值） | runner（编译＋运行） |
| unsafe | L-Sys 臂：unsafe-surface 种类数（目标 0——G-S2）；C/Rust：参照基线登记 | `tools/unsafe-surface --file` |
| maintenance delta | 维护变体的加特性面工作（双镜像） | runner |
| repairability | 臂诊断的机器适用 fix-it 率（S4-6 管线） | `tools/fixit-pipeline` |

## 4. 阈值（冻结——S4-5 构成表依赖）

| 阈值 | 值 | 来源 |
|---|---|---|
| 构成 | 维护占比 ≥ 50% | S4-5 构成表（7/14） |
| L-Sys unsafe | 0 种类（安全子集目标） | G-S2（gs1-bench §2 D-GS1-2 口径） |
| correctness | 1.0（行为对镜像） | 本协议冻结 |
| maintenance | delta 可测（变体特性工作） | 本协议冻结 |

## 5. runner 契约（`tools/eval-run`）

- 一个类目：四臂；C/Rust 臂**现在可跑**（编译＋运行＋断言）；
- L-Sys/LLM 臂：评测 harness 供给路径——**缺席＝文档化**（非静默跳过）；
- 报告：每臂度量＋对阈值的 verdict。

## Change Log

| 版本 | 日期 | 内容 |
|---|---|---|
| 1.0.0 | 2026-12-14 | 首次冻结：四臂（C/Rust 参照基线＋L-Sys 安全子集＋LLM-direct 直写基线）；y 轴（正确性＋unsafe）×x 轴（安全×维护）双轴；度量四则（correctness/unsafe/maintenance delta/repairability）；阈值四则（构成≥50%〔S4-5 表〕／L-Sys unsafe=0〔G-S2〕／correctness=1.0／maintenance delta 可测）；runner 契约（C/Rust 可跑、L-Sys/LLM 供给缺席文档化）；任务号 S4-7（12 计划） |
