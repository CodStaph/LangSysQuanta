# S5-11 — 自举 readiness 评估（ADR-28 六条）

> commit：`127f7ea`（G5-07 证据绑定——评估报告随 S5-9 文档提交入库；六条证据绑定的实现交付见各条引用）。

**日期**：2026-12-16 · **性质**：评估报告（不实施自举——ADR-28 决定 2：S5 后按 readiness
评估；自举不是质量指标，不以「用自己写」替代 soundness 证据）· **上位**：ADR-28、
`05-Bootstrap-实施计划.md`、`H-LS-8`（B-LS 级已达成）。

## 0. 评估口径

ADR-28 六条 readiness：**语义冻结 / hosted stdlib / 编译器架构稳定 / 可复现
stage0/DDC / 性能可接受 / 独立 oracle**。每条按「达成 / 部分达成 / 未达成」三档，
证据绑定到具体交付物（报告/工具/CI 面）。

## 1. 六条评估

### 1.1 语义冻结 —— **未达成（候选态）**

- `spec/freeze-manifest.md` 状态 = `候选`（W0）——L1 规范冻结候选的内容指纹已生成
  （`tools/freeze-hash --write` 接入 check-docs 与 CI），但**冻结评审未走**：
  规则改动必须重新生成指纹并评审，`候选` ≠ 冻结。
- **证据边界**：S5 的语义面交付（region 核 S5-5、初始化核 S5-6、PCC 片段 S5-7）
  均以 `spec/` 纸面条款为输入——纸面语义仍在演进（`spec/semantics.md` 持续修订），
  冻结评审是完整自举的第一道闸。
- **路径**：冻结评审（`freeze-manifest.md` 候选 → 冻结）＋ S5 剩余语义面收口后复评。

### 1.2 hosted stdlib —— **部分达成（运行时面在，profile 未完整）**

- **已达成**：hosted 运行时面（S4-2：`CodegenTarget::HostedLinux`＋libc shim——
  malloc/free/abort＋四原语 file/mmap/time/threads，静态链接优先）；
- **未达成**：完整 hosted profile（stdlib 全量——语言侧 stdlib 内容未定义；
  ADR-28 背景明言「缺 hosted profile、stdlib」）；`bootstrap/` 的 B-LS 子集
  （stage1 自编译、`stage2 == stage3` 固定点）已达成（M1d-2），但完整 L-Sys
  profile（泛型/trait/struct 全量 codegen）未达成——S5-9 的 codegen 词汇扩展
  属独立实现批，不排 S5 工期。
- **证据边界**：hosted 运行时 ≠ hosted profile；B-LS 子集自举 ≠ 完整自举。

### 1.3 编译器架构稳定 —— **部分达成（B-LS 稳定，全量未达）**

- **已达成**：B-LS 链稳定（`stage2 == stage3` CI 实测，run 39081629717，
  sha256 `ac6d1344…a1de`——`H-LS-8` Enforced）；编译器策略定案（ADR-29：Rust
  参考＋C seed/B-LS 无依赖链；两条实现同一 conformance 套件）。
- **未达成**：完整 L-Sys 编译器架构（泛型单态化/trait 分派/struct 布局全量
  codegen 稳定）——struct 字段路径 codegen 缺陷**源码已修复＋guest 验证完成**
  （2026-12-04 sl_find/var_find 查找序修复；S5-9 差分面 `struct-diff.sh`
  gate 0 分歧——自宿主编译＋执行与参考一致，`results/S5-9-struct-diff-surface.md`）；
  泛型/trait 全量 codegen 面未在本 readiness 范围实测。
- **证据边界**：固定点达成 ≠ 全量架构稳定；struct codegen 缺陷是架构面的
  已知缺口（修复随 S5-9 独立批）。

### 1.4 可复现 stage0/DDC —— **达成**

- **构建可复现**（S5-8，`tools/build-system` 第四面）：两 SOURCE_DATE_EPOCH
  构建逐位相同（sha256＋cmp；diffoscope 缺席回退）——输入文件名泄漏假差异
  已发现并修复。
- **DDC 在册**（S3-4，`bootstrap/ci/ddc.sh`）：双 C 编译器（本地 clang/MSVC、
  CI gcc/clang）构建 stage1，dual＋self-diff 双门；stage1 字节一致性是核心断言。
- **固定点**：`stage2 == stage3` CI 实测（H-LS-8 Enforced）——B-LS 链的可复现
  引导链（seed → stage1 → self-hosted stage2）成立。
- **证据边界**：构建可复现 ≠ 语义可复现（语义冻结未走——见 1.1）。

### 1.5 性能可接受 —— **部分达成（协议在，实测未全）**

