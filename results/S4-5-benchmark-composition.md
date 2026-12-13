# S4-5 · systems 基准集建设

> commit：`2031c8d`（G5-07 证据绑定——报告随 S4-5 文档提交入库）。

> 12-S4-5。决策 2（已裁）：先行六类（分配器/环形缓冲/无锁队列/调度器/简单驱动/解析器——
> `tests/gs1` C/Rust 参照六件直接扩展）＋HTTP 随 S4-2 落地后建；压缩/加密后置；
> 每类配 2kLOC 维护变体（加特性/修 bug）≥50% 构成——C/Rust 镜像任务对冲中立性；
> 构成表落 `results/`（阈值冻结依赖）。

## 一、交付

### 1. 基准集语料（`tests/bench/`）

7 类 × 2 任务（base＋maintenance）——每任务 C ＋ Rust 双镜像（对冲中立性：
同一任务两语言参照，四臂评测的 y 轴基线）：

| 类 | base 任务 | 维护变体（特性/修 bug） |
|---|---|---|
| allocator | slab（`tests/gs1` 参照直迁） | slab-growth（realloc 增长特性） |
| ring-buffer | ring-buffer（直迁） | ring-buffer-timeout（pop 超时面） |
| lock-free-queue | lockfree（直迁） | lockfree-mpmc（多生产者面） |
| scheduler | scheduler（直迁） | scheduler-priority（优先级抢占） |
| simple-driver | interrupt＋mmio-uart（直迁） | interrupt-dma（DMA 传输面） |
| parser | csv-parser（新建） | csv-parser-escape（引号转义） |
| http | http-server（S4-2 hosted 后新建） | http-keepalive（keep-alive 策略） |

每任务：`task.toml`（name/category/loc_target=2000/maintenance kind/mirrors）
＋`base/{c-ref,rust-ref}/`＋`maintenance/{c-ref,rust-ref}/`。

### 2. 构成表（阈值冻结依赖——本报告即构成表）

| 类 | 任务数 | 维护任务数 | 维护占比 |
|---|---|---|---|
| allocator | 2 | 1 | 50% |
| ring-buffer | 2 | 1 | 50% |
| lock-free-queue | 2 | 1 | 50% |
| scheduler | 2 | 1 | 50% |
| simple-driver | 2 | 1 | 50% |
| parser | 2 | 1 | 50% |
| http | 2 | 1 | 50% |
| **合计** | **14** | **7** | **50%（≥50% 达标）** |

决策 2 的 ≥50% 构成：7/14＝50%——每类必配维护变体（构成表逐类登记，
阈值冻结面（S4-7 的评测协议冻结）直接引用本表）。

### 3. 镜像编译核验（同批）

- C 镜像：`clang -O2 -fsyntax-only` 全过（7 base＋7 maintenance）；
- Rust 镜像：`rustc --edition 2021 --crate-type lib` 全过（随行修复：
  索引 usize 转型 ×2、`let mut n` ×1——Rust 镜像的编译面即中立性
  对冲的机器面）。

### 4. 门禁（`tools/bench-corpus`，check-docs 十八门）

七类齐备（每类 task.toml＋base 双镜像＋maintenance 双镜像）＋构成
≥50%＋镜像存在——三面。

## 二、验证（同批）

| 面 | 结果 |
|---|---|
| bench-corpus | PASS（三面） |
| check-docs.sh（18 门） | 全绿（bench-corpus 接入） |
| conformance-run | SUMMARY PASS（回归） |

## 三、遗留

- **模型侧任务**：基准集的任务体（L-Sys 程序）由四臂评测的模型写
  （S4-7）——本轮交付任务定义＋参照镜像＋构成表；
- **压缩/加密**：决策 2 后置（随 hosted 成熟）；
- **2kLOC 目标**：loc_target=2000 是模型输出的目标规模（维护变体的
  2kLOC 构成——基准集按此规模评测）；
- **HTTP 的 socket 面**：base 是骨架（canned 请求——socket 面是
  模型任务）；keep-alive 的策略面完整。

RESULT=PASS
