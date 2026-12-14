# spec/bilingual-glossary.md · 关键术语中英对照表（冻结）

> **上位**：[`12-S4-执行计划.md`](../12-S4-执行计划.md) S4-11（文档翻译）、
> [`AGENTS.md`](../AGENTS.md)（双语交付约定）。
> **工具**：[`tools/bilingual-check`](../tools/bilingual-check)（术语一致性门禁）。
> **状态**：`冻结（2026-12-14，S4-11）`。修订走本文档 Change Log。

spec 文档的中文正文与工具脚本的英文注释之间的术语一致性面：中文正文用下表译名，
英文注释用左列原文。诊断码（`E-LS-*`）与效果名（`Send`/`Recv` 等）为语言面常量——
不译。

| 中文（spec 正文） | 英文（工具注释） | 备注 |
|---|---|---|
| L-Sys | L-Sys | 语言名，不译 |
| L-Sys₀ | L-Sys₀ | 核心语言，不译 |
| 静态单赋值 | SSA | 中间表示 |
| 单态化 | monomorphization | 泛型实例化 |
| 效果系统 | effect system | Send/Recv/Alloc |
| 能力 | capability (cap) | 类型能力标记 |
| 受信函数 | trusted function | unsafe 原语封装 |
| 不透明类型 | opaque type | 能力实现的类型面 |
| 区域约束 | region constraint | 区域注解约束 |
| 词汇表 | arena | 内存区域（词表区） |
| 诊断 | diagnostic | `E-LS-*`/`W-LS-*` |
| 机器适用补丁 | machine-applicable fix-it | structured 补丁 |
| 契约 | contract | requires/E-ensures |
| 演算 | elaboration | 类型演算阶段 |
| 语义层 | semantic layer | 解释器＋codegen |
| 宿主运行时 | hosted runtime | S4-2 的 linux 面 |
| 部署目标 | deployment target | Linux ELF |
| 开发宿主 | dev host | Windows 开发机 |
| 评测协议 | eval protocol | 四臂评测 |
| 基准集 | benchmark corpus | 同任务四实现 |
| 安全子集 | safe subset | unsafe=0 目标 |
| 修复闭环 | repair loop | 生成→修复→重检 |
| 冻结 | frozen | 规范面（Change Log 只增） |
| 门禁 | gate | 机器检查面 |
| 语料 | corpus | 正/负例源 |
| 判词 | verdict | accept/reject/warn |
| 审计 | audit | unsafe 审计工具 |
| 判词工具链 | verdict toolchain | unsafe-audit |
| 变更记录 | changelog | 版本注记 |
| 执行计划 | execution plan | S1..S4 计划 |
| 设计初稿 | design draft | 00 文档 |

## Change Log

| 版本 | 日期 | 内容 |
|---|---|---|
| 1.0.0 | 2026-12-14 | 首次冻结：29 条核心术语中英对照（语言名/诊断码/效果为常量不译）；任务号 S4-11（12 计划） |
