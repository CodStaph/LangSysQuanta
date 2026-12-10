# 档案 P-A · 宿主 ABI 调用（host-ABI 表试点）

> 上位：[`07-底座能力支撑路线计划.md`](../../07-底座能力支撑路线计划.md) §3.1（P-A 第四试点）、§3.5（host-ABI 表接缝）、§3.6（AI 适配线：extern 绑定可验证）；
> [`08-S0dprime-执行计划.md`](../../08-S0dprime-执行计划.md) §1 SD3（P-A 试点，§8 裁定 1 发码口径）。
> 对应决策：R2 产物承载（决策 25）；`REQ-013`（E-LS-ABI）。

## 目标

证明「模块经函数指针表调用宿主能力」的系统级语义在 L-Sys 侧可表达、可检查：

- 模块侧只见 `extern` 声明（abi 字符串＋签名），**不**触碰宿主实现；
- 调用点绑定（元数＋参数类型）静态可校验——`E-LS-ABI` 发码（宽义「FFI/ABI 界
  静态检查族」口径，08 §8 裁定 1 候选 A）；
- 解释器内建宿主表是底座版本化 host-ABI 表的同构前身（底座 M1 即预留接缝，
  07 §3.5 条 1）。

## 文件

| 文件 | 内容 |
|---|---|
| `accept.ls` | 试点正例：extern 声明＋经表调用（`host_puts` 日志＋`host_add` 计算，调用结果参与算术）——checker ACCEPT、解释器走通（差分 agree） |
| `reject.ls` | 试点负例：调用点绑定失配（`Str` 传进 `Int` 参数）——checker REJECT（`E-LS-ABI`），解释器运行期绑定镜像 trap（both-reject agree） |

## 检查器面（E-LS-ABI 站点）

| 站点 | 触发 | 码 |
|---|---|---|
| 声明面 | abi 字符串不在试点已知集 `{"C", "host"}` | `E-LS-ABI` |
| 声明面 | extern 名与本地 fn/static/const/他 extern 冲突 | `E-LS-ABI` |
| 调用面 | 元数不符 | `E-LS-ABI` |
| 调用面 | 参数类型统一失败 | `E-LS-ABI` |

布局稳定站点（泛型/布局跨 FFI 不稳）随 S1 bindgen 前置，本批不涉（08 §4）。

## 解释器面（宿主表）

内建表条目（试点面）：`host_puts(Str)`（宿主日志）、`host_add(Int, Int) -> Int`
（纯计算）。声明未获表条目者运行期 trap（宿主集成 bug 的诚实出口）。UB-15：
extern 隐式 nounwind——检查器不插入效果（调用面零效果面）。
