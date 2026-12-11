# 档案 P-E · 调度器（单线程协作式 round-robin）

> 上位：[`00 §10.1`](../../00-LangSysQuanta-设计初稿.md) 对照实现清单（调度器——S0″ 后续面试金石）；
> [`08-S0dprime-执行计划.md`](../../08-S0dprime-执行计划.md) §1 后续面（**任务号 SD9**）。
> 对应决策：安全子集可表达结论的第六面试金石（GS1 判决集五枚之外的后续面）。

## 目标

证明「调度器」的系统级语义在 L-Sys 侧可表达、可检查、可模拟：

- 任务表（每任务剩余量子数）＋就绪环（任务 id 队列——`Array[Int, 9]`＋
  head/tail 普通 Int 索引，单线程无需原子）＋主循环（`while done < 总量子`：
  出队 id → 按 id 派发一个量子 → 未完则回队）；
- 派发按 id 分支内联（v0 无闭包——任务体映射以 if/else 链表达；
  struct 按值入参会移动，量子体内联在持有调度器的主循环内）；
- 全程安全子集：零 unsafe、零裸指针——调度器面 unsafe-surface 种类 0。

## 文件

| 文件 | 内容 |
|---|---|
| `accept.ls` | 试点正例：三任务各 3 量子 round-robin——done==9（checker ACCEPT＋解释器差分 agree） |
| `reject.ls` | 试点负例：任务块按值派发后继续使用——`E-LS-MOVE` 移动语义拒 |

## 修复面（随试点落地，如实登记）

本试点暴露并修复了**解释器两处控制流缺口**（检查器面早已具备）：

1. **`while` 循环不执行**（SD9）：`while` 解析为块表达式（`BlockStmt{tail}`）
   但 `exec_block` 丢弃块尾、`Expr::While` 臂缺失——循环体静默不跑
   （返回 Unit）。修复：块尾求值（`BlockStmt` 与 `While` 体两处）＋
   `Expr::While` 臂（Bool/非零 Int 真值，与 `Expr::If` 同语义）；
2. **`if/else` 忽略 else 分支**（SD9）：`Expr::If` 臂只跑 then——
   else-if 链全落空（else 分支的任务体永不执行＝调度器派发静默
   丢任务）。修复：else 块求值（含块尾嵌套 if 链）。

两处均为「检查器有规则、解释器无执行」的 static-gap 家族在运行期的
对应物——差分零分歧门禁（agree 84→88）实证修复面。

## unsafe-surface 面结论

`python tools/unsafe-surface`：dossiers/scheduler 试点零 unsafe 层级
（试金石六连：slab/无锁队列/环形缓冲/中断/MMIO/调度器——全部零 unsafe，
安全子集可表达结论六连实证）。