- **协议在册**（S4-7，`tools/eval-run` 四臂 runner＋四度量＋四阈值冻结：
  构成 ≥50%／L-Sys unsafe＝0 种类／correctness＝1.0／maintenance delta 可测）。
- **实测部分达成**：评测批已跑（`results/eval-classify-2026-12-14.json`——
  L-Sys 臂全路径成立：ls-sem check ACCEPT＋hosted codegen＋clang 编译＋运行
  rc=0；correctness/unsafe/maintenance 三度量全绿）；**词汇扩展交付＋codegen
  修复**（2026-12-16：7 类新增 14 个 L-Sys 程序；ls-sem codegen 两处修复——
  struct 局部变量声明〔`c_type` 不认识 struct 名→加 `structs.contains_key`
  检查〕＋struct 无 init 零初始化〔`= 0`→`= {0}`〕＋checker uninit 分析对
  struct 放行〔zero-init 合法〕——eval-run L-Sys 臂 **8/8 类全 ACCEPT**，
  DoD 1 达标）；
- **性能对等**（`H-LS-9` Protocol）：**首组端到端实测已跑**（2026-12-16：
  `bootstrap/ci/bench-perf.sh`——三臂编译到汇编数指令，8 类对比表——
  L-Sys 指令数普遍低于 C/Rust，根因是 B-LS 子集程序为简化版〔计数器替
  指针、无字符串/malloc〕——L-Sys 做的工作少，指令数自然低，**不支持**
  「与 C/Rust 性能对等」；H-LS-9 维持 Protocol，升 Enforced 需 L-Sys 程序
  与 C/Rust 做等量工作〔codegen 词汇扩展〕＋`ls cost` 成本模型实现
  〔每函数静态上界＋偏差门禁〕——`results/S5-9-bench-perf.md`）；
- **证据边界**：协议＋部分实测 ≠ 性能可接受；DoD 1 未达面诚实登记（S5-9）。

### 1.6 独立 oracle —— **达成**

- **机器核独立**（S5-1/2/5/6/7）：Lean 核（`LSys.*`——CoreLang 定理核、线程域
  race-free、region/初始化/PCC 片段）独立于实现（`tools/ls-sem`）——
  公理审计逐条披露（零公理／标准 conversion 集／声明如实携带）。
- **语料 oracle 独立**（S4-15 `tools/theorem-check` 配方＋conformance
  accept/reject 套件＋`contract-gen`/`contract-prop` 契约 oracle＋
  `pcc-fragment` 片段 oracle）——oracle 与被验证物分离。
- **评测 oracle**（S4-13 四臂 runner——C/Rust 参照臂独立于 L-Sys 臂）。
- **证据边界**：oracle 独立性 ≠ oracle 完备性（语料覆盖 < 50%——DoD 1 面）。

## 2. 裁定

**完整 L-Sys 自举：NOT READY（未就绪）**——六条中两条达成（可复现、独立 oracle）、
三条部分达成（hosted stdlib、编译器架构〔struct 面已修复＋guest 验证，唯全量
102 程序 self-diff 重跑待跑〕、性能）、一条未达成（语义冻结）。

**B-LS 级自举：已达成**（`stage2 == stage3` CI 实测）——ADR-28 的短期目标
（不锁死语义、保持参考实现可构建）已满足；完整自举按 ADR-28 决定 2 的
readiness 评估后置。

**第一道闸：语义冻结**——`freeze-manifest.md` 候选 → 冻结评审是完整自举的
前置（纸面语义仍在演进：S5 的三个机器核均以 `spec/` 纸面条款为输入）。
**路径**：(i) 冻结评审走通；(ii) 全量 102 程序 self-diff 重跑（struct 聚焦
差分面已绿——`results/S5-9-struct-diff-surface.md`）；(iii) hosted
profile/stdlib 定义；(iv) 性能对等实测（`H-LS-9` 升 Enforced 的证据面）；
(v) 复评 readiness。

**自举不是质量指标**（ADR-28 决定 3）：本评估不产出「自举就绪」的宣称——
产出的是六条证据表与闸序；soundness 证据（机器核＋oracle）独立于自举状态。

## 3. 登记

- `13-S5-执行计划.md` S5-11 行：评估完成；
- `00 §12` H-LS-8 行：维持 Enforced（B-LS 级）——完整自举 readiness 见本报告；
- 本报告为评估交付（不实施自举——ADR-28 决定 2 的评估面）。

## 4. 复现

```bash
python tools/freeze-hash --check          # 冻结候选指纹（候选态）
LEAN=$PWD/.tools/lean/lean-4.6.0-windows/bin/lean.exe bash lean/check.sh   # 机器核
python tools/eval-run selftest            # 四臂 runner（协议面）
ls bootstrap/ci/ddc.sh                    # DDC 双编译器（可复现面）
```
