# tests/gs1/ · G-S1/S2 验证资产

> **上位**：[`spec/gs1-bench.md`](../../spec/gs1-bench.md)（三层证据链协议，任务号 GS1-0）。
> **工具**：[`tools/unsafe-surface`](../../tools/unsafe-surface)（类目计数器）。

## 目录

| 目录 | 内容 |
|---|---|
| `rust-ref/` | Rust 对照参照实现（`LS-07` 对照臂 y 轴数据点） |
| `c-ref/` | C 参照实现（DoD 2 的 0.7× 判定面：L-Sys codegen 输出的 runtime 对照） |

## rust-ref/lockfree.rs

无锁队列试金石（`dossiers/lockfree/accept.ls`，SD4/08 §1 试点一）的 Rust
参照：SPSC 环（head/tail `AtomicU64::fetch_add` RMW 同步，队体
`RefCell<[u64; 4]>` 承载内部可变——L-Sys 解释器共享可变模型的安全对照）。
编译验证：

```bash
rustc --edition 2021 --crate-type lib tests/gs1/rust-ref/lockfree.rs -o <tmp>/lockfree.rlib
```

度量结论（SD4 交付）：unsafe 原语种类 **0**——L-Sys 试点为安全子集目标形态
（零 unsafe 原语），与本参照全程安全原子同级；`cargo test` FIFO 校验
（加权和 300＋元素和 100）与 L-Sys 解释器返回 0 一致。**D-GS1-3 试金石面
slab→无锁队列已交付**（环形缓冲/中断/MMIO/调度器随 SD5/SD6/后续批）。

## rust-ref/slab.rs

slab 分配器档案（`dossiers/slab/accept.ls`）的 Rust 参照：三个审计原语
（build_free_list / `(*head).next` 读 / `(*f).next` 写）一比一对应，
其余逻辑留在安全 Rust。编译验证：

```bash
rustc --edition 2021 --crate-type lib tests/gs1/rust-ref/slab.rs -o <tmp>/slab.rs.rlib
```

度量结论（基线报告 `results/gs1-baseline-*.md` 承载）：**unsafe 原语
种类 3（deref-write / ptr-read / ptr-write 类），与 L-Sys 档案的
unsafe-surface 种类数（3：deref-write/ptr-cast/field-access-raw）同级**——
`LS-07` 首个数据点不劣于 Rust。

## rust-ref/18-mmio-uart.rs

MMIO 驱动试金石（`dossiers/mmio/accept.ls`，SD6/08 §1 试点三）的 Rust
参照：typed MMIO 窗口（`MmioWindow::new(base, size)`）＋`store_u8`/
`load_u8` 假 MMIO 寄存器文件（越界＝bus fault panic，与 L-Sys trap 同
语义）。编译验证：

```bash
rustc --edition 2021 --crate-type lib tests/gs1/rust-ref/18-mmio-uart.rs -o <tmp>/mmio.rlib
```

度量结论（SD6 交付）：unsafe 原语种类 **0**——L-Sys 试点 typed MMIO
访问面（类型固定＝易失安全，UB-11 别名封死于类型面），与本参照安全
访问路径同级。**D-GS1-3 试金石面 slab→MMIO 驱动已交付**（slab→无锁
队列→MMIO 三枚已齐，余环形缓冲/中断/调度器随后续批）。
## rust-ref/19-ring-buffer.rs

环形缓冲试金石（GS1 #19；与 `dossiers/lockfree/accept.ls` 同族的 SPSC
环经典——head/tail 原子索引 RMW 同步，队体普通数组）的 Rust 参照：
`RingBuffer`（`AtomicU64::fetch_add` 保留/消费槽位，`RefCell<[u64; 4]>`
承载队体内部可变）。编译验证：

```bash
rustc --edition 2021 --crate-type lib tests/gs1/rust-ref/19-ring-buffer.rs -o <tmp>/rb.rlib
```

度量结论（SD7 交付）：unsafe 原语种类 **0**——L-Sys 试点安全子集形态，
与本参照全程安全原子同级。

## rust-ref/20-interrupt.rs

中断处理试金石（GS1 #20；`dossiers/irq/accept.ls` SD5 的可注入 IRQ
模型）的 Rust 参照：`SharedCounter`（ISR 体 `fetch_add` 原子增量，主循环
`load` 观察）＋`raise_irq` 同步派发孪生＋UB-7 面（除零＝定义行为 abort，
`catch_unwind` 镜像 L-Sys trap）。编译验证：

```bash
rustc --edition 2021 --crate-type lib tests/gs1/rust-ref/20-interrupt.rs -o <tmp>/it.rlib
```

度量结论（SD7 交付）：unsafe 原语种类 **0**——ISR 声明＋注入派发＋共享
交换三面安全子集内，与本参照全程安全同级。

## rust-ref/21-scheduler.rs

调度器试金石（GS1 #21；`dossiers/scheduler/accept.ls`，SD9 后续面）的 Rust
参照：`Scheduler`（任务剩余量子＋就绪环 `Vec`＋`run` 主循环——round-robin
派发至 done==9）。编译验证：

```bash
rustc --edition 2021 --crate-type lib tests/gs1/rust-ref/21-scheduler.rs -o <tmp>/sch.rlib
```

度量结论（SD9 交付）：unsafe 原语种类 **0**——任务表＋就绪环＋派发链
全安全子集，与本参照全程安全同级。**六面试金石全齐**（slab／无锁队列／
环形缓冲／中断／MMIO／调度器——GS1 判决集五枚之外的后续面试金石，
unsafe-surface 种类均 0）。

## c-ref/（C 参照实现，DoD 2 的 0.7× 判定面）

六件 C 参照（镜像 rust-ref 语义，自含 main 等量工作，退出码与 L-Sys
档案对齐）：

| 文件 | 试金石 | L-Sys 退出码 | C 退出码 |
|---|---|---|---|
| `slab.c` | dossiers/slab（SD9 侵入式空闲链） | 库条目 | 0 |
| `ring-buffer.c` | GS1 #19 SPSC 环 | — | 0 |
| `interrupt.c` | dossiers/irq（SD5 可注入 IRQ） | 3 | 3 |
| `scheduler.c` | dossiers/scheduler（SD9 round-robin） | 9 | 9 |
| `lockfree.c` | dossiers/lockfree（SD4 SPSC 无锁环） | 0 | 0 |
| `mmio-uart.c` | dossiers/mmio（SD6 typed MMIO） | 65 | 65 |

测量：`python tools/gs5-full` 的 DoD-2 段（L-Sys codegen 输出 vs C 参照，
同 clang -O2 flags，hot 档中位数）→ runtime 几何均值（00 §6.10 DoD 2 的
0.7× 判定面）。mmio 在宿主 codegen 面环境受限（volatile 访问未映射设备
地址）——诚实排除，与 codegen 面同款。

## 维护规则

1. 参照实现只求**逻辑等价**（人审对照档案），不设机器等价断言——
   参照不是被测物；
2. 每件参照必须可编译（rust-ref：`rustc --crate-type lib`；c-ref：
   `clang -O2`），入库前人工跑一次并把结果写进基线报告；
3. unsafe 块必须逐个标注对应的 L-Sys 审计原语（注释锚点）。

> AI生成
