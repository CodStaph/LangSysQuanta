# SD7 · F3 目标占位（`x86_64-windows`）＋gs1 Rust 参照臂补齐——批次报告

> **任务**：SD7（[`08-S0dprime-执行计划.md`](../08-S0dprime-执行计划.md) §1 第七里程碑；F3 P-C 目标占位，S0″ 尾窗口；gs1 D-GS1-3 参照臂补齐）；
> REQ 锚 **REQ-307**（Q7 target 矩阵，任务号 **SD7** 经 REQ-registry 承接任务列在册）。
> **实现提交**：`d8048d9`（feat，5 文件）＋`c4b213c`（fix registry 路径）。
> commit：`d8048d9`（G5-07 证据绑定）。
> **交付日**：2026-12-11（solo）。
> **上位契约**：`07 §3.1` P-C（07 接缝任务 F3）；`spec/toolchain.md §1`（target 矩阵）；`spec/gs1-bench.md`（D-GS1-3 参照臂；五试金石口径按 §8 裁定 4：以 `00 §9` 为准）。

## 1. 任务边界与完成口径

| 面 | 处置 |
|---|---|
| **F3 target 占位** | `x86_64-windows` 进 target 矩阵（**检查器/spec 面占位**——产物后端留 S2，为 S1 bindgen/调用约定检查预铺）：`target.rs` 第四目标（Windows x64 **LLP64** 数据模型：`long` 32-bit——与 Linux LP64 的区分点；`char` signed）；CLI `ls-sem targets` 四目标；`ls-sem abi x86_64-windows char` 解析；未知 triple exit 2（负例面） |
| **占位校验** | selftest 扩展：四目标断言（LLP64 long 宽度／char signed／合法配置接受／能力提升拒——big-endian 请求拒）；`req-registry --check` PASS |
| **gs1 参照臂补齐**（D-GS1-3） | `19-ring-buffer.rs`（环形缓冲：SPSC 环，head/tail `AtomicU64::fetch_add` RMW 同步＋`RefCell` 队体）＋`20-interrupt.rs`（中断：`SharedCounter` ISR `fetch_add`＋`raise_irq` 同步派发孪生＋UB-7 除零 abort 镜像）——逐件标注 L-Sys 审计原语锚点；两件 `rustc --edition 2021 --crate-type lib` 可编译 |
| **unsafe-surface 可跑** | `python tools/unsafe-surface`：128 文件扫描，**zero unknown categories**——dossiers/lockfree、irq、mmio 试点全部零 unsafe 层级（试金石结论的度量面复核） |
| **砍单项**（08 §6） | 产物后端（真 Windows 交叉编译/产物）留 S2——本批仅检查器/spec 占位；调度器试金石随后续批 |

## 2. 交付物

| 文件 | 性质 | 说明 |
|---|---|---|
| `tools/ls-sem/src/target.rs` | 实现 | `X86_64_WINDOWS`（LLP64：long 32／ptr 64／size_t 64／char signed；hard float；U64 原子）；`all()` 四目标；selftest 扩展（四目标断言＋能力提升拒） |
| `spec/toolchain.md` | spec | target 矩阵 T1→T4（T4 `x86_64-windows` 占位行—— LLP64 与 LP64 的 `long` 宽度差异＝调用约定检查区分点；产物后端留 S2 注记） |
| `tests/gs1/rust-ref/19-ring-buffer.rs` | 参照 | 环形缓冲试金石（GS1 #19）——审计锚点标注（零 unsafe 结论） |
| `tests/gs1/rust-ref/20-interrupt.rs` | 参照 | 中断试金石（GS1 #20）——审计锚点标注（含 UB-7 abort 镜像） |
| `tests/gs1/README.md` | 登记 | #19/#20 参照交付＋试金石面进度（四/五枚齐） |
| `spec/REQ-registry.md` | 登记 | REQ-307 承接任务列注册 SD7（＋REQ-019 文件引用路径修复——SD5 登记时裸文件名拼接缺目录前缀，随批修复） |

## 3. 实现设计要点

- **LLP64 断言**：Windows x64 的 `long` 是 32-bit（LLP64）——与 Linux x86_64 LP64（long 64）的差异是 S1 调用约定检查的区分点；`long_bits: 32` 入矩阵并在 selftest 断言（防止占位目标悄悄复制 Linux 数据模型）；
- **能力单调规则**：`validate_config` 的保守规则（可降级不可升级）在新目标上实证——soft float on hard-float target 是合法降级（接受），big-endian 请求拒（能力提升）——selftest 双断言；
- **参照臂审计锚点**：两件参照逐件标注「L-Sys 审计原语 → Rust 侧」对应（零 unsafe 结论与 SD4/SD5/SD6 试点同款）——参照臂的价值在**人审对照**的锚点完备，非机器等价断言；
- **UB-7 镜像**：`20-interrupt.rs` 的除零 abort 以 `catch_unwind` 实证（运行期 oracle 可断言退出码——与 L-Sys 解释器 trap 同语义）。

## 4. 验证矩阵

| # | 验证 | 命令/口径 | 结果 |
|---|---|---|---|
| 1 | target selftest | `ls-sem selftest` | **PASS**（q7 四目标断言） |
| 2 | CLI 面 | `ls-sem targets` / `ls-sem abi x86_64-windows char` / 未知 triple | 四目标打印／char→I8 解析／**exit 2（负例）** |
| 3 | 参照编译 | `rustc --edition 2021 --crate-type lib` | **PASS**（rb.rlib／it.rlib 干净） |
| 4 | unsafe-surface | `python tools/unsafe-surface` | **PASS**（128 文件，zero unknown categories） |
| 5 | 三态判定 | `python tools/conformance-run` | **PASS**（accept=25, reject=48, warn=1, spike=4+15） |
| 6 | 差分零分歧 | `python tools/diff-check` | **PASS**（agree 84/128；disagree=0） |
| 7 | 双例机断 | `python tools/corpus-coverage` | **PASS**（impl=41，negative-covered=39，豁免 2） |
| 8 | RED 时序 | `python tools/red-timing` | **PASS**（violations=0） |
| 9 | 词法幂等 | `python tools/fmt-idem` | **PASS**（178/178） |
| 10 | REQ 登记 | `python tools/req-registry --check` | **PASS**（121 rows；SD7 经 REQ-307 在册） |
| 11 | trailer 门 | commit 时 hook | **PASS**（SD7 注册后通过——REQ-registry 承接列为注册面） |

## 5. 试金石进度（D-GS1-3 参照臂）

| 试金石 | Rust 参照 | unsafe-surface | 状态 |
|---|---|---|---|
| slab | `rust-ref/slab.rs` | — | 阶段 0 已交付 |
| 无锁队列 | `rust-ref/lockfree.rs`（SD4） | 0 | 已交付 |
| **环形缓冲** | `rust-ref/19-ring-buffer.rs`（**SD7**） | 0 | **本批交付** |
| **中断** | `rust-ref/20-interrupt.rs`（**SD7**） | 0 | **本批交付** |
| MMIO | `rust-ref/18-mmio-uart.rs`（SD6） | 0 | 已交付 |

五试金石 Rust 参照臂**五枚全齐**（环形缓冲/无锁队列/中断/MMIO/slab——GS1 判决 run 的五试金石口径以 `00 §9` 为准，§8 裁定 4 已裁定；调度器为判决集之外的后续面）。
