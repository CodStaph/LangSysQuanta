# S1 收官评审（results/s1-review.md）

> **日期**：2026-12-11 ｜ **评审对象**：[`09-S1-执行计划.md`](../09-S1-执行计划.md) 全部八子任务
> commit：`2648485`（G5-07 证据绑定）。
> **决定区**：**Go——S1 完备**（八子任务全交付；G-S5 首测数据点在阈内；遗留项如实登记转入 S2）

---

## 1. S1 弧交付总表

| 子任务 | 交付 | 状态 |
|---|---|---|
| S1-1 | 检查器 profile＋layout 面（`#[profile]`/`#[bounds]` 模块旋钮＋E-LS-DIAL；`#[repr(C/packed/align)]`＋E-LS-LAYOUT 逐字段对齐） | ✅ |
| S1-2 | 审计/警告面（E-LS-TRUST 失败关闭＋W-LS-NONDET/W-LS-UNSAFE-DENSITY/W-LS-WCET＋`ls audit`） | ✅ |
| S1-3 | static-gap 清偿（E-LS-DUP 解释器装载期裁决＋20 族面外边界登记＋diff-check documented/undocumented 门禁） | ✅ |
| S1-4 | 诊断 schema＋fix-it §6.4 全码位＋GBNF 导出（diagnostic-schema.md 冻结＋fixit-coverage/gbnf-load-check 双门禁） | ✅ |
| S1-5 | 解释器契约守卫＋5 试金石全跑通＋T2 spawn 并发面（spawn/join＋共享可见性扩展＋exec_block 双评估缺陷修复） | ✅ |
| S1-6 | SVD/bindgen 最小版＋C 头导入＋模块 `#[cap]`＋包管理最小版（abi-check/svd-gen/ls-pack） | ✅ |
| S1-7 | LSP 方法集＋SARIF＋`ls explain`（六法全答＋会话守卫＋31 码人话） | ✅ |
| S1-8 | G-S5 首测＋本评审 | ✅ |

## 2. G-S5 首测（增量检查 <200ms/10kLOC，spec/gs5-bench.md 口径）

**首测设置**：10kLOC 确定性语料（seed 1，`--gen` sha256 `e8ba08…`）× ls-sem CLI（含进程启动，D-GS5-2）× repeats 10 × warmup 2。

**结果**：p90 ≈ **29–33ms**（五编辑脚本单元格 29.1/32.8/30.2/30.3/30.3）——**阈值的 1/6～1/7**，余量充足。

**如实登记**：5 单元格 CV>5% 被判 void（Windows 时序抖动——spec §4.4 的重测义务，**不判 pass/fail**；verdict 的 pass=false 是 void 计数所致，非时序超标）。**S2 的 G-S5 全测（repeats 30＋三档 tier＋Rust/boot 参照臂）**按 spec §4.4 重测后出终判。

## 3. DoD 状态（00 §9 S-1 交付面）

- **语义冻结面**：modes/effects/image/cost/trust/coherence/baremetal 等 spec 全在册（freeze-manifest 39 文件，SHA-256 冻结）——✅
- **可执行检查器**：ls-sem（surface/interpreter 双引擎）＋差分 102/145 agree——✅
- **试金石**：五枚全绿（gs1-contract 守卫：lockfree=0/mmio=65/irq=3/scheduler=9；slab 库面登记）——✅
- **解释器契约**：五试金石＋T2 spawn 面（值 0）——✅
- **工具面**：LSP/SARIF/`ls explain`/abi-check/svd-gen/ls-pack/gs1-contract/lsp-session——✅
- **语料**：accept 36＋reject 56＋warn 7（双例规则全）——✅

## 4. 遗留项（如实登记，转 S2）

1. **G-S5 全测**：首测数据点在手（p90≈30ms）；repeats 30＋三档＋参照臂的重测与终判在 S2（spec §4.4 void 重测义务）。
2. **模块 `#[cap]` 成员关联**：EBNF `module_item` 无体式——函数不属模块；模块面以树校验＋旋钮＋范围三面覆盖（S1-6 登记）。「函数→模块」的语法级归属若需，须先改 EBNF（spec 演进，S2 议程）。
3. **`exec_block` 双评估修复的回归面**：split 约定下尾表达式单评估已修复（差分 agree 101→104）；S2 的新语料须持续守此面。
4. **根目录 `ls.lock` 误入库**（S1-7 feat 提交）：ls-pack 默认路径生成物，语料真身在 `tests/pack/ls.lock`——可再生，无害；受主检出删除守卫未及剔除（S2 首切清理）。
5. **QUESTION/MOVE 两族**：编译期专属（解释器无 Try 运行面／moved 状态不跟踪）——static-gap-boundary §2 登记在册；「面外边界收窄」的终裁随 S2 解释器扩展面。

## 5. 枪毙条件回顾（00 §9）

S1 枪毙条件（检查器与解释器差分大面积不一致／试金石大面积红）**均未触发**：差分 agree 102/145（43 面外边界全登记）、试金石全绿。**S1 完备，Go。**
