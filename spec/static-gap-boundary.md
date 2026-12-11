# spec/static-gap-boundary.md · 面外边界登记（S1-3）

> **状态**：`active`（S1-3 建立——差分 static-gap 的「面外边界」登记册）。
> **上位**：[`00 §9`](../00-LangSysQuanta-设计初稿.md)（DoD 差分一致口径）、
> [`09-S1-执行计划.md`](../09-S1-执行计划.md) §2 S1-3（static-gap 清偿）。
> **相关**：`tools/diff-check`（读本文件做 documented/undocumented 分流）。

## 0. 为什么有这份登记

差分（`ls-sem diff` / `tools/diff-check`）比较检查器与解释器两引擎。检查器有
一批**编译期专属**诊断族——解释器（运行期、动态类型、无类型表）按设计没有
对应规则。这些文件在差分里落 `agree=no, checker=reject`（static-gap）。

S1-3 的清偿口径（09 §2）：**能裁决的解释器裁决（运行面逐族），不能的正式
登记面外边界**。本文件是登记册：`diff-check` 读它，把 static-gap 分流为
**documented**（本文件登记的编译期专属族）与 **undocumented**（未登记——
门禁失败项）。S1-3 起 static-gap 必须全部 documented。

## 1. 已裁决（解释器运行面，static-gap 已消）

| 族 | 运行面裁决 | 批次 |
|---|---|---|
| `E-LS-DUP` | 重复函数定义：解释器装载期检测同名重复并 trap（链接器会拒——解释器不静默取末定义） | S1-3 |

## 2. 面外边界登记（编译期专属——解释器按设计无对应规则）

| 族 | 理由（为何运行期不可裁/不裁） | 批次 |
|---|---|---|
| `E-LS-TYPE` | 类型检查（参数/注解/结构体字段/泛型实参 mismatch）——编译期专属；解释器动态类型，运行期无类型表 | S0″ 起 |
| `E-LS-EFFECT` | 效果多态（效果调用/效果声明纪律）——编译期效果纪律 | S0″ 起 |
| `E-LS-REGION` | 区域检查（shadow/break 纪律）——编译期区域系统 | S0″ 起 |
| `E-LS-REGION-ESCAPE` | 区域逃逸（引用入更长存活字段）——编译期区域系统（A5/R8 静态面） | S0″ 起 |
| `E-LS-TRAIT` | trait 解析（bound/impl 查找）——编译期 trait 表 | S0″ 起 |
| `E-LS-COMPTIME` | comptime 求值（非 const 表达式）——编译期 comptime  evaluator | S0″ 起 |
| `E-LS-MODE` | profile 模式（literal ref 等模式专属拒）——编译期 profile 判定 | S0″ 起 |
| `E-LS-ABI` | ABI 规范（未知/不匹配 ABI）——编译期/链接期 | S0″ 起 |
| `E-LS-ATTR` | 属性校验（未知属性）——编译期属性表 | S0″ 起 |
| `E-LS-CAP` | 能力检查（空 MMIO range 等）——编译期能力表 | S1-1 起 |
| `E-LS-CAPCTX` | 能力上下文（forbid＋cap 冲突）——编译期 | S1-1 起 |
| `E-LS-DIAL` | dial 界（bounds-loosen）——编译期界表 | S0″ 起 |
| `E-LS-ERROR-SIZE` | 枚举变体预算（>64）——编译期布局 | S1-1 起 |
| `E-LS-IRQ` | ISR 声明纪律（无 eff 的 isr）——编译期 | S0″ 起 |
| `E-LS-LAYOUT` | repr/layout（冻结词表外参数）——编译期布局 | S1-1 起 |
| `E-LS-QUESTION` | `?` 传播上下文（Result/Option 限定）——编译期值类型表；解释器无 Try 运行面 | S1-3 起 |
| `E-LS-MOVE` | 使用已 move 的值——编译期 move 跟踪；解释器动态语义不跟踪 moved 状态（运行面按值可用） | S1-3 起 |
| `E-LS-UNBOUND` | 未绑定名称（区域作用域逃逸类）——编译期区域/作用域纪律 | S1-3 登记 |
| `E-LS-RACE` | mode 纪律（共享 plain access 需原子/Guard）——编译期模式检查；解释器仅对原子 RMW 借用冲突有运行面（plain read 无运行面） | S1-5 起 |
| `E-LS-TRUST` | trusted.lock 失败关闭——信任验证按设计编译期（哈希校验无运行面对应；diff 面已接查找序，正例 agree、陈旧锁 static-gap＝documented） | S1-2 起 |
| `E-LS-INIT` | 初始化前使用（definite-initialization 分析）——编译期专属；解释器运行时按值可用性惰性求值，无 init 表 | S0″ 起 |

## 3. 维护规则

1. 新诊断族发码时：若解释器可裁决 ⇒ 运行面裁决（static-gap 直接消）；
   若编译期专属 ⇒ **同批登记本文件**（否则 `diff-check` 报 undocumented
   static-gap 失败）；
2. 编译期专属族的裁决路径：要么解释器运行面裁决（§1），要么保持
   §2 登记（解释器契约守卫 `tools/gs1-contract` 覆盖试金石面无该族
   则不触发迁移）；
3. `diff-check` 的门禁口径：static-gap 全部 documented（含 §1 已裁决
   族的残余空集）⇒ PASS；任何 undocumented ⇒ FAIL。

## 4. 变更记录

| 日期 | 变更 |
|---|---|

| 2026-12-11 | S1-5：`E-LS-RACE` 入 §2 登记（共享 spawn 扩展的纪律面试金石揭出——plain read 无运行面；原子的借用冲突运行面属另一子例）
| 2026-12-11 | S1-5 澄清：QUESTION/MOVE 两族的「随 S1-5 迁裁决面」前提不成立——S1-5 的解释器契约守卫（gs1-contract）覆盖试金石面无该两族；两族保持 §2 登记（编译期专属） |
| 2026-12-11 | S1-3 建立：§1 裁决 E-LS-DUP（解释器装载期 trap）；§2 登记 20 个编译期专属族（＋E-LS-INIT——diff 门禁首轮揭出，随批补登记）（TYPE/EFFECT/REGION/REGION-ESCAPE/TRAIT/COMPTIME/MODE/ABI/ATTR/CAP/CAPCTX/DIAL/ERROR-SIZE/IRQ/LAYOUT＋登记 QUESTION/MOVE/UNBOUND/TRUST）；diff-check documented/undocumented 分流门禁；differential_report 接 trusted.lock 查找序（trust 正例 diff agree） |
