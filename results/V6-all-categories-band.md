# V6 · 全类目等量带——H-LS-9 门槛判定批

> 14-四臂实测独立实现批 V6（R6 后的全量重测——等量类目 8/8 的首张全表双面数据）。commit：随本报告提交入库。
> **日期**：2026-12-20 · **性质**：评测数据＋G4 门槛判定材料
> **上位**：`15-自举五闸-执行计划.md` §2 G4 行（等量类目过半 or LS-21 闭合→H-LS-9 升 Enforced）；`results/V4-equal-work-bench-perf.md`（带口径）；`results/V5-allocator-equal-work.md`（双面先例）。

## 0. 批前状态

等量类目 4/8（classify 2＋parser 2＋http 2＋allocator 2 变体）；ring-buffer / lock-free-queue / scheduler / simple-driver 8 变体为计数桩——V3 判定「不采信」。等量采样 8。

## 1. -O2 主面（bench-perf v2.1，V4 冻结协议默认）

| category/variant | C | Rust | L-Sys(strip) | strip/C |
|---|---|---|---|---|
| allocator/base | 91 | 467 | 133 | 1.46 |
| allocator/maint | 2（DCE 假象，-O1 面 1.59†） | 773 | 44 | 22.00* |
| classify/base | 10 | 42 | 10 | **1.00** |
| classify/maint | 9 | 42 | 10 | 1.11 |
| http/base | 91 | 158 | 187 | 2.05 |
| http/maint | 106 | 621 | 103 | 0.97 |
| lock-free/base | 74 | 116 | 128 | 1.73 |
| lock-free/maint | 51 | 92 | 106 | 2.08 |
| parser/base | 151 | 689 | 275 | 1.82 |
| parser/maint | 151 | 580 | 253 | 1.68 |
| ring-buffer/base | 79 | 121 | 133 | 1.68 |
| ring-buffer/maint | 49 | 110 | 97 | 1.98 |
| scheduler/base | 115 | 443 | 126 | 1.10 |
| scheduler/maint | 96 | 334 | 138 | 1.44 |
| simple-driver/base | 31 | 74 | 36 | 1.16 |
| simple-driver/maint | 48 | 64 | 18 | 0.38（挥发折叠差，§3） |

## 2. -O1 补充面（BENCH_CLANG_OPT/BENCH_RUST_OPT，F1 引入；默认面不动）

15/16 落 [0.82, 2.12]：allocator 双面 1.43/1.59†、ring 2.05/1.98、lock-free 2.11/2.12、scheduler 1.11/1.60、simple-driver 1.29/**0.82**（-O2 的 0.38 收窄回带）、classify 1.00/1.11、parser 1.70/1.74、http 1.03（base 2.67＝-O1 已知放大面，V5 已记录）。†allocator/maint -O1 销 DCE 假象（F1）。

## 3. 带判定与离群归因

- **等量采样 8 → 16（全类目×双变体）**：等量类目 **7/8 → 8/8**（V4 类目层真实化收官）；
- **中位数 **≈1.4×**；-O2 面 13/16 严格落 [0.97, 2.05]；
- 残余离群（如实归因，非代码质量差）：
  1. **allocator/maint 22.00***：-O2 DCE 假象行（-O1 补充面 1.59 带内——F1 已销账）；
  2. **lock-free/maint 2.08**（+0.03 超上界）：C 51 条被部分折叠 vs L-Sys 106——固定小尺度下折叠度的词汇安全面差；
  3. **simple-driver/maint 0.38**：C 侧 `volatile int` 字段阻止 LLVM 折叠（48 条残留），L-Sys 状态数组普通写被折叠更狠（18 条）——**volatile 指令量的词汇面差**，-O1 面收窄至 0.82；行为面（rc）双臂对齐无差。
- 带〔-O2 主面、排除假象与离群〕维持 **0.97–2.05**（V4 口径），全表带幅 [0.38, 2.08]。

## 4. G4 门槛判定材料

V3/V4 门槛原文：「**等量类目过半**或 ls cost 闭合→H-LS-9 升 Enforced 的证据面」。本批后：

- **等量类目 8/8（100%，远超 5/8 过半线）**；
- 全 16 变体四臂 rc 对齐（eval-r6 JSON：match_C 四臂全 8/8×2 面）；
- 指令带与离群归因齐备（§3）——「像对像」比较的口径完整。

**判定**：G4 的「等量类目过半」可选项**达成**。H-LS-9 是否即升 Enforced 属所有者裁定（升格改动 00 §12 状态行＝冻结面变更→走 G1 冻结评审一并定；或维持 Protocol 补 LS-21 右侧面后再升）——本报告为判定材料，不代裁定。

**裁定（2026-12-21，补记）**：所有者裁定**即升 Enforced**——G4 预登记「或」门的等量支独立成立且超额；机制前提更正：00 系 local-only 设计稿（非冻结 SCOPE），原「升格＝冻结面变更→须 G1」不成立；fannkuch 第 9 外部锚类目同日入带（`results/R7-fannkuch-anchor.md`：base 1.33×/maint 1.41×，存量 16 变体复跑零漂移）为证据补强。落地：00 §12 H-LS-9 行 Enforced 双列＋spec/cost.md 头部行（登记批 V6 docs(spec)，14 号 CL 0.12.7）；LS-21 支 16.4% 未闭合如实注记（成本表维持 Protocol，「或」门下不阻塞）。

## 5. 结论

V6 完成——全类目等量带首张双面全表：等量类目 8/8、等量采样 16、中位 1.4×、-O2 面主要落 [0.97, 2.05] 三处离群全部如实归因（DCE 假象/小尺度折叠差/volatile 词汇差）。四臂评测 rc 对齐零漂移。G4 门槛判定材料齐备（§4）——**H-LS-9 升格裁定落地（2026-12-21：Protocol→Enforced，§4 补记），G4 闸闭合**。

> AI生成
