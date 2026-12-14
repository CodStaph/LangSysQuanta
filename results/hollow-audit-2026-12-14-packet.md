# hollow-audit packet · 2026-12-14（窗口 5d94644..HEAD，9 个 code 轨提交）

commit：b185db83e4be9c54a2eaeb2d8a6c69ae35c4de58（packet 生成时 HEAD）

> F2 批审材料（tools/hollow-audit 生成；判定 warn 级、人工仲裁；
> 仲裁结论写入 `results/hollow-audit-2026-12-14.md`，抽检比例 ≥ 1/3。）

## b185db8 S4-11 fix(gate): wire bilingual-check as check-docs gate 24 + glossary SCOPE
- Task-Id: `S4-11` | Spec-Ref: 12-S4-执行计划 2 (S4-11 row)
- 变更面：impl 0 / corpus 0 / docs 3

## 4971b6b S4-11 feat(docs): the bilingual terminology glossary + consistency gate
- Task-Id: `S4-11` | Spec-Ref: 12-S4-执行计划 2 (S4-11 row), AGENTS.md (the bilingual convention)
- 变更面：impl 0 / corpus 0 / docs 2
- 被引小节原文 `AGENTS.md`：
  ```
  (锚点小节未定位，文件头 20 行)
  # AGENTS.md · LangSysQuanta AI 协作行为约束
  
  > Layer 1 承载物（SDD-Plus §3.3 / §7）：本文件是 AI 编码会话的**唯一行为约束源**。
  
  | 版本 | v1.6 |
  |---|---|
  | 生效日期 | 2026-11-28 |
  | 修订权限 | 仓库所有者；修订走评审留痕（SDD-Plus §11.3） |
  | 上位 | [`SDD-Plus开发规范.md`](../SDD-Plus开发规范.md) §3.3（五章结构强制） |
  
  ---
  
  ## 1. 版本信息
  
  | 项 | 值 |
  |---|---|
  | 版本 | v1.6（v1.0 随 P0；v1.1 随 P1；v1.2 随 P2 补全门禁面；v1.3 随 G4-07 断言落地；v1.4 随 TM-0 双例门接入；v1.5 随锚点门落地；v1.6 随 A–F 补洞轮落地） |
  | 生效 | 2026-11-28 |
  | 修订权限 | 仓库所有者；每次修订追加文末 Change Log（只增不减） |
  | 冲突基准 | SDD-Plus 开发规范（方法论层）；本文件为其在本仓库的执行实例 |
  ```

## 31e0a85 S4-10 fix(gate): wire unsafe-audit as check-docs gate 23 + corpus tuple
- Task-Id: `S4-10` | Spec-Ref: 12-S4-执行计划 2 (S4-10 row)
- 变更面：impl 0 / corpus 0 / docs 3

## 383ac5e S4-10 feat(audit): the unsafe audit tool - G-S2 verdict toolchain
- Task-Id: `S4-10` | Spec-Ref: 12-S4-执行计划 2 (S4-10 row), spec/gs1-bench.md (G-S2)
- 变更面：impl 0 / corpus 0 / docs 2
- 被引小节原文 `spec/gs1-bench.md`：
  ```
  (锚点小节未定位，文件头 20 行)
  # spec/gs1-bench.md · G-S1/S2 安全子集验证协议（三层证据链）
  
  > **上位**：[`00`](../00-LangSysQuanta-设计初稿.md) §1.1（G-S1 负例套件全拒 / G-S2 五试金石 ≥3）、
  > 00 §8.1（15 条 UB 清单——唯一权威 oracle）、00 §8.2（`Safe(P)` 闭包定义，D24）、
  > 00 §8.3（unsafe 审计：CI 统计**原语种类**）、00 §9（S0′/S0″/S1/S2 试金石交付线）、
  > 00 §10.1（系统基准集与 Rust 对照实现要求）、00 §12（`LS-01/LS-04/LS-07/LS-15/LS-16`）；
  > [`spec/ub.md`](../spec/ub.md)（15 条清单展开）、[`spec/test-matrix.md`](../spec/test-matrix.md)（双例规则，TM-0）。
  > **工具**：[`tools/unsafe-surface`](../tools/unsafe-surface)（类目计数器）；
  > [`tools/corpus-coverage`](../tools/corpus-coverage)（UB 矩阵断言，第二张表）。
  > **状态**：`冻结（裁定点，2026-11-28；四项裁定见 §2）`。修订走本文档 Change Log（只增不减）。
  
  ---
  
  ## 1. 问题定义：三层证据链
  
  「安全子集无 UB」不是一条测试，是**三面墙同时闭合**的正确性论证：
  
  ```
  L1 静态墙    UB 触发形态进不了安全子集
               （检查器拒绝；负例套件全拒，00 §1.1 G-S1 判据）
  ```
  ```

## c843f86 S4-9 fix(gate): wire build-system as check-docs gate 22 + CI corpus tuple
- Task-Id: `S4-9` | Spec-Ref: 12-S4-执行计划 2 (S4-9 row)
- 变更面：impl 0 / corpus 0 / docs 4

## 30f09be S4-9 feat(build): the build system - zig build spec + CI matrix + fuzz harness
- Task-Id: `S4-9` | Spec-Ref: 12-S4-执行计划 2 (S4-9 row), 00 S10.1 (build + CI)
- 变更面：impl 0 / corpus 0 / docs 4

## 7abf570 S4-8 fix(gate): regenerate freeze-manifest after red-timing corpus tuple
- Task-Id: `S4-8` | Spec-Ref: 12-S4-执行计划 2 (S4-8 row)
- 变更面：impl 0 / corpus 0 / docs 1

## e0f150b S4-8 fix(gate): classify tests/semgen as the generalization corpus (red-timing)
- Task-Id: `S4-8` | Spec-Ref: 12-S4-执行计划 2 (S4-8 row)
- 变更面：impl 0 / corpus 0 / docs 1

## d445903 S4-8 fix(gate): wire semgen-corpus as check-docs gate 21
- Task-Id: `S4-8` | Spec-Ref: 12-S4-执行计划 2 (S4-8 row)
- 变更面：impl 0 / corpus 0 / docs 3

## 批审提示词（LLM 执行，warn 级）

对上述每个 code 轨提交，对照其 Spec-Ref 引用的规范小节原文与提交内容，判定：

- **covered**：变更实现的行为被所引小节条款完整覆盖；
- **partial**：小节覆盖部分行为，其余行为由其他条款/文档覆盖（列出）；
- **hollow**：引用与变更内容基本无关（空洞引用——挂可判定性缺陷）。

输出格式（每提交一行 + 一句话依据）：`<hash> covered|partial|hollow :: <依据>`

纪律（SDD-Plus §2.2/§2.4）：判定结果仅入 `results/hollow-audit-<date>.md`
存档与 G5-08 抽检，不作为任何 block 门依据；LLM 误判由人工抽样复核，
抽检比例 ≥ 1/3。

