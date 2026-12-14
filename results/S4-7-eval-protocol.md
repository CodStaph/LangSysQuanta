# S4-7 · 四臂评测＋评测协议

> commit：`5c08524`（G5-07 证据绑定——报告随 S4-7 文档提交入库）。

> 12-S4-7。四臂评测协议冻结（阈值冻结——S4-5 构成表依赖）＋四臂 runner。
> 依赖：S4-5（基准集语料）／S4-6（修复管线——repairability 度量）。

## 一、交付

### 1. 评测协议冻结（`spec/eval-protocol.md`，SCOPE 39→40）

| 面 | 冻结内容 |
|---|---|
| 四臂 | C（`base/c-ref`——y 轴基线）／Rust（`base/rust-ref`）／**L-Sys**（模型生成——安全子集表达）／**LLM-direct**（模型直生成 C/Rust——无语言底座基线） |
| 双轴 | y（质量：correctness＋unsafe）× x（安全：L-Sys vs unsafe 基线；维护：base vs 维护变体） |
| 四度量 | correctness（行为对镜像）／unsafe（L-Sys：unsafe-surface **种类数**；C/Rust：参照基线）／maintenance delta／repairability（S4-6 管线） |
| 四阈值 | 构成 ≥50%（S4-5 构成表）／L-Sys unsafe＝**0 种类**（G-S2）／correctness＝1.0／maintenance delta 可测 |

### 2. 四臂 runner（`tools/eval-run`）

- 一个类目四臂：C/Rust 臂**现在可跑**（编译＋运行＋镜像断言——临时目录编译，
  语料零污染）；L-Sys/LLM 臂评测 harness 供给（`--ls PATH --direct PATH`），
  **缺席＝文档化**（非静默跳过）；
- selftest（parser 类目）：C/Rust 臂全过（rc 0）＋供给臂缺席文档化。

### 3. 门禁（`tools/eval-corpus`，check-docs 二十门）

| 面 | 机器核验 |
|---|---|
| 协议结构 | spec 存在＋四臂定义＋四度量＋阈值冻结（50%/0 种类/1.0） |
| runner | eval-run selftest PASS（C/Rust 臂可跑＋缺席文档化） |

## 二、随行修复（评测中暴露——镜像的诚实面）

- **parser 镜像引号转义 off-by-one ×2**（C/Rust maintenance）：`""` 转义后
  读取提前终止（字段少一个引号）——修复为转义后继续读取至真闭合引号；
- **Rust base 断言反转**：空字段断言 `is_empty()` 未取反（恒真 exit）——
  修复为 `!is_empty()`。

三镜像（C base／C maintenance／Rust base／Rust maintenance）编译＋运行
全过（rc 0）——y 轴基线的行为面对齐。

## 三、验证（同批）

| 面 | 结果 |
|---|---|
| eval-corpus | PASS（协议结构＋runner） |
| eval-run selftest | PASS（parser 类 C/Rust 臂全过） |
| check-docs.sh（20 门） | 全绿（eval-corpus 接入） |
| conformance-run | SUMMARY PASS（回归） |
| freeze-manifest | 40 文件（SCOPE 39→40——eval-protocol.md 入册） |

## 四、遗留

- **L-Sys/LLM 臂的实测**：评测 harness 供给模型生成程序——本协议冻结
  供给契约（路径/缺席文档化），实测随四臂评测批（模型侧）；
- **unsafe 度量对 C/Rust 臂**：参照基线按类目登记（gs1 的 slab 参照
  unsafe 种类 3——C 臂的 unsafe 是 y 轴基线的已知值，非 0——L-Sys 臂
  的 0 才是安全子集的判词）；
- **repairability 度量**：S4-6 管线对臂诊断的机器适用率（fixit-rate 的
  0.238 面——解析词汇扩展是后续批）。

RESULT=PASS
