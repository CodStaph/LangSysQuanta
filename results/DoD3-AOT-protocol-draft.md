# results/DoD3-AOT-protocol-draft.md · DoD 3 AOT 摊销面测量口径（草案 · 待裁）

> 状态：**草案（2026-12-13 起草）**——四项口径冻结面＋判定规则＋工程落点；
> 待所有者裁定后由承接任务执行实测（建议承接：S2-9 或裁定的既有任务）。
> commit：`25a3a9d`（G5-07 证据绑定：本草案随 S2-6 docs(plan) 提交首次入库，sha 回填于本补录提交）。

## 0. 背景与问题（口径错配）

DoD 3（`00 §9`）：**冷编译 ≤ 0.5× Rust**（同规模 Rust 项目 × 3 目标）。

- 逐跑面已测（`results/s2-review.md` §一.3 / `results/gs5-full.json` cold 档）：
  scheduler 1.07s vs 0.72s、lockfree 0.94s vs 0.33s、irq 0.65s vs 0.19s——
  **≈ 2-3× Rust，诚实 FAIL**；
- 错配根源：逐跑口径每次测量重付整条链路（checker＋codegen＋clang＋run），
  成本主导是**每跑的 clang 编译**——骨架成本模型，非 L-Sys 编译器的真实
  编译成本；
- 真部署 = AOT（编译一次、产物跑 N 次）——公平比较面 = **产物构建一次的成本
  （两臂同纪律）＋摊销后每跑成本（披露面）**；该面从未测过（GS5-CREF §四.2、
  s2-review §一.3 均如实登记）。

## 1. 口径提案（待裁）

### 1.1 编译成本边界（两臂同纪律）

- L-Sys 臂：ls-sem（check＋codegen）→ C → clang -O2 → 产物；计时边界 =
  ls-sem 进程启动 → clang 产物落地；**分项披露**（ls-sem＋codegen 段 /
  clang 段分开计时——枪毙条件 2 的分解面）；
- Rust 臂：rustc -O（沿用 S2-5 既有参照臂纪律）→ 产物；同边界；
- 排除：计时框架启动开销（预热一次 discard）；两臂同机器同进程纪律。

### 1.2 判定面与披露面

- **主判定（DoD 3 字面口径）**：build 成本比率（L-Sys 全链路 / rustc 全链路，
  三目标几何均值）**≤ 0.5×**；
- **披露面**：摊销总吞吐 (build + N×run) 比率；每跑成本与 DoD 2 同轴交叉
  引用（不重复判定）。

### 1.3 摊销模型

- build 一次（计时）→ N=30 跑（产物直跑不经编译，hot 档中位数沿用）；
- N 沿用 hot=30（待裁 4）。

### 1.4 同规模语料 × 3 目标

- 语料：scheduler / lockfree / irq（可运行面；slab/views 库面 N/A——沿用
  既有登记）；
- 目标：windows（hosted）/ linux（freestanding x86_64 交叉）/ arm
  （aarch64 交叉）——build 成本三目标全测（产物可运行性不碍 build 计时）；
  run/摊销面随可运行性（windows 宿主＋linux/QEMU——QEMU 已就位）；
- Rust 臂交叉：rustc --target x86_64-unknown-linux-gnu /
  aarch64-unknown-linux-gnu（组件缺失时 arm 面降级为 L-Sys 臂单测＋披露——
  待裁 3）。

### 1.5 工具链冻结

- clang -O2（L-Sys 臂产物与 DoD 2 同 flags 纪律）；rustc -O；版本写入产物
  （clang --version / rustc --version）；测量日期＋来源命令绑定
  （AGENTS.md 原则 10.3）。

## 2. 判定规则

- DoD 3：build 几何均值 ≤ 0.5× Rust（三目标）——PASS/FAIL；
- 枪毙条件 2（增量编译 > Rust 同等项目 ⇒ LS-17）：沿用 build 成本比率
  （>1× 触发评估），分解披露支撑归因（clang 段两臂共有——增量编译面的真实
  比较是 ls-sem＋codegen 段 vs rustc 编译段——待裁 5）。

## 3. 工程落点

- `tools/gs5-full` 增 DoD-3 段（build 分项计时 × 三目标 × 两臂 ＋ 摊销
  披露）——S2-8 DoD-2 段同款工程量；
- 产物：`results/dod3-aot-<date>.json` ＋ 报告 `results/DoD3-AOT.md`
  （证据格式：命令＋关键输出＋commit）。

## 4. 待裁清单（所有者）

1. 主判定 = build 成本 ≤0.5×（字面口径）vs 摊销总吞吐（双判？）；
2. rustc 臂链接纪律（默认 linker vs 强一致 clang）；
3. arm 目标 rustc 交叉组件缺失时的降级口径；
4. N=30 沿用 hot 档 or 另定；
5. 枪毙条件 2 的增量编译面 = 全链路 build or 编译器增量段。

## 关联

- `00-LangSysQuanta-设计初稿.md` §9（DoD 3 冻结口径）；`results/s2-review.md`
  §一.3（逐跑面 FAIL）；`results/GS5-CREF.md` §四.2（遗留登记）；
  `results/gs5-full.json`（cold 档数据）；`tools/gs5-full`（DoD-2 段工程
  先例）；`spec/gs1-bench.md`（测量协议上位）。
